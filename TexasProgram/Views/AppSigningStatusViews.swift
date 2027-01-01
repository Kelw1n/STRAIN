import SwiftUI

private enum SigningPresentation {
    static func color(_ urgency: AppSigningInfo.Urgency, scheme: ColorScheme) -> Color {
        switch urgency {
        case .normal: return .ink
        case .warning: return scheme == .light ? Color(red: 0.65, green: 0.30, blue: 0.04) : Theme.warning
        case .critical, .expired: return .red
        }
    }

    static func badgeColor(_ urgency: AppSigningInfo.Urgency, scheme: ColorScheme) -> Color {
        switch urgency {
        case .normal: return .secondary
        case .warning, .critical, .expired: return color(urgency, scheme: scheme)
        }
    }

    static func dotColor(_ urgency: AppSigningInfo.Urgency) -> Color {
        switch urgency {
        case .normal: return .clear
        case .warning: return Theme.warning
        case .critical, .expired: return .red
        }
    }

    static func countdown(_ info: AppSigningInfo, at date: Date, locale: Locale) -> String {
        let seconds = info.remaining(at: date)
        guard seconds > 0 else { return L("Срок подписи истёк") }
        guard seconds >= 60 else { return L("Меньше минуты") }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.unitsStyle = .short
        formatter.maximumUnitCount = 2
        formatter.zeroFormattingBehavior = .dropAll
        return formatter.string(from: seconds) ?? L("Срок подписи недоступен")
    }

    static func compactCountdown(_ info: AppSigningInfo, at date: Date, locale: Locale) -> String {
        let seconds = info.remaining(at: date)
        guard seconds > 0 else { return L("Истёк") }
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 1
        formatter.zeroFormattingBehavior = .dropAll
        if seconds >= 48 * 3_600 {
            formatter.allowedUnits = [.day]
            return formatter.string(from: seconds) ?? L("Истёк")
        } else if seconds >= 3_600 {
            formatter.allowedUnits = [.hour]
            return formatter.string(from: seconds) ?? L("Истёк")
        } else {
            formatter.allowedUnits = [.minute]
            return formatter.string(from: max(seconds, 60)) ?? L("Истёк")
        }
    }
}

/// Миниатюрный индикатор срока подписи в шапке профиля.
struct AppSigningBadgeButton: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.locale) private var locale
    let action: () -> Void

    var body: some View {
        if let info = AppSigningStatus.shared.info {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let urgency = info.urgency(at: context.date)
                Button(action: action) {
                    HStack(spacing: 3) {
                        Image(systemName: urgency == .normal ? "signature" : "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .semibold))
                        Text(SigningPresentation.compactCountdown(info, at: context.date, locale: locale))
                            .font(.strain(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    .foregroundStyle(SigningPresentation.badgeColor(urgency, scheme: scheme))
                    .fixedSize()
                }
                .accessibilityLabel(L("Срок подписи"))
            }
        }
    }
}

/// Маленькая точка на аватарке профиля, когда до окончания подписи остаётся меньше 48 часов.
struct AppSigningAlertDot: View {
    var body: some View {
        if let info = AppSigningStatus.shared.info {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let urgency = info.urgency(at: context.date)
                if urgency != .normal {
                    Circle()
                        .fill(SigningPresentation.dotColor(urgency))
                        .frame(width: 9, height: 9)
                        .overlay(Circle().stroke(Color.canvas, lineWidth: 1.5))
                        .offset(x: 1, y: -1)
                }
            }
        }
    }
}

struct AppSigningDetailsView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let info = AppSigningStatus.shared.info {
                        TimelineView(.periodic(from: .now, by: 60)) { context in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(SigningPresentation.countdown(info, at: context.date, locale: locale))
                                    .font(.strain(.headline))
                                    .foregroundStyle(SigningPresentation.color(info.urgency(at: context.date), scheme: scheme))
                                    .monospacedDigit()
                                Text(L("Действует до") + " " + info.expirationDate.formatted(
                                    .dateTime.day().month(.wide).year().hour().minute().locale(locale)
                                ))
                                .font(.strain(.subheadline))
                                .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    } else {
                        Label(L("Срок подписи недоступен"), systemImage: "questionmark.circle")
                            .foregroundStyle(.secondary)
                    }
                    NavigationLink(L("Как продлить подпись")) {
                        AppSigningHelpView()
                    }
                } header: {
                    Text(L("Подпись приложения"))
                } footer: {
                    Text(AppSigningStatus.shared.info == nil
                         ? L("Этот способ установки не передал дату окончания подписи. Проверь срок в своём установщике.")
                         : L("Срок взят из подписи этой установки. После переподписания он обновится при открытии STRAIN."))
                }
            }
            .navigationTitle(L("Срок подписи"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { StrainToolbarItem(placement: .confirmationAction) { Button(L("Готово")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct AppSigningHelpView: View {
    var body: some View {
        List {
            Section {
                Text(L("1. Открой установщик, через который ставил STRAIN: например, SideStore, AltStore, Sideloadly или iloader."))
                Text(L("2. Продли подпись установленного STRAIN через этот установщик."))
                Text(L("3. Снова открой STRAIN — дата обновится автоматически."))
            } footer: {
                Text(L("Проверка обновлений STRAIN ищет новые версии приложения. Для продления срока подписи нужен установщик."))
            }
            Section {
                Text(L("Дата показывает окончание профиля подписи. Apple может отозвать сертификат раньше этой даты."))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(L("Как продлить подпись"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
