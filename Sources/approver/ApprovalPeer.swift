import Core
import Foundation
import Synchronization

final class ApprovalPeer: NSObject, ApprovalService, Sendable {
    let approver: Approver
    let pid: pid_t
    private let connected = Atomic(true)

    init(approver: Approver, pid: pid_t) {
        self.approver = approver
        self.pid = pid
    }

    var isConnected: Bool { connected.load(ordering: .acquiring) }

    func disconnect() {
        connected.store(false, ordering: .releasing)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            approver.disconnect(self)
        }
    }

    func prepare(
        _ revision: Int,
        xcode: Int32,
        attempt: Int64,
        reply: @escaping @Sendable (String) -> Void
    ) {
        guard revision == ApprovalInstallation.revision else {
            let status: ApprovalStatus = revision > ApprovalInstallation.revision ? .outdated : .newer
            reply(status.rawValue)
            return
        }
        DispatchQueue.main.async { [self] in
            approver.prepare(self, xcode: xcode, attempt: attempt) { reply($0.rawValue) }
        }
    }
}
