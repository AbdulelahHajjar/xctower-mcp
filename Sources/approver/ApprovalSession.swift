import ApplicationServices
import Core
import Foundation

/// Attempted windows belong to one Xcode lifetime. A temporarily incomplete AX window
/// list does not prove that an old dialog was destroyed.
struct ApprovalSession {
    private var attempted = Set<AXUIElement>()
    private var generation: UInt64?

    mutating func observe(_ state: XcodeLifecycle.State) {
        switch state {
        case .ready(_, let current):
            if generation != current { attempted.removeAll() }
            generation = current
        case .closed:
            self = ApprovalSession()
        case .ambiguous, .launching:
            break
        }
    }

    mutating func decide(
        _ dialogs: [ApprovalDialog],
        trusted: [String],
        executable: (pid_t) -> String?,
        press: (AXUIElement) throws -> AXError
    ) -> ScanResult {
        guard let dialog = dialogs.first else { return .noDialog }
        guard dialogs.count == 1 else { return .blocked("Multiple Xcode approval dialogs.") }
        guard attempted.contains(dialog.window) == false else { return .alreadyAttempted }
        guard let path = XcodeMCP.approvedPath(in: dialog.texts, trusted: trusted) else {
            return .blocked("No unique trusted path in the Xcode approval dialog.")
        }
        guard dialog.buttons.count == 1, let button = dialog.buttons.first else {
            return .blocked("No unique Allow button in the Xcode approval dialog.")
        }
        guard let pid = dialog.requestPID, let binary = executable(pid),
              binary.utf8.elementsEqual(path.utf8) else {
            return .blocked("Cannot match the displayed PID to the live trusted executable.")
        }

        // A messaging timeout can occur after Xcode has already handled the press.
        attempted.insert(dialog.window)
        let result: AXError
        do {
            result = try press(button)
        } catch let error as XcodeLook.Error {
            return .blocked(error.localizedDescription)
        } catch {
            return .blocked("Cannot verify approval state. Inspect the Xcode prompt.")
        }
        switch result {
        case .success: return .pressed(pid)
        case .cannotComplete: return .uncertain(pid)
        default: return .blocked("Allow failed for pid \(pid) (AX \(result.rawValue)).")
        }
    }
}
