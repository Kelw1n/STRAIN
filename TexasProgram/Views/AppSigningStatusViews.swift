import SwiftUI

private enum SigningPresentation {
    static func color(_ urgency: AppSigningInfo.Urgency, scheme: ColorScheme) -> Color {
        switch urgency {
        case .normal: return .ink
        case .warning: return scheme == .light ? Color(red: 0.65, green: 0.30, blue: 0.04) : Theme.warning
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
}

/// Компактный счётчик на главной; в сборках без доступного профиля его нет.
struct AppSigningStatusRow: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.locale) private var locale
    @State private var showingDetails = false

    var body: some View {
        if let info = AppSigningStatus.shared.info {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let urgency = info.urgency(at: context.date)
                Button { showingDetails = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: urgency == .normal ? "signature" : "exclamationmark.triangle.fill")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(SigningPresentation.color(urgency, scheme: scheme))
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(urgency == .normal ? L("Срок подписи") : L("Пора продлить подпись"))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.secondary)
                            Text(SigningPresentation.countdown(info, at: context.date, locale: locale))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(SigningPresentation.color(urgency, scheme: scheme))
                                .monospacedDigit()
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .background(Theme.surface(scheme), in: RoundedRectangle(cornerRadius: 20))
                    .contentShape(RoundedRectangle(cornerRadius: 20))
                }
                .buttonStyle(.pressable)
            }
            .sheet(isPresented: $showingDetails) { AppSigningDetailsView() }
        }
    }
}

struct AppSigningSection: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.locale) private var locale
    @State private var showingHelp = false

    var body: some View {
        Section {
            if let info = AppSigningStatus.shared.info {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(SigningPresentation.countdown(info, at: context.date, locale: locale))
                            .font(.headline)
                            .foregroundStyle(SigningPresentation.color(info.urgency(at: context.date), scheme: scheme))
                            .monospacedDigit()
                        Text(L("Действует до") + " " + info.expirationDate.formatted(
                            .dateTime.day().month(.wide).year().hour().minute().locale(locale)
                        ))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            } else {
                Label(L("Срок подписи недоступен"), systemImage: "questionmark.circle")
                    .foregroundStyle(.secondary)
            }
            Button(L("Как продлить подпись")) { showingHelp = true }
        } header: {
            Text(L("Подпись приложения"))
        } footer: {
            Text(AppSigningStatus.shared.info == nil
                 ? L("Этот способ установки не передал дату окончания подписи. Проверь срок в своём установщике.")
                 : L("Срок взят из подписи этой установки. После переподписания он обновится при открытии STRAIN."))
        }
        .sheet(isPresented: $showingHelp) { AppSigningHelpView() }
    }
}

private struct AppSigningDetailsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form { AppSigningSection() }
                .navigationTitle(L("Срок подписи"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Готово")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct AppSigningHelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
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
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Готово")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
