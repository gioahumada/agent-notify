import CryptoKit
import Foundation

public struct Release: Codable, Equatable, Sendable {
    public var version: String
    public var notes: String
    public var url: URL
    public var sha256: String
    public var size: Int
    public var signature: String

    public init(version: String, notes: String = "", url: URL, sha256: String, size: Int, signature: String) {
        self.version = version
        self.notes = notes
        self.url = url
        self.sha256 = sha256
        self.size = size
        self.signature = signature
    }

    public static func parse(_ data: Data) throws -> Release {
        let release = try JSONDecoder().decode(Release.self, from: data)
        guard Version(release.version) != nil else { throw ReleaseError.badVersion(release.version) }
        return release
    }

    public static func signedMessage(appID: String, version: String, sha256: String) -> Data {
        Data("\(appID)\n\(version)\n\(sha256)\n".utf8)
    }

    public func isNewer(than current: String) -> Bool {
        guard let mine = Version(version), let theirs = Version(current) else { return false }
        return mine > theirs
    }

    public func verifySignature(appID: String, publicKey: String) -> Bool {
        guard let key = Data(hex: publicKey), let signature = Data(hex: signature),
              let verifier = try? Curve25519.Signing.PublicKey(rawRepresentation: key)
        else { return false }
        let message = Self.signedMessage(appID: appID, version: version, sha256: sha256.lowercased())
        return verifier.isValidSignature(signature, for: message)
    }

    public func verify(download data: Data, appID: String, publicKey: String) throws {
        guard data.count == size else { throw ReleaseError.wrongSize }
        guard Self.sha256(of: data) == sha256.lowercased() else { throw ReleaseError.wrongChecksum }
        guard verifySignature(appID: appID, publicKey: publicKey) else { throw ReleaseError.badSignature }
    }

    public static func sha256(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

public enum ReleaseError: Error, Equatable, LocalizedError {
    case badVersion(String)
    case wrongSize
    case wrongChecksum
    case badSignature

    public var errorDescription: String? {
        switch self {
        case .badVersion(let version): return "“\(version)” is not a version."
        case .wrongSize, .wrongChecksum: return "The download is incomplete or damaged."
        case .badSignature: return "The download is not signed by Agent Notify."
        }
    }
}

public struct Version: Comparable, Sendable {
    public let parts: [Int]

    public init?(_ text: String) {
        let trimmed = text.hasPrefix("v") ? String(text.dropFirst()) : text
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard (1...3).contains(parts.count), parts.allSatisfy({ $0 != nil && $0! >= 0 }) else { return nil }
        self.parts = parts.compactMap { $0 } + Array(repeating: 0, count: 3 - parts.count)
    }

    public static func < (lhs: Version, rhs: Version) -> Bool { lhs.parts.lexicographicallyPrecedes(rhs.parts) }
}

extension Data {
    init?(hex: String) {
        let text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count.isMultiple(of: 2) else { return nil }
        var bytes = [UInt8]()
        bytes.reserveCapacity(text.count / 2)
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(index, offsetBy: 2)
            guard let byte = UInt8(text[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self.init(bytes)
    }
}
