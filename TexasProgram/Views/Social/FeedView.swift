import SwiftUI

/// Вкладка «Главное»: тренировки всех, кто пользуется STRAIN, или только подписок.
struct FeedView: View {
    var onFindPeople: () -> Void
    var onCreateProfile: () -> Void
    var navigationPath: Binding<NavigationPath>? = nil
    var embedded = false
    var reselectTick: Int = 0
    var postUpdate: SocialPostUpdate? = nil

    @Environment(\.accountNavigation) private var account
    @State private var scope: SocialService.FeedScope = .all
    @State private var posts: [SocialPost] = []
    @State private var next: String?
    @State private var revision = UUID()
    @State private var loading = false
    @State private var loadingMore = false
    @State private var moreError: String?
    @State private var changedWhileLoading: [String: SocialPost?] = [:]
    @State private var error: String?
    @State private var localPath = NavigationPath()
    @State private var confirmDiscard = false
    /// Обновление по повторному нажатию на «Лента» — с крутилкой сверху.
    @State private var tabRefreshing = false

    private var pathBinding: Binding<NavigationPath> { navigationPath ?? $localPath }
    private var path: NavigationPath {
        get { pathBinding.wrappedValue }
        nonmutating set { pathBinding.wrappedValue = newValue }
    }

    private var social: SocialService { .shared }

    @ViewBuilder
    var body: some View {
        Group {
            if embedded {
                feedScroll
            } else {
                NavigationStack(path: pathBinding) {
                    feedScroll
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) { scopeMenu }
                            ToolbarItem(placement: .topBarTrailing) {
                                HStack(spacing: 18) {
                                    if social.isSignedIn {
                                        Button { path.append(FeedRoute.activity) } label: {
                                            Image(systemName: "bell")
                                                .font(.system(size: 18, weight: .semibold))
                                                .foregroundStyle(.ink)
                                                .overlay(alignment: .topTrailing) {
                                                    if social.unseenActivity > 0 {
                                                        Circle()
                                                            .fill(Theme.record)
                                                            .frame(width: 9, height: 9)
                                                            .offset(x: 3, y: -2)
                                                    }
                                                }
                                        }
                                        .accessibilityLabel(social.unseenActivity > 0 ? L("Активность, есть новое") : L("Активность"))
                                    }
                                    Button(action: onFindPeople) {
                                        Image(systemName: "magnifyingglass")
                                            .font(.system(size: 18, weight: .semibold))
                                            .foregroundStyle(.ink)
                                    }
                                    .accessibilityLabel(L("Найти людей"))
                                }
                            }
                        }
                        .accountNavigation(path: pathBinding, handlesFeedRoutes: true)
                        .navigationBarTitleDisplayMode(.inline)
                        .navigationDestination(for: FeedRoute.self) { route in
                            route.destination(path: pathBinding) { id, value in replace(id, with: value) }
                        }
                }
                .onTabReselect(.community) {
                    guard path.isEmpty else {
                        path = NavigationPath()
                        return
                    }
                    TabReselection.shared.scrollToTop(.community)
                    triggerTabRefresh()
                }
            }
        }
        .onChange(of: postUpdate?.token) { _, _ in
            if let update = postUpdate { replace(update.id, with: update.post) }
        }
        .task(id: "\(scope.rawValue)-\(social.feedVersion)") { await reload() }
        // Кто в зале — раз в минуту, пока лента на экране.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                await social.refreshLive()
            }
        }
    }

    private var feedScroll: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 0).id("feed-top")
                    if tabRefreshing {
                        ProgressView().tint(.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .transition(.opacity)
                    }
                    if embedded && social.isSignedIn {
                        embeddedScopeBar
                            .padding(.top, 8)
                            .padding(.bottom, 4)
                    }
                    if !social.isSignedIn {
                        signUpTeaser.padding(.bottom, 8)
                    }
                    if let active = social.together.active {
                        TogetherCard(together: active)
                            .padding(.top, 8)
                    }
                    if social.isSignedIn && !social.liveFriends.isEmpty {
                        LiveFriendsStrip(friends: social.liveFriends) { path.append(FeedRoute.user($0)) }
                            .padding(.top, 8)
                            .padding(.bottom, 6)
                    }
                    outbox
                    if social.outbox.isEmpty, let message = social.outboxError {
                        Text(L(message))
                            .foregroundStyle(Theme.warning)
                            .padding(.vertical, 8)
                    }
                    if let error, !loading {
                        SocialErrorCard(message: error) { Task { await reload() } }
                            .padding(.top, 20)
                    } else if posts.isEmpty && !loading {
                        empty.padding(.top, 30)
                    }
                    ForEach(posts) { post in
                        PostCardView(
                            post: post,
                            onOpen: { path.append(FeedRoute.post(post)) },
                            onOpenAuthor: { path.append(FeedRoute.user(post.author.username)) },
                            onChange: { replace(post.id, with: $0) },
                            showsWorkout: true
                        )
                        Divider().overlay(Color.ink.opacity(0.07))
                    }
                    if !loading, let next {
                        if let moreError {
                            SocialErrorCard(message: moreError) { Task { await loadMore() } }
                        } else {
                            Color.clear.frame(height: 1)
                                .task(id: next) { await loadMore() }
                        }
                    }
                    if loadingMore || (loading && posts.isEmpty) {
                        ProgressView().tint(.ink).frame(maxWidth: .infinity).padding(24)
                    }
                    Spacer(minLength: 110)
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .refreshable { await reload() }
            .background(Color.canvas.ignoresSafeArea())
            .onChange(of: reselectTick) { _, _ in
                withAnimation(Motion.snappy) { proxy.scrollTo("feed-top", anchor: .top) }
                triggerTabRefresh()
            }
        }
    }

    private var embeddedScopeBar: some View {
        HStack(spacing: 8) {
            scopePill(.all, title: L("Все"))
            scopePill(.following, title: L("Подписки"))
            scopePill(.saved, title: L("Сохранённое"), icon: "bookmark.fill")
            Spacer()
        }
    }

    private func scopePill(_ item: SocialService.FeedScope, title: String, icon: String? = nil) -> some View {
        let active = scope == item
        return Button {
            withAnimation(Motion.snappy) { selectScope(item) }
        } label: {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .bold))
                }
                Text(title)
                    .font(.strain(size: 13, weight: .bold))
            }
            .foregroundStyle(active ? Color.canvas : Color.ink.opacity(0.72))
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(active ? Color.ink : Color.tone(0.12), in: Capsule())
        }
        .buttonStyle(.pressable)
    }

    private func triggerTabRefresh() {
        guard !loading else { return }
        Task {
            withAnimation(Motion.snappy) { tabRefreshing = true }
            await reload()
            withAnimation(Motion.snappy) { tabRefreshing = false }
        }
    }

    private var scopeMenu: some View {
        Menu {
            Picker(L("Лента"), selection: Binding(get: { scope }, set: selectScope)) {
                ForEach(SocialService.FeedScope.allCases) { item in
                    let label = item == .all ? L("Все в STRAIN") : (item == .following ? L("Мои подписки") : L("Сохранённое"))
                    Text(label).tag(item)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(scope == .all ? L("Главное") : (scope == .following ? L("Подписки") : L("Сохранённое")))
                    .font(.strain(size: 30, weight: .heavy, design: Theme.fontDesign))
                    .foregroundStyle(.ink)
                // Без профиля подписок нет — и выбирать нечего.
                if social.isSignedIn {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.5))
                }
            }
            .fixedSize()
        }
        .disabled(!social.isSignedIn)
    }

    @ViewBuilder
    private var outbox: some View {
        if !social.outbox.isEmpty {
            HStack(spacing: 12) {
                if social.isFlushing {
                    ProgressView().tint(.ink)
                } else {
                    Image(systemName: "icloud.and.arrow.up")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(social.isFlushing ? L("Публикую тренировку…") : L("Тренировка ждёт отправки"))
                        .font(.strain(size: 15, weight: .bold))
                        .foregroundStyle(.ink)
                    if let message = social.outboxError, !social.isFlushing {
                        Text(message)
                            .font(.strain(size: 12))
                            .foregroundStyle(Color.ink.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer()
                if !social.isFlushing {
                    VStack(alignment: .trailing, spacing: 8) {
                        Button(L("Отправить")) { social.flushOutbox(confirmLegacy: true) }
                            .font(.strain(size: 14, weight: .bold))
                            .foregroundStyle(Theme.accent)
                        // Сервер отказал — пост не застрянет в очереди навсегда.
                        if social.outboxError != nil {
                            Button(L("Удалить")) { confirmDiscard = true }
                                .font(.strain(size: 13, weight: .semibold))
                                .foregroundStyle(Color.ink.opacity(0.5))
                        }
                    }
                }
            }
            .padding(16)
            .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.top, 8)
            .confirmationDialog(L("Не публиковать тренировку?"), isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button(L("Убрать из очереди"), role: .destructive) {
                    for draft in social.outbox { social.discard(draft) }
                }
                Button(L("Отмена"), role: .cancel) {}
            } message: {
                Text(L("Пост не уйдёт в ленту. Сама тренировка останется в приложении."))
            }
        }
    }

    private var signUpTeaser: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Делись тренировками"))
                .font(.strain(size: 20, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(.ink)
            Text(L("Создай профиль: в конце тренировки сделаешь фото — и оно появится здесь вместе с весами и подходами. Друзья поставят лайк или напишут комментарий."))
                .font(.strain(size: 14))
                .foregroundStyle(Color.ink.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if account != nil { path.append(AccountRoute.profile) } else { onCreateProfile() }
            } label: {
                Text(L("Создать профиль"))
                    .font(.strain(size: 15, weight: .bold))
                    .foregroundStyle(.canvas)
                    .padding(.horizontal, 18)
                    .frame(height: 44)
                    .background(Color.ink, in: Capsule())
            }
            .buttonStyle(.pressable)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.top, 8)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: scope == .all ? "figure.strengthtraining.traditional" : (scope == .following ? "person.2" : "bookmark"))
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.35))
            Text(scope == .all
                 ? L("В ленте пока пусто")
                 : (scope == .following
                    ? L("Здесь появятся тренировки тех, на кого ты подписан")
                    : L("Сохранённых постов пока нет")))
                .font(.strain(size: 16, weight: .bold))
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
            Text(scope == .all
                 ? L("Закончи тренировку и опубликуй её — будешь первым.")
                 : (scope == .following
                    ? L("Найди друзей по юзернейму и подпишись.")
                    : L("Нажми на флажок под любым постом в ленте — он появится здесь.")))
                .font(.strain(size: 14))
                .foregroundStyle(Color.ink.opacity(0.55))
                .multilineTextAlignment(.center)
            if scope == .following {
                Button(L("Найти людей"), action: onFindPeople)
                    .font(.strain(size: 15, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }

    private func selectScope(_ value: SocialService.FeedScope) {
        guard scope != value else { return }
        revision = UUID()
        loading = false
        loadingMore = false
        moreError = nil
        error = nil
        scope = value
        posts = social.feedCache[value]?.posts ?? []
        next = social.feedCache[value]?.olderCursor
    }

    private func cache() {
        social.feedCache[scope] = SocialFeedPage(posts: posts, next: nil, nextCursor: next)
    }

    private func replace(_ id: String, with value: SocialPost?) {
        social.updateCachedPost(id, with: value)
        if loading || loadingMore {
            let removed = scope == .saved && value?.saved != true
            changedWhileLoading.updateValue(removed ? nil : value, forKey: id)
        }
        guard let index = posts.firstIndex(where: { $0.id == id }) else { return }
        if let value, (scope != .saved || value.saved) {
            posts[index] = value
        } else {
            _ = withAnimation(Motion.snappy) { posts.remove(at: index) }
        }
        cache()
    }

    private func reload() async {
        // Без профиля подписок и сохранённого нет: смена ленты сама перезапустит загрузку.
        if !social.isSignedIn && scope != .all { selectScope(.all); return }
        let requestScope = scope
        let request = UUID()
        revision = request
        loadingMore = false
        changedWhileLoading.removeAll()
        moreError = nil
        if posts.isEmpty, let cached = social.feedCache[scope] {
            posts = cached.posts
            next = cached.olderCursor
        }
        loading = true
        defer { if revision == request { loading = false } }
        social.flushOutbox()
        Task {
            await social.refreshLive()
            await social.refreshTogether()
        }
        do {
            let page = try await social.feed(requestScope)
            guard revision == request, !Task.isCancelled else { return }
            next = page.olderCursor
            // Лайк, комментарий или удаление могли прийти после начала обновления.
            posts = page.posts.compactMap { post in
                if let change = changedWhileLoading[post.id] { return change }
                return post
            }
            error = nil
            cache()
        } catch {
            if revision == request, !Task.isCancelled { self.error = error.socialMessage }
        }
    }

    private func loadMore() async {
        guard let next, !loading, !loadingMore else { return }
        let request = revision
        let requestScope = scope
        changedWhileLoading.removeAll()
        loadingMore = true
        defer { if revision == request { loadingMore = false } }
        moreError = nil
        do {
            let page = try await social.feed(requestScope, before: next)
            guard revision == request, !Task.isCancelled else { return }
            var known = Set(posts.map(\.id))
            self.next = page.olderCursor == next ? nil : page.olderCursor
            let additions = page.posts.compactMap { post -> SocialPost? in
                guard known.insert(post.id).inserted else { return nil }
                return changedWhileLoading[post.id] ?? post
            }
            posts.append(contentsOf: additions)
            cache()
        } catch {
            if revision == request, !Task.isCancelled { moreError = error.socialMessage }
        }
    }
}

/// Куда ведут нажатия в ленте и профилях: пост или человек.
enum FeedRoute: Hashable {
    case post(SocialPost)
    case user(String)
    case followers(String)
    case following(String)
    /// День программы; `all` и `author` — чтобы скопировать к себе один день или всю программу.
    case program(SocialProgramDay, all: [SocialProgramDay], author: String?)
    case badges([SocialBadge])
    case chat(String)
    case activity
    /// Пост, который ещё надо загрузить, — из активности.
    case postId(String)

    @MainActor @ViewBuilder
    func destination(path: Binding<NavigationPath>, onPostChange: @escaping (String, SocialPost?) -> Void) -> some View {
        switch self {
        case .post(let post):
            PostDetailView(
                post: post,
                onChange: { onPostChange(post.id, $0) },
                openAuthor: { path.wrappedValue.append(FeedRoute.user($0)) }
            )
        case .user(let username):
            UserProfileView(username: username, path: path)
        case .followers(let username):
            PeopleListView(title: "Подписчики", load: { try await SocialService.shared.followers(of: username) }, path: path)
        case .following(let username):
            PeopleListView(title: "Подписки", load: { try await SocialService.shared.following(of: username) }, path: path)
        case .program(let day, let all, let author):
            ProgramDayView(day: day, allDays: all, author: author)
        case .badges(let badges):
            BadgeListView(badges: badges)
        case .chat(let username):
            ChatView(username: username, path: path)
        case .activity:
            ActivityView(path: path)
        case .postId(let id):
            PostLoaderView(id: id, path: path)
        }
    }
}
