import Foundation
import AVFoundation
import MediaPlayer
import UIKit
import Combine

@MainActor
final class AudioPlayerEngine: ObservableObject {
    @Published var queue: [Track] = []
    @Published var currentIndex: Int = -1
    @Published var isPlaying: Bool = false
    @Published var isBuffering: Bool = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var isShuffleEnabled: Bool = false
    @Published var repeatMode: RepeatMode = .off
    @Published var isPlayerExpanded: Bool = false
    @Published var dominantColor: UIColor = UIColor(red: 0.14, green: 0.46, blue: 0.31, alpha: 1.0)
    @Published var currentLyrics: LyricsResult? = nil
    @Published var isLoadingLyrics: Bool = false
    @Published var sleepTimerRemainingSeconds: Int? = nil
    @Published var errorMessage: String? = nil
    @Published var activeDownloads: Set<String> = []

    var currentTrack: Track? {
        guard currentIndex >= 0 && currentIndex < queue.count else { return nil }
        return queue[currentIndex]
    }

    private let store: LocalStore
    private let player = AVPlayer()
    private var timeObserverToken: Any?
    private var endObserver: NSObjectProtocol?
    private var itemStatusObserver: NSKeyValueObservation?
    private var playbackStartedAt: Date?
    private var accumulatedSeconds: Double = 0
    private var recentSignatures: [String] = []
    private var sleepTimerTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?
    private var artTask: Task<Void, Never>?
    private var refillTask: Task<Void, Never>?
    private var cachedArtwork: UIImage?

    init(store: LocalStore) {
        self.store = store
        configureAudioSession()
        configureRemoteCommands()
        attachTimeObserver()
    }

    // MARK: - Playback Control

    func play(track: Track, in contextQueue: [Track]? = nil) {
        flushListeningEvent()
        errorMessage = nil

        if let contextQueue, !contextQueue.isEmpty {
            queue = contextQueue
            if let idx = queue.firstIndex(where: { $0.id == track.id }) {
                currentIndex = idx
            } else {
                queue.insert(track, at: 0)
                currentIndex = 0
            }
            store.archiveQueue(queue)
        } else if let existing = queue.firstIndex(where: { $0.id == track.id }) {
            currentIndex = existing
        } else {
            queue = [track]
            currentIndex = 0
        }

        store.upsertTrack(track)
        loadAndPlayCurrent()
    }

    func playNext(_ track: Track) {
        store.upsertTrack(track)
        guard !queue.isEmpty, currentIndex >= 0 else {
            play(track: track)
            return
        }
        let insertIndex = min(currentIndex + 1, queue.count)
        queue.insert(track, at: insertIndex)
    }

    func addToQueue(_ track: Track) {
        store.upsertTrack(track)
        if queue.isEmpty {
            play(track: track)
        } else {
            queue.append(track)
        }
    }

    func removeFromQueue(at index: Int) {
        guard queue.indices.contains(index) else { return }
        if index == currentIndex {
            let wasPlaying = isPlaying
            queue.remove(at: index)
            if queue.isEmpty {
                stop()
            } else {
                currentIndex = min(index, queue.count - 1)
                loadAndPlayCurrent(autoPlay: wasPlaying)
            }
        } else {
            queue.remove(at: index)
            if index < currentIndex { currentIndex -= 1 }
        }
    }

    func moveQueueItem(from source: IndexSet, to destination: Int) {
        let currentId = currentTrack?.id
        queue.move(fromOffsets: source, toOffset: destination)
        if let currentId, let idx = queue.firstIndex(where: { $0.id == currentId }) {
            currentIndex = idx
        }
    }

    func clearQueueKeepingCurrent() {
        guard let current = currentTrack else {
            stop()
            return
        }
        queue = [current]
        currentIndex = 0
    }

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func pause() {
        accumulateElapsed()
        player.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func resume() {
        guard currentTrack != nil else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        isPlaying = true
        playbackStartedAt = Date()
        updateNowPlaying()
    }

    func next() {
        guard !queue.isEmpty else { return }
        flushListeningEvent()

        if repeatMode == .one {
            seek(to: 0)
            resume()
            return
        }

        if isShuffleEnabled && queue.count > 1 {
            let candidates = Array(queue.indices).filter { $0 != currentIndex }
            if let pick = candidates.randomElement() {
                currentIndex = pick
                loadAndPlayCurrent()
                return
            }
        }

        if currentIndex + 1 < queue.count {
            currentIndex += 1
            loadAndPlayCurrent()
        } else if repeatMode == .all {
            currentIndex = 0
            loadAndPlayCurrent()
        } else if store.preferences.autoQueueEnabled, let seed = currentTrack {
            isBuffering = true
            Task { [weak self] in
                guard let self else { return }
                let excluded = Set(self.recentSignatures + self.queue.map(\.normalizedSignature))
                let related = await SaavnService.fetchRelatedTracks(seed: seed, excluding: excluded, limit: 12)
                if !related.isEmpty {
                    self.queue.append(contentsOf: related)
                    self.currentIndex += 1
                    self.loadAndPlayCurrent()
                } else {
                    self.isBuffering = false
                    self.pause()
                }
            }
        } else {
            pause()
            seek(to: 0)
        }
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if currentTime > 3.5 {
            seek(to: 0)
            return
        }
        flushListeningEvent()
        if currentIndex > 0 {
            currentIndex -= 1
            loadAndPlayCurrent()
        } else if repeatMode == .all {
            currentIndex = queue.count - 1
            loadAndPlayCurrent()
        } else {
            seek(to: 0)
        }
    }

    func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, max(duration, seconds)))
        let cm = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.currentTime = clamped
                self?.updateNowPlaying()
            }
        }
    }

    func toggleShuffle() {
        isShuffleEnabled.toggle()
        Haptics.tick()
    }

    func cycleRepeatMode() {
        repeatMode = repeatMode.next
        Haptics.tick()
    }

    func setSleepTimer(minutes: Int?) {
        sleepTimerTask?.cancel()
        guard let minutes, minutes > 0 else {
            sleepTimerRemainingSeconds = nil
            return
        }
        sleepTimerRemainingSeconds = minutes * 60
        sleepTimerTask = Task { [weak self] in
            while let self, let remaining = self.sleepTimerRemainingSeconds, remaining > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                self.sleepTimerRemainingSeconds = remaining - 1
            }
            if !Task.isCancelled {
                self?.sleepTimerRemainingSeconds = nil
                self?.pause()
            }
        }
    }

    func stop() {
        flushListeningEvent()
        player.pause()
        player.replaceCurrentItem(with: nil)
        queue = []
        currentIndex = -1
        isPlaying = false
        isBuffering = false
        currentTime = 0
        duration = 0
        currentLyrics = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: - Offline Download

    func downloadTrack(_ track: Track) async {
        guard track.source == .online,
              !activeDownloads.contains(track.id),
              let destURL = LocalDirectories.downloadedURL(forTrackId: track.id),
              !FileManager.default.fileExists(atPath: destURL.path),
              let streamURL = track.resolvedPlaybackURL(quality: store.preferences.streamingQuality) else {
            return
        }
        activeDownloads.insert(track.id)
        defer { activeDownloads.remove(track.id) }
        store.upsertTrack(track)
        do {
            let (tempURL, resp) = try await URLSession.shared.download(from: streamURL)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return }
            try? FileManager.default.removeItem(at: destURL)
            try FileManager.default.moveItem(at: tempURL, to: destURL)
            Haptics.confirm()
            objectWillChange.send()
        } catch {
            errorMessage = "Couldn't download \(track.title)."
        }
    }

    func replayQueueHistory(_ entry: QueueHistoryEntry) {
        let map = Dictionary(uniqueKeysWithValues: store.libraryTracks.map { ($0.id, $0) })
        let tracks = entry.trackIds.compactMap { map[$0] }
        guard let first = tracks.first else { return }
        play(track: first, in: tracks)
    }

    // MARK: - Private Loading

    private func loadAndPlayCurrent(autoPlay: Bool = true) {
        guard let track = currentTrack else { return }
        let sig = track.normalizedSignature
        recentSignatures.removeAll { $0 == sig }
        recentSignatures.append(sig)
        if recentSignatures.count > 60 { recentSignatures.removeFirst(recentSignatures.count - 60) }

        currentTime = 0
        duration = track.durationSeconds
        isBuffering = true
        currentLyrics = nil
        cachedArtwork = nil
        accumulatedSeconds = 0
        playbackStartedAt = nil

        guard let url = track.resolvedPlaybackURL(quality: store.preferences.streamingQuality) else {
            isBuffering = false
            isPlaying = false
            errorMessage = "Audio stream unavailable for \(track.title)."
            return
        }

        let item = AVPlayerItem(url: url)
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.next()
            }
        }

        itemStatusObserver?.invalidate()
        itemStatusObserver = item.observe(\.status, options: [.new]) { [weak self] observed, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch observed.status {
                case .readyToPlay:
                    self.isBuffering = false
                    let secs = observed.duration.seconds
                    if secs.isFinite && secs > 0 { self.duration = secs }
                    self.updateNowPlaying()
                case .failed:
                    self.isBuffering = false
                    self.isPlaying = false
                    self.errorMessage = "Failed to play \(track.title)."
                default:
                    break
                }
            }
        }

        player.replaceCurrentItem(with: item)
        try? AVAudioSession.sharedInstance().setActive(true)
        if autoPlay {
            player.play()
            isPlaying = true
            playbackStartedAt = Date()
        } else {
            isPlaying = false
        }
        updateNowPlaying()
        loadArtworkAndTheme(for: track)
        loadLyrics(for: track)
        maybePrefillAutoQueue(from: track)
    }

    private func loadArtworkAndTheme(for track: Track) {
        artTask?.cancel()
        guard let artURL = track.resolvedArtworkURL() else { return }
        artTask = Task { [weak self] in
            let image: UIImage?
            if artURL.isFileURL {
                image = UIImage(contentsOfFile: artURL.path)
            } else if let (data, _) = try? await URLSession.shared.data(from: artURL) {
                image = UIImage(data: data)
            } else {
                image = nil
            }
            guard let self, let image, !Task.isCancelled else { return }
            self.cachedArtwork = image
            self.dominantColor = ArtworkPaletteExtractor.dominantColor(for: image, cacheKey: artURL.absoluteString)
            self.updateNowPlaying()
        }
    }

    private func loadLyrics(for track: Track) {
        lyricsTask?.cancel()
        isLoadingLyrics = true
        lyricsTask = Task { [weak self] in
            let result = await LyricsService.fetchLyrics(
                title: track.title,
                artist: track.displayArtist,
                durationSeconds: track.durationSeconds
            )
            guard let self, !Task.isCancelled else { return }
            self.currentLyrics = result
            self.isLoadingLyrics = false
        }
    }

    private func maybePrefillAutoQueue(from track: Track) {
        guard store.preferences.autoQueueEnabled,
              track.source == .online,
              queue.count - currentIndex <= 2 else { return }
        refillTask?.cancel()
        refillTask = Task { [weak self] in
            guard let self else { return }
            let excluded = Set(self.recentSignatures + self.queue.map(\.normalizedSignature))
            let more = await SaavnService.fetchRelatedTracks(seed: track, excluding: excluded, limit: 12)
            guard !Task.isCancelled, !more.isEmpty else { return }
            self.queue.append(contentsOf: more)
        }
    }

    private func accumulateElapsed() {
        guard let start = playbackStartedAt else { return }
        accumulatedSeconds += Date().timeIntervalSince(start)
        playbackStartedAt = nil
    }

    private func flushListeningEvent() {
        accumulateElapsed()
        if let track = currentTrack, accumulatedSeconds >= 8 {
            store.recordListening(track: track, listenedSeconds: accumulatedSeconds)
        }
        accumulatedSeconds = 0
    }

    // MARK: - System Integration

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
    }

    private func attachTimeObserver() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let secs = time.seconds
                if secs.isFinite && secs >= 0 {
                    self.currentTime = secs
                }
                if let itemDur = self.player.currentItem?.duration.seconds, itemDur.isFinite && itemDur > 0 {
                    self.duration = itemDur
                }
            }
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let pos = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: pos.positionTime) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.displayArtist,
            MPMediaItemPropertyAlbumTitle: track.displayAlbum,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPMediaItemPropertyPlaybackDuration: duration > 0 ? duration : track.durationSeconds,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let cachedArtwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: cachedArtwork.size) { _ in cachedArtwork }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
