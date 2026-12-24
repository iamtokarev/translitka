import Foundation
import Combine

enum Mode: String, Codable, CaseIterable {
    case prefer, keep, replace

    var title: String {
        switch self {
        case .prefer: return "Prefer"
        case .keep: return "Always keep"
        case .replace: return "Always replace"
        }
    }
}

struct Rule: Codable, Equatable {
    let mode: Mode
    let value: String
}

enum Problem: Error, LocalizedError {
    case invalid, deadline, unavailable, oversized, spelling, busy
    var errorDescription: String? {
        switch self {
        case .invalid: return "Invalid engine response. Try again."
        case .deadline: return "Conversion timed out. Try a shorter selection."
        case .unavailable: return "Engine unavailable. Restart translitka or reinstall the app."
        case .oversized: return "Selection or dictionary too large. Try a shorter selection."
        case .spelling: return "Enter one Russian word of up to 64 letters."
        case .busy: return "Another conversion is still in progress."
        }
    }
}

final class DictionaryStore: ObservableObject {
    let file: URL
    @Published private(set) var rules: [String: Rule] = [:]

    init(file: URL) throws {
        self.file = file
        if FileManager.default.fileExists(atPath: file.path) {
            rules = try JSONDecoder().decode([String: Rule].self, from: Data(contentsOf: file))
        }
    }

    func set(_ source: String, _ rule: Rule?) throws {
        if let rule, rule.mode != .keep, !isRussian(rule.value) { throw Problem.spelling }
        var next = rules
        next[source] = rule
        let data = try JSONEncoder().encode(next)
        guard data.count < 768 * 1024 else { throw Problem.oversized }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try data.write(to: file, options: .atomic)
        rules = next
    }
}

private func isRussian(_ value: String) -> Bool {
    value.range(of: #"\A[А-Яа-яЁё]{1,64}\z"#, options: .regularExpression) != nil
}

struct Pair: Codable, Identifiable {
    let id: Int
    let start: Int
    let source: String
    let value: String
}

struct Request: Encodable {
    let version = 1
    let id = UUID().uuidString
    let text: String
    let rules: [String: Rule]
}

struct Reply: Decodable {
    let version: Int
    let id: String
    let text: String
    let pairs: [Pair]
    let scored: Int

    static func validate(_ data: Data, for request: Request) throws -> Reply {
        struct Failure: Decodable { let error: String }
        if let failure = try? JSONDecoder().decode(Failure.self, from: data) {
            throw failure.error == "too_large" ? Problem.oversized : Problem.unavailable
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data),
              reply.version == 1, reply.id == request.id, reply.pairs.count <= 512,
              (0...reply.pairs.count).contains(reply.scored) else { throw Problem.invalid }

        // Rebuild using byte offsets, so malformed replies cannot drop punctuation,
        // alter whitespace, or replace a different occurrence of a repeated word.
        let input = Array(request.text.utf8)
        var rebuilt = [UInt8]()
        var cursor = 0
        for (index, pair) in reply.pairs.enumerated() {
            guard pair.id == index, (cursor...input.count).contains(pair.start),
                  pair.source.range(of: #"\A[A-Za-zŠŽČšžč][A-Za-zŠŽČšžč'’]{0,63}\z"#,
                                    options: .regularExpression) != nil,
                  input[pair.start...].starts(with: pair.source.utf8),
                  pair.source == pair.value || isRussian(pair.value) else { throw Problem.invalid }
            rebuilt += input[cursor..<pair.start]
            rebuilt += pair.value.utf8
            cursor = pair.start + pair.source.utf8.count
        }
        rebuilt += input[cursor...]
        guard rebuilt.elementsEqual(reply.text.utf8) else { throw Problem.invalid }
        return reply
    }
}

// Use wall time for expiration across sleep. No messages are written to disk.
final class Recent {
    private var contents = [Pair]()
    private var expiration = Date.distantPast
    func remember(_ pairs: [Pair], at now: Date = Date()) {
        contents = pairs
        expiration = now.addingTimeInterval(300)
    }
    func pairs(at now: Date = Date()) -> [Pair] {
        if now >= expiration { clear() }
        return contents
    }
    func clear() {
        contents = []
        expiration = .distantPast
    }
}
