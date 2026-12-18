import AppKit
import Core
import Foundation

@MainActor
final class Wizard {
    let home: URL
    let only: CodingClient?
    let terminal: Terminal
    var summary: [String] = []

    init(home: URL, only: CodingClient?) throws {
        self.home = home
        self.only = only
        terminal = try Terminal()
    }

    func run() throws {
        let test: Bool
        do {
            test = try walk()
        } catch {
            terminal.close()
            for message in summary { print(message) }
            throw error
        }
        terminal.close()
        for message in summary { print(message) }
        if test { print(try ConnectionCheck().run(home: home)) }
    }
}

// MARK: - Private

private extension Wizard {
    func walk() throws -> Bool {
        let home = home
        let only = only
        scan: while true {
            let state = try terminal.work("Checking user settings…") { try SetupState(home: home, only: only) }
            terminal.resetScroll()
            let clients = state.clients
            var selected = Set<CodingClient>()
            var focus = clients.firstIndex(where: \.canChange) ?? 0
            var approval = state.approval
            var serialize = state.lease
            var page = 0
            var needsRepair: String?
            if approval {
                do {
                    let active = try terminal.work("Checking helper…") { try Installer(home: home).inspectApproval() }
                    guard active != nil else { throw UserFile.changed }
                    let result = try ApprovalConnection.probe(home: home)
                    if result != .ready { needsRepair = result.message }
                } catch { needsRepair = error.localizedDescription }
            }
            let last = only == nil ? 3 : 1
            while true {
                let edits = clients.filter { selected.contains($0.client) }
                let change = approval != state.approval || (approval && needsRepair != nil) ? approval : nil
                let lease = serialize == state.lease ? nil : serialize
                let step = "XCTower    \(page + 1) / \(last + 1)"
                if page == last {
                    let review = try state.review(edits, approval: change, lease: lease)
                    if review.isEmpty == false {
                        terminal.show("Review your changes    \(last + 1) / \(last + 1)", review, "Esc Back    Q Cancel    Enter Apply")
                        switch try terminal.key() {
                        case 27:
                            page -= 1
                            terminal.resetScroll()
                            continue
                        case 113: return false
                        case 10: break
                        default: continue
                        }
                        guard try apply(state, edits, change, lease) else { return false }
                    } else { summary.append("No changes.") }
                    if only != nil && state.issues.isEmpty == false { throw Failure(state.issues.joined(separator: "\n")) }
                    summary += state.issues.map { "! " + $0 }
                    if edits.isEmpty == false || lease != nil { summary.append("Reconnect changed clients or start a new chat.") }
                    if only != nil { return false }
                    if approval == false { summary.append("Enable Auto Approve later with xctower attach-approver.") }
                    if serialize == false { summary.append("Take turns later with xctower setup --lease.") }
                    return try finish()
                }
                if page == 0 {
                    var lines = ["🔌 Connect your coding agents", "", "Choose where to use XCTower. Changes apply across projects.", ""]
                    for (index, row) in clients.enumerated() {
                        let checked = selected.contains(row.client) || row.action == .configured
                        let action = row.executable == nil ? "CLI unavailable · check PATH" : row.action.rawValue
                        let pointer = index == focus ? "› " : "  "
                        lines.append(pointer + "[\(checked ? "✓" : " ")] \(row.title)    \(action)")
                    }
                    lines += state.issues.map { "! " + $0 }
                    if clients.isEmpty {
                        lines += ["", "Connect manually in your client’s MCP settings.", "Command   " + state.location.entry, "Argument  serve"]
                    } else {
                        let row = clients[focus]
                        lines += ["", "User settings · \(row.key)"]
                        if let previous = row.previous { lines.append("Now   " + previous) }
                        if row.canChange { lines.append("Next  \(state.location.entry) serve") }
                    }
                    lines += ["", "In Xcode → Settings → Intelligence, allow external agents", "to use Xcode tools while Xcode is open."]
                    let keys = clients.isEmpty ? "C Copy path" : "↑ ↓ Move   Space Select"
                    terminal.show(step, lines, keys + "   R Rescan   Esc Quit   Enter Continue", focus: focus + 4)
                } else {
                    let body = page == 1
                        ? SetupCopy.approval(approval, attached: state.approval, repair: needsRepair)
                        : SetupCopy.serialize(serialize, enabled: state.lease)
                    terminal.show(step, body, "← → Choose     Esc Back     Enter Continue", focus: body.count - 1)
                }
                let key = try terminal.key()
                switch key {
                case 27 where page > 0: page -= 1
                case 27, 113: return false
                case 114 where page == 0: continue scan
                case 99 where page == 0: copy(state.location.entry)
                case 10:
                    page += 1
                    if page == last { terminal.discardInput() }
                case 32, 1001, 1002:
                    if page == 1 { approval = key == 32 ? approval == false : key == 1001 }
                    else if page == 2 { serialize = key == 32 ? serialize == false : key == 1001 }
                    else if clients.isEmpty == false {
                        if key == 32 {
                            let row = clients[focus]
                            if row.canChange && selected.insert(row.client).inserted == false { selected.remove(row.client) }
                        } else { focus = (focus + (key == 1001 ? -1 : 1) + clients.count) % clients.count }
                    }
                default: continue
                }
                terminal.resetScroll()
            }
        }
    }

    func finish() throws -> Bool {
        terminal.discardInput()
        terminal.resetScroll()
        while true {
            let lines = summary + ["", "Open a project in Xcode for a live check. Xcode may ask", "you to approve access. This checks a new connection."]
            terminal.show("XCTower    Summary", lines, "T Test with Xcode    Enter Finish")
            switch try terminal.key() {
            case 116: return true
            case 10, 27, 113:
                summary.append("Live Xcode not tested. Run xctower doctor --live when ready.")
                return false
            default: continue
            }
        }
    }
}
