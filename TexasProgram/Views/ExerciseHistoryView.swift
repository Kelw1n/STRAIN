import Charts
import SwiftUI

// The same movement can appear in several blocks of one workout. Group only
// the chart and summary, leaving per-exercise histories intact for programming.
private func workoutPoints(_ points: [ExerciseHistoryPoint]) -> [ExerciseHistoryPoint] {
    var positions: [String: Int] = [:]
    var result: [ExerciseHistoryPoint] = []
    for point in points {
        let key = point.archiveKey.map { "past:" + (SetKeyParts.dayKey(from: $0) ?? $0) } ?? point.id
        if let index = positions[key] {
            let first = result[index]
            let planned = [first.planned, point.planned].compactMap { $0 }.max()
            result[index] = ExerciseHistoryPoint(week: first.week, day: first.day, planned: planned,
                entries: first.entries + point.entries, archiveKey: first.archiveKey)
        } else {
            positions[key] = result.count
            result.append(point)
        }
    }
    return result
}

/// Весь путь одного движения по текущему циклу.
///
/// Записанные подходы копились ради этого экрана: без него они лежат по дням
/// и увидеть, что присед за десять недель прибавил двадцать кило, нельзя.
struct ExerciseHistoryView: View {
    @Bindable var profile: ProgramProfile
    let name: String

    var body: some View {
        // Build history once. Summary, chart and lazy rows share the same result.
        ExerciseHistoryContent(profile: profile, name: name, points: workoutPoints(profile.fullHistory(forExerciseNamed: name)))
    }
}

private struct ExerciseHistoryContent: View {
    @Bindable var profile: ProgramProfile
    let name: String
    let points: [ExerciseHistoryPoint]
    @State private var selectedPosition: Int?

    private var scrubbedPoint: (position: Int, point: ExerciseHistoryPoint)? {
        guard let selectedPosition, !points.isEmpty else { return nil }
        let items = points.enumerated().map { idx, point in
            (position: idx + 1, point: point)
        }
        return items.min(by: { abs($0.position - selectedPosition) < abs($1.position - selectedPosition) })
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                if points.isEmpty {
                    empty.appearIn(0)
                } else {
                    summary.appearIn(0)
                    chart.appearIn(1).softScroll()
                    ForEach(Array(points.enumerated()), id: \.element.id) { index, point in
                        row(point).appearIn(index + 2).softScroll()
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .screenBackground()
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var empty: some View {
        CardView {
            Text(L("Здесь пока пусто"))
                .font(.strain(.headline))
            Text(L("Нажми на счётчик подходов справа в карточке упражнения — или удерживай кружок. Ещё быстрее: «Всё прошло по плану» под таймером отдыха закрывает день плановыми весами."))
                .font(.strain(.footnote)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Первый и последний рабочий вес: главный ответ этого экрана.
    private var summary: some View {
        let first = points.first?.best ?? 0
        let last = points.last?.best ?? 0
        let delta = last - first
        return HighlightCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(L("ЛУЧШИЙ ПОДХОД"))
                    .font(.strain(.caption2, weight: .bold)).tracking(1.3)
                    .foregroundStyle(Theme.accentGradient)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(WeightFormat.kilogramsPrecise(last))
                        .font(.strain(size: 38, weight: .bold, design: Theme.fontDesign))
                        .contentTransition(.numericText())
                    if delta != 0 {
                        Text((delta > 0 ? "+" : "") + WeightFormat.kilogramsPrecise(delta))
                            .font(.strain(.subheadline, weight: .bold).monospacedDigit())
                            .foregroundStyle(delta > 0 ? Theme.success : Theme.record)
                    }
                }
                Text(delta > 0
                     ? L("было \(WeightFormat.kilogramsPrecise(first)) — за \(points.count) \(workoutWord(points.count))")
                     : L("записано \(points.count) \(workoutWord(points.count))"))
                    .font(.strain(.caption)).foregroundStyle(.secondary)

                HStack(spacing: 18) {
                    stat("Всего подходов", "\(points.reduce(0) { $0 + $1.entries.count })")
                    stat("Повторов", "\(points.reduce(0) { $0 + $1.totalReps })")
                    stat("Тоннаж", WeightFormat.tonnage(points.reduce(0) { $0 + $1.tonnage }))
                }
                .padding(.top, 2)
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.strain(.subheadline, weight: .bold).monospacedDigit())
            Text(title).font(.strain(.caption2)).foregroundStyle(.secondary)
        }
    }

    /// План линией, факт точками: видно и то, что назначено, и то, что вышло.
    private var chart: some View {
        let acrossCycles = points.contains { $0.archiveKey != nil }
        let picked = scrubbedPoint
        return CardView {
            if let picked {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(WeightFormat.kilogramsPrecise(picked.point.best))
                        .font(.strain(size: 20, weight: .heavy, design: Theme.fontDesign))
                        .foregroundStyle(Theme.accent)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(Motion.snappy, value: picked.point.best)
                    Text(picked.point.archiveKey == nil
                         ? profile.historyTitle(week: picked.point.week, day: picked.point.day)
                         : L("Прошлый цикл · Неделя \(picked.point.week), день \(picked.point.day)"))
                        .font(.strain(.caption, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                }
            } else {
                Text(L("Вес по тренировкам")).font(.strain(.title3, weight: .bold))
            }
            Chart {
                ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                    let position = index + 1
                    if let planned = point.planned {
                        LineMark(
                            x: .value("Тренировка", position),
                            y: .value("План", planned),
                            series: .value("Ряд", "план")
                        )
                        .foregroundStyle(Color.secondary.opacity(0.55))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 3]))
                    }
                    AreaMark(
                        x: .value("Тренировка", position),
                        y: .value("Факт", point.best)
                    )
                    .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom))
                    LineMark(
                        x: .value("Тренировка", position),
                        y: .value("Факт", point.best),
                        series: .value("Ряд", "факт")
                    )
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    PointMark(
                        x: .value("Тренировка", position),
                        y: .value("Факт", point.best)
                    )
                    .foregroundStyle(Theme.accentGradient)
                    .symbolSize(70)
                }
                if let picked {
                    RuleMark(x: .value("Тренировка", picked.position))
                        .foregroundStyle(Theme.accent.opacity(0.55))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    PointMark(
                        x: .value("Тренировка", picked.position),
                        y: .value("Факт", picked.point.best)
                    )
                    .foregroundStyle(Theme.accent.opacity(0.25))
                    .symbolSize(200)
                    PointMark(
                        x: .value("Тренировка", picked.position),
                        y: .value("Факт", picked.point.best)
                    )
                    .foregroundStyle(Theme.accent)
                    .symbolSize(85)
                }
            }
            .chartXSelection(value: $selectedPosition)
            .sensoryFeedback(.selection, trigger: picked.map { "\($0.point.week)-\($0.point.day)-\($0.position)" })
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine().foregroundStyle(Color.primary.opacity(0.08))
                    AxisValueLabel {
                        if let weight = value.as(Double.self) {
                            Text(WeightFormat.kilogramsPrecise(weight)).font(.strain(.caption2))
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: min(points.count, 8))) { value in
                    AxisValueLabel {
                        if let session = value.as(Int.self), points.indices.contains(session - 1) {
                            let label = acrossCycles ? "\(session)" : "\(points[session - 1].week)"
                            Text(label).font(.strain(.caption2))
                        }
                    }
                }
            }
            .frame(height: 190)
            HStack(spacing: 14) {
                legend(color: AnyShapeStyle(Theme.accentGradient), text: "факт")
                legend(color: AnyShapeStyle(Color.secondary.opacity(0.55)), text: "план")
            }
        }
    }

    private func legend(color: AnyShapeStyle, text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.strain(.caption2)).foregroundStyle(.secondary)
        }
    }

    private func row(_ point: ExerciseHistoryPoint) -> some View {
        CardView(padding: 14, spacing: 8) {
            HStack {
                Text(point.archiveKey == nil
                     ? profile.historyTitle(week: point.week, day: point.day)
                     : L("Прошлый цикл · Неделя \(point.week), день \(point.day)"))
                    .font(.strain(.subheadline, weight: .semibold))
                Spacer(minLength: 8)
                Text(WeightFormat.kilogramsPrecise(point.best))
                    .font(.strain(.subheadline, weight: .bold).monospacedDigit())
                    .foregroundStyle(Theme.accentGradient)
            }
            Text(point.entries.map { "\($0.reps)×\(WeightFormat.kilogramsPrecise($0.weight))" }.joined(separator: "   "))
                .font(.strain(.footnote).monospacedDigit())
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let planned = point.planned, planned != point.best {
                Text(L("по плану было \(WeightFormat.kilogramsPrecise(planned))"))
                    .font(.strain(.caption2))
                    .foregroundStyle(point.best < planned ? Theme.warning : Theme.success)
            }
        }
    }

    private func workoutWord(_ count: Int) -> String {
        RuPlural.word(count, "тренировку", "тренировки", "тренировок")
    }
}

/// Список движений, по которым есть записи, — вход в историю с экрана прогресса.
struct ExerciseHistoryList: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var profile: ProgramProfile

    @State private var confirming = false
    @State private var filledMessage: String?

    var body: some View {
        let history = profile.allCyclesHistoryByName()
        let names = history.names
        let subtitles = history.points.mapValues { subtitle(for: workoutPoints($0)) }
        let pending = profile.backfillableWorkouts
        ScrollView {
            LazyVStack(spacing: 12) {
                if pending > 0 {
                    backfillCard(pending).appearIn(0)
                }
                if let filledMessage {
                    Text(filledMessage)
                        .font(.strain(.footnote))
                        .foregroundStyle(Theme.success)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                if names.isEmpty {
                    CardView {
                        Text(L("Записей пока нет")).font(.strain(.headline))
                        Text(L("Нажми на счётчик подходов в карточке упражнения и впиши, сколько получилось. Как появятся записи, движения соберутся сюда."))
                            .font(.strain(.footnote)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .appearIn(0)
                }
                ForEach(Array(names.enumerated()), id: \.element) { index, name in
                    NavigationLink(value: HistoryExercise(name: name)) {
                        CardView(padding: 15, spacing: 6) {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(name).font(.strain(.subheadline, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Text(subtitles[name] ?? L("нет записей")).font(.strain(.caption)).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.pressable)
                    .appearIn(index)
                    .softScroll()
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .screenBackground()
        .navigationTitle(L("История"))
        .navigationBarTitleDisplayMode(.inline)
        // Переход по значению: так вкладка может вернуться к началу, сбросив путь.
        .navigationDestination(for: HistoryExercise.self) { item in
            ExerciseHistoryView(profile: profile, name: item.name).strainBackButton()
        }
    }

    private struct HistoryExercise: Hashable {
        let name: String
    }

    private func subtitle(for points: [ExerciseHistoryPoint]) -> String {
        guard let best = points.map(\.best).max() else { return "нет записей" }
        return "\(points.count) трен. · лучший \(WeightFormat.kilogramsPrecise(best))"
    }

    /// Предложение достроить историю по уже проставленным отметкам.
    ///
    /// Показываем только когда есть что достраивать, и спрашиваем: это всё-таки
    /// запись данных за человека, пусть и по его же отметкам.
    private func backfillCard(_ pending: Int) -> some View {
        HighlightCard {
            VStack(alignment: .leading, spacing: 10) {
                Label(L("Есть отмеченные тренировки"), systemImage: "clock.arrow.circlepath")
                    .font(.strain(.subheadline, weight: .bold))
                Text(L("\(pending) \(workoutWord(pending)) отмечено, но веса в них не записаны. Можно проставить плановые — история посчитается задним числом."))
                    .font(.strain(.footnote)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    confirming = true
                } label: {
                    Text(L("Заполнить по отметкам"))
                        .font(.strain(.subheadline, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Theme.accentGradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                .buttonStyle(.pressable)
            }
        }
        .confirmationDialog(L("Заполнить историю плановыми весами?"),
                            isPresented: $confirming, titleVisibility: .visible) {
            Button(L("Заполнить")) {
                let filled = profile.backfillHistoryFromMarks()
                withAnimation(Motion.maybe(Motion.card, reduce: reduceMotion)) {
                    filledMessage = "Заполнено \(filled) \(workoutWord(filled)). Что помнишь иначе — поправь через счётчик подходов."
                }
            }
            Button(L("Отмена"), role: .cancel) {}
        } message: {
            Text(L("Возьмутся веса из плана этих недель. Там, где ты уже вводил свои числа, ничего не изменится. Упражнения без веса в плане — по РПЕ и на количество — пропустятся."))
        }
    }

    private func workoutWord(_ count: Int) -> String {
        RuPlural.word(count, "тренировка", "тренировки", "тренировок")
    }
}
