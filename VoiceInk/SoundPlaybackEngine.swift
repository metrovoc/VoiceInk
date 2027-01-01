import Foundation
@preconcurrency import AVFoundation
import os

final class SoundPlaybackEngine: @unchecked Sendable {
    static let volumeKey = "RecordingSoundVolume"

    static func playbackVolume(base: Float, gain: Float) -> Float {
        base * min(1, max(0, gain))
    }

    static let customSoundVolume: Float = 1.0

    private enum Sound {
        case start
        case stop
        case esc
    }

    private let queue = DispatchQueue(label: "com.metrovoc.voiceink.soundPlayback", qos: .userInitiated)
    private let logger = Logger(subsystem: "com.metrovoc.voiceink", category: "SoundPlaybackEngine")

    private var startSound: AVAudioPlayer?
    private var stopSound: AVAudioPlayer?
    private var escSound: AVAudioPlayer?
    private var customStartSound: AVAudioPlayer?
    private var customStopSound: AVAudioPlayer?

    func setup(
        defaultStartURL: URL?,
        defaultStopURL: URL?,
        defaultEscURL: URL?,
        customStartURL: URL?,
        customStopURL: URL?
    ) {
        queue.async { [weak self] in
            guard let self else { return }

            self.startSound = self.makePlayer(from: defaultStartURL)
            self.stopSound = self.makePlayer(from: defaultStopURL)
            self.escSound = self.makePlayer(from: defaultEscURL)
            self.reloadCustomSoundsOnQueue(startURL: customStartURL, stopURL: customStopURL)
        }
    }

    func reloadCustomSounds(startURL: URL?, stopURL: URL?) {
        queue.async { [weak self] in
            self?.reloadCustomSoundsOnQueue(startURL: startURL, stopURL: stopURL)
        }
    }

    func playStartSound() {
        play(.start)
    }

    func playStopSound() {
        play(.stop)
    }

    func playEscSound() {
        play(.esc)
    }

    private func reloadCustomSoundsOnQueue(startURL: URL?, stopURL: URL?) {
        if customStartSound?.isPlaying == true {
            customStartSound?.stop()
        }
        if customStopSound?.isPlaying == true {
            customStopSound?.stop()
        }

        customStartSound = makePlayer(from: startURL)
        customStopSound = makePlayer(from: stopURL)
    }

    private func play(_ sound: Sound) {
        queue.async { [weak self] in
            guard let self else { return }

            let player: AVAudioPlayer?
            let base: Float
            switch sound {
            case .start:
                player = self.customStartSound ?? self.startSound
                base = self.customStartSound == nil ? 0.4 : Self.customSoundVolume
            case .stop:
                player = self.customStopSound ?? self.stopSound
                base = self.customStopSound == nil ? 0.4 : Self.customSoundVolume
            case .esc:
                player = self.escSound
                base = 0.3
            }

            let gain = UserDefaults.standard.object(forKey: Self.volumeKey) as? NSNumber
            player?.volume = Self.playbackVolume(base: base, gain: gain?.floatValue ?? 1)
            player?.play()
        }
    }

    private func makePlayer(from url: URL?) -> AVAudioPlayer? {
        guard let url else { return nil }

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.prepareToPlay()
            return player
        } catch {
            logger.error("Failed to load sound: \(error, privacy: .public)")
            return nil
        }
    }
}
