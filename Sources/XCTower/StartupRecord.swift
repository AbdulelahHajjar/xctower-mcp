import Core
import Foundation

/// A marker can block startup, never authorize a click. The exclusive lock
/// alone cannot distinguish a crash from a resolved approval.
struct StartupRecord {
    private let xcode: pid_t
    private let requester: pid_t?
    private let legacy: Bool

    func blocksStartup(for pid: pid_t) -> Bool {
        legacy || xcode == pid || kill(xcode, 0) == 0 || errno != ESRCH
    }

    static func pending(descriptor: Int32) throws -> Self? {
        var info = stat()
        let size = MemoryLayout<pid_t>.size
        guard fstat(descriptor, &info) == 0, info.st_nlink == 1, info.st_uid == getuid(),
              info.st_mode & S_IFMT == S_IFREG, [0, size, size * 2, ApprovalOwner.size].contains(Int(info.st_size)) else {
            throw Failure("Unknown Xcode approval record. Leave the lock intact and check its format.")
        }
        if info.st_size == 0 { return nil }
        var data = Data(count: Int(info.st_size))
        let count = data.withUnsafeMutableBytes { pread(descriptor, $0.baseAddress, $0.count, 0) }
        let invalid = Failure("Invalid interrupted approval record.")
        guard count == info.st_size else { throw invalid }
        return try data.withUnsafeBytes { bytes in
            let xcode = bytes.loadUnaligned(as: pid_t.self)
            guard xcode > 1 else { throw invalid }
            if count == size { return Self(xcode: xcode, requester: nil, legacy: false) }
            // The retired two-PID record always needs explicit confirmation.
            if count == size * 2 {
                let requester = bytes.loadUnaligned(fromByteOffset: size, as: pid_t.self)
                return Self(xcode: xcode, requester: requester, legacy: true)
            }
            guard bytes.loadUnaligned(as: Int64.self) == Int64(xcode),
                  let requester = pid_t(exactly: bytes.loadUnaligned(fromByteOffset: MemoryLayout<Int64>.size, as: Int64.self))
            else { throw invalid }
            return Self(xcode: xcode, requester: requester, legacy: false)
        }
    }

    static func inspect(_ directory: URL) throws {
        try requireResolvedPress(directory)
        for name in ["window.lock", "trust.lock"] {
            let path = directory.appendingPathComponent(name)
            guard try InstallTransaction.inode(path) != nil else { continue }
            let fd = open(path.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
            guard fd >= 0 else { throw Failure("Cannot inspect \(name).") }
            defer { close(fd) }
            guard flock(fd, LOCK_SH | LOCK_NB) == 0 else {
                throw Failure(name == "window.lock" ? "An Xcode handoff is in progress." : "Another connection is starting. Check Xcode for an Allow prompt.")
            }
            defer { flock(fd, LOCK_UN) }
            if name == "trust.lock", try pending(descriptor: fd) != nil {
                throw Failure(ConnectionStage.unresolved.advice)
            }
        }
    }

    static func confirmCleared(
        _ directory: URL,
        isCurrentXcode: (pid_t) throws -> Bool = { XcodeMCP.runningXcodePIDs() == [$0] && XcodeMCP.isXcode($0) }
    ) throws -> Bool {
        let path = directory.appendingPathComponent("trust.lock")
        guard try InstallTransaction.inode(directory, directory: true) != nil,
              let inode = try InstallTransaction.inode(path) else { return false }
        let fd = open(path.path, O_RDWR | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw Failure("Cannot open the startup lock.") }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            throw Failure("Another connection is starting. Check Xcode for an Allow prompt.")
        }
        defer { flock(fd, LOCK_UN) }
        try requireResolvedPress(directory)
        guard let record = try pending(descriptor: fd) else { return false }
        if let requester = record.requester {
            guard requester > 1, requester != record.xcode, kill(requester, 0) == -1, errno == ESRCH else {
                throw Failure("An Xcode requester is still present or invalid. Close that connector and check again.")
            }
        }
        guard try (kill(record.xcode, 0) == -1 && errno == ESRCH) || isCurrentXcode(record.xcode) else {
            throw Failure("Cannot confirm the original Xcode process. Leave the approval blocked.")
        }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_ino == inode, try InstallTransaction.inode(path) == inode,
              ftruncate(fd, 0) == 0 else { throw Failure("Cannot clear the interrupted approval.") }
        do {
            try XCTowerSignal.approvalCleared.post(in: directory)
        } catch {
            throw Failure("Approval cleared. Could not notify waiting clients. Reconnect them manually.")
        }
        return true
    }
}

// MARK: - Private

private extension StartupRecord {
    static func requireResolvedPress(_ directory: URL) throws {
        if try ApprovalRecord.read(directory.appendingPathComponent("pending-press.json"))?.expired == false {
            throw Failure("An Allow click is unresolved. Check Xcode and finish the earlier connection.")
        }
    }
}
