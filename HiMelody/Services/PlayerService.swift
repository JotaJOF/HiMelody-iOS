import Foundation
import AVFoundation
import MediaPlayer
import Combine
import UIKit

/// Reproductor con audio en segundo plano, controles en la pantalla de bloqueo y cola de canciones.
@MainActor
final class PlayerService: ObservableObject {
    @Published private(set) var current: Song?
    @Published private(set) var queue: [Song] = []
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoading = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var errorMessage: String?

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var statusCancellable: AnyCancellable?
    private var artworkTask: Task<Void, Never>?
    private var loadTask: Task<Void, Never>?
    private var queueIndex: Int = -1

    init() {
        configureSession()
        setupRemoteCommands()
    }

    // MARK: - API publica

    func play(_ song: Song, in songs: [Song]? = nil) {
        if let songs, !songs.isEmpty {
            queue = songs
            queueIndex = songs.firstIndex(where: { $0.id == song.id }) ?? 0
        } else if queue.isEmpty || !queue.contains(where: { $0.id == song.id }) {
            queue = [song]
            queueIndex = 0
        } else {
            queueIndex = queue.firstIndex(where: { $0.id == song.id }) ?? 0
        }
        current = song
        loadCurrent(autoPlay: true)
    }

    func toggle() {
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func resume() {
        guard let player else {
            if current != nil { loadCurrent(autoPlay: true) }
            return
        }
        configureSession()
        player.play()
        isPlaying = true
        updateNowPlaying(song: current)
    }

    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlaying(song: current)
    }

    func next() {
        guard !queue.isEmpty else { return }
        if queueIndex + 1 < queue.count {
            queueIndex += 1
            current = queue[queueIndex]
            loadCurrent(autoPlay: true)
        } else {
            player?.pause()
            player = nil
            isPlaying = false
            isLoading = false
            currentTime = 0
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        }
    }

    func previous() {
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        guard !queue.isEmpty, queueIndex > 0 else {
            seek(to: 0)
            return
        }
        queueIndex -= 1
        current = queue[queueIndex]
        loadCurrent(autoPlay: true)
    }

    func seek(to time: Double) {
        guard let player else { return }
        let maxTime = duration > 0 ? duration : time
        let target = min(max(0, time), maxTime)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        currentTime = target
        updateNowPlaying(song: current)
    }

    // MARK: - Carga y reproduccion

    private func loadCurrent(autoPlay: Bool) {
        guard let song = current else { return }
        loadTask?.cancel()
        isLoading = true
        errorMessage = nil
        currentTime = 0
        duration = Double(song.duration ?? 0)
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let url: URL
                if let local = DownloadManager.shared.localURL(for: song.id) {
                    url = local
                } else {
                    url = try await InnerTube.shared.streamURL(for: song.id)
                }
                if Task.isCancelled { return }
                self.startPlayback(url: url, song: song, autoPlay: autoPlay)
            } catch {
                if Task.isCancelled { return }
                self.isLoading = false
                self.isPlaying = false
                self.errorMessage = "No se pudo reproducir \"\(song.title)\". \(error.localizedDescription)"
            }
        }
    }

    private func startPlayback(url: URL, song: Song, autoPlay: Bool) {
        configureSession()
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = nil
        if let observer = timeObserver {
            player?.removeTimeObserver(observer)
            timeObserver = nil
        }
        statusCancellable = nil

        let item = AVPlayerItem(url: url)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.automaticallyWaitsToMinimizeStalling = true
        player?.pause()
        player = newPlayer

        let observer = newPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                if time.seconds.isFinite {
                    self.currentTime = max(0, time.seconds)
                }
                if let total = self.player?.currentItem?.duration.seconds, total.isFinite, total > 0 {
                    self.duration = total
                }
            }
        }
        timeObserver = observer

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.next()
            }
        }

        statusCancellable = item.publisher(for: \.status)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                if status == .failed {
                    Task { @MainActor in
                        guard let self else { return }
                        self.isLoading = false
                        self.isPlaying = false
                        let detail = item.error?.localizedDescription ?? "Error de audio."
                        self.errorMessage = "No se pudo reproducir \"\(song.title)\". \(detail)"
                    }
                }
            }

        if autoPlay {
            newPlayer.play()
            isPlaying = true
        } else {
            isPlaying = false
        }
        isLoading = false
        updateNowPlaying(song: song)
    }

    // MARK: - Sesion de audio y pantalla de bloqueo

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.toggle() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let position = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else {
                return .commandFailed
            }
            Task { @MainActor in self?.seek(to: position) }
            return .success
        }
    }

    private func updateNowPlaying(song: Song?) {
        guard let song else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue
        ]
        if duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info

        artworkTask?.cancel()
        guard let artworkURL = song.artworkURL else { return }
        artworkTask = Task { [weak self] in
            guard let result = try? await URLSession.shared.data(from: artworkURL) else { return }
            guard let image = UIImage(data: result.0) else { return }
            guard let self, self.current?.id == song.id else { return }
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            var updated = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
            updated[MPMediaItemPropertyArtwork] = artwork
            MPNowPlayingInfoCenter.default().nowPlayingInfo = updated
        }
    }
}
