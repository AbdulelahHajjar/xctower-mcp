import Foundation

/// Open each component relative to a verified directory. Keep the descriptor so
/// replacing a path after validation cannot redirect an active writer.
package enum PrivateLog: String, Sendable {
    case shim, approver

    package func open(in state: URL) throws -> FileHandle {
        let root = try Self.directory(state.path, relativeTo: AT_FDCWD)
        defer { close(root) }
        let logs = try Self.directory("logs", relativeTo: root)
        defer { close(logs) }
        let name = rawValue + ".log"
        let flags = O_WRONLY | O_APPEND | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK
        var fd = openat(logs, name, flags | O_CREAT | O_EXCL, 0o600)
        if fd < 0 {
            // Concurrent first opens on macOS can report ENOENT while another client creates the file.
            var existing = stat()
            guard errno == EEXIST || errno == ENOENT,
                  fstatat(logs, name, &existing, AT_SYMLINK_NOFOLLOW) == 0,
                  Self.regular(existing) else { throw Error.unsafe }
            fd = openat(logs, name, flags)
            guard fd >= 0 else { throw Error.unsafe }
        }
        var info = stat()
        guard fstat(fd, &info) == 0, Self.regular(info),
              fchmod(fd, 0o600) == 0 else {
            close(fd)
            throw Error.unsafe
        }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }
}

// MARK: - Private

private extension PrivateLog {
    enum Error: LocalizedError {
        case unsafe

        var errorDescription: String? {
            "Cannot secure XCTower logs. Check ownership, permissions and links in ~/.xctower/logs."
        }
    }

    static func regular(_ info: stat) -> Bool {
        info.st_mode & S_IFMT == S_IFREG && info.st_uid == getuid() && info.st_nlink == 1
    }

    static func directory(_ path: String, relativeTo parent: Int32) throws -> Int32 {
        guard mkdirat(parent, path, 0o700) == 0 || errno == EEXIST else { throw Error.unsafe }
        let fd = openat(parent, path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw Error.unsafe }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_uid == getuid(), info.st_mode & 0o022 == 0,
              fchmod(fd, 0o700) == 0 else {
            close(fd)
            throw Error.unsafe
        }
        return fd
    }
}
