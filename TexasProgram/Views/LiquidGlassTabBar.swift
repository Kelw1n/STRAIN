import SwiftUI

enum MainTabItem: String, CaseIterable, Identifiable {
    case today = "Главное"
    case workout = "Тренировка"
    case progress = "Активность"
    case nutrition = "Питание"
    case community = "Друзья"
    case profile = "Профиль"

    var id: String { rawValue }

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

/// Фон панели остаётся неподвижным, пока подсветка следует за пальцем.
struct LiquidGlassTabBar: View {
    @Binding var selectedTab: MainTabItem
    var badges: Set<MainTabItem> = []
    var onReselect: (MainTabItem) -> Void = { _ in }
    /// Положение подсветки на снимках интерфейса.
    var liftedAt: CGFloat? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme
    @AppStorage(GlassPreference.storageKey) private var clearGlass = true
    @GestureState private var touch: Touch? = nil
    @State private var gestureAxis: Axis?

    private struct Touch: Equatable {
        let axis: Axis?
        let x: CGFloat
    }

    private let tabs = MainTabItem.allCases
    private let height: CGFloat = 54
    private static let settle = Animation.timingCurve(0.2, 0.72, 0.25, 1, duration: 0.23)

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let item = width / CGFloat(tabs.count)
            let dragX = touch.flatMap { $0.axis == .horizontal ? $0.x : nil } ?? liftedAt
            let dragging = dragX != nil && !reduceMotion
            let pillWidth = max(0, item - (dragging ? 6 : 12))
            let restingCenter = (CGFloat(selectedTab.index) + 0.5) * item
            let minCenter = min(width / 2, pillWidth / 2 + 4)
            let center = min(max(dragX ?? restingCenter, minCenter), width - minCenter)

            ZStack {
                glassSurface
                Capsule()
                    .fill(Color.ink.opacity(highlightOpacity(dragging)))
                    .overlay {
                        Capsule().strokeBorder(Color.ink.opacity(scheme == .dark ? 0.09 : 0.05), lineWidth: 1)
                    }
                    .frame(width: pillWidth, height: dragging ? 46 : 42)
                    .position(x: center, y: height / 2)
                    .animation(reduceMotion ? nil : Self.settle, value: selectedTab)
                    .animation(reduceMotion ? nil : Self.settle, value: dragging)

                HStack(spacing: 0) {
                    ForEach(tabs) { tab in
                        let selected = tab == selectedTab
                        Image(systemName: selected ? tab.selectedIcon : tab.icon)
                            .font(.system(size: 20, weight: selected ? .semibold : .medium))
                            .foregroundStyle(Color.ink.opacity(selected ? 1 : 0.68))
                            .overlay(alignment: .topTrailing) {
                                if badges.contains(tab) {
                                    Circle()
                                        .fill(Theme.record)
                                        .overlay(Circle().strokeBorder(Color.canvas, lineWidth: 1.5))
                                        .frame(width: 9, height: 9)
                                        .offset(x: 5, y: -3)
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .frame(width: width, height: height)
            .contentShape(Capsule())
            .gesture(scrub(itemWidth: item))
        }
        .frame(maxWidth: 440)
        .frame(height: height)
        .padding(.horizontal, 22)
        .padding(.bottom, 8)
        .accessibilityRepresentation {
            HStack {
                ForEach(tabs) { tab in
                    Button(L(tab.rawValue)) { activate(tab, reselect: true) }
                        .accessibilityAddTraits(tab == selectedTab ? .isSelected : [])
                }
            }
        }
        .onChange(of: touch != nil) { _, active in
            if !active { gestureAxis = nil }
        }
    }

    private func highlightOpacity(_ dragging: Bool) -> Double {
        if scheme == .light { return dragging ? 0.13 : 0.08 }
        return dragging ? 0.23 : 0.15
    }

    @ViewBuilder
    private var glassSurface: some View {
        if reduceTransparency {
            Capsule().fill(Theme.surface(scheme))
        } else {
            glassMaterial
                .overlay {
                    Capsule().fill(Color.canvas.opacity(clearGlass ? 0.56 : 0.18))
                }
                .overlay {
                    Capsule().strokeBorder(Color.ink.opacity(scheme == .light ? 0.10 : 0.13), lineWidth: 1)
                }
        }
    }

    @ViewBuilder
    private var glassMaterial: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            Color.clear.glassEffect(
                GlassPreference.glass(clear: clearGlass, dimming: 0.25, light: scheme == .light),
                in: Capsule()
            )
        } else {
            Capsule().fill(.regularMaterial)
        }
        #else
        Capsule().fill(.regularMaterial)
        #endif
    }

    private func scrub(itemWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($touch) { value, state, transaction in
                let axis = state?.axis ?? Self.dragAxis(value.translation)
                transaction.animation = nil
                state = Touch(axis: axis, x: value.location.x)
            }
            .onChanged { value in
                if gestureAxis == nil { gestureAxis = Self.dragAxis(value.translation) }
            }
            .onEnded { value in
                defer { gestureAxis = nil }
                let axis = gestureAxis ?? Self.dragAxis(value.translation)
                guard itemWidth > 0, axis != .vertical, (-16...(height + 16)).contains(value.location.y) else {
                    return
                }
                let x = axis == .horizontal ? value.location.x : value.startLocation.x
                let index = min(max(Int(x / itemWidth), 0), tabs.count - 1)
                activate(tabs[index], reselect: axis == nil)
            }
    }

    private func activate(_ tab: MainTabItem, reselect: Bool) {
        if tab != selectedTab {
            UISelectionFeedbackGenerator().selectionChanged()
            selectedTab = tab
        } else if reselect {
            onReselect(tab)
        }
    }

    private static func dragAxis(_ translation: CGSize) -> Axis? {
        let x = abs(translation.width)
        let y = abs(translation.height)
        guard max(x, y) > 8 else { return nil }
        return x > y ? .horizontal : .vertical
    }
}
