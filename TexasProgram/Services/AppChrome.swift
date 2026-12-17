import Foundation
import Observation

/// Общие для всего приложения элементы экрана, которые прячут отдельные экраны.
@Observable
@MainActor
final class AppChrome {
    static let shared = AppChrome()

    /// Переписка прячет панель вкладок: внизу экрана живёт поле ввода.
    var hidesTabBar = false
    @ObservationIgnored private var hideTokens: Set<UUID> = []

    func setTabBarHidden(_ hidden: Bool, token: UUID) {
        if hidden {
            hideTokens.insert(token)
        } else {
            hideTokens.remove(token)
        }
        let next = !hideTokens.isEmpty
        if hidesTabBar != next { hidesTabBar = next }
    }

    private init() {}
}
