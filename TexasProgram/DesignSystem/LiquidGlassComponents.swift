import SwiftUI

// MARK: - Стили Жидкого Стекла (Liquid Glass)

struct LiquidGlassBackground: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var cornerRadius: CGFloat = 32
    var glowColor: Color = Theme.accent
    var glowIntensity: Double = 0.15

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(scheme == .dark ? Color.black.opacity(0.68) : Color.white.opacity(0.45))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(Color.ink.opacity(scheme == .dark ? 0.10 : 0.08), lineWidth: 1)
                    }
                    .shadow(color: Color.black.opacity(scheme == .dark ? 0.42 : 0.10), radius: 18, x: 0, y: 8)
            }
    }
}

extension View {
    func liquidGlass(cornerRadius: CGFloat = 32, glowColor: Color = Theme.accent, glowIntensity: Double = 0.15) -> some View {
        modifier(LiquidGlassBackground(cornerRadius: cornerRadius, glowColor: glowColor, glowIntensity: glowIntensity))
    }
}

// MARK: - Прозрачное стекло, как в iOS 26

/// Настройка «Прозрачное стекло, как в iOS 26».
///
/// В iOS 27 Apple по умолчанию сделала жидкое стекло матовее: системное
/// `.regular` сильнее размывает то, что под ним, и панели выглядят запотевшими.
/// Прозрачное `.clear` осталось таким, как в iOS 26: сквозь него видно ленту,
/// а края преломляют свет. Включено — панель вкладок и кнопки поверх экрана из
/// `.clear`, выключено — из системного `.regular`, как задумано в iOS 27.
/// До iOS 26 и в сборке без её SDK стекло нарисовано, и настройка ни на что не влияет.
enum GlassPreference {
    static let storageKey = "glass_clear_enabled"

    /// Затемнение прозрачного стекла под текстом и иконками. Без него белое на
    /// светлом фото не прочитать, а с более сильным стекло превращается в плашку.
    static let dimming: Double = 0.3

    /// Есть ли настоящее стекло: собрано Xcode 26 и запущено на iOS 26.
    static var isSupported: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }
}

#if compiler(>=6.2)
@available(iOS 26.0, *)
extension GlassPreference {
    /// Стекло плавающей плашки или кнопки. Затемнение — только у прозрачного:
    /// матовое и так глушит то, что под ним. В светлой теме прозрачное стекло
    /// не темнеет, а чуть белеет: на нём тёмный текст и значки.
    static func glass(clear: Bool, dimming: Double = GlassPreference.dimming, interactive: Bool = false, light: Bool = false) -> Glass {
        var glass = clear ? Glass.clear : Glass.regular
        if clear && dimming > 0 {
            glass = glass.tint(light ? Color.white.opacity(dimming * 0.9) : Color.black.opacity(dimming))
        }
        if interactive {
            glass = glass.interactive()
        }
        return glass
    }
}
#endif

/// Стекло плавающей плашки или кнопки. Модификатор, а не функция: у него свой
/// `@AppStorage`, и переключатель в настройках меняет стекло сразу, без перезапуска.
struct FloatingGlass<S: Shape>: ViewModifier {
    private let shape: S
    private let enabled: Bool
    private let interactive: Bool
    private let dimming: Double
    @AppStorage(GlassPreference.storageKey) private var clearGlass = true
    @Environment(\.colorScheme) private var scheme

    init(shape: S, enabled: Bool, interactive: Bool, dimming: Double) {
        self.shape = shape
        self.enabled = enabled
        self.interactive = interactive
        self.dimming = dimming
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if !enabled {
            content
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                content.glassEffect(
                    GlassPreference.glass(clear: clearGlass, dimming: dimming, interactive: interactive, light: scheme == .light),
                    in: shape
                )
            } else {
                material(content)
            }
            #else
            material(content)
            #endif
        }
    }

    /// До iOS 26 — матовое стекло с тонкой кромкой.
    private func material(_ content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.stroke(Color.ink.opacity(0.12), lineWidth: 1))
    }
}

extension View {
    /// Жидкое стекло под плавающей плашкой или кнопкой поверх экрана: в переписке,
    /// в просмотре фото, над панелью вкладок. Прозрачное, как в iOS 26, или
    /// матовое — по настройке; до iOS 26 — матовое стекло с тонкой кромкой.
    ///
    /// `interactive` — стекло само пружинит и подсвечивается под пальцем, как
    /// системные кнопки. Только для обычных кнопок: у вью со своим ведением пальца
    /// (микрофон, панель вкладок) оно могло бы забрать касание себе.
    /// Внутрь ячеек прокрутки стекло не ставить: на каждой ячейке оно считало бы
    /// фон заново, и прокрутка тормозила бы.
    func chatGlass<S: Shape>(
        _ shape: S,
        enabled: Bool = true,
        interactive: Bool = false,
        dimming: Double = GlassPreference.dimming
    ) -> some View {
        modifier(FloatingGlass(shape: shape, enabled: enabled, interactive: interactive, dimming: dimming))
    }

    /// Чистое системное жидкое стекло Apple (iOS 26 `.regular`), идентичное системной
    /// навигационной панели и iMessage. Используется в нижней панели переписки и
    /// элементах записи кружков; до iOS 26 — системный `.ultraThinMaterial`.
    func appleBarGlass<S: Shape>(
        _ shape: S,
        enabled: Bool = true,
        interactive: Bool = false,
        tint: Color? = nil
    ) -> some View {
        modifier(AppleBarGlass(shape: shape, enabled: enabled, interactive: interactive, tint: tint))
    }
}

private struct AppleBarGlass<S: Shape>: ViewModifier {
    let shape: S
    let enabled: Bool
    let interactive: Bool
    let tint: Color?

    @ViewBuilder
    func body(content: Content) -> some View {
        if !enabled {
            content
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                content.glassEffect(makeGlass(), in: shape)
            } else {
                fallback(content)
            }
            #else
            fallback(content)
            #endif
        }
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private func makeGlass() -> Glass {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint) }
        if interactive { glass = glass.interactive() }
        return glass
    }
    #endif

    @ViewBuilder
    private func fallback(_ content: Content) -> some View {
        if let tint {
            content
                .background(tint, in: shape)
                .overlay(shape.stroke(Color.white.opacity(0.18), lineWidth: 0.75))
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(Color.ink.opacity(0.12), lineWidth: 0.75))
        }
    }
}

/// Соседние стеклянные кнопки и плашки — в одном `GlassEffectContainer`.
///
/// Стекло тяжёлое для видеокарты: в общем контейнере система рисует соседей за
/// один проход с общим фоном, а не считает размытие под каждой кнопкой заново.
/// Заодно стекло не пытается смотреть сквозь соседнее — этого оно не умеет.
/// `spacing` меньше зазоров между кнопками: на таком расстоянии стекло соседей
/// начинает сливаться в одну каплю, а в покое кнопки должны быть отдельными.
struct GlassGroup<Content: View>: View {
    private let spacing: CGFloat
    private let content: Content

    init(spacing: CGFloat = 2, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// MARK: - Слайдер подтверждения удаления (Slide to Confirm)

struct SlideToConfirmView: View {
    let title: String
    var finishing = false
    private var tint: Color { finishing ? Theme.accent : Theme.record }
    var onProgress: (CGFloat) -> Void = { _ in }
    let onConfirm: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragOffset: CGFloat = 0
    @State private var isDragging = false
    @State private var isArmed = false
    @State private var isConfirmed = false
    @State private var shimmerPhase: CGFloat = -1.2
    @State private var chevronPulse = false

    private let height: CGFloat = 58
    private let thumbWidth: CGFloat = 82
    private let inset: CGFloat = 4

    var body: some View {
        GeometryReader { proxy in
            let maxDrag = max(1, proxy.size.width - thumbWidth - inset * 2)
            let progress = min(1, max(0, dragOffset / maxDrag))
            let progressDouble = Double(progress)
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            let thumbShape = RoundedRectangle(cornerRadius: 18, style: .continuous)
            let fillWidth = thumbWidth + dragOffset + inset
            let fillColor: Color = tint.opacity(0.20 + 0.68 * progressDouble)
            let borderColor: Color = progress > 0.02
                ? tint.opacity(0.18 + 0.62 * progressDouble)
                : Color.ink.opacity(0.08)
            let baseTitle: Text = Text(L(title)).font(AppFont.font(finishing ? 13 : 15, weight: .bold))
            let titleLabel: Text = baseTitle.tracking(finishing ? 0.6 : 2.0)

            ZStack(alignment: .leading) {
                // Базовая подложка слайдера
                shape
                    .fill(Color.tone(0.16))

                // Растущая красная полоса подтверждения вслед за ползунком
                if progress > 0.005 {
                    shape
                        .fill(fillColor)
                        .frame(width: min(proxy.size.width, max(thumbWidth + inset, fillWidth)))
                }

                // Текст с бегущим бликом в покое и плавным растворением при сдвиге
                HStack {
                    Spacer(minLength: thumbWidth + 4)
                    titleLabel
                        .foregroundStyle(Color.ink.opacity(0.62))
                        .overlay {
                            if !isDragging && !isConfirmed && !reduceMotion {
                                GeometryReader { textGeo in
                                    LinearGradient(
                                        colors: [.clear, Color.ink.opacity(0.95), .clear],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                    .frame(width: max(44, textGeo.size.width * 0.55))
                                    .offset(x: shimmerPhase * textGeo.size.width)
                                }
                                .mask(titleLabel)
                            }
                        }
                        .offset(x: dragOffset * 0.14)
                        .opacity(max(0, 1 - progressDouble * 2.3))
                    Spacer()
                }
                .allowsHitTesting(false)

                // Ползунок с живой пружиной и переключением стрелок в корзину на пороге
                ZStack {
                    Image(systemName: isArmed || isConfirmed ? (finishing ? "checkmark" : "trash.fill") : "chevron.right.2")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(isArmed || isConfirmed ? Color.white : Color.canvas)
                        .contentTransition(.symbolEffect(.replace))
                        .offset(x: (!isDragging && !isArmed && !isConfirmed && !reduceMotion && chevronPulse) ? 3.5 : 0)
                }
                .frame(width: thumbWidth, height: height - inset * 2)
                .background(
                    isArmed || isConfirmed ? tint : Color.ink,
                    in: thumbShape
                )
                .scaleEffect(isDragging && !reduceMotion ? (isArmed ? 1.05 : 1.02) : 1)
                .shadow(color: Color.black.opacity(0.32), radius: isDragging ? 12 : 6, x: 0, y: isDragging ? 4 : 2)
                .offset(x: inset + dragOffset)
                .animation(Motion.maybe(Motion.bouncy, reduce: reduceMotion), value: isArmed)
                .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: isDragging)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard !isConfirmed else { return }
                            if !isDragging {
                                isDragging = true
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            let clamped = min(max(0, value.translation.width), maxDrag)
                            dragOffset = clamped
                            let nextProgress = clamped / maxDrag
                            onProgress(nextProgress)
                            let armedNow = nextProgress >= 0.76
                            if armedNow != isArmed {
                                isArmed = armedNow
                                UIImpactFeedbackGenerator(style: armedNow ? .medium : .light).impactOccurred()
                            }
                        }
                        .onEnded { _ in
                            guard !isConfirmed else { return }
                            isDragging = false
                            if dragOffset >= maxDrag * 0.76 {
                                withAnimation(Motion.maybe(Motion.bouncy, reduce: reduceMotion)) {
                                    dragOffset = maxDrag
                                    isArmed = true
                                    isConfirmed = true
                                }
                                onProgress(1)
                                UINotificationFeedbackGenerator().notificationOccurred(finishing ? .success : .warning)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
                                    onConfirm()
                                }
                            } else {
                                withAnimation(Motion.maybe(.spring(response: 0.42, dampingFraction: 0.72), reduce: reduceMotion)) {
                                    dragOffset = 0
                                    isArmed = false
                                }
                                onProgress(0)
                            }
                        }
                )
            }
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(borderColor, lineWidth: 1)
            )
        }
        .frame(height: height)
        .onAppear {
            guard !reduceMotion else { return }
            shimmerPhase = -1.2
            withAnimation(.easeInOut(duration: 1.85).repeatForever(autoreverses: false)) {
                shimmerPhase = 1.6
            }
            withAnimation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true)) {
                chevronPulse = true
            }
        }
    }
}
