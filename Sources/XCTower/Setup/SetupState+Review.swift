import Foundation

// MARK: - Review

extension SetupState {
    func review(_ edits: [ClientConnection], approval: Bool?, lease: Bool?) -> [String] {
        var lines: [String] = []
        for row in edits {
            lines.append("\(row.title) · \(row.action.rawValue) in user settings")
            if let previous = row.previous { lines.append("  From  " + previous) }
            lines += ["  To    \(location.entry) serve", ""]
        }
        if let approval {
            if approval {
                lines += ["🪄 XCTower Auto Approve · Enable for this account",
                          "All clients using these paths share automatic approval,",
                          "including after updates. The helper is signed locally.",
                          "macOS may ask for Keychain and Accessibility access."]
                lines += trusted.map { "  " + $0 }
            } else {
                lines += ["Turn off Auto Approve and remove the helper.",
                          "Revoke Accessibility separately in System Settings."]
            }
            lines.append("")
        }
        if let lease {
            lines += lease
                ? ["🚦 XCTower Serialize · Take turns using Xcode",
                   "A handoff may stop the previous run and close a project",
                   "opened by XCTower. macOS may ask for Automation access."]
                : ["Turn off Serialize and let sessions work in parallel."]
            lines.append("Reconnect existing sessions after this change.")
        }
        return lines
    }
}
