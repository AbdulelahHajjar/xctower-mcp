import Core
import Foundation

/// Keep the authenticated channel alive from lock acquisition through discovery.
@MainActor
final class ApprovalConnection {
    private let connection: NSXPCConnection
    private let path: String
    private var pending: ((ApprovalStatus) -> Void)?
    private var timeout: DispatchSourceTimer?
    var interrupted: (() -> Void)?

    convenience init(home: URL, installation: ApprovalInstallation) throws {
        let path = ApprovalInstallation.helper(in: home).path
        guard let rule = installation.helperRule,
              let requirement = ApprovalInstallation.requirement(path: path, rule: rule) else {
            throw Failure(ApprovalStatus.unavailable.message)
        }
        self.init(
            connection: NSXPCConnection(machServiceName: ApprovalInstallation.label),
            path: path,
            requirement: requirement
        )
    }

    init(connection: NSXPCConnection, path: String, requirement: String) {
        self.connection = connection
        self.path = path
        connection.setCodeSigningRequirement(requirement)
        connection.remoteObjectInterface = NSXPCInterface(with: ApprovalService.self)
        connection.invalidationHandler = { @Sendable [weak self] in
            DispatchQueue.main.async { self?.disconnected() }
        }
        connection.interruptionHandler = { @Sendable [weak self] in
            DispatchQueue.main.async { self?.disconnected() }
        }
        connection.resume()
    }

    func prepare(_ owner: ApprovalOwner?, reply: @escaping (ApprovalStatus) -> Void) {
        guard pending == nil else { return reply(.unavailable) }
        pending = reply
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 15)
        timer.setEventHandler { [weak self] in self?.respond(.unavailable) }
        timeout = timer
        timer.activate()
        let proxy = connection.remoteObjectProxyWithErrorHandler { @Sendable [weak self] _ in
            DispatchQueue.main.async { self?.respond(.unavailable) }
        }
        guard let service = proxy as? ApprovalService else { return respond(.unavailable) }
        service.prepare(
            ApprovalInstallation.revision,
            xcode: owner?.xcode ?? 0,
            attempt: owner?.attempt ?? 0
        ) { [weak self] raw in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard connection.effectiveUserIdentifier == getuid(),
                      XcodeMCP.executablePath(connection.processIdentifier) == path else {
                    return respond(.unavailable)
                }
                respond(ApprovalStatus(rawValue: raw) ?? .unavailable)
            }
        }
    }

    static func probe(home: URL, tick: () throws -> Void = {}) throws -> ApprovalStatus {
        let directory = home.appendingPathComponent(".xctower")
        guard let install = try ApprovalInstallation.load(in: directory) else {
            throw Failure("Automatic approval is detached.")
        }
        let client = try ApprovalConnection(home: home, installation: install)
        defer { client.close() }
        var status: ApprovalStatus?
        client.prepare(nil) { status = $0 }
        let deadline = Date(timeIntervalSinceNow: 16)
        while status == nil && Date() < deadline {
            try tick()
            _ = RunLoop.main.run(mode: .default, before: min(deadline, Date(timeIntervalSinceNow: 0.08)))
        }
        return status ?? .unavailable
    }

    func close() {
        pending = nil
        interrupted = nil
        timeout?.cancel()
        timeout = nil
        connection.invalidate()
    }

    isolated deinit { close() }
}

// MARK: - Private

private extension ApprovalConnection {
    func disconnected() {
        if pending != nil { respond(.unavailable) }
        else { interrupted?() }
    }

    func respond(_ status: ApprovalStatus) {
        timeout?.cancel()
        timeout = nil
        let reply = pending
        pending = nil
        reply?(status)
    }
}
