import PhotosUI
import SwiftUI
import UIKit

// MARK: - Вкладка «Профиль»

/// Свой профиль. Настройки приложения — за шестерёнкой справа вверху.
struct ProfileTabView: View {
    @Bindable var profile: ProgramProfile
    var onSettings: () -> Void

    var navigationPath: Binding<NavigationPath>? = nil
    var registerFeedDestination: Bool = true
    @Namespace private var editZoom
    @State private var localPath = NavigationPath()

    private var pathBinding: Binding<NavigationPath> { navigationPath ?? $localPath }
    private var path: NavigationPath {
        get { pathBinding.wrappedValue }
        nonmutating set { pathBinding.wrappedValue = newValue }
    }
    @State private var posts: [SocialPost] = []
    @State private var next: String?
    @State private var postOwner: String?
    @State private var postRequest = UUID()
    @State private var loadingPosts = false
    @State private var postsError: String?
    @State private var showingLocalLevel = false
    @State private var showingSigningDetails = false
    @State private var statsCache = ProfileStatsCache()

    private var social: SocialService { .shared }

    @ViewBuilder
    var body: some View {
        if navigationPath != nil {
            profileContent
        } else {
            NavigationStack(path: pathBinding) { profileContent }
        }
    }

    @ViewBuilder private var profileBody: some View {
            Group {
                if let me = social.me {
                    ScrollView {
                        let stats = statsCache.stats(for: profile)
                        ProfileContent(
                            user: me,
                            badges: stats.badges,
                            achievedCount: stats.achievedCount,
                            programs: stats.programs,
                            posts: posts,
                            loadingPosts: loadingPosts,
                            nextCursor: next,
                            postsError: postsError,
                            path: pathBinding,
                            primaryAction: {
                                Button { path.append(ProfileRoute.edit) } label: {
                                    Text(L("Редактировать"))
                                        .font(.strain(size: 16, weight: .bold))
                                        .foregroundStyle(.ink)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 50)
                                        .background(Color.tone(0.13), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                }
                                .buttonStyle(.pressable)
                                .zoomSource(ProfileRoute.edit, in: editZoom, cornerRadius: 18)
                            },
                            onAchievements: { path.append(ProfileRoute.achievements) },
                            onLoadMore: { Task { await loadMore(me.username) } },
                            onPostChange: replace,
                            levelProfile: profile,
                            localLevel: SocialService.isPreviewBuild ? nil : stats.level,
                            records: stats.records,
                            heatmap: stats.heatmap
                        )
                    }
                    .refreshable {
                        await social.refreshMe()
                        social.scheduleSync(from: profile)
                        await reloadPosts()
                    }
                    .task(id: "\(me.username)-\(social.feedVersion)") { await reloadPosts() }
                } else if social.isSignedIn {
                    ProgressView().tint(.ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .task { await social.refreshMe() }
                } else {
                    SignUpView()
                }
            }
    }

    private var profileContent: some View {
        Group {
            AnyView(profileBody)
            .navigationScreen(isPresented: $showingLocalLevel) { LevelSheet(profile: profile) }
            .scrollIndicators(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .toolbar {
                if social.me == nil {
                    StrainToolbarItem(placement: .topBarTrailing) {
                        Button { showingLocalLevel = true } label: {
                            Image(systemName: "trophy").accessibilityLabel(L("Открыть уровень"))
                        }
                    }
                }
                if AppSigningStatus.shared.info != nil {
                    StrainToolbarItem(placement: .topBarLeading) {
                        AppSigningBadgeButton { showingSigningDetails = true }
                    }
                }
                if let me = social.me {
                    StrainToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: L("Я тренируюсь в STRAIN — найди меня: @\(me.username)")) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.ink)
                        }
                    }
                }
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(action: onSettings) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.ink)
                    }
                    .accessibilityLabel(L("Настройки"))
                }
            }
            .navigationTitle(L("Профиль"))
            .navigationBarTitleDisplayMode(.inline)
            .modifier(OptionalFeedDestination(enabled: registerFeedDestination, path: pathBinding) { id, value in
                replace(id, value)
            })
            .navigationDestination(for: ProfileRoute.self) { route in
                switch route {
                case .edit:
                    EditProfileView(profile: profile)
                        .strainBackButton()
                        .zoomTransition(sourceID: ProfileRoute.edit, in: editZoom)
                case .achievements:
                    AchievementsView(progress: statsCache.stats(for: profile).progress)
                        .strainBackButton()
                }
            }
            .sheet(isPresented: $showingSigningDetails) {
                AppSigningDetailsView()
            }
        }
        .onAppear { social.scheduleSync(from: profile) }
    }

    private func replace(_ id: String, _ value: SocialPost?) {
        guard let index = posts.firstIndex(where: { $0.id == id }) else { return }
        if let value { posts[index] = value } else { posts.remove(at: index) }
    }

    private func reloadPosts() async {
        guard let me = social.me else { return }
        let request = UUID()
        if postOwner != me.username {
            postOwner = me.username
            posts = []
            next = nil
            postsError = nil
        }
        postRequest = request
        loadingPosts = true
        defer { if postRequest == request { loadingPosts = false } }
        do {
            let page = try await social.posts(of: me.username)
            guard !Task.isCancelled, postRequest == request, social.me?.username == me.username else { return }
            var seen = Set<String>()
            posts = page.posts.filter { seen.insert($0.id).inserted }
            next = page.olderCursor
            postsError = nil
        } catch {
            if !Task.isCancelled, postRequest == request { postsError = error.socialMessage }
        }
    }

    private func loadMore(_ username: String) async {
        guard let next, !loadingPosts, social.me?.username == username else { return }
        let request = postRequest
        loadingPosts = true
        defer { if postRequest == request { loadingPosts = false } }
        if let page = try? await social.posts(of: username, before: next),
           !Task.isCancelled, request == postRequest, social.me?.username == username {
            var known = Set(posts.map(\.id))
            posts.append(contentsOf: page.posts.filter { known.insert($0.id).inserted })
            self.next = page.olderCursor == next ? nil : page.olderCursor
        }
    }
}

enum ProfileRoute: Hashable {
    case edit
    case achievements
}

/// Свои медали, программа, рекорды и карта года — посчитанные один раз.
///
/// Каждая цифра здесь — проход по всей истории подходов и плану, а `body`
/// вкладки перевычисляется на каждую отметку подхода, даже когда вкладка
/// скрыта за тренировкой. Поэтому пересчитываем, только когда поменялось то,
/// от чего цифры зависят, и в том же проходе — без пустого кадра. Сравнение
/// дешёвое: массивы и словари модели сначала сравниваются по общему буферу.
final class ProfileStatsCache {
    struct Stats {
        let progress: [AchievementProgress]
        let badges: [SocialBadge]
        let achievedCount: Int
        let programs: [SocialProgramDay]
        let records: [SocialRecord]
        let heatmap: SocialHeatmap
        let level: Int?
    }

    /// Всё, что читают медали, программа недели, рекорды и карта года.
    struct Key: Equatable {
        let profile: ObjectIdentifier
        let plan: WorkoutPlan
        let log: [CompletionRecord]
        let sets: [String: SetEntry]
        let completed: [String]
        let skipped: [SkippedWorkout]
        let edits: [PlanEdit]
        let custom: CustomProgram?
        let bodyWeight: [BodyWeightEntry]
        let awards: [ChallengeAward]
        let maxes: [Double]
        let cycle: Int
        let peaking: Bool
        /// Карта года кончается сегодняшним днём — с новым днём она другая.
        let day: Date

        init(_ profile: ProgramProfile, now: Date, calendar: Calendar) {
            self.profile = ObjectIdentifier(profile)
            plan = profile.workoutPlan
            log = profile.completionLog
            sets = profile.setLog
            completed = profile.completedDayKeys
            skipped = profile.skipped
            edits = profile.planEdits
            custom = profile.customProgram
            bodyWeight = profile.bodyWeightLog
            awards = profile.challengeAwards
            maxes = [profile.squat5RM, profile.bench5RM, profile.deadlift5RM]
            cycle = profile.cycleNumber
            peaking = profile.isPeaking
            day = calendar.startOfDay(for: now)
        }
    }

    private var key: Key?
    private var cached: Stats?

    func stats(for profile: ProgramProfile, now: Date = Date(), calendar: Calendar = .current) -> Stats {
        let current = Key(profile, now: now, calendar: calendar)
        if let cached, key == current { return cached }
        let progress = AchievementCalculator.progress(for: profile, now: now)
        let fresh = Stats(
            progress: progress,
            badges: AchievementCalculator.badges(from: progress),
            achievedCount: progress.filter { $0.level > 0 }.count,
            programs: SocialProgramBuilder.days(for: profile),
            records: PersonalRecords.records(for: profile),
            heatmap: TrainingHeatmap.build(for: profile, today: now),
            level: current.log.isEmpty && current.awards.isEmpty ? nil : Progression.level(for: profile).level
        )
        key = current
        cached = fresh
        return fresh
    }
}

// MARK: - Чужой профиль

struct UserProfileView: View {
    let username: String
    @Binding var path: NavigationPath

    @State private var user: SocialUser?
    @State private var posts: [SocialPost] = []
    @State private var next: String?
    @State private var loading = true
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        ScrollView {
            if let user {
                ProfileContent(
                    user: user,
                    badges: user.achievements,
                    achievedCount: user.achievements.count,
                    programs: user.programs,
                    posts: posts,
                    loadingPosts: loading,
                    nextCursor: next,
                    postsError: nil,
                    path: $path,
                    primaryAction: {
                        if !user.isMe && SocialService.shared.isSignedIn {
                            VStack(spacing: 10) {
                                HStack(spacing: 10) {
                                    FollowButton(isFollowing: user.isFollowing) { toggleFollow(user) }
                                        .disabled(busy)
                                    Button { path.append(FeedRoute.chat(user.username)) } label: {
                                        Text(L("Написать"))
                                            .font(.strain(size: 16, weight: .bold))
                                            .foregroundStyle(.ink)
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 50)
                                            .background(Color.tone(0.16), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                    }
                                    .buttonStyle(.pressable)
                                }
                                // Приглашение уходит карточкой в переписку — туда и переходим.
                                InviteButton(username: user.username) { path.append(FeedRoute.chat(user.username)) }
                            }
                        }
                    },
                    onAchievements: { path.append(FeedRoute.badges(user.achievements)) },
                    onLoadMore: { Task { await loadMore() } },
                    onPostChange: { id, value in
                        guard let index = posts.firstIndex(where: { $0.id == id }) else { return }
                        if let value { posts[index] = value } else { posts.remove(at: index) }
                    }
                )
            } else if let error {
                SocialErrorCard(message: error) { Task { await reload() } }.padding(16)
            } else {
                ProgressView().tint(.ink).padding(40)
            }
        }
        .refreshable { await reload() }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle("@\(username)")
        .navigationBarTitleDisplayMode(.inline)
        .task { await reload() }
    }

    private func reload() async {
        loading = true
        defer { loading = false }
        do {
            async let loadedUser = SocialService.shared.user(username)
            async let page = SocialService.shared.posts(of: username)
            user = try await loadedUser
            let loadedPage = try await page
            posts = loadedPage.posts
            next = loadedPage.olderCursor
            error = nil
        } catch {
            self.error = error.socialMessage
        }
    }

    private func loadMore() async {
        guard let next, !loading else { return }
        loading = true
        defer { loading = false }
        if let page = try? await SocialService.shared.posts(of: username, before: next) {
            let known = Set(posts.map(\.id))
            posts.append(contentsOf: page.posts.filter { !known.contains($0.id) })
            self.next = page.olderCursor
        }
    }

    private func toggleFollow(_ current: SocialUser) {
        busy = true
        var optimistic = current
        optimistic.isFollowing.toggle()
        optimistic.followers += optimistic.isFollowing ? 1 : -1
        withAnimation(Motion.snappy) { user = optimistic }
        Task {
            defer { busy = false }
            do {
                user = try await SocialService.shared.setFollowing(username, optimistic.isFollowing)
            } catch {
                user = current
            }
        }
    }
}

// MARK: - Содержимое профиля

struct ProfileContent<Action: View>: View {
    let user: SocialUser
    let badges: [SocialBadge]
    let achievedCount: Int
    let programs: [SocialProgramDay]
    let posts: [SocialPost]
    let loadingPosts: Bool
    var nextCursor: String? = nil
    let postsError: String?
    @Binding var path: NavigationPath
    @ViewBuilder var primaryAction: () -> Action
    var onAchievements: () -> Void
    var onLoadMore: () -> Void
    var onPostChange: (String, SocialPost?) -> Void
    /// Свой профиль программы: по нажатию на уровень — полный экран уровня
    /// с наградами месяцев. У чужого — его уровень и сравнение со своим.
    var levelProfile: ProgramProfile? = nil
    var localLevel: Int? = nil
    /// Свои рекорды считаются на телефоне — свежие сразу после тренировки.
    /// У чужого — те, что прислало его приложение.
    var records: [SocialRecord]? = nil
    /// Своя карта года — с телефона, у чужого — из его профиля.
    var heatmap: SocialHeatmap? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var profileZoom
    @State private var tab = 0
    @State private var showingRecords = false
    @State private var viewingAvatar = false
    @State private var viewingMotion = false
    @State private var movedBadges: [String: ShowcaseBadgePosition]?
    @State private var badgeSaveError: String?
    @State private var showingLevel = false
    @State private var lastAttemptedCursor: String?

    var body: some View {
        let today = Calendar.current.startOfDay(for: Date())
        LazyVStack(spacing: 0) {
            VStack(spacing: 18) {
                AnyView(header)
                if let badgeSaveError { Text(badgeSaveError).font(.strain(.footnote)).foregroundStyle(Theme.warning) }
                HStack {
                    SocialStat(value: "\(user.workouts)", title: "Опубликовано")
                    Button { path.append(FeedRoute.followers(user.username)) } label: {
                        SocialStat(value: "\(user.followers)", title: "Подписчики")
                    }
                    .buttonStyle(.pressable)
                    Button { path.append(FeedRoute.following(user.username)) } label: {
                        SocialStat(value: "\(user.following)", title: "Подписки")
                    }
                    .buttonStyle(.pressable)
                }
                primaryAction()
                if let shown = heatmap ?? user.heatmap {
                    ProfileHeatmapCard(levels: TrainingHeatmap.levels(shown, today: today), today: today,
                                       profile: user.isMe ? levelProfile : nil)
                }
                AnyView(achievementsCard)
                AnyView(recordsCard)
                StrainSegments(options: [0, 1], selection: $tab) {
                    $0 == 0 ? L("Тренировки") : L("Программы")
                }
            }
            .padding(.bottom, 18)
            if tab == 0 { AnyView(postsList) } else { AnyView(programsList) }
            Spacer(minLength: 110)
        }
        .padding(.horizontal, 16)
    }

    private var header: some View {
        let reduce = reduceMotion
        return VStack(spacing: 10) {
            ZStack(alignment: .bottom) {
                ProfileCover(imageId: user.cover, motionId: user.coverMotion, preset: user.coverPreset, blendsWithBackground: true)
                    .visualEffect { content, proxy in
                        let minY = proxy.frame(in: .scrollView(axis: .vertical)).minY
                        let scrollUp = !reduce && minY < 0 ? -minY : 0
                        let scale = scrollUp > 0 ? 1 + min(scrollUp / 1400, 0.05) : 1
                        let offsetY = scrollUp > 0 ? min(scrollUp * 0.28, 48) : 0
                        let opacity = scrollUp > 0 ? max(0.68, 1 - scrollUp / 280) : 1
                        return content
                            .scaleEffect(scale)
                            .offset(y: offsetY)
                            .opacity(opacity)
                    }
                    .frame(height: 170)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .allowsHitTesting(false)
                    .padding(.horizontal, -16)
                avatar
                    .offset(y: 58)
            }
            .frame(height: 170, alignment: .bottom)
            .padding(.bottom, 58)

            Text("@\(user.username)")
                .font(.strain(size: 28, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(.ink)
            if let level = localLevel ?? user.level {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showingLevel = true
                } label: {
                    LevelChip(level: level, large: true, opens: true)
                }
                .buttonStyle(.pressable)
                .zoomSource("level", in: profileZoom, cornerRadius: 16)
                .accessibilityHint(L("Открыть уровень"))
            }
            if user.challengeWins > 0 {
                Label(L("\(user.challengeWins) \(RuPlural.word(user.challengeWins, "победа", "победы", "побед")) в челленджах"), systemImage: "trophy.fill")
                    .font(.strain(size: 13, weight: .bold))
                    .foregroundStyle(ChallengePlace.color(1))
            }
            if let live = user.live {
                LiveBadge(live: live)
            }
            if let body = user.bodyLine {
                Text(body)
                    .font(.strain(size: 15, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.55))
            }
            if !user.bio.isEmpty {
                Text(verbatim: user.bio)
                    .font(.strain(size: 15))
                    .foregroundStyle(Color.ink.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .background {
            ProfileCoverAtmosphere(imageId: user.cover, accent: user.profileAccent)
                .padding(.horizontal, -16)
        }
    }

    /// Нажатие открывает аватар, удержание показывает действие сохранения.
    private var avatar: some View {
        ShowcaseAvatar(poster: user.avatar, motion: user.avatarMotion, username: user.username,
                       badges: user.featuredBadges.compactMap { id in
                           user.achievements.first { $0.id == id } ?? badges.first { $0.id == id }
                       }, accent: user.profileAccent,
                       positions: movedBadges ?? serverBadgePositions, onMove: user.isMe ? moveBadge : nil, onAvatarTap: openAvatar)
            .avatarViewer(isPresented: $viewingAvatar, imageId: user.avatar, username: user.username)
            .fullScreenCover(isPresented: $viewingMotion) { MotionAvatarViewer(poster: user.avatar, motion: user.avatarMotion, username: user.username) }
            .zoomScreen(isPresented: $showingLevel, sourceID: "level", in: profileZoom) {
                if localLevel != nil, let levelProfile {
                    LevelSheet(profile: levelProfile)
                } else {
                    UserLevelSheet(user: user, myLevel: SocialService.shared.me?.level)
                }
            }
    }

    private var serverBadgePositions: [String: ShowcaseBadgePosition] {
        if user.isMe, let me = SocialService.shared.me, me.id == user.id { return me.badgePositions }
        return user.badgePositions
    }

    private func moveBadge(_ id: String, _ point: ShowcaseBadgePosition) {
        var positions = movedBadges ?? serverBadgePositions
        positions[id] = point
        positions = positions.filter { user.featuredBadges.contains($0.key) }
        movedBadges = positions
        badgeSaveError = nil
        guard user.isMe else { return }
        let snapshot = positions
        SocialService.shared.saveBadgePositions(positions, onSaved: {
            if movedBadges == snapshot { movedBadges = nil }
        }) { message in
            if movedBadges == snapshot {
                movedBadges = nil
                badgeSaveError = message
            }
        }
    }

    private func openAvatar() {
        guard user.avatar != nil, !viewingAvatar, !viewingMotion else { return }
        if user.avatarMotion != nil { viewingMotion = true; return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        presentWithoutAnimation { viewingAvatar = true }
    }

    @ViewBuilder
    private var recordsCard: some View {
        let shown = records ?? user.records
        if user.isMe || !shown.isEmpty {
            ProfileRecordsCard(records: shown, isMe: user.isMe, bodyWeight: user.weightKg) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showingRecords = true
            }
            .zoomSource("records", in: profileZoom, cornerRadius: 20)
            .zoomScreen(isPresented: $showingRecords, sourceID: "records", in: profileZoom) {
                RecordsSheet(username: user.username, records: shown, bodyWeight: user.weightKg, profile: levelProfile)
            }
        }
    }

    private var achievementsCard: some View {
        Button(action: onAchievements) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(L("ДОСТИЖЕНИЯ"))
                        .font(.strain(size: 13, weight: .bold))
                        .tracking(1.4)
                        .foregroundStyle(Color.ink.opacity(0.5))
                    Spacer()
                    Text(L("Все \(achievedCount)"))
                        .font(.strain(size: 14, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.6))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.4))
                }
                if badges.isEmpty {
                    Text(L("Первая медаль — за первую тренировку"))
                        .font(.strain(size: 14))
                        .foregroundStyle(Color.ink.opacity(0.5))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 8)
                } else {
                    HStack(spacing: 18) {
                        ForEach(badges, id: \.id) { badge in
                            VStack(spacing: 8) {
                                MedalView(kind: AchievementKind(rawValue: badge.id), level: badge.level, size: 62)
                                Text(AchievementKind(rawValue: badge.id)?.title ?? badge.id)
                                    .font(.strain(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.ink.opacity(0.65))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .padding(18)
            .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.pressable)
    }

    @ViewBuilder
    private var postsList: some View {
        if let postsError, posts.isEmpty {
            SocialErrorCard(message: postsError)
        } else if posts.isEmpty && !loadingPosts {
            Text(user.isMe ? L("Опубликуй тренировку в конце занятия — она появится здесь.") : L("Тренировок пока нет"))
                .font(.strain(size: 14))
                .foregroundStyle(Color.ink.opacity(0.5))
                .multilineTextAlignment(.center)
                .padding(.vertical, 20)
        }
        ForEach(posts) { post in
            VStack(spacing: 0) {
                PostCardView(
                    post: post,
                    onOpen: { path.append(FeedRoute.post(post)) },
                    onOpenAuthor: {},
                    onChange: { onPostChange(post.id, $0) },
                    showsWorkout: true
                )
                Divider().overlay(Color.ink.opacity(0.07))
            }
        }
        if let nextCursor {
            Color.clear
                .frame(height: 1)
                .task(id: nextCursor) {
                    guard !loadingPosts, lastAttemptedCursor != nextCursor else { return }
                    lastAttemptedCursor = nextCursor
                    onLoadMore()
                }
                .onDisappear {
                    lastAttemptedCursor = nil
                }
        }
        if loadingPosts && posts.isEmpty {
            ProgressView().tint(.ink).padding(20)
        }
    }

    @ViewBuilder
    private var programsList: some View {
        if programs.isEmpty {
            Text(L("Программа не выбрана"))
                .font(.strain(size: 14))
                .foregroundStyle(Color.ink.opacity(0.5))
                .padding(.vertical, 20)
        }
        VStack(spacing: 12) {
            ForEach(Array(programs.enumerated()), id: \.offset) { _, day in
                Button {
                    path.append(FeedRoute.program(day, all: programs, author: user.isMe ? nil : user.username))
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(day.title)
                                .font(.strain(size: 19, weight: .heavy, design: Theme.fontDesign))
                                .foregroundStyle(.ink)
                                .multilineTextAlignment(.leading)
                            if !day.groups.isEmpty {
                                Text(day.groups.joined(separator: " · "))
                                    .font(.strain(size: 15, weight: .medium))
                                    .foregroundStyle(Color.ink.opacity(0.6))
                            }
                            Text("\(day.exercises.count) \(RuPlural.word(day.exercises.count, "упражнение", "упражнения", "упражнений")) · \(day.setCount) \(RuPlural.word(day.setCount, "подход", "подхода", "подходов"))")
                                .font(.strain(size: 14))
                                .foregroundStyle(Color.ink.opacity(0.4))
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.ink.opacity(0.35))
                    }
                    .padding(18)
                    .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(.pressable)
            }
        }
    }
}

/// Обложка профиля: своё фото или фирменный узор STRAIN.
///
/// Фото и узор лежат в `overlay` поверх фона: так обложка всегда ровно той
/// ширины, которую ей дали. Раньше узор из длинных надписей задавал ширину
/// сам и растягивал весь экран профиля за края телефона.
struct ProfileCover: View {
    let imageId: String?
    var motionId: String? = nil
    var preset: String? = nil
    var blendsWithBackground = false

    static func presetColors(_ key: String) -> [Color] {
        switch key {
        case "ember": return [Color(red: 0.48, green: 0.16, blue: 0.08), Color(red: 0.12, green: 0.06, blue: 0.05)]
        case "midnight": return [Color(red: 0.12, green: 0.19, blue: 0.36), Color(red: 0.05, green: 0.07, blue: 0.14)]
        case "steel": return [Color(red: 0.24, green: 0.26, blue: 0.30), Color(red: 0.08, green: 0.09, blue: 0.11)]
        case "aurora": return [Color(red: 0.09, green: 0.32, blue: 0.26), Color(red: 0.05, green: 0.10, blue: 0.14)]
        case "gold": return [Color(red: 0.42, green: 0.30, blue: 0.08), Color(red: 0.12, green: 0.09, blue: 0.04)]
        default: return [Theme.accent.opacity(0.35), Color.canvas]
        }
    }

    var body: some View {
        Color.canvas
            .overlay {
                if imageId != nil {
                    RemoteImage(id: imageId)
                } else if let preset {
                    LinearGradient(colors: Self.presetColors(preset), startPoint: .topLeading, endPoint: .bottomTrailing)
                } else {
                    pattern
                }
            }
            .overlay { ProfileMotionLayer(id: motionId) }
            .overlay {
                LinearGradient(colors: [.clear, .canvas.opacity(blendsWithBackground ? 0.18 : 0.85)], startPoint: .center, endPoint: .bottom)
            }
            .mask {
                if blendsWithBackground {
                    LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.48), .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                } else { Color.black }
            }
            .clipped()
    }

    private var pattern: some View {
        Color.clear.overlay(alignment: .topTrailing) {
            VStack(alignment: .trailing, spacing: -14) {
                ForEach(0..<4, id: \.self) { row in
                    Text("STRAINSTRAIN")
                        .font(.strain(size: 64, weight: .black, design: .default))
                        .italic()
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Theme.accent.opacity(0.85 - Double(row) * 0.2), Theme.accentDeep.opacity(0.4 - Double(row) * 0.08)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .lineLimit(1)
                        .fixedSize()
                        .offset(x: CGFloat(row) * 26 + 90)
                }
            }
            .mask(LinearGradient(colors: [.canvas, .black.opacity(0.15)], startPoint: .top, endPoint: .bottom))
        }
    }
}

// MARK: - Регистрация

struct SignUpView: View {
    @State private var username = ""
    @State private var code = ""
    @State private var showingCode = false
    @State private var busy = false
    @State private var error: String?

    private var normalized: String { SocialFormat.normalizedUsername(username) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ProfileCover(imageId: nil)
                    .frame(height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .overlay(alignment: .bottomLeading) {
                        Text(L("Профиль STRAIN"))
                            .font(.strain(size: 30, weight: .heavy, design: Theme.fontDesign))
                            .foregroundStyle(.ink)
                            .padding(18)
                    }

                Text(L("Публикуй тренировки с фото, подписывайся на друзей, ставь лайки и пиши комментарии. Свои веса и программа видны в профиле."))
                    .font(.strain(size: 15))
                    .foregroundStyle(Color.ink.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 8) {
                    Text(L("ЮЗЕРНЕЙМ"))
                        .font(.strain(size: 12, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(Color.ink.opacity(0.45))
                    HStack(spacing: 4) {
                        Text("@").font(.strain(size: 18, weight: .bold)).foregroundStyle(Color.ink.opacity(0.4))
                        TextField("kelw1n", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.strain(size: 18, weight: .bold))
                            .foregroundStyle(.ink)
                            .submitLabel(.done)
                            .onSubmit(register)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 54)
                    .background(Color.tone(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Text(L("Латиница, цифры, точка и подчёркивание, от 3 до 24 символов. Поменять можно потом."))
                        .font(.strain(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.45))
                }

                Button(action: register) {
                    HStack {
                        if busy { ProgressView().tint(.canvas) }
                        Text(L("Создать профиль"))
                    }
                    .font(.strain(size: 17, weight: .heavy, design: Theme.fontDesign))
                    .foregroundStyle(.canvas)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(SocialFormat.isValidUsername(normalized) ? Color.ink : Color.tone(0.4), in: Capsule())
                }
                .buttonStyle(.pressable)
                .disabled(busy || !SocialFormat.isValidUsername(normalized))
                .opacity(busy ? 0.6 : 1)

                if let error {
                    Text(error)
                        .font(.strain(size: 14))
                        .foregroundStyle(Theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }

                DisclosureGroup(isExpanded: $showingCode) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("На старом телефоне открой профиль → «Редактировать» → «Аккаунт и приватность» → «Код входа на другом телефоне». Код также есть в резервной копии STRAIN."))
                            .font(.strain(size: 13))
                            .foregroundStyle(Color.ink.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                        TextField(L("Код входа"), text: $code)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.strain(size: 14))
                            .padding(12)
                            .background(Color.tone(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        Button(L("Войти по коду"), action: signIn)
                            .font(.strain(size: 15, weight: .bold))
                            .foregroundStyle(Theme.accent)
                            .disabled(busy || code.isEmpty)
                            .opacity(busy || code.isEmpty ? 0.4 : 1)
                    }
                    .padding(.top, 10)
                } label: {
                    Text(L("У меня уже есть профиль"))
                        .font(.strain(size: 15, weight: .semibold))
                        .foregroundStyle(.ink)
                }
                .tint(.ink)
                Spacer(minLength: 110)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func register() {
        guard SocialFormat.isValidUsername(normalized), !busy else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                try await SocialService.shared.register(username: normalized)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } catch {
                self.error = error.socialMessage
            }
        }
    }

    private func signIn() {
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                try await SocialService.shared.signIn(code: code)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } catch {
                self.error = error.socialMessage
            }
        }
    }
}

// MARK: - Редактирование

struct EditProfileView: View {
    @State private var chromeToken = UUID()
    @Bindable var profile: ProgramProfile
    @Environment(\.dismiss) private var dismiss

    @State private var username = ""
    @State private var bio = ""
    @State private var height = ""
    @State private var showBody = true
    @State private var featuredBadges: [String] = []
    @State private var profileAccent = "orange"
    @State private var coverPreset: String? = nil
    @State private var clearedCover = false
    @State private var accountExpanded = false
    @State private var filled = false
    @State private var badgePositions: [String: ShowcaseBadgePosition] = [:]
    @State private var showingAvatarOptions = false
    @State private var saving = false
    @State private var uploading: String?
    @State private var error: String?
    @State private var avatarItem: PhotosPickerItem?
    @State private var coverItem: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var showingAvatarGallery = false
    @State private var showingCode = false
    @State private var confirmSignOut = false
    @State private var confirmDelete = false

    private var social: SocialService { .shared }

    var body: some View {
        Group {
            ScrollView {
                VStack(spacing: 18) {
                    covers
                    ShowcaseEditor(badges: social.me?.achievements ?? [], selected: $featuredBadges, accent: $profileAccent, coverPreset: $coverPreset)
                        .disabled(saving)
                    if social.me?.cover != nil {
                        Button(L("Убрать обложку"), role: .destructive) { clearCover() }.disabled(saving || uploading != nil)
                    }
                    fields
                    DisclosureGroup(isExpanded: $accountExpanded) {
                        privacy
                        account
                    } label: {
                        Label(L("Аккаунт и приватность"), systemImage: "lock")
                            .font(.strain(.headline))
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .tint(Color.secondary)
                    .padding(.horizontal, 12)
                    .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22))
                    .onChange(of: accountExpanded) { _, open in
                        if !open { showingCode = false }
                    }
                    if let error {
                        Text(error).font(.strain(size: 14)).foregroundStyle(Theme.warning)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Редактировать"))
            .toolbar(.visible, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .confirmationAction) {
                    Button(action: save) {
                        Text(L("Готово")).font(.strain(size: 15, weight: .bold))
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .foregroundStyle(Color.canvas).opacity(saving ? 0 : 1)
                            .padding(.horizontal, 15).frame(height: 34)
                            .background(Color.ink, in: Capsule())
                            .overlay { if saving { ProgressView().tint(Color.canvas) } }
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(saving || uploading != nil)
                    .opacity(uploading == nil ? 1 : 0.5)
                }
            }
            .onAppear {
                AppChrome.shared.setTabBarHidden(true, token: chromeToken)
                fill()
            }
            .onDisappear { AppChrome.shared.setTabBarHidden(false, token: chromeToken) }
            .photosPicker(isPresented: $showingAvatarGallery, selection: $avatarItem, matching: .any(of: [.images, .videos]), preferredItemEncoding: .current)
            .confirmationDialog(L("Аватарка"), isPresented: $showingAvatarOptions, titleVisibility: .visible) {
                Button(L("Фото, GIF или видео из галереи")) { showingAvatarGallery = true }
                Button(L("Снять фото")) { showingCamera = true }
                if social.me?.avatar != nil { Button(L("Убрать аватарку"), role: .destructive) { clearAvatar() } }
            }
            .onChange(of: avatarItem) { _, item in upload(item, kind: .avatar) }
            .onChange(of: coverItem) { _, item in upload(item, kind: .cover) }
            .cameraSheet(isPresented: $showingCamera) { image in upload(image, kind: .avatar) }
            .confirmationDialog(L("Выйти из профиля на этом телефоне?"), isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button(L("Выйти"), role: .destructive) {
                    social.signOut()
                    dismiss()
                }
            } message: {
                Text(L("Профиль останется на сервере. Вернуться можно по коду входа — сохрани его перед выходом."))
            }
            .confirmationDialog(L("Удалить аккаунт сообщества навсегда?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(L("Удалить профиль и все посты"), role: .destructive) {
                    guard !saving else { return }
                    saving = true
                    Task {
                        defer { saving = false }
                        do {
                            try await social.deleteAccount()
                            dismiss()
                        } catch {
                            self.error = error.socialMessage
                        }
                    }
                }
            } message: {
                Text(L("Пропадут все посты, фото, лайки и комментарии. Тренировки в приложении останутся."))
            }
        }
    }

    private var covers: some View {
        ZStack(alignment: .bottom) {
            ProfileCover(
                imageId: (coverPreset != nil || clearedCover) ? nil : social.me?.cover,
                motionId: (coverPreset != nil || clearedCover) ? nil : social.me?.coverMotion,
                preset: coverPreset
            )
                .frame(height: 160)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                // Тонкая рамка: чёрная обложка на чёрном фоне иначе сливается с экраном.
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.ink.opacity(0.08), lineWidth: 1))
                .overlay { if uploading == "cover" { ProgressView().tint(.ink) } }
                .overlay(alignment: .topTrailing) {
                    PhotosPicker(selection: $coverItem, matching: .any(of: [.images, .videos]), preferredItemEncoding: .current) {
                        Label(L("Изменить обложку"), systemImage: "photo")
                            .font(.strain(size: 14, weight: .bold))
                            .foregroundStyle(.ink)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .disabled(saving || uploading != nil)
                    .padding(10)
                }
            ShowcaseAvatar(poster: social.me?.avatar, motion: social.me?.avatarMotion, username: social.me?.username ?? "s",
                           badges: featuredBadges.compactMap { id in social.me?.achievements.first { $0.id == id } },
                           accent: profileAccent, size: 104, positions: badgePositions,
                           onMove: { id, point in badgePositions[id] = point }, onAvatarTap: { if !saving && uploading == nil { showingAvatarOptions = true } })
                .overlay(alignment: .bottom) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 14, weight: .bold)).foregroundStyle(.ink)
                        .frame(width: 36, height: 36).background(Color.tone(0.15), in: Circle())
                        .overlay(Circle().strokeBorder(Color.canvas, lineWidth: 3))
                        .offset(x: 38, y: -2).allowsHitTesting(false)
                }
                .overlay(alignment: .bottom) {
                    if uploading == "avatar" { ProgressView().tint(.ink).padding(.bottom, 42) }
                }
            .disabled(saving || uploading != nil)
            .offset(y: 50)
        }
        .frame(height: 160, alignment: .bottom)
        .padding(.bottom, 50)
    }

    private var fields: some View {
        VStack(spacing: 0) {
            row(icon: "at", title: "Юзернейм") {
                TextField(L("юзернейм"), text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.trailing)
            }
            divider
            row(icon: "text.alignleft", title: "О себе") {
                TextField(L("Не заполнено"), text: $bio, axis: .vertical)
                    .lineLimit(1...4)
                    .multilineTextAlignment(.trailing)
            }
            divider
            row(icon: "ruler", title: "Рост, см") {
                TextField("—", text: $height)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
            }
            divider
            row(icon: "scalemass", title: "Вес") {
                Text(profile.latestBodyWeight.map { WeightFormat.kilogramsPrecise($0) } ?? L("из «Замеров веса»"))
                    .foregroundStyle(Color.ink.opacity(0.55))
            }
        }
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var privacy: some View {
        VStack(spacing: 0) {
            Toggle(isOn: $showBody) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Показывать рост и вес"))
                        .font(.strain(size: 16, weight: .semibold))
                    Text(L("В шапке профиля. Сила к весу в достижениях видна всегда."))
                        .font(.strain(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.45))
                }
            }
            .tint(Theme.accent)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            divider
            Toggle(isOn: Binding(get: { social.sharesLive }, set: { social.sharesLive = $0 })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Показывать, что я тренируюсь"))
                        .font(.strain(size: 16, weight: .semibold))
                    Text(L("Подписчики увидят упражнение и подходы, пока идёт тренировка."))
                        .font(.strain(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.45))
                }
            }
            .tint(Theme.accent)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var account: some View {
        VStack(spacing: 0) {
            Button { withAnimation(Motion.snappy) { showingCode.toggle() } } label: {
                HStack {
                    Image(systemName: "key.fill").foregroundStyle(Theme.accent).frame(width: 26)
                    Text(L("Код входа на другом телефоне")).font(.strain(size: 16, weight: .semibold)).foregroundStyle(.ink)
                    Spacer()
                    Image(systemName: showingCode ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.4))
                }
                .padding(16)
            }
            .buttonStyle(PressableStyle(scale: 0.985))
            if showingCode, let token = social.token {
                VStack(alignment: .leading, spacing: 10) {
                    Text(token)
                        .font(.strain(size: 13))
                        .foregroundStyle(.ink)
                        .textSelection(.enabled)
                    Button {
                        UIPasteboard.general.string = token
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    } label: {
                        Label(L("Скопировать"), systemImage: "doc.on.doc")
                            .font(.strain(size: 14, weight: .bold))
                            .foregroundStyle(Theme.accent)
                    }
                    Text(L("С этим кодом в профиль может войти кто угодно — не публикуй его. Он также сохраняется в резервной копии."))
                        .font(.strain(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.45))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
            }
            divider
            Button { confirmSignOut = true } label: {
                Text(L("Выйти из профиля")).font(.strain(size: 16, weight: .semibold)).foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            }
            .buttonStyle(PressableStyle(scale: 0.985))
            divider
            Button { confirmDelete = true } label: {
                Text(L("Удалить аккаунт сообщества")).font(.strain(size: 16, weight: .semibold)).foregroundStyle(Theme.record)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            }
            .buttonStyle(PressableStyle(scale: 0.985))
        }
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var divider: some View {
        Divider().overlay(Color.ink.opacity(0.06)).padding(.leading, 56)
    }

    private func row<Content: View>(icon: String, title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.6))
                .frame(width: 26)
            Text(title).font(.strain(size: 16, weight: .semibold))
            Spacer(minLength: 12)
            content().font(.strain(size: 16)).foregroundStyle(.ink)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func fill() {
        guard !filled, let me = social.me else { return }
        filled = true
        username = me.username
        bio = me.bio
        height = me.heightCm.map(String.init) ?? ""
        showBody = me.showBody
        featuredBadges = me.featuredBadges
        profileAccent = me.profileAccent
        coverPreset = me.coverPreset
        badgePositions = me.badgePositions
    }

    private enum ImageKind { case avatar, cover }

    private func upload(_ item: PhotosPickerItem?, kind: ImageKind) {
        guard let item, let account = social.token, uploading == nil, !saving else { return }
        uploading = kind == .avatar ? "avatar" : "cover"
        error = nil
        Task {
            defer { finishUpload() }
            do {
                let prepared = try await PreparedProfileMedia.prepare(item, avatar: kind == .avatar)
                guard account == social.token else { return }
                let motion: String?
                if let data = prepared.motion { motion = try await social.uploadProfileMotion(data, mime: prepared.mime, durationMs: prepared.durationMs) }
                else { motion = nil }
                guard account == social.token else { return }
                let poster = try await social.uploadImage(prepared.poster)
                var patch = SocialService.ProfilePatch()
                if kind == .avatar { patch.avatar = poster; patch.avatarMotion = motion ?? "" }
                else { patch.cover = poster; patch.coverMotion = motion ?? ""; coverPreset = nil }
                try await social.update(patch, for: account)
            } catch { self.error = error.socialMessage ?? error.localizedDescription }
        }
    }

    private func upload(_ image: UIImage, kind: ImageKind) {
        guard let account = social.token, uploading == nil, !saving else { return }
        uploading = kind == .avatar ? "avatar" : "cover"
        error = nil
        Task {
            defer { finishUpload() }
            await persistImage(image, kind: kind, account: account)
        }
    }

    private func finishUpload() {
        uploading = nil
        avatarItem = nil
        coverItem = nil
    }

    private func persistImage(_ image: UIImage, kind: ImageKind, account: String) async {
        do {
            let id = try await social.uploadImage(image, maxSide: kind == .avatar ? 600 : 1280)
            var patch = SocialService.ProfilePatch()
            if kind == .avatar { patch.avatar = id; patch.avatarMotion = "" }
            else { patch.cover = id; patch.coverMotion = ""; coverPreset = nil }
            try await social.update(patch, for: account)
        } catch {
            self.error = error.socialMessage
        }
    }

    private func clearCover() {
        guard let account = social.token, uploading == nil, !saving else { return }
        uploading = "cover"
        Task {
            defer { finishUpload() }
            var patch = SocialService.ProfilePatch()
            patch.cover = ""
            patch.coverMotion = ""
            do { try await social.update(patch, for: account) }
            catch { self.error = error.socialMessage }
        }
    }

    private func clearAvatar() {
        guard let account = social.token, uploading == nil, !saving else { return }
        uploading = "avatar"
        error = nil
        Task {
            defer { finishUpload() }
            var patch = SocialService.ProfilePatch()
            patch.avatar = ""
            patch.avatarMotion = ""
            do {
                try await social.update(patch, for: account)
            } catch {
                self.error = error.socialMessage
            }
        }
    }

    private func save() {
        guard let account = social.token, !saving, uploading == nil else { return }
        let name = SocialFormat.normalizedUsername(username)
        guard SocialFormat.isValidUsername(name) else {
            error = "Юзернейм: 3–24 символа — латиница, цифры, точка и подчёркивание"
            return
        }
        let heightText = height.trimmingCharacters(in: .whitespaces)
        guard heightText.isEmpty || Int(heightText).map({ (100...250).contains($0) }) == true else {
            error = "Рост — от 100 до 250 см или пусто"
            return
        }
        saving = true
        error = nil
        Task {
            defer { saving = false }
            var patch = SocialService.ProfilePatch()
            if name != social.me?.username { patch.username = name }
            patch.bio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
            if let value = Int(height.trimmingCharacters(in: .whitespaces)), (100...250).contains(value) {
                patch.heightCm = value
            } else if height.trimmingCharacters(in: .whitespaces).isEmpty {
                patch.clearHeight = true
            }
            patch.showBody = showBody
            patch.featuredBadges = featuredBadges
            patch.profileAccent = profileAccent
            if coverPreset != social.me?.coverPreset {
                if let coverPreset {
                    patch.coverPreset = coverPreset
                    patch.cover = ""
                    patch.coverMotion = ""
                } else {
                    patch.clearCoverPreset = true
                }
            }
            patch.badgePositions = badgePositions.filter { featuredBadges.contains($0.key) }
            patch.weightKg = profile.latestBodyWeight
            do {
                try await social.update(patch, for: account)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                dismiss()
            } catch {
                self.error = error.socialMessage
            }
        }
    }
}

// MARK: - Достижения

struct AchievementsView: View {
    let progress: [AchievementProgress]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(progress.filter { $0.level > 0 }.count)")
                        .font(.strain(size: 52, weight: .heavy, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                    Text(L("из \(progress.count)"))
                        .font(.strain(size: 20, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.5))
                    Spacer()
                    Text(L("ВЗЯТО"))
                        .font(.strain(size: 13, weight: .bold))
                        .tracking(1.6)
                        .foregroundStyle(Color.ink.opacity(0.4))
                }
                .padding(20)
                .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                ForEach(AchievementGroup.allCases) { group in
                    let items = progress.filter { $0.kind.group == group }
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(group.rawValue)
                                .font(.strain(size: 13, weight: .bold))
                                .tracking(1.4)
                                .foregroundStyle(Color.ink.opacity(0.5))
                            Spacer()
                            Text("\(items.filter { $0.level > 0 }.count)/\(items.count)")
                                .font(.strain(size: 13, weight: .bold))
                                .foregroundStyle(Color.ink.opacity(0.5))
                        }
                        VStack(spacing: 0) {
                            ForEach(items) { item in
                                AchievementRow(item: item)
                                if item.id != items.last?.id {
                                    Divider().overlay(Color.ink.opacity(0.06)).padding(.leading, 92)
                                }
                            }
                        }
                        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                }
                Spacer(minLength: 120)
            }
            .padding(.horizontal, 16)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle(L("Достижения"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AchievementRow: View {
    let item: AchievementProgress

    var body: some View {
        HStack(spacing: 16) {
            MedalView(kind: item.kind, level: item.level, size: 60)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(item.kind.title)
                        .font(.strain(size: 18, weight: .heavy, design: Theme.fontDesign))
                        .foregroundStyle(item.level > 0 ? .ink : Color.ink.opacity(0.6))
                    Spacer()
                    Text(item.level > 0 ? "\(item.level)/\(item.kind.thresholds.count)" : "—")
                        .font(.strain(size: 14, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.7))
                }
                LevelTrack(levels: item.kind.thresholds.count, reached: item.level, fraction: item.segmentFraction)
                Text(item.caption)
                    .font(.strain(size: 13))
                    .foregroundStyle(Color.ink.opacity(0.45))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

/// Шкала уровней: точки-пороги и отрезки между ними; текущий отрезок заполнен частично.
struct LevelTrack: View {
    let levels: Int
    let reached: Int
    let fraction: Double

    var body: some View {
        GeometryReader { proxy in
            let safeLevels = max(levels, 1)
            let width = proxy.size.width
            let step = width / CGFloat(safeLevels)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.ink.opacity(0.1)).frame(height: 4)
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: max(0, step * (CGFloat(reached) + (reached < safeLevels ? CGFloat(fraction) : 0))), height: 4)
                ForEach(1...safeLevels, id: \.self) { index in
                    Circle()
                        .fill(index <= reached ? Theme.accent : Color.tone(0.25))
                        .frame(width: index == reached ? 12 : 8, height: index == reached ? 12 : 8)
                        .position(x: step * CGFloat(index) - (index == safeLevels ? 6 : 0), y: 6)
                }
            }
        }
        .frame(height: 12)
    }
}

/// Медали чужого профиля: уровни без подробностей — сами цифры видны только хозяину.
struct BadgeListView: View {
    let badges: [SocialBadge]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 16)], spacing: 20) {
                ForEach(badges, id: \.id) { badge in
                    VStack(spacing: 8) {
                        MedalView(kind: AchievementKind(rawValue: badge.id), level: badge.level, size: 76)
                        Text(AchievementKind(rawValue: badge.id)?.title ?? badge.id)
                            .font(.strain(size: 14, weight: .bold))
                            .foregroundStyle(.ink)
                        Text(L("Уровень \(badge.level)"))
                            .font(.strain(size: 12))
                            .foregroundStyle(Color.ink.opacity(0.5))
                    }
                }
            }
            .padding(16)
            if badges.isEmpty {
                Text(L("Медалей пока нет")).foregroundStyle(Color.ink.opacity(0.5)).padding(30)
            }
            Spacer(minLength: 120)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle(L("Достижения"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - День программы

struct ProgramDayView: View {
    let day: SocialProgramDay
    var allDays: [SocialProgramDay] = []
    /// Чья программа; `nil` — своя, копировать нечего.
    var author: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !day.groups.isEmpty {
                    Text(day.groups.joined(separator: " · "))
                        .font(.strain(size: 15, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.6))
                }
                VStack(spacing: 0) {
                    ForEach(Array(day.exercises.enumerated()), id: \.offset) { index, exercise in
                        HStack(spacing: 12) {
                            ExerciseThumb(name: exercise.name, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(exercise.name)
                                    .font(.strain(size: 16, weight: .bold))
                                    .foregroundStyle(.ink)
                                Text("\(exercise.sets) × \(exercise.reps)")
                                    .font(.strain(size: 13))
                                    .foregroundStyle(Color.ink.opacity(0.5))
                            }
                            Spacer()
                            Text(exercise.load)
                                .font(.strain(size: 14, weight: .bold, design: Theme.fontDesign))
                                .foregroundStyle(.ink)
                                .multilineTextAlignment(.trailing)
                        }
                        .padding(14)
                        if index < day.exercises.count - 1 {
                            Divider().overlay(Color.ink.opacity(0.06)).padding(.leading, 70)
                        }
                    }
                }
                .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                if let author {
                    CopyProgramButton(days: allDays.isEmpty ? [day] : allDays, author: author)
                        .padding(.top, 6)
                }
            }
            .padding(16)
            .padding(.bottom, 110)
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle(day.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct OptionalFeedDestination: ViewModifier {
    let enabled: Bool
    @Binding var path: NavigationPath
    let onPostChange: (String, SocialPost?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.navigationDestination(for: FeedRoute.self) { route in
                route.destination(path: $path, onPostChange: onPostChange)
            }
        } else {
            content
        }
    }
}
