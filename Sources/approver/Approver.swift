@preconcurrency import ApplicationServices
import Core
import Foundation

@MainActor
package final class Approver {
    package static let revision = ApprovalInstallation.revision
    private var peer: ApprovalPeer?
    private var owner: ApprovalOwner?
    private var waiting: ((ApprovalStatus) -> Void)?
    static let debug = ProcessInfo.processInfo.environment["XCTOWER_DEBUG"] != nil
    private var observer: WindowObserver?
    private var pendingRetry: Task<Void, Never>?
    private var session = ApprovalSession()
    private var target: pid_t?
    private var lastAccess: Bool?
    private var lastBlocked: String?

    isolated deinit {
        pendingRetry?.cancel()
    }

    package static func run(dumpWindows: Bool) throws {
        if dumpWindows {
            try setTimeout()
            try dump()
            return
        }
        log("xctower-approver starting")
        let approver = Approver()
        if approver.enrolled && approver.checkAccess() == false {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
        let delegate = ApprovalListener(approver: approver)
        let listener = NSXPCListener(machServiceName: ApprovalInstallation.label)
        listener.delegate = delegate
        listener.resume()
        let lifecycle = XcodeLifecycle { event in approver.receive(event) }
        lifecycle.start()
        withExtendedLifetime((lifecycle, listener, delegate)) { CFRunLoopRun() }
        throw XcodeLook.Error("Approval event processing stopped.")
    }

    func disconnect(_ sender: ApprovalPeer) {
        guard sender === peer else { return }
        waiting?(.unavailable)
        waiting = nil
        peer = nil
        owner = nil
    }

    func prepare(
        _ sender: ApprovalPeer,
        xcode: pid_t,
        attempt: Int64,
        reply: @escaping (ApprovalStatus) -> Void
    ) {
        guard sender.isConnected else { return reply(.unavailable) }
        guard checkAccess() else { return reply(.access) }
        if xcode == 0 && attempt == 0 { return reply(.ready) }
        let request = ApprovalOwner(xcode: xcode, requester: sender.pid, attempt: attempt)
        let directory = URL(fileURLWithPath: XcodeMCP.stateDir)
        guard request.isActive(in: directory),
              let install = try? ApprovalInstallation.load(in: directory),
              install.clientRule(pid: sender.pid) != nil,
              XcodeMCP.loadTrustedPaths().contains(install.entry) else { return reply(.untrusted) }
        guard XcodeMCP.runningXcodePIDs() == [xcode], XcodeMCP.isXcode(xcode) else {
            return reply(.observing)
        }
        waiting?(.unavailable)
        peer = sender
        owner = request
        waiting = reply
        // The CLI may receive the launch notification first. Its bounded XPC
        // request stays pending until this process observes the same launch.
        guard target == xcode else { return }
        refresh("connection")
        respondIfReady()
    }
}

// MARK: - Private

private extension Approver {
    static func setTimeout() throws {
        let result = AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 2)
        guard result == .success else {
            throw XcodeLook.Error("Cannot set Accessibility timeout (AX \(result.rawValue)).")
        }
    }

    var enrolled: Bool {
        let directory = URL(fileURLWithPath: XcodeMCP.stateDir)
        guard let install = try? ApprovalInstallation.load(in: directory) else { return false }
        return install.target() != nil
    }

    func respondIfReady() {
        guard pendingRetry == nil, let waiting else { return }
        self.waiting = nil
        guard lastAccess == true else { return waiting(.access) }
        waiting(observer != nil && target == owner?.xcode ? .ready : .observing)
    }

    func receive(_ event: XcodeLifecycle.Event) {
        switch event {
        case .changed(let state):
            detach()
            session.observe(state)
            target = nil
            lastBlocked = nil
            switch state {
            case .ready(let pid, _):
                target = pid
                attach()
                respondIfReady()
            case .ambiguous(let pids):
                respondIfReady()
                blocked("Multiple Xcode instances \(pids). Cannot select an approval target.")
            case .closed:
                respondIfReady()
            case .launching:
                break
            }
        case .activated, .woke:
            refresh("activation or wake")
        }
    }

    func refresh(_ event: String) {
        if observer == nil {
            attach()
        } else {
            inspect(event)
        }
    }

    func checkAccess() -> Bool {
        let access = AXIsProcessTrusted()
        if lastAccess != access {
            lastAccess = access
            if access {
                Self.log("Accessibility granted")
            } else {
                Self.log(
                    "Accessibility NOT granted. Enable xctower-approver in System Settings → Privacy & Security → Accessibility. " +
                    "If it is already enabled after a signing change, remove the old entry and add the installed helper again."
                )
            }
        }
        if access == false { detach() }
        return access
    }

    func detach() {
        pendingRetry?.cancel()
        pendingRetry = nil
        observer = nil
    }

    func attach(_ registration: WindowRegistration = WindowRegistration()) {
        guard enrolled, checkAccess(), observer == nil, pendingRetry == nil, let pid = target else { return }
        guard XcodeMCP.runningXcodePIDs() == [pid], XcodeMCP.isXcode(pid) else {
            blocked("Cannot verify Xcode pid \(pid).")
            return
        }
        do {
            if registration.isRetry { Self.log("Retrying observer registration for Xcode pid \(pid).") }
            try Self.setTimeout()
            observer = try ScanWatchdog.monitor(
                onStall: { Self.log("Accessibility registration stalled for Xcode pid \(pid).") }
            ) {
                try WindowObserver(pid: pid, registration: registration) { [weak self] event in self?.inspect(event) }
            }
            lastBlocked = nil
            Self.log("Observing Xcode pid \(pid)")
            inspect("initial snapshot")
        } catch {
            if let failure = error as? WindowObserver.Error,
               let retry = registration.retry(after: failure.status), checkAccess() {
                Self.log("\(failure.localizedDescription) Scheduling one retry for Xcode pid \(pid).")
                scheduleRetry(retry)
                return
            }
            blocked(error.localizedDescription)
            _ = checkAccess()
        }
    }

    func scheduleRetry(_ registration: WindowRegistration) {
        pendingRetry = Task { [weak self] in
            do {
                try await Task.sleep(for: WindowRegistration.retryDelay)
            } catch is CancellationError {
                return
            } catch {
                self?.pendingRetry = nil
                self?.blocked(error.localizedDescription)
                return
            }
            guard let self, Task.isCancelled == false else { return }
            pendingRetry = nil
            defer { respondIfReady() }
            attach(registration)
        }
    }

    func inspect(_ event: String) {
        guard enrolled else {
            detach()
            return
        }
        guard let pid = target, observer != nil, checkAccess() else { return }
        do {
            let result = try ScanWatchdog.monitor(
                onStall: { Self.log("Accessibility inspection stalled for Xcode pid \(pid). Check the trust dialog.") }
            ) {
                let (look, dialogs) = try XcodeLook.snapshot {
                    let look = try XcodeLook(pid: pid)
                    guard look.blind == false else {
                        throw XcodeLook.Error("Accessibility listed no Xcode windows but \(look.onScreen.count) are visible.")
                    }
                    return (look, try look.windows.compactMap(ApprovalDialog.read))
                }
                if Self.debug {
                    Self.log("\(event) windows=\(look.windows.count) dialogs=\(dialogs.count)")
                    for dialog in dialogs {
                        let pid = dialog.requestPID
                        let paths = dialog.texts.flatMap { $0.split(whereSeparator: \.isNewline) }
                            .filter { $0.hasPrefix(XcodeMCP.pathLinePrefix) }.count
                        Self.log("Candidate pid=\(pid ?? 0) paths=\(paths) buttons=\(dialog.buttons.count)")
                    }
                }
                guard dialogs.isEmpty == false else { return ScanResult.noDialog }
                guard checkAccess(), XcodeMCP.runningXcodePIDs() == [pid], XcodeMCP.isXcode(pid) else {
                    return .blocked("Cannot confirm Xcode identity and access before approval.")
                }
                let directory = URL(fileURLWithPath: XcodeMCP.stateDir)
                guard let install = try ApprovalInstallation.load(in: directory),
                      let targetPath = install.target() else {
                    return .blocked("Cannot verify the enrolled installation.")
                }
                let paths = XcodeMCP.loadTrustedPaths()
                let trusted = paths.map { $0 == install.entry ? targetPath : $0 }
                let owner = self.owner
                let peer = self.peer
                return session.decide(
                    dialogs,
                    trusted: trusted,
                    executable: XcodeMCP.executablePath,
                    press: { button in
                        guard let original = dialogs.first, let requester = original.requestPID else {
                            throw XcodeLook.Error("No requester for Xcode approval.")
                        }
                        guard let fresh = try ApprovalDialog.read(original.window),
                              fresh.buttons == [button], fresh.requestPID == requester,
                              let client = XcodeMCP.executablePath(requester),
                              let displayed = XcodeMCP.approvedPath(in: fresh.texts, trusted: trusted),
                              displayed.utf8.elementsEqual(client.utf8),
                              try ApprovalInstallation.load(in: directory) == install,
                              paths == XcodeMCP.loadTrustedPaths(), install.target() == targetPath,
                              AXIsProcessTrusted(), XcodeMCP.runningXcodePIDs() == [pid], XcodeMCP.isXcode(pid) else {
                            throw XcodeLook.Error("The approval target changed.")
                        }
                        var attempt: Int64?
                        if install.isManaged(client, pid: requester) {
                            guard let owner, let peer, peer.isConnected,
                                  peer.pid == requester, owner.xcode == pid, owner.requester == requester,
                                  paths.contains(install.entry), install.clientRule(pid: requester) != nil,
                                  owner.isActive(in: directory) else {
                                throw XcodeLook.Error("No matching active XCTower startup. Check for a stale prompt.")
                            }
                            attempt = owner.attempt
                        }
                        let record = directory.appendingPathComponent("pending-press.json")
                        return try ApprovalRecord(xcode: pid, requester: requester, attempt: attempt).perform(at: record) {
                            AXUIElementPerformAction(button, kAXPressAction as CFString)
                        }
                    }
                )
            }
            switch result {
            case .pressed(let request):
                Self.log("\(event): Allow press accepted for pid \(request). Connection unconfirmed.")
                lastBlocked = nil
            case .uncertain(let request):
                Self.log("\(event): Allow outcome unknown for pid \(request). Check Xcode before acting.")
            case .blocked(let reason):
                blocked(reason)
            case .noDialog:
                lastBlocked = nil
            case .alreadyAttempted:
                break
            }
        } catch {
            blocked(error.localizedDescription)
            _ = checkAccess()
        }
    }

    func blocked(_ reason: String) {
        if reason != lastBlocked { Self.log("Blocked: \(reason)") }
        lastBlocked = reason
    }
}

// MARK: - Logging

extension Approver {
    nonisolated static func log(_ message: String) {
        let uptime = ProcessInfo.processInfo.systemUptime
        FileHandle.standardError.write(Data("[\(Date().ISO8601Format())] [\(uptime)] \(message)\n".utf8))
    }

    /// Explicit read-only diagnostic. Window contents can contain private project text.
    private static func dump() throws {
        guard AXIsProcessTrusted() else { throw XcodeLook.Error("Accessibility NOT granted to xctower-approver.") }
        let pids = XcodeMCP.runningXcodePIDs()
        guard pids.isEmpty == false else { throw XcodeLook.Error("Xcode not running.") }
        for pid in pids {
            guard XcodeMCP.isXcode(pid) else { throw XcodeLook.Error("Cannot verify Xcode pid \(pid).") }
            let look = try XcodeLook(pid: pid)
            print("Xcode pid \(pid), visible windows \(look.onScreen), blind: \(look.blind)")
            for (index, window) in look.windows.enumerated() {
                let elements = try XcodeLook.elements(in: window, limit: 100_000)
                print("Window \(index), elements: \(elements.count)")
                for element in elements {
                    let title = try XcodeLook.title(element)
                    let value = try XcodeLook.value(element)
                    let role = try XcodeLook.role(element)
                    if role.contains("Button") || title != nil || value != nil {
                        print("  [\(role)] title=\(title ?? "<nil>") value=\(value ?? "<nil>")")
                    }
                }
            }
        }
    }
}
