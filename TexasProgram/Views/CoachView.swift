import SwiftUI
import UIKit

// MARK: - ИИ-тренер

/// Вход в тренера в «Прогрессе». В понедельник и вторник — ещё и разбор
/// прошлой недели одной кнопкой.
struct CoachEntryCard: View {
    @Bindable var profile: ProgramProfile
    var compact: Bool = false
    var insight: String? = nil
    @Namespace private var coachZoom
    @State private var opened: CoachLaunch?
    @State private var review = false

    private struct CoachLaunch: Identifiable {
        let id = UUID()
        let review: Bool
    }

    var body: some View {
        Group {
            if compact {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    opened = CoachLaunch(review: review)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "bubble.left.and.text.bubble.right.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color.ink.opacity(0.85))
                            .frame(width: 34, height: 34)
                            .background(Color.ink.opacity(0.08), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("ИИ-тренер"))
                                .font(.strain(size: 14, weight: .bold))
                                .foregroundStyle(.ink)
                                .lineLimit(1)
                            Text(review ? L("Разбор недели") : (insight ?? L("Совет и анализ")))
                                .font(.strain(size: 12, weight: .medium))
                                .foregroundStyle(review ? Theme.accent : Color.ink.opacity(0.65))
                                .lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        if review {
                            Circle()
                                .fill(Theme.accent)
                                .frame(width: 7, height: 7)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                    .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.pressable)
                .zoomSource("coach", in: coachZoom, cornerRadius: 18)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        opened = CoachLaunch(review: false)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "bubble.left.and.text.bubble.right.fill")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(Color.ink.opacity(0.85))
                                .frame(width: 46, height: 46)
                                .background(Color.ink.opacity(0.08), in: Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text(L("ИИ-тренер"))
                                    .font(.strain(size: 17, weight: .bold))
                                    .foregroundStyle(.ink)
                                Text(L("Спроси про застой, прогресс, восстановление и питание — он видит твои тренировки."))
                                    .font(.strain(size: 13))
                                    .foregroundStyle(Color.ink.opacity(0.5))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Color.ink.opacity(0.3))
                        }
                    }
                    .buttonStyle(.pressable)

                    if review {
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            opened = CoachLaunch(review: true)
                        } label: {
                            Label(L("Разбор прошлой недели"), systemImage: "calendar.badge.checkmark")
                                .font(.strain(size: 15, weight: .bold))
                                .foregroundStyle(.canvas)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.pressable)
                    }
                }
                .padding(16)
                .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .zoomSource("coach", in: coachZoom, cornerRadius: 22)
            }
        }
        .fullScreenCover(item: $opened, onDismiss: refreshReview) { launch in
            CoachView(profile: profile, startReview: launch.review)
                .zoomTransition(sourceID: "coach", in: coachZoom)
        }
        .onAppear(perform: refreshReview)
    }

    private func refreshReview() {
        review = Coach.needsReview(CoachHistory.read(profile.profileID), profile: profile)
    }
}

struct CoachView: View {
    @Bindable var profile: ProgramProfile
    var startReview = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var messages: [CoachMessage] = []
    @State private var draft = ""
    @State private var thinking = false
    @State private var responseTask: Task<String, Error>?
    @State private var error: String?
    @State private var lastQuestion: String?
    @State private var lastReview: String?
    @State private var showingKey = false
    @State private var hasKey = GeminiKeychain.load() != nil
    @State private var confirmClear = false
    @State private var startedReview = false
    @State private var followingLatest = true

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if !hasKey { keyCard }
                        if messages.isEmpty { intro }
                        ForEach(messages) { message in
                            CoachBubble(message: message, profile: profile) { index in apply(index, in: message) }
                                .id(message.id)
                                .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .bottom)))
                        }
                        if thinking {
                            HStack(spacing: 8) {
                                ProgressView().tint(.ink)
                                Button(L("Отменить")) { responseTask?.cancel() }
                                    .font(.strain(size: 13, weight: .semibold)).foregroundStyle(Theme.accent)
                                Text(L("Тренер думает…"))
                                    .font(.strain(size: 14, weight: .semibold))
                                    .foregroundStyle(Color.ink.opacity(0.6))
                            }
                            .id("thinking")
                        }
                        if let error {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(error)
                                    .font(.strain(size: 13, weight: .semibold))
                                    .foregroundStyle(Theme.record)
                                if let lastQuestion {
                                    Button(L("Повторить")) { Task { await ask(lastQuestion, review: lastReview, retry: true) } }
                                        .font(.strain(size: 14, weight: .bold))
                                        .foregroundStyle(Theme.accent)
                                }
                            }
                            .id("error")
                        }
                        Color.clear.frame(height: 4).id("bottom")
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .conversationContentBounds(in: "coachScroll")
                }
                .conversationScrollPosition($followingLatest, in: "coachScroll")
                .scrollDismissesKeyboard(.interactively)
                .defaultScrollAnchor(.bottom)
                .onChange(of: messages.count) { oldCount, _ in
                    guard followingLatest || messages.last?.role == .user || oldCount == 0 else { return }
                    if oldCount == 0 { proxy.scrollTo("bottom", anchor: .bottom) }
                    else { withAnimation(Motion.maybe(Motion.chat, reduce: reduceMotion)) { proxy.scrollTo("bottom", anchor: .bottom) } }
                }
                .onChange(of: thinking) { _, _ in
                    guard followingLatest else { return }
                    withAnimation(Motion.maybe(Motion.chat, reduce: reduceMotion)) { proxy.scrollTo("bottom", anchor: .bottom) }
                }
                .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .background(Color.canvas.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CoachComposer(draft: $draft, thinking: thinking) { question in
                    Task { await ask(question) }
                }
            }
            .navigationTitle(L("ИИ-тренер"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                StrainToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button { showingKey = true } label: { Label(L("Настройки ИИ"), systemImage: "key") }
                        Button(role: .destructive) { confirmClear = true } label: { Label(L("Очистить переписку"), systemImage: "trash") }
                            .disabled(thinking)
                    } label: {
                        Image(systemName: "ellipsis.circle").foregroundStyle(.ink)
                    }
                }
                StrainToolbarItem(placement: .topBarTrailing) {
                    Button(L("Готово")) { dismiss() }
                        .font(.strain(.body, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .confirmationDialog(L("Очистить переписку с тренером?"), isPresented: $confirmClear, titleVisibility: .visible) {
                Button(L("Очистить"), role: .destructive) {
                    messages = []
                    CoachHistory.delete(profile.profileID)
                }
            }
            .sheet(isPresented: $showingKey, onDismiss: {
                hasKey = GeminiKeychain.load() != nil
                // Ключ вставили ради разбора недели — сразу его и просим.
                if hasKey, startReview, !messages.contains(where: { $0.reviewWeek == Coach.reviewWeek() }) {
                    Task { await ask(L(Coach.reviewPrompt), review: Coach.reviewWeek()) }
                }
            }) {
                GeminiKeySheet(
                    title: "Ключ для ИИ-тренера",
                    intro: "Тренер отвечает через ИИ Google Gemini по твоему ключу — тому же, что и для фото еды. Ключ бесплатный и хранится только на этом телефоне."
                )
            }
            .onDisappear { responseTask?.cancel() }
            .task {
                messages = CoachHistory.read(profile.profileID)
                if startReview && !startedReview {
                    startedReview = true
                    await ask(L(Coach.reviewPrompt), review: Coach.reviewWeek())
                }
            }
        }
    }

    private var keyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Настрой источник ИИ"))
                .font(.strain(size: 16, weight: .bold))
                .foregroundStyle(.ink)
            Text(L("Выбери общий ИИ STRAIN или свой ключ RusAPIX / Google в настройках."))
                .font(.strain(size: 13))
                .foregroundStyle(Color.ink.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
            Button { showingKey = true } label: {
                Text(L("Настроить ИИ"))
                    .font(.strain(size: 15, weight: .bold))
                    .foregroundStyle(.canvas)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.pressable)
        }
        .padding(16)
        .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Theme.accent)
            Text(L("Привет! Я вижу твою программу, подходы за полтора месяца, вес тела и питание."))
                .font(.strain(size: 16, weight: .semibold))
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(L("Программу сам не меняю: если предложу сбросить вес или поменять шаг прибавки — появится кнопка «Применить»."))
                .font(.strain(size: 13))
                .foregroundStyle(Color.ink.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12)
    }

    // MARK: Вопрос и ответ

    private func ask(_ raw: String, review: String? = nil, retry: Bool = false) async {
        let question = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !thinking else { return }
        guard let key = GeminiKeychain.load() else {
            // Вопрос не теряется: поле уже очистилось, а после ключа его
            // останется только отправить.
            if review == nil, !retry, draft.isEmpty { draft = question }
            showingKey = true
            return
        }
        error = nil
        lastQuestion = question
        if !retry {
            lastReview = review
            withAnimation(Motion.maybe(Motion.chat, reduce: reduceMotion)) {
                messages.append(CoachMessage(role: .user, text: question, reviewWeek: review))
            }
            CoachHistory.write(messages, for: profile.profileID)
        }
        thinking = true
        defer { thinking = false; responseTask = nil }
        let system = Coach.system + Coach.languageNote + "\n\nДАННЫЕ:\n" + Coach.context(for: profile, nutrition: NutritionStore.read(profile.profileID))
        // Последние реплики: первой должна идти реплика человека.
        var turns = messages.suffix(16).map { (role: $0.role == .user ? "user" : "model", text: $0.text) }
        while turns.first?.role == "model" { turns.removeFirst() }
        do {
            let pending = Task { try await FoodRecognizer.converse(system: system, turns: turns, key: key) }
            responseTask = pending
            let raw = try await pending.value
            try Task.checkCancellation()
            let reply = Coach.parse(raw)
            let actions = reply.actions.filter { Coach.resolve($0, profile: profile) != nil }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(Motion.maybe(Motion.chat, reduce: reduceMotion)) {
                messages.append(CoachMessage(role: .coach, text: reply.text, actions: actions, reviewWeek: review))
            }
            CoachHistory.write(messages, for: profile.profileID)
            lastQuestion = nil
            lastReview = nil
        } catch FoodRecognizer.Failure.nothingFound {
            error = "Тренер не ответил. Попробуй ещё раз."
        } catch is CancellationError {
            error = "Запрос отменён. Можно повторить."
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func apply(_ index: Int, in message: CoachMessage) {
        guard let position = messages.firstIndex(where: { $0.id == message.id }),
              message.actions.indices.contains(index), !message.applied.contains(index) else { return }
        Coach.apply(message.actions[index], to: profile)
        WidgetBridge.publish(profile)
        SocialService.shared.scheduleSync(from: profile)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(Motion.maybe(Motion.snappy, reduce: reduceMotion)) { messages[position].applied.append(index) }
        CoachHistory.write(messages, for: profile.profileID)
    }
}

/// Поле ввода и быстрые вопросы — отдельным вью. Текст поля живёт у переписки,
/// но читает его только поле: набор буквы перерисовывает его одно, а не всю
/// переписку с разбором разметки каждого ответа тренера.
private struct CoachComposer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var draft: String
    let thinking: Bool
    var onAsk: (String) -> Void
    @FocusState private var focused: Bool

    private var canSend: Bool {
        !thinking && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 8) {
            if !focused {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Coach.quickQuestions, id: \.self) { question in
                            Button { onAsk(L(question)) } label: {
                                Text(L(question))
                                    .font(.strain(size: 13, weight: .semibold))
                                    .foregroundStyle(.ink)
                                    .padding(.horizontal, 12)
                                    .frame(height: 32)
                                    .background(Color.tone(0.16), in: Capsule())
                            }
                            .buttonStyle(.pressable)
                            .disabled(thinking)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
                .transition(.opacity)
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField(L("Спроси тренера"), text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .focused($focused)
                    .font(.strain(.body))
                    .foregroundStyle(.ink)
                    .textInputAutocapitalization(.sentences)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .frame(minHeight: 44)
                    .background(Color.tone(0.13), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(Color.ink.opacity(0.08), lineWidth: 0.5) }
                    .accessibilityLabel(L("Спроси тренера"))
                Button {
                    let question = draft
                    draft = ""
                    onAsk(question)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(canSend ? Color.canvas : Color.ink.opacity(0.4))
                        .frame(width: 44, height: 44)
                        .background(canSend ? Color.ink : Color.tone(0.13), in: Circle())
                }
                .buttonStyle(.pressable)
                .disabled(!canSend)
                .accessibilityLabel(L("Отправить"))
            }
            .padding(.horizontal, 12)
        }
        .padding(.top, 8)
        .padding(.bottom, 8)
        .animation(Motion.maybe(Motion.snappy, reduce: reduceMotion), value: focused)
    }
}

/// Реплика: свои — справа оранжевым, тренера — слева с кнопками действий.
private struct CoachBubble: View {
    let message: CoachMessage
    let profile: ProgramProfile
    var onApply: (Int) -> Void

    static func rendered(_ text: String) -> AttributedString {
        // Пункты списка — точками, как на Android: иначе одинокая «*» в начале
        // строки читалась бы как начало курсива.
        let bullets = text.replacingOccurrences(of: #"(?m)^[ \t]*[*-][ \t]+"#, with: "• ", options: .regularExpression)
        return (try? AttributedString(markdown: bullets, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(bullets)
    }

    var body: some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 48)
                Text(verbatim: message.text)
                    .font(.strain(size: 15))
                    .foregroundStyle(.canvas)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if message.reviewWeek != nil {
                    Label(L("Разбор недели"), systemImage: "calendar.badge.checkmark")
                        .font(.strain(size: 12, weight: .heavy))
                        .foregroundStyle(Theme.accent)
                }
                // Разметка Gemini — жирный и курсив; строка-ключ локализации
                // путала бы проценты («6,3% веса») с подстановками.
                Text(Self.rendered(message.text))
                    .font(.strain(size: 15))
                    .foregroundStyle(.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(Array(message.actions.enumerated()), id: \.offset) { index, action in
                    actionRow(index, action)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface(.dark), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.trailing, 24)
        }
    }

    @ViewBuilder
    private func actionRow(_ index: Int, _ action: CoachAction) -> some View {
        let applied = message.applied.contains(index)
        // Один разбор на строку: для шага прибавки он ищет упражнение по всей истории.
        let resolved = Coach.resolve(action, profile: profile)
        if applied || resolved != nil {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(resolved?.title ?? L("Применено"))
                        .font(.strain(size: 14, weight: .bold))
                        .foregroundStyle(.ink)
                    if let detail = resolved?.detail, !applied {
                        Text(detail)
                            .font(.strain(size: 12))
                            .foregroundStyle(Color.ink.opacity(0.5))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                if applied {
                    Label(L("Готово"), systemImage: "checkmark.circle.fill")
                        .font(.strain(size: 13, weight: .bold))
                        .foregroundStyle(Theme.success)
                } else {
                    Button(L("Применить")) { onApply(index) }
                        .font(.strain(size: 14, weight: .bold))
                        .foregroundStyle(.canvas)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(Theme.accent, in: Capsule())
                        .buttonStyle(.pressable)
                }
            }
            .padding(12)
            .background(Color.tone(0.13), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}
