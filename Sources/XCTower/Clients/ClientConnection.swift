import Core
import Foundation

struct ClientConnection: Equatable, Sendable {
    let client: CodingClient
    let file: UserFile
    let executable: URL?
    let entry: String
    let key: String
    let previous: String?
    let action: Action

    var canChange: Bool { action != .configured && executable != nil }
    var title: String { "\(client.title) · \(key)" }

    init?(
        client: CodingClient,
        file: UserFile,
        executable: URL?,
        entry: String,
        servers: [String: Any]
    ) throws {
        self.client = client
        self.file = file
        self.entry = entry
        self.executable = executable
        var matches: [(String, String, Action)] = []
        for name in servers.keys.sorted() {
            guard let server = servers[name] as? [String: Any] else { throw UserFile.changed }
            let command = server["command"] as? String ?? ""
            let args = server["args"] as? [String] ?? []
            let apple = ["xcrun", "/usr/bin/xcrun"].contains(command) && args == ["mcpbridge"]
            let xctower = (command == "xctower" || command.hasSuffix("/xctower")) && args == ["serve"]
            guard apple || xctower else {
                if name == "xcode" || command == "mcpbridge" || command.hasSuffix("/mcpbridge") ||
                    command == "xctower" || command.hasSuffix("/xctower") ||
                    args.contains(where: { $0.contains("mcpbridge") || $0 == "xctower" }) {
                    throw Failure("Unrecognized Xcode entry or occupied name. Review this client’s settings manually.")
                }
                continue
            }
            guard name.wholeMatch(of: /[a-zA-Z0-9_-]{1,100}/) != nil, server["url"] == nil,
                  server["type"] == nil || server["type"] as? String == "stdio",
                  server["enabled"] == nil || server["enabled"] as? Bool == true,
                  server["disabled"] == nil || server["disabled"] as? Bool == false else {
                throw Failure("Disabled or unsupported Xcode entry. Review it in \(client.title) before connecting.")
            }
            if apple {
                matches.append((name, command + " mcpbridge", .migrate))
            } else if command == entry {
                matches.append((name, command + " serve", .configured))
            } else {
                guard command.hasPrefix("/"),
                      ApprovalInstallation.requirement(
                          path: command,
                          rule: "identifier \"\(ApprovalInstallation.identifier)\""
                      ) != nil else {
                    throw Failure("Verify the existing XCTower executable manually. Its identity couldn’t be confirmed.")
                }
                matches.append((name, command + " serve", .repair))
            }
        }
        if matches.count > 1 {
            let keys = matches.map(\.0).joined(separator: ", ")
            throw Failure("Multiple Xcode entries (\(keys)). Review them in \(client.title) and rescan.")
        }
        guard matches.isEmpty == false || executable != nil else { return nil }
        key = matches.first?.0 ?? "xcode"
        previous = matches.first?.1
        action = matches.first?.2 ?? .add
    }

    func validate() throws {
        guard let executable, canChange, FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw UserFile.changed
        }
        try file.revalidate()
    }

    /// Apply the precise edit reviewed, never an upsert against the live file.
    func apply() throws {
        try validate()
        guard let executable else { throw UserFile.changed }
        let updated: Data
        switch client {
        case .claude:
            let document = try ClaudeSettings(file.bytes ?? Data("{}".utf8))
            let addition = action == .add ? try ClientTool(executable, client: client).claudeEntry(entry) : nil
            updated = try document.update(key: key, path: entry, adding: addition)
        case .codex:
            updated = try ClientTool(executable, client: client).codex(file.bytes ?? Data(), key: key, path: entry).1
        }
        try file.publish(updated) {
            guard try UserFile(file.url).bytes == updated else { throw UserFile.changed }
        }
    }
}
