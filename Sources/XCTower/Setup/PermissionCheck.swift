import Core
import Foundation

/// A Continue key is valid only after a ready response and a second fresh check.
/// Requests run sequentially. Leaving the page destroys this state.
struct PermissionCheck {
    private let deadline: ContinuousClock.Instant
    private var next: ContinuousClock.Instant
    private(set) var ready = false

    init(now: ContinuousClock.Instant = .now) {
        deadline = now + .seconds(300)
        next = now
    }

    mutating func update(
        home: URL,
        now: ContinuousClock.Instant = .now,
        continuing: Bool = false,
        probe: () throws -> ApprovalStatus
    ) throws -> Bool {
        if continuing && ready == false { return false }
        if continuing == false {
            guard ready == false else { return false }
            guard now < deadline else {
                throw Failure("Still waiting for Accessibility. Grant access, run xctower attach-approver and rerun setup.")
            }
            guard now >= next else { return false }
        }
        let status = try probe()
        ready = status == .ready
        if ready { return continuing }
        guard status == .access else { throw Failure(status.guidance(home: home)) }
        next = max(.now, now) + .seconds(1)
        return false
    }
}
