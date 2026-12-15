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
    private(set) var syncedPrompt: PromptItem?
    private(set) var browseablePrompts: [PromptItem] = Array(CuratedPromptBank.all.prefix(15))
    private(set) var lastSavedMessage: String?
    var errorMessage: String?

    let recorder = AudioRecorder()
    private let logger = Logger(subsystem: "com.hanifcarroll.jot", category: "WatchSync")
    private let queue = WatchPendingQueue()
    private var toastClearTask: Task<Void, Never>?
    private var lastWakePingAt: Date?
    private var connectivityTasks: [WKWatchConnectivityRefreshBackgroundTask] = []
    private var connectivityTaskTimer: Task<Void, Never>?

    private override init() {
        super.init()
        pendingCount = queue.listPending().count
        if WCSession.isSupported() {
            let session = WCSession.default
            decodeContext(
                activePromptJSON: session.receivedApplicationContext["active_prompt_json"] as? String,
                browseablePromptsJSON: session.receivedApplicationContext["browseable_prompts_json"] as? String
            )
        }
    }

    func activate() {
        pendingCount = queue.listPending().count
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        if session.delegate !== self {
            session.delegate = self
        }
        if session.activationState != .activated {
            session.activate()
        } else {
            flushPendingTransfers(wakeCompanion: true)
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
            pendingCount = queue.listPending().count
            sendPendingItem(capture: queued.capture, audioURL: queued.audioURL)
            pingCompanionIfReachable()
            scheduleBackgroundRefreshIfNeeded()
            showToast("Saved · Syncing")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func flushPendingTransfers(wakeCompanion: Bool = true) {
        let items = queue.listPending()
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

    func scheduleBackgroundRefreshIfNeeded() {
        let count = queue.listPending().count
        pendingCount = count
        guard count > 0 else { return }
        let preferredDate = Date().addingTimeInterval(5 * 60)
        WKApplication.shared().scheduleBackgroundRefresh(withPreferredDate: preferredDate, userInfo: nil) { error in
            if let error {
                Logger(subsystem: "com.hanifcarroll.jot", category: "WatchSync")
                    .error("scheduleBackgroundRefresh failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func handleBackgroundRefresh() async {
        logger.notice("watchOS background refresh running pending=\(self.queue.listPending().count)")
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
        session.sendMessage(
            ["type": "wake_sync"],
            replyHandler: { _ in },
            errorHandler: { error in
                Logger(subsystem: "com.hanifcarroll.jot", category: "WatchSync")
                    .notice("wake_sync ping failed: \(error.localizedDescription, privacy: .public)")
            }
        )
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

    private func decodeContext(activePromptJSON: String?, browseablePromptsJSON: String?) {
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
            self?.flushPendingTransfers(wakeCompanion: true)
            self?.completeConnectivityTasksIfReady()
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.logger.notice("Watch sessionReachabilityDidChange reachable=\(reachable)")
            if reachable {
                self.flushPendingTransfers(wakeCompanion: true)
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
        Task { @MainActor [weak self] in
            self?.decodeContext(activePromptJSON: activeJSON, browseablePromptsJSON: listJSON)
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
                self.pendingCount = self.queue.listPending().count
                self.logger.notice("Watch transferFile finished id=\(id.uuidString, privacy: .public) remaining=\(self.pendingCount)")
                self.scheduleBackgroundRefreshIfNeeded()
            }
            self.completeConnectivityTasksIfReady()
        }
    }
}
