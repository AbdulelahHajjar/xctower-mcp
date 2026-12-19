# 🔐 Report a security issue

[Send a private report on GitHub](https://github.com/AbdulelahHajjar/xctower-mcp-proxy/security/advisories/new)
if XCTower approves an unexpected prompt, connects to the wrong process, exposes private
data or lets a session act on another project. Keep the details out of public issues.

## What to include

- XCTower version or commit, install method, macOS, Xcode and client versions.
- Whether Auto Approve or Serialize was enabled and which permissions you granted.
- What you expected, what happened and the smallest example using a disposable project.

**Remove identifying details.** Leave out source code from real projects, credentials,
configuration files, raw logs, screenshots of your workspace and Accessibility dumps.

## If an approval surprises you

1. Revoke **xctower-approver** in **System Settings → Privacy & Security → Accessibility**.
2. Stop the affected agent sessions and inspect Xcode for pending requests and changes.
   Revoking permission cannot undo an action Xcode already accepted.
3. Use `xctower detach-approver` to return to manual approval.

Security fixes target the latest source preview. Review [what gets approved](docs/xcode-trust.md#what-gets-approved)
before enabling the helper again.

[Report a Homebrew packaging issue privately](https://github.com/SevenBitsTools/homebrew-tap/security/advisories/new) · [Back to XCTower](README.md)
