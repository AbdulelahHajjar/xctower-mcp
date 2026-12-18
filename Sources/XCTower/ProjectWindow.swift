import Foundation

struct ProjectWindow: Equatable, Hashable {
    let pid: pid_t
    let id: Int32
    let path: String

    var description: String { "\(pid) \(id) \(path)" }

    init(pid: pid_t, id: Int32, path: String) {
        self.pid = pid
        self.id = id
        self.path = path
    }

    init(record: Substring) throws {
        let fields = record.split(separator: " ", maxSplits: 2)
        guard fields.count == 3, let pid = pid_t(fields[0]), let id = Int32(fields[1]),
              fields[2].hasPrefix("/") else { throw Failure("Invalid Xcode window record. No windows were closed.") }
        self.init(pid: pid, id: id, path: String(fields[2]))
    }
}
