import Foundation
import Testing
@_spi(GraineRTC) @testable import GraineInApp

/*
 * A CONVERSATION THAT STARTS BEFORE THE AGENT'S SETTINGS ARE HERE IS STILL THE
 * CUSTOMER'S (0.15.9). The settings name the trait that identifies them, so a
 * call tapped as the app opened — or answered as a push woke it — went out as
 * nobody's: Call History said the app sent no user ID, nothing was remembered,
 * and the identifier sat among the prompt's variables. Either call starts at
 * once, as it always did, on the settings kept from an earlier launch — and
 * those now stand in for everything it takes from them. Only a phone that has
 * none waits for the network. On SecureRig's fakes, one phone (a shared
 * sandbox) across two launches.
 */

/// One phone: what the launch before kept, and this launch, whose settings answer when the test says so.
@MainActor
private final class Phone {
    let sandbox = Sandbox()
    private(set) var rig: SecureRig
    private var fetches: [(Result<GraineSessionConfig, Error>) -> Void] = []
    private(set) var asked = 0
    let module = FakeRtcModule()
    private(set) var events: [CallEngine.Event] = []
    private(set) var conversation: CallConversation?

    nonisolated(unsafe) static let settings: [String: Any] = [
        "agentId": "agent-1", "webcallAgentId": "web-1", "wsHost": "wss://ws.graine.ai",
        "identity": ["field": "patient_id", "devicesPerUser": 2],
        "variables": ["clinic": "Graine Care"],
        "calls": ["hosted": true, "platforms": ["ios"]],
    ]
    nonisolated(unsafe) static let asha: [String: Any?] = ["patient_id": "MRN-000982", "name": "Asha"]

    init() {
        rig = SecureRig(sandbox: sandbox)
    }

    /// The app ran before: its settings are kept on the device, then it starts anew and asks for them again.
    static func openedAgain(after kept: [String: Any] = settings) async throws -> Phone {
        let phone = Phone()
        phone.rig.graine.finishSession(.success(GraineSessionConfig.parse(kept)))
        let file = phone.sandbox.folder.appendingPathComponent(SessionCache.fileName(agent: GraineAgentRegistry.defaultName))
        try await eventually("the settings are kept") { FileManager.default.fileExists(atPath: file.path) }
        phone.start()
        return phone
    }

    /// The app's first launch on this phone: nothing kept.
    static func new() -> Phone {
        let phone = Phone()
        phone.start()
        return phone
    }

    private func start() {
        rig = SecureRig(sandbox: sandbox)
        rig.graine.sessionFetch = { [unowned self] done in
            self.asked += 1
            self.fetches.append(done)
        }
        // As the app opens: the settings are asked for at once.
        rig.graine.loadSession { _ in }
    }

    var graine: GraineInApp { rig.graine }

    /// This launch's settings arrive, and have been taken in.
    func arrive(_ settings: [String: Any] = Phone.settings) async throws {
        let answer = fetches.removeFirst()
        answer(.success(GraineSessionConfig.parse(settings)))
        try await eventually("this launch's settings") { self.graine.session != nil }
    }

    /// They cannot be loaded.
    func refuse() async throws {
        let answer = fetches.removeFirst()
        answer(.failure(GraineServiceError(code: .network, message: "offline", status: 0)))
        await Task.yield()
        try await eventually("the failure was heard") { self.heard }
    }

    private var heard: Bool { fetches.isEmpty }

    /// A call, as GraineCalls makes it: `answering` a ring (it arrived first), else the customer's tap.
    func call(_ transport: GraineCallTransport, answering: Bool = false, own: [String: String] = [:]) {
        if answering { graine.ringArrived() }
        let module = self.module
        let made = CallConversation(
            setup: CallEngine.setup(graine, callId: "call_7", whoCalled: answering ? "scheduled" : "customer", reason: "refill", own: own, answering: answering),
            audio: ScriptedAudio(),
            network: rig.network,
            scheduler: rig.scheduler,
            transport: transport,
            rtcModule: { module },
            takePrepared: { _, _ in nil },
            onEvent: { [unowned self] in self.events.append($0) }
        )
        conversation = made
        made.start()
    }

    /// What the call on the voice socket asked its ticket with; nil before it did.
    var ticket: [String: Any]? { rig.network.bodies("/api/embed/ticket").first }

    /// What the call on WebRTC mints with; nil before it began.
    var mint: [String: Any]? { module.requests.first.flatMap { JSON.object(from: $0.mintBody(String(repeating: "0", count: 32))) } }

    func clean() { sandbox.clean() }
}

/// `identity` in a body.
private func who(_ body: [String: Any]?) -> [String: Any]? { body?["identity"] as? [String: Any] }
/// What the agent is told: the ticket's `metadata`, the mint's `variables`.
private func variables(_ body: [String: Any]?) -> [String: Any]? { (body?["metadata"] ?? body?["variables"]) as? [String: Any] }

@Suite @MainActor struct CallBeforeSettingsTests {
    /// The call is the customer's on either road: named, remembered as theirs, the identifier in the identity alone and the agent's defaults with it.
    private func isAshas(_ body: [String: Any]?, keptField: String?, _ what: String) {
        #expect(who(body)?["value"] as? String == "MRN-000982", "\(what): the customer")
        #expect(who(body)?["field"] as? String == keptField, "\(what): the trait, only when an earlier launch's settings named it")
        #expect(JSON.string(body?["callId"]) == "call_7", "\(what): the call")
        #expect(variables(body)?["patient_id"] == nil, "\(what): the identifier is never a variable")
        #expect(JSON.string(variables(body)?["name"]) == "Asha", "\(what): the customer's other traits are")
        #expect(JSON.string(variables(body)?["clinic"]) == "Graine Care", "\(what): the agent's own defaults are")
        #expect(JSON.string(variables(body)?["call_reason"]) == "refill", "\(what): the reason is")
    }

    private func body(_ phone: Phone, _ road: GraineCallTransport) -> [String: Any]? { road == .websocket ? phone.ticket : phone.mint }

    /// Tapped as the app opened, its settings still on their way: the call starts there and then, and is the customer's.
    @Test func aCallPlacedAsTheAppOpensStartsAtOnceAndIsTheCustomers() async throws {
        for road in [GraineCallTransport.websocket, .auto] {
            let phone = try await Phone.openedAgain()
            defer { phone.clean() }
            phone.graine.identify(Phone.asha)
            phone.call(road)
            #expect(phone.graine.session == nil, "\(road): this launch's settings are still on their way")
            #expect(body(phone, road) != nil, "\(road): started at the tap, waiting for nothing")
            isAshas(body(phone, road), keptField: "patient_id", "\(road)")
            #expect(JSON.string(variables(body(phone, road))?["who_called"]) == "customer")
            // They arrive behind the call: it is not started twice, and from now on they say who the customer is.
            try await phone.arrive()
            #expect(phone.asked == 1, "\(road): the settings the app asked for as it opened, asked for once")
            #expect(phone.rig.network.bodies("/api/embed/ticket").count + phone.module.requests.count == 1, "\(road): one call")
            #expect(phone.graine.identityFields(callId: nil).keptField == nil)
            #expect(phone.graine.identityFields(callId: nil).value == "MRN-000982")
        }
    }

    /// The app's very first launch: nothing is kept, so the call waits for its settings — and is the customer's too.
    @Test func aCallOnTheFirstLaunchIsTheCustomers() async throws {
        for road in [GraineCallTransport.websocket, .auto] {
            for answering in [false, true] {
                let phone = Phone.new()
                defer { phone.clean() }
                phone.graine.identify(Phone.asha)
                phone.call(road, answering: answering)
                #expect(body(phone, road) == nil)
                try await phone.arrive()
                try await eventually("the call goes") { body(phone, road) != nil }
                isAshas(body(phone, road), keptField: nil, "\(road), answering \(answering)")
            }
        }
    }

    /// A booked call that woke a closed app: answered, it starts at once — and it is the customer's, read by what the last launch kept.
    @Test func anAnsweredRingStartsAtOnceAndIsTheCustomers() async throws {
        for road in [GraineCallTransport.websocket, .auto] {
            let phone = try await Phone.openedAgain()
            defer { phone.clean() }
            phone.graine.identify(Phone.asha)
            phone.call(road, answering: true)
            #expect(body(phone, road) != nil, "\(road): started as it was answered, the settings still on their way")
            isAshas(body(phone, road), keptField: "patient_id", "\(road)")
            #expect(JSON.string(variables(body(phone, road))?["who_called"]) == "scheduled")
        }
    }

    /// The ring came before the app had said who is signed in (an app whose own code starts after the push): known by the time they answer, they are named.
    @Test func aCustomerIdentifiedWhileItRingsIsNamedInTheAnswer() async throws {
        let phone = try await Phone.openedAgain()
        defer { phone.clean() }
        phone.graine.ringArrived()
        phone.graine.identify(Phone.asha)
        phone.call(.websocket, answering: true)
        isAshas(phone.ticket, keptField: "patient_id", "answered")
    }

    /// Offline as the app opened: the call has started on the kept settings, and the failure behind it changes nothing.
    @Test func settingsThatCannotBeLoadedNeverMakeACallNobodys() async throws {
        let phone = try await Phone.openedAgain()
        defer { phone.clean() }
        phone.graine.identify(Phone.asha)
        phone.call(.websocket)
        try await phone.refuse()
        isAshas(phone.ticket, keptField: "patient_id", "offline a moment ago")
        #expect(phone.rig.network.bodies("/api/embed/ticket").count == 1)
    }

    /// The first launch's call, hung up while it waited for the settings: nothing is ever asked for.
    @Test func aCallEndedWhileItWaitsNeverStarts() async throws {
        let phone = Phone.new()
        defer { phone.clean() }
        phone.graine.identify(Phone.asha)
        phone.call(.websocket)
        phone.conversation?.hangUp()
        try await phone.arrive()
        #expect(phone.ticket == nil)
        #expect(phone.events.contains { if case .ended(.local) = $0 { return true }; return false })
    }

    // MARK: - What else is theirs

    /// "Do not remember me", said in an earlier launch or in this one, holds for a call the kept settings start.
    @Test func theMemoryChoiceHoldsOnTheKeptSettings() async throws {
        let phone = try await Phone.openedAgain()
        defer { phone.clean() }
        phone.graine.identify(Phone.asha)
        try await phone.arrive()
        phone.graine.setMemory(false)
        // The next launch, the app saying who is signed in and nothing about memory.
        let next = SecureRig(sandbox: phone.sandbox)
        next.graine.identify(Phone.asha)
        #expect(next.graine.sessionStandingIn() != nil)
        #expect(next.graine.identityFields(callId: nil).memory == false, "kept from the launch before")
        // And one said in this launch, before its settings: theirs, not the next customer's.
        let other = SecureRig(sandbox: phone.sandbox)
        other.graine.identify(["patient_id": "MRN-7"], memory: false)
        #expect(other.graine.sessionStandingIn() != nil)
        #expect(other.graine.identityFields(callId: nil).memory == false)
        other.graine.identify(["patient_id": "MRN-8"])
        #expect(other.graine.identityFields(callId: nil).value == "MRN-8")
        #expect(other.graine.identityFields(callId: nil).memory, "another customer's choice is their own")
    }

    /// An agent that verifies its users: the kept settings say so too, and the token goes with the value they read.
    @Test func theIdentityTokenGoesWithTheCustomerOnTheKeptSettings() async throws {
        var settings = Phone.settings
        settings["security"] = ["app": ["verify": "off"], "user": ["verify": "enforce", "method": "hmac"]]
        let phone = try await Phone.openedAgain(after: settings)
        defer { phone.clean() }
        phone.graine.identify(Phone.asha, identityToken: "tok-asha")
        phone.call(.websocket, answering: true)
        try await eventually("the ticket") { phone.ticket != nil }
        #expect(who(phone.ticket)?["token"] as? String == "tok-asha")
        isAshas(phone.ticket, keptField: "patient_id", "verified")
        try await phone.arrive(settings)
        #expect(phone.graine.identity.currentToken() == "tok-asha", "the same customer, the same token")
    }

    /// The leg prepared while it rang is the one the answer takes, though the settings came in between.
    @Test func theLegPreparedOnTheKeptSettingsIsTheAnswers() async throws {
        let phone = try await Phone.openedAgain()
        defer { phone.clean() }
        phone.graine.identify(Phone.asha)
        phone.graine.ringArrived()
        func mint() -> Data {
            let setup = CallEngine.setup(phone.graine, callId: "call_7", whoCalled: "scheduled", reason: "refill", own: [:], answering: true)
            return CallConversation.rtcRequest(setup: setup, session: GraineSessionConfig.parse(Phone.settings), debug: false).mintBody("")
        }
        let whileRinging = mint()
        try await phone.arrive()
        let answered = mint()
        #expect(whileRinging != answered, "only the first says which trait it was read by")
        #expect(RtcMintBody.sameCall(whileRinging, answered), "one call: nothing is minted twice")
    }

    /// A chat whose settings could not be loaded opens on the kept ones, as the customer.
    @Test func aChatOnTheKeptSettingsIsTheCustomers() async throws {
        let phone = try await Phone.openedAgain()
        defer { phone.clean() }
        phone.graine.identify(Phone.asha)
        phone.graine.chat.open()
        #expect(phone.ticket == nil, "it waits for this launch's settings")
        try await phone.refuse()
        try await eventually("the chat's ticket") { phone.ticket != nil }
        #expect(who(phone.ticket)?["value"] as? String == "MRN-000982")
        #expect(who(phone.ticket)?["field"] as? String == "patient_id")
        #expect(variables(phone.ticket)?["patient_id"] == nil)
        #expect(JSON.string(variables(phone.ticket)?["clinic"]) == "Graine Care")
    }

    // MARK: - Never anyone else

    /// "Who is the user?" was changed in the dashboard since the last launch: this launch's settings read the customer anew, and nobody is signed out for it.
    @Test func settingsThatNameAnotherTraitReadTheCustomerAnew() async throws {
        var before = Phone.settings
        before["identity"] = ["field": "user_id", "devicesPerUser": 2]
        let phone = try await Phone.openedAgain(after: before)
        defer { phone.clean() }
        phone.graine.identify(["user_id": "1001", "patient_id": "MRN-000982"], identityToken: "tok-asha")
        phone.call(.websocket, answering: true)
        #expect(who(phone.ticket)?["value"] as? String == "1001")
        #expect(who(phone.ticket)?["field"] as? String == "user_id", "said, so Graine keys nobody on it under the trait it has now")
        try await phone.arrive()
        #expect(phone.graine.identityFields(callId: nil).value == "MRN-000982")
        #expect(phone.graine.identityFields(callId: nil).keptField == nil)
        #expect(phone.graine.identity.currentToken() == "tok-asha", "given with these traits, whichever names the customer")
        let byName = phone.rig.network.bodies("/api/embed/identity/signout").compactMap { who($0)?["value"] as? String }
        #expect(byName.isEmpty, "1001 is nobody's identifier under the trait the agent has now: \(byName)")
    }

    /// Another customer signed in on the phone while the kept settings stood in: the first is signed out once this launch's are here, by name.
    @Test func aCustomerReplacedWhileTheKeptSettingsStoodInIsSignedOut() async throws {
        let phone = try await Phone.openedAgain()
        defer { phone.clean() }
        phone.graine.identify(Phone.asha)
        phone.graine.ringArrived()
        phone.graine.identify(["patient_id": "MRN-000111"])
        #expect(phone.graine.identityFields(callId: nil).value == "MRN-000111")
        #expect(phone.rig.network.bodies("/api/embed/identity/signout").isEmpty, "with this launch's settings, never before")
        try await phone.arrive()
        try await eventually("the sign-out") { !phone.rig.network.bodies("/api/embed/identity/signout").isEmpty }
        #expect(who(phone.rig.network.bodies("/api/embed/identity/signout").first)?["value"] as? String == "MRN-000982")
    }

    /// Nobody is identified: the call is nobody's, as ever, and waits no longer for it.
    @Test func nobodySignedInIsStillNobody() async throws {
        let phone = try await Phone.openedAgain()
        defer { phone.clean() }
        phone.call(.websocket, answering: true)
        #expect(phone.ticket != nil)
        #expect(who(phone.ticket) == nil)
        #expect(JSON.string(variables(phone.ticket)?["clinic"]) == "Graine Care")
    }

    /// Once this launch's settings are here, nothing kept ever stands in.
    @Test func theKeptSettingsNeverReplaceThisLaunchs() async throws {
        let phone = try await Phone.openedAgain()
        defer { phone.clean() }
        phone.graine.identify(Phone.asha)
        var now = Phone.settings
        now["variables"] = ["clinic": "Graine Care, Pune"]
        try await phone.arrive(now)
        #expect(phone.graine.sessionStandingIn()?.variables["clinic"] as? String == "Graine Care, Pune")
        phone.graine.ringArrived()
        phone.call(.websocket, answering: true)
        #expect(JSON.string(variables(phone.ticket)?["clinic"]) == "Graine Care, Pune")
        #expect(who(phone.ticket)?["field"] == nil)
    }

    // MARK: - The first tap's credential, asked for before this launch's settings

    /// The app opened again with the WebRTC module in it: what is prepared for its calls is the module's to hear.
    private func openedWithWebRtc(after kept: [String: Any] = Phone.settings) async throws -> (Phone, FakeRtcModule) {
        let phone = try await Phone.openedAgain(after: kept)
        let module = phone.module
        phone.graine.rtcModule = { module }
        return (phone, module)
    }

    private func sent(_ request: GraineRtcRequest?) -> [String: Any]? { request.flatMap { JSON.object(from: $0.mintBody("")) } }

    private func settings(_ changes: [String: Any]) -> [String: Any] { Phone.settings.merging(changes) { $1 } }

    /**
     * The grant is asked for as the app says who the customer is, on the
     * settings the launch before kept — so the call they place before this
     * launch's are here takes its id. Those name the same trait: it is kept,
     * and asked for under who they are, as ever.
     */
    @Test func theNextCallsGrantIsAskedForAsTheAppSaysWhoTheyAre() async throws {
        let (phone, module) = try await openedWithWebRtc()
        defer { phone.clean() }
        phone.graine.warmCalls()
        #expect(module.warmUps.isEmpty, "nothing before the app says who the customer is")
        phone.graine.identify(Phone.asha)
        #expect(phone.graine.session == nil)
        #expect(module.warmUps.count == 1)
        let early = sent(module.warmUps.last)
        #expect(who(early)?["value"] as? String == "MRN-000982")
        #expect(who(early)?["field"] as? String == "patient_id", "read by the trait the kept settings name")
        #expect(early?["callId"] == nil, "the next call's id is the module's to choose")
        #expect(phone.graine.identity.snapshot().value == nil, "to everything else the customer is unknown until the settings say")

        // Tapped before the settings: the call takes the grant's id, asked for this customer's.
        module.nextCallIdAnswer = "call_next1"
        #expect(phone.graine.nextCallId() == "call_next1")
        #expect(who(sent(module.nextCallIdRequests.last))?["value"] as? String == "MRN-000982")
        #expect(phone.graine.session == nil)

        try await phone.arrive()
        #expect(module.forgotten == 0, "the same trait: what was asked for stands")
        #expect(who(sent(module.warmUps.last))?["value"] as? String == "MRN-000982")
        #expect(who(sent(module.warmUps.last))?["field"] == nil, "this launch's settings name the trait now")
    }

    /// "Who is the user?" changed in the dashboard since the last launch: what was asked for under the old trait goes — here the same text under both — and is asked for again.
    @Test func settingsThatNameAnotherTraitLetTheGrantGo() async throws {
        let (phone, module) = try await openedWithWebRtc()
        defer { phone.clean() }
        phone.graine.identify(["patient_id": "asha@example.com", "email": "asha@example.com"])
        #expect(module.warmUps.count == 1)
        try await phone.arrive(settings(["identity": ["field": "email"]]))
        #expect(module.forgotten == 1)
        #expect(module.warmUps.count > 1, "and asked for again")
        #expect(who(sent(module.warmUps.last))?["value"] as? String == "asha@example.com")
        #expect(who(sent(module.warmUps.last))?["field"] == nil)
    }

    /// The agent began to check its app or its users since the last launch: a grant asked for without the proof goes too.
    @Test func settingsThatNowAskForProofLetTheGrantGo() async throws {
        for security in [["user": ["verify": "report"]], ["app": ["verify": "report"]]] {
            let (phone, module) = try await openedWithWebRtc()
            defer { phone.clean() }
            phone.graine.identify(Phone.asha)
            #expect(module.warmUps.count == 1)
            try await phone.arrive(settings(["security": security]))
            #expect(module.forgotten == 1, "\(security)")
        }
    }

    /// An agent that checks its app or its users, and one whose calls go over the WebSocket, are asked for nothing on the kept settings: as before, this launch's bring it.
    @Test func keptSettingsThatCannotServeAGrantAskForNothing() async throws {
        let cases: [[String: Any]] = [
            ["security": ["user": ["verify": "report"]]],
            ["security": ["app": ["verify": "report"]]],
            ["security": ["app": ["verify": "enforce"], "user": ["verify": "enforce"]]],
            ["calls": ["audioTransport": "websocket"]],
        ]
        for change in cases {
            let (phone, module) = try await openedWithWebRtc(after: settings(change))
            defer { phone.clean() }
            phone.graine.identify(Phone.asha)
            #expect(module.warmUps.isEmpty, "\(change)")
        }
        // The app's first launch: nothing is kept, so nothing is known to ask on.
        let new = Phone.new()
        defer { new.clean() }
        let module = new.module
        new.graine.rtcModule = { module }
        new.graine.identify(Phone.asha)
        #expect(module.warmUps.isEmpty)
        try await new.arrive()
        #expect(who(sent(module.warmUps.last))?["value"] as? String == "MRN-000982")
        #expect(module.forgotten == 0)
    }

    /// The grant is asked for with all that the call's own mint carries — the customer, their memory choice, a token the app gave — so it is that call's.
    @Test func theGrantIsAskedForWithWhatTheCallCarries() async throws {
        let (phone, module) = try await openedWithWebRtc()
        defer { phone.clean() }
        phone.graine.identify(Phone.asha, memory: false, identityToken: "tok-asha")
        let early = sent(module.warmUps.last)
        #expect(early?["memory"] as? Bool == false)
        #expect(who(early)?["token"] as? String == "tok-asha")
        _ = phone.graine.nextCallId()
        let call = sent(module.nextCallIdRequests.last)
        #expect(JSON.string(from: early ?? [:], sortedKeys: true) == JSON.string(from: call ?? [:], sortedKeys: true), "the same, to the letter")
        // Someone else signs in before the settings: the next grant is theirs, with nothing of the last customer's.
        phone.graine.identify(["patient_id": "MRN-7"])
        let next = sent(module.warmUps.last)
        #expect(who(next)?["value"] as? String == "MRN-7")
        #expect(who(next)?["token"] == nil)
        #expect(next?["memory"] as? Bool == true)
    }
}
