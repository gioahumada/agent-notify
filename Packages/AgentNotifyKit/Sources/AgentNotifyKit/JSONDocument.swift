import Foundation

public indirect enum JSONValue: Equatable {
    case scalar(String)
    case array([JSONValue])
    case object([JSONMember])

    public static func string(_ value: String) -> JSONValue { .scalar(JSONText.quote(value)) }
    public static func int(_ value: Int) -> JSONValue { .scalar(String(value)) }

    public static func dictionary(_ pairs: [(String, JSONValue)]) -> JSONValue {
        .object(pairs.map { JSONMember(key: $0.0, value: $0.1) })
    }

    public var stringValue: String? {
        guard case .scalar(let raw) = self, raw.hasPrefix("\"") else { return nil }
        return JSONText.unquote(raw)
    }

    public var arrayValue: [JSONValue]? {
        if case .array(let items) = self { return items }
        return nil
    }

    public var isObject: Bool {
        if case .object = self { return true }
        return false
    }

    public subscript(key: String) -> JSONValue? {
        get {
            guard case .object(let members) = self else { return nil }
            return members.last { $0.key == key }?.value
        }
        set {
            guard case .object(var members) = self else { return }
            if let newValue {
                if let index = members.lastIndex(where: { $0.key == key }) {
                    members[index].value = newValue
                } else {
                    members.append(JSONMember(key: key, value: newValue))
                }
            } else {
                members.removeAll { $0.key == key }
            }
            self = .object(members)
        }
    }
}

public struct JSONMember: Equatable {
    let rawKey: String
    public let key: String
    public var value: JSONValue

    public init(key: String, value: JSONValue) {
        self.init(rawKey: JSONText.quote(key), value: value)
    }

    init(rawKey: String, value: JSONValue) {
        self.rawKey = rawKey
        self.key = JSONText.unquote(rawKey) ?? rawKey
        self.value = value
    }
}

enum JSONText {
    static func quote(_ value: String) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return String(decoding: try! encoder.encode(value), as: UTF8.self)
    }

    static func unquote(_ raw: String) -> String? {
        try? JSONDecoder().decode(String.self, from: Data(raw.utf8))
    }
}

public struct JSONDocument {
    public var root: JSONValue
    private let indent: String

    public init() {
        root = .object([])
        indent = "  "
    }

    public init(data: Data) throws {
        _ = try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
        var parser = Parser(bytes: Array(data))
        root = try parser.parse()
        indent = Self.detectIndent(String(decoding: data, as: UTF8.self))
    }

    public func serialized() -> Data {
        var out = ""
        write(root, level: 0, into: &out)
        out += "\n"
        return Data(out.utf8)
    }

    private static func detectIndent(_ text: String) -> String {
        for line in text.split(separator: "\n") {
            let space = line.prefix { $0 == " " || $0 == "\t" }
            if !space.isEmpty && space.count < line.count { return String(space) }
        }
        return "  "
    }

    private func write(_ value: JSONValue, level: Int, into out: inout String) {
        let inner = String(repeating: indent, count: level + 1)
        let outer = String(repeating: indent, count: level)
        switch value {
        case .scalar(let raw):
            out += raw
        case .array(let items):
            if items.isEmpty { out += "[]"; return }
            out += "[\n"
            for (index, item) in items.enumerated() {
                out += inner
                write(item, level: level + 1, into: &out)
                out += index < items.count - 1 ? ",\n" : "\n"
            }
            out += outer + "]"
        case .object(let members):
            if members.isEmpty { out += "{}"; return }
            out += "{\n"
            for (index, member) in members.enumerated() {
                out += inner + member.rawKey + ": "
                write(member.value, level: level + 1, into: &out)
                out += index < members.count - 1 ? ",\n" : "\n"
            }
            out += outer + "}"
        }
    }

    private struct Parser {
        let bytes: [UInt8]
        var position = 0

        init(bytes: [UInt8]) {
            self.bytes = bytes
            if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { position = 3 }
        }

        mutating func parse() throws -> JSONValue {
            let value = try parseValue()
            skipSpace()
            guard position == bytes.count else { throw CocoaError(.propertyListReadCorrupt) }
            return value
        }

        private mutating func skipSpace() {
            while position < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[position]) { position += 1 }
        }

        private mutating func peek() throws -> UInt8 {
            skipSpace()
            guard position < bytes.count else { throw CocoaError(.propertyListReadCorrupt) }
            return bytes[position]
        }

        private mutating func take(_ character: Character) throws -> Bool {
            guard try peek() == character.asciiValue else { return false }
            position += 1
            return true
        }

        private mutating func parseValue() throws -> JSONValue {
            if try take("{") {
                var members: [JSONMember] = []
                if try take("}") { return .object(members) }
                repeat {
                    skipSpace()
                    let key = rawString()
                    guard try take(":") else { throw CocoaError(.propertyListReadCorrupt) }
                    members.append(JSONMember(rawKey: key, value: try parseValue()))
                } while try take(",")
                guard try take("}") else { throw CocoaError(.propertyListReadCorrupt) }
                return .object(members)
            }
            if try take("[") {
                var items: [JSONValue] = []
                if try take("]") { return .array(items) }
                repeat { items.append(try parseValue()) } while try take(",")
                guard try take("]") else { throw CocoaError(.propertyListReadCorrupt) }
                return .array(items)
            }
            if try peek() == UInt8(ascii: "\"") { return .scalar(rawString()) }
            let start = position
            while position < bytes.count, !Array(" \t\r\n,]}".utf8).contains(bytes[position]) { position += 1 }
            return .scalar(String(decoding: bytes[start..<position], as: UTF8.self))
        }

        private mutating func rawString() -> String {
            let start = position
            position += 1
            while position < bytes.count, bytes[position] != UInt8(ascii: "\"") {
                position += bytes[position] == UInt8(ascii: "\\") ? 2 : 1
            }
            position = min(position + 1, bytes.count)
            return String(decoding: bytes[start..<position], as: UTF8.self)
        }
    }
}
