import Core
import Foundation

struct ApprovalJob {
    let agent: URL
    let arguments: [String]
    let job: String
    let loaded: Bool
    let registered: Bool
    let legacy: Bool
    let redirectsLog: Bool
    let plist: Data

    init(home: URL, service: ([String]) throws -> [String]?) throws {
        let label = ApprovalInstallation.label
        agent = ApprovalInstallation.agent(in: home)
        job = "gui/\(getuid())/\(label)"
        arguments = [ApprovalInstallation.helper(in: home).path]
        let previous = [home.appendingPathComponent("bin/xctower").path, "approve"]
        var fields: [String: Any] = [
            "Label": label,
            "ProgramArguments": arguments,
            "MachServices": [label: true],
            "EnvironmentVariables": ["HOME": home.path, "CFFIXED_USER_HOME": home.path],
            "RunAtLoad": true,
            "KeepAlive": true,
            "ThrottleInterval": 5
        ]
        plist = try PropertyListSerialization.data(fromPropertyList: fields, format: .xml, options: 0)
        registered = try InstallTransaction.inode(agent) != nil
        if registered {
            let data = try Data(contentsOf: agent)
            let existing = try PropertyListSerialization.propertyList(from: data, format: nil) as? NSDictionary
            redirectsLog = existing != fields as NSDictionary
            if redirectsLog {
                fields["StandardErrorPath"] = home.appendingPathComponent(".xctower/logs/approver.log").path
            }
            legacy = existing != fields as NSDictionary
            if legacy {
                fields.removeValue(forKey: "MachServices")
                fields.removeValue(forKey: "EnvironmentVariables")
                fields["ProgramArguments"] = previous
                guard existing == fields as NSDictionary else {
                    throw Failure("Unrecognized service settings. Left \(agent.path) unchanged.")
                }
            }
        } else {
            legacy = false
            redirectsLog = false
        }
        if let current = try service(["print", job]) {
            guard registered, current == (legacy ? previous : arguments) else {
                throw Failure("An unmanaged service already uses \(label). Left it unchanged.")
            }
            loaded = true
        } else {
            loaded = false
        }
    }

    func unload(using service: ([String]) throws -> [String]?, expected: [String]) throws {
        guard let current = try service(["print", job]) else { return }
        guard current == expected else { throw Failure("The running approval command changed. Left it alone.") }
        _ = try service(["bootout", "--wait", job])
        guard try service(["print", job]) == nil else { throw Failure("Service did not unload: \(job)") }
    }

    func load(using service: ([String]) throws -> [String]?, expected: [String]) throws {
        _ = try service(["bootstrap", "gui/\(getuid())", agent.path])
        guard try service(["print", job]) == expected else { throw Failure("Registration failed: \(job)") }
    }
}
