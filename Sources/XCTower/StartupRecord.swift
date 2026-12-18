import Core
import Foundation

/// The retired two-PID record is a veto only. Only an explicit recovery
/// holding the exclusive startup lock can reduce it to an interrupted PID.
enum StartupRecord {
    static func pending(
        descriptor: Int32,
        directory: URL,
        confirmedXcode: pid_t? = nil
    ) throws -> pid_t? {
        var info = stat()
        let size = MemoryLayout<pid_t>.size
        guard fstat(descriptor, &info) == 0, info.st_nlink == 1, info.st_uid == getuid(),
              info.st_mode & S_IFMT == S_IFREG, [0, size, size * 2, ApprovalOwner.size].contains(Int(info.st_size)) else {
            throw Failure("Unknown Xcode approval record. Leave the lock intact and check its format.")
        }
        if info.st_size == 0 { return nil }
        var record = [pid_t](repeating: 0, count: Int(info.st_size) / size)
        let count = record.withUnsafeMutableBytes { pread(descriptor, $0.baseAddress, $0.count, 0) }
        guard count == info.st_size, record[0] > 0 else { throw Failure("Invalid interrupted approval record.") }
        if record.count == 2 {
            guard record[0] > 1, record[1] > 1, record[0] != record[1],
                  kill(record[1], 0) == -1, errno == ESRCH else {
                throw Failure("An old Xcode requester is still present or invalid. Close that connector and check again.")
            }
            guard let confirmedXcode else {
                throw Failure("Interrupted approval from an older XCTower. Inspect Xcode, dismiss any stale prompt, then run xctower check --prompt-cleared.")
            }
            guard record[0] == confirmedXcode || (kill(record[0], 0) == -1 && errno == ESRCH),
                  try ApprovalRecord.read(directory.appendingPathComponent("pending-press.json"))?.expired != false,
                  ftruncate(descriptor, off_t(size)) == 0 else {
                throw Failure("Cannot reconcile the previous approval. Check the original Xcode session and any pending click.")
            }
        }
        return record[0]
    }

    static func inspect(_ directory: URL) throws {
        if try ApprovalRecord.read(directory.appendingPathComponent("pending-press.json"))?.expired == false {
            throw Failure("An Allow click is unresolved. Check Xcode and finish the earlier connection.")
        }
        for name in ["window.lock", "trust.lock"] {
            let path = directory.appendingPathComponent(name)
            guard try InstallTransaction.inode(path) != nil else { continue }
            let fd = open(path.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
            guard fd >= 0 else { throw Failure("Cannot inspect \(name).") }
            defer { close(fd) }
            guard flock(fd, LOCK_SH | LOCK_NB) == 0 else {
                throw Failure(name == "window.lock" ? "An Xcode handoff is in progress." : "Another connection is starting. Check Xcode for an Allow prompt.")
            }
            if name == "trust.lock", try pending(descriptor: fd, directory: directory) != nil {
                throw Failure(ConnectionStage.unresolved.advice)
            }
        }
    }
}
