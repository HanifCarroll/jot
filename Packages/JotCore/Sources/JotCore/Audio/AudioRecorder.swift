import AVFoundation
import Foundation
import Observation

public enum RecorderState: String, Equatable, Sendable {
    case idle
    case recording
    case paused
}

public enum AudioRecorderError: Error, LocalizedError {
    case permissionDenied
    case failedToStart
    case noActiveRecording

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Microphone access is required to record voice entries."
        case .failedToStart:
            return "Unable to start audio recording."
        case .noActiveRecording:
            return "No active recording to stop."
        }
    }
}

@MainActor
@Observable
public final class AudioRecorder: NSObject, AVAudioRecorderDelegate {
    public private(set) var state: RecorderState = .idle
    public private(set) var elapsedSeconds: TimeInterval = 0
    public private(set) var normalizedPower: Float = 0
    public private(set) var lastStartDiagnostics: String = ""

    private var recorder: AVAudioRecorder?
    private var currentFileURL: URL?

    public var activeRecordingURL: URL? {
        currentFileURL
    }
    private var meterTimer: Timer?
    private var activeSegmentStart: Date?
    private var accumulatedDuration: TimeInterval = 0

    public override init() {
        super.init()
    }

    public func requestPermission() async -> Bool {
        #if os(iOS) || os(watchOS)
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            return await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        @unknown default:
            return false
        }
        #elseif os(macOS)
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio)
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
        #else
        return false
        #endif
    }

    public func startRecording(
        allowMixingWithOthers: Bool = false,
        prompt: PromptItem? = nil,
        promptSlotID: String? = nil
    ) async throws {
        let granted = await requestPermission()
        guard granted else {
            throw AudioRecorderError.permissionDenied
        }

        if recorder != nil || state != .idle {
            stopAndCleanupRecorder()
        }

        lastStartDiagnostics = ""
        let recordingID = UUID()
        let recordingDir = AudioRecordingStorage.activeRecordingsDirectory()
        let tempURL = recordingDir
            .appendingPathComponent("jot-rec-\(recordingID.uuidString)")
            .appendingPathExtension("caf")
        let metadataURL = AudioRecordingStorage.metadataURL(forAudioURL: tempURL)

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 24_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]

        let newRecorder: AVAudioRecorder
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        let hasBluetoothHFP = session.availableInputs?.contains { $0.portType == .bluetoothHFP } ?? false
        var baseOptions: AVAudioSession.CategoryOptions = [.defaultToSpeaker]
        if hasBluetoothHFP {
            baseOptions.insert(.allowBluetoothHFP)
        }

        let retryDelaysMs = [150, 300, 500]
        var attempts = 0
        var prepared = false
        var started = false
        var finalRecorder: AVAudioRecorder?

        for attempt in 1...4 {
            attempts = attempt
            if attempt > 1 {
                let delayMs = retryDelaysMs[attempt - 2]
                try await Task.sleep(for: .milliseconds(delayMs))
            }

            if attempt == 1 {
                if allowMixingWithOthers {
                    try session.setCategory(.playAndRecord, mode: .default, options: baseOptions.union(.mixWithOthers))
                    try session.setActive(true)
                } else {
                    do {
                        try session.setCategory(.playAndRecord, mode: .default, options: baseOptions)
                        try session.setActive(true)
                    } catch {
                        let nsError = error as NSError
                        guard nsError.domain == NSOSStatusErrorDomain,
                              nsError.code == AVAudioSession.ErrorCode.cannotInterruptOthers.rawValue else {
                            throw error
                        }
                        try session.setCategory(.playAndRecord, mode: .default, options: baseOptions.union(.mixWithOthers))
                        try session.setActive(true)
                    }
                }
            } else {
                try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
                if session.currentRoute.inputs.isEmpty,
                   let builtIn = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
                    try? session.setPreferredInput(builtIn)
                }
                try session.setActive(true)
            }

            let candidate = try AVAudioRecorder(url: tempURL, settings: settings)
            candidate.delegate = self
            candidate.isMeteringEnabled = true

            prepared = candidate.prepareToRecord()
            started = prepared && candidate.record()
            if started {
                finalRecorder = candidate
                break
            }
            candidate.stop()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }

        lastStartDiagnostics = "attempts=\(attempts) prepared=\(prepared) started=\(started) btHFP=\(hasBluetoothHFP)"
        guard let activeRecorder = finalRecorder else {
            try? FileManager.default.removeItem(at: tempURL)
            try? FileManager.default.removeItem(at: metadataURL)
            deactivateSessionIfNeeded()
            throw AudioRecorderError.failedToStart
        }
        newRecorder = activeRecorder
        #else
        #if os(watchOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .spokenAudio)
        try session.setActive(true)
        #endif

        let candidate = try AVAudioRecorder(url: tempURL, settings: settings)
        candidate.delegate = self
        candidate.isMeteringEnabled = true

        let prepared = candidate.prepareToRecord()
        let started = prepared && candidate.record()
        lastStartDiagnostics = "prepared=\(prepared) started=\(started)"

        guard started else {
            try? FileManager.default.removeItem(at: tempURL)
            try? FileManager.default.removeItem(at: metadataURL)
            deactivateSessionIfNeeded()
            throw AudioRecorderError.failedToStart
        }
        newRecorder = candidate
        #endif

        let startedAt = Date()
        let timeZone = TimeZone.current
        let metadata = ActiveRecordingMetadata(
            id: recordingID,
            audioFilename: tempURL.lastPathComponent,
            startedAt: startedAt,
            device: DeviceContext.currentDeviceName(),
            timezone: timeZone.identifier,
            prompt: prompt,
            promptSlotID: promptSlotID
        )
        if let metaData = try? JotJSONCodec.encode(metadata, timeZone: timeZone) {
            try? metaData.write(to: metadataURL, options: [.atomic])
        }

        recorder = newRecorder
        currentFileURL = tempURL
        accumulatedDuration = 0
        activeSegmentStart = startedAt
        elapsedSeconds = 0
        normalizedPower = 0
        state = .recording
        startMeterTimer()
    }

    public func pauseRecording() {
        guard state == .recording, let recorder else { return }
        recorder.pause()
        if let start = activeSegmentStart {
            accumulatedDuration += Date().timeIntervalSince(start)
            activeSegmentStart = nil
        }
        elapsedSeconds = accumulatedDuration
        normalizedPower = 0
        state = .paused
        stopMeterTimer()
    }

    public func resumeRecording() {
        guard state == .paused, let recorder else { return }
        if recorder.record() {
            activeSegmentStart = Date()
            state = .recording
            startMeterTimer()
        }
    }

    public func flushForTermination() {
        guard state != .idle else { return }
        stopMeterTimer()
        recorder?.stop()
    }

    public func stopRecording() throws -> (url: URL, duration: TimeInterval) {
        guard let recorder, let cafURL = currentFileURL, state != .idle else {
            throw AudioRecorderError.noActiveRecording
        }

        if state == .recording, let start = activeSegmentStart {
            accumulatedDuration += Date().timeIntervalSince(start)
        }
        let finalDuration = max(recorder.currentTime, accumulatedDuration)

        recorder.stop()
        stopMeterTimer()
        deactivateSessionIfNeeded()

        self.recorder = nil
        self.currentFileURL = nil
        self.activeSegmentStart = nil
        self.accumulatedDuration = 0
        self.elapsedSeconds = 0
        self.normalizedPower = 0
        self.state = .idle

        let m4aURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("jot-final-\(UUID().uuidString)")
            .appendingPathExtension("m4a")
        let finalizedDuration = try AudioFinalizer.finalizeCAFToM4A(from: cafURL, to: m4aURL)

        let fm = FileManager.default
        try? fm.removeItem(at: cafURL)
        try? fm.removeItem(at: AudioRecordingStorage.metadataURL(forAudioURL: cafURL))

        return (m4aURL, max(finalDuration, finalizedDuration))
    }

    public func discardRecording() {
        let url = currentFileURL
        stopAndCleanupRecorder()
        if let url {
            let fm = FileManager.default
            if fm.fileExists(atPath: url.path) {
                try? fm.removeItem(at: url)
            }
            let metaURL = AudioRecordingStorage.metadataURL(forAudioURL: url)
            if fm.fileExists(atPath: metaURL.path) {
                try? fm.removeItem(at: metaURL)
            }
        }
    }

    nonisolated public func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if !flag {
            Task { @MainActor [weak self] in
                self?.stopMeterTimer()
            }
        }
    }

    private func startMeterTimer() {
        stopMeterTimer()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateMeters()
            }
        }
    }

    private func stopMeterTimer() {
        meterTimer?.invalidate()
        meterTimer = nil
    }

    private func updateMeters() {
        guard let recorder, state == .recording else { return }
        recorder.updateMeters()
        let power = recorder.averagePower(forChannel: 0)
        // Map [-55 dB, -5 dB] into [0, 1] for responsive UI metering.
        let clamped = max(-55.0, min(-5.0, power))
        normalizedPower = (clamped + 55.0) / 50.0
        if let start = activeSegmentStart {
            elapsedSeconds = accumulatedDuration + Date().timeIntervalSince(start)
        }
    }

    private func stopAndCleanupRecorder() {
        stopMeterTimer()
        recorder?.stop()
        recorder = nil
        currentFileURL = nil
        activeSegmentStart = nil
        accumulatedDuration = 0
        elapsedSeconds = 0
        normalizedPower = 0
        state = .idle
        deactivateSessionIfNeeded()
    }

    private func deactivateSessionIfNeeded() {
        #if os(iOS) || os(watchOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }
}
