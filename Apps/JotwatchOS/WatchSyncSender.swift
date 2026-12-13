import Foundation
import JotCore
import Observation
import WatchConnectivity

@MainActor
@Observable
final class WatchSyncSender: NSObject, WCSessionDelegate {
    private(set) var pendingCount: Int = 0
    private(set) var syncedPrompt: PromptItem?
    private(set) var lastSavedMessage: String?
    var errorMessage: String?

    let recorder = AudioRecorder()
    private let queue = WatchPendingQueue()
    private var toastClearTask: Task<Void, Never>?

    override init() {
        super.init()
        pendingCount = queue.listPending().count
        if WCSession.isSupported() {
            let session = WCSession.default
            session.delegate = self
            session.activate()
            decodePrompt(from: session.receivedApplicationContext)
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
            if prompt != nil {
                syncedPrompt = nil
            }
            pendingCount = queue.listPending().count
            sendPendingItem(capture: queued.capture, audioURL: queued.audioURL)
            showToast("Saved · Syncing")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func flushPendingTransfers() {
        let items = queue.listPending()
        pendingCount = items.count
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else {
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
    }

    private func sendPendingItem(capture: Capture, audioURL: URL) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else {
            return
        }
        guard let metadata = try? WatchTransferPayload(capture: capture).toTransferMetadata() else {
            return
        }
        WCSession.default.transferFile(audioURL, metadata: metadata)
    }

    private func decodePrompt(from context: [String: Any]) {
        guard let json = context["active_prompt_json"] as? String,
              let data = json.data(using: .utf8),
              let prompt = try? JotJSONCodec.decode(PromptItem.self, from: data) else {
            syncedPrompt = nil
            return
        }
        syncedPrompt = prompt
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
            self?.flushPendingTransfers()
        }
    }

    nonisolated func session(
        _ session: WCSession,
        didReceiveApplicationContext applicationContext: [String: Any]
    ) {
        let json = applicationContext["active_prompt_json"] as? String
        Task { @MainActor [weak self] in
            if let json {
                self?.decodePrompt(from: ["active_prompt_json": json])
            } else {
                self?.syncedPrompt = nil
            }
        }
    }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: Error?) {
        guard error == nil,
              let metadata = fileTransfer.file.metadata,
              let payload = try? WatchTransferPayload(transferMetadata: metadata) else {
            return
        }
        let id = payload.capture.id
        Task { @MainActor [weak self] in
            guard let self else { return }
            try? self.queue.markTransferred(id: id)
            self.pendingCount = self.queue.listPending().count
        }
    }
}
