import ApplicationServices
import Foundation
import Testing
@testable import Approver

struct ApprovalSessionTests {
    // Local AX references are identity tokens only. No messages go to another application.
    private let window = AXUIElementCreateApplication(getpid())
    private let button = AXUIElementCreateSystemWide()
    private let path = "/test/bin/client"

    @Test func managedStartupIgnoresTheQuestionAndFieldOrder() {
        var session = ApprovalSession()
        let original = dialog(lines: ["Connect this client?", "PID: 42\r\nPath: \(path)"])
        let fresh = dialog(lines: ["Path: \(path)\nPID: 42", "هل تريد المتابعة؟"])
        let result = session.decide(
            [original],
            trusted: [path],
            executable: { $0 == 42 ? path : nil },
            press: { _ in
                #expect(fresh.requestPID == original.requestPID)
                let attempt = try fresh.verifiedAttempt(original: original, managed: true) { 19 }
                #expect(attempt == 19)
                return .success
            }
        )
        #expect(result == .pressed(42))
    }

    @Test func theQuestionCannotReplaceALiveStartupOrViceVersa() throws {
        let details = "Path: \(path)\nPID: 42"
        let prompt = dialog(lines: ["Allow Agent to access Xcode?", details])
        let other = dialog(lines: ["Allow another action?", details])
        #expect(throws: XcodeLook.Error.self) {
            try prompt.verifiedAttempt(original: prompt, managed: true) { nil }
        }
        for (before, after) in [(prompt, other), (other, prompt), (other, other)] {
            #expect(throws: XcodeLook.Error.self) {
                try after.verifiedAttempt(original: before, managed: false) { 19 }
            }
        }
        let custom = try prompt.verifiedAttempt(original: prompt, managed: false) {
            Issue.record("A custom executable cannot use XCTower’s startup")
            return 19
        }
        #expect(custom == nil)
    }

    @Test func privateErrorDetailsStayOutOfDiagnostics() {
        var session = ApprovalSession()
        let result = session.decide(
            [dialog()],
            trusted: [path],
            executable: { _ in path },
            press: { _ in
                throw NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "private path"])
            }
        )
        #expect(result == .blocked("Cannot verify approval state. Inspect the Xcode prompt."))
    }

    @Test func ambiguitySuspendsApprovalWithoutForgettingAnAttempt() {
        var session = ApprovalSession()
        let prompt = dialog()
        session.observe(.ready(80, generation: 1))
        let first = session.decide([prompt], trusted: [path], executable: { _ in path }, press: { _ in .cannotComplete })
        #expect(first == .uncertain(42))

        session.observe(.ambiguous([80, 81]))
        session.observe(.ready(80, generation: 1))
        let duplicate = session.decide([prompt], trusted: [path], executable: { _ in path }, press: unexpected)
        #expect(duplicate == .alreadyAttempted)

        session.observe(.ready(80, generation: 2))
        let fresh = session.decide([prompt], trusted: [path], executable: { _ in path }, press: { _ in .success })
        #expect(fresh == .pressed(42))
    }

    @Test func multipleEventsCannotRepeatAnUncertainPress() {
        var session = ApprovalSession()
        let prompt = dialog()
        var presses = 0
        for expected in [ScanResult.uncertain(42), .alreadyAttempted] {
            let result = session.decide(
                [prompt],
                trusted: [path],
                executable: { _ in path },
                press: { _ in
                    presses += 1
                    return .cannotComplete
                }
            )
            #expect(result == expected)
            #expect(session.decide([], trusted: [path], executable: { _ in nil }, press: unexpected) == .noDialog)
        }
        #expect(presses == 1)
    }

    @Test func separatePromptsForOnePathAreIndependent() {
        var session = ApprovalSession()
        var presses = 0
        let first = dialog()
        let second = dialog(id: AXUIElementCreateApplication(getppid()))
        for prompt in [first, first, second, second] {
            _ = session.decide(
                [prompt],
                trusted: [path],
                executable: { _ in path },
                press: { element in
                    #expect(element == button)
                    presses += 1
                    return .success
                }
            )
        }
        #expect(presses == 2)
    }

    @Test func partialUntrustedOrStaleDialogCannotAuthorizeAnAction() {
        var session = ApprovalSession()
        for prompts in [
            [dialog(), dialog()],
            [dialog(buttons: [])],
            [dialog(buttons: [button, button])],
            [dialog(lines: ["Path: /test/bin/client-extra", "PID: 42"])],
            [dialog(lines: ["Path: \(path)"])],
            [dialog(lines: ["Path: \(path)", "PID: 42"])],
            [dialog(lines: ["Path: \(path)\nPID: 42", "PID: 99"])],
            [dialog(lines: ["Path: \(path)\nPID: 42", "Path: /wrong/bin"])],
            [dialog(lines: ["Path: \(path)", "PID: 42\nPID: 7"])],
            [dialog(lines: ["PID: 42"])],
            [dialog(lines: ["Path: \(path)", "PID: -1"])]
        ] {
            let result = session.decide(prompts, trusted: [path], executable: { _ in path }, press: unexpected)
            guard case .blocked = result else {
                Issue.record("Accepted incomplete or ambiguous evidence")
                continue
            }
        }
        for binary in [nil, "/wrong/client", path + "2"] {
            let result = session.decide([dialog()], trusted: [path], executable: { _ in binary }, press: unexpected)
            if case .blocked = result { continue }
            Issue.record("Accepted a stale request")
        }
        let revoked = session.decide([dialog()], trusted: [], executable: { _ in path }, press: unexpected)
        if case .blocked = revoked {} else { Issue.record("Accepted a revoked path") }
        let complete = session.decide([dialog()], trusted: [path], executable: { _ in path }, press: { _ in .success })
        #expect(complete == .pressed(42))
    }
}

// MARK: - Private

private extension ApprovalSessionTests {
    func dialog(
        id: AXUIElement? = nil,
        lines: [String]? = nil,
        buttons: [AXUIElement]? = nil
    ) -> ApprovalDialog {
        ApprovalDialog(
            window: id ?? window,
            texts: lines ?? ["Path: \(path)\nPID: 42"],
            buttons: buttons ?? [button]
        )
    }

    func unexpected(_ element: AXUIElement) -> AXError {
        Issue.record("Unexpected Allow press")
        return .failure
    }
}
