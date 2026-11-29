import SwiftUI

struct WorkoutHubView: View {
    @Environment(\.colorScheme) private var scheme
    @Bindable var profile: ProgramProfile
    let onStartWorkout: (ScheduledWorkout) -> Void
    var onOpenBench: ((Int) -> Void)?

    @AppStorage("workout_hub_cards") private var storedCards = ""
    @State private var showingCards = false
    @State private var showingGoalSheet = false
    @State private var showingStreak = false
    @State private var showingProgramCatalog = false
    @State private var showingToday = false
    @State private var showingTemplates = false
    @State private var showingLibrary = false
    @State private var showingCycleFinish = false

    private var pinnedCards: [WorkoutHubCard] {
        var seen: Set<WorkoutHubCard> = []
        return storedCards.split(separator: ",").compactMap { WorkoutHubCard(rawValue: String($0)) }
            .filter { seen.insert($0).inserted }
    }

    var body: some View {
        // Расписание — один раз за проход: каждое обращение к profile.schedule
        // заново раскладывает весь план по датам.
        let schedule = profile.schedule
        let focus = schedule.focus
        return NavigationStack {
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(spacing: 16) {
                        if let focus {
                            todaysWorkoutPreview(workout: focus)
                        } else if profile.isProgramFinished {
                            ProgramFinishedCard(profile: profile) { showingCycleFinish = true }
                        } else {
                            restDayCard
                        }

                        if !pinnedCards.isEmpty { pinnedCardList }

                        Spacer(minLength: 130) // Место под кнопку «НАЧАТЬ ТРЕНИРОВКУ» и Liquid Glass Dock
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .tabScrollAnchor(.workout)
                }
                .scrollIndicators(.hidden)
                .screenBackground()

                // Плавающая кнопка «НАЧАТЬ ТРЕНИРОВКУ». Пока тренировка идёт, её место
                // занимает плашка свёрнутой тренировки над панелью вкладок: вдвоём они
                // накладывались друг на друга.
                if let focus, !WorkoutSessionManager.shared.isRunning {
                    VStack(spacing: 0) {
                        Button {
                            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                            onStartWorkout(focus)
                        } label: {
                            Text(L("Начать тренировку"))
                                .font(.system(size: 16, weight: .semibold, design: Theme.fontDesign))
                                .foregroundStyle(.canvas)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 18)
                                .background(Color.ink, in: Capsule())
                                .shadow(color: Color.black.opacity(0.12), radius: 8, y: 3)
                        }
                        .buttonStyle(.pressable)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 74) // Зазор для Liquid Glass Dock
                    }
                    .transition(.opacity)
                }
            }
            .navigationTitle(L("Тренировка"))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingProgramCatalog = true
                    } label: {
                        Text(L("План")).fontWeight(.semibold)
                    }
                    .foregroundStyle(.ink)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { showingCards = true } label: {
                            Label(L("Настроить экран тренировки"), systemImage: "slider.horizontal.3")
                        }
                        Button { showingToday = true } label: {
                            Label(L("План на сегодня"), systemImage: "list.bullet.rectangle")
                        }
                        ForEach(WorkoutHubCard.allCases.filter { $0 != .program && !pinnedCards.contains($0) }) { card in
                            Button { open(card) } label: { Label(L(card.title), systemImage: card.icon) }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .fontWeight(.semibold)
                            .foregroundStyle(.ink)
                    }
                    .accessibilityLabel(L("Ещё"))
                }
            }
            .edgeBackSheet(isPresented: $showingCards) {
                WorkoutHubCardSettings(cards: Binding(get: { pinnedCards }, set: { cards in
                    storedCards = cards.map(\.rawValue).joined(separator: ",")
                }))
            }
            .edgeBackSheet(isPresented: $showingGoalSheet) {
                GoalSettingsSheet(profile: profile)
            }
            .edgeBackSheet(isPresented: $showingStreak) {
                StreakCalendarSheet(profile: profile)
            }
            .edgeBackSheet(isPresented: $showingToday, onDismiss: {
                WorkoutSessionManager.shared.representAfterSheet()
            }) {
                TodayView(profile: profile, onSettings: {}, onOpenBench: onOpenBench, onStartWorkout: onStartWorkout)
            }
            .edgeBackSheet(isPresented: $showingTemplates, onDismiss: {
                WorkoutSessionManager.shared.representAfterSheet()
            }) {
                TemplatesView(profile: profile) { template in
                    WorkoutSessionManager.shared.startTemplate(template, profile: profile)
                }
            }
            .edgeBackSheet(isPresented: $showingCycleFinish) {
                CycleFinishView(profile: profile)
            }
            .edgeBackSheet(isPresented: $showingLibrary) {
                ExerciseLibraryView(profile: profile)
            }
            .edgeBackSheet(isPresented: $showingProgramCatalog, onDismiss: {
                WorkoutSessionManager.shared.representAfterSheet()
            }) {
                PlanView(profile: profile, onOpenBench: onOpenBench)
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

    private func open(_ card: WorkoutHubCard) {
        switch card {
        case .streak: showingStreak = true
        case .goal: showingGoalSheet = true
        case .program: showingProgramCatalog = true
        case .templates: showingTemplates = true
        case .exercises: showingLibrary = true
        }
    }

    private var pinnedCardList: some View {
        VStack(spacing: 0) {
            ForEach(pinnedCards) { card in
                if card != pinnedCards.first {
                    Divider().padding(.leading, 58)
                }
                Button { open(card) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: card.icon)
                            .foregroundStyle(Theme.accent)
                            .frame(width: 30)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(L(card.title))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.ink)
                            Text(cardDetail(card))
                                .font(.footnote)
                                .foregroundStyle(Color.ink.opacity(0.58))
                        }
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.ink.opacity(0.42))
                    }
                    .padding(14)
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
            }
        }
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func cardDetail(_ card: WorkoutHubCard) -> String {
        switch card {
        case .streak:
            let weeks = profile.calendarStreak().weeks
            return L("\(weeks) \(RuPlural.word(weeks, "неделя", "недели", "недель"))")
        case .goal:
            let goal = profile.weekGoal()
            return L("\(goal.done) из \(goal.target) \(RuPlural.word(goal.target, "тренировки", "тренировок", "тренировок"))")
        case .program: return L(profile.programKind.rawValue)
        case .templates: return L("Свои и каталог")
        case .exercises: return L("Техника и мышцы")
        }
    }

    // MARK: - Превью сегодняшней тренировки

    private func todaysWorkoutPreview(workout: ScheduledWorkout) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("СЕГОДНЯШНИЙ ПЛАН"))
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(Theme.accent)
                    Text(workout.fullTitle)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.ink)
                }
                Spacer()
            }

            let exercises = profile.exercises(for: workout)
            VStack(spacing: 8) {
                ForEach(exercises) { ex in
                    HStack(spacing: 12) {
                        Image(systemName: "dumbbell.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 24)

                        Text(ex.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.ink)
                            .lineLimit(1)

                        Spacer()

                        Text(ex.sets > 0 ? "\(ex.sets) × \(ex.reps)" : ex.reps)
                            .font(.system(size: 13, weight: .bold, design: Theme.fontDesign))
                            .foregroundStyle(Color.ink.opacity(0.65))
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(18)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var restDayCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "moon.zzz.fill")
                .font(.system(size: 32))
                .foregroundStyle(Theme.accent)
            Text(L("Сегодня отдых"))
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.ink)
            Text(L("Восстановление — неотъемлемая часть прогресса."))
                .font(.system(size: 13))
                .foregroundStyle(Color.ink.opacity(0.5))
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private enum WorkoutHubCard: String, CaseIterable, Identifiable {
    case streak, goal, program, templates, exercises

    var id: Self { self }

    var title: String {
        switch self {
        case .streak: return "Серия активностей"
        case .goal: return "Цель"
        case .program: return "Программы"
        case .templates: return "Мои тренировки"
        case .exercises: return "Упражнения"
        }
    }

    var icon: String {
        switch self {
        case .streak: return "flame"
        case .goal: return "target"
        case .program: return "calendar"
        case .templates: return "list.bullet.rectangle"
        case .exercises: return "dumbbell"
        }
    }
}

private struct WorkoutHubCardSettings: View {
    @Binding var cards: [WorkoutHubCard]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if !cards.isEmpty {
                    Section(L("На экране")) {
                        ForEach(cards) { card in
                            Label(L(card.title), systemImage: card.icon)
                        }
                        .onMove { cards.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { cards.remove(atOffsets: $0) }
                    }
                }
                let available = WorkoutHubCard.allCases.filter { !cards.contains($0) }
                if !available.isEmpty {
                    Section(L("Доступные карточки")) {
                        ForEach(available) { card in
                            Button { cards.append(card) } label: {
                                HStack {
                                    Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent)
                                    Text(L(card.title)).foregroundStyle(.ink)
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                        }
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(L("Карточки тренировки"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(L("Готово")) { dismiss() } }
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
                    .stroke(index < filled ? Theme.accent : Color.ink.opacity(0.14),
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

    var body: some View {
        ZStack {
            if let date {
                if isDone {
                    Circle().fill(Theme.accent)
                } else if date < today {
                    Circle().fill(Color.ink.opacity(0.16))
                } else {
                    Circle().strokeBorder(
                        isTrainingDay ? Theme.accent : Color.ink.opacity(0.18),
                        lineWidth: 1.6
                    )
                }
            }
        }
        .frame(width: 11, height: 11)
        .overlay(alignment: .bottom) {
            if date == today {
                Capsule()
                    .fill(Color.ink)
                    .frame(width: 8, height: 2)
                    .offset(y: 5)
            }
        }
    }
}
