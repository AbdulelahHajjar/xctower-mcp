import Foundation

struct Failure: LocalizedError {
    let errorDescription: String?

    init(_ message: String) {
        errorDescription = message
    }
}

func diagnostic(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

/// Never recursively remove a directory in place of a settings or ownership file.
func removeRegularFile(_ url: URL) throws {
    var info = stat()
    if lstat(url.path, &info) != 0 {
        if errno == ENOENT { return }
        throw Failure("Cannot inspect \(url.path): \(String(cString: strerror(errno)))")
    }
    guard info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid() else {
        throw Failure("Refusing to remove unexpected file \(url.path).")
    }
    if unlink(url.path) != 0 && errno != ENOENT {
        throw Failure("Cannot remove \(url.path): \(String(cString: strerror(errno)))")
    }
}
