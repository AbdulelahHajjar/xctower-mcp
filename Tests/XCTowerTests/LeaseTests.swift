import Foundation
import Testing
@testable import XCTower

struct LeaseTests {
    @Test func ownership() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = Lease(directory: directory, pid: getpid())
        let second = Lease(directory: directory, pid: getppid())
        #expect(try first.acquire(wait: 0))
        #expect(try first.acquire(wait: 0) == false)
        #expect(throws: Failure.self) { try second.acquire(wait: 0) }
        #expect(throws: Failure.self) { try second.release() }
        try second.acquire(wait: 0, force: true)
        #expect(throws: Failure.self) { try first.asOwner {} }
        try second.release()
        #expect(try first.status() == nil)
    }

    @Test func corruptAndUnrelatedRecords() throws {
        let home = try TestHome()
        let lease = home.lease()
        try FileManager.default.createDirectory(at: lease.directory, withIntermediateDirectories: false)
        let other = lease.directory.appendingPathComponent("unrelated.json")
        try Data("unchanged".utf8).write(to: other)
        for invalid in ["{", #"{"pid":0}"#, #"{"pid":true}"#, #"{"pid":-1}"#] {
            try Data(invalid.utf8).write(to: lease.record)
            #expect(throws: Failure.self) { try lease.acquire(wait: 0) }
            #expect(throws: Failure.self) { try lease.release() }
            try lease.release(force: true)
        }
        #expect(try String(contentsOf: other, encoding: .utf8) == "unchanged")
    }

    @Test func recycledPID() throws {
        let home = try TestHome()
        let lease = home.lease()
        try FileManager.default.createDirectory(at: lease.directory, withIntermediateDirectories: false)
        try Data("{\"pid\":\(getpid()),\"birth\":0,\"acquired_at\":12345}".utf8).write(to: lease.record)
        #expect(try lease.status() == nil)
        #expect(throws: Failure.self) { try home.lease(-1).acquire(wait: 0) }
    }

    @Test func competitionAndDeadOwner() throws {
        let home = try TestHome()
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["30"]
        try child.run()
        defer {
            if child.isRunning {
                child.terminate()
                child.waitUntilExit()
            }
        }
        let other = home.lease(child.processIdentifier)
        try other.acquire(wait: 0)
        #expect(throws: Failure.self) { try home.lease().acquire(wait: 0) }
        child.terminate()
        child.waitUntilExit()
        #expect(try home.lease().acquire(wait: 0))
        try home.lease().release()
    }

    @Test func sharedRecord() throws {
        let home = try TestHome()
        let lease = home.lease()
        try FileManager.default.createDirectory(at: lease.directory, withIntermediateDirectories: false)
        let previous = "{\"pid\":\(getpid()),\"acquired_at\":12345}"
        try Data(previous.utf8).write(to: lease.record)
        #expect(try lease.acquire(wait: 0) == false)
        #expect(try lease.status()?.acquiredAt == 12345)
        try lease.release()
        try lease.release()
    }

    @Test func concurrentAcquisition() async throws {
        let home = try TestHome()
        let first = home.lease()
        let second = home.lease(getppid())
        let total = await withTaskGroup(of: Int.self) { group in
            for owner in [first, second] {
                group.addTask { (try? owner.acquire(wait: 0)) == true ? 1 : 0 }
            }
            var winners = 0
            for await count in group { winners += count }
            return winners
        }
        #expect(total == 1)
        #expect(try first.status() != nil)
    }
}
