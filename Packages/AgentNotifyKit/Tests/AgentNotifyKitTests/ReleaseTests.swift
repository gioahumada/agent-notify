import CryptoKit
import XCTest
@testable import AgentNotifyKit

final class ReleaseTests: XCTestCase {
    private let appID = "com.example.app"

    private func signed(_ version: String, payload: Data, key: Curve25519.Signing.PrivateKey) throws -> Release {
        let sha = Release.sha256(of: payload)
        let signature = try key.signature(for: Release.signedMessage(appID: appID, version: version, sha256: sha))
        return Release(version: version, url: URL(string: "https://example.com/app.zip")!, sha256: sha,
                       size: payload.count, signature: signature.map { String(format: "%02x", $0) }.joined())
    }

    private func hex(_ key: Curve25519.Signing.PrivateKey) -> String {
        key.publicKey.rawRepresentation.map { String(format: "%02x", $0) }.joined()
    }

    func testComparesVersions() {
        let release = Release(version: "1.2.0", url: URL(string: "https://example.com")!, sha256: "", size: 0, signature: "")
        XCTAssertTrue(release.isNewer(than: "1.1.9"))
        XCTAssertTrue(release.isNewer(than: "1.1"))
        XCTAssertFalse(release.isNewer(than: "1.2"))
        XCTAssertFalse(release.isNewer(than: "1.10.0"))
        XCTAssertNil(Version("1.x"))
    }

    func testAcceptsOnlyTheSignedDownload() throws {
        let key = Curve25519.Signing.PrivateKey()
        let payload = Data("app".utf8)
        let release = try signed("2.0.0", payload: payload, key: key)
        XCTAssertNoThrow(try release.verify(download: payload, appID: appID, publicKey: hex(key)))
        XCTAssertThrowsError(try release.verify(download: Data("ap".utf8), appID: appID, publicKey: hex(key)))
        XCTAssertThrowsError(try release.verify(download: Data("abc".utf8), appID: appID, publicKey: hex(key)))
        XCTAssertThrowsError(try release.verify(download: payload, appID: "other", publicKey: hex(key)))
        XCTAssertThrowsError(try release.verify(download: payload, appID: appID,
                                                publicKey: hex(Curve25519.Signing.PrivateKey())))
        var relabeled = release
        relabeled.version = "3.0.0"
        XCTAssertThrowsError(try relabeled.verify(download: payload, appID: appID, publicKey: hex(key)))
    }

    func testParsesLatestJSON() throws {
        let json = #"{"version":"0.2.0","notes":"x","url":"https://e.com/a.zip","sha256":"ab","size":1,"signature":"cd"}"#
        XCTAssertEqual(try Release.parse(Data(json.utf8)).version, "0.2.0")
        XCTAssertThrowsError(try Release.parse(Data(json.replacingOccurrences(of: "0.2.0", with: "new").utf8)))
    }
}
