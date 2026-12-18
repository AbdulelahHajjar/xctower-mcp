import Core
import Foundation
import Testing
@testable import XCTower

struct ApprovalInstallationTests {
    @Test @MainActor
    func unavailableXPCPeerReportsFailureWithoutCrashing() async throws {
        let client = ApprovalConnection(
            connection: NSXPCConnection(machServiceName: "io.github.sevenbitstools.xctower.test.\(UUID())"),
            path: "/missing",
            requirement: #"identifier "io.github.sevenbitstools.xctower.approver""#
        )
        defer { client.close() }
        let response = await withCheckedContinuation { continuation in
            client.prepare(nil) { continuation.resume(returning: $0) }
        }
        #expect(response == .unavailable)
    }

    @Test func trustFollowsOnlyTheEnrolledHomebrewLink() throws {
        let home = try TestHome()
        let files = FileManager.default
        let root = try #require(ApprovalInstallation.canonical(home.url.path))
        let opt = root.appendingPathComponent("opt/xctower")
        let rack = root.appendingPathComponent("Cellar/xctower")
        let install = ApprovalInstallation(entry: opt.path + "/bin/xctower", cellar: rack.path, signer: "")
        try files.createDirectory(at: opt.deletingLastPathComponent(), withIntermediateDirectories: true)
        for version in ["one", "two", "../xctower-other/three"] {
            let keg = rack.appendingPathComponent(version)
            let bin = keg.appendingPathComponent("bin")
            try files.createDirectory(at: bin, withIntermediateDirectories: true)
            let file = bin.appendingPathComponent("xctower")
            try Data("cli".utf8).write(to: file)
            try files.createSymbolicLink(at: opt, withDestinationURL: keg)
            if version == "one" || version == "two" {
                #expect(install.target() == file.path)
                #expect(install.clientRule(pid: getpid()) == nil)
                try files.setAttributes([.posixPermissions: 0o777], ofItemAtPath: file.path)
                #expect(install.target() == nil)
            } else {
                #expect(install.target() == nil)
            }
            try files.removeItem(at: opt)
            #expect(install.target() == nil)
        }
    }

    @Test func onlyTheMatchingLiveAttemptRetiresItsPress() throws {
        let home = try TestHome()
        let record = home.url.appendingPathComponent("pending-press.json")
        let lock = home.url.appendingPathComponent("trust.lock")
        let owner = ApprovalOwner(xcode: getpid(), requester: getpid())
        let other = ApprovalOwner(xcode: getpid(), requester: getpid())
        let data = try JSONSerialization.data(withJSONObject: [
            "xcode": Int64(owner.xcode),
            "requester": Int64(owner.requester),
            "attempt": owner.attempt
        ])
        try data.write(to: record)
        let fd = open(lock.path, O_CREAT | O_RDWR, 0o600)
        try #require(fd >= 0)
        defer { close(fd) }
        try #require(owner.write(to: fd))
        #expect(try owner.finishPress(in: home.url) == false)
        try #require(flock(fd, LOCK_EX | LOCK_NB) == 0)
        #expect(other.isActive(in: home.url) == false)
        #expect(try other.finishPress(in: home.url) == false)
        #expect(try owner.finishPress(in: home.url))
        #expect(try owner.finishPress(in: home.url) == false)
    }

    @Test func rejectUnsafeSignerAndMalformedSettings() throws {
        let home = try TestHome()
        let file = home.url.appendingPathComponent("config.json")
        for signer in ["", "-", "local:-", "local:abc", #"a" or true"#] {
            let install = ApprovalInstallation(entry: "/test", cellar: nil, signer: signer)
            #expect(install.helperRule == nil)
        }
        try Data(#"{"trustedPaths":[],"approval":false}"#.utf8).write(to: file)
        #expect(throws: DecodingError.self) { try ApprovalInstallation.load(in: home.url) }
    }
}
