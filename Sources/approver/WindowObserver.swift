import ApplicationServices
import Foundation

@MainActor
final class WindowObserver {
    private let observer: AXObserver
    private let receive: (String) -> Void
    private var scheduled = false

    init(pid: pid_t, registration: WindowRegistration, receive: @escaping (String) -> Void) throws {
        var created: AXObserver?
        let result = AXObserverCreate(
            pid,
            { _, _, name, context in
                // Registration and removal both run on the main run loop. The context is
                // borrowed only during this callback. Queued work never retains the observer.
                guard let context else { return }
                let owner = Unmanaged<WindowObserver>.fromOpaque(context).takeUnretainedValue()
                let event = name as String
                DispatchQueue.main.async { [weak owner] in owner?.schedule(event) }
            },
            &created
        )
        guard result == .success, let created else {
            throw XcodeLook.Error("Cannot create Xcode observer (AX \(result.rawValue)).")
        }
        observer = created
        self.receive = receive
        // Only this reference gets the registration timeout. Inspections use a separate element.
        let app = AXUIElementCreateApplication(pid)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let required = [kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification]
        let diagnostics = [kAXMainWindowChangedNotification, kAXSheetCreatedNotification, kAXUIElementDestroyedNotification]
        for name in required + (Approver.debug ? diagnostics : []) {
            let necessary = required.contains(name)
            do {
                try Self.configure(app, for: registration)
            } catch {
                if necessary { throw error }
                Approver.log("Skipping remaining diagnostic subscriptions. \(error.localizedDescription)")
                break
            }
            let started = ProcessInfo.processInfo.systemUptime
            let status = AXObserverAddNotification(observer, app, name as CFString, context)
            if Approver.debug || status != .success {
                let elapsed = ProcessInfo.processInfo.systemUptime - started
                Approver.log("Subscribe \(name) AX=\(status.rawValue) elapsed=\(Int((elapsed * 1_000).rounded()))ms")
            }
            if necessary && status != .success { throw Error(name: name, status: status) }
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    isolated deinit {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    static func configure(
        _ app: AXUIElement,
        for registration: WindowRegistration,
        setTimeout: (AXUIElement, Float) -> AXError = AXUIElementSetMessagingTimeout
    ) throws {
        let result = try setTimeout(app, registration.timeout())
        guard result == .success else {
            throw XcodeLook.Error("Cannot set Xcode observer timeout (AX \(result.rawValue)).")
        }
    }
}

// MARK: - Private

private extension WindowObserver {
    func schedule(_ event: String) {
        if Approver.debug { Approver.log("Received \(event)") }
        guard event == kAXWindowCreatedNotification || event == kAXFocusedWindowChangedNotification else { return }
        guard scheduled == false else { return }
        scheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            scheduled = false
            receive(event)
        }
    }
}
