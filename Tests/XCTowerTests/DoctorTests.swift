import AppKit
import Core
import Testing
@testable import XCTower

@MainActor
struct DoctorTests {
    @Test func prerequisitesStopBeforeSettings() throws {
        let home = try TestHome()
        var lines: [String] = []
        var revision = ApprovalInstallation.revision + 1
        var discoveries = 0
        let installer = Installer(
            home: home.url,
            service: { _ in
                Issue.record("Queried the approval service before prerequisites passed")
                return nil
            },
            verify: { _, _ in },
            revision: { _ in revision },
            report: { lines.append($0) }
        )
        var doctor = Doctor(installer: installer)
        doctor.locate = { _ in ApprovalInstallation(entry: "/test/bin/xctower", cellar: nil, signer: "") }
        doctor.xcode.runningPIDs = { [] }
        doctor.xcode.installedApps = {
            discoveries += 1
            return []
        }

        #expect(doctor.run() == false)
        #expect(discoveries == 0)
        #expect(lines.count == 2)
        #expect(lines.first?.contains("! Installation · The helper payload and CLI do not match. Run swift setup.swift") == true)
        #expect(lines.last?.contains("Settings skipped") == true)

        lines.removeAll()
        revision = ApprovalInstallation.revision
        #expect(doctor.run() == false)
        #expect(discoveries == 1)
        #expect(lines.count == 3)
        #expect(lines.contains("! Xcode · Couldn’t find Xcode. Open it once or install Xcode 26.3 or later."))
        #expect(lines.last?.contains("Settings skipped") == true)
        #expect(try FileManager.default.contentsOfDirectory(atPath: home.url.path).isEmpty)
    }

    @Test func onlyTheRunningCopyCanSatisfyDoctor() throws {
        var check = XcodePrerequisite(runningPIDs: { [getpid()] })
        check.installedApps = {
            Issue.record("Looked for another copy while Xcode was running")
            return []
        }
        #expect(failure(check).contains("trusted copy from Apple"))
        check.runningBridge = { _ in nil }
        #expect(failure(check).contains("Open full Xcode 26.3"))
        check.runningBridge = { _ in "/usr/bin/true" }
        #expect(try check.inspect() == "Running copy has mcpbridge")
        check.runningPIDs = { [1, 2] }
        #expect(failure(check).contains("Multiple copies of Xcode"))
    }

    @Test func closedXcodeRequiresAnAppleCopyWithABridge() throws {
        let home = try TestHome()
        let stale = home.url.appendingPathComponent("Moved.app")
        let other = home.url.appendingPathComponent("Xcode.app")
        let beta = home.url.appendingPathComponent("Renamed Beta.app")
        let old = home.url.appendingPathComponent("Older.app")
        let bridge = beta.appendingPathComponent("Contents/Developer/usr/bin/mcpbridge")
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: bridge, withIntermediateDirectories: true)
        var check = XcodePrerequisite(runningPIDs: { [] }, installedApps: { [stale] })
        #expect(failure(check).contains("Open it once"))
        check.installedApps = { [stale, other] }
        #expect(failure(check).contains("verify Xcode’s identity"))
        var visits: [String] = []
        check.installedApps = { [stale, other, old, old, beta] }
        check.isAppleXcode = { url in
            visits.append(url.lastPathComponent)
            return url.lastPathComponent != "Xcode.app"
        }
        #expect(failure(check).contains("mcpbridge"))
        #expect(visits == ["Xcode.app", "Older.app", "Renamed Beta.app"])
        try FileManager.default.removeItem(at: bridge)
        try Data("fixture".utf8).write(to: bridge)
        for mode in [0o600, 0o100] {
            try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: bridge.path)
            #expect(failure(check).contains("mcpbridge"))
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: bridge.path)
        #expect(try check.inspect().contains("Xcode is closed"))
    }

    @Test func changedProcessesInvalidateBothSuccessAndFailure() {
        let changes: [([pid_t], [pid_t])] = [([], [1]), ([1], []), ([1], [2])]
        for (before, after) in changes {
            var current = before
            var check = XcodePrerequisite(runningPIDs: { current })
            check.installedApps = {
                current = after
                return []
            }
            check.runningBridge = { _ in
                current = after
                return "/usr/bin/true"
            }
            #expect(failure(check).contains("Xcode changed during the check"))
        }
    }

    @Test(.enabled(if: XcodeMCP.runningXcodePIDs().count == 1, "Requires one running Xcode"))
    func installedLookupRecognizesTheSameBundleAsTheShim() throws {
        let pid = try #require(XcodeMCP.runningXcodePIDs().first)
        let bridge = try #require(XcodeMCP.bridgePath(forXcodePID: pid))
        let app = try #require(NSRunningApplication(processIdentifier: pid)?.bundleURL)
        let closed = XcodePrerequisite(runningPIDs: { [] }, installedApps: { [app] })
        #expect(try closed.inspect().contains("Xcode is closed"))
        #expect(bridge == app.appendingPathComponent("Contents/Developer/usr/bin/mcpbridge").path)
    }
}

// MARK: - Private

private extension DoctorTests {
    func failure(_ check: XcodePrerequisite) -> String {
        do {
            let message = try check.inspect()
            Issue.record("Unexpected success: \(message)")
            return ""
        } catch {
            return error.localizedDescription
        }
    }
}
