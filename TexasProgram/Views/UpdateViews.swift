import SwiftUI

/// Плашка сверху экрана: вышла новая версия. «Скачать» отдаёт новый IPA, его
/// ставят через Sideloadly, как и раньше; «Что нового» со стрелкой раскрывает
/// изменения всех версий новее установленной; «×» — напомнить при следующем запуске.
/// Только что обновились — вместо неё один раз «STRAIN обновлён» и что нового.
struct AppUpdateBanner: View {
    var updater = AppUpdater.shared
    var startExpanded = false

    var body: some View {
        if let release = updater.available, !updater.dismissed {
            UpdateCard(
                icon: "arrow.down.circle.fill",
                title: "Вышло обновление \(release.versionName)",
                changes: updater.pending.isEmpty ? release.changes(since: AppUpdater.installedCode) : updater.pending,
                fallback: release.notes,
                startExpanded: startExpanded,
                hint: "Скачается STRAIN.ipa — поставь его через Sideloadly, как обычно. Тренировки останутся на месте.",
                action: ("Скачать", { UIApplication.shared.open(AppUpdater.ipaURL) }),
                onClose: { withAnimation(Motion.sheet) { updater.dismiss() } }
            )
            .transition(.move(edge: .top).combined(with: .opacity))
        } else if let newest = updater.whatsNew.first {
            UpdateCard(
                icon: "sparkles",
                title: "STRAIN обновлён до \(newest.versionName)",
                changes: updater.whatsNew,
                fallback: newest.notes,
                startExpanded: startExpanded,
                hint: nil,
                action: ("Понятно", { withAnimation(Motion.sheet) { updater.dismissWhatsNew() } }),
                onClose: nil
            )
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

private struct UpdateCard: View {
    let icon: String
    let title: String
    let changes: [AppUpdater.Change]
    let fallback: String
    let startExpanded: Bool
    let hint: String?
    let action: (String, () -> Void)
    let onClose: (() -> Void)?

    @State private var expanded: Bool?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isExpanded: Bool { expanded ?? startExpanded }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            HStack(spacing: 8) {
                if !changes.isEmpty { toggle } else { Spacer() }
                Button(action: action.1) {
                    Text(action.0)
                        .font(.strain(size: 14, weight: .bold))
                        .foregroundStyle(.canvas)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(Color.ink, in: Capsule())
                }
                .buttonStyle(.pressable)
            }
            if isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    ChangesList(changes: changes)
                    if let hint {
                        Text(hint)
                            .font(.strain(size: 12))
                            .foregroundStyle(Color.ink.opacity(0.5))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .bannerSurface(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 12)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.canvas)
                .frame(width: 40, height: 40)
                .background(Theme.accent, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.strain(size: 15, weight: .bold))
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                Text(verbatim: AppUpdater.summary(changes, fallback: fallback))
                    .font(.strain(size: 13))
                    .foregroundStyle(Color.ink.opacity(0.65))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.ink)
                        .frame(width: 32, height: 32)
                        .background(Color.ink.opacity(0.12), in: Circle())
                }
                .accessibilityLabel(L("Позже"))
            }
        }
    }

    /// «Что нового» со стрелкой, которая поворачивается вниз-вверх.
    private var toggle: some View {
        Button {
            withAnimation(Motion.maybe(Motion.sheet, reduce: reduceMotion)) { expanded = !isExpanded }
        } label: {
            HStack(spacing: 4) {
                Text(L("Что нового"))
                    .font(.strain(size: 14, weight: .semibold))
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .bold))
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
            .foregroundStyle(Color.ink.opacity(0.85))
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isExpanded ? L("Скрыть, что нового") : L("Показать, что нового"))
    }
}

/// Изменения версий: свежая версия компактными карточками, прошлые — свёрнуты.
struct ChangesList: View {
    let changes: [AppUpdater.Change]
    @State private var showOlder = false

    /// Короткий список — целиком, длинный — прокручивается в рамке 300 точек.
    var body: some View {
        let visibleCount = (changes.first.map { max($0.points.count, 1) } ?? 0)
            + (showOlder ? changes.dropFirst().reduce(0) { $0 + max($1.points.count, 1) } : 0)
        Group {
            if visibleCount <= 6 {
                list
            } else {
                ScrollView { list }
                    .frame(height: 300)
            }
        }
        .background(Color.ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let newest = changes.first {
                changeBlock(newest, highlight: true)
            }
            let older = Array(changes.dropFirst())
            if !older.isEmpty {
                Button {
                    withAnimation(Motion.snappy) { showOlder.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Text(showOlder ? L("Скрыть прошлые версии") : L("Прошлые версии (\(older.count))"))
                            .font(.strain(size: 12, weight: .bold))
                        Image(systemName: showOlder ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(Color.ink.opacity(0.55))
                    .padding(.top, 2)
                }
                .buttonStyle(.plain)

                if showOlder {
                    ForEach(older) { change in
                        changeBlock(change, highlight: false)
                    }
                }
            }
        }
        .padding(12)
    }

    private func changeBlock(_ change: AppUpdater.Change, highlight: Bool) -> some View {
        VStack(alignment: .leading, spacing: highlight ? 8 : 5) {
            let header = [change.versionName.isEmpty ? nil : "STRAIN \(change.versionName)", AppUpdater.dayText(change.date)]
                .compactMap { $0 }.joined(separator: " · ")
            if !header.isEmpty {
                Text(header)
                    .font(.strain(size: 11, weight: .bold))
                    .foregroundStyle(highlight ? Theme.accent : Color.ink.opacity(0.45))
            }
            let points = change.points
            if points.isEmpty {
                Text(L("Исправления и улучшения")).font(.strain(size: 13)).foregroundStyle(.ink)
            }
            ForEach(points.indices, id: \.self) { index in
                let parts = splitHeadline(points[index])
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: highlight ? "sparkles" : "circle.fill")
                        .font(.system(size: highlight ? 11 : 5, weight: .bold))
                        .foregroundStyle(highlight ? Theme.accent : Color.ink.opacity(0.4))
                        .padding(.top, highlight ? 3 : 6)
                    VStack(alignment: .leading, spacing: 2) {
                        if let headline = parts.headline {
                            Text(verbatim: headline)
                                .font(.strain(size: 13, weight: .bold))
                                .foregroundStyle(.ink)
                            if !parts.body.isEmpty {
                                Text(verbatim: parts.body)
                                    .font(.strain(size: 12))
                                    .foregroundStyle(Color.ink.opacity(0.68))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        } else {
                            Text(verbatim: parts.body)
                                .font(.strain(size: 13))
                                .foregroundStyle(.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(highlight ? 10 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    highlight ? Theme.surface(.dark).opacity(0.85) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func splitHeadline(_ text: String) -> (headline: String?, body: String) {
        if let dot = text.firstIndex(of: ".") {
            let head = String(text[..<dot]).trimmingCharacters(in: .whitespaces)
            let rest = String(text[text.index(after: dot)...]).trimmingCharacters(in: .whitespaces)
            if !head.isEmpty && head.count <= 60 && !rest.isEmpty {
                return (head, rest)
            }
        }
        return (nil, text)
    }
}

/// Строка в настройках: какая версия стоит и есть ли новее.
struct AppVersionRow: View {
    var updater = AppUpdater.shared
    @State private var checking = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(L("Версия \(AppUpdater.installedName)"))
                Text(status)
                    .font(.strain(.footnote))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if checking {
                ProgressView()
            } else if updater.available != nil {
                Button(L("Скачать")) { UIApplication.shared.open(AppUpdater.ipaURL) }
                    .buttonStyle(.borderedProminent)
            } else {
                Button(L("Проверить")) {
                    checking = true
                    Task {
                        await updater.check(force: true)
                        checking = false
                    }
                }
            }
        }
    }

    private var status: String {
        if let release = updater.available { return L("Вышла \(release.versionName)") }
        if updater.lastCheckFailed { return L("Не удалось проверить — нет связи") }
        return L(updater.hasChecked ? "Это последняя версия" : "Обновления проверяются сами")
    }
}
