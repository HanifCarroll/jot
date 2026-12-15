import Foundation
import JotCore
import os
import UIKit
import WatchConnectivity

@MainActor
final class WatchSyncReceiver: NSObject, WCSessionDelegate {
    static let shared = WatchSyncReceiver()

    private let logger = Logger(subsystem: "com.hanifcarroll.jot", category: "WatchSync")
    private weak var model: JotAppModel?
    private var isProcessingInbox = false
    private var wakeBackgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var wakeEndTask: Task<Void, Never>?

    private init(model: JotAppModel = .shared) {
        self.model = model
        super.init()
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        if session.delegate !== self {
            session.delegate = self
        }
        if session.activationState != .activated {
            session.activate()
        }
        Task { @MainActor [weak self] in
            await self?.processStagedInbox()
        }
    }

    func syncToWatch(
        activePrompt: PromptItem?,
        browseablePrompts: [PromptItem],
        records: [CaptureRecord],
        hasLoadedRecords: Bool = true
    ) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated,
              session.isPaired,
              session.isWatchAppInstalled else {
            return
        }

        var context: [String: Any] = [:]
        if let activePrompt,
           let data = try? JotJSONCodec.encode(activePrompt),
           let json = String(data: data, encoding: .utf8) {
            context["active_prompt_json"] = json
        }

        let limitedPrompts = Array(browseablePrompts.prefix(15))
        if let data = try? JotJSONCodec.encode(limitedPrompts),
           let json = String(data: data, encoding: .utf8) {
            context["browseable_prompts_json"] = json
        }

        var historyEntries = Array(records.prefix(25)).map(WatchHistoryEntry.init(record:))
        while !historyEntries.isEmpty,
              let data = try? JotJSONCodec.encode(historyEntries) {
            if data.count <= 180_000 || historyEntries.count == 1 {
                if let json = String(data: data, encoding: .utf8) {
                    context["history_json"] = json
                }
                break
            }
            historyEntries.removeLast()
        }

        if historyEntries.isEmpty, hasLoadedRecords {
            context["history_json"] = "[]"
        }

        do {
            try session.updateApplicationContext(context)
        } catch {
            logger.error("Failed updating Watch applicationContext: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func beginWakeWindow() {
        wakeEndTask?.cancel()
        if wakeBackgroundTask == .invalid {
            wakeBackgroundTask = UIApplication.shared.beginBackgroundTask(withName: "JotWatchSyncWake") { [weak self] in
                Task { @MainActor [weak self] in
                    self?.endWakeWindow()
                }
            }
        }
        wakeEndTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(25))
            guard !Task.isCancelled else { return }
            self?.endWakeWindow()
        }
    }

    private func endWakeWindow() {
        wakeEndTask?.cancel()
        wakeEndTask = nil
        if wakeBackgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(wakeBackgroundTask)
            wakeBackgroundTask = .invalid
        }
    }

    private func processStagedInbox() async {
        guard !isProcessingInbox else { return }
        isProcessingInbox = true
        defer { isProcessingInbox = false }

        let taskID = UIApplication.shared.beginBackgroundTask(withName: "JotWatchFileImport") { }
        defer {
            if taskID != .invalid {
                UIApplication.shared.endBackgroundTask(taskID)
            }
        }

        let targetModel = model ?? JotAppModel.shared
        let inboxURL = Self.watchInboxDirectory()
        let fm = FileManager.default
        guard fm.fileExists(atPath: inboxURL.path),
              let urls = try? fm.contentsOfDirectory(
                  at: inboxURL,
                  includingPropertiesForKeys: nil,
                  options: [.skipsHiddenFiles]
              ) else {
            return
        }

        let jsonURLs = urls.filter { $0.pathExtension.lowercased() == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        var importedAny = false
        for jsonURL in jsonURLs {
            guard let data = try? Data(contentsOf: jsonURL),
                  let capture = try? JotJSONCodec.decodeCapture(from: data) else {
                continue
            }
            let audioURL = inboxURL.appendingPathComponent("\(capture.id.uuidString).m4a")
            guard fm.fileExists(atPath: audioURL.path) else {
                try? fm.removeItem(at: jsonURL)
                continue
            }
            do {
                try await targetModel.importWatchCaptureAsync(capture, tempAudioURL: audioURL)
                try? fm.removeItem(at: audioURL)
                try? fm.removeItem(at: jsonURL)
                importedAny = true
                logger.notice("Imported Watch capture id=\(capture.id.uuidString, privacy: .public)")
            } catch {
                logger.error("Failed importing Watch capture id=\(capture.id.uuidString, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }

        if importedAny {
            syncToWatch(
                activePrompt: nil,
                browseablePrompts: targetModel.browseablePrompts,
                records: targetModel.records,
                hasLoadedRecords: targetModel.hasCompletedInitialLoad || !targetModel.records.isEmpty
            )
        }
    }

    nonisolated private static func watchInboxDirectory(fileManager: FileManager = .default) -> URL {
        let appSupport = (try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fileManager.temporaryDirectory
        return appSupport
            .appendingPathComponent("Jot", isDirectory: true)
            .appendingPathComponent("watch_inbox", isDirectory: true)
    }

    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        logger.notice("iOS WCSession activation=\(activationState.rawValue) hasContentPending=\(session.hasContentPending)")
        guard activationState == .activated else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let targetModel = self.model ?? JotAppModel.shared
            self.syncToWatch(
                activePrompt: nil,
                browseablePrompts: targetModel.browseablePrompts,
                records: targetModel.records,
                hasLoadedRecords: targetModel.hasCompletedInitialLoad || !targetModel.records.isEmpty
            )
            await self.processStagedInbox()
            await targetModel.refreshAsync()
            self.syncToWatch(
                activePrompt: nil,
                browseablePrompts: targetModel.browseablePrompts,
                records: targetModel.records,
                hasLoadedRecords: targetModel.hasCompletedInitialLoad || !targetModel.records.isEmpty
            )
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        let type = message["type"] as? String ?? ""
        logger.notice("Received Watch message type=\(type, privacy: .public)")
        replyHandler(["ok": true])
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.beginWakeWindow()
            let targetModel = self.model ?? JotAppModel.shared
            if type == "wake_sync" || type == "request_sync" {
                await self.processStagedInbox()
                await targetModel.refreshAsync()
                self.syncToWatch(
                    activePrompt: nil,
                    browseablePrompts: targetModel.browseablePrompts,
                    records: targetModel.records,
                    hasLoadedRecords: targetModel.hasCompletedInitialLoad || !targetModel.records.isEmpty
                )
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        let metadata = file.metadata ?? [:]
        guard let payload = try? WatchTransferPayload(transferMetadata: metadata) else {
            return
        }
        let fm = FileManager.default
        let inboxURL = Self.watchInboxDirectory(fileManager: fm)
        do {
            try fm.createDirectory(at: inboxURL, withIntermediateDirectories: true)
            let stagedAudioURL = inboxURL.appendingPathComponent("\(payload.capture.id.uuidString).m4a")
            let stagedJSONURL = inboxURL.appendingPathComponent("\(payload.capture.id.uuidString).json")
            if fm.fileExists(atPath: stagedAudioURL.path) {
                try fm.removeItem(at: stagedAudioURL)
            }
            try fm.copyItem(at: file.fileURL, to: stagedAudioURL)
            let jsonData = try JotJSONCodec.encodeCapture(payload.capture)
            try jsonData.write(to: stagedJSONURL, options: [.atomic])
            logger.notice("Staged Watch file id=\(payload.capture.id.uuidString, privacy: .public)")
        } catch {
            logger.error("Failed staging Watch file: \(error.localizedDescription, privacy: .public)")
            return
        }

        Task { @MainActor [weak self] in
            await self?.processStagedInbox()
        }
    }
}
