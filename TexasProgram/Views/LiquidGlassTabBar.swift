import SwiftUI

enum MainTabItem: String, CaseIterable, Identifiable {
    case workout = "Тренировка"
    case progress = "Прогресс"
    case nutrition = "Питание"
    case community = "Сообщество"

    var id: String { rawValue }

    /// Контурная иконка — так вкладка выглядит вне линзы.
    var icon: String {
        switch self {
        case .workout: return "dumbbell"
        case .progress: return "chart.bar"
        case .nutrition: return "fork.knife"
        case .community: return "person.2"
        }
    }

    /// Залитая — то, что видно сквозь линзу.
    /// У вилки с ножом залитого варианта нет — она и так сплошная.
    var selectedIcon: String { self == .nutrition ? icon : icon + ".fill" }

    var index: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

// MARK: - Повторное нажатие на вкладку

/// Повторное нажатие на открытую вкладку, как в приложениях iPhone: открытый
/// внутри экран закрывается, а начальный экран едет наверх. Вкладки слушают
/// свой счётчик и сами решают, что для них «начало».
@Observable
@MainActor
final class TabReselection {
    static let shared = TabReselection()

    private(set) var counts: [MainTabItem: Int] = [:]
    @ObservationIgnored private var scrollViews: [MainTabItem: WeakScrollView] = [:]

    private struct WeakScrollView { weak var view: UIScrollView? }

    func fire(_ tab: MainTabItem) { counts[tab, default: 0] += 1 }

    func count(of tab: MainTabItem) -> Int { counts[tab] ?? 0 }

    func register(_ view: UIScrollView, for tab: MainTabItem) {
        scrollViews[tab] = WeakScrollView(view: view)
    }

    /// Лента начального экрана — к самому верху, как по нажатию на часы:
    /// крупный заголовок раскрывается обратно.
    func scrollToTop(_ tab: MainTabItem) {
        guard let view = scrollViews[tab]?.view else { return }
        let top = CGPoint(x: -view.adjustedContentInset.left, y: -view.adjustedContentInset.top)
        guard abs(view.contentOffset.y - top.y) > 0.5 else { return }
        view.setContentOffset(top, animated: true)
    }
}

extension View {
    /// Метка начального экрана вкладки: по повторному нажатию его лента едет наверх.
    /// Ставится на содержимое прокрутки, а не на саму прокрутку.
    @MainActor
    func tabScrollAnchor(_ tab: MainTabItem) -> some View {
        background(TabScrollFinder(tab: tab).frame(width: 0, height: 0).allowsHitTesting(false))
    }

    /// Повторное нажатие на эту вкладку.
    @MainActor
    func onTabReselect(_ tab: MainTabItem, perform action: @escaping () -> Void) -> some View {
        onChange(of: TabReselection.shared.count(of: tab)) { _, _ in action() }
    }
}

/// Находит прокрутку, внутри которой лежит, и отдаёт её вкладке.
private struct TabScrollFinder: UIViewRepresentable {
    let tab: MainTabItem

    func makeUIView(context: Context) -> FinderView { FinderView(tab: tab) }

    func updateUIView(_ view: FinderView, context: Context) {}

    final class FinderView: UIView {
        let tab: MainTabItem

        init(tab: MainTabItem) {
            self.tab = tab
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { return nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            var parent = superview
            while let current = parent, !(current is UIScrollView) { parent = current.superview }
            if let scroll = parent as? UIScrollView { TabReselection.shared.register(scroll, for: tab) }
        }
    }
}

/// A drag previews the tab under the lens. The screen changes once, on release.
struct LiquidGlassTabBar: View {
    @Binding var selectedTab: MainTabItem
    /// Вкладки с красной точкой: например, «Друзья» с непрочитанными сообщениями.
    var badges: Set<MainTabItem> = []
    /// Нажали на уже открытую вкладку — вернуть её к началу.
    var onReselect: (MainTabItem) -> Void = { _ in }
    /// Только для снимков экрана: линза поднята в этой точке, будто под пальцем.
    /// В приложении всегда `nil`.
    var liftedAt: CGFloat? = nil
    var body: some View {
        TabGlassHost(selectedTab: $selectedTab, badges: badges, onReselect: onReselect, liftedAt: liftedAt)
            .frame(height: 56)
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
    }
}

// A separate transparent host gives the sampler one known layer to exclude.
// Only the narrow strip behind the bar is retained, for the current interaction.
@MainActor
private final class TabBackdrop {
    weak var host: UIView?
    static let margin: CGFloat = 12

    func capture() -> UIImage? {
        guard let host, let window = host.window, !host.bounds.isEmpty else { return nil }
        let region = host.convert(host.bounds.insetBy(dx: -Self.margin, dy: -Self.margin), to: window)
        let format = UIGraphicsImageRendererFormat()
        format.scale = window.screen.scale
        return UIGraphicsImageRenderer(size: region.size, format: format).image { renderer in
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let wasHidden = host.layer.isHidden
            host.layer.isHidden = true
            defer {
                host.layer.isHidden = wasHidden
                CATransaction.commit()
            }
            let context = renderer.cgContext
            context.translateBy(x: -region.minX, y: -region.minY)
            window.layer.render(in: context)
        }
    }
}

private struct TabGlassHost: UIViewControllerRepresentable {
    @Binding var selectedTab: MainTabItem
    let badges: Set<MainTabItem>
    let onReselect: (MainTabItem) -> Void
    let liftedAt: CGFloat?

    func makeCoordinator() -> TabBackdrop { TabBackdrop() }

    private func bar(_ source: TabBackdrop) -> TabGlassContent {
        TabGlassContent(selectedTab: $selectedTab, badges: badges, onReselect: onReselect,
                        liftedAt: liftedAt, backdrop: source)
    }

    func makeUIViewController(context: Context) -> UIHostingController<TabGlassContent> {
        let host = UIHostingController(rootView: bar(context.coordinator))
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        host.view.isOpaque = false
        host.view.clipsToBounds = false
        context.coordinator.host = host.view
        return host
    }

    func updateUIViewController(_ host: UIHostingController<TabGlassContent>, context: Context) {
        host.rootView = bar(context.coordinator)
    }
}

private struct TabGlassContent: View {
    @Binding var selectedTab: MainTabItem
    let badges: Set<MainTabItem>
    let onReselect: (MainTabItem) -> Void
    let liftedAt: CGFloat?
    let backdrop: TabBackdrop
    @State private var backdropImage: UIImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Прозрачное стекло, как в iOS 26, или матовое системное — по настройке.
    @AppStorage(GlassPreference.storageKey) private var clearGlass = true
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// С чего началось касание: на какой вкладке, была ли она уже открыта и
    /// уводил ли палец на соседние. Новое касание узнаём по точке начала.
    @State private var press: Press?

    private struct Press {
        let start: CGPoint
        let tab: MainTabItem
        let wasSelected: Bool
        var wandered = false
    }

    /// Где палец и с какой скоростью едет. `GestureState` сбрасывается сам,
    /// даже если жест отменила система, — линза не залипнет поднятой.
    @GestureState(resetTransaction: Transaction(animation: TabGlassContent.settle))
    private var touch: Touch? = nil

    private struct Touch: Equatable {
        var x: CGFloat
        var velocity: CGFloat
        var index: Int
    }

    /// Мягкая посадка линзы с коротким упругим доводом.
    static let settle = Animation.spring(response: 0.32, dampingFraction: 0.86)
    /// Подъём линзы в момент касания.
    private static let lift = Animation.spring(response: 0.24, dampingFraction: 0.82)
    /// Слежение за пальцем: почти без задержки, но не рывками.
    private static let follow = Animation.interactiveSpring(response: 0.095, dampingFraction: 0.96)

    private let tabs = MainTabItem.allCases
    private let barHeight: CGFloat = 56
    private let restLensHeight: CGFloat = 50
    /// На сколько поднятая линза выходит за верх и низ панели.
    private let overhang: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            let layout = Layout(width: proxy.size.width, count: tabs.count)
            bar(layout)
        }
        .frame(height: barHeight)
        // Лёгкий удар при касании, щелчок на каждой пересечённой вкладке и мягкая
        // посадка, когда отпускаешь.
        .sensoryFeedback(trigger: touch?.index) { old, new in
            switch (old, new) {
            case (nil, .some): return .impact(weight: .light)
            case let (.some(a), .some(b)) where a != b: return .selection
            case (.some, nil): return .impact(flexibility: .soft, intensity: 0.7)
            default: return nil
            }
        }
    }

    // MARK: - Раскладка

    private struct Layout {
        let width: CGFloat
        let count: Int

        var item: CGFloat { width / CGFloat(max(count, 1)) }

        func center(of index: Int) -> CGFloat { item * (CGFloat(index) + 0.5) }

        func index(at x: CGFloat) -> Int {
            guard item > 0 else { return 0 }
            return min(max(Int(x / item), 0), count - 1)
        }
    }

    private struct Lens {
        let midX: CGFloat
        let width: CGFloat
        let height: CGFloat
        let lifted: Bool
    }

    private func lens(in layout: Layout) -> Lens {
        guard let x = touch?.x ?? liftedAt else {
            return Lens(
                midX: layout.center(of: selectedTab.index),
                width: max(layout.item - 2, 0),
                height: restLensHeight,
                lifted: false
            )
        }
        let velocity: CGFloat = touch?.velocity ?? 0
        // Растяжение по скорости: быстро ведёшь — капля вытягивается и сплющивается.
        let stretch = reduceMotion ? 0 : min(abs(velocity) / 4200, 0.12)
        // Поднятая линза шире вкладки, как у REBRN: под её краем видно соседей.
        let width = (layout.item * 1.42) * (1 + stretch)
        let height = (barHeight + overhang * 2) * (1 - stretch * 0.4)
        let half = width / 2
        let midX = min(max(x, half - 3), layout.width - half + 3)
        return Lens(midX: midX, width: width, height: height, lifted: true)
    }

    // MARK: - Панель

    private func bar(_ layout: Layout) -> some View {
        let lens = lens(in: layout)
        let focus = lens.lifted ? layout.index(at: lens.midX) : selectedTab.index
        return ZStack {
            dock
            opticalSurface(lens, layout: layout)

            TabIconRow(focus: nil, badges: badges, height: barHeight)
                .equatable()
                .mask { hole(for: lens) }
            TabIconRow(focus: focus, badges: badges, height: barHeight)
                .equatable()
                .modifier(TabLensOptics(midX: lens.midX, width: lens.width, height: lens.height,
                                        midY: barHeight / 2, rim: false, enabled: lens.lifted && !reduceTransparency))
                .mask { lensShape(lens) }
        }
        .frame(width: layout.width, height: barHeight)
        .contentShape(Capsule(style: .continuous))
        .gesture(drag(layout))
        .animation(reduceMotion ? nil : Self.settle, value: selectedTab)
        .transaction { if reduceMotion { $0.animation = nil } }
        .onChange(of: touch != nil) { _, touching in if !touching { press = nil } }
        .accessibilityRepresentation {
            HStack {
                ForEach(tabs) { tab in
                    Button(L(tab.rawValue)) {
                        if tab == selectedTab { onReselect(tab) } else { selectedTab = tab }
                    }
                    .accessibilityAddTraits(tab == selectedTab ? .isSelected : [])
                }
            }
        }
    }

    private func drag(_ layout: Layout) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($touch) { value, state, transaction in
                transaction.animation = reduceMotion ? nil : (state == nil ? Self.lift : Self.follow)
                state = Touch(
                    x: value.location.x,
                    velocity: value.velocity.width,
                    index: layout.index(at: value.location.x)
                )
            }
            .onChanged { value in
                let first = tabs[layout.index(at: value.startLocation.x)]
                if press?.start != value.startLocation {
                    if !reduceTransparency { backdropImage = backdrop.capture() }
                    press = Press(start: value.startLocation, tab: first, wasSelected: first == selectedTab)
                }
                if layout.index(at: value.location.x) != first.index { press?.wandered = true }
            }
            .onEnded { value in
                let tab = tabs[layout.index(at: value.location.x)]
                // Нажали на открытую вкладку и никуда не уводили палец — это «к началу».
                let reselected = press.map { $0.wasSelected && !$0.wandered && $0.tab == tab } ?? false
                press = nil
                if tab != selectedTab { selectedTab = tab }
                if reselected { onReselect(tab) }
            }
    }

    private var dock: some View {
        let shape = Capsule(style: .continuous)
        return shape
            .fill(reduceTransparency ? Color(white: 0.18) : Color(white: 0.48).opacity(clearGlass ? 0.22 : 0.36))
            .overlay { shape.strokeBorder(.white.opacity(0.12), lineWidth: 0.65) }
    }

    private func opticalSurface(_ lens: Lens, layout: Layout) -> some View {
        let margin = TabBackdrop.margin
        return ZStack {
            lensShape(lens)
                .foregroundStyle(.black.opacity(lens.lifted ? 0.08 : 0))
                .shadow(color: .black.opacity(lens.lifted ? 0.24 : 0), radius: 8, y: 4)
            Capsule(style: .continuous)
                .fill(.black.opacity(reduceTransparency ? 0.68 : 0.44))
                .frame(width: lens.width, height: lens.height)
                .position(x: lens.midX, y: barHeight / 2)
                .opacity(lens.lifted && !reduceTransparency ? 0 : 1)
            if !reduceTransparency, let backdropImage {
                Image(uiImage: backdropImage)
                    .resizable()
                    .frame(width: layout.width + 2 * margin, height: barHeight + 2 * margin)
                    .modifier(TabLensOptics(midX: lens.midX + margin, width: lens.width, height: lens.height,
                                            midY: barHeight / 2 + margin, rim: true, enabled: true))
                    .position(x: layout.width / 2, y: barHeight / 2)
                    .opacity(lens.lifted ? 1 : 0)
            }
            Capsule(style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.65), .black.opacity(0.12), .white.opacity(0.3)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.85
                )
                .frame(width: lens.width, height: lens.height)
                .position(x: lens.midX, y: barHeight / 2)
                .opacity(lens.lifted && !reduceTransparency ? 1 : 0)
        }
        .allowsHitTesting(false)
    }

    private func lensShape(_ lens: Lens) -> some View {
        Capsule(style: .continuous)
            .frame(width: lens.width, height: lens.height)
            .position(x: lens.midX, y: barHeight / 2)
    }

    /// Всё, кроме линзы: под ней нижний слой иконок не рисуется.
    private func hole(for lens: Lens) -> some View {
        Rectangle()
            .overlay { lensShape(lens).blendMode(.destinationOut) }
            .compositingGroup()
    }

}

// Animate the optical center and the outline with the same spring.
private struct TabLensOptics: AnimatableModifier {
    var midX: CGFloat
    var width: CGFloat
    var height: CGFloat
    let midY: CGFloat
    let rim: Bool
    let enabled: Bool

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(midX, .init(width, height)) }
        set { midX = newValue.first; width = newValue.second.first; height = newValue.second.second }
    }

    func body(content: Content) -> some View {
        content.layerEffect(
            ShaderLibrary.tabRefraction(.float2(Float(midX), Float(midY)),
                                        .float2(Float(width / 2), Float(height / 2)), .float(rim ? 1 : 0)),
            maxSampleOffset: CGSize(width: width * 0.06 + 12, height: height * 0.06 + 12),
            isEnabled: enabled
        )
    }
}

private struct TabIconRow: View, Equatable {
    let focus: Int?
    let badges: Set<MainTabItem>
    let height: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            ForEach(MainTabItem.allCases) { tab in
                let active = tab.index == focus
                Image(systemName: active ? tab.selectedIcon : tab.icon)
                    .font(.system(size: 21, weight: active ? .semibold : .regular))
                    .foregroundStyle(.white.opacity(active ? 1 : 0.94))
                    .scaleEffect(active ? 1.07 : 1.0)
                    .symbolEffect(.bounce, value: active)
                    .animation(Motion.bouncy, value: active)
                    .shadow(color: .black.opacity(0.15), radius: 0.8)
                    .overlay(alignment: .topTrailing) {
                        if badges.contains(tab) {
                            Circle().fill(Theme.record).frame(width: 6, height: 6)
                                .offset(x: 2, y: -1)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
            }
        }
    }
}
