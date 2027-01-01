import SwiftUI
import Charts

struct ActivityProgressView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var profile: ProgramProfile
    let onStartWorkout: () -> Void
    /// Есть у программ с волной «Жим 14».
    var onOpenBench: (() -> Void)?

    enum ProgressSection: String, CaseIterable, Identifiable {
        case overview = "Сводка"
        case body = "Тело"
        case journal = "Журнал"

        var id: String { rawValue }
    }

    @Namespace private var progressZoom
    @State var section: ProgressSection = .overview
    @State private var recap: TrainingRecap?
    @State private var reportDate = Date()
    private enum Metric: String, CaseIterable {
        case time = "Время", volume = "Объём", count = "Тренировки"
    }
    @State private var metric: Metric = .volume
    @State private var periodOpen = false
    @State private var showingReports = false
    @State private var selectedPeriod = "3 месяца"
    @State private var showingWeightSheet = false
    @State private var showingBodyRecovery = false
    @State private var showingSteps = false
    @State private var recoveryRefreshTick = 0
    @State private var restoringHistory = false
    @State private var editingWorkoutDate: CompletionRecord?
    @State private var showingResumeConfirm = false
    @State private var selectedVolumeBar: String?
    /// Путь разделов: повторное нажатие на вкладку возвращает к началу.
    @State private var showingBetaGoal = false
    @State private var showingBetaWeek = false
    @State private var showingBetaBodyMap = false
    @State private var path = NavigationPath()

    private enum Route: Hashable { case history, notes }

    private let periods = ["Эта неделя", "1 месяц", "3 месяца", "6 месяцев", "Всё время"]

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 12) {
                    StrainSegments(options: ProgressSection.allCases, selection: $section) { L($0.rawValue) }
                    .sensoryFeedback(.selection, trigger: section)

                    Group {
                        switch section {
                        case .overview:
                            VStack(spacing: 12) {
                                let series = ProgressVolumeSeries(records: profile.completionLog,
                                                                  tonnage: profile.tonnageByDay(), period: selectedPeriod, now: reportDate)
                                volumeAndWorkoutsCard(series)
                                ProgressGoalCard(profile: profile) { showingBetaGoal = true }
                                    .id(profile.profileID)
                                    .zoomSource(BetaPage.goal, in: progressZoom, cornerRadius: 18)
                                CoachEntryCard(profile: profile, compact: true, insight: series.insight)
                                strengthRecordsCard
                            }
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity))

                        case .body:
                            VStack(spacing: 12) {
                                let _ = recoveryRefreshTick
                                BodyRecoveryPreviewCard(
                                    snapshot: MuscleRecoveryEngine.snapshot(for: profile),
                                    onOpen: { showingBodyRecovery = true },
                                    onMoodChanged: { recoveryRefreshTick += 1 }
                                )
                                .zoomSource("bodyMap", in: progressZoom, cornerRadius: 20)
                                bodyWeightSummaryCard
                                Button { showingBetaBodyMap = true } label: {
                                    Label(L("Фото и замеры"), systemImage: "photo.on.rectangle")
                                        .font(.strain(size: 15, weight: .semibold))
                                        .frame(maxWidth: .infinity, minHeight: 48)
                                        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 16))
                                }
                                .buttonStyle(.pressable)
                                .zoomSource(BetaPage.bodyMap, in: progressZoom, cornerRadius: 16)
                                StepsPreviewCard(onOpen: { showingSteps = true })
                                    .zoomSource("steps", in: progressZoom, cornerRadius: 20)
                            }
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity))

                        case .journal:
                            VStack(spacing: 12) {
                                HistoryCard(profile: profile, onEditDate: { editingWorkoutDate = $0 }) {
                                    periodOpen = true
                                }
                            }
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity))
                        }
                    }
                    .animation(Motion.maybe(Motion.card, reduce: reduceMotion), value: section)

                    Spacer(minLength: 90)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .tabScrollAnchor(.progress)
            }
            .onAppear { refreshReportDate() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refreshReportDate() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in refreshReportDate() }
            .onChange(of: selectedPeriod) { _, _ in selectedVolumeBar = nil }
            .onChange(of: section) { _, _ in periodOpen = false; selectedVolumeBar = nil }
            .sensoryFeedback(.selection, trigger: selectedPeriod)
            .scrollIndicators(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .accountNavigation(path: $path, customHeader: true)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                StrainHeader(path: $path) { StrainTitle(L("Прогресс")) } actions: {
                    EmptyView()
                }
            }
            .strainMenu($periodOpen) {
                if section == .journal {
                    StrainMenuRow(title: L("История упражнений"), symbol: "chart.xyaxis.line") {
                        periodOpen = false
                        path.append(Route.history)
                    }
                    StrainMenuRow(title: L("Заметки"), symbol: "note.text") {
                        periodOpen = false
                        path.append(Route.notes)
                    }
                    if let onOpenBench {
                        StrainMenuRow(title: L("Волна «Жим 14»"), symbol: "waveform.path.ecg") {
                            periodOpen = false
                            onOpenBench()
                        }
                    }
                    if !profile.undatedWorkouts.isEmpty {
                        StrainMenuRow(title: L("Указать даты тренировок"), symbol: "calendar.badge.clock") {
                            periodOpen = false
                            restoringHistory = true
                        }
                    }
                } else {
                    progressOptions
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .fullScreenCover(item: $recap) { report in
                TrainingRecapView(recap: report)
                    .edgeSwipeBack(allowsCenter: false) { recap = nil }
                    .preferredColorScheme(.dark)
            }
            .navigationScreen(isPresented: $restoringHistory) {
                RestoreWorkoutDatesSheet(workouts: profile.undatedWorkouts) { profile.restoreWorkoutDates($0) }
            }
            .navigationScreen(item: $editingWorkoutDate) { workout in
                WorkoutEditSheet(profile: profile, record: workout)
            }
            .zoomScreen(isPresented: $showingWeightSheet, sourceID: "weight", in: progressZoom) {
                BodyWeightScreen(profile: profile)
            }
            .zoomScreen(isPresented: $showingBodyRecovery, sourceID: "bodyMap", in: progressZoom) {
                BodyRecoverySheet(
                    profile: profile,
                    onChanged: { recoveryRefreshTick += 1 },
                    onStartFreshWorkout: { template in
                        WorkoutSessionManager.shared.startTemplate(template, profile: profile)
                    }
                )
            }
            .zoomScreen(isPresented: $showingBetaGoal, sourceID: BetaPage.goal, in: progressZoom) {
                BetaDestination(page: .goal, profile: profile)
            }
            .navigationScreen(isPresented: $showingBetaWeek) {
                BetaDestination(page: .week, profile: profile)
            }
            .zoomScreen(isPresented: $showingBetaBodyMap, sourceID: BetaPage.bodyMap, in: progressZoom) {
                BetaDestination(page: .bodyMap, profile: profile)
            }
            .zoomScreen(isPresented: $showingSteps, sourceID: "steps", in: progressZoom) {
                StepsScreen()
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
                    onStartWorkout()
                }
                Button(L("Включить неделю разгрузки (−20%)")) {
                    withAnimation(Motion.snappy) { profile.endPause(withDeload: true) }
                    WidgetBridge.publish(profile)
                    SocialService.shared.scheduleSync(from: profile)
                    onStartWorkout()
                }
                Button(L("Отмена"), role: .cancel) {}
            } message: {
                Text(L("После болезни или перерыва можно начать эту неделю с весами легче на 20%, чтобы мягко втянуться."))
            }
            .navigationDestination(for: Route.self) { route in
                // Низ списка не прячется под плавающей панелью вкладок.
                switch route {
                case .history: ExerciseHistoryList(profile: profile).safeAreaPadding(.bottom, 90).strainBackButton()
                case .notes: NotesListView(profile: profile).safeAreaPadding(.bottom, 90).strainBackButton()
                }
            }
        }
        .onTabReselect(.progress) {
            if path.isEmpty { TabReselection.shared.scrollToTop(.progress) } else { path = NavigationPath() }
        }
    }

    private func refreshReportDate() {
        let now = Date()
        if !Calendar.current.isDate(reportDate, inSameDayAs: now) {
            reportDate = now
            selectedVolumeBar = nil
        }
    }

    @ViewBuilder private var progressOptions: some View {
        if showingReports {
            StrainMenuRow(title: L("Итоги недели"), symbol: "chart.bar") {
                periodOpen = false
                showingBetaWeek = true
            }
            ForEach(TrainingRecap.periods(profile.completionLog)) { period in
                StrainMenuRow(title: period.title, symbol: "rectangle.stack") {
                    periodOpen = false
                    recap = TrainingRecap.build(profile, period: period)
                }
            }
        } else {
            ForEach(periods, id: \.self) { period in
                StrainMenuRow(title: L(period), symbol: "calendar", selected: selectedPeriod == period) {
                    periodOpen = false
                    selectedPeriod = period
                }
            }
        }
    }

    private var reportsMenu: some View {
        Button { showingReports = true; periodOpen = true } label: {
            Image(systemName: "ellipsis").foregroundStyle(Color.ink)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.pressableQuiet)
        .accessibilityLabel(L("Отчёты"))
    }

    private func volumeAndWorkoutsCard(_ series: ProgressVolumeSeries) -> some View {
        let records = series.records
        let recent = metric == .volume ? series.bars : (metric == .time ? series.timeBars : series.countBars)
        let totalTonnage = series.bars.reduce(0) { $0 + $1.1 }
        let totalSeconds = records.compactMap(\.durationSeconds).reduce(0, +)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                Text(L("Тренировки")).font(.strain(size: 18, weight: .bold)).foregroundStyle(.ink)
                Spacer(minLength: 0)
                Button { showingReports = false; periodOpen = true } label: {
                    HStack(spacing: 5) {
                        Text(L(selectedPeriod))
                        Image(systemName: "chevron.down").font(.caption2.bold())
                    }
                    .font(.strain(size: 14, weight: .bold)).foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.pressableQuiet)
                reportsMenu
            }
            .strainMenuSource()

            HStack(spacing: 0) {
                periodStat("\(records.count)", RuPlural.word(records.count, "тренировка", "тренировки", "тренировок"))
                periodStat(L(Self.duration(totalSeconds)), "время")
                periodStat(WeightFormat.tonnage(totalTonnage), "объём")
            }

            if let peak = recent.indices.max(by: { recent[$0].1 < recent[$1].1 }), recent[peak].1 > 0 {
                volumeChart(series, bars: recent, peak: peak)
            } else {
                Text(L(records.isEmpty
                       ? (profile.completionLog.isEmpty ? L("Появятся после первой тренировки") : L("За этот период тренировок нет"))
                       : (metric == .time ? L("Нет данных о времени") : L("Запишите вес и повторы, чтобы увидеть график объёма"))))
                    .font(.strain(size: 13)).foregroundStyle(Color.ink.opacity(0.6))
            }
            StrainSegments(options: Metric.allCases, selection: $metric) { L($0.rawValue) }
                .onChange(of: metric) { _, _ in selectedVolumeBar = nil }
        }
        .padding(18)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// Сразу рисуем фактическую высоту. Подпись выбранного столбца находится
    /// над графиком, так что крайние значения не обрезаются шириной столбца.
    private func metricValue(_ value: Double) -> String {
        switch metric {
        case .time: return value > 0 ? L(Self.duration(Int(value))) : "0"
        case .volume: return WeightFormat.tonnage(value)
        case .count: return String(Int(value))
        }
    }

    private func volumeChart(_ series: ProgressVolumeSeries, bars: [(Date, Double)], peak: Int) -> some View {
        let focused = selectedVolumeBar.flatMap { Int($0) }.flatMap { bars.indices.contains($0) ? $0 : nil } ?? peak
        let positive = bars.map(\.1).filter { $0 > 0 }
        let average = positive.reduce(0, +) / Double(positive.count)
        return VStack(spacing: 9) {
            HStack {
                Text(L(metric == .volume ? series.label : metric.rawValue))
                Spacer(minLength: 4)
                Text("\(series.caption(focused)) · \(metricValue(bars[focused].1))")
                    .foregroundStyle(Theme.accent).monospacedDigit()
            }
            .font(.strain(size: 12, weight: .semibold)).foregroundStyle(Color.ink.opacity(0.65))
            Chart {
                ForEach(bars.indices, id: \.self) { idx in
                    BarMark(x: .value(L("Период"), String(idx)), y: .value(L(metric.rawValue), bars[idx].1))
                        .foregroundStyle(Theme.accent.opacity(volumeBarOpacity(idx: idx, isPeak: idx == peak)))
                        .cornerRadius(5)
                        .accessibilityLabel(Text(series.caption(idx)))
                        .accessibilityValue(Text(metricValue(bars[idx].1)))
                }
                if positive.count >= 2 {
                    RuleMark(y: .value(L("Среднее"), average))
                        .foregroundStyle(Color.ink.opacity(0.3))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
            .chartYScale(domain: 0...bars[peak].1)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartXSelection(value: $selectedVolumeBar)
            .sensoryFeedback(.selection, trigger: selectedVolumeBar)
            .frame(height: 110)
            HStack(spacing: 0) {
                ForEach(series.tickIndices, id: \.self) { idx in
                    if idx != 0 { Spacer(minLength: 3) }
                    Text(series.caption(idx))
                        .font(.strain(size: 10, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.6))
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
    }

    private func volumeBarOpacity(idx: Int, isPeak: Bool) -> Double {
        if let selected = selectedVolumeBar {
            return selected == "\(idx)" ? 1 : 0.30
        }
        return isPeak ? 1 : 0.72
    }

    private func periodStat(_ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.strain(size: 18, weight: .heavy, design: Theme.fontDesign))
                .monospacedDigit()
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
                .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: value)
            Text(L(title))
                .font(.strain(size: 11))
                .foregroundStyle(Color.ink.opacity(0.45))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func duration(_ seconds: Int) -> String {
        guard seconds > 0 else { return "—" }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours > 0 {
            return minutes > 0 ? "\(hours) ч \(minutes) м" : "\(hours) ч"
        }
        return "\(max(1, minutes)) мин"
    }

    // MARK: - Карточка «Замеры и фото»

    private var bodyWeightSummaryCard: some View {
        Button {
            showingWeightSheet = true
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L("Замеры веса"))
                        .font(.strain(size: 14, weight: .bold))
                        .foregroundStyle(.ink)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.3))
                }

                // Мини-график последних замеров; пока замеров мало — пунктир.
                let points = Array(profile.bodyWeightSeries.suffix(12))
                Group {
                    if points.count > 1 {
                        Chart(points) { item in
                            LineMark(x: .value("Дата", item.date), y: .value("Вес", item.weight))
                                .foregroundStyle(Theme.accent)
                                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                                .interpolationMethod(.catmullRom)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .chartXAxis(.hidden)
                        .chartYAxis(.hidden)
                    } else {
                        ZStack {
                            Line()
                                .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                                .foregroundStyle(Color.ink.opacity(0.18))
                                .frame(height: 2)
                            Circle()
                                .fill(Theme.accent)
                                .frame(width: 8, height: 8)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .opacity(points.isEmpty ? 0 : 1)
                        }
                    }
                }
                .frame(height: 44)

                VStack(alignment: .leading, spacing: 2) {
                    if let weight = profile.latestBodyWeight {
                        Text(WeightFormat.kilogramsPrecise(weight))
                            .font(.strain(size: 20, weight: .bold, design: Theme.fontDesign))
                            .foregroundStyle(.ink)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: weight)
                        Text(L("Текущий вес"))
                            .font(.strain(size: 11))
                            .foregroundStyle(Color.ink.opacity(0.45))
                    } else {
                        Text(L("— кг"))
                            .font(.strain(size: 20, weight: .bold, design: Theme.fontDesign))
                            .foregroundStyle(.ink)
                        Text(L("Нужен первый замер"))
                            .font(.strain(size: 11))
                            .foregroundStyle(Color.ink.opacity(0.45))
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressableStyle(scale: 0.985))
        .zoomSource("weight", in: progressZoom, cornerRadius: 20)
    }

    // MARK: - Карточка «Сила» (Рекорды)

    private var strengthRecordsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L("Сила"))
                    .font(.strain(size: 17, weight: .bold))
                    .foregroundStyle(.ink)
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: "medal.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.ink.opacity(0.65))
                    Text(L("Рекорды"))
                        .font(.strain(size: 13, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.75))
                }
            }

            VStack(spacing: 10) {
                recordRow(name: "Приседания", fallback: profile.squat5RM, icon: "figure.strengthtraining.functional")
                recordRow(name: "Жим лёжа", fallback: profile.bench5RM, icon: "figure.strengthtraining.traditional")
                recordRow(name: "Становая тяга", fallback: profile.deadlift5RM, icon: "figure.stand")
            }
        }
        .padding(18)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// Рекорд — лучший записанный подход движения. Пока подходов нет —
    /// максимум из настроек, с честной подписью.
    private func recordRow(name: String, fallback: Double, icon: String) -> some View {
        let best = profile.history(forExerciseNamed: name)
            .flatMap(\.entries)
            .max { ($0.weight, $0.reps) < ($1.weight, $1.reps) }
        return HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 32, height: 32)
                .background(Color.ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.strain(size: 14, weight: .semibold))
                    .foregroundStyle(.ink)
                Text(best == nil ? L("максимум из настроек") : L("лучший подход"))
                    .font(.strain(size: 11))
                    .foregroundStyle(Color.ink.opacity(0.4))
            }

            Spacer()

            Text(best.map { "\(WeightFormat.kilogramsPrecise($0.weight)) × \($0.reps)" } ?? WeightFormat.kilogramsPrecise(fallback))
                .font(.strain(size: 15, weight: .bold, design: Theme.fontDesign))
                .monospacedDigit()
                .foregroundStyle(Theme.accentGradient)
        }
    }
}

// MARK: - Экран детализации «Группы мышц»

struct MuscleGroupsDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var profile: ProgramProfile

    var body: some View {
        let data = MuscleGroupAnalytics.calculate(for: profile)

        return ScreenNavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Большая радарная диаграмма
                    CardView(padding: 20) {
                        VStack(spacing: 16) {
                            Text(L("Баланс распределения нагрузки"))
                                .font(.strain(size: 16, weight: .bold))
                                .foregroundStyle(.ink)

                            ZStack {
                                RadarWebShape(levels: 4, sides: MuscleCategory.allCases.count)
                                    .stroke(Color.ink.opacity(0.12), lineWidth: 1)

                                RadarDataShape(values: data.radarValues)
                                    .fill(Theme.accent.opacity(0.25))

                                RadarDataShape(values: data.radarValues)
                                    .stroke(Theme.accent, lineWidth: 2)
                            }
                            .frame(height: 160)
                            .padding(.vertical, 8)

                            Text(data.subtitle)
                                .font(.strain(size: 12))
                                .foregroundStyle(Color.ink.opacity(0.6))
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    // Список групп мышц
                    VStack(spacing: 12) {
                        ForEach(data.items) { group in
                            CardView(padding: 16, spacing: 10) {
                                HStack(spacing: 12) {
                                    Image(systemName: group.category.icon)
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(Theme.accent)
                                        .frame(width: 36, height: 36)
                                        .background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(group.category.rawValue)
                                            .font(.strain(size: 15, weight: .bold))
                                            .foregroundStyle(.ink)
                                        Text(group.exercises)
                                            .font(.strain(size: 11))
                                            .foregroundStyle(Color.ink.opacity(0.45))
                                            .lineLimit(1)
                                    }

                                    Spacer(minLength: 8)

                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text("\(group.percentage)%")
                                            .font(.strain(size: 15, weight: .bold, design: Theme.fontDesign))
                                            .foregroundStyle(Theme.accent)
                                        Text(L("\(group.sets) подх."))
                                            .font(.strain(size: 11))
                                            .foregroundStyle(Color.ink.opacity(0.45))
                                    }
                                }

                                // Полоса прогресса
                                GeometryReader { barProxy in
                                    ZStack(alignment: .leading) {
                                        Capsule()
                                            .fill(Color.ink.opacity(0.08))
                                            .frame(height: 6)

                                        Capsule()
                                            .fill(Theme.accentGradient)
                                            .frame(width: max(6, barProxy.size.width * CGFloat(group.percentage) / 100.0), height: 6)
                                    }
                                }
                                .frame(height: 6)
                            }
                        }
                    }

                    Spacer(minLength: 30)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Группы мышц"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Готово")) { dismiss() }
                        .font(.strain(size: 16, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }
}

// MARK: - Аналитика и расчёт баланса групп мышц

enum MuscleCategory: String, CaseIterable, Identifiable {
    case chest = "Грудь (Пекторальные)"
    case back = "Спина (Широчайшие и трапеции)"
    case legs = "Ноги (Квадрицепсы и бицепс бедра)"
    case shoulders = "Плечи (Дельты)"
    case arms = "Руки (Бицепс и трицепс)"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .chest: return "figure.strengthtraining.traditional"
        case .back: return "figure.rower"
        case .legs: return "figure.run"
        case .shoulders: return "figure.boxing"
        case .arms: return "dumbbell.fill"
        }
    }

    static func categorize(exerciseName: String) -> MuscleCategory {
        let name = exerciseName.lowercased()

        // Ноги
        if name.contains("присед") || name.contains("ног") || name.contains("выпад") ||
           name.contains("квадрицепс") || name.contains("бицепс бедр") || name.contains("голен") ||
           name.contains("икр") || name.contains("гакк") || name.contains("румынск") {
            return .legs
        }

        // Плечи (важно проверять жим стоя / армейский жим до общего жима)
        if name.contains("армейск") || name.contains("жим стоя") || name.contains("жим сидя") ||
           name.contains("махи") || name.contains("дельт") || name.contains("плеч") ||
           name.contains("к подбородку") {
            return .shoulders
        }

        // Руки
        if name.contains("бицепс") || name.contains("трицепс") || name.contains("француз") ||
           name.contains("молот") || name.contains("сгибан") || name.contains("разгибан") ||
           name.contains("брусь") {
            return .arms
        }

        // Спина
        if name.contains("тяг") || name.contains("станов") || name.contains("подтягиван") ||
           name.contains("спин") || name.contains("широчайш") || name.contains("трапеци") ||
           name.contains("блок") || name.contains("гиперэкстенз") || name.contains("пулловер") {
            return .back
        }

        // Грудь
        if name.contains("жим") || name.contains("груд") || name.contains("наклон") ||
           name.contains("отжиман") || name.contains("пекторал") || name.contains("кроссовер") ||
           name.contains("разводк") || name.contains("бабочк") {
            return .chest
        }

        return .chest
    }
}

struct MuscleGroupDisplayItem: Identifiable {
    var id: String { category.id }
    let category: MuscleCategory
    let sets: Int
    let percentage: Int
    let exercises: String
    let radarValue: CGFloat
}

struct MuscleGroupAnalytics {
    static func calculate(for profile: ProgramProfile) -> (items: [MuscleGroupDisplayItem], radarValues: [CGFloat], subtitle: String) {
        var groupSets: [MuscleCategory: Int] = [:]
        var groupExercises: [MuscleCategory: Set<String>] = [:]

        for cat in MuscleCategory.allCases {
            groupSets[cat] = 0
            groupExercises[cat] = []
        }

        // 1. Проверяем фактически выполненные подходы из setLog
        let idToName = PersonalRecords.names(for: profile)

        var loggedSetsCount = 0
        // Группа по названию — один раз на упражнение, а не на каждый подход:
        // разбор названия — два десятка поисков подстроки.
        var categories: [String: MuscleCategory] = [:]
        for (key, _) in profile.setLog {
            let parts = key.split(separator: "|")
            guard parts.count >= 2 else { continue }
            let exId = String(parts[1])
            let exName = idToName[exId] ?? exId
            let cat = categories[exName] ?? MuscleCategory.categorize(exerciseName: exName)
            categories[exName] = cat
            groupSets[cat, default: 0] += 1
            groupExercises[cat, default: []].insert(exName)
            loggedSetsCount += 1
        }

        let isBasedOnHistory = loggedSetsCount >= 3

        // 2. Если выполненных подходов мало или нет — считаем нагрузку по текущему плану тренировок
        if !isBasedOnHistory {
            for cat in MuscleCategory.allCases {
                groupSets[cat] = 0
                groupExercises[cat] = []
            }

            for week in profile.workoutPlan.weeks {
                for day in week.days {
                    let exercises = profile.exercises(day: day, benchSession: nil)
                    for ex in exercises {
                        let cat = MuscleCategory.categorize(exerciseName: ex.name)
                        groupSets[cat, default: 0] += max(ex.sets, 1)
                        groupExercises[cat, default: []].insert(ex.name)
                    }
                }
            }
        }

        let totalSets = groupSets.values.reduce(0, +)
        let maxSets = max(1, groupSets.values.max() ?? 1)

        let items: [MuscleGroupDisplayItem] = MuscleCategory.allCases.map { cat in
            let sets = groupSets[cat] ?? 0
            let pct = totalSets > 0 ? Int(round(Double(sets) / Double(totalSets) * 100)) : 0
            let exList = (groupExercises[cat] ?? []).sorted()
            let exString = exList.isEmpty ? "Базовые движения" : exList.prefix(3).joined(separator: ", ")
            let radarVal = max(0.18, CGFloat(sets) / CGFloat(maxSets))

            return MuscleGroupDisplayItem(
                category: cat,
                sets: sets,
                percentage: pct,
                exercises: exString,
                radarValue: radarVal
            )
        }
        .sorted { $0.sets > $1.sets }

        let radarValues = MuscleCategory.allCases.map { cat -> CGFloat in
            let sets = groupSets[cat] ?? 0
            return max(0.2, CGFloat(sets) / CGFloat(maxSets))
        }

        let subtitle = isBasedOnHistory
            ? "На основе \(loggedSetsCount) выполненных подходов в вашей истории."
            : "На основе распределения упражнений в текущей программе."

        return (items, radarValues, subtitle)
    }
}

// MARK: - Вспомогательные формы для Радарной диаграммы

struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

struct RadarWebShape: Shape {
    let levels: Int
    var sides: Int = 5

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let sides = max(3, self.sides)
        let angleStep = (2 * CGFloat.pi) / CGFloat(sides)

        // Осевые линии
        for i in 0..<sides {
            let angle = CGFloat(i) * angleStep - CGFloat.pi / 2
            let point = CGPoint(
                x: center.x + radius * cos(angle),
                y: center.y + radius * sin(angle)
            )
            path.move(to: center)
            path.addLine(to: point)
        }

        // Концентрические сетки паутины
        for level in 1...levels {
            let currentRadius = radius * (CGFloat(level) / CGFloat(levels))
            for i in 0..<sides {
                let angle = CGFloat(i) * angleStep - CGFloat.pi / 2
                let point = CGPoint(
                    x: center.x + currentRadius * cos(angle),
                    y: center.y + currentRadius * sin(angle)
                )
                if i == 0 {
                    path.move(to: point)
                } else {
                    path.addLine(to: point)
                }
            }
            path.closeSubpath()
        }

        return path
    }
}

struct RadarDataShape: Shape {
    let values: [CGFloat] // Значения от 0.0 до 1.0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard !values.isEmpty else { return path }

        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let sides = values.count
        let angleStep = (2 * CGFloat.pi) / CGFloat(sides)

        for i in 0..<sides {
            let val = min(1.0, max(0.1, values[i]))
            let angle = CGFloat(i) * angleStep - CGFloat.pi / 2
            let currentRadius = radius * val
            let point = CGPoint(
                x: center.x + currentRadius * cos(angle),
                y: center.y + currentRadius * sin(angle)
            )

            if i == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        return path
    }
}

private enum WeeklyMuscleVolume {
    struct Item: Identifiable {
        let id: String
        let title: String
        let sets: Int
    }

    static func calculate(for profile: ProgramProfile, now: Date = Date()) -> [Item] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now
        let recentKeys = Set(profile.completionLog.filter { $0.date >= cutoff }.map(\.key))
        var counts: [String: Int] = ["chest": 0, "back": 0, "legs": 0, "shoulders": 0, "arms": 0, "abs": 0]
        guard !recentKeys.isEmpty else {
            return ordered(counts)
        }

        let idToName = PersonalRecords.names(for: profile)

        for (key, _) in profile.setLog {
            let parts = key.split(separator: "|")
            guard parts.count >= 2 else { continue }
            let dayKey = String(parts[0])
            guard recentKeys.contains(dayKey) else { continue }
            let exId = String(parts[1])
            let name = idToName[exId] ?? exId
            let bucket = classify(name, custom: profile.customExercises)
            counts[bucket, default: 0] += 1
        }
        return ordered(counts)
    }

    private static func ordered(_ counts: [String: Int]) -> [Item] {
        [
            ("chest", "Грудь"),
            ("back", "Спина"),
            ("legs", "Ноги"),
            ("shoulders", "Плечи"),
            ("arms", "Руки"),
            ("abs", "Пресс")
        ].map { Item(id: $0.0, title: $0.1, sets: counts[$0.0] ?? 0) }
    }

    private static func classify(_ name: String, custom: [LibraryExercise]) -> String {
        if let lib = ExerciseLibrary.find(named: name, custom: custom) {
            switch lib.group {
            case "chest": return "chest"
            case "back": return "back"
            case "quads", "hamstrings", "glutes", "calves": return "legs"
            case "shoulders": return "shoulders"
            case "biceps", "triceps", "forearms": return "arms"
            case "abs": return "abs"
            default: break
            }
        }
        let lower = name.lowercased()
        if lower.contains("пресс") || lower.contains("скруч") || lower.contains("планк") || lower.contains("ног в висе") {
            return "abs"
        }
        switch MuscleCategory.categorize(exerciseName: name) {
        case .chest: return "chest"
        case .back: return "back"
        case .legs: return "legs"
        case .shoulders: return "shoulders"
        case .arms: return "arms"
        }
    }
}

struct ProgressMuscleDetails: View {
    @Bindable var profile: ProgramProfile
    @Namespace private var progressZoom
    @State private var showingMuscleSheet = false
    @State private var radarRevealed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 14) {
            weeklyMuscleSetsCard
            muscleGroupsRadarCard
        }
        .onAppear { radarRevealed = true }
        .zoomScreen(isPresented: $showingMuscleSheet, sourceID: "muscles", in: progressZoom) {
            MuscleGroupsDetailSheet(profile: profile)
        }
    }

    // MARK: - Карточка «Группы мышц» (Радарная диаграмма)

    private var muscleGroupsRadarCard: some View {
        let muscleData = MuscleGroupAnalytics.calculate(for: profile)
        return Button {
            showingMuscleSheet = true
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("Группы мышц"))
                        .font(.strain(size: 14, weight: .bold))
                        .foregroundStyle(.ink)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.3))
                }

                // Радарная диаграмма (Spider web) с динамическими данными
                ZStack {
                    RadarWebShape(levels: 3, sides: MuscleCategory.allCases.count)
                        .stroke(Color.ink.opacity(0.12), lineWidth: 1)

                    RadarDataShape(values: radarRevealed ? muscleData.radarValues : Array(repeating: 0, count: MuscleCategory.allCases.count))
                        .fill(Theme.accent.opacity(0.25))

                    RadarDataShape(values: radarRevealed ? muscleData.radarValues : Array(repeating: 0, count: MuscleCategory.allCases.count))
                        .stroke(Theme.accent, lineWidth: 1.6)
                }
                .frame(height: 56)
                .padding(.vertical, 4)
                .animation(Motion.maybe(Motion.card, reduce: reduceMotion), value: radarRevealed)

                Text(L("Баланс нагрузки"))
                    .font(.strain(size: 11))
                    .foregroundStyle(Color.ink.opacity(0.45))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressableStyle(scale: 0.985))
        .zoomSource("muscles", in: progressZoom, cornerRadius: 20)
    }

    // MARK: - Подходы за неделю по группам мышц

    private var weeklyMuscleSetsCard: some View {
        let rows = WeeklyMuscleVolume.calculate(for: profile)
        let total = rows.reduce(0) { $0 + $1.sets }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("Подходы за неделю"))
                    .font(.strain(size: 16, weight: .bold))
                    .foregroundStyle(.ink)
                Spacer()
                Text(L("\(total) подх."))
                    .font(.strain(size: 13, weight: .bold, design: Theme.fontDesign))
                    .foregroundStyle(total > 0 ? Theme.accent : Color.ink.opacity(0.45))
            }

            if total == 0 {
                Text(L("Завершённых тренировок за последние 7 дней пока нет — здесь появится распределение рабочих подходов по группам мышц."))
                    .font(.strain(size: 13))
                    .foregroundStyle(Color.ink.opacity(0.5))
            } else {
                VStack(spacing: 9) {
                    ForEach(rows) { row in
                        HStack(spacing: 10) {
                            Text(L(row.title))
                                .font(.strain(size: 13, weight: .semibold))
                                .foregroundStyle(.ink)
                                .frame(width: 72, alignment: .leading)
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color.ink.opacity(0.08))
                                        .frame(height: 6)
                                    Capsule()
                                        .fill(row.sets >= 10 ? Theme.accentGradient : LinearGradient(colors: [Theme.accent.opacity(0.75)], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: row.sets > 0 ? max(8, geo.size.width * min(1.0, CGFloat(row.sets) / 20.0)) : 0, height: 6)
                                }
                            }
                            .frame(height: 6)
                            Text("\(row.sets)")
                                .font(.strain(size: 13, weight: .bold, design: Theme.fontDesign))
                                .foregroundStyle(row.sets > 0 ? .ink : Color.ink.opacity(0.35))
                                .monospacedDigit()
                                .frame(width: 28, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

}

private struct ProgressGoalCard: View {
    let profile: ProgramProfile
    let open: () -> Void
    @AppStorage private var saved: Data

    init(profile: ProgramProfile, open: @escaping () -> Void) {
        self.profile = profile
        self.open = open
        _saved = AppStorage(wrappedValue: Data(), "goal32-" + profile.profileID.uuidString)
    }

    var body: some View {
        let goal = try? JSONDecoder().decode(BetaGoal.self, from: saved)
        Button(action: open) {
            VStack(spacing: 10) {
                HStack {
                    Image(systemName: "scope").foregroundStyle(Theme.accent)
                    Text(L("Моя цель")).font(.strain(size: 15, weight: .bold))
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
                if let goal {
                    let current = goal.current(profile)
                    HStack {
                        Text(L(goal.kind.rawValue))
                        Spacer()
                        Text("\(BetaFormat.number(current)) / \(BetaFormat.number(goal.target)) \(L(goal.kind.unit))")
                    }
                    .font(.strain(size: 13, weight: .semibold))
                    ProgressView(value: goal.progress(current)).tint(Theme.accent)
                }
            }
            .foregroundStyle(Color.ink).padding(16)
            .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.pressable)
    }
}

/// Столбики и числа сводки всегда охватывают одни и те же даты.
/// Дни без записей не сдвигают остальные недели друг к другу.
struct ProgressVolumeSeries {
    let records: [CompletionRecord]
    let bars: [(Date, Double)]
    let timeBars: [(Date, Double)]
    let countBars: [(Date, Double)]
    let unit: Calendar.Component

    init(records all: [CompletionRecord], tonnage: [String: Double], period: String,
         now: Date = Date(), calendar: Calendar = .current) {
        let cal = WorkoutScheduler.trainingCalendar(calendar)
        let today = cal.startOfDay(for: now)
        let first = all.map(\.date).min() ?? today
        let start: Date
        if period == "Эта неделя" {
            start = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
            unit = .day
        } else if let months = ["1 месяц": 1, "3 месяца": 3, "6 месяцев": 6][period] {
            start = cal.date(byAdding: .month, value: -months, to: today) ?? today
            unit = months > 3 ? .month : .weekOfYear
        } else {
            start = min(today, cal.startOfDay(for: first))
            unit = (cal.dateComponents([.month], from: start, to: today).month ?? 0) >= 24 ? .year : .month
        }
        let end = cal.date(byAdding: .day, value: 1, to: today) ?? now
        records = all.filter { $0.date >= start && $0.date < end }
        var times: [Date: Double] = [:]
        var counts: [Date: Double] = [:]
        var totals: [Date: Double] = [:]
        for record in records {
            let key = cal.dateInterval(of: unit, for: record.date)?.start ?? today
            times[key, default: 0] += Double(max(0, record.durationSeconds ?? 0))
            counts[key, default: 0] += 1
            totals[key, default: 0] += tonnage[record.key] ?? 0
        }
        var result: [(Date, Double)] = []
        var durations: [(Date, Double)] = []
        var workouts: [(Date, Double)] = []
        var cursor = cal.dateInterval(of: unit, for: start)?.start ?? start
        while cursor <= today {
            durations.append((max(start, cursor), times[cursor] ?? 0))
            workouts.append((max(start, cursor), counts[cursor] ?? 0))
            result.append((max(start, cursor), totals[cursor] ?? 0))
            guard let next = cal.date(byAdding: unit, value: 1, to: cursor), next > cursor else { break }
            cursor = next
        }
        timeBars = durations
        countBars = workouts
        bars = result
    }

    var label: String {
        switch unit {
        case .day: "Объём по дням"
        case .weekOfYear: "Объём по неделям"
        case .year: "Объём по годам"
        default: "Объём по месяцам"
        }
    }

    var insight: String? {
        let times = records.compactMap(\.durationSeconds).filter { $0 > 0 }
        guard times.count > 1 else { return nil }
        let minutes = max(1, Int((Double(times.reduce(0, +)) / Double(times.count) / 60).rounded()))
        return L("Средняя тренировка") + " · \(minutes) " + L("мин")
    }

    var tickIndices: [Int] {
        let last = bars.count - 1
        return last < 5 ? Array(bars.indices) : [0, last / 3, last * 2 / 3, last]
    }

    func caption(_ index: Int) -> String {
        let date = bars[index].0
        let cal = Calendar.current
        if unit == .year { return String(cal.component(.year, from: date)) }
        if unit == .month {
            return String(format: "%02d.%02d", cal.component(.month, from: date), cal.component(.year, from: date) % 100)
        }
        return RuDate.shortDayMonth(date)
    }
}

struct StrainSegments<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { item in
                Button {
                    withAnimation(reduce ? nil : .easeOut(duration: 0.18)) { selection = item }
                } label: {
                    Text(label(item)).font(.strain(size: 14, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(selection == item ? 1 : 0.68))
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if item == selection {
                                RoundedRectangle(cornerRadius: 9).fill(Color.tone(0.19))
                                    .matchedGeometryEffect(id: "selection", in: highlight)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressableQuiet)
                .accessibilityAddTraits(item == selection ? .isSelected : [])
            }
        }
        .padding(3).background(Color.tone(0.105), in: RoundedRectangle(cornerRadius: 12))
    }
}
