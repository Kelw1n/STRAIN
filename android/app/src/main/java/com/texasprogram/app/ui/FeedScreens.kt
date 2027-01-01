package com.texasprogram.app.ui

import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ChatBubbleOutline
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.Bookmark
import androidx.compose.material.icons.filled.EmojiEvents
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.CloudUpload
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.PersonAdd
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.zIndex
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.texasprogram.app.model.ProgramProfile
import com.texasprogram.app.model.SocialFeedPage
import com.texasprogram.app.model.SocialFormat
import com.texasprogram.app.model.SocialPost
import com.texasprogram.app.model.SocialUserShort
import com.texasprogram.app.service.SocialException
import com.texasprogram.app.service.SocialService
import kotlinx.coroutines.delay
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch

/// Экраны, на которые ведут переходы из ленты, друзей и профиля.
@Composable
fun SocialRouteScreen(
    route: SocialRoute,
    navigator: SocialNavigator,
    contentPadding: PaddingValues,
    profile: ProgramProfile,
    onPostChange: (String, SocialPost?) -> Unit = { _, _ -> }
) {
    when (route) {
        is SocialRoute.Post -> PostDetailScreen(route.post, contentPadding, navigator) { onPostChange(route.post.id, it) }
        is SocialRoute.User -> UserProfileScreen(route.username, navigator, contentPadding)
        is SocialRoute.Followers -> PeopleListScreen("Подписчики", contentPadding, navigator) { SocialService.followers(route.username) }
        is SocialRoute.Following -> PeopleListScreen("Подписки", contentPadding, navigator) { SocialService.following(route.username) }
        is SocialRoute.Program -> ProgramDayScreen(route.day, contentPadding, navigator, route.all, route.author)
        is SocialRoute.Chat -> androidx.compose.runtime.key(route.username, SocialService.accountVersion) {
            ChatScreen(route.username, contentPadding, navigator)
        }
        SocialRoute.Activity -> ActivityScreen(contentPadding, navigator)
        is SocialRoute.PostId -> PostLoaderScreen(route.id, contentPadding, navigator)
        is SocialRoute.CopyProgram -> CopyProgramScreen(route.program, route.author, contentPadding, navigator)
        is SocialRoute.Badges -> BadgeListScreen(route.badges, contentPadding, navigator)
        SocialRoute.Achievements -> AchievementsScreen(remember(profile) { com.texasprogram.app.model.AchievementCalculator.progress(profile) }, contentPadding, navigator)
        SocialRoute.EditProfile -> EditProfileScreen(profile, contentPadding, navigator)
    }
}

@Composable
fun SocialHubScreen(
    profile: ProgramProfile,
    contentPadding: PaddingValues,
    onOpenProfile: () -> Unit
) {
    var league by rememberSaveable(profile.id) { mutableStateOf(false) }
    if (league) ProgressDetail(Detail.LEAGUE, profile, close = { league = false })
    val navigator = rememberSocialNavigator()
    var segment by rememberSaveable { mutableIntStateOf(0) }
    var openedFriends by rememberSaveable { mutableStateOf(false) }
    var feedReselectTick by remember { mutableIntStateOf(0) }
    var friendsReselectTick by remember { mutableIntStateOf(0) }
    var postUpdate by remember { mutableStateOf<Pair<String, SocialPost?>?>(null) }
    var postUpdateTick by remember { mutableIntStateOf(0) }
    var openPeopleTick by remember { mutableIntStateOf(0) }

    LaunchedEffect(segment) {
        if (segment == 1) openedFriends = true
    }

    OnTabReselect(MainTabItem.COMMUNITY) {
        if (navigator.stack.isNotEmpty()) {
            navigator.stack.clear()
        } else if (segment == 0) {
            feedReselectTick++
        } else {
            friendsReselectTick++
        }
    }

    var filter by rememberSaveable { mutableStateOf(SocialService.FeedScope.ALL) }
    var menu by remember { mutableStateOf(false) }
    LaunchedEffect(SocialService.isSignedIn) {
        if (!SocialService.isSignedIn) {
            menu = false
            filter = SocialService.FeedScope.ALL
        }
    }
    androidx.activity.compose.BackHandler(
        enabled = LocalTabActive.current && segment == 1 && navigator.stack.isEmpty() && !league && !menu
    ) { segment = 0 }
    val friendsBadge = SocialService.unreadMessages + SocialService.challengeInvites
    val innerPadding = PaddingValues(
        start = 16.dp,
        end = 16.dp,
        top = 4.dp,
        bottom = contentPadding.calculateBottomPadding()
    )

    SocialHost(
        navigator = navigator,
        screen = { route ->
            SocialRouteScreen(route, navigator, contentPadding, profile) { id, updated ->
                postUpdate = id to updated
                postUpdateTick++
            }
        }
    ) {
        Column(Modifier.fillMaxSize().background(Theme.canvas)) {
            Row(
                Modifier
                    .fillMaxWidth()
                    .padding(
                        top = contentPadding.calculateTopPadding(),
                        start = 16.dp,
                        end = 16.dp,
                        bottom = 8.dp
                    ),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Start
            ) {
                Box(Modifier.weight(1f)) {
                    Row(Modifier.height(48.dp).pressable(enabled = segment == 1 || SocialService.isSignedIn) {
                        if (segment == 1) segment = 0 else menu = true
                    }, verticalAlignment = Alignment.CenterVertically) {
                        if (segment == 1) Icon(Icons.Filled.ChevronLeft, "Лента", tint = Theme.ink)
                        Text(if (segment == 1) "Чаты" else when (filter) {
                            SocialService.FeedScope.ALL -> "Лента"
                            SocialService.FeedScope.FOLLOWING -> "Подписки"
                            SocialService.FeedScope.SAVED -> "Сохранённое"
                        }, Modifier.weight(1f, fill = false), color = Theme.ink,
                            fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis,
                            fontSize = if (segment == 0 && filter != SocialService.FeedScope.ALL) 20.sp else 28.sp)
                        if (segment == 0 && SocialService.isSignedIn)
                            Icon(Icons.Filled.KeyboardArrowDown, "Выбрать ленту", tint = Theme.textSecondary)
                    }
                    DropdownMenu(expanded = menu, onDismissRequest = { menu = false }, containerColor = Theme.surface) {
                        SocialService.FeedScope.entries.forEach { item ->
                            DropdownMenuItem(text = {
                                Text(when (item) {
                                    SocialService.FeedScope.ALL -> "Все"
                                    SocialService.FeedScope.FOLLOWING -> "Подписки"
                                    SocialService.FeedScope.SAVED -> "Сохранённое"
                                }, color = Theme.ink)
                            }, trailingIcon = {
                                if (item == filter) Icon(Icons.Filled.Check, null, tint = Theme.accent)
                            }, onClick = { menu = false; filter = item })
                        }
                    }
                }
                if (segment == 0) {
                    Box(Modifier.size(48.dp).pressable { openedFriends = true; segment = 1 }, contentAlignment = Alignment.Center) {
                        Icon(Icons.Outlined.ChatBubbleOutline, "Чаты", tint = Theme.ink)
                        if (friendsBadge > 0) Text(if (friendsBadge > 99) "99+" else friendsBadge.toString(),
                            Modifier.align(Alignment.TopEnd).background(Theme.accent, CircleShape)
                                .padding(horizontal = 4.dp, vertical = 2.dp),
                            color = Color.White, fontWeight = FontWeight.Bold, fontSize = 11.sp)
                    }
                }
                if (SocialService.isSignedIn) ActivityBell { navigator.push(SocialRoute.Activity) }
                androidx.compose.material3.IconButton(onClick = { league = true }) {
                    Icon(Icons.Filled.EmojiEvents, "Лига", tint = Theme.accent)
                }
                ProfileAvatarButton(profile, onOpenProfile)
            }

            Box(Modifier.weight(1f).fillMaxWidth()) {
                val feedActive = segment == 0
                Box(
                    Modifier
                        .fillMaxSize()
                        .zIndex(if (feedActive) 1f else 0f)
                        .graphicsLayer { alpha = if (feedActive) 1f else 0f }
                        .then(if (!feedActive) Modifier.pointerInput(Unit) {
                            awaitPointerEventScope {
                                while (true) awaitPointerEvent(PointerEventPass.Initial).changes.forEach { it.consume() }
                            }
                        }.clearAndSetSemantics {} else Modifier)
                ) {
                    FeedScreen(
                        profile = profile,
                        contentPadding = innerPadding,
                        onFindPeople = {
                            openPeopleTick++
                            openedFriends = true
                            segment = 1
                        },
                        onCreateProfile = onOpenProfile,
                        embedded = true,
                        externalNavigator = navigator,
                        reselectTick = feedReselectTick,
                        postUpdate = postUpdate,
                        requestedScope = filter,
                        postUpdateTick = postUpdateTick
                    )
                }
                if (openedFriends || segment == 1) {
                    val friendsActive = segment == 1
                    Box(
                        Modifier
                            .fillMaxSize()
                            .zIndex(if (friendsActive) 1f else 0f)
                            .graphicsLayer { alpha = if (friendsActive) 1f else 0f }
                            .then(if (!friendsActive) Modifier.pointerInput(Unit) {
                                awaitPointerEventScope {
                                    while (true) awaitPointerEvent(PointerEventPass.Initial).changes.forEach { it.consume() }
                                }
                            }.clearAndSetSemantics {} else Modifier)
                    ) {
                        CommunityScreen(
                            profile = profile,
                            contentPadding = innerPadding,
                            onCreateProfile = onOpenProfile,
                            embedded = true,
                            externalNavigator = navigator,
                            reselectTick = friendsReselectTick,
                            openPeopleTick = openPeopleTick
                        )
                    }
                }
            }
        }
    }
}

// MARK: - Лента

/// Тренировки всех, кто пользуется STRAIN, или только подписок.
@Composable
fun FeedScreen(
    profile: ProgramProfile,
    contentPadding: PaddingValues,
    onFindPeople: () -> Unit,
    onCreateProfile: () -> Unit,
    embedded: Boolean = false,
    externalNavigator: SocialNavigator? = null,
    reselectTick: Int = 0,
    postUpdate: Pair<String, SocialPost?>? = null,
    requestedScope: SocialService.FeedScope? = null,
    postUpdateTick: Int = 0
) {
    val ownNavigator = rememberSocialNavigator()
    val navigator = externalNavigator ?: ownNavigator
    val scope = rememberCoroutineScope()
    var feedScope by rememberSaveable { mutableStateOf(SocialService.FeedScope.ALL) }
    val posts = remember { mutableStateListOf<SocialPost>() }
    var next by remember { mutableStateOf<String?>(null) }
    var revision by remember { mutableStateOf(0L) }
    var loading by remember { mutableStateOf(false) }
    var loadingMore by remember { mutableStateOf(false) }
    var moreError by remember { mutableStateOf<String?>(null) }
    var moreRetry by remember { mutableIntStateOf(0) }
    val changedWhileLoading = remember { mutableMapOf<String, SocialPost?>() }
    var error by remember { mutableStateOf<String?>(null) }
    var scopeMenu by remember { mutableStateOf(false) }
    val listState = rememberLazyListState()
    /// Обновление по повторному нажатию на «Лента» — с крутилкой сверху.
    var tabRefreshing by remember { mutableStateOf(false) }

    fun cache() {
        SocialService.feedCache[feedScope] = SocialFeedPage(posts.toList(), nextCursor = next)
    }

    fun replace(id: String, value: SocialPost?) {
        SocialService.updateCachedPost(id, value)
        if (loading || loadingMore) {
            changedWhileLoading[id] = value?.takeIf { feedScope != SocialService.FeedScope.SAVED || it.saved }
        }
        val index = posts.indexOfFirst { it.id == id }
        if (index < 0) return
        if (value != null && (feedScope != SocialService.FeedScope.SAVED || value.saved)) {
            posts[index] = value
        } else {
            posts.removeAt(index)
        }
        cache()
    }

    fun selectScope(value: SocialService.FeedScope) {
        if (value == feedScope) return
        revision++
        loading = false
        loadingMore = false
        moreError = null
        error = null
        feedScope = value
        val cached = SocialService.feedCache[value]
        posts.clear()
        posts.addAll(cached?.posts.orEmpty())
        next = cached?.olderCursor
    }

    LaunchedEffect(requestedScope) { requestedScope?.let { selectScope(it) } }

    suspend fun reload() {
        // Без профиля подписок и сохранённого нет: смена ленты сама перезапустит загрузку.
        if (!SocialService.isSignedIn && feedScope != SocialService.FeedScope.ALL) {
            selectScope(SocialService.FeedScope.ALL)
            return
        }
        val requestScope = feedScope
        val request = ++revision
        loadingMore = false
        moreError = null
        changedWhileLoading.clear()
        // Прошлая версия ленты — сразу, свежая придёт следом без пустого экрана.
        val cached = SocialService.feedCache[requestScope]
        if (cached != null && posts.isEmpty()) {
            posts.addAll(cached.posts)
            next = cached.olderCursor
        }
        loading = true
        SocialService.flushOutbox()
        try {
            val page = SocialService.feed(requestScope)
            if (request != revision) return
            posts.clear()
            posts.addAll(page.posts.mapNotNull { if (it.id in changedWhileLoading) changedWhileLoading[it.id] else it })
            next = page.olderCursor
            error = null
            cache()
        } catch (e: SocialException) {
            if (request == revision) error = e.message
        } finally {
            if (request == revision) loading = false
        }
    }

    LaunchedEffect(feedScope, SocialService.feedVersion) {
        launch {
            SocialService.refreshLive()
            SocialService.refreshTogether()
        }
        reload()
    }
    // Кто в зале — раз в минуту, пока лента на экране.
    LaunchedEffect(Unit) {
        while (true) {
            delay(60_000)
            SocialService.refreshLive()
        }
    }

    var appliedPostTick by remember { mutableIntStateOf(postUpdateTick) }
    LaunchedEffect(postUpdateTick) {
        if (postUpdateTick == appliedPostTick) return@LaunchedEffect
        appliedPostTick = postUpdateTick
        val update = postUpdate ?: return@LaunchedEffect
        replace(update.first, update.second)
    }

    LaunchedEffect(reselectTick) {
        if (!embedded || reselectTick == 0) return@LaunchedEffect
        listState.scrollToTop()
        if (!loading) {
            tabRefreshing = true
            try {
                reload()
            } finally {
                tabRefreshing = false
            }
        }
    }

    if (!embedded) {
        // Повторное нажатие: из поста или профиля — назад к ленте,
        // в самой ленте — наверх и свежие тренировки.
        OnTabReselect(MainTabItem.COMMUNITY) {
            if (navigator.stack.isNotEmpty()) {
                navigator.stack.clear()
                return@OnTabReselect
            }
            listState.scrollToTop()
            if (!loading) {
                tabRefreshing = true
                try {
                    reload()
                } finally {
                    tabRefreshing = false
                }
            }
        }
    }

    // Подгружаем следующую страницу, когда до конца списка остаётся пара постов.
    val nearEnd by remember {
        derivedStateOf {
            val last = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            last >= listState.layoutInfo.totalItemsCount - 3
        }
    }
    LaunchedEffect(feedScope, revision, nearEnd, next, loading, moreRetry) {
        val cursor = next
        if (nearEnd && cursor != null && !loadingMore && !loading && moreError == null) {
            val request = revision
            val requestScope = feedScope
            changedWhileLoading.clear()
            loadingMore = true
            moreError = null
            try {
                val page = SocialService.feed(requestScope, cursor)
                if (request != revision) return@LaunchedEffect
                val known = posts.map { it.id }.toMutableSet()
                posts.addAll(page.posts.filter { known.add(it.id) }.mapNotNull {
                    if (it.id in changedWhileLoading) changedWhileLoading[it.id] else it
                })
                next = page.olderCursor?.takeUnless { it == cursor }
                cache()
            } catch (e: SocialException) {
                if (request == revision) moreError = e.message
            } finally {
                if (request == revision) loadingMore = false
            }
        }
    }

    @Composable
    fun FeedBody() {
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize().background(Theme.canvas),
            contentPadding = contentPadding
        ) {
            if (!embedded) {
                item(key = "header") {
                    Row(Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box {
                            Row(
                                Modifier.pressable(enabled = SocialService.isSignedIn) { scopeMenu = true },
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    when (feedScope) {
                                        SocialService.FeedScope.ALL -> "Главное"
                                        SocialService.FeedScope.FOLLOWING -> "Подписки"
                                        SocialService.FeedScope.SAVED -> "Сохранённое"
                                    },
                                    color = Theme.ink,
                                    fontSize = 32.sp,
                                    fontWeight = FontWeight.Black
                                )
                                if (SocialService.isSignedIn) {
                                    Icon(Icons.Filled.KeyboardArrowDown, contentDescription = "Выбрать ленту", tint = Theme.ink.copy(alpha = 0.5f))
                                }
                            }
                            DropdownMenu(expanded = scopeMenu, onDismissRequest = { scopeMenu = false }) {
                                SocialService.FeedScope.entries.forEach { item ->
                                    DropdownMenuItem(
                                        text = {
                                            Text(
                                                when (item) {
                                                    SocialService.FeedScope.ALL -> "Все в STRAIN"
                                                    SocialService.FeedScope.FOLLOWING -> "Мои подписки"
                                                    SocialService.FeedScope.SAVED -> "Сохранённое"
                                                }
                                            )
                                        },
                                        trailingIcon = { if (item == feedScope) Icon(Icons.Filled.Check, contentDescription = null) },
                                        onClick = {
                                            scopeMenu = false
                                            if (item != feedScope) {
                                                selectScope(item)
                                            }
                                        }
                                    )
                                }
                            }
                        }
                        Spacer(Modifier.weight(1f))
                        if (SocialService.isSignedIn) ActivityBell { navigator.push(SocialRoute.Activity) }
                        Box(
                            Modifier.size(42.dp).pressable(onClick = onFindPeople).clip(CircleShape),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(Icons.Filled.Search, contentDescription = "Найти людей", tint = Theme.ink)
                        }
                    }
                }
            }
            if (tabRefreshing) {
                item(key = "refreshing") {
                    Box(Modifier.fillMaxWidth().padding(vertical = 12.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = Theme.ink, strokeWidth = 2.dp, modifier = Modifier.size(22.dp))
                    }
                }
            }
            if (!SocialService.isSignedIn) item(key = "teaser") { SignUpTeaser(onCreateProfile) }
            SocialService.together.active?.let { active ->
                item(key = "together") { Box(Modifier.animateItem(fadeInSpec = tween(240), placementSpec = Motion.snappy(), fadeOutSpec = tween(160)).padding(top = 8.dp)) { TogetherCard(active) } }
            }
            if (SocialService.isSignedIn && SocialService.liveFriends.isNotEmpty()) {
                item(key = "live") {
                    Box(Modifier.animateItem(fadeInSpec = tween(240), placementSpec = Motion.snappy(), fadeOutSpec = tween(160)).padding(top = 8.dp, bottom = 6.dp)) {
                        LiveFriendsStrip(SocialService.liveFriends) { navigator.push(SocialRoute.User(it)) }
                    }
                }
            }
            if (SocialService.outbox.isNotEmpty()) item(key = "outbox") {
                Box(Modifier.animateItem(fadeInSpec = tween(240), placementSpec = Motion.snappy(), fadeOutSpec = tween(160))) { OutboxCard() }
            }
            if (SocialService.outbox.isEmpty()) SocialService.outboxError?.let { message ->
                item(key = "outbox-save-error") { Text(message, color = Theme.warning, modifier = Modifier.padding(vertical = 8.dp)) }
            }
            val currentError = error
            if (currentError != null && !loading) {
                item(key = "error") {
                    Box(Modifier.padding(top = 20.dp)) { SocialErrorCard(currentError) { scope.launch { if (!loading) reload() } } }
                }
            } else if (posts.isEmpty() && !loading) {
                item(key = "empty") { FeedEmpty(feedScope, onFindPeople) }
            }
            items(posts, key = { it.id }, contentType = { "post" }) { post ->
                // Новый пост проявляется, удалённый тает, остальные плавно съезжаются.
                Column(Modifier.animateItem(fadeInSpec = tween(260), placementSpec = Motion.snappy(), fadeOutSpec = tween(180))) {
                    PostCard(
                        post = post,
                        onOpen = { navigator.push(SocialRoute.Post(post)) },
                        onOpenAuthor = { navigator.push(SocialRoute.User(post.author.username)) },
                        onChange = { replace(post.id, it) },
                        showsWorkout = true
                    )
                    HorizontalDivider(color = Theme.ink.copy(alpha = 0.07f))
                }
            }
            moreError?.let { message ->
                item(key = "more-error") { SocialErrorCard(message) { moreError = null; moreRetry++ } }
            }
            if (loadingMore || (loading && posts.isEmpty())) {
                item(key = "loading") {
                    Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = Theme.ink, modifier = Modifier.size(26.dp))
                    }
                }
            }
        }
    }

    if (embedded) {
        FeedBody()
    } else {
        SocialHost(navigator, screen = { route ->
            SocialRouteScreen(route, navigator, contentPadding, profile, onPostChange = ::replace)
        }) {
            FeedBody()
        }
    }
}

@Composable
private fun SignUpTeaser(onCreateProfile: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .padding(top = 8.dp, bottom = 8.dp)
            .clip(RoundedCornerShape(22.dp))
            .background(Theme.tone(0xFF161617))
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text("Делись тренировками", color = Theme.ink, fontSize = 20.sp, fontWeight = FontWeight.Black)
        Text(
            "Создай профиль: в конце тренировки сделаешь фото — и оно появится здесь вместе с весами и подходами. Друзья поставят лайк или напишут комментарий.",
            color = Theme.ink.copy(alpha = 0.6f),
            fontSize = 14.sp
        )
        Box(
            Modifier.height(44.dp).pressable(onClick = onCreateProfile).clip(CircleShape).background(Theme.ink).padding(horizontal = 18.dp),
            contentAlignment = Alignment.Center
        ) {
            Text("Создать профиль", color = Theme.canvas, fontSize = 15.sp, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun OutboxCard() {
    var confirmDiscard by remember { mutableStateOf(false) }
    Row(
        Modifier
            .fillMaxWidth()
            .padding(top = 8.dp)
            .clip(RoundedCornerShape(18.dp))
            .background(Theme.tone(0xFF161617))
            .padding(16.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (SocialService.isFlushing) {
            CircularProgressIndicator(color = Theme.ink, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
        } else {
            Icon(Icons.Filled.CloudUpload, contentDescription = null, tint = Theme.accent)
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                if (SocialService.isFlushing) "Публикую тренировку…" else "Тренировка ждёт отправки",
                color = Theme.ink,
                fontSize = 15.sp,
                fontWeight = FontWeight.Bold
            )
            val message = SocialService.outboxError
            if (message != null && !SocialService.isFlushing) {
                Text(message, color = Theme.ink.copy(alpha = 0.55f), fontSize = 12.sp)
            }
        }
        if (!SocialService.isFlushing) {
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    "Отправить",
                    color = Theme.accent,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.pressable { SocialService.flushOutbox(confirmLegacy = true) }
                )
                // Сервер отказал — пост не застрянет в очереди навсегда.
                if (SocialService.outboxError != null) {
                    Text(
                        "Удалить",
                        color = Theme.ink.copy(alpha = 0.5f),
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.pressable { confirmDiscard = true }
                    )
                }
            }
        }
    }

    if (confirmDiscard) {
        AlertDialog(
            modifier = Modifier.popIn(),
            onDismissRequest = { confirmDiscard = false },
            containerColor = Theme.dialog,
            title = { Text("Не публиковать тренировку?", color = Theme.textPrimary, fontWeight = FontWeight.Bold) },
            text = { Text("Пост не уйдёт в ленту. Сама тренировка останется в приложении.", color = Theme.textSecondary) },
            confirmButton = {
                TextButton(onClick = {
                    confirmDiscard = false
                    SocialService.outbox.forEach { SocialService.discard(it) }
                }) { Text("Убрать из очереди", color = Theme.record) }
            },
            dismissButton = { TextButton(onClick = { confirmDiscard = false }) { Text("Отмена", color = Theme.textSecondary) } }
        )
    }
}

@Composable
private fun FeedEmpty(scope: SocialService.FeedScope, onFindPeople: () -> Unit) {
    Column(
        Modifier.fillMaxWidth().padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Icon(
            if (scope == SocialService.FeedScope.SAVED) Icons.Filled.Bookmark else Icons.Filled.Groups,
            contentDescription = null,
            tint = Theme.ink.copy(alpha = 0.35f),
            modifier = Modifier.size(36.dp)
        )
        Text(
            when (scope) {
                SocialService.FeedScope.ALL -> "В ленте пока пусто"
                SocialService.FeedScope.FOLLOWING -> "Здесь появятся тренировки тех, на кого ты подписан"
                SocialService.FeedScope.SAVED -> "Сохранённых постов пока нет"
            },
            color = Theme.ink,
            fontSize = 16.sp,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center
        )
        Text(
            when (scope) {
                SocialService.FeedScope.ALL -> "Закончи тренировку и опубликуй её — будешь первым."
                SocialService.FeedScope.FOLLOWING -> "Найди друзей по юзернейму и подпишись."
                SocialService.FeedScope.SAVED -> "Нажми на флажок под любым постом в ленте — он появится здесь."
            },
            color = Theme.ink.copy(alpha = 0.55f),
            fontSize = 14.sp,
            textAlign = TextAlign.Center
        )
        if (scope == SocialService.FeedScope.FOLLOWING) {
            Text("Найти людей", color = Theme.accent, fontSize = 15.sp, fontWeight = FontWeight.Bold, modifier = Modifier.pressable(onClick = onFindPeople))
        }
    }
}

// MARK: - Друзья

/// Вкладка «Друзья»: поиск по юзернейму, люди, которые недавно тренировались,
/// рейтинг недели и личные сообщения.
@Composable
fun CommunityScreen(
    profile: ProgramProfile,
    contentPadding: PaddingValues,
    onCreateProfile: () -> Unit,
    embedded: Boolean = false,
    externalNavigator: SocialNavigator? = null,
    reselectTick: Int = 0,
    openPeopleTick: Int = 0
) {
    val ownNavigator = rememberSocialNavigator()
    val navigator = externalNavigator ?: ownNavigator
    val scope = rememberCoroutineScope()
    var query by rememberSaveable { mutableStateOf("") }
    /// 0 — чаты, 1 — люди, 2 — рейтинг недели.
    var section by rememberSaveable { mutableIntStateOf(0) }
    LaunchedEffect(openPeopleTick) {
        if (openPeopleTick > 0) section = 1
    }
    val people = remember { mutableStateListOf<SocialUserShort>() }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var searchGeneration by remember { mutableIntStateOf(0) }

    suspend fun search() {
        val generation = ++searchGeneration
        val requestedQuery = query
        val accountID = SocialService.me?.id
        loading = true
        try {
            val found = SocialService.searchUsers(SocialFormat.normalizedUsername(requestedQuery)).filterNot { it.isMe }
            currentCoroutineContext().ensureActive()
            if (generation != searchGeneration || query != requestedQuery || SocialService.me?.id != accountID) return
            people.clear()
            people.addAll(found)
            error = null
        } catch (e: SocialException) {
            if (generation == searchGeneration && query == requestedQuery && SocialService.me?.id == accountID) error = e.message
        } finally {
            if (generation == searchGeneration) loading = false
        }
    }

    LaunchedEffect(query, SocialService.me?.id) {
        // Небольшая пауза: не дёргаем сервер на каждую букву.
        if (query.isNotEmpty()) delay(350)
        search()
    }

    val listState = rememberLazyListState()
    LaunchedEffect(reselectTick) {
        if (embedded && reselectTick > 0) listState.scrollToTop()
    }
    if (!embedded) {
        OnTabReselect(MainTabItem.COMMUNITY) {
            if (navigator.stack.isNotEmpty()) navigator.stack.clear() else listState.scrollToTop()
        }
    }

    @Composable
    fun CommunityBody() {
        LazyColumn(
            Modifier.fillMaxSize().background(Theme.canvas),
            state = listState,
            contentPadding = contentPadding,
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            if (!embedded) item { ScreenTitle("Чаты") }
            if (SocialService.isSignedIn) {
                item {
                    val unread = SocialService.unreadMessages
                    SegmentedControl(
                        options = listOf(
                            if (unread > 0) "Чаты · $unread" else "Чаты",
                            "Люди",
                            if (SocialService.challengeInvites > 0) "Рейтинг · ${SocialService.challengeInvites}" else "Рейтинг"
                        ),
                        selectedIndex = section
                    ) { section = it }
                }
            }
            if (section == 0 && SocialService.isSignedIn) {
                item { ChatList { navigator.push(SocialRoute.Chat(it)) } }
                return@LazyColumn
            }
            if (section == 2 && SocialService.isSignedIn) {
                item(key = "challenges") { ChallengesSection() }
                item(key = "leaderboard") { LeaderboardSection { navigator.push(SocialRoute.User(it)) } }
                return@LazyColumn
            }
            item {
                Row(
                    Modifier
                        .fillMaxWidth()
                        .height(46.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(Theme.tone(0xFF1F1F1F))
                        .padding(horizontal = 14.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(Icons.Filled.Search, contentDescription = null, tint = Theme.ink.copy(alpha = 0.45f))
                    Spacer(Modifier.width(10.dp))
                    Box(Modifier.weight(1f)) {
                        if (query.isEmpty()) Text("Найти по юзернейму", color = Theme.ink.copy(alpha = 0.4f), fontSize = 16.sp)
                        BasicTextField(
                            value = query,
                            onValueChange = { query = it.take(24) },
                            singleLine = true,
                            textStyle = TextStyle(fontFamily = Theme.fontFamily, color = Theme.ink, fontSize = 16.sp),
                            cursorBrush = SolidColor(Theme.accent),
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                    if (query.isNotEmpty()) {
                        Icon(
                            Icons.Filled.Close,
                            contentDescription = "Очистить",
                            tint = Theme.ink.copy(alpha = 0.4f),
                            modifier = Modifier.pressable { query = "" }
                        )
                    }
                }
            }
            if (!SocialService.isSignedIn) {
                item {
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .pressable(onClick = onCreateProfile)
                            .clip(RoundedCornerShape(18.dp))
                            .background(Theme.tone(0xFF161617))
                            .padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Filled.PersonAdd, contentDescription = null, tint = Theme.accent)
                        Spacer(Modifier.width(12.dp))
                        Text("Создай профиль, чтобы подписываться на друзей", color = Theme.ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                        Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = Theme.ink.copy(alpha = 0.35f))
                    }
                }
            }
            item { SectionCaption(if (query.isEmpty()) "НЕДАВНО ТРЕНИРОВАЛИСЬ" else "НАЙДЕНО", Modifier.padding(top = 6.dp)) }
            val currentError = error
            if (currentError != null && people.isEmpty()) {
                item { SocialErrorCard(currentError) { scope.launch { search() } } }
            } else if (people.isEmpty() && !loading) {
                item {
                    Text(
                        if (query.isEmpty()) "Пока никого. Позови друзей в STRAIN — их юзернеймы появятся здесь." else "Никого с таким юзернеймом",
                        color = Theme.ink.copy(alpha = 0.5f),
                        fontSize = 14.sp
                    )
                }
            }
            if (people.isNotEmpty()) {
                item {
                    PeopleCard(people, onOpen = { navigator.push(SocialRoute.User(it.username)) }) { updated ->
                        val index = people.indexOfFirst { it.id == updated.id }
                        if (index >= 0) people[index] = updated
                    }
                }
            }
            if (loading && people.isEmpty()) {
                item { Box(Modifier.fillMaxWidth().padding(20.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Theme.ink, modifier = Modifier.size(24.dp)) } }
            }
        }
    }

    if (embedded) {
        CommunityBody()
    } else {
        SocialHost(navigator, screen = { route -> SocialRouteScreen(route, navigator, contentPadding, profile) }) {
            CommunityBody()
        }
    }
}

@Composable
private fun PeopleCard(people: List<SocialUserShort>, onOpen: (SocialUserShort) -> Unit, onChange: (SocialUserShort) -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(Theme.tone(0xFF161617))
    ) {
        people.forEachIndexed { index, person ->
            PersonRow(person, onOpen = { onOpen(person) }, onChange = onChange)
            if (index < people.size - 1) HorizontalDivider(color = Theme.ink.copy(alpha = 0.06f), modifier = Modifier.padding(start = 64.dp))
        }
    }
}

/// Человек в списке: аватар, юзернейм, о себе и кнопка подписки.
@Composable
fun PersonRow(person: SocialUserShort, onOpen: () -> Unit, onChange: (SocialUserShort) -> Unit) {
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Row(Modifier.weight(1f).pressable(onClick = onOpen), verticalAlignment = Alignment.CenterVertically) {
            Avatar(person.avatar, person.username, 44.dp)
            Spacer(Modifier.width(12.dp))
            Column {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        "@${person.username}",
                        color = Theme.ink,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false)
                    )
                    LevelChip(person.level)
                }
                if (person.bio.isNotBlank()) {
                    RawText(person.bio, color = Theme.ink.copy(alpha = 0.5f), fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        if (SocialService.isSignedIn && !person.isMe) {
            FollowButton(person.isFollowing, compact = true) {
                if (busy) return@FollowButton
                busy = true
                val updated = person.copy(isFollowing = !person.isFollowing)
                onChange(updated)
                scope.launch {
                    try {
                        SocialService.setFollowing(person.username, updated.isFollowing)
                    } catch (e: SocialException) {
                        onChange(person)
                    } finally {
                        busy = false
                    }
                }
            }
        }
    }
}

/// Подписчики или подписки человека.
@Composable
fun PeopleListScreen(
    title: String,
    contentPadding: PaddingValues,
    navigator: SocialNavigator,
    load: suspend () -> List<SocialUserShort>
) {
    val scope = rememberCoroutineScope()
    val people = remember { mutableStateListOf<SocialUserShort>() }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }

    suspend fun reload() {
        loading = true
        try {
            people.clear()
            people.addAll(load())
            error = null
        } catch (e: SocialException) {
            error = e.message
        }
        loading = false
    }
    LaunchedEffect(Unit) { reload() }

    LazyColumn(contentPadding = contentPadding, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item { SocialTopBar(title, onBack = { navigator.pop() }) }
        val currentError = error
        if (currentError != null) item { SocialErrorCard(currentError) { scope.launch { reload() } } }
        else if (people.isEmpty() && !loading) item { Text("Пока никого", color = Theme.ink.copy(alpha = 0.5f), fontSize = 15.sp) }
        if (people.isNotEmpty()) {
            item {
                PeopleCard(people, onOpen = { navigator.push(SocialRoute.User(it.username)) }) { updated ->
                    val index = people.indexOfFirst { it.id == updated.id }
                    if (index >= 0) people[index] = updated
                }
            }
        }
        if (loading) item { Box(Modifier.fillMaxWidth().padding(20.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator(color = Theme.ink, modifier = Modifier.size(24.dp)) } }
    }
}
