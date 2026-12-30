import Foundation

/// A JSON value that keeps object keys in document order.
///
/// Zoox's trip JSON is undocumented, and some decisions depend on key order (the first
/// array-valued key holds the trip list; route points are collected in document order),
/// so Foundation's unordered `JSONSerialization` isn't enough.
nonisolated enum JSON: Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSON])
    case object([(key: String, value: JSON)])

    static func == (a: JSON, b: JSON) -> Bool {
        switch (a, b) {
        case (.null, .null): return true
        case let (.bool(x), .bool(y)): return x == y
        case let (.number(x), .number(y)): return x == y
        case let (.string(x), .string(y)): return x == y
        case let (.array(x), .array(y)): return x == y
        case let (.object(x), .object(y)):
            return x.count == y.count && zip(x, y).allSatisfy { $0.key == $1.key && $0.value == $1.value }
        default: return false
        }
    }

    // MARK: Access

    var isObject: Bool { if case .object = self { return true } else { return false } }

    var objectEntries: [(key: String, value: JSON)]? {
        if case let .object(entries) = self { return entries }
        return nil
    }

    var arrayValue: [JSON]? {
        if case let .array(items) = self { return items }
        return nil
    }

    var stringValue: String? {
        if case let .string(s) = self { return s }
        return nil
    }

    var numberValue: Double? {
        if case let .number(n) = self { return n }
        return nil
    }

    /// The value for `key`, or nil when this isn't an object or the key is missing.
    subscript(key: String) -> JSON? {
        guard case let .object(entries) = self else { return nil }
        return entries.first(where: { $0.key == key })?.value
    }

    /// "Present" in the JavaScript sense the parser relies on: not null and not "".
    var isPresent: Bool {
        switch self {
        case .null: return false
        case let .string(s): return !s.isEmpty
        default: return true
        }
    }

    // MARK: Parsing

    struct ParseError: Error {}

    static func parse(_ text: String) throws -> JSON {
        var p = Parser(Array(text.utf8))
        p.skipWhitespace()
        let value = try p.value(depth: 0)
        p.skipWhitespace()
        guard p.atEnd else { throw ParseError() }
        return value
    }

    static func parse(data: Data) throws -> JSON {
        guard let text = String(data: data, encoding: .utf8) else { throw ParseError() }
        return try parse(text)
    }

    // MARK: Serialising

    /// Compact JSON text, with keys in their original order.
    var serialized: String {
        var out = ""
        write(to: &out, indent: nil, level: 0)
        return out
    }

    /// Indented JSON text, for showing on screen.
    func pretty(indent: Int = 1) -> String {
        var out = ""
        write(to: &out, indent: indent, level: 0)
        return out
    }

    private func write(to out: inout String, indent: Int?, level: Int) {
        let newline = indent == nil ? "" : "\n"
        let pad = { (n: Int) in String(repeating: " ", count: (indent ?? 0) * n) }
        switch self {
        case .null: out += "null"
        case let .bool(b): out += b ? "true" : "false"
        case let .number(n): out += JSON.format(n)
        case let .string(s): out += JSON.quote(s)
        case let .array(items):
            if items.isEmpty { out += "[]"; return }
            out += "[" + newline
            for (i, item) in items.enumerated() {
                out += pad(level + 1)
                item.write(to: &out, indent: indent, level: level + 1)
                if i < items.count - 1 { out += "," }
                out += newline
            }
            out += pad(level) + "]"
        case let .object(entries):
            if entries.isEmpty { out += "{}"; return }
            out += "{" + newline
            for (i, entry) in entries.enumerated() {
                out += pad(level + 1) + JSON.quote(entry.key) + (indent == nil ? ":" : ": ")
                entry.value.write(to: &out, indent: indent, level: level + 1)
                if i < entries.count - 1 { out += "," }
                out += newline
            }
            out += pad(level) + "}"
        }
    }

    private static func format(_ n: Double) -> String {
        if n.isFinite, n == n.rounded(), abs(n) < 1e15 { return String(Int64(n)) }
        return n.isFinite ? String(n) : "null"
    }

    private static func quote(_ s: String) -> String {
        var out = "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }
}

nonisolated private struct Parser {
    let bytes: [UInt8]
    var i = 0

    init(_ bytes: [UInt8]) {
        // Skip a UTF-8 byte-order mark.
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) {
            self.bytes = Array(bytes.dropFirst(3))
        } else {
            self.bytes = bytes
        }
    }

    var atEnd: Bool { i >= bytes.count }

    mutating func skipWhitespace() {
        while i < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[i]) { i += 1 }
    }

    mutating func value(depth: Int) throws -> JSON {
        guard depth < 512, i < bytes.count else { throw JSON.ParseError() }
        switch bytes[i] {
        case UInt8(ascii: "{"): return try object(depth: depth)
        case UInt8(ascii: "["): return try array(depth: depth)
        case UInt8(ascii: "\""): return .string(try string())
        case UInt8(ascii: "t"): try literal("true"); return .bool(true)
        case UInt8(ascii: "f"): try literal("false"); return .bool(false)
        case UInt8(ascii: "n"): try literal("null"); return .null
        default: return .number(try number())
        }
    }

    mutating func literal(_ word: String) throws {
        let w = Array(word.utf8)
        guard i + w.count <= bytes.count, Array(bytes[i ..< i + w.count]) == w else { throw JSON.ParseError() }
        i += w.count
    }

    mutating func object(depth: Int) throws -> JSON {
        i += 1
        var entries: [(key: String, value: JSON)] = []
        skipWhitespace()
        if i < bytes.count, bytes[i] == UInt8(ascii: "}") { i += 1; return .object(entries) }
        while true {
            skipWhitespace()
            guard i < bytes.count, bytes[i] == UInt8(ascii: "\"") else { throw JSON.ParseError() }
            let key = try string()
            skipWhitespace()
            guard i < bytes.count, bytes[i] == UInt8(ascii: ":") else { throw JSON.ParseError() }
            i += 1
            skipWhitespace()
            let v = try value(depth: depth + 1)
            // Like JSON.parse, a repeated key keeps its first position but takes the last value.
            if let idx = entries.firstIndex(where: { $0.key == key }) {
                entries[idx].value = v
            } else {
                entries.append((key, v))
            }
            skipWhitespace()
            guard i < bytes.count else { throw JSON.ParseError() }
            if bytes[i] == UInt8(ascii: ",") { i += 1; continue }
            if bytes[i] == UInt8(ascii: "}") { i += 1; return .object(entries) }
            throw JSON.ParseError()
        }
    }

    mutating func array(depth: Int) throws -> JSON {
        i += 1
        var items: [JSON] = []
        skipWhitespace()
        if i < bytes.count, bytes[i] == UInt8(ascii: "]") { i += 1; return .array(items) }
        while true {
            skipWhitespace()
            items.append(try value(depth: depth + 1))
            skipWhitespace()
            guard i < bytes.count else { throw JSON.ParseError() }
            if bytes[i] == UInt8(ascii: ",") { i += 1; continue }
            if bytes[i] == UInt8(ascii: "]") { i += 1; return .array(items) }
            throw JSON.ParseError()
        }
    }

    mutating func string() throws -> String {
        i += 1
        var buffer: [UInt8] = []
        while i < bytes.count {
            let c = bytes[i]
            if c == UInt8(ascii: "\"") {
                i += 1
                return String(decoding: buffer, as: UTF8.self)
            }
            if c == UInt8(ascii: "\\") {
                i += 1
                guard i < bytes.count else { throw JSON.ParseError() }
                let e = bytes[i]
                i += 1
                switch e {
                case UInt8(ascii: "\""): buffer.append(0x22)
                case UInt8(ascii: "\\"): buffer.append(0x5C)
                case UInt8(ascii: "/"): buffer.append(0x2F)
                case UInt8(ascii: "b"): buffer.append(0x08)
                case UInt8(ascii: "f"): buffer.append(0x0C)
                case UInt8(ascii: "n"): buffer.append(0x0A)
                case UInt8(ascii: "r"): buffer.append(0x0D)
                case UInt8(ascii: "t"): buffer.append(0x09)
                case UInt8(ascii: "u"):
                    var code = try hex4()
                    if (0xD800 ... 0xDBFF).contains(code), i + 1 < bytes.count, bytes[i] == UInt8(ascii: "\\"), bytes[i + 1] == UInt8(ascii: "u") {
                        i += 2
                        let low = try hex4()
                        if (0xDC00 ... 0xDFFF).contains(low) {
                            code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                        }
                    }
                    let scalar = Unicode.Scalar(code) ?? "\u{FFFD}"
                    buffer.append(contentsOf: Array(String(scalar).utf8))
                default: throw JSON.ParseError()
                }
                continue
            }
            buffer.append(c)
            i += 1
        }
        throw JSON.ParseError()
    }

    mutating func hex4() throws -> UInt32 {
        guard i + 4 <= bytes.count, let s = String(bytes: bytes[i ..< i + 4], encoding: .ascii), let v = UInt32(s, radix: 16) else {
            throw JSON.ParseError()
        }
        i += 4
        return v
    }

    mutating func number() throws -> Double {
        let start = i
        while i < bytes.count, "+-0123456789.eE".utf8.contains(bytes[i]) { i += 1 }
        guard i > start, let s = String(bytes: bytes[start ..< i], encoding: .ascii), let n = Double(s) else {
            throw JSON.ParseError()
        }
        return n
    }
}
