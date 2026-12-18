# What has been verified

A connection passes when a fresh client can list an open workspace. A project
handoff must also read a known marker in the intended project through the
lease. A successful install or cached tool list cannot establish either result.

## Setup and doctor preview

The setup wizard, standalone connection commands and doctor share user-level
configuration checks. The terminal links to the system ncurses library. The
helper and its signing requirement are unchanged.

- Disposable homes with Claude Code 2.1.348 and Codex 0.177.4 exercised first
  registration, switching a differently named Apple entry, repeat setup,
  cancellation and conflicts. Tests cover disabled and duplicate entries,
  changed files, missing files, read-only settings and rollback.
- Pseudo-terminal tests exercised two terminal descriptions, resize,
  interruption, disabled color, quitting, repeated setup, Serialize on and off
  and restoration of terminal input. Run them with
  `python3 Tests/Fixtures/setup-terminal.py ~/bin/xctower`. The optional client
  cases use the installed CLIs in temporary homes.
- Permission tests model missing, granted, revoked, timed-out and unreachable
  helper responses. The complete wizard still needs a first-time Accessibility
  grant in a separate login. A CLI registration test does not exercise an
  interactive agent’s ability to take turns without coaching.
- The local universal packaging check verified macOS 26.0 as the minimum
  version in both executables for arm64 and x86_64. Intel runtime behavior
  still needs hardware coverage.

## Homebrew and split helper trial

A private trial on an Apple M6 with 16 GiB, macOS 27.2.1 and Xcode 27.2
used a separate Homebrew prefix, disposable projects and the current GUI
login. Both versions were built from local Git revisions. Test clients used
the MCP protocol over stdio. These were not interactive Claude Code or Codex
sessions. The trials used a locally signed helper and ad hoc Homebrew CLIs.

- **First use.** The helper reported missing Accessibility over XPC. After
  granting it, a fresh check recorded one accepted press and returned a live
  workspace listing in 195 ms.
- **CLI upgrade.** Homebrew upgraded two distinct CLI builds and removed the
  old version. The old client still listed windows. The new client took a
  project, read its unique marker and refused a non-owner read. Each client
  got one approval. The helper PID, inode and SHA-256 stayed the same.
  This launcher needed no additional Accessibility or Automation grant.
- **Helper replacement.** With a mismatched revision, the new CLI stopped
  before launching a bridge. Explicit reattachment replaced the signed
  helper and kept Accessibility. Repeating attachment left the process and
  file unchanged. A subsequent live check took 236 ms. An unenrolled CLI
  was refused. The first negative trial exposed a Swift isolation crash on
  the XPC error path. The corrected build returned an error and the
  regression test exercises the unavailable-service path.
- **Delayed helper.** Suspending only the test helper for seven seconds
  during readiness produced one accepted press and a live reply in 7.242
  seconds. Xcode itself remained responsive. This exercises delayed helper
  readiness separately from the earlier Xcode launch stalls.
- **Source and removal.** A locally signed source installation connected
  in 190 ms. Repeating setup kept the helper process and file unchanged.
  Detaching twice removed only the managed service and helper. The original
  signing preference, trust list and lease setting survived.
- **Idle behavior.** With Xcode open and one connected test client, ten
  minutes of debug logging recorded zero inspections and zero presses.
  The same client listed windows afterward and a new client connected.
  This measures event handling, not total operating system wakeups.
- **Contention.** Seed 847 exercised five requests plus a barrier connection.
  Seed 2916 exercised 32 requests plus a barrier. All 33 connections in the
  larger burst returned a workspace listing in 4.595 seconds. Four requests
  were canceled while queued. All 28 remaining owners read the correct marker
  and the barrier client was denied each protected read. Four owners exited
  abruptly after verification. The burst took 35.061 seconds. No test lease
  or pending press remained. These timings describe this run only.

Repeat the trial for a release candidate using two distinct CLI revisions
with identical helper inputs. Keep a client open through upgrade and cleanup,
then repeat the protected read from a new client. Verify the helper process,
signature and live grant independently. Also try a changed helper revision.
The new CLI must explain the mismatch before starting a bridge. Explicitly
attach the update and repeat the live check. An untested Mac, a new Xcode
dialog or a different launcher can behave differently.

## Earlier combined CLI trial

These measurements are from one Apple M6 with 16 GiB of memory, macOS 27.2.1
and Xcode 27.2. Xcode was running, the helper had Accessibility access, and
the CLI was signed locally with Apple Development. Test clients spoke MCP
over stdio using the installed CLI. They exercised live Xcode and the real
approval service. They did not run interactive Claude Code or Codex sessions.

| Random seed | Project requests | Verified handoffs | Canceled in queue | Owners disconnected after verification | Longest handoff |
| --- | ---: | ---: | ---: | ---: | ---: |
| 702 | 4 | 3 | 1 | 1 | 3.159 s |
| 704 | 16 | 14 | 2 | 2 | 25.165 s |
| 718 | 24 | 21 | 3 | 3 | 40.058 s |
| 721 | 24 | 21 | 3 | 3 | 40.070 s |
| 847 | 24 | 21 | 3 | 3 | 42.294 s |
| 2916 | 32 | 28 | 4 | 4 | 55.738 s |

The [redacted trace](stress-trace.csv) gives seconds since the beginning of
each burst. Sort by the event column to replay its order. Blank times mean
that event did not apply. Clients with no project request were barriers.
The harness capped connection setup at 40 seconds, each handoff command at
75 seconds and a whole burst at 140 seconds. The trace also includes
`before847`, the interrupted trial described below. The table lists the
completed runs. The separate start and acquisition timestamps are rounded
to milliseconds, so differences can vary from elapsed measurements by 1 ms.

**Final build.** The last two runs involved 56 concurrent requests across
two bursts, with a separate barrier client each time. All 58 connections
received one accepted Allow press each and returned a live listing. All 49
completed handoffs matched their project marker and refused a non-owner read.
Seven requests were intentionally canceled. Seven owners disconnected after
verification, four abruptly. No test clients or pending approval records
remained. The maximum time from launching a client to its first live reply
was 8.296 seconds. The last project took 55.738 seconds to acquire its
turn. Those times measure different operations and are not upper bounds.

**What failed under load.** Seed 847 originally stopped at the ninth
handoff. Eight projects had verified, three clients had canceled, one
owner's protected read was refused after a successful listing and the other
12 requests were stopped by the harness. A nonblocking lease read could lose
the turn during contention. The listing now reads the atomically published
lease without taking the mutex. Every protected dispatch rechecks ownership
under the mutex. A regression test holds the mutex open during the listing,
then verifies that changing turns invalidates the result. Seeds 847 and 2916
in the table ran after this fix. The earlier bursts used intermediate builds.

The larger runs kept three additional disposable projects and the original
workspace open during handoffs. The original window and local settings matched
their starting state afterward. No Xcode app was automatically quit.

A 30-second idle sample after cleanup recorded about 0.062 ms CPU for the
approver and 0.056 ms for an attached server using macOS process counters.
Each had one interrupt wakeup and zero package idle wakeups. The approver
log did not grow and the server returned the same live window listing
afterwards. This short sample is separate from the earlier ten-minute trials.
It does not establish battery impact or count individual AX operations.

Other cases exercised on this Mac include the following.

- A controlled lock holder released after 34 seconds. A fresh check with a cached
  catalog returned a live result after 34.434 seconds. A second, independent
  check blocked for its entire minute returned a nonzero queued result.
- A real prompt for a disposable executable outside the trusted paths stayed
  visible after the requester exited. The helper refused it. With the
  interrupted-approval guard, the original check expired at 60.002 seconds.
  Both the already queued client and a fresh client returned `unresolved`.
  No second prompt appeared. After declining the stale request, confirming
  its absence and running `check --prompt-cleared`, two live checks completed
  in 407 and 246 ms while the project lease mutex was deliberately held.
  The uncertain-press restart case uses simulated AX results.
- Earlier cold-start tests on this Mac recovered from two deliberate seven-second
  launch stalls. Those tests predate the current connection diagnostics.
  See the [release checklist](../todo.md) for measurements and remaining cases.

## Repeat the checks

Run `swift test` and `swift test -c release` in the package root. These include
controlled failures with temporary state, a silent child process and a burst
of 64 reads with half canceled and the replies delivered in reverse order.
The tests cover late replies, queue handoff, stale window reads, replacement
and wake events, registration budgets, and uncertain presses. They do not
open real project windows. CI also checks repeat installs, missing signing
identities, an inaccessible state path and local release packaging.

For a live trial use a test account, a full Xcode with external access enabled
and a signed installation with leases and automatic approval enabled. Do not
run disruptive tests against personal work. Keep the original window list and
verify it after cleanup.

1. Prepare separate, dependency-free projects, each with a unique source file.
   Start one `xctower serve` per client. Send MCP initialization and
   `notifications/initialized`. Request tools and a live `XcodeListWindows`.
   Include a mix of fresh and cached clients. Record launch and reply times.
2. Use one extra client's `hold --pid` as a barrier. Issue overlapping `take`
   commands for distinct projects using each connection's own PID. Randomize
   arrivals over 140 ms. In the largest burst start queueing while connections
   are still being approved. Cancel selected tool-list requests before reply.
3. Disconnect selected waiting clients. Release the barrier. For each owner
   match the exact path via `XcodeListWindows`, then call `XcodeLS` on the
   matching tab and check its marker. Attempt the same read from another
   session and require a lease refusal. Either release normally or disconnect
   the owner. Include an abrupt exit of a test server after its read.
4. Use hard deadlines for the test harness. Record order, seed, durations,
   approval counts and outcomes. A seed cannot reproduce OS scheduling. Stop
   on a wrong project, unexpected press, duplicate action, missing reply or
   lost window. Close only the test clients and windows. Verify a free lease,
   original windows, no remaining test processes and a new live listing.

Repeat on an older or memory-constrained Mac when available. CPU delay alone
does not test memory pressure. Intel execution, real sleep and wake, manual
approval across versions, interactive client startup order and fresh-account
permissions still need separate trials. The live check recognizes the
structured window message observed in Xcode 27.2. If that format changes,
it reports an unconfirmed listing. Confirm the actual path in the client.
Automatic approval currently recognizes only the English prompt.

## Distribution

The source is available under the [MIT License](../LICENSE). Keep untested
combinations explicit. A prebuilt release requires separate signing and
update evidence.

Run `Scripts/stage-release.sh --verify` to build both universal executables, check
the signatures and Apple Events entitlement, verify a disk image and exercise
two installs in a disposable home. This local run uses ad hoc signing and
discards the image. The local build included arm64 and x86_64 with macOS 26
as the minimum. Xcode 27.2 warned that x86_64 is deprecated.

For a release candidate, use `Scripts/stage-release.sh --sign FINGERPRINT`
with a Developer ID Application certificate's SHA-1 fingerprint. The script
requires the Developer ID certificate type, signs with the hardened runtime,
verifies both slices and signs the disk image. The image contains the CLI, its `install`
command and the matching helper payload. It needs no privileged installer.
The script never uploads anything. The release script ignores the source
installer’s signing preference. The current attachment flow signs the
per-user helper locally. A prebuilt distribution must establish and test
its own signed-helper update path before publication. Apple Development and self-signed certificates
do not qualify for [Apple notarization](https://developer.apple.com/documentation/security/resolving-common-notarization-issues).

Before distributing, follow [Apple's packaging instructions](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution).
Submit the signed image with `notarytool`, check the accepted result and log,
staple and validate the ticket, then test a quarantined download on another
Mac. From the mounted image run `"/Volumes/XCTower/xctower" install`.
Verify the installed signature, grants, live check and handoff again after
updating to a second distinct build. Developer ID signing, notarization,
Gatekeeper and permission continuity remain unverified until those tests pass.
