import CoreText
import SwiftUI
import UIKit

// MARK: - Единая типографика (Onest)

enum AppFont {
    private static let fontNames = [
        "Onest-Regular",
        "Onest-Medium",
        "Onest-SemiBold",
        "Onest-Bold",
        "Onest-ExtraBold",
        "Onest-Black"
    ]

    private static var didRegister = false

    static func registerIfNeeded() {
        guard !didRegister else { return }
        didRegister = true
        for name in fontNames {
            let url = Bundle.main.url(forResource: name, withExtension: "ttf")
                ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
                ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Resources/Fonts")
            if let url {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }

    static func postScriptName(for weight: Font.Weight) -> String {
        switch weight {
        case .black: return "Onest-Black"
        case .heavy: return "Onest-ExtraBold"
        case .bold: return "Onest-Bold"
        case .semibold: return "Onest-SemiBold"
        case .medium: return "Onest-Medium"
        default: return "Onest-Regular"
        }
    }

    static func uiFont(size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        registerIfNeeded()
        let name: String
        switch weight {
        case .black: name = "Onest-Black"
        case .heavy: name = "Onest-ExtraBold"
        case .bold: name = "Onest-Bold"
        case .semibold: name = "Onest-SemiBold"
        case .medium: name = "Onest-Medium"
        default: name = "Onest-Regular"
        }
        return UIFont(name: name, size: size) ?? UIFont.systemFont(ofSize: size, weight: weight)
    }

    static func font(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        registerIfNeeded()
        return .custom(postScriptName(for: weight), size: size)
    }

    static func baseSize(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline: return 17
        case .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        @unknown default: return 15
        }
    }

    static func defaultWeight(for style: Font.TextStyle) -> Font.Weight {
        switch style {
        case .largeTitle, .title, .title2, .title3: return .bold
        case .headline: return .semibold
        default: return .regular
        }
    }

    static func style(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> Font {
        registerIfNeeded()
        let resolved = weight ?? defaultWeight(for: style)
        return .custom(postScriptName(for: resolved), size: baseSize(for: style), relativeTo: style)
    }
}

extension Font {
    static func strain(size: CGFloat, weight: Font.Weight? = nil, design: Font.Design? = nil) -> Font {
        if design == .monospaced {
            return .system(size: size, weight: weight, design: .monospaced)
        }
        return AppFont.font(size, weight: weight ?? .regular)
    }

    static func strain(_ style: Font.TextStyle, design: Font.Design? = nil, weight: Font.Weight? = nil) -> Font {
        if design == .monospaced {
            return .system(style, design: .monospaced, weight: weight)
        }
        return AppFont.style(style, weight: weight)
    }
}

// MARK: - Палитра

/// Две темы — тёмная REBRN (чистый OLED-чёрный, графитовые карточки) и светлая
/// (светло-серый фон, белые карточки) с одним пламенным оранжевым акцентом.
/// Экраны красятся динамическими цветами ниже: `ink` — текст и значки,
/// `canvas` — фон экрана, `tone(_:)` — серые ступени тёмной темы, которые в
/// светлой зеркалятся. Каждая сама берёт вид из текущей темы.
enum Theme {
    /// Гарнитура цифр и заголовков — плотный гротеск без скруглений.
    static let fontDesign: Font.Design = .default

    /// Фирменный пламенный оранжевый (#FF6029).
    static let accent = Color(red: 1.0, green: 0.38, blue: 0.16)
    /// Глубокий тлеющий янтарно-оранжевый.
    static let accentDeep = Color(red: 0.88, green: 0.28, blue: 0.10)
    /// Мятно-зелёный индикатор выполнения.
    static let success = Color(red: 0.18, green: 0.82, blue: 0.45)
    static let warning = Color(red: 1.0, green: 0.65, blue: 0.20)
    static let record = Color(red: 1.0, green: 0.32, blue: 0.32)

    static let accentGradient = LinearGradient(colors: [accent, accent], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let deepGradient = LinearGradient(colors: [accent, accent], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let successGradient = LinearGradient(colors: [success, success], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let recordGradient = LinearGradient(colors: [record, record], startPoint: .topLeading, endPoint: .bottomTrailing)

    /// Карточки держатся на контрасте с чёрным фоном, без обводки.
    static func hairline(_ scheme: ColorScheme) -> LinearGradient {
        LinearGradient(colors: [.clear], startPoint: .top, endPoint: .bottom)
    }

    /// Заливка карточки: графитовая (#161617) в тёмной теме, белая в светлой.
    static func surface(_ scheme: ColorScheme) -> Color {
        .card
    }

    /// Серая ступень тёмной темы в светлой. Фон (почти чёрный) становится
    /// светло-серым, карточки (графит) — белыми, а поля и кнопки на карточках
    /// (светлее графита) — чуть темнее белого: в обеих темах они отделяются от
    /// карточки, на которой лежат. Средние и светлые серые — значки, заглушки
    /// картинок — одинаковы в обеих темах.
    static func lightTone(_ white: Double) -> Double {
        switch white {
        case ..<0.03: return 0.949
        case ..<0.115: return 1
        case ..<0.3: return max(0.82, 1 - (white - 0.08) * 0.9)
        default: return white
        }
    }
}

// MARK: - Оформление

/// Тема приложения на выбор в настройках. По умолчанию тёмная — как было.
enum AppAppearance: String, CaseIterable, Identifiable {
    case dark, light, system

    static let storageKey = "app_appearance"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dark: return "Тёмная"
        case .light: return "Светлая"
        case .system: return "Как в системе"
        }
    }

    /// `nil` — как в настройках iPhone.
    var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return .unspecified
        }
    }

    static var current: AppAppearance {
        AppAppearance(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .dark
    }

    /// Тема — всем окнам приложения: листам, меню и системным окнам тоже.
    /// `preferredColorScheme(nil)` после явной темы не возвращает системную до
    /// перезапуска, а стиль окна — сразу.
    @MainActor
    static func apply(_ appearance: AppAppearance = .current) {
        for scene in UIApplication.shared.connectedScenes {
            guard let scene = scene as? UIWindowScene else { continue }
            for window in scene.windows {
                window.overrideUserInterfaceStyle = appearance.interfaceStyle
            }
        }
    }
}

// MARK: - Цвета, которые меняются с темой

private func dynamic(light: UIColor, dark: UIColor) -> Color {
    Color(UIColor { $0.userInterfaceStyle == .light ? light : dark })
}

private let inkColor = dynamic(light: UIColor(white: 0.05, alpha: 1), dark: .white)
private let canvasColor = dynamic(light: UIColor(red: 0.949, green: 0.949, blue: 0.965, alpha: 1), dark: .black)
private let cardColor = dynamic(light: .white, dark: UIColor(red: 0.086, green: 0.086, blue: 0.09, alpha: 1))

extension ShapeStyle where Self == Color {
    /// Текст и значки: белые в тёмной теме, почти чёрные в светлой.
    static var ink: Color { inkColor }
    /// Фон экрана: чёрный в тёмной теме, светло-серый в светлой.
    static var canvas: Color { canvasColor }
    /// Карточка: графитовая в тёмной теме, белая в светлой.
    static var card: Color { cardColor }

    /// Серый тёмной темы (`Color(white:)`) и его пара в светлой — `Theme.lightTone`.
    static func tone(_ white: Double, opacity: Double = 1) -> Color {
        dynamic(
            light: UIColor(white: Theme.lightTone(white), alpha: opacity),
            dark: UIColor(white: white, alpha: opacity)
        )
    }

    /// Свой цвет для каждой темы.
    static func themed(light: Color, dark: Color) -> Color {
        dynamic(light: UIColor(light), dark: UIColor(dark))
    }
}

// MARK: - Анимации

/// Пружины почти без перелёта: экран не качается и не «дёргается»
/// после движения, а быстро встаёт на место.
enum Motion {
    static let card = Animation.spring(response: 0.34, dampingFraction: 0.94)
    static let snappy = Animation.spring(response: 0.26, dampingFraction: 0.92)
    /// Чуть живее — для отметок и наград, но без заметного качания.
    static let bouncy = Animation.spring(response: 0.34, dampingFraction: 0.78)
    static let smooth = Animation.easeInOut(duration: 0.22)
    /// Появление и уход крупных панелей: тренировка, листы, плашки.
    static let sheet = Animation.spring(response: 0.34, dampingFraction: 0.94)
    /// Перестановка и отклик на палец.
    static let reorder = Animation.spring(response: 0.26, dampingFraction: 0.86)
    /// Сообщение в переписке: вылетает с лёгким отскоком, переписка едет следом.
    static let chat = Animation.spring(response: 0.32, dampingFraction: 0.9)
    static let press = Animation.easeOut(duration: 0.09)
    static let release = Animation.easeOut(duration: 0.16)

    static func maybe(_ animation: Animation, reduce: Bool) -> Animation? {
        reduce ? nil : animation
    }
}

// MARK: - Фон приложения

/// Чистый OLED-чёрный фон: акцент живёт только в элементах.
struct AppBackground: View {
    var body: some View {
        Color.canvas.ignoresSafeArea()
    }
}

extension View {
    /// Общий фон экрана.
    func screenBackground() -> some View {
        background(AppBackground())
    }
}

extension View {
    /// Всегда в тёмной теме: фото и аватарка на весь экран, «Итоги» историями,
    /// карточки для сторис — они задуманы на чёрном и одинаковы в любой теме.
    func alwaysDark() -> some View {
        environment(\.colorScheme, .dark)
    }
}
