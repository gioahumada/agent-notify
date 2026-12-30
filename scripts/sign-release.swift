import CryptoKit
import Foundation

let appID = "com.gioahumada.agentnotify"
let keyFile = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".config/agent-notify/update-signing.key")

func hex(_ data: some Sequence<UInt8>) -> String { data.map { String(format: "%02x", $0) }.joined() }

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

func loadKey() -> Curve25519.Signing.PrivateKey {
    guard let text = try? String(contentsOf: keyFile, encoding: .utf8) else {
        fail("no signing key at \(keyFile.path); run scripts/release.sh key")
    }
    let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
    var bytes = [UInt8]()
    var index = clean.startIndex
    while index < clean.endIndex {
        let next = clean.index(index, offsetBy: 2)
        guard let byte = UInt8(clean[index..<next], radix: 16) else { fail("the signing key is damaged") }
        bytes.append(byte)
        index = next
    }
    guard let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: bytes) else { fail("the signing key is damaged") }
    return key
}

let arguments = CommandLine.arguments.dropFirst()
switch arguments.first {
case "key":
    if !FileManager.default.fileExists(atPath: keyFile.path) {
        let key = Curve25519.Signing.PrivateKey()
        try FileManager.default.createDirectory(at: keyFile.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        FileManager.default.createFile(atPath: keyFile.path, contents: Data(hex(key.rawRepresentation).utf8),
                                       attributes: [.posixPermissions: 0o600])
        FileHandle.standardError.write(Data("Created \(keyFile.path). Back it up: without it, published copies can't update.\n".utf8))
    }
    print(hex(loadKey().publicKey.rawRepresentation))
case "sign":
    let rest = Array(arguments.dropFirst())
    guard rest.count == 5 else { fail("usage: sign <zip> <version> <url> <notes-file> <output>") }
    let (zip, version, url, notesFile, output) = (rest[0], rest[1], rest[2], rest[3], rest[4])
    guard let data = FileManager.default.contents(atPath: zip) else { fail("cannot read \(zip)") }
    let sha = hex(SHA256.hash(data: data))
    let message = Data("\(appID)\n\(version)\n\(sha)\n".utf8)
    let signature = try loadKey().signature(for: message)
    let notes = (try? String(contentsOfFile: notesFile, encoding: .utf8)) ?? ""
    let release: [String: Any] = [
        "version": version, "notes": notes, "url": url, "sha256": sha, "size": data.count, "signature": hex(signature),
    ]
    let json = try JSONSerialization.data(withJSONObject: release, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    try json.write(to: URL(fileURLWithPath: output))
default:
    fail("usage: sign-release.swift key | sign <zip> <version> <url> <notes-file> <output>")
}
