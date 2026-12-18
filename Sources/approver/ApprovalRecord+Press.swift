import ApplicationServices
import Core
import Foundation

// MARK: - ApprovalRecord.Press

extension ApprovalRecord {
    func perform(at record: URL, action: () -> AXError) throws -> AXError {
        if let old = try Self.read(record) {
            guard old.expired else {
                throw XcodeLook.Error(
                    "An earlier Allow outcome is unknown. Inspect Xcode and finish or close the earlier client before retrying."
                )
            }
            guard unlink(record.path) == 0 else {
                throw XcodeLook.Error("Cannot clear the pending approval record.")
            }
        }
        try JSONEncoder().encode(self).write(to: record, options: .withoutOverwriting)
        return action()
    }
}
