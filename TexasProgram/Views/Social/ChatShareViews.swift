import SwiftUI
import UIKit

// MARK: - Кому отправить

/// Друзья, которым можно что-то отправить: сначала те, с кем переписываешься,
/// потом подписки. Своего профиля здесь нет.
@MainActor
enum ChatRecipients {
    static func load() async -> [SocialUserShort] {
        let social = SocialService.shared
        var result: [SocialUserShort] = []
        var seen = Set<String>()
        func add(_ users: [SocialUserShort]) {
            for user in users where !user.isMe && user.id != social.me?.id && seen.insert(user.id).inserted {
                result.append(user)
            }
        }
        if let chats = try? await social.chats() { add(chats.chats.map(\.user)) }
        if let me = social.me, let following = try? await social.following(of: me.username) { add(following) }
        return result
    }
}

/// Лист «Переслать» / «Отправить другу»: недавние переписки, подписки и поиск.
struct ChatTargetSheet: View {
    let title: String
    var onPick: (SocialUserShort) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var recent: [SocialUserShort] = []
    @State private var found: [SocialUserShort] = []
    @State private var recentLoading = true
    @State private var searchLoading = false

    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }
    private var shown: [SocialUserShort] { searching ? found : recent }
    private var loading: Bool { searching ? searchLoading : recentLoading }

    var body: some View {
        NavigationStack {
            List {
                if loading && shown.isEmpty {
                    ProgressView().tint(.ink).frame(maxWidth: .infinity).listRowBackground(Color.clear)
                } else if shown.isEmpty {
                    Text(searching ? L("Никого не нашли") : L("Пока не с кем — найди друга по юзернейму"))
                        .font(.strain(size: 14))
                        .foregroundStyle(Color.ink.opacity(0.5))
                        .listRowBackground(Color.clear)
                }
                ForEach(shown) { user in
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onPick(user)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            AvatarView(imageId: user.avatar, username: user.username, size: 40)
                            Text("@\(user.username)")
                                .font(.strain(size: 16, weight: .bold))
                                .foregroundStyle(.ink)
                            Spacer()
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable)
                    .listRowBackground(Theme.surface(.dark))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Юзернейм")
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } }
            }
            .task {
                recent = await ChatRecipients.load()
                recentLoading = false
            }
            .task(id: query) {
                guard searching else { found = []; searchLoading = false; return }
                searchLoading = true
                // Ждём, пока допечатают, — не шлём запрос на каждую букву.
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard !Task.isCancelled else { return }
                let users = (try? await SocialService.shared.searchUsers(SocialFormat.normalizedUsername(query))) ?? []
                guard !Task.isCancelled else { return }
                found = users.filter { !$0.isMe }
                searchLoading = false
            }
        }
        .presentationDetents([.medium, .large])
    }
}

extension SocialService {
    /// Тренировка карточкой — тому, кого выбрали. Уходит той же очередью, что
    /// и сообщения: без связи дождётся её.
    func send(_ workout: SocialChatWorkout, to username: String) {
        queue(ChatPending(username: username, text: workout.previewText, workout: workout))
    }
}

/// Друзья кружками в итогах тренировки: отметил — тренировка уйдёт им
/// карточкой в переписку, когда нажмёшь «Дальше».
struct WorkoutRecipientsPicker: View {
    @Binding var selected: Set<String>
    @State private var friends: [SocialUserShort] = []
    @State private var loaded = false

    var body: some View {
        Group {
            if loaded && friends.isEmpty {
                Text(L("Подпишись на друзей или напиши кому-нибудь — и здесь можно будет отправить им тренировку."))
                    .font(.strain(size: 12))
                    .foregroundStyle(Color.ink.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        if !loaded {
                            ProgressView().tint(.ink).frame(width: 58, height: 58)
                        }
                        ForEach(friends) { friend in
                            let on = selected.contains(friend.username)
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(Motion.bouncy) {
                                    if on { selected.remove(friend.username) } else { selected.insert(friend.username) }
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    AvatarView(imageId: friend.avatar, username: friend.username, size: 52)
                                        .overlay(Circle().strokeBorder(on ? Theme.accent : Color.clear, lineWidth: 3).padding(-4))
                                        .overlay(alignment: .bottomTrailing) {
                                            if on {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.system(size: 18))
                                                    .foregroundStyle(.ink, Theme.accent)
                                                    .background(Circle().fill(Color.canvas).padding(2))
                                                    .transition(.scale.combined(with: .opacity))
                                            }
                                        }
                                        .scaleEffect(on ? 1.04 : 1)
                                    Text("@\(friend.username)")
                                        .font(.strain(size: 11, weight: on ? .bold : .medium))
                                        .foregroundStyle(on ? .ink : Color.ink.opacity(0.6))
                                        .lineLimit(1)
                                        .frame(width: 66)
                                }
                            }
                            .buttonStyle(.pressable)
                            .accessibilityLabel("@\(friend.username)")
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 2)
                }
            }
        }
        .task {
            guard !loaded else { return }
            friends = await ChatRecipients.load()
            loaded = true
        }
    }
}

// MARK: - Тренировка в переписке

/// Тренировка карточкой в пузыре: название, время, объём, подходы, рекорды
/// и лучшие подходы первых упражнений. По нажатию открывается целиком.
struct ChatWorkoutCard: View {
    let workout: SocialChatWorkout
    let fromMe: Bool
    /// На моей карточке (оранжевый пузырь) текст белый в любой теме.
    private var ink: Color { fromMe ? .white : .ink }
    var onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "dumbbell.fill")
                    Text(L("ТРЕНИРОВКА"))
                        .tracking(1.1)
                    if workout.records > 0 {
                        Spacer(minLength: 4)
                        Label("\(workout.records)", systemImage: "trophy.fill")
                            .foregroundStyle(Theme.warning)
                    }
                }
                .font(.strain(size: 11, weight: .bold))
                .foregroundStyle(ink.opacity(0.7))

                Text(workout.title)
                    .font(.strain(size: 18, weight: .heavy, design: Theme.fontDesign))
                    .foregroundStyle(ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)

                HStack(spacing: 14) {
                    stat(SocialFormat.duration(workout.durationSeconds), "время")
                    stat("\(SocialFormat.grouped(workout.volumeKg)) кг", "объём")
                    stat("\(workout.sets)", RuPlural.word(workout.sets, "подход", "подхода", "подходов"))
                }

                if !workout.workout.exercises.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(Array(workout.workout.exercises.prefix(3).enumerated()), id: \.offset) { _, exercise in
                            HStack(spacing: 6) {
                                if exercise.hasRecord {
                                    Image(systemName: "trophy.fill")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Theme.warning)
                                }
                                Text(exercise.name)
                                    .lineLimit(1)
                                Spacer(minLength: 6)
                                if let best = exercise.best {
                                    Text(best.text)
                                        .fontWeight(.bold)
                                        .monospacedDigit()
                                }
                            }
                            .font(.strain(size: 13))
                            .foregroundStyle(ink.opacity(0.85))
                        }
                        if workout.workout.exercises.count > 3 {
                            let rest = workout.workout.exercises.count - 3
                            Text(L("и ещё \(rest) \(RuPlural.word(rest, "упражнение", "упражнения", "упражнений"))"))
                                .font(.strain(size: 12, weight: .semibold))
                                .foregroundStyle(ink.opacity(0.5))
                        }
                    }
                    .padding(10)
                    .background(fromMe ? Color.black.opacity(0.18) : Color.themed(light: Color.black.opacity(0.05), dark: Color.black.opacity(0.25)), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                HStack(spacing: 4) {
                    Text(L("Открыть"))
                    Image(systemName: "chevron.right")
                }
                .font(.strain(size: 13, weight: .bold))
                .foregroundStyle(fromMe ? Color.white : Theme.accent)
            }
            .frame(width: 236, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(L("Тренировка «\(workout.title)»"))
    }

    private func stat(_ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.strain(size: 15, weight: .heavy, design: Theme.fontDesign))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(title)
                .font(.strain(size: 11))
                .foregroundStyle(ink.opacity(0.55))
        }
    }
}

/// Тренировка из переписки целиком: все подходы и «Скопировать к себе».
struct ChatWorkoutDetail: View {
    let workout: SocialChatWorkout
    /// Чья тренировка; `nil` — своя, копировать незачем.
    let author: String?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .top, spacing: 22) {
                        stat(SocialFormat.duration(workout.durationSeconds), unit: nil, title: "Время")
                        stat(SocialFormat.grouped(workout.volumeKg), unit: "кг", title: "Объём")
                        stat("\(workout.sets)", unit: nil, title: RuPlural.word(workout.sets, "Подход", "Подхода", "Подходов"))
                        if let effort = workout.effort {
                            stat("\(effort)", unit: "/10", title: "Усилие")
                        }
                    }
                    if let author, !workout.workout.exercises.isEmpty {
                        CopyProgramButton(days: [], author: author, workout: (title: workout.title, workout: workout.workout))
                    }
                    PostWorkoutSets(workout: workout.workout)
                }
                .padding(16)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(workout.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .confirmationAction) { Button(L("Готово")) { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func stat(_ value: String, unit: String?, title: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.strain(size: 20, weight: .heavy, design: Theme.fontDesign))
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

// MARK: - Поиск по переписке

/// Поиск по всей истории сообщений переписки (через сервер) с переходом к найденному.
struct ChatSearchSheet: View {
    let username: String
    var onSelect: (SocialMessage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [SocialMessage] = []
    @State private var older: String?
    @State private var loading = false
    @State private var loadingMore = false
    @State private var error: String?

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                if trimmed.isEmpty {
                    Text(L("Введи слово или фразу — найду по всей переписке с @\(username)."))
                        .font(.strain(size: 14))
                        .foregroundStyle(Color.ink.opacity(0.5))
                        .listRowBackground(Color.clear)
                } else if loading && results.isEmpty {
                    ProgressView().tint(.ink)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                } else if let error, results.isEmpty {
                    Text(error)
                        .font(.strain(size: 14))
                        .foregroundStyle(Theme.warning)
                        .listRowBackground(Color.clear)
                } else if results.isEmpty {
                    Text(L("Ничего не нашлось"))
                        .font(.strain(size: 14))
                        .foregroundStyle(Color.ink.opacity(0.5))
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(results) { message in
                        Button {
                            onSelect(message)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(message.fromMe ? L("Ты") : "@\(username)")
                                        .font(.strain(size: 13, weight: .bold))
                                        .foregroundStyle(message.fromMe ? Theme.accent : .ink)
                                    Spacer()
                                    Text(RuDate.shortDayMonth(message.date))
                                        .font(.strain(size: 11, weight: .medium))
                                        .foregroundStyle(Color.ink.opacity(0.45))
                                }
                                Text(message.text)
                                    .font(.strain(size: 15))
                                    .foregroundStyle(.ink)
                                    .lineLimit(3)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Theme.surface(.dark))
                    }
                    if let older {
                        Button {
                            Task { await loadMore(before: older) }
                        } label: {
                            HStack {
                                Spacer()
                                if loadingMore {
                                    ProgressView().tint(.ink)
                                } else {
                                    Text(L("Загрузить ещё"))
                                        .font(.strain(size: 14, weight: .bold))
                                        .foregroundStyle(Theme.accent)
                                }
                                Spacer()
                            }
                        }
                        .listRowBackground(Color.clear)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvas.ignoresSafeArea())
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: L("Поиск сообщений"))
            .navigationTitle(L("Поиск в чате"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } }
            }
            .task(id: trimmed) {
                guard !trimmed.isEmpty else {
                    results = []
                    older = nil
                    error = nil
                    loading = false
                    return
                }
                loading = true
                error = nil
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled else { return }
                do {
                    let page = try await SocialService.shared.searchMessages(with: username, query: trimmed)
                    guard !Task.isCancelled else { return }
                    results = page.messages
                    older = page.olderCursor
                } catch {
                    if !Task.isCancelled { self.error = error.socialMessage }
                }
                loading = false
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func loadMore(before cursor: String) async {
        guard !loadingMore, !trimmed.isEmpty else { return }
        loadingMore = true
        defer { loadingMore = false }
        if let page = try? await SocialService.shared.searchMessages(with: username, query: trimmed, before: cursor) {
            let known = Set(results.map(\.id))
            results.append(contentsOf: page.messages.filter { !known.contains($0.id) })
            older = page.olderCursor == cursor ? nil : page.olderCursor
        }
    }
}

// MARK: - Медиа в переписке (Фото / Кружки / Голосовые)

/// Вкладка общих медиа чата: сетка фото, видеокружки и список голосовых.
struct ChatMediaSheet: View {
    let username: String
    var onJumpToMessage: (SocialMessage) -> Void

    private struct MediaImage: Identifiable { let id: String }

    @Environment(\.dismiss) private var dismiss
    @State private var kind: SocialService.ChatMediaKind = .photo
    @State private var items: [SocialMessage] = []
    @State private var older: String?
    @State private var loading = true
    @State private var loadingMore = false
    @State private var error: String?
    @State private var viewingImage: MediaImage?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker(L("Медиа"), selection: $kind) {
                    ForEach(SocialService.ChatMediaKind.allCases) { tab in
                        Text(L(tab.title)).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                ScrollView {
                    if loading && items.isEmpty {
                        ProgressView().tint(.ink)
                            .frame(maxWidth: .infinity)
                            .padding(40)
                    } else if let error, items.isEmpty {
                        Text(error)
                            .font(.strain(size: 14))
                            .foregroundStyle(Theme.warning)
                            .padding(32)
                    } else if items.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: emptyIcon)
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundStyle(Color.ink.opacity(0.35))
                            Text(L("Пока пусто"))
                                .font(.strain(size: 15, weight: .bold))
                                .foregroundStyle(.ink)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(48)
                    } else {
                        switch kind {
                        case .photo:
                            LazyVGrid(columns: columns, spacing: 4) {
                                ForEach(items) { message in
                                    if let imageId = message.image {
                                        Button {
                                            viewingImage = MediaImage(id: imageId)
                                        } label: {
                                            RemoteImage(id: imageId)
                                                .aspectRatio(1, contentMode: .fill)
                                                .clipped()
                                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                        case .circle:
                            LazyVStack(spacing: 16) {
                                ForEach(items) { message in
                                    if let circle = message.circle {
                                        VStack(spacing: 8) {
                                            HStack {
                                                Text(message.fromMe ? L("Ты") : "@\(username)")
                                                    .font(.strain(size: 13, weight: .bold))
                                                    .foregroundStyle(message.fromMe ? Theme.accent : .ink)
                                                Spacer()
                                                Text(RuDate.shortDayMonth(message.date))
                                                    .font(.strain(size: 12))
                                                    .foregroundStyle(Color.ink.opacity(0.5))
                                                Button {
                                                    onJumpToMessage(message)
                                                    dismiss()
                                                } label: {
                                                    Image(systemName: "arrow.uturn.right.circle")
                                                        .font(.system(size: 15))
                                                        .foregroundStyle(Color.ink.opacity(0.6))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                            CircleMessageContent(circle: circle, fromMe: message.fromMe, heard: true)
                                        }
                                        .padding(14)
                                        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                        case .voice:
                            LazyVStack(spacing: 10) {
                                ForEach(items) { message in
                                    if let voice = message.voice {
                                        VStack(alignment: .leading, spacing: 8) {
                                            HStack {
                                                Text(message.fromMe ? L("Ты") : "@\(username)")
                                                    .font(.strain(size: 13, weight: .bold))
                                                    .foregroundStyle(message.fromMe ? Theme.accent : .ink)
                                                Spacer()
                                                Text(RuDate.shortDayMonth(message.date))
                                                    .font(.strain(size: 12))
                                                    .foregroundStyle(Color.ink.opacity(0.5))
                                                Button {
                                                    onJumpToMessage(message)
                                                    dismiss()
                                                } label: {
                                                    Image(systemName: "arrow.uturn.right.circle")
                                                        .font(.system(size: 15))
                                                        .foregroundStyle(Color.ink.opacity(0.6))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                            VoiceMessageContent(voice: voice, fromMe: false, heard: true)
                                        }
                                        .padding(12)
                                        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                        }

                        if let older {
                            Button {
                                Task { await loadMore(before: older) }
                            } label: {
                                if loadingMore {
                                    ProgressView().tint(.ink).padding(16)
                                } else {
                                    Text(L("Загрузить ещё"))
                                        .font(.strain(size: 14, weight: .bold))
                                        .foregroundStyle(Theme.accent)
                                        .padding(16)
                                }
                            }
                        }
                    }
                }
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle(L("Медиа · @\(username)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } }
            }
            .task(id: kind) {
                await reload()
            }
            .onDisappear {
                VoicePlayer.shared.stop()
                CirclePlayer.shared.stop()
            }
            .fullScreenCover(item: $viewingImage) { item in
                ImageViewer(id: item.id) { viewingImage = nil }
                    .edgeSwipeBack(allowsCenter: false) { viewingImage = nil }
                    .preferredColorScheme(.dark)
            }
        }
        .presentationDetents([.large])
    }

    private var emptyIcon: String {
        switch kind {
        case .photo: return "photo.on.rectangle"
        case .circle: return "video.circle"
        case .voice: return "waveform"
        }
    }

    private func reload() async {
        loading = true
        error = nil
        items = []
        older = nil
        do {
            let page = try await SocialService.shared.chatMedia(with: username, kind: kind)
            guard !Task.isCancelled else { return }
            items = page.messages
            older = page.olderCursor
        } catch {
            if !Task.isCancelled { self.error = error.socialMessage }
        }
        loading = false
    }

    private func loadMore(before cursor: String) async {
        guard !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        if let page = try? await SocialService.shared.chatMedia(with: username, kind: kind, before: cursor) {
            let known = Set(items.map(\.id))
            items.append(contentsOf: page.messages.filter { !known.contains($0.id) })
            older = page.olderCursor == cursor ? nil : page.olderCursor
        }
    }
}
