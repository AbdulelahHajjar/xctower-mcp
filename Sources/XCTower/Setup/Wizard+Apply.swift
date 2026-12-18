import AppKit
import Core
import Foundation

// MARK: - Apply

extension Wizard {
    func apply(_ state: SetupState, _ edits: [ClientConnection], _ approval: Bool?, _ lease: Bool?) throws -> Bool {
        let home = home
        try terminal.work("Verifying your selections…") {
            try state.preflight(edits, approval: approval, lease: lease != nil)
        }
        if let approval {
            try terminal.work(approval ? "Preparing the helper… Check for a Keychain prompt." : "Removing the helper…") {
                let installer = Installer(
                    home: home,
                    report: { _ in },
                    confirmTrust: { try $0.requireMatch(state.trust) }
                )
                try installer.configure(approval: approval)
                guard try (installer.inspectApproval() != nil) == approval else { throw UserFile.changed }
            }
            if approval {
                summary.append("Helper installed for this account.")
                guard let approved = try awaitPermission() else {
                    summary.append("Approval not verified. Run xctower attach-approver to resume.")
                    summary.append("Remaining changes were not applied. Run xctower setup again to review them.")
                    return false
                }
                if approved {
                    summary.append("✓ Approved! XCTower Auto Approve is ready.")
                } else {
                    try terminal.work("Returning to manual approval…") {
                        try Installer(home: home, report: { _ in }).configure(approval: false)
                    }
                    summary.append("Helper removed. Revoke Accessibility separately in System Settings.")
                }
            } else { summary.append("Auto Approve off. Revoke Accessibility separately in System Settings.") }
        }
        if let lease {
            try terminal.work("Saving Serialize…") {
                guard try Installer(home: home).leaseEnabled() == state.lease else { throw UserFile.changed }
                try SetupState.setLease(lease, home: home)
            }
            summary.append(lease ? "✓ XCTower Serialize enabled." : "✓ Sessions can work in parallel.")
        }
        for edit in edits {
            try terminal.work("Configuring \(edit.client.title)…") {
                guard try Installer(home: home).location() == state.location else { throw UserFile.changed }
                try StartupRecord.inspect(home.appendingPathComponent(".xctower"))
                try edit.apply()
            }
            summary.append("✓ \(edit.title) configured in user settings.")
        }
        return true
    }

    func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
}

// MARK: - Private

private extension Wizard {
    func awaitPermission() throws -> Bool? {
        let path = ApprovalInstallation.helper(in: home).path
        let title = "🪄 XCTower Auto Approve"
        let instructions = [
            "Open System Settings → Privacy & Security → Accessibility.",
            "Enable xctower-approver. If missing, press + then ⌘⇧G.", "", path, ""
        ]
        var access = PermissionCheck()
        terminal.resetScroll()
        while true {
            var leaving = false
            let wasReady = access.ready
            do {
                _ = try access.update(home: home) {
                    try ApprovalConnection.probe(home: home) {
                        terminal.show(title, instructions + [terminal.spin("Checking the signed helper…")], "Q Finish later")
                        if try terminal.key(0) == 113 {
                            leaving = true
                            throw CancellationError()
                        }
                    }
                }
            } catch is CancellationError where leaving { return nil }
            if access.ready && wasReady == false { terminal.discardInput() }
            let message = access.ready ? "✓ Approved! XCTower Auto Approve is ready."
                : terminal.spin("Waiting for Accessibility…   [ Continue unavailable ]")
            let footer = access.ready ? "Enter Continue" : "O Open Settings    C Copy path    M Manual    Q Finish later"
            terminal.show(title, instructions + [message], footer)
            switch try terminal.key(access.ready ? -1 : 90) {
            case 113, 27: return nil
            case 99: copy(path)
            case 111:
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
                    NSWorkspace.shared.open(url)
                }
            case 109 where access.ready == false:
                let preview = ["Turn off Auto Approve and remove the helper?",
                               "Revoke any Accessibility grant separately in System Settings."]
                terminal.discardInput()
                terminal.show("Use manual approval", preview, "Esc Back    Enter Detach and continue")
                if try terminal.key() == 10 { return false }
            case 10 where access.ready:
                if try access.update(home: home, continuing: true, probe: { try ApprovalConnection.probe(home: home) }) {
                    return true
                }
            default: break
            }
        }
    }
}
