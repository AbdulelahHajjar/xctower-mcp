import Foundation

let usage = """
Usage: swift setup.swift [--self-sign] [--auto-approve | --no-auto-approve] [--lease | --no-lease]
  --self-sign  Create or reuse a local signing identity in Keychain for source builds.
  Omitted settings keep their previous values. New installs default to ad hoc
  signing, manual approval and no lease.
"""

func failure(_ message: String) -> NSError {
    NSError(domain: "XCTowerSetup", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
}

func installArguments(_ arguments: [String]) throws -> [String] {
    let groups = [["--self-sign"], ["--auto-approve", "--no-auto-approve"], ["--lease", "--no-lease"]]
    var seen = Set<Int>()
    for argument in arguments {
        guard let group = groups.firstIndex(where: { $0.contains(argument) }),
              seen.insert(group).inserted else { throw failure(usage) }
    }
    return arguments.filter { $0 != "--self-sign" }
}

func run(
    _ executable: String,
    _ arguments: [String],
    capture: Bool = false
) throws -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    let pipe = Pipe()
    if capture {
        process.standardOutput = pipe
    }
    try process.run()
    let data = capture ? pipe.fileHandleForReading.readDataToEndOfFile() : Data()
    process.waitUntilExit()
    guard process.terminationReason == .exit, process.terminationStatus == 0 else {
        throw failure("\(executable) failed (status \(process.terminationStatus)).")
    }
    return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}

do {
    let arguments = Array(CommandLine.arguments.dropFirst())
    if arguments == ["--help"] || arguments == ["-h"] {
        print(usage)
        exit(0)
    }
    let install = try installArguments(arguments)
    let root = URL(fileURLWithPath: #filePath).standardizedFileURL.deletingLastPathComponent()
    let build = ["build", "--package-path", root.path, "-c", "release"]
    _ = try run("/usr/bin/swift", build)
    let path = try run("/usr/bin/swift", build + ["--show-bin-path"], capture: true)
    guard path.hasPrefix("/") else { throw CocoaError(.fileNoSuchFile) }
    let executable = URL(fileURLWithPath: path).appendingPathComponent("xctower")
    for name in ["xctower", "xctower-approver"] {
        let file = URL(fileURLWithPath: path).appendingPathComponent(name)
        _ = try run("/usr/bin/codesign", ["--force", "--sign", "-", file.path])
    }
    let flags = arguments.contains("--self-sign") ? ["--self-sign"] : []
    _ = try run(executable.path, ["install", "--source"] + flags + install)
} catch {
    FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
    exit(1)
}
