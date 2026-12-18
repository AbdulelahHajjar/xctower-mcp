import Foundation
import Testing
@testable import XCTower

final class ConnectionTests {
    @Test func twoServersUnderOneParent() throws {
        let home = try TestHome()
        let directory = home.url.appendingPathComponent(".xctower")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data().write(to: directory.appendingPathComponent("lease-required"))
        let products = Bundle(for: ConnectionTests.self).bundleURL.deletingLastPathComponent()
        let executable = products.appendingPathComponent("xctower")
        let leaseFolder = home.url.appendingPathComponent(".local/state/agent-lease")
        // Hold the real trust mutex in the temporary home so neither child connects to desktop Xcode.
        try withFileLock(directory.appendingPathComponent("trust.lock")) {
            let first = try Server(executable, home.url)
            let second = try Server(executable, home.url)
            defer { first.finish(); second.finish() }
            let a = first.process.processIdentifier
            let b = second.process.processIdentifier
            #expect(a != b)
            let initialize = #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}"#
            #expect(try first.call(initialize).contains("--pid \(a)"))
            #expect(try second.call(initialize).contains("--pid \(b)"))
            let owner = Lease(directory: leaseFolder, pid: a)
            try owner.acquire(wait: 0)
            let call = #"{"jsonrpc":"2.0","id":"project","method":"tools/call","params":{"name":"BuildProject"}}"#
            #expect(try second.call(call).contains(#""state":"lease""#))
            #expect(try first.call(call).contains(#""state":"lease""#) == false)
            first.finish()
            #expect(try owner.status() == nil)
            let next = Lease(directory: leaseFolder, pid: b)
            #expect(try next.acquire(wait: 0))
            #expect(try second.call(call.replacingOccurrences(of: "project", with: "again")).contains(#""state":"lease""#) == false)
        }
    }

    @Test func concurrentCommandsGrantOneTurn() throws {
        let home = try TestHome()
        let products = Bundle(for: ConnectionTests.self).bundleURL.deletingLastPathComponent()
        let executable = products.appendingPathComponent("xctower")
        let folder = home.url.appendingPathComponent(".local/state/agent-lease")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let contenders = [getpid(), getppid()].map { pid in
            let task = Process()
            task.executableURL = executable
            task.arguments = ["hold", "--pid", String(pid)]
            task.environment = ["HOME": home.url.path, "CFFIXED_USER_HOME": home.url.path]
            task.standardOutput = FileHandle.nullDevice
            task.standardError = FileHandle.nullDevice
            return task
        }
        try withFileLock(folder.appendingPathComponent("lock")) {
            for task in contenders { try task.run() }
        }
        for task in contenders { task.waitUntilExit() }
        #expect(contenders.map(\.terminationStatus).sorted() == [0, 1])
        let winner = try #require(contenders.first(where: { $0.terminationStatus == 0 }))
        let owner = try #require(try Lease(directory: folder, pid: getpid()).status())
        #expect(winner.arguments?.last == String(owner.pid))
    }

    private final class Server {
        let process = Process()
        let input = Pipe()
        let output = Pipe()
        let stopped = DispatchSemaphore(value: 0)

        init(_ executable: URL, _ home: URL) throws {
            process.executableURL = executable
            process.arguments = ["serve"]
            process.environment = ["HOME": home.path, "CFFIXED_USER_HOME": home.path]
            guard fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) == 0 else {
                throw Failure("Cannot configure the test server pipe.")
            }
            process.standardInput = input
            process.standardOutput = output
            process.terminationHandler = { [stopped] _ in stopped.signal() }
            try process.run()
        }

        func call(_ message: String) throws -> String {
            try input.fileHandleForWriting.write(contentsOf: Data((message + "\n").utf8))
            let reader = output.fileHandleForReading
            var descriptor = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
            guard poll(&descriptor, 1, 5000) > 0 else { throw Failure("The stdio server did not reply.") }
            let data = reader.availableData
            guard data.last == 10 else { throw Failure("Incomplete MCP response") }
            return String(decoding: data, as: UTF8.self)
        }

        func finish() {
            guard process.isRunning else { return }
            try? input.fileHandleForWriting.close()
            if stopped.wait(timeout: .now() + 3) == .timedOut {
                Issue.record("Server did not exit after stdin closed")
                process.terminate()
            }
            process.waitUntilExit()
        }
    }
}
