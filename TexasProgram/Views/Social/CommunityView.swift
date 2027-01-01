import SwiftUI

/// Вкладка «Друзья»: поиск по юзернейму, люди, которые недавно тренировались,
/// рейтинг недели и личные сообщения.
struct CommunityView: View {
    var onCreateProfile: () -> Void
    var navigationPath: Binding<NavigationPath>? = nil
    var embedded = false
    var reselectTick: Int = 0
    var openPeopleTick: Int = 0

    enum Part: Hashable { case messages, people, rating }

    @Environment(\.accountNavigation) private var account
    @State private var section: Part = .messages
    @State private var query = ""
    @State private var people: [SocialUserShort] = []
    @State private var loading = false
    @State private var error: String?
    @State private var localPath = NavigationPath()
    @State private var ratingVersion = 0
    @State private var searchID = UUID()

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
                communityScroll
            } else {
                NavigationStack(path: pathBinding) {
                    communityScroll
                        .accountNavigation(path: pathBinding, handlesFeedRoutes: true)
                        .navigationTitle(L("Чаты"))
                        .navigationBarTitleDisplayMode(.large)
                        .navigationDestination(for: FeedRoute.self) { route in
                            route.destination(path: pathBinding) { _, _ in }
                        }
                }
                .onTabReselect(.community) {
                    if path.isEmpty { TabReselection.shared.scrollToTop(.community) } else { path = NavigationPath() }
                }
            }
        }
        .task(id: [query, social.me?.id ?? ""]) {
            // Небольшая пауза: не дёргаем сервер на каждую букву.
            try? await Task.sleep(nanoseconds: query.isEmpty ? 0 : 350_000_000)
            guard !Task.isCancelled else { return }
            await search()
        }
        .onChange(of: openPeopleTick) { _, _ in
            section = .people
        }
    }

    private var communityScroll: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Color.clear.frame(height: 0).id("community-top")
                    if social.isSignedIn {
                        StrainSegments(options: [Part.messages, .people, .rating], selection: $section) { item in
                            switch item {
                            case .messages: return social.unreadMessages > 0 ? L("Чаты · \(social.unreadMessages)") : L("Чаты")
                            case .people: return L("Люди")
                            case .rating: return social.challengeInvites > 0 ? L("Рейтинг · \(social.challengeInvites)") : L("Рейтинг")
                            }
                        }
                    }
                    if section == .messages && social.isSignedIn {
                        ChatListView { path.append(FeedRoute.chat($0)) }
                    } else if section == .rating && social.isSignedIn {
                        ChallengesSection()
                            .id(ratingVersion)
                        LeaderboardView { path.append(FeedRoute.user($0)) }
                            .id(ratingVersion)
                    } else {
                        peopleSection
                    }
                    Spacer(minLength: 110)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .modifier(ConditionalTabScrollAnchor(tab: .community, active: !embedded))
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                if section == .people { await search() } else { await social.refreshUnread() }
                if section == .rating { ratingVersion += 1 }
            }
            .background(Color.canvas.ignoresSafeArea())
            .onChange(of: reselectTick) { _, _ in
                withAnimation(Motion.snappy) { proxy.scrollTo("community-top", anchor: .top) }
            }
        }
    }

    @ViewBuilder
    private var peopleSection: some View {
        searchField
        if !social.isSignedIn {
            Button {
                if account != nil { path.append(AccountRoute.profile) } else { onCreateProfile() }
            } label: {
                HStack {
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                    Text(L("Создай профиль, чтобы подписываться на друзей"))
                        .font(.strain(size: 14, weight: .semibold))
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.35))
                }
                .padding(16)
                .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.pressable)
        }

        Text(query.isEmpty ? L("НЕДАВНО ТРЕНИРОВАЛИСЬ") : L("НАЙДЕНО"))
            .font(.strain(size: 12, weight: .bold))
            .tracking(1.2)
            .foregroundStyle(Color.ink.opacity(0.45))
            .padding(.top, 6)

        if let error, people.isEmpty {
            SocialErrorCard(message: error) { Task { await search() } }
        } else if people.isEmpty && !loading {
            Text(query.isEmpty ? L("Пока никого. Позови друзей в STRAIN — их юзернеймы появятся здесь.") : L("Никого с таким юзернеймом"))
                .font(.strain(size: 14))
                .foregroundStyle(Color.ink.opacity(0.5))
                .padding(.vertical, 12)
        }

        VStack(spacing: 0) {
            ForEach(people) { person in
                PersonRow(person: person, onOpen: { path.append(FeedRoute.user(person.username)) }) { updated in
                    if let index = people.firstIndex(where: { $0.id == updated.id }) { people[index] = updated }
                }
                if person.id != people.last?.id {
                    Divider().overlay(Color.ink.opacity(0.06)).padding(.leading, 64)
                }
            }
        }
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .opacity(people.isEmpty ? 0 : 1)

        if loading && people.isEmpty {
            ProgressView().tint(.ink).frame(maxWidth: .infinity).padding(20)
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.ink.opacity(0.45))
            TextField(L("Найти по юзернейму"), text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.strain(size: 16))
                .foregroundStyle(.ink)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.ink.opacity(0.4))
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(Color.tone(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func search() async {
        let requestID = UUID()
        let requestedQuery = query
        let accountID = social.me?.id
        searchID = requestID
        loading = true
        defer { if searchID == requestID { loading = false } }
        do {
            let found = try await social.searchUsers(SocialFormat.normalizedUsername(requestedQuery)).filter { !$0.isMe }
            guard !Task.isCancelled, searchID == requestID, query == requestedQuery, social.me?.id == accountID else { return }
            people = found
            error = nil
        } catch {
            guard !Task.isCancelled, searchID == requestID, query == requestedQuery, social.me?.id == accountID else { return }
            self.error = error.socialMessage
        }
    }
}

/// Человек в списке: аватар, юзернейм, о себе и кнопка подписки.
struct PersonRow: View {
    let person: SocialUserShort
    var onOpen: () -> Void
    var onChange: (SocialUserShort) -> Void

    @State private var busy = false

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    AvatarView(imageId: person.avatar, username: person.username, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("@\(person.username)")
                                .font(.strain(size: 15, weight: .bold))
                                .foregroundStyle(.ink)
                                .lineLimit(1)
                            LevelChip(level: person.level)
                        }
                        if !person.bio.isEmpty {
                            Text(verbatim: person.bio)
                                .font(.strain(size: 13))
                                .foregroundStyle(Color.ink.opacity(0.5))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.985))

            if SocialService.shared.isSignedIn && !person.isMe {
                FollowButton(isFollowing: person.isFollowing, compact: true) { toggle() }
                    .disabled(busy)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func toggle() {
        busy = true
        var updated = person
        updated.isFollowing.toggle()
        onChange(updated)
        Task {
            defer { busy = false }
            do {
                _ = try await SocialService.shared.setFollowing(person.username, updated.isFollowing)
            } catch {
                onChange(person)
            }
        }
    }
}

/// Подписчики или подписки человека.
struct PeopleListView: View {
    let title: String
    let load: () async throws -> [SocialUserShort]
    @Binding var path: NavigationPath

    @State private var people: [SocialUserShort] = []
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if let error {
                    SocialErrorCard(message: error) { Task { await reload() } }.padding(16)
                } else if people.isEmpty && !loading {
                    Text(L("Пока никого"))
                        .font(.strain(size: 15))
                        .foregroundStyle(Color.ink.opacity(0.5))
                        .padding(30)
                }
                ForEach(people) { person in
                    PersonRow(person: person, onOpen: { path.append(FeedRoute.user(person.username)) }) { updated in
                        if let index = people.firstIndex(where: { $0.id == updated.id }) { people[index] = updated }
                    }
                    Divider().overlay(Color.ink.opacity(0.06)).padding(.leading, 64)
                }
                if loading { ProgressView().tint(.ink).padding(24) }
                Spacer(minLength: 120)
            }
        }
        .background(Color.canvas.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await reload() }
    }

    private func reload() async {
        loading = true
        defer { loading = false }
        do {
            people = try await load()
            error = nil
        } catch {
            self.error = error.socialMessage
        }
    }
}
