import ActivityKit
import CoreText
import SwiftUI
import UIKit
import WidgetKit

// MARK: - Шрифт и палитра виджета (Фирменный стиль REBRN)

enum WidgetFont {
    private static let registered: Void = {
        let names = ["Play-Regular", "Play-Bold"]
        for name in names {
            let url = Bundle.main.url(forResource: name, withExtension: "ttf")
                ?? Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
            if let url {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }()

    static func font(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        _ = registered
        let name: String
        switch weight {
        case .semibold, .bold, .heavy, .black: name = "Play-Bold"
        default: name = "Play-Regular"
        }
        return .custom(name, size: size)
    }
}

private enum WidgetPalette {
    static let accent = Color(red: 1.0, green: 0.376, blue: 0.161) // #FF6029
    static let done = Color(red: 0.18, green: 0.835, blue: 0.45) // #2ED573
    static let bg = Color(red: 0.05, green: 0.05, blue: 0.06)
    static let tile = Color(white: 0.13)
    static let control = Color(white: 0.18)
}

/// Картинка упражнения: сначала пробуем файл из общего контейнера (для своих фото),
/// иначе берём встроенную 3D-иконку из бандла виджета — работает даже без App Group.
private func restArtwork(file: String?, artKey: String?) -> (image: UIImage, isCustom: Bool)? {
    if let file,
       let url = FileManager.default
           .containerURL(forSecurityApplicationGroupIdentifier: WidgetStore.appGroup)?
           .appendingPathComponent(file),
       let image = UIImage(contentsOfFile: url.path) {
        return (image, file.contains("-custom-"))
    }
    if let artKey, !artKey.isEmpty {
        let id = "ex_" + artKey
        let path = Bundle.main.path(forResource: id, ofType: "png", inDirectory: "Exercises")
            ?? Bundle.main.path(forResource: id, ofType: "png")
        if let path, let image = UIImage(contentsOfFile: path) {
            return (image, false)
        }
    }
    return nil
}

// MARK: - Живая активность (Live Activity & Dynamic Island)

struct RestLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivityAttributes.self) { context in
            LockScreenView(state: context.state, isDone: context.isStale)
                .activityBackgroundTint(WidgetPalette.bg)
                .activitySystemActionForegroundColor(WidgetPalette.accent)
        } dynamicIsland: { context in
            let state = context.state
            let done = context.isStale
            return DynamicIsland {
                // Как у REBRN: «◯ ОТДЫХ» слева, сколько уже отдыхаешь — справа.
                DynamicIslandExpandedRegion(.leading) {
                    RestBadge(done: done, compact: true)
                        .padding(.leading, 8)
                        .padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ElapsedText(state: state, done: done, size: 14)
                        .padding(.trailing, 8)
                        .padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        ExerciseLine(state: state, thumb: 38, title: 15)
                        ControlsLine(state: state, done: done, timerSize: 24, button: 34)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 2)
                    .padding(.bottom, 4)
                }
            } compactLeading: {
                RestRing(done: done, size: 14)
                    .padding(.leading, 2)
            } compactTrailing: {
                if done {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(WidgetPalette.done)
                } else {
                    Text(timerInterval: state.range, countsDown: true, showsHours: false)
                        .font(.system(size: 13, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(WidgetPalette.accent)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 40)
                }
            } minimal: {
                RestRing(done: done, size: 16)
            }
            .keylineTint(WidgetPalette.accent)
        }
    }
}

// MARK: - Части

/// Оранжевое кольцо — знак отдыха, как у REBRN.
private struct RestRing: View {
    let done: Bool
    var size: CGFloat = 14

    var body: some View {
        Circle()
            .strokeBorder(done ? WidgetPalette.done : WidgetPalette.accent, lineWidth: size * 0.16)
            .frame(width: size, height: size)
    }
}

private struct RestBadge: View {
    let done: Bool
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 5 : 6) {
            RestRing(done: done, size: compact ? 12 : 15)
            Text(WidgetText.t(done ? "ГОТОВО" : "ОТДЫХ"))
                .font(.system(size: compact ? 12 : 13, weight: .bold))
                .tracking(compact ? 0.3 : 0.6)
                .foregroundStyle(done ? WidgetPalette.done : WidgetPalette.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

/// Сколько прошло с начала отдыха.
private struct ElapsedText: View {
    let state: RestActivityAttributes.ContentState
    let done: Bool
    var size: CGFloat = 15

    var body: some View {
        Group {
            if done {
                Text(WidgetText.t("к подходу"))
                    .foregroundStyle(WidgetPalette.done)
            } else {
                Text(timerInterval: state.range, countsDown: false, showsHours: false)
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
        }
        .font(.system(size: size, weight: .bold))
        .multilineTextAlignment(.trailing)
        .frame(width: 70, alignment: .trailing)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

/// Картинка, название и точки подходов: сделанные залиты, следующий — кольцом.
private struct ExerciseLine: View {
    let state: RestActivityAttributes.ContentState
    var thumb: CGFloat = 40
    var title: CGFloat = 16

    var body: some View {
        let corner = thumb * 0.24
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        return HStack(spacing: 12) {
            ZStack {
                WidgetPalette.tile
                if let art = restArtwork(file: state.imageFile, artKey: state.artKey) {
                    if art.isCustom {
                        Image(uiImage: art.image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(uiImage: art.image)
                            .resizable()
                            .scaledToFit()
                            .padding(2)
                    }
                } else {
                    Image(systemName: "dumbbell.fill")
                        .font(.system(size: thumb * 0.42, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.42))
                }
            }
            .frame(width: thumb, height: thumb)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1))

            VStack(alignment: .leading, spacing: 5) {
                Text(state.exerciseName.isEmpty ? WidgetText.t("Отдых между подходами") : state.exerciseName)
                    .font(.system(size: title, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    if state.totalSets > 0 {
                        ForEach(0..<min(state.totalSets, 8), id: \.self) { index in
                            dot(index)
                        }
                    }
                    if !state.setDetails.isEmpty {
                        Text(state.setDetails)
                            .lineLimit(1)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .padding(.leading, 3)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func dot(_ index: Int) -> some View {
        if index < state.completedSets {
            Circle().fill(WidgetPalette.accent).frame(width: 7, height: 7)
        } else if index == state.completedSets {
            Circle().strokeBorder(WidgetPalette.accent, lineWidth: 1.5).frame(width: 7, height: 7)
        } else {
            Circle().fill(Color.white.opacity(0.25)).frame(width: 7, height: 7)
        }
    }
}

/// «−», крупный отсчёт, «+» и «Пропустить» справа.
private struct ControlsLine: View {
    let state: RestActivityAttributes.ContentState
    let done: Bool
    var timerSize: CGFloat = 28
    var button: CGFloat = 40

    var body: some View {
        HStack(spacing: 6) {
            Link(destination: URL(string: "strain://timer/minus15")!) {
                Text("−15")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: button, height: button)
                    .background(WidgetPalette.control, in: Circle())
            }

            Group {
                if done {
                    Text("0:00")
                } else {
                    Text(timerInterval: state.range, countsDown: true, showsHours: false)
                }
            }
            .font(.system(size: timerSize, weight: .heavy))
            .monospacedDigit()
            .foregroundStyle(WidgetPalette.accent)
            .multilineTextAlignment(.center)
            .frame(width: timerSize * 2.7)

            Link(destination: URL(string: "strain://timer/add15")!) {
                Text("+15")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: button, height: button)
                    .background(WidgetPalette.control, in: Circle())
            }

            Spacer(minLength: 4)

            Link(destination: URL(string: "strain://timer/stop")!) {
                Text(WidgetText.t("Пропустить"))
                    .font(.system(size: button <= 36 ? 14 : 15, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, button <= 36 ? 12 : 14)
                    .frame(height: button)
                    .background(WidgetPalette.accent, in: Capsule())
            }
        }
    }
}

// MARK: - Экран блокировки

private struct LockScreenView: View {
    let state: RestActivityAttributes.ContentState
    let isDone: Bool

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                RestBadge(done: isDone)
                Spacer()
                ElapsedText(state: state, done: isDone, size: 14)
            }
            ExerciseLine(state: state, thumb: 44, title: 16)
            ControlsLine(state: state, done: isDone, timerSize: 30, button: 44)
        }
        .padding(16)
        .background(WidgetPalette.bg)
    }
}
