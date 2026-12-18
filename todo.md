# XCTower release checks

## Public launch

- [x] Choose **XCTower** as the product name, `xctower-mcp` as the repository and `xctower` as the command.
- [x] Research Homebrew publishing and installation. Chose a formula in the [SevenBits tap](https://github.com/SevenBitsTools/homebrew-tap) for launch and created the private repository.
- [x] Test the SevenBits formula in a separate prefix, including a real CLI upgrade, Homebrew cleanup, a locally signed helper and a live Xcode handoff.
- [ ] Repeat the private tap quick start from a fresh login with interactive Claude Code and Codex. Verify both permission grants and client reconnects after upgrading.
- [ ] Create a delightful, playful icon and matching logo for the chosen name. Check that the icon stays recognizable at small sizes and the logo works in light and dark mode.
- [ ] Record a short demo and add it near the top of the [README](README.md). Show an agent switching between two sample projects and reconnecting after Xcode restarts.

## Installation and reliability

- [x] Exercise a local universal build with hardened runtime and Apple Events entitlement, verify the disk image and repeat installation in an isolated home.
- [x] Run live concurrent project handoffs with canceled clients and owner exits. See [observed limits](docs/reliability.md).
- [x] Confirm that an untrusted check can leave a stale Xcode prompt after its process exits. The approver refused it. Manually decline stale requests before reconnecting.

- [x] Adopt the [MIT License](LICENSE) and use a GitHub no-reply address for the initial commit.
- [x] Verify local Apple Development signing on one Mac. Two different builds retained one Accessibility grant and each automatically approved a fresh client that received a live Xcode reply. Reinstalling the same build kept the approver running.
- [x] Verify a dedicated self-signed identity on macOS 27.2. Changing the embedded build version and restoring the original binary both preserved Accessibility, automatic approval and a live Xcode reply. The Developer ID requirement rejected the local signature.
- [ ] Sign both executables with Developer ID Application, enable the hardened runtime, keep Apple Events limited to the CLI and notarize the distribution. Verify the helper can keep its distribution signature when attached.
- [ ] Keep the signing team, identifier and installation path stable across releases.
- [ ] Install two different Developer ID releases on a Mac. On the second, verify a fresh prompt, actual automatic approval, a live MCP reply and project handoff without another Accessibility or Automation grant.
- [ ] Check the documented steps for renewing grants when moving from ad hoc to Developer ID signing.
- [ ] Start interactive Claude Code and Codex sessions with Xcode closed. Check empty, stale and current catalogs on each supported macOS and Xcode version. Confirm a protected call after opening a project.
- [ ] On a test Mac with no user work at risk, restart Xcode while a session holds the lease. Confirm a fresh window match, a live protected call and a handoff to the other client.
- [ ] Exercise two windows for the same project, unsaved edits, a blocked trust prompt and recovery after an Xcode crash. Verify that user windows and edits survive.
- [ ] Check a real Accessibility failure where some Xcode windows disappear from the list. A partial list can hide a pending approval from the helper.

## Event delivery before release

- [x] Record the polling baseline separately. With an empty trust list, observe an English dialog with a matching client PID, one path and one Allow button. Verify that it stays open.
- [ ] Test client-first and Xcode-first startup, Welcome → project with Xcode already active, manual opening, `take`, sleep and wake. Exercise automatic approval both on and off. Record the event that actually delivered each transition.
- [x] Test a second trusted executable that sends no XCTower notifications and verify that an unlisted client stays blocked on Xcode 27.2.
- [x] Start the observer after a real dialog appears. Confirm that the initial snapshot handles it once and the client receives a live reply.
- [ ] Test interrupted discovery, a stale requester and an Accessibility grant changed while a prompt is open. Verify the accepted, blocked and uncertain outcomes.
- [ ] Leave an uncertain prompt open, launch a second Xcode and return to the original process. Confirm the same dialog never receives a second press.
- [x] Compare one and five clients, lock handoff and 20 fresh connections on Xcode 27.2. Record misses, candidate event-to-press latency and time to a live tool response for both builds.
- [x] Measure ten quiet minutes with a workspace open in Xcode 27.2. Confirm no inspections, approvals, bridge launches or discovery requests, then verify a live reply. Record OS wakeups separately.
- [x] Keep a client connected for ten minutes with Xcode closed. Verify an empty catalog, no bridge launches or discovery traffic and that Xcode stays closed.
- [x] Test cold starts through `take` with one and several waiting clients, including older clients. On macOS 27.2.1 and Xcode 27.2, all ten launches with 1, 3, 5 or 8 active clients returned a live workspace listing. All 45 startup prompts and 7 more after resuming clients were approved once. Two runs used the normal service and eight used debug logging.
- [x] Verify the five-second timeout beyond the former two-second limit on Xcode 27.2. During a controlled cold start with four waiting clients, Xcode paused for 3,005 ms at launch. The first `AXWindowCreated` subscription succeeded in 4,438 ms and `AXFocusedWindowChanged` in 159 ms. The initial inspection found the waiting dialog. All four prompts were approved once and a live workspace listing returned without restarting the approver. This tests a delayed reply. The cause of the original `AX -25204` remains unconfirmed.
- [x] Exercise the retry on macOS 27.2.1 and Xcode 27.2. Two controlled seven-second launch stalls on an M6 produced `AX -25204` after 5,148 and 5,131 ms. Both recovered with one retry. All four prompts in the timed run and all five in the normal service run received one accepted press each. Both returned live workspace listings. On the normal service a new client started with an empty catalog, received the tool change notification and got a live reply 11.287 seconds after `take` began.
- [ ] Repeat cold launches on a slower Mac under memory pressure. Measure time to the first live reply, including client queueing. The controlled stalls only exercised delayed Xcode replies.
- [ ] Test budget exhaustion and Xcode replacement during the retry delay on a disposable setup. Check cancellation, the final blocked message, no further scheduled work and recovery on a new event.
- [x] Distinguish waiting for another client from waiting for the bridge. A controlled 34-second block recovered. An unreleased queue returned a failing check at 60 seconds. See [stress evidence](docs/reliability.md).
- [ ] Verify on live Xcode that the tested single snapshot retry handles a stale window without a later focus event. Five cold-start tests logged `Cannot read AXTitle (AX -25202)` during a client transition. In each case the next focus event led to an accepted press within 283 ms.
- [ ] Stop rollout on a missed required event, stalled queue, duplicate action, unauthorized press or unexplained latency regression. Preserve the failing sequence before deciding on any fallback.
