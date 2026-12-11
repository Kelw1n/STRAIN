import Foundation
import XCTest
@testable import TexasProgram

final class AppSigningInfoTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func plist(_ values: [String: Any], format: PropertyListSerialization.PropertyListFormat = .xml) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: values, format: format, options: 0)
    }

    func testReadsActualExpiryFromCMSWithBinaryCertificatesAroundIt() throws {
        let expiration = now.addingTimeInterval(6 * 86_400 + 23 * 3_600)
        var cms = Data([0x30, 0x82, 0xFF, 0xA0, 0x06, 0x09])
        cms.append(try plist(["ExpirationDate": expiration, "Name": "Fixture team"]))
        cms.append(Data([0x00, 0xFF, 0x82, 0xA0]))
        let info = try XCTUnwrap(AppSigningInfo.decode(cms))
        XCTAssertEqual(info.expirationDate, expiration)
        XCTAssertEqual(info.remaining(at: now), 6 * 86_400 + 23 * 3_600)
    }

    func testLongLivedProfileIsNotTreatedAsSevenDays() throws {
        let expiration = now.addingTimeInterval(300 * 86_400)
        let info = try XCTUnwrap(AppSigningInfo.decode(plist(["ExpirationDate": expiration])))
        XCTAssertEqual(info.remaining(at: now), 300 * 86_400)
        XCTAssertEqual(info.urgency(at: now), .normal)
    }

    func testSupportsBareXMLAndBinaryPropertyLists() throws {
        let expiration = now.addingTimeInterval(86_400)
        let formats: [PropertyListSerialization.PropertyListFormat] = [.xml, .binary]
        for format in formats {
            XCTAssertEqual(try AppSigningInfo.decode(plist(["ExpirationDate": expiration], format: format))?.expirationDate, expiration)
        }
    }

    func testMissingInvalidAndTruncatedProfilesDoNotInventAnExpiry() throws {
        XCTAssertNil(AppSigningInfo.decode(Data()))
        XCTAssertNil(AppSigningInfo.decode(Data([0x30, 0x82, 0xFF])))
        XCTAssertNil(try AppSigningInfo.decode(plist(["Name": "No expiry"])))
        XCTAssertNil(try AppSigningInfo.decode(plist(["ExpirationDate": "2027-01-01"])))
        let full = try plist(["ExpirationDate": now])
        XCTAssertNil(AppSigningInfo.decode(Data(full.dropLast(12))))
    }

    func testUrgencyUsesExactTimeRemaining() {
        let info = AppSigningInfo(expirationDate: now)
        XCTAssertEqual(info.urgency(at: now.addingTimeInterval(-48 * 3_600 - 1)), .normal)
        XCTAssertEqual(info.urgency(at: now.addingTimeInterval(-48 * 3_600)), .warning)
        XCTAssertEqual(info.urgency(at: now.addingTimeInterval(-24 * 3_600 - 1)), .warning)
        XCTAssertEqual(info.urgency(at: now.addingTimeInterval(-24 * 3_600)), .critical)
        XCTAssertEqual(info.urgency(at: now.addingTimeInterval(-1)), .critical)
        XCTAssertEqual(info.urgency(at: now), .expired)
        XCTAssertEqual(info.urgency(at: now.addingTimeInterval(1)), .expired)
    }

    func testCountdownDoesNotBecomeNegativeAfterExpiry() {
        let info = AppSigningInfo(expirationDate: now)
        XCTAssertEqual(info.remaining(at: now.addingTimeInterval(-30)), 30)
        XCTAssertEqual(info.remaining(at: now), 0)
        XCTAssertEqual(info.remaining(at: now.addingTimeInterval(86_400)), 0)
    }
}

@MainActor
final class AppSigningStatusTests: XCTestCase {
    func testRefreshReadsResignedProfileAndClearsUnavailableDates() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("embedded.mobileprovision")
        let first = Date(timeIntervalSince1970: 1_800_000_000)
        func write(_ expiration: Date) throws {
            let data = try PropertyListSerialization.data(fromPropertyList: ["ExpirationDate": expiration], format: .xml, options: 0)
            try data.write(to: url, options: .atomic)
        }
        try write(first)
        let status = AppSigningStatus(profileURL: url)
        XCTAssertEqual(status.info?.expirationDate, first)
        let renewed = first.addingTimeInterval(7 * 86_400)
        try write(renewed)
        status.refresh()
        XCTAssertEqual(status.info?.expirationDate, renewed)
        try FileManager.default.removeItem(at: url)
        status.refresh()
        XCTAssertNil(status.info)
    }

    func testBuildWithoutEmbeddedProfileHasUnknownExpiry() {
        XCTAssertNil(AppSigningStatus(profileURL: nil).info)
    }
}
