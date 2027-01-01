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
    private enum Segment: Hashable { case feed, friends }

    @State private var scope: SocialService.FeedScope = .all
    @State private var scopeOpen = false
    @State private var segment: Segment = .feed
    @State private var openedFriends = false
    @Namespace private var leagueZoom
    @State private var showingBetaLeague = false
    @State private var path = NavigationPath()
    @State private var feedReselectTick = 0
    @State private var friendsReselectTick = 0
    @State private var postUpdate: SocialPostUpdate?
    @State private var openPeopleTick = 0

    private var social: SocialService { .shared }
    private var friendsBadgeCount: Int { social.unreadMessages + social.challengeInvites }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                FeedView(
                    onFindPeople: {
                        withAnimation(Motion.snappy) {
                            openPeopleTick += 1
                            openedFriends = true
                            segment = .friends
                        }
                    },
                    onCreateProfile: { path.append(AccountRoute.profile) },
                    navigationPath: $path,
                    embedded: true,
                    reselectTick: feedReselectTick,
                    postUpdate: postUpdate,
                    requestedScope: $scope
                )
                .opacity(segment == .feed ? 1 : 0)
                .allowsHitTesting(segment == .feed)
                .accessibilityHidden(segment != .feed)
                .zIndex(segment == .feed ? 1 : 0)

                if openedFriends || segment == .friends {
                    CommunityView(
                        onCreateProfile: { path.append(AccountRoute.profile) },
                        navigationPath: $path,
                        embedded: true,
                        reselectTick: friendsReselectTick,
                        openPeopleTick: openPeopleTick
                    )
                    .opacity(segment == .friends ? 1 : 0)
                    .allowsHitTesting(segment == .friends)
                    .accessibilityHidden(segment != .friends)
                    .zIndex(segment == .friends ? 1 : 0)
                }
            }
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
            .navigationDestination(for: FeedRoute.self) { route in
                route.destination(path: $path) { id, value in
                    postUpdate = SocialPostUpdate(id: id, post: value)
                }
            }
        }
        .onTabReselect(.community) {
            if !path.isEmpty {
                path = NavigationPath()
            } else if segment == .feed {
                feedReselectTick += 1
            } else {
                friendsReselectTick += 1
            }
        }
    }

    private var communityHeader: some View {
        StrainHeader(path: $path) {
            Button {
                if segment == .friends { segment = .feed } else { scopeOpen.toggle() }
            } label: {
                HStack(spacing: 5) {
                    if segment == .friends { Image(systemName: "chevron.left") }
                    StrainTitle(segment == .friends ? L("Чаты") : (scope == .all ? L("Лента") : L(scope.rawValue)))
                    if social.isSignedIn && segment == .feed {
                        Image(systemName: "chevron.down").font(.caption.bold()).foregroundStyle(.secondary)
                    }
                }.frame(minHeight: 44).contentShape(Rectangle())
            }
            .disabled(!social.isSignedIn && segment == .feed)
            .strainMenuSource()
        } actions: {
            if segment == .feed {
                Button { openedFriends = true; segment = .friends } label: {
                    Image(systemName: "paperplane")
                        .overlay(alignment: .topTrailing) {
                            if friendsBadgeCount > 0 {
                                Text(friendsBadgeCount > 99 ? "99+" : String(friendsBadgeCount))
                                    .font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                    .padding(3).background(Theme.accent, in: Capsule()).offset(x: 10, y: -8)
                            }
                        }
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel(L("Чаты")).accessibilityValue(String(friendsBadgeCount))
            }
            if social.isSignedIn {
                Button { path.append(FeedRoute.activity) } label: {
                    Image(systemName: "bell")
                        .overlay(alignment: .topTrailing) {
                            if social.unseenActivity > 0 {
                                Circle().fill(Theme.record).frame(width: 9, height: 9).offset(x: 3, y: -2)
                            }
                        }
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel(social.unseenActivity > 0 ? L("Активность, есть новое") : L("Активность"))
            }
            BetaLink(page: .league, namespace: leagueZoom, opened: $showingBetaLeague, iconOnly: true)
        }
    }
}
