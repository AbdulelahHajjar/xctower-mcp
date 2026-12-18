import CTerminal
import Foundation
import Synchronization

@MainActor
final class Terminal {
    static let unavailable = Failure("""
    Setup needs an interactive terminal. No changes made.
    Use xctower doctor, xctower attach-approver, xctower setup --lease or xctower setup --no-lease.
    For manual MCP configuration use the installed XCTower path with the argument serve.
    """)
    private var frame = 0
    private var offset = 0
    private var pageSize = 1

    init() throws {
        guard isatty(0) == 1, isatty(1) == 1, let term = ProcessInfo.processInfo.environment["TERM"],
              term.isEmpty == false, term != "dumb", xc_open() == 1 else { throw Self.unavailable }
    }

    func close() { xc_close() }
    func discardInput() { flushinp() }
    func resetScroll() { offset = 0 }

    func show(_ title: String, _ body: [String], _ footer: String, focus: Int? = nil) {
        let width = max(1, Int(xc_width()) - 3)
        let height = Int(xc_height())
        xc_clear()
        guard width >= 28, height >= 8 else {
            xc_line(0, "Enlarge terminal", 3)
            return
        }
        xc_line(0, wrap(title, width)[0], 1)
        var lines: [(String, Int32)] = []
        var pinned: [String] = []
        for (i, text) in body.enumerated() {
            if i == focus && text.contains("(•)") {
                pinned = wrap(text, width)
                continue
            }
            let style: Int32 = i == focus ? 1 : text.hasPrefix("✓") ? 2 : text.hasPrefix("!") ? 3 : 0
            for line in wrap(text, width) { lines.append((line, style)) }
        }
        let instructions = wrap(footer, width)
        let visible = max(1, height - 2 - instructions.count - pinned.count)
        pageSize = max(1, visible - 1)
        offset = min(max(0, lines.count - visible), max(0, offset))
        for (index, row) in lines.dropFirst(offset).prefix(visible).enumerated() {
            xc_line(Int32(index + 2), row.0, row.1)
        }
        if visible < lines.count { xc_line(1, "PgUp / PgDn to scroll", 3) }
        for (index, line) in (pinned + instructions).enumerated() {
            xc_line(Int32(height - pinned.count - instructions.count + index), line, 1)
        }
    }

    func key(_ timeout: Int32 = -1) throws -> Int32 {
        let k = xc_key(timeout)
        if k == 3 { throw Failure("Setup interrupted. Run xctower doctor to check saved changes.") }
        if k == 81 { return 113 }
        if xc_width() < 31 || xc_height() < 8 { return -1 }
        if k >= 65 && k <= 90 { return k + 32 }
        switch k {
        case KEY_UP, KEY_LEFT: return 1001
        case KEY_DOWN, KEY_RIGHT, 9: return 1002
        case KEY_PPAGE: offset -= pageSize
        case KEY_NPAGE: offset += pageSize
        case KEY_ENTER, 10, 13: return 10
        default: return k
        }
        return -1
    }

    func spin(_ text: String) -> String {
        frame += 1
        return ["◐", "◓", "◑", "◒"][frame % 4] + " " + text
    }

    /// Let a transaction finish before propagating a terminal interruption.
    func work<T: Sendable>(_ text: String, _ operation: @escaping @Sendable () throws -> T) throws -> T {
        let result = Mutex<Result<T, any Error>?>(nil)
        DispatchQueue.global(qos: .userInitiated).async {
            let value = Result { try operation() }
            result.withLock { $0 = value }
        }
        var interrupted = false
        while result.withLock({ $0 == nil }) {
            show("XCTower", [spin(text)], "Please wait…")
            if interrupted { Thread.sleep(forTimeInterval: 0.08) }
            else {
                do { _ = try key(80) }
                catch { interrupted = true }
            }
        }
        discardInput()
        let value = try result.withLock { try $0!.get() }
        if interrupted { throw Failure("Interrupted after \(text). Check saved changes with xctower doctor.") }
        return value
    }
}

// MARK: - Private

private extension Terminal {
    func wrap(_ text: String, _ width: Int) -> [String] {
        var result: [String] = []
        var current = ""
        var used = 0
        for character in text {
            let scalars = character.unicodeScalars
            let length = scalars.map { Int(wcwidth(wchar_t($0.value))) }.max() ?? 0
            let size = scalars.contains("\u{FE0F}") ? 2 : length < 0 ? 1 : length
            if used + size > width {
                result.append(current)
                current = ""
                used = 0
            }
            current.append(length < 0 ? " " : character)
            used += size
        }
        result.append(current)
        return result
    }
}
