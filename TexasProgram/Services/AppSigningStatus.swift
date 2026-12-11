import Foundation
import Observation

/// Дата из подписи установленной копии приложения. Отсчёт не привязан
/// к первому запуску: платные и бесплатные профили действуют разное время.
struct AppSigningInfo: Equatable, Sendable {
    let expirationDate: Date

    enum Urgency: Equatable {
        case normal, warning, critical, expired
    }

    static func decode(_ provision: Data) -> AppSigningInfo? {
        // embedded.mobileprovision — CMS-контейнер с XML plist внутри.
        // Работаем с байтами: сертификаты вокруг plist не являются UTF-8.
        let dictionary: [String: Any]
        if let direct = try? PropertyListSerialization.propertyList(from: provision, format: nil) as? [String: Any] {
            dictionary = direct
        } else {
            guard let start = provision.range(of: Data("<?xml".utf8)) ?? provision.range(of: Data("<plist".utf8)),
                  let end = provision.range(of: Data("</plist>".utf8), in: start.lowerBound..<provision.endIndex),
                  let decoded = try? PropertyListSerialization.propertyList(
                    from: provision.subdata(in: start.lowerBound..<end.upperBound), format: nil
                  ) as? [String: Any] else { return nil }
            dictionary = decoded
        }
        guard let expiration = dictionary["ExpirationDate"] as? Date,
              expiration.timeIntervalSinceReferenceDate.isFinite,
              expiration >= .distantPast, expiration <= .distantFuture else { return nil }
        return AppSigningInfo(expirationDate: expiration)
    }

    func remaining(at date: Date) -> TimeInterval {
        max(0, expirationDate.timeIntervalSince(date))
    }

    func urgency(at date: Date) -> Urgency {
        let interval = expirationDate.timeIntervalSince(date)
        if interval <= 0 { return .expired }
        if interval <= 24 * 60 * 60 { return .critical }
        if interval <= 48 * 60 * 60 { return .warning }
        return .normal
    }
}

@Observable
@MainActor
final class AppSigningStatus {
    static let shared = AppSigningStatus(
        profileURL: Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision")
    )

    private let profileURL: URL?
    private(set) var info: AppSigningInfo?

    init(profileURL: URL?) {
        self.profileURL = profileURL
        refresh()
    }

    /// Перечитываем после возврата в приложение: установщик мог продлить подпись.
    func refresh() {
        guard let profileURL, let data = try? Data(contentsOf: profileURL) else {
            info = nil
            return
        }
        info = AppSigningInfo.decode(data)
    }
}
