import SwiftUI
import SwiftData

enum AppTab: Hashable {
    case today, plan, bench, progress, guide
}

/// Экран вкладки пересчитывается сам — по своим данным, а не на каждое нажатие
/// по панели. На входе у экранов замыкания, а их SwiftUI сравнить не умеет:
/// без этой обёртки смена вкладки заново считала все открытые вкладки разом —
/// медали, расписание, историю упражнений — и переход подтормаживал.
private struct TabScreen<Content: View>: View, Equatable {
    let tab: MainTabItem
    let profileID: ObjectIdentifier
    /// От программы зависит, есть ли кнопки «Жим 14»: сменили — экран заново.
    let programKind: TrainingProgramKind
    @ViewBuilder let content: () -> Content

    var body: some View { content() }

    static func == (lhs: TabScreen, rhs: TabScreen) -> Bool {
        lhs.tab == rhs.tab && lhs.profileID == rhs.profileID && lhs.programKind == rhs.programKind
    }
}

struct MainTabView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(RestTimer.self) private var restTimer
    @Query(sort: [SortDescriptor(\ProgramProfile.createdAt)]) private var profiles: [ProgramProfile]
    @Bindable var profile: ProgramProfile
    @State private var selectedTab: MainTabItem = .workout
    @State private var bannerHeight: CGFloat = 0
    @State private var benchFocus: Int?
    @State private var showingBench = false
    @Namespace private var workoutZoom
    @Bindable var sessionManager = WorkoutSessionManager.shared
    let onAddProfile: () -> Void
    let onDeleteProfile: () -> Void

    /// Вкладка «Жим 14» есть у всех программ с волной жима.
    private var isUpperLower: Bool { profile.programKind.hasBenchWave }

    /// Раздел «Жим 14» на конкретной тренировке волны. Раньше это была вкладка;
    /// когда её убрали, кнопки запоминали тренировку, но ничего не открывали.
    private var benchHandler: ((Int) -> Void)? {
        guard isUpperLower else { return nil }
        return { session in
            benchFocus = session
            showingBench = true
        }
    }

    /// Открытые хотя бы раз вкладки живут дальше: при возврате экран не
    /// собирается заново — без пустого кадра, перезагрузки ленты и рывка.
    @State private var visitedTabs: Set<MainTabItem> = [.workout]

    private func select(_ tab: MainTabItem) {
        visitedTabs.insert(tab)
        selectedTab = tab
    }

    private var tabSelection: Binding<MainTabItem> {
        Binding(get: { selectedTab }, set: { select($0) })
    }

    /// Точка на «Сообществе» — при новых уведомлениях, сообщениях или вызовах.
    private var tabBadges: Set<MainTabItem> {
        var badges: Set<MainTabItem> = []
        let social = SocialService.shared
        if social.unseenActivity > 0 || social.unreadMessages > 0 || social.challengeInvites > 0 {
            badges.insert(.community)
        }
        return badges
    }

    @ViewBuilder
    private func screen(for tab: MainTabItem) -> some View {
        switch tab {
        case .workout:
            WorkoutHubView(
                profile: profile,
                onStartWorkout: { workout in
                    sessionManager.requestStart(workout: workout, profile: profile, origin: .card)
                },
                onOpenBench: benchHandler,
                onOpenNutrition: { select(.nutrition) }
            )
        case .progress:
            ActivityProgressView(
                profile: profile,
                onStartWorkout: {
                    if let focus = profile.schedule.focus {
                        sessionManager.requestStart(workout: focus, profile: profile, origin: .bar)
                    }
                },
                onOpenBench: isUpperLower ? { benchFocus = nil; showingBench = true } : nil
            )
        case .nutrition:
            NutritionView(profile: profile)
        case .community:
            SocialHubView(profile: profile)
                .id(SocialService.shared.accountGeneration)
        }
    }

    /// Всё, от чего зависят напоминания о тренировке.
    private struct ReminderSettings: Equatable {
        let enabled: Bool
        let hour: Int
        let minute: Int
        let weekdays: [Int]
        let times: [String: Int]
        let offsets: [Int]
        let isPaused: Bool
        let deferredUntil: Date?
        let scheduleModeRaw: String
        let skipped: [SkippedWorkout]
    }

    private var reminderSettings: ReminderSettings {
        ReminderSettings(
            enabled: profile.reminderEnabled,
            hour: profile.reminderHour,
            minute: profile.reminderMinute,
            weekdays: profile.scheduleWeekdays,
            times: profile.trainingTimes,
            offsets: profile.reminderOffsets,
            isPaused: profile.isPaused,
            deferredUntil: profile.deferredUntil,
            scheduleModeRaw: profile.scheduleModeRaw,
            skipped: profile.skipped
        )
    }

    private struct WidgetSyncKey: Equatable {
        let completedDayKeys: [String]
        let scheduleModeRaw: String
        let scheduleWeekdays: [Int]
        let peakingActive: Bool
        let skipped: [SkippedWorkout]
        let pauseStart: Date?
        let deloadWeek: Int?
        let cycleNumber: Int
        let deferredUntil: Date?
    }

    private var widgetSyncKey: WidgetSyncKey {
        WidgetSyncKey(
            completedDayKeys: profile.completedDayKeys,
            scheduleModeRaw: profile.scheduleModeRaw,
            scheduleWeekdays: profile.scheduleWeekdays,
            peakingActive: profile.peakingActive,
            skipped: profile.skipped,
            pauseStart: profile.pauseStart,
            deloadWeek: profile.deloadWeek,
            cycleNumber: profile.cycleNumber,
            deferredUntil: profile.deferredUntil
        )
    }

    private var showsMinimizedWorkout: Bool {
        sessionManager.isRunning && !AppChrome.shared.hidesTabBar
    }

    @ViewBuilder
    private var tabRoot: some View {
        if #available(iOS 26.0, *) {
            systemTabs
        } else {
            legacyTabs
        }
    }

    private var systemSelection: Binding<MainTabItem> {
        Binding(get: { selectedTab }, set: { tab in
            if tab == selectedTab {
                Haptics.soft(0.45)
                TabReselection.shared.fire(tab)
            } else {
                Haptics.tick()
                select(tab)
            }
        })
    }

    private var usesSystemWorkoutAccessory: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.1, *) { return true }
        #endif
        return false
    }

    @ViewBuilder
    private func workoutAccessories(for tab: MainTabItem) -> some View {
        let showsRest = restTimer.isRunning && !sessionManager.isRunning && !AppChrome.shared.hidesTabBar
        let showsMini = showsMinimizedWorkout && !usesSystemWorkoutAccessory
        if showsRest || showsMini {
            VStack(spacing: 12) {
                if showsRest { RebrnRestTimerCard() }
                if showsMini { MinimizedWorkoutBar(profile: profile, isZoomAnchor: tab == selectedTab) }
            }
            .padding(.bottom, showsRest ? 12 : 0)
        }
    }

    private func nativeAccountContext(for tab: MainTabItem) -> AccountNavigationContext {
        AccountNavigationContext(
            profile: profile,
            settings: { AnyView(SettingsView(profile: profile, onAddProfile: onAddProfile, onDeleteProfile: onDeleteProfile)) },
            benchPresented: Binding(get: { selectedTab == tab && showingBench }, set: { presented in
                if selectedTab == tab { showingBench = presented }
            }),
            bench: { AnyView(BenchWaveView(profile: profile, focused: $benchFocus, onClose: { showingBench = false })) }
        )
    }

    private var systemTabs: some View {
        TabView(selection: systemSelection) {
            ForEach(MainTabItem.allCases) { tab in
                TabScreen(tab: tab, profileID: ObjectIdentifier(profile), programKind: profile.programKind) {
                    screen(for: tab)
                }
                .equatable()
                .environment(\.accountNavigation, nativeAccountContext(for: tab))
                .safeAreaInset(edge: .bottom, spacing: 8) { workoutAccessories(for: tab) }
                .tabItem { Label(L(tab.rawValue), systemImage: tab.icon) }
                .tag(tab)
                .badge(tabBadges.contains(tab) ? "" : nil as String?)
                .toolbar(AppChrome.shared.hidesTabBar ? .hidden : .visible, for: .tabBar)
            }
        }
        .modifier(SystemWorkoutAccessory(profile: profile, enabled: showsMinimizedWorkout, zoom: workoutZoom))
    }

    private var legacyTabs: some View {
        ZStack(alignment: .bottom) {
            // Экраны контента
            ZStack {
                ForEach(MainTabItem.allCases) { tab in
                    if visitedTabs.contains(tab) || tab == selectedTab {
                        let active = tab == selectedTab
                        TabScreen(tab: tab, profileID: ObjectIdentifier(profile), programKind: profile.programKind) {
                            screen(for: tab)
                        }
                            .equatable()
                            .environment(\.accountNavigation, nativeAccountContext(for: tab))
                            .transition(.identity)
                            .opacity(active ? 1 : 0)
                            .allowsHitTesting(active)
                            .accessibilityHidden(!active)
                            .zIndex(active ? 1 : 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            .safeAreaPadding(.bottom, showsMinimizedWorkout || (restTimer.isRunning && !sessionManager.isRunning && !AppChrome.shared.hidesTabBar) ? 80 : 0)

            // Панель скрывается в переписке, чтобы освободить место для ввода.
            VStack(spacing: 12) {
                if restTimer.isRunning && !sessionManager.isRunning && !AppChrome.shared.hidesTabBar {
                    RebrnRestTimerCard()
                        .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.96, anchor: .bottom)))
                }
                if showsMinimizedWorkout {
                    MinimizedWorkoutBar(profile: profile)
                        .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.96, anchor: .bottom)))
                }

                if !AppChrome.shared.hidesTabBar {
                    LiquidGlassTabBar(selectedTab: tabSelection, badges: tabBadges) { tab in
                        TabReselection.shared.fire(tab)
                    }
                    .transition(.opacity)
                }
            }
            .animation(Motion.maybe(Motion.smooth, reduce: reduceMotion), value: AppChrome.shared.hidesTabBar)
            .animation(Motion.maybe(Motion.smooth, reduce: reduceMotion), value: showsMinimizedWorkout)
            .animation(Motion.maybe(Motion.smooth, reduce: reduceMotion), value: restTimer.isRunning)
        }
    }

    private var presentedContent: some View {
        tabRoot
        .environment(\.workoutZoom, workoutZoom)
        // Сохраняем доступ к вкладкам прогресса под плашкой обновления.
        .safeAreaInset(edge: .top, spacing: 0) {
            if selectedTab == .progress, bannerHeight > 0 {
                Color.clear.frame(height: bannerHeight).allowsHitTesting(false)
            }
        }
        // Друг зовёт тренироваться вместе и вышла новая версия — плашки сверху
        // поверх любой вкладки.
        .overlay(alignment: .top) {
            VStack(spacing: 8) {
                if let invite = SocialService.shared.together.incoming.first {
                    TogetherInviteBanner(invite: invite)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                AppUpdateBanner()
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bannerHeight = $0 }
            .padding(.top, 4)
            .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: SocialService.shared.together.incoming.first?.id)
            .animation(Motion.maybe(Motion.sheet, reduce: reduceMotion), value: AppUpdater.shared.available?.versionCode)
            .animation(Motion.maybe(Motion.sheet, reduce: reduceMotion), value: AppUpdater.shared.whatsNew.count)
        }
        .task { await AppUpdater.shared.check() }
        // Опыт за тренировку и новый уровень — когда экран тренировки уже закрылся.
        .overlay {
            Group {
                if let gain = ProgressionEvents.shared.pending, !sessionManager.isPresented {
                    LevelUpOverlay(gain: gain) {
                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { ProgressionEvents.shared.pending = nil }
                    }
                    .transition(.opacity)
                }
            }
            .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: ProgressionEvents.shared.pending)
        }
        .confirmationDialog(
            sessionManager.replaceTitle,
            isPresented: $sessionManager.showingReplaceConfirm,
            titleVisibility: .visible
        ) {
            Button(L("Вернуться к текущей")) { sessionManager.cancelReplace() }
            Button(L("Отменить текущую и начать новую"), role: .destructive) {
                sessionManager.confirmReplace(profile: profile)
            }
            Button(L("Закрыть"), role: .cancel) { sessionManager.dismissReplace() }
        } message: {
            Text(L("Подходы текущей тренировки, отмеченные в этой сессии, будут сброшены."))
        }
        // The system zoom gesture can drag the entire session from a number field.
        // Keep list drags local and reserve interactive back for the leading edge.
        .fullScreenCover(isPresented: $sessionManager.isPresented) {
            if let workout = sessionManager.activeWorkout {
                ActiveWorkoutSessionView(profile: profile, workout: workout)
                    .environment(\.isPushedScreen, false)
                    .edgeSwipeBack(allowsCenter: false) { sessionManager.minimize() }
            }
        }
    }

    var body: some View {
        presentedContent
        // Виджет живёт в другой песочнице и сам данные не достанет — публикуем слепок.
        .onAppear {
            WidgetBridge.publish(profile)
            ReminderScheduler.reschedule(for: profile)
            // Напоминания о добавках — по дневнику этого профиля: выпил всё
            // вчера — сегодня повторяющееся напоминание снова на месте.
            NutritionStore.shared.open(profile.profileID)
            NutritionStore.shared.rescheduleReminders()
            sessionManager.restTimer = restTimer
            // Тренировка другого профиля в этот не пишет.
            sessionManager.detachIfOtherProfile(profile)
            // Приложение выгружали посреди тренировки — поднимаем её свёрнутой.
            sessionManager.restoreIfNeeded(for: profile)
            // Лента: неотправленные посты — в путь, программа и медали — в профиль.
            SocialService.shared.flushOutbox()
        }
        .task(id: profile.profileID) {
            await SocialService.shared.refreshMe()
            guard !Task.isCancelled else { return }
            SocialService.shared.scheduleSync(from: profile)
            SocialService.shared.maybeAutoBackup(profiles: profiles, activeProfileID: profile.profileID)
            await SocialService.shared.refreshUnread()
            guard !Task.isCancelled else { return }
            // Счёт в челленджах — по тренировкам, сделанным с прошлого запуска.
            await ChallengeStore.shared.sync(profile)
        }
        // Остальные вкладки собираются заранее, по одной и в паузах: когда
        // ведёшь пальцем по панели, они открываются мгновенно, без сборки на лету.
        .task {
            for tab in MainTabItem.allCases {
                try? await Task.sleep(nanoseconds: 900_000_000)
                guard !Task.isCancelled else { return }
                visitedTabs.insert(tab)
            }
        }
        // Непрочитанные сообщения и активность — раз в минуту, пока приложение открыто.
        // Идущая тренировка заодно напоминает о себе, чтобы статус у друзей не протух.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                await SocialService.shared.refreshUnread()
                SocialService.shared.reportLive(sessionManager.liveStatus)
            }
        }
        // Друзья видят, что идёт тренировка и какой подход.
        .onChange(of: sessionManager.liveStatus) { _, live in SocialService.shared.reportLive(live) }
        .onChange(of: profile.completionLog) { _, _ in
            SocialService.shared.scheduleSync(from: profile)
            Task { await ChallengeStore.shared.sync(profile) }
            // Сегодняшняя тренировка сделана — вечернее напоминание уже ни к чему.
            ReminderScheduler.reschedule(for: profile)
        }
        .onChange(of: SocialService.shared.connectionVersion) { _, _ in SocialService.shared.scheduleSync(from: profile) }
        .onChange(of: SocialService.shared.token) { _, _ in SocialService.shared.scheduleSync(from: profile) }
        .onChange(of: profile.bodyWeightLog) { _, _ in SocialService.shared.scheduleSync(from: profile) }
        // Своя тренировка показана в профиле — её видят в «Сообществе».
        .onChange(of: profile.workoutTemplates) { _, _ in SocialService.shared.scheduleSync(from: profile) }
        // Опыт за место в челлендже — новый уровень у ника тоже.
        .onChange(of: profile.challengeAwards) { _, _ in SocialService.shared.scheduleSync(from: profile) }
        // Расписание напоминаний собирается заново на каждое изменение. Одной
        // проверкой: шесть отдельных не укладываются в проверку типов тела.
        .onChange(of: reminderSettings) { _, _ in ReminderScheduler.reschedule(for: profile) }
        .onChange(of: widgetSyncKey) { _, _ in WidgetBridge.publish(profile) }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            ReminderScheduler.reschedule(for: profile)
        }
    }
}

// MARK: - Сегодня

struct TodayView: View {
    @Environment(\.isPushedScreen) private var isPushed
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(RestTimer.self) private var restTimer
    @Bindable var profile: ProgramProfile
    let onSettings: () -> Void
    var onOpenBench: ((Int) -> Void)?
    let onStartWorkout: (ScheduledWorkout) -> Void
    @Namespace private var editorZoom
    @State private var optionsOpen = false
    @State private var customizing: ScheduledWorkout?
    @State private var showingCycleFinish = false
    @State private var entryTarget: SetEntryTarget?
    /// Имя движения, чью историю открыли: `navigationDestination` ждёт Hashable.
    @State private var historyFor: String?

    private var overallProgress: Double {
        guard profile.totalDays > 0 else { return 0 }
        return Double(profile.completedDayCount) / Double(profile.totalDays)
    }

    var body: some View {
        // Расписание считается один раз за проход body.
        let schedule = profile.schedule
        let focus = schedule.focus
        return ScreenNavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if let focus {
                        if schedule.todayAlreadyDone {
                            statusCard(
                                icon: "checkmark.circle.fill",
                                gradient: Theme.successGradient,
                                title: "Сегодня уже отмечено",
                                subtitle: dateLine(for: schedule.referenceDate)
                            ).appearIn(0)
                        } else if schedule.isRestDay {
                            statusCard(
                                icon: "moon.zzz.fill",
                                gradient: Theme.deepGradient,
                                title: "Сегодня отдых",
                                subtitle: dateLine(for: schedule.referenceDate)
                            ).appearIn(0)
                        }

                        hero(workout: focus, schedule: schedule).appearIn(1)

                        Button {
                            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                            onStartWorkout(focus)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 14, weight: .bold))
                                Text(WorkoutSessionManager.shared.owns(focus, profile: profile)
                                     ? L("ПРОДОЛЖИТЬ ТРЕНИРОВКУ") : L("НАЧАТЬ ТРЕНИРОВКУ"))
                                    .font(.strain(size: 15, weight: .black, design: Theme.fontDesign))
                                    .tracking(1.0)
                            }
                            .foregroundStyle(.canvas)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.ink, in: Capsule())
                            .shadow(color: Color.ink.opacity(0.18), radius: 12, y: 4)
                        }
                        .buttonStyle(.pressable)
                        .appearIn(2)

                        if !schedule.overdue.isEmpty {
                            overdueCard(schedule.overdue).appearIn(2)
                        }

                        if let onOpenBench, let session = focus.benchSession {
                            BenchTeaser(profile: profile, session: session, action: { onOpenBench(session) })
                                .appearIn(3)
                        }

                        // План тренировки на сегодня (компактный превью-обзор)
                        let exercises = profile.exercises(for: focus)
                        TodayWorkoutPreviewCard(
                            profile: profile,
                            workout: focus,
                            exercises: exercises,
                            onOpenBench: onOpenBench,
                            onOpenHistory: { historyFor = $0 },
                            editorZoom: editorZoom,
                            onCustomize: { optionsOpen = true }
                        )
                        .appearIn(3)
                    } else {
                        finished.appearIn(0)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 94)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .navigationTitle(L("Сегодня"))
            .toolbar {
                if !isPushed {
                    StrainToolbarItem(placement: .topBarTrailing) {
                        Button(L("Готово")) { dismiss() }
                            .fontWeight(.bold)
                    }
                }
            }
            .navigationScreen(isPresented: $showingCycleFinish) { CycleFinishView(profile: profile) }
            .strainMenu($optionsOpen) {
                if let focus, !WorkoutSessionManager.shared.owns(focus, profile: profile) {
                    StrainMenuRow(title: L("Настроить упражнения"), symbol: "pencil.line") {
                        optionsOpen = false
                        customizing = focus
                    }
                    StrainMenuRow(title: L(focus.isCompleted ? "Снять отметку" : "Отметить выполненной вручную"),
                                  symbol: focus.isCompleted ? "arrow.uturn.backward" : "checkmark.circle") {
                        optionsOpen = false
                        profile.toggleCompleted(week: focus.week, day: focus.day.number, scheduledBench: focus.benchSession)
                    }
                    Divider()
                    StrainMenuRow(title: L("Пропустить тренировку"), symbol: "forward.end", destructive: true) {
                        optionsOpen = false
                        profile.markSkipped(week: focus.week, day: focus.day.number, holdsProgression: false)
                        ReminderScheduler.reschedule(for: profile)
                        WidgetBridge.publish(profile)
                        SocialService.shared.scheduleSync(from: profile)
                    }
                }
            }
            .onChange(of: focus?.id) { _, _ in optionsOpen = false }
            .dayEditor(item: $customizing, in: editorZoom) { workout in
                DayCustomizeView(profile: profile, week: workout.week, day: workout.day)
            }
            .edgeBackSheet(item: $entryTarget) { target in
                SetEntrySheet(profile: profile, target: target)
            }
            .navigationDestination(item: $historyFor) { name in
                ExerciseHistoryView(profile: profile, name: name)
            }
            // Телефон лежит на лавке между подходами — гасить экран тут незачем.
            .keepAwake(profile.keepScreenOn)
        }
    }

    /// Точки подхода: отметил — пошёл отдых, закрыл последний подход дня — день закрылся сам.
    private func tracker(for exercise: ExercisePrescription, in workout: ScheduledWorkout) -> SetTracker {
        SetTracker(
            done: profile.completedSets(week: workout.week, day: workout.day.number, exercise: exercise),
            onTap: { index in
                let added = profile.toggleSet(
                    week: workout.week,
                    day: workout.day.number,
                    exercise: exercise,
                    index: index
                )
                guard added else { return }

                if profile.allSetsDone(for: workout) {
                    // Тренировка закончена — отдыхать уже незачем.
                    restTimer.stop()
                    profile.toggleCompleted(week: workout.week, day: workout.day.number, scheduledBench: workout.benchSession)
                } else {
                    let completedCount = profile.completedSets(week: workout.week, day: workout.day.number, exercise: exercise)
                    let details: String = {
                        // Через kilogramsPrecise: Int() обрезал 52,5 до 52, а kilograms округлял до 53.
                        if let item = profile.entries(week: workout.week, day: workout.day.number, exercise: exercise).first(where: { $0.index == index }) {
                            return "\(WeightFormat.kilogramsPrecise(item.entry.weight)) × \(item.entry.reps)"
                        }
                        if case .kilograms(let kg) = exercise.load {
                            return "\(WeightFormat.kilogramsPrecise(kg)) × \(exercise.reps)"
                        }
                        return "\(exercise.reps) повт."
                    }()
                    restTimer.start(
                        TimeInterval(profile.defaultRestSeconds),
                        exerciseName: exercise.name,
                        setDetails: details,
                        completedSets: completedCount,
                        totalSets: exercise.sets
                    )
                }
            },
            onHold: { index in
                entryTarget = SetEntryTarget(
                    week: workout.week, day: workout.day.number, exercise: exercise, index: index
                )
            },
            logged: Set(profile.entries(week: workout.week, day: workout.day.number, exercise: exercise).map(\.index))
        )
    }

    private func dateLine(for date: Date) -> String {
        let calendar = WorkoutScheduler.trainingCalendar()
        let weekday = calendar.component(.weekday, from: date)
        return RuDate.full(weekday: weekday).capitalized + ", " + RuDate.dayMonth(date, calendar: calendar)
    }

    private func statusCard(icon: String, gradient: LinearGradient, title: String, subtitle: String) -> some View {
        CardView(padding: 16) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.ink)
                    .frame(width: 42, height: 42)
                    .background(gradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.strain(.subheadline, weight: .bold))
                    Text(subtitle).font(.strain(.caption)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func overdueCard(_ items: [ScheduledWorkout]) -> some View {
        CardView(padding: 16, spacing: 10) {
            Label(L("Пропущено на этой неделе"), systemImage: "exclamationmark.arrow.circlepath")
                .font(.strain(.subheadline, weight: .bold))
                .foregroundStyle(Theme.warning)
            ForEach(items) { item in
                NavigationLink {
                    DayDetailView(profile: profile, week: item.week, day: item.day, scheduled: item, onOpenBench: onOpenBench, onStartWorkout: onStartWorkout)
                } label: {
                    HStack(spacing: 10) {
                        Text(item.shortWeekday.uppercased())
                            .font(.strain(.caption, weight: .black))
                            .foregroundStyle(Theme.warning)
                            .frame(width: 26, alignment: .leading)
                        Text(item.day.title)
                            .font(.strain(.caption, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(RuDate.dayMonth(item.date))
                            .font(.strain(.caption2))
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 10)
                    .background(Theme.warning.opacity(0.09), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.pressable)
            }
        }
    }

    private func hero(workout: ScheduledWorkout, schedule: WorkoutSchedule) -> some View {
        HighlightCard {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    Text((schedule.relativeTitle(for: workout) + " · " + RuDate.dayMonth(workout.date)).uppercased())
                        .font(.strain(.caption2, weight: .bold))
                        .tracking(1.3)
                        .foregroundStyle(Theme.accentGradient)
                    HStack(spacing: 8) {
                        Text(L("Неделя \(workout.week)"))
                            .font(.strain(size: 34, weight: .bold, design: Theme.fontDesign))
                            .contentTransition(.numericText())
                        if profile.isPeaking {
                            TagBadge(text: "Пик", systemImage: "mountain.2.fill", gradient: Theme.recordGradient)
                        }
                    }
                    Text(workout.fullTitle)
                        .font(.strain(.subheadline, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                RingProgress(value: overallProgress, lineWidth: 9) {
                    VStack(spacing: 0) {
                        Text("\(profile.completedDayCount)")
                            .font(.strain(size: 20, weight: .bold, design: Theme.fontDesign))
                            .contentTransition(.numericText())
                        Text(L("из \(profile.totalDays)")).font(.strain(size: 10)).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 76, height: 76)
            }
        }
    }

    @ViewBuilder
    private var finished: some View {
        if profile.isProgramFinished {
            ProgramFinishedCard(profile: profile) { showingCycleFinish = true }
                .padding(.top, 12)
        } else {
            CardView(padding: 28) {
                VStack(spacing: 14) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 44))
                        .foregroundStyle(Theme.accent)
                    Text(L("В плане пока пусто")).font(.strain(.title3, weight: .bold))
                    Text(L("Добавь тренировки в программу, и они появятся здесь."))
                        .font(.strain(.subheadline))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 40)
        }
    }
}

// MARK: - Компактный план тренировки на сегодня

struct TodayWorkoutPreviewCard: View {
    @Bindable var profile: ProgramProfile
    let workout: ScheduledWorkout
    let exercises: [ExercisePrescription]
    var onOpenBench: ((Int) -> Void)?
    var onOpenHistory: (String) -> Void
    let editorZoom: Namespace.ID
    var onCustomize: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        CardView(padding: 18, spacing: 14) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "list.bullet.clipboard.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.accent)
                    Text(L("План на сегодня"))
                        .font(.strain(.headline))
                        .foregroundStyle(.primary)
                }

                Spacer()

                Text(RuPlural.exercises(exercises.count))
                    .font(.strain(.caption, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.ink.opacity(0.06), in: Capsule())

                Button(action: onCustomize) {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.pressableQuiet)
                .accessibilityLabel(L("Действия тренировки"))
                .strainMenuSource()
                .zoomSource("dayEditor", in: editorZoom, cornerRadius: 12)
                .disabled(WorkoutSessionManager.shared.owns(workout, profile: profile))
            }

            Divider().opacity(0.25)

            VStack(spacing: 10) {
                ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                    Button {
                        if let session = exercise.benchSession, let onOpenBench {
                            onOpenBench(session)
                        } else {
                            onOpenHistory(exercise.name)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            // Картинка движения; жим волны обведён акцентом —
                            // на него стоит обратить внимание.
                            ExerciseThumb(name: exercise.name, size: 42)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 42 * 0.25, style: .continuous)
                                        .strokeBorder(Theme.accent, lineWidth: 2)
                                        .opacity(exercise.benchSession != nil ? 1 : 0)
                                }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(exercise.name)
                                    .font(.strain(size: 15, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(exercise.sets > 0 ? "\(RuPlural.sets(exercise.sets)) × \(exercise.reps)" : exercise.reps)
                                    .font(.strain(.caption))
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 8)

                            let hint = profile.accessoryHint(for: exercise, week: workout.week, day: workout.day.number)
                            if let weight = hint?.weight {
                                // Через WeightFormat: подпись «кг» была вшита и не менялась на фунты.
                                Text(WeightFormat.kilogramsPrecise(weight))
                                    .font(.strain(size: 13, weight: .bold, design: Theme.fontDesign))
                                    .monospacedDigit()
                                    .foregroundStyle(.ink)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.ink.opacity(0.08), in: Capsule())
                            } else {
                                Text(exercise.load.displayText)
                                    .font(.strain(size: 12, weight: .semibold, design: Theme.fontDesign))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.ink.opacity(0.06), in: Capsule())
                            }

                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.ink.opacity(0.25))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle(scale: 0.98))

                    if index < exercises.count - 1 {
                        Divider().opacity(0.12).padding(.leading, 54)
                    }
                }
            }
        }
    }

}

// MARK: - Промо-карточка волны жима

struct BenchTeaser: View {
    let profile: ProgramProfile
    let session: Int
    let action: () -> Void

    private var plan: BenchSessionPlan? {
        profile.benchWave.first { $0.id == session }
    }

    private var isDone: Bool { profile.isBenchCompleted(session) }

    var body: some View {
        Button(action: action) {
            CardView(padding: 16) {
                HStack(spacing: 14) {
                    Image(systemName: isDone ? "checkmark" : "waveform.path.ecg")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(isDone ? Theme.successGradient : (plan?.accent ?? Theme.accentGradient),
                                    in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("Жим 14 · тренировка \(session) из \(profile.cycleBenchCount)"))
                            .font(.strain(.subheadline, weight: .semibold))
                            .foregroundStyle(.primary)
                        if isDone {
                            Text(L("Уже отмечена в разделе «Жим 14»"))
                                .font(.strain(.caption))
                                .foregroundStyle(Theme.success)
                        } else if let plan {
                            Text(L("Верх до \(plan.topWeightText) · \(plan.sets.count) подходов"))
                                .font(.strain(.caption))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.pressable)
    }
}

// MARK: - План

struct PlanView: View {
    @Environment(\.isPushedScreen) private var isPushed
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var profile: ProgramProfile
    var onOpenBench: ((Int) -> Void)?

    let onStartWorkout: (ScheduledWorkout) -> Void

    @State private var selectedWeek = 1
    /// Открываем план один раз за запуск — на текущей неделе. Дальше выбор
    /// остаётся за пользователем: иначе возврат из дня сбрасывал бы просмотр.
    @State private var focusedOnOpen = false
    @State private var switchingProgram = false
    @Namespace private var weekPill

    private var plan: WorkoutPlan { profile.workoutPlan }

    var body: some View {
        // Даты берём из расписания: в режиме очереди день недели у тренировки
        // определяется её местом в очереди, а не номером дня.
        let dates = Dictionary(
            profile.schedule.allPending.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }
        )
        return ScreenNavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L(profile.customProgram?.name ?? profile.programKind.rawValue))
                            .font(.strain(.headline))
                        Button(L("Сменить программу")) { switchingProgram = true }
                            .disabled(WorkoutSessionManager.shared.isRunning)
                            .buttonStyle(.bordered)
                        if WorkoutSessionManager.shared.isRunning {
                            Text(L("Заверши текущую тренировку, чтобы сменить программу."))
                                .font(.strain(.footnote)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    CyclePlanControl(profile: profile)
                        .padding(.horizontal)
                    weekSelector
                    if let week = plan.weeks.first(where: { $0.number == selectedWeek }) ?? plan.weeks.first {
                        VStack(spacing: 14) {
                            ForEach(Array(week.days.enumerated()), id: \.element.id) { index, day in
                                CardView(padding: 0, spacing: 0) {
                                    NavigationLink {
                                        DayDetailView(
                                            profile: profile,
                                            week: week.number,
                                            day: day,
                                            scheduled: dates["\(week.number)-\(day.number)"],
                                            onOpenBench: onOpenBench,
                                            onStartWorkout: onStartWorkout
                                        )
                                    } label: {
                                        DaySummaryCard(
                                            profile: profile,
                                            week: week.number,
                                            day: day,
                                            scheduled: dates["\(week.number)-\(day.number)"]
                                        )
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .padding(18)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.pressable)
                                    .contextMenu {
                                        Button {
                                            guard !WorkoutSessionManager.shared.isRunning else { return }
                                            withAnimation(Motion.maybe(Motion.card, reduce: reduceMotion)) {
                                                profile.setCurrentWorkout(week: week.number, day: day.number)
                                            }
                                            ReminderScheduler.reschedule(for: profile)
                                            WidgetBridge.publish(profile)
                                            SocialService.shared.scheduleSync(from: profile)
                                        } label: {
                                            Label(L("Начать с этого дня"), systemImage: "flag.checkered")
                                        }
                                        .disabled(WorkoutSessionManager.shared.isRunning)
                                    }
                                    PlanSkipAction(profile: profile, week: week.number, day: day.number,
                                                   scheduled: dates["\(week.number)-\(day.number)"], inset: 18)
                                }
                                .appearIn(index)
                                .softScroll()
                            }
                        }
                        .padding(.horizontal)
                        .id(selectedWeek)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(y: 24)),
                            removal: .opacity.combined(with: .scale(scale: 0.97))
                        ))
                    }
                }
                .padding(.bottom, 94)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .navigationTitle(L("План"))
            .toolbar {
                if !isPushed {
                    StrainToolbarItem(placement: .topBarTrailing) {
                        Button(L("Готово")) { dismiss() }
                            .fontWeight(.bold)
                    }
                }
            }
            .edgeBackSheet(isPresented: $switchingProgram) {
                ProgramOnboardingView(
                    canCancel: true,
                    onCancel: { switchingProgram = false },
                    switchingProgram: true, carryRules: profile.rulesToPause(for: nil) ?? []
                ) { selected in
                    guard !WorkoutSessionManager.shared.isRunning else { return }
                    profile.switchProgram(to: selected)
                    selectedWeek = profile.currentWeek
                    ReminderScheduler.reschedule(for: profile)
                    WidgetBridge.publish(profile)
                    SocialService.shared.scheduleSync(from: profile)
                    switchingProgram = false
                }
            }
            .onAppear {
                guard !focusedOnOpen else { return }
                focusedOnOpen = true
                selectedWeek = profile.schedule.focus?.week ?? profile.currentWeek
            }
            .onChange(of: plan.weeks.map(\.number)) { _, numbers in
                if !numbers.contains(selectedWeek) {
                    selectedWeek = numbers.contains(profile.currentWeek) ? profile.currentWeek : (numbers.first ?? 1)
                }
            }
        }
    }

    private var weekSelector: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    ForEach(plan.weeks) { week in
                        weekChip(week)
                            .id(week.number)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
            }
            .onChange(of: selectedWeek) { _, newValue in
                withAnimation(Motion.maybe(Motion.smooth, reduce: reduceMotion)) {
                    proxy.scrollTo(newValue, anchor: .center)
                }
            }
            // Выбранная неделя могла встать до появления полосы — доводим её
            // до центра без анимации, чтобы экран сразу открылся как надо.
            .onAppear { proxy.scrollTo(selectedWeek, anchor: .center) }
        }
    }

    private func weekChip(_ week: WorkoutWeekPlan) -> some View {
        let selected = selectedWeek == week.number
        let done = week.days.allSatisfy { profile.isCompleted(week: week.number, day: $0.number) }
        return Button {
            withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { selectedWeek = week.number }
        } label: {
            VStack(spacing: 3) {
                Text("\(week.number)").font(.strain(size: 17, weight: .bold, design: Theme.fontDesign))
                if done {
                    Image(systemName: "checkmark").font(.system(size: 8, weight: .black))
                } else {
                    Circle().fill(Color.clear).frame(height: 8)
                }
            }
            .frame(width: 48, height: 52)
            .foregroundStyle(selected ? Color.ink : (done ? Theme.success : Color.primary))
            .background {
                ZStack {
                    Capsule().fill(Color.primary.opacity(0.06))
                    if selected {
                        Capsule()
                            .fill(Theme.accentGradient)
                            .matchedGeometryEffect(id: "weekPill", in: weekPill)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(L("Неделя \(week.number)"))
    }
}

private struct PlanSkipAction: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var profile: ProgramProfile
    let week: Int
    let day: Int
    var scheduled: ScheduledWorkout?
    var inset: CGFloat = 0
    @State private var failed = false

    private var skip: SkippedWorkout? {
        profile.activeSkips.first { $0.week == week && $0.day == day }
    }

    private var running: Bool {
        guard let active = WorkoutSessionManager.shared.activeWorkout else { return false }
        return active.week == week && active.day.number == day && WorkoutSessionManager.shared.owns(active, profile: profile)
    }

    var body: some View {
        let saved = skip
        if !profile.isCompleted(week: week, day: day), !running, scheduled != nil || saved != nil {
            Button {
                guard !running, !profile.isCompleted(week: week, day: day) else { return }
                let previous = profile.skipped
                if let saved { profile.removeSkip(saved) }
                else { profile.markSkipped(week: week, day: day, holdsProgression: false) }
                guard previous != profile.skipped else { return }
                do {
                    try modelContext.save()
                    ReminderScheduler.reschedule(for: profile)
                    WidgetBridge.publish(profile)
                    SocialService.shared.scheduleSync(from: profile)
                    UISelectionFeedbackGenerator().selectionChanged()
                } catch {
                    profile.skipped = previous
                    failed = true
                }
            } label: {
                Label(L(saved == nil ? L("Не смогу пойти") : L("Вернуть тренировку")),
                      systemImage: saved == nil ? "calendar.badge.minus" : "arrow.uturn.backward")
                    .font(.strain(size: 13, weight: .semibold))
                    .foregroundStyle(saved == nil ? Color.ink.opacity(0.7) : Theme.accent)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                    .padding([.horizontal, .bottom], inset)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .alert(L("Не удалось сохранить изменение"), isPresented: $failed) {
                Button(L("Понятно"), role: .cancel) {}
            }
        }
    }
}

struct DaySummaryCard: View {
    let profile: ProgramProfile
    let week: Int
    let day: WorkoutDayPlan
    var scheduled: ScheduledWorkout?

    private var isDone: Bool { profile.isCompleted(week: week, day: day.number) }
    private var skip: SkippedWorkout? {
        profile.activeSkips.first { $0.week == week && $0.day == day.number }
    }
    private var isMissed: Bool {
        !isDone && scheduled == nil && (profile.isSkipped(week: week, day: day.number) || week < profile.schedulingFloorWeek())
    }

    /// У запланированной тренировки номер жима приходит из волны.
    private var benchSession: Int? {
        scheduled?.benchSession ?? day.exercises.compactMap(\.benchSession).first
    }

    /// Выполненный день показываем без дня недели, невыполненный — с реальной датой.
    private var title: String {
        if let scheduled { return scheduled.fullTitle }
        if let skip {
            let weekday = WorkoutScheduler.trainingCalendar().component(.weekday, from: skip.date)
            return RuDate.full(weekday: weekday).uppercased() + " · " + day.title
        }
        return isDone ? day.title : profile.fullTitle(forDay: day)
    }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(isDone ? AnyShapeStyle(Theme.successGradient) : AnyShapeStyle(Color.primary.opacity(0.07)))
                    .frame(width: 42, height: 42)
                Image(systemName: isDone ? "checkmark" : "\(day.number).circle")
                    .font(.system(size: isDone ? 16 : 20, weight: .bold))
                    .foregroundStyle(isDone ? Color.ink : Color.primary.opacity(0.6))
                    .symbolEffect(.bounce, value: isDone)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .strikethrough(skip != nil)
                    .font(.strain(.subheadline, weight: .bold))
                    .foregroundStyle(skip == nil ? Color.primary : Color.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(L("\(day.exercises.count) упражнений")).font(.strain(.caption)).foregroundStyle(.secondary)
                    if let scheduled {
                        Text("· \(RuDate.dayMonth(scheduled.date))").font(.strain(.caption)).foregroundStyle(.secondary)
                    } else if let skip {
                        Text(verbatim: "· " + RuDate.dayMonth(skip.date) + " · " + L("Пропуск"))
                            .font(.strain(.caption)).foregroundStyle(Theme.warning)
                    } else if isMissed {
                        Text(L("· Пропущено")).font(.strain(.caption)).foregroundStyle(.secondary)
                    }
                    if let benchSession, skip == nil {
                        OutlineBadge(text: "Жим №\(benchSession)")
                    }
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
        }
    }
}

struct DayDetailView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(RestTimer.self) private var restTimer
    @Bindable var profile: ProgramProfile
    let week: Int
    let day: WorkoutDayPlan
    var scheduled: ScheduledWorkout?
    var onOpenBench: ((Int) -> Void)?
    let onStartWorkout: (ScheduledWorkout) -> Void
    @Namespace private var editorZoom
    @State private var showCustomize = false
    @State private var entryTarget: SetEntryTarget?
    @State private var historyFor: String?

    /// У запланированной тренировки жим берётся из волны, у выполненной — как в плане.
    ///
    /// День приходит снаружи и мог быть собран до правки, поэтому берём его
    /// заново из плана: иначе добавленное упражнение появилось бы только
    /// после перезахода на экран.
    private var currentDay: WorkoutDayPlan {
        profile.workoutPlan.weeks.first { $0.number == week }?
            .days.first { $0.number == day.number } ?? day
    }

    var body: some View {
        // План с правками собирается один раз за проход body: обращаться к
        // `workoutPlan` из каждого вычисляемого свойства значило бы пересобирать
        // все двенадцать недель по нескольку раз на кадр.
        let scheduled = profile.schedule.allPending.first { $0.week == week && $0.day.number == day.number }
        let skipped = !profile.isCompleted(week: week, day: day.number) && profile.isSkipped(week: week, day: day.number)
        let currentDay = self.currentDay
        let exercises = profile.exercises(day: currentDay, benchSession: scheduled?.benchSession, week: week)
        let targetWorkout = ScheduledWorkout(
            week: week,
            day: currentDay,
            date: scheduled?.date ?? Date(),
            weekday: scheduled?.weekday ?? profile.weekday(forDay: day.number),
            isCompleted: profile.isCompleted(week: week, day: day.number),
            benchSession: scheduled?.benchSession ?? currentDay.exercises.compactMap(\.benchSession).first
        )

        let running = WorkoutSessionManager.shared.owns(targetWorkout, profile: profile)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if skipped && !running {
                    PlanSkipAction(profile: profile, week: week, day: day.number, scheduled: nil)
                } else {
                    Button {
                        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                        onStartWorkout(targetWorkout)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 14, weight: .bold))
                            Text(running ? L("ПРОДОЛЖИТЬ ТРЕНИРОВКУ") : L("НАЧАТЬ ТРЕНИРОВКУ"))
                                .font(.strain(size: 15, weight: .black, design: Theme.fontDesign))
                                .tracking(1.0)
                        }
                        .foregroundStyle(.canvas)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.ink, in: Capsule())
                        .shadow(color: Color.ink.opacity(0.18), radius: 12, y: 4)
                    }
                    .buttonStyle(.pressable)
                    .padding(.bottom, 4)
                }

                ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                    ExerciseCard(
                        exercise: exercise,
                        onOpenBench: onOpenBench,
                        sets: (running || skipped) ? nil : SetTracker(
                            done: profile.completedSets(week: week, day: day.number, exercise: exercise),
                            onTap: { dot in
                                let added = profile.toggleSet(week: week, day: day.number, exercise: exercise, index: dot)
                                if added {
                                    if !profile.isCompleted(week: week, day: day.number) && profile.allSetsDone(for: targetWorkout) {
                                        restTimer.stop()
                                        profile.toggleCompleted(week: week, day: day.number, scheduledBench: scheduled?.benchSession)
                                    } else {
                                        let completedCount = profile.completedSets(week: week, day: day.number, exercise: exercise)
                                        let details: String = {
                                            if let item = profile.entries(week: week, day: day.number, exercise: exercise).first(where: { $0.index == dot }) {
                                                return "\(WeightFormat.kilogramsPrecise(item.entry.weight)) × \(item.entry.reps)"
                                            }
                                            if case .kilograms(let kg) = exercise.load {
                                                return "\(WeightFormat.kilogramsPrecise(kg)) × \(exercise.reps)"
                                            }
                                            return "\(exercise.reps) повт."
                                        }()
                                        restTimer.start(
                                            TimeInterval(profile.defaultRestSeconds),
                                            exerciseName: exercise.name,
                                            setDetails: details,
                                            completedSets: completedCount,
                                            totalSets: exercise.sets
                                        )
                                    }
                                }
                            },
                            onHold: { dot in
                                entryTarget = SetEntryTarget(week: week, day: day.number, exercise: exercise, index: dot)
                            },
                            logged: Set(profile.entries(week: week, day: day.number, exercise: exercise).map(\.index))
                        ),
                        onOpenHistory: { historyFor = exercise.name },
                        hint: profile.accessoryHint(for: exercise, week: week, day: day.number),
                        step: profile.weightStep(for: exercise.name),
                        onSelectStep: (running || skipped) ? nil : { profile.setWeightStep($0, for: exercise.name) },
                        onKeepWeight: (running || skipped) ? nil : {
                            if let working = profile.history(forExerciseNamed: exercise.name)
                                .last(where: { !$0.entries.isEmpty })?.best {
                                profile.dismissStall(for: exercise.name, weight: working)
                            }
                        }
                    )
                    .appearIn(index)
                    .softScroll()
                }
                if !running && !skipped {
                    RestTimerLauncher(profile: profile).appearIn(exercises.count)

                    AsPlannedButton(profile: profile, week: week, day: day.number, exercises: exercises, scheduledBench: targetWorkout.benchSession)
                        .appearIn(exercises.count + 1)

                    CompleteButton(isCompleted: profile.isCompleted(week: week, day: day.number)) {
                        withAnimation(Motion.maybe(Motion.bouncy, reduce: reduceMotion)) {
                            profile.toggleCompleted(week: week, day: day.number, scheduledBench: scheduled?.benchSession)
                        }
                    }
                    .padding(.top, 4)
                    .appearIn(exercises.count + 1)

                    AutoregulationCard(profile: profile, week: week, day: currentDay)
                        .appearIn(exercises.count + 2)
                    StallNotice(profile: profile).appearIn(exercises.count + 2)
                }
                if !running {
                    WorkoutNoteCard(profile: profile, week: week, day: day.number)
                        .appearIn(exercises.count + 2)
                    if !skipped && scheduled != nil && !profile.isCompleted(week: week, day: day.number) {
                        SkipButton(profile: profile, week: week, day: day.number)
                            .padding(.top, 2)
                            .appearIn(exercises.count + 2)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 94)
        }
        .scrollIndicators(.hidden)
        .screenBackground()
        // В очереди день недели зависит от места в очереди, поэтому в заголовке его нет.
        .navigationTitle(profile.scheduleMode == .queue
                         ? L("Неделя \(week)")
                         : L("Неделя \(week) · \(profile.shortWeekdayName(forDay: day.number).uppercased())"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            StrainToolbarItem(placement: .topBarTrailing) {
                Button {
                    showCustomize = true
                } label: {
                    // Изменённый день подсвечиваем цветом, а не другим значком:
                    // имя символа с бейджем легко угадать неверно, и он молча пропадёт.
                    Image(systemName: "square.and.pencil")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(profile.edits(week: week, day: day.number).isEmpty
                                         ? AnyShapeStyle(Theme.accent)
                                         : AnyShapeStyle(Theme.warning))
                }
                .zoomSource("dayEditor", in: editorZoom, cornerRadius: 12)
                .accessibilityLabel(L("Свои упражнения"))
                .disabled(running)
            }
        }
        .dayEditor(isPresented: $showCustomize, in: editorZoom) {
            DayCustomizeView(profile: profile, week: week, day: currentDay)
        }
        .edgeBackSheet(item: $entryTarget) { target in
            SetEntrySheet(profile: profile, target: target)
        }
        .navigationDestination(item: $historyFor) { name in
            ExerciseHistoryView(profile: profile, name: name)
        }
        .keepAwake(profile.keepScreenOn)
    }
}

// MARK: - Закрыть день как по плану

/// Одна кнопка вместо десятка точек.
///
/// Если тренировка прошла ровно как написано, отмечать каждый подход руками —
/// работа ради работы. Кнопка записывает плановые веса, а разошедшееся
/// поправляется поверх долгим нажатием на кружок.
struct AsPlannedButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var profile: ProgramProfile
    let week: Int
    let day: Int

    let exercises: [ExercisePrescription]
    let scheduledBench: Int?
    @State private var confirming = false

    private var alreadyLogged: Bool {
        guard !exercises.isEmpty else { return true }
        return exercises.allSatisfy { exercise in
            profile.completedSets(week: week, day: day, exercise: exercise) >= exercise.sets
        }
    }

    var body: some View {
        if !alreadyLogged {
            Button { confirming = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checklist.checked").font(.footnote.weight(.bold))
                    Text(L("Всё прошло по плану")).font(.strain(.subheadline, weight: .semibold))
                }
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Theme.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.accent.opacity(0.3), lineWidth: 1))
            }
            .buttonStyle(.pressable)
            .confirmationDialog(L("Заполнить оставшиеся подходы по плану?"),
                                isPresented: $confirming, titleVisibility: .visible) {
                Button(L("Записать")) {
                    withAnimation(Motion.maybe(Motion.bouncy, reduce: reduceMotion)) {
                        profile.completeAsPlanned(week: week, day: day, scheduledBench: scheduledBench)
                    }
                }
                Button(L("Отмена"), role: .cancel) {}
            } message: {
                Text(L("Уже записанные веса и повторы сохранятся."))
            }
        }
    }
}

// MARK: - Карточка упражнения

struct ExerciseCard: View {
    let exercise: ExercisePrescription
    var onOpenBench: ((Int) -> Void)?
    /// Нет трекера — карточка без точек, как на экране пикирования.
    var sets: SetTracker?
    /// Открыть историю движения. Нет обработчика — карточка просто не нажимается.
    var onOpenHistory: (() -> Void)?
    /// Подсказка по весу подсобки. Нет — упражнение со своим весом в плане.
    var hint: AccessoryHint?
    /// Шаг прибавки упражнения и выбор другого. Нет обработчика — выбора нет.
    var step: Double?
    var onSelectStep: ((Double) -> Void)?
    /// «Не сбрасывать» в подсказке о застое.
    var onKeepWeight: (() -> Void)?

    private var isBenchLink: Bool { exercise.benchSession != nil && onOpenBench != nil }

    var body: some View {
        if let session = exercise.benchSession, let onOpenBench {
            Button { onOpenBench(session) } label: { card }
                .buttonStyle(.pressable)
        } else {
            card
        }
    }

    private var iconGradient: LinearGradient {
        if exercise.benchSession != nil { return Theme.recordGradient }
        return exercise.isOptional
            ? LinearGradient(colors: [Theme.warning, Theme.record], startPoint: .topLeading, endPoint: .bottomTrailing)
            : Theme.accentGradient
    }

    private var symbol: String {
        if exercise.benchSession != nil { return "waveform.path.ecg" }
        return exercise.isOptional ? "plus" : "figure.strengthtraining.traditional"
    }

    private var card: some View {
        CardView(padding: 16, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                ExerciseThumb(name: exercise.name, size: 44)
                    .overlay(alignment: .bottomTrailing) {
                        // Значок поверх картинки: волна жима или необязательное упражнение.
                        if exercise.benchSession != nil || exercise.isOptional {
                            Image(systemName: symbol)
                                .font(.system(size: 8, weight: .black))
                                .foregroundStyle(.white)
                                .frame(width: 16, height: 16)
                                .background(iconGradient, in: Circle())
                                .offset(x: 4, y: 4)
                        }
                    }

                VStack(alignment: .leading, spacing: 5) {
                    Text(exercise.name)
                        .font(.strain(.headline))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(setsText)
                        .font(.strain(.caption))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 6)

                // Значок истории — рядом с названием, а не на всей карточке:
                // внутри неё уже нажимаются точки подходов.
                if let onOpenHistory {
                    Button(action: onOpenHistory) {
                        Image(systemName: "chart.xyaxis.line")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 32, height: 32)
                            .background(Theme.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(L("История упражнения"))
                }

                if isBenchLink {
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                } else if let weight = hint?.weight {
                    // У подсобки вес ведёт прогрессия — он важнее, чем «РПЕ 8».
                    weightChip(weight, stepUp: hint?.isStepUp ?? false)
                } else {
                    loadChip
                }
            }

            if isBenchLink {
                HStack(spacing: 8) {
                    Text(exercise.load.displayText)
                        .font(.strain(.footnote, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Theme.accentGradient)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }

            if let hint {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: hint.isDeload ? "arrow.down.circle.fill" : hint.isStepUp ? "arrow.up.circle.fill" : "target")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(hint.isDeload ? Theme.warning : hint.isStepUp ? Theme.success : Theme.accent)
                    Text(hint.text)
                        .font(.strain(.caption2))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }

                if hint.weight != nil, (onSelectStep != nil || (hint.canDismissStall && onKeepWeight != nil)) {
                    HStack(spacing: 8) {
                        if let step, let onSelectStep {
                            WeightStepMenu(step: step, onSelect: onSelectStep)
                        }
                        if hint.canDismissStall, let onKeepWeight {
                            Button(action: onKeepWeight) {
                                Text(L("Не сбрасывать"))
                                    .font(.strain(.caption2, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                            }
                            .buttonStyle(.pressable)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }

            if let sets, exercise.sets > 0 {
                SetDotsView(total: exercise.sets, tracker: sets)
            }

        }
    }

    private var setsText: String {
        exercise.sets > 0 ? "\(RuPlural.sets(exercise.sets)) × \(exercise.reps)" : exercise.reps
    }

    /// Вес подсобки. Прибавку подсвечиваем зелёным — это маленькая победа,
    /// и она должна быть видна с первого взгляда.
    private func weightChip(_ weight: Double, stepUp: Bool) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(WeightFormat.kilogramsPrecise(weight))
                .font(.strain(size: 17, weight: .bold, design: Theme.fontDesign))
                .monospacedDigit()
                .foregroundStyle(stepUp ? AnyShapeStyle(Theme.success) : AnyShapeStyle(Theme.accentGradient))
            Text(exercise.load.displayText)
                .font(.strain(size: 9, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
    }

    @ViewBuilder
    private var loadChip: some View {
        switch exercise.load {
        case .kilograms:
            Text(exercise.load.displayText)
                .font(.strain(size: 17, weight: .bold, design: Theme.fontDesign))
                .monospacedDigit()
                .foregroundStyle(Theme.accentGradient)
        case .testOneRepMax:
            TagBadge(text: "Тест 1ПМ", systemImage: "flame.fill", gradient: Theme.recordGradient)
        default:
            OutlineBadge(text: exercise.load.displayText, tint: Theme.warning)
        }
    }
}

// MARK: - Шаг прибавки

/// Чип «Шаг 2,5 кг ▾» с выбором: у каждого зала свои блины и тренажёры.
struct WeightStepMenu: View {
    let step: Double
    let onSelect: (Double) -> Void

    var body: some View {
        Menu {
            Picker(L("Шаг прибавки"), selection: Binding(get: { step }, set: onSelect)) {
                ForEach(ProgramProfile.weightStepOptions, id: \.self) { option in
                    Text(ProgramProfile.weightStepTitle(option)).tag(option)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "scalemass")
                    .font(.system(size: 10, weight: .bold))
                Text(L("Шаг \(WeightFormat.kilogramsPrecise(step))"))
                    .font(.strain(.caption2, weight: .semibold))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.accent.opacity(0.12), in: Capsule())
        }
        .accessibilityLabel(L("Шаг прибавки \(WeightFormat.kilogramsPrecise(step))"))
    }
}

// MARK: - Кнопка выполнения

struct CompleteButton: View {
    let isCompleted: Bool
    let action: () -> Void
    @State private var trigger = 0

    var body: some View {
        Button {
            trigger += 1
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                    .symbolEffect(.bounce, value: trigger)
                Text(isCompleted ? L("Выполнено") : L("Отметить тренировку"))
            }
        }
        .buttonStyle(GradientButtonStyle(
            gradient: isCompleted ? Theme.successGradient : Theme.accentGradient,
            glow: isCompleted ? Theme.success : Theme.accent
        ))
        .sensoryFeedback(trigger: trigger) { _, _ in
            isCompleted ? SensoryFeedback.success : SensoryFeedback.impact(weight: .light)
        }
    }
}

// MARK: - Пропуск тренировки

/// «Не пришёл на тренировку».
///
/// Пропуск сам по себе расписание не ломает — невыполненное едет вперёд. Ломает
/// то, что веса растут по календарю: после перерыва штанга тяжелее, хотя стимула
/// не было. Поэтому пропуск умеет задержать прогрессию до возмещения.
struct SkipButton: View {
    @Bindable var profile: ProgramProfile
    let week: Int
    let day: Int
    @State private var asking = false

    private var held: Int { profile.holdCount(before: week + 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if profile.isSkipped(week: week, day: day) {
                Label(L("Тренировка отмечена пропущенной"), systemImage: "calendar.badge.exclamationmark")
                    .font(.strain(.subheadline, weight: .semibold))
                    .foregroundStyle(Theme.warning)
            } else {
                Button {
                    asking = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "calendar.badge.minus")
                        Text(L("Пропустить тренировку"))
                    }
                    .font(.strain(.subheadline, weight: .semibold))
                    .foregroundStyle(Theme.warning)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
            }

            if held > 0 {
                Text(L("Прогрессия задержана на \(held) нед.: веса не растут, пока не закроешь пропущенное."))
                    .font(.strain(.caption))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .confirmationDialog(L("Пропустить эту тренировку?"), isPresented: $asking, titleVisibility: .visible) {
            Button(L("Пропустить и задержать веса")) {
                profile.markSkipped(week: week, day: day, holdsProgression: true)
                ReminderScheduler.reschedule(for: profile)
                WidgetBridge.publish(profile)
                SocialService.shared.scheduleSync(from: profile)
            }
            Button(L("Просто пропустить")) {
                profile.markSkipped(week: week, day: day, holdsProgression: false)
                ReminderScheduler.reschedule(for: profile)
                WidgetBridge.publish(profile)
                SocialService.shared.scheduleSync(from: profile)
            }
            Button(L("Отмена"), role: .cancel) {}
        } message: {
            Text(L("Отменить пропуск можно в плане. Если задержать веса, на следующей неделе они останутся прежними."))
        }
    }
}


// The avatar belongs to each navigation bar, not an overlay above its buttons.
private struct AccountNavigationKey: EnvironmentKey {
    static let defaultValue: AccountNavigationContext? = nil
}

struct AccountNavigationContext {
    let profile: ProgramProfile
    let settings: () -> AnyView
    let benchPresented: Binding<Bool>
    let bench: () -> AnyView
}

extension EnvironmentValues {
    var accountNavigation: AccountNavigationContext? {
        get { self[AccountNavigationKey.self] }
        set { self[AccountNavigationKey.self] = newValue }
    }
}

enum AccountRoute: Hashable { case profile, settings }

private struct AccountNavigation: ViewModifier {
    @Environment(\.accountNavigation) private var account
    @Binding var path: NavigationPath
    var handlesFeedRoutes: Bool = false
    var customHeader = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if let account {
            content
                .toolbar {
                    if path.isEmpty && !customHeader {
                        StrainToolbarItem(placement: .topBarTrailing) {
                            Button { path.append(AccountRoute.profile) } label: {
                                AvatarView(imageId: SocialService.shared.me?.avatar,
                                           username: SocialService.shared.me?.username ?? account.profile.name,
                                           size: 30)
                                    .overlay(alignment: .topTrailing) { AppSigningAlertDot() }
                            }
                            .accessibilityLabel(L("Профиль"))
                        }
                    }
                }
                .navigationDestination(for: AccountRoute.self) { route in
                    switch route {
                    case .profile:
                        ProfileTabView(
                            profile: account.profile,
                            onSettings: { path.append(AccountRoute.settings) },
                            navigationPath: $path,
                            registerFeedDestination: !handlesFeedRoutes
                        ).strainBackButton()
                    case .settings:
                        account.settings().environment(\.isPushedScreen, true).strainBackButton()
                    }
                }
                .navigationScreen(isPresented: account.benchPresented) { account.bench() }
        } else {
            content
        }
    }
}

extension View {
    func accountNavigation(path: Binding<NavigationPath>, handlesFeedRoutes: Bool = false, customHeader: Bool = false) -> some View {
        modifier(AccountNavigation(path: path, handlesFeedRoutes: handlesFeedRoutes, customHeader: customHeader))
    }
}


private struct SystemWorkoutAccessory: ViewModifier {
    let profile: ProgramProfile
    let enabled: Bool
    let zoom: Namespace.ID

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: enabled) {
                MinimizedWorkoutBar(profile: profile, systemAccessory: true)
                    .workoutCapsuleZoomSource(.bar, in: zoom)
            }
        } else { content }
        #else
        content
        #endif
    }
}

// Shared root chrome. Keep navigation destinations on the native stack.
struct StrainHeader<Title: View, Actions: View>: View {
    @Environment(\.accountNavigation) private var account
    @Binding var path: NavigationPath
    @ViewBuilder var title: () -> Title
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        HStack(spacing: 0) {
            title().lineLimit(1).minimumScaleFactor(0.65)
            Spacer(minLength: 2)
            actions()
            if let account {
                Button { path.append(AccountRoute.profile) } label: {
                    AvatarView(imageId: SocialService.shared.me?.avatar,
                               username: SocialService.shared.me?.username ?? account.profile.name, size: 31)
                        .overlay(alignment: .topTrailing) { AppSigningAlertDot() }
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityLabel(L("Профиль"))
            }
        }
        .font(.system(size: 20, weight: .medium))
        .foregroundStyle(Color.ink)
        .buttonStyle(.pressableQuiet)
        .padding(.leading, 16).padding(.trailing, 10).frame(minHeight: 54)
        .background(Color.canvas)
    }
}

struct StrainTitle: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title).font(.strain(size: 29, weight: .heavy, design: Theme.fontDesign))
            .accessibilityAddTraits(.isHeader)
    }
}

private struct MenuSource: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

extension View {
    func strainMenuSource() -> some View {
        anchorPreference(key: MenuSource.self, value: .bounds) { $0 }
    }

    func strainMenu<Rows: View>(_ visible: Binding<Bool>, leading: Bool = false,
                               @ViewBuilder rows: @escaping () -> Rows) -> some View {
        overlayPreferenceValue(MenuSource.self) { anchor in
            if let anchor {
                GeometryReader { proxy in
                    StrainPopup(visible: visible, source: proxy[anchor], size: proxy.size,
                                leading: leading, rows: rows)
                }
            }
        }
        .onDisappear { visible.wrappedValue = false }
    }
}

private struct StrainPopup<Rows: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Binding var visible: Bool
    let source: CGRect
    let size: CGSize
    let leading: Bool
    let rows: () -> Rows

    var body: some View {
        let width = min(272, max(0, size.width - 24))
        let left = max(12, min(size.width - width - 12, leading ? source.minX : source.maxX - width))
        let above = source.midY > size.height / 2
        let space = max(0, (above ? source.minY : size.height - source.maxY) - 12)
        let pivot: UnitPoint = above ? (leading ? .bottomLeading : .bottomTrailing) : (leading ? .topLeading : .topTrailing)
        ZStack(alignment: above ? .bottomLeading : .topLeading) {
            if visible {
                Color.black.opacity(0.16).contentShape(Rectangle())
                    .onTapGesture { visible = false }.transition(.opacity)
                ViewThatFits(in: .vertical) {
                    items
                    ScrollView { items }
                }
                .frame(width: width).frame(maxHeight: space, alignment: above ? .bottom : .top)
                .offset(x: left, y: above ? source.minY - size.height - 4 : source.maxY + 4)
                .transition(reduce ? .opacity : .scale(scale: 0.96, anchor: pivot).combined(with: .opacity))
                .accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape) { visible = false }
            }
        }
        .frame(width: size.width, height: size.height)
        .animation(.easeOut(duration: reduce ? 0.1 : 0.18), value: visible)
    }

    private var items: some View {
        VStack(spacing: 0) { rows() }
            .padding(.vertical, 5).frame(maxWidth: .infinity)
            .background(Color.tone(0.115), in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
    }
}

struct StrainMenuRow: View {
    let title: String
    let symbol: String
    var selected = false
    var destructive = false
    let action: () -> Void
    var body: some View {
        Button(role: destructive ? .destructive : nil, action: action) {
            HStack(spacing: 11) {
                Image(systemName: symbol).frame(width: 22)
                Text(title).font(.strain(size: 16, weight: .medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
            }
            .foregroundStyle(destructive ? Color.red : Color.ink).padding(.horizontal, 15)
            .frame(minHeight: 46).contentShape(Rectangle())
        }.buttonStyle(.pressableQuiet)
    }
}

// Keep native toolbar placement, shortcuts, accessibility and navigation gestures.
struct StrainToolbarItem<Content: View>: ToolbarContent {
    let placement: ToolbarItemPlacement
    @ViewBuilder var content: () -> Content

    @ToolbarContentBuilder var body: some ToolbarContent {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: placement) { content() }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: placement) { content() }
        }
        #else
        ToolbarItem(placement: placement) { content() }
        #endif
    }
}

// DayCustomizeView owns the dismissal lock for unsaved drafts.
private extension View {
    @ViewBuilder
    func dayEditor(item: Binding<ScheduledWorkout?>, in namespace: Namespace.ID,
                   content: @escaping (ScheduledWorkout) -> DayCustomizeView) -> some View {
        if #available(iOS 18.0, *) {
            fullScreenCover(item: item) { workout in
                content(workout).environment(\.isPushedScreen, false)
                    .navigationTransition(.zoom(sourceID: "dayEditor", in: namespace))
            }
        } else {
            sheet(item: item) { content($0).environment(\.isPushedScreen, false) }
        }
    }

    @ViewBuilder
    func dayEditor(isPresented: Binding<Bool>, in namespace: Namespace.ID,
                   content: @escaping () -> DayCustomizeView) -> some View {
        if #available(iOS 18.0, *) {
            fullScreenCover(isPresented: isPresented) {
                content().environment(\.isPushedScreen, false)
                    .navigationTransition(.zoom(sourceID: "dayEditor", in: namespace))
            }
        } else {
            sheet(isPresented: isPresented) { content().environment(\.isPushedScreen, false) }
        }
    }
}
