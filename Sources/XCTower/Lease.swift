import Core
import Foundation

struct Lease {
    let directory: URL
    let pid: pid_t

    var record: URL { directory.appendingPathComponent("xcode.json") }

    private func locked<T>(_ body: () throws -> T) throws -> T {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return try withFileLock(directory.appendingPathComponent("lock"), body)
    }

    func inspect() throws -> Holder? {
        guard try InstallTransaction.inode(record) != nil else { return nil }
        return try holder(removingStale: false)
    }

    func status() throws -> Holder? {
        try locked { try holder() }
    }

    /// The record is atomically replaced. A public listing can capture its turn without
    /// taking the mutex. Dispatch always revalidates the same turn under the mutex.
    func listingTurn() throws -> TimeInterval {
        try verifiedTurn(removingStale: false)
    }

    func currentTurn() throws -> TimeInterval {
        try locked { try verifiedTurn() }
    }

    /// A server can release and reacquire while a request waits for pipe capacity.
    func asOwner<T>(since expected: TimeInterval? = nil, _ action: () throws -> T) throws -> T {
        try locked {
            let turn = try verifiedTurn()
            if let expected, turn != expected { throw Failure("The Xcode turn changed before dispatch.") }
            return try action()
        }
    }

    @discardableResult
    func acquire(wait: TimeInterval, force: Bool = false) throws -> Bool {
        guard pid > 0 else { throw Failure("Use the agent’s positive process ID.") }
        let deadline = ProcessInfo.processInfo.systemUptime + wait
        var announced: pid_t?
        while true {
            var blocker: Holder?
            let acquired = try locked {
                guard let birth = try ApprovalOwner.birth(pid) else {
                    throw Failure("The MCP server process \(pid) is no longer running.")
                }
                if let current = try holder() {
                    if current.pid == pid && current.birth != nil { return false }
                    if current.pid == pid {
                        let renewed = Holder(
                            pid: pid,
                            cwd: current.cwd,
                            session: current.session,
                            acquiredAt: current.acquiredAt,
                            reason: current.reason,
                            birth: birth
                        )
                        try save(renewed)
                        return false
                    }
                    if force == false {
                        blocker = current
                        return false
                    }
                }
                let environment = ProcessInfo.processInfo.environment
                let owner = Holder(
                    pid: pid,
                    cwd: FileManager.default.currentDirectoryPath,
                    session: environment["CLAUDE_CODE_SESSION_ID"] ?? environment["CODEX_THREAD_ID"],
                    acquiredAt: Date().timeIntervalSince1970,
                    reason: nil,
                    birth: birth
                )
                try save(owner)
                return true
            }
            guard let blocker else { return acquired }
            if ProcessInfo.processInfo.systemUptime >= deadline {
                throw Failure("Xcode is held by \(blocker.description).")
            }
            if announced != blocker.pid {
                diagnostic("Waiting for Xcode, held by \(blocker.description).")
                announced = blocker.pid
            }
            Thread.sleep(forTimeInterval: min(0.25, max(0, deadline - ProcessInfo.processInfo.systemUptime)))
        }
    }

    func release(force: Bool = false) throws {
        try locked {
            if force == false {
                guard let current = try holder() else { return }
                guard current.pid == pid else { throw Failure("Xcode is held by \(current.description).") }
            }
            try removeRegularFile(record)
        }
    }

    // MARK: - Private

    private func verifiedTurn(removingStale: Bool = true) throws -> TimeInterval {
        guard let current = try holder(removingStale: removingStale) else { throw Failure("Xcode has no owner. Take it first.") }
        guard current.pid == pid else { throw Failure("Xcode is held by \(current.description).") }
        guard current.birth != nil, let turn = current.acquiredAt else {
            throw Failure("Take Xcode again to verify the server process.")
        }
        return turn
    }

    private func save(_ owner: Holder) throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        try encoder.encode(owner).write(to: record, options: .atomic)
    }

    private func holder(removingStale: Bool = true) throws -> Holder? {
        let data: Data
        do {
            data = try Data(contentsOf: record)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let owner = try? decoder.decode(Holder.self, from: data), owner.pid > 0, let time = owner.acquiredAt, time > 0 else {
            throw Failure("Invalid Xcode lease. Check the owner before using xctower release --force.")
        }
        guard let actual = try ApprovalOwner.birth(owner.pid), owner.birth == nil || actual == owner.birth else {
            if removingStale { try removeRegularFile(record) }
            return nil
        }
        return owner
    }
}

func withFileLock<T>(_ url: URL, _ body: () throws -> T) throws -> T {
    let fd = open(url.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
    guard fd >= 0 else { throw Failure("Cannot open \(url.path): \(String(cString: strerror(errno)))") }
    defer { close(fd) }
    guard flock(fd, LOCK_EX) == 0 else {
        throw Failure("Cannot lock \(url.path): \(String(cString: strerror(errno)))")
    }
    return try body()
}
