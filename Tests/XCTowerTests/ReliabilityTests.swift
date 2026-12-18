import Core
import Foundation
import Testing
@testable import XCTower

@MainActor
struct ReliabilityTests {
    private let listing = #"{"id":"check","result":{"structuredContent":{"message":"* tabIdentifier: tab, workspacePath: /private/Secret.xcodeproj\n"}}}"#

    @Test func aWorkspaceRequiresARealSuccessfulListing() throws {
        let valid = try #require(decode(listing))
        #expect(ConnectionCheck.hasWorkspace(valid))
        let errors = [
            #"{"result":{"tools":[{"name":"XcodeListWindows"}]}}"#,
            #"{"result":{"content":[{"text":"opened"}]}}"#,
            #"{"result":{"structuredContent":{"message":"There are no open windows."}}}"#,
            #"{"result":{"structuredContent":{"message":"* tabIdentifier: tab, workspacePath: relative"}}}"#,
            listing.replacingOccurrences(of: #""result":{"#, with: #""result":{"isError":true,"#),
            listing.replacingOccurrences(of: #""result":{"#, with: #""error":{},"result":{"#)
        ]
        for line in errors {
            let reply = try #require(decode(line))
            #expect(ConnectionCheck.hasWorkspace(reply) == false)
        }
    }

    @Test func supportOutputNeverEchoesAnUntrustedReply() {
        let check = ConnectionCheck()
        check.receive(#"{"method":"notifications/tools/list_changed"}"#)
        check.receive(#"{"id":"other","result":{"message":"Secret"}}"#)
        check.receive(#"{"id":"check","method":"tools/call","params":{}}"#)
        #expect(check.answer == nil)
        check.receive(#"{"id":"check","error":{"message":"Secret /Users/example/Project.xcodeproj"}}"#)
        check.receive(listing)
        #expect(check.answer == .invalid)
        #expect(check.answer?.advice.contains("Secret") == false)
        let timeout = ConnectionCheck()
        timeout.receive(#"{"id":"check","error":{"data":{"state":"timeout"}}}"#)
        #expect(timeout.answer == .listing)
    }

    @Test func aBurstOfCancelledReadsCannotCompleteLaterRequests() throws {
        let home = try TestHome()
        var replies = [String]()
        let shim = Shim(
            directory: home.url,
            lease: home.lease(),
            requiresLease: false,
            emit: { replies.append($0) }
        )
        let pipe = Pipe()
        shim.bridgeStdin = pipe.fileHandleForWriting
        shim.bridgeReady = true
        var requests = [Int]()
        for client in 1...64 {
            requests.append(shim.nextID)
            shim.handleAgentLine(#"{"id":\#(client),"method":"tools/list"}"#)
            if client.isMultiple(of: 2) {
                shim.handleAgentLine(#"{"method":"notifications/cancelled","params":{"requestId":\#(client)}}"#)
            }
        }
        for id in requests.reversed() {
            shim.handleBridgeLine(#"{"id":\#(id),"result":{"tools":[]}}"#, myGen: shim.epoch)
        }
        #expect(shim.inFlight.isEmpty)
        let ids = replies.compactMap { decode($0)?["id"] as? Int }
        #expect(ids == Array(stride(from: 63, through: 1, by: -2)))
    }

    @Test func twoStalledClientsReportDistinctStepsAndRecoverOnALateReply() async throws {
        let home = try TestHome()
        var messages = [String]()
        let (launches, events) = AsyncStream<Int>.makeStream()
        defer { events.finish() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { events.finish() }
        var iterator = launches.makeAsyncIterator()
        func client(_ number: Int) -> Shim {
            Shim(
                directory: home.url,
                lease: home.lease(),
                requiresLease: false,
                bridgePath: { _ in
                    events.yield(number)
                    return "/bin/cat"
                },
                waitLimit: 0.025,
                emit: { messages.append($0) }
            )
        }
        let first = client(1)
        let second = client(2)
        defer { first.stopBridge(); second.stopBridge() }
        first.receive(.changed(.ready(51, generation: 1)))
        try #require(await iterator.next() == 1)
        second.receive(.changed(.ready(51, generation: 1)))
        second.handleAgentLine(#"{"method":"tools/list","id":4}"#)
        try await Task.sleep(for: .milliseconds(150))
        #expect(first.overdue)
        #expect(second.overdue)
        #expect(second.pendingToolLists.isEmpty)
        first.handleAgentLine(#"{"method":"tools/call","id":5}"#)
        #expect(messages.last?.contains(#""state":"initializing""#) == true)
        second.handleAgentLine(#"{"method":"tools/call","id":6}"#)
        #expect(messages.last?.contains(#""state":"queued""#) == true)
        #expect(first.inFlight.isEmpty && second.inFlight.isEmpty)
        let generation = first.epoch
        first.receive(.woke)
        first.receive(.activated)
        #expect(first.epoch == generation)
        first.handleBridgeLine(
            #"{"id":1,"result":{"protocolVersion":"2025-06-18","capabilities":{}}}"#,
            myGen: generation
        )
        #expect(first.connectionStage == .discovering)
        first.handleBridgeLine(
            #"{"id":2,"result":{"tools":[{"name":"XcodeListWindows","inputSchema":{"type":"object"}}]}}"#,
            myGen: generation
        )
        try #require(await iterator.next() == 2)
        #expect(first.overdue == false)
        #expect(first.bridgeReady && second.bridge != nil)
        #expect(first.inFlight.isEmpty && second.inFlight.isEmpty)
        let child = try #require(second.bridge)
        second.receive(.changed(.closed))
        #expect(child.isRunning == false)
        #expect(second.connectionStage == .closed)
    }

    @Test func interruptedApprovalBlocksQueuedAndNewClientsUntilConfirmed() async throws {
        let home = try TestHome()
        let (outcomes, events) = AsyncStream<String>.makeStream()
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { events.finish() }
        defer { events.finish() }
        var results = outcomes.makeAsyncIterator()
        func client(_ name: String, confirm: Bool = false) -> Shim {
            Shim(
                directory: home.url,
                lease: home.lease(),
                requiresLease: false,
                bridgePath: { _ in
                    events.yield("launch " + name)
                    return "/bin/cat"
                },
                confirmCleared: confirm,
                emit: { line in
                    if decode(line)?["id"] as? Int == 7 { events.yield("blocked " + name) }
                }
            )
        }
        let first = client("owner")
        let queued = client("queued")
        let fresh = client("fresh")
        let cleared = client("cleared", confirm: true)
        defer { first.stopBridge(); queued.stopBridge(); fresh.stopBridge(); cleared.stopBridge() }
        let ready = XcodeLifecycle.Event.changed(.ready(getpid(), generation: 1))
        first.receive(ready)
        try #require(await results.next() == "launch owner")
        queued.receive(ready)
        queued.handleAgentLine(#"{"method":"tools/list","id":7}"#)
        let owner = try #require(first.activeApproval)
        #expect(ApprovalOwner(xcode: getpid(), requester: getpid()).isActive(in: home.url) == false)
        #expect(owner.isActive(in: home.url))
        first.stopBridge()
        #expect(owner.isActive(in: home.url) == false)
        try #require(await results.next() == "blocked queued")
        #expect(queued.connectionStage == .unresolved)
        fresh.receive(ready)
        fresh.handleAgentLine(#"{"method":"tools/list","id":7}"#)
        try #require(await results.next() == "blocked fresh")
        #expect(fresh.connectionStage == .unresolved)
        #expect(queued.bridge == nil && fresh.bridge == nil)
        cleared.receive(ready)
        try #require(await results.next() == "launch cleared")
        #expect(cleared.bridge != nil)
    }

    @Test func aBusyProjectMutexCannotLoseALiveListingOrReuseAStaleOne() throws {
        let home = try TestHome()
        let lease = home.lease()
        try lease.acquire(wait: 0)
        let server = Shim(directory: home.url, lease: lease, requiresLease: true, emit: { _ in })
        let pipe = Pipe()
        server.bridgeStdin = pipe.fileHandleForWriting
        server.bridgeReady = true
        let read = #"{"method":"tools/call","id":8,"params":{"name":"XcodeListWindows"}}"#
        let first = server.nextID
        server.handleAgentLine(read)
        server.handleBridgeLine(#"{"id":\#(first),"result":{"content":[{}]}}"#, myGen: server.epoch)
        try #require(server.listedTurn != nil)
        let earlier = server.nextID
        server.handleAgentLine(read)
        let latest = server.nextID
        let turn = try lease.currentTurn()
        try withFileLock(lease.directory.appendingPathComponent("lock")) {
            server.handleAgentLine(#"{"method":"tools/call","id":9,"params":{"name":"XcodeListWindows"}}"#)
            #expect(server.windowRequests == [latest: turn])
            #expect(server.inFlight.count == 2)
        }
        server.handleBridgeLine(#"{"id":\#(earlier),"result":{"content":[{}]}}"#, myGen: server.epoch)
        #expect(server.listedTurn == nil)
        server.handleBridgeLine(#"{"id":\#(latest),"result":{"content":[{}]}}"#, myGen: server.epoch)
        #expect(server.listedTurn == turn)
        try lease.release()
        try lease.acquire(wait: 0)
        server.handleAgentLine(
            #"{"method":"tools/call","id":12,"params":{"name":"XcodeLS","arguments":{"tabIdentifier":"old"}}}"#
        )
        #expect(server.inFlight.isEmpty)
        server.stopBridge()
    }

    @Test func aHandshakeErrorCannotProveThePromptWasDismissed() async throws {
        let home = try TestHome()
        let fixture = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/Rejected.swift")
        let (outcomes, events) = AsyncStream<String>.makeStream()
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { events.finish() }
        defer { events.finish() }
        var results = outcomes.makeAsyncIterator()
        let client = Shim(
            directory: home.url,
            lease: home.lease(),
            requiresLease: false,
            bridgePath: { _ in fixture.path },
            emit: { events.yield($0) }
        )
        defer { client.stopBridge() }
        client.receive(.changed(.ready(getpid(), generation: 1)))
        client.handleAgentLine(#"{"method":"tools/list","id":12}"#)
        try #require(await results.next() != nil)
        #expect(client.connectionStage == .unresolved)
        let owner = ApprovalOwner(xcode: getpid(), requester: getpid())
        #expect(owner.isActive(in: home.url) == false)
        let record = try Data(contentsOf: home.url.appendingPathComponent("trust.lock"))
        #expect(record.count == MemoryLayout<pid_t>.size)
    }

    @Test func lateWindowReplyCannotAuthorizeAProjectOrReplayACall() async throws {
        let home = try TestHome()
        var messages = [String]()
        let shim = Shim(
            directory: home.url,
            lease: home.lease(),
            requiresLease: true,
            readLimit: 0.02,
            emit: { messages.append($0) }
        )
        try shim.lease.acquire(wait: 0)
        let pipe = Pipe()
        shim.bridgeStdin = pipe.fileHandleForWriting
        shim.bridgeReady = true
        shim.handleAgentLine(#"{"id":45,"method":"tools/call","params":{"name":"XcodeListWindows"}}"#)
        let request = try #require(shim.inFlight.keys.first)
        shim.handleAgentLine(#"{"id":46,"method":"tools/call","params":{"name":"BuildProject"}}"#)
        try await Task.sleep(for: .milliseconds(120))
        #expect(messages.count == 1)
        #expect(messages.first?.contains(#""state":"timeout""#) == true)
        #expect(shim.inFlight.count == 1)
        #expect(shim.windowRequests.isEmpty)
        shim.handleBridgeLine(#"{"id":\#(request),"result":{"content":[{}]}}"#, myGen: shim.epoch)
        #expect(shim.listedTurn == nil)
        #expect(messages.count == 1)
        let output = String(decoding: pipe.fileHandleForReading.availableData, as: UTF8.self)
        #expect(output.components(separatedBy: "BuildProject").count == 2)
        let cancel = try #require(output.split(separator: "\n").last.flatMap { decode(String($0)) })
        #expect(cancel["method"] as? String == "notifications/cancelled")
        #expect((cancel["params"] as? [String: Int])?["requestId"] == request)
        shim.stopBridge()
    }
}
