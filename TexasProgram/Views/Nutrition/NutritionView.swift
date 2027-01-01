import PhotosUI
import SwiftUI
import UIKit

/// Вкладка «Питание»: дневник еды и метод Лимара — неделя наблюдения,
/// поддержка, дальше +30 г углеводов на наборе или −13 г жиров на сушке.
struct NutritionView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var profile: ProgramProfile

    @State private var path = NavigationPath()
    @State private var previousToday = Calendar.current.startOfDay(for: Date())
    @State private var day = Calendar.current.startOfDay(for: Date())
    @State private var showingCamera = false
    @State private var showingLibrary = false
    @State private var captured: UIImage?
    @State private var libraryPick: PhotosPickerItem?
    @State private var photo: PickedPhoto?
    @State private var editing: FoodEntry?
    @State private var addingManually = false
    @State private var showingGuide = false
    @State private var stageOpen = false
    @State private var confirmReset = false
    @State private var showingKey = false
    @State private var showingManualGoal = false
    @State private var hasAI = GeminiKeychain.load() != nil
    @State private var weightInput = ""
    @FocusState private var typingWeight: Bool

    private var store: NutritionStore { .shared }
    private var calendar: Calendar { .current }

    private struct PickedPhoto: Identifiable {
        let id = UUID()
        let image: UIImage
    }

    private var editingFood: Bool {
        addingManually || editing != nil || photo != nil || showingCamera ||
            showingLibrary || libraryPick != nil || captured != nil
    }

    private func refreshDay() {
        guard !editingFood else { return }
        let today = calendar.startOfDay(for: Date())
        if day > today || (day == previousToday && previousToday != today) {
            typingWeight = false
            weightInput = ""
            day = today
        }
        previousToday = today
    }

    private var dayEntries: [FoodEntry] { store.entries(on: day) }
    private var eaten: Nutrients { LimarMethod.total(dayEntries) }
    private var target: Nutrients? { store.data.plan?.target }
    /// Дни с тренировкой — для добавок «с тренировкой».
    private var trainedDays: Set<Date> { Set(profile.completionLog.map { calendar.startOfDay(for: $0.date) }) }
    private var dayWeight: BodyWeightEntry? { profile.bodyWeightLog.first { calendar.isDate($0.date, inSameDayAs: day) } }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 14) {
                    stageCard
                    dayPicker
                    dayCard
                    weightCard
                    addButtons
                    if !dayEntries.isEmpty { entriesCard }
                    SupplementsCard(day: day, trainedDays: trainedDays)
                    guideLink
                    Spacer(minLength: 108)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .tabScrollAnchor(.nutrition)
                .sensoryFeedback(.selection, trigger: day)
                .animation(Motion.maybe(Motion.card, reduce: reduceMotion), value: store.data.plan)
                .animation(Motion.maybe(Motion.card, reduce: reduceMotion), value: dayEntries)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Color.canvas.ignoresSafeArea())
            .accountNavigation(path: $path, customHeader: true)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                StrainHeader(path: $path) { StrainTitle(L("Питание")) } actions: {
                    Button { showingKey = true } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 12, weight: .bold))
                            Text(L("ИИ"))
                                .font(.strain(size: 13, weight: .bold))
                        }
                        .foregroundStyle(hasAI ? Theme.accent : Color.ink.opacity(0.9))
                        .frame(minWidth: 48, minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel(L("Настройки ИИ еды"))
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("Готово")) { typingWeight = false }
                }
            }
            .strainMenu($stageOpen) { stageOptions }
            .confirmationDialog(L("Сбросить план питания?"), isPresented: $confirmReset, titleVisibility: .visible) {
                Button(L("Сбросить план"), role: .destructive) { store.resetPlan() }
                Button(L("Отмена"), role: .cancel) {}
            } message: {
                Text(L("Записи о еде и весе сохранятся."))
            }
            .navigationScreen(isPresented: $showingGuide) { NutritionGuideView() }
        }
        .alert(L(store.storageError ?? ""), isPresented: Binding(
            get: { store.storageError != nil }, set: { if !$0 { store.storageError = nil } }
        )) {
            if store.readFailed { Button(L("Повторить")) { store.reload() } }
            Button(L("Закрыть"), role: .cancel) {}
        }
        .onAppear {
            hasAI = GeminiKeychain.load() != nil
            store.open(profile.profileID)
            refreshDay()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in refreshDay() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in refreshDay() }
        .onChange(of: editingFood) { _, busy in
            if !busy { refreshDay() }
        }
        .onChange(of: profile.profileID) { _, id in store.open(id) }
        // Повторное нажатие на «Питание»: открыт прошлый день — назад к сегодня,
        // сегодня — наверх.
        .onTabReselect(.nutrition) {
            let today = calendar.startOfDay(for: Date())
            if day != today {
                withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { day = today }
                weightInput = ""
            }
            TabReselection.shared.scrollToTop(.nutrition)
        }
        // Лист с результатом открываем, только когда камера уже закрылась:
        // во время её ухода новый лист не показывается.
        .fullScreenCover(isPresented: $showingCamera, onDismiss: {
            if let image = captured {
                captured = nil
                photo = PickedPhoto(image: image)
            }
        }) {
            CameraPicker(isPresented: $showingCamera) { captured = $0 }
                .ignoresSafeArea()
                .background(Color.canvas.ignoresSafeArea())
        }
        .photosPicker(isPresented: $showingLibrary, selection: $libraryPick, matching: .images)
        .onChange(of: libraryPick) { _, item in loadLibrary(item) }
        .edgeBackSheet(item: $photo) { picked in
            FoodPhotoSheet(image: picked.image) { foods in addRecognized(foods) }
        }
        .edgeBackSheet(item: $editing) { entry in
            FoodEntrySheet(original: entry, day: day, onSave: { store.update($0) }, onDelete: { store.remove(entry) })
        }
        .edgeBackSheet(isPresented: $addingManually) {
            FoodEntrySheet(original: nil, day: day, recent: store.recentFoods(), onSave: { store.add([$0]) })
        }

        .edgeBackSheet(isPresented: $showingKey, onDismiss: {
            hasAI = GeminiKeychain.load() != nil
        }) { GeminiKeySheet() }
        .sheet(isPresented: $showingManualGoal) {
            let latestWeight = profile.bodyWeightLog.max(by: { $0.date < $1.date })?.weight
            ManualNutritionGoalSheet(latestWeight: latestWeight) { goal, kcal in
                store.setManualGoal(goal, kcal: kcal, weightKg: latestWeight)
            }
        }
    }

    // MARK: - Этап метода

    @ViewBuilder
    private var stageCard: some View {
        if let plan = store.data.plan {
            if plan.goal != nil {
                goalCard(plan)
            } else {
                observationCard(LimarMethod.observation(plan, entries: store.data.entries, weights: profile.bodyWeightLog))
            }
        } else {
            introCard
        }
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            NutritionCaption(text: "Метод Лимара", color: Theme.accent)
            Text(L("Найди свою норму калорий"))
                .font(.strain(size: 24, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(.ink)
            Text(L("Без формул. Неделю ешь как обычно и записывай всё, что съел, и вес утром натощак. Средние калории при стоящем весе — твоя поддержка."))
                .font(.strain(size: 14))
                .foregroundStyle(Color.ink.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
            NutritionButton(title: "Начать неделю наблюдения", systemImage: "play.fill") {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                store.startObservation()
            }
            NutritionButton(title: "Уже знаю норму — задать цель", primary: false) {
                showingManualGoal = true
            }
        }
        .nutritionCard()
    }

    @ViewBuilder
    private func observationCard(_ state: LimarMethod.Observation) -> some View {
        switch state {
        case let .collecting(dayNumber, week):
            let daysLeft = max(0, LimarMethod.minimumDays - week.foodDays)
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    NutritionCaption(text: "Неделя наблюдения · день \(min(dayNumber, 7)) из 7", color: Theme.accent)
                    Spacer()
                    stageButton
                }
                weekDots(week.start)
                Text(L("Ничего не меняй в питании — просто записывай еду и вес натощак каждое утро. Норма калорий рассчитается сама после недели наблюдения."))
                    .font(.strain(size: 14))
                    .foregroundStyle(Color.ink.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
                Text(
                    daysLeft > 0
                        ? L("Записано: еда — \(week.foodDays) дн., вес — \(week.weightDays) дн. · осталось минимум \(daysLeft) дн.")
                        : L("Записано: еда — \(week.foodDays) дн., вес — \(week.weightDays) дн. · данных уже хватает")
                )
                .font(.strain(size: 12, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.48))
                Button {
                    showingManualGoal = true
                } label: {
                    HStack(spacing: 6) {
                        Text(L("Уже знаю норму — задать цель"))
                            .font(.strain(size: 13, weight: .bold))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 2)
                }
                .buttonStyle(.pressable)
            }
            .nutritionCard()
        case let .notEnough(week):
            VStack(alignment: .leading, spacing: 12) {
                NutritionCaption(text: "Неделя прошла", color: Theme.warning)
                Text(L("Записано мало: еда — \(week.foodDays) из 7 дней, вес — \(week.weightDays) из 7. Чтобы среднее не врало, нужно хотя бы \(LimarMethod.minimumDays) дней того и другого."))
                    .font(.strain(size: 14))
                    .foregroundStyle(Color.ink.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                NutritionButton(title: "Начать неделю заново", systemImage: "arrow.clockwise") {
                    store.startObservation()
                }
                NutritionButton(title: "Уже знаю норму — задать цель", primary: false) {
                    showingManualGoal = true
                }
            }
            .nutritionCard()
        case let .done(week, maintenance, shift):
            maintenanceCard(week: week, maintenance: maintenance, shift: shift)
        }
    }

    private func maintenanceCard(week: LimarMethod.Week, maintenance: Nutrients, shift: Double?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            NutritionCaption(text: "Твоя поддержка", color: Theme.accent)
            kcalHeadline(maintenance.kcal)
            Text(NutritionFormat.macros(maintenance))
                .font(.strain(size: 14, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.75))
            if let weight = week.weight {
                Text(L("Средний вес \(WeightFormat.decimal((weight * 10).rounded() / 10)) кг · записано \(week.foodDays) дн."))
                    .font(.strain(size: 12, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.45))
            }
            if let shift {
                Text(L("За неделю вес сдвинулся на \(NutritionFormat.change(shift)) — значит, это ещё не совсем поддержка. Можно понаблюдать ещё неделю или начать так: недельные проверки поправят норму."))
                    .font(.strain(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            NutritionCaption(text: "Что дальше")
                .padding(.top, 4)
            ForEach(NutritionGoal.allCases) { goal in
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    store.choose(goal, maintenance: maintenance)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(goal.title)
                                .font(.strain(size: 16, weight: .bold))
                                .foregroundStyle(.ink)
                            Text(goal.explanation)
                                .font(.strain(size: 12))
                                .foregroundStyle(Color.ink.opacity(0.5))
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.ink.opacity(0.3))
                    }
                    .padding(14)
                    .background(Color.tone(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.pressable)
            }
            NutritionButton(title: "Понаблюдать ещё неделю", primary: false) {
                store.startObservation()
            }
        }
        .nutritionCard()
    }

    private func goalCard(_ plan: NutritionPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                NutritionCaption(text: "\(plan.goal?.title ?? "") · норма на день", color: Theme.accent)
                Spacer()
                stageButton
            }
            if let target = plan.target {
                kcalHeadline(target.kcal)
                Text(NutritionFormat.macros(target))
                    .font(.strain(size: 14, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.75))
            }
            if let check = LimarMethod.check(plan, weights: profile.bodyWeightLog) {
                checkBlock(check, goal: plan.goal ?? .hold)
            } else {
                Text(nextCheckLine(plan))
                    .font(.strain(size: 12, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.45))
            }
        }
        .nutritionCard()
    }

    private func nextCheckLine(_ plan: NutritionPlan) -> String {
        var parts: [String] = []
        if let maintenance = plan.maintenance { parts.append("Поддержка \(NutritionFormat.kcal(maintenance.kcal)) ккал") }
        if let start = plan.stepStart,
           let due = calendar.date(byAdding: .day, value: LimarMethod.weekLength, to: start) {
            let left = max(calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: due).day ?? 0, 1)
            parts.append("проверка веса через \(left) дн.")
        }
        return parts.joined(separator: " · ")
    }

    private func checkBlock(_ check: LimarMethod.Check, goal: NutritionGoal) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            NutritionCaption(text: "Неделя прошла")
            Text(changeLine(check.change))
                .font(.strain(size: 15, weight: .bold))
                .foregroundStyle(.ink)
            Text(adviceLine(check, goal: goal))
                .font(.strain(size: 14))
                .foregroundStyle(Color.ink.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
            if check.lowFat {
                Text(L("Жиров станет \(NutritionFormat.grams(check.proposed.fat)) г — меньше \(WeightFormat.decimal(LimarMethod.fatFloorPerKg)) г на кило веса. Ниже лучше не опускаться."))
                    .font(.strain(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if check.advice == .keep {
                NutritionButton(title: "Ещё неделю на этой норме", systemImage: "checkmark") {
                    store.apply(check.proposed, note: "Без изменений")
                }
            } else {
                NutritionButton(title: "Применить: \(NutritionFormat.kcal(check.proposed.kcal)) ккал", systemImage: "checkmark") {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    store.apply(check.proposed, note: stepNote(check.advice))
                }
                NutritionButton(title: "Оставить как есть", primary: false) {
                    if let target = store.data.plan?.target { store.apply(target, note: "Без изменений") }
                }
            }
        }
        .padding(14)
        .background(Color.tone(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func changeLine(_ change: Double?) -> String {
        guard let change else { return "Мало замеров веса — нужно хотя бы \(LimarMethod.minimumDays) за неделю" }
        if abs(change) < 0.05 { return "Средний вес не изменился за неделю" }
        return "Средний вес \(NutritionFormat.change(change)) к прошлой неделе"
    }

    private func adviceLine(_ check: LimarMethod.Check, goal: NutritionGoal) -> String {
        let next = "\(NutritionFormat.kcal(check.proposed.kcal)) ккал"
        switch check.advice {
        case .addCarbs where goal == .hold: return "Вес уходит вниз — добавь 30 г углеводов, норма станет \(next)."
        case .addCarbs: return "Вес почти не растёт — добавь ещё 30 г углеводов, норма станет \(next)."
        case .removeCarbs: return "Вес растёт — убери 30 г углеводов, норма станет \(next)."
        case .cutFat: return "Вес почти не уходит — убери ещё 13 г жиров, норма станет \(next)."
        case .keep:
            if check.change == nil { return "Записывай вес натощак каждое утро — без него не видно, работает ли норма." }
            switch goal {
            case .bulk: return "Вес растёт — норма работает, держи её ещё неделю."
            case .cut: return "Вес уходит — норма работает, держи её ещё неделю."
            case .hold: return "Вес на месте — так и держи."
            }
        }
    }

    private func stepNote(_ advice: LimarMethod.Advice) -> String {
        switch advice {
        case .addCarbs: return "+30 г углеводов"
        case .removeCarbs: return "−30 г углеводов"
        case .cutFat: return "−13 г жиров"
        case .keep: return "Без изменений"
        }
    }

    private var stageButton: some View {
        Button { typingWeight = false; stageOpen = true } label: {
            Image(systemName: "ellipsis").font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.ink.opacity(0.7))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.pressableQuiet)
        .accessibilityLabel(L("План питания"))
        .strainMenuSource()
    }

    @ViewBuilder private var stageOptions: some View {
        if let plan = store.data.plan {
            if plan.goal != nil, let maintenance = plan.maintenance {
                ForEach(NutritionGoal.allCases.filter { $0 != plan.goal }) { goal in
                    StrainMenuRow(title: L("Цель: \(goal.title.lowercased())"), symbol: "target") {
                        stageOpen = false
                        store.choose(goal, maintenance: maintenance)
                    }
                }
            }
            StrainMenuRow(title: L(plan.goal == nil ? "Начать неделю заново" : "Заново найти норму калорий"), symbol: "arrow.clockwise") {
                stageOpen = false
                store.startObservation()
            }
            Divider()
            StrainMenuRow(title: L("Сбросить план питания"), symbol: "xmark", destructive: true) {
                stageOpen = false
                confirmReset = true
            }
        }
    }

    private func kcalHeadline(_ kcal: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(NutritionFormat.kcal(kcal))
                .font(.strain(size: 44, weight: .heavy, design: Theme.fontDesign))
                .monospacedDigit()
                .foregroundStyle(.ink)
                .contentTransition(.numericText())
            Text(L("ккал"))
                .font(.strain(size: 18, weight: .bold))
                .foregroundStyle(Color.ink.opacity(0.5))
        }
    }

    /// Дни с замером веса — один проход по замерам, а не по проходу на каждый день.
    private var weighedDays: Set<Date> {
        Set(profile.bodyWeightLog.map { calendar.startOfDay(for: $0.date) })
    }

    /// Семь дней недели наблюдения: кружок — еда записана, полоска — вес.
    private func weekDots(_ start: Date) -> some View {
        let weighedDays = self.weighedDays
        return HStack(spacing: 0) {
            ForEach(0..<LimarMethod.weekLength, id: \.self) { offset in
                let date = calendar.date(byAdding: .day, value: offset, to: start) ?? start
                let food = !store.entries(on: date).isEmpty
                let weight = weighedDays.contains(calendar.startOfDay(for: date))
                let isToday = calendar.isDateInToday(date)
                VStack(spacing: 6) {
                    Text(RuDate.short(weekday: calendar.component(.weekday, from: date)))
                        .font(.strain(size: 11, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(isToday ? 0.9 : 0.4))
                    ZStack {
                        Circle()
                            .fill(food ? Theme.accent : Color.tone(0.14))
                        if food {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .black))
                                .foregroundStyle(.canvas)
                        }
                    }
                    .frame(width: 30, height: 30)
                    .overlay(Circle().strokeBorder(Color.ink.opacity(isToday ? 0.8 : 0), lineWidth: 1.5))
                    Capsule()
                        .fill(weight ? Theme.success : Color.tone(0.16))
                        .frame(width: 16, height: 4)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - День

    private var dayPicker: some View {
        HStack {
            Button { shiftDay(-1) } label: { chevron("chevron.left") }
                .buttonStyle(.pressable)
                .accessibilityLabel(L("Предыдущий день"))
            Spacer()
            Text(NutritionFormat.dayTitle(day))
                .font(.strain(size: 17, weight: .bold))
                .foregroundStyle(.ink)
                .contentTransition(.opacity)
            Spacer()
            Button { shiftDay(1) } label: { chevron("chevron.right") }
                .buttonStyle(.pressable)
                .disabled(calendar.isDateInToday(day))
                .opacity(calendar.isDateInToday(day) ? 0.3 : 1)
                .accessibilityLabel(L("Следующий день"))
        }
        .padding(.horizontal, 4)
    }

    private func chevron(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.ink)
            .frame(width: 40, height: 40)
            .background(Color.tone(0.14), in: Circle())
    }

    private func shiftDay(_ delta: Int) {
        guard let next = calendar.date(byAdding: .day, value: delta, to: day),
              next <= calendar.startOfDay(for: Date()) else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { day = next }
        weightInput = ""
    }

    private var dayCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Съедено"))
                .font(.strain(size: 13, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.48))
            HStack(alignment: .firstTextBaseline) {
                kcalHeadline(eaten.kcal)
                Spacer()
                if let target {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(L("из \(NutritionFormat.kcal(target.kcal))"))
                            .font(.strain(size: 15, weight: .bold, design: Theme.fontDesign))
                            .foregroundStyle(Color.ink.opacity(0.75))
                        Text(leftLine(target))
                            .font(.strain(size: 12, weight: .semibold))
                            .foregroundStyle(eaten.kcal > target.kcal ? Theme.warning : Color.ink.opacity(0.45))
                            .contentTransition(.numericText())
                            .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: eaten.kcal)
                    }
                }
            }
            .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: eaten.kcal)
            if let target, target.kcal > 0 {
                LineMeter(value: eaten.kcal / target.kcal)
            }
            Rectangle()
                .fill(Color.ink.opacity(0.07))
                .frame(height: 1)
            HStack(alignment: .top, spacing: 0) {
                macroTile("Белки", eaten.protein, target?.protein)
                macroDivider
                macroTile("Жиры", eaten.fat, target?.fat)
                macroDivider
                macroTile("Углеводы", eaten.carbs, target?.carbs)
            }
        }
        .nutritionCard()
    }

    private var macroDivider: some View {
        Rectangle()
            .fill(Color.ink.opacity(0.07))
            .frame(width: 1, height: 34)
            .padding(.horizontal, 12)
            .padding(.top, 4)
    }

    private func leftLine(_ target: Nutrients) -> String {
        let left = target.kcal - eaten.kcal
        return left >= 0 ? "осталось \(NutritionFormat.kcal(left))" : "сверху \(NutritionFormat.kcal(-left))"
    }

    private func macroTile(_ title: String, _ value: Double, _ goal: Double?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.strain(size: 12, weight: .medium))
                .foregroundStyle(Color.ink.opacity(0.48))
                .lineLimit(1)
            // Норма — строкой ниже: на узком iPhone рядом с числом она не влезала,
            // и «100» переносилось на две строки.
            Text(NutritionFormat.grams(value) + (goal == nil ? L(" г") : ""))
                .font(.strain(size: 19, weight: .heavy, design: Theme.fontDesign))
                .monospacedDigit()
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(.numericText())
                .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: value)
            if let goal {
                Text(L("из \(NutritionFormat.grams(goal)) г"))
                    .font(.strain(size: 11, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.42))
                    .lineLimit(1)
            }
            if let goal, goal > 0 {
                LineMeter(value: value / goal, height: 3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Вес натощак

    private var weightCard: some View {
        let dayWeight = self.dayWeight
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                NutritionCaption(text: "Вес натощак")
                Spacer()
                if let dayWeight {
                    Text(WeightFormat.kilogramsPrecise(dayWeight.weight))
                        .font(.strain(size: 15, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(Theme.success)
                        .contentTransition(.numericText())
                        .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: dayWeight.weight)
                }
            }
            HStack(spacing: 10) {
                TextField(dayWeight == nil ? L("Утром, кг") : L("Поправить, кг"), text: $weightInput)
                    .keyboardType(.decimalPad)
                    .focused($typingWeight)
                    .font(.strain(size: 18, weight: .bold, design: Theme.fontDesign))
                    .foregroundStyle(.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 50)
                    .background(Color.tone(typingWeight ? 0.17 : 0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.accent.opacity(typingWeight ? 1 : 0), lineWidth: 1.5))
                    .animation(.easeOut(duration: 0.15), value: typingWeight)
                Button(action: recordWeight) {
                    Text(L("Записать"))
                        .font(.strain(size: 15, weight: .bold))
                        .foregroundStyle(parsedWeight == nil ? Color.ink.opacity(0.4) : .canvas)
                        .padding(.horizontal, 18)
                        .frame(height: 50)
                        .background(parsedWeight == nil ? Color.tone(0.16) : Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.pressable)
                .disabled(parsedWeight == nil)
            }
            Text(L("Попадает в «Замеры веса». Взвешивайся каждое утро натощак — так средний вес недели честный."))
                .font(.strain(size: 12))
                .foregroundStyle(Color.ink.opacity(0.4))
                .fixedSize(horizontal: false, vertical: true)
        }
        .nutritionCard()
    }

    private var parsedWeight: Double? {
        let text = weightInput.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let value = Double(text), value > 20, value < 400 else { return nil }
        return value
    }

    private func recordWeight() {
        guard let parsedWeight else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(Motion.maybe(Motion.card, reduce: reduceMotion)) {
            profile.recordBodyWeight(parsedWeight, on: day)
            weightInput = ""
            typingWeight = false
        }
    }

    // MARK: - Добавить еду

    private var addButtons: some View {
        HStack(spacing: 10) {
            Menu {
                if CameraPicker.isAvailable {
                    Button { startPhoto(camera: true) } label: { Label(L("Снять"), systemImage: "camera") }
                }
                Button { startPhoto(camera: false) } label: { Label(L("Из галереи"), systemImage: "photo.on.rectangle") }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "camera.fill").font(.system(size: 15, weight: .bold))
                    Text(L("Сфоткать еду")).font(.strain(size: 15, weight: .bold))
                }
                .foregroundStyle(.canvas)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            Button {
                addingManually = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.pencil").font(.system(size: 15, weight: .bold))
                    Text(L("Вручную")).font(.strain(size: 15, weight: .bold))
                }
                .foregroundStyle(.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Color.tone(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.pressable)
        }
    }

    /// Без ключа фото разобрать нечем — сначала просим ключ.
    private func startPhoto(camera: Bool) {
        guard GeminiKeychain.load() != nil else {
            showingKey = true
            return
        }
        if camera { showingCamera = true } else { showingLibrary = true }
    }

    private func loadLibrary(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            await MainActor.run {
                libraryPick = nil
                guard let data, let image = UIImage(data: data) else { return }
                photo = PickedPhoto(image: image)
            }
        }
    }

    private func addRecognized(_ foods: [RecognizedFood]) -> Bool {
        let moment = NutritionFormat.moment(on: day)
        return store.add(foods.map {
            FoodEntry(date: moment, name: $0.name, grams: $0.grams, nutrients: $0.nutrients, fromPhoto: true)
        })
    }

    // MARK: - Записи дня

    private var entriesCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            NutritionCaption(text: "Записи · \(dayEntries.count)")
                .padding(.bottom, 6)
            ForEach(Array(dayEntries.enumerated()), id: \.element.id) { index, entry in
                Button { editing = entry } label: { entryRow(entry) }
                    .buttonStyle(.pressable)
                    .contextMenu {
                        Button(role: .destructive) {
                            withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { _ = store.remove(entry) }
                        } label: {
                            Label(L("Удалить"), systemImage: "trash")
                        }
                    }
                if index < dayEntries.count - 1 {
                    Divider().overlay(Color.ink.opacity(0.06))
                }
            }
        }
        .nutritionCard()
    }

    private func entryRow(_ entry: FoodEntry) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.name)
                    .font(.strain(size: 15, weight: .semibold))
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(entryDetail(entry))
                    .font(.strain(size: 12))
                    .foregroundStyle(Color.ink.opacity(0.45))
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(L("\(NutritionFormat.kcal(entry.nutrients.kcal)) ккал"))
                    .font(.strain(size: 15, weight: .bold, design: Theme.fontDesign))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
                Text(NutritionFormat.macros(entry.nutrients))
                    .font(.strain(size: 11))
                    .foregroundStyle(Color.ink.opacity(0.4))
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private func entryDetail(_ entry: FoodEntry) -> String {
        var parts: [String] = []
        if let grams = entry.grams { parts.append("\(NutritionFormat.grams(grams)) г") }
        if entry.fromPhoto { parts.append("по фото") }
        parts.append(NutritionFormat.time(entry.date))
        return parts.joined(separator: " · ")
    }

    private var guideLink: some View {
        Button { showingGuide = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "questionmark.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Как работает метод"))
                        .font(.strain(size: 15, weight: .bold))
                        .foregroundStyle(.ink)
                    Text(L("Почему не формулы и как найти свою норму"))
                        .font(.strain(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.45))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.3))
            }
            .nutritionCard(padding: 16)
        }
        .buttonStyle(.pressable)
    }
}

private struct ManualNutritionGoalSheet: View {
    @Environment(\.dismiss) private var dismiss
    let latestWeight: Double?
    let onSave: (NutritionGoal, Double) -> Void

    @State private var goal: NutritionGoal = .bulk
    @State private var kcalText = "2400"
    @FocusState private var kcalFocused: Bool

    private let presets = [1800, 2200, 2500, 2800, 3200]

    private var parsedKcal: Double? {
        guard let value = Double(kcalText.trimmingCharacters(in: .whitespaces)),
              value >= 1000, value <= 8000 else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        NutritionCaption(text: "Цель")
                        ForEach(NutritionGoal.allCases) { item in
                            let selected = goal == item
                            Button {
                                UISelectionFeedbackGenerator().selectionChanged()
                                goal = item
                            } label: {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(L(item.title))
                                            .font(.strain(size: 16, weight: .bold))
                                            .foregroundStyle(.ink)
                                        Text(L(item.explanation))
                                            .font(.strain(size: 12))
                                            .foregroundStyle(Color.ink.opacity(0.55))
                                    }
                                    Spacer()
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 20))
                                            .foregroundStyle(Theme.accent)
                                    }
                                }
                                .padding(14)
                                .background(Color.tone(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(selected ? Theme.accent : Color.clear, lineWidth: 1.5)
                                )
                            }
                            .buttonStyle(.pressable)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        NutritionCaption(text: "Дневная норма, ккал")
                        HStack(spacing: 8) {
                            TextField("2400", text: $kcalText)
                                .keyboardType(.numberPad)
                                .focused($kcalFocused)
                                .font(.strain(size: 24, weight: .heavy, design: Theme.fontDesign))
                                .monospacedDigit()
                                .foregroundStyle(.ink)
                                .onChange(of: kcalText) { _, next in
                                    let digits = next.filter(\.isNumber)
                                    if digits != next || digits.count > 4 {
                                        kcalText = String(digits.prefix(4))
                                    }
                                }
                            Text(L("ккал"))
                                .font(.strain(size: 16, weight: .bold))
                                .foregroundStyle(Color.ink.opacity(0.45))
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 54)
                        .background(Color.tone(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(kcalFocused ? Theme.accent : Color.ink.opacity(0.08), lineWidth: 1.5)
                        )

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(presets, id: \.self) { preset in
                                    let active = kcalText == String(preset)
                                    Button {
                                        UISelectionFeedbackGenerator().selectionChanged()
                                        kcalText = String(preset)
                                    } label: {
                                        Text("\(preset)")
                                            .font(.strain(size: 13, weight: .bold, design: Theme.fontDesign))
                                            .foregroundStyle(active ? Color.canvas : Color.ink.opacity(0.85))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 8)
                                            .background(active ? Theme.accent : Color.tone(0.14), in: Capsule())
                                    }
                                    .buttonStyle(.pressable)
                                }
                            }
                        }

                        if let kcal = parsedKcal {
                            let preview = NutritionStore.balancedNorm(kcal: kcal, weightKg: latestWeight)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L("Примерное распределение БЖУ"))
                                    .font(.strain(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.ink.opacity(0.5))
                                Text(NutritionFormat.macros(preview))
                                    .font(.strain(size: 15, weight: .bold))
                                    .foregroundStyle(Theme.accent)
                                Text(L("Дальше недельные проверки будут корректировать норму по твоему утреннему весу."))
                                    .font(.strain(size: 12))
                                    .foregroundStyle(Color.ink.opacity(0.5))
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.tone(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        } else {
                            Text(L("Введи значение от 1000 до 8000 ккал"))
                                .font(.strain(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.warning)
                        }
                    }

                    NutritionButton(title: "Сохранить цель", systemImage: "checkmark") {
                        guard let kcal = parsedKcal else { return }
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onSave(goal, kcal)
                        dismiss()
                    }
                    .disabled(parsedKcal == nil)
                    .opacity(parsedKcal == nil ? 0.45 : 1)
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Своя норма калорий"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) {
                    Button(L("Закрыть")) { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(L("Готово")) { kcalFocused = false }
                }
            }
        }
    }
}
