// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "XCTower",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "xctower", targets: ["XCTower"]),
        .executable(name: "xctower-approver", targets: ["XCTowerApprover"])
    ],
    targets: [
        .target(name: "CTerminal", linkerSettings: [.linkedLibrary("ncurses")]),
        .target(name: "Core"),
        .target(name: "Approver", dependencies: ["Core"], path: "Sources/approver"),
        .executableTarget(
            name: "XCTower",
            dependencies: ["Core", "CTerminal"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", Context.packageDirectory + "/Resources/Info.plist"
                ])
            ]
        ),
        .executableTarget(
            name: "XCTowerApprover",
            dependencies: ["Approver"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", Context.packageDirectory + "/Resources/Approver.plist"
                ])
            ]
        ),
        .testTarget(name: "XCTowerTests", dependencies: ["XCTower", "Core"]),
        .testTarget(name: "ApproverTests", dependencies: ["Approver", "Core"])
    ]
)
