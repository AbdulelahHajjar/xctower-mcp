# Connections, permissions and ownership

## What the client sees

The CLI answers initialization locally and stays connected over stdio. It
pins a child bridge to the running Xcode PID. Each client has its own bridge.
XCTower uses an independent lock while establishing trust so that simultaneous
connections do not stack prompts. A busy lock means another startup is in
progress. An inaccessible lock is an error. Before launching a bridge, XCTower
records both process IDs, process start times and a unique attempt in the
locked file. For an enrolled installation, the helper also requires the
live XPC connection that owns the matching startup. If a bridge
disconnects, the server invalidates the requester even if the client remains
alive. A usable catalog clears both PIDs. Failure before spawning a bridge
also clears the record. A generic handshake error cannot establish whether
a prompt is gone, so it leaves the block in place. Even a crash leaves
evidence for the next waiter. The record alone never grants approval.
Restart older MCP clients when upgrading so all of them respect the same record.

Xcode must return a valid initialization response and a usable tool list before
XCTower forwards calls. Startup can fail if no project window has focus. When
Xcode exits, pending tool calls receive an error explaining that the result is
uncertain. XCTower never replays an action. It ignores late replies from the old
bridge. Received client IDs are preserved even when the bridge needs numeric IDs.

## What wakes XCTower

Both long-running commands observe macOS running applications and launch
completion on the main run loop. They react to Xcode activation, replacement
and system wake. Multiple Xcodes block automatic selection. Each Xcode
lifetime has its own observations, even if macOS reuses a PID.

- `serve` starts a bridge when Xcode is ready. If another client holds
  `trust.lock`, a filesystem unlock event lets the waiter compete for the lock.
  A lock release never grants the project lease.
- An attached CLI requests readiness through a per-user XPC connection.
  Each peer verifies the other’s identity. The helper checks its revision,
  Accessibility and observer state before bridge startup. A missing or
  incompatible helper stops that startup. Disconnecting withdraws authority.
  Project handoff and stale-prompt notifications remain hints. Neither carries
  executable paths, grants or ownership decisions.
- A new bridge sends one initialization sequence and one discovery request.
  A verified handoff during startup can start one new attempt after a
  definitive failure. It never replaces an unanswered request. When a bridge
  closes, XCTower drains the final reply before handling EOF. A later activation,
  wake, handoff or fresh tool call can initiate discovery. The call that finds
  a disconnected bridge returns an error and is never queued for replay.
  A client refreshing its tool list after a failed startup can request discovery.
- `xctower-approver` subscribes to Xcode window creation and focused-window changes.
  It inspects existing windows on attachment, activation, wake and a
  connection signal. New window events can cause another inspection. It reads the allowlist when deciding on an actual candidate.
  Changing the file alone does not initiate an inspection.

### When Xcode is slow

The two subscriptions share a ten-second budget starting when the approver
tries to attach. Each call on the first attempt gets at most five seconds.
If a required subscription reports a messaging failure (`AX -25204`) with
time left, the approver schedules one fresh registration after 250 ms.
The delay and both subscriptions on that retry use the remaining budget.
macOS may return late from a synchronous call. The budget limits the timeout
requested for each call, and expiration prevents another call from starting.

Connection and activation events during the delay share the pending attempt.
A change of Xcode instance, closure, ambiguity or detected loss of Accessibility
access cancels it. The approver checks the target and permission again before
retrying. If registration still fails, it logs the block and waits for a new
event. A subsequent activation, system wake or connection attempt can start
a new registration. There is no timer while idle.

Window reads and button presses keep their two-second timeout per call.
If an element disappears or a read times out while capturing a snapshot,
the approver discards the partial result and reads a fresh snapshot once.
The approval decision happens only after a complete read. Neither retry
can replay a button press or an MCP request.
Opening the workspace, waiting behind other clients and receiving a live
reply can take longer than ten seconds. A client that saw an empty tool
list can refresh it on `notifications/tools/list_changed`. The approver
cannot tell the client that Xcode is ready. Only a live reply proves that.

**Known limits.** Opening a project from Welcome while Xcode is already active
may produce no application activation. With no handoff or client demand, the
server can stay disconnected. A bridge that never answers can hold the trust
lock and delay other clients. If an Accessibility event is missing or the
dialog is still incomplete when it arrives, a prompt may stay open. There is
no periodic scan, repeated discovery request or automatic recovery loop.

A client can wait up to ten seconds for an initial tool list before receiving
an offline list. A cached catalog can be returned immediately. After 30 seconds
in the queue or 30 seconds with a bridge awaiting discovery, XCTower reports the
step on stderr and in the local log. New calls expose `queued`, `initializing`
or `discovering` in the error state. Only the bridge holding the lock signals
the optional approver once more to inspect Xcode. There is no recurring timer.
If Xcode answers later, the same server resumes discovery and wakes waiters.

A forwarded tool list or window listing has a 60-second limit. At expiry
XCTower reports `timeout`, sends a cancellation and discards late replies.
Starting another window listing invalidates any previous tab authorization.
Only the newest successful listing in the current turn can restore it. A
listing reads the atomically published lease without taking the mutex.
A protected call rechecks the same turn under the mutex before dispatch.
Long-running project actions keep their client's cancellation policy. XCTower
never queues them for replay. The Accessibility watchdog reports an outstanding
operation at 90 seconds. Foreground commands such as `take` have separate waits.

## If a connection is stuck

Run `xctower check` with a project open. This launches a separate
connection and can trigger a new trust decision. It never uses the cached
catalog as proof. Its 60-second budget covers launch, queueing, discovery and
the read. Teardown may take a little longer. The summary includes macOS version,
stage, elapsed time and a fixed hint. It never quotes Xcode or your projects.

| Stage | Next action |
| --- | --- |
| `closed`, `launching`, `ambiguous` | Open one Xcode instance and focus a project. |
| `queued` | Check for a prompt from the first connection. A different client is ahead of you. |
| `initializing`, `discovering` | Check for a prompt and confirm external agent access in Xcode. Silence alone does not identify a prompt. |
| `approver` | Run `xctower approver-status`. Check Accessibility, the selected installation and its trust entry. Use `xctower attach-approver` to repair a missing or outdated helper. |
| `local`, `bridge` | Check access to local settings or use a full Apple Xcode containing mcpbridge, respectively. |
| `unresolved` | Check for a stale prompt and follow the recovery steps below. |
| `failed`, `disconnected` | Check Xcode's external access setting and local shim log. Reconnect that client after fixing the cause. |
| `listing`, `invalid` | Check for an open project and inspect the client's live window listing. An unrecognized response format fails the check. |
| `connected` | Confirm the path in the actual client before doing project work. |

If the first client is abandoned, reconnect or close that client's MCP
connection after checking whether it has any outstanding work. Check Xcode
for a leftover prompt. Decline a stale request. Releasing a project lease
cannot resolve a trust prompt. The server deliberately keeps a live, unanswered
startup serialized until it gets a reply or the connection ends.

If a connection ends during approval, XCTower cannot know whether Xcode still
shows its prompt. It refuses to start another bridge for that instance. Inspect
Xcode, decline any expired request, and confirm there is no pending prompt.
**Only then**, run the following command.

```sh
xctower check --prompt-cleared
```

This acknowledges your inspection and starts a fresh live check. It cannot
approve, dismiss or override a live connection. Waiting servers can resume
discovery. A closed Xcode process also makes its old record obsolete. If you
cannot confirm the prompt is gone, leave the connection blocked.

1. Check that a project is open and focused, then look for an Xcode trust prompt.
2. Check `~/.xctower/logs/shim.log` for bridge startup or discovery failures.
3. With automatic approval enabled, check `~/.xctower/logs/approver.log` for
   the latest Accessibility grant, a rejected path or a failed button press.
4. Confirm the path in the prompt is expected before approving. If Xcode cannot
   show the prompt, decide whether it is safe to restart Xcode yourself. XCTower
   leaves it open.

If the log shows `Scheduling one retry`, look for `Observing Xcode` or
`Blocked:` for that launch. A successful subscription still needs a live
tool reply to confirm the connection. Failed subscription calls include
their elapsed time in milliseconds. Debug logging also times successful calls.
Check the prompt and your trusted paths first. Avoid restarting the helper
while a prompt is unresolved. After an uncertain press, check Xcode yourself.
Confirm a live reply before sending any project action.

The user LaunchAgent runs the locally signed `xctower-approver`. Homebrew
ships its payload under `libexec`. Attachment verifies the installed formula,
signs a copy in Application Support and enrolls its stable opt entry and
formula-specific Cellar directory. The helper resolves that entry on every
request and validates the live code against the current file. It never runs
Homebrew. If an upgrade changes the target during approval, inspect the old
prompt and reconnect. Existing approved work can finish. The local signing
key does not establish who published an update or protect a compromised
account. Trust only installations and custom paths you control.

The helper uses public Accessibility
APIs to inspect the English dialog and press Allow. It checks the Xcode
signature, one unambiguous prompt, the exact trusted path, a matching live
process at the displayed PID and a single Allow button. The PID and path
format are Xcode UI details that need testing on each supported version.
A path check cannot guarantee which client launched a trusted executable.

The running watcher remembers each attempted dialog for that Xcode lifetime.
Immediately before pressing, it records the process lifetimes and managed
attempt in `~/.xctower/pending-press.json`. Only matching live discovery or a
provably ended process lifetime retires that record. A custom executable has
no XCTower discovery handshake, so its record can block another press until
it exits. An interrupted or failed press leaves it in place, even if launchd restarts
the helper. Automatic approval pauses while both processes remain alive.
Inspect Xcode and finish or close the original client. A later approval
checks the record again. The connection check's prompt acknowledgment
does not clear an uncertain press. A timeout may mean Xcode received the press. It reports an uncertain outcome and
leaves the decision to you. Even an accepted press leaves the connection
unconfirmed until Xcode answers. Verify with a live tool call.

For private diagnostics, run
`"$HOME/Library/Application Support/XCTower/xctower-approver" dump`.
It prints Xcode's accessible windows
and controls once, without pressing any buttons. The output may contain
project paths and editor text. Review it before sharing.

An inspection reports failed Accessibility queries, invalid window elements
and a visible Xcode with no accessible windows. A partial window list may
still hide a dialog. A stalled inspection produces a diagnostic and can
require manual intervention. XCTower never quits Xcode or restarts the watcher
to recover a missed event. A running LaunchAgent alone cannot prove it can
see or approve the current prompt.

## How to test event delivery

Use a disposable workspace and a test account. Run only one approver at a
time. A different watcher can answer a prompt before the one under test
sees it. Set `XCTOWER_DEBUG=1` on the processes under test. The
LaunchAgent has its own environment, independent of your shell.

1. Start with an empty `trustedPaths` array. Check that the prompt stays
   open. Record the notification, candidate PID, path count and button
   count. A successful subscription alone does not prove delivery.
2. Dismiss the test prompt, trust just the intended executable and start a
   new client. Match the server PID to a single accepted press. Confirm a
   live `XcodeListWindows` reply with the expected workspace. Repeat with
   five clients starting together. Compare each lock acquisition with the
   previous client's live catalog.
3. Start a client at Welcome. Open a project while Xcode stays frontmost.
   Keep client traffic idle until you see a live catalog or the test
   deadline expires. Record a miss if an extra focus change, tool call or
   manual approval was necessary. Test `take` separately.
4. Leave the connection idle for ten minutes, then request a live listing
   again. Count inspections, bridge launches and discovery requests during
   the interval. Record any external events separately. OS wakeup counts
   alone cannot show which part of the program ran.
5. For a delayed launch, confirm that a required subscription first reports
   `AX -25204`, exactly one retry starts, and the observer attaches to the
   same Xcode process. Check for one accepted press per prompt and a live
   listing from a waiting client. A slow launch that succeeds on the first
   call does not exercise this path.

When reporting a miss, include the macOS and Xcode versions, the order of
events, and the last successful step. Remove paths and project details.
Keep raw window dumps local.

## Exclusive sessions

The lease uses a file lock and an atomic record at
`~/.local/state/agent-lease/xcode.json`. The owner is the serving process for
one connection. Several connections can share a parent process. Using the
server PID and its start time separates them and protects against PID reuse.
The account preference is `~/.xctower/lease-required`. Restart clients when
changing it. The lease coordinates cooperating clients on a single Mac.

A second lock serializes project changes. The file `~/.xctower/window`
records the Xcode process, window IDs and absolute path for windows opened by
XCTower. A pre-existing project is never adopted. If the previous project's open
windows no longer match, XCTower leaves them alone. It targets the document by
window ID and confirms the result of opening or closing through Xcode's Apple
events. If enumeration fails, it stops.

## Before distributing binaries

Keep signing identifiers and installed paths stable for both executables.
Verify Automation for project control and Accessibility for approval on a Mac
using the intended launchers. An ad hoc build cannot establish how a signed
release will behave across updates. Test two changed, signed versions with a
fresh trust prompt and an actual project handoff before promising continuity.

## Inspecting a setup

Run `xctower doctor` before repairing an installation. It checks the developer
tools, user registrations, approval service and saved ownership without taking
a lease, clearing records or opening an Xcode connection. Resolve any duplicate
servers in the named client. Check the actual connection separately with
`xctower check`. Existing chats can keep their previous transport.

An older connector could leave two process IDs in the startup lock after a
crash. First finish the previous connection and inspect Xcode. Dismiss any
stale Allow prompt. Only then run `xctower check --prompt-cleared`. It requires
the exclusive startup lock and refuses an active or inconsistent requester,
an unresolved click or an unknown record format. Never truncate the file,
force-release another session or quit Xcode to clear an approval.
