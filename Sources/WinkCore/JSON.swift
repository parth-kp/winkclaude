import Foundation

/// JSON that keeps key order and the exact text of every value, so editing someone's settings changes nothing else.
public indirect enum JSON: Equatable {
    case object([Member]), array([JSON]), raw(String)

    public struct Member: Equatable {
        public var key: String, value: JSON
        public init(_ key: String, _ value: JSON) { self.key = key; self.value = value }
    }
    public struct Invalid: Error {}

    public static func string(_ s: String) -> JSON { .raw(quote(s)) }

    public init(_ text: String) throws {
        var p = Parser(s: Array(text.utf8))
        self = try p.value(0)
        p.space()
        guard p.i == p.s.count else { throw Invalid() }
    }

    public subscript(key: String) -> JSON? {
        get { if case .object(let m) = self { return m.last { $0.key == key }?.value }; return nil }
        set {
            guard case .object(var m) = self else { return }
            if let i = m.lastIndex(where: { $0.key == key }) {
                if let newValue { m[i].value = newValue } else { m.remove(at: i) }
            } else if let newValue { m.append(.init(key, newValue)) }
            self = .object(m)
        }
    }

    public var items: [JSON]? { if case .array(let a) = self { a } else { nil } }
    public var members: [Member]? { if case .object(let m) = self { m } else { nil } }
    public var text: String? {
        guard case .raw(let r) = self, r.hasPrefix("\"") else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(r.utf8), options: .fragmentsAllowed) as? String
    }

    public func written(indent: String = "  ", depth: Int = 0) -> String {
        let pad = String(repeating: indent, count: depth + 1), end = "\n" + String(repeating: indent, count: depth)
        switch self {
        case .raw(let r): return r
        case .array(let a) where a.isEmpty: return "[]"
        case .object(let m) where m.isEmpty: return "{}"
        case .array(let a): return "[\n" + a.map { pad + $0.written(indent: indent, depth: depth + 1) }.joined(separator: ",\n") + end + "]"
        case .object(let m): return "{\n" + m.map { pad + Self.quote($0.key) + ": " + $0.value.written(indent: indent, depth: depth + 1) }.joined(separator: ",\n") + end + "}"
        }
    }

    private static func quote(_ s: String) -> String {
        let d = try! JSONSerialization.data(withJSONObject: s, options: [.fragmentsAllowed, .withoutEscapingSlashes])
        return String(decoding: d, as: UTF8.self)
    }

    private struct Parser {
        let s: [UInt8]
        var i = 0

        mutating func space() { while i < s.count, [32, 9, 10, 13].contains(s[i]) { i += 1 } }
        mutating func take(_ c: Character) -> Bool {
            space()
            guard i < s.count, s[i] == c.asciiValue else { return false }
            i += 1
            return true
        }

        mutating func value(_ depth: Int) throws -> JSON {
            guard depth < 200 else { throw Invalid() }
            if take("{") {
                var m: [Member] = []
                if take("}") { return .object(m) }
                repeat {
                    space()
                    guard case let k = try scalar(), k.hasPrefix("\""), let key = JSON.raw(k).text, take(":") else { throw Invalid() }
                    m.append(.init(key, try value(depth + 1)))
                } while take(",")
                guard take("}") else { throw Invalid() }
                return .object(m)
            }
            if take("[") {
                var a: [JSON] = []
                if take("]") { return .array(a) }
                repeat { a.append(try value(depth + 1)) } while take(",")
                guard take("]") else { throw Invalid() }
                return .array(a)
            }
            space()
            return .raw(try scalar())
        }

        mutating func scalar() throws -> String {
            let from = i
            if i < s.count, s[i] == 34 {
                i += 1
                while i < s.count, s[i] != 34 { i += s[i] == 92 ? 2 : 1 }
                i += 1
            } else {
                while i < s.count, ![44, 93, 125, 32, 9, 10, 13].contains(s[i]) { i += 1 }
            }
            guard i <= s.count, i > from else { throw Invalid() }
            let d = Data(s[from..<i])
            guard (try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed)) != nil else { throw Invalid() }
            return String(decoding: d, as: UTF8.self)
        }
    }
}
