import SwiftUI

struct SocialPostUpdate: Equatable {
    let token = UUID()
    let id: String
    let post: SocialPost?

    static func == (lhs: SocialPostUpdate, rhs: SocialPostUpdate) -> Bool {
        lhs.token == rhs.token
    }
}

struct ConditionalTabScrollAnchor: ViewModifier {
    let tab: MainTabItem
    let active: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            content.tabScrollAnchor(tab)
        } else {
            content
        }
    }
}

/// Единая вкладка «Сообщество»: объединяет «Лента» и «Друзья».
struct SocialHubView: View {
    @Bindable var profile: ProgramProfile
    @State private var scope: SocialService.FeedScope = .all
    @State private var scopeOpen = false
    @Namespace private var leagueZoom
    @State private var showingChats = false
    @State private var showingFeedActivity = false
    @State private var showingBetaLeague = false
    @State private var path = NavigationPath()
    @State private var feedReselectTick = 0
    @State private var postUpdate: SocialPostUpdate?

    private var social: SocialService { .shared }
    private var friendsBadgeCount: Int { social.unreadMessages + social.challengeInvites }

    var body: some View {
        NavigationStack(path: $path) {
            FeedView(
                onFindPeople: { path.append(CommunityView.Part.people) },
                onCreateProfile: { path.append(AccountRoute.profile) },
                navigationPath: $path,
                embedded: true,
                reselectTick: feedReselectTick,
                postUpdate: postUpdate,
                requestedScope: $scope
            )
            .background(Color.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) { communityHeader }
            .strainMenu($scopeOpen, leading: true) {
                ForEach(SocialService.FeedScope.allCases) { item in
                    StrainMenuRow(title: L(item.rawValue), symbol: item == .saved ? "bookmark" : (item == .all ? "globe" : "person.2"), selected: scope == item) {
                        scopeOpen = false
                        scope = item
                    }
                }
            }
            .onChange(of: social.isSignedIn) { _, signedIn in
                if !signedIn { scopeOpen = false; scope = .all }
            }
            .zoomScreen(isPresented: $showingChats, sourceID: "chats", in: leagueZoom) {
                ChatsModalDestination(profile: profile) { id, value in
                    postUpdate = SocialPostUpdate(id: id, post: value)
                }
            }
            .zoomScreen(isPresented: $showingFeedActivity, sourceID: "activity", in: leagueZoom) {
                ActivityModalDestination { id, value in
                    postUpdate = SocialPostUpdate(id: id, post: value)
                }
            }
            .zoomScreen(isPresented: $showingBetaLeague, sourceID: BetaPage.league, in: leagueZoom) {
                BetaDestination(page: .league, profile: profile)
            }
            .accountNavigation(path: $path, handlesFeedRoutes: true, customHeader: true)
            .navigationDestination(for: CommunityView.Part.self) { part in
                CommunityView(onCreateProfile: { path.append(AccountRoute.profile) },
                              navigationPath: $path, embedded: true, initialSection: part)
                    .navigationTitle(L("Люди"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            }
            .navigationDestination(for: FeedRoute.self) { route in
                route.destination(path: $path) { id, value in
                    postUpdate = SocialPostUpdate(id: id, post: value)
                }
            }
        }
        .onTabReselect(.community) {
            showingChats = false
            showingFeedActivity = false
            showingBetaLeague = false
            if !path.isEmpty {
                path = NavigationPath()
            } else {
                feedReselectTick += 1
            }
        }
    }

    private var communityHeader: some View {
        StrainHeader(path: $path) {
            Button { scopeOpen.toggle() } label: {
                HStack(spacing: 5) {
                    StrainTitle(scope == .all ? L("Лента") : L(scope.rawValue))
                    if social.isSignedIn {
                        Image(systemName: "chevron.down").font(.caption.bold()).foregroundStyle(.secondary)
                    }
                }.frame(minHeight: 44).contentShape(Rectangle())
            }
            .disabled(!social.isSignedIn)
            .strainMenuSource()
        } actions: {
            Button { showingChats = true } label: {
                Image(systemName: "paperplane")
                    .overlay(alignment: .topTrailing) {
                        if friendsBadgeCount > 0 {
                            Text(friendsBadgeCount > 99 ? "99+" : String(friendsBadgeCount))
                                .font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                .padding(3).background(Theme.accent, in: Capsule()).offset(x: 10, y: -8)
                        }
                    }
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .zoomSource("chats", in: leagueZoom, cornerRadius: 22)
            .accessibilityLabel(L("Чаты")).accessibilityValue(String(friendsBadgeCount))
            SocialActivityBellButton(opened: $showingFeedActivity, namespace: leagueZoom)
            BetaLink(page: .league, namespace: leagueZoom, opened: $showingBetaLeague, iconOnly: true)
        }
    }
}

private struct SocialActivityBellButton: View {
    @Binding var opened: Bool
    let namespace: Namespace.ID

    private var social: SocialService { .shared }

    var body: some View {
        if social.isSignedIn {
            Button { opened = true } label: {
                Image(systemName: "bell")
                    .overlay(alignment: .topTrailing) {
                        if social.unseenActivity > 0 {
                            Circle().fill(Theme.record).frame(width: 9, height: 9).offset(x: 3, y: -2)
                        }
                    }
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .zoomSource("activity", in: namespace, cornerRadius: 22)
            .accessibilityLabel(social.unseenActivity > 0 ? L("Активность, есть новое") : L("Активность"))
        }
    }
}

private struct ChatsModalDestination: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var profile: ProgramProfile
    let onPostUpdate: (String, SocialPost?) -> Void

    @State private var path = NavigationPath()
    @Namespace private var chatsZoom
    @State private var showingActivity = false
    @State private var showingLeague = false

    private var social: SocialService { .shared }

    var body: some View {
        NavigationStack(path: $path) {
            CommunityView(
                onCreateProfile: { path.append(AccountRoute.profile) },
                navigationPath: $path,
                embedded: true,
                initialSection: .messages
            )
            .navigationTitle(L("Чаты"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(L("Назад"))
                }
                StrainToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 0) {
                        SocialActivityBellButton(opened: $showingActivity, namespace: chatsZoom)
                        BetaLink(page: .league, namespace: chatsZoom, opened: $showingLeague, iconOnly: true)
                        Button { path.append(AccountRoute.profile) } label: {
                            AvatarView(imageId: social.me?.avatar, username: social.me?.username ?? profile.name, size: 31)
                                .overlay(alignment: .topTrailing) { AppSigningAlertDot() }
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel(L("Профиль"))
                    }
                    .buttonStyle(.pressableQuiet)
                }
            }
            .zoomScreen(isPresented: $showingActivity, sourceID: "activity", in: chatsZoom) {
                ActivityModalDestination(onPostUpdate: onPostUpdate)
            }
            .zoomScreen(isPresented: $showingLeague, sourceID: BetaPage.league, in: chatsZoom) {
                BetaDestination(page: .league, profile: profile)
            }
            .accountNavigation(path: $path, handlesFeedRoutes: true, customHeader: true)
            .navigationDestination(for: FeedRoute.self) { route in
                route.destination(path: $path, onPostChange: onPostUpdate)
            }
        }
        .tint(Color.ink)
    }
}

private struct ActivityModalDestination: View {
    @Environment(\.dismiss) private var dismiss
    let onPostUpdate: (String, SocialPost?) -> Void

    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ActivityView(path: $path)
                .toolbar {
                    StrainToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.left")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(L("Назад"))
                    }
                }
                .accountNavigation(path: $path, handlesFeedRoutes: true, customHeader: true)
                .navigationDestination(for: FeedRoute.self) { route in
                    route.destination(path: $path, onPostChange: onPostUpdate)
                }
        }
        .tint(Color.ink)
    }
}
