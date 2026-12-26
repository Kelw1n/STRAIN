import SwiftUI
import SwiftData
import UIKit

private final class StrainAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        MainActor.assumeIsolated {
            SocialNotifier.shared.register()
        }
        return true
    }
}

@main
struct TexasProgramApp: App {
    @UIApplicationDelegateAdaptor(StrainAppDelegate.self) private var appDelegate
    /// Таймер живёт над экранами: отсчёт не должен сбрасываться при переходе по вкладкам.
    @State private var restTimer = RestTimer()
    @Environment(\.scenePhase) private var scenePhase
    /// Анимация открытия — только при холодном запуске, не при возврате из фона.
    @State private var showsLaunchReveal = true
    /// Язык интерфейса: смена пересобирает экраны, чтобы все подписи перевелись разом.
    @AppStorage(AppLanguage.storageKey) private var language = AppLanguage.system.rawValue

    init() {
        AppFont.registerIfNeeded()
        // Крупные заголовки экранов плотные и тяжёлые, как у REBRN.
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: AppFont.uiFont(size: 34, weight: .heavy)]
        bar.titleTextAttributes = [.font: AppFont.uiFont(size: 17, weight: .bold)]
        UISegmentedControl.appearance().setTitleTextAttributes(
            [.font: AppFont.uiFont(size: 13, weight: .semibold)],
            for: .normal
        )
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
            ZStack {
                RootView()
                    .id(language)
                    .font(.strain(size: 15))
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
        .modelContainer(for: [ProgramProfile.self])
        .onChange(of: scenePhase) { _, phase in
            // После фона пересчитываем остаток от даты окончания, а не от тиков.
            switch phase {
            case .active:
                restTimer.refresh()
                StepsService.shared.refreshIfAuthorized()
                AppSigningStatus.shared.refresh()
                SocialService.shared.flushOutbox()
                Task {
                    await SocialService.shared.refreshUnread()
                    await SocialNotifier.shared.checkAndNotify(background: false)
                }
                Task { await AppUpdater.shared.check() }
            case .background:
                // Свёрнутое приложение iOS может выгрузить — тренировку пишем сразу.
                WorkoutSessionManager.shared.writeNow()
                StepsService.shared.stopLiveUpdates()
                SocialNotifier.shared.scheduleRefresh()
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
            case "minus15":
                restTimer.add(-15)
            case "add15":
                restTimer.add(15)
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
