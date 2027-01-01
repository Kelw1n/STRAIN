import SwiftUI
import UIKit

// MARK: - Библиотека упражнений

/// «Упражнения», как в REBRN: поиск, фильтры «Мышцы» и «Инвентарь», разделы
/// по группам мышц. В режиме выбора упражнения отмечаются галочкой, внизу
/// кнопка «Дальше · N»; «i» открывает технику.
struct ExerciseLibraryView: View {
    @Bindable var profile: ProgramProfile
    /// Выбор для шаблона или идущей тренировки. Нет — просто библиотека.
    var onPick: (([LibraryExercise]) -> Void)?
    var pickTitle = "Дальше"
    /// Single selection opens a plan draft. Never mutate the library in this mode.
    var onChoose: ((String) -> Void)? = nil
    @State private var closing = false

    private func choose(_ name: String) {
        guard let onChoose, !closing else { return }
        closing = true
        searching = false
        onChoose(name)
        dismiss()
    }

    private func createExercise() {
        if onChoose != nil { choose(query) } else { creating = true }
    }


    @Environment(\.dismiss) private var dismiss
    @Namespace private var artZoom
    @State private var query = ""
    @State private var group: String?
    @State private var equipment: String?
    @State private var picked: [LibraryExercise] = []
    @State private var detail: LibraryExercise?
    @State private var creating = false
    @State private var scanning = false
    @State private var filterOpen = false
    @State private var filterByGroup = true
    @FocusState private var searching: Bool

    private var isPicking: Bool { onPick != nil || onChoose != nil }

    var body: some View {
        let items = ExerciseLibrary.filter(profile.exerciseLibrary, query: query, group: group, equipment: equipment)
        let sections = ExerciseLibrary.sections(items, group: group)
        ScreenNavigationStack {
            ZStack(alignment: .bottom) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: []) {
                        searchField
                            .padding(.bottom, 10)
                        if onChoose != nil {
                            Button(action: createExercise) {
                                Label(L("Создать вручную"), systemImage: "square.and.pencil")
                                    .font(.strain(size: 15, weight: .semibold))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                            }
                            .foregroundStyle(Theme.accent)
                            .padding(.bottom, 6)
                        }
                        Button { scanning = true } label: {
                            Label(L("Что за тренажёр?"), systemImage: "camera.viewfinder")
                                .font(.strain(size: 15, weight: .bold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                                .background(Color.tone(0.11), in: RoundedRectangle(cornerRadius: 14))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.pressable)
                        .foregroundStyle(Color.ink)
                        .padding(.bottom, 10)
                        filters
                            .padding(.bottom, 14)
                        if sections.isEmpty {
                            empty
                        }
                        ForEach(sections, id: \.group.id) { section in
                            Text(section.group.title.uppercased())
                                .font(.strain(size: 12, weight: .bold))
                                .tracking(1.2)
                                .foregroundStyle(Color.ink.opacity(0.45))
                                .padding(.top, 12)
                                .padding(.bottom, 4)
                            ForEach(Array(section.items.enumerated()), id: \.element.id) { index, item in
                                row(item)
                                if index < section.items.count - 1 {
                                    Divider().overlay(Color.ink.opacity(0.06)).padding(.leading, 84)
                                }
                            }
                        }
                        Spacer(minLength: onPick != nil ? 110 : 40)
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .screenBackground()

                if onPick != nil && !picked.isEmpty {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        onPick?(picked)
                        dismiss()
                    } label: {
                        Text("\(pickTitle.uppercased()) · \(picked.count)")
                            .font(.strain(size: 16, weight: .black, design: Theme.fontDesign))
                            .tracking(1.2)
                            .foregroundStyle(.canvas)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .background(Color.ink, in: Capsule())
                    }
                    .buttonStyle(.pressable)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(Motion.snappy, value: picked.isEmpty)
            .strainMenu($filterOpen, leading: filterByGroup) {
                filterRows
            }
            .navigationTitle(L("Упражнения"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarLeading) {
                    Button(isPicking ? L("Отмена") : L("Готово")) { dismiss() }
                        .foregroundStyle(Color.ink.opacity(0.7))
                }
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(action: createExercise) {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.ink)
                    }
                    .accessibilityLabel(L("Создать упражнение"))
                }
            }
            .zoomScreen(item: $detail, sourceID: \.id, in: artZoom) { item in
                ExerciseDetailView(profile: profile, exercise: item)
            }
        }

        .sheet(isPresented: $scanning) { EquipmentScannerSheet() }
        .sheet(isPresented: $creating) {
            CustomExerciseSheet(initialName: query) { exercise in
                profile.saveCustomExercise(exercise)
                if isPicking { picked.append(exercise) }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.45))
            TextField(L("Поиск упражнения"), text: $query)
                .focused($searching)
                .font(.strain(size: 16, weight: .semibold))
                .foregroundStyle(.ink)
                .submitLabel(.search)
            if !query.isEmpty {
                Button {
                    Haptics.soft(0.45)
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.ink.opacity(0.35))
                }
                .buttonStyle(.pressableQuiet)
                .accessibilityLabel(L("Очистить"))
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(Color.tone(0.11), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var filters: some View {
        HStack(spacing: 10) {
            filterMenu(byGroup: true, title: "Мышцы", value: group, options: ExerciseLibrary.groups)
            filterMenu(byGroup: false, title: "Инвентарь", value: equipment, options: ExerciseLibrary.equipment)
        }
        .strainMenuSource()
    }

    @ViewBuilder private var filterRows: some View {
        let options = filterByGroup ? ExerciseLibrary.groups : ExerciseLibrary.equipment
        let current = filterByGroup ? group : equipment
        StrainMenuRow(title: L("Все"), symbol: "square.grid.2x2", selected: current == nil) { selectFilter(nil) }
        ForEach(options) { option in
            StrainMenuRow(title: L(option.title), symbol: filterByGroup ? "figure.strengthtraining.traditional" : "dumbbell",
                          selected: current == option.id) { selectFilter(option.id) }
        }
    }

    private func selectFilter(_ id: String?) {
        filterOpen = false
        if filterByGroup { group = id } else { equipment = id }
        Haptics.tick()
    }

    private func filterMenu(byGroup: Bool, title: String, value: String?, options: [ExerciseLibrary.Option]) -> some View {
        Button {
            searching = false
            filterByGroup = byGroup
            filterOpen = true
        } label: {
            HStack {
                Text(L(options.first { $0.id == value }?.title ?? title))
                    .font(.strain(size: 15, weight: .bold))
                    .foregroundStyle(value == nil ? Color.ink.opacity(0.85) : Theme.accent)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.5))
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 46)
            .background(Color.tone(0.11), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(value == nil ? Color.clear : Theme.accent.opacity(0.6), lineWidth: 1))
        }
        .buttonStyle(.pressableQuiet)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.3))
            Text(L("Ничего не нашлось"))
                .font(.strain(size: 16, weight: .bold))
                .foregroundStyle(.ink)
            if group != nil || equipment != nil {
                Button(L("Сбросить фильтры")) { group = nil; equipment = nil }
                    .frame(minHeight: 44)
            }
            Button(L("Создать «\(query.isEmpty ? "своё" : query)»")) { createExercise() }
                .font(.strain(size: 15, weight: .semibold))
                .foregroundStyle(Theme.accent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private func row(_ item: LibraryExercise) -> some View {
        let selected = picked.contains { $0.id == item.id }
        return HStack(spacing: 12) {
            Button {
                if isPicking {
                    UISelectionFeedbackGenerator().selectionChanged()
                    if onChoose != nil { choose(item.name); return }
                    withAnimation(Motion.snappy) {
                        if selected { picked.removeAll { $0.id == item.id } } else { picked.append(item) }
                    }
                } else {
                    detail = item
                }
            } label: {
                HStack(spacing: 12) {
                    ExerciseThumb(name: item.name, size: 60)
                        .zoomSource(item.id, in: artZoom, cornerRadius: 15)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name)
                            .font(.strain(size: 16, weight: .semibold))
                            .foregroundStyle(.ink)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                        Text(ExerciseLibrary.groupTitle(item.group) + (item.isCustom ? L(" · своё") : ""))
                            .font(.strain(size: 12))
                            .foregroundStyle(Color.ink.opacity(0.45))
                    }
                    Spacer(minLength: 6)
                    if onPick != nil {
                        ZStack {
                            Circle().strokeBorder(Color.ink.opacity(selected ? 0 : 0.25), lineWidth: 2)
                                .background(Circle().fill(selected ? Theme.accent : Color.clear))
                            if selected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .black))
                                    .foregroundStyle(.canvas)
                            }
                        }
                        .frame(width: 26, height: 26)
                    } else if onChoose == nil {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.ink.opacity(0.3))
                    }
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            if isPicking {
                Button { detail = item } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 19, weight: .regular))
                        .foregroundStyle(Color.ink.opacity(0.5))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L("Техника: \(item.name)"))
            }
        }
        .contextMenu {
            if item.isCustom && onChoose == nil {
                Button(role: .destructive) {
                    profile.deleteCustomExercise(item.id)
                    picked.removeAll { $0.id == item.id }
                } label: {
                    Label(L("Удалить своё упражнение"), systemImage: "trash")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Техника упражнения

/// Карточка упражнения: картинка, инвентарь, мышцы, как выполнять и прогресс.
struct ExerciseDetailView: View {
    @Bindable var profile: ProgramProfile
    let exercise: LibraryExercise

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabIndicator
    @State private var tab = 0

    private struct ResultRow: Identifiable {
        let id: String
        let username: String
        let weight: Double
        let reps: Int
    }
    @State private var leaders: [ResultRow] = []
    @State private var loading = false
    @State private var failed = false
    @State private var request = 0

    var body: some View {
        ScreenNavigationStack {
            VStack(spacing: 0) {
                ZStack(alignment: .leading) {
                    Text(exercise.name)
                        .font(.strain(size: 17, weight: .bold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.78)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 58)
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 16, weight: .bold))
                            .frame(width: 40, height: 40)
                            .background(Color.ink.opacity(0.12), in: Circle())
                            .frame(width: 46, height: 46)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(L("Готово"))
                    .padding(.leading, 12)
                }
                .padding(.vertical, 7)
                Divider()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 20) {
                        ForEach(0..<3, id: \.self) { i in
                            Button {
                                if tab != i { Haptics.tick() }
                                withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { tab = i }
                            } label: {
                                Text([L("Техника"), L("Прогресс"), L10n.isEnglish ? "Leaderboard" : L("Таблица лидеров")][i])
                                    .font(.strain(size: 15, weight: tab == i ? .bold : .regular))
                                    .foregroundStyle(Color.ink.opacity(tab == i ? 1 : 0.55))
                                    .frame(height: 44)
                                    .overlay(alignment: .bottom) {
                                        if tab == i {
                                            Rectangle()
                                                .fill(Theme.accent)
                                                .frame(height: 2)
                                                .matchedGeometryEffect(id: "exerciseDetailTab", in: tabIndicator)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(tab == i ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 16)
                }
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if tab == 0 {
                            artwork
                            technique.padding(.horizontal, 16)
                        } else if tab == 1 {
                            progress.padding(16)
                        } else {
                            standings.padding(16)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 32)
                }
                .id(tab)
            }
            .foregroundStyle(.ink)
            .background(Color.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var artwork: some View {
        Rectangle().fill(Color(red: 0.94, green: 0.94, blue: 0.90))
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .overlay {
                if let image = ExerciseArt.shared.image(for: exercise.name) {
                    Image(uiImage: image).resizable().scaledToFit().padding(4)
                } else {
                    Image(systemName: "dumbbell.fill").font(.system(size: 58)).foregroundStyle(.gray)
                }
            }
    }

    private func chip(_ title: String, primary: Bool = false) -> some View {
        Text(title)
            .font(.strain(size: 13, weight: .bold))
            .foregroundStyle(primary ? Color.white : Color.ink)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(primary ? Theme.accent : Color.ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }

    private var displayExercise: LibraryExercise {
        exercise.isCustom && exercise.steps.isEmpty
            ? ExerciseLibrary.detail(exercise.name, custom: profile.customExercises)
            : exercise
    }

    private var technique: some View {
        let info = displayExercise
        return VStack(alignment: .leading, spacing: 16) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    chip(ExerciseLibrary.equipmentTitle(info.equipment))
                    if let guide = ExerciseLibrary.guide(info.id) {
                        chip(guide.movement)
                        chip(guide.level)
                    }
                }
            }
            Text(L("Мышцы").uppercased())
                .font(.strain(size: 12, weight: .bold)).foregroundStyle(Color.ink.opacity(0.55))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    chip(ExerciseLibrary.groupTitle(info.group), primary: true)
                    ForEach(info.secondary, id: \.self) { chip(ExerciseLibrary.groupTitle($0)) }
                }
            }
            if let guide = ExerciseLibrary.guide(info.id) {
                Text(guide.description)
                    .font(.strain(size: 16)).foregroundStyle(Color.ink.opacity(0.68))
            }
            if !info.steps.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("Как выполнять"))
                        .font(.strain(size: 14, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.52))
                        .padding(.bottom, 6)
                    ForEach(Array(info.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            Text("\(index + 1)")
                                .font(.strain(size: 18, weight: .heavy, design: Theme.fontDesign))
                                .monospacedDigit()
                                .foregroundStyle(Theme.accent)
                                .frame(width: 18, alignment: .leading)
                            Text(step)
                                .font(.strain(size: 16))
                                .foregroundStyle(.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 12)
                        if index < info.steps.count - 1 {
                            Divider().overlay(Color.ink.opacity(0.08))
                        }
                    }
                }
            } else if info.isCustom {
                Text(L("Своё упражнение — техники здесь нет."))
                    .font(.strain(size: 14))
                    .foregroundStyle(Color.ink.opacity(0.5))
            }
        }
    }

    private var standings: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.isEnglish ? "Best set per athlete in recent feed posts, ranked by weight then reps." : L("Лучший подход каждого автора в недавних публикациях ленты. Сначала по весу, затем по повторениям."))
                .font(.strain(size: 14)).foregroundStyle(Color.ink.opacity(0.6))
            if loading {
                ProgressView()
            } else if failed || !leaders.isEmpty {
                if failed {
                    Button(L10n.isEnglish ? "Couldn’t load all results. Retry" : L("Не все результаты загружены. Повторить")) { request += 1 }
                }
                leaderRows
            } else {
                Text(L10n.isEnglish ? "No recent results for this exercise." : L("В недавних публикациях нет результатов по этому упражнению."))
            }
        }
        .task(id: request) { await loadLeaders() }
    }

    private var leaderRows: some View {
        ForEach(Array(leaders.enumerated()), id: \.element.id) { rank, row in
            HStack {
                Text("\(rank + 1)").foregroundStyle(Theme.accent)
                Text("@" + row.username).lineLimit(1)
                Spacer()
                Text(row.weight > 0 ? "\(WeightFormat.kilogramsPrecise(row.weight)) × \(row.reps)" : "\(row.reps) " + (L10n.isEnglish ? "reps" : L("повт.")))
            }
            .font(.strain(size: 15, weight: .bold))
            Divider()
        }
    }

    @MainActor private func loadLeaders() async {
        loading = true
        failed = false
        defer { loading = false }
        let key = ExerciseLibrary.detailKey(exercise.name)
        var best: [String: ResultRow] = [:]
        var cursor: String?
        do {
            for _ in 0..<3 {
                try Task.checkCancellation()
                let page = try await SocialService.shared.feed(.all, before: cursor)
                for post in page.posts {
                    for entry in post.workout.exercises where ExerciseLibrary.detailKey(entry.name) == key {
                        for set in entry.sets where set.reps > 0 {
                            let id = post.author.id
                            if let old = best[id], (old.weight, old.reps) >= (set.weight, set.reps) { continue }
                            best[id] = ResultRow(id: id, username: post.author.username, weight: set.weight, reps: set.reps)
                        }
                    }
                }
                guard let next = page.olderCursor, next != cursor else { break }
                cursor = next
            }
        } catch {
            if Task.isCancelled { return }
            failed = true
        }
        leaders = best.values.sorted {
            if $0.weight != $1.weight { return $0.weight > $1.weight }
            if $0.reps != $1.reps { return $0.reps > $1.reps }
            return $0.username < $1.username
        }
    }

    private var progress: some View {
        let points = profile.history(forExerciseNamed: exercise.name)
        return VStack(alignment: .leading, spacing: 14) {
            if points.isEmpty {
                Text(L("Ещё не делал. Сделаешь в тренировке — здесь появятся лучший вес и история."))
                    .font(.strain(size: 15))
                    .foregroundStyle(Color.ink.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: 10) {
                    stat("Лучший вес", WeightFormat.kilogramsPrecise(points.map(\.best).max() ?? 0))
                    stat("Тренировок", "\(points.count)")
                    stat("Прошлый раз", WeightFormat.kilogramsPrecise(points.last?.best ?? 0))
                }
                NavigationLink {
                    ExerciseHistoryView(profile: profile, name: exercise.name)
                } label: {
                    HStack {
                        Text(L("Вся история"))
                            .font(.strain(size: 15, weight: .bold))
                            .foregroundStyle(.ink)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.ink.opacity(0.3))
                    }
                    .padding(16)
                    .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.pressable)
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.strain(size: 12))
                .foregroundStyle(Color.ink.opacity(0.5))
            Text(value)
                .font(.strain(size: 17, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

}

// MARK: - Своё упражнение

struct CustomExerciseSheet: View {
    var initialName = ""
    let onSave: (LibraryExercise) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var group = "chest"
    @State private var equipment = "barbell"
    @State private var initialized = false

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section(L("Название")) {
                    TextField(L("Например, жим Ларсена"), text: $name)
                }
                Section(L("Мышцы")) {
                    Picker(L("Группа"), selection: $group) {
                        ForEach(ExerciseLibrary.groups) { Text($0.title).tag($0.id) }
                    }
                }
                Section(L("Инвентарь")) {
                    Picker(L("Инвентарь"), selection: $equipment) {
                        ForEach(ExerciseLibrary.equipment) { Text($0.title).tag($0.id) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .onAppear {
                guard !initialized else { return }
                initialized = true
                let trimmedInitial = initialName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedInitial.isEmpty { name = trimmedInitial }
            }
            .navigationTitle(L("Создать упражнение"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarLeading) { Button(L("Отмена")) { dismiss() } }
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Сохранить")) {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onSave(.custom(name: trimmed, group: group, equipment: equipment))
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(trimmed.isEmpty)
                }
            }
        }
    }
}
