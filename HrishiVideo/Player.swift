import AVFoundation
import Combine
import MediaPlayer
import UIKit

/// Ekach AVPlayer: phone ani CarPlay donhi hach vapartat.
final class PlayerManager: ObservableObject {
    static let shared = PlayerManager()

    let player = AVPlayer()
    @Published var queue: [VideoItem] = []
    @Published var index = -1
    @Published var isPlaying = false
    @Published var carConnected = false

    var current: VideoItem? { queue.indices.contains(index) ? queue[index] : nil }
    private var bag = Set<AnyCancellable>()

    private init() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .moviePlayback)
        try? s.setActive(true)

        player.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] st in
                self?.isPlaying = (st != .paused)
                self?.updateNowPlaying()
            }
            .store(in: &bag)

        NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] n in
                guard let self = self, (n.object as? AVPlayerItem) === self.player.currentItem else { return }
                self.next()
            }
            .store(in: &bag)

        setupRemote()
    }

    func play(_ list: [VideoItem], at i: Int) {
        queue = list
        load(i)
    }

    private func load(_ i: Int) {
        guard queue.indices.contains(i), let u = Api.streamURL(queue[i]) else { return }
        index = i
        player.replaceCurrentItem(with: AVPlayerItem(url: u))
        player.play()
        updateNowPlaying()
    }

    func toggle() {
        if player.timeControlStatus == .paused {
            if player.currentItem == nil { load(max(index, 0)) } else { player.play() }
        } else {
            player.pause()
        }
    }

    func next() {
        guard !queue.isEmpty else { return }
        load((index + 1) % queue.count)
    }

    func prev() {
        guard !queue.isEmpty else { return }
        let now = player.currentTime().seconds
        if now.isFinite && now > 5 {
            player.seek(to: .zero)
        } else {
            load((index - 1 + queue.count) % queue.count)
        }
    }

    func seek(by s: Double) {
        let now = player.currentTime().seconds
        guard now.isFinite else { return }
        player.seek(to: CMTime(seconds: max(0, now + s), preferredTimescale: 600))
    }

    // Steering / car che buttons
    private func setupRemote() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in self?.player.play(); return .success }
        c.pauseCommand.addTarget { [weak self] _ in self?.player.pause(); return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in self?.toggle(); return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in self?.next(); return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in self?.prev(); return .success }
    }

    private func updateNowPlaying() {
        guard let v = current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: v.title,
            MPMediaItemPropertyArtist: v.folder.isEmpty ? "Hrishi Video" : v.folder,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        let now = player.currentTime().seconds
        if now.isFinite { info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = now }
        if let d = player.currentItem?.duration.seconds, d.isFinite { info[MPMediaItemPropertyPlaybackDuration] = d }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

/// AVPlayerLayer asleli view. Phone scene background la gela ki layer kadhto,
/// nahitar iOS video pause karto.
final class PlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    private let player: AVPlayer
    private var observers: [NSObjectProtocol] = []

    init(player: AVPlayer) {
        self.player = player
        super.init(frame: .zero)
        backgroundColor = .black
        playerLayer.videoGravity = .resizeAspect
        playerLayer.player = player

        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: UIScene.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] n in
            guard let self = self, let ws = self.window?.windowScene, (n.object as? UIScene) === ws else { return }
            self.playerLayer.player = nil
        })
        observers.append(nc.addObserver(forName: UIScene.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] n in
            guard let self = self, let ws = self.window?.windowScene, (n.object as? UIScene) === ws else { return }
            self.playerLayer.player = self.player
        })
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) nahi") }

    deinit {
        for o in observers { NotificationCenter.default.removeObserver(o) }
    }
}
