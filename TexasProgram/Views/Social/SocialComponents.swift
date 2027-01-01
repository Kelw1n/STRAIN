import CoreMotion
import ImageIO
import Photos
import SwiftUI
import UIKit

// MARK: - Фото с сервера

/// Загрузчик фото: готовые картинки держит в памяти, распаковывает и уменьшает
/// в фоне. Стандартный AsyncImage кэша в памяти не держит — при прокрутке назад
/// фото грузилось заново, мигала заглушка, а распаковка шла на главном потоке.
final class ImagePipeline: @unchecked Sendable {
    static let shared = ImagePipeline()

    private let cache = NSCache<NSString, UIImage>()
    /// Локально загруженные только что фото и превью кружков — видны сразу
    /// при любом `maxPixel`, без повторного похода на сервер и серой заглушки.
    private let seeded = NSCache<NSString, UIImage>()
    private let session: URLSession
    private var tasks: [String: Task<UIImage?, Never>] = [:]
    private let lock = NSLock()

    private init() {
        cache.totalCostLimit = 120 * 1024 * 1024
        seeded.totalCostLimit = 30 * 1024 * 1024
        let configuration = URLSessionConfiguration.default
        // Адрес фото никогда не меняется — диск хранит его надолго.
        configuration.urlCache = URLCache(memoryCapacity: 8 * 1024 * 1024, diskCapacity: 250 * 1024 * 1024)
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        configuration.timeoutIntervalForRequest = 15
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    private func key(_ url: URL, _ maxPixel: Int) -> NSString { "\(url.absoluteString)#\(maxPixel)" as NSString }

    /// Уже готовая картинка — сразу, без ожидания и без мигания.
    func cached(_ url: URL, maxPixel: Int) -> UIImage? {
        cache.object(forKey: key(url, maxPixel)) ?? seeded.object(forKey: url.absoluteString as NSString)
    }

    /// Кладёт только что отправленное фото/превью кружка в кэш, чтобы после
    /// подтверждения сервером картинка не мигала серым и не скачивалась заново.
    func seed(_ image: UIImage, for url: URL) {
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        seeded.setObject(image, forKey: url.absoluteString as NSString, cost: cost)
    }

    func seed(_ data: Data, for url: URL) {
        if let image = Self.decode(data, maxPixel: 1000) ?? UIImage(data: data) {
            seed(image, for: url)
        }
        if let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "image/jpeg", "Cache-Control": "private, max-age=31536000, immutable"]
        ) {
            let request = URLRequest(url: url)
            session.configuration.urlCache?.storeCachedResponse(CachedURLResponse(response: response, data: data), for: request)
        }
    }

    /// Сбрасывает кэш фото при выходе или смене профиля, чтобы приватные фото
    /// переписок предыдущего аккаунта не оставались в памяти и на диске.
    func clearCache() {
        cache.removeAllObjects()
        seeded.removeAllObjects()
        session.configuration.urlCache?.removeAllCachedResponses()
    }

    func image(_ url: URL, maxPixel: Int) async -> UIImage? {
        let cacheKey = key(url, maxPixel)
        if let hit = cached(url, maxPixel: maxPixel) { return hit }
        let auth = await MainActor.run { (SocialService.shared.token, SocialService.shared.serverURL) }
        // Проверка «уже грузится?» и запись новой загрузки — одним шагом под замком:
        // два одинаковых фото в ленте качаются один раз.
        let (task, created): (Task<UIImage?, Never>, Bool) = lock.withLock {
            if let running = tasks[cacheKey as String] { return (running, false) }
            let task = Task<UIImage?, Never>.detached(priority: .userInitiated) { [session] in
                for attempt in 0..<2 {
                    if attempt > 0 { try? await Task.sleep(nanoseconds: 400_000_000) }
                    var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 15)
                    if let token = auth.0, url.absoluteString.hasPrefix(auth.1 + "/v2/") {
                        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                    }
                    guard let (data, response) = try? await session.data(for: request),
                          let http = response as? HTTPURLResponse else { continue }
                    if (200..<300).contains(http.statusCode) {
                        return Self.decode(data, maxPixel: maxPixel)
                    }
                    if http.statusCode < 500 && http.statusCode != 429 { return nil }
                }
                return nil
            }
            tasks[cacheKey as String] = task
            return (task, true)
        }
        let image = await task.value
        guard created else { return image }
        lock.withLock { tasks[cacheKey as String] = nil }
        if let image {
            let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
            cache.setObject(image, forKey: cacheKey, cost: cost)
        }
        return image
    }

    func originalPhoto(_ url: URL) async throws -> Data {
        let auth = await MainActor.run { (SocialService.shared.token, SocialService.shared.serverURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        if let token = auth.0, url.absoluteString.hasPrefix(auth.1 + "/v2/") {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              http.mimeType?.hasPrefix("image/") == true,
              let image = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(image) > 0 else { throw URLError(.cannotDecodeContentData) }
        return data
    }

    /// Уменьшает до нужного размера сразу при чтении и распаковывает заранее:
    /// главному потоку остаётся только показать готовые пиксели.
    private static func decode(_ data: Data, maxPixel: Int) -> UIImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }
        let thumbOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

private struct SaveSocialPhoto: ViewModifier {
    let imageID: String?
    @State private var saving = false
    @State private var message: String?

    func body(content: Content) -> some View {
        if let imageID, !imageID.isEmpty {
            content
                .contextMenu {
                    Button(action: save) {
                        Label(L("Сохранить фото"), systemImage: "square.and.arrow.down")
                    }
                    .disabled(saving)
                }
                .accessibilityAction(named: Text(L("Сохранить фото")), save)
                .alert(message.map { L($0) } ?? "", isPresented: Binding(
                    get: { message != nil },
                    set: { if !$0 { message = nil } }
                )) {
                    Button(L("Понятно"), role: .cancel) { message = nil }
                }
        } else {
            content
        }
    }

    private func save() {
        guard !saving, let url = SocialService.shared.imageURL(imageID) else { return }
        saving = true
        Task { @MainActor in
            defer { saving = false }
            let access = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard access == .authorized || access == .limited else {
                message = "Разреши STRAIN сохранять фото в настройках телефона."
                return
            }
            do {
                let data = try await ImagePipeline.shared.originalPhoto(url)
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
                }
                message = "Фото сохранено"
            } catch {
                message = "Не удалось сохранить фото"
            }
        }
    }
}

extension View {
    func saveSocialPhoto(_ imageID: String?) -> some View {
        modifier(SaveSocialPhoto(imageID: imageID))
    }
}

/// Фото по идентификатору. Адрес фото никогда не меняется, поэтому
/// оно кэшируется и второй раз не скачивается и не распаковывается.
struct RemoteImage: View {
    let id: String?
    var contentMode: ContentMode = .fill
    /// Сторона в точках, под которую уменьшить. По умолчанию — ширина экрана.
    var maxPoints: CGFloat = 430
    /// Без серой подложки, пока грузится: под фото уже лежит его маленькая копия.
    var showsPlaceholder = true
    /// Запасное локальное превью (например, кадр из кэшированного MP4 кружка).
    var fallbackImage: UIImage? = nil

    @State private var image: UIImage?
    @State private var failed = false
    @State private var retryNonce = 0
    @Environment(\.displayScale) private var displayScale

    private var url: URL? { SocialService.shared.imageURL(id) }
    private var maxPixel: Int { Int(min(maxPoints * displayScale, 1600)) }
    private var displayedImage: UIImage? {
        image ?? url.flatMap { ImagePipeline.shared.cached($0, maxPixel: maxPixel) } ?? fallbackImage
    }

    var body: some View {
        ZStack {
            if let resolved = displayedImage {
                Group {
                    if contentMode == .fill {
                        Color.clear
                            .overlay {
                                Image(uiImage: resolved)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            }
                            .clipped()
                    } else {
                        Image(uiImage: resolved)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    }
                }
                .transition(.opacity)
            } else if showsPlaceholder {
                placeholder(icon: (url == nil || failed) ? "photo" : nil)
            }
        }
        .animation(.easeOut(duration: 0.18), value: displayedImage != nil)
        .task(id: "\(id ?? "")#\(retryNonce)") {
            failed = false
            guard let url else { image = nil; return }
            if let ready = ImagePipeline.shared.cached(url, maxPixel: maxPixel) {
                image = ready
                return
            }
            let loaded = await ImagePipeline.shared.image(url, maxPixel: maxPixel)
            guard !Task.isCancelled else { return }
            image = loaded
            failed = loaded == nil
        }
        .onChange(of: SocialService.shared.connectionVersion) { _, _ in
            if failed { retryNonce += 1 }
        }
    }

    /// Мерцающая подложка без спиннера: плавно показывает загрузку фото.
    private func placeholder(icon: String?) -> some View {
        ZStack {
            Color.tone(0.12)
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.25))
            } else {
                RemoteImageShimmer()
            }
        }
    }
}

/// При открытии чата превью появляются одновременно с прокруткой к последнему
/// сообщению. Рисуем только блик, без повторяющейся транзакции для разметки.
private struct RemoteImageShimmer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let paused = reduceMotion || scenePhase != .active
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: paused)) { tick in
            let seconds = tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2)
            let phase: Double = paused ? 0 : (1 - cos(Double.pi * seconds)) / 2
            LinearGradient(
                colors: [Color.ink.opacity(0.02), Color.ink.opacity(0.08), Color.ink.opacity(0.02)],
                startPoint: UnitPoint(x: 0, y: 1 - CGFloat(phase)),
                endPoint: UnitPoint(x: 1, y: CGFloat(phase))
            )
            .opacity(0.35 + 0.55 * phase)
        }
    }
}

struct AvatarView: View {
    let imageId: String?
    let username: String
    var size: CGFloat = 44

    var body: some View {
        Group {
            if imageId != nil {
                RemoteImage(id: imageId, maxPoints: size)
            } else {
                ZStack {
                    LinearGradient(colors: [Theme.accent, Theme.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Text(String(username.prefix(1)).uppercased())
                        .font(.strain(size: size * 0.42, weight: .heavy, design: Theme.fontDesign))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.ink.opacity(0.08), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

// MARK: - Медаль

struct Hexagon: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + w * 0.25, y: rect.minY + h * 0.04))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.75, y: rect.minY + h * 0.04))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.75, y: rect.maxY - h * 0.04))
        path.addLine(to: CGPoint(x: rect.minX + w * 0.25, y: rect.maxY - h * 0.04))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

@MainActor
@Observable
private final class MedalMotionTracker {
    static let shared = MedalMotionTracker()

    var roll: Double = 0
    var pitch: Double = 0

    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private var count = 0

    func acquire() {
        count += 1
        guard count == 1, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let attitude = motion?.attitude else { return }
            let nextRoll = min(max(attitude.roll / 0.7, -1), 1)
            let nextPitch = min(max((attitude.pitch - 0.65) / 0.7, -1), 1)
            Task { @MainActor in
                // Плавный low-pass фильтр убирает дрожание руки, блик перетекает мягко.
                let filteredRoll = self.roll + (nextRoll - self.roll) * 0.18
                let filteredPitch = self.pitch + (nextPitch - self.pitch) * 0.18
                if abs(filteredRoll - self.roll) > 0.003 { self.roll = filteredRoll }
                if abs(filteredPitch - self.pitch) > 0.003 { self.pitch = filteredPitch }
            }
        }
    }

    func release() {
        count = max(0, count - 1)
        guard count == 0 else { return }
        manager.stopDeviceMotionUpdates()
        roll = 0
        pitch = 0
    }
}

/// Шестиугольная медаль: цвет — уровень, значок — что за достижение.
struct MedalView: View {
    let kind: AchievementKind?
    let level: Int
    var size: CGFloat = 64

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var trackingMotion = false

    private var tracker: MedalMotionTracker { MedalMotionTracker.shared }
    private var holoActive: Bool { level > 0 && !reduceMotion && scenePhase == .active }

    static func colors(for level: Int) -> [Color] {
        switch level {
        case 1: return [Color(red: 0.80, green: 0.52, blue: 0.32), Color(red: 0.55, green: 0.32, blue: 0.18)]
        case 2: return [Color(red: 0.86, green: 0.88, blue: 0.92), Color(red: 0.55, green: 0.58, blue: 0.64)]
        case 3: return [Color(red: 1.00, green: 0.82, blue: 0.35), Color(red: 0.80, green: 0.55, blue: 0.10)]
        case 4: return [Color(red: 0.55, green: 0.92, blue: 0.95), Color(red: 0.20, green: 0.55, blue: 0.75)]
        case 5: return [Theme.accent, Color(red: 0.55, green: 0.10, blue: 0.45)]
        default: return [Color.tone(0.22), Color.tone(0.14)]
        }
    }

    var body: some View {
        let roll = holoActive ? tracker.roll : 0
        let pitch = holoActive ? tracker.pitch : 0
        let boost = level >= 3 ? 1.35 : 1.0
        ZStack {
            Hexagon()
                .fill(LinearGradient(colors: Self.colors(for: level), startPoint: .topLeading, endPoint: .bottomTrailing))
            if holoActive {
                Hexagon()
                    .fill(
                        LinearGradient(
                            colors: [
                                .clear,
                                Color.white.opacity(0.32 * boost),
                                Color(red: 0.48, green: 0.91, blue: 1.0).opacity(0.24 * boost),
                                Color(red: 1.0, green: 0.62, blue: 0.90).opacity(0.22 * boost),
                                .clear
                            ],
                            startPoint: UnitPoint(x: 0.1 + roll * 0.45, y: 0.05 + pitch * 0.45),
                            endPoint: UnitPoint(x: 0.9 + roll * 0.45, y: 0.95 + pitch * 0.45)
                        )
                    )
                    .blendMode(.screen)
                // Направленный блик по металлической кромке со стороны наклона.
                Hexagon()
                    .strokeBorderCompat(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.75 * min(1.0, boost * 0.85)),
                                Color.ink.opacity(0.18),
                                Color.white.opacity(0.45)
                            ],
                            startPoint: UnitPoint(x: 0.5 - roll * 0.5, y: 0.5 - pitch * 0.5),
                            endPoint: UnitPoint(x: 0.5 + roll * 0.5, y: 0.5 + pitch * 0.5)
                        ),
                        lineWidth: max(1, size * 0.035)
                    )
            } else {
                Hexagon()
                    .strokeBorderCompat(Color.ink.opacity(level > 0 ? 0.35 : 0.08), lineWidth: max(1, size * 0.03))
            }
            Image(systemName: kind?.symbol ?? "questionmark")
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(level > 0 ? Color.ink : Color.ink.opacity(0.3))
                .shadow(color: .black.opacity(level > 0 ? 0.35 : 0), radius: 2, y: 1)
        }
        .frame(width: size, height: size * 0.9)
        .rotation3DEffect(.degrees(roll * 7), axis: (x: 0, y: 1, z: 0))
        .rotation3DEffect(.degrees(-pitch * 7), axis: (x: 1, y: 0, z: 0))
        .onAppear { syncMotion() }
        .onChange(of: holoActive) { _, _ in syncMotion() }
        .onDisappear {
            if trackingMotion {
                MedalMotionTracker.shared.release()
                trackingMotion = false
            }
        }
        .accessibilityLabel(L("\(kind?.title ?? "Медаль"), уровень \(level)"))
    }

    private func syncMotion() {
        if holoActive && !trackingMotion {
            MedalMotionTracker.shared.acquire()
            trackingMotion = true
        } else if !holoActive && trackingMotion {
            MedalMotionTracker.shared.release()
            trackingMotion = false
        }
    }
}

private extension Shape {
    /// `strokeBorder` есть только у `InsettableShape` — для шестиугольника просто обводим внутрь.
    func strokeBorderCompat<S: ShapeStyle>(_ content: S, lineWidth: CGFloat) -> some View {
        stroke(content, lineWidth: lineWidth).padding(lineWidth / 2)
    }
}

// MARK: - Камера

extension UIImage {
    /// Уменьшенная копия. Снимок камеры на 12 Мп в памяти весит под 50 МБ —
    /// пять таких на экране итогов могли выгрузить приложение на старом iPhone.
    func downscaled(maxSide: CGFloat = 2048) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return self }
        let ratio = maxSide / longest
        let target = CGSize(width: (size.width * ratio).rounded(), height: (size.height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// Уменьшенная и отражённая по горизонтали копия — селфи таким, каким его
    /// видно в камере. Уже отражённый кадр второй раз не переворачиваем.
    func mirroredSelfie(maxSide: CGFloat = 2048) -> UIImage {
        switch imageOrientation {
        case .upMirrored, .downMirrored, .leftMirrored, .rightMirrored: return downscaled(maxSide: maxSide)
        default: break
        }
        let ratio = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: (size.width * ratio).rounded(), height: (size.height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { context in
            context.cgContext.translateBy(x: target.width, y: 0)
            context.cgContext.scaleBy(x: -1, y: 1)
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

/// Съёмка прямо из приложения: не нужно уходить в «Камеру» и потом искать фото в галерее.
struct CameraPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onImage: (UIImage) -> Void

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = Self.isAvailable ? .camera : .photoLibrary
        if Self.isAvailable { picker.cameraCaptureMode = .photo }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(isPresented: $isPresented, onImage: onImage) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let isPresented: Binding<Bool>
        let onImage: (UIImage) -> Void

        init(isPresented: Binding<Bool>, onImage: @escaping (UIImage) -> Void) {
            self.isPresented = isPresented
            self.onImage = onImage
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                // Фронталка отдаёт кадр не зеркальным, и лицо выглядит непривычно
                // перекошенным. Сохраняем, как было в превью, — как «Зеркальная
                // фронтальная камера» в настройках iPhone, только для всех сразу.
                let selfie = picker.sourceType == .camera && picker.cameraDevice == .front
                onImage(selfie ? image.mirroredSelfie() : image)
            }
            isPresented.wrappedValue = false
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            isPresented.wrappedValue = false
        }
    }
}

extension View {
    /// Камера на весь экран. Чёрный фон под ней — чтобы не мелькал экран итогов.
    func cameraSheet(isPresented: Binding<Bool>, onImage: @escaping (UIImage) -> Void) -> some View {
        fullScreenCover(isPresented: isPresented) {
            CameraPicker(isPresented: isPresented, onImage: onImage)
                .ignoresSafeArea()
                .background(Color.black.ignoresSafeArea())
                .preferredColorScheme(.dark)
        }
    }
}

// MARK: - Мелочи

struct SocialStat: View {
    let value: String
    let title: String

    var body: some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.strain(size: 22, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(.ink)
                .contentTransition(.numericText())
            Text(title)
                .font(.strain(size: 13, weight: .medium))
                .foregroundStyle(Color.ink.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
    }
}

struct FollowButton: View {
    let isFollowing: Bool
    var compact = false
    let action: () -> Void

    var body: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        }) {
            Text(isFollowing ? L("Вы подписаны") : L("Подписаться"))
                .font(.strain(size: compact ? 13 : 16, weight: .bold))
                .foregroundStyle(isFollowing ? Color.ink : Color.canvas)
                .padding(.horizontal, compact ? 14 : 0)
                .frame(maxWidth: compact ? nil : .infinity)
                .frame(height: compact ? 32 : 50)
                .background(isFollowing ? Color.tone(0.16) : Color.ink, in: RoundedRectangle(cornerRadius: compact ? 16 : 18, style: .continuous))
                // Подписался — кнопка плавно темнеет, а не перескакивает.
                .animation(Motion.snappy, value: isFollowing)
        }
        .buttonStyle(.pressable)
    }
}

/// Плашка ошибки с кнопкой повтора — общая для ленты и профилей.
struct SocialErrorCard: View {
    let message: String
    var retry: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.5))
            Text(L("Не удалось загрузить данные")).font(.strain(.headline))
            Text(L(message))
                .font(.strain(size: 14))
                .foregroundStyle(Color.ink.opacity(0.65))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let retry {
                Button(action: retry) {
                    Text(L("Повторить")).frame(maxWidth: .infinity, minHeight: 46)
                        .background(Color.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                        .contentShape(Rectangle())
                }
                    .buttonStyle(.pressableQuiet)
                    .font(.strain(size: 15, weight: .bold))
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}


extension View {
    /// A single keyboard-aware footer instead of independent floating controls.
    func socialInputSurface() -> some View {
        frame(maxWidth: .infinity)
            .background(.bar)
            .overlay(alignment: .top) {
                Divider().allowsHitTesting(false)
            }
    }
}
