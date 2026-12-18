import Core
import Foundation

struct SetupState: Sendable {
    let home: URL
    let location: ApprovalInstallation
    let clients: [ClientConnection]
    let issues: [String]
    let approval: Bool
    let lease: Bool
    let trusted: [String]

    init(home: URL, only: CodingClient? = nil) throws {
        self.home = home
        let installer = Installer(home: home)
        let location = try installer.location()
        self.location = location
        var rows: [ClientConnection] = []
        var problems: [String] = []
        for client in only.map({ [$0] }) ?? CodingClient.allCases {
            do {
                if let row = try client.inspect(home: home, entry: location.entry) {
                    rows.append(row)
                }
            } catch {
                problems.append("\(client.title) · \(error.localizedDescription)")
            }
        }
        clients = rows
        issues = problems
        approval = only == nil ? try installer.approvalExpected() : false
        lease = only == nil ? try installer.leaseEnabled() : false
        let config = home.appendingPathComponent(".xctower/config.json")
        trusted = only == nil && FileManager.default.fileExists(atPath: config.path)
            ? XcodeMCP.loadTrustedPaths(at: config.path) : [location.entry]
    }

    static func lease(home: URL) -> Lease {
        Lease(directory: home.appendingPathComponent(".local/state/agent-lease"), pid: getpid())
    }

    static func setLease(_ enabled: Bool, home: URL) throws {
        let installer = Installer(home: home, report: { _ in })
        if try installer.leaseEnabled() == enabled { return }
        try StartupRecord.inspect(home.appendingPathComponent(".xctower"))
        guard try lease(home: home).inspect() == nil else {
            throw Failure("A session holds Xcode. Finish it and release the lease before changing Serialize.")
        }
        try installer.configure(lease: enabled)
        guard try installer.leaseEnabled() == enabled else { throw Failure("Couldn’t verify the Serialize setting.") }
    }

    func preflight(_ selected: [ClientConnection], approval change: Bool?, lease changingLease: Bool) throws {
        let installer = Installer(home: home)
        guard try installer.location() == location else { throw UserFile.changed }
        try StartupRecord.inspect(home.appendingPathComponent(".xctower"))
        try selected.forEach { try $0.validate() }
        if changingLease {
            guard try installer.leaseEnabled() == lease else { throw UserFile.changed }
            guard try Self.lease(home: home).inspect() == nil else {
                throw Failure("A session holds Xcode. Finish that session before changing Serialize.")
            }
        }
        if let change {
            guard try installer.approvalExpected() == approval else { throw UserFile.changed }
            if change {
                try installer.validatePayload(location)
                let config = home.appendingPathComponent(".xctower/config.json")
                let paths = FileManager.default.fileExists(atPath: config.path)
                    ? XcodeMCP.loadTrustedPaths(at: config.path) : [location.entry]
                guard trusted == paths, paths.contains(location.entry) else {
                    throw Failure("Trusted paths changed or exclude this installation. Check ~/.xctower/config.json.")
                }
            }
        }
    }
}
