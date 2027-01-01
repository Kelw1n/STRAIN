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
    private enum BellOrigin: Hashable { case feed, chats }
    @Namespace private var chatsZoom
    @State private var showingChatLeague = false
    @Namespace private var leagueZoom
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
            .zoomScreen(isPresented: $showingBetaLeague, sourceID: BetaPage.league, in: leagueZoom) {
                BetaDestination(page: .league, profile: profile)
            }
            .accountNavigation(path: $path, handlesFeedRoutes: true, customHeader: true)
            .navigationDestination(for: CommunityView.Part.self) { part in
                CommunityView(onCreateProfile: { path.append(AccountRoute.profile) },
                              navigationPath: $path, embedded: true, initialSection: part)
                    .navigationTitle(L("Чаты"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
                    .toolbar {
                        StrainToolbarItem(placement: .topBarTrailing) {
                            HStack(spacing: 0) {
                                activityButton(.chats)
                                BetaLink(page: .league, namespace: chatsZoom, opened: $showingChatLeague, iconOnly: true)
                                Button { path.append(AccountRoute.profile) } label: {
                                    AvatarView(imageId: social.me?.avatar, username: social.me?.username ?? profile.name, size: 31)
                                        .overlay(alignment: .topTrailing) { AppSigningAlertDot() }
                                        .frame(width: 44, height: 44).contentShape(Rectangle())
                                }.accessibilityLabel(L("Профиль"))
                            }.buttonStyle(.pressableQuiet)
                        }
                    }
                    .zoomScreen(isPresented: $showingChatLeague, sourceID: BetaPage.league, in: chatsZoom) {
                        BetaDestination(page: .league, profile: profile)
                    }
                    .communityTransition(part: part, in: leagueZoom)
            }
            .navigationDestination(for: BellOrigin.self) { origin in
                ActivityView(path: $path)
                    .zoomTransition(sourceID: origin, in: origin == .feed ? leagueZoom : chatsZoom)
            }
            .navigationDestination(for: FeedRoute.self) { route in
                route.destination(path: $path) { id, value in
                    postUpdate = SocialPostUpdate(id: id, post: value)
                }
            }
        }
        .onTabReselect(.community) {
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
            Button { path.append(CommunityView.Part.messages) } label: {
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
            .zoomSource(CommunityView.Part.messages, in: leagueZoom, cornerRadius: 22)
            .accessibilityLabel(L("Чаты")).accessibilityValue(String(friendsBadgeCount))
            activityButton(.feed)
            BetaLink(page: .league, namespace: leagueZoom, opened: $showingBetaLeague, iconOnly: true)
        }
    }

    @ViewBuilder
    private func activityButton(_ origin: BellOrigin) -> some View {
        if social.isSignedIn {
            Button { path.append(origin) } label: {
                Image(systemName: "bell")
                    .overlay(alignment: .topTrailing) {
                        if social.unseenActivity > 0 {
                            Circle().fill(Theme.record).frame(width: 9, height: 9).offset(x: 3, y: -2)
                        }
                    }
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .zoomSource(origin, in: origin == .feed ? leagueZoom : chatsZoom, cornerRadius: 22)
            .accessibilityLabel(social.unseenActivity > 0 ? L("Активность, есть новое") : L("Активность"))
        }
    }
}

private extension View {
    @ViewBuilder
    func communityTransition(part: CommunityView.Part, in namespace: Namespace.ID) -> some View {
        if part == .messages {
            zoomTransition(sourceID: part, in: namespace)
        } else {
            self
        }
    }
}
