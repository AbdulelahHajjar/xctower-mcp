import Foundation

/// A path in an Xcode prompt must match the reviewed bytes, including Unicode normalization.
struct ApprovalTrust: Sendable {
    let entry: String
    let paths: [String]

    var review: [String] {
        var lines = [
            "All clients using these executables share Auto Approve,",
            "including after updates.",
            "XCTower · " + entry.debugDescription
        ]
        if additional.isEmpty == false {
            lines += [
                "Additional trusted executables can get approval without",
                "an active XCTower connection."
            ]
            lines += additional.map { "  " + $0.debugDescription }
        }
        return lines
    }

    func validate() throws {
        guard paths.contains(where: { $0.utf8.elementsEqual(entry.utf8) }),
              paths.allSatisfy({ $0.hasPrefix("/") && $0.unicodeScalars.allSatisfy(Self.printable) }) else {
            throw Failure("Check trustedPaths in ~/.xctower/config.json. Use absolute paths and include this XCTower installation.")
        }
    }

    func requireMatch(_ reviewed: ApprovalTrust) throws {
        guard entry.utf8.elementsEqual(reviewed.entry.utf8),
              paths.elementsEqual(reviewed.paths, by: { $0.utf8.elementsEqual($1.utf8) }) else {
            throw UserFile.changed
        }
    }

    func confirm() throws {
        guard additional.isEmpty == false else { return }
        guard isatty(STDIN_FILENO) == 1, isatty(STDERR_FILENO) == 1 else {
            throw Failure("Additional trusted paths require review. Run xctower attach-approver in a terminal or use xctower setup.")
        }
        diagnostic(review.joined(separator: "\n"))
        diagnostic("Type yes to trust all listed paths. Press Enter to cancel.")
        guard readLine() == "yes" else { throw Failure("Approval settings unchanged.") }
    }
}

// MARK: - Private

private extension ApprovalTrust {
    var additional: [String] {
        paths.filter { $0.utf8.elementsEqual(entry.utf8) == false }
    }

    static func printable(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator: false
        default: true
        }
    }
}
