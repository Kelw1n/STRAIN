import SwiftUI

@Observable
private final class WorkoutNumberNavigation {
    struct Request: Equatable { let id = UUID(); let field: String }
    var order: [String] = []
    var active: String?
    var request: Request?

    func canMove(_ delta: Int) -> Bool {
        guard let active, let index = order.firstIndex(of: active) else { return false }
        return order.indices.contains(index + delta)
    }
    func move(_ delta: Int) {
        guard let active, let index = order.firstIndex(of: active), order.indices.contains(index + delta) else { return }
        let next = order[index + delta]
        self.active = next
        request = Request(field: next)
    }
}

private struct FocusedWorkoutField {
    let exerciseIndex: Int
    let setIndex: Int
    let isWeight: Bool
}

private struct FocusedPlateTarget: Identifiable {
    let id = UUID()
    let exerciseIndex: Int
    let setIndex: Int
    let exerciseName: String
    let initialWeight: Double
}

// MARK: - Экран активной тренировки

struct ActiveWorkoutSessionView: View {
    @Environment(RestTimer.self) private var restTimer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var profile: ProgramProfile
    let workout: ScheduledWorkout

    @Bindable var sessionManager = WorkoutSessionManager.shared
    @Namespace private var artZoom
    @State private var reorder = ExerciseReorder()
    @State private var addingExercises = false
    @State private var confirmingFinish = false
    @State private var editingNumbers = false
    @State private var sessionMenuOpen = false
    @State private var timerPicker = false
    @State private var stopwatchOpen = false
    @State private var numberNavigation = WorkoutNumberNavigation()
    @State private var plateTarget: FocusedPlateTarget?
    @State private var plateConfigVersion = 0
    @State private var collapsedExerciseIDs: Set<String> = []
    @State private var cheerQueue: [SocialLiveCheer] = []
    @State private var currentCheer: SocialLiveCheer?
    @AppStorage("hint_active_workout_v1") private var hidWorkoutHint = false

    private var focusedField: FocusedWorkoutField? {
        guard let active = numberNavigation.active else { return nil }
        let isWeight: Bool
        let rawID: String
        if active.hasSuffix("-weight") {
            isWeight = true
            rawID = String(active.dropLast("-weight".count))
        } else if active.hasSuffix("-reps") {
            isWeight = false
            rawID = String(active.dropLast("-reps".count))
        } else {
            return nil
        }
        guard let uuid = UUID(uuidString: rawID) else { return nil }
        for (exIdx, ex) in sessionManager.exercises.enumerated() {
            if let sIdx = ex.sets.firstIndex(where: { $0.id == uuid }) {
                return FocusedWorkoutField(exerciseIndex: exIdx, setIndex: sIdx, isWeight: isWeight)
            }
        }
        return nil
    }

    private var numberFieldIDs: [String] {
        sessionManager.exercises
            .filter { !collapsedExerciseIDs.contains($0.id) }
            .flatMap { exercise in
                exercise.sets.flatMap { ["\($0.id)-weight", "\($0.id)-reps"] }
            }
    }

    /// Своя тренировка вне программы — в неё можно добавлять упражнения по ходу.
    private var isFree: Bool { workout.week == ProgramProfile.freeWeek }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 16) {
                            if !hidWorkoutHint {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "info.circle.fill")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(Theme.accent)
                                        .padding(.top, 1)
                                    Text(L("↓ сверху сворачивает тренировку без потери прогресса · ⇄ заменяет занятый тренажёр · … — суперсеты и заметки"))
                                        .font(.strain(size: 12.5, weight: .medium))
                                        .foregroundStyle(Color.ink.opacity(0.78))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Button {
                                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { hidWorkoutHint = true }
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(Color.ink.opacity(0.5))
                                            .frame(width: 26, height: 26)
                                            .contentShape(Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(L("Скрыть подсказку"))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(Color.tone(0.11), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                            // Совместная тренировка: что сейчас делает напарник.
                            PartnerStrip()
                            if sessionManager.isStale() {
                                HStack(spacing: 10) {
                                    Image(systemName: "clock.arrow.circlepath")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Theme.accent)
                                    Text(L("Прошло больше 2 часов с последнего подхода"))
                                        .font(.strain(size: 13, weight: .semibold))
                                        .foregroundStyle(.ink)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Button(L("Завершить")) { handleFinishTapped() }
                                        .font(.strain(size: 13, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(Theme.accent))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(Color.ink.opacity(0.06))
                                )
                            }
                            exerciseList
                            if isFree && !reorder.isActive { addExerciseButton }
                        }
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                            .padding(.bottom, restTimer.isRunning && !editingNumbers ? 88 : 24)
                    }
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.immediately)
                    // Пока упражнение тащат, лента не должна уезжать из-под пальца.
                    .scrollDisabled(reorder.isActive)
                    .onChange(of: reorder.draggingID) { _, id in
                        guard let id else { return }
                        withAnimation(Motion.sheet) { proxy.scrollTo(id, anchor: .center) }
                    }
                    .onChange(of: numberNavigation.active) { _, field in
                        guard let field else { return }
                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { proxy.scrollTo(field, anchor: .center) }
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) { sessionHeader }
                .background(Color.canvas.ignoresSafeArea())

                // Карточка отдыха в стиле REBRN
                if restTimer.isRunning && !editingNumbers {
                    RebrnRestTimerCard()
                        .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.96, anchor: .bottom)))
                }

                if sessionManager.showingZeroSetsAlert {
                    zeroSetsAlertOverlay
                        .transition(.opacity)
                }
            }
            .overlay {
                if confirmingFinish {
                    FinishWorkoutPrompt(
                        cancel: { confirmingFinish = false },
                        proceed: {
                            guard confirmingFinish else { return }
                            confirmingFinish = false
                            sessionManager.showingSummary = true
                        }
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .animation(Motion.maybe(Motion.sheet, reduce: reduceMotion), value: confirmingFinish)
            .overlay(alignment: .top) {
                ZStack(alignment: .top) {
                    if !confirmingFinish && !sessionManager.showingZeroSetsAlert {
                        recordBanner
                        cheerBanner
                    }
                }
                .padding(.top, 56)
            }
            .animation(Motion.maybe(Motion.sheet, reduce: reduceMotion), value: restTimer.isRunning && !editingNumbers)
            .animation(Motion.maybe(Motion.sheet, reduce: reduceMotion), value: sessionManager.showingZeroSetsAlert)
            .strainMenu($sessionMenuOpen) { sessionMenu }
            .toolbar(.hidden, for: .navigationBar)
            .toolbar { toolbar }
            .sheet(isPresented: $stopwatchOpen) {
                stopwatchPanel.presentationDetents([.height(280), .medium])
            }
            .onPreferenceChange(WorkoutNumberFocusKey.self) { editingNumbers = $0 }
            .edgeBackSheet(isPresented: $sessionManager.showingSummary, allowsCenter: false) {
                WorkoutCompletionSummaryView(profile: profile, workout: workout)
            }
            .edgeBackSheet(isPresented: $sessionManager.showingNoteSheet) {
                workoutNoteSheet
            }
            .zoomScreen(item: $sessionManager.artTarget, sourceID: \.sourceID, in: artZoom) { target in
                ExerciseDetailView(profile: profile, exercise: ExerciseLibrary.detail(target.name, custom: profile.customExercises))
            }
            .zoomScreen(item: $sessionManager.swapTarget, sourceID: { "swap-\($0.id)" }, in: artZoom) { target in
                ExerciseSwapSheet(profile: profile, workout: workout, index: target.index)
            }
            .zoomScreen(isPresented: $addingExercises, sourceID: "addExercise", in: artZoom) {
                ExerciseLibraryView(profile: profile, onPick: { items in
                    sessionManager.addExercises(items, profile: profile)
                }, pickTitle: "Добавить")
            }
            .sheet(item: $plateTarget, onDismiss: { plateConfigVersion += 1 }) { target in
                PlateCalculatorSheet(
                    initialWeight: target.initialWeight,
                    exerciseName: target.exerciseName
                ) { newWeight in
                    withAnimation(Motion.snappy) {
                        sessionManager.setWeight(newWeight, exIdx: target.exerciseIndex, sIdx: target.setIndex, profile: profile)
                    }
                }
            }
            .sheet(isPresented: Binding(
                get: { sessionManager.customRestTargetExerciseIndex != nil },
                set: { if !$0 { sessionManager.customRestTargetExerciseIndex = nil } }
            )) {
                if let index = sessionManager.customRestTargetExerciseIndex,
                   sessionManager.exercises.indices.contains(index) {
                    RestWheelSheet(initial: sessionManager.exercises[index].restSeconds) { seconds in
                        guard sessionManager.customRestTargetExerciseIndex == index else { return }
                        sessionManager.setRestDuration(seconds)
                    }
                }
            }
        }
        .environment(numberNavigation)
        .onDisappear { dismissNumberKeyboard() }
        .onChange(of: numberFieldIDs, initial: true) { _, fields in
            numberNavigation.order = fields
            if let active = numberNavigation.active, !fields.contains(active) {
                numberNavigation.active = nil
                dismissNumberKeyboard()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { notification in
            guard let field = notification.object as? UITextField,
                  field.keyboardType == .decimalPad || field.keyboardType == .numberPad else { return }
            DispatchQueue.main.async { [weak field] in
                if field?.isFirstResponder == true { field?.selectAll(nil) }
            }
        }
        .onChange(of: sessionManager.lastRecord == nil) { _, cleared in
            if cleared { popNextCheer() }
        }
        .task(id: SocialService.shared.token != nil) {
            guard SocialService.shared.token != nil else { return }
            while !Task.isCancelled {
                let incoming = await SocialService.shared.pollCheers()
                if !incoming.isEmpty {
                    let knownIDs = Set(cheerQueue.map(\.id) + (currentCheer.map { [$0.id] } ?? []))
                    for cheer in incoming where !knownIDs.contains(cheer.id) {
                        cheerQueue.append(cheer)
                    }
                    popNextCheer()
                }
                try? await Task.sleep(for: .seconds(12))
            }
        }
    }

    // MARK: - Лента упражнений

    private var liveProgressStrip: some View {
        let done = sessionManager.totalCompletedSets
        let total = max(sessionManager.totalSetsCount, 1)
        let fraction = min(1.0, max(0.0, Double(done) / Double(total)))
        let tonnage = sessionManager.totalTonnage
        return VStack(spacing: 6) {
            HStack {
                Text(L("\(done) из \(sessionManager.totalSetsCount) \(RuPlural.word(sessionManager.totalSetsCount, "подхода", "подходов", "подходов"))"))
                    .font(.strain(size: 12, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.65))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: done)
                Spacer()
                Text(tonnage > 0 ? WeightFormat.kilograms(tonnage) : L("0 кг"))
                    .font(.strain(size: 12, weight: .bold, design: Theme.fontDesign))
                    .foregroundStyle(tonnage > 0 ? Theme.accent : Color.ink.opacity(0.45))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: tonnage)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.ink.opacity(0.10))
                        .frame(height: 5)
                    Capsule()
                        .fill(Theme.accentGradient)
                        .frame(width: done > 0 ? max(8, geo.size.width * fraction) : 0, height: 5)
                        .animation(Motion.maybe(Motion.card, reduce: reduceMotion), value: done)
                }
            }
            .frame(height: 5)
        }
        .padding(.horizontal, 4)
    }

    /// Обычный `VStack`, не ленивый: при перестановке карточкам нужны настоящие
    /// места, а упражнений в тренировке — единицы.
    private var exerciseList: some View {
        VStack(spacing: reorder.isActive ? ExerciseReorder.spacing : 16) {
            ForEach(Array(sessionManager.exercises.enumerated()), id: \.element.id) { index, exercise in
                let dragged = reorder.draggingID == exercise.id
                ExerciseSessionCard(
                    exercise: exercise,
                    index: index,
                    count: sessionManager.exercises.count,
                    profile: profile,
                    compact: reorder.isActive,
                    lifted: dragged,
                    reorder: reorder,
                    artZoom: artZoom,
                    isCollapsed: Binding(
                        get: { collapsedExerciseIDs.contains(exercise.id) },
                        set: { collapsed in
                            if collapsed { collapsedExerciseIDs.insert(exercise.id) }
                            else { collapsedExerciseIDs.remove(exercise.id) }
                        }
                    )
                )
                .id(exercise.id)
                .offset(y: reorder.offset(for: exercise.id, index: index))
                .scaleEffect(dragged && !reduceMotion ? 1.03 : 1)
                // Тень только у карточки, которую тащат: прозрачная тень всё равно
                // размывалась бы на каждом кадре прокрутки.
                .shadow(color: .black.opacity(dragged ? 0.6 : 0), radius: dragged ? 18 : 0, y: dragged ? 10 : 0)
                .zIndex(dragged ? 1 : 0)
            }
        }
    }

    private var addExerciseButton: some View {
        Button { addingExercises = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 15, weight: .bold))
                Text(L("Добавить упражнение")).font(.strain(size: 15, weight: .bold))
            }
            .foregroundStyle(sessionManager.exercises.isEmpty ? Color.canvas : Color.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(sessionManager.exercises.isEmpty ? Theme.accent : Color.tone(0.14),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.pressable)
        .zoomSource("addExercise", in: artZoom, cornerRadius: 16)
    }

    // MARK: - Шапка

    @ViewBuilder private var sessionMenu: some View {
        StrainMenuRow(title: L10n.isEnglish ? "Timer" : "Таймер", symbol: "timer") {
            sessionMenuOpen = false
            timerPicker = true
        }
        StrainMenuRow(title: L10n.isEnglish ? "Stopwatch" : "Секундомер", symbol: "stopwatch") {
            sessionMenuOpen = false
            stopwatchOpen = true
        }
        StrainMenuRow(title: restTimer.isSoundEnabled
                      ? (L10n.isEnglish ? "Mute" : "Выключить звук")
                      : (L10n.isEnglish ? "Unmute" : "Включить звук"),
                      symbol: restTimer.isSoundEnabled ? "speaker.slash" : "speaker.wave.2") {
            sessionMenuOpen = false
            restTimer.isSoundEnabled.toggle()
        }
        StrainMenuRow(title: L("Заметка к тренировке"), symbol: "note.text") {
            sessionMenuOpen = false
            sessionManager.showingNoteSheet = true
        }
        Divider()
        StrainMenuRow(title: L("Отменить тренировку"), symbol: "trash", destructive: true) {
            sessionMenuOpen = false
            sessionManager.showingZeroSetsAlert = true
        }
    }

    private var sessionHeader: some View {
        HStack(spacing: 7) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                dismissNumberKeyboard()
                sessionManager.minimize()
            } label: {
                headerIcon("chevron.down")
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(L("Свернуть тренировку"))

            Button { stopwatchOpen = true } label: {
                SessionClock(size: 24)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            Button {
                dismissNumberKeyboard()
                sessionMenuOpen.toggle()
            } label: { headerIcon("ellipsis") }
            .buttonStyle(.pressableQuiet)
            .accessibilityLabel(L10n.isEnglish ? "Menu" : "Меню")
            .strainMenuSource()
            .sheet(isPresented: $timerPicker) {
                RestWheelSheet(initial: profile.defaultRestSeconds, manual: true) { seconds in
                    timerPicker = false
                    restTimer.start(TimeInterval(seconds))
                }
            }
            Button {
                if editingNumbers { dismissNumberKeyboard() } else { handleFinishTapped() }
            } label: {
                Text(editingNumbers ? L("Готово") : L("Завершить"))
                    .font(.strain(size: 15, weight: .bold))
                    .foregroundStyle(.canvas)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 15)
                    .frame(height: 38)
                    .background(Color.ink, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .frame(minHeight: 44)
            }
            .buttonStyle(.pressable)
            .layoutPriority(1)
        }
        .padding(.leading, 12)
        .padding(.trailing, 14)
        .padding(.vertical, 6)
        .background(Color.canvas)
    }

    private func headerIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.ink)
            .frame(width: 38, height: 38)
            .background(Color.ink.opacity(0.08), in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private var stopwatchPanel: some View {
        VStack(spacing: 18) {
            Text(L10n.isEnglish ? "Stopwatch" : "Секундомер")
                .font(.strain(size: 18, weight: .bold))
            TimelineView(.animation(minimumInterval: 0.1, paused: sessionManager.stopwatchStart == nil)) { tick in
                let elapsed = sessionManager.stopwatchBank + (sessionManager.stopwatchStart.map { max(0, tick.date.timeIntervalSince($0)) } ?? 0)
                Text(SessionClock.format(Int(elapsed)) + "." + String(Int(elapsed * 10) % 10))
                    .font(.strain(size: 40, weight: .bold))
                    .monospacedDigit()
            }
            HStack(spacing: 12) {
                Button {
                    Haptics.light(0.7)
                    sessionManager.stopwatchBank = 0
                    sessionManager.stopwatchStart = nil
                    sessionManager.writeNow()
                } label: {
                    Text(L10n.isEnglish ? "Reset" : "Сброс")
                        .font(.strain(size: 15, weight: .bold))
                        .foregroundStyle(.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color.tone(0.16), in: Capsule())
                }
                .buttonStyle(.pressableQuiet)
                Button {
                    Haptics.medium(0.85)
                    if let start = sessionManager.stopwatchStart {
                        sessionManager.stopwatchBank += max(0, Date().timeIntervalSince(start))
                        sessionManager.stopwatchStart = nil
                    } else { sessionManager.stopwatchStart = Date() }
                    sessionManager.writeNow()
                } label: {
                    Text(sessionManager.stopwatchStart == nil ? (L10n.isEnglish ? "Start" : "Старт") : (L10n.isEnglish ? "Pause" : "Пауза"))
                        .font(.strain(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.pressableQuiet)
            }
            liveProgressStrip
        }
        .padding(20)
        .foregroundStyle(.ink)
        .presentationDragIndicator(.visible)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .keyboard) {
            HStack(spacing: 7) {
                if let target = focusedField,
                   sessionManager.exercises.indices.contains(target.exerciseIndex),
                   sessionManager.exercises[target.exerciseIndex].sets.indices.contains(target.setIndex) {
                    let exercise = sessionManager.exercises[target.exerciseIndex]
                    let set = exercise.sets[target.setIndex]
                    if target.isWeight {
                        let step = profile.weightStep(for: exercise.prescription.name)
                        let _ = plateConfigVersion
                        let plateHint = PlateCalculator.compactPerSideHint(
                            weight: set.weight,
                            exerciseName: exercise.prescription.name,
                            bar: PlateCalculator.savedBarWeight,
                            available: Array(PlateCalculator.savedEnabledPlates),
                            custom: profile.customExercises
                        )
                        Button("−\(WeightFormat.plain(step))") {
                            Haptics.tick()
                            adjustFocusedWeight(target, delta: -step)
                        }
                        .font(.strain(size: 14, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(.ink)

                        Button("+\(WeightFormat.plain(step))") {
                            Haptics.tick()
                            adjustFocusedWeight(target, delta: step)
                        }
                        .font(.strain(size: 14, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(Theme.accent)

                        Button {
                            Haptics.soft(0.55)
                            dismissNumberKeyboard()
                            plateTarget = FocusedPlateTarget(
                                exerciseIndex: target.exerciseIndex,
                                setIndex: target.setIndex,
                                exerciseName: exercise.prescription.name,
                                initialWeight: max(0, set.weight)
                            )
                        } label: {
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 4) {
                                    Image(systemName: "circle.grid.cross")
                                    Text(plateHint ?? L("Блины")).monospacedDigit()
                                }
                                .fixedSize()
                                Image(systemName: "circle.grid.cross").frame(width: 26, height: 38)
                            }
                            .font(.strain(size: 12.5, weight: .semibold))
                            .foregroundStyle(.ink)
                        }
                        .accessibilityLabel(plateHint ?? L("Блины"))
                        .layoutPriority(-1)
                    } else {
                        Button("−1") {
                            Haptics.tick()
                            adjustFocusedReps(target, delta: -1)
                        }
                        .font(.strain(size: 14, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(.ink)

                        Button("+1") {
                            Haptics.tick()
                            adjustFocusedReps(target, delta: 1)
                        }
                        .font(.strain(size: 14, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(Theme.accent)
                    }
                }
                Spacer(minLength: 0)
                Button {
                    Haptics.tick()
                    numberNavigation.move(-1)
                } label: {
                    Image(systemName: "chevron.up").frame(width: 30, height: 38)
                }
                .disabled(!numberNavigation.canMove(-1))
                .accessibilityLabel(L("Предыдущее поле"))

                Button {
                    Haptics.tick()
                    numberNavigation.move(1)
                } label: {
                    Image(systemName: "chevron.down").frame(width: 30, height: 38)
                }
                .disabled(!numberNavigation.canMove(1))
                .accessibilityLabel(L("Следующее поле"))

                Button(L("Готово")) {
                    Haptics.soft(0.5)
                    dismissNumberKeyboard()
                }
                .fontWeight(.bold)
                .fixedSize()
                .layoutPriority(2)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.accent)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Плашка рекорда

    @ViewBuilder
    private var recordBanner: some View {
        if let record = sessionManager.lastRecord {
            HStack(spacing: 10) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.canvas)
                    .frame(width: 30, height: 30)
                    .background(Theme.accent, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("Новый рекорд"))
                        .font(.strain(size: 14, weight: .heavy, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                    let details = record.reps > 0
                        ? "\(record.exercise) · \(WeightFormat.kilogramsPrecise(record.weight)) × \(record.reps)"
                        : "\(record.exercise) · \(WeightFormat.kilogramsPrecise(record.weight))"
                    Text(details)
                        .font(.strain(size: 12, weight: .medium))
                        .foregroundStyle(.ink.opacity(0.65))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.tone(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.45), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.45), radius: 14, y: 6)
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .id(record.id)
            .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.9, anchor: .top)))
            .task(id: record.id) {
                try? await Task.sleep(for: .seconds(2.6))
                guard !Task.isCancelled else { return }
                withAnimation(Motion.sheet) {
                    if sessionManager.lastRecord?.id == record.id { sessionManager.lastRecord = nil }
                }
            }
            .onTapGesture {
                withAnimation(Motion.sheet) { sessionManager.lastRecord = nil }
            }
        }
    }

    private func popNextCheer() {
        guard currentCheer == nil, sessionManager.lastRecord == nil, !cheerQueue.isEmpty else { return }
        let next = cheerQueue.removeFirst()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(Motion.maybe(Motion.sheet, reduce: reduceMotion)) {
            currentCheer = next
        }
    }

    @ViewBuilder
    private var cheerBanner: some View {
        if sessionManager.lastRecord == nil, let cheer = currentCheer {
            let preset = cheer.presetValue
            HStack(spacing: 10) {
                Text(preset.emoji)
                    .font(.strain(size: 16))
                    .frame(width: 30, height: 30)
                    .background(Theme.success.opacity(0.2), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text("@\(cheer.sender.username)")
                        .font(.strain(size: 14, weight: .heavy, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                    Text(L(preset.title))
                        .font(.strain(size: 12, weight: .medium))
                        .foregroundStyle(.ink.opacity(0.7))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.tone(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.ink.opacity(0.16), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.45), radius: 14, y: 6)
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .id(cheer.id)
            .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.9, anchor: .top)))
            .task(id: cheer.id) {
                try? await Task.sleep(for: .seconds(3.2))
                guard !Task.isCancelled else { return }
                withAnimation(Motion.maybe(Motion.sheet, reduce: reduceMotion)) {
                    if currentCheer?.id == cheer.id { currentCheer = nil }
                }
                popNextCheer()
            }
            .onTapGesture {
                withAnimation(Motion.maybe(Motion.sheet, reduce: reduceMotion)) { currentCheer = nil }
                popNextCheer()
            }
        }
    }

    // MARK: - Окно «Ни одного подхода не отмечено» / Отмена тренировки

    private var zeroSetsAlertOverlay: some View {
        ZStack {
            Color.black.opacity(0.76)
                .ignoresSafeArea()
                .onTapGesture {
                    sessionManager.showingZeroSetsAlert = false
                }

            ZeroSetsAlertCard(
                isZeroSets: sessionManager.totalCompletedSets == 0,
                onConfirm: { sessionManager.discardWorkout(profile: profile) },
                onDismiss: { sessionManager.showingZeroSetsAlert = false }
            )
            .padding(.horizontal, 28)
        }
    }


    // MARK: - Заметка

    private var workoutNoteSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                TextEditor(text: $sessionManager.noteText)
                    .padding(12)
                    .background(Color.tone(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(.ink)

                Spacer()
            }
            .padding()
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Заметка к тренировке"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Готово")) {
                        sessionManager.showingNoteSheet = false
                    }
                    .font(.strain(.body, weight: .bold))
                }
            }
        }
    }

    // MARK: - Вспомогательная логика

    private func dismissNumberKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func adjustFocusedWeight(_ target: FocusedWorkoutField, delta: Double) {
        guard sessionManager.exercises.indices.contains(target.exerciseIndex),
              sessionManager.exercises[target.exerciseIndex].sets.indices.contains(target.setIndex) else { return }
        let current = sessionManager.exercises[target.exerciseIndex].sets[target.setIndex].weight
        let next = min(1000, max(0, ((current + delta) * 4).rounded() / 4))
        sessionManager.setWeight(next, exIdx: target.exerciseIndex, sIdx: target.setIndex, profile: profile)
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func adjustFocusedReps(_ target: FocusedWorkoutField, delta: Int) {
        guard sessionManager.exercises.indices.contains(target.exerciseIndex),
              sessionManager.exercises[target.exerciseIndex].sets.indices.contains(target.setIndex) else { return }
        let current = sessionManager.exercises[target.exerciseIndex].sets[target.setIndex].reps
        let next = min(999, max(0, current + delta))
        sessionManager.setReps(next, exIdx: target.exerciseIndex, sIdx: target.setIndex, profile: profile)
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func handleFinishTapped() {
        dismissNumberKeyboard()
        if sessionManager.totalCompletedSets == 0 {
            sessionManager.showingZeroSetsAlert = true
        } else {
            confirmingFinish = true
        }
    }
}

private struct FinishWorkoutPrompt: View {
    let cancel: () -> Void
    let proceed: () -> Void
    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea().onTapGesture(perform: cancel)
            VStack(spacing: 18) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Theme.accent)
                    .scaleEffect(1 + progress * 0.22)
                Text(L10n.isEnglish ? "Finish workout?" : "Завершить тренировку?")
                    .font(.strain(size: 20, weight: .bold))
                    .foregroundStyle(.ink)
                SlideToConfirmView(title: L("Завершить").uppercased(), finishing: true,
                                   onProgress: { progress = $0 }, onConfirm: proceed)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L("Завершить"))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { proceed() }
                Button(L("Отмена"), action: cancel)
                    .foregroundStyle(Color.ink.opacity(0.8))
            }
            .padding(22)
            .background(Color.tone(0.08), in: RoundedRectangle(cornerRadius: 26))
            .padding(.horizontal, 24)
            .accessibilityAddTraits(.isModal)
        }
    }
}

private struct ZeroSetsAlertCard: View {
    let isZeroSets: Bool
    let onConfirm: () -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var slideProgress: CGFloat = 0
    @State private var wasArmed = false
    @State private var trashBounce = 0
    @State private var appeared = false

    var body: some View {
        let armed = slideProgress >= 0.76
        let progressDouble = Double(slideProgress)
        let haloColor: Color = Theme.record.opacity(0.10 + 0.22 * progressDouble)
        let cardBorderColor: Color = slideProgress > 0.05
            ? Theme.record.opacity(0.15 + 0.45 * progressDouble)
            : Color.ink.opacity(0.1)
        VStack(spacing: 18) {
            // Живая иконка корзины: реагирует масштабом, наклоном и пульсом на движение ползунка
            ZStack {
                Circle()
                    .fill(haloColor)
                    .frame(width: 74, height: 74)
                    .scaleEffect(0.92 + 0.22 * slideProgress)
                Image(systemName: armed ? "trash.fill" : "trash")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(Theme.record)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: trashBounce)
                    .scaleEffect(1 + 0.22 * slideProgress)
                    .rotationEffect(.degrees(-12 * progressDouble))
            }
            .padding(.top, 4)
            .animation(Motion.maybe(Motion.bouncy, reduce: reduceMotion), value: armed)

            Text(isZeroSets ? L("Ни одного подхода не отмечено") : L("Отменить тренировку?"))
                .font(.strain(size: 20, weight: .bold))
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)

            Text(L("Тренировка удалится вместе с введёнными значениями и счётчиком времени."))
                .font(.strain(size: 14))
                .foregroundStyle(Color.ink.opacity(0.65))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 10)

            SlideToConfirmView(
                title: "УДАЛИТЬ",
                onProgress: { progress in
                    slideProgress = progress
                    let nowArmed = progress >= 0.76
                    if nowArmed && !wasArmed {
                        trashBounce += 1
                    }
                    wasArmed = nowArmed
                },
                onConfirm: onConfirm
            )
            .padding(.top, 6)

            Button(action: onDismiss) {
                Text(L("Вернуться к тренировке"))
                    .font(.strain(size: 15, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.85))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
        }
        .padding(24)
        .background(Color.tone(0.12), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(cardBorderColor, lineWidth: 1)
        )
        .scaleEffect(appeared || reduceMotion ? 1 : 0.90)
        .offset(y: appeared || reduceMotion ? 0 : 18)
        .opacity(appeared || reduceMotion ? 1 : 0)
        .onAppear {
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.76)) {
                    appeared = true
                }
                trashBounce += 1
            }
        }
    }
}

// MARK: - Перестановка упражнений

/// Перетаскивание упражнения пальцем.
///
/// Долгое нажатие на шапку сворачивает все карточки до строк одной высоты:
/// так место, куда встанет упражнение, считается делением, а не обмером
/// карточек разной высоты. Пока палец ведёт, массив не трогаем — соседи
/// расступаются смещением; на отпускании строка доезжает до места,
/// и только тогда порядок меняется без анимации — картинка при этом
/// не дёргается, потому что всё уже стоит там, где окажется.
@Observable
final class ExerciseReorder {
    static let rowHeight: CGFloat = 76
    static let spacing: CGFloat = 10
    private var step: CGFloat { Self.rowHeight + Self.spacing }

    private(set) var draggingID: String?
    private(set) var startIndex = 0
    private(set) var target = 0
    private(set) var translation: CGFloat = 0
    @ObservationIgnored private var sessionStart: Date?
    @ObservationIgnored private var ending = false

    var isActive: Bool { draggingID != nil }

    func begin(id: String, index: Int) {
        guard draggingID == nil, !ending else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        sessionStart = WorkoutSessionManager.shared.startDate
        withAnimation(Motion.sheet) {
            draggingID = id
            startIndex = index
            target = index
            translation = 0
        }
    }

    func update(translation value: CGFloat, count: Int) {
        guard draggingID != nil, !ending else { return }
        translation = value
        let next = min(max(startIndex + Int((value / step).rounded()), 0), max(count - 1, 0))
        if next != target {
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(Motion.reorder) { target = next }
        }
    }

    func end() {
        guard let dragged = draggingID, !ending else { return }
        ending = true
        let from = startIndex, to = target
        var finished = false
        let finish = {
            guard !finished else { return }
            finished = true
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                let manager = WorkoutSessionManager.shared
                if manager.startDate == self.sessionStart, manager.exercises.indices.contains(from),
                   manager.exercises[from].id == dragged {
                    manager.moveExercise(from: from, to: to)
                }
                self.startIndex = to
                self.target = to
                self.translation = 0
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(Motion.sheet) { self.draggingID = nil }
            self.ending = false
        }
        withAnimation(Motion.reorder) {
            translation = CGFloat(to - from) * step
        } completion: {
            finish()
        }
        // Конец анимации может не прийти — телефон заблокировали, экран свернули.
        // Тогда доводим сами: иначе лента так и осталась бы без прокрутки.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { finish() }
    }

    /// Смещение карточки: схваченная едет за пальцем, соседи уступают место.
    func offset(for id: String, index: Int) -> CGFloat {
        guard let draggingID else { return 0 }
        if id == draggingID { return translation }
        if startIndex < target, index > startIndex, index <= target { return -step }
        if target < startIndex, index >= target, index < startIndex { return step }
        return 0
    }
}

// MARK: - Карточка упражнения

/// Карточка отдельным вью со значениями на входе: SwiftUI перерисует только ту,
/// чьё упражнение изменилось, а не все сразу на каждую введённую цифру.
private struct ExerciseSessionCard: View {
    let exercise: ActiveExerciseState
    let index: Int
    let count: Int
    let profile: ProgramProfile
    let compact: Bool
    let lifted: Bool
    let reorder: ExerciseReorder
    let artZoom: Namespace.ID
    @Binding var isCollapsed: Bool

    @Environment(WorkoutNumberNavigation.self) private var numberNavigation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var holding = false
    /// Только что добавленный подход: его номер пару секунд пульсирует, а под
    /// кнопкой — подсказка, как убрать лишний (первые три раза).
    @State private var grouping = false
    @State private var editingExerciseNote = false
    @State private var showingRule = false
    private var ruleLift: String? {
        guard profile.programKind == .custom, let workout = manager.activeWorkout,
              workout.week != ProgramProfile.freeWeek else { return nil }
        return PersonalRule.liftID(exercise.prescription.name)
    }
    @State private var exerciseNoteDraft = ""
    @State private var showingPlateCalculator = false
    @State private var plateCalcWeight: Double = 60
    @State private var showingQuickHistory = false
    @State private var adviceFailed = false
    @State private var warmUpSaveFailed = false
    @State private var justAdded: UUID?
    @State private var showsDeleteHint = false
    @State private var prFlash = false
    @AppStorage("hint.deleteSet") private var deleteHintsShown = 0

    @AppStorage(WarmUp.settingKey) private var warmUpEnabled = true

    private var manager: WorkoutSessionManager { .shared }
    private var doneCount: Int { exercise.sets.filter(\.isDone).count }
    private var recordCount: Int { exercise.sets.filter { $0.isDone && $0.isRecord }.count }
    private var allSetsDone: Bool { !exercise.sets.isEmpty && doneCount == exercise.sets.count }
    private var isDoneCollapsed: Bool { !compact && allSetsDone && isCollapsed }
    private var bestSetSummary: String {
        let done = exercise.sets.filter(\.isDone)
        let best = done.max { lhs, rhs in
            if lhs.weight != rhs.weight { return lhs.weight < rhs.weight }
            return lhs.reps < rhs.reps
        }
        if let best {
            if best.weight > 0 {
                return "\(doneCount)/\(exercise.sets.count) · \(WeightFormat.kilogramsPrecise(best.weight)) × \(best.reps)"
            }
            if best.reps > 0 {
                return "\(doneCount)/\(exercise.sets.count) · \(best.reps)"
            }
        }
        return "\(doneCount)/\(exercise.sets.count)"
    }
    private var workoutIsCompleted: Bool {
        guard let workout = manager.activeWorkout else { return true }
        return profile.isCompleted(week: workout.week, day: workout.day.number)
    }
    private func adviceCard(_ advice: LoadAdvice) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Прогрессия · только сегодня", systemImage: "chart.line.uptrend.xyaxis").font(.strain(.caption, weight: .bold)).foregroundStyle(Theme.accent)
            Text(verbatim: "\(BetaFormat.number(advice.base)) → \(BetaFormat.number(advice.proposed)) кг")
                .font(.strain(.title2, weight: .bold)).monospacedDigit()
            Text(verbatim: "Три тренировки с выполненными подходами." + (advice.easing ? " По твоим оценкам тренировки стали легче." : ""))
                .font(.strain(.footnote)).foregroundStyle(.secondary)
            Button {
                adviceFailed = !manager.toggleAdvice(id: exercise.id, expected: advice, profile: profile)
            } label: {
                Text(verbatim: advice.accepted ? "Отменить прибавку" : "Применить ко всем подходам")
                    .font(.strain(.subheadline, weight: .bold)).frame(maxWidth: .infinity, minHeight: 46)
                    .background(Theme.accent.opacity(0.18), in: Capsule()).contentShape(Rectangle())
            }.buttonStyle(.pressable)
        }
        .padding(12).background(Theme.accent.opacity(0.075), in: RoundedRectangle(cornerRadius: 16))
        .alert("Не удалось применить вес. Проверь подходы.", isPresented: $adviceFailed) { Button("OK") {} }
    }

    private var groupLabel: String {
        let groups = manager.exercises.compactMap { $0.prescription.supersetID }.reduce(into: [String]()) { groups, id in
            if !groups.contains(id) { groups.append(id) }
        }
        let number = groups.firstIndex(of: exercise.prescription.supersetID ?? "").map { $0 + 1 } ?? 1
        return "Суперсет \(number)"
    }
    var body: some View {
        let warmUp = exercise.warmUpSteps
        Group {
            if isDoneCollapsed {
                collapsedDoneRow
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    if !compact, let advice = exercise.visibleAdvice {
                        adviceCard(advice)
                    }
                    // Разминка — пока не сделан первый рабочий подход.
                    if !compact, warmUpEnabled, doneCount == 0, !warmUp.isEmpty {
                        WarmUpRow(steps: warmUp, done: exercise.completedWarmUp ?? []) { step in
                            warmUpSaveFailed = !manager.toggleWarmUp(step, exerciseID: exercise.id)
                        }
                        .alert(L("Не удалось сохранить файл"), isPresented: $warmUpSaveFailed) { Button(L("OK")) {} }
                        .transition(.opacity)
                    }
                    if !compact {
                        setsTable
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    }
                }
            }
        }
        .padding(compact ? 12 : (isDoneCollapsed ? 14 : 16))
        .frame(height: compact ? ExerciseReorder.rowHeight : nil, alignment: .top)
        .background(Color.tone(lifted ? 0.12 : 0.086), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            if prFlash {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Theme.warning, Theme.accent, Theme.warning],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
            } else {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(
                        lifted ? Theme.accent.opacity(0.7) : Color.clear,
                        lineWidth: lifted ? 1.5 : 0
                    )
            }
        }
        .shadow(color: prFlash ? Theme.accent.opacity(0.45) : .clear, radius: prFlash ? 14 : 0)
        .edgeBackSheet(isPresented: $grouping) {
            SupersetSelectionView(profile: profile, initialID: exercise.id)
        }
        .alert(L("Заметка к упражнению"), isPresented: $editingExerciseNote) {
            TextField(L("Хват, высота сиденья, нюансы"), text: $exerciseNoteDraft)
            Button(L("Сохранить")) {
                profile.setExerciseNote(exerciseNoteDraft, for: exercise.prescription.name)
            }
            Button(L("Отмена"), role: .cancel) {}
        } message: {
            Text(exercise.prescription.name)
        }
        .sheet(isPresented: $showingRule) {
            if let lift = ruleLift {
                PersonalRuleEditor(name: exercise.prescription.name, lift: lift, existing: profile.personalRule(for: lift),
                                   editable: manager.canChangeRule(lift, profile: profile), activeProfile: profile) { rule in
                    manager.changeRule(rule, lift: lift, profile: profile)
                }
            }
        }
        .sheet(isPresented: $showingPlateCalculator) {
            PlateCalculatorSheet(
                initialWeight: plateCalcWeight,
                exerciseName: exercise.prescription.name
            ) { newWeight in
                let targetIdx = exercise.sets.firstIndex(where: { !$0.isDone }) ?? max(0, exercise.sets.count - 1)
                withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                    manager.setWeight(newWeight, exIdx: index, sIdx: targetIdx, profile: profile)
                }
            }
        }
        .sheet(isPresented: $showingQuickHistory) {
            QuickExerciseHistorySheet(profile: profile, exerciseName: exercise.prescription.name)
        }
        .onAppear {
            if allSetsDone { isCollapsed = true }
        }
        .task(id: allSetsDone) {
            if allSetsDone {
                try? await Task.sleep(for: .milliseconds(420))
                guard !Task.isCancelled && allSetsDone else { return }
                if let active = numberNavigation.active,
                   let uuid = UUID(uuidString: active.replacingOccurrences(of: "-weight", with: "").replacingOccurrences(of: "-reps", with: "")),
                   exercise.sets.contains(where: { $0.id == uuid }) {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                withAnimation(Motion.maybe(Motion.card, reduce: reduceMotion)) { isCollapsed = true }
            } else {
                withAnimation(Motion.maybe(Motion.card, reduce: reduceMotion)) { isCollapsed = false }
            }
        }
        .onChange(of: recordCount) { oldCount, newCount in
            guard newCount > oldCount else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { prFlash = true }
        }
        .task(id: prFlash) {
            guard prFlash else { return }
            try? await Task.sleep(for: .milliseconds(1100))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.maybe(.easeOut(duration: 0.45), reduce: reduceMotion)) { prFlash = false }
        }
        .onChange(of: holding) { _, isHolding in
            // Жест отменила система (звонок, уведомление) — onEnded не придёт.
            if !isHolding { reorder.end() }
        }
        .onChange(of: allSetsDone) { wasDone, nowDone in
            if !wasDone && nowDone {
                Haptics.success()
            }
        }
    }

    private func artButton(size: CGFloat) -> some View {
        Button {
            manager.artTarget = ExerciseArtTarget(name: exercise.prescription.name, sourceID: exercise.id)
        } label: {
            ExerciseThumb(name: exercise.prescription.name, size: size)
                .zoomSource(exercise.id, in: artZoom, cornerRadius: size * 0.25)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(L("Техника") + ", " + exercise.prescription.name)
    }

    private var collapsedDoneRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.success)

            artButton(size: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.prescription.name)
                    .font(.strain(size: 16, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.9))
                    .lineLimit(1)
                    .onTapGesture { manager.artTarget = ExerciseArtTarget(name: exercise.prescription.name, sourceID: exercise.id) }
                    .accessibilityAddTraits(.isButton)
                Text(bestSetSummary)
                    .font(.strain(size: 13, weight: .medium, design: Theme.fontDesign))
                    .foregroundStyle(Color.ink.opacity(0.55))
                    .monospacedDigit()
            }

            Spacer(minLength: 4)

            Image(systemName: "chevron.down")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.4))
        }
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.light(0.65)
            withAnimation(Motion.maybe(Motion.card, reduce: reduceMotion)) { isCollapsed = false }
        }
        .reorderHold(fallback: reorderGesture) {
            if !reorder.isActive { reorder.begin(id: exercise.id, index: index) }
        } onChange: { dy in
            reorder.update(translation: dy, count: count)
        } onEnd: {
            reorder.end()
        }
        .accessibilityAction(named: L("Развернуть")) {
            withAnimation(Motion.maybe(Motion.card, reduce: reduceMotion)) { isCollapsed = false }
        }
        .accessibilityHint(L("Нажмите, чтобы развернуть упражнение, или удерживайте, чтобы переставить"))
    }

    // MARK: Шапка

    private var header: some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(lifted ? 0.9 : 0.3))
                    .frame(width: 18)

                artButton(size: compact ? 48 : 52)

                VStack(alignment: .leading, spacing: 3) {
                    Text(exercise.prescription.name)
                        .font(.strain(size: 16, weight: .bold))
                        .foregroundStyle(.ink)
                        .lineLimit(compact ? 1 : 2)
                        .minimumScaleFactor(0.85)
                        .contentShape(Rectangle())
                        .onTapGesture { manager.artTarget = ExerciseArtTarget(name: exercise.prescription.name, sourceID: exercise.id) }
                        .accessibilityAddTraits(.isButton)
                    if let lift = ruleLift, let rule = profile.personalRule(for: lift) {
                        Button { showingRule = true } label: {
                            Text(verbatim: exercise.prescription.personal?.caption ?? (L(PersonalRule.title(rule.source)) + " · " + L(rule.completed.count >= rule.stages().count ? "Цикл завершён" : "Настроить")))
                                .font(.strain(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                                .multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.plain)
                    }
                    if exercise.prescription.supersetID != nil && !compact {
                        Label(groupLabel, systemImage: "link")
                            .font(.strain(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    if !compact {
                        // Отдых — под названием, как в REBRN: справа он отнимал место,
                        // и «Приседания» рвались посреди слова.
                        restChip
                            .transition(.opacity)
                        let stickyNote = profile.exerciseNote(for: exercise.prescription.name)
                        if !stickyNote.isEmpty {
                            Button {
                                exerciseNoteDraft = stickyNote
                                editingExerciseNote = true
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "note.text")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(stickyNote)
                                        .font(.strain(size: 12, weight: .medium))
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .foregroundStyle(Theme.accent.opacity(0.92))
                                .padding(.top, 2)
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                    if compact {
                        // После «из» — родительный падеж: «из 3 подходов», а не «из 3 подхода».
                        Text(L("\(doneCount) из \(exercise.sets.count) \(RuPlural.word(exercise.sets.count, "подхода", "подходов", "подходов"))"))
                            .font(.strain(size: 12, weight: .medium))
                            .foregroundStyle(Color.ink.opacity(0.45))
                            .transition(.opacity)
                    }
                }
                Spacer(minLength: 4)
            }
            .contentShape(Rectangle())
            .reorderHold(fallback: reorderGesture) {
                if !reorder.isActive { reorder.begin(id: exercise.id, index: index) }
            } onChange: { dy in
                reorder.update(translation: dy, count: count)
            } onEnd: {
                reorder.end()
            }
            .accessibilityElement(children: .contain)
            .accessibilityHint(L("Удерживайте, чтобы переставить"))
            .accessibilityActions {
                if index > 0 {
                    Button(L("Переместить выше")) { withAnimation(Motion.maybe(Motion.reorder, reduce: reduceMotion)) { manager.moveExercise(from: index, to: index - 1) } }
                }
                if index < count - 1 {
                    Button(L("Переместить ниже")) { withAnimation(Motion.maybe(Motion.reorder, reduce: reduceMotion)) { manager.moveExercise(from: index, to: index + 1) } }
                }
            }

            if !compact {
                HStack(spacing: 4) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showingQuickHistory = true
                    } label: {
                        Image(systemName: "chart.xyaxis.line")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.ink.opacity(0.65))
                            .frame(width: 32, height: 32)
                            .background(Color.tone(0.14), in: Circle())
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(L("История и рекорд упражнения"))
                    Button {
                        Haptics.light(0.65)
                        manager.swapTarget = .init(id: exercise.id, index: index)
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.ink.opacity(0.65))
                            .frame(width: 32, height: 32)
                            .background(Color.tone(0.14), in: Circle())
                            .zoomSource("swap-\(exercise.id)", in: artZoom, cornerRadius: 16)
                    }
                    .buttonStyle(.pressableQuiet)
                    .accessibilityLabel(L("Заменить упражнение"))
                    if allSetsDone {
                        Button {
                            Haptics.light(0.65)
                            withAnimation(Motion.maybe(Motion.card, reduce: reduceMotion)) { isCollapsed = true }
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Color.ink.opacity(0.5))
                                .frame(width: 30, height: 30)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.pressable)
                        .accessibilityLabel(L("Свернуть упражнение"))
                    }
                    menu
                }
                .transition(.opacity)
            }
        }
    }

    /// Удержание 0,3 с, потом ведение. Короткое касание и прокрутка проходят мимо.
    /// Жест SwiftUI — только для iOS 17; с iOS 18 то же делает жест UIKit.
    private var reorderGesture: some Gesture {
        LongPressGesture(minimumDuration: 0.3)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .updating($holding) { value, state, _ in
                if case .second(true, _) = value { state = true }
            }
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if !reorder.isActive { reorder.begin(id: exercise.id, index: index) }
                if let drag { reorder.update(translation: drag.translation.height, count: count) }
            }
            .onEnded { _ in reorder.end() }
    }

    private var restChip: some View {
        Button {
            manager.customRestTargetExerciseIndex = index
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "timer")
                    .font(.system(size: 12, weight: .bold))
                Text(String(format: "%02d:%02d", exercise.restSeconds / 60, exercise.restSeconds % 60))
                    .font(.strain(size: 13, weight: .bold, design: Theme.fontDesign))
                    .monospacedDigit()
            }
            .foregroundStyle(Color.ink.opacity(0.85))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
            .contentTransition(.numericText(value: Double(exercise.restSeconds)))
            .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: exercise.restSeconds)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(Self.restLabel(exercise.restSeconds))
    }

    /// «Отдых 2 минуты 30 секунд» — с согласованными словами и без «0 секунд».
    private static func restLabel(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let rest = seconds % 60
        var parts: [String] = []
        if minutes > 0 { parts.append("\(minutes) \(RuPlural.word(minutes, "минута", "минуты", "минут"))") }
        if rest > 0 || minutes == 0 { parts.append("\(rest) \(RuPlural.word(rest, "секунда", "секунды", "секунд"))") }
        return "Отдых " + parts.joined(separator: " ")
    }

    private var menu: some View {
        Menu {
            if manager.activeWorkout?.week != ProgramProfile.freeWeek && !workoutIsCompleted {
                if exercise.prescription.supersetID != nil || exercise.prescription.splitNames.count >= 2 {
                    Button {
                        withAnimation(Motion.maybe(Motion.reorder, reduce: reduceMotion)) { manager.splitSuperset(at: index, profile: profile) }
                    } label: {
                        Label(L("Разделить суперсет"), systemImage: "link.badge.plus")
                    }
                    .disabled(exercise.prescription.supersetID == nil && doneCount > 0)
                    if exercise.prescription.supersetID == nil && doneCount > 0 {
                        Text(L("Разделение доступно до выполнения подходов"))
                    }
                } else {
                    Button { grouping = true } label: {
                        Label(L("Объединить в суперсет"), systemImage: "link")
                    }
                }
            }
            Button {
                withAnimation(Motion.maybe(Motion.reorder, reduce: reduceMotion)) { manager.addSet(to: index, profile: profile) }
            } label: {
                Label(L("Добавить подход"), systemImage: "plus")
            }
            // Тренажёр занят — похожее упражнение с весом по истории.
            Button {
                manager.swapTarget = .init(id: exercise.id, index: index)
            } label: {
                Label(L("Заменить упражнение"), systemImage: "arrow.triangle.2.circlepath")
            }
            Button {
                manager.artTarget = ExerciseArtTarget(name: exercise.prescription.name, sourceID: exercise.id)
            } label: {
                Label(L("Техника"), systemImage: "info.circle")
            }
            Button {
                let active = exercise.sets.first(where: { !$0.isDone }) ?? exercise.sets.last
                plateCalcWeight = max(0, active?.weight ?? 60)
                showingPlateCalculator = true
            } label: {
                Label(L("Калькулятор блинов"), systemImage: "circle.grid.cross")
            }
            Button {
                exerciseNoteDraft = profile.exerciseNote(for: exercise.prescription.name)
                editingExerciseNote = true
            } label: {
                Label(L("Заметка к упражнению"), systemImage: "note.text")
            }
            if ruleLift != nil {
                Button { showingRule = true } label: {
                    Label(L("Программа нагрузки"), systemImage: "calendar.badge.clock")
                }
            }
            // Шаг прибавки этого движения: у кого есть блины 1,25 — 2,5 кг,
            // у кого нет — 5; на блоке бывает и 1 кг.
            Menu {
                Picker(L("Шаг прибавки"), selection: Binding(
                    get: { profile.weightStep(for: exercise.prescription.name) },
                    set: { step in
                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { manager.changeWeightStep(step, for: index, profile: profile) }
                    }
                )) {
                    ForEach(ProgramProfile.weightStepOptions, id: \.self) { option in
                        Text(ProgramProfile.weightStepTitle(option)).tag(option)
                    }
                }
            } label: {
                Label(L("Шаг прибавки: \(WeightFormat.kilogramsPrecise(profile.weightStep(for: exercise.prescription.name)))"), systemImage: "scalemass")
            }
            if index > 0 {
                Button {
                    withAnimation(Motion.maybe(Motion.reorder, reduce: reduceMotion)) { manager.moveExercise(from: index, to: index - 1) }
                } label: {
                    Label(L("Переместить выше"), systemImage: "arrow.up")
                }
            }
            if index < count - 1 {
                Button {
                    withAnimation(Motion.maybe(Motion.reorder, reduce: reduceMotion)) { manager.moveExercise(from: index, to: index + 1) }
                } label: {
                    Label(L("Переместить ниже"), systemImage: "arrow.down")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.ink.opacity(0.5))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
    }

    // MARK: Подходы

    private var setsTable: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                columnTitle("#").frame(width: 38)
                columnTitle("БЫЛО").frame(width: 62)
                // Поля ввода — в килограммах, как и вся арифметика программы.
                columnTitle("КГ").frame(maxWidth: .infinity)
                columnTitle("ПОВТ").frame(maxWidth: .infinity)
                Color.clear.frame(width: 40, height: 1)
            }

            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { sIdx, set in
                SetRowView(
                    set: set,
                    position: sIdx,
                    exerciseIndex: index,
                    isCurrent: !set.isDone && exercise.sets.prefix(sIdx).allSatisfy(\.isDone),
                    canDelete: exercise.sets.count > 1,
                    highlighted: set.id == justAdded,
                    profile: profile
                )
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .move(edge: .top)),
                    removal: .opacity.combined(with: .scale(scale: 0.9))
                ))
            }

            Button {
                withAnimation(Motion.maybe(Motion.reorder, reduce: reduceMotion)) { manager.addSet(to: index, profile: profile) }
                let added = manager.exercises.indices.contains(index) ? manager.exercises[index].sets.last?.id : nil
                withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                    justAdded = added
                    if deleteHintsShown < 3 {
                        showsDeleteHint = true
                        deleteHintsShown += 1
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                    Text(L("Добавить подход"))
                        .font(.strain(size: 14, weight: .semibold))
                }
                .foregroundStyle(Color.ink.opacity(0.85))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(Color.tone(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.pressable)
            .padding(.top, 4)

            if showsDeleteHint {
                Text(L("Лишний подход? Смахни его влево или нажми на номер"))
                    .font(.strain(size: 12, weight: .medium))
                    .foregroundStyle(Color.ink.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        // Через три секунды подсветка и подсказка гаснут сами.
        .task(id: justAdded) {
            guard justAdded != nil else { return }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                justAdded = nil
                showsDeleteHint = false
            }
        }
    }

    private func columnTitle(_ text: String) -> some View {
        Text(text)
            .font(.strain(size: 11, weight: .bold))
            .foregroundStyle(Color.ink.opacity(0.4))
    }
}

// MARK: - Строка подхода

private struct SetRowView: View {
    let set: ActiveSetState
    let position: Int
    let exerciseIndex: Int
    let isCurrent: Bool
    let canDelete: Bool
    var highlighted = false
    let profile: ProgramProfile

    @Environment(RestTimer.self) private var restTimer
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var manager: WorkoutSessionManager { .shared }

    /// Насколько строку смахнули влево (≤ 0) и ширина строки.
    @State private var swipe: CGFloat = 0
    @State private var rowWidth: CGFloat = 0
    /// Дотянули до порога: отпустишь — подход удалится.
    @State private var armed = false
    @State private var waveOffset: CGFloat = -1
    @State private var showWave = false
    @State private var prBurst: CGFloat = 0
    @State private var showPRBurst = false
    @State private var checkRipple: CGFloat = 0
    @State private var showCheckRipple = false
    @State private var burstTask: Task<Void, Never>?
    @State private var deleteTask: Task<Void, Never>?

    private var threshold: CGFloat { max(90, rowWidth * 0.38) }

    var body: some View {
        let isUpcoming = !set.isDone && !isCurrent
        rowContent
            .opacity(isUpcoming ? 0.78 : 1)
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        set.isDone
                            ? Color.clear
                            : (isCurrent ? Theme.accent.opacity(0.045) : Color.clear)
                    )
            }
            .overlay(alignment: .leading) {
                Capsule().fill(Theme.accent)
                    .frame(width: 3, height: 26)
                    .scaleEffect(y: isCurrent ? 1 : 0.01)
                    .opacity(isCurrent ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: isCurrent)
            .overlay {
                if showWave && rowWidth > 0 {
                    LinearGradient(
                        colors: [.clear, Theme.accent.opacity(0.28), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: max(80, rowWidth * 0.45))
                    .offset(x: waveOffset * rowWidth)
                    .allowsHitTesting(false)
                }
                if showPRBurst {
                    PRBurstView(progress: prBurst)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { rowWidth = proxy.size.width }
                        .onChange(of: proxy.size.width) { _, width in rowWidth = width }
                }
            }
            .offset(x: swipe)
            // Полоса стоит на месте, строка уезжает с неё влево.
            .background(alignment: .trailing) { deleteStrip }
            .rowSwipe(enabled: canDelete, fallback: swipeGesture, onChange: swipeChanged, onEnd: swipeEnded)
            .sensoryFeedback(.impact(weight: .medium), trigger: armed) { _, isArmed in isArmed }
            .onChange(of: set.isDone) { wasDone, isNowDone in
                guard !wasDone && isNowDone else { return }
                UIImpactFeedbackGenerator(style: set.isRecord ? .heavy : .medium).impactOccurred()
                guard !reduceMotion else { return }
                waveOffset = -1
                showWave = true
                checkRipple = 0
                showCheckRipple = true
                withAnimation(.easeOut(duration: 0.55)) { waveOffset = 1.2 }
                withAnimation(.easeOut(duration: 0.46)) { checkRipple = 1 }
                if set.isRecord {
                    prBurst = 0
                    showPRBurst = true
                    withAnimation(.easeOut(duration: 0.7)) { prBurst = 1 }
                }
                burstTask?.cancel()
                burstTask = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(720))
                    guard !Task.isCancelled else { return }
                    showWave = false
                    showPRBurst = false
                    showCheckRipple = false
                }
            }
            .onDisappear {
                burstTask?.cancel()
                burstTask = nil
                deleteTask?.cancel()
                deleteTask = nil
            }
            .accessibilityAction(named: "Удалить подход") {
                if canDelete { delete() }
            }
    }

    private var rowContent: some View {
        Group {
            if (rowWidth > 0 && rowWidth < 300) || dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 8) {
                    HStack(spacing: 12) { numberMenu; previousButton; Spacer(); checkButton }
                    HStack(spacing: 8) {
                        VStack { Text(L("Вес, кг")).font(.strain(.caption)).foregroundStyle(.secondary); weightInput }
                        VStack { Text(L("Повторы")).font(.strain(.caption)).foregroundStyle(.secondary); repsInput }
                    }
                }
            } else {
                HStack(spacing: 8) { numberMenu; previousButton; weightInput; repsInput; checkButton }
            }
        }
    }

    private var previousButton: some View {
        // Повторное нажатие во время открытия экрана не должно менять вес.
        Menu {
            Button(L("Как в прошлый раз")) {
                withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                    manager.applyPrevious(exIdx: exerciseIndex, sIdx: position, profile: profile)
                }
            }
        } label: {
            Text(set.previousText)
                .font(.strain(size: 12, weight: .medium, design: Theme.fontDesign))
                .foregroundStyle(Color.ink.opacity(set.previous == nil ? 0.25 : 0.45))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 62, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .disabled(set.previous == nil)
        .accessibilityLabel(set.previous == nil ? L("Прошлого раза нет") : L("Подставить прошлый раз: \(set.previousText)"))
    }

    private var weightInput: some View {
        SetNumberField(
            fieldID: "\(set.id)-weight",
            value: set.weight,
            isDecimal: true,
            isDone: set.isDone,
            isCurrent: isCurrent,
            accessibilityName: "Вес, подход \(position + 1)"
        ) { value in
            manager.setWeight(value, exIdx: exerciseIndex, sIdx: position, profile: profile)
        }
    }

    private var repsInput: some View {
        SetNumberField(
            fieldID: "\(set.id)-reps",
            value: Double(set.reps),
            isDecimal: false,
            isDone: set.isDone,
            isCurrent: isCurrent,
            accessibilityName: "Повторы, подход \(position + 1)"
        ) { value in
            manager.setReps(Int(value), exIdx: exerciseIndex, sIdx: position, profile: profile)
        }
    }

    // MARK: Смахнуть, чтобы удалить

    /// Красная полоса ровно на открытую часть, от правого края. Дотянул до
    /// порога — она наливается и «Удалить» чуть подрастает.
    private var deleteStrip: some View {
        let revealed: CGFloat = max(0, -swipe)
        let labelOpacity = Double(min(CGFloat(1), max(CGFloat(0), (revealed - 28) / 40)))
        return ZStack(alignment: .trailing) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.record.opacity(armed ? 1 : 0.78))
            HStack(spacing: 6) {
                Image(systemName: "trash.fill")
                    .font(.system(size: 14, weight: .bold))
                Text(L("Удалить"))
                    .font(.strain(size: 13, weight: .bold))
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(.white)
            .scaleEffect(armed ? 1.1 : 0.9)
            .opacity(labelOpacity)
            .padding(.trailing, 16)
        }
        .frame(width: revealed)
        .opacity(revealed > 0 ? 1 : 0)
        .animation(Motion.maybe(Motion.bouncy, reduce: reduceMotion), value: armed)
        .accessibilityHidden(true)
    }

    /// Только горизонтальное движение влево: вертикальное — это прокрутка.
    /// Жест SwiftUI — только для iOS 17; с iOS 18 то же делает жест UIKit.
    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 16, coordinateSpace: .local)
            .onChanged { value in
                let dx = value.translation.width
                let dy = value.translation.height
                guard swipe != 0 || (dx < 0 && abs(dx) > abs(dy) * 1.4) else { return }
                swipeChanged(dx)
            }
            .onEnded { _ in swipeEnded() }
    }

    private func swipeChanged(_ dx: CGFloat) {
        swipe = min(0, dx)
        let nowArmed = -swipe > threshold
        if nowArmed != armed {
            armed = nowArmed
            if nowArmed { Haptics.rigid(0.75) } else { Haptics.soft(0.35) }
        }
    }

    private func swipeEnded() {
        if armed {
            Haptics.warning()
            delete()
        } else {
            withAnimation(Motion.maybe(Motion.bouncy, reduce: reduceMotion)) { swipe = 0 }
        }
    }

    private func delete() {
        let id = set.id
        deleteTask?.cancel()
        if reduceMotion {
            guard manager.exercises.indices.contains(exerciseIndex),
                  let at = manager.exercises[exerciseIndex].sets.firstIndex(where: { $0.id == id }) else { return }
            manager.deleteSet(exIdx: exerciseIndex, sIdx: at, profile: profile)
            armed = false
            swipe = 0
            return
        }
        withAnimation(.easeIn(duration: 0.17)) { swipe = -max(rowWidth, 400) }
        deleteTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(170))
            guard !Task.isCancelled else { return }
            // По идентификатору: пока строка уезжала, номера могли сдвинуться.
            guard manager.exercises.indices.contains(exerciseIndex),
                  let at = manager.exercises[exerciseIndex].sets.firstIndex(where: { $0.id == id }) else { return }
            withAnimation(Motion.maybe(Motion.reorder, reduce: reduceMotion)) { manager.deleteSet(exIdx: exerciseIndex, sIdx: at, profile: profile) }
            // Если подход почему-то остался — строка возвращается на место.
            armed = false
            withAnimation(Motion.maybe(Motion.bouncy, reduce: reduceMotion)) { swipe = 0 }
        }
    }

    /// Номер подхода: оранжевая черта у текущего, кубок у рекорда.
    /// Нажатие — меню подхода. У только что добавленного — расходящееся кольцо.
    private var numberMenu: some View {
        Menu {
            if set.previous != nil {
                Button {
                    withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { manager.applyPrevious(exIdx: exerciseIndex, sIdx: position, profile: profile) }
                } label: {
                    Label(L("Как в прошлый раз"), systemImage: "arrow.uturn.backward")
                }
            }
            if canDelete {
                Button(role: .destructive) {
                    withAnimation(Motion.maybe(Motion.reorder, reduce: reduceMotion)) { manager.deleteSet(exIdx: exerciseIndex, sIdx: position, profile: profile) }
                } label: {
                    Label(L("Удалить подход"), systemImage: "trash")
                }
            }
        } label: {
            Text("\(position + 1)")
                .font(.strain(size: 15, weight: .bold, design: Theme.fontDesign))
                .monospacedDigit()
                .foregroundStyle(set.isRecord ? .canvas : (isCurrent ? Theme.accent : .ink))
                .frame(width: 34, height: 34)
                .background(numberFill, in: Circle())
                .overlay {
                    if isCurrent && !set.isRecord {
                        Circle()
                            .strokeBorder(Theme.accent.opacity(0.55), lineWidth: 1.2)
                            .allowsHitTesting(false)
                    }
                }
                .overlay {
                    if highlighted {
                        Circle()
                            .strokeBorder(Theme.accent, lineWidth: 2)
                            .phaseAnimator([false, true]) { ring, spread in
                                ring
                                    .scaleEffect(spread ? 1.4 : 1)
                                    .opacity(spread ? 0 : 1)
                            } animation: { spread in
                                spread ? Animation.easeOut(duration: 0.9) : Animation.linear(duration: 0.01)
                            }
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if set.isRecord {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Theme.accent)
                            .padding(3)
                            .background(Color.canvas, in: Circle())
                            .offset(x: 5, y: -5)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: 38, height: 44)
                .contentShape(Rectangle())
        }
        .animation(Motion.maybe(Motion.bouncy, reduce: reduceMotion), value: set.isRecord)
        .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: isCurrent)
        .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: highlighted)
        .accessibilityLabel(L("Подход \(position + 1)"))
    }

    private var numberFill: AnyShapeStyle {
        if set.isRecord { return AnyShapeStyle(Theme.accent) }
        if highlighted { return AnyShapeStyle(Theme.accent.opacity(0.35)) }
        if isCurrent { return AnyShapeStyle(Theme.accent.opacity(0.18)) }
        return AnyShapeStyle(Color.tone(0.15))
    }

    private var checkButton: some View {
        Button {
            // Без общей анимации: иначе вслед за галочкой анимировалось бы всё,
            // что меняет отметка, — профиль, графики, таймер. Галочка анимируется сама.
            manager.toggleSetDone(exIdx: exerciseIndex, sIdx: position, profile: profile, restTimer: restTimer)
        } label: {
            ZStack {
                if showCheckRipple {
                    Circle()
                        .strokeBorder(Theme.accent, lineWidth: 2)
                        .scaleEffect(0.85 + 0.9 * checkRipple)
                        .opacity(max(0, 0.7 * (1 - Double(checkRipple))))
                        .allowsHitTesting(false)
                }
                Circle()
                    .strokeBorder(isCurrent ? Theme.accent.opacity(0.85) : Color.ink.opacity(0.32), lineWidth: 2)
                    .opacity(set.isDone ? 0 : 1)
                Circle()
                    .fill(Theme.accent)
                    .scaleEffect(set.isDone ? 1 : 0.4)
                    .opacity(set.isDone ? 1 : 0)
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(.white)
                    .symbolEffect(.bounce, value: set.isDone)
                    .scaleEffect(set.isDone ? 1 : 0.4)
                    .opacity(set.isDone ? 1 : 0)
            }
            .animation(Motion.maybe(Motion.bouncy, reduce: reduceMotion), value: set.isDone)
            .frame(width: 30, height: 30)
            .frame(width: 40, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(set.isDone ? L("Подход \(position + 1) выполнен") : L("Отметить подход \(position + 1)"))
    }
}

// MARK: - Секундомер

/// Секундомер тренировки. Тикает сам по себе через `TimelineView` — остальной
/// экран раз в секунду не перерисовывается.
struct SessionClock: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var size: CGFloat = 26
    var color: Color = .ink

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let seconds = WorkoutSessionManager.shared.elapsed(at: context.date)
            Text(Self.format(seconds))
                .font(.strain(size: size, weight: .bold, design: Theme.fontDesign))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .monospacedDigit()
                .foregroundStyle(color)
                .contentTransition(.numericText(value: Double(seconds)))
                .animation(Motion.maybe(.easeOut(duration: 0.26), reduce: reduceMotion), value: seconds)
                .accessibilityLabel(L("Время тренировки \(Self.format(seconds))"))
        }
    }

    static func format(_ seconds: Int) -> String {
        let hours = seconds / 3600, mins = (seconds % 3600) / 60, secs = seconds % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, mins, secs) : String(format: "%02d:%02d", mins, secs)
    }
}

// MARK: - Свернутая панель активной тренировки

struct MinimizedWorkoutBar: View {
    @Environment(RestTimer.self) private var restTimer
    @Environment(\.workoutZoom) private var workoutZoom
    @Bindable var sessionManager = WorkoutSessionManager.shared
    @Bindable var profile: ProgramProfile
    var systemAccessory = false
    var isZoomAnchor = true

    var body: some View {
        if let workout = sessionManager.activeWorkout {
            Button {
                Haptics.medium(0.75)
                sessionManager.expand(from: .bar)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "dumbbell.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.ink)
                        .frame(width: 30, height: 30)
                        .background(Color.ink.opacity(0.08), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(workout.weekdayName.localizedCapitalized + " · " + workout.day.title)
                            .font(.strain(size: 13, weight: .semibold, design: Theme.fontDesign))
                            .foregroundStyle(.ink)
                            .lineLimit(1)

                        Text(L("\(sessionManager.totalCompletedSets) из \(sessionManager.totalSetsCount) \(RuPlural.word(sessionManager.totalSetsCount, "подхода", "подходов", "подходов"))"))
                            .font(.strain(size: 11, weight: .medium))
                            .foregroundStyle(Color.ink.opacity(0.55))
                            .contentTransition(.numericText())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 4)

                    HStack(spacing: 5) {
                        if restTimer.isRunning {
                            Text(L("Отдых"))
                                .font(.strain(size: 11, weight: .bold))
                            Text(restTimer.remainingText)
                                .font(.strain(size: 13, weight: .bold))
                                .monospacedDigit()
                        } else {
                            Image(systemName: "timer")
                                .font(.system(size: 11, weight: .semibold))
                            SessionClock(size: 13, color: Theme.accent)
                        }
                    }
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.accent.opacity(0.15), in: Capsule())
                    .fixedSize(horizontal: true, vertical: false)

                    Image(systemName: "chevron.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.7))
                        .padding(6)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, systemAccessory ? 6 : 10)
                // Нажимается вся плашка: под стеклом iOS 26 нет залитого фона, и без
                // формы касания срабатывали только буквы — стрелка справа «не жалась».
                .contentShape(Capsule(style: .continuous))
                .background {
                    if !systemAccessory && !GlassPreference.isSupported { materialBackground }
                }
                // На iOS 26 — то же жидкое стекло, что у панели вкладок под ней;
                // затемнение сильнее обычного: на плашке две строки мелкого текста.
                .chatGlass(Capsule(style: .continuous), enabled: !systemAccessory && GlassPreference.isSupported, dimming: 0.42)
            }
            .buttonStyle(.pressableQuiet)
            .workoutCapsuleZoomSource(.bar, in: (!systemAccessory && isZoomAnchor) ? workoutZoom : nil)
            .padding(.horizontal, systemAccessory ? 0 : 14)
        }
    }

    /// До iOS 26 — тёмное матовое стекло с бликом по кромке.
    private var materialBackground: some View {
        Capsule(style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay {
                Capsule(style: .continuous)
                    .fill(Color.tone(0.10).opacity(0.88))
            }
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.ink.opacity(0.28), Color.ink.opacity(0.06)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            }
            .shadow(color: Color.black.opacity(0.55), radius: 12, y: 4)
    }
}

// MARK: - Разминка

/// Разминочные подходы перед рабочими: «20×10 · 40×5 · 60×3». Нажатие отмечает
/// подход — только для себя: в записи тренировки, объём и рекорды разминка не идёт.
private struct WarmUpRow: View {
    let steps: [WarmUp.Step]
    let done: Set<WarmUp.Step>
    let onToggle: (WarmUp.Step) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Разминка"))
                .font(.strain(size: 12, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.45))
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(steps, id: \.self) { step in
                        chip(step)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .accessibilityElement(children: .contain)
    }

    private func chip(_ step: WarmUp.Step) -> some View {
        let isDone = done.contains(step)
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(Motion.snappy) {
                onToggle(step)
            }
        } label: {
            HStack(spacing: 4) {
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .heavy))
                }
                Text("\(WeightFormat.plain(step.weight))×\(step.reps)")
                    .font(.strain(size: 12.5, weight: .semibold, design: Theme.fontDesign))
                    .monospacedDigit()
            }
            .foregroundStyle(isDone ? Theme.accent : Color.ink.opacity(0.62))
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(isDone ? Theme.accent.opacity(0.16) : Color.ink.opacity(0.05), in: Capsule())
            .overlay(Capsule().strokeBorder(isDone ? Theme.accent.opacity(0.35) : Color.ink.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(L("Разминка \(WeightFormat.plain(step.weight)) килограммов на \(step.reps)"))
        .accessibilityAddTraits(isDone ? .isSelected : [])
    }
}

// MARK: - Поле веса / повторов

/// Ячейка подхода с вводом с клавиатуры.
///
/// Текст живёт в своём состоянии, а не вычисляется из модели: иначе стёртое
/// поле сразу заполнялось бы старым числом и вписать новое было нельзя.
/// В модель уходит каждое число, которое удалось разобрать.
private struct SetNumberField: View {
    @Environment(WorkoutNumberNavigation.self) private var navigation
    let fieldID: String
    let value: Double
    let isDecimal: Bool
    let isDone: Bool
    var isCurrent: Bool = false
    let accessibilityName: String
    let onCommit: (Double) -> Void

    @State private var text = ""
    @FocusState private var focused: Bool

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }

    var body: some View {
        TextField("0", text: Binding(get: { text }, set: { input in
            let cleaned = input.replacingOccurrences(of: ",", with: ".")
            guard cleaned.count <= 6,
                  cleaned.allSatisfy({ ($0.isASCII && $0.isNumber) || (isDecimal && $0 == ".") }),
                  cleaned.filter({ $0 == "." }).count <= 1 else { return }
            if let number = Double(cleaned), number > (isDecimal ? 1000 : 999) { return }
            text = input
        }))
            .keyboardType(isDecimal ? .decimalPad : .numberPad)
            .multilineTextAlignment(.center)
            .font(.strain(.body, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(isCurrent || focused ? Color.ink : Color.ink.opacity(isDone ? 0.56 : 0.78))
            .focused($focused)
            .preference(key: WorkoutNumberFocusKey.self, value: focused)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.tone(focused ? 0.19 : (isCurrent ? 0.16 : 0.13)), in: shape)
            .overlay(shape.strokeBorder(Theme.accent, lineWidth: 1.5).opacity(focused ? 1 : 0))
            .animation(.easeOut(duration: 0.15), value: focused)
            .accessibilityLabel(accessibilityName)
            .id(fieldID)
            .onChange(of: navigation.request) { _, request in
                if request?.field == fieldID { focused = true }
            }
            .onAppear { text = Self.format(value, decimal: isDecimal) }
            .onChange(of: value) { _, newValue in
                if !focused || Self.parse(text, decimal: isDecimal) != newValue {
                    text = Self.format(newValue, decimal: isDecimal)
                }
            }
            .onChange(of: text) { _, newText in
                if let parsed = Self.parse(newText, decimal: isDecimal), parsed != value { onCommit(parsed) }
            }
            .onChange(of: focused) { _, isFocused in
                if isFocused { navigation.active = fieldID }
                else if navigation.active == fieldID { navigation.active = nil }
                // Ушли из поля пустым — показываем то, что в модели.
                if !isFocused { text = Self.format(value, decimal: isDecimal) }
            }
    }

    private static func format(_ value: Double, decimal: Bool) -> String {
        decimal ? WeightFormat.plain(value) : String(Int(value))
    }

    private static func parse(_ text: String, decimal: Bool) -> Double? {
        let cleaned = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty, let number = Double(cleaned), number.isFinite, number >= 0 else { return nil }
        return decimal ? min(number, 1000) : min(number.rounded(.down), 999)
    }
}

// MARK: - Жесты строк и шапок

private extension View {
    /// Удержание шапки — переставить упражнение. С iOS 18 — жест UIKit: он ждёт
    /// неподвижного пальца и не забирает касание у прокрутки. Жест SwiftUI на
    /// iOS 18 и новее перехватывал касание, и лента листалась не с первого раза.
    @ViewBuilder
    func reorderHold<G: Gesture>(
        fallback: G,
        onBegin: @escaping () -> Void,
        onChange: @escaping (CGFloat) -> Void,
        onEnd: @escaping () -> Void
    ) -> some View {
        if #available(iOS 18.0, *) {
            gesture(HoldToDragGesture(onBegin: onBegin, onChange: onChange, onEnd: onEnd))
        } else {
            gesture(fallback)
        }
    }

    /// Смахивание подхода влево. С iOS 18 — жест UIKit, который начинается,
    /// только если палец пошёл влево: движение вверх-вниз целиком достаётся прокрутке.
    @ViewBuilder
    func rowSwipe<G: Gesture>(
        enabled: Bool,
        fallback: G,
        onChange: @escaping (CGFloat) -> Void,
        onEnd: @escaping () -> Void
    ) -> some View {
        if #available(iOS 18.0, *) {
            gesture(LeftSwipeGesture(isEnabled: enabled, onChange: onChange, onEnd: onEnd))
        } else {
            simultaneousGesture(fallback, including: enabled ? .all : .subviews)
        }
    }
}

/// Горизонтальный свайп влево по строке. Пока он идёт, лента не прокручивается;
/// вертикальное движение он не берёт вовсе.
@available(iOS 18.0, *)
private struct LeftSwipeGesture: UIGestureRecognizerRepresentable {
    var isEnabled: Bool
    var onChange: (CGFloat) -> Void
    var onEnd: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        pan.isEnabled = isEnabled
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        // Отключаем, а не убираем жест: иначе строка пересобиралась бы, и поле
        // ввода теряло фокус, когда у упражнения появляется второй подход.
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            onChange(recognizer.translation(in: recognizer.view).x)
        case .ended, .cancelled, .failed:
            onEnd()
        default:
            break
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return velocity.x < 0 && abs(velocity.x) > abs(velocity.y) * 1.4
        }
    }
}

/// Удержание 0,3 с и ведение — перестановка упражнений. Повёл палец раньше —
/// это прокрутка, и жест сразу уступает. Отмену системой (звонок, блокировка)
/// UIKit присылает сам, и перестановка не зависает на полпути.
@available(iOS 18.0, *)
private struct HoldToDragGesture: UIGestureRecognizerRepresentable {
    var onBegin: () -> Void
    var onChange: (CGFloat) -> Void
    var onEnd: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = 0.3
        return press
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        // В координатах окна: карточки сворачиваются, и шапка под пальцем уезжает.
        let y = recognizer.location(in: nil).y
        switch recognizer.state {
        case .began:
            context.coordinator.startY = y
            onBegin()
        case .changed:
            onChange(y - context.coordinator.startY)
        case .ended, .cancelled, .failed:
            onEnd()
        default:
            break
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    final class Coordinator {
        var startY: CGFloat = 0
    }
}

/// Собираем фокус полей в шапке экрана, не добавляя панель поверх клавиатуры.
private struct PRBurstView: View, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.accent.opacity((1 - progress) * 0.9), lineWidth: 1.5)
            Canvas { context, size in
                let center = CGPoint(x: size.width - 24, y: size.height / 2)
                let radius = 8 + progress * 26
                let dotSize = max(1.5, 4.5 * (1 - progress))
                for i in 0..<8 {
                    let angle = Double(i) * .pi / 4.0 + Double(progress) * 0.35
                    let point = CGPoint(
                        x: center.x + CGFloat(cos(angle)) * radius,
                        y: center.y + CGFloat(sin(angle)) * radius
                    )
                    let rect = CGRect(x: point.x - dotSize / 2, y: point.y - dotSize / 2, width: dotSize, height: dotSize)
                    let color: Color = i.isMultiple(of: 2) ? Theme.accent : Color(red: 1.0, green: 0.82, blue: 0.35)
                    context.fill(Path(ellipseIn: rect), with: .color(color.opacity(1 - progress)))
                }
            }
        }
    }
}

private struct WorkoutNumberFocusKey: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private struct SupersetSelectionView: View {
    @Environment(\.dismiss) private var dismiss
    let profile: ProgramProfile
    let initialID: String
    @State private var selected: Set<String> = []
    private var candidates: [ActiveExerciseState] {
        WorkoutSessionManager.shared.exercises.filter { $0.prescription.supersetID == nil && $0.prescription.splitNames.isEmpty }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(candidates) { exercise in
                        Button {
                            if exercise.id != initialID {
                                if !selected.insert(exercise.id).inserted { selected.remove(exercise.id) }
                            }
                        } label: {
                            HStack {
                                Text(exercise.prescription.name).foregroundStyle(Color.ink)
                                Spacer()
                                Image(systemName: selected.contains(exercise.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected.contains(exercise.id) ? Theme.accent : Color.secondary)
                            }
                            .frame(minHeight: 44)
                        }
                        .accessibilityAddTraits(selected.contains(exercise.id) ? .isSelected : [])
                    }
                } footer: {
                    Text(L("У каждого упражнения останутся свои веса и подходы. Изменение сохранится для этого дня в следующих неделях плана."))
                }
            }
            .navigationTitle(L("Объединить в суперсет"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } }
                StrainToolbarItem(placement: .confirmationAction) {
                    Button(L("Объединить")) {
                        WorkoutSessionManager.shared.joinSuperset(selected, profile: profile)
                        dismiss()
                    }
                    .disabled(selected.count < 2)
                }
            }
            .onAppear { selected = [initialID] }
        }
    }
}

// MARK: - Быстрая история и PR упражнения во время тренировки

/// Компактная шторка прямо из карточки упражнения в активной тренировке:
/// личный рекорд (PR), расчётный 1ПМ и последние 5 тренировок с подходами.
private struct QuickExerciseHistorySheet: View {
    let profile: ProgramProfile
    let exerciseName: String

    @Environment(\.dismiss) private var dismiss

    private var points: [ExerciseHistoryPoint] {
        profile.fullHistory(forExerciseNamed: exerciseName)
    }

    private var bestSet: SetEntry? {
        points.flatMap(\.entries).max {
            $0.weight == $1.weight ? $0.reps < $1.reps : $0.weight < $1.weight
        }
    }

    private var bestE1RM: Double? {
        let estimates = points.flatMap(\.entries).compactMap { set -> Double? in
            guard set.weight > 0, set.reps > 0 else { return nil }
            return set.reps == 1 ? set.weight : set.weight * (1.0 + Double(set.reps) / 30.0)
        }
        guard let top = estimates.max() else { return nil }
        return (top * 2).rounded() / 2
    }

    private static func formatKg(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(value))" : String(format: "%.1f", value)
    }

    var body: some View {
        ScreenNavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        statTile(
                            title: L("Личный рекорд"),
                            value: bestSet.map { s in
                                s.weight > 0 ? "\(Self.formatKg(s.weight)) × \(s.reps)" : "\(s.reps) \(L("повт."))"
                            } ?? "—",
                            accent: true
                        )
                        statTile(
                            title: L("Расч. 1ПМ"),
                            value: bestE1RM.map { "\(Self.formatKg($0)) \(L("кг"))" } ?? "—",
                            accent: false
                        )
                        statTile(
                            title: L("Сессий"),
                            value: "\(points.count)",
                            accent: false
                        )
                    }

                    if points.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "chart.xyaxis.line")
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundStyle(Color.ink.opacity(0.35))
                            Text(L("Пока нет истории"))
                                .font(.strain(size: 16, weight: .bold))
                                .foregroundStyle(.ink)
                            Text(L("После первых записанных подходов здесь появятся твои прошлые веса и личный рекорд."))
                                .font(.strain(size: 14))
                                .foregroundStyle(Color.ink.opacity(0.55))
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(28)
                        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    } else {
                        Text(L("ПОСЛЕДНИЕ ТРЕНИРОВКИ"))
                            .font(.strain(size: 11, weight: .bold))
                            .tracking(1.1)
                            .foregroundStyle(Color.ink.opacity(0.45))
                            .padding(.top, 4)

                        ForEach(Array(points.suffix(5).reversed())) { point in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(point.week == ProgramProfile.freeWeek
                                         ? L("Своя тренировка")
                                         : L("Неделя \(point.week) · день \(point.day)"))
                                        .font(.strain(size: 14, weight: .bold))
                                        .foregroundStyle(.ink)
                                    Spacer()
                                    if point.tonnage > 0 {
                                        Text("\(Int(point.tonnage.rounded())) \(L("кг"))")
                                            .font(.strain(size: 12, weight: .bold))
                                            .foregroundStyle(Color.ink.opacity(0.5))
                                    }
                                }
                                FlowSetsWrap(entries: point.entries)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                    }
                }
                .padding(16)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(exerciseName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .confirmationAction) {
                    Button(L("Готово")) { dismiss() }
                        .fontWeight(.bold)
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func statTile(title: String, value: String, accent: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.strain(size: 11, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.5))
                .lineLimit(1)
            Text(value)
                .font(.strain(size: 17, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(accent ? Theme.accent : .ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct FlowSetsWrap: View {
    let entries: [SetEntry]

    private func label(_ entry: SetEntry) -> String {
        if entry.weight > 0 {
            let w = entry.weight.truncatingRemainder(dividingBy: 1) == 0
                ? "\(Int(entry.weight))"
                : String(format: "%.1f", entry.weight)
            return "\(w) × \(entry.reps)"
        }
        return "\(entry.reps) \(L("повт."))"
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                    Text(label(entry))
                        .font(.strain(size: 13, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                        .monospacedDigit()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.tone(0.14), in: Capsule())
                }
            }
        }
    }
}

// A session/template commits each settled wheel. The standalone timer waits for Start.
struct RestWheelSheet: View {
    @State private var duration: Int
    private let manual: Bool
    private let select: (Int) -> Void

    init(initial: Int, manual: Bool = false, select: @escaping (Int) -> Void) {
        _duration = State(initialValue: min(3595, max(0, initial)) / 5 * 5)
        self.manual = manual
        self.select = select
    }

    var body: some View {
        VStack(spacing: 10) {
            Text(manual ? (L10n.isEnglish ? "Timer" : "Таймер") : L("Отдых между подходами"))
                .font(.strain(size: 15, weight: .bold))
                .foregroundStyle(Color.ink.opacity(0.62))
            HStack(spacing: 12) {
                RestWheel(value: duration / 60, minutes: true) { minutes in
                    change(minutes * 60 + duration % 60)
                }
                RestWheel(value: duration % 60 / 5, minutes: false) { row in
                    change(duration / 60 * 60 + row * 5)
                }
            }
            .frame(height: 164)
            if manual {
                Button {
                    select(duration)
                } label: {
                    Text(L10n.isEnglish ? "Start" : "Старт")
                        .font(.strain(size: 16, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(Color.canvas)
                        .background(Color.ink, in: RoundedRectangle(cornerRadius: 14))
                }
                .disabled(duration == 0)
                .opacity(duration == 0 ? 0.4 : 1)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .presentationDetents([.height(manual ? 322 : 266)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
        .presentationBackground(Color.tone(0.058))
    }

    private func change(_ seconds: Int) {
        guard seconds != duration else { return }
        duration = seconds
        if !manual { select(seconds) }
    }
}

private struct RestWheel: UIViewRepresentable {
    let value: Int
    let minutes: Bool
    let select: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIPickerView {
        let picker = UIPickerView()
        picker.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        picker.dataSource = context.coordinator
        picker.delegate = context.coordinator
        picker.selectRow(value, inComponent: 0, animated: false)
        return picker
    }

    func updateUIView(_ picker: UIPickerView, context: Context) {
        // Do not interrupt the other wheel while it is coasting.
        context.coordinator.wheel = self
    }

    final class Coordinator: NSObject, UIPickerViewDataSource, UIPickerViewDelegate {
        var wheel: RestWheel
        init(_ wheel: RestWheel) { self.wheel = wheel }

        func numberOfComponents(in pickerView: UIPickerView) -> Int { 1 }
        func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
            wheel.minutes ? 60 : 12
        }
        func pickerView(_ pickerView: UIPickerView, rowHeightForComponent component: Int) -> CGFloat { 32 }
        func pickerView(_ pickerView: UIPickerView, viewForRow row: Int, forComponent component: Int,
                        reusing view: UIView?) -> UIView {
            let label = (view as? UILabel) ?? UILabel()
            let unit = wheel.minutes ? (L10n.isEnglish ? "min" : "мин") : (L10n.isEnglish ? "sec" : "сек")
            label.text = "\(wheel.minutes ? row : row * 5) \(unit)"
            label.textAlignment = .center
            label.textColor = .label
            label.font = AppFont.uiFont(size: 20)
            return label
        }
        func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
            wheel.select(row)
        }
    }
}

extension PersonalStage {
    var position: String { L("Неделя") + " \(week) · " + L("День") + " \(day)" }
    var caption: String {
        var lines = [L(PersonalRule.title(source)), position]
        if mixed { lines.append(detail) }
        else if let reps = sets.first?.reps, reps.contains("RPE") { lines.append(reps) }
        return lines.joined(separator: "\n")
    }
    var detail: String {
        guard let first = sets.first else { return "" }
        if !mixed { return "\(sets.count) × \(first.reps) · " + WeightFormat.kilograms(first.weight) }
        return sets.map { set in
            let hint = set.kind.isSpecial ? " · " + L(set.kind.hint) : ""
            return WeightFormat.kilograms(set.weight) + " × " + L(set.reps) + hint
        }.joined(separator: "\n")
    }
}

struct PersonalRuleEditor: View {
    let name: String
    let lift: String
    let existing: PersonalRule?
    let editable: Bool
    let save: (PersonalRule?) -> Bool
    let activeProfile: ProgramProfile?
    @State private var extendCycle = false
    @Environment(\.dismiss) private var dismiss
    @State private var source = ""
    @State private var maximum = ""
    @State private var level = 0
    @State private var restart = false
    @State private var failed = false

    init(name: String, lift: String, existing: PersonalRule?, editable: Bool, activeProfile: ProgramProfile? = nil, save: @escaping (PersonalRule?) -> Bool) {
        self.name = name
        self.lift = lift
        self.existing = existing
        self.editable = editable
        self.activeProfile = activeProfile
        self.save = save
        _source = State(initialValue: existing?.source ?? "")
        _maximum = State(initialValue: existing.map { WeightFormat.plain($0.maximum) } ?? "")
        _level = State(initialValue: existing?.level ?? 0)
    }

    private var continues: Bool {
        source == existing?.source && (source != "FULL_BODY" || level == existing?.level)
    }

    private var draft: PersonalRule? {
        guard !source.isEmpty, let kg = WeightFormat.input(maximum, minimum: source == "PRO_TEXAS" ? 25 : 20, maximum: 600) else { return nil }
        let history = continues && !restart ? (existing?.completed ?? []) : []
        return PersonalRule(lift: lift, source: source, maximum: kg, level: source == "FULL_BODY" ? level : 0, completed: history)
    }

    var body: some View {
        let rule = draft
        let target = rule.flatMap { activeProfile?.suggestedCycle(proposing: $0) }
        let upcoming = Array((rule?.stages() ?? []).dropFirst(rule?.completed.count ?? 0).prefix(3))
        NavigationStack {
            Form {
                Section {
                    ForEach([""] + PersonalRule.sources, id: \.self) { code in
                        Button {
                            if (source == "UPPER_LOWER") != (code == "UPPER_LOWER") {
                                maximum = code == existing?.source ? WeightFormat.plain(existing?.maximum ?? 0) : ""
                            }
                            source = code
                            restart = false
                        } label: {
                            HStack {
                                Text(L(PersonalRule.title(code))).foregroundStyle(.primary)
                                Spacer()
                                if source == code { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } header: { Text(verbatim: name) } footer: {
                    Text(L("Схема действует во все дни с этим движением. Пропущенная тренировка не сдвигает очередь."))
                }
                if !source.isEmpty {
                    Section {
                        if source == "FULL_BODY" {
                            Picker(L("Стаж"), selection: $level) {
                                ForEach(FullBodyLevel.allCases.indices, id: \.self) { index in
                                    Text(L(FullBodyLevel.allCases[index].rawValue)).tag(index)
                                }
                            }
                        }
                        HStack {
                            Text(L(source == "UPPER_LOWER" ? "1ПМ, кг" : "5ПМ, кг"))
                            TextField(source == "PRO_TEXAS" ? "25–600" : "20–600", text: $maximum)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                        }
                        if continues, existing?.completed.isEmpty == false {
                            Toggle(L("Начать цикл заново"), isOn: $restart)
                        }
                    } footer: {
                        if !maximum.isEmpty && rule == nil {
                            Text(source == "PRO_TEXAS" ? "25–600" : "20–600").foregroundStyle(Theme.accent)
                        } else {
                            Text(L(source == "UPPER_LOWER" ? "Максимальный вес на одно повторение." : "Максимальный вес на пять повторений."))
                        }
                    }
                    if rule != nil {
                        if let target, editable, rule != existing {
                            Section {
                                if target <= 52 {
                                    Toggle(L("Продлить цикл до недели") + " \(target)", isOn: $extendCycle)
                                } else {
                                    Text(L("Потребуется ещё один цикл или больше дней с этим упражнением."))
                                }
                            } footer: {
                                Text(L("Есть схемы, которые не успеют завершиться за этот цикл."))
                            }
                        }
                        Section(L("Ближайшие тренировки")) {
                            if upcoming.isEmpty { Text(L("Цикл завершён. Начни заново или верни свою нагрузку.")) }
                            ForEach(upcoming.indices, id: \.self) { index in
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(verbatim: upcoming[index].position).font(.caption).foregroundStyle(.secondary)
                                    Text(verbatim: upcoming[index].detail).font(.headline)
                                }
                            }
                        }
                    }
                }
                if failed { Text(L("Не удалось обновить упражнение. Открой тренировку заново.")) }
            }
            .disabled(!editable)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                if !editable {
                    Text(L("Схему можно менять до первого подхода. В плане должен быть один блок этого движения за день."))
                        .font(.footnote).padding().background(.regularMaterial)
                }
            }
            .tint(Theme.accent)
            .onChange(of: target) { _, _ in extendCycle = false }
            .navigationTitle(L("Программа нагрузки"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } }
                StrainToolbarItem(placement: .confirmationAction) {
                    Button(L("Готово")) {
                        if save(rule) {
                            if let activeProfile {
                                if extendCycle, let target, target <= 52 { activeProfile.resizeCycle(to: target) }
                                activeProfile.pausedRules?.removeAll { $0.lift == lift }
                                ReminderScheduler.reschedule(for: activeProfile)
                                WidgetBridge.publish(activeProfile)
                                SocialService.shared.scheduleSync(from: activeProfile)
                            }
                            dismiss()
                        } else { failed = true }
                    }
                    .disabled(!editable || rule == existing || (!source.isEmpty && upcoming.isEmpty))
                }
            }
        }
    }
}
