import Foundation

/**
 * THE CHAT'S CONNECTION — a typed conversation with the agent on its own
 * socket, kept up while the customer is in the chat.
 *
 * The React Native SDK's text path, with the three things it lacked: it
 * reconnects after a drop (1, 2, 4, 8, 15, 15 seconds, then offline until the
 * customer sends something or asks to retry), a message typed while it is not
 * connected waits and goes when it is (never shown and silently lost), and an
 * agent turn ends on its end marker, so each reply is its own bubble.
 *
 * THE AGENT'S OPENING FIRST (DESIGN.md): every connection opens with the agent
 * — its welcome, a first message its model writes, or the history that stands
 * in for one. Until that is over, two seconds at most, what the customer says
 * waits (`holding`), typed while the chat connected or just after it did; then
 * it goes, in order.
 *
 * Each connect is a new conversation for the agent — a fresh ticket and
 * `init`, the screen and the identity as they are now — while the transcript
 * on screen stays. A server that closes the conversation itself (the agent
 * ended it, the workspace is out of credit, the agent was turned off, or
 * Graine let it go — idle, 4408, or at the session's time limit, 4410, when
 * the header says "Disconnected") is not dialled again on its own: the next
 * message does it, so a refused agent is not hammered and a customer who comes
 * back still gets an answer.
 *
 * HOW LONG A CONVERSATION LASTS (DESIGN.md): closing the chat window does not
 * end it at once. With no window showing it (`shown(false)`), the chat stays
 * connected — a window back in time continues the same conversation, nothing
 * on screen changes — for the close delay (15 seconds unless the app sets
 * another, 0–300) after the later of the moment the last window left and the
 * last message either way; then it hangs up, as `close` does. (It was five
 * minutes of quiet in 0.14.0–0.14.1.)
 *
 * WHO A CHAT BELONGS TO (DESIGN.md): a connection belongs to whoever was
 * identified when its ticket was asked for — nobody, before `identify()`.
 * Another identity while it is connected or connecting, and it is made again
 * for that one (`identityChanged`).
 *
 * Foundation only, behind the calls' seams (CallNetwork, CallScheduler): the
 * same code runs on the main queue in an app and on a hand-moved clock in
 * `swift test`. Every method may be called from any thread; the work runs on
 * the scheduler's context, and so do the events.
 */
final class ChatConnection {
    struct Setup {
        var publishableKey: String
        var baseUrl: String
        /// Every variable the agent receives, read at each connect.
        var variables: () -> [(String, String)]
        /// The identity fields, read at each connect: a change applies to the next conversation.
        var identity: () -> IdentityWire.Fields?
        /// The screen as `currentContextFrame()` builds it, read when the socket opens.
        var contextFrame: () -> [String: Any]?
        /// The agent's configuration (the SDK's cached session). May call back on any thread.
        var session: (@escaping (GraineSessionConfig?) -> Void) -> Void
        /// Runs one app action and answers — the SDK's action runner. May call back on any thread.
        var runAction: (_ name: String, _ arguments: [String: Any], _ answer: @escaping (GraineActionResult) -> Void) -> Void
        var now: () -> Date = Date.init
        /// Whether two identity values are one customer as Graine keys them: a connection is never made again for the same one.
        var sameCustomer: (String?, String?) -> Bool = { $0 == $1 }
        /// The app's and the user's proofs on the ticket (APP-IDENTITY.md): sealed into it, waited for, cured once.
        var security: EmbedProof? = nil
        /// The agent's server tokens: the ticket carries one when they are in play (CLIENT-TOKENS.md); nil sends none.
        var tokens: ClientTokens? = nil
        /// A line for the app's developer (`GraineConfig.debug`): what became of the chat, never what was said. Nil keeps quiet.
        var log: ((String) -> Void)? = nil
    }

    typealias Status = GraineChatStatus

    enum Event {
        /// The status, the transcript or the typing indicator changed: read them.
        case changed
        case opened(CallEngine.Transport)
        case widget([String: Any])
        case widgetPending([String: Any])
        /// An agent turn finished (settled), with its words.
        case agentTurnEnded(GraineChatTurn)
        /// The customer rated the conversation the agent ended (taken once: one answer per conversation).
        case rated(GraineChatRating)
        /// The connection went, with why (nil for a close we asked for).
        case closed(String?)
        /// No window showed the chat for the close delay, and nothing was said either way meanwhile: it hung up, as `close` does.
        case letGo
        /**
         * The agent refused this app or this user (`app_not_allowed`, or
         * `app_not_verified` / `identity_unverified` after the SDK tried once
         * to cure it), or Graine the server token or the publishable key: the
         * chat is offline (`refusal`), nothing is dialled again on its own, and
         * what was waiting is marked failed but kept — the next try sends it.
         */
        case refused(GraineServiceError)
    }

    private enum Phase {
        case idle
        case preparing
        case open
    }

    private let setup: Setup
    private let network: CallNetwork
    private let scheduler: CallScheduler
    private let onEvent: (Event) -> Void

    // Everything below is touched on the scheduler's context only.
    /// The link's own state: idle, connecting, connected, reconnecting or failed (it gave up). What the chat window draws from.
    private(set) var status: Status = .idle
    /**
     * The chat's status as every SDK says it (`GraineChatStatus.of`): the link's,
     * with `disconnected` while Graine's own end of the conversation stands and
     * `offline` while the customer is in the chat with a message waiting and
     * nothing connecting it.
     */
    var publicStatus: Status {
        let waiting = wanted && transcript.turns.contains { $0.role == .customer && $0.delivery == .sending }
        return GraineChatStatus.of(link: status, disconnected: disconnected, waiting: waiting)
    }
    private(set) var transcript = ChatTranscript()
    /// The customer sent a turn and no reply has started yet.
    private(set) var awaitingReply = false
    /// The agent opened a turn (its start marker) and no words have arrived yet.
    private(set) var agentTyping = false
    private(set) var transport: CallEngine.Transport?
    /**
     * The replies the agent suggests for its latest turn (a `quick_replies`
     * frame). Gone once the customer sends anything, the agent starts another
     * turn, an earlier conversation is restored, or the conversation ends —
     * protocol.ts `foldChat`, pinned by chat-window.json → `fold`.
     */
    private(set) var quickReplies: [GraineQuickReply] = []
    /// The agent ended the conversation (`conversation_end`): the window may ask for a rating. The customer speaking again starts over.
    private(set) var ended = false
    /// The customer's answer to that rating: one per conversation, only after the end.
    private(set) var rating: GraineChatRating?
    /// The socket opened at least once since the customer came into the chat: a drop now is a reconnect, not a first connect.
    private(set) var wasOnline = false
    /**
     * Graine ended the conversation itself — idle (4408) or at the session's
     * time limit (4410): it is not dialled again on its own, and the header
     * says "Disconnected" until the chat connects again.
     */
    private(set) var disconnected = false
    /**
     * Graine refused the last try for the server token or the publishable key
     * (CLIENT-TOKENS.md §2.5): the chat is offline, nothing reconnects by
     * itself, and the lines that were waiting stay for the next try. Nil once
     * the chat connects again.
     */
    private(set) var refusal: GraineServiceError?

    private var phase: Phase = .idle
    private var wanted = false
    /// Why the chat is held down (the app in the background, a native call): it comes back when none is left.
    private var holds = Set<String>()
    private var paused: Bool { !holds.isEmpty }
    private var socket: CallSocket?
    private var generation = 0
    private var attempt = 0
    private var openTimer: CallTimer?
    private var pingTimer: CallTimer?
    private var livenessTimer: CallTimer?
    /// When the last frame arrived, and what the customer said since: nothing tells yet that it reached Graine (`armLiveness`).
    private var lastInbound = 0.0
    private var unheard: [(id: String, text: String)] = []
    /// When the first ping since that frame went out; nil while none waits for its answer.
    private var asked: Double?
    /// The agent's opening is not over: what the customer says waits in the queue until it is (`sendHeld`).
    private var holding = false
    private var holdTimer: CallTimer?
    private var retryTimer: CallTimer?
    private var replyTimer: CallTimer?
    private var queue: [(id: String, text: String)] = []
    private var timers: [Int: CallTimer] = [:]
    private var nextTimerId = 0
    /// No window shows the chat: it is let go once the close delay has passed since it left the last one, and since the last message.
    private var unseen = false
    /// When the last window left — the scheduler's clock.
    private var unseenSince = 0.0
    /// When something was last said either way, or the customer came into the chat — the scheduler's clock.
    private var lastActivity = 0.0
    /// How long a chat no window shows is kept, in seconds: 0 (it closes as the last window leaves) to 300.
    private var closeDelay: Double
    private var idleTimer: CallTimer?
    /// Kept at least until this moment, whatever the close delay: the guide folded the chat away to show the person
    /// something (contract page-guide/1 §10.4) — the scheduler's clock.
    private var keptUntil = 0.0
    /// Who the connection up (or being made) was asked for: the identity value its ticket was asked with (nil: nobody).
    private var owner: String?
    /// A ticket was asked for at least once, so `owner` says whose the connection is.
    private var ownerKnown = false
    /// The log has said how this connection began: with the agent's first message, or an earlier conversation.
    private var begun = false

    init(
        setup: Setup,
        network: CallNetwork,
        scheduler: CallScheduler,
        closeDelaySeconds: Int = ChatWire.closeDelaySeconds,
        onEvent: @escaping (Event) -> Void
    ) {
        self.setup = setup
        self.network = network
        self.scheduler = scheduler
        self.closeDelay = Double(ChatWire.closeDelay(closeDelaySeconds))
        self.onEvent = onEvent
    }

    /// Typing indicator: the agent is working on a reply.
    var typing: Bool { awaitingReply || agentTyping }

    /// The id of the chat's current session: this connection's, from the server's session frame; nil until it arrives.
    var sessionId: String? { transcript.session }

    // MARK: - Driving it

    /// The customer is in the chat: connect, and stay connected.
    func open() {
        scheduler.run { [self] in
            if paused && !wanted { logWaiting() }
            wanted = true
            noteActivity()
            guard !paused else { return }
            if phase == .idle && retryTimer == nil {
                attempt = 0
                connect()
            }
        }
    }

    /// The customer left the chat: hang up, and do not come back on our own. The transcript stays. `why` is for the log.
    func close(_ why: String = "closed by the app, or by its close button") {
        scheduler.run { [self] in
            if wanted { log(why) }
            hangUp()
        }
    }

    /**
     * Whether a chat window shows the chat. Unseen, the conversation stays up
     * — a window back in time continues it — for the close delay after the
     * later of the moment it left the last window and the last message either
     * way; then it hangs up as `close` does, and `letGo` says so. A window
     * showing it again calls the close off.
     */
    func shown(_ visible: Bool) {
        scheduler.run { [self] in
            if !visible && !unseen { unseenSince = scheduler.now }
            unseen = !visible
            watchIdle()
        }
    }

    /**
     * Kept for `seconds` from now even unseen, past the close delay: the guide in the app showed the person something
     * with the chat folded away (contract page-guide/1 §10.4). Only ever lengthens what is kept.
     */
    func keep(for seconds: Double) {
        scheduler.run { [self] in
            keptUntil = max(keptUntil, scheduler.now + seconds)
            if unseen && wanted { watchIdle() }
        }
    }

    /**
     * The close delay, in seconds (clamped to 0–300). A close already waiting
     * waits again with it: from the same moments, the new length — at once
     * when that is already past.
     */
    func setCloseDelay(_ seconds: Int) {
        scheduler.run { [self] in
            closeDelay = Double(ChatWire.closeDelay(seconds))
            if unseen && wanted { watchIdle() }
        }
    }

    /**
     * Held down — the app went to the background, or a native call took the
     * conversation: hang up like `close`, but come back once nothing holds it,
     * if the customer was still in the chat.
     */
    func hold(_ reason: String) {
        scheduler.run { [self] in
            guard holds.insert(reason).inserted else { return }
            if phase != .idle || retryTimer != nil {
                log(reason == GraineChat.holdNativeCall
                    ? "on hold: a call started; it connects again when the call is over"
                    : "on hold: the app went to the background; it connects again when the app is back")
            }
            teardown(sendStop: true, reason: nil)
            setStatus(.idle)
        }
    }

    func release(_ reason: String) {
        scheduler.run { [self] in
            guard holds.remove(reason) != nil, holds.isEmpty else { return }
            if wanted && phase == .idle {
                // Held past its close delay with no window showing it (the app away a while): let go, not dialled again.
                if unseen && scheduler.now - max(unseenSince, lastActivity) >= closeDelay && scheduler.now >= keptUntil {
                    letGo()
                    return
                }
                attempt = 0
                connect()
            }
        }
    }

    /// Try again now: what could not be sent goes back in the queue, and the connection is made.
    func retry() {
        scheduler.run { [self] in
            // A line a refusal kept waiting is already on its way with the next connection: never twice.
            for turn in transcript.turns where turn.role == .customer && turn.delivery == .failed && !queue.contains(where: { $0.id == turn.id }) {
                transcript.setDelivery(turn.id, .sending)
                queue.append((turn.id, turn.text))
            }
            wanted = true
            noteActivity()
            retryTimer?.cancel()
            retryTimer = nil
            attempt = 0
            if phase == .idle && !paused {
                connect()
            } else if phase == .open && !holding {
                // Connected already: they go now. Until the agent's opening is over, they wait for it with the rest.
                flushQueue()
            }
            onEvent(.changed)
        }
    }

    /// A customer turn. Shown at once; sent now, or as soon as the chat is connected and the agent's opening over.
    func send(_ text: String) {
        scheduler.run { [self] in
            let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !words.isEmpty else { return }
            say(words)
            noteActivity()
            onEvent(.changed)
        }
    }

    /// The screen changed while the chat is open.
    func sendContext(_ frame: [String: Any]) {
        scheduler.run { [self] in
            guard phase == .open, let text = CallWire.appContextFrame(frame) else { return }
            socket?.send(text)
        }
    }

    /// Something happened the agent may speak up about — only on a live chat: queued, it would open the next one.
    func sendEvent(name: String, detail: String?, data: [String: Any]) {
        scheduler.run { [self] in
            guard phase == .open else { return }
            socket?.send(ChatWire.appEventFrame(name: name, detail: detail, data: data))
        }
    }

    /**
     * The customer answered a component: the structured answer and the
     * sentence, as the web chat sends them — the first is for the record, the
     * second moves the conversation. Offline, or until the agent's opening is
     * over, the sentence waits like any message.
     */
    func submitWidget(widgetId: String, data: [String: Any], summary: String) {
        scheduler.run { [self] in
            if phase == .open { socket?.send(ChatWire.widgetResultFrame(widgetId: widgetId, data: data)) }
            let words = summary.trimmingCharacters(in: .whitespacesAndNewlines)
            if !words.isEmpty { say(words) }
            noteActivity()
            onEvent(.changed)
        }
    }

    /**
     * WHO A CHAT BELONGS TO (DESIGN.md): the identity is now `current`. The
     * chat's lines are whoever its last ticket was for; when that is someone
     * else — nobody → a customer, a customer → another, a customer → nobody:
     *
     *   1. a connection up or being made is closed normally (no
     *      "Disconnected", no reconnect banner);
     *   2. the turns go, with what a history restored and the marker rows;
     *   3. the customer's lines that have not gone out — still sending, or
     *      failed — stay, and go on the next connection;
     *   4. a chat that was connected or connecting, while the customer is in
     *      it (a window shows it, the app opened it, or they wrote), connects
     *      again at once with a ticket for `current`; one that was not, or
     *      nobody is in, connects at the next open or message — never
     *      "Disconnected", never offline.
     *
     * The same identity changes nothing (other traits and the memory choice
     * apply from the next connection), and neither does anything before the
     * chat's first ticket: it holds nobody's lines but those still to send.
     */
    func identityChanged(to current: String?) {
        scheduler.run { [self] in
            guard ownerKnown, !setup.sameCustomer(owner, current) else { return }
            belongsToAnother(current)
        }
    }

    /// Forget what was said (a new customer signed in): the screen starts empty.
    func clearTranscript() {
        scheduler.run { [self] in
            transcript.clear()
            queue = []
            unheard = []
            freshConversation()
            onEvent(.changed)
        }
    }

    /**
     * Empty the screen only (the app's `GraineChat.clear()`): the turns and the
     * typing indicator go; the connection, and the messages still waiting for
     * it, stay — those are sent when it is up, off the screen.
     */
    func clearScreen() {
        scheduler.run { [self] in
            transcript.clear()
            stopAwaiting()
            agentTyping = false
            freshConversation()
            onEvent(.changed)
        }
    }

    /**
     * The customer's end-of-chat rating. Taken once, and only for a
     * conversation the agent ended: then it goes on the conversation as a
     * quiet app event (recorded, never a nudge) while the socket is still open
     * — the server keeps it a short while for this — and the app hears it.
     */
    func rate(style: GraineChatRating.Style, value: Int) {
        scheduler.run { [self] in
            guard ended, rating == nil else { return }
            let answer = ChatRatings.make(style: style.rawValue, value: value)
            rating = answer
            write(ChatRatings.frame(answer))
            // The state first, so an app reading `chat.rating` from its `onRated` sees the answer.
            onEvent(.changed)
            onEvent(.rated(answer))
        }
    }

    /// What belongs to one conversation on screen: the replies offered, its end, its rating.
    private func freshConversation() {
        quickReplies = []
        ended = false
        rating = nil
    }

    // MARK: - Opening

    private func connect() {
        guard phase == .idle else { return }
        generation += 1
        let mine = generation
        phase = .preparing
        log(attempt == 0 ? "opening" : "opening again")
        transport = nil
        disconnected = false
        if refusal != nil {
            // A new try after a refusal: what it kept waiting is waiting again.
            refusal = nil
            for item in queue { transcript.setDelivery(item.id, .sending) }
        }
        setStatus(attempt == 0 ? .connecting : .reconnecting(attempt: attempt))
        setup.session { [weak self] session in
            self?.scheduler.run { self?.sessionArrived(session, mine) }
        }
    }

    private func sessionArrived(_ session: GraineSessionConfig?, _ mine: Int) {
        guard mine == generation, phase == .preparing else { return }
        guard let session = session, !(session.webcallAgentId.isEmpty && session.agentId.isEmpty) else {
            failedToOpen("The agent's configuration could not be loaded.")
            return
        }
        let variables = setup.variables()
        let identity = setup.identity()
        // Whose this connection is: the identity its ticket is asked with (DESIGN.md "Who a chat belongs to").
        owner = identity?.value
        ownerKnown = true
        let fields = CallWire.ticketFields(
            publishableKey: setup.publishableKey,
            metadata: CallWire.ticketMetadata(variables.map { ($0.0, $0.1 as Any?) }),
            mode: ChatWire.ticketMode,
            identity: identity
        )
        guard let url = URL(string: GraineProtocol.trimTrailingSlashes(setup.baseUrl) + "/api/embed/ticket") else {
            openSocket(session: session, ticket: nil, variables: variables, mine: mine)
            return
        }
        ConversationTicket.ask(
            url: url, fields: { fields }, security: setup.security, tokens: setup.tokens, network: network, scheduler: scheduler,
            again: { [weak self] in self?.log("no answer yet: asked once more, on a new connection") }
        ) { [weak self] outcome in
            self?.scheduler.run {
                guard let self = self, mine == self.generation, self.phase == .preparing else { return }
                switch outcome {
                case let .ticket(ticket, wsUrl):
                    self.openSocket(session: session, ticket: (ticket, wsUrl), variables: variables, mine: mine)
                case .direct(let status):
                    // None for now: this try fails, and the reconnect ladder waits and asks again. None at all, on a
                    // deployment that gives no tickets (503, no such route): the direct socket.
                    if let why = ConversationTicket.notNow(status) {
                        self.failedToOpen(why)
                    } else {
                        self.openSocket(session: session, ticket: nil, variables: variables, mine: mine)
                    }
                case .refused(let error):
                    self.refused(error)
                }
            }
        }
    }

    private func openSocket(session: GraineSessionConfig, ticket: (ticket: String, wsUrl: String)?, variables: [(String, String)], mine: Int) {
        var address: String
        var protocols: [String] = []
        let via: CallEngine.Transport
        if let ticket = ticket {
            address = ticket.wsUrl
            // In the subprotocol, never the query: a query lands in every access log on the way.
            protocols = [CallWire.subprotocol, ticket.ticket]
            via = .gateway
            // No variables on this URL: the gateway builds the conversation's context from the ticket's
            // signed claims and reads nothing else, so a token here would only reach the access logs.
        } else {
            let agent = session.webcallAgentId.isEmpty ? session.agentId : session.webcallAgentId
            // No host for the direct socket on an install: the chat does not open — never on Graine's own host.
            guard let direct = CallWire.directUrl(wsHost: session.wsHost, baseUrl: setup.baseUrl, agentId: agent, textChat: true) else {
                GraineLog.warning(CallWire.noSocketHost)
                failedToOpen(CallWire.noSocketHost)
                return
            }
            address = direct
            via = .direct
            // The direct socket reads the variables off its URL.
            let token = CallWire.contextToken(variables.map { ($0.0, $0.1 as Any?) }, callType: ChatWire.callType)
            address = CallWire.withContextToken(address, token: token)
        }
        guard let url = URL(string: address) else {
            failedToOpen("The conversation address is not a URL.")
            return
        }
        let events = CallSocketEvents(
            opened: { [weak self] in self?.scheduler.run { self?.socketOpened(via, variables: variables, mine: mine) } },
            received: { [weak self] text in self?.scheduler.run { self?.received(text, mine: mine) } },
            closed: { [weak self] byServer, detail, code in
                self?.scheduler.run { self?.socketClosed(byServer: byServer, detail: detail, code: code, mine: mine) }
            }
        )
        socket = network.openSocket(url, protocols: protocols, events: events)
        openTimer = scheduler.after(CallWire.socketOpenTimeoutSeconds) { [weak self] in
            guard let self = self, mine == self.generation, self.phase == .preparing else { return }
            self.failedToOpen("The conversation did not open within 15 seconds.")
        }
    }

    private func socketOpened(_ via: CallEngine.Transport, variables: [(String, String)], mine: Int) {
        guard mine == generation, phase == .preparing else { return }
        phase = .open
        // What a history on this connection replaces: what is settled now, before the waiting messages go.
        transcript.opened()
        openTimer?.cancel()
        openTimer = nil
        attempt = 0
        transport = via
        wasOnline = true
        begun = false
        log("connected")
        // THE AGENT'S OPENING FIRST: what the customer says now waits for it, and then goes, in order. Sent at once, it
        // reached Graine before the welcome was said, and the welcome came back under the customer's first line as if
        // it answered it (a client's app, 10 Dec 2026: "hello", then the welcome, then the reply). Held before anyone
        // hears that the chat is connected: what an app sends as it hears that waits too.
        holding = true
        holdTimer = scheduler.after(ChatWire.openingWaitSeconds) { [weak self] in
            guard let self = self, mine == self.generation else { return }
            self.sendHeld()
        }
        write(CallWire.initFrame(variables: variables))
        // A screen set before the chat opened is the whole context for the agent's first words.
        if let frame = setup.contextFrame(), let text = CallWire.appContextFrame(frame) { write(text) }
        schedulePing()
        lastInbound = scheduler.now
        armLiveness(CallWire.livenessSeconds)
        setStatus(.connected)
        onEvent(.opened(via))
    }

    /// The agent's opening is over — an end marker, with words before it or on its own (the agent opens with nothing), or
    /// a history — or its wait ran out: what waited goes, in order. Once per connection.
    private func sendHeld() {
        guard holding else { return }
        holding = false
        if !begun { log("no message from the agent after \(Int(ChatWire.openingWaitSeconds)) s; if none follows, check its welcome message in the dashboard") }
        holdTimer?.cancel()
        holdTimer = nil
        flushQueue()
    }

    private func schedulePing() {
        pingTimer = scheduler.after(CallWire.pingSeconds) { [weak self] in
            guard let self = self, self.phase == .open else { return }
            if self.asked == nil { self.asked = self.scheduler.now }
            self.write(CallWire.pingFrame)
            self.schedulePing()
        }
    }

    /**
     * NOTHING HAS ARRIVED FOR TWO PING PERIODS: the line is gone — Graine
     * answers every ping. TCP would go on believing for many minutes, the
     * customer's message shown as sent and never answered. So it is a drop,
     * which the chat comes back from, and what the customer said since the last
     * frame goes again on the next connection.
     *
     * Only what was asked can go unanswered: while the phone had the app asleep
     * (`endOnBackground: false`) no ping went out, and that quiet says nothing.
     * So a ping has had its own period to be answered, whatever the clock says.
     */
    private func armLiveness(_ seconds: Double) {
        livenessTimer = scheduler.after(seconds) { [weak self] in
            guard let self = self, self.phase == .open else { return }
            let now = self.scheduler.now
            let left = max(self.lastInbound + CallWire.livenessSeconds, (self.asked ?? now) + CallWire.pingSeconds) - now
            // Within a millisecond is over: what a clock rounds away must not wait again, and again.
            guard left <= 0.001 else {
                self.armLiveness(left)
                return
            }
            self.log("the connection closed (nothing arrived for \(Int(CallWire.livenessSeconds)) seconds)")
            for line in self.unheard { self.transcript.setDelivery(line.id, .sending) }
            self.queue.insert(contentsOf: self.unheard, at: 0)
            self.teardown(sendStop: false, reason: "The connection was lost.")
            self.reconnectOrGiveUp()
        }
    }

    // MARK: - Closing

    private func socketClosed(byServer: Bool, detail: String?, code: Int?, mine: Int) {
        guard mine == generation else { return }
        switch phase {
        case .idle:
            return
        case .preparing:
            failedToOpen(detail ?? "The conversation could not be opened.")
        case .open:
            log("the connection closed (\(code.map(String.init) ?? "no code")\(detail.map { ": \($0)" } ?? ""))")
            teardown(sendStop: false, reason: detail ?? "The connection was lost.")
            // Graine let the conversation go (idle, or its time limit) — by its code, however the socket reported it.
            let graineEnded = code.map { ChatWire.endedByGraine.contains($0) } ?? false
            if byServer || graineEnded {
                // The other side ended this conversation. The next message starts another. When it was the agent that
                // ended it (`conversation_end`), the chat is over rather than offline: idle, as every SDK says it.
                disconnected = graineEnded
                setStatus(wanted && !paused && !ended ? .failed : .idle)
                failQueued()
            } else {
                reconnectOrGiveUp()
            }
        }
    }

    private func failedToOpen(_ why: String) {
        log("could not connect: \(why)")
        teardown(sendStop: false, reason: why)
        reconnectOrGiveUp()
    }

    /**
     * GRAINE REFUSED THE CONVERSATION — this app or this user (APP-IDENTITY.md
     * §2.3), or the server token or the publishable key (CLIENT-TOKENS.md
     * §2.5): the chat is offline with that refusal —
     * `refusal` — and no reconnect follows: the next would meet the same
     * answer. What was waiting to go is marked as not sent and kept: the next
     * try — `open`, `retry`, a message — sends it.
     */
    private func refused(_ error: GraineServiceError) {
        teardown(sendStop: false, reason: error.message)
        attempt = 0
        refusal = error
        for item in queue { transcript.setDelivery(item.id, .failed) }
        setStatus(.failed)
        onEvent(.refused(error))
        onEvent(.changed)
    }

    private func reconnectOrGiveUp() {
        guard wanted, !paused else {
            setStatus(.idle)
            return
        }
        guard attempt < ChatWire.reconnectDelays.count else {
            log("gave up: every try to connect failed; open() or a message tries again")
            attempt = 0
            setStatus(.failed)
            failQueued()
            return
        }
        let delay = ChatWire.reconnectDelays[attempt]
        log("trying again in \(delay) s")
        attempt += 1
        setStatus(.reconnecting(attempt: attempt))
        retryTimer = scheduler.after(delay) { [weak self] in
            guard let self = self else { return }
            self.retryTimer = nil
            guard self.wanted, !self.paused, self.phase == .idle else { return }
            self.connect()
        }
    }

    /// Drop the socket and everything tied to it. The transcript stays; its open turn settles.
    private func teardown(sendStop: Bool, reason: String?) {
        let wasLive = phase != .idle || socket != nil
        generation += 1
        let wasOpen = phase == .open
        phase = .idle
        for timer in [openTimer, pingTimer, livenessTimer, retryTimer, replyTimer, holdTimer] { timer?.cancel() }
        openTimer = nil
        pingTimer = nil
        livenessTimer = nil
        asked = nil
        unheard = []
        holdTimer = nil
        holding = false
        retryTimer = nil
        replyTimer = nil
        for timer in timers.values { timer.cancel() }
        timers = [:]
        if let sock = socket {
            if wasOpen && sendStop {
                // A hangup, not a vanished customer: the stop frame leaves before the socket goes.
                sock.send(CallWire.stopFrame)
                _ = scheduler.after(CallWire.closeGraceSeconds) { sock.close() }
            } else {
                sock.close()
            }
        }
        socket = nil
        transport = nil
        transcript.closeLive()
        awaitingReply = false
        agentTyping = false
        if wasLive { onEvent(.closed(reason)) }
    }

    /**
     * The chat's lines were another identity's (`identityChanged`). A first
     * connect for `current` follows — "Connecting…", never "Disconnected" or
     * the reconnect banner.
     */
    private func belongsToAnother(_ current: String?) {
        let live = phase != .idle || retryTimer != nil
        let again = live && wanted && !unseen && !paused
        if again {
            // Closed normally: the stop frame, then the socket.
            teardown(sendStop: true, reason: nil)
        } else if live {
            // Nobody is in the chat: closed as `close` closes it; the next open or message connects.
            hangUp()
        }
        // Whose the chat is now: the same change heard again changes nothing.
        owner = current
        attempt = 0
        disconnected = false
        refusal = nil
        wasOnline = false
        var waiting = transcript.keepUnsent()
        if waiting.count > ChatWire.queueLimit {
            for dropped in waiting.prefix(waiting.count - ChatWire.queueLimit) { transcript.setDelivery(dropped.id, .failed) }
            waiting.removeFirst(waiting.count - ChatWire.queueLimit)
        }
        queue = waiting
        freshConversation()
        if again {
            connect()
        } else {
            setStatus(.idle)
            if live { onEvent(.letGo) }
        }
        onEvent(.changed)
    }

    /// Hang up and stay down: the stop frame, no reconnect, nothing left waiting to close it. The transcript stays.
    private func hangUp() {
        wanted = false
        idleTimer?.cancel()
        idleTimer = nil
        teardown(sendStop: true, reason: nil)
        wasOnline = false
        setStatus(.idle)
    }

    // MARK: - How long it lasts

    /// Something was said either way, or the customer came into the chat: a close waiting for an unseen chat waits again from now.
    private func noteActivity() {
        lastActivity = scheduler.now
        // Unseen with nothing watching (it let the chat go, or no window has shown it since): watched again.
        if unseen && idleTimer == nil { watchIdle() }
    }

    /**
     * Unseen and wanted: let go once the close delay has passed since the
     * later of the moment the last window left and the last activity.
     * Activity meanwhile only moves the deadline — the timer reads it when it
     * fires and waits out what is left.
     */
    private func watchIdle() {
        idleTimer?.cancel()
        idleTimer = nil
        guard unseen, wanted else { return }
        let left = max(max(unseenSince, lastActivity) + closeDelay, keptUntil) - scheduler.now
        // Within a millisecond is over: what a clock rounds away must not wait again, and again.
        guard left > 0.001 else {
            letGo()
            return
        }
        idleTimer = scheduler.after(left) { [weak self] in self?.watchIdle() }
    }

    /// No window showed it for the close delay: hung up as `close` does. The lines stay; the next open or message connects again.
    private func letGo() {
        log("closed: no screen has shown it for \(Int(closeDelay)) s")
        hangUp()
        onEvent(.letGo)
    }

    // MARK: - What the agent sends

    private func received(_ raw: String, mine: Int) {
        guard mine == generation, phase == .open else { return }
        lastInbound = scheduler.now
        asked = nil
        unheard = []
        guard let frame = ChatInbound.parse(raw) else { return }
        if case .ignored = frame { return }
        if case .session(let id) = frame {
            // This connection's session (history.json `sessionFrame`): what it carried so far takes it. Nothing said.
            transcript.sessionStarted(id)
            onEvent(.changed)
            return
        }
        // The agent said something: a close waiting for an unseen chat waits again from now.
        noteActivity()
        switch frame {
        case .text(let data):
            let chunk = CallWire.readAgentChunk(data)
            // A start marker begins the agent's next turn: one still open without its end marker is over, and the
            // replies suggested for the turn before are spent.
            if chunk.startsTurn { agentTurnStarts() }
            if !chunk.text.isEmpty {
                begins("the agent's first message arrived")
                if transcript.agentChunk(chunk.text, now: setup.now()).began { quickReplies = [] }
                agentTyping = false
                answered()
            } else if chunk.startsTurn {
                agentTyping = true
            }
            if chunk.endsTurn {
                endAgentTurn()
                sendHeld()
            }
            onEvent(.changed)
        case .beginningOfStream:
            agentTurnStarts()
            agentTyping = true
            onEvent(.changed)
        case .endOfStream:
            endAgentTurn()
            sendHeld()
            onEvent(.changed)
        case .widget(let widget):
            // A component can be the agent's first act on a connection: it says which conversation this is, as words do.
            transcript.agentBegan()
            answered()
            onEvent(.changed)
            onEvent(.widget(widget))
        case .widgetPending(let hint):
            if transcript.agentBegan() { onEvent(.changed) }
            onEvent(.widgetPending(hint))
        case let .appAction(id, name, arguments):
            runAction(id: id, name: name, arguments: arguments)
        case .history(let turns):
            begins("the user's earlier conversation goes on (\(turns.count) messages), so there is no new welcome message")
            // The conversation continues: the earlier turns, before any agent message. Never announced as new ones.
            if transcript.restore(turns) {
                quickReplies = []
                onEvent(.changed)
            }
            // The history stands in for a welcome: nothing more is waited for.
            sendHeld()
        case .quickReplies(let replies):
            // An empty list takes them away; offered after the conversation ended, they are nobody's to tap.
            if replies.isEmpty {
                guard !quickReplies.isEmpty else { return }
                quickReplies = []
            } else {
                guard !ended else { return }
                quickReplies = replies
            }
            onEvent(.changed)
        case .conversationEnd:
            // The open turn closes, typing stops, the replies go. The socket stays open a short while for a rating.
            if let done = transcript.agentTurnEnded() { onEvent(.agentTurnEnded(done)) }
            agentTyping = false
            stopAwaiting()
            quickReplies = []
            ended = true
            onEvent(.changed)
        case .session, .ignored:
            break
        }
    }

    /// The agent's next turn begins: the one still open is over, and the replies offered for it go.
    private func agentTurnStarts() {
        begins("the agent's first message arrived")
        quickReplies = []
        if let done = transcript.agentTurnEnded() { onEvent(.agentTurnEnded(done)) }
        transcript.agentBegan()
        if holding { transcript.openingBegan() }
    }

    private func endAgentTurn() {
        agentTyping = false
        answered()
        if let done = transcript.agentTurnEnded() { onEvent(.agentTurnEnded(done)) }
    }

    /// The agent said something: the reply the customer waited for — unless it is the opening, which answers nobody. What
    /// went out while that was still being written (it took longer than the wait) is still to be answered.
    private func answered() {
        if !transcript.inOpening { stopAwaiting() }
    }

    /// Answered within six seconds on every path: the runtime is blocked on it.
    private func runAction(id: String, name: String, arguments: [String: Any]) {
        var answered = false
        let mine = generation
        let answer: (GraineActionResult) -> Void = { [weak self] result in
            guard let self = self, !answered else { return }
            answered = true
            guard mine == self.generation else { return }
            self.write(CallWire.actionResultFrame(actionId: id, result: result))
        }
        let backstop = schedule(after: Double(CallWire.actionAnswerMs) / 1000 + 0.1) {
            answer(.error("\"\(name)\" did not finish in time."))
        }
        setup.runAction(name, arguments) { [weak self] result in
            self?.scheduler.run {
                self?.cancelTimer(backstop)
                answer(result)
            }
        }
    }

    // MARK: - What the customer says

    private func say(_ words: String) {
        // The customer has moved on — past the replies the agent suggested, and past a conversation that had ended.
        freshConversation()
        if phase == .open && !holding {
            let turn = transcript.customerSaid(words, delivery: .sent, now: setup.now())
            write(ChatWire.textFrame(words))
            unheard.append((turn.id, words))
            startAwaiting()
            return
        }
        let turn = transcript.customerSaid(words, delivery: .sending, now: setup.now())
        queue.append((turn.id, words))
        if queue.count > ChatWire.queueLimit {
            for dropped in queue.prefix(queue.count - ChatWire.queueLimit) { transcript.setDelivery(dropped.id, .failed) }
            queue.removeFirst(queue.count - ChatWire.queueLimit)
        }
        // Held for the agent's opening on an open connection: it goes with the rest once that is over.
        if phase == .open { return }
        if paused && !wanted { logWaiting() }
        wanted = true
        guard !paused else { return }
        if retryTimer != nil {
            // The customer is waiting on this message: do not sit out the rest of a backoff.
            retryTimer?.cancel()
            retryTimer = nil
            connect()
        } else if phase == .idle {
            attempt = 0
            connect()
        }
    }

    private func flushQueue() {
        guard phase == .open, !queue.isEmpty else { return }
        let waiting = queue
        queue = []
        for item in waiting {
            write(ChatWire.textFrame(item.text))
            unheard.append(item)
            transcript.setDelivery(item.id, .sent)
        }
        startAwaiting()
        onEvent(.changed)
    }

    private func failQueued() {
        guard !queue.isEmpty else { return }
        for item in queue { transcript.setDelivery(item.id, .failed) }
        queue = []
        onEvent(.changed)
    }

    private func startAwaiting() {
        awaitingReply = true
        replyTimer?.cancel()
        replyTimer = scheduler.after(ChatWire.replyWaitSeconds) { [weak self] in
            guard let self = self, self.awaitingReply else { return }
            self.awaitingReply = false
            self.onEvent(.changed)
        }
    }

    private func stopAwaiting() {
        replyTimer?.cancel()
        replyTimer = nil
        awaitingReply = false
    }

    // MARK: - Helpers

    /// What became of the chat, in the words the Android SDK logs. Never what was said.
    private func log(_ what: @autoclosure () -> String) {
        setup.log?(what())
    }

    /// The customer came into a chat that is held down: what it waits for.
    private func logWaiting() {
        log(holds.contains(GraineChat.holdNativeCall)
            ? "waiting for the call to end; it connects then"
            : "waiting for the app to come to the front; it connects then")
    }

    private func begins(_ how: @autoclosure () -> String) {
        guard !begun else { return }
        begun = true
        log(how())
    }

    private func setStatus(_ next: Status) {
        guard status != next else { return }
        status = next
        onEvent(.changed)
    }

    /// One frame onto the open socket.
    private func write(_ text: String) {
        guard phase == .open else { return }
        socket?.send(text)
    }

    @discardableResult
    private func schedule(after seconds: Double, _ block: @escaping () -> Void) -> Int {
        nextTimerId += 1
        let id = nextTimerId
        timers[id] = scheduler.after(seconds) { [weak self] in
            guard self?.timers.removeValue(forKey: id) != nil else { return }
            block()
        }
        return id
    }

    private func cancelTimer(_ id: Int) {
        timers.removeValue(forKey: id)?.cancel()
    }
}
