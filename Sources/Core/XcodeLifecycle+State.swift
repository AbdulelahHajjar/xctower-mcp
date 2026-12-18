import Darwin

package extension XcodeLifecycle {
    enum State: Equatable {
        case closed
        case launching(pid_t)
        case ready(pid_t, generation: UInt64)
        case ambiguous([pid_t])
    }
}
