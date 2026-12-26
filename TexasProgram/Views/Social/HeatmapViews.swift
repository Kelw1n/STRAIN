import SwiftUI
import UIKit

// MARK: - Карта тренировок за год

/// Год тренировок клеточками, как на GitHub: колонка — неделя с понедельника,
/// свежие справа. Чем тяжелее день, тем ярче клеточка. Нажатие — какой это день.
struct ProfileHeatmapCard: View {
    /// Уровни по дням, последний — сегодня.
    let levels: [Int]
    var today: Date = Date()
    var profile: ProgramProfile? = nil
    @State private var editing: CompletionRecord?

    @State private var selected: Int?

    private static let cell: CGFloat = 12
    private static let gap: CGFloat = 3
    private static let monthsHeight: CGFloat = 16
    private static var monthNames: [String] {
        L10n.isEnglish
            ? ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
            : ["янв", "фев", "мар", "апр", "май", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
    }

    private static let dayFormatter = LocalizedDateFormat(ru: "EE, d MMMM", en: "EEE, MMMM d")

    static func color(_ level: Int) -> Color {
        switch level {
        case 1: return Theme.accent.opacity(0.3)
        case 2: return Theme.accent.opacity(0.52)
        case 3: return Theme.accent.opacity(0.76)
        case 4: return Theme.accent
        default: return Color.tone(0.16)
        }
    }

    private static func word(_ level: Int) -> String {
        switch level {
        case 1: return "тренировка"
        case 2: return "умеренный объём"
        case 3: return "большой объём"
        case 4: return "высокий объём"
        default: return "отдых"
        }
    }

    var body: some View {
        let count = TrainingHeatmap.visibleCount(today: today)
        let cells = Array(levels.suffix(count))
        let columns = (cells.count + 6) / 7
        let workouts = TrainingHeatmap.workouts(levels)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L("ГОД ТРЕНИРОВОК"))
                    .font(.strain(size: 13, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(Color.ink.opacity(0.5))
                Spacer()
                Text("\(workouts) \(RuPlural.word(workouts, "день", "дня", "дней"))")
                    .font(.strain(size: 14, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.75))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                grid(cells: cells, columns: columns)
                    .padding(.horizontal, 1)
            }
            .defaultScrollAnchor(.trailing)
            footer(cells: cells)
        }
        .padding(18)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onChange(of: levels) { _, _ in selected = nil }
        .edgeBackSheet(item: $editing) { record in
            if let profile {
                WorkoutEditSheet(profile: profile, record: record)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Дней с тренировками за год: \(workouts) \(RuPlural.word(workouts, "день", "дня", "дней"))"))
    }

    private func grid(cells: [Int], columns: Int) -> some View {
        let step = Self.cell + Self.gap
        let width = max(0, CGFloat(columns) * step - Self.gap)
        let height = Self.monthsHeight + 7 * step - Self.gap
        let labels = monthLabels(count: cells.count, columns: columns)
        return Canvas { context, _ in
            for label in labels {
                context.draw(
                    Text(label.text).font(.strain(size: 10, weight: .semibold)).foregroundColor(Color.ink.opacity(0.45)),
                    at: CGPoint(x: CGFloat(label.column) * step, y: 0),
                    anchor: .topLeading
                )
            }
            for (index, level) in cells.enumerated() {
                let rect = CGRect(x: CGFloat(index / 7) * step, y: Self.monthsHeight + CGFloat(index % 7) * step,
                                  width: Self.cell, height: Self.cell)
                let shape = Path(roundedRect: rect, cornerRadius: 3)
                context.fill(shape, with: .color(Self.color(level)))
                if index == selected {
                    context.stroke(Path(roundedRect: rect.insetBy(dx: -1.5, dy: -1.5), cornerRadius: 4), with: .color(.ink), lineWidth: 1.5)
                }
            }
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .gesture(
            SpatialTapGesture().onEnded { value in
                let column = Int(value.location.x / step)
                let row = Int((value.location.y - Self.monthsHeight) / step)
                guard value.location.y >= Self.monthsHeight, (0..<7).contains(row) else { return }
                let index = column * 7 + row
                guard cells.indices.contains(index) else { return }
                UISelectionFeedbackGenerator().selectionChanged()
                selected = selected == index ? nil : index
            }
        )
    }

    @ViewBuilder
    private func footer(cells: [Int]) -> some View {
        if let selected, cells.indices.contains(selected) {
            let date = Calendar.current.date(byAdding: .day, value: selected - (cells.count - 1), to: today) ?? today
            VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                RoundedRectangle(cornerRadius: 3).fill(Self.color(cells[selected])).frame(width: 12, height: 12)
                Text("\(Self.dayFormatter.string(from: date)) — \(Self.word(cells[selected]))")
                    .font(.strain(size: 13, weight: .semibold))
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let profile {
                let records = profile.completionLog.filter {
                    Calendar.current.isDate($0.date, inSameDayAs: date)
                }
                Text(L("По истории завершённых тренировок"))
                    .font(.strain(.caption)).foregroundStyle(.secondary)
                if records.count == 1, let only = records.first {
                    Button(L("Редактировать тренировку")) { editing = only }
                        .font(.strain(.caption, weight: .semibold))
                } else if records.count > 1 {
                    Menu(L("Редактировать тренировку")) {
                        ForEach(records) { record in
                            let label = record.week == ProgramProfile.freeWeek
                                ? (profile.freeDay(record.day)?.title ?? L("Своя тренировка"))
                                : L("Неделя \(record.week) · день \(record.day)")
                            Button(label) { editing = record }
                        }
                    }
                    .font(.strain(.caption, weight: .semibold))
                }
            }
            }
        } else {
            HStack(spacing: 4) {
                Text(L("Меньше"))
                    .font(.strain(size: 11, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.45))
                ForEach(0..<5, id: \.self) { level in
                    RoundedRectangle(cornerRadius: 3).fill(Self.color(level)).frame(width: 12, height: 12)
                }
                Text(L("Больше"))
                    .font(.strain(size: 11, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.45))
            }
        }
    }

    /// Подпись месяца над колонкой, с которой он начинается.
    private func monthLabels(count: Int, columns: Int) -> [(column: Int, text: String)] {
        let calendar = ProgramProfile.gregorianCalendar()
        var labels: [(column: Int, text: String)] = []
        var previous: Int?
        for column in 0..<columns {
            let offset = column * 7 - (count - 1)
            guard let monday = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let month = calendar.component(.month, from: monday)
            if month != previous {
                // Первая колонка с обрезком месяца — подпись налезла бы на следующую.
                if previous != nil || calendar.component(.day, from: monday) <= 7,
                   Self.monthNames.indices.contains(month - 1) {
                    labels.append((column, Self.monthNames[month - 1]))
                }
                previous = month
            }
        }
        return labels
    }
}
