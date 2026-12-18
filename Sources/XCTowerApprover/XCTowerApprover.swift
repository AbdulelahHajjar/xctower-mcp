import Approver
import Foundation

@main
struct XCTowerApprover {
    @MainActor
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments == ["revision"] {
            print(Approver.revision)
            return
        }
        guard arguments.isEmpty || arguments == ["dump"] else { exit(2) }
        do {
            try Approver.run(dumpWindows: arguments == ["dump"])
        } catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(1)
        }
    }
}
