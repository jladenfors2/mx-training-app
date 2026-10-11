import AVFoundation
import Observation
import SwiftUI
import UIKit

/// Plays the background videos (at half speed) and photos (with a slow zoom) in turn.
/// Shared by all screens so the background keeps playing when you switch views.
@MainActor
@Observable
final class BackgroundCarousel {
    static let shared = BackgroundCarousel()

    enum Item {
        case video(URL)
        case photo(UIImage)
    }

    let items: [Item]
    private(set) var index = 0

    @ObservationIgnored private var players: [Int: AVPlayer] = [:]
    @ObservationIgnored private var photoTimer: Task<Void, Never>?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var visibleViews = 0

    static let videoRate: Float = 0.5
    static let photoDuration: Duration = .seconds(10)

    private init() {
        func video(_ n: Int) -> Item? {
            Bundle.main.url(forResource: "background-video-\(n)", withExtension: "mp4").map(Item.video)
        }
        // Mix videos and photos so there are never two stills in a row.
        items = [video(1), Self.photo(1), video(2), video(3), Self.photo(2), video(4)].compactMap { $0 }
        // The background is silent and must never interrupt music that is playing.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
    }

    /// A still from the background material – for screens that shouldn't play video.
    nonisolated static func photo(_ n: Int) -> Item? {
        Bundle.main.path(forResource: "background-photo-\(n)", ofType: "jpg")
            .flatMap(UIImage.init(contentsOfFile:))
            .map(Item.photo)
    }

    var current: Item? { items.isEmpty ? nil : items[index] }

    func player(for index: Int) -> AVPlayer? {
        guard items.indices.contains(index), case .video(let url) = items[index] else { return nil }
        if let player = players[index] { return player }
        let player = AVPlayer(url: url)
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        players[index] = player
        return player
    }

    func viewAppeared() {
        visibleViews += 1
        if visibleViews == 1 { show(index) }
    }

    func viewDisappeared() {
        visibleViews = max(0, visibleViews - 1)
        if visibleViews == 0 {
            photoTimer?.cancel()
            players.values.forEach { $0.pause() }
        }
    }

    private func show(_ newIndex: Int) {
        guard !items.isEmpty else { return }
        let previous = index
        index = newIndex % items.count
        photoTimer?.cancel()
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil

        // Let the previous video keep playing while it fades out.
        if previous != index, let old = players[previous] {
            Task {
                try? await Task.sleep(for: .seconds(2))
                if self.index != previous { old.pause() }
            }
        }

        if let player = player(for: index) {
            player.seek(to: .zero)
            player.playImmediately(atRate: Self.videoRate)
            endObserver = NotificationCenter.default.addObserver(
                forName: AVPlayerItem.didPlayToEndTimeNotification,
                object: player.currentItem,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.advance() }
            }
        } else {
            photoTimer = Task {
                try? await Task.sleep(for: Self.photoDuration)
                guard !Task.isCancelled else { return }
                self.advance()
            }
        }
    }

    private func advance() {
        guard visibleViews > 0 else { return }
        show(index + 1)
    }
}

/// Blurred, darkened and slowly moving background of videos and photos from the sessions.
struct MediaBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let carousel = BackgroundCarousel.shared

    private var isStill: Bool {
        reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    var body: some View {
        ZStack {
            Theme.night
            if isStill {
                StillBackgroundImage(image: Self.stillImage)
            } else if let item = carousel.current {
                MediaItemView(item: item, player: carousel.player(for: carousel.index))
                    .id(carousel.index)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 1.8), value: carousel.index)
        .modifier(BackdropTreatment())
        .onAppear { if !isStill { carousel.viewAppeared() } }
        .onDisappear { if !isStill { carousel.viewDisappeared() } }
    }

    private static let stillImage: UIImage? = {
        if case .photo(let image) = BackgroundCarousel.photo(1) { return image }
        return nil
    }()
}

/// Still, blurred background – e.g. during timing, where video would drain the battery for hours.
struct StillBackground: View {
    /// A custom photo (e.g. today's photo of the place). Otherwise a photo from the background material is used.
    var fileName: String?
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Theme.night
            StillBackgroundImage(image: image)
        }
        .modifier(BackdropTreatment())
        .task(id: fileName) {
            let name = fileName
            image = await Task.detached(priority: .utility) {
                if let name, let photo = PhotoStorage.load(name) { return photo.preparedForStorage(maxDimension: 600) }
                if case .photo(let fallback) = BackgroundCarousel.photo(1) { return fallback }
                return nil
            }.value
        }
    }
}

/// Blur + dark tint so text and cards stand out clearly on top.
private struct BackdropTreatment: ViewModifier {
    func body(content: Content) -> some View {
        content
            .blur(radius: 7, opaque: true)
            .overlay {
                LinearGradient(
                    colors: [Theme.night.opacity(0.3), Theme.night.opacity(0.55), Theme.night.opacity(0.85)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct StillBackgroundImage: View {
    let image: UIImage?

    var body: some View {
        if let image {
            GeometryReader { proxy in
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            }
        }
    }
}

private struct MediaItemView: View {
    let item: BackgroundCarousel.Item
    let player: AVPlayer?
    @State private var zoomed = false

    var body: some View {
        GeometryReader { proxy in
            switch item {
            case .video:
                if let player {
                    PlayerLayerView(player: player)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
            case .photo(let image):
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .scaleEffect(zoomed ? 1.15 : 1.0)
                    .clipped()
                    .onAppear {
                        withAnimation(.linear(duration: 12)) { zoomed = true }
                    }
            }
        }
    }
}

private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.playerLayer.videoGravity = .resizeAspectFill
        view.playerLayer.player = player
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: PlayerUIView, context: Context) {
        if view.playerLayer.player !== player { view.playerLayer.player = player }
    }

    final class PlayerUIView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
