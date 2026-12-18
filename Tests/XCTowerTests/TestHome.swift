import Foundation
@testable import XCTower

final class TestHome {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("XCTower & Tests \(UUID())")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    func lease(_ pid: pid_t = getpid()) -> Lease {
        Lease(directory: url.appendingPathComponent("leases"), pid: pid)
    }

    func project(_ name: String) throws -> URL {
        let path = url.appendingPathComponent(name + ".xcworkspace")
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
        return path
    }
}
