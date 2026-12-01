import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import CoreTransferable
import ImageIO
@preconcurrency import AVFoundation

struct PreparedProfileMedia: Sendable {
    let poster: Data
    let motion: Data?
    let mime: String
    let durationMs: Int

    static func prepare(_ item: PhotosPickerItem, avatar: Bool) async throws -> Self {
        if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
            guard let movie = try await item.loadTransferable(type: ProfileMovie.self) else { throw SocialError(message: "Не удалось открыть видео") }
            defer { try? FileManager.default.removeItem(at: movie.url) }
            return try await video(movie.url, avatar: avatar)
        }
        guard let data = try await item.loadTransferable(type: Data.self) else { throw SocialError(message: "Не удалось открыть фото") }
        return try await Task.detached(priority: .userInitiated) {
            guard let image = UIImage(data: data), let poster = SocialService.jpeg(image, maxSide: avatar ? 600 : 1280) else { throw SocialError(message: "Не удалось подготовить фото") }
            let gif = data.starts(with: Array("GIF8".utf8))
            if gif {
                guard data.count <= 8 * 1024 * 1024, let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw SocialError(message: "GIF — до 8 МБ") }
                let count = CGImageSourceGetCount(source)
                let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
                let width = props?[kCGImagePropertyPixelWidth] as? Int ?? 0
                let height = props?[kCGImagePropertyPixelHeight] as? Int ?? 0
                guard width > 0, height > 0, width <= 1280, height <= 1280, width * height <= 1280 * 720, count <= 120 else { throw SocialError(message: "GIF — до 1280 × 720 пикселей и 120 кадров") }
            }
            return Self(poster: poster, motion: gif ? data : nil, mime: gif ? "image/gif" : "image/jpeg", durationMs: 0)
        }.value
    }

    private static func video(_ url: URL, avatar: Bool) async throws -> Self {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        guard duration.seconds.isFinite, duration.seconds > 0,
              let track = try await asset.loadTracks(withMediaType: .video).first else { throw SocialError(message: "В видео нет изображения") }
        let length = min(6, duration.seconds)
        let composition = AVMutableComposition()
        guard let target = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw SocialError(message: "Не удалось подготовить видео") }
        try target.insertTimeRange(CMTimeRange(start: .zero, duration: CMTime(seconds: length, preferredTimescale: 600)), of: track, at: .zero)
        target.preferredTransform = try await track.load(.preferredTransform)
        // Only a video track is copied: profile loops never contain audio.
        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPreset960x540) else { throw SocialError(message: "Не удалось подготовить видео") }
        let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        defer { try? FileManager.default.removeItem(at: output) }
        exporter.outputURL = output
        exporter.outputFileType = .mp4
        exporter.shouldOptimizeForNetworkUse = true
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in exporter.exportAsynchronously { continuation.resume() } }
        guard exporter.status == .completed else { throw SocialError(message: "Не удалось обработать видео") }
        let data = try Data(contentsOf: output)
        guard data.count <= 8 * 1024 * 1024 else { throw SocialError(message: "Видео получилось больше 8 МБ — выбери более короткий фрагмент") }
        let generator = AVAssetImageGenerator(asset: composition)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: avatar ? 600 : 1280, height: avatar ? 600 : 1280)
        let frame = try await generator.image(at: .zero).image
        guard let poster = UIImage(cgImage: frame).jpegData(compressionQuality: 0.75) else { throw SocialError(message: "Не удалось подготовить кадр видео") }
        return Self(poster: poster, motion: data, mime: "video/mp4", durationMs: Int(length * 1000))
    }
}

private struct ProfileMovie: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie, exporting: { SentTransferredFile($0.url) }, importing: { received in
            let size = (try? received.file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard size <= 250 * 1024 * 1024 else { throw SocialError(message: "Выбери короткое видео до 250 МБ") }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
            try FileManager.default.copyItem(at: received.file, to: url)
            return Self(url: url)
        })
    }
}

extension Color {
    static func showcase(_ key: String) -> Color {
        switch key {
        case "violet": return Color(red: 0.70, green: 0.57, blue: 1)
        case "blue": return Color(red: 0.35, green: 0.72, blue: 1)
        case "mint": return Color(red: 0.30, green: 0.84, blue: 0.67)
        case "gold": return Color(red: 0.94, green: 0.77, blue: 0.34)
        default: return Color(red: 1, green: 0.42, blue: 0.17)
        }
    }
}

/// The poster remains underneath, including during loading, reduced motion and failures.
struct ProfileMotionLayer: View {
    let id: String?
    var maxPixel: Int = 640
    @State private var visible = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Group {
            if let id, visible, !reduceMotion, scenePhase == .active, let url = SocialService.shared.profileMediaURL(id) {
                if id.hasPrefix("gif-") { ProfileGIF(url: url, maxPixel: maxPixel).id(id) }
                else { ProfileLoopVideo(url: url).id(id) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { visible = true }
        .onDisappear { visible = false }
    }
}

private struct ProfileLoopVideo: UIViewRepresentable {
    let url: URL
    final class VideoView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    final class Coordinator {
        var readiness: NSKeyValueObservation?
        let player = AVQueuePlayer()
        var looper: AVPlayerLooper?
        init(_ url: URL) {
            player.isMuted = true
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(url) }
    func makeUIView(context: Context) -> VideoView {
        let view = VideoView()
        view.backgroundColor = .clear
        view.playerLayer.videoGravity = .resizeAspectFill
        view.playerLayer.player = context.coordinator.player
        view.alpha = 0
        context.coordinator.readiness = view.playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak view] layer, _ in
            let ready = layer.isReadyForDisplay
            Task { @MainActor in view?.alpha = ready ? 1 : 0 }
        }
        context.coordinator.player.play()
        return view
    }
    func updateUIView(_ view: VideoView, context: Context) {}
    static func dismantleUIView(_ view: VideoView, coordinator: Coordinator) {
        coordinator.readiness?.invalidate()
        coordinator.player.pause()
        coordinator.looper?.disableLooping()
        coordinator.player.removeAllItems()
        view.playerLayer.player = nil
    }
}

private struct ProfileGIF: UIViewRepresentable {
    let url: URL
    let maxPixel: Int
    final class Coordinator { var task: Task<Void, Never>? }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        let pixelLimit = maxPixel
        context.coordinator.task = Task { @MainActor [weak view] in
            do {
                let (data, _) = try await URLSession.shared.data(for: URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad))
                let decoded = await Task.detached(priority: .utility) { () -> UIImage? in
                    guard data.count <= 8 * 1024 * 1024, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
                    let count = min(CGImageSourceGetCount(source), 120)
                    guard count > 0 else { return nil }
                    var frames: [UIImage] = []
                    var duration = 0.0
                    let stride = max(1, Int(ceil(Double(count) / 60)))
                    for i in 0..<count {
                        let props = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]
                        let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
                        duration += max(0.02, gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double ?? gif?[kCGImagePropertyGIFDelayTime] as? Double ?? 0.1)
                        if i % stride == 0, let image = CGImageSourceCreateThumbnailAtIndex(source, i, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: pixelLimit] as CFDictionary) { frames.append(UIImage(cgImage: image)) }
                    }
                    return UIImage.animatedImage(with: frames, duration: min(duration, 10))
                }.value
                guard !Task.isCancelled else { return }
                view?.image = decoded
                view?.startAnimating()
            } catch { /* Poster remains visible. */ }
        }
        return view
    }
    func updateUIView(_ view: UIImageView, context: Context) {}
    static func dismantleUIView(_ view: UIImageView, coordinator: Coordinator) {
        coordinator.task?.cancel()
        view.stopAnimating()
        view.image = nil
    }
}

extension ShowcaseBadgePosition {
    static func initial(_ index: Int) -> Self {
        switch index {
        case 0: return Self(x: -0.8, y: 0.06)
        case 1: return Self(x: 0.8, y: -0.40)
        default: return Self(x: 0.85, y: 0.26)
        }
    }

    func constrained(width: CGFloat, size: CGFloat) -> Self {
        let edge = min(1.4, max(0.73, Double(width / (2 * size)) - 0.29))
        var x = min(edge, max(-edge, self.x))
        var y = min(0.26, max(-0.85, self.y))
        // Bubbles may touch the rim, but stay away from the face and the username.
        if hypot(x, y) < 0.72 {
            if y < -0.12 { y = -sqrt(max(0, 0.72 * 0.72 - x * x)) }
            else { x = (x < 0 ? -1 : 1) * sqrt(max(0, 0.72 * 0.72 - y * y)) }
        }
        return Self(x: x, y: y)
    }

    func settled(others: [Self], width: CGFloat, size: CGFloat) -> Self {
        let target = constrained(width: width, size: size)
        func free(_ p: Self) -> Bool { others.allSatisfy { hypot(p.x - $0.x, p.y - $0.y) >= 0.47 } }
        if free(target) { return target }
        var choices: [Self] = []
        for radius in [0.78, 1.05, 1.3] {
            for i in 0..<72 {
                let angle = Double(i) * .pi / 36
                let p = Self(x: cos(angle) * radius, y: sin(angle) * radius).constrained(width: width, size: size)
                if free(p) { choices.append(p) }
            }
        }
        return choices.min { hypot($0.x - target.x, $0.y - target.y) < hypot($1.x - target.x, $1.y - target.y) } ?? target
    }
}

struct ShowcaseAvatar: View {
    let poster: String?
    let motion: String?
    let username: String
    let badges: [SocialBadge]
    let accent: String
    var size: CGFloat = 118
    var positions: [String: ShowcaseBadgePosition] = [:]
    var onMove: ((String, ShowcaseBadgePosition) -> Void)? = nil
    var onAvatarTap: () -> Void = {}

    var body: some View {
        GeometryReader { proxy in
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height - size / 2)
            let layout = resolvedPositions(width: proxy.size.width)
            ZStack {
                AvatarView(imageId: poster, username: username, size: size)
                    .overlay { ProfileMotionLayer(id: motion, maxPixel: 320).clipShape(Circle()) }
                    .overlay(Circle().strokeBorder(Color.canvas, lineWidth: 4))
                    .overlay(Circle().strokeBorder(Color.showcase(accent).opacity(0.8), lineWidth: 1.5).padding(-2))
                    .shadow(color: Color.showcase(accent).opacity(0.22), radius: 14, y: 3)
                    .contentShape(Circle())
                    .onTapGesture(perform: onAvatarTap)
                    .saveSocialPhoto(poster)
                    .accessibilityLabel(L("Аватарка @\(username)"))
                    .accessibilityAddTraits(.isButton)
                    .position(center)
                GlassGroup(spacing: 4) {
                    ZStack {
                        ForEach(Array(badges.prefix(3).enumerated()), id: \.element.id) { index, badge in
                            let point = layout[badge.id] ?? .initial(index)
                            let others = badges.prefix(3).enumerated().filter { $0.element.id != badge.id }.map {
                                layout[$0.element.id] ?? .initial($0.offset)
                            }
                            ShowcaseBadgeBubble(badge: badge, point: point, others: others, center: center,
                                                width: proxy.size.width, size: size, onMove: onMove.map { move in { (point: ShowcaseBadgePosition) in move(badge.id, point) } })
                        }
                    }.frame(width: proxy.size.width, height: proxy.size.height)
                }
            }.frame(width: proxy.size.width, height: proxy.size.height)
        }
        .frame(height: size + 82)
        .frame(maxWidth: .infinity)
    }

    private func resolvedPositions(width: CGFloat) -> [String: ShowcaseBadgePosition] {
        var result: [String: ShowcaseBadgePosition] = [:]
        for (index, badge) in badges.prefix(3).enumerated() {
            result[badge.id] = (positions[badge.id] ?? .initial(index)).settled(others: Array(result.values), width: width, size: size)
        }
        return result
    }
}

private struct ShowcaseBadgeBubble: View {
    let badge: SocialBadge
    let point: ShowcaseBadgePosition
    let others: [ShowcaseBadgePosition]
    let center: CGPoint
    let width: CGFloat
    let size: CGFloat
    let onMove: ((ShowcaseBadgePosition) -> Void)?
    @GestureState private var translation: CGSize? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var lifted: Bool { translation != nil }
    private var displayed: ShowcaseBadgePosition {
        ShowcaseBadgePosition(x: point.x + Double(translation?.width ?? 0) / Double(size),
                              y: point.y + Double(translation?.height ?? 0) / Double(size)).constrained(width: width, size: size)
    }

    var body: some View {
        MedalView(kind: AchievementKind(rawValue: badge.id), level: badge.level, size: 36 * size / 118)
            .frame(width: 52 * size / 118, height: 52 * size / 118)
            .chatGlass(Circle(), dimming: 0.12)
            .contentShape(Circle())
            .shadow(color: .black.opacity(lifted ? 0.4 : 0.18), radius: lifted ? 14 : 5, y: lifted ? 8 : 3)
            .scaleEffect(lifted && !reduceMotion ? 1.14 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.72), value: lifted)
            .position(x: center.x + CGFloat(displayed.x) * size, y: center.y + CGFloat(displayed.y) * size)
            .zIndex(lifted ? 10 : 0)
            .gesture(drag, including: onMove == nil ? .none : .all)
            .onChange(of: lifted) { _, value in if value { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(AchievementKind(rawValue: badge.id)?.title ?? badge.id)
            .accessibilityHint(onMove == nil ? "" : L("Удерживай и перетащи награду рядом с аватаркой"))
            .accessibilityAction(named: Text(L("Сдвинуть влево"))) { move(dx: -0.12, dy: 0) }
            .accessibilityAction(named: Text(L("Сдвинуть вправо"))) { move(dx: 0.12, dy: 0) }
            .accessibilityAction(named: Text(L("Сдвинуть вверх"))) { move(dx: 0, dy: -0.12) }
            .accessibilityAction(named: Text(L("Сдвинуть вниз"))) { move(dx: 0, dy: 0.12) }
    }

    private var drag: some Gesture {
        LongPressGesture(minimumDuration: 0.32, maximumDistance: 12)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .updating($translation) { value, state, transaction in
                transaction.animation = nil
                if case .second(true, let drag) = value { state = drag?.translation ?? .zero }
            }
            .onEnded { value in
                guard case .second(true, let drag) = value else { return }
                move(dx: Double(drag?.translation.width ?? 0) / Double(size), dy: Double(drag?.translation.height ?? 0) / Double(size))
            }
    }

    private func move(dx: Double, dy: Double) {
        let result = ShowcaseBadgePosition(x: point.x + dx, y: point.y + dy).settled(others: others, width: width, size: size)
        withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8)) { onMove?(result) }
    }
}

struct ShowcaseEditor: View {
    let badges: [SocialBadge]
    @Binding var selected: [String]
    @Binding var accent: String
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("Витрина атлета")).font(.headline).foregroundStyle(.ink)
            HStack(spacing: 12) {
                ForEach(["orange", "violet", "blue", "mint", "gold"], id: \.self) { key in
                    Button { accent = key } label: {
                        Circle().fill(Color.showcase(key)).frame(width: 28, height: 28)
                            .overlay { if accent == key { Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(.black) } }
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(L("Цвет профиля: \(["orange": "Оранжевый", "violet": "Фиолетовый", "blue": "Голубой", "mint": "Мятный", "gold": "Золотой"][key] ?? key)"))
                }
            }
            Text(L("Награды рядом с аватаркой · \(selected.count)/3")).font(.subheadline.weight(.semibold)).foregroundStyle(.ink)
            if badges.isEmpty { Text(L("Полученные награды появятся здесь.")).font(.footnote).foregroundStyle(.secondary) }
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(badges.filter { $0.level > 0 }, id: \.id) { badge in
                        Button {
                            if selected.contains(badge.id) { selected.removeAll { $0 == badge.id } }
                            else if selected.count < 3 { selected.append(badge.id) }
                        } label: {
                            VStack(spacing: 6) {
                                MedalView(kind: AchievementKind(rawValue: badge.id), level: badge.level, size: 48)
                                Text(AchievementKind(rawValue: badge.id)?.title ?? badge.id).font(.caption2).lineLimit(2).frame(width: 76)
                            }
                            .foregroundStyle(.ink).padding(10)
                            .background(selected.contains(badge.id) ? Color.showcase(accent).opacity(0.15) : Color.tone(0.10), in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(selected.contains(badge.id) ? Color.showcase(accent) : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .disabled(!selected.contains(badge.id) && selected.count >= 3)
                    }
                }
            }.scrollIndicators(.hidden)
            if !selected.isEmpty { Text(L("Удерживай пузырёк награды в шапке и перетаскивай рядом с аватаркой.")).font(.footnote).foregroundStyle(.secondary) }
            Text(L("Для аватарки и обложки можно выбрать GIF или видео. Видео обрежется до первых 6 секунд и будет без звука.")).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color.tone(0.086), in: RoundedRectangle(cornerRadius: 22))
    }
}

struct MotionAvatarViewer: View {
    let poster: String?
    let motion: String?
    let username: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                AvatarView(imageId: poster, username: username, size: min(proxy.size.width - 32, 400))
                    .overlay { ProfileMotionLayer(id: motion).clipShape(Circle()) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle("@\(username)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Готово")) { dismiss() } } }
        }
    }
}
