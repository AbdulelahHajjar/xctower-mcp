import Foundation

/// One connection covers one startup. The peer PID comes from XPC.
/// A zero attempt checks service access without authorizing any request.
@objc(XCTowerApprovalService)
package protocol ApprovalService {
    func prepare(
        _ revision: Int,
        xcode: Int32,
        attempt: Int64,
        reply: @escaping @Sendable (String) -> Void
    )
}
