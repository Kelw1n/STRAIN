import SwiftUI

/// Диалог управления пропуском, паузой (отпуск / болезнь) и разгрузочной неделей (−20%).
struct WorkoutRecoverySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    @Bindable var profile: ProgramProfile
    let workout: ScheduledWorkout
    let openPlan: () -> Void

    @State private var reason: SkipReason = .illness
    @State private var holdWeights: Bool = true

    private var deloadActive: Bool {
        profile.deloadWeek == workout.week
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    headerCard
                    Button {
                        profile.markSkipped(week: workout.week, day: workout.day.number, holdsProgression: false)
                        ReminderScheduler.reschedule(for: profile)
                        WidgetBridge.publish(profile)
                        SocialService.shared.scheduleSync(from: profile)
                        dismiss()
                    } label: {
                        actionRow(icon: "calendar.badge.minus", title: L("Пропустить тренировку"),
                                  subtitle: RuDate.dayMonth(workout.date) + " · " + L("Без паузы и задержки весов. Вернуть можно в плане."))
                    }
                    .buttonStyle(.pressable)
                    deferAction
                    reasonPickerSection
                    actionsSection
                    deloadSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Изменить расписание"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Закрыть")) { dismiss() }
                        .font(.strain(.body, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .presentationDetents([.large])
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L(workout.fullTitle))
                .font(.strain(size: 16, weight: .bold))
                .foregroundStyle(.ink)
            Button {
                openPlan()
                dismiss()
            } label: {
                Label(L("Выбрать другой день в плане"), systemImage: "calendar")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pressableQuiet)
                .font(.strain(size: 13))
                .foregroundStyle(Color.ink.opacity(0.55))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder private var deferAction: some View {
            if WorkoutScheduler.trainingCalendar().isDateInToday(workout.date) {
                // 1. Сдвинуть на следующий день (очередь)
                Button {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    profile.deferTodayWorkout()
                    ReminderScheduler.reschedule(for: profile)
                    WidgetBridge.publish(profile)
                    SocialService.shared.scheduleSync(from: profile)
                    dismiss()
                } label: {
                    actionRow(
                        icon: "arrow.right.circle.fill",
                        title: L("Перенести тренировку"),
                        subtitle: L("В следующий раз в зале сделаешь именно эту тренировку, ничего из плана не пропадёт.")
                    )
                }
                .buttonStyle(.pressable)
            }

    }

    private var reasonPickerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("ПРИЧИНА ПРОПУСКА ИЛИ ПАУЗЫ"))
                .font(.strain(size: 11, weight: .bold))
                .tracking(1.1)
                .foregroundStyle(Color.ink.opacity(0.45))

            HStack(spacing: 8) {
                ForEach(SkipReason.allCases) { item in
                    let selected = reason == item
                    Button {
                        UISelectionFeedbackGenerator().selectionChanged()
                        reason = item
                        holdWeights = (item == .illness)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: item.icon)
                                .font(.system(size: 19, weight: .semibold))
                            Text(L(item.title))
                                .font(.strain(size: 11, weight: .bold))
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                        }
                        .foregroundStyle(selected ? .canvas : .ink)
                        .frame(maxWidth: .infinity, minHeight: 68)
                        .padding(.horizontal, 6)
                        .background(selected ? Theme.accent : Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
    }

    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("ПРОПУСК И ПАУЗА"))
                .font(.strain(size: 11, weight: .bold))
                .tracking(1.1)
                .foregroundStyle(Color.ink.opacity(0.45))

            // 2. Пропустить этот день с причиной
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: $holdWeights) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Не повышать веса на следующей неделе"))
                            .font(.strain(size: 13, weight: .semibold))
                            .foregroundStyle(.ink)
                        Text(L("Поможет спокойно втянуться после перерыва"))
                            .font(.strain(size: 11))
                            .foregroundStyle(Color.ink.opacity(0.5))
                    }
                }
                .tint(Theme.accent)

                Button {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    profile.markSkipped(
                        week: workout.week,
                        day: workout.day.number,
                        holdsProgression: holdWeights,
                        reason: reason
                    )
                    ReminderScheduler.reschedule(for: profile)
                    WidgetBridge.publish(profile)
                    SocialService.shared.scheduleSync(from: profile)
                    dismiss()
                } label: {
                    actionRow(
                        icon: "forward.end.fill",
                        title: L("Пропустить с указанной причиной"),
                        subtitle: L("В следующий тренировочный день будет уже следующая по плану тренировка.")
                    )
                }
                .buttonStyle(.pressable)
            }
            .padding(14)
            .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

            // 3. Поставить на паузу (болезнь / отпуск на несколько дней)
            Button {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                profile.startPause(reason: reason)
                WidgetBridge.publish(profile)
                SocialService.shared.scheduleSync(from: profile)
                dismiss()
            } label: {
                actionRow(
                    icon: "pause.circle.fill",
                    title: L("Поставить программу на паузу"),
                    subtitle: L("Заморозит серию недель и отключит напоминания, пока ты не нажмёшь «Я вернулся в строй».")
                )
            }
            .buttonStyle(.pressable)
        }
    }

    private var deloadSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("ВОССТАНОВЛЕНИЕ"))
                .font(.strain(size: 11, weight: .bold))
                .tracking(1.1)
                .foregroundStyle(Color.ink.opacity(0.45))

            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: Binding(
                    get: { deloadActive },
                    set: { enabled in
                        UISelectionFeedbackGenerator().selectionChanged()
                        profile.toggleDeloadWeek(enabled, week: workout.week)
                        WidgetBridge.publish(profile)
                        SocialService.shared.scheduleSync(from: profile)
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Неделя разгрузки (−20% весов)"))
                            .font(.strain(size: 15, weight: .bold))
                            .foregroundStyle(.ink)
                        Text(L("Снижает рабочие веса текущей недели на 20%, чтобы восстановиться без потери техники и серии."))
                            .font(.strain(size: 12))
                            .foregroundStyle(Color.ink.opacity(0.55))
                    }
                }
                .tint(Theme.accent)
            }
            .padding(14)
            .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func actionRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundStyle(Theme.accent)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.strain(size: 15, weight: .bold))
                    .foregroundStyle(.ink)
                    .multilineTextAlignment(.leading)
                Text(subtitle)
                    .font(.strain(size: 12))
                    .foregroundStyle(Color.ink.opacity(0.55))
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 4)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.tone(0.11), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
    }
}
