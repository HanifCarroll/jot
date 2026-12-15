#if os(iOS)
import ActivityKit
import AVFoundation
import Foundation
import os
import UIKit
import WidgetKit

public enum JotBackgroundRecordingError: Error, LocalizedError {
    case executedInWidgetExtension

    public var errorDescription: String? {
        switch self {
        case .executedInWidgetExtension:
            return "Background recording cannot run inside the widget extension process."
        }
    }
}

@MainActor
public final class JotBackgroundRecordingController {
    public static let shared = JotBackgroundRecordingController()

    public let recorder = AudioRecorder()

    public var onWillStartUnpromptedRecording: (@MainActor () -> Void)?
    public var onResolveActivePrompt: (@MainActor () -> (prompt: PromptItem?, slotID: String?))?
    public var onDidSaveCapture: (@MainActor (_ capture: Capture, _ slotID: String?) async -> Void)?
    public var onError: (@MainActor (_ message: String) -> Void)?

    private let logger = Logger(subsystem: "com.hanifcarroll.jot", category: "LockScreenRecording")

    private init() {}

    public func startRecording(promptText: String?, requireLiveActivity: Bool) async throws {
        let ext = Bundle.main.bundleURL.pathExtension
        let bundleID = Bundle.main.bundleIdentifier ?? "unknown"
        let activitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
        let permission = AVAudioApplication.shared.recordPermission.rawValue
        let stateBefore = recorder.state.rawValue
        let protectedData = UIApplication.shared.isProtectedDataAvailable
        let appState = UIApplication.shared.applicationState.rawValue
        trace("startRecording enter bundle=\(bundleID) ext=\(ext) activitiesEnabled=\(activitiesEnabled) micPerm=\(permission) stateBefore=\(stateBefore) requireLA=\(requireLiveActivity) protectedData=\(protectedData) appState=\(appState)")

        guard ext != "appex" else {
            trace("ERROR running in appex")
            throw JotBackgroundRecordingError.executedInWidgetExtension
        }

        do {
            try await RecordingLiveActivityManager.shared.start(promptText: promptText, startedAt: Date())
            trace("LiveActivity started")
        } catch {
            let nsErr = error as NSError
            trace("LiveActivity start failed domain=\(nsErr.domain) code=\(nsErr.code) msg=\(error.localizedDescription)")
            if requireLiveActivity {
                logger.error("Live Activity failed to start: \(error.localizedDescription, privacy: .public)")
            }
        }

        let activePrompt: (prompt: PromptItem?, slotID: String?) = promptText != nil
            ? (onResolveActivePrompt?() ?? (nil, nil))
            : (nil, nil)

        do {
            try await recorder.startRecording(
                allowMixingWithOthers: requireLiveActivity,
                prompt: activePrompt.prompt,
                promptSlotID: activePrompt.slotID
            )
            let session = AVAudioSession.sharedInstance()
            let inputs = session.currentRoute.inputs.map(\.portType.rawValue).joined(separator: ",")
            trace("AudioRecorder started stateAfter=\(recorder.state.rawValue) \(recorder.lastStartDiagnostics) inputs=\(inputs) otherAudio=\(session.isOtherAudioPlaying) inputAvail=\(session.isInputAvailable) cat=\(session.category.rawValue)")
        } catch {
            let nsErr = error as NSError
            let session = AVAudioSession.sharedInstance()
            let inputs = session.currentRoute.inputs.map(\.portType.rawValue).joined(separator: ",")
            let protectedDataAfter = UIApplication.shared.isProtectedDataAvailable
            let appStateAfter = UIApplication.shared.applicationState.rawValue
            trace("AudioRecorder start failed domain=\(nsErr.domain) code=\(nsErr.code) msg=\(error.localizedDescription) \(recorder.lastStartDiagnostics) inputs=\(inputs) protectedData=\(protectedDataAfter) appState=\(appStateAfter) otherAudio=\(session.isOtherAudioPlaying) inputAvail=\(session.isInputAvailable) cat=\(session.category.rawValue)")
            await RecordingLiveActivityManager.shared.end()
            reloadWidgetsAndControls()
            if !requireLiveActivity {
                onError?(error.localizedDescription)
            }
            throw error
        }

        reloadWidgetsAndControls()
    }

    public func pauseRecording() {
        recorder.pauseRecording()
        let elapsed = recorder.elapsedSeconds
        trace("pauseRecording state=\(recorder.state.rawValue) elapsed=\(elapsed)")
        Task {
            await RecordingLiveActivityManager.shared.update(
                isPaused: true,
                startedAt: Date(),
                accumulatedSeconds: elapsed
            )
            reloadWidgetsAndControls()
        }
    }

    public func resumeRecording() {
        recorder.resumeRecording()
        let elapsed = recorder.elapsedSeconds
        trace("resumeRecording state=\(recorder.state.rawValue) elapsed=\(elapsed)")
        Task {
            await RecordingLiveActivityManager.shared.update(
                isPaused: false,
                startedAt: Date().addingTimeInterval(-elapsed),
                accumulatedSeconds: elapsed
            )
            reloadWidgetsAndControls()
        }
    }

    public func togglePauseRecording() {
        if recorder.state == .recording {
            pauseRecording()
        } else if recorder.state == .paused {
            resumeRecording()
        }
    }

    public func discardRecording() {
        recorder.discardRecording()
        trace("discardRecording state=\(recorder.state.rawValue)")
        Task {
            await RecordingLiveActivityManager.shared.end()
            reloadWidgetsAndControls()
        }
    }

    public func stopAndSave(prompt: PromptItem? = nil, slotID: String? = nil) async {
        let resolvedPrompt: (prompt: PromptItem?, slotID: String?) = {
            if prompt != nil || slotID != nil {
                return (prompt, slotID)
            }
            return onResolveActivePrompt?() ?? (nil, nil)
        }()

        do {
            let result = try recorder.stopRecording()
            defer {
                try? FileManager.default.removeItem(at: result.url)
            }
            await RecordingLiveActivityManager.shared.end()
            reloadWidgetsAndControls()

            let tempAudioURL = result.url
            let duration = result.duration
            let promptToSave = resolvedPrompt.prompt
            let saved = try await Task.detached(priority: .userInitiated) {
                let location = try ContainerLocator.resolveContainer()
                let store = CaptureStore(rootURL: location.rootURL)
                return try store.saveVoiceCapture(
                    tempAudioURL: tempAudioURL,
                    durationSeconds: duration,
                    prompt: promptToSave
                )
            }.value

            trace("stopAndSave saved id=\(saved.id.uuidString) duration=\(duration)")
            if let onDidSaveCapture {
                await onDidSaveCapture(saved, resolvedPrompt.slotID)
            }
        } catch {
            await RecordingLiveActivityManager.shared.end()
            reloadWidgetsAndControls()
            let nsErr = error as NSError
            trace("stopAndSave failed domain=\(nsErr.domain) code=\(nsErr.code) msg=\(error.localizedDescription)")
            onError?(error.localizedDescription)
        }
    }

    public func toggleBackgroundRecording() async throws {
        trace("toggleBackgroundRecording state=\(recorder.state.rawValue)")
        if recorder.state == .idle {
            onWillStartUnpromptedRecording?()
            try await startRecording(promptText: nil, requireLiveActivity: true)
        } else {
            await stopAndSave()
        }
    }

    private func reloadWidgetsAndControls() {
        WidgetCenter.shared.reloadTimelines(ofKind: "JotLockScreenWidget")
        ControlCenter.shared.reloadControls(ofKind: "JotVoiceControlWidget")
    }

    private func trace(_ message: String) {
        logger.notice("\(message, privacy: .public)")
        let logURL = FileManager.default.temporaryDirectory.appendingPathComponent("jot-last-intent-trace.log")
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let line = "[\(timestamp)] \(message)\n"
        if let existing = try? String(contentsOf: logURL, encoding: .utf8) {
            let combined = (existing + line).split(separator: "\n", omittingEmptySubsequences: false).suffix(60).joined(separator: "\n")
            try? combined.write(to: logURL, atomically: true, encoding: .utf8)
        } else {
            try? line.write(to: logURL, atomically: true, encoding: .utf8)
        }
    }
}
#endif
