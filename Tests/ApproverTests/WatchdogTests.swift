import Dispatch
import Testing
@testable import Approver

struct WatchdogTests {
    @Test @MainActor
    func oneDiagnosticWhileMainActorIsBlocked() {
        let detected = DispatchSemaphore(value: 0)
        ScanWatchdog.monitor(
            after: .milliseconds(10),
            onStall: { detected.signal() }
        ) {
            #expect(detected.wait(timeout: .now() + 3) == .success)
            #expect(detected.wait(timeout: .now() + .milliseconds(50)) == .timedOut)
        }
    }

    @Test func noDiagnosticAfterReturning() {
        let detected = DispatchSemaphore(value: 0)
        ScanWatchdog.monitor(
            after: .milliseconds(20),
            onStall: { detected.signal() },
            perform: {}
        )
        #expect(detected.wait(timeout: .now() + .milliseconds(80)) == .timedOut)
    }
}
