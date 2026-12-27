import SwiftUI
import UIKit

// MARK: - Единый тактильный движок (Apple Taptic Engine)

@MainActor
enum Haptics {
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let softGenerator = UIImpactFeedbackGenerator(style: .soft)
    private static let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private static let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private static let heavyGenerator = UIImpactFeedbackGenerator(style: .heavy)
    private static let rigidGenerator = UIImpactFeedbackGenerator(style: .rigid)
    private static let notificationGenerator = UINotificationFeedbackGenerator()

    static func tick() {
        selectionGenerator.selectionChanged()
        selectionGenerator.prepare()
    }

    static func soft(_ intensity: CGFloat = 0.45) {
        softGenerator.impactOccurred(intensity: intensity)
        softGenerator.prepare()
    }

    static func light(_ intensity: CGFloat = 0.72) {
        lightGenerator.impactOccurred(intensity: intensity)
        lightGenerator.prepare()
    }

    static func medium(_ intensity: CGFloat = 0.85) {
        mediumGenerator.impactOccurred(intensity: intensity)
        mediumGenerator.prepare()
    }

    static func heavy(_ intensity: CGFloat = 0.95) {
        heavyGenerator.impactOccurred(intensity: intensity)
        heavyGenerator.prepare()
    }

    static func rigid(_ intensity: CGFloat = 0.75) {
        rigidGenerator.impactOccurred(intensity: intensity)
        rigidGenerator.prepare()
    }

    static func success() {
        notificationGenerator.notificationOccurred(.success)
        notificationGenerator.prepare()
    }

    static func warning() {
        notificationGenerator.notificationOccurred(.warning)
        notificationGenerator.prepare()
    }

    static func error() {
        notificationGenerator.notificationOccurred(.error)
        notificationGenerator.prepare()
    }
}

private struct ConversationScrollMetrics: Equatable {
    var bottom: CGFloat?
    var viewport: CGFloat?
}

private struct ConversationScrollMetricsKey: PreferenceKey {
    static var defaultValue: ConversationScrollMetrics { ConversationScrollMetrics() }
    static func reduce(value: inout ConversationScrollMetrics, nextValue: () -> ConversationScrollMetrics) {
        let next = nextValue()
        value.bottom = next.bottom ?? value.bottom
        value.viewport = next.viewport ?? value.viewport
    }
}

extension View {
    /// Bounds of the content, measured in its conversation's visible scroll area.
    @ViewBuilder
    func conversationContentBounds(in space: String) -> some View {
        if #available(iOS 18.0, *) {
            self
        } else {
            background {
                GeometryReader { geometry in
                    Color.clear.preference(key: ConversationScrollMetricsKey.self, value: ConversationScrollMetrics(
                        bottom: geometry.frame(in: .named(space)).maxY
                    ))
                }
            }
        }
    }

    /// Track proximity without storing a changing scroll offset in the screen state.
    @ViewBuilder
    func conversationScrollPosition(_ followingLatest: Binding<Bool>, in space: String) -> some View {
        if #available(iOS 18.0, *) {
            onScrollGeometryChange(for: Bool.self) { geo in
                geo.visibleRect.maxY >= geo.contentSize.height - 100
            } action: { _, next in
                if followingLatest.wrappedValue != next {
                    followingLatest.wrappedValue = next
                }
            }
        } else {
            coordinateSpace(name: space)
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(key: ConversationScrollMetricsKey.self, value: ConversationScrollMetrics(viewport: geometry.size.height))
                    }
                }
                .onPreferenceChange(ConversationScrollMetricsKey.self) { metrics in
                    if let bottom = metrics.bottom, let height = metrics.viewport {
                        let next = bottom <= height + 100
                        if followingLatest.wrappedValue != next {
                            followingLatest.wrappedValue = next
                        }
                    }
                }
        }
    }
}

// MARK: - Карточка

struct CardView<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    private let padding: CGFloat
    private let spacing: CGFloat
    private let cornerRadius: CGFloat
    private let content: Content

    init(padding: CGFloat = 18, spacing: CGFloat = 14, cornerRadius: CGFloat = 24, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.spacing = spacing
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface(scheme), in: shape)
            .overlay(shape.strokeBorder(Theme.hairline(scheme), lineWidth: 1))
    }
}

/// Карточка с подсвеченной градиентной рамкой — для «следующего» элемента.
/// Свечение статичное: анимация радиуса тени пересобирала слой на каждом кадре.
struct HighlightCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    private let gradient: LinearGradient
    private let glow: Color
    private let content: Content

    init(gradient: LinearGradient = Theme.accentGradient, glow: Color = Theme.accent, @ViewBuilder content: () -> Content) {
        self.gradient = gradient
        self.glow = glow
        self.content = content()
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 26, style: .continuous) }

    /// «Следующее» не подсвечивают рамкой и свечением — карточка такая же,
    /// как все, выделяет её содержимое.
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface(scheme), in: shape)
    }
}

// MARK: - Кнопки

struct PressableStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var scale: CGFloat = 0.968
    var haptic: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(Motion.maybe(configuration.isPressed ? Motion.press : Motion.release, reduce: reduceMotion), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { wasPressed, isPressed in
                if !wasPressed && isPressed && haptic {
                    Haptics.soft(0.42)
                }
            }
    }
}

extension ButtonStyle where Self == PressableStyle {
    static var pressable: PressableStyle { PressableStyle() }
    static var pressableQuiet: PressableStyle { PressableStyle(haptic: false) }
}

struct GradientButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var gradient: LinearGradient = Theme.accentGradient
    var glow: Color = Theme.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.strain(.headline, weight: .bold))
            .foregroundStyle(.white)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background(gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(Motion.maybe(configuration.isPressed ? Motion.press : Motion.release, reduce: reduceMotion), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { wasPressed, isPressed in
                if !wasPressed && isPressed {
                    Haptics.light(0.65)
                }
            }
    }
}

extension ButtonStyle where Self == GradientButtonStyle {
    static var gradientProminent: GradientButtonStyle { GradientButtonStyle() }
}

// MARK: - Кольцо прогресса

struct RingProgress<Label: View>: View {
    private let value: Double
    private let lineWidth: CGFloat
    private let gradient: LinearGradient
    private let label: Label
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animated: Double = 0

    init(value: Double, lineWidth: CGFloat = 14, gradient: LinearGradient = Theme.accentGradient, @ViewBuilder label: () -> Label) {
        self.value = value.isFinite ? min(max(value, 0), 1) : 0
        self.lineWidth = lineWidth
        self.gradient = gradient
        self.label = label()
    }

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.09), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            Circle()
                .trim(from: 0, to: min(max(animated, 0), 1))
                .stroke(gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            label
        }
        .onAppear {
            if reduceMotion { animated = value } else {
                withAnimation(.easeOut(duration: 0.55)) { animated = value }
            }
        }
        .onChange(of: value) { _, newValue in
            withAnimation(Motion.maybe(Motion.card, reduce: reduceMotion)) { animated = newValue }
        }
    }
}

// MARK: - Линейный индикатор

struct LineMeter: View {
    let value: Double
    var gradient: LinearGradient = Theme.accentGradient
    var height: CGFloat = 8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animated: Double = 0

    private var target: Double { value.isFinite ? min(max(value, 0), 1) : 0 }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.09))
                Capsule()
                    .fill(gradient)
                    .frame(width: max(0, proxy.size.width * min(max(animated, 0), 1)))
            }
        }
        .frame(height: height)
        .onAppear {
            if reduceMotion { animated = target } else {
                withAnimation(.easeOut(duration: 0.45)) { animated = target }
            }
        }
        .onChange(of: target) { _, newValue in
            withAnimation(Motion.maybe(Motion.card, reduce: reduceMotion)) { animated = newValue }
        }
    }
}

// MARK: - Бейдж

struct TagBadge: View {
    let text: String
    var systemImage: String?
    var gradient: LinearGradient = Theme.accentGradient

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage { Image(systemName: systemImage).font(.caption2.weight(.bold)) }
            Text(text).font(.strain(.caption, weight: .semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .foregroundStyle(.white)
        .background(gradient, in: Capsule())
    }
}

struct OutlineBadge: View {
    let text: String
    var tint: Color = Theme.accent

    var body: some View {
        Text(text)
            .font(.strain(.caption, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(tint)
            .background(tint.opacity(0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.35), lineWidth: 1))
    }
}

// MARK: - Заголовок экрана

struct ScreenHeader: View {
    let eyebrow: String
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(eyebrow.uppercased())
                .font(.strain(.caption, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(Color.ink.opacity(0.5))
            Text(title)
                .font(.strain(size: 32, weight: .heavy, design: Theme.fontDesign))
            if let subtitle {
                Text(subtitle).font(.strain(.subheadline)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Появление и прокрутка

/// Первые элементы мягко выплывают каскадом с живой пружиной Apple.
private struct AppearIn: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .scaleEffect(shown || reduceMotion ? 1 : 0.97)
            .onAppear {
                guard !shown else { return }
                if reduceMotion || index > 5 {
                    shown = true
                } else {
                    let delay = Double(max(0, index)) * 0.042
                    withAnimation(.spring(response: 0.44, dampingFraction: 0.82).delay(delay)) {
                        shown = true
                    }
                }
            }
    }
}

/// Затухание карточек у края экрана. Только opacity и scale — обе операции
/// выполняет композитор, в отличие от размытия.
private struct SoftScroll: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.scrollTransition(.interactive, axis: .vertical) { view, phase in
                view
                    .opacity(phase.isIdentity ? 1 : 0.55)
                    .scaleEffect(phase.isIdentity ? 1 : 0.98)
            }
        }
    }
}

extension View {
    /// Короткое появление первых элементов.
    func appearIn(_ index: Int) -> some View { modifier(AppearIn(index: index)) }

    /// Мягкое затухание и уменьшение при уходе за край экрана.
    func softScroll() -> some View { modifier(SoftScroll()) }
}
