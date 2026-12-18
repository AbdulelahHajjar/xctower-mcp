import Core
import Foundation

@MainActor
struct Doctor {
    let home: URL
    private(set) var healthy = true

    init(home: URL) { self.home = home }

    mutating func run() -> Bool {
        let home = self.home
        let installer = Installer(home: home)
        check("Installation") {
            let location = try installer.location()
            try installer.validatePayload(location)
            return location.cellar == nil ? "Source · verified" : "Homebrew · verified"
        }
        check("Xcode") {
            let path = try Signing.run("/usr/bin/xcode-select", ["-p"], capture: true)
            guard path.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: path + "/usr/bin/mcpbridge") else {
                throw Failure("Select full Xcode 26.3 or later with mcpbridge in Xcode Settings → Locations.")
            }
            return "Developer tools and mcpbridge available"
        }
        for client in CodingClient.allCases {
            check(client.title) {
                let path = try installer.location().entry
                guard let row = try client.inspect(home: home, entry: path) else { return nil }
                guard row.executable != nil else { throw Failure("User entry found. Check the CLI on PATH.") }
                let command = "xctower connect \(client.rawValue)"
                switch row.action {
                case .add: return "Not configured · \(command)"
                case .migrate: return "\(row.key) · Apple bridge bypasses XCTower · \(command)"
                case .configured: return "\(row.key) · XCTower in user settings"
                case .repair: throw Failure("Check the selected installation with \(command).")
                }
            }
        }
        check("🪄 XCTower Auto Approve") {
            guard try installer.inspectApproval() != nil else { return "Off · approve in Xcode" }
            let result = try ApprovalConnection.probe(home: home)
            try result.requireReady(home: home)
            return "Helper running · Accessibility granted"
        }
        check("🚦 XCTower Serialize") {
            let enabled = try installer.leaseEnabled()
            let current = try SetupState.lease(home: home).inspect()
            let ownership = current.map { "held by pid \($0.pid)" } ?? "free"
            return (enabled ? "Enabled" : "Off · parallel sessions") + " · Xcode is \(ownership)"
        }
        check("Startup") {
            try StartupRecord.inspect(home.appendingPathComponent(".xctower"))
            return "No pending Xcode approval or handoff"
        }
        print("  Live Xcode · Not tested · run xctower doctor --live with a project open")
        return healthy
    }
}

// MARK: - Private

private extension Doctor {
    mutating func check(_ name: String, read: () throws -> String?) {
        do {
            if let value = try read() {
                let neutral = value.hasPrefix("Not configured") || value.contains("bypasses")
                let color = isatty(STDOUT_FILENO) == 1 && getenv("NO_COLOR") == nil
                let mark = neutral ? "·" : color ? "\u{1b}[32m✓\u{1b}[0m" : "✓"
                print("\(mark) \(name) · \(value)")
            }
        } catch {
            healthy = false
            print("! \(name) · \(error.localizedDescription)")
        }
    }
}
