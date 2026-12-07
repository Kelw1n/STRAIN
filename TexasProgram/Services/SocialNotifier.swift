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
    static let taskID = "com.texasprogram.app.social.refresh"

    private let enabledKey = "social_notifications_enabled"
    private let lastMessagesKey = "social_notified_messages"
    private let lastInvitesKey = "social_notified_invites"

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
            } else {
                BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskID)
            }
        }
    }

    private init() {}

    func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.taskID, using: nil) { task in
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
        guard isEnabled, SocialService.shared.isSignedIn else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskID)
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

        if badges.messages == 0 {
            defaults.set(0, forKey: lastMessagesKey)
        } else if badges.messages > prevMessages {
            defaults.set(badges.messages, forKey: lastMessagesKey)
            if background {
                postLocal(
                    id: "strain-social-msg",
                    title: L10n.tr("Новое сообщение в STRAIN"),
                    body: L10n.tr("Непрочитанных сообщений:") + " \(badges.messages)"
                )
            }
        }

        let invites = badges.invites ?? 0
        if invites == 0 {
            defaults.set(0, forKey: lastInvitesKey)
        } else if invites > prevInvites {
            defaults.set(invites, forKey: lastInvitesKey)
            if background {
                postLocal(
                    id: "strain-social-invite",
                    title: L10n.tr("Совместная тренировка"),
                    body: L10n.tr("Тебя позвали потренироваться вместе")
                )
            }
        }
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
