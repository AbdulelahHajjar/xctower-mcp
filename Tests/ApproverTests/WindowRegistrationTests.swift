import ApplicationServices
import Testing
@testable import Approver

struct WindowRegistrationTests {
    @Test func coldStartSharesTimeAcrossCallsAndRetry() throws {
        let start = ContinuousClock.now
        let first = WindowRegistration(now: start)
        #expect(try first.timeout(at: start) == 5)
        let timeout = start + .seconds(5)
        let retry = try #require(first.retry(after: .cannotComplete, at: timeout))
        #expect(try retry.timeout(at: timeout + WindowRegistration.retryDelay) == 4.75)
        #expect(try retry.timeout(at: start + .seconds(9)) == 1)
        #expect(retry.retry(after: .cannotComplete, at: start + .seconds(6)) == nil)
        #expect(throws: XcodeLook.Error.self) { try retry.timeout(at: start + .seconds(10)) }
    }

    @Test func aFastFailureLeavesTheRemainingBudgetForTheRetry() throws {
        let start = ContinuousClock.now
        let first = WindowRegistration(now: start)
        let retry = try #require(first.retry(after: .cannotComplete, at: start))
        #expect(try retry.timeout(at: start + WindowRegistration.retryDelay) == 9.75)
    }

    @Test func lateFailureCannotExtendTheDeadline() throws {
        let start = ContinuousClock.now
        let registration = WindowRegistration(now: start)
        let late = start + .milliseconds(9_750)
        #expect(try registration.timeout(at: late) == 0.25)
        #expect(registration.retry(after: .cannotComplete, at: late) == nil)
        #expect(throws: XcodeLook.Error.self) { try registration.timeout(at: start + .seconds(11)) }
    }

    @Test func onlyTransientMessagingFailureQualifies() {
        let registration = WindowRegistration()
        let errors: [AXError] = [
            .success, .apiDisabled, .illegalArgument, .invalidUIElement, .invalidUIElementObserver,
            .notificationUnsupported, .notificationAlreadyRegistered, .failure
        ]
        for error in errors {
            #expect(registration.retry(after: error) == nil)
        }
    }
}
