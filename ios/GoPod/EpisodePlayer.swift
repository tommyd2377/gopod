import AVFoundation
import ImageIO
import MediaPlayer
import SwiftUI
import UIKit

struct PodcastEpisode: Codable, Hashable, Identifiable {
    var guid: String
    var title: String
    var audioUrl: String
    var description: String?
    var pubDate: String?
    var duration: String?
    var imageUrl: String?
    var episodeUrl: String?
    var audioType: String?
    var feedUrl: String?
    var showTitle: String?
    var showImageUrl: String?

    var id: String { guid.isEmpty ? audioUrl : guid }
}

@MainActor
final class EpisodePlayer: ObservableObject {
    private static let maximumPosition = 315_576_000.0
    @Published private(set) var episode: PodcastEpisode?
    @Published private(set) var isPlaying = false
    @Published private(set) var position: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var errorMessage: String?

    private let library: PodcastLibrary
    private let player = AVPlayer()
    private var timeObserver: Any?
    private var playerObservation: NSKeyValueObservation?
    private var itemObservation: NSKeyValueObservation?
    private var durationObservation: NSKeyValueObservation?
    private var notificationObservers: [NSObjectProtocol] = []
    private var commandTargets: [(MPRemoteCommand, Any)] = []
    private var artworkTask: Task<Void, Never>?
    private var artwork: MPMediaItemArtwork?
    private var interruptedWhilePlaying = false
    private var wantsPlayback = false
    private var hasStartedPlayback = false
    private var pendingExplicitPlay = false
    private var completed = false
    private var streamFailed = false
    private var lastSavedSecond = -1
    private var restoringPosition = false
    private var isSeeking = false
    private var seekGeneration = 0
    private var itemGeneration = 0

    init(library: PodcastLibrary) {
        self.library = library
        player.automaticallyWaitsToMinimizeStalling = true
        observePlayer()
        configureRemoteCommands()
        observeAudioSession()
    }

    func play(_ episode: PodcastEpisode, from startPosition: Double) {
        guard let url = URL(string: episode.audioUrl),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host != nil else {
            errorMessage = "This episode has an invalid audio URL."
            return
        }

        if self.episode?.id == episode.id, self.episode?.audioUrl == episode.audioUrl,
           player.currentItem?.status != .failed, !streamFailed {
            self.episode = episode
            pendingExplicitPlay = true
            if completed { seek(to: 0) }
            startPlayback()
            return
        }

        refreshPosition()
        savePosition()
        let resumePosition = self.episode?.id == episode.id && !completed ? position : startPosition
        player.pause()
        itemGeneration += 1
        seekGeneration += 1
        let generation = itemGeneration
        isSeeking = false
        wantsPlayback = false
        interruptedWhilePlaying = false
        hasStartedPlayback = false
        completed = false
        streamFailed = false
        pendingExplicitPlay = true
        self.episode = episode
        position = resumePosition.isFinite ? min(Self.maximumPosition, max(0, resumePosition)) : 0
        duration = 0
        lastSavedSecond = -1
        restoringPosition = position > 0
        errorMessage = nil
        artworkTask?.cancel()
        artwork = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil

        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        observeItem(item, generation: generation)
        loadArtwork(for: episode, generation: generation)
        startPlayback()
    }

    func stop() {
        refreshPosition()
        savePosition()
        wantsPlayback = false
        interruptedWhilePlaying = false
        pendingExplicitPlay = false
        hasStartedPlayback = false
        isPlaying = false
        itemGeneration += 1
        seekGeneration += 1
        itemObservation = nil
        durationObservation = nil
        artworkTask?.cancel()
        artwork = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        episode = nil
        position = 0
        duration = 0
        restoringPosition = false
        isSeeking = false
        errorMessage = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func togglePlayback() {
        if wantsPlayback {
            pause()
        } else {
            pendingExplicitPlay = true
            if completed { seek(to: 0) }
            startPlayback()
        }
    }

    func seek(to seconds: Double) {
        guard episode != nil, seconds.isFinite else { return }
        let upperBound = duration > 0 ? min(duration, Self.maximumPosition) : Self.maximumPosition
        let target = max(0, min(seconds, upperBound))
        restoringPosition = false
        isSeeking = true
        seekGeneration += 1
        let generation = seekGeneration
        let item = player.currentItem
        position = target
        completed = false
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600)) { [weak self] finished in
            Task { @MainActor in
                guard let self, self.seekGeneration == generation, self.player.currentItem === item else { return }
                self.isSeeking = false
                guard finished else {
                    self.errorMessage = "Unable to move to that playback position."
                    self.wantsPlayback = false
                    self.isPlaying = false
                    self.streamFailed = true
                    self.updateNowPlaying()
                    return
                }
                self.refreshPosition()
                self.savePosition()
                if self.wantsPlayback { self.player.play() }
                self.updateNowPlaying()
            }
        }
        savePosition()
        updateNowPlaying()
    }

    func skip(by seconds: Double) {
        refreshPosition()
        seek(to: position + seconds)
    }

    func saveCurrentProgress() {
        refreshPosition()
        savePosition()
    }

    private func startPlayback() {
        guard let episode else { return }
        if player.currentItem?.status == .failed || streamFailed {
            play(episode, from: position)
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
            errorMessage = nil
            wantsPlayback = true
            hasStartedPlayback = true
            isPlaying = true
            if !restoringPosition && !isSeeking { player.play() }
            if player.timeControlStatus == .playing, pendingExplicitPlay {
                pendingExplicitPlay = false
                library.markResumed(episode)
            }
            updateNowPlaying()
        } catch {
            wantsPlayback = false
            isPlaying = false
            errorMessage = "Unable to start audio playback."
        }
    }

    private func pause() {
        wantsPlayback = false
        interruptedWhilePlaying = false
        player.pause()
        isPlaying = false
        refreshPosition()
        savePosition()
        updateNowPlaying()
    }

    private func observePlayer() {
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 1, preferredTimescale: 600), queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.episode != nil, !self.restoringPosition, !self.isSeeking else { return }
                self.refreshPosition()
                let second = Int(self.position)
                if second / 10 != self.lastSavedSecond / 10 { self.savePosition() }
            }
        }
        playerObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            Task { @MainActor in
                guard let self, self.episode != nil else { return }
                self.isPlaying = self.restoringPosition || self.isSeeking
                    ? self.wantsPlayback : player.timeControlStatus != .paused
                if player.timeControlStatus == .playing, self.pendingExplicitPlay, let episode = self.episode {
                    self.pendingExplicitPlay = false
                    self.library.markResumed(episode)
                }
                self.refreshPosition()
                self.updateNowPlaying()
            }
        }
        notificationObservers.append(NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshPosition()
                self?.savePosition()
            }
        })
    }

    private func observeItem(_ item: AVPlayerItem, generation: Int) {
        durationObservation = item.observe(\.duration, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor in
                guard let self, self.itemGeneration == generation, self.player.currentItem === item else { return }
                let seconds = item.duration.seconds
                if seconds.isFinite && seconds > 0 {
                    self.duration = min(seconds, Self.maximumPosition)
                    self.updateNowPlaying()
                }
            }
        }
        itemObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor in
                guard let self, self.itemGeneration == generation, self.player.currentItem === item else { return }
                if item.status == .failed {
                    self.errorMessage = "Unable to play this episode. Tap Play to try again."
                    self.streamFailed = true
                    self.wantsPlayback = false
                    self.isPlaying = false
                    self.savePosition()
                }
                let seconds = item.duration.seconds
                if seconds.isFinite && seconds > 0 { self.duration = min(seconds, Self.maximumPosition) }
                if item.status == .readyToPlay && self.restoringPosition {
                    let target = self.duration > 0 && self.position >= self.duration ? 0 : self.position
                    self.seek(to: target)
                }
                self.updateNowPlaying()
            }
        }
    }

    private func observeAudioSession() {
        let center = NotificationCenter.default
        notificationObservers.append(center.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main
        ) { [weak self] notification in
            guard let item = notification.object as? AVPlayerItem else { return }
            Task { @MainActor in
                guard let self, self.player.currentItem === item else { return }
                self.wantsPlayback = false
                self.interruptedWhilePlaying = false
                self.isPlaying = false
                self.refreshPosition()
                self.completed = true
                self.savePosition()
                self.updateNowPlaying()
            }
        })
        notificationObservers.append(center.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime, object: nil, queue: .main
        ) { [weak self] notification in
            guard let item = notification.object as? AVPlayerItem else { return }
            Task { @MainActor in
                guard let self, self.player.currentItem === item else { return }
                self.refreshPosition()
                self.savePosition()
                self.wantsPlayback = false
                self.isPlaying = false
                self.streamFailed = true
                self.errorMessage = "Playback stopped. Tap Play to try again."
                self.updateNowPlaying()
            }
        })
        notificationObservers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance(), queue: .main
        ) { [weak self] notification in
            guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            let options = AVAudioSession.InterruptionOptions(
                rawValue: notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            )
            Task { @MainActor in
                guard let self else { return }
                if type == .began {
                    let wasPlaying = self.wantsPlayback
                    self.pause()
                    self.interruptedWhilePlaying = wasPlaying
                } else if type == .ended {
                    let shouldResume = self.interruptedWhilePlaying && options.contains(.shouldResume)
                    self.interruptedWhilePlaying = false
                    if shouldResume { self.startPlayback() }
                }
            }
        })
        notificationObservers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: AVAudioSession.sharedInstance(), queue: .main
        ) { [weak self] notification in
            guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            Task { @MainActor in self?.pause() }
        })
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.skipForwardCommand.isEnabled = true
        center.skipBackwardCommand.isEnabled = true
        center.changePlaybackPositionCommand.isEnabled = true
        center.skipForwardCommand.preferredIntervals = [30]
        center.skipBackwardCommand.preferredIntervals = [30]

        commandTargets.append((center.playCommand, center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.pendingExplicitPlay = true
                if self.completed { self.seek(to: 0) }
                self.startPlayback()
            }
            return .success
        }))
        commandTargets.append((center.pauseCommand, center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }))
        commandTargets.append((center.togglePlayPauseCommand, center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayback() }
            return .success
        }))
        commandTargets.append((center.skipForwardCommand, center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(by: 30) }
            return .success
        }))
        commandTargets.append((center.skipBackwardCommand, center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(by: -30) }
            return .success
        }))
        commandTargets.append((center.changePlaybackPositionCommand, center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let seconds = event.positionTime
            Task { @MainActor in self?.seek(to: seconds) }
            return .success
        }))
    }

    private func loadArtwork(for episode: PodcastEpisode, generation: Int) {
        guard let address = episode.imageUrl ?? episode.showImageUrl, let url = URL(string: address),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host != nil else { return }
        artworkTask = Task.detached(priority: .utility) { [weak self] in
            do {
                let limit = 2_000_000
                var request = URLRequest(url: url)
                request.timeoutInterval = 20
                let (bytes, response) = try await URLSession.shared.bytes(for: request)
                guard let response = response as? HTTPURLResponse,
                      (200..<300).contains(response.statusCode),
                      response.expectedContentLength <= Int64(limit) else {
                    bytes.task.cancel()
                    return
                }
                var data = Data()
                if response.expectedContentLength > 0 {
                    data.reserveCapacity(Int(response.expectedContentLength))
                }
                for try await byte in bytes {
                    if Task.isCancelled || data.count >= limit {
                        bytes.task.cancel()
                        return
                    }
                    data.append(byte)
                }
                let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
                guard !Task.isCancelled,
                      let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return }
                let options = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: 512,
                ] as CFDictionary
                guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
                      !Task.isCancelled else { return }
                let image = UIImage(cgImage: thumbnail)
                await MainActor.run { [weak self] in
                    guard let self, self.itemGeneration == generation else { return }
                    self.artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
                    self.updateNowPlaying()
                }
            } catch {
                // Artwork is optional; playback remains available if its image cannot load.
            }
        }
    }

    private func updateNowPlaying() {
        guard hasStartedPlayback, let episode else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: episode.title,
            MPMediaItemPropertyArtist: episode.showTitle ?? "GoPod",
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: player.rate,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func savePosition() {
        guard let episode, position.isFinite else { return }
        library.recordPlayback(episode, position: position, duration: duration, completed: completed)
        lastSavedSecond = Int(position)
    }

    private func refreshPosition() {
        guard !restoringPosition, !isSeeking else { return }
        let seconds = player.currentTime().seconds
        if seconds.isFinite { position = min(Self.maximumPosition, max(0, seconds)) }
    }

    deinit {
        artworkTask?.cancel()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        for observer in notificationObservers { NotificationCenter.default.removeObserver(observer) }
        for (command, target) in commandTargets { command.removeTarget(target) }
    }
}
