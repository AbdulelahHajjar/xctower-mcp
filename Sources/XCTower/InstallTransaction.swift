import Foundation

/// Stage beside each destination. A swap keeps the original inode until
/// launchd confirms the replacement. Never copy old keys or user directories.
final class InstallTransaction {
    private struct Change {
        let path: URL
        let staged: URL
        let before: ino_t?
        let removing: Bool
    }

    var report: (String) -> Void = { print($0) }
    private var changes: [Change] = []
    private var applied: [Change] = []
    private var temporary: [URL] = []

    var isEmpty: Bool { changes.isEmpty }

    func copy(_ source: URL, to destination: URL, prepare: (URL) throws -> Void) throws {
        let staged = try stage(destination)
        try FileManager.default.copyItem(at: source, to: staged)
        try prepare(staged)
        if FileManager.default.contentsEqual(atPath: staged.path, andPath: destination.path) { return }
        try add(destination, staged, removing: false)
    }

    func write(_ data: Data?, to destination: URL) throws {
        let staged = try stage(destination)
        if let data {
            try data.write(to: staged, options: .withoutOverwriting)
            guard chmod(staged.path, 0o600) == 0 else { throw Failure("Cannot protect \(staged.path).") }
        }
        try add(destination, staged, removing: data == nil)
    }

    func apply() throws {
        for item in changes {
            guard try Self.inode(item.path) == item.before else {
                throw Failure("File changed during installation: \(item.path.path)")
            }
            try move(item, reverse: false)
            applied.append(item)
        }
    }

    func rollback() throws {
        while let item = applied.last {
            do {
                try move(item, reverse: true)
                applied.removeLast()
            } catch {
                // Do not discard a prior version when restoration itself fails.
                let originals = Set(applied.filter { $0.before != nil }.map(\.staged))
                temporary.removeAll(where: originals.contains)
                throw error
            }
        }
    }

    func clean() {
        for file in temporary {
            do { try removeRegularFile(file) }
            catch { diagnostic(error.localizedDescription) }
        }
    }

    static func inode(_ url: URL, directory: Bool = false) throws -> ino_t? {
        var info = stat()
        if lstat(url.path, &info) != 0 {
            if errno == ENOENT { return nil }
            throw Failure("Cannot inspect \(url.path).")
        }
        guard info.st_mode & S_IFMT == (directory ? S_IFDIR : S_IFREG),
              info.st_uid == getuid(), directory || info.st_nlink == 1,
              info.st_mode & 0o022 == 0 else {
            throw Failure("Unexpected ownership, permissions or file type at \(url.path).")
        }
        return info.st_ino
    }
}

// MARK: - Private

private extension InstallTransaction {
    func stage(_ path: URL) throws -> URL {
        let parent = path.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".xctower-\(UUID().uuidString)")
        temporary.append(staging)
        return staging
    }

    func add(_ path: URL, _ staged: URL, removing: Bool) throws {
        let before = try Self.inode(path)
        if removing && before == nil { return }
        report("\(removing ? "Remove" : "Install") \(path.path)")
        changes.append(Change(path: path, staged: staged, before: before, removing: removing))
    }

    private func move(_ change: Change, reverse: Bool) throws {
        let swap = change.before != nil && change.removing == false
        let outward = change.removing != reverse
        let from = outward ? change.path : change.staged
        let to = outward ? change.staged : change.path
        guard renamex_np(from.path, to.path, UInt32(swap ? RENAME_SWAP : RENAME_EXCL)) == 0 else {
            throw Failure("Cannot update \(change.path.path): \(String(cString: strerror(errno)))")
        }
    }
}
