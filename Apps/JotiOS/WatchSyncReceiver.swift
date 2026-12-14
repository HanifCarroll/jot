import Foundation
import JotCore
import WatchConnectivity

@MainActor
final class WatchSyncReceiver: NSObject, WCSessionDelegate {
    private weak var model: JotAppModel?

    init(model: JotAppModel) {
        self.model = model
        super.init()
        if WCSession.isSupported() {
            let session = WCSession.default
            session.delegate = self
            session.activate()
        }
    }

    func syncPromptsToWatch(activePrompt: PromptItem?, browseablePrompts: [PromptItem]) {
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
        let limited = Array(browseablePrompts.prefix(15))
        if let data = try? JotJSONCodec.encode(limited),
           let json = String(data: data, encoding: .utf8) {
            context["browseable_prompts_json"] = json
        }
        try? session.updateApplicationContext(context)
    }

    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        guard activationState == .activated else { return }
        Task { @MainActor [weak self] in
            guard let self, let model = self.model else { return }
            self.syncPromptsToWatch(
                activePrompt: model.activePromptSlot?.prompt,
                browseablePrompts: model.browseablePrompts
            )
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        // Copy the received file before returning because WatchConnectivity deletes file.fileURL afterward.
        let metadata = file.metadata ?? [:]
        guard let payload = try? WatchTransferPayload(transferMetadata: metadata) else {
            return
        }
        let tempCopy = FileManager.default.temporaryDirectory
            .appendingPathComponent("watch-rx-\(payload.capture.id.uuidString)")
            .appendingPathExtension("m4a")
        do {
            if FileManager.default.fileExists(atPath: tempCopy.path) {
                try FileManager.default.removeItem(at: tempCopy)
            }
            try FileManager.default.copyItem(at: file.fileURL, to: tempCopy)
        } catch {
            return
        }

        let capture = payload.capture
        Task { @MainActor [weak self] in
            self?.model?.importWatchCapture(capture, tempAudioURL: tempCopy)
        }
    }
}
