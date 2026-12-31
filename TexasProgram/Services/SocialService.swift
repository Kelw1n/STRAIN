import CryptoKit
import Foundation
import Network
import Observation
import Security
import UIKit

/// Ошибка ленты с понятным текстом: показываем её человеку как есть.
struct SocialError: LocalizedError, Equatable {
    let message: String
    var status: Int = 0

    var errorDescription: String? { message }

    static let offline = SocialError(
        message: "Нет связи с сервером. Если ленту давно не открывали, сервер просыпается — попробуй через полминуты."
    )
    static let signedOut = SocialError(message: "Сначала создай профиль STRAIN во вкладке «Профиль».", status: 401)

    /// Нет связи, сервер просыпается или занят — стоит попробовать ещё раз позже.
    var isRetryable: Bool { status == 0 || status == 429 || status >= 500 }
}

extension Error {
    /// Текст ошибки для человека. Отменённый запрос — ушли с экрана или набрали
    /// следующую букву поиска — не ошибка: для него `nil`, и плашка не мигает.
    var socialMessage: String? {
        if self is CancellationError { return nil }
        if (self as? URLError)?.code == .cancelled { return nil }
        return (self as? SocialError)?.message ?? localizedDescription
    }
}

// MARK: - Код входа

/// Код входа хранится в связке ключей: она переживает переустановку приложения
/// с тем же Apple ID. На другой телефон его переносят копией или вручную.
enum SocialKeychain {
    private static let service = "com.texasprogram.app.social"
    private static let account = "token"

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String?) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(base as CFDictionary)
        guard let token, let data = token.data(using: .utf8) else { return }
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}

// MARK: - Сервис

@Observable
@MainActor
final class SocialService {
    static let shared = SocialService()
    static let isPreviewBuild = Bundle.main.object(forInfoDictionaryKey: "STRAINPreview") as? Bool == true

    private(set) var token: String?
    private(set) var accountGeneration = 0
    private(set) var connectionVersion = 0
    private(set) var me: SocialUser?
    /// Посты в очереди на отправку — их видно в ленте до того, как они уйдут.
    private(set) var outbox: [SocialPostDraft] = []
    private(set) var outboxError: String?
    private(set) var isFlushing = false

    /// Меняется после каждой публикации или удаления: ленты по нему перезагружаются.
    private(set) var feedVersion = 0

    /// Непрочитанные личные сообщения — точка на вкладке «Друзья».
    private(set) var unreadMessages = 0
    /// Новые лайки, комментарии и подписчики — точка на колокольчике и вкладке «Главное».
    private(set) var unseenActivity = 0
    /// Приглашения в челленджи, на которые ещё не ответил.
    var challengeInvites = 0
    /// Подписки, которые тренируются прямо сейчас.
    private(set) var liveFriends: [SocialLiveFriend] = []
    /// Приглашения на совместную тренировку и идущая совместная тренировка.
    private(set) var together = SocialTogetherState()

    /// Сообщения, которые ещё не ушли: лежат на телефоне и отправляются сами.
    private(set) var pendingMessages: [ChatPending] = []
    /// Сервер отказал — такое сообщение само больше не уйдёт: его повторяют или удаляют.
    private(set) var pendingFailures: [String: String] = [:]
    /// Последняя попытка отправить упёрлась в отсутствие связи.
    private(set) var chatOffline = false

    /// Видно ли друзьям, что идёт тренировка.
    var sharesLive: Bool {
        get { access(keyPath: \.sharesLive); return UserDefaults.standard.object(forKey: "social_share_live") as? Bool ?? true }
        set {
            withMutation(keyPath: \.sharesLive) { UserDefaults.standard.set(newValue, forKey: "social_share_live") }
            if !newValue { Task { await clearLive() } }
        }
    }

    /// Последняя загруженная лента: при переходе между вкладками она видна сразу,
    /// а свежая подгружается без пустого экрана со спиннером.
    @ObservationIgnored var feedCache: [FeedScope: SocialFeedPage] = [:]

    var isSignedIn: Bool { token != nil }

    static let defaultServer = "https://kelw1n-strain.ddnsfree.com"
    private static let legacyServer = "https://kelw1n-strain.duckdns.org"

    var serverURL: String {
        // Свой ключ, а не «strain_backend_url» бро-трекера: там мог остаться старый адрес.
        // Разрешаем только HTTPS (или localhost для отладки).
        guard let saved = UserDefaults.standard.string(forKey: "social_server_url"),
              saved.hasPrefix("https://") || saved.hasPrefix("http://127.0.0.1") || saved.hasPrefix("http://localhost") else {
            return Self.defaultServer
        }
        let address = saved.hasSuffix("/") ? String(saved.dropLast()) : saved
        return address.lowercased() == Self.legacyServer ? Self.defaultServer : address
    }

    private static let pathSegmentAllowed: CharacterSet = {
        var set = CharacterSet.urlPathAllowed
        set.remove(charactersIn: "/?#%")
        return set
    }()

    private func seg(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: Self.pathSegmentAllowed) ?? value
    }

    private let session: URLSession
    @ObservationIgnored private var badgePositionSave: Task<Void, Never>?
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    @ObservationIgnored private var autoBackupTask: Task<Void, Never>?
    @ObservationIgnored private var cloudBackupGeneration = 0
    private(set) var cloudBackupNeedsReview = false
    @ObservationIgnored private var discardedDrafts: Set<String> = []
    @ObservationIgnored private var sendingDraftId: String?
    /// Связь вернулась — неотправленное уходит само.
    @ObservationIgnored private let pathMonitor = NWPathMonitor()

    private init() {
        let configuration = URLSessionConfiguration.default
        // Спящий бесплатный сервер просыпается до минуты — короче ждать нельзя.
        configuration.timeoutIntervalForRequest = 75
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
        token = SocialKeychain.load()
        reloadPostQueue()
        pendingMessages = ChatOutboxStore.loadAll()
        pathMonitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in
                self?.flushOutbox()
                self?.connectionVersion += 1
            }
        }
        pathMonitor.start(queue: DispatchQueue(label: "strain.social.network"))
    }

    func imageURL(_ id: String?) -> URL? {
        guard let id, !id.isEmpty else { return nil }
        return URL(string: "\(serverURL)/v2/images/\(seg(id))")
    }

    // MARK: Запросы

    private struct ErrorBody: Decodable { let error: String }
    private struct Empty: Decodable {}

    private func request<T: Decodable>(
        _ method: String,
        _ path: String,
        query: [URLQueryItem] = [],
        json: Encodable? = nil,
        data: Data? = nil,
        contentType: String? = nil,
        requiresAuth: Bool = false,
        token tokenOverride: String? = nil,
        background: Bool = false,
        headers: [String: String] = [:]
    ) async throws -> T {
        let generation = accountGeneration
        guard var components = URLComponents(string: serverURL + "/v2" + path) else {
            throw SocialError(message: "Неверный адрес сервера")
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw SocialError(message: "Неверный адрес сервера") }

        var request = URLRequest(url: url)
        request.httpMethod = method
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        if background { request.setValue("1", forHTTPHeaderField: "X-Background-Poll") }
        let requestToken = tokenOverride ?? token
        if requiresAuth, requestToken != token { throw CancellationError() }
        if let token = requestToken { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        else if requiresAuth { throw SocialError.signedOut }
        if let json {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(AnyEncodable(json))
        } else if let data {
            request.setValue(contentType ?? "application/octet-stream", forHTTPHeaderField: "Content-Type")
            request.httpBody = data
        }

        let attempts = method == "GET" ? 3 : 1
        var lastBody = Data()
        var lastStatus = 0
        var lastFailedNetwork = false

        for attempt in 1...attempts {
            try Task.checkCancellation()
            guard generation == accountGeneration else { throw CancellationError() }
            if attempt > 1 {
                try await Task.sleep(nanoseconds: UInt64(2 * (attempt - 1)) * 1_000_000_000)
                try Task.checkCancellation()
                guard generation == accountGeneration else { throw CancellationError() }
            }
            do {
                let (data, response) = try await session.data(for: request)
                try Task.checkCancellation()
                guard generation == accountGeneration else { throw CancellationError() }
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                lastBody = data
                lastStatus = code
                lastFailedNetwork = false
                if method == "GET", [502, 503, 504].contains(code), attempt < attempts { continue }
                break
            } catch {
                if error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
                lastFailedNetwork = true
                if attempt < attempts { continue }
                throw SocialError.offline
            }
        }
        if lastFailedNetwork { throw SocialError.offline }
        let body = lastBody
        let status = lastStatus
        guard (200..<300).contains(status) else {
            let message = (try? JSONDecoder().decode(ErrorBody.self, from: body).error)
                ?? (status == 503 ? "Сервер ленты ещё не настроен или перезапускается." : "Ошибка сервера (\(status))")
            // Профиль удалён на сервере — выходим. Но не при проверке чужого кода входа.
            if status == 401 && requestToken != nil && requestToken == token && (tokenOverride == nil || method == "PATCH") && path == "/me" { signOut() }
            throw SocialError(message: message, status: status)
        }
        if T.self == Empty.self { return Empty() as! T }
        do {
            return try JSONDecoder().decode(T.self, from: body)
        } catch {
            throw SocialError(message: "Сервер ответил непонятно — возможно, приложение устарело.")
        }
    }

    // MARK: Профиль

    private struct RegisterResponse: Decodable {
        let token: String
        let user: SocialUser
    }

    func register(username: String) async throws {
        let name = SocialFormat.normalizedUsername(username)
        guard SocialFormat.isValidUsername(name) else {
            throw SocialError(message: "Юзернейм: 3–24 символа — латиница, цифры, точка и подчёркивание")
        }
        let response: RegisterResponse = try await request("POST", "/register", json: ["username": name])
        setToken(response.token)
        me = response.user
    }

    /// Вход кодом с другого телефона или из резервной копии.
    func signIn(code: String) async throws {
        let cleaned = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleaned.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil else {
            throw SocialError(message: "Код входа — 64 символа из цифр и латинских букв a–f")
        }
        // Код проверяем отдельно: неверный код не должен трогать текущий вход.
        let user: SocialUser = try await request("GET", "/me", token: cleaned)
        setToken(cleaned)
        me = user
    }

    /// Код из копии подхватываем молча, только если своего профиля ещё нет.
    func adoptBackupToken(_ code: String?) {
        guard token == nil, let code, !code.isEmpty else { return }
        Task {
            guard token == nil else { return }
            try? await signIn(code: code)
        }
    }

    func signOut() {
        setToken(nil)
        me = nil
        unreadMessages = 0
        unseenActivity = 0
        challengeInvites = 0
        liveFriends = []
        together = SocialTogetherState()
        lastLive = nil
    }

    func deleteAccount() async throws {
        guard let account = token else { throw SocialError.signedOut }
        let drafts = outbox
        let _: Empty = try await request("DELETE", "/me", requiresAuth: true, token: account)
        // Неотправленные посты удалённого профиля не должны уйти от имени следующего.
        for draft in drafts { SocialOutboxStore.remove(draft.clientId) }
        guard token == account else { return }
        outbox = []
        signOut()
    }

    private func setToken(_ value: String?) {
        if token != value {
            accountGeneration += 1
            syncTask?.cancel()
            liveTask?.cancel()
            autoBackupTask?.cancel()
            autoBackupTask = nil
            badgePositionSave?.cancel()
            badgePositionSave = nil
            VoicePlayer.shared.stop()
            VoicePlayer.shared.clearCache()
            CirclePlayer.shared.stop()
            CirclePlayer.clearCache()
            ImagePipeline.shared.clearCache()
            me = nil
            unreadMessages = 0
            unseenActivity = 0
            challengeInvites = 0
            liveFriends = []
            together = SocialTogetherState()
            lastLive = nil
            typingSentAt = [:]
            sentHandlers.removeAll()
            discardedWhileSending.removeAll()
            chatOffline = false
            for item in pendingMessages { ChatOutboxStore.remove(item.clientId) }
            pendingMessages = []
            pendingFailures = [:]
            lastCloudBackupAt = 0
            invalidateCloudBackupBase()
            SocialNotifier.shared.resetCounts()
            ChallengeStore.shared.reset()
        }
        token = value
        SocialKeychain.save(value)
        outboxError = nil
        reloadPostQueue()
        // Другой профиль — программу и медали в него надо отправить заново.
        UserDefaults.standard.removeObject(forKey: "social_sync_fingerprint")
        feedCache = [:]
        feedVersion += 1
    }

    func refreshMe() async {
        guard let account = token else { return }
        if let user: SocialUser = try? await request("GET", "/me"), token == account { me = user }
    }

    struct ProfilePatch: Encodable {
        var username: String?
        var bio: String?
        var heightCm: Int?
        var clearHeight = false
        var weightKg: Double?
        var showBody: Bool?
        var avatar: String?
        var cover: String?
        var avatarMotion: String?
        var coverMotion: String?
        var coverPreset: String?
        var clearCoverPreset = false
        var featuredBadges: [String]?
        var profileAccent: String?
        var badgePositions: [String: ShowcaseBadgePosition]?
        var programs: [SocialProgramDay]?
        var achievements: [SocialBadge]?
        var records: [SocialRecord]?
        var heatmap: SocialHeatmap?
        var stats: SocialWeekStats?

        enum CodingKeys: String, CodingKey {
            case username, bio, heightCm, weightKg, showBody, avatar, cover, avatarMotion, coverMotion, coverPreset, featuredBadges, profileAccent, badgePositions, programs, achievements, records, heatmap, stats
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encodeIfPresent(username, forKey: .username)
            try c.encodeIfPresent(bio, forKey: .bio)
            if clearHeight { try c.encodeNil(forKey: .heightCm) } else { try c.encodeIfPresent(heightCm, forKey: .heightCm) }
            try c.encodeIfPresent(weightKg, forKey: .weightKg)
            try c.encodeIfPresent(showBody, forKey: .showBody)
            try c.encodeIfPresent(avatar, forKey: .avatar)
            try c.encodeIfPresent(cover, forKey: .cover)
            try c.encodeIfPresent(avatarMotion, forKey: .avatarMotion)
            try c.encodeIfPresent(coverMotion, forKey: .coverMotion)
            if clearCoverPreset { try c.encodeNil(forKey: .coverPreset) } else { try c.encodeIfPresent(coverPreset, forKey: .coverPreset) }
            try c.encodeIfPresent(featuredBadges, forKey: .featuredBadges)
            try c.encodeIfPresent(profileAccent, forKey: .profileAccent)
            try c.encodeIfPresent(badgePositions, forKey: .badgePositions)
            try c.encodeIfPresent(programs, forKey: .programs)
            try c.encodeIfPresent(achievements, forKey: .achievements)
            try c.encodeIfPresent(records, forKey: .records)
            try c.encodeIfPresent(heatmap, forKey: .heatmap)
            try c.encodeIfPresent(stats, forKey: .stats)
        }
    }

    @discardableResult
    func update(_ patch: ProfilePatch, for expectedAccount: String? = nil) async throws -> SocialUser {
        guard let account = token else { throw SocialError.signedOut }
        if let expectedAccount, account != expectedAccount { throw CancellationError() }
        let user: SocialUser = try await request("PATCH", "/me", json: patch, requiresAuth: true, token: account)
        guard token == account else { throw CancellationError() }
        me = user
        return user
    }

    /// Программа, медали, вес и сводка недели из приложения — в профиль. Шлём, только если
    /// что-то поменялось, и не чаще раза в несколько секунд.
    ///
    /// Сначала пауза, потом расчёт: программа, медали, рекорды, карта года и
    /// сводка недели — это проход по всей истории, а зовут синхронизацию на
    /// каждую отметку тренировки и открытие профиля. Раньше всё считалось
    /// сразу на каждый вызов, прямо в момент нажатия «Готово». Несколько
    /// вызовов подряд дают один расчёт — и уходит самое свежее, а не то,
    /// что было при первом вызове.
    func scheduleSync(from profile: ProgramProfile) {
        guard !Self.isPreviewBuild, let account = token else { return }
        syncTask?.cancel()
        let attached = profile.modelContext != nil
        syncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard let self, !Task.isCancelled, self.token == account else { return }
            // Профиль за эти секунды могли удалить: к удалённой модели обращаться нельзя.
            guard !profile.isDeleted, !attached || profile.modelContext != nil else { return }
            let incomplete = profile.completionLog.isEmpty && profile.hasUndatedWorkoutMarks
            let patch = ProfilePatch(
                weightKg: profile.latestBodyWeight,
                programs: SocialProgramBuilder.days(for: profile),
                achievements: incomplete ? nil : AchievementCalculator.badges(from: AchievementCalculator.progress(for: profile)),
                records: incomplete ? nil : PersonalRecords.records(for: profile),
                heatmap: incomplete ? nil : TrainingHeatmap.build(for: profile),
                stats: incomplete ? nil : WeeklyStatsBuilder.stats(for: profile)
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            guard let data = try? encoder.encode(patch) else { return }
            let fingerprint = data.base64EncodedString()
            let serverBehind = self.me.map { (patch.stats?.xp ?? 0) > ($0.xp ?? 0) } ?? false
            guard serverBehind || fingerprint != UserDefaults.standard.string(forKey: "social_sync_fingerprint") else { return }
            // При отмене запроса сервер уже мог принять изменения.
            UserDefaults.standard.removeObject(forKey: "social_sync_fingerprint")
            for attempt in 0...1 {
                guard !Task.isCancelled, self.token == account, !profile.isDeleted,
                      !attached || profile.modelContext != nil else { return }
                do {
                    try await self.update(patch, for: account)
                    guard self.token == account, !Task.isCancelled else { return }
                    UserDefaults.standard.set(fingerprint, forKey: "social_sync_fingerprint")
                    return
                } catch let failure as SocialError where failure.isRetryable && attempt == 0 {
                    try? await Task.sleep(nanoseconds: 10_000_000_000)
                } catch { return }
            }
        }
    }

    // MARK: Программы сообщества

    /// Свои тренировки и программы других людей — вкладка «Сообщество».
    func communityPrograms(query: String = "") async throws -> [CommunityProgram] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return try await request("GET", "/programs", query: trimmed.isEmpty ? [] : [URLQueryItem(name: "q", value: trimmed)])
    }

    // MARK: Люди

    func user(_ username: String) async throws -> SocialUser {
        try await request("GET", "/users/\(seg(username))")
    }

    func searchUsers(_ query: String) async throws -> [SocialUserShort] {
        try await request("GET", "/users", query: [URLQueryItem(name: "q", value: query)])
    }

    func followers(of username: String) async throws -> [SocialUserShort] {
        try await request("GET", "/users/\(seg(username))/followers")
    }

    func following(of username: String) async throws -> [SocialUserShort] {
        try await request("GET", "/users/\(seg(username))/following")
    }

    func setFollowing(_ username: String, _ follow: Bool) async throws -> SocialUser {
        let user: SocialUser = try await request(follow ? "POST" : "DELETE", "/users/\(seg(username))/follow", requiresAuth: true)
        feedCache[.following] = nil
        feedVersion += 1
        await refreshMe()
        return user
    }

    // MARK: Посты

    enum FeedScope: String, CaseIterable, Identifiable {
        case all = "Все"
        case following = "Подписки"
        case saved = "Сохранённое"
        var id: String { rawValue }
    }

    func feed(_ scope: FeedScope, before: String? = nil) async throws -> SocialFeedPage {
        if scope == .saved {
            let query = before.map { [URLQueryItem(name: "before", value: $0)] } ?? []
            return try await request("GET", "/posts/saved", query: query, requiresAuth: true)
        }
        var query = [URLQueryItem(name: "scope", value: scope == .all ? "all" : "following")]
        if let before { query.append(URLQueryItem(name: "before", value: before)) }
        return try await request("GET", "/feed", query: query)
    }

    func posts(of username: String, before: String? = nil) async throws -> SocialFeedPage {
        let query = before.map { [URLQueryItem(name: "before", value: $0)] } ?? []
        return try await request("GET", "/users/\(seg(username))/posts", query: query)
    }

    func post(_ id: String) async throws -> SocialPost {
        try await request("GET", "/posts/\(seg(id))")
    }

    func setLiked(_ postId: String, _ liked: Bool) async throws -> SocialPost {
        let post: SocialPost = try await request(liked ? "POST" : "DELETE", "/posts/\(seg(postId))/like", requiresAuth: true)
        updateCachedPost(postId, with: post)
        return post
    }

    func setSaved(_ postId: String, _ saved: Bool) async throws -> SocialPost {
        let post: SocialPost = try await request(saved ? "POST" : "DELETE", "/posts/\(seg(postId))/save", requiresAuth: true)
        updateCachedPost(postId, with: post)
        return post
    }

    private struct PostEditBody: Encodable {
        let title: String
        let description: String
        let effort: Int?
        let photos: [String]

        private enum CodingKeys: String, CodingKey { case title, description, effort, photos }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(title, forKey: .title)
            try c.encode(description, forKey: .description)
            // Явно шлём null, чтобы снятая оценка усилия очистилась на сервере.
            try c.encode(effort, forKey: .effort)
            try c.encode(photos, forKey: .photos)
        }
    }

    func editPost(_ postId: String, title: String, description: String, effort: Int?, photos: [String]) async throws -> SocialPost {
        let post: SocialPost = try await request(
            "PATCH",
            "/posts/\(seg(postId))",
            json: PostEditBody(title: title, description: description, effort: effort, photos: photos),
            requiresAuth: true
        )
        updateCachedPost(postId, with: post)
        return post
    }

    // Один пост может быть одновременно в общей ленте, подписках и сохранённом.
    func updateCachedPost(_ id: String, with value: SocialPost?) {
        for scope in FeedScope.allCases {
            guard let page = feedCache[scope] else { continue }
            if let index = page.posts.firstIndex(where: { $0.id == id }) {
                var posts = page.posts
                if let value, (scope != .saved || value.saved) {
                    posts[index] = value
                } else {
                    posts.remove(at: index)
                }
                feedCache[scope] = SocialFeedPage(posts: posts, next: page.next, nextCursor: page.nextCursor)
            } else if scope == .saved, value?.saved == true {
                feedCache[.saved] = nil
            }
        }
    }

    func deletePost(_ postId: String) async throws {
        let _: Empty = try await request("DELETE", "/posts/\(seg(postId))", requiresAuth: true)
        updateCachedPost(postId, with: nil)
        feedVersion += 1
        await refreshMe()
    }

    func comments(_ postId: String) async throws -> [SocialComment] {
        try await request("GET", "/posts/\(seg(postId))/comments")
    }

    private struct CommentBody: Encodable {
        let text: String
        let replyTo: String?
    }

    /// `replyTo` — комментарий, на который отвечаем: ответ встанет в его ветку.
    func addComment(_ postId: String, text: String, replyTo: String? = nil) async throws -> SocialComment {
        try await request("POST", "/posts/\(seg(postId))/comments", json: CommentBody(text: text, replyTo: replyTo), requiresAuth: true)
    }

    func deleteComment(_ id: String) async throws {
        let _: Empty = try await request("DELETE", "/comments/\(seg(id))", requiresAuth: true)
    }

    // MARK: Личные сообщения

    func chats() async throws -> SocialChatList {
        let list: SocialChatList = try await request("GET", "/chats", requiresAuth: true)
        unreadMessages = list.unread
        return list
    }

    struct SocialBadges: Decodable {
        let messages: Int
        let activity: Int
        let invites: Int?
        let challenges: Int?
    }

    func fetchBadges(background: Bool = false) async throws -> SocialBadges {
        try await request("GET", "/badges", requiresAuth: true, background: background)
    }

    /// Сколько непрочитанных сообщений и новой активности — для точек на вкладках.
    func refreshUnread() async {
        guard token != nil else { unreadMessages = 0; unseenActivity = 0; return }
        if let value = try? await fetchBadges() {
            unreadMessages = value.messages
            unseenActivity = value.activity
            challengeInvites = value.challenges ?? 0
            // Приглашения и совместную тренировку спрашиваем, только когда они есть.
            if (value.invites ?? 0) > 0 || together.active != nil || !together.outgoing.isEmpty || !together.incoming.isEmpty {
                await refreshTogether()
            }
        }
    }

    // MARK: Облачная копия тренировок

    struct CloudBackupMeta: Decodable, Sendable {
        let exists: Bool?
        let updatedAt: Double?
        let bytes: Int
        let revision: String?
        let conditionalWrites: Bool?
    }

    struct CloudBackupPayload: Decodable, Sendable {
        let updatedAt: Double
        let bytes: Int
        let data: String
        let revision: String?
    }

    var autoCloudBackupEnabled: Bool {
        get { access(keyPath: \.autoCloudBackupEnabled); return UserDefaults.standard.object(forKey: "social_auto_cloud_backup") as? Bool ?? true }
        set { withMutation(keyPath: \.autoCloudBackupEnabled) { UserDefaults.standard.set(newValue, forKey: "social_auto_cloud_backup") } }
    }

    var lastCloudBackupAt: Double {
        get { access(keyPath: \.lastCloudBackupAt); return UserDefaults.standard.double(forKey: "social_last_cloud_backup_at") }
        set { withMutation(keyPath: \.lastCloudBackupAt) { UserDefaults.standard.set(newValue, forKey: "social_last_cloud_backup_at") } }
    }

    // Только загрузка или успешное восстановление связывает локальную историю
    // с версией облака. Просмотр метаданных не даёт права её перезаписать.
    var cloudBackupRevision: String? {
        UserDefaults.standard.string(forKey: "social_cloud_backup_revision")
    }

    func cancelAutoBackup() {
        autoBackupTask?.cancel()
        autoBackupTask = nil
    }

    func invalidateCloudBackupBase() {
        cloudBackupGeneration += 1
        autoBackupTask?.cancel()
        autoBackupTask = nil
        cloudBackupNeedsReview = false
        UserDefaults.standard.removeObject(forKey: "social_cloud_backup_revision")
    }

    func didRestoreCloudBackup(_ payload: CloudBackupPayload, account: String) {
        guard token == account else { return }
        cloudBackupNeedsReview = false
        UserDefaults.standard.set(payload.revision, forKey: "social_cloud_backup_revision")
        lastCloudBackupAt = payload.updatedAt
    }

    func uploadCloudBackup(_ data: Data, expectedRevision: String?, account: String) async throws -> CloudBackupMeta {
        guard token == account else { throw CancellationError() }
        let generation = cloudBackupGeneration
        let remote: CloudBackupMeta = try await request("GET", "/me/backup", query: [URLQueryItem(name: "meta", value: "1")], requiresAuth: true, token: account)
        guard remote.conditionalWrites == true else {
            throw SocialError(message: "Для безопасного сохранения копии нужно обновить сервер STRAIN.")
        }
        guard generation == cloudBackupGeneration else { throw CancellationError() }
        guard remote.revision == expectedRevision else {
            cloudBackupNeedsReview = true
            throw SocialError(message: "Облачная копия изменилась на другом устройстве. Восстанови её или подтверди замену в настройках.", status: 412)
        }
        let headers = expectedRevision.map { ["If-Match": "\"\($0)\""] } ?? ["If-None-Match": "*"]
        let meta: CloudBackupMeta
        do {
            meta = try await request("PUT", "/me/backup", data: data, contentType: "application/json", requiresAuth: true, token: account, headers: headers)
        } catch {
            if (error as? SocialError)?.status == 412 { cloudBackupNeedsReview = true }
            throw error
        }
        guard generation == cloudBackupGeneration else { throw CancellationError() }
        UserDefaults.standard.set(meta.revision, forKey: "social_cloud_backup_revision")
        cloudBackupNeedsReview = false
        if let updatedAt = meta.updatedAt { lastCloudBackupAt = updatedAt }
        return meta
    }

    func fetchCloudBackupMeta() async throws -> CloudBackupMeta {
        guard let account = token else { throw SocialError.signedOut }
        let meta: CloudBackupMeta = try await request("GET", "/me/backup", query: [URLQueryItem(name: "meta", value: "1")], requiresAuth: true, token: account)
        cloudBackupNeedsReview = meta.exists == true && meta.revision != cloudBackupRevision
        lastCloudBackupAt = meta.updatedAt ?? 0
        return meta
    }

    func downloadCloudBackup() async throws -> CloudBackupPayload {
        try await request("GET", "/me/backup", requiresAuth: true)
    }

    func deleteCloudBackup() async throws {
        let _: Empty = try await request("DELETE", "/me/backup", requiresAuth: true)
        lastCloudBackupAt = 0
        invalidateCloudBackupBase()
    }

    func maybeAutoBackup(profiles: [ProgramProfile], activeProfileID: UUID?) {
        guard isSignedIn, !Self.isPreviewBuild, autoCloudBackupEnabled, !cloudBackupNeedsReview, autoBackupTask == nil, !profiles.isEmpty else { return }
        guard profiles.contains(where: { !$0.setLog.isEmpty || !$0.completionLog.isEmpty }) else { return }
        let nowMs = Date().timeIntervalSince1970 * 1000
        guard nowMs - lastCloudBackupAt > 24 * 60 * 60 * 1000 else { return }
        guard let account = token, let data = try? BackupService.export(profiles, activeProfileID: activeProfileID, socialToken: nil) else { return }
        let expectedRevision = cloudBackupRevision
        let generation = cloudBackupGeneration
        autoBackupTask = Task {
            defer { if generation == cloudBackupGeneration { autoBackupTask = nil } }
            _ = try? await uploadCloudBackup(data, expectedRevision: expectedRevision, account: account)
        }
    }

    // MARK: Совместная тренировка

    func refreshTogether() async {
        guard token != nil else { together = SocialTogetherState(); return }
        if let value: SocialTogetherState = try? await request("GET", "/together", requiresAuth: true) { together = value }
    }

    /// Позвать друга: приглашение придёт ему и появится карточкой в переписке.
    @discardableResult
    func invite(_ username: String) async throws -> SocialTogether {
        let invite: SocialTogether = try await request("POST", "/users/\(seg(username))/together", requiresAuth: true)
        await refreshTogether()
        return invite
    }

    func acceptTogether(_ id: String) async throws {
        let _: SocialTogether = try await request("POST", "/together/\(seg(id))/accept", requiresAuth: true)
        await refreshTogether()
    }

    /// `decline`, `cancel`, `leave` или `done`.
    func respondTogether(_ id: String, _ action: String) async throws {
        let _: Empty = try await request("POST", "/together/\(seg(id))/\(seg(action))", requiresAuth: true)
        await refreshTogether()
    }

    /// Тренировка закончена без поста. Пост сам отмечает напарника закончившим,
    /// а без него совместная висела бы ещё шесть часов — и следующий пост
    /// вышел бы «вместе с» напарником.
    func finishTogether() {
        guard let id = together.active?.id else { return }
        Task { try? await respondTogether(id, "done") }
    }

    /// Сообщения переписки, новые первыми. `after` — только пришедшие позже,
    /// `since` — всё, что появилось или поменялось с `serverTime` прошлого ответа.
    func messages(with username: String, before: String? = nil, after: Double? = nil, since: Double? = nil, changeCursor: String? = nil) async throws -> SocialChatPage {
        var query: [URLQueryItem] = []
        if let before { query.append(URLQueryItem(name: "before", value: before)) }
        if let after { query.append(URLQueryItem(name: "after", value: String(Int(after)))) }
        if let since {
            query.append(URLQueryItem(name: "since", value: String(Int(since))))
            query.append(URLQueryItem(name: "changes", value: "1"))
        }
        if let changeCursor { query.append(URLQueryItem(name: "changeCursor", value: changeCursor)) }
        let page: SocialChatPage = try await request("GET", "/chats/\(seg(username))/messages", query: query, requiresAuth: true)
        // Ответ POST мог потеряться. Копия с сервера тоже подтверждает доставку.
        if !pendingMessages.isEmpty {
            let ids = Set(page.messages.filter(\.fromMe).compactMap(\.clientId))
            for item in pending(for: username) where ids.contains(item.clientId) {
                ChatOutboxStore.remove(item.clientId)
                pendingFailures[item.clientId] = nil
                pendingMessages.removeAll { $0.clientId == item.clientId }
                chatOffline = false
            }
        }
        return page
    }

    private struct MessageBody: Encodable {
        let text: String
        var image: String?
        var voice: String?
        var circle: String?
        var replyTo: String?
        let clientId: String
        var workout: SocialChatWorkout?
        var forward: String?
    }

    private struct EditBody: Encodable { let text: String }

    enum ChatMediaKind: String, CaseIterable, Identifiable {
        case photo
        case circle
        case voice

        var id: String { rawValue }

        var title: String {
            switch self {
            case .photo: return "Фото"
            case .circle: return "Кружки"
            case .voice: return "Голосовые"
            }
        }
    }

    /// Поиск сообщений в конкретной переписке по всей истории.
    func searchMessages(with username: String, query text: String, before: String? = nil) async throws -> SocialChatSearchPage {
        var items = [URLQueryItem(name: "q", value: text)]
        if let before { items.append(URLQueryItem(name: "before", value: before)) }
        return try await request("GET", "/chats/\(seg(username))/search", query: items, requiresAuth: true)
    }

    /// Вложения переписки: фото, видеокружки или голосовые.
    func chatMedia(with username: String, kind: ChatMediaKind, before: String? = nil) async throws -> SocialChatSearchPage {
        var items = [URLQueryItem(name: "kind", value: kind.rawValue)]
        if let before { items.append(URLQueryItem(name: "before", value: before)) }
        return try await request("GET", "/chats/\(seg(username))/media", query: items, requiresAuth: true)
    }

    /// Новый текст своего сообщения или подписи к фото.
    func editMessage(_ id: String, text: String) async throws -> SocialMessage {
        try await request("PATCH", "/messages/\(seg(id))", json: EditBody(text: text), requiresAuth: true)
    }

    /// Голосовое прослушано — точка гаснет и у отправителя.
    func markHeard(_ id: String) {
        guard token != nil else { return }
        Task { let _: Empty? = try? await request("POST", "/messages/\(seg(id))/heard", requiresAuth: true) }
    }

    // MARK: Очередь сообщений

    /// Открытые переписки: ушедшее сообщение сразу встаёт на место своего пузыря.
    @ObservationIgnored private var sentHandlers: [String: (token: UUID, handler: (String, SocialMessage) -> Void)] = [:]
    @ObservationIgnored private var flushingMessages = false
    @ObservationIgnored private var flushRequested = false
    /// Удалённые из очереди, пока уже летели на сервер: дошедшее удаляем и там.
    @ObservationIgnored private var discardedWhileSending: Set<String> = []
    @ObservationIgnored private var sendingClientId: String?

    func onMessageSent(in username: String, token: UUID, _ handler: ((String, SocialMessage) -> Void)?) {
        if let handler {
            sentHandlers[username] = (token, handler)
        } else if sentHandlers[username]?.token == token {
            sentHandlers[username] = nil
        }
    }

    func pending(for username: String) -> [ChatPending] {
        pendingMessages.filter { $0.username == username }
    }

    /// Сообщение — сначала на диск, потом в путь. Нет связи — дождётся её.
    func queue(_ item: ChatPending, photo: Data? = nil, voice: Data? = nil, circleURL: URL? = nil, circlePoster: Data? = nil) {
        guard token != nil else { return }
        ChatOutboxStore.save(item, photo: photo, voice: voice, circleURL: circleURL, circlePoster: circlePoster)
        pendingMessages.append(item)
        flushMessages()
    }

    func retryPending(_ clientId: String) {
        pendingFailures[clientId] = nil
        flushMessages()
    }

    func discardPending(_ clientId: String) {
        if sendingClientId == clientId { discardedWhileSending.insert(clientId) }
        ChatOutboxStore.remove(clientId)
        pendingMessages.removeAll { $0.clientId == clientId }
        pendingFailures[clientId] = nil
    }

    /// Отправляет очередь по порядку. Нет связи — останавливается до следующего
    /// раза; сервер отказал — сообщение помечается и не мешает остальным.
    func flushMessages() {
        guard let accountToken = token else { return }
        if flushingMessages {
            flushRequested = true
            return
        }
        guard pendingMessages.contains(where: { pendingFailures[$0.clientId] == nil }) else { return }
        flushingMessages = true
        Task {
            var stalled = false
            delivery: for item in pendingMessages.sorted(by: { $0.createdAt < $1.createdAt }) where pendingFailures[item.clientId] == nil {
                // Пока отправляли предыдущие, это сообщение могли удалить.
                guard pendingMessages.contains(where: { $0.clientId == item.clientId }) else { continue }
                sendingClientId = item.clientId
                defer { sendingClientId = nil }
                do {
                    guard let sent = try await deliver(item, accountToken: accountToken), token == accountToken else {
                        discardedWhileSending.remove(item.clientId)
                        continue
                    }
                    chatOffline = false
                    // Пока сообщение летело, его отменили — убираем и с сервера.
                    if discardedWhileSending.remove(item.clientId) != nil {
                        let _: Empty? = try? await request("DELETE", "/messages/\(seg(sent.id))", requiresAuth: true, token: accountToken)
                        continue
                    }
                    ChatOutboxStore.remove(item.clientId)
                    pendingMessages.removeAll { $0.clientId == item.clientId }
                    sentHandlers[item.username]?.handler(item.clientId, sent)
                } catch let error as SocialError where error.isRetryable {
                    guard token == accountToken, pendingMessages.contains(where: { $0.clientId == item.clientId }) else {
                        discardedWhileSending.remove(item.clientId)
                        continue
                    }
                    chatOffline = true
                    stalled = true
                    break delivery
                } catch is CancellationError {
                    stalled = true
                    break delivery
                } catch {
                    if discardedWhileSending.remove(item.clientId) == nil, token == accountToken,
                       pendingMessages.contains(where: { $0.clientId == item.clientId }) {
                        pendingFailures[item.clientId] = error.socialMessage ?? "Не отправлено"
                    }
                }
            }
            flushingMessages = false
            let again = flushRequested && (!stalled || token != accountToken)
            flushRequested = false
            if again { flushMessages() }
        }
    }

    private func savePending(_ item: ChatPending) {
        ChatOutboxStore.update(item)
        if let index = pendingMessages.firstIndex(where: { $0.clientId == item.clientId }) { pendingMessages[index] = item }
    }

    /// Фото и звук грузятся один раз, потом уходит само сообщение. Повтор с тем же
    /// clientId сервер не дублирует, поэтому оборванную отправку можно повторять.
    private func deliver(_ pending: ChatPending, accountToken: String) async throws -> SocialMessage? {
        func shouldSend() -> Bool {
            token == accountToken && pendingMessages.contains { $0.clientId == pending.clientId }
        }
        guard shouldSend() else { return nil }
        var item = pending
        if item.hasPhotoFile && item.uploadedImage == nil {
            guard let data = ChatOutboxStore.photo(item.clientId) else { throw SocialError(message: "Фото потерялось — отправь его заново", status: 400) }
            let imageId = try await uploadImage(data)
            guard shouldSend() else { return nil }
            item.uploadedImage = imageId
            if let url = imageURL(imageId) { ImagePipeline.shared.seed(data, for: url) }
            savePending(item)
        }
        if item.hasVoiceFile, item.uploadedVoice == nil, let voice = item.voice {
            guard let data = ChatOutboxStore.voice(item.clientId) else { throw SocialError(message: "Запись потерялась — запиши заново", status: 400) }
            item.uploadedVoice = try await uploadVoice(data, durationMs: voice.durationMs, waveform: voice.waveform).id
            guard shouldSend() else { return nil }
            savePending(item)
        }
        if item.hasCircleFile, item.uploadedCircle == nil, let circle = item.circle {
            guard let fileURL = ChatOutboxStore.circleURL(item.clientId) else {
                throw SocialError(message: "Кружок потерялся — запиши заново", status: 400)
            }
            if item.uploadedPoster == nil, let posterData = ChatOutboxStore.circlePoster(item.clientId) {
                do {
                    let posterId = try await uploadImage(posterData)
                    guard shouldSend() else { return nil }
                    item.uploadedPoster = posterId
                    if let url = imageURL(posterId) { ImagePipeline.shared.seed(posterData, for: url) }
                    savePending(item)
                } catch let error as SocialError where error.isRetryable {
                    throw error
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    // Некритичная ошибка превью (4xx) — отправляем кружок без постера.
                }
            }
            let uploaded = try await uploadCircle(fileURL: fileURL, durationMs: circle.durationMs, poster: item.uploadedPoster)
            guard shouldSend() else { return nil }
            item.uploadedCircle = uploaded.id
            // Кэшируем отправленный кружок локально — автор пересмотрит его мгновенно без повторной загрузки.
            let cacheDest = await CirclePlayer.cacheURL(for: uploaded.id)
            if !FileManager.default.fileExists(atPath: cacheDest.path) {
                try? FileManager.default.copyItem(at: fileURL, to: cacheDest)
            }
            savePending(item)
        }
        var body = MessageBody(text: item.text, replyTo: item.replyTo?.id, clientId: item.clientId, workout: item.workout, forward: item.forward)
        if item.forward == nil {
            body.image = item.hasPhotoFile ? item.uploadedImage : item.image
            body.voice = item.hasVoiceFile ? item.uploadedVoice : nil
            body.circle = item.hasCircleFile ? item.uploadedCircle : nil
        }
        do {
            return try await request("POST", "/chats/\(seg(item.username))/messages", json: body, requiresAuth: true, token: accountToken)
        } catch let error as SocialError where error.status == 404 && item.replyTo != nil && error.message == "Сообщение удалено" {
            // Сообщение, на которое отвечали, удалили, пока ждали связи, — уходим без цитаты.
            guard shouldSend() else { return nil }
            item.replyTo = nil
            savePending(item)
            return try await deliver(item, accountToken: accountToken)
        }
    }

    /// Звук голосового (AAC в m4a); длительность и волна — в адресе.
    func uploadVoice(_ data: Data, durationMs: Int, waveform: String) async throws -> SocialVoice {
        try await request(
            "POST", "/voices",
            query: [URLQueryItem(name: "durationMs", value: String(durationMs)), URLQueryItem(name: "waveform", value: waveform)],
            data: data,
            contentType: "audio/mp4",
            requiresAuth: true
        )
    }

    func voiceURL(_ id: String) -> URL? {
        URL(string: "\(serverURL)/v2/voices/\(seg(id))")
    }

    /// Видеосообщение-кружок (MP4 H.264/AAC): длительность и опциональный постер — в адресе.
    func uploadCircle(fileURL: URL, durationMs: Int, poster: String?) async throws -> SocialCircle {
        let data = try Data(contentsOf: fileURL, options: .mappedIfSafe)
        var query = [URLQueryItem(name: "durationMs", value: String(durationMs))]
        if let poster { query.append(URLQueryItem(name: "poster", value: poster)) }
        return try await request(
            "POST", "/circles",
            query: query,
            data: data,
            contentType: "video/mp4",
            requiresAuth: true
        )
    }

    func circleURL(_ id: String) -> URL? {
        URL(string: "\(serverURL)/v2/circles/\(seg(id))")
    }

    private struct ReactBody: Encodable { let emoji: String }

    /// Реакция на сообщение; та же ещё раз — снимает её.
    func react(_ messageId: String, emoji: String) async throws -> SocialMessage {
        try await request("POST", "/messages/\(seg(messageId))/react", json: ReactBody(emoji: emoji), requiresAuth: true)
    }

    @ObservationIgnored private var typingSentAt: [String: Date] = [:]

    /// «Печатает…» у собеседника: не чаще раза в три секунды.
    func sendTyping(to username: String) {
        guard token != nil else { return }
        let now = Date()
        if let last = typingSentAt[username], now.timeIntervalSince(last) < 3 { return }
        typingSentAt[username] = now
        Task { let _: Empty? = try? await request("POST", "/chats/\(seg(username))/typing", requiresAuth: true) }
    }

    func deleteMessage(_ id: String) async throws {
        let _: Empty = try await request("DELETE", "/messages/\(seg(id))", requiresAuth: true)
    }

    // MARK: Активность

    func activity() async throws -> SocialActivityPage {
        let page: SocialActivityPage = try await request("GET", "/activity", requiresAuth: true)
        unseenActivity = page.unseen
        return page
    }

    /// Всё в списке активности просмотрено — точка гаснет.
    func markActivitySeen() async {
        guard token != nil else { return }
        unseenActivity = 0
        let _: Empty? = try? await request("POST", "/activity/seen", requiresAuth: true)
    }

    // MARK: Тренируется сейчас

    @discardableResult
    func refreshLive() async -> [SocialLiveFriend] {
        guard token != nil else { liveFriends = []; return [] }
        if let friends: [SocialLiveFriend] = try? await request("GET", "/live", requiresAuth: true) { liveFriends = friends }
        return liveFriends
    }

    @ObservationIgnored private var lastLive: (live: SocialLive, sentAt: Date)?
    @ObservationIgnored private var liveTask: Task<Void, Never>?

    /// Идущая тренировка — друзьям. Одинаковое не шлём чаще раза в пять минут:
    /// этого хватает, чтобы статус на сервере не протух.
    func reportLive(_ live: SocialLive?) {
        guard !Self.isPreviewBuild, let account = token else { return }
        // Скрытая тренировка всё равно видна напарнику по совместной.
        let partnerOnly = !sharesLive && together.active != nil
        guard var live, sharesLive || partnerOnly else {
            if lastLive != nil { Task { if token == account { await clearLive() } } }
            return
        }
        if partnerOnly { live.partnerOnly = true }
        if let last = lastLive, last.live == live, Date().timeIntervalSince(last.sentAt) < 300 { return }
        lastLive = (live, Date())
        liveTask?.cancel()
        liveTask = Task { [weak self] in
            // Несколько отметок подряд — один запрос.
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let self, !Task.isCancelled, self.token == account else { return }
            do {
                let _: Empty = try await self.request("PUT", "/me/live", json: live, requiresAuth: true, token: account)
            } catch {
                // Неудачная отправка не должна блокировать повтор на пять минут.
                if !Task.isCancelled, self.token == account, self.lastLive?.live == live { self.lastLive = nil }
            }
        }
    }

    func clearLive() async {
        liveTask?.cancel()
        lastLive = nil
        guard !Self.isPreviewBuild, token != nil else { return }
        let _: Empty? = try? await request("DELETE", "/me/live", requiresAuth: true)
    }

    @discardableResult
    func sendCheer(to username: String, preset: LiveCheerPreset) async -> Bool {
        guard !Self.isPreviewBuild, token != nil else { return false }
        struct Body: Encodable { let preset: String }
        struct Ack: Decodable { let id: String }
        return (try? await request("POST", "/users/\(seg(username))/cheer", json: Body(preset: preset.rawValue), requiresAuth: true) as Ack) != nil
    }

    func pollCheers() async -> [SocialLiveCheer] {
        guard !Self.isPreviewBuild, token != nil else { return [] }
        let page: SocialCheersPage? = try? await request("GET", "/me/cheers", requiresAuth: true)
        return page?.cheers ?? []
    }

    // MARK: Рейтинг недели

    func leaderboard() async throws -> [SocialLeaderboardEntry] {
        try await request("GET", "/leaderboard", requiresAuth: true)
    }

    /// Кто выигрывал прошлые недели среди своих — новые первыми.
    func leaderboardHistory() async throws -> [SocialWeekWinner] {
        try await request("GET", "/leaderboard/history", requiresAuth: true)
    }

    // MARK: Челленджи

    private struct NewChallenge: Encodable {
        let kind: String
        let weeks: Int
        let invite: [String]
        let startsAt: Double
    }

    private struct ChallengeScores: Encodable { let scores: [ChallengeScoreUpdate] }
    private struct ScoresResponse: Decodable { let updated: Int }

    func challenges() async throws -> [SocialChallenge] {
        try await request("GET", "/challenges", requiresAuth: true)
    }

    /// Начало — полночь сегодняшнего дня: тренировка, сделанная утром, уже в счёт.
    func createChallenge(kind: ChallengeKind, weeks: Int, invite: [String], now: Date = Date()) async throws -> SocialChallenge {
        let start = WeeklyStatsBuilder.calendar.startOfDay(for: now)
        return try await request(
            "POST", "/challenges",
            json: NewChallenge(kind: kind.rawValue, weeks: weeks, invite: invite, startsAt: (start.timeIntervalSince1970 * 1000).rounded()),
            requiresAuth: true
        )
    }

    func challenge(_ id: String, action: String) async throws -> SocialChallenge {
        try await request("POST", "/challenges/\(seg(id))/\(seg(action))", requiresAuth: true)
    }

    func postChallengeScores(_ scores: [ChallengeScoreUpdate]) async throws {
        let _: ScoresResponse = try await request("PUT", "/challenges/scores", json: ChallengeScores(scores: scores), requiresAuth: true)
    }

    // MARK: Фото

    private struct ImageResponse: Decodable { let id: String }

    /// Фото уменьшается до 1280 px по длинной стороне: так пост грузится быстро,
    /// а в бесплатную базу помещаются тысячи тренировок.
    func uploadImage(_ data: Data) async throws -> String {
        let response: ImageResponse = try await request("POST", "/images", data: data, contentType: "image/jpeg", requiresAuth: true)
        return response.id
    }

    /// Serialize drops so an earlier response cannot overwrite a later placement.
    func saveBadgePositions(_ positions: [String: ShowcaseBadgePosition], onSaved: @escaping () -> Void = {}, onFailure: @escaping (String) -> Void) {
        guard let account = token else { return }
        let previous = badgePositionSave
        badgePositionSave = Task {
            await previous?.value
            guard token == account else { return }
            var patch = ProfilePatch()
            patch.badgePositions = positions
            do {
                try await update(patch, for: account)
                if token == account { onSaved() }
            }
            catch { if token == account { onFailure(error.socialMessage ?? error.localizedDescription) } }
        }
    }

    func profileMediaURL(_ id: String) -> URL? { URL(string: "\(serverURL)/v2/profile-media/\(seg(id))") }

    func uploadProfileMotion(_ data: Data, mime: String, durationMs: Int) async throws -> String {
        let response: ImageResponse = try await request("POST", "/profile-media", query: [URLQueryItem(name: "durationMs", value: String(durationMs))], data: data, contentType: mime, requiresAuth: true)
        return response.id
    }

    func uploadImage(_ image: UIImage, maxSide: CGFloat = 1280) async throws -> String {
        // Сжатие — в фоне: на главном потоке экран замирал, пока готовилось фото.
        let prepared = await Task.detached(priority: .userInitiated) { SocialService.jpeg(image, maxSide: maxSide) }.value
        guard let data = prepared else { throw SocialError(message: "Не удалось подготовить фото") }
        return try await uploadImage(data)
    }

    nonisolated static func jpeg(_ image: UIImage, maxSide: CGFloat = 1280, quality: CGFloat = 0.72) -> Data? {
        let size = image.size
        let scale = min(1, maxSide / max(size.width, size.height, 1))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: quality)
    }

    // MARK: Публикация

    /// Кладёт пост в очередь на телефоне и сразу пробует отправить.
    /// Нет связи — пост дождётся следующего открытия приложения.
    ///
    /// Фото сжимаются в фоне: пять снимков на главном потоке замораживали
    /// экран как раз в момент «Готово» в конце тренировки.
    func enqueue(_ draft: SocialPostDraft, photos: [UIImage]) {
        guard let owner = postQueueOwner else { return }
        let images = Array(photos.prefix(5))
        guard !images.isEmpty else {
            store(draft, files: [], owner: owner)
            return
        }
        Task { [weak self] in
            let files = await Task.detached(priority: .userInitiated) {
                images.compactMap { SocialService.jpeg($0) }
            }.value
            guard files.count == images.count else {
                if self?.postQueueOwner == owner { self?.outboxError = "Не удалось открыть фото" }
                return
            }
            self?.store(draft, files: files, owner: owner)
        }
    }

    private func store(_ draft: SocialPostDraft, files: [Data], owner: String) {
        var saved = draft
        saved.ownerKey = owner
        saved.photoCount = files.count
        saved.uploadedPhotos = Array(repeating: nil, count: files.count)
        do {
            try SocialOutboxStore.save(saved, photos: files)
            reloadPostQueue()
            flushOutbox()
        } catch {
            if postQueueOwner == owner {
                outboxError = "Не удалось сохранить тренировку для ленты — проверь свободное место на телефоне"
            }
        }
    }

    func discard(_ draft: SocialPostDraft) {
        if sendingDraftId == draft.clientId { discardedDrafts.insert(draft.clientId) }
        SocialOutboxStore.remove(draft.clientId)
        reloadPostQueue()
        if outbox.isEmpty { outboxError = nil }
    }

    private var postQueueOwner: String? {
        token.map { value in
            // Оба адреса ведут на один VPS. Сохраняем ключ очереди из версии 3.9.0.
            let address = serverURL
            let queueServer = address == Self.defaultServer ? Self.legacyServer : address
            return Data(SHA256.hash(data: Data((queueServer + "\n" + value).utf8))).base64EncodedString()
        }
    }

    private static let oldDraftMessage = "Подтверди отправку публикаций, сохранённых старой версией."

    private func reloadPostQueue() {
        guard let owner = postQueueOwner else { outbox = []; return }
        outbox = SocialOutboxStore.loadAll().filter { $0.ownerKey == owner || $0.ownerKey == nil }
        if outbox.contains(where: { $0.ownerKey == nil }) {
            if outboxError == nil { outboxError = Self.oldDraftMessage }
        } else if outboxError == Self.oldDraftMessage {
            outboxError = nil
        }
    }

    private struct PostBody: Encodable {
        let clientId: String
        let title: String
        let description: String
        let durationSeconds: Int
        let volumeKg: Double
        let sets: Int
        let effort: Int?
        let photos: [String]
        let workout: SocialWorkout
        let together: String?
    }

    func flushOutbox(confirmLegacy: Bool = false) {
        flushMessages()
        guard let token, let owner = postQueueOwner, !isFlushing else { return }
        let batch = outbox.filter { $0.ownerKey == owner || (confirmLegacy && $0.ownerKey == nil) }
        guard !batch.isEmpty else { return }
        isFlushing = true
        outboxError = nil
        Task {
            var stopped = false
            for var draft in batch {
                guard postQueueOwner == owner else { break }
                guard !discardedDrafts.contains(draft.clientId), outbox.contains(where: { $0.clientId == draft.clientId }) else {
                    discardedDrafts.remove(draft.clientId)
                    continue
                }
                sendingDraftId = draft.clientId
                defer { sendingDraftId = nil }
                do {
                    if draft.ownerKey == nil {
                        draft.ownerKey = owner
                        draft.uploadedPhotos = Array(repeating: nil, count: draft.photoCount)
                        try SocialOutboxStore.update(draft)
                    }
                    if draft.uploadedPhotos.count != draft.photoCount {
                        draft.uploadedPhotos = Array(repeating: nil, count: draft.photoCount)
                    }
                    for index in 0..<draft.photoCount where draft.uploadedPhotos[index] == nil {
                        guard postQueueOwner == owner, !discardedDrafts.contains(draft.clientId) else { break }
                        guard let data = SocialOutboxStore.photo(draft.clientId, index) else {
                            throw SocialError(message: "Фото публикации потерялось", status: 400)
                        }
                        let image: ImageResponse = try await request("POST", "/images", data: data,
                            contentType: "image/jpeg", requiresAuth: true, token: token)
                        guard postQueueOwner == owner, !discardedDrafts.contains(draft.clientId) else { break }
                        draft.uploadedPhotos[index] = image.id
                        try SocialOutboxStore.update(draft)
                    }
                    guard postQueueOwner == owner else { break }
                    if discardedDrafts.remove(draft.clientId) != nil {
                        SocialOutboxStore.remove(draft.clientId)
                        reloadPostQueue()
                        continue
                    }
                    let body = PostBody(
                        clientId: draft.clientId,
                        title: draft.title,
                        description: draft.description,
                        durationSeconds: draft.durationSeconds,
                        volumeKg: draft.volumeKg,
                        sets: draft.sets,
                        effort: draft.effort,
                        photos: draft.uploadedPhotos.compactMap { $0 },
                        workout: draft.workout,
                        together: draft.together
                    )
                    let sent: SocialPost = try await request("POST", "/posts", json: body, requiresAuth: true, token: token)
                    SocialOutboxStore.remove(draft.clientId)
                    reloadPostQueue()
                    if discardedDrafts.remove(draft.clientId) != nil {
                        let _: Empty? = try? await request("DELETE", "/posts/\(seg(sent.id))", requiresAuth: true, token: token)
                    } else {
                        feedVersion += 1
                    }
                } catch {
                    if discardedDrafts.remove(draft.clientId) != nil {
                        SocialOutboxStore.remove(draft.clientId)
                        reloadPostQueue()
                        continue
                    }
                    if postQueueOwner == owner { outboxError = error.socialMessage }
                    // Непригодное вложение или отклонённый пост не блокирует остальные.
                    if let failure = error as? SocialError, !failure.isRetryable, failure.status != 401 { continue }
                    stopped = true
                    break
                }
            }
            isFlushing = false
            // Пока шла отправка, в очередь мог встать ещё один пост: повторный
            // вызов в это время ничего не делал, и пост ждал до следующего
            // открытия приложения. Шлём его сразу — только новые, чтобы пост,
            // который не удалось убрать с диска, не уходил по кругу.
            let attempted = Set(batch.map(\.clientId))
            reloadPostQueue()
            if !stopped || postQueueOwner != owner,
               outbox.contains(where: { $0.ownerKey != nil && !attempted.contains($0.clientId) }) {
                flushOutbox()
            }
            await refreshMe()
            // Пост совместной тренировки отмечает её законченной.
            if together.active != nil { await refreshTogether() }
        }
    }
}

/// Обёртка, чтобы закодировать любое `Encodable` в один вызов `JSONEncoder`.
private struct AnyEncodable: Encodable {
    let value: Encodable
    init(_ value: Encodable) { self.value = value }
    func encode(to encoder: Encoder) throws { try value.encode(to: encoder) }
}

// MARK: - Очередь публикаций на диске

/// Каждый неотправленный пост — папка с `draft.json` и фото `photo-N.jpg`.
enum SocialOutboxStore {
    private static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("SocialOutbox", isDirectory: true)
    }

    private static func folder(_ id: String) -> URL { root.appendingPathComponent(id, isDirectory: true) }

    static func save(_ draft: SocialPostDraft, photos: [Data]) throws {
        let dir = folder(draft.clientId)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            for (index, data) in photos.enumerated() {
                try data.write(to: dir.appendingPathComponent("photo-\(index).jpg"), options: .atomic)
            }
            try update(draft)
        } catch {
            remove(draft.clientId)
            throw error
        }
    }

    static func update(_ draft: SocialPostDraft) throws {
        let file = folder(draft.clientId).appendingPathComponent("draft.json")
        try JSONEncoder().encode(draft).write(to: file, options: .atomic)
    }

    static func photo(_ id: String, _ index: Int) -> Data? {
        try? Data(contentsOf: folder(id).appendingPathComponent("photo-\(index).jpg"))
    }

    static func remove(_ id: String) {
        try? FileManager.default.removeItem(at: folder(id))
    }

    static func loadAll() -> [SocialPostDraft] {
        guard let items = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] }
        return items.compactMap { dir in
            guard let data = try? Data(contentsOf: dir.appendingPathComponent("draft.json")) else { return nil }
            return try? JSONDecoder().decode(SocialPostDraft.self, from: data)
        }
        .sorted { $0.createdAt < $1.createdAt }
    }
}

// MARK: - Очередь сообщений на диске

/// Каждое неотправленное сообщение — папка с `pending.json`, рядом `photo.jpg`
/// или `voice.m4a`, если они ещё не загружены.
enum ChatOutboxStore {
    private static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("ChatOutbox", isDirectory: true)
    }

    private static func folder(_ id: String) -> URL { root.appendingPathComponent(id, isDirectory: true) }

    static func save(_ item: ChatPending, photo: Data?, voice: Data?, circleURL: URL? = nil, circlePoster: Data? = nil) {
        let dir = folder(item.clientId)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let photo { try? photo.write(to: dir.appendingPathComponent("photo.jpg"), options: .atomic) }
        if let voice { try? voice.write(to: dir.appendingPathComponent("voice.m4a"), options: .atomic) }
        if let circleURL {
            let dest = dir.appendingPathComponent("circle.mp4")
            try? FileManager.default.removeItem(at: dest)
            if (try? FileManager.default.moveItem(at: circleURL, to: dest)) == nil {
                try? FileManager.default.copyItem(at: circleURL, to: dest)
            }
        }
        if let circlePoster { try? circlePoster.write(to: dir.appendingPathComponent("circle_poster.jpg"), options: .atomic) }
        update(item)
    }

    static func update(_ item: ChatPending) {
        let dir = folder(item.clientId)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(item) {
            try? data.write(to: dir.appendingPathComponent("pending.json"), options: .atomic)
        }
    }

    static func photo(_ id: String) -> Data? {
        try? Data(contentsOf: folder(id).appendingPathComponent("photo.jpg"))
    }

    static func voice(_ id: String) -> Data? {
        try? Data(contentsOf: folder(id).appendingPathComponent("voice.m4a"))
    }

    static func circleURL(_ id: String) -> URL? {
        let url = folder(id).appendingPathComponent("circle.mp4")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func circlePoster(_ id: String) -> Data? {
        try? Data(contentsOf: folder(id).appendingPathComponent("circle_poster.jpg"))
    }

    static func remove(_ id: String) {
        try? FileManager.default.removeItem(at: folder(id))
    }

    static func loadAll() -> [ChatPending] {
        guard let items = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] }
        return items.compactMap { dir in
            guard let data = try? Data(contentsOf: dir.appendingPathComponent("pending.json")) else { return nil }
            return try? JSONDecoder().decode(ChatPending.self, from: data)
        }
        .sorted { $0.createdAt < $1.createdAt }
    }
}
