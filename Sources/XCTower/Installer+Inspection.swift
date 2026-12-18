import Core
import Foundation

// MARK: - Read-only installation checks

extension Installer {
    func location() throws -> ApprovalInstallation {
        let binary = source.appendingPathComponent("xctower")
        let local = home.appendingPathComponent("bin/xctower")
        let rack = source.deletingLastPathComponent().deletingLastPathComponent()
        let opt = rack.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("opt/xctower/bin/xctower")
        let isLocal = binary.path == local.path
        let install = ApprovalInstallation(
            entry: isLocal ? local.path : opt.path,
            cellar: isLocal ? nil : rack.path,
            signer: ""
        )
        guard isLocal || (rack.lastPathComponent == "xctower" &&
            rack.deletingLastPathComponent().lastPathComponent == "Cellar"),
              install.clientRule(pid: getpid()) != nil else {
            throw Failure("Run the installed XCTower from Homebrew or ~/bin. Check command -v xctower.")
        }
        return install
    }

    func companion(for location: ApprovalInstallation) -> URL {
        if location.cellar == nil { return home.appendingPathComponent(".xctower/libexec/xctower-approver") }
        return source.deletingLastPathComponent().appendingPathComponent("libexec/xctower-approver")
    }

    func validatePayload(_ location: ApprovalInstallation) throws {
        let file = companion(for: location)
        do {
            try verify(file, ApprovalInstallation.label)
            guard try revision(file) == ApprovalInstallation.revision else {
                throw Failure("The helper payload and CLI do not match.")
            }
        } catch {
            let cause = error.localizedDescription.replacingOccurrences(of: file.path, with: file.lastPathComponent)
            let remedy = location.cellar == nil
                ? "Run swift setup.swift from the XCTower checkout."
                : "Run brew reinstall sevenbitstools/tap/xctower."
            throw Failure("\(cause) \(remedy)")
        }
    }

    func leaseEnabled() throws -> Bool {
        guard try InstallTransaction.inode(marker) != nil else { return false }
        guard try Data(contentsOf: marker).isEmpty else { throw Failure("Invalid lease marker.") }
        return true
    }

    func approvalExpected() throws -> Bool {
        let file = home.appendingPathComponent(".xctower")
        return try InstallTransaction.inode(ApprovalInstallation.agent(in: home)) != nil ||
            ApprovalInstallation.load(in: file) != nil || InstallTransaction.inode(ApprovalInstallation.helper(in: home)) != nil
    }

    /// Return nil only for a deliberately detached helper. Never bootstrap a job for diagnosis.
    func inspectApproval() throws -> ApprovalInstallation? {
        let job = try ApprovalJob(home: home, service: service)
        guard try approvalExpected() else { return nil }
        if job.redirectsLog { throw Failure(ApprovalStatus.outdated.message) }
        guard job.registered, job.loaded else {
            throw Failure("Helper not started or needs repair. Run xctower attach-approver.")
        }
        let state = home.appendingPathComponent(".xctower")
        guard let approval = try ApprovalInstallation.load(in: state),
              approval.clientRule(pid: getpid()) != nil,
              XcodeMCP.loadTrustedPaths(at: state.appendingPathComponent("config.json").path).contains(where: approval.matchesEntry) else {
            throw Failure(ApprovalStatus.untrusted.message)
        }
        let helper = ApprovalInstallation.helper(in: home)
        guard try InstallTransaction.inode(helper) != nil, let rule = approval.helperRule,
              trustedHelper(helper, rule) else {
            throw Failure("The installed helper doesn’t match the saved signing identity. Check xctower attach-approver.")
        }
        let installed = try revision(helper)
        guard installed == ApprovalInstallation.revision else {
            throw Failure((installed < ApprovalInstallation.revision ? ApprovalStatus.outdated : .newer).message)
        }
        return approval
    }
}
