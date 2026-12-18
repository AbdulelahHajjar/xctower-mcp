import ApplicationServices
import Testing
@testable import Approver

struct SnapshotTests {
    @Test func diagnosticsOnlyDescribeWindowCounts() {
        #expect(XcodeLook.summary(accessible: 0, visible: 3) == "Xcode windows · Accessibility 0 · On screen 3")
    }

    @Test func aVanishingWindowGetsOneFreshSnapshotWithoutAnotherEvent() throws {
        var reads = 0
        let result = try XcodeLook.snapshot {
            reads += 1
            if reads == 1 { throw XcodeLook.Error("Stale", status: .invalidUIElement) }
            return ["current"]
        }
        #expect(result == ["current"])
        #expect(reads == 2)
    }

    @Test func onlyTransientReadsCanRepeatAndOnlyOnce() {
        for status: AXError in [.invalidUIElement, .cannotComplete, .apiDisabled, .failure] {
            var reads = 0
            #expect(throws: XcodeLook.Error.self) {
                try XcodeLook.snapshot { () -> Void in
                    reads += 1
                    throw XcodeLook.Error("Read failed", status: status)
                }
            }
            #expect(reads == (status == .invalidUIElement || status == .cannotComplete ? 2 : 1))
        }
    }
}
