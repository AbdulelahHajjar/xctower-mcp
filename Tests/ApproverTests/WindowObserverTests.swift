import ApplicationServices
import Testing
@testable import Approver

@MainActor
struct WindowObserverTests {
    @Test func onlyTheRegistrationElementGetsFiveSeconds() throws {
        let pid = getpid()
        let target = AXUIElementCreateApplication(pid)
        var configured = [AXUIElement]()
        try WindowObserver.configure(target, for: WindowRegistration()) { element, seconds in
            configured.append(element)
            #expect(seconds == 5)
            return AXUIElementSetMessagingTimeout(element, seconds)
        }

        #expect(configured.count == 1)
        #expect(configured.first === target)
    }

    @Test func rejectedTimeoutStopsRegistration() {
        let target = AXUIElementCreateApplication(getpid())
        #expect(throws: XcodeLook.Error.self) {
            try WindowObserver.configure(target, for: WindowRegistration()) { _, _ in .illegalArgument }
        }
    }

    @Test func expiredBudgetNeverRestoresTheDefaultTimeout() {
        let target = AXUIElementCreateApplication(getpid())
        let expired = WindowRegistration(now: .now - .seconds(11))
        #expect(throws: XcodeLook.Error.self) {
            try WindowObserver.configure(target, for: expired) { _, _ in
                Issue.record("An expired registration must stop before sending another AX request.")
                return .success
            }
        }
    }
}
