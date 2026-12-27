import Foundation
import JotCore
import Observation
import os
import WatchConnectivity
import WatchKit

@MainActor
@Observable
final class WatchSyncSender: NSObject, WCSessionDelegate {
    static let shared = WatchSyncSender()

    private(set) var pendingCount: Int = 0
    private(set) var pendingCaptures: [Capture] = []
    private(set) var syncedHistory: [WatchHistoryEntry] = []
    private(set) var syncedPrompt: PromptItem?
    private(set) var browseablePrompts: [PromptItem] = Array(CuratedPromptBank.all.prefix(15))
    private(set) var lastSavedMessage: String?
    var errorMessage: String?

    var historyEntries: [WatchHistoryEntry] {
        let syncedIDs = Set(syncedHistory.map(\.id))
        let localPending = pendingCaptures
            .filter { !syncedIDs.contains($0.id) }
            .map(WatchHistoryEntry.init(pendingCapture:))
        return (localPending + syncedHistory).sorted { $0.createdAt > $1.createdAt }
    }

    let recorder = AudioRecorder()
    private let logger = Logger(subsystem: "com.hanifcarroll.jot", category: "WatchSync")
    private let queue = WatchPendingQueue()
    private var toastClearTask: Task<Void, Never>?
    private var lastWakePingAt: Date?
    private var lastHistoryRequestAt: Date?
    private var connectivityTasks: [WKWatchConnectivityRefreshBackgroundTask] = []
    private var connectivityTaskTimer: Task<Void, Never>?
    private var didRecoverInterrupted = false

    private override init() {
        super.init()
        loadCachedHistory()
        refreshPendingState()
        if WCSession.isSupported() {
            let session = WCSession.default
            decodeContext(
                activePromptJSON: session.receivedApplicationContext["active_prompt_json"] as? String,
                browseablePromptsJSON: session.receivedApplicationContext["browseable_prompts_json"] as? String,
                historyJSON: session.receivedApplicationContext["history_json"] as? String
            )
        }
    }

    func activate() {
        refreshPendingState()
        recoverInterruptedRecordingsIfNeeded()
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        if session.delegate !== self {
            session.delegate = self
        }
        if session.activationState != .activated {
            session.activate()
        } else {
            flushPendingTransfers(wakeCompanion: true)
            requestHistorySyncFromPhone()
        }
    }

    func stopAndQueueRecording(prompt: PromptItem?) {
        do {
            let result = try recorder.stopRecording()
            defer {
                try? FileManager.default.removeItem(at: result.url)
            }
            let queued = try queue.enqueueVoiceCapture(
                tempAudioURL: result.url,
                durationSeconds: result.duration,
                prompt: prompt
            )
            if let prompt {
                if syncedPrompt?.id == prompt.id {
                    syncedPrompt = nil
                }
                browseablePrompts.removeAll { $0.id == prompt.id }
            }
            refreshPendingState()
            sendPendingItem(capture: queued.capture, audioURL: queued.audioURL)
            pingCompanionIfReachable()
            scheduleBackgroundRefreshIfNeeded()
            showToast("Saved · Syncing")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func recoverInterruptedRecordingsIfNeeded() {
        guard !didRecoverInterrupted else { return }
        didRecoverInterrupted = true
        let activeURL = recorder.activeRecordingURL

        Task { @MainActor [weak self] in
            guard let self else { return }
            let recovered = await Task.detached(priority: .utility) {
                AudioRecoveryManager.recoverInterruptedRecordings(excluding: activeURL)
            }.value
            guard !recovered.isEmpty else { return }

            var recoveredCount = 0
            for item in recovered {
                do {
                    let timeZone = TimeZone(identifier: item.timezone) ?? .current
                    _ = try self.queue.enqueueVoiceCapture(
                        tempAudioURL: item.audioURL,
                        durationSeconds: item.durationSeconds,
                        prompt: item.prompt,
                        createdAt: item.createdAt,
                        timeZone: timeZone
                    )
                    item.cleanupFiles()
                    recoveredCount += 1
                } catch {
                    try? FileManager.default.removeItem(at: item.audioURL)
                }
            }

            if recoveredCount > 0 {
                self.refreshPendingState()
                self.flushPendingTransfers(wakeCompanion: true)
                self.showToast("Recovered recording")
            }
        }
    }

    func flushPendingTransfers(wakeCompanion: Bool = true) {
        let items = queue.listPending()
        pendingCaptures = items.map(\.capture)
        pendingCount = items.count
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else {
            scheduleBackgroundRefreshIfNeeded()
            return
        }
        let inFlightIDs = Set(
            WCSession.default.outstandingFileTransfers.compactMap { transfer -> UUID? in
                guard let metadata = transfer.file.metadata,
                      let payload = try? WatchTransferPayload(transferMetadata: metadata) else {
                    return nil
                }
                return payload.capture.id
            }
        )
        for item in items where !inFlightIDs.contains(item.capture.id) {
            sendPendingItem(capture: item.capture, audioURL: item.audioURL)
        }
        if wakeCompanion && !items.isEmpty {
            pingCompanionIfReachable()
        }
        scheduleBackgroundRefreshIfNeeded()
    }

    func requestHistorySyncFromPhone() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            return
        }
        let now = Date()
        if let last = lastHistoryRequestAt, now.timeIntervalSince(last) < 5 {
            return
        }
        lastHistoryRequestAt = now
        Self.sendCompanionMessage(type: "request_sync")
    }

    func scheduleBackgroundRefreshIfNeeded() {
        refreshPendingState()
        guard pendingCount > 0 else { return }
        let preferredDate = Date().addingTimeInterval(5 * 60)
        WKApplication.shared().scheduleBackgroundRefresh(
            withPreferredDate: preferredDate,
            userInfo: nil,
            scheduledCompletion: Self.makeBackgroundRefreshCompletion()
        )
    }

    func handleBackgroundRefresh() async {
        logger.notice("watchOS background refresh running pending=\(self.pendingCount)")
        activate()
        flushPendingTransfers(wakeCompanion: true)
        if pendingCount > 0, WCSession.isSupported(), WCSession.default.isReachable {
            try? await Task.sleep(for: .seconds(3))
        }
        scheduleBackgroundRefreshIfNeeded()
    }

    func handleWatchConnectivityBackgroundTask(_ task: WKWatchConnectivityRefreshBackgroundTask) {
        logger.notice("Received WKWatchConnectivityRefreshBackgroundTask")
        connectivityTasks.append(task)
        activate()
        flushPendingTransfers(wakeCompanion: true)
        completeConnectivityTasksIfReady()

        if !connectivityTasks.isEmpty {
            connectivityTaskTimer?.cancel()
            connectivityTaskTimer = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(8))
                guard !Task.isCancelled else { return }
                self?.completeAllConnectivityTasks()
            }
        }
    }

    private func refreshPendingState() {
        let items = queue.listPending()
        pendingCaptures = items.map(\.capture)
        pendingCount = items.count
    }

    private static func cachedHistoryURL(fileManager: FileManager = .default) -> URL {
        let appSupport = (try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fileManager.temporaryDirectory
        return appSupport
            .appendingPathComponent("Jot", isDirectory: true)
            .appendingPathComponent("synced_history.json")
    }

    private func loadCachedHistory() {
        let url = Self.cachedHistoryURL()
        guard let data = try? Data(contentsOf: url),
              let entries = try? JotJSONCodec.decode([WatchHistoryEntry].self, from: data) else {
            return
        }
        syncedHistory = entries
    }

    private func saveCachedHistory(_ entries: [WatchHistoryEntry]) {
        let fm = FileManager.default
        let url = Self.cachedHistoryURL(fileManager: fm)
        do {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JotJSONCodec.encode(entries)
            try data.write(to: url, options: [.atomic])
        } catch {
            logger.error("Failed saving synced_history.json: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func completeConnectivityTasksIfReady() {
        guard !connectivityTasks.isEmpty else { return }
        let session = WCSession.default
        guard session.activationState == .activated, !session.hasContentPending else {
            return
        }
        completeAllConnectivityTasks()
    }

    private func completeAllConnectivityTasks() {
        connectivityTaskTimer?.cancel()
        connectivityTaskTimer = nil
        let pending = connectivityTasks
        connectivityTasks.removeAll()
        for task in pending {
            task.setTaskCompletedWithSnapshot(false)
        }
    }

    private func pingCompanionIfReachable() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            return
        }
        let now = Date()
        if let last = lastWakePingAt, now.timeIntervalSince(last) < 10 {
            return
        }
        lastWakePingAt = now
        Self.sendCompanionMessage(type: "wake_sync")
    }

    private nonisolated static func sendCompanionMessage(type messageType: String) {
        WCSession.default.sendMessage(
            ["type": messageType],
            replyHandler: { _ in },
            errorHandler: { error in
                Logger(subsystem: "com.hanifcarroll.jot", category: "WatchSync")
                    .notice("\(messageType, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            }
        )
    }

    private nonisolated static func makeBackgroundRefreshCompletion() -> (Error?) -> Void {
        { error in
            if let error {
                Logger(subsystem: "com.hanifcarroll.jot", category: "WatchSync")
                    .error("scheduleBackgroundRefresh failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func sendPendingItem(capture: Capture, audioURL: URL) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else {
            return
        }
        guard let metadata = try? WatchTransferPayload(capture: capture).toTransferMetadata() else {
            return
        }
        logger.notice("Queuing transferFile id=\(capture.id.uuidString, privacy: .public)")
        WCSession.default.transferFile(audioURL, metadata: metadata)
    }

    private func decodeContext(
        activePromptJSON: String?,
        browseablePromptsJSON: String?,
        historyJSON: String?
    ) {
        if let activePromptJSON,
           let data = activePromptJSON.data(using: .utf8),
           let prompt = try? JotJSONCodec.decode(PromptItem.self, from: data) {
            syncedPrompt = prompt
        } else {
            syncedPrompt = nil
        }

        if let browseablePromptsJSON,
           let data = browseablePromptsJSON.data(using: .utf8),
           let items = try? JotJSONCodec.decode([PromptItem].self, from: data) {
            browseablePrompts = items
        }

        if let historyJSON,
           let data = historyJSON.data(using: .utf8),
           let entries = try? JotJSONCodec.decode([WatchHistoryEntry].self, from: data) {
            syncedHistory = entries
            saveCachedHistory(entries)
        }
    }

    private func showToast(_ message: String) {
        lastSavedMessage = message
        toastClearTask?.cancel()
        toastClearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.lastSavedMessage = nil
        }
    }

    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.flushPendingTransfers(wakeCompanion: true)
            self.requestHistorySyncFromPhone()
            self.completeConnectivityTasksIfReady()
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.logger.notice("Watch sessionReachabilityDidChange reachable=\(reachable)")
            if reachable {
                self.flushPendingTransfers(wakeCompanion: true)
                self.requestHistorySyncFromPhone()
            }
            self.completeConnectivityTasksIfReady()
        }
    }

    nonisolated func session(
        _ session: WCSession,
        didReceiveApplicationContext applicationContext: [String: Any]
    ) {
        let activeJSON = applicationContext["active_prompt_json"] as? String
        let listJSON = applicationContext["browseable_prompts_json"] as? String
        let historyJSON = applicationContext["history_json"] as? String
        Task { @MainActor [weak self] in
            self?.decodeContext(
                activePromptJSON: activeJSON,
                browseablePromptsJSON: listJSON,
                historyJSON: historyJSON
            )
            self?.completeConnectivityTasksIfReady()
        }
    }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        let metadata = fileTransfer.file.metadata ?? [:]
        let payload = try? WatchTransferPayload(transferMetadata: metadata)
        let id = payload?.capture.id
        let errorDescription = error?.localizedDescription
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let errorDescription {
                self.logger.error("Watch transferFile failed: \(errorDescription, privacy: .public)")
                self.flushPendingTransfers(wakeCompanion: true)
            } else if let id {
                try? self.queue.markTransferred(id: id)
                self.refreshPendingState()
                self.logger.notice("Watch transferFile finished id=\(id.uuidString, privacy: .public) remaining=\(self.pendingCount)")
                self.requestHistorySyncFromPhone()
                self.scheduleBackgroundRefreshIfNeeded()
            }
            self.completeConnectivityTasksIfReady()
        }
    }
}
