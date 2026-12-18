import Dispatch

/// Dispatch time excludes sleep. An idle observer has no deadline.
enum ScanWatchdog {
    static func monitor<T>(
        after interval: DispatchTimeInterval = .seconds(90),
        onStall: @escaping @Sendable () -> Void,
        perform: () throws -> T
    ) rethrows -> T {
        let deadline = DispatchSource.makeTimerSource(queue: .global())
        deadline.schedule(deadline: .now() + interval)
        deadline.setEventHandler(handler: onStall)
        deadline.activate()
        defer { deadline.cancel() }
        return try perform()
    }
}
