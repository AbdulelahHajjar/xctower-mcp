<p align="center">
  <img src="docs/assets/xctower.png" width="128" height="128" alt="XCTower control tower with a glowing terminal prompt">
</p>

# XCTower

Keep Claude Code and Codex connected to Xcode MCP across project switches and Xcode restarts.

[Install](#install-with-homebrew) · [Connect an agent](docs/clients.md) · [Troubleshoot](docs/troubleshooting.md) · [Test results](docs/reliability.md)

**30-second demo** · [Download MP4 (2 MB)](https://github.com/AbdulelahHajjar/xctower-mcp/releases/download/v0.1.0/XCTower-demo.mp4)

Claude Code and Codex start before Xcode. Five projects open, Auto Approve handles
the prompts and both agents name all five without a manual reconnect.

https://github.com/user-attachments/assets/ace6027b-a69f-4a53-ad6c-7c3b6104431b

## ✨ What you can do

- 🔌 **Start with Xcode closed.** Open a project when you’re ready. XCTower connects for you.
- 🪄 **[Auto Approve](docs/xcode-trust.md)** handles verified Xcode access prompts while you’re away.
- 🚦 **[Serialize](docs/serialize.md)** lets sessions take turns in Xcode while you keep editing code.
- 🩺 **[Doctor](docs/troubleshooting.md)** finds duplicate servers, missing permissions and setup issues.

> [!IMPORTANT]
> **Source preview.** Homebrew builds XCTower on your Mac. Auto Approve and Serialize
> are off by default. The helper recognizes English Xcode prompts only.
> [See tested configurations](docs/reliability.md).

## Install with Homebrew

### Requirements

- macOS 26 or later and full Xcode 26.3 or later with Swift 6.2+ and `mcpbridge`.
- In **Xcode → Settings → Intelligence**, enable
  [Allow External Agents to Use Xcode Tools](https://developer.apple.com/documentation/xcode/giving-external-agents-access-to-xcode).

### Set up your first session

Review the [Homebrew formula](https://github.com/SevenBitsTools/homebrew-tap/blob/main/Formula/xctower.rb)
before installing. Prefer to skip Homebrew? [Use the source installer](docs/source.md).

```sh
brew install sevenbitstools/tap/xctower
xctower setup
```

**Start with manual approval.** Auto Approve requires Accessibility and runs a helper at login.
Every client using a trusted installation shares approval, including after updates.
[Review its permissions](docs/xcode-trust.md) before enabling it.

1. Choose **Claude Code**, **Codex** or both. Setup can add a connection or switch an existing one.
2. For a first run, choose **Setup later** for Auto Approve and let sessions work in parallel.
3. Review the changes, apply them and reconnect the affected clients.

### Check your connection

Open a project in Xcode and bring its window to the front. Run a live check in your terminal.

```sh
xctower check
```

Verify the request before clicking **Allow**. Look for `connected`. Then ask your agent
to call `XcodeListWindows` and confirm the project path. Each client has its own connection.

## 🧭 Quick reference

| I want to… | Run |
| --- | --- |
| [Diagnose my setup](docs/troubleshooting.md) | `xctower doctor` |
| Test a live Xcode connection | `xctower check` |
| [Connect one agent](docs/clients.md) | `xctower connect claude` or `xctower connect codex` |
| [Check Accessibility](docs/xcode-trust.md) | `xctower approver-status` |
| Return to manual approval | `xctower detach-approver` |
| [See who has Xcode](docs/serialize.md) | `xctower status` |
| List commands | `xctower -h` |

## Upgrade or remove

- **Upgrade** with `brew upgrade sevenbitstools/tap/xctower`. Reconnect existing sessions.
  If XCTower reports an older helper, [review and update it](docs/xcode-trust.md#update-or-remove-the-helper).
- **Remove** the helper first with `xctower detach-approver` if attached. Revoke its Accessibility
  grant separately. Then run `brew uninstall sevenbitstools/tap/xctower`.
- **Already uninstalled?** Homebrew leaves your settings, keys and LaunchAgents in place.
  Reinstall the formula to detach a leftover helper.

## 📚 More guides

- [Manual client settings](docs/clients.md#manual-configuration) · [Codex permissions](docs/clients.md#codex-permissions)
- [Local signing](docs/source.md#local-development-signing) · [How reconnects work](docs/events.md)
- [Run the tests](docs/testing.md) · [Release checklist](todo.md)
- [Contribute](CONTRIBUTING.md) · [Report a security issue privately](SECURITY.md)

## License

[MIT](LICENSE)
