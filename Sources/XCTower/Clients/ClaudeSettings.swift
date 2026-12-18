import Foundation

/// Locate only direct members of the three objects we edit. Nested project state
/// can contain identical names and values, and must remain byte-for-byte intact.
struct ClaudeSettings {
    private let bytes: [UInt8]
    private let root: Range<Int>
    private static let invalid = Failure("Check Claude Code user settings for invalid or duplicate fields.")

    init(_ data: Data) throws {
        bytes = Array(data)
        guard let first = bytes.firstIndex(of: 123), let last = bytes.lastIndex(of: 125),
              first < last, (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else {
            throw Self.invalid
        }
        root = first..<(last + 1)
    }

    static func servers(_ data: Data) throws -> [String: Any] {
        let document = try Self(data)
        guard let servers = try document.members(document.root)["mcpServers"] else { return [:] }
        let fields = try document.members(servers)
        var result: [String: Any] = [:]
        for (key, range) in fields {
            _ = try document.members(range)
            result[key] = try JSONSerialization.jsonObject(with: Data(document.bytes[range]))
        }
        return result
    }

    func update(key: String, path: String, adding: [String: Any]?) throws -> Data {
        let parent = try members(root)["mcpServers"]
        let fields = try parent.map(members) ?? [:]
        var output = Data(bytes)
        if let adding {
            guard fields[key] == nil else { throw UserFile.changed }
            let value: [String: Any] = parent == nil ? ["mcpServers": [key: adding]] : [key: adding]
            let encoded = try JSONSerialization.data(withJSONObject: value, options: [.withoutEscapingSlashes])
            let start = (parent ?? root).lowerBound + 1
            let comma = try members(parent ?? root).isEmpty ? Data() : Data([44])
            output.insert(contentsOf: encoded.dropFirst().dropLast() + comma, at: start)
        } else {
            guard let entry = fields[key] else { throw UserFile.changed }
            let parts = try members(entry)
            guard let command = parts["command"], let args = parts["args"] else { throw Self.invalid }
            let edits = [(command, try JSONEncoder().encode(path)), (args, try JSONEncoder().encode(["serve"]))]
            for (range, data) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
                output.replaceSubrange(range, with: data)
            }
        }
        guard let saved = try Self.servers(output)[key] as? [String: Any],
              saved["command"] as? String == path, saved["args"] as? [String] == ["serve"] else {
            throw Self.invalid
        }
        return output
    }
}

// MARK: - Private

private extension ClaudeSettings {
    func members(_ object: Range<Int>) throws -> [String: Range<Int>] {
        guard bytes[object.lowerBound] == 123 else { throw Self.invalid }
        let end = object.upperBound - 1
        var i = object.lowerBound + 1
        func skipSpace() {
            while i < end && bytes[i] <= 32 { i += 1 }
        }
        func skipString() throws {
            guard i < end, bytes[i] == 34 else { throw Self.invalid }
            i += 1
            while i < end {
                if bytes[i] == 34 {
                    i += 1
                    return
                }
                if bytes[i] == 92 { i += 1 }
                i += 1
            }
            throw Self.invalid
        }
        var fields: [String: Range<Int>] = [:]
        skipSpace()
        while i < end {
            let keyStart = i
            try skipString()
            let key = try JSONDecoder().decode(String.self, from: Data(bytes[keyStart..<i]))
            skipSpace()
            guard i < end, bytes[i] == 58, fields[key] == nil else { throw Self.invalid }
            i += 1
            skipSpace()
            let start = i
            var depth = 0
            while i < end {
                let byte = bytes[i]
                if byte == 34 {
                    try skipString()
                    continue
                }
                if depth == 0 && (byte == 44 || byte <= 32) { break }
                if byte == 123 || byte == 91 { depth += 1 }
                if byte == 125 || byte == 93 { depth -= 1 }
                i += 1
            }
            guard i > start, depth == 0 else { throw Self.invalid }
            fields[key] = start..<i
            skipSpace()
            if i == end { break }
            guard bytes[i] == 44 else { throw Self.invalid }
            i += 1
            skipSpace()
            guard i < end else { throw Self.invalid }
        }
        return fields
    }
}
