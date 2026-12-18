import Core
import Foundation
import Testing
@testable import XCTower

struct PrivateLogTests {
    let home: TestHome
    let state: URL
    let logs: URL

    init() throws {
        home = try TestHome()
        state = home.url.appendingPathComponent(".xctower")
        logs = state.appendingPathComponent("logs")
    }

    @Test func concurrentClientsShareTheFirstLog() async throws {
        let directory = state
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<24 {
                group.addTask {
                    let file = try PrivateLog.shim.open(in: directory)
                    try file.write(contentsOf: Data("entry\n".utf8))
                    try file.close()
                }
            }
            try await group.waitForAll()
        }
        let contents = try String(contentsOf: logs.appendingPathComponent("shim.log"), encoding: .utf8)
        #expect(contents == String(repeating: "entry\n", count: 24))
    }

    @Test func createsAndTightensPrivateLogsWithoutTruncating() throws {
        try PrivateLog.approver.open(in: state).close()
        for kind in [PrivateLog.approver, .shim] {
            let path = logs.appendingPathComponent(kind.rawValue + ".log")
            let first = try kind.open(in: state)
            try first.write(contentsOf: Data("first".utf8))
            try first.close()
            #expect(chmod(path.path, 0o644) == 0)
            #expect(chmod(logs.path, 0o755) == 0)
            #expect(chmod(state.path, 0o755) == 0)

            let second = try kind.open(in: state)
            try second.write(contentsOf: Data(" second".utf8))
            try second.close()
            #expect(try String(contentsOf: path, encoding: .utf8) == "first second")
            for (url, expected) in [(state, 0o700), (logs, 0o700), (path, 0o600)] {
                let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
                #expect(mode == expected)
            }
        }
    }

    @Test func refusesLinksAtEachComponentAndNonRegularFiles() throws {
        let files = FileManager.default
        let target = home.url.appendingPathComponent("outside")
        try files.createDirectory(at: target, withIntermediateDirectories: false)
        for url in [state, logs] {
            try files.createSymbolicLink(at: url, withDestinationURL: target)
            #expect(throws: (any Error).self) { try PrivateLog.shim.open(in: state) }
            try files.removeItem(at: url)
            try files.createDirectory(at: url, withIntermediateDirectories: false)
        }
        #expect(try files.contentsOfDirectory(atPath: target.path).isEmpty)
        let original = target.appendingPathComponent("keep")
        try Data("untouched".utf8).write(to: original)
        #expect(chmod(original.path, 0o644) == 0)
        for kind in [PrivateLog.shim, .approver] {
            let path = logs.appendingPathComponent(kind.rawValue + ".log")
            try files.createSymbolicLink(at: path, withDestinationURL: original)
            #expect(throws: (any Error).self) { try kind.open(in: state) }
            try files.removeItem(at: path)
            try files.linkItem(at: original, to: path)
            #expect(throws: (any Error).self) { try kind.open(in: state) }
            try files.removeItem(at: path)
            #expect(mkfifo(path.path, 0o600) == 0)
            #expect(throws: (any Error).self) { try kind.open(in: state) }
        }
        #expect(try String(contentsOf: original, encoding: .utf8) == "untouched")
        #expect(try files.attributesOfItem(atPath: original.path)[.posixPermissions] as? Int == 0o644)
    }

    @Test @MainActor
    func aHandshakeCannotWriteUntrustedTextOrFollowAReplacementLink() throws {
        let log = try PrivateLog.shim.open(in: state)
        let shim = Shim(directory: state, lease: home.lease(), requiresLease: false, log: log)
        let path = logs.appendingPathComponent("shim.log")
        let saved = logs.appendingPathComponent("original")
        let outside = home.url.appendingPathComponent("keep")
        try Data().write(to: outside)
        try FileManager.default.moveItem(at: path, to: saved)
        try FileManager.default.createSymbolicLink(at: path, withDestinationURL: outside)
        shim.handleBridgeLine(#"{"id":1,"error":{"message":"secret /Users/name/App\\nforged line"}}"#, myGen: 0)
        let contents = try String(contentsOf: saved, encoding: .utf8)
        #expect(contents.contains("Xcode initialization failed."))
        #expect(contents.contains("secret") == false)
        #expect(contents.contains("/Users") == false)
        #expect(contents.contains("forged") == false)
        #expect(try Data(contentsOf: outside).isEmpty)
    }
}
