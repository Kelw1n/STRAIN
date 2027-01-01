import PhotosUI
import SwiftUI
import UIKit

// MARK: - Пост в ленте

/// Пост как в REBRN: кто и когда, название, заметка, время, объём и плотность,
/// карусель «фото → тренировка» и под ней лайк с комментариями.
struct PostCardView: View {
    let post: SocialPost
    var onOpen: () -> Void
    var onOpenAuthor: () -> Void
    var onChange: (SocialPost?) -> Void
    /// Упражнения с весами и под фото — в списке тренировок профиля.
    var showsWorkout = false

    @State private var confirmDelete = false
    @State private var editing = false
    @State private var error: String?
    @State private var sharing = false

    private var social: SocialService { .shared }
    private var isMine: Bool { social.me?.id == post.author.id }
    private var canDeletePost: Bool { isMine || social.me?.canModeratePosts == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            PostHeader(post: post, onOpenAuthor: onOpenAuthor) {
                if isMine {
                    Button { editing = true } label: {
                        Label(L("Редактировать пост"), systemImage: "pencil")
                    }
                }
                if canDeletePost {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label(L("Удалить пост"), systemImage: "trash")
                    }
                }
                ShareLink(item: shareText) {
                    Label(L("Поделиться текстом"), systemImage: "square.and.arrow.up")
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                PostTitleBlock(post: post)
                PostStatsRow(post: post)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            .accessibilityAddTraits(.isButton)

            // Карусель не внутри кнопки: кнопка перехватывала свайп между фото.
            PostMedia(post: post, onTap: onOpen)

            if !post.photos.isEmpty {
                if showsWorkout && !post.workout.exercises.isEmpty {
                    PostWorkoutSummary(workout: post.workout, limit: 3)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onOpen)
                }
            }

            PostActions(post: post, onComments: onOpen,
                        onShare: social.isSignedIn ? { sharing = true } : nil,
                        onChange: { onChange($0) })

            if let error {
                Text(error)
                    .font(.strain(size: 12))
                    .foregroundStyle(Theme.warning)
            }
        }
        .padding(.vertical, 12)
        .sheet(isPresented: $sharing) {
            ChatTargetSheet(title: "Отправить другу") { friend in
                social.send(SocialChatWorkout(post: post), to: friend.username)
            }
        }
        .sheet(isPresented: $editing) {
            PostEditSheet(post: post) { updated in
                onChange(updated)
            }
        }
        .confirmationDialog(social.me?.id == post.author.id ? L("Удалить тренировку из ленты?") : L("Удалить пост @\(post.author.username) из ленты?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("Удалить"), role: .destructive) {
                Task {
                    do {
                        try await social.deletePost(post.id)
                        onChange(nil)
                    } catch {
                        self.error = error.socialMessage
                    }
                }
            }
            Button(L("Отмена"), role: .cancel) {}
        }
    }

    private var shareText: String {
        var lines = ["@\(post.author.username) — \(L(post.title))"]
        lines.append(L("Время \(SocialFormat.duration(post.durationSeconds)) · объём \(SocialFormat.grouped(post.volumeKg)) кг"))
        for exercise in post.workout.exercises {
            if let best = exercise.best { lines.append("\(L(exercise.name)): \(exercise.sets.count) × \(L(best.text))") }
        }
        lines.append("STRAIN")
        return lines.joined(separator: "\n")
    }
}

struct PostHeader<MenuContent: View>: View {
    let post: SocialPost
    var onOpenAuthor: () -> Void
    @ViewBuilder var menu: () -> MenuContent

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onOpenAuthor) {
                HStack(spacing: 12) {
                    AvatarView(imageId: post.author.avatar, username: post.author.username, size: 46)
                        .overlay(alignment: .bottomTrailing) {
                            // Тренировались вместе — аватар напарника рядом.
                            if let partner = post.partner {
                                AvatarView(imageId: partner.avatar, username: partner.username, size: 24)
                                    .overlay(Circle().strokeBorder(Color.canvas, lineWidth: 2))
                                    .offset(x: 6, y: 4)
                            }
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(post.partner.map { L("@\(post.author.username) и @\($0.username)") } ?? "@\(post.author.username)")
                                .font(.strain(size: 16, weight: .bold))
                                .foregroundStyle(.ink)
                                .lineLimit(1)
                            LevelChip(level: post.author.level)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        Text(post.edited ? "\(SocialFormat.ago(post.date)) · \(L("изм."))" : SocialFormat.ago(post.date))
                            .font(.strain(size: 13))
                            .foregroundStyle(Color.ink.opacity(0.5))
                    }
                }
            }
            .buttonStyle(.pressable)
            Spacer(minLength: 8)
            Menu(content: menu) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.55))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(L("Действия с постом"))
        }
    }
}

struct PostTitleBlock: View {
    let post: SocialPost

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(post.title)
                .font(.strain(size: 22, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(.ink)
                .multilineTextAlignment(.leading)
            if !post.description.isEmpty {
                Text(verbatim: post.description)
                    .font(.strain(size: 15))
                    .foregroundStyle(Color.ink.opacity(0.6))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct PostStatsRow: View {
    let post: SocialPost

    var body: some View {
        // На узком iPhone большие числа не влезают с обычными промежутками —
        // тогда берём промежутки поуже, а не обрезаем показатели.
        ViewThatFits(in: .horizontal) {
            row(spacing: 26)
            row(spacing: 16)
            row(spacing: 10)
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 12) {
                GridRow {
                    stat(SocialFormat.duration(post.durationSeconds), unit: nil, title: "Время")
                    stat(SocialFormat.grouped(post.volumeKg), unit: "кг", title: "Объём")
                }
                if post.density > 0 || post.effort != nil {
                    GridRow {
                        if post.density > 0 { stat(SocialFormat.grouped(post.density), unit: "кг/мин", title: "Плотность") }
                        if let effort = post.effort { stat("\(effort)", unit: "/10", title: "Усилие") }
                    }
                }
            }
        }
    }

    private func row(spacing: CGFloat) -> some View {
        HStack(alignment: .top, spacing: spacing) {
            stat(SocialFormat.duration(post.durationSeconds), unit: nil, title: "Время")
            stat(SocialFormat.grouped(post.volumeKg), unit: "кг", title: "Объём")
            if post.density > 0 {
                stat(SocialFormat.grouped(post.density), unit: "кг/мин", title: "Плотность")
            }
            if let effort = post.effort {
                stat("\(effort)", unit: "/10", title: "Усилие")
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func stat(_ value: String, unit: String?, title: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.strain(size: 18, weight: .heavy, design: Theme.fontDesign))
                    .monospacedDigit()
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                if let unit {
                    Text(unit)
                        .font(.strain(size: 12, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.5))
                }
            }
            Text(title)
                .font(.strain(size: 13))
                .foregroundStyle(Color.ink.opacity(0.5))
        }
    }
}

/// Упражнения коротко: «Жим лёжа · 3 подхода · 80 кг × 5».
struct PostWorkoutSummary: View {
    let workout: SocialWorkout
    var limit: Int = .max

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if workout.exercises.isEmpty {
                Text(L("Без записанных подходов"))
                    .font(.strain(size: 14))
                    .foregroundStyle(Color.ink.opacity(0.5))
                    .padding(16)
            }
            ForEach(Array(workout.exercises.prefix(limit).enumerated()), id: \.offset) { index, exercise in
                HStack(spacing: 12) {
                    Image(systemName: exercise.hasRecord ? "trophy.fill" : "dumbbell.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(exercise.hasRecord ? Theme.warning : Theme.accent)
                        .frame(width: 28, height: 28)
                        .background((exercise.hasRecord ? Theme.warning : Theme.accent).opacity(0.14), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name)
                            .font(.strain(size: 15, weight: .semibold))
                            .foregroundStyle(.ink)
                            .lineLimit(1)
                        Text("\(exercise.sets.count) \(RuPlural.word(exercise.sets.count, "подход", "подхода", "подходов"))")
                            .font(.strain(size: 12))
                            .foregroundStyle(Color.ink.opacity(0.45))
                    }
                    Spacer()
                    if exercise.hasRecord {
                        Text("PR")
                            .font(.strain(size: 10, weight: .black, design: Theme.fontDesign))
                            .foregroundStyle(.canvas)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.warning, in: Capsule())
                    }
                    if let best = exercise.best {
                        Text(best.text)
                            .font(.strain(size: 15, weight: .bold, design: Theme.fontDesign))
                            .foregroundStyle(.ink)
                            .monospacedDigit()
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                if index < min(limit, workout.exercises.count) - 1 {
                    Divider().overlay(Color.ink.opacity(0.06)).padding(.leading, 54)
                }
            }
            if workout.exercises.count > limit {
                Text(L("и ещё \(workout.exercises.count - limit)"))
                    .font(.strain(size: 13, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.45))
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
            }
        }
        .background(Color.tone(0.09), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct PostActions: View {
    let post: SocialPost
    var onComments: () -> Void
    var onShare: (() -> Void)? = nil
    var onChange: (SocialPost) -> Void
    @State private var busy = false
    @State private var saveBusy = false

    var body: some View {
        HStack(spacing: 10) {
            Button {
                toggleLike()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: post.liked ? "heart.fill" : "heart")
                        .font(.system(size: 21, weight: .medium))
                        .foregroundStyle(post.liked ? Theme.record : .ink)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: post.liked)
                        .animation(Motion.bouncy, value: post.liked)
                    if post.likes > 0 {
                        Text("\(post.likes)")
                            .font(.strain(size: 16, weight: .bold))
                            .foregroundStyle(.ink)
                            .contentTransition(.numericText())
                            .animation(Motion.snappy, value: post.likes)
                    }
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(post.liked ? L("Убрать лайк") : L("Лайк"))

            Button(action: onComments) {
                HStack(spacing: 6) {
                    Image(systemName: "bubble.right")
                        .font(.system(size: 21, weight: .medium))
                        .foregroundStyle(.ink)
                    if post.comments > 0 {
                        Text("\(post.comments)")
                            .font(.strain(size: 16, weight: .bold))
                            .foregroundStyle(.ink)
                            .contentTransition(.numericText())
                    }
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .accessibilityLabel(L("Комментарии"))
            if let onShare {
                Button(action: onShare) {
                    Image(systemName: "paperplane")
                        .font(.system(size: 21, weight: .medium))
                        .foregroundStyle(.ink)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(L("Отправить другу"))
            }
            Spacer()
            if SocialService.shared.isSignedIn {
                Button {
                    toggleSave()
                } label: {
                    Image(systemName: post.saved ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(post.saved ? Theme.accent : .ink)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(post.saved ? L("Убрать из сохранённого") : L("Сохранить пост"))
            }
        }
    }

    private func toggleLike() {
        guard SocialService.shared.isSignedIn, !busy else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        // Сразу показываем лайк, не дожидаясь сервера; ошибка вернёт как было.
        var optimistic = post
        optimistic.liked.toggle()
        optimistic.likes = max(0, optimistic.likes + (optimistic.liked ? 1 : -1))
        let original = post
        withAnimation(Motion.snappy) { onChange(optimistic) }
        busy = true
        Task {
            defer { busy = false }
            do {
                onChange(try await SocialService.shared.setLiked(post.id, optimistic.liked))
            } catch {
                onChange(original)
            }
        }
    }

    private func toggleSave() {
        guard SocialService.shared.isSignedIn, !saveBusy else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        var optimistic = post
        optimistic.saved.toggle()
        let original = post
        withAnimation(Motion.snappy) { onChange(optimistic) }
        saveBusy = true
        Task {
            defer { saveBusy = false }
            do {
                onChange(try await SocialService.shared.setSaved(post.id, optimistic.saved))
            } catch {
                onChange(original)
            }
        }
    }
}

/// Редактирование своего опубликованного поста: название, описание, усилие и фото.
struct PostEditSheet: View {
    let post: SocialPost
    var onSaved: (SocialPost) -> Void

    private enum PhotoSlot: Identifiable {
        case remote(String)
        case local(UUID, UIImage)

        var id: String {
            switch self {
            case .remote(let id): return "r-\(id)"
            case .local(let uuid, _): return "l-\(uuid.uuidString)"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var descriptionText: String
    @State private var effort: Int?
    @State private var photos: [PhotoSlot]
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var saving = false
    @State private var error: String?

    init(post: SocialPost, onSaved: @escaping (SocialPost) -> Void) {
        self.post = post
        self.onSaved = onSaved
        _title = State(initialValue: post.title)
        _descriptionText = State(initialValue: post.description)
        _effort = State(initialValue: post.effort)
        _photos = State(initialValue: post.photos.map { .remote($0) })
    }

    var body: some View {
        ScreenNavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("ПОСТ"))
                            .font(.strain(size: 11, weight: .bold))
                            .tracking(1.1)
                            .foregroundStyle(Color.ink.opacity(0.45))
                        TextField(L("Название тренировки"), text: $title)
                            .font(.strain(size: 16, weight: .bold))
                            .foregroundStyle(.ink)
                            .padding(12)
                            .background(Color.tone(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        TextField(L("Описание"), text: $descriptionText, axis: .vertical)
                            .lineLimit(3...8)
                            .font(.strain(size: 15))
                            .foregroundStyle(.ink)
                            .padding(12)
                            .background(Color.tone(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .padding(16)
                    .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("УСИЛИЕ (RPE)"))
                            .font(.strain(size: 11, weight: .bold))
                            .tracking(1.1)
                            .foregroundStyle(Color.ink.opacity(0.45))
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Button {
                                    effort = nil
                                } label: {
                                    Text(L("Нет"))
                                        .font(.strain(.caption, weight: .bold))
                                        .foregroundStyle(effort == nil ? Color.canvas : .ink)
                                        .padding(.horizontal, 12)
                                        .frame(height: 34)
                                        .background(effort == nil ? Color.ink : Color.tone(0.14), in: Capsule())
                                }
                                .buttonStyle(.pressable)
                                ForEach(1...10, id: \.self) { level in
                                    Button {
                                        Haptics.tick()
                                        withAnimation(Motion.snappy) { effort = level }
                                    } label: {
                                        Text("\(level)")
                                            .font(.strain(.caption, weight: .bold))
                                            .foregroundStyle(effort == level ? Color.canvas : .ink)
                                            .frame(width: 34, height: 34)
                                            .background(effort == level ? Theme.accent : Color.tone(0.14), in: Circle())
                                    }
                                    .buttonStyle(.pressableQuiet)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .padding(16)
                    .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("ФОТО (\(photos.count)/6)"))
                            .font(.strain(size: 11, weight: .bold))
                            .tracking(1.1)
                            .foregroundStyle(Color.ink.opacity(0.45))
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(Array(photos.enumerated()), id: \.element.id) { index, slot in
                                    ZStack(alignment: .topTrailing) {
                                        Group {
                                            switch slot {
                                            case .remote(let id):
                                                RemoteImage(id: id)
                                            case .local(_, let image):
                                                Image(uiImage: image).resizable().scaledToFill()
                                            }
                                        }
                                        .frame(width: 84, height: 84)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                                        Button {
                                            photos.remove(at: index)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.system(size: 20))
                                                .foregroundStyle(.white, Color.black.opacity(0.75))
                                        }
                                        .buttonStyle(.pressable)
                                        .offset(x: 4, y: -4)
                                    }
                                    .padding(.top, 4)
                                    .padding(.trailing, 4)
                                }
                                if photos.count < 6 {
                                    PhotosPicker(
                                        selection: $pickerItems,
                                        maxSelectionCount: max(1, 6 - photos.count),
                                        matching: .images
                                    ) {
                                        VStack(spacing: 4) {
                                            Image(systemName: "plus")
                                                .font(.system(size: 20, weight: .bold))
                                            Text(L("Фото"))
                                                .font(.strain(.caption2, weight: .semibold))
                                        }
                                        .foregroundStyle(Theme.accent)
                                        .frame(width: 84, height: 84)
                                        .background(Color.tone(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                    .buttonStyle(.pressable)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                    if let error {
                        Text(error)
                            .font(.strain(.caption))
                            .foregroundStyle(Theme.warning)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Редактировать пост"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) {
                    Button(L("Отмена")) { dismiss() }.disabled(saving)
                }
                StrainToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView().tint(.ink)
                    } else {
                        Button(L("Сохранить")) { save() }
                            .fontWeight(.bold)
                            .foregroundStyle(Theme.accent)
                            .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .onChange(of: pickerItems) { _, items in
                guard !items.isEmpty else { return }
                Task {
                    for item in items where photos.count < 6 {
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let image = UIImage(data: data) {
                            photos.append(.local(UUID(), image.downscaled()))
                        }
                    }
                    pickerItems = []
                }
            }
        }
    }

    private func save() {
        saving = true
        error = nil
        let cleanTitle = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        let cleanDesc = String(descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
        Task {
            defer { saving = false }
            do {
                var finalPhotos: [String] = []
                for slot in photos {
                    switch slot {
                    case .remote(let id):
                        finalPhotos.append(id)
                    case .local(_, let image):
                        let uploaded = try await SocialService.shared.uploadImage(image)
                        finalPhotos.append(uploaded)
                    }
                }
                let updated = try await SocialService.shared.editPost(
                    post.id,
                    title: cleanTitle.isEmpty ? "Тренировка" : cleanTitle,
                    description: cleanDesc,
                    effort: effort,
                    photos: finalPhotos
                )
                onSaved(updated)
                dismiss()
            } catch {
                self.error = error.socialMessage ?? L("Не удалось сохранить изменения")
            }
        }
    }
}

// MARK: - Фото и тренировка

/// Карусель поста: сначала фото, последним слайдом — сама тренировка.
/// Без фото — только тренировка.
///
/// Лёгкая горизонтальная прокрутка постранично, а не TabView: тот на каждый
/// пост держал отдельный системный пейджер, и лента прокручивалась тяжелее.
struct PostMedia: View {
    let post: SocialPost
    var onTap: () -> Void = {}

    private struct ViewingPhoto: Identifiable {
        let index: Int
        var id: Int { index }
    }

    @Namespace private var photoZoom
    @State private var page: Int? = 0
    @State private var viewingPhoto: ViewingPhoto?
    @State private var pinchScale: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hasWorkout: Bool { !post.workout.exercises.isEmpty }

    var body: some View {
        if post.photos.isEmpty {
            PostWorkoutSlide(workout: post.workout)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
                .onTapGesture(perform: onTap)
        } else {
            let count = post.photos.count + (hasWorkout ? 1 : 0)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { index in
                        Group {
                            if index < post.photos.count {
                                RemoteImage(id: post.photos[index])
                                    .scaleEffect(page == nil ? 1 : ((page ?? 0) == index ? pinchScale : 1))
                                    .containerRelativeFrame([.horizontal, .vertical])
                                    .clipped()
                                    .contentShape(Rectangle())
                                    .zoomSource(index, in: photoZoom, cornerRadius: 22)
                                    .onTapGesture {
                                        viewingPhoto = ViewingPhoto(index: index)
                                    }
                                    .simultaneousGesture(inlinePinch)
                                    .saveSocialPhoto(post.photos[index])
                            } else {
                                PostWorkoutSlide(workout: post.workout)
                                    .padding(.horizontal, 4)
                                    .padding(.top, 8)
                                    .padding(.bottom, 34)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                                    .background(Color.canvas)
                                    .containerRelativeFrame([.horizontal, .vertical])
                                    .clipped()
                                    .contentShape(Rectangle())
                                    .onTapGesture(perform: onTap)
                            }
                        }
                        .id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollDisabled(pinchScale > 1.01)
            .scrollIndicators(.hidden)
            .scrollPosition(id: $page)
            .aspectRatio(4.0 / 5.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .zIndex(pinchScale > 1.01 ? 50 : 0)
            .overlay(alignment: .bottom) {
                if count > 1 {
                    // Активная точка вытягивается в капсулу и с пружиной
                    // перетекает к новой странице.
                    HStack(spacing: 6) {
                        ForEach(0..<count, id: \.self) { index in
                            let active = index == (page ?? 0)
                            Capsule()
                                .fill(Color.ink.opacity(active ? 1 : 0.45))
                                .frame(width: active ? 16 : 7, height: 7)
                        }
                    }
                    .padding(.bottom, 12)
                    .animation(Motion.snappy, value: page)
                    .allowsHitTesting(false)
                }
            }
            .fullScreenCover(item: $viewingPhoto) { target in
                PostPhotoViewer(photos: post.photos, initialIndex: target.index) {
                    viewingPhoto = nil
                }
                .zoomTransition(sourceID: target.index, in: photoZoom)
            }
        }
    }

    private var inlinePinch: some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.01)
            .onChanged { value in
                pinchScale = min(3.5, max(1, value.magnification))
            }
            .onEnded { _ in
                withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                    pinchScale = 1
                }
            }
    }
}

/// Полноэкранный просмотр фото поста с зумом щипком, двойным тапом и свайпом закрытия.
private struct PostPhotoViewer: View {
    let photos: [String]
    let initialIndex: Int
    var onClose: () -> Void

    @State private var index: Int
    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var basePan: CGSize = .zero
    @State private var pull: CGFloat = 0
    @State private var isMagnifying = false

    init(photos: [String], initialIndex: Int, onClose: @escaping () -> Void) {
        self.photos = photos
        self.initialIndex = initialIndex
        self.onClose = onClose
        _index = State(initialValue: min(max(0, initialIndex), max(0, photos.count - 1)))
    }

    private var pullProgress: Double { min(1, Double(abs(pull)) / 280) }

    var body: some View {
        ZStack {
            Color.black
                .opacity(1 - pullProgress * 0.75)
                .ignoresSafeArea()

            TabView(selection: $index) {
                ForEach(Array(photos.enumerated()), id: \.offset) { offset, imageId in
                    GeometryReader { proxy in
                        RemoteImage(id: imageId, contentMode: .fit, maxPoints: max(proxy.size.width, proxy.size.height))
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .scaleEffect(offset == index ? scale * CGFloat(1 - pullProgress * 0.16) : 1)
                            .offset(
                                x: offset == index ? pan.width : 0,
                                y: offset == index ? pan.height + pull : 0
                            )
                            .contentShape(Rectangle())
                            .gesture(zoomPanGesture(size: proxy.size), including: max(scale, baseScale) > 1.01 ? .all : .subviews)
                            .simultaneousGesture(dismissPullGesture(), including: max(scale, baseScale) <= 1.01 ? .all : .subviews)
                            .simultaneousGesture(magnifyGesture(size: proxy.size))
                            .onTapGesture(count: 2) { toggleDoubleTapZoom() }
                            .saveSocialPhoto(imageId)
                    }
                    .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
            .onChange(of: index) { _, _ in
                scale = 1
                baseScale = 1
                pan = .zero
                basePan = .zero
                pull = 0
            }
        }
        .overlay(alignment: .top) { header }
        .alwaysDark()
    }

    private var header: some View {
        HStack {
            if photos.count > 1 {
                Text("\(index + 1) / \(photos.count)")
                    .font(.strain(size: 14, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.14), in: Capsule())
            }
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .chatGlass(Circle(), interactive: true)
            }
            .accessibilityLabel(L("Закрыть"))
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .opacity(1 - min(1.0, pullProgress * 3))
    }

    private func toggleDoubleTapZoom() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(Motion.card) {
            scale = baseScale > 1.01 ? 1 : 2.5
            baseScale = scale
            pan = .zero
            basePan = .zero
            pull = 0
        }
    }

    private func magnifyGesture(size: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                isMagnifying = true
                pull = 0
                scale = min(4, max(1, baseScale * value.magnification))
            }
            .onEnded { _ in
                isMagnifying = false
                baseScale = scale
                withAnimation(Motion.snappy) {
                    if scale <= 1.01 {
                        scale = 1
                        baseScale = 1
                        pan = .zero
                    } else {
                        pan = clampedPan(pan, scale: scale, size: size)
                    }
                }
                basePan = pan
            }
    }

    private func zoomPanGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard !isMagnifying, max(scale, baseScale) > 1.01 else { return }
                pan = clampedPan(
                    CGSize(width: basePan.width + value.translation.width, height: basePan.height + value.translation.height),
                    scale: scale, size: size
                )
            }
            .onEnded { _ in
                guard max(scale, baseScale) > 1.01 else { return }
                basePan = pan
            }
    }

    private func dismissPullGesture() -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard !isMagnifying, max(scale, baseScale) <= 1.01 else { return }
                if abs(value.translation.height) > abs(value.translation.width) * 1.2 {
                    pull = value.translation.height
                }
            }
            .onEnded { value in
                guard !isMagnifying, max(scale, baseScale) <= 1.01 else {
                    if pull != 0 { withAnimation(Motion.snappy) { pull = 0 } }
                    return
                }
                let flung = abs(value.predictedEndTranslation.height) > 340
                if abs(pull) > 120 || flung {
                    onClose()
                } else {
                    withAnimation(Motion.snappy) { pull = 0 }
                }
            }
    }

    private func clampedPan(_ offset: CGSize, scale: CGFloat, size: CGSize) -> CGSize {
        let maxX = max(0, size.width * (scale - 1) / 2)
        let maxY = max(0, size.height * (scale - 1) / 2)
        return CGSize(
            width: min(maxX, max(-maxX, offset.width)),
            height: min(maxY, max(-maxY, offset.height))
        )
    }
}

/// Слайд тренировки как в REBRN: картинка упражнения, название и подходы.
struct PostWorkoutSlide: View {
    let workout: SocialWorkout
    var limit = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if workout.exercises.isEmpty {
                Text(L("Без записанных подходов"))
                    .font(.strain(size: 14))
                    .foregroundStyle(Color.ink.opacity(0.5))
            }
            ForEach(Array(workout.exercises.prefix(limit).enumerated()), id: \.offset) { _, exercise in
                HStack(spacing: 14) {
                    ExerciseThumb(name: exercise.name, size: 54)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(exercise.name)
                                .font(.strain(size: 16, weight: .bold))
                                .foregroundStyle(.ink)
                                .lineLimit(2)
                            if exercise.hasRecord {
                                Image(systemName: "trophy.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(Theme.warning)
                            }
                        }
                        Text(subtitle(exercise))
                            .font(.strain(size: 14))
                            .foregroundStyle(Color.ink.opacity(0.5))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
            if workout.exercises.count > limit {
                let rest = workout.exercises.count - limit
                Text(L("ещё \(rest) \(RuPlural.word(rest, "упражнение", "упражнения", "упражнений"))"))
                    .font(.strain(size: 15, weight: .bold))
                    .foregroundStyle(Color.ink.opacity(0.5))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
        }
    }

    /// «4 подхода · 80 кг × 5» — лучший подход виден сразу.
    private func subtitle(_ exercise: SocialWorkout.Exercise) -> String {
        let sets = "\(exercise.sets.count) \(RuPlural.word(exercise.sets.count, "подход", "подхода", "подходов"))"
        guard let best = exercise.best else { return sets }
        return "\(sets) · \(best.text)"
    }
}

/// Все подходы тренировки — открываются по нажатию на слайд в посте.
struct PostWorkoutSets: View {
    let workout: SocialWorkout

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(workout.program.map { L("ТРЕНИРОВКА · \($0.uppercased())") } ?? L("ТРЕНИРОВКА"))
                .font(.strain(size: 12, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(Color.ink.opacity(0.45))
            ForEach(Array(workout.exercises.enumerated()), id: \.offset) { _, exercise in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        ExerciseThumb(name: exercise.name, size: 40)
                        Text(exercise.name)
                            .font(.strain(size: 16, weight: .bold))
                            .foregroundStyle(.ink)
                    }
                    ForEach(Array(exercise.sets.enumerated()), id: \.offset) { index, set in
                        HStack {
                            Text("\(index + 1)")
                                .font(.strain(size: 13, weight: .bold, design: Theme.fontDesign))
                                .foregroundStyle(Color.ink.opacity(0.4))
                                .frame(width: 22, alignment: .leading)
                            Text(set.text)
                                .font(.strain(size: 15, weight: .semibold, design: Theme.fontDesign))
                                .foregroundStyle(.ink)
                                .monospacedDigit()
                            if set.record {
                                Label(L("рекорд"), systemImage: "trophy.fill")
                                    .font(.strain(size: 11, weight: .bold))
                                    .foregroundStyle(Theme.warning)
                            }
                            Spacer()
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.tone(0.09), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }
}

// MARK: - Пост целиком с комментариями

struct PostDetailView: View {
    @State var post: SocialPost
    var onChange: (SocialPost?) -> Void = { _ in }
    var openAuthor: ((String) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var comments: [SocialComment] = []
    @State private var loading = true
    @State private var draft = ""
    @State private var sending = false
    @State private var composerError: String?
    @State private var error: String?
    @State private var removedCommentIDs: Set<String> = []
    @State private var postedCommentID: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmDelete = false
    @State private var editing = false
    @State private var showingSets = false
    @State private var sharing = false
    /// На какой комментарий отвечаем; `nil` — обычный комментарий к посту.
    @State private var replyingTo: SocialComment?
    @FocusState private var typing: Bool

    private var social: SocialService { .shared }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PostHeader(post: post, onOpenAuthor: { openAuthor?(post.author.username) }) {
                        if social.me?.id == post.author.id {
                            Button { editing = true } label: {
                                Label(L("Редактировать пост"), systemImage: "pencil")
                            }
                        }
                        if social.me?.id == post.author.id || social.me?.canModeratePosts == true {
                            Button(role: .destructive) { confirmDelete = true } label: {
                                Label(L("Удалить пост"), systemImage: "trash")
                            }
                        }
                        if social.isSignedIn {
                            Button { sharing = true } label: {
                                Label(L("Отправить другу"), systemImage: "paperplane")
                            }
                        }
                    }
                    PostTitleBlock(post: post)
                    PostStatsRow(post: post)
                    // Тренировка — последним слайдом, как в REBRN; все подходы — по нажатию.
                    PostMedia(post: post, onTap: { showingSets = true })
                    PostActions(post: post, onComments: { compose(replyTo: nil) }, onChange: updateLikes)

                    // Чужую тренировку можно взять себе: её саму или программу автора.
                    if social.me?.id != post.author.id && !post.workout.exercises.isEmpty {
                        CopyProgramButton(
                            days: [],
                            author: post.author.username,
                            workout: (title: post.title, workout: post.workout),
                            loadsAuthorProgram: true
                        )
                    }

                    commentsSection
                    if !social.isSignedIn { composeButton }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: postedCommentID) { _, id in
                guard let id else { return }
                withAnimation(Motion.maybe(Motion.smooth, reduce: reduceMotion)) { proxy.scrollTo(id, anchor: .bottom) }
            }
        }
        .background(Color.canvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if social.isSignedIn { composer }
        }
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $sharing) {
            ChatTargetSheet(title: "Отправить другу") { friend in
                social.send(SocialChatWorkout(post: post), to: friend.username)
            }
        }
        .sheet(isPresented: $editing) {
            PostEditSheet(post: post) { updated in
                update(updated)
            }
        }
        .edgeBackSheet(isPresented: $showingSets) {
            NavigationStack {
                ScrollView { PostWorkoutSets(workout: post.workout).padding(16) }
                    .background(Color.canvas.ignoresSafeArea())
                    .navigationTitle(post.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        StrainToolbarItem(placement: .confirmationAction) { Button(L("Готово")) { showingSets = false } }
                    }
            }
            .presentationDetents([.medium, .large])
        }
        .confirmationDialog(social.me?.id == post.author.id ? L("Удалить тренировку из ленты?") : L("Удалить пост @\(post.author.username) из ленты?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("Удалить"), role: .destructive) {
                Task {
                    do {
                        try await social.deletePost(post.id)
                        onChange(nil)
                        dismiss()
                    } catch {
                        self.error = error.socialMessage
                    }
                }
            }
            Button(L("Отмена"), role: .cancel) {}
        }
        .navigationTitle(post.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadComments() }
        .refreshable {
            if let fresh = try? await social.post(post.id) { update(fresh) }
            await loadComments()
        }
    }

    private func updateLikes(_ value: SocialPost) {
        var current = post
        current.likes = value.likes
        current.liked = value.liked
        current.saved = value.saved
        update(current)
    }

    private func update(_ value: SocialPost) {
        post = value
        social.updateCachedPost(value.id, with: value)
        onChange(value)
    }

    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(comments.isEmpty ? L("КОММЕНТАРИИ") : L("КОММЕНТАРИИ · \(comments.count)"))
                .font(.strain(size: 12, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(Color.ink.opacity(0.45))
            if loading && comments.isEmpty {
                ProgressView().tint(.ink).frame(maxWidth: .infinity)
            } else if comments.isEmpty {
                Text(L("Пока тихо. Напиши первым — поддержи или спроси про технику."))
                    .font(.strain(size: 14))
                    .foregroundStyle(Color.ink.opacity(0.5))
            }
            ForEach(SocialComment.threads(comments)) { thread in
                commentRow(thread.root)
                ForEach(thread.replies) { reply in
                    commentRow(reply)
                        .padding(.leading, 44)
                }
            }
            if let error {
                Text(error).font(.strain(size: 12)).foregroundStyle(Theme.warning)
            }
        }
        .padding(.top, 6)
    }

    private func commentRow(_ comment: SocialComment) -> some View {
        let small = comment.isReply
        return HStack(alignment: .top, spacing: 10) {
            Button { openAuthor?(comment.author.username) } label: {
                AvatarView(imageId: comment.author.avatar, username: comment.author.username, size: small ? 28 : 34)
            }
            .buttonStyle(.pressable)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("@\(comment.author.username)")
                        .font(.strain(size: 14, weight: .bold))
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .layoutPriority(1)
                    Text(SocialFormat.ago(comment.date))
                        .font(.strain(size: 12))
                        .foregroundStyle(Color.ink.opacity(0.4))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                (comment.replyToUsername.map { Text("@\($0) ").foregroundColor(Theme.accent) } ?? Text(""))
                    + Text(verbatim: comment.text).foregroundColor(Color.ink.opacity(0.88))
                if social.isSignedIn {
                    Button(L("Ответить")) { compose(replyTo: comment) }
                        .font(.strain(size: 12, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.5))
                        .padding(.top, 2)
                }
            }
            .font(.strain(size: 15))
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .id(comment.id)
        .contextMenu {
            Button {
                UIPasteboard.general.string = comment.text
            } label: { Label(L("Скопировать"), systemImage: "doc.on.doc") }
            if canDelete(comment) {
                Button(role: .destructive) { delete(comment) } label: {
                    Label(comment.isReply ? L("Удалить ответ") : L("Удалить комментарий"), systemImage: "trash")
                }
            }
        }
    }

    private func compose(replyTo comment: SocialComment?) {
        guard social.isSignedIn else { return }
        replyingTo = comment
        composerError = nil
        typing = true
    }

    private var composeButton: some View {
        Text(L("Создай профиль, чтобы комментировать"))
            .font(.strain(.subheadline))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let replyingTo {
                HStack(alignment: .center, spacing: 10) {
                    Rectangle().fill(Theme.accent).frame(width: 3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Ответ @\(replyingTo.author.username)"))
                            .font(.strain(.subheadline, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .lineLimit(1)
                        Text(verbatim: replyingTo.text)
                            .font(.strain(.caption))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button { self.replyingTo = nil } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Не отвечать, а написать к посту"))
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField(replyingTo == nil ? L("Написать комментарий…") : L("Твой ответ"), text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .focused($typing)
                    .font(.strain(.body))
                    .textInputAutocapitalization(.sentences)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .frame(minHeight: 44)
                    .background(Color.tone(0.13), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Color.ink.opacity(0.08), lineWidth: 0.5) }
                    .accessibilityLabel(L("Комментарий"))
                Button(action: send) {
                    Group {
                        if sending { ProgressView().tint(.canvas) }
                        else { Image(systemName: "arrow.up").font(.system(size: 17, weight: .semibold)) }
                    }
                    .foregroundStyle(canSend || sending ? Color.canvas : Color.ink.opacity(0.4))
                    .frame(width: 44, height: 44)
                    .background(canSend || sending ? Color.ink : Color.tone(0.13), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .accessibilityLabel(L("Отправить"))
            }
            if let composerError {
                Text(composerError).font(.strain(.caption)).foregroundStyle(Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var canSend: Bool { !sending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func canDelete(_ comment: SocialComment) -> Bool {
        guard let me = social.me else { return false }
        return comment.author.id == me.id || post.author.id == me.id
    }

    private func loadComments() async {
        loading = true
        defer { loading = false }
        let initialIDs = Set(comments.map(\.id))
        do {
            let loaded = try await social.comments(post.id)
            let removed = initialIDs.subtracting(comments.map(\.id)).union(removedCommentIDs)
            let loadedIDs = Set(loaded.map(\.id))
            let added = comments.filter { !initialIDs.contains($0.id) && !loadedIDs.contains($0.id) }
            comments = loaded.filter { !removed.contains($0.id) && !removed.contains($0.replyTo ?? "") } + added
            if loaded.count < 500, post.comments != comments.count {
                var current = post
                current.comments = comments.count
                update(current)
            }
            error = nil
        } catch {
            self.error = error.socialMessage
        }
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSend else { return }
        let submittedDraft = draft
        let replyID = replyingTo?.id
        composerError = nil
        sending = true
        Task {
            defer { sending = false }
            do {
                let comment = try await social.addComment(post.id, text: text, replyTo: replyID)
                guard !removedCommentIDs.contains(comment.id),
                      !removedCommentIDs.contains(comment.replyTo ?? "") else { return }
                let alreadyLoaded = comments.contains { $0.id == comment.id }
                withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) {
                    if let index = comments.firstIndex(where: { $0.id == comment.id }) { comments[index] = comment }
                    else { comments.append(comment) }
                }
                if draft == submittedDraft && replyingTo?.id == replyID {
                    draft = ""
                    replyingTo = nil
                    typing = false
                }
                postedCommentID = comment.id
                var updated = post
                if !alreadyLoaded { updated.comments += 1 }
                update(updated)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                composerError = nil
            } catch {
                self.composerError = error.socialMessage
            }
        }
    }

    private func delete(_ comment: SocialComment) {
        Task {
            do {
                try await social.deleteComment(comment.id)
                // С корнем ветки на сервере уходят и ответы на него.
                let deletedIDs = Set(comments.filter { $0.id == comment.id || $0.replyTo == comment.id }.map(\.id)).union([comment.id])
                removedCommentIDs.formUnion(deletedIDs)
                if let target = replyingTo, deletedIDs.contains(target.id) { replyingTo = nil }
                let removed = comments.filter { deletedIDs.contains($0.id) }.count
                withAnimation(Motion.snappy) { comments.removeAll { $0.id == comment.id || $0.replyTo == comment.id } }
                var updated = post
                updated.comments = max(0, updated.comments - removed)
                update(updated)
            } catch {
                self.error = error.socialMessage
            }
        }
    }
}
