extension ClientConnection {
    enum Action: String, Sendable {
        case add = "Add Xcode connection"
        case migrate = "Switch from Apple’s MCP"
        case repair = "Repair XCTower path"
        case configured = "Already using XCTower"
    }
}
