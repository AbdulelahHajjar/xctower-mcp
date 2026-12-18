import Core
import Foundation

// MARK: - Setup and diagnostic guidance

extension ApprovalStatus {
    func guidance(home: URL) -> String {
        switch self {
        case .ready:
            "✓ Approved! XCTower Auto Approve is ready. \(message)"
        case .access:
            """
            Approval is paused. The helper is running but needs Accessibility.
            Grant Accessibility to xctower-approver in System Settings → Privacy & Security → Accessibility.
            If missing, press + then ⌘⇧G and paste this path.
            \(ApprovalInstallation.helper(in: home).path)
            After granting access, run xctower attach-approver again.
            """
        case .unavailable:
            "Couldn’t verify the helper. \(message)"
        default:
            message
        }
    }

    func requireReady(home: URL) throws {
        guard self == .ready else { throw Failure(guidance(home: home)) }
    }
}
