<p align="center">
  <img src="docs/assets/xctower.png" width="128" height="128" alt="XCTower logo">
</p>

# XCTower

XCTower keeps Claude Code and Codex connected to Xcode MCP across project
switches and Xcode restarts. If you start an agent first, XCTower waits for
you to open Xcode.

**30-second demo** · Both agents start with Xcode closed, then name all five
open projects without a manual reconnect. [Auto Approve](#automatic-approval)
handles Xcode’s access prompts.

https://github.com/user-attachments/assets/ace6027b-a69f-4a53-ad6c-7c3b6104431b

**Experimental preview.** Start with manual approval. The optional helper recognizes
English Xcode prompts. See [test results and limits](docs/reliability.md).

Use macOS 26 or later and full Xcode 26.3 or later with Swift 6.2+ and
`mcpbridge`. In Xcode → Settings → Intelligence, allow external agents to
use Xcode tools while Xcode is open. See [Apple’s setup guide](https://developer.apple.com/documentation/xcode/giving-external-agents-access-to-xcode).

## Install with Homebrew

While the repositories are private, Git needs read access to both the
[SevenBits tap](https://github.com/SevenBitsTools/homebrew-tap) and this repository.

```sh
brew install sevenbitstools/tap/xctower
xctower setup
```

Homebrew installs the CLI and an inactive helper. Review the formula if Homebrew
asks for trust. The optional full-screen setup runs in your terminal from any
directory. It shows the proposed changes before you apply them.

1. **Connect your agents.** Choose Claude Code, Codex or both. XCTower can add its
   own Xcode connection or switch an existing Apple connection. You can start
   without configuring Apple’s MCP first. All changes start unchecked.
2. **🪄 XCTower Auto Approve** can handle matching Xcode access prompts while you
   step away. The default is manual approval. Only enable it if you’re comfortable
   granting [Accessibility to the helper](#automatic-approval).
3. **🚦 XCTower Serialize** lets sessions [take turns](#take-turns-with-xcode).
   Even two chats in the same agent can compete for Xcode. Leave this off to
   allow parallel sessions.
4. **Review and apply.** Reconnect changed clients. With a project open, press
   **T** on the summary to test a fresh connection. Xcode may ask for approval.

Use the arrows and Space to choose, Enter to continue, Escape to go back and
Page Up or Page Down to scroll. Before applying, Q quits without writing.
Reruns read current settings. The wizard needs a terminal with an interactive
keyboard and screen. Set `NO_COLOR` for plain output.

### Run one step independently

| Command | What it does |
|---|---|
| `xctower -h` | List commands and recovery options. |
| `xctower connect claude` or `xctower connect codex` | Review a change to one client’s user settings. |
| `xctower doctor` | Inspect the installation, user connections, duplicate entries, helper, Accessibility, ownership and pending approvals. |
| `xctower attach-approver` | Sign and start the helper for your account, or verify an existing installation. |
| `xctower approver-status` | Verify the installed helper and ask it about Accessibility. |
| `xctower detach-approver` | Return to manual approval and remove the helper. |
| `xctower setup --lease` or `xctower setup --no-lease` | Enable or disable Serialize. Finish active work first, then reconnect clients. |
| `xctower check` | Ask Xcode for a live workspace reply. |

Doctor never makes repairs or connects to Xcode. A disabled optional feature or
an unconfigured client is fine. A failed check exits nonzero with guidance.
[Manual configuration](#connect-a-client) is available for other clients.

### Upgrade or remove

Run `brew upgrade sevenbitstools/tap/xctower`. New connections use the new CLI.
Existing sessions keep their process until they reconnect. An ordinary CLI
upgrade leaves the enrolled helper alone. If XCTower reports an older helper,
review the changes and run `xctower attach-approver` again. A newer helper
requires updating the CLI. Project switching can require Automation permission.

To return to manual approval, run `xctower detach-approver`. Do this before
`brew uninstall sevenbitstools/tap/xctower` if you attached the helper. Homebrew
leaves per-user settings, keys and LaunchAgents alone. If you forgot to detach,
reinstall the formula and detach. Revoke Accessibility separately in System
Settings. The helper cannot approve without the enrolled installation.

If `command -v xctower` finds an older copy, use the Homebrew command printed
during installation. For example, to attach the Homebrew copy explicitly, run
`"$(brew --prefix sevenbitstools/tap/xctower)/bin/xctower" attach-approver`.
Switching installations requires checking your existing trust settings first.

## Install from source

```sh
git clone https://github.com/AbdulelahHajjar/xctower-mcp.git
cd xctower-mcp
swift setup.swift
~/bin/xctower setup
```

This builds and installs `~/bin/xctower` for your account. A fresh install uses
ad hoc signing, asks you to approve connections in Xcode and lets clients work
without a lease. You can try it without creating a certificate or granting
Accessibility.

For a consistent local identity on the source CLI, use
`swift setup.swift --self-sign`. The helper uses a separate executable identity.
See [local development signing](#local-development-signing).

### Check your connection

Open a project in Xcode and bring its window to the front. Then run

```sh
~/bin/xctower check
```

If Xcode asks, verify the request and click Allow. Look for `connected`,
then [connect your client](#connect-a-client). The check opens its own
connection, waits up to one minute for a live workspace listing and leaves
Xcode open. It never takes the lease.

If the check fails, decline any leftover prompt from that attempt and follow
the [recovery steps](docs/xcode-trust.md#if-a-connection-is-stuck). You can
share the failure summary. Keep raw logs and window dumps private.

### Choose your options

Each option works independently. You can combine them on the first install
or add them later.

- `--self-sign` creates or reuses a local signing identity for source builds.
- `--lease` lets [one agent at a time](#take-turns-with-xcode) control Xcode.
- `--auto-approve` runs a background service that clicks Allow for recognized
  Xcode requests. **Every client using a trusted executable shares approval.**
  Read [what the service can approve](#automatic-approval) before enabling it.

To enable all three, run

```sh
swift setup.swift --self-sign --auto-approve --lease
```

Grant [Accessibility to the helper](#automatic-approval). Run
`~/bin/xctower check` again with a project open.

### Update

Finish active Xcode work and release the lease first. From the checkout, run

```sh
git pull --ff-only
swift setup.swift
```

Setup remembers your signing identity, approval setting and lease. A CLI-only
update leaves a matching approval helper running. Restart each client’s MCP
connection after updating and use its new server PID.

Use `--no-auto-approve` or `--no-lease` to turn a feature off. Disabling
approval removes its LaunchAgent and keeps your trust list. Revoke Accessibility
separately in System Settings if you no longer need it.

### Local development signing

With the default ad hoc signature, rebuilding XCTower can make macOS ask you to
renew its Automation grant. **Self-signing lets you reuse the same certificate
across updates, without an Apple Developer account or a paid membership.** On
our [test Mac](todo.md), Accessibility stayed enabled across two different
self-signed builds of the combined CLI. The separate helper needs its own
grant. Homebrew keeps its CLI unchanged when you attach the helper.

```sh
swift setup.swift --self-sign
```

Attaching the helper uses the same signing preference as source builds. It
does not require an Apple account or a separate source checkout.

1. On first use, setup creates **XCTower Local Development** in your login
   keychain. It imports the private key as non-exportable and saves only the
   certificate fingerprint in `~/.xctower/signing-identity`.
2. Setup authorizes Apple’s `codesign` tool to use this key. Other programs
   running as you can also invoke `codesign`. If Keychain prompts you during
   setup, verify the tool and key name. **Allow** authorizes this use.
   **Always Allow** lets `codesign` reuse the key without asking each time.
3. Later runs of `swift setup.swift` use that fingerprint and verify the
   signature before installing. Only build source you trust. Updates can
   inherit permissions you granted to the earlier build.

Self-signing leaves system trust settings unchanged. It neither grants
Accessibility nor enables automatic approval. Keep these builds local.
[Distributing a binary](docs/reliability.md#distribution) requires separate signing.

<details>
<summary>Use an existing certificate or recover a missing signing preference</summary>

If signing fails, setup leaves the installed CLI in place. If you canceled a
Keychain prompt, retry `swift setup.swift`. If the key is missing, check your
login keychain. Setup will not silently replace a saved identity or select a
certificate by name. A self-signed identity can appear as `CSSMERR_TP_NOT_TRUSTED`.
Leave its trust settings alone. Setup checks the exact certificate directly.

To choose an existing self-signed code-signing identity, run
`security find-identity -p codesigning`. Verify that the key is yours. Replace
the placeholder with its 40-character SHA-1 fingerprint. The `local:` prefix
requires that exact certificate as both the signer and the root.

```sh
mkdir -p ~/.xctower
printf 'local:%s\n' 'YOUR_CERTIFICATE_FINGERPRINT' > ~/.xctower/signing-identity
swift setup.swift
```

For an Apple Development identity, use `security find-identity -v -p codesigning`
and save the fingerprint **without** `local:`. Check the team before using an
organization’s certificate. Run `swift setup.swift` without `--self-sign` to
keep that choice.

To return the source CLI to ad hoc signing, detach the helper first. Then remove `~/.xctower/signing-identity` and rerun
`swift setup.swift`. This leaves the key in Keychain. To select it again, follow
the fingerprint steps above.

</details>

## Connect a client

Setup looks for the `claude` and `codex` executables on PATH in common
installation directories. It reads user settings only, respecting
`CLAUDE_CONFIG_DIR` and `CODEX_HOME`. It does not inspect project overrides,
enumerate apps or launch your configured MCP servers. A project may override
the connection you saved.

The CLI uses a private temporary directory to ask Codex to read or update a
copy of your TOML settings. For a new Claude Code connection it asks Claude
to create a user-scoped entry in an empty temporary home. Only the selected
entry is inserted. Switching preserves the name and changes just the executable
and arguments. If another program edits the file during review, rescan it.
Resolve duplicate, disabled or custom entries in your client. Never replace
an unrelated server named `xcode` to make room.

### Manual configuration

Use the absolute executable path printed by Homebrew or the source installer.
Replace the example path below with that path and pass `serve` as a separate
argument. For a client with JSON configuration, including Claude Code,
add the following server.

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

For Codex, add this to `~/.codex/config.toml`.

```toml
[mcp_servers.xcode]
command = "/Users/you/bin/xctower"
args = ["serve"]
```

Ask the client to call `XcodeListWindows` and confirm the exact project path.
The earlier check tested a separate connection. Each client needs its own.
Approve the connection in Xcode if prompted. The MCP handshake proves
only that XCTower is listening. A live tool response proves Xcode is answering.

Clients that refresh tools receive a change notification. For Codex, XCTower also
caches complete tool definitions in `~/.xctower/tool-catalog.json`. It never
stores tool arguments or results in this cache. If tools are missing on first
use or after an Xcode update, open a project, allow discovery and start a fresh
client session. Calls always need a live workspace.

### Codex permissions

XCTower Auto Approve handles Xcode’s **Allow** prompt. Codex separately decides
which MCP tools it can call. A successful `xctower check` can still be followed by
`interactive approval is unavailable in exec mode` in `codex exec`.

For a one-off connection check, this example lets Codex list open Xcode
workspaces for that invocation. The result includes local project paths.

```sh
codex exec -c 'mcp_servers.xcode.tools.XcodeListWindows.approval_mode="approve"' \
  'Call XcodeListWindows and report whether Xcode answered.'
```

Replace `xcode` with your server name if it differs. The override leaves other
tools’ permissions unchanged. For unattended work, review the
[Codex per-tool settings](https://developers.openai.com/codex/config-reference/)
for the specific tools the task needs. Serialize also requires permission to
run `xctower take` and `xctower release` in the shell.

## Take turns with Xcode

With `--lease`, the MCP instructions give each connection its own server PID.
Use that exact ID in the same session. For example, a server with PID 12345 uses
these commands.

```sh
xctower take MyApp.xcodeproj --pid 12345
xctower status
# Use the Xcode MCP tools.
xctower release --pid 12345
```

- Take waits for the current holder, then opens the requested project or workspace.
  Once it succeeds, call `XcodeListWindows` and wait for the result. Match the full
  `workspacePath` and use that row’s `tabIdentifier` for project tools. Repeat
  after switching windows or reconnecting.
- Only the owner may make project calls. Other sessions can still use
  `XcodeListWindows` and `DocumentationSearch`. A project call without ownership
  fails immediately. Direct calls to Apple's bridge bypass this coordination.
- The lease belongs to the server process. Restarting Xcode keeps that process
  alive. A dead server frees its turn on the next check. If opening fails, read
  the error to see whether you still hold Xcode. Release after any build or run
  has finished.
- `hold --pid 12345` reserves Xcode without opening a project. Use `hold --force`
  with the new server PID only for a deliberate transfer. A transfer cannot
  cancel actions that Xcode has already accepted. Check the holder before using
  `release --force` to clear damaged state.

XCTower may stop the active scheme and close a previous agent project with saving
enabled when its windows still match the record. Manually opened, reopened or
extended projects stay open. macOS may ask for Automation access. An unanswered
trust prompt never causes XCTower to quit Xcode.

## Automatic approval

The [helper](Sources/approver) starts for your account and at each login.
It listens for Xcode window events, examines access prompts and clicks Allow
only for verified requests. Accessibility grants broader control over your Mac.
**All clients using the trusted installation share approval, including after
updates.** You can inspect the code first and enable it later.

The wizard signs the helper locally and may ask for Keychain access. It waits
up to five minutes for Accessibility. The helper itself must report access
before Continue works. **Q** leaves the helper installed and skips remaining
changes. To return to manual approval, choose **M** and confirm removal.
The standalone `xctower attach-approver` command exits nonzero if the helper
needs access. Grant it, then rerun the same command to verify. A running helper
can start approving matching connections as soon as it has permission.

Only the signed `xctower-approver` helper needs Accessibility. Enable it in
System Settings → Privacy & Security → Accessibility. If missing, click +,
press ⌘⇧G and enter the following path.

```text
~/Library/Application Support/XCTower/xctower-approver
```

Run `xctower approver-status` to check the helper’s live reply and grant.
Run `xctower check` with a project open to verify an actual Xcode connection.
A connection that needs no prompt cannot exercise automatic approval.
When migrating from the combined CLI, finish old MCP connections first,
grant the new helper access, verify the connection and revoke the old CLI’s
Accessibility grant.

The helper reads `trustedPaths` in `~/.xctower/config.json` for each request.
First attachment enrolls the exact source CLI or the formula’s stable opt path.
Keep this entry and its directories under your control. An empty list approves
nothing. Explicit custom paths trust every client using those executables.
The helper checks Xcode’s signature, one English dialog, one Allow button and
a matching process. XCTower itself must also own a live startup. See
[trust and recovery](docs/xcode-trust.md) before changing the list.

## Troubleshooting and development

See [connections, permissions and ownership](docs/xcode-trust.md) for the behavior
behind these checks. Logs are in `~/.xctower/logs/`. Set `XCTOWER_DEBUG=1`
to log bridge events to stderr. The same setting on the approval process logs
Accessibility registration and event details. The default service leaves it off.
If a connection fails during an action, inspect the workspace before retrying.
Xcode may already have acted.

Run `swift test` and `swift test -c release` to exercise the router, installation, competing owners, approval
policy, lock handoff, notifications and project handoff in isolation. The tests
use temporary homes and do not operate on your Xcode windows, launchd jobs or
real lease.

See [release checks](docs/reliability.md#distribution) for local packaging and
the remaining steps before distributing a binary.

## License

XCTower is available under the [MIT License](LICENSE).
