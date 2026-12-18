import Core
import Foundation

/// A fresh, read-only request through the same trust lock and bridge as a client.
@MainActor
final class ConnectionCheck {
    private(set) var answer: ConnectionStage?

    func receive(_ line: String) {
        guard let reply = decode(line), reply["method"] == nil,
              reply["id"] as? String == "check", answer == nil else { return }
        if let error = reply["error"] as? [String: Any],
           let data = error["data"] as? [String: Any], let state = data["state"] as? String {
            answer = state == "timeout" ? .listing : .disconnected
        } else {
            answer = Self.hasWorkspace(reply) ? .connected : .invalid
        }
    }

    func run(home: URL, promptCleared: Bool = false) throws -> String {
        let shim: Shim
        do {
            shim = try Shim(home: home, confirmCleared: promptCleared, report: receive)
        } catch {
            throw Failure("Cannot prepare local state. Check access to XCTower’s settings and logs directories.")
        }
        let start = ContinuousClock.now
        let lifecycle = XcodeLifecycle { [weak shim] event in shim?.receive(event) }
        lifecycle.start()
        defer { shim.stopBridge() }
        let result = withExtendedLifetime(lifecycle) {
            wait(on: shim, until: start + .seconds(60))
        }
        let elapsed = Int(start.duration(to: .now) / .milliseconds(1))
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let hint = result == .approver ? shim.approvalFailure?.message ?? result.advice : result.advice
        let report = "macOS \(os.majorVersion).\(os.minorVersion) · \(result.rawValue) · \(elapsed) ms — \(hint)"
        switch result {
        case .connected:
            return report + shim.approvalReport
        case .initializing, .discovering:
            throw Failure(report + " This test has ended. " + ConnectionStage.promptRecovery)
        default:
            throw Failure(report)
        }
    }

    /// Only a recognized workspace listing is useful as evidence. Never expose or act on its contents.
    static func hasWorkspace(_ reply: [String: Any]) -> Bool {
        guard reply["error"] == nil,
              let result = reply["result"] as? [String: Any],
              result["isError"] == nil || result["isError"] as? Bool == false,
              let structured = result["structuredContent"] as? [String: Any],
              let message = structured["message"] as? String else { return false }
        return message.split(whereSeparator: \.isNewline).contains {
            $0.wholeMatch(of: /\* tabIdentifier: [^,]+, workspacePath: \/.+/) != nil
        }
    }
}

// MARK: - Private

private extension ConnectionCheck {
    func wait(on shim: Shim, until deadline: ContinuousClock.Instant) -> ConnectionStage {
        var requested = false
        while true {
            let stage = shim.connectionStage
            let remaining = ContinuousClock.now.duration(to: deadline)
            guard remaining > .zero else { return stage }
            if let answer { return answer }
            if shim.lastSpawnFailure != nil { return stage }
            switch stage {
            case .launching, .queued, .initializing, .discovering, .approver:
                break
            case .listing:
                if requested == false {
                    requested = true
                    shim.handleAgentLine(
                        #"{"jsonrpc":"2.0","id":"check","method":"tools/call","params":{"name":"XcodeListWindows","arguments":{}}}"#
                    )
                    continue
                }
            default:
                return stage
            }
            // Wake on a real lifecycle/bridge event or the single overall deadline.
            let limit = Date(timeIntervalSinceNow: remaining / .seconds(1))
            if RunLoop.main.run(mode: .default, before: limit) == false { return .disconnected }
        }
    }
}
