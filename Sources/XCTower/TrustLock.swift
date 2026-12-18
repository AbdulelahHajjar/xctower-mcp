import Core
import Foundation

/// Only one mcpbridge may be waiting for Xcode's trust decision across all clients.
@MainActor
final class TrustLock {
    private let directory: URL
    private var descriptor: Int32
    private var watcher: DispatchSourceFileSystemObject?
    private var completion: ((Result<Void, Failure>) -> Void)?
    private var registered = false
    private let wait: Bool
    private(set) var owner: ApprovalOwner?
    private(set) var busy = false

    init(
        directory: URL,
        wait: Bool = true,
        completion: @escaping (Result<Void, Failure>) -> Void
    ) throws {
        self.directory = directory
        self.wait = wait
        let path = directory.appendingPathComponent("trust.lock").path
        let fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else {
            throw Failure("Cannot open the trust lock: \(String(cString: strerror(errno)))")
        }
        let observed = open(path, O_EVTONLY | O_CLOEXEC | O_NOFOLLOW)
        guard observed >= 0 else {
            let failure = errno
            close(fd)
            throw Failure("Cannot observe the trust lock: \(String(cString: strerror(failure)))")
        }
        var owner = stat()
        var watch = stat()
        guard fstat(fd, &owner) == 0, fstat(observed, &watch) == 0,
              owner.st_mode & S_IFMT == S_IFREG, owner.st_uid == getuid(), owner.st_nlink == 1,
              owner.st_dev == watch.st_dev, owner.st_ino == watch.st_ino else {
            close(fd)
            close(observed)
            throw Failure("The trust lock changed or is not a regular file owned by this user.")
        }

        descriptor = fd
        self.completion = completion
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: observed,
            eventMask: [.funlock, .delete, .rename, .revoke],
            queue: .main
        )
        watcher = source
        source.setCancelHandler { close(observed) }
        // Dispatch installs vnode observation asynchronously. A release before registration
        // is covered by the initial attempt after registration, never by a second timer.
        source.setRegistrationHandler { [weak self] in
            DispatchQueue.main.async {
                self?.registered = true
                self?.acquire()
            }
        }
        source.setEventHandler { [weak self] in
            let events = source.data
            DispatchQueue.main.async { self?.acquire(events) }
        }
        source.activate()
    }

    /// Access only under the exclusive lock. A marker survives a crash even though the
    /// kernel releases the flock. A PID here can only block a new request, never authorize one.
    func pendingXcode(confirmedXcode: pid_t? = nil) throws -> pid_t? {
        try StartupRecord.pending(descriptor: descriptor, directory: directory, confirmedXcode: confirmedXcode)
    }

    func beginApproval(for pid: pid_t) throws {
        let request = ApprovalOwner(xcode: pid, requester: getpid())
        guard request.write(to: descriptor) else {
            throw Failure("Cannot record the pending Xcode approval.")
        }
        owner = request
    }

    func interruptApproval() {
        guard owner != nil else { return }
        if ftruncate(descriptor, off_t(MemoryLayout<pid_t>.size)) == 0 {
            owner = nil
        } else {
            diagnostic("Could not invalidate the active approval record. Check the local trust lock.")
        }
    }

    func finishApproval() throws {
        guard ftruncate(descriptor, 0) == 0 else {
            throw Failure("Cannot clear the Xcode approval record.")
        }
        owner = nil
    }

    func release() {
        interruptApproval()
        completion = nil
        watcher?.cancel()
        watcher = nil
        if descriptor >= 0 {
            close(descriptor)
            descriptor = -1
        }
    }

    isolated deinit { release() }
}

// MARK: - Private

private extension TrustLock {
    func acquire(_ events: DispatchSource.FileSystemEvent = []) {
        guard let completion else { return }
        let result: Result<Void, Failure>
        if events.intersection([.delete, .rename, .revoke]).isEmpty == false {
            result = .failure(Failure("The trust lock disappeared while waiting for Xcode."))
        } else if registered == false {
            return
        } else if flock(descriptor, LOCK_EX | LOCK_NB) == 0 {
            result = .success(())
        } else if errno == EWOULDBLOCK {
            guard wait == false else { return }
            busy = true
            result = .failure(Failure("Another client is starting. Wait for its Xcode connection first."))
        } else {
            result = .failure(Failure("Cannot acquire the trust lock: \(String(cString: strerror(errno)))"))
        }
        self.completion = nil
        watcher?.cancel()
        watcher = nil
        completion(result)
    }
}
