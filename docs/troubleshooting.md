# 🩺 Troubleshoot a connection

**If a tool call failed mid-action, check the workspace before retrying.** Xcode may have
acted already. XCTower never replays the request or quits Xcode to recover.

1. **Check settings** with `xctower doctor`. It checks developer tools, user registrations,
   duplicate servers, permissions, the helper and saved ownership. It never connects to Xcode
   or makes repairs. Optional features can stay off.
2. **Test Xcode** with a project open and focused. Run `xctower doctor --live` for a fresh
   connection without taking the lease. Verify the path before accepting any prompt.
3. Look for `connected`. Ask your agent to call `XcodeListWindows` and confirm the project
   path. If only the client fails, check [its settings and permissions](clients.md).

Both commands exit nonzero on failure. The live test allows 60 seconds for launch, queueing,
discovery and a workspace reply. Cleanup may take slightly longer. A cached tool list cannot pass.

**Using an earlier release?** Follow the **Live Xcode** instruction printed by your installed
`xctower doctor`. Use `xctower -h` for that version’s recovery command.

## If a connection is stuck

| Stage | Next step |
| --- | --- |
| `closed`, `launching` | Wait for a project window, then focus it. |
| `ambiguous` | Choose one running Xcode instance. |
| `queued` | Look for an earlier client’s Allow prompt. Check that client for unfinished work. |
| `initializing`, `discovering` | Check for a prompt and enable external agents in Xcode’s Intelligence settings. |
| `approver` | Run `xctower approver-status`. Check [Accessibility, enrollment and helper version](xcode-trust.md). |
| `unresolved` | Follow [stale prompt recovery](#stale-prompts). |
| `local` | Check access to `~/.xctower` and its logs. |
| `bridge` | Use full Apple Xcode with `mcpbridge`. |
| `failed`, `disconnected` | Check Xcode, external access and `shim.log`. Reconnect the affected client after fixing the cause. |
| `listing`, `invalid` | Focus a project and inspect the live listing. A response in an unknown format fails verification. |

## Stale prompts

An unanswered request keeps later clients waiting. Silence alone cannot tell you whether
a prompt is open. Releasing a [project lease](serialize.md) cannot clear it.

1. Find the original client. If abandoned, check for outstanding work before closing or
   reconnecting **its MCP connection**.
2. Inspect Xcode and decline any expired request. If you cannot confirm all prompts are gone,
   leave the connection blocked. Avoid restarting the helper or deleting lock files.
3. **Only after confirming the prompt is gone**, acknowledge the inspection and start a fresh check.

   ```sh
   xctower doctor --live --prompt-cleared
   ```

The command needs the exclusive startup lock. It cannot dismiss a dialog, override a live or
inconsistent requester, clear an uncertain press or accept an unknown record format.
If a [press was interrupted](xcode-trust.md#what-gets-approved), inspect Xcode yourself.
Wait for a live reply before sending another project action.

## Private diagnostics

Share only the failure summary from `xctower doctor --live`. It uses the macOS version, stage,
elapsed time and a fixed hint. **Keep raw logs private.** Older logs and window dumps may
contain paths or editor text.

- `~/.xctower/logs/shim.log` records bridge startup and discovery.
- `~/.xctower/logs/approver.log` records permissions, rejected requests and button presses.
  After `Scheduling one retry`, look for `Observing Xcode` or `Blocked:`.
- To compare accessible and visible window counts without reading editor text, run
  `"$HOME/Library/Application Support/XCTower/xctower-approver" dump`.
  [Update the helper](xcode-trust.md#update-or-remove-the-helper) first if you use an older version.

XCTower restricts its log directory and files to your account. If it can’t secure a log,
check ownership and permissions under `~/.xctower`. Use regular files without links.

## Startup lock

Each client keeps a local stdio server and its own bridge to the running Xcode process.
The server answers initialization locally. It waits for valid Xcode initialization and a
usable tool list before forwarding project calls.

- **One client starts at a time.** Before launching a bridge, XCTower records both process IDs,
  start times and a unique attempt in `trust.lock`. A busy lock means wait. An inaccessible
  lock is an error. A filesystem unlock event wakes waiters without granting a project lease.
- **A reply resolves uncertainty.** A usable catalog or a failure before spawn clears
  the record. A crash or ambiguous handshake failure can leave a block for this Xcode lifetime.
  A late reply can resume discovery and wake waiters. Restart older clients after an upgrade
  so all respect the same record.
- **A disconnect ends the attempt.** XCTower drains final replies before handling EOF,
  preserves client IDs even when the bridge needs numeric IDs, and ignores obsolete replies.
  If Xcode exits, pending actions report an uncertain result.

[Event timing and limits](events.md) · [Back to XCTower](../README.md)
