import Foundation

/// Persistence is a veto, never a grant. A live discovery or a provably ended
/// process lifetime is the only evidence that can retire a press.
package struct ApprovalRecord: Codable, Sendable {
    package let xcode: pid_t
    package let requester: pid_t
    package let attempt: Int64?
    private let xcodeBirth: Int64?
    private let requesterBirth: Int64?

    package init(xcode: pid_t, requester: pid_t, attempt: Int64? = nil) {
        self.xcode = xcode
        self.requester = requester
        self.attempt = attempt
        xcodeBirth = try? ApprovalOwner.birth(xcode)
        requesterBirth = try? ApprovalOwner.birth(requester)
    }

    package static func read(_ path: URL) throws -> Self? {
        var info = stat()
        if lstat(path.path, &info) != 0 {
            if errno == ENOENT { return nil }
            throw POSIXError(.EIO)
        }
        guard info.st_uid == getuid(), info.st_nlink == 1, info.st_mode & S_IFMT == S_IFREG,
              info.st_size > 0, info.st_size <= 4096 else { throw POSIXError(.EINVAL) }
        let record = try JSONDecoder().decode(Self.self, from: Data(contentsOf: path))
        guard record.xcode > 0, record.requester > 0 else { throw POSIXError(.EINVAL) }
        return record
    }

    package var expired: Bool {
        Self.exited(xcode, birth: xcodeBirth) || Self.exited(requester, birth: requesterBirth)
    }
}

// MARK: - Private

private extension ApprovalRecord {
    static func exited(_ pid: pid_t, birth: Int64?) -> Bool {
        if kill(pid, 0) == -1 && errno == ESRCH { return true }
        guard let birth, let live = try? ApprovalOwner.birth(pid) else { return false }
        return live != birth
    }
}
