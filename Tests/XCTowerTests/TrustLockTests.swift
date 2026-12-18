import Foundation
import Testing
@testable import XCTower

@MainActor
struct TrustLockTests {
    @Test func fiveClientsAcquireOneAtATime() async throws {
        let home = try TestHome()
        let path = home.url.appendingPathComponent("trust.lock").path
        let fd = open(path, O_CREAT | O_WRONLY, 0o600)
        try #require(fd >= 0)
        defer { close(fd) }
        try #require(flock(fd, LOCK_EX | LOCK_NB) == 0)

        let (stream, events) = AsyncStream<Int>.makeStream()
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { events.finish() }
        let locks = try (0..<5).map { index in
            try TrustLock(directory: home.url) { result in
                if case .failure(let error) = result { Issue.record(error) }
                events.yield(index)
            }
        }
        defer { for lock in locks { lock.release() } }
        let cancelled = try TrustLock(directory: home.url) { _ in Issue.record("Cancelled wait ran") }
        cancelled.release()

        // The owner can release before the registration handler gets a turn.
        try #require(flock(fd, LOCK_UN) == 0)
        var iterator = stream.makeAsyncIterator()
        var owners = Set<Int>()
        for _ in locks {
            let index = try #require(await iterator.next())
            #expect(owners.insert(index).inserted)
            #expect(flock(fd, LOCK_EX | LOCK_NB) == -1)
            #expect(errno == EWOULDBLOCK)
            locks[index].release()
        }
        #expect(owners.count == 5)
        #expect(flock(fd, LOCK_EX | LOCK_NB) == 0)
    }

    @Test func childExitReleasesTheLock() async throws {
        let home = try TestHome()
        let path = home.url.appendingPathComponent("trust.lock").path
        let fd = open(path, O_CREAT | O_RDWR, 0o600)
        try #require(fd >= 0)
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try #require(flock(fd, LOCK_EX | LOCK_NB) == 0)

        // Pass the locked open file description to a child and drop the parent's copy.
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["15"]
        child.standardInput = file
        try child.run()
        defer {
            if child.isRunning { child.terminate() }
            child.waitUntilExit()
        }
        try file.close()
        let (stream, events) = AsyncStream<Int>.makeStream()
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { events.finish() }
        let waiter = try TrustLock(directory: home.url) { result in
            if case .failure(let error) = result { Issue.record(error) }
            events.yield(1)
        }
        defer { waiter.release() }
        // A second lock's registration gives the first observer a chance to start waiting.
        let other = try TestHome()
        let barrier = try TrustLock(directory: other.url) { _ in events.yield(0) }
        defer { barrier.release() }
        var iterator = stream.makeAsyncIterator()
        let first = await iterator.next()
        try #require(first == 0)
        child.terminate()
        child.waitUntilExit()
        let second = await iterator.next()
        #expect(second == 1)
    }

    @Test func inaccessibleLockFailsBeforeWaiting() throws {
        let home = try TestHome()
        let lock = home.url.appendingPathComponent("trust.lock")
        try FileManager.default.createDirectory(at: lock, withIntermediateDirectories: false)
        #expect(throws: Failure.self) {
            _ = try TrustLock(directory: home.url) { _ in Issue.record("Unexpected acquisition") }
        }
    }
}
