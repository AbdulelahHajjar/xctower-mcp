import ApplicationServices
import Foundation

// MARK: - WindowObserver.Error

extension WindowObserver {
    struct Error: LocalizedError {
        let name: String
        let status: AXError

        var errorDescription: String? {
            "Cannot subscribe to \(name) (AX \(status.rawValue))."
        }
    }
}
