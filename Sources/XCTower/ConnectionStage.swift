/// Only observed milestones belong in a support report. A silent bridge doesn't prove a prompt exists.
enum ConnectionStage: String {
    case closed, launching, ambiguous, queued, initializing, discovering, disconnected, failed, listing, invalid, connected

    case local, bridge, unresolved, approver

    static let promptRecovery = "Inspect Xcode and decline any stale prompt. Only then run xctower doctor --live --prompt-cleared."

    var advice: String {
        switch self {
        case .closed:
            "Xcode is closed. Open and focus a project first."
        case .launching:
            "Xcode is still launching. Wait for a project window to open."
        case .ambiguous:
            "Multiple Xcode instances are open. Choose one."
        case .queued:
            "Another connection is starting. Check Xcode for an earlier Allow prompt. If none appears, check the first client."
        case .initializing, .discovering:
            "Xcode has not answered. Check for an Allow prompt and confirm external access in Xcode’s Intelligence settings."
        case .local:
            "Cannot coordinate startup. Check access to XCTower’s settings and local logs."
        case .approver:
            "Waiting for the approval helper. Check Accessibility and run xctower attach-approver."
        case .bridge:
            "Cannot verify or start the Xcode bridge. Use a full Apple Xcode installation with mcpbridge."
        case .unresolved:
            "An earlier connection ended before approval was confirmed. " + Self.promptRecovery
        case .disconnected:
            "The connection ended before a workspace reply. Confirm Xcode is still running and reconnect."
        case .failed:
            "Discovery failed. Focus a project, verify external access in Xcode’s Intelligence settings and check the local shim log."
        case .listing:
            "Xcode supplied tools but did not answer XcodeListWindows. Check whether Xcode is responding."
        case .invalid:
            "Could not confirm an open workspace from XcodeListWindows. Open and focus a project and check again."
        case .connected:
            "Xcode returned a live workspace listing. Confirm the project path in your client."
        }
    }
}
