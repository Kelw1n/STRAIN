import SwiftUI
import UIKit

// MARK: - Компактная плоская карточка «Шаги» (Главная и Прогресс)

struct StepsPreviewCard: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var service = StepsService.shared
    var onOpen: () -> Void
    var interactive: Bool = true

    private var percent: Int {
        Int((service.progress * 100.0).rounded())
    }

    private var ringColor: Color {
        service.todaySteps >= service.dailyGoal ? Theme.success : Theme.accent
    }

    var body: some View {
        Group {
            if interactive && service.authorization == .notDetermined {
                cardShell {
                    HStack(spacing: 12) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onOpen()
                        } label: {
                            HStack(spacing: 12) {
                                progressRing
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L("Шаги за день"))
                                        .font(.system(size: 15, weight: .bold, design: Theme.fontDesign))
                                        .foregroundStyle(.ink)
                                        .lineLimit(1)
                                    Text(L("Работает с датчиком iPhone"))
                                        .font(.system(size: 12))
                                        .foregroundStyle(Color.ink.opacity(0.55))
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.pressable)

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            service.requestAccessAndStart()
                        } label: {
                            Text(L("Включить"))
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 13)
                                .frame(height: 32)
                                .background(Theme.accent, in: Capsule())
                        }
                        .buttonStyle(.pressable)
                    }
                }
            } else if interactive {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onOpen()
                } label: {
                    cardShell { contentRow }
                }
                .buttonStyle(.pressable)
            } else {
                cardShell { contentRow }
            }
        }
        .onAppear {
            if interactive {
                service.refreshIfAuthorized()
            }
        }
    }

    private func cardShell<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(L("ШАГИ"))
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.0)
                    .foregroundStyle(Theme.accent)
                Spacer(minLength: 4)
                switch service.authorization {
                case .authorized:
                    Text("\(percent)%")
                        .font(.system(size: 11, weight: .black).monospacedDigit())
                        .foregroundStyle(ringColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(ringColor.opacity(0.14), in: Capsule())
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.38))
                case .notDetermined:
                    Text(L("Не включены"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.45))
                case .denied, .unavailable:
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.38))
                }
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var contentRow: some View {
        HStack(spacing: 12) {
            progressRing

            switch service.authorization {
            case .authorized:
                VStack(alignment: .leading, spacing: 2) {
                    Text(StepsAnalytics.formatSteps(service.todaySteps))
                        .font(.system(size: 22, weight: .black, design: Theme.fontDesign))
                        .monospacedDigit()
                        .foregroundStyle(.ink)
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(L("из \(StepsAnalytics.formatSteps(service.dailyGoal)) · \(StepsAnalytics.formatKm(service.todayDistanceKm)) км"))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.55))
                        .monospacedDigit()
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                miniBars
            case .notDetermined:
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Шаги за день"))
                        .font(.system(size: 15, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                    Text(L("Работает с датчиком iPhone"))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            case .denied:
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Доступ к движению выключен"))
                        .font(.system(size: 14, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                    Text(L("Нажми, чтобы открыть настройки"))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            case .unavailable:
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Датчик шагов недоступен"))
                        .font(.system(size: 14, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                    Text(L("На этом устройстве нет шагомера"))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var progressRing: some View {
        let activeProgress = service.authorization == .authorized ? service.progress : 0
        return ZStack {
            Circle()
                .stroke(Color.ink.opacity(0.10), lineWidth: 5.5)
            Circle()
                .trim(from: 0, to: activeProgress)
                .stroke(ringColor, style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(Motion.maybe(Motion.smooth, reduce: reduceMotion), value: activeProgress)
            Image(systemName: "figure.walk")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(service.authorization == .authorized ? ringColor : Color.ink.opacity(0.45))
        }
        .frame(width: 50, height: 50)
        .accessibilityHidden(true)
    }

    private var miniBars: some View {
        let points = service.series(days: 7)
        let peak = max(Double(service.dailyGoal), Double(points.map(\.steps).max() ?? 0), 1)
        return HStack(alignment: .bottom, spacing: 4) {
            ForEach(points) { point in
                let ratio = CGFloat(Double(point.steps) / peak)
                let height = max(4, 34 * min(1, ratio))
                let fill: Color = {
                    if point.isToday {
                        return point.steps >= service.dailyGoal ? Theme.success : Theme.accent
                    }
                    if point.steps >= service.dailyGoal {
                        return Theme.success.opacity(0.65)
                    }
                    return Color.ink.opacity(point.steps > 0 ? 0.20 : 0.09)
                }()
                Capsule()
                    .fill(fill)
                    .frame(width: 5.5, height: height)
            }
        }
        .frame(width: 62, height: 34, alignment: .bottomTrailing)
        .accessibilityHidden(true)
    }
}

// MARK: - Детальный экран «Шаги»

struct StepsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var service = StepsService.shared

    @State private var rangeDays = 7
    @State private var selectedDayKey: String? = nil

    private var points: [StepsDayPoint] {
        service.series(days: rangeDays)
    }

    private var selectedPoint: StepsDayPoint? {
        guard let selectedDayKey else { return nil }
        return points.first { $0.dayKey == selectedDayKey }
    }

    var body: some View {
        ScreenNavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if service.authorization != .authorized {
                        permissionCard
                    }
                    heroCard
                    chartCard
                    goalCard
                    reminderCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .navigationTitle(L("Шаги"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("Готово")) { dismiss() }
                        .font(.body.weight(.bold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .tint(Theme.accent)
            .onAppear {
                service.refreshIfAuthorized()
            }
        }
    }

    // MARK: Разрешение

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: service.authorization == .unavailable ? "exclamationmark.triangle.fill" : "figure.walk.circle.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(service.authorization == .unavailable ? Theme.warning : Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(permissionTitle)
                        .font(.system(size: 16, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                    Text(permissionSubtitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.ink.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if service.authorization == .notDetermined {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    service.requestAccessAndStart()
                } label: {
                    Text(L("Включить шаги"))
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.pressable)
            } else if service.authorization == .denied {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text(L("Открыть Настройки"))
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var permissionTitle: String {
        switch service.authorization {
        case .notDetermined: return L("Подключить шагомер iPhone")
        case .denied: return L("Доступ к движению выключен")
        case .unavailable: return L("Датчик шагов недоступен")
        case .authorized: return ""
        }
    }

    private var permissionSubtitle: String {
        switch service.authorization {
        case .notDetermined: return L("Считает шаги и дистанцию в фоне с датчика движения — работает без платного HealthKit и не сажает батарею.")
        case .denied: return L("Разреши «Движение и фитнес» в настройках iPhone, чтобы видеть шаги за день.")
        case .unavailable: return L("На этом устройстве отсутствует аппаратный счётчик шагов.")
        case .authorized: return ""
        }
    }

    // MARK: Сегодня

    private var heroCard: some View {
        let goal = service.dailyGoal
        let steps = service.todaySteps
        let progress = service.progress
        let pct = Int((progress * 100).rounded())
        let ringColor: Color = steps >= goal ? Theme.success : Theme.accent
        let streak = service.streakDays

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(Color.ink.opacity(0.10), lineWidth: 9)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(ringColor, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(Motion.maybe(Motion.smooth, reduce: reduceMotion), value: progress)
                    VStack(spacing: 0) {
                        Text("\(pct)%")
                            .font(.system(size: 20, weight: .black, design: Theme.fontDesign))
                            .monospacedDigit()
                            .foregroundStyle(.ink)
                            .contentTransition(.numericText())
                        Text(L("ЦЕЛИ"))
                            .font(.system(size: 8.5, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(Color.ink.opacity(0.48))
                    }
                }
                .frame(width: 84, height: 84)

                VStack(alignment: .leading, spacing: 4) {
                    Text(L("СЕГОДНЯ"))
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(ringColor)
                    Text(StepsAnalytics.formatSteps(steps))
                        .font(.system(size: 34, weight: .black, design: Theme.fontDesign))
                        .monospacedDigit()
                        .foregroundStyle(.ink)
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(L("из \(StepsAnalytics.formatSteps(goal)) шагов"))
                        .font(.system(size: 13))
                        .foregroundStyle(Color.ink.opacity(0.56))
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
            }

            Divider().overlay(Color.ink.opacity(0.08))

            HStack(spacing: 10) {
                statTile(
                    title: L("ДИСТАНЦИЯ"),
                    value: "\(StepsAnalytics.formatKm(service.todayDistanceKm)) \(L("км"))"
                )
                statTile(
                    title: L("КАЛОРИИ"),
                    value: "\(StepsAnalytics.formatSteps(service.todayKcal)) \(L("ккал"))"
                )
                statTile(
                    title: L("СЕРИЯ"),
                    value: "\(streak) \(RuPlural.word(streak, "день", "дня", "дней"))"
                )
            }
        }
        .padding(16)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func statTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(Color.ink.opacity(0.45))
                .lineLimit(1)
            Text(value)
                .font(.system(size: 14.5, weight: .heavy, design: Theme.fontDesign))
                .monospacedDigit()
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(Color.ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: График за 7 / 30 дней

    private var chartCard: some View {
        let data = points
        let goal = service.dailyGoal
        let maxValue = max(Double(goal), Double(data.map(\.steps).max() ?? 0), 1)
        let activeDays = data.filter { $0.steps > 0 }
        let average = activeDays.isEmpty ? 0 : activeDays.reduce(0) { $0 + $1.steps } / activeDays.count
        let best = data.map(\.steps).max() ?? 0
        let hitDays = data.filter { $0.steps >= goal }.count

        let subtitle: String = {
            if let point = selectedPoint {
                let dayLabel = dayLabelText(point)
                let km = StepsAnalytics.formatKm(StepsAnalytics.distanceKm(steps: point.steps, distanceMeters: point.distanceMeters))
                return "\(dayLabel) · \(StepsAnalytics.formatSteps(point.steps)) · \(km) \(L("км"))"
            }
            return L("Среднее: \(StepsAnalytics.formatSteps(average)) шагов/день")
        }()

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("АКТИВНОСТЬ"))
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(1.0)
                        .foregroundStyle(Color.ink.opacity(0.45))
                    Text(subtitle)
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 8)
                HStack(spacing: 3) {
                    rangePill(7, title: L("7 дн"))
                    rangePill(30, title: L("30 дн"))
                }
                .padding(3)
                .background(Color.ink.opacity(0.07), in: Capsule())
            }

            GeometryReader { geo in
                let chartHeight = geo.size.height
                let goalY = chartHeight * CGFloat(1.0 - min(1.0, Double(goal) / maxValue))
                let barSpacing: CGFloat = rangeDays == 7 ? 10 : 2.5

                ZStack(alignment: .bottom) {
                    // Пунктирная линия дневной цели
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: goalY))
                        path.addLine(to: CGPoint(x: geo.size.width, y: goalY))
                    }
                    .stroke(
                        Color.ink.opacity(0.22),
                        style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                    )

                    HStack(alignment: .bottom, spacing: barSpacing) {
                        ForEach(data) { point in
                            let ratio = CGFloat(Double(point.steps) / maxValue)
                            let barHeight = max(point.steps > 0 ? 6 : 3, chartHeight * min(1, ratio))
                            let isSelected = selectedDayKey == point.dayKey
                            let color: Color = {
                                if isSelected { return Theme.accent }
                                if point.steps >= goal { return Theme.success }
                                if point.isToday { return Theme.accent }
                                return Color.ink.opacity(point.steps > 0 ? 0.24 : 0.08)
                            }()

                            Button {
                                UISelectionFeedbackGenerator().selectionChanged()
                                withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                                    selectedDayKey = isSelected ? nil : point.dayKey
                                }
                            } label: {
                                VStack(spacing: 0) {
                                    Spacer(minLength: 0)
                                    RoundedRectangle(cornerRadius: rangeDays == 7 ? 7 : 3, style: .continuous)
                                        .fill(color)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: barHeight)
                                        .opacity(selectedDayKey != nil && !isSelected ? 0.45 : 1.0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(dayLabelText(point)): \(StepsAnalytics.formatSteps(point.steps))")
                        }
                    }
                }
            }
            .frame(height: 148)

            chartXAxisLabels(data)

            Divider().overlay(Color.ink.opacity(0.08))

            HStack(spacing: 10) {
                statTile(title: L("СРЕДНЕЕ"), value: StepsAnalytics.formatSteps(average))
                statTile(title: L("РЕКОРД"), value: StepsAnalytics.formatSteps(best))
                statTile(title: L("В ЦЕЛИ"), value: "\(hitDays)/\(rangeDays)")
            }
        }
        .padding(16)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func rangePill(_ days: Int, title: String) -> some View {
        let active = rangeDays == days
        return Button {
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                rangeDays = days
                selectedDayKey = nil
            }
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(active ? .white : Color.ink.opacity(0.65))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(active ? Theme.accent : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func chartXAxisLabels(_ data: [StepsDayPoint]) -> some View {
        if rangeDays == 7 {
            HStack(spacing: 10) {
                ForEach(data) { point in
                    Text(shortWeekday(point.date))
                        .font(.system(size: 10.5, weight: point.isToday ? .bold : .medium))
                        .foregroundStyle(point.isToday ? .ink : Color.ink.opacity(0.45))
                        .frame(maxWidth: .infinity)
                }
            }
        } else {
            let indices = [0, data.count / 3, (data.count * 2) / 3, max(0, data.count - 1)]
            HStack {
                ForEach(Array(indices.enumerated()), id: \.offset) { pos, idx in
                    if data.indices.contains(idx) {
                        Text(shortDate(data[idx].date))
                            .font(.system(size: 10.5, weight: idx == data.count - 1 ? .bold : .medium))
                            .foregroundStyle(idx == data.count - 1 ? .ink : Color.ink.opacity(0.45))
                    }
                    if pos < indices.count - 1 {
                        Spacer()
                    }
                }
            }
        }
    }

    // MARK: Дневная цель

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("ДНЕВНАЯ ЦЕЛЬ"))
                        .font(.system(size: 10.5, weight: .bold))
                        .tracking(1.0)
                        .foregroundStyle(Color.ink.opacity(0.45))
                    Text(L("\(StepsAnalytics.formatSteps(service.dailyGoal)) шагов"))
                        .font(.system(size: 18, weight: .heavy, design: Theme.fontDesign))
                        .monospacedDigit()
                        .foregroundStyle(.ink)
                        .contentTransition(.numericText())
                }
                Spacer()
                HStack(spacing: 8) {
                    stepButton(systemName: "minus", enabled: service.dailyGoal > StepsAnalytics.minGoal) {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                            service.dailyGoal -= 500
                        }
                    }
                    .accessibilityLabel(L("Уменьшить цель на 500 шагов"))

                    stepButton(systemName: "plus", enabled: service.dailyGoal < StepsAnalytics.maxGoal) {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                            service.dailyGoal += 500
                        }
                    }
                    .accessibilityLabel(L("Увеличить цель на 500 шагов"))
                }
            }

            HStack(spacing: 8) {
                ForEach(StepsAnalytics.presetGoals, id: \.self) { preset in
                    let active = service.dailyGoal == preset
                    Button {
                        UISelectionFeedbackGenerator().selectionChanged()
                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                            service.dailyGoal = preset
                        }
                    } label: {
                        Text(StepsAnalytics.formatGoalShort(preset))
                            .font(.system(size: 12.5, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(active ? .white : Color.ink.opacity(0.75))
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(active ? Theme.accent : Color.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
        .padding(16)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func stepButton(systemName: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.ink)
                .frame(width: 36, height: 36)
                .background(Color.ink.opacity(0.09), in: Circle())
        }
        .buttonStyle(.pressable)
        .disabled(!enabled)
        .opacity(enabled ? 1.0 : 0.35)
    }

    // MARK: Вечернее напоминание

    private var reminderTimeBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: service.reminderHour, minute: service.reminderMinute, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
                service.setReminderTime(hour: comps.hour ?? StepsReminders.defaultHour, minute: comps.minute ?? StepsReminders.defaultMinute)
            }
        )
    }

    private var reminderCard: some View {
        let remaining = max(0, service.dailyGoal - service.todaySteps)
        let timeText = StepsReminders.formatTime(hour: service.reminderHour, minute: service.reminderMinute)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Вечернее напоминание"))
                        .font(.system(size: 15.5, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                    Text(L("Тихо напомнит, если цель не закрыта"))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.55))
                }
                Spacer(minLength: 8)
                Toggle("", isOn: Binding(
                    get: { service.reminderEnabled },
                    set: { newValue in
                        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                            service.setReminderEnabled(newValue)
                        }
                    }
                ))
                .labelsHidden()
                .tint(Theme.accent)
            }

            if service.reminderPermissionDenied {
                HStack(spacing: 8) {
                    Text(L("Уведомления выключены в настройках iPhone"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.warning)
                    Spacer()
                    Button(L("Настройки")) {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Theme.accent)
                }
            }

            if service.reminderEnabled {
                Divider().overlay(Color.ink.opacity(0.08))

                HStack(spacing: 6) {
                    ForEach(StepsReminders.presetTimes, id: \.hour) { preset in
                        let active = service.reminderHour == preset.hour && service.reminderMinute == preset.minute
                        Button {
                            UISelectionFeedbackGenerator().selectionChanged()
                            service.setReminderTime(hour: preset.hour, minute: preset.minute)
                        } label: {
                            Text(StepsReminders.formatTime(hour: preset.hour, minute: preset.minute))
                                .font(.system(size: 12, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(active ? .white : Color.ink.opacity(0.75))
                                .frame(maxWidth: .infinity)
                                .frame(height: 32)
                                .background(active ? Theme.accent : Color.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.pressable)
                    }
                }

                HStack {
                    Text(L("Точное время"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.ink.opacity(0.65))
                    Spacer()
                    DatePicker("", selection: reminderTimeBinding, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                }

                if remaining == 0 {
                    Label(L("Цель на сегодня закрыта — вечером тишина"), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.success)
                } else {
                    Text(L("Сегодня в \(timeText): осталось \(StepsAnalytics.formatSteps(remaining)) \(RuPlural.word(remaining, "шаг", "шага", "шагов"))"))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.58))
                        .monospacedDigit()
                }
            }
        }
        .padding(16)
        .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: Форматирование дат

    private func dayLabelText(_ point: StepsDayPoint) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(point.date) { return L("Сегодня") }
        if cal.isDateInYesterday(point.date) { return L("Вчера") }
        return point.date.formatted(.dateTime.day().month(.abbreviated).locale(L10n.locale))
    }

    private func shortWeekday(_ date: Date) -> String {
        let weekday = Calendar.current.component(.weekday, from: date)
        let ru = ["", "Вс", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб"]
        let en = ["", "Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]
        let arr = L10n.isEnglish ? en : ru
        return arr.indices.contains(weekday) ? arr[weekday] : ""
    }

    private func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(L10n.locale))
    }
}
