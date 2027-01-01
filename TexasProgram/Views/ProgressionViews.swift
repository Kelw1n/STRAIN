import SwiftUI
import UIKit

// MARK: - Опыт за только что законченную тренировку

/// Сколько опыта принесла тренировка. Показываем, когда экран тренировки уже
/// закрылся: поверх него праздновать нечего — его сейчас уберут.
// Без привязки к главному потоку в типе: событие шлёт менеджер тренировки,
// он тоже живёт на главном потоке, но не помечен им.
@Observable
final class ProgressionEvents {
    static let shared = ProgressionEvents()

    struct Gain: Identifiable, Equatable {
        let id = UUID()
        let before: Int
        let after: Int
        var earned: [AchievementProgress] = []
    }

    var pending: Gain?

    func celebrate(before: Int, after: Int, earned: [AchievementProgress] = []) {
        guard after > before || !earned.isEmpty else { return }
        pending = Gain(before: before, after: max(before, after), earned: earned)
    }
}

// MARK: - Кольцо и шкала

/// Номер уровня в кольце: заполнение — путь до следующего.
struct LevelRing: View {
    let level: Int
    let fraction: Double
    var size: CGFloat = 64
    var lineWidth: CGFloat = 6

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.ink.opacity(0.1), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, fraction)))
                .stroke(Theme.accentGradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -2) {
                Text("\(level)")
                    .font(.strain(size: size * 0.36, weight: .black, design: Theme.fontDesign))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.ink)
                Text(L("УР."))
                    .font(.strain(size: max(9, size * 0.13), weight: .heavy))
                    .foregroundStyle(Color.ink.opacity(0.5))
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Уровень \(level)"))
    }
}

private struct XPBar: View {
    let fraction: Double
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.ink.opacity(0.1))
                Capsule()
                    .fill(Theme.accentGradient)
                    .frame(width: max(height, proxy.size.width * min(1, max(0, fraction))))
            }
        }
        .frame(height: height)
    }
}

private extension Progression.MonthTier {
    var color: Color {
        switch self {
        case .bronze: return Color(red: 0.85, green: 0.55, blue: 0.30)
        case .silver: return Color.tone(0.80)
        case .gold: return Color(red: 1.0, green: 0.80, blue: 0.25)
        }
    }

    var genitive: String {
        switch self {
        case .bronze: return "бронзы"
        case .silver: return "серебра"
        case .gold: return "золота"
        }
    }
}

enum ProgressionText {
    static func experience(_ value: Int) -> String {
        let number = value.formatted(.number.grouping(.automatic).locale(L10n.locale))
        return L10n.isEnglish ? "\(number) XP" : "\(number) опыта"
    }

    static func toNext(_ level: Progression.Level) -> String {
        guard let left = level.toNext else { return L("Все уровни взяты") }
        if L10n.isEnglish { return "\(experience(left)) to level \(level.level + 1)" }
        return "до \(level.level + 1)-го уровня — \(experience(left))"
    }

    /// «Октябрь: 5 тренировок · до бронзы 3».
    static func month(_ count: Int, next: Progression.MonthTier?, now: Date = Date()) -> String {
        let cal = ProgramProfile.gregorianCalendar()
        let idx = cal.component(.month, from: now)
        let month = Progression.monthNames.indices.contains(idx) ? Progression.monthNames[idx] : ""
        if L10n.isEnglish {
            let done = "\(L(month)): \(count) \(count == 1 ? "workout" : "workouts")"
            guard let next else { return done + " · gold earned" }
            return done + " · \(next.workouts - count) to \(L(next.genitive))"
        }
        let done = "\(month): \(count) \(RuPlural.word(count, "тренировка", "тренировки", "тренировок"))"
        guard let next else { return done + " · золото месяца" }
        return done + " · до \(next.genitive) \(next.workouts - count)"
    }
}

// MARK: - Уровень у ника

/// Плашка рядом с ником в ленте, у друзей и в рейтинге. Нет уровня — старая
/// версия приложения его не присылала — ничего не рисуем.
struct LevelChip: View {
    let level: Int?
    var large = false
    /// Стрелка — плашка нажимается и открывает экран уровня.
    var opens = false

    var body: some View {
        if let level {
            HStack(spacing: 4) {
                Text(large ? L("Уровень \(level) · \(Progression.title(for: level))") : L("ур. \(level)"))
                    .monospacedDigit()
                if opens {
                    Image(systemName: "chevron.right")
                        .font(.system(size: large ? 9 : 7, weight: .heavy))
                }
            }
            .font(.strain(size: large ? 13 : 10, weight: .heavy, design: .rounded))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, large ? 10 : 5)
            .padding(.vertical, large ? 4 : 2)
            .background(Theme.accent.opacity(0.16), in: Capsule())
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("Уровень \(level)"))
        }
    }
}

// MARK: - Карточка уровня

/// Уровень в «Активности»: звание, шкала до следующего и награда месяца.
struct LevelCard: View {
    @Bindable var profile: ProgramProfile
    @Namespace private var levelZoom
    @State private var showing = false

    var body: some View {
        let level = Progression.level(for: profile)
        let month = Progression.currentMonth(log: profile.completionLog)
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showing = true
        } label: {
            HStack(spacing: 14) {
                LevelRing(level: level.level, fraction: level.fraction)
                VStack(alignment: .leading, spacing: 6) {
                    Text(level.title)
                        .font(.strain(size: 20, weight: .heavy, design: Theme.fontDesign))
                        .foregroundStyle(.ink)
                    XPBar(fraction: level.fraction)
                    Text(ProgressionText.toNext(level))
                        .font(.strain(size: 12, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.5))
                    Text(ProgressionText.month(month.workouts, next: month.next))
                        .font(.strain(size: 12, weight: .semibold))
                        .foregroundStyle(month.next == nil ? Progression.MonthTier.gold.color : Theme.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.3))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.pressable)
        .zoomSource("level", in: levelZoom, cornerRadius: 22)
        .accessibilityLabel(L("Уровень \(level.level), \(level.title). \(ProgressionText.toNext(level))"))
        .zoomScreen(isPresented: $showing, sourceID: "level", in: levelZoom) {
            LevelSheet(profile: profile)
        }
    }
}

// MARK: - Экран уровня

/// Всё про уровень: за что опыт, награды месяцев и лестница званий.
struct LevelSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var profile: ProgramProfile

    var body: some View {
        let level = Progression.level(for: profile)
        let month = Progression.currentMonth(log: profile.completionLog)
        let awards = Progression.monthAwards(log: profile.completionLog)
        ScreenNavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    LevelHeroCard(level: level.level, progress: level)
                    LevelRulesCard(weeklyGoal: Progression.weeklyGoal(for: profile))
                    monthCard(month, awards: awards)
                    LevelTitlesCard(level: level.level)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Уровень"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Готово")) { dismiss() }
                        .font(.strain(.body, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }

    private func monthCard(_ month: (workouts: Int, next: Progression.MonthTier?), awards: [Progression.MonthAward]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            LevelCaption(text: "Награды месяцев")
            Text(ProgressionText.month(month.workouts, next: month.next))
                .font(.strain(size: 15, weight: .bold))
                .foregroundStyle(.ink)
            HStack(spacing: 8) {
                ForEach([Progression.MonthTier.bronze, .silver, .gold], id: \.rawValue) { tier in
                    let reached = month.workouts >= tier.workouts
                    VStack(spacing: 4) {
                        Image(systemName: "medal.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(reached ? tier.color : Color.ink.opacity(0.18))
                        Text(tier.title)
                            .font(.strain(size: 12, weight: .bold))
                            .foregroundStyle(reached ? .ink : Color.ink.opacity(0.45))
                        Text(L("\(tier.workouts) трен."))
                            .font(.strain(size: 11))
                            .foregroundStyle(Color.ink.opacity(0.4))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color.tone(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            Text(L("Награду месяца можно взять только в этом месяце — потом она остаётся в коллекции."))
                .font(.strain(size: 12))
                .foregroundStyle(Color.ink.opacity(0.4))
                .fixedSize(horizontal: false, vertical: true)
            if !awards.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(awards) { award in
                        HStack(spacing: 8) {
                            Image(systemName: "medal.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(award.tier.color)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(award.title)
                                    .font(.strain(size: 13, weight: .bold))
                                    .foregroundStyle(.ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                Text(L("\(award.tier.title) · \(award.workouts) трен."))
                                    .font(.strain(size: 11))
                                    .foregroundStyle(Color.ink.opacity(0.5))
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(Color.tone(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Уровень другого человека из его профиля: звание, шкала до следующего,
/// сравнение со своим и за что даётся опыт.
struct UserLevelSheet: View {
    @Environment(\.dismiss) private var dismiss
    let user: SocialUser
    /// Свой уровень — для сравнения; в своём же профиле не нужен.
    var myLevel: Int?

    var body: some View {
        let level = user.level ?? 1
        ScreenNavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    LevelHeroCard(level: level, progress: Progression.progress(level: level, xp: user.xp), caption: "@\(user.username)")
                    if !user.isMe, let myLevel {
                        LevelComparisonCard(mine: myLevel, theirs: level)
                    }
                    LevelRulesCard(weeklyGoal: nil)
                    LevelTitlesCard(level: level)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Уровень"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Готово")) { dismiss() }
                        .font(.strain(.body, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }
}

extension Progression {
    /// Опыт человека, если он сходится с его уровнем: старые версии приложения
    /// присылали только номер — тогда шкалы нет.
    static func progress(level: Int, xp: Int?) -> Level? {
        guard let xp else { return nil }
        let computed = Progression.level(forXP: xp)
        return computed.level == level ? computed : nil
    }
}

/// Кольцо, звание и шкала до следующего уровня. Без опыта — только номер и звание.
private struct LevelHeroCard: View {
    let level: Int
    let progress: Progression.Level?
    var caption: String?

    var body: some View {
        VStack(spacing: 12) {
            LevelRing(level: level, fraction: progress?.fraction ?? 0, size: 120, lineWidth: 10)
            if let caption {
                Text(caption)
                    .font(.strain(size: 15, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.7))
            }
            Text(Progression.title(for: level))
                .font(.strain(size: 26, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(.ink)
            if let progress {
                Text(ProgressionText.experience(progress.xp))
                    .font(.strain(size: 14, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.6))
                XPBar(fraction: progress.fraction, height: 8)
                    .padding(.horizontal, 24)
                Text(ProgressionText.toNext(progress))
                    .font(.strain(size: 12, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.45))
            } else {
                Text(L("Уровень \(level)"))
                    .font(.strain(size: 14, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.6))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// «Ты — 12, Атлет» и на сколько уровней разница.
private struct LevelComparisonCard: View {
    let mine: Int
    let theirs: Int

    private var verdict: String {
        let gap = abs(theirs - mine)
        let levels = "\(gap) \(RuPlural.word(gap, "уровень", "уровня", "уровней"))"
        if gap == 0 { return "Вы на одном уровне" }
        return theirs > mine ? "Впереди тебя на \(levels)" : "Позади тебя на \(levels)"
    }

    var body: some View {
        HStack(spacing: 14) {
            LevelRing(level: mine, fraction: 1, size: 48, lineWidth: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text(L("Ты — \(Progression.title(for: mine))"))
                    .font(.strain(size: 16, weight: .bold))
                    .foregroundStyle(.ink)
                Text(verdict)
                    .font(.strain(size: 13, weight: .semibold))
                    .foregroundStyle(theirs > mine ? Theme.accent : Color.ink.opacity(0.55))
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// За что даётся опыт. Цель недели у каждого своя — у чужого числа не знаем.
private struct LevelRulesCard: View {
    let weeklyGoal: Int?

    private var goalTitle: String {
        guard let weeklyGoal else { return "Цель недели" }
        return "Цель недели: \(weeklyGoal) \(RuPlural.word(weeklyGoal, "тренировка", "тренировки", "тренировок"))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LevelCaption(text: "За что опыт")
            rule("Тренировка", "+\(Progression.workoutXP)")
            rule("Рабочий подход", "+\(Progression.setXP)")
            rule("Личный рекорд", "+\(Progression.recordXP)")
            rule(goalTitle, "+\(Progression.weekGoalXP)")
            rule("Серия недель подряд", "до +50%")
            rule("Место в челлендже", "до +300")
            Text(L("Каждая следующая неделя с тренировкой даёт +10% ко всему опыту недели. Пропустил неделю — серия начинается заново, опыт остаётся."))
                .font(.strain(size: 12))
                .foregroundStyle(Color.ink.opacity(0.4))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func rule(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.strain(size: 15, weight: .semibold))
                .foregroundStyle(.ink)
            Spacer()
            Text(value)
                .font(.strain(size: 15, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(Theme.accent)
        }
    }
}

/// Лестница званий: пройденные — галочкой, текущее — отметкой.
private struct LevelTitlesCard: View {
    let level: Int

    private struct TitleRange: Hashable {
        let levels: String
        let title: String
        let from: Int
    }

    private static let titleRanges: [TitleRange] = [
        TitleRange(levels: "1–4", title: "Новичок", from: 1), TitleRange(levels: "5–9", title: "Любитель", from: 5),
        TitleRange(levels: "10–14", title: "Атлет", from: 10), TitleRange(levels: "15–19", title: "Силач", from: 15),
        TitleRange(levels: "20–24", title: "Ветеран зала", from: 20), TitleRange(levels: "25–29", title: "Мастер", from: 25),
        TitleRange(levels: "30–34", title: "Железный", from: 30), TitleRange(levels: "35–39", title: "Титан", from: 35),
        TitleRange(levels: "40–44", title: "Чемпион", from: 40), TitleRange(levels: "45–49", title: "Икона зала", from: 45),
        TitleRange(levels: "50", title: "Легенда", from: 50)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LevelCaption(text: "Звания")
                .padding(.bottom, 6)
            ForEach(Self.titleRanges, id: \.from) { item in
                let current = Progression.title(for: level) == item.title
                let reached = level >= item.from
                HStack {
                    Text(item.title)
                        .font(.strain(size: 15, weight: current ? .heavy : .semibold))
                        .foregroundStyle(current ? Theme.accent : (reached ? .ink : Color.ink.opacity(0.4)))
                    Spacer()
                    Text(L("ур. \(item.levels)"))
                        .font(.strain(size: 12, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.4))
                    if reached {
                        Image(systemName: current ? "location.fill" : "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(current ? Theme.accent : Theme.success)
                            .frame(width: 18)
                    } else {
                        Color.clear.frame(width: 18, height: 1)
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private struct LevelCaption: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.strain(size: 12, weight: .bold))
            .tracking(1.2)
            .foregroundStyle(Color.ink.opacity(0.45))
    }
}

// MARK: - Новый уровень

/// После тренировки: сколько опыта пришло, шкала доезжает, а на новом уровне —
/// вспышка, звание и карточка для сторис.
struct LevelUpOverlay: View {
    let gain: ProgressionEvents.Gain
    let onClose: () -> Void

    @State private var awardsSeen = false
    @State private var medalsVisible = false
    @State private var barLevel: Int
    @State private var barFraction: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownXP = 0
    @State private var reachedLevel: Int?
    @State private var shareImage: ShareImage?

    init(gain: ProgressionEvents.Gain, onClose: @escaping () -> Void) {
        self.gain = gain
        self.onClose = onClose
        let start = Progression.level(forXP: gain.before)
        _barLevel = State(initialValue: start.level)
        _barFraction = State(initialValue: start.fraction)
    }

    private var end: Progression.Level { Progression.level(forXP: gain.after) }

    var body: some View {
        Group {
            if !awardsSeen && !gain.earned.isEmpty {
                awards
            } else {
                darkContent
            }
        }.alwaysDark()
    }

    private var awards: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 0)
            Text(L("Достижения").uppercased())
                .font(.strain(size: 14, weight: .bold)).tracking(1.6).foregroundStyle(Theme.accent)
            ViewThatFits(in: .vertical) {
                medalList
                ScrollView { medalList }
            }
            Spacer(minLength: 0)
            Button {
                if gain.after == gain.before { onClose() }
                else { awardsSeen = true }
            } label: {
                Text(gain.after == gain.before ? L("Готово") : L("Дальше"))
                    .font(.strain(size: 17, weight: .bold)).foregroundStyle(Color.black)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
            }.buttonStyle(.pressableQuiet)
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .accessibilityAddTraits(.isModal)
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.32)) { medalsVisible = true }
        }
    }

    private var medalList: some View {
        VStack(spacing: 24) {
            ForEach(gain.earned) { award in
                VStack(spacing: 8) {
                    MedalView(kind: award.kind, level: award.level, size: gain.earned.count == 1 ? 156 : 84)
                        .scaleEffect(medalsVisible || reduceMotion ? 1 : 0.8)
                    Text(L(award.kind.title)).font(.strain(size: 24, weight: .heavy))
                    Text(L("Уровень") + " " + String(award.level))
                        .font(.strain(size: 15, weight: .medium)).foregroundStyle(Theme.accent)
                }
            }
        }
        .multilineTextAlignment(.center).foregroundStyle(.white).frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var darkContent: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
            VStack(spacing: 16) {
                ZStack {
                    if reachedLevel != nil { ConfettiBurst() }
                    LevelRing(level: barLevel, fraction: barFraction, size: 120, lineWidth: 10)
                }
                .frame(height: 140)
                Text(L("+\(shownXP) опыта"))
                    .font(.strain(size: 32, weight: .black, design: Theme.fontDesign))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.ink)
                if let reachedLevel {
                    VStack(spacing: 4) {
                        Text(L("НОВЫЙ УРОВЕНЬ"))
                            .font(.strain(size: 12, weight: .heavy))
                            .tracking(1.4)
                            .foregroundStyle(Theme.accent)
                        Text("\(reachedLevel) · \(Progression.title(for: reachedLevel))")
                            .font(.strain(size: 24, weight: .heavy, design: Theme.fontDesign))
                            .foregroundStyle(.ink)
                    }
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                } else {
                    Text(ProgressionText.toNext(end))
                        .font(.strain(size: 13, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.55))
                }
                HStack(spacing: 10) {
                    if reachedLevel != nil {
                        Button {
                            if let image = LevelShareCard.render(end) { shareImage = ShareImage(image: image) }
                        } label: {
                            Label(L("Поделиться"), systemImage: "square.and.arrow.up")
                                .font(.strain(size: 15, weight: .bold))
                                .foregroundStyle(.ink)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(Color.tone(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.pressable)
                    }
                    Button(action: onClose) {
                        Text(L("Отлично"))
                            .font(.strain(size: 15, weight: .bold))
                            .foregroundStyle(.canvas)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.pressable)
                }
            }
            .padding(24)
            .frame(maxWidth: 360)
            .background(Color.tone(0.09), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(.horizontal, 20)
        }
        .task { await play() }
        .sheet(item: $shareImage) { ShareSheet(items: [$0.image]) }
    }

    private func play() async {
        guard !reduceMotion else {
            shownXP = gain.after - gain.before
            barLevel = end.level
            barFraction = end.fraction
            if end.level > Progression.level(forXP: gain.before).level { reachedLevel = end.level }
            return
        }
        do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
        withAnimation(.easeOut(duration: 0.8)) { shownXP = gain.after - gain.before }
        let start = Progression.level(forXP: gain.before)
        guard end.level > start.level else {
            withAnimation(.easeOut(duration: 0.9)) { barFraction = end.fraction }
            return
        }
        // Сначала шкала доходит до конца, потом — новый уровень и остаток опыта.
        withAnimation(.easeIn(duration: 0.6)) { barFraction = 1 }
        do { try await Task.sleep(for: .milliseconds(650)) } catch { return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            barLevel = end.level
            barFraction = 0
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(Motion.bouncy) { reachedLevel = end.level }
        withAnimation(.easeOut(duration: 0.8).delay(0.1)) { barFraction = end.fraction }
    }
}

/// Вспышка конфетти из-за кольца: разлетается и гаснет.
private struct ConfettiBurst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fired = false
    private let colors: [Color] = [Theme.accent, Theme.success, Theme.warning, .ink, Color(red: 0.36, green: 0.22, blue: 0.95)]

    var body: some View {
        ZStack {
            ForEach(0..<20, id: \.self) { index in
                let angle = Double(index) / 20 * 2 * .pi + (index.isMultiple(of: 2) ? 0.12 : -0.08)
                let distance: CGFloat = index.isMultiple(of: 3) ? 130 : 100
                RoundedRectangle(cornerRadius: 2)
                    .fill(colors[index % colors.count])
                    .frame(width: 7, height: index.isMultiple(of: 2) ? 12 : 8)
                    .rotationEffect(.degrees(Double(index) * 37 + (fired ? 220 : 0)))
                    .offset(x: fired ? cos(angle) * distance : 0, y: fired ? sin(angle) * distance : 0)
                    .opacity(fired || reduceMotion ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.9)) { fired = true }
        }
    }
}

// MARK: - Карточка для сторис

/// Новый уровень картинкой для сторис — в стиле итогов месяца.
struct LevelShareCard: View {
    static let size = CGSize(width: 360, height: 640)
    let level: Progression.Level

    var body: some View {
        darkContent.alwaysDark()
    }

    @ViewBuilder
    private var darkContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("STRAIN")
                    .font(.strain(size: 18, weight: .black, design: Theme.fontDesign))
                    .tracking(2)
                Spacer()
                Text(L("НОВЫЙ УРОВЕНЬ"))
                    .font(.strain(size: 11, weight: .heavy))
                    .tracking(1.4)
                    .foregroundStyle(Color.ink.opacity(0.8))
            }
            Spacer(minLength: 0)
            LevelRing(level: level.level, fraction: 1, size: 170, lineWidth: 14)
                .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Уровень \(level.level)"))
                    .font(.strain(size: 20, weight: .heavy))
                    .foregroundStyle(Color.ink.opacity(0.8))
                Text(level.title)
                    .font(.strain(size: 44, weight: .black, design: Theme.fontDesign))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(ProgressionText.experience(level.xp))
                    .font(.strain(size: 16, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.75))
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.ink)
        .padding(26)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(
            LinearGradient(colors: TrainingRecapView.palette(1), startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }

    @MainActor
    static func render(_ level: Progression.Level) -> UIImage? {
        let renderer = ImageRenderer(content: LevelShareCard(level: level))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}
