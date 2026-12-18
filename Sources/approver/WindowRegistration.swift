import ApplicationServices

/// All subscriptions and the one possible retry share a single monotonic deadline.
struct WindowRegistration {
    static let retryDelay: Duration = .milliseconds(250)
    private let deadline: ContinuousClock.Instant
    private(set) var isRetry = false

    init(now: ContinuousClock.Instant = .now) {
        deadline = now + .seconds(10)
    }

    func timeout(at now: ContinuousClock.Instant = .now) throws -> Float {
        let remaining = now.duration(to: deadline)
        // AX interprets zero as a request to restore the process default.
        guard remaining >= .milliseconds(1) else {
            throw XcodeLook.Error("Xcode observer registration exhausted its 10-second budget.")
        }
        let allowance = isRetry ? remaining : min(remaining, .seconds(5))
        return Float(allowance / .seconds(1))
    }

    func retry(after status: AXError, at now: ContinuousClock.Instant = .now) -> Self? {
        guard isRetry == false, status == .cannotComplete,
              now + Self.retryDelay + .milliseconds(1) <= deadline else { return nil }
        var next = self
        next.isRetry = true
        return next
    }
}
