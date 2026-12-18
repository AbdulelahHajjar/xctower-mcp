# 🔌 Set up your agents

Run `xctower setup` in an interactive terminal from any directory. Choose Claude Code, Codex
or both. You can also [edit your MCP settings manually](#manual-configuration).

## Review the changes

1. Use the arrows and **Space** to select the agents to change. Agents marked
   **Already using XCTower** keep their settings.
2. Check what will change. Setup can add Xcode MCP, switch from Apple’s bridge or repair
   an XCTower path. Updates keep the server name and change only the command and arguments.
3. Review and apply, then reconnect the affected clients. Existing chats can keep the old process.
4. Open a project in Xcode. Ask each agent to call `XcodeListWindows` and confirm the full path.

Use **Enter** to continue, **Esc** to go back and **Page Up / Page Down** to scroll.
**Q** quits without writing before you apply. Set `NO_COLOR` for plain output.

<details>
<summary>What setup reads and writes</summary>

- Setup finds `claude` and `codex` on `PATH` and in common install locations.
  It respects `CLAUDE_CONFIG_DIR` and `CODEX_HOME`.
- It reads user settings only. It never scans projects, enumerates apps or starts
  configured MCP servers. A project override can still take precedence.
- Codex works on a private temporary copy of your TOML settings. For a new Claude Code
  connection, Claude creates a user entry in an empty temporary home. XCTower inserts
  only that entry.
- If settings change during review, rescan. Resolve duplicate, disabled or custom entries
  in the client. Keep unrelated servers named `xcode` intact.

</details>

## Manual configuration

Replace `/Users/you/bin/xctower` with your installed path. For Homebrew, get the stable path
with `echo "$(brew --prefix sevenbitstools/tap/xctower)/bin/xctower"`.

If you already have an Xcode MCP entry, keep its name and update its command and arguments
in place. Otherwise add the entry below. Reconnect the client after saving.

**Claude Code** · `~/.claude.json` by default. Other JSON clients can use the same entry.

```json
{
  "mcpServers": {
    "xcode": {
      "command": "/Users/you/bin/xctower",
      "args": ["serve"]
    }
  }
}
```

**Codex** · `~/.codex/config.toml`

```toml
[mcp_servers.xcode]
command = "/Users/you/bin/xctower"
args = ["serve"]
```

## Codex permissions

Codex controls tool use separately from Xcode’s **Allow** prompt. If `codex exec` reports
`interactive approval is unavailable in exec mode`, you can approve just the window listing
for one invocation. The tool result includes local project paths.

Replace `xcode` if your server has a different name.

```sh
codex exec -c 'mcp_servers.xcode.tools.XcodeListWindows.approval_mode="approve"' \
  'Call XcodeListWindows and report whether Xcode answered.'
```

For unattended tasks, review [Codex’s per-tool settings](https://developers.openai.com/codex/config-reference/).
[Serialize](serialize.md) also needs shell access to `xctower take` and `xctower release`.

## Missing tools?

XCTower sends `notifications/tools/list_changed` to clients that refresh their tools.
For Codex, `~/.xctower/tool-catalog.json` caches complete tool definitions only.
It contains no arguments or results.

On first use or after upgrading Xcode, open a project, allow discovery and start a fresh
client session if needed. A live tool call confirms that Xcode is responding.

[Diagnose a connection](troubleshooting.md) · [Back to XCTower](../README.md)
