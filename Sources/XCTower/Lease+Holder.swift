import Foundation

extension Lease {
    struct Holder: Codable {
        let pid: pid_t
        let cwd: String?
        let session: String?
        let acquiredAt: TimeInterval?
        let reason: String?
        let birth: Int64?

        var description: String {
            var parts = ["pid \(pid)"]
            if let cwd { parts.append(cwd) }
            if let acquiredAt { parts.append("since \(Date(timeIntervalSince1970: acquiredAt))") }
            return parts.joined(separator: ", ")
        }
    }
}
