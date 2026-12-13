import AVFoundation
import Foundation
import Observation

@MainActor
@Observable
public final class AudioPlayer: NSObject, AVAudioPlayerDelegate {
    public private(set) var playingCaptureID: UUID?
    public private(set) var isPlaying: Bool = false
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var duration: TimeInterval = 0

    private var player: AVAudioPlayer?
    private var progressTimer: Timer?

    public override init() {
        super.init()
    }

    public func togglePlayback(captureID: UUID, url: URL) throws {
        if playingCaptureID == captureID, let player {
            if player.isPlaying {
                player.pause()
                isPlaying = false
                stopProgressTimer()
            } else {
                if player.play() {
                    isPlaying = true
                    startProgressTimer()
                }
            }
            return
        }

        stop()

        #if os(iOS) || os(watchOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio)
        try session.setActive(true)
        #endif

        let newPlayer = try AVAudioPlayer(contentsOf: url)
        newPlayer.delegate = self
        newPlayer.prepareToPlay()
        guard newPlayer.play() else {
            return
        }

        player = newPlayer
        playingCaptureID = captureID
        duration = newPlayer.duration
        currentTime = 0
        isPlaying = true
        startProgressTimer()
    }

    public func stop() {
        stopProgressTimer()
        player?.stop()
        player = nil
        playingCaptureID = nil
        isPlaying = false
        currentTime = 0
        duration = 0
    }

    nonisolated public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.stop()
        }
    }

    private func startProgressTimer() {
        stopProgressTimer()
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let player = self.player else { return }
                self.currentTime = player.currentTime
                self.isPlaying = player.isPlaying
            }
        }
    }

    private func stopProgressTimer() {
        progressTimer?.invalidate()
        progressTimer = nil
    }
}
