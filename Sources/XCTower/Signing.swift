import Foundation
import Security

enum Signing {
    static func run(
        _ executable: String,
        _ arguments: [String],
        capture: Bool = false,
        input: FileHandle? = nil,
        output: FileHandle? = nil
    ) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        if let input { process.standardInput = input }
        if let output {
            // OpenSSL writes key generation progress to stderr. Show it only on failure.
            process.standardOutput = output
            process.standardError = pipe
        } else if capture {
            process.standardOutput = pipe
        }
        try process.run()
        let data = capture || output != nil ? pipe.fileHandleForReading.readDataToEndOfFile() : Data()
        process.waitUntilExit()
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            if output != nil { FileHandle.standardError.write(data) }
            throw Failure("\(executable) failed (status \(process.terminationStatus)).")
        }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isFingerprint(_ value: String) -> Bool {
        value.count == 40 && value.allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    static func createIdentity(in keychain: URL) throws -> String {
        let name = "XCTower Local Development"
        let identities = ["find-identity", "-p", "codesigning", keychain.path]
        let existing = try run("/usr/bin/security", identities, capture: true)
        guard existing.contains("\"\(name)\"") == false else {
            throw Failure("Found an existing \(name) identity. Select its fingerprint as described in the README.")
        }

        // security import needs a seekable file. Keep the unencrypted key in an
        // anonymous file and pass its descriptor directly between the tools.
        guard let temporary = tmpfile() else { throw Failure("Cannot prepare temporary signing storage.") }
        defer { fclose(temporary) }
        let material = FileHandle(fileDescriptor: fileno(temporary), closeOnDealloc: false)
        FileHandle.standardError.write(Data("Creating \(name) in your login keychain.\n".utf8))
        _ = try run(
            "/usr/bin/openssl",
            [
                "req", "-x509", "-newkey", "rsa:3072", "-nodes", "-sha256", "-days", "3650",
                "-subj", "/CN=\(name)", "-addext", "basicConstraints=critical,CA:FALSE",
                "-addext", "keyUsage=critical,digitalSignature", "-addext", "extendedKeyUsage=critical,codeSigning",
                "-keyout", "/dev/stdout"
            ],
            output: material
        )
        try material.seek(toOffset: 0)
        let digest = try run(
            "/usr/bin/openssl",
            ["x509", "-noout", "-fingerprint", "-sha1"],
            capture: true,
            input: material
        )
        let fingerprint = String(digest.split(separator: "=").last ?? "").replacingOccurrences(of: ":", with: "")
        guard isFingerprint(fingerprint) else { throw Failure("Cannot identify the new certificate.") }

        // Keychain uses the input filename as the key name in consent dialogs.
        let files = FileManager.default
        let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { rmdir(directory.path) }
        let label = directory.appendingPathComponent("\(name).pem")
        try files.createSymbolicLink(atPath: label.path, withDestinationPath: "/dev/stdin")
        defer { unlink(label.path) }
        try material.seek(toOffset: 0)
        _ = try run(
            "/usr/bin/security",
            ["import", label.path, "-k", keychain.path, "-f", "pemseq", "-x", "-T", "/usr/bin/codesign"],
            input: material
        )
        guard try run("/usr/bin/security", identities, capture: true).contains(fingerprint) else {
            throw Failure("The imported identity is unavailable for code signing. Check your login keychain.")
        }
        return fingerprint
    }

    static func signingSelection(home: URL, selfSign: Bool) throws -> String? {
        let files = FileManager.default
        let state = home.appendingPathComponent(".xctower")
        let preference = state.appendingPathComponent("signing-identity")
        for url in [state, preference] {
            if (try? files.destinationOfSymbolicLink(atPath: url.path)) != nil {
                throw Failure("Refusing to use a symbolic link at \(url.path).")
            }
        }
        try files.createDirectory(at: state, withIntermediateDirectories: true)
        do {
            let saved = try String(contentsOf: preference, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
            if selfSign, isFingerprint(saved) {
                throw Failure("An Apple signing identity is already selected in \(preference.path). Remove --self-sign to keep it.")
            }
            return saved
        } catch {
            let reason = error as NSError
            guard reason.domain == NSCocoaErrorDomain, reason.code == NSFileReadNoSuchFileError else { throw error }
            guard selfSign else { return nil }
            let keychain = home.appendingPathComponent("Library/Keychains/login.keychain-db").resolvingSymlinksInPath()
            let fingerprint = try createIdentity(in: keychain)
            let selection = "local:\(fingerprint)"
            try Data("\(selection)\n".utf8).write(to: preference, options: .withoutOverwriting)
            let message = "If Keychain asks, verify that codesign is requesting the XCTower Local Development key.\n"
            FileHandle.standardError.write(Data(message.utf8))
            return selection
        }
    }

    static func signedHash(of file: URL, matching requirement: SecRequirement) -> Data? {
        var code: SecStaticCode?
        var info: CFDictionary?
        let strict = SecCSFlags(rawValue: kSecCSStrictValidate)
        guard SecStaticCodeCreateWithPath(file as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, strict, requirement) == errSecSuccess,
              SecCodeCopySigningInformation(code, [], &info) == errSecSuccess else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoUnique as String] as? Data
    }

    static func sign(_ executable: URL, selection: String, identifier: String, installed: URL) throws {
        let files = FileManager.default
        let localPrefix = "local:"
        let local = selection.hasPrefix(localPrefix)
        let identity = local ? String(selection.dropFirst(localPrefix.count)) : selection
        guard isFingerprint(identity) else {
            throw Failure("Expected a SHA-1 fingerprint, optionally prefixed with local:, in ~/.xctower/signing-identity.")
        }

        let anchor = local ? "anchor = H\"\(identity)\"" : "anchor apple generic"
        let rule = "identifier \"\(identifier)\" and \(anchor) and certificate leaf = H\"\(identity)\""
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess, let requirement else {
            throw Failure("Cannot create a code-signing requirement for the selected certificate.")
        }
        if signedHash(of: executable, matching: requirement) == nil {
            var options = ["--force", "--sign", identity]
            if local { options.append("--timestamp=none") }
            do {
                _ = try run("/usr/bin/codesign", options + [executable.path])
            } catch {
                throw Failure("\(error.localizedDescription) Check Keychain access and the fingerprint in ~/.xctower/signing-identity, then retry setup.")
            }
        }

        // SwiftPM may relink identical code. Reuse the verified signature so a new signing
        // time alone doesn't restart the approver or change the installed file.
        if let hash = signedHash(of: executable, matching: requirement),
           signedHash(of: installed, matching: requirement) == hash,
           files.contentsEqual(atPath: installed.path, andPath: executable.path) == false {
            _ = try run("/bin/cp", ["-p", installed.path, executable.path])
        }
        _ = try run("/usr/bin/codesign", ["--verify", "--strict", "-R=\(rule)", executable.path])
    }
}
