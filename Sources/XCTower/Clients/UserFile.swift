import Foundation

/// A reviewed file includes its identity. A same-inode write also invalidates review.
struct UserFile: Equatable, Sendable {
    let url: URL
    let bytes: Data?
    private let inode: ino_t?
    private let mode: mode_t
    static let changed = Failure("Settings changed. Rescan and review the new settings before applying.")

    init(_ url: URL) throws {
        self.url = url
        let parent = url.deletingLastPathComponent()
        _ = try InstallTransaction.inode(parent, directory: true)
        inode = try InstallTransaction.inode(url)
        guard let inode else {
            bytes = nil
            mode = 0o600
            return
        }
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard fd >= 0 else { throw Failure("Cannot read user settings. Check file access.") }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_ino == inode, info.st_size <= 16_777_216 else {
            throw Failure("User settings changed or exceed 16 MB. Check the file and retry.")
        }
        mode = info.st_mode & 0o777
        bytes = try file.readToEnd() ?? Data()
    }

    func revalidate() throws {
        guard mode & 0o200 != 0 else { throw Failure("User settings are read-only. Change them manually.") }
        guard try Self(url) == self else { throw Self.changed }
    }

    /// Exclusively create a new file or swap in a verified replacement. On a race
    /// restore the displaced file only while the destination is still our write.
    func publish(_ data: Data, verify: () throws -> Void) throws {
        try revalidate()
        let parent = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        _ = try InstallTransaction.inode(parent, directory: true)
        let staged = parent.appendingPathComponent(".xctower-\(UUID().uuidString)")
        let fd = open(staged.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw Failure("Cannot stage settings. Check directory permissions.") }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var clean = true
        defer { if clean { unlink(staged.path) } }
        try file.write(contentsOf: data)
        guard fchmod(fd, mode) == 0 else { throw Failure("Cannot preserve file permissions.") }
        try file.synchronize()
        try file.close()
        let replacement = try Self(staged)
        try revalidate()
        let flags = UInt32(inode == nil ? RENAME_EXCL : RENAME_SWAP)
        guard renamex_np(staged.path, url.path, flags) == 0 else { throw Self.changed }
        clean = inode == nil
        func verifyOriginal() throws {
            guard let inode else { return }
            let original = try Self(staged)
            guard original.inode == inode, original.bytes == bytes, original.mode == mode else { throw Self.changed }
        }
        do {
            try verifyOriginal()
            try verify()
            try verifyOriginal()
            let current = try Self(url)
            guard current.inode == replacement.inode, current.bytes == data else { throw Self.changed }
            clean = true
        } catch {
            guard let current = try? Self(url), current.inode == replacement.inode, current.bytes == data,
                  renamex_np(url.path, staged.path, flags) == 0 else {
                throw Failure("A concurrent edit prevented rollback. Check \(url.path) and \(staged.path) before retrying.")
            }
            clean = true
            throw error
        }
    }
}
