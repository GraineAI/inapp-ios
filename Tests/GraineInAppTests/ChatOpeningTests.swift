import Foundation
import Testing
@testable import GraineInApp

/*
 * THE AGENT'S OPENING FIRST (sdk/contract/DESIGN.md): a chat opens with the
 * agent — its welcome, a first message its model writes, or the history that
 * stands in for one — and what the customer says waits until that is over: an
 * end marker (on its own, the agent opens with nothing), a history, or two
 * seconds from the open. Every connection opens so, a reconnect too. What the
 * agent began before the customer's lines went is drawn above them, whole.
 *
 * A client's app, 10 Dec 2026: "hello" typed as the chat opened came back with
 * the welcome under it, as if the welcome answered it, then the reply. A line
 * typed before the connection opened waited (0.15.7); the same line typed a
 * moment after it opened did not, and met the same fault.
 */

private let begin = "<beginning_of_stream>"
private let end = "<end_of_stream>"

private extension FakeSocket {
    /// The agent's words, as Graine sends them.
    func says(_ data: String) { frame(["type": "text", "data": data]) }
    /// The customer's messages that went out on this connection, in order.
    var messages: [String] { sentFrames.filter { $0["type"] as? String == "text" }.compactMap { $0["data"] as? String } }
}

private extension ChatRig {
    /// What is on screen, top to bottom.
    var said: [String] { chat.transcript.turns.map(\.text) }
    var deliveries: [GraineChatTurn.Delivery] { chat.transcript.turns.filter { $0.role == .customer }.map(\.delivery) }
    /// After a drop: the next connection, open.
    func reconnected() -> FakeSocket {
        scheduler.advance(ChatWire.reconnectDelays[0] + 0.01)
        network.socket!.open()
        return network.socket!
    }
}

private let component: [String: Any] = ["type": "widget", "widget": ["widget_id": "w1", "kind": "choices"]]

@Suite struct ChatOpeningTests {
    // MARK: - contract/chat.json

    /// Every case of the shared contract, driven through a real connection: the turns, the typing dots, and what went on the wire.
    @Test func chatTurnsAreAssembledAsTheContractSays() throws {
        let contract = try ContractFile.load("chat.json")
        #expect((contract["openingWaitMs"] as? NSNumber)?.doubleValue == ChatWire.openingWaitSeconds * 1000)
        let cases = try #require(contract["cases"] as? [[String: Any]])
        #expect(!cases.isEmpty)
        for c in cases {
            let name = c["name"] as? String ?? "?"
            let steps = c["steps"] as? [[String: Any]] ?? []
            // This client's dots have no time limit of their own.
            if steps.contains(where: { $0["typing_timeout"] != nil }) { continue }
            let rig = ChatRig()
            // A conversation under way: the agent's opening is over.
            var socket = rig.online()
            for step in steps {
                if let frame = step["frame"] as? [String: Any] {
                    socket.frame(frame)
                } else if let text = (step["send"] ?? step["send_held"] ?? step["send_offline"]) as? String {
                    rig.chat.send(text)
                } else if step["drop"] != nil {
                    socket.fail("closed (1006)")
                } else if step["reconnect"] != nil {
                    // A line sent while it was down asks for the next connection at once; else the ladder does.
                    if rig.network.socket === socket { rig.scheduler.advance(ChatWire.reconnectDelays[0] + 0.01) }
                    let next = try #require(rig.network.socket)
                    #expect(next !== socket, "\(name): it did not connect again")
                    socket = next
                    socket.open()
                } else if step["opening_timeout"] != nil {
                    rig.scheduler.advance(ChatWire.openingWaitSeconds)
                } else {
                    Issue.record("\(name): unknown step \(step)")
                }
            }
            func line(_ role: String, _ live: Bool, _ proactive: Bool, _ pending: Bool, _ text: String) -> String {
                "\(role) live=\(live) proactive=\(proactive) pending=\(pending): \(text)"
            }
            let got = rig.chat.transcript.turns.map {
                line($0.role == .agent ? "agent" : "customer", $0.live, $0.proactive, $0.delivery == .sending, $0.text)
            }
            let want = (c["turns"] as? [[String: Any]] ?? []).map {
                line($0["role"] as? String ?? "", $0["live"] as? Bool ?? false, $0["proactive"] as? Bool ?? false,
                     $0["pending"] as? Bool ?? false, $0["text"] as? String ?? "")
            }
            #expect(got == want, "\(name)")
            #expect(rig.chat.typing == c["typing"] as? Bool, "\(name): typing")
            if let sent = c["sent"] as? [String] { #expect(rig.network.sockets.flatMap(\.messages) == sent, "\(name): sent") }
        }
    }

    // MARK: - Typed while the chat connects

    @Test func aLineTypedWhileItConnectsGoesAfterTheWelcomeAndIsDrawnUnderIt() throws {
        let rig = ChatRig()
        rig.chat.send("hello")
        let socket = try #require(rig.network.socket)
        socket.open()
        #expect(socket.sentTypes == ["init"], "held for the agent's opening")
        #expect(rig.deliveries == [.sending])
        socket.says(begin + "Hi! I'm Asha." + end)
        #expect(socket.messages == ["hello"], "sent once the welcome is over")
        #expect(rig.said == ["Hi! I'm Asha.", "hello"])
        #expect(rig.chat.transcript.turns.first?.proactive == true, "the welcome is the agent's own, not an answer")
        #expect(rig.deliveries == [.sent])
        socket.says(begin + "How can I help?" + end)
        #expect(rig.said == ["Hi! I'm Asha.", "hello", "How can I help?"])
    }

    @Test func withNoWelcomeTheWaitingLineGoesAfterTwoSecondsAndItsAnswerStaysUnderIt() throws {
        let rig = ChatRig()
        rig.chat.send("hello")
        let socket = try #require(rig.network.socket)
        socket.open()
        rig.scheduler.advance(ChatWire.openingWaitSeconds - 0.1)
        #expect(socket.sentTypes == ["init"])
        rig.scheduler.advance(0.2)
        #expect(socket.sentTypes == ["init", "text"])
        socket.says(begin + "Hi! How can I help?" + end)
        #expect(rig.said == ["hello", "Hi! How can I help?"])
    }

    @Test func aLineTypedWhileTheWelcomeIsWrittenLeavesItWholeAndGoesAfterIt() throws {
        let rig = ChatRig()
        rig.chat.send("hello")
        let socket = try #require(rig.network.socket)
        socket.open()
        socket.says(begin + "Hi! ")
        rig.chat.send("anyone?")
        socket.says("I'm Asha." + end)
        #expect(rig.said == ["Hi! I'm Asha.", "hello", "anyone?"])
        #expect(socket.messages == ["hello", "anyone?"])
    }

    // MARK: - Typed after it opened

    @Test func aLineTypedJustAfterItOpenedWaitsForTheWelcomeToo() {
        let rig = ChatRig()
        let socket = rig.connect()
        #expect(rig.chat.status == .connected)
        rig.chat.send("hello")
        #expect(socket.messages.isEmpty, "the welcome is still to come")
        #expect(rig.said == ["hello"] && rig.deliveries == [.sending], "on screen at once, still to go")
        socket.says(begin + "Hi! I'm Asha." + end)
        #expect(socket.messages == ["hello"], "sent once the welcome is over")
        #expect(rig.said == ["Hi! I'm Asha.", "hello"])
        #expect(rig.chat.transcript.turns.first?.proactive == true, "the agent's own, not an answer")
        #expect(rig.deliveries == [.sent])
        #expect(rig.chat.typing, "its reply is waited for from now")
        socket.says(begin + "How can I help?" + end)
        rig.chat.send("Where is my order?")
        #expect(rig.said == ["Hi! I'm Asha.", "hello", "How can I help?", "Where is my order?"])
        #expect(socket.messages == ["hello", "Where is my order?"], "past the opening, a line goes as it is typed")
    }

    /// The welcome is the last thing on screen as the customer sends: one bubble, never two halves with the line between them.
    @Test func aLineTypedUnderTheOpeningStillBeingWrittenLeavesItWhole() {
        let rig = ChatRig()
        let socket = rig.connect()
        socket.says(begin + "Hi! ")
        rig.chat.send("hello")
        #expect(rig.said == ["Hi! ", "hello"])
        #expect(rig.chat.transcript.turns.first?.live == true, "still being written")
        socket.says("I'm Asha.")
        #expect(socket.messages.isEmpty)
        socket.says(end)
        #expect(rig.said == ["Hi! I'm Asha.", "hello"])
        #expect(rig.ended.map(\.text) == ["Hi! I'm Asha."], "heard whole, once")
        #expect(socket.messages == ["hello"])
    }

    /// A first message the agent's model writes can take longer than the wait. Graine answers nothing before it is over.
    @Test func anOpeningLongerThanTheWaitIsLeftWholeToo() {
        let rig = ChatRig()
        let socket = rig.connect()
        socket.says(begin + "Hi! ")
        rig.scheduler.advance(ChatWire.openingWaitSeconds)
        rig.chat.send("hello")
        #expect(socket.messages == ["hello"], "the wait is over: it goes at once")
        socket.says("I'm Asha.")
        rig.chat.send("anyone?")
        socket.says(" How can I help?" + end)
        #expect(rig.said == ["Hi! I'm Asha. How can I help?", "hello", "anyone?"])
        #expect(rig.ended.map(\.text) == ["Hi! I'm Asha. How can I help?"])
        // The reply is an ordinary turn: what the customer says next ends it, as it always has.
        socket.says(begin + "Let me ")
        rig.chat.send("never mind")
        socket.says("check." + end)
        #expect(rig.said == ["Hi! I'm Asha. How can I help?", "hello", "anyone?", "Let me ", "never mind", "check."])
    }

    /// Its words answer nobody: the line that went while it was written is still waiting for its reply, and the chat says so.
    @Test func aLineThatWentDuringALongOpeningStillWaitsForItsReply() {
        let rig = ChatRig()
        let socket = rig.connect()
        rig.chat.send("hello")
        socket.says(begin + "Hi! ")
        #expect(!rig.chat.typing, "the line has not gone")
        rig.scheduler.advance(ChatWire.openingWaitSeconds)
        #expect(socket.messages == ["hello"] && rig.chat.typing)
        socket.says("I'm Asha." + end)
        #expect(rig.chat.typing, "that was the opening, not the reply")
        socket.says(begin)
        #expect(rig.chat.typing)
        socket.says("How can I help?")
        #expect(!rig.chat.typing, "the reply")
        #expect(rig.said == ["Hi! I'm Asha.", "hello", "How can I help?"])
    }

    /// An app may write as it hears the chat is connected: from the status, or from the open itself.
    @Test func whatAnAppSendsAsTheChatConnectsWaitsToo() {
        let rig = ChatRig()
        var wrote = false
        rig.heard = { [unowned rig] event in
            if case .changed = event, rig.chat.status == .connected, !wrote {
                wrote = true
                rig.chat.send("from the status")
            }
            if case .opened = event { rig.chat.send("from the open") }
        }
        let socket = rig.connect()
        #expect(rig.said == ["from the status", "from the open"])
        #expect(socket.messages.isEmpty)
        socket.says(begin + "Hi!" + end)
        #expect(socket.messages == ["from the status", "from the open"])
        #expect(rig.said == ["Hi!", "from the status", "from the open"])
    }

    // MARK: - When the opening is over

    @Test func anEndMarkerOnItsOwnSaysTheAgentOpensWithNothing() {
        let markers: [[String: Any]] = [["type": "text", "data": end], ["type": "end_of_stream"]]
        for marker in markers {
            let rig = ChatRig()
            let socket = rig.connect()
            rig.chat.send("hello")
            #expect(socket.messages.isEmpty)
            socket.frame(marker)
            #expect(socket.messages == ["hello"], "at once: there is nothing to wait for")
            #expect(rig.said == ["hello"] && rig.ended.isEmpty, "a marker is no message")
            socket.says(begin + "Hi! How can I help?" + end)
            #expect(rig.said == ["hello", "Hi! How can I help?"], "the answer, under it")

            let later = ChatRig()
            let other = later.connect()
            other.frame(marker)
            later.chat.send("hello")
            #expect(other.messages == ["hello"], "typed once the opening is over: it goes as it is typed")
        }
    }

    @Test func aHistoryEndsTheOpeningWhateverItRestores() {
        let earlier: [String: Any] = ["id": "h1", "role": "assistant", "text": "Your refund was approved.", "at": "2026-10-20T09:00:00Z"]
        let histories: [(turns: Any, shown: [String])] = [
            ([earlier], ["Your refund was approved.", "Is it through?"]),
            ([Any](), ["Is it through?"]),
            ("none", ["Is it through?"]),
        ]
        for history in histories {
            let rig = ChatRig()
            let socket = rig.connect()
            rig.chat.send("Is it through?")
            #expect(socket.messages.isEmpty)
            socket.frame(["type": "history", "turns": history.turns, "continued": true])
            #expect(socket.messages == ["Is it through?"], "\(history.turns)")
            #expect(rig.said == history.shown, "\(history.turns)")
            #expect(rig.deliveries.last == .sent)
        }
    }

    @Test func theWaitIsTwoSecondsFromTheOpenNotFromTheMessage() {
        #expect(ChatWire.openingWaitSeconds == 2)
        let rig = ChatRig()
        let socket = rig.connect()
        rig.scheduler.advance(1.5)
        rig.chat.send("hello")
        rig.chat.send("anyone?")
        rig.scheduler.advance(0.4)
        #expect(socket.messages.isEmpty)
        rig.scheduler.advance(0.2)
        #expect(socket.messages == ["hello", "anyone?"], "in order")
        rig.chat.send("I need help")
        #expect(socket.messages == ["hello", "anyone?", "I need help"], "once over, it is over for the connection")
        socket.says(begin + "Hi! How can I help?" + end)
        #expect(rig.said == ["hello", "anyone?", "I need help", "Hi! How can I help?"], "a turn begun after they went is their answer")
    }

    @Test func withNothingTypedNothingIsSentWhenTheOpeningIsOver() {
        for opening in [[begin + "Hi!" + end], [end], []] {
            let rig = ChatRig()
            let socket = rig.connect()
            opening.forEach(socket.says)
            rig.scheduler.advance(ChatWire.openingWaitSeconds + 0.1)
            #expect(socket.sentTypes == ["init"], "\(opening)")
            #expect(!rig.chat.typing, "\(opening): nobody asked anything")
        }
    }

    // MARK: - Where the opening is drawn

    /// Drawn beside the messages, not as one, a component still is the opening: it holds the line until its end marker.
    @Test func anOpeningThatIsOnlyAComponentHoldsTheLineUntilItsEndMarker() {
        let rig = ChatRig()
        let socket = rig.connect()
        rig.chat.send("hello")
        socket.says(begin)
        socket.frame(["type": "widget_pending", "widget": ["kind": "choices"]])
        socket.frame(component)
        #expect(rig.widgets.count == 1)
        #expect(socket.messages.isEmpty, "the component is the opening, and it is not over")
        socket.says(end)
        #expect(socket.messages == ["hello"])
        #expect(rig.said == ["hello"])
        socket.says(begin + "Which one?" + end)
        #expect(rig.said == ["hello", "Which one?"], "said once the line had gone: its answer")
    }

    /// Its place is where the turn began, not where its first words came: after its start marker, or a component, they can be slow.
    @Test func theWordsOfAnOpeningThatBeganBeforeTheLinesWentGoAboveThem() {
        let begins: [(how: String, frames: [[String: Any]])] = [
            ("its start marker", [["type": "text", "data": begin]]),
            ("a start marker of its own", [["type": "beginning_of_stream"]]),
            ("a component", [["type": "text", "data": begin], ["type": "widget_pending", "widget": ["kind": "choices"]], component]),
        ]
        for (how, frames) in begins {
            for typed in ["before it began", "after it began", "once the wait was over"] {
                let rig = ChatRig()
                let socket = rig.connect()
                if typed == "before it began" { rig.chat.send("hello") }
                frames.forEach(socket.frame)
                if typed == "after it began" { rig.chat.send("hello") }
                rig.scheduler.advance(ChatWire.openingWaitSeconds)
                if typed == "once the wait was over" { rig.chat.send("hello") }
                rig.chat.send("anyone?")
                #expect(socket.messages == ["hello", "anyone?"], "\(how), typed \(typed)")
                socket.says("Hi! ")
                socket.says("I'm Asha." + end)
                #expect(rig.said == ["Hi! I'm Asha.", "hello", "anyone?"], "\(how), typed \(typed)")
                #expect(rig.chat.transcript.turns.first?.proactive == true, "\(how), typed \(typed)")
                socket.says(begin + "How can I help?" + end)
                #expect(rig.said == ["Hi! I'm Asha.", "hello", "anyone?", "How can I help?"], "\(how), typed \(typed)")
                #expect(rig.chat.transcript.turns.last?.proactive == false, "\(how), typed \(typed)")
            }
        }
    }

    /// Nothing said where these words began, so nothing promises to say where they end: the customer's line ends them, as it always has.
    @Test func wordsWithNoMarkersEndAsTheCustomersLineGoes() {
        for typed in ["before it opened", "while it waited", "once the wait was over"] {
            let rig = ChatRig()
            if typed == "before it opened" { rig.chat.send("hello") }
            let socket = rig.connect()
            socket.says("Hi! I'm Asha.")
            if typed == "while it waited" { rig.chat.send("hello") }
            #expect(rig.chat.transcript.turns.first?.live == true, "\(typed): a line still to go ends nothing")
            rig.scheduler.advance(ChatWire.openingWaitSeconds)
            if typed == "once the wait was over" { rig.chat.send("hello") }
            #expect(socket.messages == ["hello"], "\(typed)")
            socket.says("How can I help?")
            rig.chat.send("Where is my order?")
            socket.says("It left this morning.")
            #expect(rig.said == ["Hi! I'm Asha.", "hello", "How can I help?", "Where is my order?", "It left this morning."], "\(typed)")
        }
    }

    // MARK: - Every connection

    @Test func aReconnectOpensTheSameWay() {
        let rig = ChatRig()
        let first = rig.online()
        first.says(begin + "Hi! I'm Asha." + end)
        rig.chat.send("Where is my order?")
        first.says(begin + "It left this morning." + end)

        // The conversation goes on: its history stands in for a welcome.
        first.fail("network lost")
        let second = rig.reconnected()
        rig.chat.send("And the other one?")
        #expect(second.messages.isEmpty && rig.deliveries.last == .sending, "held again")
        second.frame(["type": "history", "continued": true, "turns": [
            ["id": "h1", "role": "user", "text": "Where is my order?", "at": "2026-10-20T09:00:00Z"],
            ["id": "h2", "role": "assistant", "text": "It left this morning.", "at": "2026-10-20T09:00:02Z"],
        ]])
        #expect(second.messages == ["And the other one?"])
        #expect(rig.said == ["Where is my order?", "It left this morning.", "And the other one?"])
        second.says(begin + "Tomorrow." + end)

        // It could not: the agent greets again, above the line and under the marker.
        second.fail("network lost")
        let third = rig.reconnected()
        rig.chat.send("Thanks")
        #expect(third.messages.isEmpty)
        third.says(begin + "Hi! I'm Asha." + end)
        #expect(third.messages == ["Thanks"])
        #expect(rig.said.suffix(3) == ["Tomorrow.", "Hi! I'm Asha.", "Thanks"])
        #expect(rig.chat.transcript.marks == [rig.chat.transcript.turns[4].id], "the new conversation begins at its welcome")
    }

    // MARK: - What else waits, and what does not

    @Test func aComponentsAnswerGoesAtOnceAndItsSentenceWaitsItsTurn() {
        let rig = ChatRig()
        let socket = rig.connect()
        rig.chat.send("hello")
        socket.frame(component)
        rig.chat.submitWidget(widgetId: "w1", data: ["id": "gold"], summary: "Gold, please.")
        #expect(socket.sentTypes == ["init", "widget_result"])
        #expect(rig.deliveries == [.sending, .sending])
        socket.says(end)
        #expect(socket.sentTypes == ["init", "widget_result", "text", "text"])
        #expect(socket.messages == ["hello", "Gold, please."])
    }

    /// The chat ended before the line went, and is connected again: tried again, the line goes after the opening — or now, when that is over.
    @Test func aLineTriedAgainDuringTheOpeningWaitsAndAfterItGoesAtOnce() {
        for opening in ["still to come", "over"] {
            let rig = ChatRig()
            rig.chat.send("hello")
            rig.network.socket?.open()
            rig.network.socket?.serverClose()
            #expect(rig.deliveries == [.failed], "ended with the line still held: not sent, and it says so")
            let socket = opening == "over" ? rig.online() : rig.connect()
            #expect(rig.deliveries == [.failed] && socket.messages.isEmpty, "nothing sends it again but the customer")
            rig.chat.retry()
            if opening == "still to come" {
                #expect(rig.deliveries == [.sending] && socket.messages.isEmpty, "with the rest, after the opening")
                socket.says(begin + "Hi!" + end)
                #expect(rig.said == ["Hi!", "hello"])
            }
            #expect(socket.messages == ["hello"], "\(opening)")
            #expect(rig.deliveries == [.sent], "\(opening)")
            #expect(rig.chat.typing, "\(opening): its reply is waited for")
            #expect(rig.network.sockets.count == 2)
        }
    }

    /// The line tried again is drawn where it was typed, above the reply being written: that reply goes on, whole.
    @Test func aLineTriedAgainLeavesTheReplyBeingWrittenWhole() {
        let rig = ChatRig()
        rig.chat.send("hello")
        rig.network.socket?.open()
        rig.network.socket?.serverClose()
        let socket = rig.online()
        rig.chat.send("anyone?")
        socket.says(begin + "Yes, ")
        rig.chat.retry()
        #expect(socket.messages == ["anyone?", "hello"])
        socket.says("I'm here." + end)
        #expect(rig.said == ["hello", "anyone?", "Yes, I'm here."])
    }

    /// Tried again once the opening had begun, it still went after it: the opening's words are above it, as above the others.
    @Test func aLineTriedAgainAsTheOpeningIsWrittenIsUnderIt() {
        for words in ["come while it waits", "come after it went"] {
            let rig = ChatRig()
            rig.chat.send("hello")
            rig.network.socket?.open()
            rig.network.socket?.serverClose()
            let socket = rig.connect()
            socket.says(begin)
            rig.chat.send("anyone?")
            rig.chat.retry()
            if words == "come after it went" { rig.scheduler.advance(ChatWire.openingWaitSeconds) }
            socket.says("Hi! I'm Asha." + end)
            #expect(socket.messages == ["anyone?", "hello"], "\(words)")
            #expect(rig.said == ["Hi! I'm Asha.", "hello", "anyone?"], "\(words)")
        }
    }

    @Test func onlyTwentyLinesWaitForTheOpening() {
        let rig = ChatRig()
        let socket = rig.connect()
        for i in 0...ChatWire.queueLimit { rig.chat.send("m\(i)") }
        #expect(rig.deliveries == [.failed] + Array(repeating: .sending, count: ChatWire.queueLimit), "the oldest is not sent, and says so")
        socket.says(end)
        #expect(socket.messages == (1...ChatWire.queueLimit).map { "m\($0)" })
    }

    // MARK: - A line still held when the connection goes

    @Test func aDropSendsTheHeldLineOnTheNextConnectionAfterItsOwnOpening() {
        let rig = ChatRig()
        let first = rig.connect()
        rig.scheduler.advance(0.5)
        rig.chat.send("hello")
        first.fail("network lost")
        #expect(rig.chat.status == .reconnecting(attempt: 1))
        #expect(rig.deliveries == [.sending], "as a line typed offline waits")
        let second = rig.reconnected()
        // Two seconds from the first open: that wait went with its connection.
        rig.scheduler.advance(0.6)
        #expect(second.messages.isEmpty)
        second.says(begin + "Hi! I'm Asha." + end)
        #expect(second.messages == ["hello"] && first.messages.isEmpty, "once, on the connection that is up")
        #expect(rig.said == ["Hi! I'm Asha.", "hello"])
    }

    /// Its end marker will not come now: on the next connection it claims no place, and a reply is a reply.
    @Test func anOpeningCutOffByADropIsOver() {
        let rig = ChatRig()
        let first = rig.connect()
        first.says(begin + "Hi! ")
        first.fail("network lost")
        #expect(rig.chat.transcript.turns.map(\.live) == [false])
        let second = rig.reconnected()
        second.frame(["type": "history", "continued": true, "turns": [Any]()])
        rig.chat.send("hello")
        #expect(second.messages == ["hello"] && rig.chat.typing)
        second.says("How can I help?" + end)
        #expect(!rig.chat.typing)
        #expect(rig.said == ["Hi! ", "hello", "How can I help?"])
    }

    @Test func leavingKeepsTheHeldLineForTheNextOpen() {
        let rig = ChatRig()
        let first = rig.connect()
        rig.chat.send("hello")
        rig.chat.close()
        rig.scheduler.advance(60)
        #expect(first.messages.isEmpty && first.sentTypes.last == "stop")
        #expect(rig.chat.status == .idle && rig.deliveries == [.sending])
        let second = rig.connect()
        #expect(second.messages.isEmpty)
        second.says(end)
        #expect(second.messages == ["hello"])
    }

    @Test func anotherCustomerTakesTheHeldLineToTheirOwnConnection() {
        let rig = ChatRig()
        let first = rig.connect()
        first.says(begin + "Hi! ")
        rig.chat.send("hello")
        rig.identity = IdentityWire.Fields(value: "P-2", installId: "i-1", memory: true, timezone: "Asia/Kolkata", callId: nil)
        rig.chat.identityChanged(to: "P-2")
        #expect(rig.said == ["hello"] && rig.deliveries == [.sending], "the line stays; the opening was the customer's before")
        let second = rig.connect()
        #expect(second !== first && second.messages.isEmpty)
        second.says(begin + "Hello!" + end)
        #expect(second.messages == ["hello"] && first.messages.isEmpty)
        #expect(rig.said == ["Hello!", "hello"])
    }

    @Test func clearingTheScreenDuringTheOpeningStillSendsTheLine() {
        let rig = ChatRig()
        let socket = rig.connect()
        socket.says(begin + "Hi! ")
        rig.chat.send("hello")
        rig.chat.clearScreen()
        #expect(rig.said.isEmpty)
        socket.says("I'm Asha." + end)
        #expect(socket.messages == ["hello"], "a clear empties the screen, not what waits to go")
        #expect(rig.said == ["I'm Asha."], "what came after it")

        // Cleared after the line went, with the opening's words still to come: they are above what is typed next.
        let slow = ChatRig()
        let other = slow.connect()
        other.says(begin)
        slow.chat.send("hello")
        slow.scheduler.advance(ChatWire.openingWaitSeconds)
        slow.chat.clearScreen()
        slow.chat.send("anyone?")
        other.says("Hi! I'm Asha." + end)
        #expect(other.messages == ["hello", "anyone?"] && slow.said == ["Hi! I'm Asha.", "anyone?"])
    }

    // MARK: - What the chat says meanwhile

    @Test func aHeldLineLeavesTheChatConnected() {
        let rig = ChatRig()
        rig.connect()
        rig.chat.send("hello")
        #expect(rig.deliveries == [.sending])
        #expect(rig.chat.status == .connected && rig.chat.publicStatus == .connected, "never offline: there is a connection")
        #expect(ChatWindowRules.banner(status: rig.chat.status, wasOnline: rig.chat.wasOnline, turns: rig.chat.transcript.turns) == nil)
        #expect(!rig.chat.typing, "Graine has nothing to answer yet")
    }
}

/// The instance, and the Objective-C facade Kotlin Multiplatform's iOS side reads.
@Suite @MainActor struct ChatOpeningInstanceTests {
    @Test func theLineIsOnScreenAtOnceAndWaitsOnAConnectedChat() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session()
        rig.graine.chat.open()
        let socket = try #require(rig.network.socket)
        socket.open()
        let facade = GraineObjC(graine: rig.graine).chat
        facade.send("hello")
        #expect(rig.graine.chat.status == .connected && rig.graine.chat.turns.map(\.delivery) == [.sending])
        #expect(facade.phase == "connected" && facade.turns.map(\.delivery) == ["sending"])
        #expect(socket.messages.isEmpty)
        socket.says(begin + "Hi! I'm Asha." + end)
        #expect(rig.graine.chat.turns.map(\.text) == ["Hi! I'm Asha.", "hello"])
        #expect(facade.turns.map(\.delivery) == ["sent", "sent"])
        #expect(socket.messages == ["hello"])
    }
}
