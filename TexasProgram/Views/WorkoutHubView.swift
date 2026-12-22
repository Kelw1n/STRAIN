import SwiftUI
import UniformTypeIdentifiers

struct WorkoutHubView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var profile: ProgramProfile
    let onStartWorkout: (ScheduledWorkout) -> Void
    var onOpenBench: ((Int) -> Void)?
    var onOpenNutrition: (() -> Void)? = nil

    @AppStorage("workout_hub_cards_v2") private var storedCards = ""
    @AppStorage("workout_hub_compact_cards") private var compactCards = ""
    @AppStorage("workout_hub_bodymap_seeded") private var bodyMapSeeded = false
    @AppStorage("workout_hub_steps_seeded") private var stepsSeeded = false
    @AppStorage(HomeTelemetrySlot.storageKey) private var rawTelemetrySlots = ""
    @Namespace private var hubZoom
    @State private var path = NavigationPath()
    @State private var editing = false
    @State private var showingTelemetryPicker = false
    @State private var telemetryPickerPosition = 0
    @State private var showingGoalSheet = false
    @State private var showingStreak = false
    @State private var showingBodyRecovery = false
    @State private var showingSteps = false
    @State private var recoveryRefreshTick = 0
    @State private var showingProgramCatalog = false
    @State private var showingToday = false
    @State private var choosingWorkout = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingTemplates = false
    @State private var showingLibrary = false
    @State private var showingCycleFinish = false
    @State private var showingPlateCalculator = false
    @State private var recoveryWorkout: ScheduledWorkout? = nil
    @State private var showingResumeConfirm = false
    @State private var pendingBenchSession: Int? = nil
    @State private var draggingCard: WorkoutHubCard? = nil
    @State private var lastSwapAt: Date = .distantPast

    private enum HubBlock: Identifiable {
        case full(WorkoutHubCard)
        case bento(Int, [WorkoutHubCard])

        var id: String {
            switch self {
            case .full(let card): return "full-\(card.rawValue)"
            case .bento(let index, _): return "bento-\(index)"
            }
        }
    }

    private func hubBlocks(from cards: [WorkoutHubCard]) -> [HubBlock] {
        var result: [HubBlock] = []
        var pendingBento: [WorkoutHubCard] = []
        var bentoIndex = 0
        for card in cards {
            if card == .todayPlan || card == .bodyMap || card == .steps || card == .streak {
                if !pendingBento.isEmpty {
                    result.append(.bento(bentoIndex, pendingBento))
                    bentoIndex += 1
                    pendingBento = []
                }
                result.append(.full(card))
            } else {
                pendingBento.append(card)
            }
        }
        if !pendingBento.isEmpty {
            result.append(.bento(bentoIndex, pendingBento))
        }
        return result
    }

    private var layout: [WorkoutHubCard] {
        var seen: Set<WorkoutHubCard> = []
        let saved = storedCards.split(separator: ",")
            .compactMap { WorkoutHubCard(rawValue: String($0)) }
            .filter { seen.insert($0).inserted }
        if storedCards.isEmpty {
            return [.todayPlan, .bodyMap, .steps, .streak, .goal, .program, .templates, .exercises]
        }
        return seen.contains(.todayPlan) ? saved : [.todayPlan] + saved
    }

    var body: some View {
        let _ = recoveryRefreshTick
        let schedule = profile.schedule
        let cards = layout
        let compact = Set(compactCards.split(separator: ",").map(String.init))
        return NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 11) {
                    if editing {
                        editorList(cards: cards, schedule: schedule, compact: compact)
                    } else {
                        hubContentList(cards: cards, schedule: schedule)
                    }

                    Spacer(minLength: 120)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .tabScrollAnchor(.workout)
            }
            .onDrop(of: [.text], delegate: HubDropFallbackDelegate(dragging: $draggingCard))
            .scrollIndicators(.hidden)
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in recoveryRefreshTick += 1 }
            .onChange(of: scenePhase) { _, phase in if phase == .active { recoveryRefreshTick += 1 } }
            .onChange(of: editing) { _, _ in
                draggingCard = nil
            }
            .onDisappear {
                draggingCard = nil
            }
            .screenBackground()
            .accountNavigation(path: $path)
            .navigationTitle(L("Тренировка"))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if editing {
                    let available = WorkoutHubCard.allCases.filter { !cards.contains($0) }
                    if !available.isEmpty {
                        ToolbarItem(placement: .topBarLeading) {
                            Menu {
                                ForEach(available) { card in
                                    Button {
                                        var next = cards
                                        next.insert(card, at: cards.firstIndex(of: .todayPlan) ?? 0)
                                        saveLayout(next)
                                    } label: {
                                        Label(L(card.title), systemImage: card.icon)
                                    }
                                }
                            } label: {
                                Label(L("Добавить карточку"), systemImage: "plus")
                                    .labelStyle(.iconOnly)
                            }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("Готово")) { updateLayout { editing = false } }
                            .fontWeight(.semibold)
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            updateLayout { editing = true }
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                        }
                        .accessibilityLabel(L("Настроить экран тренировки"))
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button { showingProgramCatalog = true } label: {
                                Label(L("План"), systemImage: "calendar")
                            }
                            Button { showingToday = true } label: {
                                Label(L("План на сегодня"), systemImage: "list.bullet.rectangle")
                            }
                            Button { showingPlateCalculator = true } label: {
                                Label(L("Калькулятор блинов"), systemImage: "circle.grid.cross")
                            }
                            ForEach(WorkoutHubCard.allCases.filter {
                                $0 != .todayPlan && $0 != .program && !cards.contains($0)
                            }) { card in
                                Button { open(card) } label: { Label(L(card.title), systemImage: card.icon) }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                        }
                        .accessibilityLabel(L("Ещё"))
                    }
                }
            }
            .tint(.ink)
            .zoomScreen(isPresented: $showingGoalSheet, sourceID: WorkoutHubCard.goal, in: hubZoom) {
                GoalSettingsSheet(profile: profile)
            }
            .zoomScreen(isPresented: $showingStreak, sourceID: WorkoutHubCard.streak, in: hubZoom) {
                StreakCalendarSheet(profile: profile)
            }
            .zoomScreen(isPresented: $showingToday, sourceID: WorkoutHubCard.todayPlan, in: hubZoom, onDismiss: {
                WorkoutSessionManager.shared.representAfterSheet()
                if let session = pendingBenchSession {
                    pendingBenchSession = nil
                    onOpenBench?(session)
                }
            }) {
                TodayView(
                    profile: profile,
                    onSettings: {},
                    onOpenBench: onOpenBench != nil ? { session in
                        pendingBenchSession = session
                        showingToday = false
                    } : nil,
                    onStartWorkout: { workout in
                        showingToday = false
                        onStartWorkout(workout)
                    }
                )
            }
            .zoomScreen(isPresented: $showingTemplates, sourceID: WorkoutHubCard.templates, in: hubZoom, onDismiss: {
                WorkoutSessionManager.shared.representAfterSheet()
            }) {
                TemplatesView(profile: profile) { template in
                    WorkoutSessionManager.shared.startTemplate(template, profile: profile)
                }
            }
            .navigationScreen(isPresented: $showingCycleFinish) {
                CycleFinishView(profile: profile)
            }
            .zoomScreen(isPresented: $showingLibrary, sourceID: WorkoutHubCard.exercises, in: hubZoom) {
                ExerciseLibraryView(profile: profile)
            }
            .zoomScreen(isPresented: $showingProgramCatalog, sourceID: WorkoutHubCard.program, in: hubZoom, onDismiss: {
                WorkoutSessionManager.shared.representAfterSheet()
                if let session = pendingBenchSession {
                    pendingBenchSession = nil
                    onOpenBench?(session)
                }
            }) {
                PlanView(
                    profile: profile,
                    onOpenBench: onOpenBench != nil ? { session in
                        pendingBenchSession = session
                        showingProgramCatalog = false
                    } : nil
                )
            }
            .sheet(isPresented: $showingPlateCalculator) {
                PlateCalculatorSheet(initialWeight: 60)
            }
            .sheet(item: $recoveryWorkout) { target in
                WorkoutRecoverySheet(profile: profile, workout: target)
            }
            .zoomScreen(isPresented: $showingBodyRecovery, sourceID: WorkoutHubCard.bodyMap, in: hubZoom) {
                BodyRecoverySheet(
                    profile: profile,
                    onChanged: { recoveryRefreshTick += 1 },
                    onStartFreshWorkout: { template in
                        WorkoutSessionManager.shared.startTemplate(template, profile: profile)
                    }
                )
            }
            .edgeBackSheet(isPresented: $showingTelemetryPicker) {
                HomeTelemetryPickerSheet(
                    profile: profile,
                    snapshot: MuscleRecoveryEngine.snapshot(for: profile),
                    initialPosition: telemetryPickerPosition
                )
            }
            .zoomScreen(isPresented: $showingSteps, sourceID: WorkoutHubCard.steps, in: hubZoom) {
                StepsScreen()
            }
            .onAppear {
                if !bodyMapSeeded {
                    if !storedCards.isEmpty && !layout.contains(.bodyMap) {
                        var next = layout
                        let idx = next.firstIndex(of: .todayPlan).map { $0 + 1 } ?? 0
                        next.insert(.bodyMap, at: idx)
                        storedCards = next.map(\.rawValue).joined(separator: ",")
                    }
                    bodyMapSeeded = true
                }
                if !stepsSeeded {
                    if !storedCards.isEmpty && !layout.contains(.steps) {
                        var next = layout
                        let anchorIdx = next.firstIndex(of: .bodyMap) ?? next.firstIndex(of: .todayPlan)
                        let idx = anchorIdx.map { $0 + 1 } ?? 0
                        next.insert(.steps, at: idx)
                        storedCards = next.map(\.rawValue).joined(separator: ",")
                    }
                    stepsSeeded = true
                }
            }
            .confirmationDialog(
                L("Возвращение к тренировкам"),
                isPresented: $showingResumeConfirm,
                titleVisibility: .visible
            ) {
                Button(L("Продолжить с обычными весами")) {
                    withAnimation(Motion.snappy) { profile.endPause(withDeload: false) }
                    WidgetBridge.publish(profile)
                    SocialService.shared.scheduleSync(from: profile)
                }
                Button(L("Включить неделю разгрузки (−20%)")) {
                    withAnimation(Motion.snappy) { profile.endPause(withDeload: true) }
                    WidgetBridge.publish(profile)
                    SocialService.shared.scheduleSync(from: profile)
                }
                Button(L("Отмена"), role: .cancel) {}
            } message: {
                Text(L("После болезни или перерыва можно начать эту неделю с весами легче на 20%, чтобы мягко втянуться."))
            }
            // Тренировку начали из дня в «Программах» — лист закрываем, иначе
            // полноэкранная тренировка под ним так и не покажется.
            .onChange(of: WorkoutSessionManager.shared.isPresented) { _, presented in
                if presented {
                    showingProgramCatalog = false
                    showingToday = false
                    showingTemplates = false
                }
            }
            .onChange(of: WorkoutSessionManager.shared.showingReplaceConfirm) { _, showing in
                if showing {
                    showingProgramCatalog = false
                    showingToday = false
                    showingTemplates = false
                }
            }
        }
    }

    @ViewBuilder
    private func editorList(cards: [WorkoutHubCard], schedule: WorkoutSchedule, compact: Set<String>) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            telemetryPickerPosition = 0
            showingTelemetryPicker = true
        } label: {
            let hasProtein = (NutritionStore.shared.data.plan?.target?.protein ?? 0) > 10
                || NutritionStore.shared.entries(on: Date()).contains { $0.nutrients.protein > 0 }
            HStack(spacing: 12) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 36, height: 36)
                    .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Верхние показатели"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.ink)
                    Text(HomeTelemetrySlot.summary(raw: rawTelemetrySlots, hasProteinToday: hasProtein))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Text(L("Изменить"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.35))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.pressable)

        ForEach(cards) { card in
            VStack(spacing: 0) {
                editorControls(card, cards: cards, compact: compact)
                    .padding(.horizontal, 8)
                Divider().padding(.horizontal, 16)
                if card == .todayPlan {
                    heroPlanCard(schedule: schedule)
                        .allowsHitTesting(false)
                } else if card == .bodyMap {
                    BodyRecoveryPreviewCard(snapshot: MuscleRecoveryEngine.snapshot(for: profile), onOpen: {})
                        .allowsHitTesting(false)
                } else if card == .steps {
                    StepsPreviewCard(onOpen: {}, interactive: false)
                        .allowsHitTesting(false)
                } else {
                    WorkoutHubWidget(
                        card: card, profile: profile, schedule: schedule,
                        compact: compact.contains(card.rawValue),
                        editing: editing
                    )
                }
            }
            .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 20, style: .continuous))
            .onDrag {
                draggingCard = card
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                return NSItemProvider(object: card.rawValue as NSString)
            }
            .onDrop(of: [.text], delegate: HubCardDropDelegate(item: card, dragging: $draggingCard, move: moveCard))
        }
    }

    @ViewBuilder
    private func hubContentList(cards: [WorkoutHubCard], schedule: WorkoutSchedule) -> some View {
        let _ = recoveryRefreshTick
        let recoverySnapshot = MuscleRecoveryEngine.snapshot(for: profile)
        let blocks = hubBlocks(from: cards)

        HomeTelemetryStrip(
            profile: profile,
            snapshot: recoverySnapshot,
            onTapPlan: { showingGoalSheet = true },
            onTapVolume: { showingStreak = true },
            onTapProtein: onOpenNutrition,
            onTapBody: { showingBodyRecovery = true },
            onTapSteps: { showingSteps = true },
            onTapStreak: { showingStreak = true },
            onCustomize: { pos in
                telemetryPickerPosition = pos
                showingTelemetryPicker = true
            }
        )

        ForEach(blocks) { block in
            switch block {
            case .full(let card):
                fullHubBlock(card: card, schedule: schedule, recoverySnapshot: recoverySnapshot)
            case .bento(_, let bentoCards):
                bentoGrid(bentoCards, schedule: schedule)
            }
        }
    }

    @ViewBuilder
    private func fullHubBlock(card: WorkoutHubCard, schedule: WorkoutSchedule, recoverySnapshot: BodyRecoverySnapshot) -> some View {
        if card == .todayPlan {
            trainingDay(schedule, recoverySnapshot)
                .zoomSource(card, in: hubZoom, cornerRadius: 22)
        } else if card == .bodyMap {
            BodyRecoveryPreviewCard(
                snapshot: recoverySnapshot,
                onOpen: { showingBodyRecovery = true },
                onMoodChanged: { recoveryRefreshTick += 1 }
            )
            .zoomSource(card, in: hubZoom, cornerRadius: 20)
            .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 20, style: .continuous))
            .onDrag {
                draggingCard = card
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                return NSItemProvider(object: card.rawValue as NSString)
            }
            .onDrop(of: [.text], delegate: HubCardDropDelegate(item: card, dragging: $draggingCard, move: moveCard))
        } else if card == .steps {
            StepsPreviewCard(onOpen: {
                draggingCard = nil
                showingSteps = true
            })
            .zoomSource(card, in: hubZoom, cornerRadius: 20)
            .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 20, style: .continuous))
            .onDrag {
                draggingCard = card
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                return NSItemProvider(object: card.rawValue as NSString)
            }
            .onDrop(of: [.text], delegate: HubCardDropDelegate(item: card, dragging: $draggingCard, move: moveCard))
        } else {
            Button {
                draggingCard = nil
                open(card)
            } label: {
                WorkoutStreakHeroCard(profile: profile)
            }
            .buttonStyle(PressableStyle(scale: 0.99))
            .zoomSource(card, in: hubZoom, cornerRadius: 20)
            .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 20, style: .continuous))
            .onDrag {
                draggingCard = card
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                return NSItemProvider(object: card.rawValue as NSString)
            }
            .onDrop(of: [.text], delegate: HubCardDropDelegate(item: card, dragging: $draggingCard, move: moveCard))
        }
    }

    private func bentoGrid(_ bentoCards: [WorkoutHubCard], schedule: WorkoutSchedule) -> some View {
        let rows = stride(from: 0, to: bentoCards.count, by: 2).map { index in
            Array(bentoCards[index..<min(index + 2, bentoCards.count)])
        }
        return Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    bentoTile(row[0], schedule: schedule)
                    if row.count > 1 {
                        bentoTile(row[1], schedule: schedule)
                    } else {
                        Color.clear.gridCellUnsizedAxes([.vertical])
                    }
                }
            }
        }
    }

    private func bentoTile(_ card: WorkoutHubCard, schedule: WorkoutSchedule) -> some View {
        Button {
            draggingCard = nil
            open(card)
        } label: {
            WorkoutHubBentoTile(card: card, profile: profile, schedule: schedule)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.985))
        .zoomSource(card, in: hubZoom)
        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onDrag {
            draggingCard = card
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            return NSItemProvider(object: card.rawValue as NSString)
        }
        .onDrop(of: [.text], delegate: HubCardDropDelegate(item: card, dragging: $draggingCard, move: moveCard))
    }

    private func open(_ card: WorkoutHubCard) {
        switch card {
        case .todayPlan: showingToday = true
        case .bodyMap: showingBodyRecovery = true
        case .steps: showingSteps = true
        case .streak: showingStreak = true
        case .goal: showingGoalSheet = true
        case .program: showingProgramCatalog = true
        case .templates: showingTemplates = true
        case .exercises: showingLibrary = true
        }
    }

    private func updateLayout(_ change: () -> Void) {
        withAnimation(Motion.maybe(.easeInOut(duration: 0.19), reduce: reduceMotion), change)
    }

    private func saveLayout(_ cards: [WorkoutHubCard]) {
        updateLayout { storedCards = cards.map(\.rawValue).joined(separator: ",") }
    }

    private func editorControls(
        _ card: WorkoutHubCard, cards: [WorkoutHubCard], compact: Set<String>
    ) -> some View {
        let isCompact = compact.contains(card.rawValue)
        return HStack(spacing: 2) {
            if card != .todayPlan {
                Button {
                    saveLayout(cards.filter { $0 != card })
                } label: {
                    Image(systemName: "minus.circle")
                        .foregroundStyle(Theme.record)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(L("Убрать карточку"))
                .accessibilityIdentifier("remove-\(card.rawValue)")

                Button {
                    var next = compact
                    if isCompact { next.remove(card.rawValue) } else { next.insert(card.rawValue) }
                    updateLayout { compactCards = next.sorted().joined(separator: ",") }
                } label: {
                    Text(L(isCompact ? "Компактная" : "Подробная"))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.ink.opacity(0.08), in: Capsule())
                        .frame(minHeight: 44)
                }
                .accessibilityHint(L("Изменить размер карточки"))
            } else {
                Text(L("План на сегодня"))
                    .font(.caption.weight(.semibold))
                    .padding(.leading, 8)
            }
            Spacer(minLength: 0)
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.45))
                .frame(width: 44, height: 44)
                .accessibilityLabel(L("Перетащить"))
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.borderless)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L(card.title))
    }

    private func moveCard(_ source: WorkoutHubCard, to target: WorkoutHubCard) {
        guard source != target, Date().timeIntervalSince(lastSwapAt) >= 0.20 else { return }
        let cards = layout
        guard let from = cards.firstIndex(of: source),
              let to = cards.firstIndex(of: target),
              from != to
        else { return }
        lastSwapAt = Date()
        UISelectionFeedbackGenerator().selectionChanged()
        var next = cards
        let moved = next.remove(at: from)
        next.insert(moved, at: to)
        withAnimation(Motion.maybe(Motion.reorder, reduce: reduceMotion)) {
            storedCards = next.map(\.rawValue).joined(separator: ",")
        }
    }

    @ViewBuilder
    private func trainingDay(_ schedule: WorkoutSchedule, _ snapshot: BodyRecoverySnapshot) -> some View {
        let today = profile.completionLog.filter {
            Calendar.current.isDate($0.date, inSameDayAs: schedule.referenceDate)
        }.sorted { $0.date < $1.date }
        let phase = HomePhase.resolve(running: WorkoutSessionManager.shared.isRunning,
                                      scheduled: schedule.today != nil, completedToday: !today.isEmpty, paused: profile.isPaused)
        VStack(spacing: 12) {
            switch phase {
            case .ongoing:
                RunningDay()
            case .planned:
                if let workout = schedule.today {
                    todaysWorkoutPreview(workout: workout, subtitle: "Сегодня", readiness: snapshot.readinessScore)
                }
            case .finished:
                FinishedDay(profile: profile, today: today, openBody: { showingBodyRecovery = true },
                            start: { choosingWorkout = true })
                if let next = schedule.today, !profile.isPaused {
                    Button { onStartWorkout(next) } label: {
                        Text(verbatim: "Ещё в плане · " + next.day.title).betaField().contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            case .rest:
                restPreview(schedule, snapshot)
            }
            if phase != .ongoing && phase != .planned {
                if profile.isPaused { pauseCard }
                else if profile.isProgramFinished {
                    ProgramFinishedCard(profile: profile) { showingCycleFinish = true }
                }
            }
        }
        .confirmationDialog("Выбери тренировку", isPresented: $choosingWorkout, titleVisibility: .visible) {
            if let next = schedule.focus, !profile.isPaused {
                Button("По плану · \(next.day.title)") {
                    guard !WorkoutSessionManager.shared.isRunning, !profile.isCompleted(week: next.week, day: next.day.number) else { return }
                    onStartWorkout(next)
                }
            }
            Button("Свободная тренировка") {
                guard !WorkoutSessionManager.shared.isRunning else { return }
                WorkoutSessionManager.shared.startEmpty(profile: profile)
            }
            Button("Мои шаблоны") { showingTemplates = true }
            Button("Отмена", role: .cancel) {}
        }
    }

    private func restPreview(_ schedule: WorkoutSchedule, _ snapshot: BodyRecoverySnapshot) -> some View {
        let food = NutritionStore.shared.entries(on: schedule.referenceDate)
        return VStack(alignment: .leading, spacing: 15) {
            HStack {
                Label(profile.isPaused ? "Пауза в программе" : "Сегодня отдых", systemImage: "moon.stars.fill").font(.title3.bold())
                Spacer()
                Text("\(snapshot.readinessScore)%").font(.title2.bold()).foregroundStyle(Theme.accent)
            }
            Text(verbatim: "Готовность · " + snapshot.readinessLabel).font(.subheadline)
            if let next = schedule.focus, !profile.isPaused {
                Text(verbatim: "Далее · \(BetaFormat.date(next.date)) · \(next.day.title)").font(.subheadline).foregroundStyle(.secondary)
            }
            HStack {
                Button { showingSteps = true } label: {
                    Label(StepsAnalytics.formatSteps(StepsService.shared.todaySteps) + " шаг.", systemImage: "figure.walk")
                        .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
                Button { onOpenNutrition?() } label: {
                    Label(food.isEmpty ? "Питание" : "\(Int(LimarMethod.total(food).kcal)) ккал", systemImage: "fork.knife")
                        .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
            }.font(.subheadline.bold()).background(Color.secondary.opacity(0.1), in: Capsule())
            Button { choosingWorkout = true } label: { Text("Тренироваться сегодня").betaAction() }
        }.buttonStyle(.plain).betaPanel()
    }

    @ViewBuilder
    private func heroPlanCard(schedule: WorkoutSchedule) -> some View {
        if profile.isPaused {
            pauseCard
        } else if let focus = schedule.focus {
            todaysWorkoutPreview(workout: focus, subtitle: schedule.relativeTitle(for: focus))
        } else if profile.isProgramFinished {
            ProgramFinishedCard(profile: profile) { showingCycleFinish = true }
                .disabled(editing)
        } else {
            restDayCard
        }
    }

    private func todaysWorkoutPreview(workout: ScheduledWorkout, subtitle: String, readiness: Int? = nil) -> some View {
        let exercises = profile.exercises(for: workout)
        let totalSets = exercises.reduce(0) { $0 + max($1.sets, 1) }
        let estMinutes = max(15, Int((Double(totalSets) * 3.5 / 5.0).rounded()) * 5)
        let previewExercises = Array(exercises.prefix(4))
        let previous = profile.historyByName().points
        let hiddenCount = max(0, exercises.count - previewExercises.count)

        return VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L(subtitle).uppercased())
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(Theme.accent)
                    Text(L(workout.fullTitle))
                        .font(.system(size: 18, weight: .heavy, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                }
                Spacer()
                HStack(spacing: 6) {
                    if profile.deloadWeek == workout.week {
                        Text(L("Разгрузка −20%"))
                            .font(.system(size: 11, weight: .bold, design: Theme.fontDesign))
                            .foregroundStyle(.canvas)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Theme.warning, in: Capsule())
                    }
                    Text(L("~\(estMinutes) мин"))
                        .font(.system(size: 12, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(Color.ink.opacity(0.65))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.ink.opacity(0.08), in: Capsule())
                }
            }

            if let readiness {
                HStack {
                    Label("Готовность · \(readiness)%", systemImage: "heart.circle.fill").foregroundStyle(Theme.accent)
                    Spacer()
                    Button { showingToday = true } label: {
                        Text("Весь план").frame(minHeight: 44).contentShape(Rectangle())
                    }
                }.font(.subheadline.bold())
            }
            VStack(spacing: 8) {
                ForEach(previewExercises) { ex in
                    let setsLabel = ex.sets > 0 ? "\(ex.sets) × \(ex.reps)" : ex.reps
                    let targetWeight: String? = {
                        if case .kilograms(let w) = ex.load { return WeightFormat.kilogramsPrecise(w) }
                        if let advice = profile.accessoryHint(for: ex, week: workout.week, day: workout.day.number), let suggested = advice.weight {
                            let hint = advice.isStepUp ? suggested - profile.weightStep(for: ex.name) : suggested
                            return WeightFormat.kilogramsPrecise(hint)
                        }
                        return nil
                    }()
                    HStack(spacing: 12) {
                        Image(systemName: ex.supersetID == nil ? "dumbbell.fill" : "link")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 24)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: ex.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(.ink).lineLimit(2)
                            if let last = previous[ex.name]?.last(where: { $0.week != workout.week || $0.day != workout.day.number }),
                               let set = last.entries.filter({ $0.reps > 0 }).max(by: { $0.weight < $1.weight }) {
                                Text(verbatim: "Было · \(BetaFormat.number(set.weight)) кг × \(set.reps)").font(.caption).foregroundStyle(.secondary)
                            }
                        }

                        Spacer(minLength: 8)

                        Text(targetWeight.map { "\(setsLabel) · \($0)" } ?? setsLabel)
                            .font(.system(size: 13, weight: .bold, design: Theme.fontDesign))
                            .foregroundStyle(Color.ink.opacity(0.65))
                            .lineLimit(1)
                    }
                    .padding(.vertical, 3)
                }
                if hiddenCount > 0 {
                    Text(L("+ ещё \(hiddenCount)"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.55))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 36)
                }
            }

            if !WorkoutSessionManager.shared.isRunning {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onStartWorkout(workout)
                } label: {
                    Text(L("НАЧАТЬ ТРЕНИРОВКУ"))
                        .font(.system(size: 15, weight: .black, design: Theme.fontDesign))
                        .tracking(1.1)
                        .foregroundStyle(.canvas)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Theme.accent, in: Capsule()).contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle(scale: 0.99))
                .disabled(editing)
                .padding(.top, 6)
                Button { choosingWorkout = true } label: { Text("Другой вариант").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)

                Button {
                    UISelectionFeedbackGenerator().selectionChanged()
                    recoveryWorkout = workout
                } label: {
                    Text(L("Не смог пойти / Пауза"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.6))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.pressable)
                .disabled(editing)
            }
        }
        .padding(15)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var pauseCard: some View {
        let reason = profile.pauseReason
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 11) {
                Circle()
                    .fill(Color.ink.opacity(0.08))
                    .frame(width: 38, height: 38)
                    .overlay {
                        Image(systemName: reason?.icon ?? "pause.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.ink.opacity(0.85))
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("ПАУЗА") + (reason.map { " · \(L($0.title))" } ?? ""))
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(Theme.accent)
                    Text(L("Серия недель заморожена"))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.ink)
                }
            }
            Text(L("Напоминания о тренировках временно отключены. Когда будешь готов вернуться — нажми кнопку ниже."))
                .font(.system(size: 12.5))
                .foregroundStyle(Color.ink.opacity(0.55))
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                showingResumeConfirm = true
            } label: {
                Text(L("Я ВЕРНУЛСЯ В СТРОЙ"))
                    .font(.system(size: 14, weight: .black, design: Theme.fontDesign))
                    .tracking(1.0)
                    .foregroundStyle(.canvas)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.pressable)
            .disabled(editing)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var restDayCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "moon.zzz.fill")
                .font(.system(size: 28))
                .foregroundStyle(Theme.accent)
            Text(L("Сегодня отдых"))
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.ink)
            Text(L("Восстановление — неотъемлемая часть прогресса."))
                .font(.system(size: 12.5))
                .foregroundStyle(Color.ink.opacity(0.5))
                .multilineTextAlignment(.center)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private enum WorkoutHubCard: String, CaseIterable, Identifiable {
    case todayPlan, bodyMap, steps, streak, goal, program, templates, exercises

    var id: Self { self }

    var title: String {
        switch self {
        case .todayPlan: return "План на сегодня"
        case .bodyMap: return "Карта тела"
        case .steps: return "Шаги"
        case .streak: return "Серия активностей"
        case .goal: return "Цель"
        case .program: return "Программы"
        case .templates: return "Мои тренировки"
        case .exercises: return "Упражнения"
        }
    }

    var icon: String {
        switch self {
        case .todayPlan: return "list.bullet"
        case .bodyMap: return "figure.stand"
        case .steps: return "figure.walk"
        case .streak: return "flame.fill"
        case .goal: return "target"
        case .program: return "calendar"
        case .templates: return "list.bullet.rectangle"
        case .exercises: return "dumbbell"
        }
    }
}

private struct WorkoutHubWidget: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var titleSize = 15.0
    @ScaledMetric(relativeTo: .title3) private var streakSize = 20.0
    @ScaledMetric(relativeTo: .footnote) private var detailSize = 12.0
    let card: WorkoutHubCard
    let profile: ProgramProfile
    let schedule: WorkoutSchedule
    let compact: Bool
    let editing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 12) {
            HStack(spacing: 10) {
                Image(systemName: card.icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 28, height: 28)
                    .background(Theme.accent.opacity(0.11), in: Circle())
                    .accessibilityHidden(true)
                Text(L(card.title))
                    .font(.system(size: titleSize, weight: .bold, design: Theme.fontDesign))
                    .foregroundStyle(.ink)
                Spacer(minLength: 4)
                if !editing {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.ink.opacity(0.42))
                        .accessibilityHidden(true)
                }
            }

            switch card {
            case .todayPlan, .bodyMap, .steps:
                EmptyView()
            case .streak:
                streakContent
            case .goal:
                goalContent
            case .program:
                metric(
                    L(profile.programKind.rawValue),
                    detail: schedule.focus.map { L("Неделя \($0.week)") }
                )
            case .templates:
                let templates = profile.workoutTemplates
                metric(
                    "\(templates.count)",
                    detail: compact ? nil : templates.max(by: { $0.createdAt < $1.createdAt })?.name ?? L("Свои и каталог")
                )
            case .exercises:
                metric(
                    "\(profile.exerciseLibrary.count)",
                    detail: compact ? nil : L("Техника и мышцы")
                )
            }
        }
        .padding(compact ? 13 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22))
        .contentShape(RoundedRectangle(cornerRadius: 22))
    }

    private var streakContent: some View {
        let weeks = profile.calendarStreak().weeks
        let summary = L("\(weeks) \(RuPlural.word(weeks, "неделя", "недели", "недель"))")
        return Group {
            if compact {
                metric(summary, detail: nil)
            } else {
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                layout {
                    metric(summary, detail: L("Этот месяц"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    month
                }
            }
        }
    }

    private var month: some View {
        let calendar = WorkoutScheduler.trainingCalendar()
        let today = calendar.startOfDay(for: Date())
        let rows = StreakCalendarSheet.weeks(of: today, calendar: calendar)
        let done = Set(profile.completionLog.map { calendar.startOfDay(for: $0.date) })
        let weekdays = Set(profile.weekdays)
        let monthCount = done.filter { calendar.isDate($0, equalTo: today, toGranularity: .month) }.count
        return VStack(spacing: 6) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.self) { day in
                        MonthDot(
                            date: calendar.isDate(day, equalTo: today, toGranularity: .month) ? day : nil,
                            today: today, isDone: done.contains(day),
                            isTrainingDay: weekdays.contains(calendar.component(.weekday, from: day))
                        )
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Тренировок в этом месяце: \(monthCount)"))
    }

    private var goalContent: some View {
        let goal = profile.weekGoal()
        let detail = L("\(goal.done) из \(goal.target) \(RuPlural.word(goal.target, "тренировки", "тренировок", "тренировок"))")
        return HStack(spacing: 12) {
            if !compact {
                ZStack {
                    SegmentedRing(total: goal.target, filled: goal.done)
                    Image(systemName: goal.done >= goal.target ? "checkmark" : "target")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
            }
            metric(detail, detail: compact ? nil : profile.goalWeek().map { L("Неделя \($0.week) из \($0.total)") })
        }
    }

    private func metric(_ value: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(
                    size: compact ? detailSize : (card == .streak ? streakSize : titleSize),
                    weight: compact ? .regular : (card == .streak ? .black : .bold),
                    design: Theme.fontDesign
                ))
                .foregroundStyle(compact ? Color.ink.opacity(0.68) : .ink)
                .fixedSize(horizontal: false, vertical: true)
            if let detail {
                Text(detail)
                    .font(.system(size: detailSize, design: Theme.fontDesign))
                    .foregroundStyle(Color.ink.opacity(0.58))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Кольцо цели недели: по части на тренировку, сделанные — акцентом.
struct SegmentedRing: View {
    let total: Int
    let filled: Int
    var lineWidth: CGFloat = 4

    var body: some View {
        let count = max(total, 1)
        // Зазор между частями — в долях окружности; у одной части зазора нет.
        let gap = count > 1 ? 0.035 : 0
        ZStack {
            ForEach(0..<count, id: \.self) { index in
                let start = Double(index) / Double(count) + gap / 2
                let end = Double(index + 1) / Double(count) - gap / 2
                Circle()
                    .trim(from: start, to: max(start, end))
                    .stroke(index < filled ? Theme.accent : Color.ink.opacity(0.24),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(lineWidth / 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Сделано \(min(filled, count)) из \(count)"))
    }
}

/// Клетка календаря серии.
private struct MonthDot: View {
    let date: Date?
    let today: Date
    let isDone: Bool
    let isTrainingDay: Bool
    var size: CGFloat = 11

    var body: some View {
        ZStack {
            if let date {
                if isDone {
                    Circle().fill(Theme.accent)
                } else if date < today {
                    Circle().fill(Color.ink.opacity(0.16))
                } else {
                    Circle().strokeBorder(
                        isTrainingDay ? Theme.accent : Color.ink.opacity(0.22),
                        lineWidth: 1.6
                    )
                }
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .bottom) {
            if date == today {
                Capsule()
                    .fill(Color.ink)
                    .frame(width: size > 11 ? 9 : 8, height: 2)
                    .offset(y: size > 11 ? 6 : 5)
            }
        }
    }
}

private struct SolidFlameShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: 0.54 * w, y: 0.02 * h))
        path.addCurve(
            to: CGPoint(x: 0.88 * w, y: 0.66 * h),
            control1: CGPoint(x: 0.76 * w, y: 0.24 * h),
            control2: CGPoint(x: 0.90 * w, y: 0.46 * h)
        )
        path.addCurve(
            to: CGPoint(x: 0.50 * w, y: 0.98 * h),
            control1: CGPoint(x: 0.88 * w, y: 0.86 * h),
            control2: CGPoint(x: 0.72 * w, y: 0.98 * h)
        )
        path.addCurve(
            to: CGPoint(x: 0.12 * w, y: 0.66 * h),
            control1: CGPoint(x: 0.28 * w, y: 0.98 * h),
            control2: CGPoint(x: 0.12 * w, y: 0.86 * h)
        )
        path.addCurve(
            to: CGPoint(x: 0.25 * w, y: 0.32 * h),
            control1: CGPoint(x: 0.12 * w, y: 0.50 * h),
            control2: CGPoint(x: 0.17 * w, y: 0.38 * h)
        )
        path.addCurve(
            to: CGPoint(x: 0.35 * w, y: 0.44 * h),
            control1: CGPoint(x: 0.28 * w, y: 0.36 * h),
            control2: CGPoint(x: 0.31 * w, y: 0.43 * h)
        )
        path.addCurve(
            to: CGPoint(x: 0.54 * w, y: 0.02 * h),
            control1: CGPoint(x: 0.42 * w, y: 0.28 * h),
            control2: CGPoint(x: 0.44 * w, y: 0.14 * h)
        )
        path.closeSubpath()
        return path
    }
}

private struct WorkoutStreakHeroCard: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let profile: ProgramProfile

    var body: some View {
        let weeks = profile.calendarStreak().weeks
        let calendar = WorkoutScheduler.trainingCalendar()
        let today = calendar.startOfDay(for: Date())
        let rows = StreakCalendarSheet.weeks(of: today, calendar: calendar)
        let done = Set(profile.completionLog.map { calendar.startOfDay(for: $0.date) })
        let weekdays = Set(profile.weekdays)

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("Серия активностей"))
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(.ink)
                Spacer()
                HStack(spacing: 4) {
                    Text(L("Этот месяц"))
                        .font(.system(size: 12.5, weight: .medium))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Color.ink.opacity(0.45))
            }

            HStack(alignment: .center, spacing: 12) {
                VStack(spacing: 4) {
                    ZStack {
                        SolidFlameShape()
                            .fill(weeks > 0 ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Color.ink.opacity(0.09)))
                            .frame(width: 48, height: 58)
                        Text("\(weeks)")
                            .font(.system(size: 22, weight: .black, design: Theme.fontDesign))
                            .monospacedDigit()
                            .foregroundStyle(weeks > 0 ? Color.white : Color.ink.opacity(0.35))
                            .contentTransition(.numericText())
                            .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: weeks)
                            .offset(y: 7)
                    }
                    Text(L(RuPlural.word(weeks, "неделя", "недели", "недель")))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(weeks > 0 ? .ink : Color.ink.opacity(0.65))
                }
                .frame(minWidth: 76)

                Spacer(minLength: 8)

                VStack(spacing: 5.5) {
                    ForEach(rows, id: \.self) { row in
                        HStack(spacing: 6) {
                            ForEach(row, id: \.self) { day in
                                MonthDot(
                                    date: calendar.isDate(day, equalTo: today, toGranularity: .month) ? day : nil,
                                    today: today,
                                    isDone: done.contains(day),
                                    isTrainingDay: weekdays.contains(calendar.component(.weekday, from: day)),
                                    size: 11
                                )
                            }
                        }
                    }
                }
            }

            if weeks == 0 {
                Text(L("Запиши тренировку, чтобы начать серию"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.ink.opacity(0.45))
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct WorkoutHubBentoTile: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let card: WorkoutHubCard
    let profile: ProgramProfile
    let schedule: WorkoutSchedule

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(L(card.title))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.38))
                    .accessibilityHidden(true)
            }

            tileGraphic
                .frame(height: 48, alignment: .leading)
                .padding(.top, 2)

            Spacer(minLength: 2)

            tileFooter
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder
    private var tileGraphic: some View {
        switch card {
        case .goal:
            let goal = profile.weekGoal()
            ZStack {
                SegmentedRing(total: goal.target, filled: goal.done, lineWidth: 4.5)
                Image(systemName: goal.done >= goal.target ? "checkmark" : "calendar")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(goal.done >= goal.target ? Theme.accent : Color.ink.opacity(0.75))
            }
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)
        case .program:
            tileBadge("square.3.layers.3d")
        case .templates:
            tileBadge("list.bullet.rectangle")
        case .exercises:
            tileBadge("dumbbell")
        case .todayPlan, .bodyMap, .steps, .streak:
            EmptyView()
        }
    }

    private func tileBadge(_ symbol: String) -> some View {
        Circle()
            .fill(Color.ink.opacity(0.08))
            .frame(width: 44, height: 44)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.8))
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var tileFooter: some View {
        switch card {
        case .goal:
            let goal = profile.weekGoal()
            VStack(alignment: .leading, spacing: 2) {
                Text(L("На этой неделе"))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                Text(L("\(goal.done) из \(goal.target) \(RuPlural.word(goal.target, "тренировки", "тренировок", "тренировок"))"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.ink.opacity(0.55))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: goal.done)
            }
        case .program:
            VStack(alignment: .leading, spacing: 2) {
                Text(L(profile.programKind.rawValue))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                Text(schedule.focus.map { L("Неделя \($0.week)") } ?? L("План тренировок"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.ink.opacity(0.55))
                    .lineLimit(1)
            }
        case .templates:
            let templates = profile.workoutTemplates
            VStack(alignment: .leading, spacing: 2) {
                Text(L("\(templates.count) \(RuPlural.word(templates.count, "шаблон", "шаблона", "шаблонов"))"))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.ink)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: templates.count)
                    .lineLimit(1)
                Text(templates.max(by: { $0.createdAt < $1.createdAt })?.name ?? L("Свои и каталог"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.ink.opacity(0.55))
                    .lineLimit(1)
            }
        case .exercises:
            let count = profile.exerciseLibrary.count
            VStack(alignment: .leading, spacing: 2) {
                Text(L("\(count) \(RuPlural.word(count, "упражнение", "упражнения", "упражнений"))"))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.ink)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: count)
                    .lineLimit(1)
                Text(L("Техника и мышцы"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.ink.opacity(0.55))
                    .lineLimit(1)
            }
        case .todayPlan, .bodyMap, .steps, .streak:
            EmptyView()
        }
    }
}

private struct HubCardDropDelegate: DropDelegate {
    let item: WorkoutHubCard
    @Binding var dragging: WorkoutHubCard?
    let move: (WorkoutHubCard, WorkoutHubCard) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        dragging != nil
    }

    func dropEntered(info: DropInfo) {
        guard let source = dragging, source != item else { return }
        move(source, item)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

private struct HubDropFallbackDelegate: DropDelegate {
    @Binding var dragging: WorkoutHubCard?

    func validateDrop(info: DropInfo) -> Bool {
        dragging != nil
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}
