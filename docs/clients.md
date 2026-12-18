# 🔌 Connect your agents

Run `xctower setup` in an interactive terminal from any directory. To change just one
connection, choose the matching command.

| Client | Command |
| --- | --- |
| Claude Code | `xctower connect claude` |
| Codex | `xctower connect codex` |

## Review the changes

1. Choose the clients to connect. New selections start unchecked.
2. Add a server or switch an existing Apple connection. Switching keeps the server name
   and changes only the executable and arguments.
3. Review and apply, then reconnect the affected clients. Existing chats can keep the old process.
4. Open a project and press **T** on the wizard summary for a live test.
   In each client, ask for `XcodeListWindows` and confirm the full project path.

Use **arrows** and **Space** to choose, **Enter** to continue, **Esc** to go back and
**Page Up / Page Down** to scroll. **Q** quits without writing before you apply.
Set `NO_COLOR` for plain output.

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

Use the absolute CLI path from Homebrew or the source installer in place of
`/Users/you/bin/xctower`. Keep `serve` as a separate argument. Merge the entry into
your existing settings and reconnect.

**JSON clients, including Claude Code**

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
