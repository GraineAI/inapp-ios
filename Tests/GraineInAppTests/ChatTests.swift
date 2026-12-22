import Foundation
import Testing
@testable import GraineInApp

/*
 * The chat, frame by frame on a clock the test moves: the wire (the React
 * Native client's text path), the turns (one bubble per agent turn), the
 * connection (reconnects, waiting messages, holds), the surfaces, and the
 * instance routing components and events to the conversation that is live.
 */

@Suite struct ChatWireTests {
    @Test func aCustomerTurnIsATextFrame() {
        #expect(ChatWire.textFrame("Why was my card \"declined\"?") == #"{"type":"text","data":"Why was my card \"declined\"?"}"#)
    }

    @Test func aComponentAnswerIsTheStructuredResult() {
        #expect(ChatWire.widgetResultFrame(widgetId: "cars:1", data: ["ids": ["creta", "seltos"], "count": 2]) ==
                #"{"type":"widget_result","widget_id":"cars:1","data":{"count":2,"ids":["creta","seltos"]}}"#)
    }

    @Test func anAppEventCarriesItsOwnKeysAtItsLevelAndTheRestInData() {
        #expect(ChatWire.appEventFrame(name: "stalled_on_step", detail: "Stuck on PAN", data: ["cooldown_seconds": 20, "max_per_session": 3]) ==
                #"{"type":"app_event","event":{"name":"stalled_on_step","detail":"Stuck on PAN","cooldown_seconds":20,"max_per_session":3}}"#)
        #expect(ChatWire.appEventFrame(name: "component_dismissed", detail: nil, data: ["quiet": true, "data": ["kind": "choices"]]) ==
                #"{"type":"app_event","event":{"name":"component_dismissed","quiet":true,"data":{"kind":"choices"}}}"#)
        #expect(ChatWire.appEventFrame(name: "x", detail: "", data: ["screen": "kyc"]) ==
                #"{"type":"app_event","event":{"name":"x","data":{"screen":"kyc"}}}"#)
    }

    @Test func inboundFramesAreTyped() throws {
        guard case .widget(let w)? = ChatInbound.parse(#"{"type":"widget","widget":{"widget_id":"w1","kind":"choices"}}"#) else {
            Issue.record("widget"); return
        }
        #expect(w["widget_id"] as? String == "w1")
        guard case .widgetPending(let h)? = ChatInbound.parse(#"{"type":"widget_pending","widget":{"kind":"product_list"}}"#) else {
            Issue.record("pending"); return
        }
        #expect(h["kind"] as? String == "product_list")
        guard case .widgetPending(let empty)? = ChatInbound.parse(#"{"type":"widget_pending"}"#) else { Issue.record("bare pending"); return }
        #expect(empty.isEmpty)
        guard case .text("Hi")? = ChatInbound.parse(#"{"type":"text","data":"Hi"}"#) else { Issue.record("text"); return }
        guard case .endOfStream? = ChatInbound.parse(#"{"type":"end_of_stream"}"#) else { Issue.record("end"); return }
        guard case let .appAction(id, name, _)? = ChatInbound.parse(#"{"type":"app_action","action":{"action_id":"a1","name":"open","arguments":{}}}"#) else {
            Issue.record("action"); return
        }
        #expect(id == "a1" && name == "open")
        guard case .ignored? = ChatInbound.parse(#"{"type":"pong"}"#) else { Issue.record("pong"); return }
        guard case .ignored? = ChatInbound.parse(#"{"type":"widget"}"#) else { Issue.record("widget with no body"); return }
        #expect(ChatInbound.parse("nope") == nil)
    }

    /// Chat window v2's two frames, on the chat socket only: a voice socket never reads them.
    @Test func quickRepliesAndTheEndAreTypedOnTheChatAndIgnoredOnACall() {
        guard case .quickReplies(let replies)? = ChatInbound.parse(#"{"type":"quick_replies","replies":["Yes",{"label":"No","text":"No, thanks"}]}"#) else {
            Issue.record("quick replies"); return
        }
        #expect(replies == [GraineQuickReply(label: "Yes", text: "Yes"), GraineQuickReply(label: "No", text: "No, thanks")])
        guard case .quickReplies(let none)? = ChatInbound.parse(#"{"type":"quick_replies","replies":[]}"#), none.isEmpty else {
            Issue.record("an empty list takes them away"); return
        }
        guard case .ignored? = ChatInbound.parse(#"{"type":"quick_replies","replies":"Yes, No"}"#) else { Issue.record("not a list"); return }
        guard case .conversationEnd? = ChatInbound.parse(#"{"type":"conversation_end"}"#) else { Issue.record("end"); return }
        for frame in [#"{"type":"quick_replies","replies":["Yes"]}"#, #"{"type":"conversation_end"}"#] {
            var ignored = false
            if case .ignored? = CallInbound.parse(frame) { ignored = true }
            #expect(ignored, "a call does not read \(frame)")
        }
    }

    @Test func aRatingIsAQuietAppEvent() throws {
        let frame = try #require(JSON.object(from: ChatRatings.frame(GraineChatRating(style: .thumbs, value: 1))))
        #expect(frame["type"] as? String == "app_event")
        let event = try #require(frame["event"] as? [String: Any])
        #expect(event["name"] as? String == "chat_rating" && event["quiet"] as? Bool == true)
        #expect(event["detail"] as? String == "The customer gave this chat a thumbs up.")
        #expect((event["data"] as? [String: Any])?["scale"] as? Int == 1)
    }
}

@Suite struct ChatTranscriptTests {
    private let now = Date(timeIntervalSince1970: 1_000)

    @Test func oneBubblePerAgentTurn() {
        var t = ChatTranscript()
        t.agentChunk("Hello! ", now: now)
        t.agentChunk("How can I help?", now: now)
        #expect(t.turns.count == 1)
        #expect(t.turns[0].text == "Hello! How can I help?")
        #expect(t.turns[0].live)
        let done = t.agentTurnEnded()
        #expect(done?.text == "Hello! How can I help?")
        #expect(t.turns[0].live == false, "settled on its end marker, not when the customer next speaks")
        t.agentChunk("By the way…", now: now)
        #expect(t.turns.count == 2, "the next reply is its own bubble")
        #expect(t.agentTurnEnded() != nil)
        #expect(t.agentTurnEnded() == nil, "nothing open, nothing to settle")
    }

    @Test func aTurnThatDoesNotFollowTheCustomersIsProactive() {
        var t = ChatTranscript()
        #expect(t.agentChunk("Welcome", now: now).turn.proactive)
        t.agentTurnEnded()
        _ = t.customerSaid("Hi", delivery: .sent, now: now)
        #expect(!t.agentChunk("Hello Asha", now: now).turn.proactive)
        t.agentTurnEnded()
        #expect(t.agentChunk("Your PAN looks wrong", now: now).turn.proactive, "speaking up unasked")
    }

    @Test func theCustomerSpeakingEndsWhateverTheAgentWasSaying() {
        var t = ChatTranscript()
        t.agentChunk("Let me", now: now)
        let mine = t.customerSaid("stop", delivery: .sent, now: now)
        #expect(t.turns[0].live == false)
        #expect(mine.delivery == .sent)
        t.agentChunk("Sure", now: now)
        #expect(t.turns.map(\.text) == ["Let me", "stop", "Sure"])
    }

    /// It has reached nobody yet: the agent goes on above it, in the same bubble.
    @Test func aLineStillToGoLeavesWhatTheAgentIsSayingWhole() {
        var t = ChatTranscript()
        t.agentChunk("Hi! ", now: now)
        let mine = t.customerSaid("hello", delivery: .sending, now: now)
        #expect(t.turns[0].live && mine.delivery == .sending)
        t.agentChunk("I'm Asha.", now: now)
        #expect(t.agentTurnEnded()?.text == "Hi! I'm Asha.")
        t.setDelivery(mine.id, .sent)
        t.agentChunk("How can I help?", now: now)
        #expect(t.turns.map(\.text) == ["Hi! I'm Asha.", "hello", "How can I help?"])
        #expect(t.turns.map(\.proactive) == [true, false, false])
    }

    @Test func theTranscriptIsBounded() {
        var t = ChatTranscript()
        for i in 0..<(ChatTranscript.cap + 10) { _ = t.customerSaid("m\(i)", delivery: .sent, now: now) }
        #expect(t.turns.count == ChatTranscript.cap)
        #expect(t.turns.first?.text == "m10")
        #expect(Set(t.turns.map { $0.id }).count == t.turns.count, "ids stay unique")
    }
}

@Suite struct SurfacePolicyTests {
    private func policy(_ a: [String: Any]?, _ prefer: GraineSurface? = nil) -> SurfacePolicy {
        SurfacePolicy.resolve(appearance: a, prefer: prefer)
    }

    @Test func absentOrUnreadableMeansBoth() {
        #expect(policy(nil) == SurfacePolicy(allowed: [.voice, .chat], start: .voice))
        #expect(policy(["mode": NSNull()]).canSwitch)
        #expect(policy(["mode": "both"]).allowed == [.voice, .chat])
        #expect(policy(["mode": 7]).allowed == [.voice, .chat])
    }

    @Test func aSurfaceTheBrandWithheldIsNeverOffered() {
        #expect(policy(["mode": "chat"], .voice) == SurfacePolicy(allowed: [.chat], start: .chat))
        #expect(policy(["mode": "Voice"], .chat) == SurfacePolicy(allowed: [.voice], start: .voice))
        #expect(!policy(["mode": "chat"]).canSwitch)
    }

    @Test func thePreferencePicksAmongTheAllowedThenTheDashboardsStart() {
        #expect(policy(["start": "chat"]).start == .chat)
        #expect(policy(["start": "chat"], .voice).start == .voice)
        #expect(policy(["mode": "voice", "start": "chat"]).start == .voice, "a start that is not allowed is the first allowed")
        #expect(policy(["start": "video"]).start == .voice)
    }
}

/// One chat connection with every seam replaced.
final class ChatRig {
    let scheduler = ManualScheduler()
    let network = RoutedNetwork()
    var session: GraineSessionConfig? = GraineSessionConfig(agentId: "agent-1", webcallAgentId: "web-1")
    var contextFrame: [String: Any]?
    var variables: [(String, String)] = [("name", "Asha")]
    var identity: IdentityWire.Fields? = IdentityWire.Fields(value: "P-1", installId: "i-1", memory: true, timezone: "Asia/Kolkata", callId: nil)
    var actionRunner: (String, [String: Any], @escaping (GraineActionResult) -> Void) -> Void = { _, _, answer in answer(.ok("done")) }
    /// Where the app points the SDK: Graine's own platform unless a test says otherwise (an install).
    var baseUrl = "https://www.graine.ai"
    private(set) var events: [ChatConnection.Event] = []
    /// Hears each event as it happens, as an app's own code would.
    var heard: (ChatConnection.Event) -> Void = { _ in }
    /// What `debug` prints for this chat.
    private(set) var log: [String] = []
    lazy var chat: ChatConnection = ChatConnection(
        setup: ChatConnection.Setup(
            publishableKey: "pk_test_chat",
            baseUrl: baseUrl,
            variables: { [unowned self] in self.variables },
            identity: { [unowned self] in self.identity },
            contextFrame: { [unowned self] in self.contextFrame },
            session: { [unowned self] done in done(self.session) },
            runAction: { [unowned self] name, args, answer in self.actionRunner(name, args, answer) },
            now: { Date(timeIntervalSince1970: 2_000) },
            log: { [unowned self] in self.log.append($0) }
        ),
        network: network,
        scheduler: scheduler,
        onEvent: { [unowned self] in
            self.events.append($0)
            self.heard($0)
        }
    )

    /// Open and let the socket come up: connected, the agent's opening still to come (what the customer says waits for it).
    @discardableResult
    func connect() -> FakeSocket {
        chat.open()
        let socket = network.socket!
        socket.open()
        return socket
    }

    /// Connected to an agent that opens with nothing, so its opening is over; the frames sent so far are forgotten.
    @discardableResult
    func online() -> FakeSocket {
        let socket = connect()
        socket.frame(["type": "end_of_stream"])
        socket.clearSent()
        return socket
    }

    var ended: [GraineChatTurn] {
        events.compactMap { if case .agentTurnEnded(let t) = $0 { return t }; return nil }
    }

    var widgets: [[String: Any]] {
        events.compactMap { if case .widget(let w) = $0 { return w }; return nil }
    }
}

@Suite struct ChatConnectionTests {
    @Test func itOpensAsATextConversationWithWhoTheCustomerIs() throws {
        let rig = ChatRig()
        rig.contextFrame = ["context": ["screen": "cards"], "seq": 1]
        rig.chat.open()
        #expect(rig.chat.status == .connecting)
        let ticket = try #require(rig.network.posts.first)
        #expect(ticket.path == "/api/embed/ticket")
        #expect(ticket.body["mode"] as? String == "text", "a text ticket: a typed conversation has no transcriber")
        #expect(ticket.body["metadata"] as? [String: String] == ["name": "Asha"])
        #expect((ticket.body["identity"] as? [String: Any])?["value"] as? String == "P-1")
        #expect(ticket.body["installId"] as? String == "i-1")
        #expect(ticket.body["memory"] as? Bool == true)
        #expect(ticket.body["timezone"] as? String == "Asia/Kolkata")
        #expect(ticket.body["callId"] == nil)

        let socket = try #require(rig.network.socket)
        #expect(socket.protocols == ["graine.embed.v1", "tkt-1"])
        #expect(socket.url.absoluteString == "wss://ws.graine.ai/v1/embed", "the gateway reads the ticket's variables; a query would only reach the access logs")
        #expect(!socket.url.absoluteString.contains("P-1"), "the identifier never rides a URL")

        socket.open()
        #expect(rig.chat.status == .connected)
        #expect(socket.sentTypes == ["init", "app_context"])
        rig.scheduler.advance(25.1)
        #expect(socket.sentTypes.last == "ping")
    }

    @Test func noTicketMeansTheDirectTextSocket() throws {
        let rig = ChatRig()
        rig.network.ticket = (503, nil)
        rig.chat.open()
        let socket = try #require(rig.network.socket)
        #expect(socket.protocols.isEmpty)
        #expect(socket.url.absoluteString.hasPrefix("wss://ws.graine.ai/chat/v1/web-1?text_chat=1&context_token="))
        let token = try #require(CallWire.contextToken([("name", "Asha")], callType: "text_chat"))
        #expect(socket.url.absoluteString == "wss://ws.graine.ai/chat/v1/web-1?text_chat=1&context_token=" + GraineProtocol.encode(token))
    }

    @Test func aDeploymentWithNoSuchRouteIsReachedOnTheDirectSocketToo() throws {
        let rig = ChatRig()
        rig.network.ticket = (404, "<html>Not found</html>")
        rig.chat.open()
        #expect(try #require(rig.network.socket).url.absoluteString.hasPrefix("wss://ws.graine.ai/chat/v1/web-1?text_chat=1"))
    }

    @Test func noAnswerOrAServerInTroubleFailsTheTryAndTheNextAsksAgain() throws {
        // 22 December 2026: a ticket request nobody answered was followed by the direct socket, which Graine refuses
        // without a ticket's proof — a wait for a certain no before the next try.
        for (status, why) in [(0, "Graine did not answer."), (500, "Graine could not start the chat (HTTP 500)."),
                              (502, "Graine could not start the chat (HTTP 502)."), (504, "Graine could not start the chat (HTTP 504).")] {
            let rig = ChatRig()
            rig.network.replies["/api/embed/ticket"] = (status, nil)
            rig.chat.send("hello")
            #expect(rig.network.sockets.isEmpty, "no direct socket after \(status)")
            #expect(rig.log.contains("could not connect: \(why)"))
            #expect(rig.network.posts.count == 1, "asked once: it failed, it was not lost")
            #expect(rig.chat.transcript.turns.map(\.delivery) == [.sending], "still waiting")
            rig.network.replies["/api/embed/ticket"] = nil
            rig.scheduler.advance(1.3)
            let socket = try #require(rig.network.socket, "the ladder's next try")
            #expect(socket.protocols == ["graine.embed.v1", "tkt-1"])
        }
    }

    @Test func aTicketRequestNobodyAnswersIsAskedAgainOnAConnectionOfItsOwn() throws {
        // The connection the first went on was dead: nothing comes back until its time is out, ten seconds on.
        let rig = ChatRig()
        rig.network.holdTickets = true
        rig.chat.open()
        rig.scheduler.advance(1.4)
        #expect(rig.network.posts.count == 1)
        rig.network.holdTickets = false
        rig.network.ticket = (200, #"{"ticket":"tkt-2","wsUrl":"wss://ws.graine.ai/v1/embed"}"#)
        rig.scheduler.advance(0.1)
        #expect(rig.network.posts.count == 2 && rig.network.afresh == 1)
        #expect(rig.network.posts[0].raw == rig.network.posts[1].raw, "the same request")
        let socket = try #require(rig.network.socket)
        #expect(socket.protocols == ["graine.embed.v1", "tkt-2"], "the second's ticket opens the chat")
        #expect(rig.log.contains("no answer yet: asked once more, on a new connection"))
        socket.open()
        #expect(rig.chat.status == .connected)
        // The first's end, whenever it comes, is nobody's.
        rig.network.releaseTickets()
        rig.scheduler.advance(30)
        #expect(rig.network.sockets.count == 1)
        #expect(rig.chat.status == .connected)
    }

    @Test func aReplyStreamsIntoOneBubbleAndSettlesOnItsEndMarker() throws {
        let rig = ChatRig()
        let socket = rig.online()
        rig.chat.send("  Hi there  ")
        #expect(socket.sent == [ChatWire.textFrame("Hi there")])
        #expect(rig.chat.typing, "typing from the customer's message until the first words")
        socket.frame(["type": "text", "data": "<beginning_of_stream>"])
        #expect(rig.chat.typing)
        socket.frame(["type": "text", "data": "Hello "])
        #expect(!rig.chat.typing)
        socket.frame(["type": "text", "data": "Asha!"])
        socket.frame(["type": "text", "data": "<end_of_stream>"])
        let turns = rig.chat.transcript.turns
        #expect(turns.map { $0.text } == ["Hi there", "Hello Asha!"])
        #expect(turns.last?.live == false)
        #expect(rig.ended.map { $0.text } == ["Hello Asha!"])
        socket.frame(["type": "text", "data": "Anything else?"])
        #expect(rig.chat.transcript.turns.count == 3, "a second reply is its own bubble")
    }

    @Test func aStartMarkerEndsATurnWhoseEndNeverCame() throws {
        let rig = ChatRig()
        let socket = rig.online()
        socket.frame(["type": "text", "data": "<beginning_of_stream>First"])
        socket.frame(["type": "text", "data": "<beginning_of_stream>Second<end_of_stream>"])
        #expect(rig.chat.transcript.turns.map { $0.text } == ["First", "Second"])
        #expect(rig.chat.transcript.turns.allSatisfy { !$0.live })
        #expect(rig.ended.map { $0.text } == ["First", "Second"])
        socket.frame(["type": "beginning_of_stream"])
        socket.frame(["type": "text", "data": "Third"])
        socket.frame(["type": "beginning_of_stream"])
        #expect(rig.chat.transcript.turns.last?.live == false, "a marker frame of its own closes the open turn too")
    }

    @Test func aBusyTicketRouteFailsTheTryAndNeverOpensTheDirectSocket() throws {
        // Capacity review, 10 Dec 2026: a 429 from the ticket route fell back to the direct socket, which a deployment
        // requiring the ticket's proof refuses too — one more connection per try, exactly under load.
        let rig = ChatRig()
        rig.network.replies["/api/embed/ticket"] = (429, #"{"error":"Too many requests.","code":"rate_limited"}"#)
        rig.chat.send("hello")
        #expect(rig.network.sockets.isEmpty, "no direct socket")
        #expect(rig.chat.transcript.turns.map(\.delivery) == [.sending], "still waiting: the reconnect ladder asks again")
    }

    @Test func aMessageTypedOfflineWaitsAndGoesWhenTheChatIsUp() throws {
        let rig = ChatRig()
        rig.chat.send("first")
        rig.chat.send("second")
        #expect(rig.chat.transcript.turns.map { $0.delivery } == [.sending, .sending])
        let socket = try #require(rig.network.socket, "a message connects the chat")
        #expect(rig.network.sockets.count == 1)
        socket.open()
        #expect(socket.sentTypes == ["init"], "they wait for the agent's opening")
        rig.scheduler.advance(ChatWire.openingWaitSeconds) // no welcome came: they go
        #expect(socket.sentTypes == ["init", "text", "text"])
        #expect(Array(socket.sent.suffix(2)) == [ChatWire.textFrame("first"), ChatWire.textFrame("second")])
        #expect(rig.chat.transcript.turns.map { $0.delivery } == [.sent, .sent])
    }

    @Test func aDropReconnectsUpTheLadderThenGivesUpAndRetryTriesAgain() throws {
        let rig = ChatRig()
        let first = rig.online()
        first.fail("network lost")
        #expect(rig.chat.status == .reconnecting(attempt: 1))
        rig.scheduler.advance(0.9)
        #expect(rig.network.sockets.count == 1)
        rig.scheduler.advance(0.2)
        #expect(rig.network.sockets.count == 2, "again after a second")
        rig.network.socket!.open()
        #expect(rig.chat.status == .connected)

        // Down for good: every attempt fails.
        rig.network.socket!.fail("gone")
        var waited = 0.0
        for delay in ChatWire.reconnectDelays {
            rig.scheduler.advance(delay + 0.01)
            waited += delay
            rig.network.socket!.fail("still gone")
        }
        #expect(rig.chat.status == .failed)
        rig.chat.send("are you there?")
        // Sending reconnects at once rather than sitting offline.
        #expect(rig.chat.status == .connecting)
        rig.network.socket!.fail("no")
        for delay in ChatWire.reconnectDelays {
            rig.scheduler.advance(delay + 0.01)
            rig.network.socket!.fail("no")
        }
        #expect(rig.chat.status == .failed)
        #expect(rig.chat.transcript.turns.last?.delivery == .failed, "never shown as sent, never silently lost")
        rig.chat.retry()
        #expect(rig.chat.transcript.turns.last?.delivery == .sending)
        rig.network.socket!.open()
        rig.scheduler.advance(ChatWire.openingWaitSeconds) // no welcome came: it goes
        #expect(rig.network.socket!.sent.contains(ChatWire.textFrame("are you there?")))
        #expect(rig.chat.transcript.turns.last?.delivery == .sent)
        _ = waited
    }

    @Test func aChatWhoseLineWentQuietComesBackAndWhatWasSaidSinceGoesAgain() throws {
        let rig = ChatRig()
        let first = rig.online()
        rig.chat.send("Where is my order?")
        first.frame(["type": "text", "data": "It is due Monday.<end_of_stream>"]) // so that line arrived
        first.deaf = true
        rig.scheduler.advance(10)
        rig.chat.send("And the refund?")
        rig.scheduler.advance(39.9)
        #expect(rig.chat.status == .connected, "49.9 s of quiet")
        rig.scheduler.advance(0.2)
        #expect(rig.chat.status == .reconnecting(attempt: 1), "a drop, which it comes back from")
        #expect(rig.chat.transcript.turns.last?.delivery == .sending, "waiting to go again, not shown as sent")
        #expect(rig.log.contains("the connection closed (nothing arrived for 50 seconds)"))
        rig.scheduler.advance(1.1)
        #expect(rig.network.sockets.count == 2)
        let second = rig.network.socket!
        second.open()
        second.frame(["type": "end_of_stream"])
        #expect(said(second) == ["And the refund?"])
        #expect(rig.chat.transcript.turns.last?.delivery == .sent)
        #expect(rig.chat.transcript.turns.filter { $0.text == "And the refund?" }.count == 1, "once on the screen")
        rig.scheduler.advance(200)
        #expect(rig.chat.status == .connected, "a connection that answers its pings stays")
        #expect(rig.network.sockets.count == 2)
    }

    @Test func anyAnswerSaysThatTheLineArrived() throws {
        let rig = ChatRig()
        let first = rig.online()
        rig.chat.send("hello")
        rig.scheduler.advance(25) // the ping, and its answer
        first.deaf = true
        rig.scheduler.advance(49.9)
        #expect(rig.chat.status == .connected)
        rig.scheduler.advance(0.2)
        #expect(rig.chat.status == .reconnecting(attempt: 1))
        #expect(rig.chat.transcript.turns.last?.delivery == .sent, "Graine had it")
        rig.scheduler.advance(1.1)
        let second = rig.network.socket!
        second.open()
        second.frame(["type": "end_of_stream"])
        #expect(said(second) == [], "it does not go twice")
    }

    @Test func theQuietOfAPhoneThatHadTheAppAsleepIsNotADropUntilAPingGoesUnanswered() throws {
        let rig = ChatRig()
        _ = rig.online()
        rig.scheduler.asleep(100) // no ping went out, so nothing answered
        rig.scheduler.advance(30) // the app is back: the late timers run, the ping goes and is answered
        #expect(rig.chat.status == .connected, "the line was good all along")
        // Asleep up to just before the check itself, on a line that is gone: the ping it sends first has its own period.
        let gone = ChatRig()
        gone.online().deaf = true
        gone.chat.send("are you there?")
        gone.scheduler.asleep(49.9)
        gone.scheduler.advance(24.9)
        #expect(gone.chat.status == .connected, "asked 24.9 s ago")
        gone.scheduler.advance(0.2)
        #expect(gone.chat.status == .reconnecting(attempt: 1))
        #expect(gone.chat.transcript.turns.last?.delivery == .sending)
    }

    @Test func whatWasSaidOnADeadConnectionNeverGoesAsAnotherCustomerNorAfterTheChatIsLeft() throws {
        let rig = ChatRig()
        rig.online().deaf = true
        rig.chat.send("private")
        rig.chat.clearTranscript() // another customer signed in
        rig.scheduler.advance(51.2)
        #expect(rig.network.sockets.count == 2)
        let second = rig.network.socket!
        second.open()
        second.frame(["type": "end_of_stream"])
        #expect(said(second) == [])
        second.deaf = true
        rig.chat.send("bye")
        rig.chat.close()
        rig.scheduler.advance(200)
        #expect(rig.chat.status == .idle, "a chat that is over never trips the check")
        #expect(rig.network.sockets.count == 2)
    }

    /// The customer's lines that went out on a socket.
    private func said(_ socket: FakeSocket) -> [String] {
        socket.sentFrames.filter { $0["type"] as? String == "text" }.compactMap { $0["data"] as? String }
    }

    @Test func clearingEmptiesTheScreenAndTheConversationGoesOn() throws {
        let rig = ChatRig()
        let socket = rig.online()
        socket.frame(["type": "text", "data": "Welcome!<end_of_stream>"])
        rig.chat.send("Hi")
        #expect(rig.chat.typing)
        rig.chat.clearScreen()
        #expect(rig.chat.transcript.turns.isEmpty)
        #expect(!rig.chat.typing, "the typing indicator was part of the screen")
        #expect(rig.chat.status == .connected, "the conversation goes on")
        #expect(!socket.sent.contains(CallWire.stopFrame), "nothing was hung up")
        #expect(rig.network.posts.filter { $0.path != "/api/embed/ticket" }.isEmpty, "nothing Graine keeps was touched")
        socket.frame(["type": "text", "data": "Hello again."])
        #expect(rig.chat.transcript.turns.map { $0.text } == ["Hello again."])
    }

    @Test func aMessageWaitingToGoStillGoesAfterAClear() throws {
        let rig = ChatRig()
        rig.chat.send("typed offline")
        rig.chat.clearScreen()
        #expect(rig.chat.transcript.turns.isEmpty)
        let socket = try #require(rig.network.socket)
        socket.open()
        rig.scheduler.advance(ChatWire.openingWaitSeconds) // no welcome came: it goes
        #expect(socket.sent.contains(ChatWire.textFrame("typed offline")), "a clear dropped what was waiting to go")
        #expect(rig.chat.transcript.turns.isEmpty, "sent, not put back on the screen")
    }

    @Test func aConversationTheServerEndedIsNotDialledAgainUntilTheCustomerSpeaks() throws {
        let rig = ChatRig()
        let socket = rig.online()
        socket.serverClose()
        #expect(rig.chat.status == .failed)
        rig.scheduler.advance(60)
        #expect(rig.network.sockets.count == 1)
        rig.chat.send("hello again")
        #expect(rig.network.sockets.count == 2)
    }

    @Test func leavingHangsUpWithAStopAndStaysDown() throws {
        let rig = ChatRig()
        let socket = rig.online()
        rig.chat.close()
        #expect(socket.sent.last == CallWire.stopFrame)
        #expect(!socket.closed)
        rig.scheduler.advance(0.25)
        #expect(socket.closed)
        #expect(rig.chat.status == .idle)
        rig.scheduler.advance(60)
        #expect(rig.network.sockets.count == 1)
    }

    @Test func aHoldHangsUpAndTheReleaseComesBack() throws {
        let rig = ChatRig()
        rig.online()
        rig.chat.hold("background")
        #expect(rig.chat.status == .idle)
        rig.chat.hold("native-call")
        rig.chat.release("background")
        #expect(rig.network.sockets.count == 1, "still held by the call")
        rig.chat.release("native-call")
        #expect(rig.network.sockets.count == 2)
        rig.network.socket!.open()
        #expect(rig.chat.status == .connected)
    }

    /// With `debug` on, a chat that shows nothing says why: the words the Android SDK logs.
    @Test func aChatOpenedDuringACallSaysWhatItWaitsForAndThenThatItConnects() throws {
        let rig = ChatRig()
        rig.chat.hold("native-call")
        #expect(rig.log.isEmpty, "nobody was in the chat")
        rig.chat.open()
        rig.chat.open()
        #expect(rig.log == ["waiting for the call to end; it connects then"], "said once")
        rig.chat.release("native-call")
        rig.network.socket!.open()
        rig.network.socket!.frame(["type": "text", "data": "<beginning_of_stream>Welcome<end_of_stream>"])
        #expect(rig.log == [
            "waiting for the call to end; it connects then", "opening", "connected", "the agent's first message arrived",
        ])
        rig.chat.hold("native-call")
        #expect(rig.log.last == "on hold: a call started; it connects again when the call is over")
        rig.chat.release("native-call")
        #expect(rig.log.last == "opening")
    }

    @Test func theLogSaysWhyAChatIsNotThere() throws {
        let away = ChatRig()
        away.chat.hold("background")
        away.chat.send("Hello")
        #expect(away.log == ["waiting for the app to come to the front; it connects then"])

        let rig = ChatRig()
        let socket = rig.connect()
        rig.scheduler.advance(2.1)
        #expect(rig.log.last == "no message from the agent after 2 s; if none follows, check its welcome message in the dashboard")
        socket.fail("The network went.")
        #expect(rig.log.suffix(2) == ["the connection closed (no code: The network went.)", "trying again in 1.0 s"])
        rig.scheduler.advance(1.1)
        #expect(rig.log.last == "opening again")
        rig.network.socket!.open()
        rig.network.socket!.frame(["type": "history", "continued": true, "turns": [["id": "h1", "role": "user", "text": "hello", "at": "2026-10-14T05:00:00Z"], ["id": "h2", "role": "assistant", "text": "Hi Asha", "at": "2026-10-14T05:00:05Z"]]])
        #expect(rig.log.last == "the user's earlier conversation goes on (2 messages), so there is no new welcome message")
        rig.chat.hold("background")
        #expect(rig.log.last == "on hold: the app went to the background; it connects again when the app is back")
        rig.chat.release("background")
        rig.chat.close()
        #expect(rig.log.last == "closed by the app, or by its close button")
        let lines = rig.log.count
        rig.chat.close()
        #expect(rig.log.count == lines, "it was closed already")

        let left = ChatRig()
        left.online()
        left.chat.shown(false)
        left.scheduler.advance(15.1)
        #expect(left.log.last == "closed: no screen has shown it for 15 s")
    }

    @Test func aChatThatNeverConnectsSaysSoAndGivesUp() throws {
        let rig = ChatRig()
        rig.session = nil
        rig.chat.open()
        #expect(rig.log == ["opening", "could not connect: The agent's configuration could not be loaded.", "trying again in 1.0 s"])
        for wait in [1.1, 2.1, 4.1, 8.1, 15.1, 15.1] { rig.scheduler.advance(wait) }
        #expect(rig.log.last == "gave up: every try to connect failed; open() or a message tries again")
    }

    @Test func theLogNeverCarriesWhatWasSaid() throws {
        let rig = ChatRig()
        let socket = rig.online()
        rig.chat.send("my PAN is ABCDE1234F")
        socket.frame(["type": "text", "data": "<beginning_of_stream>Thank you Asha, ABCDE1234F<end_of_stream>"])
        socket.frame(["type": "history", "continued": true, "turns": [["id": "h1", "role": "user", "text": "my PAN is ABCDE1234F", "at": "2026-10-14T05:00:00Z"]]])
        rig.chat.close()
        #expect(!rig.log.isEmpty)
        #expect(!rig.log.contains { $0.contains("ABCDE") || $0.contains("Asha") || $0.contains("P-1") })
    }

    @Test func aHoldOnAChatNobodyIsInBringsNothingBack() throws {
        let rig = ChatRig()
        rig.online()
        rig.chat.close()
        rig.chat.hold("background")
        rig.chat.release("background")
        #expect(rig.network.sockets.count == 1)
    }

    @Test func componentsAndActionsArriveOnTheChat() throws {
        let rig = ChatRig()
        var asked: [String] = []
        rig.actionRunner = { name, _, answer in asked.append(name); answer(.ok("Opened")) }
        let socket = rig.online()
        socket.frame(["type": "widget_pending", "widget": ["kind": "choices"]])
        socket.frame(["type": "widget", "widget": ["widget_id": "w1", "kind": "choices"]])
        #expect(rig.widgets.first?["widget_id"] as? String == "w1")
        socket.frame(["type": "app_action", "action": ["action_id": "a1", "name": "open_cards", "arguments": [:]]])
        #expect(asked == ["open_cards"])
        let answer = try #require(socket.sentFrames.last)
        #expect(answer["type"] as? String == "app_action_result")
        #expect(answer["action_id"] as? String == "a1")
        #expect(answer["status"] as? String == "ok")
    }

    @Test func aSilentActionIsAnsweredAnywayInsideTheDeadline() throws {
        let rig = ChatRig()
        rig.actionRunner = { _, _, _ in }
        let socket = rig.online()
        socket.frame(["type": "app_action", "action": ["action_id": "a2", "name": "slow", "arguments": [:]]])
        rig.scheduler.advance(5.7)
        let answer = try #require(socket.sentFrames.last)
        #expect(answer["status"] as? String == "error")
        #expect(answer["message"] as? String == "\"slow\" did not finish in time.")
    }

    @Test func answeringAComponentSendsTheResultAndTheSentence() throws {
        let rig = ChatRig()
        let socket = rig.online()
        rig.chat.submitWidget(widgetId: "w1", data: ["id": "creta"], summary: "The Creta, please.")
        #expect(socket.sent == [
            ChatWire.widgetResultFrame(widgetId: "w1", data: ["id": "creta"]),
            ChatWire.textFrame("The Creta, please."),
        ])
        #expect(rig.chat.transcript.turns.last?.text == "The Creta, please.")
    }

    @Test func eventsAndScreensGoOnlyOnALiveChat() throws {
        let rig = ChatRig()
        rig.chat.sendEvent(name: "stalled_on_step", detail: nil, data: [:])
        rig.chat.sendContext(["context": ["screen": "a"]])
        #expect(rig.network.sockets.isEmpty, "an event never opens a conversation")
        let socket = rig.online()
        rig.chat.sendEvent(name: "stalled_on_step", detail: "stuck", data: [:])
        rig.chat.sendContext(["context": ["screen": "b"], "seq": 2])
        #expect(socket.sentTypes == ["app_event", "app_context"])
    }

    @Test func aSocketThatNeverOpensIsRetried() throws {
        let rig = ChatRig()
        rig.chat.open()
        rig.scheduler.advance(15.1)
        #expect(rig.chat.status == .reconnecting(attempt: 1))
        #expect(rig.network.sockets.first?.closed == true)
    }

    @Test func noSessionIsRetriedLikeADrop() {
        let rig = ChatRig()
        rig.session = nil
        rig.chat.open()
        #expect(rig.chat.status == .reconnecting(attempt: 1))
        #expect(rig.network.posts.isEmpty)
    }
}

/// The instance: the chat on its fakes, components and events routed to it.
@Suite @MainActor struct ChatInstanceTests {
    @Test func theChatCarriesTheIdentityAndTheTicketOrderKeepsThePerson() throws {
        let rig = PlatformRig(variables: Dictionary(uniqueKeysWithValues: (0..<14).map { ("build\($0)", "v\($0)") }))
        defer { rig.sandbox.clean() }
        rig.session(["identity": ["field": "user_id"]])
        rig.graine.identify(["user_id": "P-9", "name": "Asha"], memory: false)
        rig.graine.chat.open()
        let ticket = try #require(rig.network.bodies("/api/embed/ticket").first)
        let metadata = try #require(ticket["metadata"] as? [String: String])
        #expect(metadata["name"] == "Asha", "the person survives a dozen build-time variables")
        #expect(metadata["user_id"] == nil)
        #expect((ticket["identity"] as? [String: Any])?["value"] as? String == "P-9")
        #expect(ticket["memory"] as? Bool == false)
        #expect(ticket["mode"] as? String == "text")
    }

    @Test func aComponentFromTheChatIsAnsweredOnTheChat() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session()
        let heard = HeardListener()
        rig.graine.addListener(heard)
        rig.graine.chat.open()
        let socket = try #require(rig.network.socket)
        socket.open()
        socket.clearSent()
        socket.frame(["type": "widget", "widget": ["widget_id": "w7", "kind": "choices"]])
        socket.frame(["type": "end_of_stream"]) // the agent's opening was the component
        #expect(heard.widgets.first?["widget_id"] as? String == "w7")
        let shown = try #require(rig.graine.componentFrame)
        #expect(GraineInApp.componentId(shown) == "w7")
        rig.graine.answerComponent(widgetId: "w7", data: ["choice": "yes"], summary: "Yes")
        #expect(socket.sentTypes == ["widget_result", "text"])
        #expect(rig.graine.componentFrame == nil)
    }

    @Test func aClosedComponentComesBackExactlyAsItWas() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        let heard = HeardListener()
        rig.graine.addListener(heard)
        #expect(!rig.graine.reopenComponent(), "nothing to reopen")
        rig.graine.componentArrived(["widget_id": "w1", "kind": "info_card"])
        rig.graine.componentDismissed()
        #expect(rig.graine.componentFrame == nil)
        #expect(rig.graine.reopenComponent())
        #expect(heard.widgets.count == 2)
        let back = try #require(rig.graine.componentFrame)
        #expect(GraineInApp.componentId(back) == "w1")
        #expect(!rig.graine.reopenComponent(), "once")
    }

    @Test func frictionReachesTheChatWhileItIsLive() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session()
        rig.graine.chat.open()
        let socket = try #require(rig.network.socket)
        socket.open()
        socket.clearSent()
        rig.graine.reportEvent("stalled_on_step", detail: "Stuck on PAN", data: ["cooldown_seconds": 20])
        let frame = try #require(socket.sentFrames.last)
        #expect(frame["type"] as? String == "app_event")
        #expect((frame["event"] as? [String: Any])?["name"] as? String == "stalled_on_step")
    }

    @Test func theAgentFinishingAMessageIsHeard() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session()
        let heard = HeardListener()
        rig.graine.addListener(heard)
        rig.graine.chat.open()
        let socket = try #require(rig.network.socket)
        socket.open()
        socket.frame(["type": "text", "data": "Welcome!<end_of_stream>"])
        #expect(heard.messages.map { $0.text } == ["Welcome!"])
        #expect(heard.messages.first?.proactive == true)
        #expect(rig.graine.chat.turns.count == 1)
        #expect(rig.graine.chat.status == .connected)
    }

    @Test func clearEmptiesTheChatOnScreenOnly() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session()
        rig.graine.chat.open()
        let socket = try #require(rig.network.socket)
        socket.open()
        socket.frame(["type": "text", "data": "Welcome!<end_of_stream>"])
        #expect(rig.graine.chat.turns.count == 1)
        rig.graine.chat.clear()
        #expect(rig.graine.chat.turns.isEmpty)
        #expect(rig.graine.chat.status == .connected, "the conversation goes on")
        #expect(rig.graine.chat.isOpen)
        #expect(rig.network.sockets.count == 1, "no new conversation")
    }

    /// 0.14.0 (DESIGN.md "Who a chat belongs to"): A's conversation leaves the screen; a line not yet sent stays, and goes next.
    @Test func anotherCustomerOnThisPhoneStartsWithAnEmptyChat() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session()
        rig.graine.identify(["user_id": "A"])
        rig.graine.chat.open()
        let a = try #require(rig.network.socket)
        a.open()
        a.frame(["type": "text", "data": "<beginning_of_stream>Hi! How can I help?<end_of_stream>"])
        rig.graine.chat.send("my card number is …")
        #expect(rig.graine.chat.turns.count == 2)
        rig.graine.identify(["user_id": "B"])
        #expect(rig.graine.chat.turns.isEmpty, "A's conversation is not B's to read")
        // Not connected: another customer's lines leave the screen all the same.
        let b = try #require(rig.network.socket)
        b.open()
        b.frame(["type": "text", "data": "<beginning_of_stream>Hello!<end_of_stream>"])
        rig.graine.chat.close()
        rig.graine.identify(["user_id": "C"])
        #expect(rig.graine.chat.turns.isEmpty)
        #expect(rig.network.sockets.count == 2, "and nothing connects until the next open")
    }
}

/// The chat window's upcoming-calls card: fetched when the chat opens, cancelled from its rows.
@Suite @MainActor struct ChatUpcomingCallsTests {
    private func settle() async throws {
        // The answers are applied on the main queue's next turns.
        try await Task.sleep(nanoseconds: 60_000_000)
    }

    @Test func openingTheChatFetchesTheCustomersBookedCalls() async throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session(["calls": ["hosted": true]])
        rig.graine.identify(["user_id": "P-1"])
        let soon = Date().addingTimeInterval(3_600)
        let later = soon.addingTimeInterval(86_400)
        rig.network.replies["/api/embed/calls/list"] = (200, """
        {"calls":[{"id":"late","at":"\(Scheduling.isoTime(later))","status":"scheduled","source":"agent","reason":null},
                  {"id":"soon","at":"\(Scheduling.isoTime(soon))","status":"scheduled","source":"sdk","reason":"KYC"},
                  {"id":"done","at":"\(Scheduling.isoTime(soon))","status":"completed","source":"sdk","reason":null}]}
        """)
        rig.graine.chat.open()
        try await settle()
        #expect(rig.graine.chat.upcomingCalls.map { $0.id } == ["soon", "late"], "still to ring, soonest first")
        let body = try #require(rig.network.bodies("/api/embed/calls/list").first)
        #expect((body["identity"] as? [String: Any])?["value"] as? String == "P-1")
    }

    @Test func noCardWhereGraineDoesNotRingTheApp() async throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session(["calls": ["hosted": false]])
        rig.graine.chat.open()
        try await settle()
        #expect(rig.network.bodies("/api/embed/calls/list").isEmpty)
        #expect(rig.graine.chat.upcomingCalls.isEmpty)
    }

    @Test func aCancelledCallLeavesTheCardAndAFailedOneSaysSo() async throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session(["calls": ["hosted": true]])
        let at = Scheduling.isoTime(Date().addingTimeInterval(7_200))
        rig.network.replies["/api/embed/calls/list"] = (200, #"{"calls":[{"id":"a","at":"\#(at)","status":"scheduled"},{"id":"b","at":"\#(at)","status":"scheduled"}]}"#)
        rig.graine.chat.open()
        try await settle()
        #expect(rig.graine.chat.upcomingCalls.count == 2)
        rig.graine.chat.cancelUpcomingCall(id: "a")
        try await settle()
        #expect(rig.graine.chat.upcomingCalls.map { $0.id } == ["b"])
        #expect(rig.network.bodies("/api/embed/calls/cancel").first?["callId"] as? String == "a")
        rig.network.replies["/api/embed/calls/cancel"] = (503, #"{"error":"Try again shortly.","code":"unavailable"}"#)
        rig.graine.chat.cancelUpcomingCall(id: "b")
        try await settle()
        #expect(rig.graine.chat.upcomingCalls.map { $0.id } == ["b"], "kept, to try again")
        #expect(rig.graine.chat.cancelFailed.contains("b"))
        #expect(!rig.graine.chat.cancelling.contains("b"))
    }

    @Test func bookingACallShowsItOnTheCard() async throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session(["calls": ["hosted": true, "scheduling": ["usersCanBook": true]]])
        let at = Date().addingTimeInterval(5_400)
        rig.network.replies["/api/embed/calls/schedule"] = (201, #"{"call":{"id":"n1","at":"\#(Scheduling.isoTime(at))","status":"scheduled","source":"sdk","reason":null}}"#)
        rig.network.replies["/api/embed/calls/list"] = (200, #"{"calls":[{"id":"n1","at":"\#(Scheduling.isoTime(at))","status":"scheduled","source":"sdk","reason":null}]}"#)
        _ = try await rig.graine.scheduleCall(at: at)
        try await settle()
        #expect(rig.graine.chat.upcomingCalls.map { $0.id } == ["n1"])
    }

    @Test func theStartersWaitForTheCustomersFirstWords() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session()
        #expect(rig.graine.chat.awaitingFirstMessage)
        rig.graine.chat.send("hello")
        #expect(!rig.graine.chat.awaitingFirstMessage)
    }
}
