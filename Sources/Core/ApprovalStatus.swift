package enum ApprovalStatus: String, Sendable {
    case ready, access, observing, outdated, newer, untrusted, unavailable

    package var message: String {
        switch self {
        case .ready: "The approval helper has Accessibility access."
        case .access: "Grant Accessibility to xctower-approver in System Settings, then reconnect."
        case .observing: "The helper cannot observe Xcode. Focus one Xcode project and check again."
        case .outdated: "The approval helper needs an update. Review it with xctower attach-approver."
        case .newer: "The approval helper is newer. Update XCTower and reconnect."
        case .untrusted: "Cannot verify the enrolled XCTower installation. Check trustedPaths and reconnect with the current CLI."
        case .unavailable: "Cannot reach the verified approval helper. Run xctower attach-approver to inspect it."
        }
    }
}
