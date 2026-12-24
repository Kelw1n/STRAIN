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
                    postUpdate: postUpdate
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
            .navigationTitle(segment == .feed ? L("Лента") : L("Чаты"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    BetaLink(page: .league, namespace: leagueZoom, opened: $showingBetaLeague, iconOnly: true)
                }
                if social.isSignedIn {
                    ToolbarItem(placement: .topBarLeading) {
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
                }
                ToolbarItem(placement: .principal) {
                    Picker(L("Раздел"), selection: Binding(
                        get: { segment },
                        set: { next in
                            withAnimation(Motion.snappy) {
                                if next == .friends { openedFriends = true }
                                segment = next
                            }
                        }
                    )) {
                        Text(L("Лента")).tag(Segment.feed)
                        Text(friendsBadgeCount > 0 ? "\(L("Чаты")) · \(friendsBadgeCount)" : L("Чаты")).tag(Segment.friends)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 210)
                }
            }
            .zoomScreen(isPresented: $showingBetaLeague, sourceID: BetaPage.league, in: leagueZoom) {
                BetaDestination(page: .league, profile: profile)
            }
            .accountNavigation(path: $path, handlesFeedRoutes: true)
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
}
