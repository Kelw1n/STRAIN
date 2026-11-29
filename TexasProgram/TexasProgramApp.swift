import SwiftUI
import SwiftData

@main
struct TexasProgramApp: App {
    /// Таймер живёт над экранами: отсчёт не должен сбрасываться при переходе по вкладкам.
    @State private var restTimer = RestTimer()
    @Environment(\.scenePhase) private var scenePhase
    /// Анимация открытия — только при холодном запуске, не при возврате из фона.
    @State private var showsLaunchReveal = true
    /// Язык интерфейса: смена пересобирает экраны, чтобы все подписи перевелись разом.
    @AppStorage(AppLanguage.storageKey) private var language = AppLanguage.system.rawValue

    private let verifiesSwipe = ProcessInfo.processInfo.arguments.contains("--verify-swipe")

    init() {
        if verifiesSwipe {
            UserDefaults.standard.set("streak,exercises,goal,program,todayPlan", forKey: "workout_hub_cards")
            AppLanguage.save(.ru)
        }
        // Крупные заголовки экранов плотные и тяжёлые, как у REBRN.
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: UIFont.systemFont(ofSize: 34, weight: .heavy)]
        bar.titleTextAttributes = [.font: UIFont.systemFont(ofSize: 17, weight: .bold)]
        // Фото ленты по одному адресу не меняются: пусть лежат в кэше,
        // а не качаются заново при каждой прокрутке.
        URLCache.shared = URLCache(memoryCapacity: 40 * 1024 * 1024, diskCapacity: 300 * 1024 * 1024)
        AppLanguage.keepRussianForExistingUsers()
        AppLanguage.shareWithWidgets()
        // Словарь читается в фоне: первый экран на английском не ждёт разбора 2,5 тыс. фраз.
        if L10n.isEnglish {
            DispatchQueue.global(qos: .userInitiated).async { _ = L10n.tr("Сегодня") }
        }
    }

    var body: some Scene {
        WindowGroup {
            if verifiesSwipe {
                SwipeCheckFixture()
                    .environment(restTimer)
                    .preferredColorScheme(.dark)
            } else {
                ZStack {
                    RootView()
                    .id(language)
                    .navigationSwipeBack()
                    .environment(\.locale, (AppLanguage(rawValue: language) ?? .system).locale)
                    .environment(restTimer)
                    .onOpenURL { url in
                        handleDeepLink(url)
                    }
                    if showsLaunchReveal {
                        LaunchReveal { showsLaunchReveal = false }
                            .zIndex(10)
                    }
                }
            }
        }
        .modelContainer(for: [ProgramProfile.self])
        .onChange(of: scenePhase) { _, phase in
            // После фона пересчитываем остаток от даты окончания, а не от тиков.
            switch phase {
            case .active:
                restTimer.refresh()
                SocialService.shared.flushOutbox()
                Task { await SocialService.shared.refreshUnread() }
                Task { await AppUpdater.shared.check() }
            case .background:
                // Свёрнутое приложение iOS может выгрузить — тренировку пишем сразу.
                WorkoutSessionManager.shared.writeNow()
            default:
                break
            }
        }
    }

    /// Разбираем по хосту, а не поиском подстроки по всей ссылке: «add» или
    /// «stop» внутри чужой ссылки не должны превращаться в «+30 секунд к отдыху».
    private func handleDeepLink(_ url: URL) {
        switch url.host?.lowercased() {
        case "timer":
            let action = url.lastPathComponent.lowercased()
            switch action {
            case "minus30", "sub30":
                restTimer.add(-30)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            case "add30", "add":
                restTimer.add(30)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            case "stop", "finish", "skip":
                restTimer.stop()
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            default:
                break
            }
        default:
            break
        }
    }
}

private struct SwipeCheckFixture: View {
    @State private var profile = ProgramProfile(input: .demo)

    var body: some View {
        WorkoutHubView(profile: profile, onStartWorkout: { _ in })
            .navigationSwipeBack()
            .overlay(alignment: .bottom) {
                LiquidGlassTabBar(selectedTab: .constant(.workout))
            }
    }
}
