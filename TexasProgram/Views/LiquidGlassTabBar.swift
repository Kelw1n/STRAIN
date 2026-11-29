import SwiftUI

enum MainTabItem: String, CaseIterable, Identifiable {
    case today = "Главное"
    case workout = "Тренировка"
    case progress = "Активность"
    case nutrition = "Питание"
    case community = "Друзья"
    case profile = "Профиль"

    var id: String { rawValue }

    /// Контурная иконка — так вкладка выглядит вне линзы.
    var icon: String {
        switch self {
        case .today: return "house"
        case .workout: return "dumbbell"
        case .progress: return "chart.bar"
        case .nutrition: return "fork.knife"
        case .community: return "person.3"
        case .profile: return "person.crop.circle"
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
    @GestureState(resetTransaction: Transaction(animation: LiquidGlassTabBar.settle))
    private var touch: Touch? = nil

    private struct Touch: Equatable {
        var x: CGFloat
        var velocity: CGFloat
        var index: Int
    }

    /// Посадка на вкладку без отскока.
    static let settle = Animation.spring(response: 0.25, dampingFraction: 0.96)
    /// Подъём линзы в момент касания.
    private static let lift = Animation.spring(response: 0.22, dampingFraction: 0.88)
    /// Слежение за пальцем: почти без задержки, но не рывками.
    private static let follow = Animation.interactiveSpring(response: 0.095, dampingFraction: 0.96)

    private let tabs = MainTabItem.allCases
    private let barHeight: CGFloat = 56
    private let restLensHeight: CGFloat = 50
    /// На сколько поднятая линза выходит за верх и низ панели.
    private let overhang: CGFloat = 4
    private let magnification: CGFloat = 1.16

    var body: some View {
        GeometryReader { proxy in
            let layout = Layout(width: proxy.size.width, count: tabs.count)
            bar(layout)

        }
        .frame(height: barHeight)
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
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
        let stretch = reduceMotion ? 0 : min(abs(velocity) / 3600, 0.14)
        // Поднятая линза шире вкладки, как у REBRN: под её краем видно соседей.
        let width = (layout.item * 1.25) * (1 + stretch)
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
            opticalSurface(lens)

            TabIconRow(focus: nil, badges: badges, height: barHeight)
                .equatable()
                .mask { hole(for: lens) }
            TabIconRow(focus: focus, badges: badges, height: barHeight)
                .equatable()
                .scaleEffect(lens.lifted && !reduceMotion ? magnification : 1,
                             anchor: UnitPoint(x: lens.midX / max(1, layout.width), y: 0.5))
                .mask { lensShape(lens) }
        }
        .frame(width: layout.width, height: barHeight)
        .contentShape(Capsule(style: .continuous))
        .gesture(drag(layout))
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
                if touch == nil || press?.start != value.startLocation {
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

    // The dock is deliberately separate from the moving optical surface. A glass
    // container would fuse their overlapping silhouettes into a single material.
    private var dock: some View {
        let shape = Capsule(style: .continuous)
        return ZStack {
            if !clearGlass && !reduceTransparency { shape.fill(.thinMaterial) }
            shape.fill(reduceTransparency ? Color(white: 0.18) : Color(white: 0.25).opacity(clearGlass ? 0.38 : 0.62))
            shape.strokeBorder(.white.opacity(0.10), lineWidth: 0.7)
        }
    }

    private func opticalSurface(_ lens: Lens) -> some View {
        let shape = Capsule(style: .continuous)
        return ZStack {
            shape.fill(.black.opacity(reduceTransparency ? 0.68 : 0.45))
                .opacity(lens.lifted && !reduceTransparency ? 0 : 1)
            if !reduceTransparency {
                liftedGlass
                    .opacity(lens.lifted ? 1 : 0)
            }
        }
        .frame(width: lens.width, height: lens.height)
        .position(x: lens.midX, y: barHeight / 2)
        .allowsHitTesting(false)
    }

    @ViewBuilder private var liftedGlass: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            Color.clear.glassEffect(.clear, in: Capsule(style: .continuous))
        } else {
            fallbackGlass
        }
        #else
        fallbackGlass
        #endif
    }

    private var fallbackGlass: some View {
        Capsule(style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay {
                Capsule(style: .continuous).strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.55), .black.opacity(0.09), .white.opacity(0.24)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
            }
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
