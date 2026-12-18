import Core
import Foundation

final class ApprovalListener: NSObject, NSXPCListenerDelegate {
    let approver: Approver

    init(approver: Approver) {
        self.approver = approver
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        let directory = URL(fileURLWithPath: XcodeMCP.stateDir)
        let pid = connection.processIdentifier
        guard connection.effectiveUserIdentifier == getuid(),
              let install = try? ApprovalInstallation.load(in: directory),
              let rule = install.clientRule(pid: pid) else { return false }
        let peer = ApprovalPeer(approver: approver, pid: pid)
        connection.setCodeSigningRequirement(rule)
        connection.exportedInterface = NSXPCInterface(with: ApprovalService.self)
        connection.exportedObject = peer
        connection.invalidationHandler = { peer.disconnect() }
        connection.interruptionHandler = { peer.disconnect() }
        connection.resume()
        return true
    }
}
