import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// MARK: - Инструкция

private struct GuideItem: Identifiable {
    let id: String
    let icon: String
    let title: String
    let text: String
}

struct InstructionsView: View {
    let programKind: TrainingProgramKind
    /// Открыта из настроек поверх них — сверху кнопка «Готово».
    var onClose: (() -> Void)?
    @State private var opened: String?

    private var items: [GuideItem] {
        var result: [GuideItem] = [
            GuideItem(
                id: "start",
                icon: "flag.checkered",
                title: "Как начать",
                text: programKind.usesFiveRepMax
                    ? "Протестируй настоящий пятиповторный максимум в приседаниях, жиме лёжа и становой тяге. Введи именно проверенные значения — программа рассчитает рабочие веса и постепенное увеличение нагрузки."
                    : "Протестируй 1ПМ в приседаниях, жиме лёжа и становой тяге. Программа рассчитает базовые веса с округлением к 5 кг. Для остальных упражнений подбирай вес по указанному RPE."
            )
        ]
        if programKind == .texas {
            result.append(GuideItem(
                id: "extra",
                icon: "plus.circle",
                title: "Дополнительные упражнения",
                text: "Дополнительные упражнения необязательны, но выбранное упражнение следует выполнять на протяжении всего цикла. Растянутый суперсет рук означает чередование бицепса и трицепса с полноценным отдыхом после каждого подхода."
            ))
        }
        result.append(GuideItem(
            id: "rest",
            icon: "hourglass",
            title: "Отдых",
            text: "Отдыхай до полного восстановления. Минимум — 3 минуты; при необходимости отдых может занимать 10 минут и больше."
        ))
        if programKind == .texas {
            result.append(GuideItem(
                id: "peak",
                icon: "mountain.2.fill",
                title: "Пикирование",
                text: "Пикирование — необязательная часть после основной 12-недельной программы. Используй его только если хочешь проверить 1ПМ или подготовиться к соревнованиям. Перед запуском внеси свежие 5ПМ."
            ))
        }
        if programKind == .upperLower {
            result.append(GuideItem(
                id: "bench14",
                icon: "waveform.path.ecg",
                title: "Жим 14",
                text: "Волновая прогрессия из 14 жимовых тренировок вынесена в отдельный раздел: там весь цикл по подходам, проценты от 1ПМ и своя отметка выполнения. Негативные повторы выполняй только со страхующим и заранее оговорённой подачей штанги."
            ))
        }
        return result
    }

    private var appGuideItems: [GuideItem] {
        [
            GuideItem(
                id: "app-body",
                icon: "figure.stand",
                title: "Где карта тела и журнал?",
                text: "Карта восстановления мышц, замеры и фото тела находятся в разделе «Прогресс → Тело». В журнале можно найти тренировку по упражнению или заметке, отредактировать или удалить запись. История упражнений и восстановление дат доступны в меню «…»."
            ),
            GuideItem(
                id: "app-weights",
                icon: "scalemass.fill",
                title: "Как работают веса и автоприбавка?",
                text: "В готовых программах базовые веса считаются от 5ПМ/1ПМ. В упражнениях со своим весом STRAIN предлагает прибавку (+2,5 кг) после 3 тренировок подряд с выполненной верхней границей повторений. При усилии 9–10/10 или перерыве дольше 3 недель прибавка пропускается специально — это не баг."
            ),
            GuideItem(
                id: "app-pause",
                icon: "pause.circle.fill",
                title: "Пропустил день или заболел?",
                text: "Под кнопкой старта нажми «Изменить расписание». Можно пропустить день, перенести сегодняшнюю тренировку, поставить программу на паузу или снизить веса на 20% на неделю."
            ),
            GuideItem(
                id: "app-workout",
                icon: "dumbbell.fill",
                title: "Фишки во время тренировки",
                text: "Стрелка ↓ сверху сворачивает тренировку — таймер и подходы сохраняются. Иконка графика показывает прошлые подходы и твой рекорд, кнопка замены подбирает аналог занятому тренажёру, а в «…» лежат суперсеты, заметки и калькулятор блинов. Зажми название упражнения, чтобы поменять порядок."
            ),
            GuideItem(
                id: "app-nutrition",
                icon: "fork.knife",
                title: "Питание и «Неделя наблюдения»",
                text: "По методу Лимара первые 7 дней без цели — это нормально: приложение узнаёт твою реальную поддержку по еде и утреннему весу. Если свою норму калорий уже знаешь — нажми «Уже знаю норму — задать цель» прямо на карточке."
            ),
            GuideItem(
                id: "app-chats",
                icon: "bubble.left.and.bubble.right.fill",
                title: "Чаты, голосовые и кружки",
                text: "Короткий тап по 🎤/🎥 переключает голос и кружок, удержание — записывает (вверх ↑ — замок, влево ← — отмена). Свайп влево по сообщению — ответ, двойной тап — 🔥, долгое нажатие — правка, пересылка или удаление."
            )
        ]
    }

    var body: some View {
        ScreenNavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    Text(L("КАК ВСЁ УСТРОЕНО В STRAIN"))
                        .font(.strain(.caption, weight: .bold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                    ForEach(Array(appGuideItems.enumerated()), id: \.element.id) { index, item in
                        GuideCard(item: item, isOpen: opened == item.id) {
                            withAnimation(Motion.card) { opened = opened == item.id ? nil : item.id }
                        }
                        .appearIn(index)
                        .softScroll()
                    }

                    Text(L("О ПРОГРАММЕ"))
                        .font(.strain(.caption, weight: .bold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                        .padding(.top, 8)
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        GuideCard(item: item, isOpen: opened == item.id) {
                            withAnimation(Motion.card) { opened = opened == item.id ? nil : item.id }
                        }
                        .appearIn(index)
                        .softScroll()
                    }
                    rpeCard.appearIn(items.count).softScroll()
                }
                .padding(.horizontal)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .navigationTitle(L("Гид по STRAIN"))
            .toolbar {
                StrainToolbarItem(placement: .confirmationAction) {
                    if let onClose {
                        Button(L("Готово"), action: onClose).font(.strain(.body, weight: .semibold))
                    }
                }
            }
        }
    }

    private var rpeCard: some View {
        CardView {
            Label("RPE", systemImage: "gauge.with.dots.needle.50percent")
                .font(.strain(.title3, weight: .bold))
            Text(L("RPE — субъективная оценка оставшихся повторов в запасе. Записывай ощущения и регулируй нагрузку, если восстановление отличается от обычного."))
                .font(.strain(.subheadline)).foregroundStyle(.secondary)
            VStack(spacing: 8) {
                rpeRow("RPE 7", "3 повтора в запасе", 0.7)
                rpeRow("RPE 8", "2 повтора в запасе", 0.8)
                rpeRow("RPE 9", "1 повтор в запасе", 0.9)
                rpeRow("RPE 10", "предел", 1.0)
            }
        }
    }

    private func rpeRow(_ label: String, _ detail: String, _ value: Double) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.strain(.caption, weight: .bold))
                .frame(width: 58, alignment: .leading)
            LineMeter(value: value, gradient: value >= 0.95 ? Theme.recordGradient : Theme.accentGradient, height: 6)
            Text(L(detail))
                .font(.strain(.caption))
                .foregroundStyle(.secondary)
                .frame(width: 130, alignment: .trailing)
        }
    }
}

private struct GuideCard: View {
    let item: GuideItem
    let isOpen: Bool
    let onTap: () -> Void

    var body: some View {
        CardView(padding: 16) {
            Button(action: onTap) {
                HStack(spacing: 13) {
                    Image(systemName: item.icon)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(Theme.accentGradient, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    Text(L(item.title)).font(.strain(.headline)).foregroundStyle(.primary)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)

            if isOpen {
                Text(L(item.text))
                    .font(.strain(.subheadline))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity.combined(with: .offset(y: -8)))
            }
        }
    }
}

// MARK: - Настройки

private enum SettingsPage: String, Identifiable {
    var id: String { rawValue }
    case profiles = "Профили тренировок"
    case program = "Программа тренировок"
    case schedule = "Расписание"
    case load = "Нагрузка и прогрессия"
    case session = "Во время тренировки"
    case alerts = "Уведомления"
    case appearance = "Оформление"
    case language = "Язык"
    case health = "Apple Здоровье"
    case backup = "Данные и копии"
    case about = "О приложении"
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var profile: ProgramProfile
    let onAddProfile: () -> Void
    let onDeleteProfile: () -> Void
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.dark
    @State private var page: SettingsPage?
    @State private var showAISettings = false
    @State private var showGuide = false

    private func entry(_ target: SettingsPage, _ icon: String, _ detail: String = "") -> some View {
        Button { page = target } label: { settingsLabel(target.rawValue, icon, detail) }
    }

    private func settingsLabel(_ title: String, _ icon: String, _ value: String = "") -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.ink.opacity(0.7)).frame(width: 24)
            Text(L(title)).font(.strain(size: 16, weight: .semibold)).foregroundStyle(.ink)
                .multilineTextAlignment(.leading).layoutPriority(1)
            Spacer(minLength: 0)
            if !value.isEmpty {
                Text(value).font(.strain(size: 14)).foregroundStyle(.secondary).lineLimit(1)
            }
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func panel<Rows: View>(@ViewBuilder rows: () -> Rows) -> some View {
        VStack(spacing: 0) { rows() }
            .buttonStyle(.pressableQuiet)
            .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
    }

    private var line: some View { Divider().padding(.leading, 52) }

    var body: some View {
        ScreenNavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    panel {
                        Button { page = .profiles } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "person.fill").foregroundStyle(Theme.accent)
                                    .frame(width: 46, height: 46).background(Theme.accent.opacity(0.12), in: Circle())
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(profile.name.isEmpty ? L("Профили тренировок") : profile.name)
                                        .font(.strain(.headline)).foregroundStyle(.ink).lineLimit(2)
                                    Text(L("Профили тренировок")).font(.strain(.subheadline)).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }.padding(16).contentShape(Rectangle())
                        }
                    }
                    panel {
                        entry(.program, "square.stack.3d.up", L(profile.programKind.rawValue))
                        line
                        entry(.schedule, "calendar")
                        line
                        entry(.load, "chart.line.uptrend.xyaxis")
                        line
                        entry(.session, "timer")
                    }
                    panel {
                        entry(.alerts, "bell")
                        line
                        entry(.appearance, "circle.lefthalf.filled", L(appearance.title))
                        line
                        entry(.language, "globe", AppLanguage.current.title)
                    }
                    panel {
                        Button { showAISettings = true } label: { settingsLabel("ИИ-тренер", "sparkles") }
                        line
                        entry(.health, "heart")
                        line
                        entry(.backup, "externaldrive")
                    }
                    panel {
                        Button { showGuide = true } label: { settingsLabel("Помощь", "book.closed") }
                        line
                        entry(.about, "info.circle")
                    }
                }.padding(16).padding(.bottom, 92)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Настройки"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $page) { selected in
                SettingsDetail(page: selected, profile: profile, onAddProfile: onAddProfile, onDeleteProfile: onDeleteProfile).strainBackButton()
            }
            .navigationScreen(isPresented: $showGuide) {
                InstructionsView(programKind: profile.programKind, onClose: { showGuide = false })
            }
            .sheet(isPresented: $showAISettings) { GeminiKeySheet() }
        }
    }
}

private struct SettingsDetail: View {
    let page: SettingsPage
    @Environment(\.dismiss) private var dismiss
    @Environment(RestTimer.self) private var restTimer: RestTimer?
    @Query(sort: [SortDescriptor(\ProgramProfile.createdAt)]) private var profiles: [ProgramProfile]
    @AppStorage("activeProfileID") private var activeProfileID = ""
    @Bindable var profile: ProgramProfile
    let onAddProfile: () -> Void
    let onDeleteProfile: () -> Void
    @Environment(\.modelContext) private var modelContext
    @State private var showPeaking = false
    @State private var showNewCycle = false
    @State private var showReset = false
    @State private var resetBench = false
    @State private var showImporter = false
    @State private var shareItem: ShareItem?
    @State private var backupMessage: String?
    @State private var cloudBusy = false
    @State private var confirmCloudRestore = false
    @State private var confirmCloudReplace = false
    private struct PendingCloudUpload {
        let data: Data
        let revision: String?
        let account: String
    }
    @State private var pendingCloudUpload: PendingCloudUpload?
    @AppStorage(GlassPreference.storageKey) private var clearGlass = true
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.dark
    @AppStorage(WarmUp.settingKey) private var warmUpEnabled = true

    // Build only the selected form. Keep the type of the other sections out of the navigation stack.
    private var selectedSection: AnyView {
        switch page {
        case .profiles: return AnyView(profilesOptions)
        case .program: return AnyView(programOptions)
        case .schedule: return AnyView(scheduleOptions)
        case .load: return AnyView(loadOptions)
        case .session: return AnyView(sessionOptions)
        case .alerts: return AnyView(alertsOptions)
        case .appearance: return AnyView(appearanceOptions)
        case .language: return AnyView(languageOptions)
        case .health: return AnyView(healthOptions)
        case .backup: return AnyView(backupOptions)
        case .about: return AnyView(aboutOptions)
        }
    }

    var body: some View {
        Form { selectedSection }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .listSectionSpacing(16)
        .environment(\.defaultMinListRowHeight, 48)
        .navigationTitle(L(page.rawValue))
        .navigationBarTitleDisplayMode(.inline)
        .navigationScreen(isPresented: $showPeaking) { PeakingView(profile: profile) }
        .edgeBackSheet(isPresented: $showNewCycle) {
            // У своей программы максимумов нет — новый цикл считается от её весов.
            if profile.programKind == .custom { CycleFinishView(profile: profile) } else { NewCycleView(profile: profile) }
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(url: item.url).presentationDetents([.medium])
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            importBackup(result)
        }
        .confirmationDialog(profiles.count > 1 ? L("Удалить профиль «\(profile.name)»?") : L("Полностью сбросить профиль?"),
                            isPresented: $showReset, titleVisibility: .visible) {
            Button(profiles.count > 1 ? L("Удалить профиль") : L("Сбросить"), role: .destructive) { closeThen(onDeleteProfile) }
            Button(L("Отмена"), role: .cancel) {}
        }
        .confirmationDialog(L("Восстановить тренировочные данные из облака?"),
                            isPresented: $confirmCloudRestore, titleVisibility: .visible) {
            Button(L("Восстановить")) { restoreCloudBackup() }
            Button(L("Отмена"), role: .cancel) {}
        } message: {
            Text(L("Профили из облачной копии заменят совпадающие профили на этом телефоне."))
        }
        .confirmationDialog(L("Заменить облачную копию данными этого телефона?"),
                            isPresented: $confirmCloudReplace, titleVisibility: .visible) {
            Button(L("Заменить копию"), role: .destructive) {
                if let pending = pendingCloudUpload {
                    pendingCloudUpload = nil
                    uploadCloudBackup(replacing: pending)
                }
            }
            Button(L("Отмена"), role: .cancel) { pendingCloudUpload = nil }
        } message: {
            Text(L("В облаке есть другая копия. Чтобы сохранить её историю на телефоне, выбери «Восстановить из облака». Замена запишет в облако данные этого телефона."))
        }
    }

    @ViewBuilder private var profilesOptions: some View {
        Section {
            ForEach(profiles) { item in
                Button {
                    guard item.profileID != profile.profileID else { return }
                    closeThen { activeProfileID = item.profileID.uuidString }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: item.profileID == profile.profileID ? "person.fill" : "person")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(item.profileID == profile.profileID ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Color.gray.opacity(0.4)),
                                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).foregroundStyle(.primary)
                            Text(L(item.programKind.rawValue)).font(.strain(.caption)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if item.profileID == profile.profileID {
                            Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Theme.accent)
                        }
                    }
                }
            }
            Button {
                closeThen(onAddProfile)
            } label: {
                Label(L("Добавить профиль"), systemImage: "person.badge.plus")
            }
        } header: {
            Text(L("Профили"))
        } footer: {
            Text(L("У каждого профиля своя программа, максимумы, расписание и отметки."))
        }
        Section(L("Имя профиля")) {
            TextField(L("Твоё имя или псевдоним"), text: $profile.name)
                .autocorrectionDisabled()
        }
        Section {
            Button(profiles.count > 1 ? L("Удалить тренировочный профиль") : L("Сбросить тренировочный профиль"), role: .destructive) { showReset = true }
            Text(profiles.count > 1
                 ? L("Удалит максимумы, программу и отметки этого профиля. Остальные профили останутся.")
                 : L("Удалит максимумы, выбранную программу и все отметки, затем вернёт на стартовый выбор."))
                .font(.strain(.caption)).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var programOptions: some View {
        if profile.flexibleCycle { CyclePlanControl(profile: profile).listRowInsets(EdgeInsets()) }
        if profile.programKind == .fullBody { AnyView(fullBodyOptions) }
        if profile.programKind == .texas { AnyView(texasOptions) }
        cycleOptions
        if profile.programKind.hasBenchWave { AnyView(benchOptions) }
    }

    @ViewBuilder private var fullBodyOptions: some View {
            Section {
                Picker(L("Стаж"), selection: $profile.fullBodyLevel) {
                    ForEach(FullBodyLevel.allCases) { Text(L($0.rawValue)).tag($0) }
                }
            } header: {
                Text(L("Тренировочный стаж"))
            } footer: {
                Text(L(profile.fullBodyLevel.explanation))
            }
            Section {
                // Слоты зависят от стажа: сменил стаж — список меняется,
                // а выбранные названия остаются на своих местах.
                ForEach(profile.fullBodyLevel.accessorySlots) { category in
                    ExercisePicker(category: category, value: binding(for: category))
                }
            } header: {
                Text(L("Дополнительные упражнения"))
            } footer: {
                Text(L("Эти упражнения идут в каждой тренировке."))
            }
    }

    @ViewBuilder private var texasOptions: some View {
            Section(L("Уровень")) {
                Picker(L("Уровень"), selection: $profile.level) {
                    ForEach(TrainingLevel.allCases) { Text(L($0.rawValue)).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section(L("Дополнительные упражнения")) {
                ForEach(AdditionalExerciseCategory.allCases) { category in
                    ExercisePicker(category: category, value: binding(for: category))
                }
            }
            Section(L("После 12 недель")) {
                Button {
                    showPeaking = true
                } label: {
                    Label(L("Открыть модуль пикирования"), systemImage: "mountain.2.fill")
                }
                Text(profile.completedDayCount >= 36
                     ? L("Основная программа пройдена — можно запускать.")
                     : L("Рассчитано на тех, кто прошёл основную программу: отмечено \(profile.completedDayCount) из 36. Запустить можно и раньше, отметки основного цикла сохранятся отдельно и вернутся после отмены."))
                    .font(.strain(.caption)).foregroundStyle(.secondary)
            }
    }

    private var cycleOptions: some View {
        Section {
            Button {
                showNewCycle = true
            } label: {
                Label(L("Начать новый цикл"), systemImage: "arrow.triangle.2.circlepath")
            }
        } header: {
            Text(L("Цикл \(profile.cycleNumber)"))
        } footer: {
            Text(L("Программа начнётся заново с новыми максимумами. Отметки прошлого цикла спрячутся, история и графики останутся сквозными."))
        }
    }

    private var benchOptions: some View {
            Section(L("Жим 14")) {
                HStack {
                    Label(L("Отмечено тренировок"), systemImage: "waveform.path.ecg")
                    Spacer()
                    Text("\(profile.completedBenchCount) / \(profile.cycleBenchCount)")
                        .font(.strain(size: 15, weight: .bold, design: Theme.fontDesign))
                        .foregroundStyle(Theme.recordGradient)
                }
                Button(L("Сбросить отметки жима"), role: .destructive) {
                    resetBench = true
                }
                .disabled(profile.completedBenchCount == 0)
                .confirmationDialog(L("Сбросить отметки «Жим 14»?"), isPresented: $resetBench, titleVisibility: .visible) {
                    Button(L("Сбросить"), role: .destructive) { profile.completedBenchSessions = [] }
                    Button(L("Отмена"), role: .cancel) {}
                } message: { Text(L("Сами тренировки останутся в журнале.")) }
            }
    }

    @ViewBuilder private var scheduleOptions: some View {
        Section {
            Picker(L("Порядок"), selection: $profile.scheduleMode) {
                ForEach(ScheduleMode.allCases) { Text(L($0.rawValue)).tag($0) }
            }
            .pickerStyle(.segmented)
        } header: {
            Text(L("Порядок тренировок"))
        } footer: {
            Text(profile.scheduleMode.explanation)
        }

        Section {
            ForEach(1...profile.trainingDayCount, id: \.self) { day in
                Picker(dayLabel(day), selection: weekdayBinding(for: day)) {
                    ForEach(RuDate.weekOrder, id: \.self) { weekday in
                        Text(RuDate.full(weekday: weekday).capitalized).tag(weekday)
                    }
                }
            }
        } header: {
            Text(L("Дни недели"))
        } footer: {
            Text(profile.scheduleMode == .queue
                 ? L("Дни, в которые ты ходишь в зал. Очередь раздаёт тренировки именно по ним.")
                 : L("День недели задаёт тип тренировки. Поменяешь здесь — поменяется и то, что приложение предложит в этот день."))
        }

        if !profile.activeSkips.isEmpty {
            Section {
                ForEach(profile.activeSkips) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                            Text(item.holdsProgression ? L("веса задержаны") : L("без задержки"))
                                .font(.strain(.caption)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            profile.removeSkip(item)
                            ReminderScheduler.reschedule(for: profile)
                            WidgetBridge.publish(profile)
                            SocialService.shared.scheduleSync(from: profile)
                        } label: {
                            Image(systemName: "arrow.uturn.backward")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            } header: {
                Text(L("Пропущено"))
            } footer: {
                Text(L("Пока пропуск с задержкой не закрыт, веса следующих недель стоят на месте. Отметишь тренировку — задержка снимется сама."))
            }
        }
    }

    @ViewBuilder private var loadOptions: some View {
        if profile.programKind != .euthanasia && profile.programKind != .custom {
            Section(L(profile.maximumLabel)) {
                TextField(L("Приседания"), value: clampedRM($profile.squat5RM), format: .number).keyboardType(.decimalPad)
                TextField(L("Жим лёжа"), value: clampedRM($profile.bench5RM), format: .number).keyboardType(.decimalPad)
                TextField(L("Становая тяга"), value: clampedRM($profile.deadlift5RM), format: .number).keyboardType(.decimalPad)
            }
        }

        if profile.supportsAutoregulation {
            Section {
                Toggle(L("Подстраивать веса"), isOn: $profile.autoregulationEnabled)
            } header: {
                Text(L("Автоматическая корректировка нагрузки"))
            } footer: {
                Text(L("После тяжёлого дня приложение спросит, как прошёл рабочий подход по каждому движению, и посчитает следующую неделю от ответа. Каждое движение идёт своим темпом. Пока не отвечаешь, прибавка обычная — 2,5 кг."))
            }
        }

        Section {
            Toggle(L("Отслеживать рабочий вес"), isOn: $profile.accessoryProgressionEnabled)
        } header: {
            Text(L("Дополнительные упражнения"))
        } footer: {
            Text(L("После всех подходов с максимальным числом повторов STRAIN предложит увеличить вес. После трёх тренировок без роста предложит снизить его."))
        }

        Section {
            Picker(L("Шаг прибавки"), selection: $profile.defaultWeightStep) {
                ForEach(ProgramProfile.weightStepOptions, id: \.self) { step in
                    Text(ProgramProfile.weightStepTitle(step)).tag(step)
                }
            }
        } header: {
            Text(L("Блины в зале"))
        } footer: {
            Text(ProgramProfile.weightStepHint(profile.defaultWeightStep) + L(" Для отдельного упражнения шаг можно поменять в его меню на тренировке или в подсказке под упражнением — например, 2,5 кг на блоке и 5 кг на жиме, если мелких блинов нет."))
        }
    }

    @ViewBuilder private var sessionOptions: some View {
        Section {
            Toggle(L("Не гасить экран"), isOn: $profile.keepScreenOn)
        } header: {
            Text(L("В зале"))
        } footer: {
            Text(L("Пока открыта тренировка, экран не уходит в сон. Телефон на лавке между подходами перестанет тухнуть."))
        }

        Section {
            Toggle(L("Звуковой сигнал отдыха"), isOn: Binding(
                get: {
                    restTimer?.isSoundEnabled
                        ?? (UserDefaults.standard.object(forKey: "rest_timer_sound_enabled") as? Bool ?? true)
                },
                set: { value in
                    if let restTimer {
                        restTimer.isSoundEnabled = value
                    } else {
                        UserDefaults.standard.set(value, forKey: "rest_timer_sound_enabled")
                    }
                }
            ))
        } header: {
            Text(L("Таймер отдыха"))
        } footer: {
            Text(L("Короткий звуковой отсчёт за 3, 2, 1 секунды до окончания отдыха и сигнал завершения."))
        }

        Section {
            Toggle(L("Разминочные подходы"), isOn: $warmUpEnabled)
        } header: {
            Text(L("Разминка"))
        } footer: {
            Text(L("Перед рабочим весом в упражнениях со штангой — разминка: пустой гриф, 40, 60 и 80% от рабочего. В записи тренировки, объём и рекорды она не идёт."))
        }
    }

    @ViewBuilder private var alertsOptions: some View {
        Section {
            Toggle(L("Напоминать о тренировке"), isOn: $profile.reminderEnabled)
            if profile.reminderEnabled {
                DatePicker(L("Время"), selection: reminderTime, displayedComponents: .hourAndMinute)
            }
        } header: {
            Text(L("Напоминания"))
        } footer: {
            Text(profile.reminderEnabled
                 ? L("Придёт в дни расписания: \(profile.weekdays.map { RuDate.short(weekday: $0) }.joined(separator: ", ")). Дни можно изменить в разделе «Расписание».")
                 : L("Уведомление в дни, которые стоят в расписании. Веса в нём не пишутся: они меняются каждую неделю, а уведомление система повторяет одно и то же."))
        }

        if SocialService.shared.isSignedIn {
            Section {
                Toggle(L("Сообщения и приглашения"), isOn: Binding(
                    get: { SocialNotifier.shared.isEnabled },
                    set: { SocialNotifier.shared.isEnabled = $0 }
                ))
            } header: {
                Text(L("Уведомления друзей"))
            } footer: {
                Text(L("Локальные уведомления в фоне о новых сообщениях и приглашениях потренироваться вместе."))
            }
        }
    }

    @ViewBuilder private var appearanceOptions: some View {
        Section {
            Picker(L("Тема"), selection: $appearance) {
                ForEach(AppAppearance.allCases) { option in
                    Text(L(option.title)).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            // Только там, где стекло настоящее: до iOS 26 оно нарисовано и не меняется.
            if GlassPreference.isSupported {
                Toggle(L("Прозрачная нижняя панель"), isOn: $clearGlass)
            }
        } header: {
            Text(L("Оформление"))
        } footer: {
            Text(GlassPreference.isSupported
                 ? L("«Как в системе» — тема меняется вместе с iPhone. Настройка прозрачности меняет оформление нижней панели вкладок.")
                 : L("«Как в системе» — тема меняется вместе с iPhone: днём светлая, вечером тёмная, если так настроено."))
        }
    }

    @ViewBuilder private var languageOptions: some View {
        Section {
            Picker(L("Язык"), selection: Binding(
                get: { AppLanguage.current },
                set: { AppLanguage.save($0) }
            )) {
                ForEach(AppLanguage.allCases) { option in
                    Text(verbatim: option.title).tag(option)
                }
            }
        }
    }

    @ViewBuilder private var healthOptions: some View {
        if !HealthKitService.shared.isAvailable {
            Section {
                Label(L("Недоступно в этой сборке"), systemImage: "heart.slash")
                    .foregroundStyle(.secondary)
            } header: {
                Text(L("Apple Здоровье"))
            } footer: {
                Text(L("Приложение установлено с бесплатным Apple ID, а «Здоровье» Apple открывает только приложениям с платным аккаунтом разработчика. Тренировки, рекорды и вес тела всё равно хранятся в STRAIN."))
            }
        }

        if HealthKitService.shared.isAvailable {
            Section {
                Toggle(L("Синхронизация с HealthKit"), isOn: Binding(
                    get: { HealthKitService.shared.isEnabled },
                    set: { enabled in
                        HealthKitService.shared.isEnabled = enabled
                        if enabled {
                            Task {
                                _ = await HealthKitService.shared.requestAuthorization()
                            }
                        }
                    }
                ))
            } header: {
                Text(L("Apple Здоровье"))
            } footer: {
                Text(L("Автоматически сохраняет тренировки в приложении «Здоровье» и позволяет подтягивать вес тела."))
            }
        }
    }

    @ViewBuilder private var backupOptions: some View {
        Section {
            Button {
                exportBackup()
            } label: {
                Label(L("Сохранить в файл"), systemImage: "square.and.arrow.up")
            }
            Button {
                showImporter = true
            } label: {
                Label(L("Восстановить из файла"), systemImage: "square.and.arrow.down")
            }
            Button {
                exportCSV()
            } label: {
                Label(L("Экспорт тренировок (CSV)"), systemImage: "tablecells")
            }
            if let backupMessage {
                Text(L(backupMessage)).font(.strain(.caption)).foregroundStyle(.secondary)
            }
        } header: {
            Text(L("Резервная копия"))
        } footer: {
            Text(L("Копия — файл со всеми профилями, максимумами, расписанием и историей; тот же формат читает версия для Android. Таблица — записанные подходы в CSV, открывается в Excel."))
        }

        if SocialService.shared.isSignedIn {
            Section {
                Toggle(L("Автосохранение раз в день"), isOn: Binding(
                    get: { SocialService.shared.autoCloudBackupEnabled },
                    set: { SocialService.shared.autoCloudBackupEnabled = $0 }
                ))
                Button {
                    uploadCloudBackup()
                } label: {
                    Label(cloudBusy ? L("Сохраняю…") : L("Сохранить в облако"), systemImage: "icloud.and.arrow.up")
                }
                .disabled(cloudBusy)
                Button {
                    confirmCloudRestore = true
                } label: {
                    Label(L("Восстановить из облака"), systemImage: "icloud.and.arrow.down")
                }
                .disabled(cloudBusy)
                if SocialService.shared.lastCloudBackupAt > 0 {
                    let date = Date(timeIntervalSince1970: SocialService.shared.lastCloudBackupAt / 1000)
                    Text(L("Последняя копия: \(RuDate.dayMonth(date))"))
                        .font(.strain(.caption))
                        .foregroundStyle(.secondary)
                }
                if SocialService.shared.cloudBackupNeedsReview {
                    Text(L("Автосохранение приостановлено: в облаке другая копия. Восстанови её или подтверди замену данными этого телефона."))
                        .font(.strain(.caption))
                        .foregroundStyle(Theme.warning)
                }
            } header: {
                Text(L("Облачная копия STRAIN"))
            } footer: {
                Text(L("История тренировок, программы и замеры сохраняются на сервере в твоём аккаунте STRAIN."))
            }
            .task {
                _ = try? await SocialService.shared.fetchCloudBackupMeta()
            }
        }
    }

    @ViewBuilder private var aboutOptions: some View {
        Section {
            AppVersionRow()
        } header: {
            Text(L("Приложение"))
        }

        Section {
            Link("GitHub", destination: URL(string: "https://github.com/Kelw1n/STRAIN")!)
        }
    }

    // MARK: - Резервная копия

    private func exportBackup() {
        do {
            shareItem = ShareItem(url: try BackupService.writeTemporaryFile(profiles, activeProfileID: profile.profileID))
        } catch {
            backupMessage = "Не удалось собрать копию"
        }
    }

    private func exportCSV() {
        do {
            shareItem = ShareItem(url: try CSVExport.writeTemporaryFile(profiles))
        } catch {
            backupMessage = "Не удалось собрать таблицу"
        }
    }

    private func uploadCloudBackup(replacing pending: PendingCloudUpload? = nil) {
        guard !cloudBusy else { return }
        guard let account = pending?.account ?? SocialService.shared.token else { return }
        cloudBusy = true
        Task {
            defer { cloudBusy = false }
            do {
                let upload: PendingCloudUpload
                if let pending {
                    upload = pending
                } else {
                    let data = try BackupService.export(profiles, activeProfileID: profile.profileID, socialToken: nil)
                    let remote = try await SocialService.shared.fetchCloudBackupMeta()
                    guard SocialService.shared.token == account else { throw CancellationError() }
                    upload = PendingCloudUpload(data: data, revision: remote.revision, account: account)
                    if remote.exists == true && remote.revision != SocialService.shared.cloudBackupRevision {
                        pendingCloudUpload = upload
                        confirmCloudReplace = true
                        return
                    }
                }
                _ = try await SocialService.shared.uploadCloudBackup(upload.data, expectedRevision: upload.revision, account: upload.account)
                backupMessage = "Копия сохранена в облаке"
            } catch {
                backupMessage = error.socialMessage ?? "Не удалось сохранить в облако"
            }
        }
    }

    private func restoreCloudBackup() {
        guard !cloudBusy else { return }
        guard let account = SocialService.shared.token else { return }
        SocialService.shared.cancelAutoBackup()
        cloudBusy = true
        Task {
            defer { cloudBusy = false }
            do {
                let payload = try await SocialService.shared.downloadCloudBackup()
                guard !Task.isCancelled, SocialService.shared.token == account else { return }
                guard let data = payload.data.data(using: .utf8) else {
                    backupMessage = "Неверный формат облачной копии"
                    return
                }
                let archive = try BackupService.archive(from: data)
                guard let first = archive.profiles.first else {
                    backupMessage = "В облачной копии нет профилей"
                    return
                }
                let count = try BackupService.restore(archive, into: modelContext, existing: profiles)
                NutritionStore.shared.reload()
                SocialService.shared.didRestoreCloudBackup(payload, account: account)
                let freshProfiles = (try? modelContext.fetch(FetchDescriptor<ProgramProfile>())) ?? profiles
                let targetProfile = UUID(uuidString: first.id).flatMap { id in freshProfiles.first { $0.profileID == id } } ?? profile
                ReminderScheduler.reschedule(for: targetProfile)
                WidgetBridge.publish(targetProfile)
                backupMessage = "Из облака восстановлено профилей: \(count). Открыт «\(first.name)»."
                if let id = UUID(uuidString: first.id), id != profile.profileID {
                    closeThen { activeProfileID = id.uuidString }
                }
            } catch {
                backupMessage = error.socialMessage ?? "Не удалось восстановить из облака"
            }
        }
    }

    /// Часы и минуты хранятся числами: `Date` в модели тянул бы за собой дату,
    /// которая напоминанию не нужна и только путала бы при переносе копии.
    private var reminderTime: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(from: DateComponents(hour: profile.reminderHour, minute: profile.reminderMinute))
                    ?? Date()
            },
            set: { value in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: value)
                profile.reminderHour = parts.hour ?? 18
                profile.reminderMinute = parts.minute ?? 0
            }
        )
    }

    private func importBackup(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else {
            backupMessage = "Файл не выбран"
            return
        }
        // Файл лежит вне песочницы приложения, доступ надо запросить явно.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        do {
            let archive = try BackupService.archive(from: try Data(contentsOf: url))
            guard let first = archive.profiles.first else {
                backupMessage = "В файле нет профилей"
                return
            }
            let count = try BackupService.restore(archive, into: modelContext, existing: profiles)
            NutritionStore.shared.reload()
            SocialService.shared.adoptBackupToken(archive.socialToken)
            let freshProfiles = (try? modelContext.fetch(FetchDescriptor<ProgramProfile>())) ?? profiles
            let targetProfile = UUID(uuidString: first.id).flatMap { id in freshProfiles.first { $0.profileID == id } } ?? profile
            ReminderScheduler.reschedule(for: targetProfile)
            WidgetBridge.publish(targetProfile)
            // Сразу открываем восстановленный профиль: иначе после переустановки
            // на экране остаётся новый пустой, и кажется, что копия не применилась.
            backupMessage = "Восстановлено профилей: \(count). Открыт «\(first.name)»."
            if let id = UUID(uuidString: first.id), id != profile.profileID {
                closeThen { activeProfileID = id.uuidString }
            }
        } catch {
            backupMessage = "Не удалось восстановить копию STRAIN"
        }
    }

    /// Сначала закрыть лист, потом менять профиль: иначе экран под ним пересобирается
    /// прямо во время анимации закрытия.
    private func closeThen(_ action: @escaping () -> Void) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: action)
    }

    private func clampedRM(_ source: Binding<Double>) -> Binding<Double> {
        Binding(
            get: { source.wrappedValue },
            set: { val in
                guard val.isFinite else { return }
                source.wrappedValue = min(500, max(20, val))
            }
        )
    }

    /// Название тренировочного дня в расписании: «День 1 · Верх тяжёлый».
    private func dayLabel(_ day: Int) -> String {
        let title = profile.workoutPlan.weeks.first?.days.first { $0.number == day }?.title
        guard let title, profile.programKind.hasBenchWave else { return "День \(day)" }
        return "День \(day) · " + title.prefix(1) + title.dropFirst().lowercased()
    }

    private func weekdayBinding(for day: Int) -> Binding<Int> {
        Binding(
            get: { profile.weekday(forDay: day) },
            set: { profile.setWeekday($0, forDay: day) }
        )
    }

    private func binding(for category: AdditionalExerciseCategory) -> Binding<String?> {
        Binding(get: { get(category) }, set: { set(category, $0) })
    }

    private func get(_ category: AdditionalExerciseCategory) -> String? {
        switch category {
        case .pull: return profile.pull
        case .arms: return profile.arms
        case .core: return profile.core
        case .back: return profile.back
        case .press: return profile.press
        }
    }

    private func set(_ category: AdditionalExerciseCategory, _ value: String?) {
        switch category {
        case .pull: profile.pull = value
        case .arms: profile.arms = value
        case .core: profile.core = value
        case .back: profile.back = value
        case .press: profile.press = value
        }
    }
}

// MARK: - Пикирование

struct PeakingView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var profile: ProgramProfile

    private var plan: WorkoutPlan { ProgramCalculator.generatePeaking(input: profile.peakingInput) }

    private func peakBinding(_ keyPath: ReferenceWritableKeyPath<ProgramProfile, Double?>, fallback: Double) -> Binding<Double> {
        Binding(
            get: { profile[keyPath: keyPath] ?? fallback },
            set: { profile[keyPath: keyPath] = $0 }
        )
    }

    var body: some View {
        ScreenNavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ScreenHeader(
                        eyebrow: "после 12 недель",
                        title: "Пикирование",
                        subtitle: "Подготовка к тесту 1ПМ. Подтверди свежие 5ПМ: они сохранятся отдельно и не изменят основную программу."
                    )
                    .padding(.top, 8)
                    .appearIn(0)

                    CardView {
                        Text(L("Свежие 5ПМ")).font(.strain(.headline))
                        peakField("Приседания", peakBinding(\.peakSquat5RM, fallback: profile.squat5RM))
                        peakField("Жим лёжа", peakBinding(\.peakBench5RM, fallback: profile.bench5RM))
                        peakField("Становая тяга", peakBinding(\.peakDeadlift5RM, fallback: profile.deadlift5RM))
                        Button {
                            WorkoutSessionManager.shared.forgetProfile(profile.profileID)
                            withAnimation(Motion.card) {
                                profile.peakSquat5RM = profile.peakSquat5RM ?? profile.squat5RM
                                profile.peakBench5RM = profile.peakBench5RM ?? profile.bench5RM
                                profile.peakDeadlift5RM = profile.peakDeadlift5RM ?? profile.deadlift5RM
                                profile.peakingActive = true
                            }
                            WidgetBridge.publish(profile)
                            SocialService.shared.scheduleSync(from: profile)
                        } label: {
                            Label(profile.peakingActive ? L("Пикирование активно") : L("Запустить пикирование"),
                                  systemImage: profile.peakingActive ? "checkmark.circle.fill" : "mountain.2.fill")
                        }
                        .buttonStyle(GradientButtonStyle(
                            gradient: profile.peakingActive ? Theme.successGradient : Theme.accentGradient,
                            glow: profile.peakingActive ? Theme.success : Theme.accent
                        ))
                        .disabled(profile.peakingActive)
                        Text(profile.peakingActive
                             ? L("«Сегодня» и «План» показывают пиковый цикл. Отметки основной программы сохранены отдельно и вернутся после отмены.")
                             : L("После запуска «Сегодня» и «План» переключатся на пиковый цикл."))
                            .font(.strain(.caption)).foregroundStyle(.secondary)
                    }
                    .appearIn(1)

                    ForEach(Array(plan.weeks.enumerated()), id: \.element.id) { index, week in
                        CardView {
                            Text(L("Неделя \(week.number)")).font(.strain(.headline))
                            ForEach(week.days) { day in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(day.title)
                                        .font(.strain(.caption, weight: .bold))
                                        .foregroundStyle(Theme.accentGradient)
                                    Text(day.exercises.map { "\($0.name) · \($0.load.displayText)" }.joined(separator: "\n"))
                                        .font(.strain(.caption))
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .appearIn(index + 2)
                        .softScroll()
                    }

                    if profile.peakingActive {
                        Button(L("Отменить пикирование"), role: .destructive) {
                            WorkoutSessionManager.shared.forgetProfile(profile.profileID)
                            withAnimation(Motion.card) {
                                // Отметки пикового цикла уходят ДО сброса `peakingActive`,
                                // пока `isOwnKey` указывает на пиковое пространство имён.
                                profile.completedDayKeys.removeAll { profile.isOwnKey($0) }
                                profile.peakingActive = false
                                profile.deloadWeek = nil
                                profile.peakSquat5RM = nil
                                profile.peakBench5RM = nil
                                profile.peakDeadlift5RM = nil
                            }
                            WidgetBridge.publish(profile)
                            SocialService.shared.scheduleSync(from: profile)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .navigationTitle(L("Пикирование"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .confirmationAction) {
                    Button(L("Готово")) { dismiss() }.font(.strain(.body, weight: .semibold))
                }
            }
        }
    }

    private func peakField(_ title: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(title).font(.strain(.subheadline))
            Spacer()
            TextField(L("кг"), value: Binding(
                get: { value.wrappedValue },
                set: { v in
                    guard v.isFinite else { return }
                    value.wrappedValue = min(500, max(20, v))
                }
            ), format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.strain(size: 17, weight: .bold, design: Theme.fontDesign))
                .frame(width: 80)
            Text(L("кг")).font(.strain(.caption)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
