import SwiftUI

struct WorkoutHubView: View {
    @Environment(\.colorScheme) private var scheme
    @Bindable var profile: ProgramProfile
    let onStartWorkout: (ScheduledWorkout) -> Void
    var onOpenBench: ((Int) -> Void)?

    @State private var showingGoalSheet = false
    @State private var showingStreak = false
    @State private var showingProgramCatalog = false
    @State private var showingToday = false
    @State private var showingTemplates = false
    @State private var showingLibrary = false
    @State private var showingCycleFinish = false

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
                        Button { showingToday = true } label: {
                            Label(L("План на сегодня"), systemImage: "list.bullet.rectangle")
                        }
                        Button { showingTemplates = true } label: {
                            Label(L("Мои тренировки"), systemImage: "list.bullet.rectangle.fill")
                        }
                        Button { showingLibrary = true } label: {
                            Label(L("Упражнения"), systemImage: "dumbbell")
                        }
                        Button { showingStreak = true } label: {
                            Label(L("Серия активностей"), systemImage: "calendar")
                        }
                        Button { showingGoalSheet = true } label: {
                            Label(L("Цель"), systemImage: "target")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .fontWeight(.semibold)
                            .foregroundStyle(.ink)
                    }
                    .accessibilityLabel(L("Ещё"))
                }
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
