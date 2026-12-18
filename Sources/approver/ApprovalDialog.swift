import ApplicationServices
import Core
import Foundation

struct ApprovalDialog {
    let window: AXUIElement
    let texts: [String]
    let buttons: [AXUIElement]

    /// The supported English alert is an untitled, top-level Xcode window.
    static func read(_ window: AXUIElement) throws -> Self? {
        if let title = try XcodeLook.title(window), title.isEmpty == false { return nil }
        let elements = try XcodeLook.elements(in: window, limit: 600)
        var texts = [String]()
        var buttons = [AXUIElement]()
        for element in elements {
            let title = try XcodeLook.title(element)
            if let title { texts.append(title) }
            if let value = try XcodeLook.value(element) { texts.append(value) }
            if title == "Allow", try XcodeLook.role(element) == kAXButtonRole { buttons.append(element) }
        }
        guard texts.contains(where: { $0.contains(XcodeMCP.dialogTitleNeedle) }) else { return nil }
        return Self(window: window, texts: texts, buttons: buttons)
    }

    var requestPID: pid_t? {
        var found: pid_t?
        for line in texts.flatMap({ $0.split(whereSeparator: \.isNewline) }) where line.hasPrefix("PID:") {
            let digits = line.dropFirst(4).trimmingCharacters(in: .whitespaces)
            guard let pid = pid_t(digits), pid > 0, String(pid) == digits,
                  found == nil || found == pid else { return nil }
            found = pid
        }
        return found
    }
}
