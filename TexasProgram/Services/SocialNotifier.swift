import BackgroundTasks
import Foundation
import Observation
import UserNotifications

/// Фоновые уведомления о новых сообщениях и приглашениях в STRAIN
/// без push-сертификатов Apple (работает и при бесплатной подписи).
@Observable
@MainActor
final class SocialNotifier {
    static let shared = SocialNotifier()

    private let enabledKey = "social_notifications_enabled"
    private let lastMessagesKey = "social_notified_messages"
    private let lastInvitesKey = "social_notified_invites"
    private var registered = false

    private var permittedTaskID: String? {
        let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? []
        guard modes.contains("fetch") else { return nil }
        let ids = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String] ?? []
        return ids.first(where: { $0.hasSuffix(".social.refresh") }) ?? ids.first
    }

    var isEnabled: Bool {
        get {
            access(keyPath: \.isEnabled)
            return UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
        }
        set {
            withMutation(keyPath: \.isEnabled) {
                UserDefaults.standard.set(newValue, forKey: enabledKey)
            }
            if newValue {
                requestPermissionIfNeeded()
                scheduleRefresh()
            } else if let id = permittedTaskID {
                BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: id)
            }
        }
    }

    private init() {}

    func register() {
        guard !registered, let id = permittedTaskID else { return }
        registered = true
        BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor in
                self.scheduleRefresh()
                let worker = Task {
                    await self.checkAndNotify(background: true)
                }
                refresh.expirationHandler = { worker.cancel() }
                await worker.value
                refresh.setTaskCompleted(success: !worker.isCancelled)
            }
        }
    }

    func scheduleRefresh() {
        guard registered, isEnabled, SocialService.shared.isSignedIn, let id = permittedTaskID else { return }
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    func requestPermissionIfNeeded() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
        }
    }

    func checkAndNotify(background: Bool) async {
        guard isEnabled, SocialService.shared.isSignedIn else { return }
        guard let badges = try? await SocialService.shared.fetchBadges(background: background) else { return }

        let defaults = UserDefaults.standard
        let prevMessages = defaults.integer(forKey: lastMessagesKey)
        let prevInvites = defaults.integer(forKey: lastInvitesKey)

        if badges.messages != prevMessages {
            defaults.set(badges.messages, forKey: lastMessagesKey)
            if background && badges.messages > prevMessages {
                postLocal(
                    id: "strain-social-msg",
                    title: L10n.tr("Новое сообщение в STRAIN"),
                    body: L10n.tr("Непрочитанных сообщений:") + " \(badges.messages)"
                )
            }
        }

        let invites = badges.invites ?? 0
        if invites != prevInvites {
            defaults.set(invites, forKey: lastInvitesKey)
            if background && invites > prevInvites {
                postLocal(
                    id: "strain-social-invite",
                    title: L10n.tr("Совместная тренировка"),
                    body: L10n.tr("Тебя позвали потренироваться вместе")
                )
            }
        }
    }

    func resetCounts() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: lastMessagesKey)
        defaults.removeObject(forKey: lastInvitesKey)
    }

    private func postLocal(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
