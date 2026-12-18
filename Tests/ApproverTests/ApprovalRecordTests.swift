import ApplicationServices
import Foundation
import Core
import Testing
@testable import Approver

struct ApprovalRecordTests {
    @Test func anUncertainPressCannotRepeatAfterHelperRestart() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        var presses = 0
        let original = ApprovalRecord(xcode: getppid(), requester: getpid())
        let result = try original.perform(at: file) {
            presses += 1
            return .cannotComplete
        }
        #expect(result == .cannotComplete)
        let restarted = ApprovalRecord(xcode: getppid(), requester: getpid())
        #expect(throws: XcodeLook.Error.self) {
            try restarted.perform(at: file) {
                presses += 1
                return .success
            }
        }
        #expect(presses == 1)
    }

    @Test func acceptedPressIsStillProtectedUntilDiscovery() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let request = ApprovalRecord(xcode: getppid(), requester: getpid())
        _ = try request.perform(at: file) { .success }
        #expect(throws: XcodeLook.Error.self) {
            try request.perform(at: file) { .success }
        }
    }

    @Test func aDeadRequesterDoesNotBlockANewApproval() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let old = ApprovalRecord(xcode: getppid(), requester: .max)
        try JSONEncoder().encode(old).write(to: file, options: .withoutOverwriting)
        let fresh = ApprovalRecord(xcode: getppid(), requester: getpid())
        let result = try fresh.perform(at: file) { .success }
        #expect(result == .success)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(FileManager.default.fileExists(atPath: file.path))
    }
}
