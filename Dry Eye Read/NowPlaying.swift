//
//  NowPlaying.swift
//  Just Tell Me
//
//  Keeps reading with the screen locked or in another app, and puts Just Tell
//  Me in the Lock Screen and Control Center player, so it can be paused there
//  or with headphone buttons. A phone call or Siri pauses it.
//

import AVFoundation
import MediaPlayer

@MainActor
final class NowPlaying {
    private weak var model: ReaderModel?
    private var observers: [NSObjectProtocol] = []
    private var deactivation: Task<Void, Never>?

    init(model: ReaderModel) {
        self.model = model
        let commands = MPRemoteCommandCenter.shared()
        // MediaPlayer calls these on the main thread.
        commands.playCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.command { if $0.speech.state != .speaking { $0.playPause() } } ?? .commandFailed }
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.command { if $0.speech.state == .speaking { $0.playPause() } } ?? .commandFailed }
        }
        commands.togglePlayPauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.command { $0.playPause() } ?? .commandFailed }
        }
        commands.stopCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.command { $0.stop() } ?? .commandFailed }
        }
        for unused in [commands.nextTrackCommand, commands.previousTrackCommand, commands.skipForwardCommand,
                       commands.skipBackwardCommand, commands.changePlaybackPositionCommand, commands.seekForwardCommand,
                       commands.seekBackwardCommand] {
            unused.isEnabled = false
        }

        // A call, an alarm or Siri: pause, and leave it paused (they press Play when ready).
        observers.append(NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard raw.flatMap(AVAudioSession.InterruptionType.init) == .began else { return }
            MainActor.assumeIsolated {
                guard let model = self?.model, model.speech.state == .speaking else { return }
                model.playPause()
            }
        })
        // Headphones unplugged: pause instead of reading out loud in public.
        observers.append(NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            guard raw.flatMap(AVAudioSession.RouteChangeReason.init) == .oldDeviceUnavailable else { return }
            MainActor.assumeIsolated {
                guard let model = self?.model, model.speech.state == .speaking else { return }
                model.playPause()
            }
        })
    }

    private func command(_ action: (ReaderModel) -> Void) -> MPRemoteCommandHandlerStatus {
        guard let model else { return .commandFailed }
        guard model.hasReadingText else { return .noActionableNowPlayingItem }
        action(model)
        return .success
    }

    /// Spoken audio that plays with the ringer switch on silent (people chose to
    /// listen), lowers other apps' sound while reading, and keeps going in the background.
    static func activateAudio() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    func update(state: SpeechReader.State) {
        guard let model else { return }
        let center = MPNowPlayingInfoCenter.default()
        switch state {
        case .idle:
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            // Let other apps' sound come back up, unless reading starts again
            // right away (Loop starts over from the top; giving up the audio
            // in between would let iOS suspend the app on the Lock Screen).
            deactivation?.cancel()
            deactivation = Task { [weak self] in
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, self?.model?.speech.state == .idle else { return }
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        case .speaking, .paused:
            deactivation?.cancel()
            center.nowPlayingInfo = [
                MPMediaItemPropertyTitle: model.nowPlayingTitle,
                MPMediaItemPropertyArtist: "Just Tell Me",
                MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
                MPNowPlayingInfoPropertyPlaybackRate: state == .speaking ? 1.0 : 0.0,
            ]
            center.playbackState = state == .speaking ? .playing : .paused
        }
    }
}
