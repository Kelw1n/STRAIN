import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Что попадает на карточку тренировки. Собирается из активной тренировки
/// до «Дальше»: после завершения сессия очищается.
struct WorkoutShareSummary {
    struct Line: Identifiable {
        let id: String
        let name: String
        let doneSets: Int
        /// Лучший подход: «100 кг × 5».
        let best: String
        let isRecord: Bool
    }

    let title: String
    let date: Date
    let durationSeconds: Int
    let tonnage: Double
    let sets: Int
    let records: Int
    let lines: [Line]

    @MainActor
    static func current(title: String, durationSeconds: Int, manager: WorkoutSessionManager = .shared) -> WorkoutShareSummary {
        let lines: [Line] = manager.exercises.compactMap { exercise in
            let done = exercise.sets.filter(\.isDone)
            guard let top = done.filter({ $0.countOnly != true }).max(by: { ($0.weight, $0.reps) < ($1.weight, $1.reps) }) else { return nil }
            return Line(
                id: exercise.id,
                name: exercise.prescription.name,
                doneSets: done.count,
                best: "\(WeightFormat.kilogramsPrecise(top.weight)) × \(top.reps)",
                isRecord: done.contains(where: \.isRecord)
            )
        }
        return WorkoutShareSummary(
            title: title,
            date: Date(),
            durationSeconds: durationSeconds,
            tonnage: manager.totalTonnage,
            sets: manager.totalCompletedSets,
            records: manager.exercises.reduce(0) { $0 + $1.sets.filter(\.isRecord).count },
            lines: lines
        )
    }
}

/// Стиль карточки или прозрачного стикера для сторис.
enum WorkoutSharePreset: String, CaseIterable, Identifiable, Sendable {
    case classic
    case sticker
    case minimal
    case record

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: "Карточка"
        case .sticker: "Стикер PNG"
        case .minimal: "Минимал"
        case .record: "Рекорды"
        }
    }
}

/// Карточка тренировки 9:16 для сторис. Рисуется в 360×640 pt и выгружается
/// в 1080×1920 — ровно размер сторис, ничего не обрежется.
struct WorkoutShareCard: View {
    static let size = CGSize(width: 360, height: 640)
    private static let maxLines = 5

    let summary: WorkoutShareSummary
    var photo: UIImage?
    var preset: WorkoutSharePreset = .classic

    private var isSticker: Bool { preset == .sticker }

    private var displayedLines: [WorkoutShareSummary.Line] {
        switch preset {
        case .classic:
            return Array(summary.lines.prefix(Self.maxLines))
        case .sticker:
            return Array(summary.lines.prefix(3))
        case .minimal:
            return []
        case .record:
            let records = summary.lines.filter(\.isRecord)
            return records.isEmpty ? Array(summary.lines.prefix(3)) : Array(records.prefix(Self.maxLines))
        }
    }

    private var hiddenLinesCount: Int {
        switch preset {
        case .classic: max(0, summary.lines.count - Self.maxLines)
        default: 0
        }
    }

    var body: some View {
        ZStack {
            if !isSticker {
                background
            }

            VStack(alignment: .leading, spacing: isSticker ? 14 : 16) {
                if !isSticker {
                    header
                }
                Spacer(minLength: 0)
                if isSticker {
                    header
                }

                Text(summary.title.uppercased())
                    .font(.system(size: preset == .minimal ? 30 : 26, weight: .black, design: Theme.fontDesign))
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)

                if summary.records > 0 {
                    HStack(spacing: 6) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("\(summary.records) \(RuPlural.word(summary.records, "рекорд", "рекорда", "рекордов"))")
                            .font(.system(size: 13, weight: .heavy))
                    }
                    .foregroundStyle(.canvas)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Theme.accent, in: Capsule())
                }

                stats
                if !displayedLines.isEmpty {
                    exerciseList
                }
                if isSticker {
                    Spacer(minLength: 0)
                }
            }
            .padding(26)
            .shadow(color: isSticker ? .black.opacity(0.68) : .clear, radius: isSticker ? 8 : 0, y: isSticker ? 2 : 0)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
        .environment(\.colorScheme, .dark)
    }

    // MARK: Фон

    @ViewBuilder
    private var background: some View {
        if let photo {
            // Своё фото из итогов — фоном, снизу затемнено под текст.
            Image(uiImage: photo)
                .resizable()
                .scaledToFill()
                .frame(width: Self.size.width, height: Self.size.height)
                .clipped()
                .overlay {
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.35), location: 0),
                            .init(color: .black.opacity(0.15), location: 0.3),
                            .init(color: .black.opacity(0.85), location: 0.62),
                            .init(color: .black.opacity(0.95), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
        } else {
            Color.canvas
                .overlay(alignment: .topLeading) {
                    RadialGradient(
                        colors: [Theme.accent.opacity(0.45), .clear],
                        center: .topLeading,
                        startRadius: 0,
                        endRadius: 420
                    )
                }
        }
    }

    // MARK: Части

    private var header: some View {
        HStack(alignment: .center) {
            if let mark = UIImage(named: "splash_mark") {
                Image(uiImage: mark)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 20)
                    .foregroundStyle(Theme.accent)
            }
            Spacer()
            Text(RuDate.dayMonth(summary.date))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.ink.opacity(0.75))
        }
    }

    private var stats: some View {
        HStack(spacing: 0) {
            stat(SessionClock.format(summary.durationSeconds), "время")
            stat(WeightFormat.tonnage(summary.tonnage), "тоннаж")
            stat("\(summary.sets)", RuPlural.word(summary.sets, "подход", "подхода", "подходов"))
        }
        .padding(.vertical, 14)
        .background(
            isSticker ? Color.black.opacity(0.45) : Color.ink.opacity(0.08),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.ink.opacity(isSticker ? 0.22 : 0.1), lineWidth: 1)
        )
    }

    private func stat(_ value: String, _ title: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 20, weight: .heavy, design: Theme.fontDesign))
                .monospacedDigit()
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.ink.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
    }

    private var exerciseList: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(displayedLines) { line in
                HStack(spacing: 10) {
                    ExerciseThumb(name: line.name, size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(line.name)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.ink)
                            .lineLimit(1)
                        Text(RuPlural.sets(line.doneSets))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.ink.opacity(0.5))
                    }
                    Spacer(minLength: 6)
                    if line.isRecord {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.accent)
                    }
                    Text(line.best)
                        .font(.system(size: 13, weight: .bold, design: Theme.fontDesign))
                        .monospacedDigit()
                        .foregroundStyle(.ink.opacity(0.9))
                }
            }
            if hiddenLinesCount > 0 {
                Text(L("и ещё \(RuPlural.exercises(hiddenLinesCount))"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.ink.opacity(0.5))
            }
        }
    }

    // MARK: Картинка

    /// 1080×1920 PNG: для стикера сохраняет прозрачный альфа-канал.
    @MainActor
    static func render(_ summary: WorkoutShareSummary, photo: UIImage?, preset: WorkoutSharePreset = .classic) -> UIImage? {
        let renderer = ImageRenderer(content: WorkoutShareCard(summary: summary, photo: photo, preset: preset))
        renderer.scale = 3
        renderer.isOpaque = (preset != .sticker)
        return renderer.uiImage
    }

    /// Файл PNG во временной папке: через него лист «Поделиться» не сбрасывает альфа-канал в JPEG.
    @MainActor
    static func renderPNGURL(_ summary: WorkoutShareSummary, photo: UIImage?, preset: WorkoutSharePreset = .classic) -> URL? {
        guard let image = render(summary, photo: photo, preset: preset),
              let data = image.pngData() else { return nil }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("strain-workout-\(preset.rawValue).png")
        try? data.write(to: url, options: .atomic)
        return url
    }

    @MainActor
    static func copyPNGToClipboard(_ summary: WorkoutShareSummary, photo: UIImage?, preset: WorkoutSharePreset = .classic) -> Bool {
        guard let image = render(summary, photo: photo, preset: preset),
              let data = image.pngData() else { return false }
        UIPasteboard.general.setData(data, forPasteboardType: UTType.png.identifier)
        return true
    }
}
