# XCTower release checklist

Start with the [test results](docs/reliability.md). Record the macOS version, Xcode version,
hardware and launcher for each new run. Keep project paths out of shared reports.

## 🚀 First use

- [x] Choose XCTower, the `xctower` command and the `xctower-mcp-proxy` repository.
- [x] Add the icon and [30-second cold-start demo](README.md) to the README.
- [x] Adopt the [MIT license](LICENSE) and a GitHub no-reply address.
- [x] Create the [SevenBits Homebrew tap](https://github.com/SevenBitsTools/homebrew-tap).
- [x] Test the formula, an upgrade, cleanup, a locally signed helper and live handoff in a separate prefix.
- [ ] Run the [fresh login check](docs/testing.md#check-a-fresh-login) with interactive Claude Code and Codex, then repeat after upgrading.
- [ ] Get an independent review of helper enrollment, prompt matching, local signing and updates.
- [ ] Start both agents with Xcode closed. Try empty, stale and current catalogs on each supported OS and Xcode version. Verify a protected call after opening a project.
- [ ] Capture a two-project switch and reconnection after an Xcode restart for a follow-up demo.

## 🚦 Project handoffs

- [x] Run [overlapping requests](docs/reliability.md#earlier-combined-cli-trial) with cancellations and owner exits.
- [ ] Restart Xcode during a lease on a test Mac. Match a fresh window, make a protected call and hand off to the other client.
- [ ] Try two windows for one project, unsaved edits, a blocked prompt and crash recovery. Verify user windows and edits survive.
- [ ] Repeat live trials on Intel and a slower Mac under memory pressure. Measure queue time and the first live reply separately.

## 📡 Event delivery

Use the [event test procedure](docs/events.md#verify-event-delivery). Preserve the failing
sequence if an event goes missing, a queue stalls, an action repeats, an unauthorized press
occurs or latency regresses unexpectedly. Stop rollout until the failure is understood.

- [x] Record the polling baseline. An empty trust list left a valid English prompt open.
- [x] Test a second trusted executable without XCTower notifications and refuse an unlisted one on Xcode 27.2.
- [x] Start the observer after a prompt appears and confirm a single press and live reply.
- [x] Compare one and five clients, lock handoffs and 20 fresh connections. Record misses and timing for both builds.
- [x] Observe ten quiet minutes each with Xcode open and closed. Verify a live reply after the open trial.
- [x] Test cold launches with 1–8 clients, a three-second stall and two seven-second stalls.
- [x] Exercise a 34-second queue, a full-minute timeout and a stale request after the client exits.
- [ ] Test client-first and Xcode-first startup, Welcome → project, manual open, `take`, sleep and wake. Record the triggering event with Auto Approve on and off.
- [ ] Test interrupted discovery, a stale requester and a revoked grant. Verify accepted, blocked and uncertain outcomes.
- [ ] Leave an uncertain prompt open, launch a second Xcode and return. Verify the original dialog gets no second press.
- [ ] Test registration budget exhaustion and Xcode replacement during retry. Verify cancellation, a final diagnostic and recovery on a new event.
- [ ] Test a partial window list on real Xcode. Verify a stale snapshot can recover without another focus event.

## 🔐 Distribution

Follow the [release procedure](docs/testing.md#distribution) before shipping binaries.

- [x] Verify a local universal build, hardened runtime, Apple Events entitlement, disk image and repeat installation.
- [x] Test Apple Development and dedicated local signing on one Mac. Confirm the local signature fails the Developer ID requirement.
- [ ] Keep team, identifiers and install paths stable. Limit Apple Events to the CLI.
- [ ] Preserve the helper’s distribution signature during attachment. Sign both executables with Developer ID Application, then notarize and test Gatekeeper.
- [ ] Test two distinct releases. Verify a fresh automatic approval, live reply and handoff without another Accessibility or Automation grant.
- [ ] Verify instructions for renewing grants when switching from ad hoc to Developer ID signing.
