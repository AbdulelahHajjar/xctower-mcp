# 🛠️ Contribute to XCTower

Reproductions on different Macs, Xcode versions and MCP clients are especially useful.
For an unexpected approval or data exposure, [send a private report](SECURITY.md).

## Report a bug

[Open an issue](https://github.com/AbdulelahHajjar/xctower-mcp/issues/new) with the smallest
example you can reproduce using a disposable project.

- Include your Mac model, macOS, Xcode, agent versions and install method.
- Say whether Xcode or the agent started first and which optional features were on.
- Include the expected and actual result. Review the [failure summary](docs/troubleshooting.md#private-diagnostics)
  before sharing. Leave out raw logs, personal paths and client settings.

## Send a change

1. Fork the repo and create a branch from `main`. Check the [requirements](README.md#requirements).
2. Keep the change focused. Add a regression test when fixing a bug.
3. If you change the helper or shared code, bump `ApprovalInstallation.revision` in
   [ApprovalInstallation.swift](Sources/Core/ApprovalInstallation.swift).
4. Run the [local checks](docs/testing.md#local-checks). For live tests, use a separate
   account with disposable projects.
5. Open a pull request describing the behavior and what you tested. Call out changes to
   permissions, signing, client settings or project ownership.

[Homebrew formula](https://github.com/SevenBitsTools/homebrew-tap) · [Back to XCTower](README.md)
