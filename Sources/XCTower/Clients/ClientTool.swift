import Core
import Foundation

/// CLI tools see a disposable user home. Never send settings in process arguments.
final class ClientTool {
    typealias Object = [String: Any]
    let directory: URL
    private let process = Process()
    private let output = Pipe()
    private let input = Pipe()
    private let ended = DispatchSemaphore(value: 0)
    private var buffer = Data()
    private var sequence = 0
    private let deadline = ContinuousClock.now + .seconds(12)
    private let failure: Failure

    init(_ executable: URL, client: CodingClient) throws {
        guard let temporary = ApprovalInstallation.canonical(FileManager.default.temporaryDirectory.path) else {
            throw Failure("Cannot locate a private temporary directory.")
        }
        directory = temporary.appendingPathComponent("xctower-\(UUID().uuidString)")
        failure = Failure("Couldn’t verify \(client.title) user settings. Check the CLI version and configuration.")
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700]
        )
        process.executableURL = executable
        process.currentDirectoryURL = directory
        process.environment = [
            "HOME": directory.path, "CFFIXED_USER_HOME": directory.path,
            "CODEX_HOME": directory.path, "CLAUDE_CONFIG_DIR": directory.path,
            "PATH": "/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin",
            "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1", "DISABLE_TELEMETRY": "1",
            "TMPDIR": directory.path, "NO_COLOR": "1"
        ]
        process.standardError = FileHandle.nullDevice
        process.standardOutput = output
        process.standardInput = input
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        process.terminationHandler = { [ended] _ in ended.signal() }
    }

    deinit {
        try? input.fileHandleForWriting.close()
        if process.isRunning && ended.wait(timeout: .now() + 1) == .timedOut && process.isRunning {
            kill(process.processIdentifier, SIGKILL)
            _ = ended.wait(timeout: .now() + 2)
        }
        try? FileManager.default.removeItem(at: directory)
    }

    func claudeEntry(_ path: String) throws -> Object {
        process.arguments = ["mcp", "add", "--scope", "user", "--transport", "stdio", "xcode", "--", path, "serve"]
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        guard ended.wait(timeout: .now() + 12) == .success, process.terminationStatus == 0 else { throw failure }
        let data = try Data(contentsOf: directory.appendingPathComponent(".claude.json"))
        guard let entry = try ClaudeSettings.servers(data)["xcode"] as? Object,
              entry["command"] as? String == path, entry["args"] as? [String] == ["serve"] else { throw failure }
        return entry
    }

    /// Ask Codex to edit the copy with its own TOML writer and version check.
    func codex(_ data: Data, key: String? = nil, path: String? = nil) throws -> (Object, Data) {
        let file = directory.appendingPathComponent("config.toml")
        try data.write(to: file, options: .withoutOverwriting)
        process.arguments = ["app-server", "--listen", "stdio://"]
        try process.run()
        let info = try request("initialize", ["clientInfo": ["name": "xctower", "version": "1", "title": "XCTower"]])
        guard info["codexHome"] as? String == directory.path else { throw failure }
        let (config, version) = try read(file)
        guard config["mcp_servers"] == nil || config["mcp_servers"] is Object else { throw failure }
        var servers = config["mcp_servers"] as? Object ?? [:]
        guard let key, let path else { return (servers, data) }
        guard key.wholeMatch(of: /[A-Za-z0-9_-]+/) != nil else { throw failure }
        var entry = servers[key] as? Object ?? [:]
        entry["command"] = path
        entry["args"] = ["serve"]
        let edits: [Object] = [
            ["keyPath": "mcp_servers.\(key).command", "value": path, "mergeStrategy": "replace"],
            ["keyPath": "mcp_servers.\(key).args", "value": ["serve"], "mergeStrategy": "replace"]
        ]
        let reply = try request(
            "config/batchWrite",
            ["edits": edits, "expectedVersion": version, "filePath": file.path]
        )
        guard reply["status"] as? String == "ok", reply["filePath"] as? String == file.path else { throw failure }
        servers[key] = entry
        var expected = config
        expected["mcp_servers"] = servers
        let (updated, current) = try read(file)
        guard reply["version"] as? String == current, NSDictionary(dictionary: expected).isEqual(to: updated) else {
            throw Failure("Codex changed additional settings. Configure the Xcode command and arguments manually.")
        }
        return (servers, try Data(contentsOf: file))
    }
}

// MARK: - Private

private extension ClientTool {
    func read(_ file: URL) throws -> (Object, String) {
        let result = try request("config/read", ["includeLayers": true])
        guard let layers = result["layers"] as? [Object],
              let user = layers.first(where: { ($0["name"] as? Object)?["type"] as? String == "user" }),
              (user["name"] as? Object)?["file"] as? String == file.path,
              let config = user["config"] as? Object, let version = user["version"] as? String else { throw failure }
        return (config, version)
    }

    func request(_ method: String, _ params: Object) throws -> Object {
        sequence += 1
        let message: Object = ["jsonrpc": "2.0", "id": sequence, "method": method, "params": params]
        let line = try JSONSerialization.data(withJSONObject: message) + Data([10])
        try input.fileHandleForWriting.write(contentsOf: line)
        let fd = output.fileHandleForReading.fileDescriptor
        while ContinuousClock.now < deadline {
            if let end = buffer.firstIndex(of: 10) {
                let line = buffer[..<end]
                buffer.removeSubrange(...end)
                guard let reply = try JSONSerialization.jsonObject(with: line) as? Object else { throw failure }
                if reply["id"] as? Int != sequence { continue }
                guard let result = reply["result"] as? Object else { throw failure }
                return result
            }
            var event = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let remaining = ContinuousClock.now.duration(to: deadline) / .milliseconds(1)
            guard remaining > 0, poll(&event, 1, Int32(remaining)) > 0 else { throw failure }
            var bytes = [UInt8](repeating: 0, count: 65_536)
            let count = Darwin.read(fd, &bytes, bytes.count)
            guard count > 0, buffer.count + count <= 32_000_000 else { throw failure }
            buffer.append(contentsOf: bytes.prefix(count))
        }
        throw failure
    }
}
