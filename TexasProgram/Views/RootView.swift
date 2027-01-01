import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct RootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\ProgramProfile.createdAt)]) private var profiles: [ProgramProfile]
    @AppStorage("activeProfileID") private var activeProfileID = ""
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.dark
    @State private var isAddingProfile = false

    private var activeProfile: ProgramProfile? {
        let id = UUID(uuidString: activeProfileID)
        return profiles.first { $0.profileID == id } ?? profiles.first
    }

    var body: some View {
        Group {
            if let profile = activeProfile, !isAddingProfile {
                MainTabView(
                    profile: profile,
                    onAddProfile: { isAddingProfile = true },
                    onDeleteProfile: { delete(profile) }
                )
                .id(profile.profileID)
                .transition(.opacity.combined(with: .scale(scale: 1.02)))
            } else {
                ProgramOnboardingView(
                    canCancel: !profiles.isEmpty,
                    onCancel: { isAddingProfile = false },
                    onRestore: restore
                ) { profile in
                    profile.name = suggestedName()
                    modelContext.insert(profile)
                    activeProfileID = profile.profileID.uuidString
                    isAddingProfile = false
                }
                .transition(.opacity)
            }
        }
        .animation(Motion.maybe(Motion.sheet, reduce: reduceMotion), value: activeProfile?.profileID)
        .animation(Motion.maybe(Motion.sheet, reduce: reduceMotion), value: isAddingProfile)
        .tint(Theme.accent)
        .preferredColorScheme(appearance.colorScheme)
        .onAppear { AppAppearance.apply(appearance) }
        .onChange(of: appearance) { _, value in AppAppearance.apply(value) }
    }

    /// Восстановление с первого экрана: после переустановки профилей нет,
    /// и до настроек без новой программы не добраться.
    private func restore(_ archive: BackupArchive) throws {
        try BackupService.restore(archive, into: modelContext, existing: profiles)
        NutritionStore.shared.reload()
        SocialService.shared.adoptBackupToken(archive.socialToken)
        if let first = archive.profiles.first, let id = UUID(uuidString: first.id) {
            activeProfileID = id.uuidString
        }
        isAddingProfile = false
    }

    private func suggestedName() -> String {
        profiles.isEmpty ? "Профиль" : "Профиль \(profiles.count + 1)"
    }

    private func delete(_ profile: ProgramProfile) {
        let fallback = profiles.first { $0.profileID != profile.profileID }
        // Начатая тренировка удаляемого профиля уходит вместе с ним.
        WorkoutSessionManager.shared.forgetProfile(profile.profileID)
        NutritionStore.delete(profile.profileID)
        CoachHistory.delete(profile.profileID)
        for key in ["goal32-", "betaFriends-", "betaAwards-", "betaNick-"] {
            UserDefaults.standard.removeObject(forKey: key + profile.profileID.uuidString)
        }
        try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: "gallery-\(profile.profileID)"))
        for side in 0...1 {
            let url = URL.applicationSupportDirectory.appending(path: "shape-\(profile.profileID)-\(side).jpg")
            try? FileManager.default.removeItem(at: url)
        }
        modelContext.delete(profile)
        try? modelContext.save()
        activeProfileID = fallback?.profileID.uuidString ?? ""
        if fallback == nil {
            // Профилей не осталось: раньше напоминания приходили и дальше,
            // а виджет показывал тренировку удалённого профиля.
            ReminderScheduler.cancel()
            SupplementReminders.cancel()
            WidgetBridge.clear()
        }
    }
}

struct ProgramOnboardingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var canCancel: Bool = false
    var onCancel: () -> Void = {}
    var onRestore: ((BackupArchive) throws -> Void)? = nil
    var switchingProgram = false
    var carryRules: [PersonalRule] = []
    let onSave: (ProgramProfile) -> Void
    @State private var selectedProgram: TrainingProgramKind?
    @State private var draftProfile: ProgramProfile?

    private var forward: AnyTransition {
        .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .trailing).combined(with: .opacity)
        )
    }

    private func completeStepTwo(_ profile: ProgramProfile) {
        if !canCancel && !switchingProgram {
            draftProfile = profile
        } else {
            onSave(profile)
        }
    }

    var body: some View {
        Group {
            if let draft = draftProfile {
                OnboardingScheduleView(
                    profile: draft,
                    onBack: { draftProfile = nil },
                    onFinish: { onSave(draft) }
                )
                .transition(forward)
            } else {
                switch selectedProgram {
                case .texas:
                    SetupView(onBack: { selectedProgram = nil }) { completeStepTwo(ProgramProfile(input: $0)) }
                        .transition(forward)
                case .upperLower:
                    UpperLowerSetupView(onBack: { selectedProgram = nil }) { input, weeks in
                        let built = ProgramProfile(upperLowerInput: input)
                        built.cycleWeeks = weeks
                        completeStepTwo(built)
                    }
                        .transition(forward)
                case .fullBody:
                    FullBodySetupView(onBack: { selectedProgram = nil }) { input, level, weeks in
                        let built = ProgramProfile(fullBodyInput: input, level: level)
                        built.cycleWeeks = weeks
                        completeStepTwo(built)
                    }
                    .transition(forward)
                case .proTexas:
                    SetupView(isProTexas: true, onBack: { selectedProgram = nil }) { completeStepTwo(ProgramProfile(proTexasInput: $0)) }
                        .transition(forward)
                case .euthanasia:
                    EuthanasiaSetupView(onBack: { selectedProgram = nil }) { completeStepTwo(ProgramProfile(euthanasia: $0)) }
                        .transition(forward)
                case .custom:
                    CustomProgramBuilderView(carryRules: carryRules, onBack: { selectedProgram = nil }) { completeStepTwo(ProgramProfile(customProgram: $0)) }
                        .transition(forward)
                case nil:
                    ProgramSelectionView(selection: $selectedProgram, canCancel: canCancel, onCancel: onCancel, onRestore: onRestore, switchingProgram: switchingProgram)
                        .transition(.asymmetric(
                            insertion: .move(edge: .leading).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                }
            }
        }
        .animation(Motion.maybe(Motion.sheet, reduce: reduceMotion), value: selectedProgram)
        .animation(Motion.maybe(Motion.sheet, reduce: reduceMotion), value: draftProfile != nil)
    }
}

private struct OnboardingScheduleView: View {
    let profile: ProgramProfile
    let onBack: () -> Void
    let onFinish: () -> Void

    @State private var weekdays: [Int] = []
    @State private var reminders = true
    @State private var reminderTime = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: Date()) ?? Date()

    private var need: Int { profile.trainingDayCount }
    private var ready: Bool { weekdays.count == need }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("ШАГ 3 ИЗ 3"))
                            .font(.strain(size: 12, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(Theme.accent)
                        Text(L("Дни тренировок"))
                            .font(.strain(size: 30, weight: .bold, design: Theme.fontDesign))
                        Text(L("Выбери \(need) \(RuPlural.word(need, "день", "дня", "дней")) недели. Поменять график можно в любой момент."))
                            .font(.strain(.subheadline))
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 12) {
                        HStack(spacing: 8) {
                            ForEach(RuDate.weekOrder, id: \.self) { day in
                                let selected = weekdays.contains(day)
                                Button {
                                    if selected {
                                        weekdays.removeAll { $0 == day }
                                    } else if weekdays.count < need {
                                        weekdays.append(day)
                                    }
                                } label: {
                                    Text(RuDate.short(weekday: day).uppercased())
                                        .font(.strain(size: 13, weight: .bold, design: Theme.fontDesign))
                                        .foregroundStyle(selected ? .canvas : .ink)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(selected ? Theme.accent : Color.tone(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                        if !ready {
                            Text(L("Выбрано \(weekdays.count) из \(need)"))
                                .font(.strain(.caption))
                                .foregroundStyle(Theme.warning)
                        }
                    }
                    .padding(16)
                    .background(Color.tone(0.086), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(L("Напоминать о тренировке"), isOn: $reminders)
                            .font(.strain(.subheadline, weight: .semibold))
                            .tint(Theme.accent)
                        if reminders {
                            DatePicker(L("Время напоминания"), selection: $reminderTime, displayedComponents: .hourAndMinute)
                                .font(.strain(.subheadline))
                        }
                    }
                    .padding(16)
                    .background(Color.tone(0.086), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                    Button {
                        let ordered = RuDate.weekOrder.filter { weekdays.contains($0) }
                        profile.scheduleWeekdays = ordered.count == need ? ordered : profile.weekdays
                        profile.reminderEnabled = reminders
                        let comps = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
                        profile.reminderHour = comps.hour ?? 19
                        profile.reminderMinute = comps.minute ?? 0
                        if reminders {
                            ReminderScheduler.reschedule(for: profile)
                        }
                        onFinish()
                    } label: {
                        Label(L("Начать тренировки"), systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(.gradientProminent)
                    .disabled(!ready)
                    .opacity(ready ? 1 : 0.5)
                }
                .padding(.horizontal)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .navigationTitle(L("Расписание"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarLeading) {
                    Button(action: onBack) { Label(L("Назад"), systemImage: "chevron.left") }
                        .buttonStyle(.pressable)
                }
            }
            .onAppear {
                if weekdays.isEmpty { weekdays = profile.weekdays }
            }
        }
    }
}

struct ProgramSelectionView: View {
    @Environment(\.scenePhase) private var scenePhase
    private var animates: Bool { !reduceMotion && scenePhase == .active }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selection: TrainingProgramKind?
    var canCancel: Bool = false
    var onCancel: () -> Void = {}
    var onRestore: ((BackupArchive) throws -> Void)? = nil
    var switchingProgram = false
    @State private var breathe = false
    @State private var showImporter = false
    @State private var restoreError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        Image(systemName: "figure.strengthtraining.traditional")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundStyle(.ink)
                            .frame(width: 72, height: 72)
                            .background(Color.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .scaleEffect(breathe ? 1.03 : 1)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("Выбери программу"))
                                .font(.strain(size: 34, weight: .bold, design: Theme.fontDesign))
                            Text(switchingProgram
                                 ? L("Новый план начнётся с первой недели. Питание и история останутся в этом профиле.")
                                 : L("После выбора введи свои максимумы."))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 12)
                    .appearIn(0)

                    ForEach(Array(TrainingProgramKind.ready.enumerated()), id: \.element.id) { index, kind in
                        Button {
                            withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { selection = kind }
                        } label: {
                            ProgramOptionCard(kind: kind)
                        }
                        .buttonStyle(.pressable)
                        .appearIn(index + 1)
                    }

                    // Своя программа стоит особняком: у неё нет готового расчёта,
                    // сначала собираешь схему и упражнения.
                    Button {
                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { selection = .custom }
                    } label: {
                        ProgramOptionCard(kind: .custom)
                    }
                    .buttonStyle(.pressable)
                    .appearIn(TrainingProgramKind.ready.count + 1)

                    if onRestore != nil {
                        Button { showImporter = true } label: { restoreCard }
                            .buttonStyle(.pressable)
                            .appearIn(TrainingProgramKind.ready.count + 2)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .toolbar {
                if canCancel {
                    StrainToolbarItem(placement: .topBarLeading) {
                        Button(L("Отмена"), action: onCancel)
                    }
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                importBackup(result)
            }
            .task(id: animates) {
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { breathe = false }
                guard animates else { return }
                await Task.yield()
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { breathe = true }
            }
        }
    }

    private var restoreCard: some View {
        CardView(padding: 18) {
            HStack(spacing: 14) {
                Image(systemName: "arrow.down.doc.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 44, height: 44)
                    .background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Есть резервная копия?"))
                        .font(.strain(.headline))
                        .foregroundStyle(.primary)
                    Text(restoreError ?? L("Восстанови профили, отметки и замеры из файла STRAIN — с iPhone или Android."))
                        .font(.strain(.footnote))
                        .foregroundStyle(restoreError == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Theme.warning))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func importBackup(_ result: Result<URL, Error>) {
        guard case .success(let url) = result, let onRestore else { return }
        // Файл лежит вне песочницы приложения, доступ надо запросить явно.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let archive = try BackupService.archive(from: try Data(contentsOf: url))
            guard !archive.profiles.isEmpty else {
                restoreError = "В файле нет профилей"
                return
            }
            try onRestore(archive)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            restoreError = "Не удалось восстановить копию STRAIN"
        }
    }
}

struct ProgramOptionCard: View {
    let kind: TrainingProgramKind

    private var gradient: LinearGradient {
        switch kind {
        case .texas, .proTexas: return Theme.accentGradient
        case .upperLower, .fullBody: return Theme.recordGradient
        case .euthanasia: return LinearGradient(colors: [Theme.warning, Theme.record], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .custom: return Theme.deepGradient
        }
    }

    private var symbol: String {
        switch kind {
        case .texas: return "chart.line.uptrend.xyaxis"
        case .upperLower: return "square.split.2x1.fill"
        case .fullBody: return "figure.strengthtraining.traditional"
        case .proTexas: return "chart.xyaxis.line"
        case .euthanasia: return "timer"
        case .custom: return "slider.horizontal.3"
        }
    }

    var body: some View {
        CardView(padding: 20) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.ink)
                    .frame(width: 46, height: 46)
                    .background(gradient, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 6) {
                    Text(kind.rawValue)
                        .font(.strain(.title3, weight: .bold))
                        .foregroundStyle(.primary)
                    Text(kind.subtitle)
                        .font(.strain(.subheadline))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if kind == .upperLower {
                        TagBadge(text: "Раздел «Жим 14»", systemImage: "waveform.path.ecg", gradient: Theme.recordGradient)
                            .padding(.top, 2)
                    } else if kind == .fullBody || kind == .proTexas {
                        TagBadge(text: "Расчёт по 5ПМ", systemImage: "chart.line.uptrend.xyaxis", gradient: Theme.accentGradient)
                            .padding(.top, 2)
                    } else if kind == .euthanasia {
                        TagBadge(text: "Нужны два теста", systemImage: "timer", gradient: Theme.recordGradient)
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)
            }
        }
    }
}

struct SetupView: View {
    var isProTexas = false
    let onBack: () -> Void
    let onSave: (ProgramInput) -> Void
    @State private var squat = "100"
    @State private var bench = "100"
    @State private var deadlift = "100"
    @State private var level: TrainingLevel = .beginner
    @State private var selection: [AdditionalExerciseCategory: String] = [:]
    @State private var showAllOptions = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(
                        eyebrow: isProTexas ? "20 недель · 10 блоков" : "12 недель · 3 дня",
                        title: isProTexas ? "Продвинутый техас" : "Техасская программа",
                        subtitle: isProTexas
                            ? "Введи реальные протестированные 5ПМ — приложение построит 10 двухнедельных блоков."
                            : "Введи реальные протестированные 5ПМ — приложение рассчитает 12 недель автоматически."
                    )
                    .padding(.top, 12)
                    .appearIn(0)

                    CardView {
                        Text(L("Твои 5ПМ")).font(.strain(.title3, weight: .bold))
                        NumberField(title: "Приседания", text: $squat)
                        NumberField(title: "Жим лёжа", text: $bench)
                        NumberField(title: "Становая тяга", text: $deadlift)
                        Text(L("Шаг округления: 2,5 кг")).font(.strain(.caption)).foregroundStyle(.secondary)
                    }
                    .appearIn(1)

                    if !isProTexas {
                        CardView {
                            Text(L("Уровень пикирования")).font(.strain(.title3, weight: .bold))
                            Picker(L("Уровень"), selection: $level) {
                                ForEach(TrainingLevel.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            Text(L("Для первого прохождения рекомендуется «Начальный»."))
                                .font(.strain(.caption)).foregroundStyle(.secondary)
                        }
                        .appearIn(2)
                    }

                    CardView {
                        HStack {
                            Text(L("Дополнительные упражнения")).font(.strain(.title3, weight: .bold))
                            Spacer()
                            Button(showAllOptions ? L("Скрыть") : L("Выбрать")) {
                                withAnimation(Motion.card) { showAllOptions.toggle() }
                            }
                            .font(.strain(.subheadline, weight: .semibold))
                        }
                        if showAllOptions {
                            ForEach(AdditionalExerciseCategory.allCases) { category in
                                ExercisePicker(category: category, value: Binding(
                                    get: { selection[category] },
                                    set: { selection[category] = $0 }
                                ))
                            }
                            .transition(.opacity.combined(with: .offset(y: -8)))
                        } else {
                            Text(L("Необязательные упражнения можно добавить сейчас или позже в настройках."))
                                .font(.strain(.subheadline)).foregroundStyle(.secondary)
                        }
                    }
                    .appearIn(3)

                    Button {
                        onSave(ProgramInput(
                            squat5RM: value(squat),
                            bench5RM: value(bench),
                            deadlift5RM: value(deadlift),
                            level: level,
                            pull: selection[.pull],
                            arms: selection[.arms],
                            core: selection[.core],
                            back: selection[.back],
                            press: selection[.press]
                        ))
                    } label: {
                        Label(L("Построить программу"), systemImage: "arrow.right")
                    }
                    .buttonStyle(.gradientProminent)
                    .disabled(!validMaxes)
                    .opacity(validMaxes ? 1 : 0.5)
                    .appearIn(4)
                }
                .padding(.horizontal)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .navigationTitle(L(isProTexas ? L("Продвинутый техас") : L("Техасский метод")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarLeading) {
                    Button(action: onBack) { Label(L("Назад"), systemImage: "chevron.left") }
                        .buttonStyle(.pressable)
                }
            }
        }
    }

    private func value(_ text: String) -> Double {
        WeightFormat.input(text) ?? 0
    }

    private var validMaxes: Bool {
        [squat, bench, deadlift].allSatisfy { value($0) > 0 }
    }
}

struct UpperLowerSetupView: View {
    let onBack: () -> Void
    let onSave: (UpperLowerInput, Int) -> Void
    @State private var weeks = 7
    @State private var squat = "100"
    @State private var bench = "100"
    @State private var deadlift = "130"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(
                        eyebrow: "4 дня в неделю",
                        title: "Верх / Низ",
                        subtitle: "Введи протестированные 1ПМ — базовые веса и волна из 14 жимовых тренировок рассчитаются автоматически."
                    )
                    .padding(.top, 12)
                    .appearIn(0)

                    CardView {
                        Text(L("Твои 1ПМ")).font(.strain(.title3, weight: .bold))
                        NumberField(title: "Приседания", text: $squat)
                        NumberField(title: "Жим лёжа", text: $bench)
                        NumberField(title: "Становая тяга", text: $deadlift)
                        Text(L("Рабочие веса округляются к 5 кг, как в исходной таблице."))
                            .font(.strain(.caption)).foregroundStyle(.secondary)
                    }
                    .appearIn(1)

                    CardView {
                        HStack(spacing: 12) {
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 42, height: 42)
                                .background(Theme.recordGradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(L("Жим 14")).font(.strain(.headline))
                                Text(L("Отдельный раздел с волной жима и своим прогрессом."))
                                    .font(.strain(.caption)).foregroundStyle(.secondary)
                            }
                        }
                        Divider().opacity(0.4)
                        CycleWeekPicker(weeks: $weeks, upper: true)
                        Text(L("Понедельник — тяжёлый верх, вторник — тяжёлый низ, четверг — объёмный верх, пятница — объёмный низ. Дни недели можно поменять в настройках."))
                            .font(.strain(.caption)).foregroundStyle(.secondary)
                    }
                    .appearIn(2)

                    Button {
                        onSave(UpperLowerInput(squat1RM: value(squat), bench1RM: value(bench), deadlift1RM: value(deadlift)), weeks)
                    } label: {
                        Label(L("Построить программу"), systemImage: "arrow.right")
                    }
                    .buttonStyle(.gradientProminent)
                    .disabled(!validMaxes)
                    .opacity(validMaxes ? 1 : 0.5)
                    .appearIn(3)
                }
                .padding(.horizontal)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .navigationTitle(L("Верх / Низ"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarLeading) {
                    Button(action: onBack) { Label(L("Назад"), systemImage: "chevron.left") }
                        .buttonStyle(.pressable)
                }
            }
        }
    }

    private func value(_ text: String) -> Double { WeightFormat.input(text) ?? 0 }
    private var validMaxes: Bool { [squat, bench, deadlift].allSatisfy { value($0) > 0 } }
}

// MARK: - Поле веса с шагом

struct NumberField: View {
    let title: String
    @Binding var text: String
    var step: Double = 2.5

    private var current: Double { WeightFormat.input(text) ?? 0 }

    private func apply(_ delta: Double) {
        let next = min(1000, max(0, current + delta))
        text = WeightFormat.plain(next)
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.strain(.subheadline, weight: .medium))
            Spacer(minLength: 4)
            stepButton("minus", delta: -step)
            HStack(spacing: 3) {
                TextField("0", text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.strain(size: 18, weight: .bold, design: Theme.fontDesign))
                    .frame(width: 62)
                Text(L("кг")).font(.strain(.caption, weight: .semibold)).foregroundStyle(.secondary)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            stepButton("plus", delta: step)
        }
    }

    private func stepButton(_ symbol: String, delta: Double) -> some View {
        Button { apply(delta) } label: {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .black))
                .foregroundStyle(Theme.accent)
                .frame(width: 30, height: 30)
                .background(Theme.accent.opacity(0.14), in: Circle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(delta > 0 ? L("Увеличить \(title)") : L("Уменьшить \(title)"))
    }
}

struct ExercisePicker: View {
    let category: AdditionalExerciseCategory
    @Binding var value: String?

    var body: some View {
        Menu {
            Button(L("Не выбрано")) { value = nil }
            ForEach(category.options, id: \.self) { option in
                Button(option) { value = option }
            }
        } label: {
            HStack {
                Text(category.rawValue).foregroundStyle(.primary)
                Spacer()
                Text(value ?? L("Не выбрано"))
                    .foregroundStyle(value == nil ? Color.secondary : Theme.accent)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .font(.strain(.subheadline))
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}
