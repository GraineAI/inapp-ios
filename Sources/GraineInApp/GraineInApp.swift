import Foundation
#if os(iOS)
import UIKit
#endif

/// Everything the SDK needs to know up front.
public struct GraineConfig {
    /// Load timing, for a field app on a very slow network. Milliseconds, as on Android and React Native.
    public struct Timing {
        /// Silence — nothing downloaded — before a load is given up on.
        public var stallMs: Int
        /// Downloaded but still not ready: the page is broken, not slow.
        public var bootMs: Int
        /// Ceiling on one attempt however steadily it is arriving.
        public var hardCapMs: Int
        /// The whole reload ladder; its length is the number of reloads before `failed`.
        public var retryDelaysMs: [Int]
        /// How long `end()` waits for the page to confirm before forcing the end.
        public var endWatchdogMs: Int
        /// A connect the customer has waited on this long becomes `GraineVoice.slowConnect` ("Still connecting…").
        public var slowConnectMs: Int

        public init(
            stallMs: Int = 15_000,
            bootMs: Int = 15_000,
            hardCapMs: Int = 120_000,
            retryDelaysMs: [Int] = [1_000, 2_000, 4_000, 8_000, 15_000, 15_000],
            endWatchdogMs: Int = 4_000,
            slowConnectMs: Int = 4_000
        ) {
            self.stallMs = stallMs
            self.bootMs = bootMs
            self.hardCapMs = hardCapMs
            self.retryDelaysMs = retryDelaysMs
            self.endWatchdogMs = endWatchdogMs
            self.slowConnectMs = slowConnectMs
        }
    }

    /// "https://www.graine.ai" unless self-hosted.
    public var baseUrl: String
    /**
     * From Agent → Embed & Widgets. Selects the agent. It is not a secret and
     * cannot place a call on its own — add `app://` to that agent's Allowed
     * domains, or every request is refused.
     */
    public var publishableKey: String
    /// Prompt {variables} known at build time. identify() and setVariables() win over these.
    public var variables: [String: Any]
    /// Force a transport. nil (the default) lets the dashboard's Call audio setting decide.
    public var transport: GraineTransport?
    /// Lands on the call record, to tell builds apart.
    public var appVersion: String?
    /// End a live call when the app goes to the background. On by default; you want it on.
    public var endOnBackground: Bool
    public var timing: Timing
    /**
     * Log every message across the bridge, both ways, and the engine page's
     * own console, under the subsystem "ai.graine.inapp". Off by default; turn
     * it on in debug builds — "the agent did not speak" is answered in one read
     * of this log, and unanswerable without it. What was said is logged
     * as its length and an app's data as its field names: never a word or a value.
     */
    public var debug: Bool
    /**
     * This app's friction rules, over the dashboard's (Embed & Widgets →
     * friction). Most apps set nothing; pass it for the screens only the app
     * knows about — a terms page nobody is stuck on, an OTP step where twenty
     * seconds is already long.
     */
    public var friction: GraineFrictionConfig?
    /**
     * Fonts this app ships itself. The SDK fetches the design's typeface from
     * Graine and draws it with no help from the app; a family named here, or
     * one the app bundles under the family's own name, wins instead and is
     * never downloaded. Map a family to the name your app registered it under
     * when the two differ: `["Inter": "InterVariable"]`. Most apps set nothing.
     */
    public var fonts: [String: String]
    /**
     * Tell the agent about taps (contract §8): a tap on a control with an
     * accessibility identifier — or a button's accessibility label — reaches it
     * as `tap:<name>`, any other tap as `tap:screen` with where it landed; at
     * most two a second, only while a screen is set, and never a field's value.
     * The recogniser never takes a touch from the app. On by default.
     */
    public var captureTaps: Bool
    /**
     * How big the chat window opens, over the dashboard's choice (Embed &
     * Widgets → Appearance → Chat window → Window size): `.compact` above the
     * bar, `.large` a sheet over most of a phone (a panel on an iPad), `.full`
     * the whole screen. Nil, the default, follows the dashboard; a size passed
     * to `chat.open(size:)` wins for that open.
     */
    public var chatSize: GraineChatSize?
    /**
     * How long the chat stays connected once no screen shows it, in seconds:
     * it closes — as `chat.close()` closes it — this long after the later of
     * the moment the last chat screen left and the last message either way,
     * and a screen showing it again before then continues the conversation.
     * 15 by default; 0 closes it as the last screen leaves; at most 300 (a
     * value outside 0…300 is clamped). The chat starts with it
     * (`GraineChat.closeDelaySeconds` changes it later). It was 5 minutes of
     * quiet in 0.14.0–0.14.1.
     */
    public var chatCloseDelaySeconds: Int {
        didSet {
            let kept = ChatWire.closeDelay(chatCloseDelaySeconds)
            if kept != chatCloseDelaySeconds { chatCloseDelaySeconds = kept }
        }
    }
    /**
     * Development mode, for an agent that requires a verified app: `.automatic`
     * (the default) — a debug build (`DEBUG`, or the Simulator) sends this
     * install's debug token on every request instead of proving itself with
     * App Attest, and a release build never makes, logs or sends one;
     * `.always` — a release build sends it too (an internal QA build);
     * `.never` — a debug build proves itself like a release one.
     * `GraineInApp.debugTokenMode` changes it later.
     */
    public var debugTokenMode: GraineDebugTokenMode
    /**
     * Server tokens (optional — the strongest mode): returns a fresh token from
     * YOUR server, which mints it with `POST /v2/client-tokens` and your secret
     * API key for the signed-in user, or nil when none can be had right now.
     * Asked at start, again shortly before the token expires (in the
     * background, with jitter, and with backoff after a failure), when a call
     * rings and when Graine refuses a token — one question at a time, never on
     * the main thread; every request to Graine then carries the newest one.
     * Throwing, or not answering within 15 seconds, counts as nil. A token that
     * expires never ends a live chat or call — only new conversations wait (at
     * most 10 seconds) for a fresh one. Needed once the agent's "Require server
     * tokens" is enforced; nil, the default, sends none and changes nothing.
     * New in 0.14.4.
     */
    public var tokenProvider: (@Sendable () async throws -> String?)?
    /// The Objective-C facade's provider — a block that answers through `done` — in place of `tokenProvider`.
    var tokenFetch: ClientTokens.Fetch?
    /**
     * The page guide in this app (contract page-guide/1 §10): on, the default, the guide works here once the
     * dashboard turns it on for apps (Embed & Widgets → Page guide → In your apps) — it sees what you mark
     * (`graineTarget`, `GraineGuide.mark`) and acts only as the dashboard and your veto allow. Off, this build
     * never offers it, whatever the dashboard says. New in 0.16.0.
     */
    public var pageGuide: Bool

    public init(
        baseUrl: String,
        publishableKey: String,
        variables: [String: Any] = [:],
        transport: GraineTransport? = nil,
        appVersion: String? = nil,
        endOnBackground: Bool = true,
        timing: Timing = Timing(),
        debug: Bool = false,
        friction: GraineFrictionConfig? = nil,
        fonts: [String: String] = [:],
        captureTaps: Bool = true,
        chatSize: GraineChatSize? = nil,
        chatCloseDelaySeconds: Int = 15,
        debugTokenMode: GraineDebugTokenMode = .automatic,
        tokenProvider: (@Sendable () async throws -> String?)? = nil,
        pageGuide: Bool = true
    ) {
        self.baseUrl = baseUrl
        self.publishableKey = publishableKey
        self.variables = variables
        self.transport = transport
        self.appVersion = appVersion
        self.endOnBackground = endOnBackground
        self.timing = timing
        self.debug = debug
        self.friction = friction
        self.fonts = fonts
        self.captureTaps = captureTaps
        self.chatSize = chatSize
        self.chatCloseDelaySeconds = ChatWire.closeDelay(chatCloseDelaySeconds)
        self.debugTokenMode = debugTokenMode
        self.tokenProvider = tokenProvider
        self.pageGuide = pageGuide
    }

    /// How the token manager asks for tokens: the facade's block, else `tokenProvider`; nil for neither.
    var clientTokenFetch: ClientTokens.Fetch? {
        tokenFetch ?? tokenProvider.map { ClientTokens.fetch(async: $0) }
    }
}

/**
 * Everything the SDK reports. Every method has a default that does nothing;
 * implement what you draw. Called on the main thread. Listeners are held
 * WEAKLY — keep your own reference, and a view controller that forgets to
 * remove itself is not leaked.
 */
public protocol GraineListener: AnyObject {
    func onSessionReady(_ session: GraineSessionConfig)
    func onCallState(connected: Bool, connecting: Bool)
    func onCaption(role: GraineRole, text: String, live: Bool)
    /// The agent drew a component. Answer it with `GraineVoice.answerWidget`, or mount `GraineWidgetView`.
    func onWidget(_ widget: [String: Any])
    /// A component is on its way; its content is loading. Draw your loader.
    func onWidgetPending(_ hint: [String: Any])
    func onEnded()
    func onMicDenied(reason: String)
    /// One word for the connection. Fires only when the word changes.
    func onQuality(_ quality: GraineConnectionQuality)
    func onNetwork(online: Bool)
    /// The network interrupted the call and it is being re-established. Not an end.
    func onReconnecting(active: Bool)
    func onTransport(_ transport: GraineTransport, requested: GraineTransport, reason: String?, message: String?)
    func onConnectivity(_ state: GraineConnectivity, attempt: Int, reason: String?)
    func onActionRequested(name: String)
    func onActionCompleted(name: String, result: GraineActionResult)
    /**
     * The customer looks stuck (stalled_on_step): on one screen, with a field
     * outstanding, through a stretch of a live call. The agent has already been
     * told; this is for the app — badge a control, count it.
     */
    func onFriction(_ signal: GraineFrictionSignal)
    /**
     * The brand's design tokens for the device's current appearance — when the
     * session arrives, and again when the device switches between light and
     * dark. For an app that draws its own UI in the brand's design. Never
     * called when the session carries no design (then `appearance` is the look).
     */
    func onTheme(_ tokens: GraineThemeTokens?)
    /**
     * The agent finished a message in the chat (`GraineChat`). `proactive` is
     * true when it spoke up without being asked — open or badge your chat for
     * those, if the customer is not looking at it.
     */
    func onChatMessage(_ turn: GraineChatTurn)
    /// Loud for you, invisible to the customer: a misconfigured agent is never the customer's problem.
    func onError(_ message: String)
}

public extension GraineListener {
    func onSessionReady(_ session: GraineSessionConfig) {}
    func onCallState(connected: Bool, connecting: Bool) {}
    func onCaption(role: GraineRole, text: String, live: Bool) {}
    func onWidget(_ widget: [String: Any]) {}
    func onWidgetPending(_ hint: [String: Any]) {}
    func onEnded() {}
    func onMicDenied(reason: String) {}
    func onQuality(_ quality: GraineConnectionQuality) {}
    func onNetwork(online: Bool) {}
    func onReconnecting(active: Bool) {}
    func onTransport(_ transport: GraineTransport, requested: GraineTransport, reason: String?, message: String?) {}
    func onConnectivity(_ state: GraineConnectivity, attempt: Int, reason: String?) {}
    func onActionRequested(name: String) {}
    func onActionCompleted(name: String, result: GraineActionResult) {}
    func onFriction(_ signal: GraineFrictionSignal) {}
    func onTheme(_ tokens: GraineThemeTokens?) {}
    func onChatMessage(_ turn: GraineChatTurn) {}
    func onError(_ message: String) {}
}

/// Which registered actions the agent can call, and which it cannot. Log it once at startup.
public struct GraineActionCheck {
    /// Registered here and declared on the agent: these work.
    public let usable: [String]
    /// Registered here, not declared on the agent: never offered.
    public let undeclared: [String]
    /// Declared on the agent, not registered here: refused mid-sentence.
    public let unhandled: [String]
}

/**
 * THE GRAINE IN-APP AGENT, FOR NATIVE iOS.
 *
 *     let graine = GraineInApp.configure(GraineConfig(
 *         baseUrl: "https://www.graine.ai",
 *         publishableKey: "pk_live_…"
 *     ))
 *     graine.identify(["name": user.name])
 *     graine.setScreen(GraineScreen(screen: "kyc_documents", fields: [...]))
 *     graine.registerAction("set_tenure") { args in .ok("Tenure set") }
 *     graine.voice.attach(to: window)      // loads the engine, idle
 *     graine.voice.start()                 // places the call
 *
 * One instance per process. Everything that touches a view runs on the main
 * thread; everything that touches the network does not. The methods here may
 * be called from any thread.
 */
public final class GraineInApp: ObservableObject {
    public typealias ActionHandler = ([String: Any]) throws -> GraineActionResult
    public typealias DeferredActionHandler = ([String: Any], @escaping (GraineActionResult) -> Void) -> Void

    public let config: GraineConfig

    let variables: VariableStore

    /// Guards the state below that the app may touch from any thread.
    private let stateLock = NSLock()
    private var sessionValue: GraineSessionConfig?
    private var themeValue: GraineThemeTokens?
    private var screen: GraineScreen?
    private var screenSinceMs: Int64 = GraineInApp.wallClockMs()
    private var recentEvents: [[String: Any]] = []
    private var actions: [String: RegisteredAction] = [:]
    private var actionOrder: [String] = []
    private var contextSeq = 0
    private var lastNamedTapMs = -Double.infinity

    // Main thread only.
    private var listenerBoxes: [WeakListener] = []
    private var variableWatchers: [UUID: ([String: String]) -> Void] = [:]
    private var contextWatchers: [UUID: ([String: Any]) -> Void] = [:]
    /// A live native call of this agent's, taking the app's events (`GraineCalls`): true when it took one.
    private var eventTakers: [UUID: (String) -> Bool] = [:]
    /// The 400 ms after a frame, while they run: changes wait for their end.
    private var contextWindow: DispatchWorkItem?
    /// Something the frame carries changed, and none has gone out since.
    private var contextDirty = false
    private var sessionWaiters: [(GraineSessionConfig?) -> Void] = []
    private var sessionLoading = false
    /// Why the last load of the session failed, as a request that needed it hands it on; nil once one succeeds. Main thread.
    private var sessionFailure: GraineServiceError?
    /// Tests only: answers the session's fetch instead of the network.
    var sessionFetch: ((@escaping (Result<GraineSessionConfig, Error>) -> Void) -> Void)?
    /// Tests only: runs the moment this launch's session is published — what a reader on any thread could see then.
    var sessionPublished: (() -> Void)?
    private(set) var foreground = true
    private var foregroundWatchers: [UUID: (Bool) -> Void] = [:]
    private var lifecycleTokens: [NSObjectProtocol] = []
    /// The opt-in WebRTC module, when the app includes it (`warmCalls`). Handed in so tests can stand one in.
    var rtcModule: () -> GraineRtcModule? = { GraineRtcRegistry.module }
    /// The call ringing for this agent now, if one is: a change of customer asks for its grant again. Handed in so tests can ring.
    var ringingCallId: (GraineInApp) -> String? = GraineInApp.callRinging(for:)
    /// A call ringing or live in the app now: nothing is prepared meanwhile (`prepareNextCall`). Handed in so tests can ring.
    var callInProgress: (GraineInApp) -> Bool = GraineInApp.callLive(for:)
    /// The device's IANA time zone, as every request carries it. Handed in so tests can travel.
    var deviceTimezone: () -> String = IdentityWire.deviceTimezone
    /// The clock a prepared call's age is read on, and how its four minutes are kept. Handed in so tests can move them.
    var uptime: () -> Double = { ProcessInfo.processInfo.systemUptime }
    var afterDelay: (TimeInterval, @escaping () -> Void) -> Void = { seconds, block in
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: block)
    }
    /// The call `prepareCall` got ready for this agent, if any: at most one. Under `preparedLock` (a call takes it from its own queue).
    private var preparedCall: PreparedCall?
    private let preparedLock = NSLock()
    /// The customer the next call's grant waits on a token for, and that wait's mark (`holdGrantForToken`). Main thread.
    private var grantHold: (customer: String?, mark: UUID)?
    /// The call `prepareCall` asked for while the customer's token was on its way (`holdPreparationForToken`). Main thread.
    private var preparationHold: PreparationHold?
    /// The device's light or dark, as the window last reported it; nil until it has. Main thread.
    private var deviceDark: Bool?
    /**
     * Idle friction, the React Native SDK's `stalled_on_step`: the customer
     * has been on one screen, with a field outstanding, for the configured time
     * (45s by default) during a live call — once per screen visit. The agent
     * hears it with a sentence naming the field; the app hears onFriction.
     * Main-thread state; the clock is uptime.
     */
    private lazy var friction = FrictionDetector(rules: Friction.resolve([config.friction?.json]), gateOnCall: true)
    private var appFriction: GraineFrictionConfig?
    private var stallItem: DispatchWorkItem?

    /// Screen updates are coalesced to this. Scroll events must not become traffic.
    static let contextThrottleMs = 400
    /// A product event list is capped: an unbounded one grows the prompt until it crowds out the instructions.
    static let recentEventsCap = 10

    /// The dashboard's configuration for this agent, once it has loaded.
    public var session: GraineSessionConfig? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return sessionValue
    }

    /**
     * The brand's design, from the session: light and dark tokens and which to
     * use. Nil before the session loads, and from a server that sends none —
     * every surface then draws from `appearance`, as it always has.
     */
    public var design: GraineDesign? { session?.design }

    /**
     * The design's tokens to draw right now: the brand's fixed scheme, else the
     * device's current appearance, picked again whenever the device switches.
     * Nil without a design. `onTheme` reports each change.
     */
    public var theme: GraineThemeTokens? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return themeValue
    }

    #if os(iOS)
    /// The voice call. Attach it to your window before starting one. Main thread only.
    public private(set) lazy var voice: GraineVoice = GraineVoice(graine: self)

    /**
     * THE FACE STAGE, AS STATE — everything `GraineAvatarStage` reads and its
     * buttons do, for a screen of your own over the agent's face. Main thread.
     */
    public private(set) lazy var stage: GraineStage = GraineStage(graine: self)

    /**
     * Calls like WhatsApp, on CallKit and VoIP pushes: the customer calling
     * your agent (`startCall`), or your agent ringing the customer (a push).
     * The audio runs in your app's own process, so the call keeps going with
     * the screen off. One for the whole app — every agent's `calls` is the same
     * object (`startCall(reason:variables:agent:)` picks the agent). Main thread only.
     */
    public var calls: GraineCalls { GraineCalls.process(home: registry?.primary ?? self) }
    #endif

    /// A native call (`calls`) is live: the web view engine must not start one beside it. Main thread.
    var nativeCallLive = false {
        didSet {
            guard nativeCallLive != oldValue else { return }
            // The chat steps aside for a native call, and comes back after it if the customer was in it.
            if nativeCallLive { chat.hold(GraineChat.holdNativeCall) } else { chat.release(GraineChat.holdNativeCall) }
        }
    }

    /// The design's typefaces, fetched and registered by the SDK; every surface draws from it.
    let fonts: GraineFontStore

    /**
     * The typed conversation: open it when the customer is in the chat, send
     * their messages, draw `turns`. `GraineChatView` and the bar use it
     * themselves. Main thread.
     */
    public private(set) lazy var chat: GraineChat = makeChat()

    /// The chat was made (`chat` was read): only then has it a connection or lines that an identity change reaches.
    private var chatMade = false

    private func makeChat() -> GraineChat {
        chatMade = true
        return GraineChat(graine: self, network: network, scheduler: chatScheduler)
    }

    /// The chat, only when it was made: what reads it in passing (the guide stepping it aside) never makes one.
    var chatIfMade: GraineChat? { chatMade ? chat : nil }

    /// Who the customer is for memory, and their memory choice (contract §1.2).
    let identity: IdentityState
    private let installIds: InstallIdStore
    /**
     * What this agent keeps across launches about who it signed in (`settleSignIn`), by account name: the Keychain,
     * beside the install id — so a reinstall, which keeps the install, still signs out a customer who left. Memory in
     * tests.
     */
    private let kept: (String) -> InstallIdStore
    /// identify() reached this agent this launch: an agent built alone (tests) has no registry to ask.
    private var identifiedHere = false
    /// The settings an earlier launch kept, once anything was asked for or started on them in this one — until this launch's are here (`finishSession`). Main thread.
    private var usedKept: GraineSessionConfig?
    /// A sign-out of this install is on its way: this agent's device registration waits for it. Main thread.
    private var signingOut = false
    /// The last registration's arguments: made again once a sign-out it waited for is answered. Main thread.
    private var lastRegistration: (token: String, appId: String, apnsEnvironment: String)?
    /// A registration came while a sign-out was on its way: it is made once that is answered. Main thread.
    private var registrationWaiting = false
    private let installLock = NSLock()
    private var installValue: String?
    private var ownDebugTokenValue: String?
    /// The last session, kept for a cold start (a push that wakes a closed app draws in the brand's design).
    let sessionCache: SessionCache
    /// The network the SDK's own requests and the chat use; the calls' seam, so tests answer for it.
    let network: CallNetwork
    private let chatScheduler: CallScheduler
    /**
     * This agent's server tokens (Core/ClientTokens.swift): from
     * `GraineConfig.tokenProvider`, or pushed by a calls host (React Native,
     * Flutter); with neither, none are in play and no request carries one.
     * Every request this agent makes to Graine asks it for the token it carries.
     */
    let clientTokens: ClientTokens

    lazy var requests = EmbedRequests(baseUrl: config.baseUrl, publishableKey: config.publishableKey, network: network, security: security, tokens: clientTokens)

    /**
     * YOUR APP AND YOUR USERS (APP-IDENTITY.md): the app's declaration on every
     * request, its App Attest proof and pass, the identity's token and pass —
     * and what Graine made of them, published as `verification`.
     */
    let security: AppVerification
    /// The refresher this agent asks when it was built alone (tests); configured agents share the registry's.
    private let ownTokenRefresh = IdentityTokenRefresh()
    var tokenRefresh: IdentityTokenRefresh { registry?.tokenRefresh ?? ownTokenRefresh }

    /**
     * What Graine made of this app and of the identity your app gave, for an
     * agent that checks them (Embed & Widgets → Install): `.app` — off,
     * checking, verified, testBuild, debugToken or unverified; `.user` — off,
     * verified, testUser, unverified or invalid, with the server's reason when
     * it gave one. Both `off` until the agent's settings say it checks them.
     * Main thread.
     */
    @Published public private(set) var verification = GraineVerification()

    /**
     * The component the agent draws, as state — the one on screen, and one on
     * its way — for a component UI of your own (`GraineComponents`). Main thread.
     */
    public private(set) lazy var components = GraineComponents(baseUrl: config.baseUrl, scheduler: chatScheduler)

    // Main thread only.
    private var identityWatchers: [UUID: () -> Void] = [:]
    /// The component the agent drew and nobody has answered, whichever conversation drew it: `components.current`.
    private(set) var componentFrame: [String: Any]? {
        didSet { components.frameChanged(componentFrame) }
    }
    /// The last component the customer closed without answering, for `reopenComponent()`.
    private(set) var closedComponentFrame: [String: Any]?
    private var voiceLive = false
    private var chatLive = false
    /// The guide in this app (contract page-guide/1 §10), while the dashboard has it on for apps and the app did not
    /// switch it off (`GraineConfig.pageGuide`): its settings, and the runner its actions go through. Main thread.
    private(set) var guideSettings: AppGuideSettings?
    private var guideRunner: AppGuideRunner?
    private var guideUnregisters: [() -> Void] = []
    private var guideStopWatching: (() -> Void)?
    /// The guide's action names, and the screen as it last saw it — for a frame built off the main thread. Under stateLock.
    private var guideNames: [String] = []
    private var guidePage: [String: Any]?
    /// The marked screen as the last frame carried it. Main thread.
    private var guideSent: AppGuide.Snapshot?
    /// Tests only: the screen the guide runs on (in an app, the UIKit stage above its window).
    var guideScreenMaker: ((GraineInApp, AppGuideSettings) -> AppGuideScreen?)?
    #if os(iOS)
    /// The component views the app mounted itself: the bar's own steps aside for them.
    lazy var componentHosts = GraineComponentHosts()
    /// Taps, for the agents (GraineConfig.captureTaps): one recogniser for the app, whichever agent installs it.
    var tapCapture: GraineTapCapture { GraineTapCapture.process(for: registry?.primary ?? self) }
    #endif

    /// The name this agent was configured under (`GraineInApp.configure(_:name:)`); `"default"` for the default agent.
    public let name: String
    /// The agents this one shares the person, the device and the screen with; nil for one built alone (tests).
    let registry: GraineAgentRegistry?
    /// Where this agent keeps what it remembers between launches (the device's registration with Graine).
    let defaults: UserDefaults

    /// Internal so tests can build an instance without the process-wide one, and without the Keychain or the disk.
    init(
        config: GraineConfig,
        fonts: GraineFontStore = GraineFontStore(),
        installIds: InstallIdStore = KeychainInstallIdStore(),
        defaults: UserDefaults = .standard,
        sessionCache: SessionCache = SessionCache(),
        network: CallNetwork = URLSessionCallNetwork(),
        chatScheduler: CallScheduler = DispatchCallScheduler(queue: .main),
        name: String = GraineAgentRegistry.defaultName,
        registry: GraineAgentRegistry? = nil,
        appStores: AppVerificationStores? = nil,
        appEnvironment: AppVerification.Environment = AppVerificationStores.environment,
        clientTokens: ClientTokens? = nil,
        kept: ((String) -> InstallIdStore)? = nil
    ) {
        if let kept = kept {
            self.kept = kept
        } else if installIds is KeychainInstallIdStore {
            self.kept = { KeychainInstallIdStore(account: $0) }
        } else {
            // An agent built on a memory install id (tests) keeps nothing on the device either.
            let memory = KeptInMemory()
            self.kept = { memory.store($0) }
        }
        self.name = name
        self.registry = registry
        self.defaults = defaults
        self.config = config
        self.clientTokens = clientTokens ?? ClientTokens(fetch: config.clientTokenFetch)
        self.variables = VariableStore(buildTime: config.variables.mapValues { Optional($0) })
        self.appFriction = config.friction
        self.fonts = fonts
        self.installIds = installIds
        let identity = IdentityState(choices: MemoryChoices(defaults: defaults))
        self.identity = identity
        self.sessionCache = sessionCache
        self.network = network
        self.chatScheduler = chatScheduler
        let stores = appStores ?? AppVerificationStores.device(agent: name, publishableKey: config.publishableKey, defaults: defaults)
        var installIdOf: () -> String = { "" }
        var debugTokenOf: () -> String = { "" }
        security = AppVerification(
            publishableKey: config.publishableKey,
            identity: identity,
            passes: stores.passes,
            keys: stores.keys,
            installId: { installIdOf() },
            debugToken: { debugTokenOf() },
            defaults: defaults,
            mode: config.debugTokenMode,
            environment: appEnvironment
        )
        installIdOf = { [weak self] in self?.installId ?? "" }
        debugTokenOf = { [weak self] in
            guard let self = self else { return "" }
            if let registry = self.registry { return registry.debugToken(resolving: stores.debugTokens, random: SecureRandom.bytes) }
            return self.ownDebugToken(stores.debugTokens)
        }
        bindSecurity()
    }

    deinit {
        for token in lifecycleTokens { NotificationCenter.default.removeObserver(token) }
        guideStopWatching?()
    }

    // MARK: - The agents

    /**
     * Configure an agent. Call at launch (App.init or
     * application(_:didFinishLaunchingWithOptions:)). Without a name it is the
     * default agent — `shared`, and what every view draws unless handed
     * another. An app with several agents configures each under its own name
     * and its own publishable key, and picks one per screen
     * (`GraineChatView(graine: .named("support"))`). A second call with a name
     * already configured returns that agent unchanged.
     */
    @discardableResult
    public static func configure(_ config: GraineConfig, name: String = "default") -> GraineInApp {
        let key = GraineAgentRegistry.normalise(name)
        let registry = GraineAgentRegistry.process
        let result = registry.agent(named: key) {
            GraineInApp(config: config, sessionCache: SessionCache(agent: key), name: key, registry: registry)
        }
        if result.created {
            result.agent.adoptShared()
            result.agent.begin()
            #if os(iOS)
            // The app's calls hear every agent's session: its design, and whether it rings this device.
            result.agent.onMain { GraineCalls.agentConfigured(result.agent) }
            #endif
        }
        return result.agent
    }

    /// The agent configured under `name`, or nil.
    public static func named(_ name: String) -> GraineInApp? {
        GraineAgentRegistry.process.named(GraineAgentRegistry.normalise(name))
    }

    /// Every configured agent, by name.
    public static var all: [String: GraineInApp] {
        GraineAgentRegistry.process.all
    }

    /// The default agent (else the first one configured), or nil before any is.
    public static var current: GraineInApp? {
        GraineAgentRegistry.process.primary
    }

    /// The default agent. Traps if no agent was configured.
    public static var shared: GraineInApp {
        guard let existing = current else {
            fatalError("GraineInApp.configure(_:) has not been called. Call it once, at launch.")
        }
        return existing
    }

    /// This agent and every other configured beside it: what the person, the device and the screen are shared with.
    var peers: [GraineInApp] {
        registry?.members(including: self) ?? [self]
    }

    /// A newly configured agent takes on who is signed in, their memory choice and the current screen.
    func adoptShared() {
        guard let shared = registry?.shared() else { return }
        if let identified = shared.identified {
            // The last memory choice is the customer's it was made for: an agent made after a sign-out and another
            // customer's sign-in never gives them the last one's.
            applyIdentify(identified.traits, memory: nil, token: identified.token.map { .set($0) } ?? .keep)
            if let memory = shared.memory {
                identity.adoptMemory(memory, madeFor: shared.memoryFor)
                identityChanged(previous: identity.snapshot().value)
            }
        } else if let memory = shared.memory {
            applySetMemory(memory)
        }
        if let screen = shared.screen { applySetScreen(screen) }
    }

    /**
     * One conversation at a time, across every agent: a call starting on this
     * agent ends a call on any other and closes every chat; a chat opening
     * here ends every call and closes the other agents' chats. Main thread.
     */
    func takeConversation(for surface: GraineSurface) {
        for agent in peers {
            #if os(iOS)
            if surface == .chat || agent !== self {
                let voice = agent.voice
                if voice.connected || voice.connecting { voice.end() }
            }
            #endif
            if surface == .voice || agent !== self {
                if agent.chat.isOpen { agent.chat.yieldConversation() }
            }
        }
    }

    private func begin() {
        #if os(iOS)
        onMain { self.watchLifecycle() }
        #endif
        onMain { self.watchTimeZone() }
        // The first server token is asked for before the session: a new connection, which waits for it.
        startClientTokens()
        loadSession { _ in }
    }

    /**
     * SERVER TOKENS AT START (CLIENT-TOKENS.md §2.3): a calls host's, when one
     * bridges them — its last push and how it is asked for another — then the
     * app's provider, asked at once, in the background.
     */
    func startClientTokens() {
        if let ask = registry?.clientTokenAsk { clientTokens.onNeed = ask }
        if let pushed = registry?.pushedClientToken { clientTokens.push(pushed.token) }
        clientTokens.start()
    }

    /**
     * THE CALLS HOST'S TOKEN (CLIENT-TOKENS.md §2.4): React Native's or
     * Flutter's own token manager pushed its newest (nil: none). Every agent
     * sends it from now on — and every agent configured later — except one the
     * app configured with a provider of its own, which keeps its own tokens.
     */
    func pushClientToken(_ token: String?) {
        registry?.rememberClientToken(token)
        for agent in peers { agent.clientTokens.push(token) }
    }

    /**
     * How a calls host asks its JavaScript or Dart manager for a token — its
     * `needClientToken` event — when one of an agent's requests was refused for
     * its token: every agent, and every agent configured later. Any thread.
     */
    func askHostForClientTokens(_ ask: (() -> Void)?) {
        registry?.rememberClientTokenAsk(ask)
        for agent in peers { agent.clientTokens.onNeed = ask }
    }

    /// Every request carries the device's time zone: a change lets a call prepared under the old one go.
    private func watchTimeZone() {
        lifecycleTokens.append(NotificationCenter.default.addObserver(
            forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main
        ) { [weak self] _ in self?.timeZoneChanged() })
    }

    // MARK: - Listeners

    /// Hear everything the SDK reports. Held weakly.
    public func addListener(_ listener: GraineListener) {
        onMain {
            self.listenerBoxes.removeAll { $0.value == nil }
            if !self.listenerBoxes.contains(where: { $0.value === listener }) {
                self.listenerBoxes.append(WeakListener(listener))
            }
        }
    }

    public func removeListener(_ listener: GraineListener) {
        onMain { self.listenerBoxes.removeAll { $0.value == nil || $0.value === listener } }
    }

    /// Main thread. A snapshot, so a listener may remove itself from inside a callback.
    func notifyListeners(_ call: (GraineListener) -> Void) {
        let current = listenerBoxes.compactMap { $0.value }
        for listener in current { call(listener) }
    }

    // MARK: - Who, and what they are called

    /**
     * Who is signed in. Traits become prompt variables (masked on the device)
     * and land on the call record. nil on sign-out.
     *
     * The trait the agent's Identity setting names (`user_id` unless the
     * dashboard says `email`, `phone` or a custom trait) is who the customer is
     * for memory: its value goes, raw, only on the requests that start a
     * conversation — never into the variables — and Graine keeps a one-way key
     * of it, not the value. A placeholder ("guest", "null", a masked
     * "[EMAIL]") is no identity: that conversation is anonymous, and has no
     * memory.
     *
     * - Parameter memory: false — this customer's conversations are neither
     *   remembered nor recalled. Kept on the device for them, so it need not be
     *   repeated; nil keeps their last choice (true until they make one).
     *
     * A call reads the identity when it starts: a change reaches the next
     * one. `identify(nil)` signs out — the device stops being this customer's,
     * and later conversations are anonymous.
     *
     * A chat belongs to whoever was identified when it connected (DESIGN.md
     * "Who a chat belongs to"). When the identity's value changes — signing in
     * after the chat opened, another customer, signing out — its lines leave
     * the screen (not the customer's still to send: they go next), and a chat
     * connected or connecting is closed quietly and connects again at once as
     * the new identity while the customer is in it; otherwise at the next open
     * or message. The same identity with other traits, or another memory
     * choice, changes nothing on the open chat.
     *
     * - Parameter identityToken: proves the identity to an agent that verifies
     *   users (Embed & Widgets → Install → Verified users): the HMAC your
     *   server computes over the identity value, or the ID token (JWT) of your
     *   own sign-in. Held in memory only and sent only with the identity it
     *   was given for — never in the variables, the context or a log. Another
     *   customer, or `identify(nil)`, drops it in the same step; the same
     *   identity without one keeps it. Replace it with `setIdentityToken`.
     *   Fetching it after `identify`? Set `identityTokenRefresher`: while no
     *   token is held, an agent that verifies users has the SDK ask it, and
     *   wait up to 10 seconds, before a conversation starts or a request for
     *   this customer goes — so the first conversation is verified, not
     *   anonymous.
     */
    public func identify(_ traits: [String: Any?]?, memory: Bool? = nil, identityToken: String? = nil) {
        let change = GraineInApp.tokenChange(identityToken)
        let agents = peers
        // Another person, or nobody — settled before any agent acts on it (a chat reconnects as them at once): the last
        // person's refresh is let go of, and the 30 s limit starts over, so the new person's first conversation asks.
        if agents.contains(where: { $0.identity.namesSomeoneElse(traits) }) { tokenRefresh.personChanged() }
        // One person for the whole app: every agent hears it (each reads the trait its own Identity setting names).
        registry?.rememberIdentify(traits, memory: memory, token: change)
        for agent in agents { agent.applyIdentify(traits, memory: memory, token: change) }
    }

    /**
     * Replace the identity token for the current identity, which does not
     * change (APP-IDENTITY.md §1.3) — a token your app refreshed itself. nil
     * clears it. Every agent. Nobody identified: nothing to attach it to.
     */
    public func setIdentityToken(_ token: String?) {
        let next: String?
        switch GraineInApp.tokenChange(token) {
        case .set(let usable): next = usable
        case .keep, .clear: next = nil
        }
        registry?.rememberToken(next)
        for agent in peers {
            if agent.identity.setToken(next) { agent.identityProofChanged() }
        }
    }

    /**
     * Asked for a fresh identity token when the one held has run out or is
     * about to: a JWT with less than a minute left before a conversation
     * starts, an answer saying it expired, or a route refusing an unverified
     * identity (that request is then sent once more with the new token).
     *
     * Also asked when no token is held at all — your app identified the
     * customer and fetches the token afterwards — for an agent that verifies
     * users: before a conversation starts (the chat, the voice bar, a call the
     * customer places) and before a request for the customer (memories, past
     * sessions, `chat.newConversation()`, booked calls and bookings,
     * `startWorkflow`), the SDK waits up to 10 seconds for it, so that
     * conversation goes verified instead of anonymous. A token it returns is
     * used as `setIdentityToken` would set it; nil, or no answer within 10
     * seconds, lets the conversation go as it is — and an answer still to come
     * after those 10 seconds is not waited for again: later conversations go at
     * once until it arrives (it is used then) or 30 seconds pass. This
     * device's registration for the calls Graine rings waits for it too, out
     * of sight; one that went without a token is sent again, once, when a token
     * for the same customer arrives. With GraineInAppRTC in the app, what calls
     * fetch ahead of the tap — the next call's credential, and the call
     * `GraineCalls.prepareCall` gets ready — asks for it as well, without
     * holding anything up: fetched once the token arrives, or as it is once
     * your refresher answers nil or 10 seconds pass (new in 0.14.7). Answering
     * a call that rings never waits for it. Nobody identified: never asked.
     *
     * Return nil to keep the token as it is. Asked at most once every 30
     * seconds for the same customer, never twice at once, and its answer
     * applies only while the same customer is identified: when another
     * customer signs in, an answer still to come for the last one is dropped,
     * and the new customer's first conversation asks at once. Shared by every
     * agent.
     */
    public var identityTokenRefresher: (() async -> String?)? {
        get { tokenRefresh.refresher }
        set { tokenRefresh.refresher = newValue }
    }

    /// A token the app gave: kept when it can be sent (not blank, at most 4,096 characters); one that cannot clears the old one.
    static func tokenChange(_ token: String?) -> IdentityState.TokenChange {
        guard let token = token else { return .keep }
        guard let usable = IdentityTokenRules.usable(token) else {
            GraineLog.warning("The identity token was not used: it is blank or longer than \(IdentityTokenRules.maxLength) characters.")
            return .clear
        }
        return .set(usable)
    }

    /**
     * Prove this app now — on first launch, before the first conversation —
     * for an agent that requires a verified app (Embed & Widgets → Install →
     * Prove it's your app). Waits for the agent's settings, then for App
     * Attest and Graine; returns the verdict. `.off` when the agent does not
     * check the app. In development mode (`debugTokenMode`) nothing is proven:
     * the debug token goes with every request, and the verdict arrives with
     * the next conversation. Never throws: a failure is `.unverified`, and the
     * SDK tries again on its own.
     */
    public func prepareAppVerification() async -> GraineAppVerdict {
        guard await sessionNow() != nil else { return verification.app }
        return await withCheckedContinuation { continuation in
            security.prepare { continuation.resume(returning: $0) }
        }
    }

    /**
     * Development mode (`GraineConfig.debugTokenMode`): `.automatic` — a debug
     * build sends its debug token instead of proving itself, a release build
     * never; `.always` — a release build too; `.never` — a debug build proves
     * itself like a release one. This agent.
     */
    public var debugTokenMode: GraineDebugTokenMode {
        get { security.mode }
        set { security.mode = newValue }
    }

    /**
     * This install's debug token while development mode is on, else nil:
     * register it on the agent (Embed & Widgets → Install → Development →
     * Debug tokens) to use this build while "Require a verified app" is on.
     * Made once per install, kept with the install id, and logged once.
     */
    public var debugToken: String? { security.debugToken }

    /// Whether the current customer's conversations are remembered: `identify(currentTraits, memory: enabled)`. Every agent.
    public func setMemory(_ enabled: Bool) {
        registry?.rememberMemory(enabled)
        for agent in peers { agent.applySetMemory(enabled) }
    }

    private func applyIdentify(_ traits: [String: Any?]?, memory: Bool?, token: IdentityState.TokenChange = .keep) {
        identifiedHere = true
        let before = identity.snapshot().value
        variables.setIdentity(traits)
        identity.identify(traits, memory: memory, token: token)
        warnIfTraitsLackField()
        announceVariables()
        scheduleContext()
        // Another person: the user's verdict was the last one's.
        if identity.snapshot().value != before || traits == nil { security.identityChanged() }
        identityChanged(previous: before)
        // Who is signed in now, kept for the next launch — and a customer signed in before a restart who is not the one now.
        onMain { self.settleSignIn() }
        // A token given with the same customer sends a registration that lacked it again; another customer drops it.
        onMain { self.registerAgainWithToken() }
    }

    /**
     * The identity's token changed, the identity did not: the engine page
     * hears it, and the next call's grant is asked for with it (who is
     * calling, proven anew).
     */
    func identityProofChanged() {
        onMain {
            for watch in Array(self.identityWatchers.values) { watch() }
            self.releasePreparedCallForAnotherCaller()
            self.warmCalls()
            // A registration that went without the token goes again with it.
            self.registerAgainWithToken()
        }
    }

    /**
     * Ask the app's refresher for a fresh token for who is identified now, on
     * every agent: `done(changed)`. A token it brings is set as
     * `setIdentityToken` sets one — on every agent, and kept for an agent
     * configured later — but only while the identity is still the one it was
     * asked for. Returns the request joined or started; nil when nothing was asked.
     */
    @discardableResult
    func refreshIdentityToken(_ done: @escaping (Bool) -> Void) -> UUID? {
        let agents = peers
        let registry = self.registry
        return tokenRefresh.refresh(capture: {
            let marks = agents.map { ($0, $0.identity.generation) }
            let asked = registry?.shared().identified?.traits
            return { token in
                var changed = false
                for (agent, generation) in marks where agent.identity.applyRefreshedToken(token, generation: generation) {
                    changed = true
                    agent.identityProofChanged()
                }
                if changed { registry?.rememberRefreshedToken(token, for: asked) }
                return changed
            }
        }, done: done)
    }

    /// A ring arrived for this agent (APP-IDENTITY.md §6): the proof renewed and the token refreshed, before the person answers.
    func ringArrived() {
        // A push that woke a closed app: the last session kept stands in until this launch's arrives — what the agent
        // checks, and who the customer is, so the call prepared while it rings is theirs.
        _ = sessionStandingIn()
        security.ringArrived()
        if identity.snapshot().value != nil, tokenRefresh.hasRefresher { refreshIdentityToken { _ in } }
    }

    /// The security engine's ways out: the network, the refresher, the published state.
    private func bindSecurity() {
        security.send = { [weak self] path, fields, declaration, done in
            guard let self = self else { return }
            self.requests.post(path, fields, cure: false, declaration: declaration, completion: done)
        }
        security.refreshToken = { [weak self] done in
            guard let self = self else {
                done(false)
                return nil
            }
            return self.refreshIdentityToken(done)
        }
        security.refreshTimedOut = { [weak self] round in self?.tokenRefresh.timedOut(round) }
        security.hasRefresher = { [weak self] in self?.tokenRefresh.hasRefresher ?? false }
        security.onChange = { [weak self] next in
            guard let self = self else { return }
            self.onMain { if self.verification != next { self.verification = next } }
        }
        security.onProven = { [weak self] in
            // A pass now: what waited for one (the next call's grant) is asked again.
            self?.onMain { self?.warmCalls() }
        }
    }

    /// The install's debug token for an agent built alone (tests): made once, kept in its store.
    private func ownDebugToken(_ store: InstallIdStore) -> String {
        installLock.lock()
        defer { installLock.unlock() }
        if let known = ownDebugTokenValue { return known }
        let made = DebugTokenVault.resolve(store, random: SecureRandom.bytes)
        ownDebugTokenValue = made
        return made
    }

    private func applySetMemory(_ enabled: Bool) {
        identity.setMemory(enabled)
        identityChanged(previous: identity.snapshot().value)
    }

    /// The current customer's memory choice (true until they turn it off). False is never recalled or stored.
    public var memoryChoice: Bool { identity.snapshot().memory }

    /**
     * This install's id: a UUID made on first launch and kept in the Keychain,
     * this device only, through reinstalls. Graine counts a customer's devices
     * by it; the agent never sees it.
     */
    public var installId: String {
        // One device, one id, whichever agent asks.
        if let registry = registry { return registry.installId(resolving: installIds) }
        installLock.lock()
        defer { installLock.unlock() }
        if let known = installValue { return known }
        let made = InstallId.resolve(installIds)
        if !made.kept { GraineLog.warning("The install id could not be kept in the Keychain; this launch uses a new one.") }
        // A copy that was not kept is used for this launch only: the next launch reads (or makes) its own.
        installValue = made.id
        return made.id
    }

    /**
     * Forget everything the agent remembers about the current customer, for
     * this agent's memory — the conversation the chat continues included, so
     * the chat on screen clears too. Allowed only from a device bound to them.
     * Returns how many memories were deleted. It waits for the agent's
     * settings first (they name the trait that identifies the customer), so it
     * can be called right after launch. Throws `GraineServiceError` —
     * `identityRequired` when nobody is identified by the trait this agent
     * identifies customers by (the message names it) — or when someone else
     * was identified while the settings were loading: nothing is forgotten
     * for anyone but the customer who asked — `deviceLimit` from a
     * device that is not one of theirs (and then nothing is cleared), and
     * `unavailable` / `network` / `invalidKey` / `originRefused` when the
     * agent's settings could not be loaded (the next call loads them again).
     */
    @discardableResult
    public func forgetMemory() async throws -> Int {
        // For the customer identified when it was asked: one replaced while the session loaded is never theirs to forget.
        guard let value = try await customerAfterSession().value else {
            throw GraineServiceError(code: .identityRequired, message: identity.missingIdentityMessage)
        }
        let body = try await requests.post("/api/embed/memory/forget", [
            ("installId", .string(installId)),
            ("identity", .object([("value", .string(value))])),
        ])
        // The conversation is part of what was forgotten: off the screen, and what was waiting to go with it.
        chat.forgetTranscript()
        return (JSON.unwrap(body["deleted"]).flatMap { JSON.number($0) }?.intValue).map { max(0, $0) } ?? 0
    }

    /**
     * Graine lets go of the conversation it kept for this agent and the current
     * customer, so the next chat starts fresh (`GraineChat.newConversation()`).
     * Nobody identified: nothing was kept, nothing to ask. Someone identified:
     * who they are waits for the session (it names the trait), and a session
     * that could not be loaded is handed on — nothing was let go of. Throws
     * `GraineServiceError` as `forgetMemory()` does.
     */
    func letGoOfConversation() async throws {
        guard identity.hasTraits else { return }
        guard let value = try await customerAfterSession().value else { return }
        _ = try await requests.post("/api/embed/conversation/new", [
            ("installId", .string(installId)),
            ("identity", .object([("value", .string(value))])),
        ])
    }

    /**
     * What the agent remembers about the current customer, newest first (at
     * most 100), already redacted — to show people what is kept about them.
     * Only from a device bound to them. It waits for the agent's settings
     * first (they name the trait that identifies the customer), so a screen
     * opened right after launch gets the answer, not "nobody is identified".
     * Throws `GraineServiceError`: `identity_required` when nobody is
     * identified by the trait this agent identifies customers by (the message
     * names it), or when someone else was identified while the settings were
     * loading (never another customer's memories), `device_limit` from a
     * device that is not one of theirs,
     * `unavailable` / `network` / `invalid_key` / `origin_refused` when the
     * agent's settings could not be loaded (the next call loads them again).
     * Whether the agent remembers anyone at all is `session?.memoryEnabled`.
     */
    public func memories() async throws -> [GraineMemory] {
        guard let value = try await customerAfterSession().value else {
            throw GraineServiceError(code: .identityRequired, message: identity.missingIdentityMessage)
        }
        let body = try await requests.post("/api/embed/memory/list", [
            ("installId", .string(installId)),
            ("identity", .object([("value", .string(value))])),
        ])
        return GraineMemory.list(body)
    }

    /// The identity fields a request carries now (contract §1.3). `ahead`: the trait an earlier launch's settings name, for the next call's grant asked for before this launch's are here.
    func identityFields(callId: String?, ahead: String? = nil) -> IdentityWire.Fields {
        let now = ahead.map { identity.snapshot(ahead: $0) } ?? identity.snapshot()
        return IdentityWire.Fields(
            value: now.value,
            installId: installId,
            memory: now.memory,
            timezone: deviceTimezone(),
            callId: callId,
            keptField: now.keptField
        )
    }

    /// Main thread. Returns the function that stops watching. Called when the identity, or the memory choice, changes.
    func onIdentity(_ watch: @escaping () -> Void) -> () -> Void {
        let id = UUID()
        identityWatchers[id] = watch
        return { [weak self] in
            guard let self = self else { return }
            self.onMain { self.identityWatchers.removeValue(forKey: id) }
        }
    }

    private func identityChanged(previous: String?) {
        let current = identity.snapshot().value
        onMain {
            // The customers this device stopped being: released first, each request with the server token it held.
            self.sendSignOuts()
            // Server tokens are one user's (CLIENT-TOKENS.md): another user, or nobody — the token held was the last
            // one's. Let go, and a fresh one asked for, before anything connects for who it is now.
            if previous != current { self.clientTokens.userChanged() }
            if previous != nil, !self.identity.sameCustomer(previous, current) { self.missedCallGoes() }
            // Who a chat belongs to (DESIGN.md): connected for someone else, it is made again for this identity;
            // not connected, another customer's lines leave the screen.
            if self.chatMade { self.chat.identityChanged(from: previous, to: current) }
            for watch in Array(self.identityWatchers.values) { watch() }
            // Nothing prepared for the last customer's calls is theirs: a call prepared for who was calling is let go,
            // and the next call's grant asked for this one.
            self.releasePreparedCallForAnotherCaller()
            self.warmCalls()
        }
    }

    /**
     * The customers this device stopped being: released on the server by name, so their memory and calls stop
     * reaching it — only theirs, never the next customer's. Owed until Graine answers (`signOutAnswered`); one that
     * never got through goes later in this launch (`signOutStillOwed`) or at the next, for the whole install
     * (`sendOwedSignOut`). Main thread.
     */
    private func sendSignOuts() {
        guard session != nil else { return }
        let values = identity.takeSignOuts()
        guard !values.isEmpty else { return }
        setSignOutOwed(true)
        signingOut = true
        forgetRegistration()
        // These are this launch's departures, signed out by name: the record now says who is signed in, so
        // settleSignIn owes nothing more for them, whenever this answer comes.
        if let field = identity.namedField() {
            kept("signed-in." + keptPrefix).write(identity.snapshot().value.map { IdentityRules.signedInKey(field: field, value: $0) } ?? "")
        }
        var left = values.count
        var allAnswered = true
        for value in values {
            postSignOut([("installId", .string(installId)), ("identity", .object([("value", .string(value))]))]) { [weak self] answered in
                guard let self = self else { return }
                allAnswered = allAnswered && answered
                left -= 1
                if left == 0 { self.signOutAnswered(answered: allAnswered, wholeInstall: false) }
            }
        }
    }

    // MARK: - Who is signed in, across launches

    /// What this agent keeps on the device is filed under its server and key.
    private var keptPrefix: String { IdentityRules.agentKey(baseUrl: config.baseUrl, publishableKey: config.publishableKey) }

    /// The sign-out this launch still owes, beside the Keychain's: one that keeps nothing (an app without access to it, a
    /// phone not unlocked since it started) must not make the SDK forget it while the app runs.
    private var owedHere = false

    private func signOutOwed() -> Bool { owedHere || kept("sign-out-owed." + keptPrefix).read() == "1" }

    private func setSignOutOwed(_ owed: Bool) {
        owedHere = owed
        kept("sign-out-owed." + keptPrefix).write(owed ? "1" : "")
    }

    /**
     * The app said nobody is signed in before this agent's session had come — in this launch, or the last one that said
     * anything: with no session there is no sign-out to send yet, and the app may be closed before there is.
     */
    private func saidNobody() -> Bool { kept("said-nobody." + keptPrefix).read() == "1" }

    private func setSaidNobody(_ said: Bool) {
        guard said != saidNobody() else { return }
        kept("said-nobody." + keptPrefix).write(said ? "1" : "")
    }

    /**
     * WHO IS SIGNED IN, KEPT ACROSS LAUNCHES. Once this launch's identify() has said who is signed in — someone, or
     * nobody — and the session has named the trait, a customer this agent signed in on the install before, in an
     * earlier launch too, who is not the one identified now, is owed a sign-out; whoever is identified now is kept.
     * Without it, a customer who left while the app was closed (it restarted between their sign-out and the next
     * sign-in), or whose sign-out never got through, stayed linked to the phone and kept being rung for their calls (a
     * client's app, 10 Dec 2026). A launch where the app has not identified anyone yet signs nobody out — unless the
     * launch before said nobody is signed in, and was closed before the session came (`saidNobody`). Main thread.
     */
    private func settleSignIn() {
        let said = registry?.identifyCalled ?? identifiedHere
        guard let field = identity.namedField() else {
            // The trait is the session's: who the traits name is settled when it arrives. Nobody needs no trait, and the
            // app may be closed before the session comes: kept for the launch that gets one.
            if said { setSaidNobody(!identity.hasTraits) }
            return
        }
        guard said || saidNobody() else { return }
        setSaidNobody(false)
        let now = identity.snapshot().value.map { IdentityRules.signedInKey(field: field, value: $0) }
        let store = kept("signed-in." + keptPrefix)
        let before = store.read().flatMap { $0.isEmpty ? nil : $0 }
        if let before = before, before != now {
            if !signingOut { setSignOutOwed(true) }
            missedCallGoes()
        }
        store.write(now ?? "")
        sendOwedSignOut()
    }

    /// The customer who left takes the call they missed with them. Main thread.
    private func missedCallGoes() {
        #if os(iOS)
        GraineCalls.existing?.customerLeft(self)
        #endif
    }

    /**
     * The sign-out owed for this install, if any — for whoever was signed in on it: after a restart the customer who
     * left is known only one-way — unless one is on its way already. Owed until Graine answers. Main thread.
     */
    private func sendOwedSignOut() {
        guard session != nil, !signingOut, signOutOwed() else { return }
        signingOut = true
        // It takes every customer's links off this phone, whichever agent made them.
        for agent in peers { agent.forgetRegistration() }
        postSignOut([("installId", .string(installId))]) { [weak self] answered in
            self?.signOutAnswered(answered: answered, wholeInstall: true)
        }
    }

    /// One sign-out, asked again after 2 and 6 seconds while no answer comes. `answered`: taken, or refused for good. Main thread.
    private func postSignOut(_ fields: [(String, WireJSON)], waits: [Double] = [2, 6], done: @escaping (Bool) -> Void) {
        requests.post("/api/embed/identity/signout", fields) { [weak self] result in
            self?.onMain {
                guard let self = self else { return }
                switch result {
                case .success:
                    done(true)
                case .failure(let error):
                    let noAnswer = error.status == 0 || error.status == 429 || error.status >= 500
                    if noAnswer, let wait = waits.first {
                        _ = self.chatScheduler.after(max(wait, Double(error.retryAfterSeconds ?? 0))) {
                            self.postSignOut(fields, waits: Array(waits.dropFirst()), done: done)
                        }
                        return
                    }
                    if noAnswer { GraineLog.warning("Sign-out was not recorded. It is sent again while the app runs, and at its next launch. \(error.message)") }
                    done(!noAnswer)
                }
            }
        }
    }

    /**
     * A sign-out still owed, or one said before the settings ever came, while the app runs: sent now — the app came to
     * the front, or the wait after a try nobody answered is over (`owedAgainAfter`). Without it a customer who signed
     * out with no network was rung for their calls until the app's next launch. Main thread.
     */
    private func signOutStillOwed() {
        guard !signingOut, signOutOwed() || saidNobody() else { return }
        // With no settings yet they are asked for, and who left is settled as they come.
        if session == nil { loadSession { _ in } } else { sendOwedSignOut() }
    }

    /// The waits before an owed sign-out is sent again while the app runs, each after a try nobody answered.
    private static let owedAgainAfter: [Double] = [30, 120, 600, 1800]
    /// How many tries in a row nobody answered, while the app runs. Main thread.
    private var owedTries = 0

    /**
     * Graine answered a sign-out, or never did. Answered — taken, or refused for good — it is no longer owed; with no
     * answer it goes again while the app runs (`signOutStillOwed`), and at its next launch. The registration that waited
     * for it is made now; after one for the whole install every agent's is — one that registered while it was on its
     * way, too — as whoever is signed in now may have lost their links with it (`forgetRegistration`). Main thread.
     */
    private func signOutAnswered(answered: Bool, wholeInstall: Bool) {
        signingOut = false
        if answered {
            setSignOutOwed(false)
            owedTries = 0
        } else if owedTries < GraineInApp.owedAgainAfter.count {
            let wait = GraineInApp.owedAgainAfter[owedTries]
            owedTries += 1
            _ = chatScheduler.after(wait) { [weak self] in self?.signOutStillOwed() }
        }
        let waited = registrationWaiting
        registrationWaiting = false
        for agent in wholeInstall ? peers : [self] where wholeInstall || waited {
            if wholeInstall { agent.forgetRegistration() }
            guard let last = agent.lastRegistration else { continue }
            agent.registerDevice(token: last.token, appId: last.appId, apnsEnvironment: last.apnsEnvironment)
        }
    }

    /**
     * A sign-out is on its way, and takes this agent's links off the phone: the registration that made them is remembered
     * no more — nor is one still to be answered (`registrations`) — so the next one is made whoever signs in. Without it
     * the same customer, signed out and back in within a day, was never linked again: their calls did not ring on this
     * phone until the next day's registration.
     */
    private func forgetRegistration() {
        registrationLock.lock()
        registrations += 1
        registrationLock.unlock()
        DeviceRegistration.forget(defaults, agent: name)
    }

    /**
     * Prompt variables from the app's own data, while it runs. Merged, not
     * replaced; nil under a key removes it, nil for the whole map clears.
     * Reaches the next call, and a live engine page re-mints with it.
     */
    public func setVariables(_ values: [String: Any?]?) {
        variables.setRuntime(values)
        announceVariables()
    }

    /// Every variable the agent will receive, in precedence order already applied.
    public func currentVariables() -> [String: String] {
        variables.merged()
    }

    /// Main thread. Returns the function that stops watching.
    func onVariables(_ watch: @escaping ([String: String]) -> Void) -> () -> Void {
        let id = UUID()
        variableWatchers[id] = watch
        return { [weak self] in
            guard let self = self else { return }
            self.onMain { self.variableWatchers.removeValue(forKey: id) }
        }
    }

    private func announceVariables() {
        let merged = variables.merged()
        onMain {
            for watch in Array(self.variableWatchers.values) { watch(merged) }
        }
    }

    // MARK: - What is on the screen

    /**
     * What the customer is looking at. Call on every meaningful change; an
     * unchanged screen is not resent, and bursts are coalesced to one frame
     * per 400ms (the first goes at once — it is the frame the agent's opening
     * line depends on).
     */
    public func setScreen(_ next: GraineScreen?) {
        // The screen is the app's: every agent hears it, and tells it to its own live conversation.
        registry?.rememberScreen(next)
        for agent in peers { agent.applySetScreen(next) }
    }

    private func applySetScreen(_ next: GraineScreen?) {
        stateLock.lock()
        let changed = next != screen
        if changed {
            if next?.screen != screen?.screen { screenSinceMs = GraineInApp.wallClockMs() }
            screen = next
        }
        stateLock.unlock()
        if changed {
            scheduleContext()
            let now = GraineInApp.uptimeMs()
            onMain {
                self.friction.onScreen(next, now: now)
                self.armStall()
            }
        }
    }

    /**
     * One field changed — report just that. Merged by name into the current
     * screen (added when new), so a form need not describe itself again on every
     * keystroke. Without a screen there is nothing to attach it to: the next
     * `setScreen` carries it.
     */
    public func updateField(_ field: GraineField) {
        guard !field.name.isEmpty else { return }
        stateLock.lock()
        guard var next = screen else {
            stateLock.unlock()
            return
        }
        stateLock.unlock()
        if let i = next.fields.firstIndex(where: { $0.name == field.name }) {
            next.fields[i] = field
        } else {
            next.fields.append(field)
        }
        setScreen(next)
    }

    /// A field left the screen. Nothing happens if it was never reported.
    public func removeField(_ name: String) {
        stateLock.lock()
        guard var next = screen, next.fields.contains(where: { $0.name == name }) else {
            stateLock.unlock()
            return
        }
        stateLock.unlock()
        next.fields.removeAll { $0.name == name }
        setScreen(next)
    }

    /**
     * Forget a screen — only if it is still the one described. A screen's
     * teardown runs after the next screen has reported itself, and an
     * unconditional `setScreen(nil)` there would tell the agent the customer is
     * looking at nothing. nil clears whatever is there.
     */
    public func clearScreen(_ screenId: String?) {
        stateLock.lock()
        let current = screen
        stateLock.unlock()
        guard let shown = current else { return }
        if let id = screenId, shown.screen != id { return }
        setScreen(nil)
    }

    /// A product event that informs without interrupting. Rides the next context frame; the last 10 are kept. Every agent hears it.
    public func track(_ name: String, data: [String: Any] = [:]) {
        for agent in peers { agent.track(name, data: data, coalesce: false) }
    }

    /**
     * The customer tapped a control the agent should know about — "you tapped
     * Submit twice and it did not go through" — recorded as `tap:<name>`. Taps
     * are context, not news: they ride the next frame, at the end of its
     * 400 ms window.
     */
    public func tap(_ name: String, data: [String: Any] = [:]) {
        guard let clean = TapRules.clean(name) else { return }
        let at = GraineInApp.uptimeMs()
        for agent in peers {
            agent.stateLock.lock()
            agent.lastNamedTapMs = at
            agent.stateLock.unlock()
            agent.track("tap:" + clean, data: data, coalesce: true)
        }
    }

    /// A bare tap (the window's recogniser): context for every agent, at the end of the window.
    func recordUnnamedTap(x: Int, y: Int) {
        for agent in peers { agent.track(TapRules.unnamed, data: ["x": x, "y": y], coalesce: true) }
    }

    /// Whether a named tap was recorded at or after `ms` (uptime).
    func namedTapSince(_ ms: Double) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return lastNamedTapMs >= ms
    }

    /// `coalesce`: never a frame now — one at the end of the window (taps can come several a second).
    func track(_ name: String, data: [String: Any], coalesce: Bool) {
        guard !name.isEmpty else { return }
        var event: [String: Any] = ["name": name, "at": GraineInApp.wallClockMs()]
        if !data.isEmpty { event["data"] = JSON.normalize(data) }
        stateLock.lock()
        recentEvents.append(event)
        if recentEvents.count > GraineInApp.recentEventsCap {
            recentEvents.removeFirst(recentEvents.count - GraineInApp.recentEventsCap)
        }
        let hasScreen = screen != nil
        stateLock.unlock()
        if coalesce {
            if hasScreen { scheduleContextTrailing() }
        } else {
            scheduleContext()
        }
    }

    /// Whether a screen is described: a tap has nothing to attach to without one.
    var hasScreen: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return screen != nil
    }

    /// Main thread. Returns the function that stops watching.
    func onContext(_ watch: @escaping ([String: Any]) -> Void) -> () -> Void {
        let id = UUID()
        contextWatchers[id] = watch
        return { [weak self] in
            guard let self = self else { return }
            self.onMain { self.contextWatchers.removeValue(forKey: id) }
        }
    }

    /**
     * A native call of this agent's takes the app's events while it is live: `take`
     * hears each one's `app_event` frame and answers whether it sent it on the call.
     * Main thread. Returns the function that stops it.
     */
    func onAppEvent(_ take: @escaping (String) -> Bool) -> () -> Void {
        let id = UUID()
        onMain { self.eventTakers[id] = take }
        return { [weak self] in
            guard let self = self else { return }
            self.onMain { self.eventTakers.removeValue(forKey: id) }
        }
    }

    /// The current frame (`context`, `availableActions`, `seq`), for a transport that has just come up.
    func currentContextFrame() -> [String: Any]? {
        let page = guidePageNow()
        stateLock.lock()
        let screen = self.screen
        let since = screenSinceMs
        let events = recentEvents
        let registered = actionOrder
        let guide = guideNames
        stateLock.unlock()
        guard var frame = ContextFrame.build(
            screen: screen,
            screenSinceMs: since,
            nowMs: GraineInApp.wallClockMs(),
            identity: variables.identitySnapshot(),
            appVersion: config.appVersion,
            recentEvents: events,
            registeredActions: registered,
            page: page,
            guideActions: guide
        ) else { return nil }
        stateLock.lock()
        contextSeq += 1
        let seq = contextSeq
        stateLock.unlock()
        // Monotonic: lets the runtime drop a frame that overtook a newer one on a reconnect.
        frame["seq"] = seq
        return frame
    }

    /// Coalesced: a screen that updates on every keystroke is sent at most every 400ms.
    private func scheduleContext() {
        onMain {
            self.contextDirty = true
            if self.contextWindow == nil { self.flushContext() }
        }
    }

    /// One frame at the end of the window, never one now.
    private func scheduleContextTrailing() {
        onMain {
            self.contextDirty = true
            if self.contextWindow == nil { self.openContextWindow() }
        }
    }

    /**
     * The agent is about to hear what the page guide did: a screen it hasn't been sent as it is now — a change still
     * waiting for its turn, or one of the marks nobody has told us of — goes before that, whatever the pace (contract
     * page-guide/1 §10.3). Main thread.
     */
    func sendScreenNow() {
        if contextDirty || guideRunner?.snapshot() != guideSent { flushContext() }
    }

    /// Main thread. Opens the window without sending; whatever is waiting at its end goes then.
    private func openContextWindow() {
        contextWindow?.cancel()
        let window = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.contextWindow = nil
            if self.contextDirty { self.flushContext() }
        }
        contextWindow = window
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(GraineInApp.contextThrottleMs), execute: window)
    }

    private func flushContext() {
        // Before it is built: what changes while it is, goes with the next one.
        contextDirty = false
        guard let frame = currentContextFrame() else {
            contextDirty = true
            return
        }
        for watch in Array(contextWatchers.values) { watch(frame) }
        openContextWindow()
    }

    // MARK: - Friction: noticing the customer is stuck

    /**
     * The customer did something that is not a field edit — scrolled a list,
     * opened a picker, sent a message. The idle clock restarts. Field edits do
     * NOT count: a customer typing one character every forty seconds is
     * exactly who is stuck.
     */
    public func noteInteraction() {
        let now = GraineInApp.uptimeMs()
        for agent in peers {
            agent.onMain {
                agent.friction.onInteraction(now: now)
                agent.armStall()
            }
        }
    }

    /// Replace the app's layer of friction rules (over the dashboard's). Safe at any time.
    public func configureFriction(_ override: GraineFrictionConfig?) {
        onMain {
            self.appFriction = override
            self.friction.configure(Friction.resolve([self.session?.friction, override?.json]))
            self.armStall()
        }
    }

    /// The rules in force right now — defaults, the dashboard's, the app's. Main thread.
    var frictionRules: FrictionRules { friction.rules }

    /// A call connected or ended. The idle clock only runs during a conversation. Main thread.
    func callStateChanged(live: Bool) {
        voiceLive = live
        friction.onCall(live: voiceLive || chatLive, now: GraineInApp.uptimeMs())
        armStall()
        guideConversationChanged()
    }

    /// The chat opened or closed: a conversation, for friction, as a call is. Main thread.
    func conversationLive(chat live: Bool) {
        chatLive = live
        friction.onCall(live: voiceLive || chatLive, now: GraineInApp.uptimeMs())
        armStall()
        guideConversationChanged()
    }

    // MARK: - The guide in this app (contract page-guide/1 §10)

    /// A conversation is open with this agent — voice or chat: the guide's buddy rides an iPad's pointer. Main thread.
    var guideConversationOpen: Bool { voiceLive || chatLive }

    /// That conversation is typed, not a call: no voice goes with what the guide shows. Main thread.
    var guideTyped: Bool { chatLive && !voiceLive }

    /// The screen the app set (`setScreen`): the guide names it in its answers, and its veto hears it.
    var screenNow: GraineScreen? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return screen
    }

    /**
     * The dashboard's switch for apps, applied (session field `appGuide`): while it is on — and the app did not turn the
     * guide off — the guide's actions are registered as any action is, and the marked screen goes beside the screen the
     * app set; off, all of it goes. Main thread.
     */
    func applyGuide(_ session: GraineSessionConfig?) {
        let settings = config.pageGuide ? session?.appGuide : nil
        if settings == guideSettings { return }
        stopGuide()
        guard let settings = settings, let screen = makeGuideScreen(settings) else { return }
        let runner = AppGuideRunner(screen: screen, allow: settings.allow)
        guideSettings = settings
        guideRunner = runner
        let names = AppGuide.actionsFor(settings.allow)
        stateLock.lock()
        guideNames = names
        stateLock.unlock()
        // The runner goes with the registrations: an action already running when the guide is switched off still answers.
        guideUnregisters = names.map { name in register(name) { args, done in runner.run(name, args, done: done) } }
        guideStopWatching = screen.guideWatch { [weak self] in self?.scheduleContext() }
    }

    private func stopGuide() {
        guideStopWatching?()
        guideStopWatching = nil
        let unregisters = guideUnregisters
        guideUnregisters = []
        for unregister in unregisters { unregister() }
        guideRunner = nil
        guideSettings = nil
        guideSent = nil
        stateLock.lock()
        guideNames = []
        guidePage = nil
        stateLock.unlock()
    }

    private func makeGuideScreen(_ settings: AppGuideSettings) -> AppGuideScreen? {
        if let make = guideScreenMaker { return make(self, settings) }
        #if os(iOS)
        return GraineGuideScreen(graine: self, settings: settings)
        #else
        return nil
        #endif
    }

    /**
     * The marked screen as the agent sees it (§10.3), or nil with nothing marked: read now on the main thread, and kept
     * for a frame a call's socket builds on its own queue as it opens.
     */
    private func guidePageNow() -> [String: Any]? {
        guard Thread.isMainThread else {
            stateLock.lock()
            defer { stateLock.unlock() }
            return guidePage
        }
        guard let runner = guideRunner else { return nil }
        let snapshot = runner.snapshot()
        guideSent = snapshot
        let page: [String: Any]? = snapshot.elements.isEmpty && (snapshot.omitted ?? 0) == 0 ? nil : snapshot.json
        stateLock.lock()
        guidePage = page
        stateLock.unlock()
        return page
    }

    /// The buddy joins a conversation that opened beside an iPad's pointer, and leaves one that closed. Main thread.
    private func guideConversationChanged() {
        #if os(iOS)
        if guideRunner != nil { GraineGuideStage.shared.follow() }
        #endif
        // What stayed to be read beside a typed answer goes with that conversation; a call has the agent's voice.
        if !guideTyped { guideLetGo() }
    }

    /// The person has seen what the guide left for them to read, or went on: it goes, never before its own time. Main thread.
    func guideLetGo() {
        #if os(iOS)
        if guideRunner != nil { GraineGuideStage.shared.letGo() }
        #endif
    }

    private func armStall() {
        stallItem?.cancel()
        stallItem = nil
        guard let due = friction.idleDueIn(now: GraineInApp.uptimeMs()) else { return }
        let item = DispatchWorkItem { [weak self] in self?.onStall() }
        stallItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(due.rounded(.up))), execute: item)
    }

    private func onStall() {
        stallItem = nil
        guard let signal = friction.onIdle(now: GraineInApp.uptimeMs()) else {
            armStall()
            return
        }
        // The app first, so a host can badge a control; then the agent, as every app event goes.
        notifyListeners { $0.onFriction(signal) }
        reportEvent(signal.name, detail: signal.detail, data: [
            "cooldown_seconds": signal.cooldownSeconds,
            "max_per_session": signal.maxPerSession,
        ])
    }

    // MARK: - The live conversation: a call, or the chat

    /**
     * SOMETHING WORTH SPEAKING UP ABOUT: the agent may speak first — "the
     * customer came from the breakfast reminder", and the agent opens with
     * its check-in. Told to whichever conversation is live: a native call
     * with this agent (`calls`, once it is connected — 0.14.5), else the
     * chat, else the in-app voice call. Paced by the agent: 20 s apart and 3
     * per conversation by default; `data` may carry `cooldown_seconds`,
     * `max_per_session`, or `quiet: true` to record it without speaking (they
     * travel at the event's own level), and anything else rides along as its
     * data. None live: dropped — queued, it would open the next
     * conversation by announcing something from this one — so open the chat
     * and wait for it to be connected first. `track` informs without
     * speaking. Any thread.
     *
     * At most `reportEventMaxBytes` (8 KB): the event — name, detail, pacing
     * keys and data — as JSON, in UTF-8. A bigger one is never sent, on any
     * conversation: `GraineListener.onError` and the log say so, with its
     * size (0.14.5). Send an id the agent can look up, not the record.
     */
    public func reportEvent(_ name: String, detail: String? = nil, data: [String: Any] = [:]) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.reportEvent(name, detail: detail, data: data) }
            return
        }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let size = ChatWire.appEventBytes(name: name, detail: detail, data: data)
        guard size <= GraineInApp.reportEventMaxBytes else {
            let message = GraineInApp.eventTooLarge(name: name, bytes: size)
            GraineLog.warning(message)
            notifyListeners { $0.onError(message) }
            return
        }
        // A native call with this agent hears it on its own channel; the chat and the bar are down meanwhile.
        if !eventTakers.isEmpty {
            let frame = ChatWire.appEventFrame(name: name, detail: detail, data: data)
            for take in Array(eventTakers.values) where take(frame) { return }
        }
        if chat.carriesConversation {
            chat.reportEvent(name, detail: detail, data: data)
            return
        }
        #if os(iOS)
        voice.reportEvent(name, detail: detail, data: data)
        #endif
    }

    /**
     * THE MOST AN APP EVENT MAY WEIGH, in bytes: 8 KB (8192) — the event that
     * `reportEvent` sends, `{name, detail, pacing keys, data}`, as JSON in UTF-8,
     * written as every Graine SDK writes it. Graine closes a conversation whose
     * frame passes 32 KB; an event over this limit is refused before it is sent.
     * New in 0.14.5.
     */
    public static let reportEventMaxBytes = ChatWire.appEventMaxBytes

    /// What an event over the limit says, to the app and the log.
    static func eventTooLarge(name: String, bytes: Int) -> String {
        "reportEvent(\"\(name.prefix(64))\") was not sent: the event is \(bytes) bytes as JSON, over the limit of "
            + "\(reportEventMaxBytes) (8 KB). Send less in its data — an id the agent can look up, not the record."
    }

    /// A component arrived from either conversation: kept until answered, and drawn by every view that shows them. Main thread.
    func componentArrived(_ frame: [String: Any]) {
        componentFrame = frame
        closedComponentFrame = nil
        notifyListeners { $0.onWidget(frame) }
    }

    /**
     * ANSWER A COMPONENT the agent drew, from a UI of your own — on the
     * conversation that is live: the chat (the structured answer, then the
     * sentence that is the customer's turn, as the web chat sends them), else
     * the call. `summary` is that sentence ("The Creta, please"): without it
     * the answer lands and the conversation does not move; `data` goes to your
     * webhook. `GraineWidgetView` and the bar answer for themselves.
     */
    public func answerComponent(widgetId: String, data: [String: Any], summary: String) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.answerComponent(widgetId: widgetId, data: data, summary: summary) }
            return
        }
        if let pending = componentFrame, GraineInApp.componentId(pending) == widgetId { componentFrame = nil }
        if chat.carriesConversation {
            chat.submitWidget(widgetId: widgetId, data: data, summary: summary)
            return
        }
        #if os(iOS)
        voice.answerWidget(widgetId: widgetId, data: data, summary: summary)
        #endif
    }

    /// A component is on its way, its content loading: the views draw their loader, and so can the app (`components.pending`). Main thread.
    func componentPending(_ hint: [String: Any]) {
        components.pendingStarted(hint)
        notifyListeners { $0.onWidgetPending(hint) }
    }

    /**
     * CLOSE A COMPONENT the agent drew without answering it, from a UI of your
     * own — what the SDK's views do when the customer closes one. The agent is
     * told, quietly, so it stops talking about options nobody can see (it does
     * not speak up because someone closed a card), and the component is kept
     * for `reopenComponent()`. Nothing for an id that is not the component the
     * agent drew last (`components.current`).
     */
    public func dismissComponent(widgetId: String) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.dismissComponent(widgetId: widgetId) }
            return
        }
        guard let frame = componentFrame, GraineInApp.componentId(frame) == widgetId else { return }
        if let widget = GraineWidget(frame: frame, baseUrl: config.baseUrl) { tellComponentDismissed(widget) }
        componentDismissed()
    }

    /// Closing is not answering — but the agent is told, quietly. Main thread.
    func tellComponentDismissed(_ widget: GraineWidget) {
        let detail: [String: Any] = [
            "tool_name": widget.id.components(separatedBy: ":").first ?? "",
            "kind": widget.kind,
            "title": JSON.string(widget.data["title"]),
            "answered": false,
        ]
        reportEvent(
            "component_dismissed",
            detail: "The customer closed the component without choosing. Do not refer to options they cannot see; offer to show it again if they want it.",
            data: ["quiet": true, "data": detail]
        )
    }

    /// The customer closed it without answering: kept for `reopenComponent()`. Main thread.
    func componentDismissed() {
        if let shown = componentFrame { closedComponentFrame = shown }
        componentFrame = nil
    }

    /// Nothing from the conversation that just ended belongs on screen. Main thread.
    func forgetComponents() {
        componentFrame = nil
        closedComponentFrame = nil
    }

    /**
     * Put back the last component the customer closed, exactly as it was —
     * the cheap path for a "show that again" control (the agent could draw it
     * again, at the cost of another tool call). False when there is none.
     */
    @discardableResult
    public func reopenComponent() -> Bool {
        guard Thread.isMainThread else {
            var reopened = false
            DispatchQueue.main.sync { reopened = self.reopenComponent() }
            return reopened
        }
        guard let closed = closedComponentFrame else { return false }
        componentArrived(closed)
        return true
    }

    static func componentId(_ frame: [String: Any]) -> String {
        JSON.nonEmpty(frame["widget_id"]) ?? JSON.string(frame["id"])
    }

    // MARK: - What the agent may do

    /**
     * Something the agent can do in your app. Declare it on the agent in the
     * dashboard too — a handler with no declaration is never offered, and a
     * declaration with no handler is refused mid-sentence.
     *
     * The handler runs on the main thread (it will usually touch UI) and must
     * answer within six seconds, or the agent is told it was not done. A
     * handler that throws answers `error` with the error's description.
     * Returns a function that unregisters it.
     */
    @discardableResult
    public func registerAction(_ name: String, handler: @escaping ActionHandler) -> () -> Void {
        register(name) { args, done in
            let result = try handler(args)
            done(result)
        }
    }

    /**
     * The same, for work that finishes later — an upload, a network call.
     * Call `done` exactly once, from any thread; later calls are ignored.
     * Anything slower than six seconds should answer at once and report the
     * outcome with `setScreen` or `track` when it finishes.
     */
    @discardableResult
    public func registerAction(_ name: String, deferred handler: @escaping DeferredActionHandler) -> () -> Void {
        register(name) { args, done in handler(args, done) }
    }

    private func register(_ name: String, run: @escaping RegisteredAction.Run) -> () -> Void {
        let token = UUID()
        stateLock.lock()
        actions[name] = RegisteredAction(token: token, run: run)
        if !actionOrder.contains(name) { actionOrder.append(name) }
        stateLock.unlock()
        // Availability is part of the screen: an action registered as a screen mounts must reach
        // the agent without waiting for the next unrelated update.
        scheduleContext()
        return { [weak self] in
            guard let self = self else { return }
            self.stateLock.lock()
            if self.actions[name]?.token == token {
                self.actions.removeValue(forKey: name)
                self.actionOrder.removeAll { $0 == name }
            }
            self.stateLock.unlock()
            self.scheduleContext()
        }
    }

    /// Which registered actions the agent can call, and which it cannot. Log this once at startup.
    public func checkActions() -> GraineActionCheck {
        stateLock.lock()
        let registered = actionOrder
        let declared = sessionValue?.declaredActions ?? []
        stateLock.unlock()
        return GraineActionCheck(
            usable: registered.filter { declared.contains($0) },
            undeclared: registered.filter { !declared.contains($0) },
            unhandled: declared.filter { !registered.contains($0) }.sorted()
        )
    }

    /**
     * Run one action for the agent, on the main thread, against the deadline.
     * Always answers — a handler that throws is `error`, a slow one is `error`
     * with a timeout message, an unknown one is `refused`. The agent is blocked
     * waiting, so silence is the one answer never given.
     *
     * A native call answers on the socket itself, so it runs the same handlers
     * inside the runtime's six seconds (`deadlineMs`), with its own words for
     * a late handler (`timeoutMessage`).
     */
    func executeAction(
        name: String,
        arguments: [String: Any],
        deadlineMs: Int = GraineProtocol.actionDeadlineMs,
        timeoutMessage: String? = nil,
        answer: @escaping (GraineActionResult) -> Void
    ) {
        onMain {
            self.notifyListeners { $0.onActionRequested(name: name) }
            self.stateLock.lock()
            let registered = self.actions[name]
            self.stateLock.unlock()

            let call = ActionCall()
            let finish: (GraineActionResult) -> Void = { [weak self] result in
                if call.done { return }
                call.done = true
                call.deadline?.cancel()
                call.deadline = nil
                self?.notifyListeners { $0.onActionCompleted(name: name, result: result) }
                answer(result)
            }
            guard let action = registered else {
                finish(.refused("This app build does not implement \"\(name)\"."))
                return
            }
            let deadline = DispatchWorkItem {
                finish(.error(timeoutMessage ?? "The app did not answer within \(GraineProtocol.actionDeadlineMs / 1000) seconds."))
            }
            call.deadline = deadline
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(deadlineMs), execute: deadline)
            DispatchQueue.main.async {
                do {
                    try action.run(arguments) { result in
                        if Thread.isMainThread {
                            finish(result)
                        } else {
                            DispatchQueue.main.async { finish(result) }
                        }
                    }
                } catch {
                    finish(.error(GraineInApp.describe(error)))
                }
            }
        }
    }

    // MARK: - The session

    /// Fetch the agent's configuration once; later callers share the answer. `done` runs on the main thread.
    func loadSession(_ done: @escaping (GraineSessionConfig?) -> Void) {
        onMain {
            if let loaded = self.session {
                done(loaded)
                return
            }
            self.sessionWaiters.append(done)
            if self.sessionLoading { return }
            self.sessionLoading = true
            let fetch = self.sessionFetch ?? self.fetchSession
            fetch { result in
                DispatchQueue.main.async { self.finishSession(result) }
            }
        }
    }

    /// Main thread. Internal so tests can deliver a session without the network.
    func finishSession(_ result: Result<GraineSessionConfig, Error>) {
        var loaded: GraineSessionConfig?
        switch result {
        case .success(let session):
            loaded = session
            sessionFailure = nil
            variables.setDashboardDefaults(session.variables.mapValues { Optional($0) })
            // Which trait names the customer — read BEFORE the session is published: a reader on any thread never
            // finds this launch's session with the trait unknown (bookingAvailable false, `not_identified` for a
            // customer who is identified). Android orders it the same way.
            let before = identity.snapshot()
            identity.setField(session.identitySettings.field)
            letGoOfWhatTheKeptSettingsAsked(session)
            variables.setIdentityField(session.identitySettings.field)
            stateLock.lock()
            sessionValue = session
            stateLock.unlock()
            sessionPublished?()
            sessionCache.save(session)
            // The identity the app gave is read now, and anyone it replaced signed out.
            warnIfTraitsLackField()
            if identity.snapshot() != before {
                // A chat connected before the customer could be read (on the kept session) is theirs from now on.
                if chatMade { chat.identityChanged(from: before.value, to: identity.snapshot().value) }
                for watch in Array(identityWatchers.values) { watch() }
            }
            sendSignOuts()
            // Now the trait is known: who left since this agent last signed someone in, and a sign-out still owed from an
            // earlier launch, go first.
            settleSignIn()
            sendOwedSignOut()
            // What the agent checks of this app and its users: the app proves itself now, in the background, when it must.
            security.sessionArrived(session.security)
            // The design first, so `theme` is already right when onSessionReady is heard.
            repickTheme()
            #if os(iOS)
            // Its typefaces start on their way now, so the bar is set in them by the time anyone taps it.
            if let design = session.design { loadFonts(for: design) }
            #endif
            // The dashboard's friction rules, under the app's own.
            friction.configure(Friction.resolve([session.friction, appFriction?.json]))
            armStall()
            // The guide's actions are registered before anyone hears the session — and before the declared ones are checked.
            applyGuide(session)
            notifyListeners { $0.onSessionReady(session) }
            // The first tap's credential, prepared now that who the customer is can be read (warmCalls).
            warmCalls()
            // The dashboard turned this agent's calls off WebRTC: a call prepared for it is let go.
            if rtcGrantRequest(callId: nil, session: session) == nil { releasePreparedCall() }
            let check = checkActions()
            if !check.unhandled.isEmpty {
                GraineLog.warning("The agent declares actions this build does not implement: \(check.unhandled). They will be refused mid-sentence.")
            }
        case .failure(let error):
            let message = GraineInApp.describe(error)
            // What a request that needed the session hands on — before anyone waiting hears it.
            sessionFailure = (error as? GraineServiceError) ?? GraineServiceError(code: .unknown("session"), message: message)
            GraineLog.error(message)
            notifyListeners { $0.onError(message) }
        }
        sessionLoading = false
        let waiting = sessionWaiters
        sessionWaiters = []
        for waiter in waiting { waiter(loaded) }
    }

    /// The session, or — when it cannot be loaded (a push woke the app before the network came up) — the last one kept, standing in. Main thread.
    func loadSessionOrCached(_ done: @escaping (GraineSessionConfig?) -> Void) {
        loadSession { [weak self] session in
            done(session ?? self?.sessionStandingIn())
        }
    }

    /**
     * THE SETTINGS A CONVERSATION STARTS ON WHEN IT CANNOT WAIT for this
     * launch's: this launch's when they are here, else the ones kept from an
     * earlier launch — nil with neither. The kept ones stand in for all that a
     * conversation takes from its settings, not only where the agent is: the
     * trait that names the customer (with it their memory choice and their
     * identity token), the identifier kept out of the variables, the agent's
     * default variables, and what the agent checks. Without that, a call
     * answered as a push woke the app, or placed before the settings came, was
     * nobody's: no memory, and "no user ID" in Call History. This launch's
     * settings replace all of it as they arrive (`finishSession`). Main thread.
     */
    func sessionStandingIn() -> GraineSessionConfig? {
        if let session = session { return session }
        guard let kept = sessionCache.load() else { return nil }
        usedKept = kept
        identity.standIn(field: kept.identitySettings.field)
        variables.setIdentityField(kept.identitySettings.field)
        variables.setDashboardDefaults(kept.variables.mapValues { Optional($0) })
        security.sessionCached(kept.security)
        return kept
    }

    /// The session as it is, or the last one kept: for drawing before the network answers (a cold start's call screen).
    var sessionOrCached: GraineSessionConfig? {
        session ?? sessionCache.load()
    }

    /// The session, waited for.
    func sessionNow() async -> GraineSessionConfig? {
        await withCheckedContinuation { continuation in
            loadSession { continuation.resume(returning: $0) }
        }
    }

    /**
     * THIS launch's session, waited for — it names the trait that identifies
     * the customer, so who the customer is is known only then. When it could
     * not be loaded, its own refusal is thrown (`unavailable`, `network`,
     * `invalidKey`, `originRefused`, with the server's sentence), never
     * "nobody is identified": the app may well have identified someone. The
     * next call loads it again.
     */
    func sessionForCustomer() async throws -> GraineSessionConfig {
        try await withCheckedThrowingContinuation { continuation in
            loadSession { [weak self] session in
                if let session = session { return continuation.resume(returning: session) }
                continuation.resume(throwing: self?.sessionRefusal() ?? GraineInApp.unloadedSession)
            }
        }
    }

    /**
     * WHO A REQUEST IS FOR, once this launch's session is here (as
     * `sessionForCustomer()` waits for it): the customer as the request finds
     * them, one snapshot, so what it sends is never read again. A request
     * belongs to whoever was identified when it was made — when the app
     * identified someone else while the session was on its way (a sign-out,
     * another customer on the same phone), nothing is asked for them:
     * `identityRequired`, never an answer about the next customer, a booking
     * in their name, or their memories forgotten.
     */
    func customerAfterSession() async throws -> IdentityState.Snapshot {
        let asked = identity.currentTraits
        return try await withCheckedThrowingContinuation { continuation in
            loadSession { [weak self] session in
                guard let self = self else { return continuation.resume(throwing: GraineInApp.unloadedSession) }
                guard session != nil else { return continuation.resume(throwing: self.sessionRefusal()) }
                let now = self.identity.snapshot()
                if let wanted = self.identity.value(of: asked), !self.identity.sameCustomer(wanted, now.value) {
                    let message = now.value == nil ? self.identity.missingIdentityMessage : GraineInApp.someoneElseIdentified
                    return continuation.resume(throwing: GraineServiceError(code: .identityRequired, message: message))
                }
                continuation.resume(returning: now)
            }
        }
    }

    /// `identityRequired`'s sentence for a request whose customer was replaced while the session loaded.
    static let someoneElseIdentified = "Someone else was identified while the agent's settings were loading, so nothing was asked "
        + "for the customer identified before. Ask again for the customer identified now."

    /// Why this launch's session is not here: its last load's own refusal. Main thread.
    func sessionRefusal() -> GraineServiceError {
        sessionFailure ?? GraineInApp.unloadedSession
    }

    private static let unloadedSession = GraineServiceError(code: .unavailable, message: "The agent's settings could not be loaded. Try again in a moment.")

    /// One line for the developer when identify() was given traits without the trait this agent identifies customers by.
    private func warnIfTraitsLackField() {
        guard identity.traitsLackField else { return }
        GraineLog.warning((name == GraineAgentRegistry.defaultName ? "" : "Agent \"\(name)\": ") + identity.missingIdentityMessage)
    }

    // MARK: - The calls' first credential, ahead of the tap

    /**
     * A GRANT FOR THE NEXT TAP, FETCHED BEFORE IT. With the WebRTC module in
     * the app, a call takes its credential straight from the telephony
     * gateway, with a grant the web route signed: 0.2 s rather than 1.3 from
     * India, measured on production. A grant names exactly one call — its id
     * becomes the conversation's `graine_call_id`, Call History's link — so
     * the one kept ready is asked for the NEXT call the customer places, its
     * id chosen ahead (`nextCallId` hands it to that call). The module is
     * asked to prepare it when the session arrives (the first moment who the
     * customer is can be read), when the customer or their memory choice
     * changes, and when the app comes back to the foreground; after each call
     * it fetches the one for the call after. It asks the web route only when
     * it holds no usable grant for this customer, or the one it holds is half
     * spent or within 30 s of lapsing — a big app coming back to the
     * foreground sends nothing. The gateway is asked whether it takes grants
     * when one arrives, and again after any ten-minute rest.
     *
     * Every way in arrives here: `GraineInApp.configure` and `identify` from
     * Swift, and the Objective-C facade Kotlin Multiplatform and Objective-C
     * apps drive (`configureWithBaseUrl:…` is `configure`; `identify:`,
     * `identifyJSON:` and `setMemory:` are `identify` and `setMemory`; the
     * calls' `startCall…` is `startCall`, which takes `nextCallId`).
     *
     * Not while the customer's identity token is on its way (0.14.7): with
     * someone identified, no token held, a refresher set and an agent that
     * verifies users (`AppVerification.missingTokenDue`), the grant waits for
     * the token (`holdGrantForToken`) rather than go without it.
     *
     * In the background — never the microphone, never waited on, never a
     * failure: a call without a grant mints the old way. Main thread.
     */
    func warmCalls() {
        guard session != nil else { return warmOnKeptSettings() }
        // An agent that requires a verified app refuses the grant without a pass: asked once the proof brings one (onProven).
        guard !security.awaitingRequiredProof() else { return }
        guard let (module, request) = rtcGrantRequest(callId: nil, session: session) else { return }
        if security.missingTokenDue() {
            holdGrantForToken()
        } else {
            grantHold = nil
            module.warmUp(request, log: rtcLog)
        }
        // A call ringing now was asked for under whoever the customer was when it arrived — nobody, perhaps, in an
        // app its push woke before the session said: asked for again under who they are now (asks nothing if unchanged).
        // A ring never waits for a token, so neither does its grant.
        if let ringing = ringingCallId(self) { warmCalls(ringing: ringing, session: session) }
    }

    /**
     * RIGHT AFTER THE APP OPENS, the next call's grant is asked for on the
     * settings kept from an earlier launch, the moment the app says who the
     * customer is: this launch's take a second or two, and a call tapped in
     * them went the long way round for its credential. Only where the kept
     * ones can vouch for what a grant carries: they name the trait that names
     * the customer, and the agent asks no proof of the app or of its users — a
     * request without it would be refused, or signed under the wrong verdict,
     * and this launch's settings bring it. Those keep this grant while they
     * say the same (`letGoOfWhatTheKeptSettingsAsked`). Nothing before the
     * app's identify(). Main thread.
     */
    private func warmOnKeptSettings() {
        guard identifiedHere, let kept = sessionCache.load(), !kept.security.proves, kept.security.userVerify == .off,
              let (module, request) = rtcGrantRequest(callId: nil, session: kept, ahead: kept.identitySettings.field) else { return }
        usedKept = kept
        module.warmUp(request, log: rtcLog)
    }

    /**
     * This launch's settings are here: what was asked for on the kept ones
     * stands while they name the customer by the same trait and ask for no
     * proof those did not. Else its grants go — whatever the old trait read,
     * even the same text — and `warmCalls` asks again. Main thread.
     */
    private func letGoOfWhatTheKeptSettingsAsked(_ now: GraineSessionConfig) {
        guard let kept = usedKept else { return }
        usedKept = nil
        let stands = kept.identitySettings.field == now.identitySettings.field
            && (kept.security.proves || !now.security.proves)
            && (kept.security.userVerify != .off || now.security.userVerify == .off)
        guard !stands, let (module, request) = rtcGrantRequest(callId: nil, session: kept) else { return }
        module.forgetPrepared(request)
    }

    /**
     * THE NEXT CALL'S GRANT WAITS FOR THE TOKEN THE APP IS STILL FETCHING. A
     * grant asked for with the customer and without their identity token is
     * one the agent's Security log notes as an anonymous request — and the
     * token makes it stale moments later. So nothing is sent yet: the app's
     * refresher is asked, or the refresh on its way joined — never a second at
     * once, its 30 s per customer kept — and nobody waits on it
     * (`AppVerification.askForMissingToken`). The token it brings asks for the
     * grant with it (`identityProofChanged` → `warmCalls`); a refresh that
     * ends without one, or ten seconds going by, asks for it as it is, so the
     * first tap stays fast. Asked again meanwhile for the same customer (the
     * foreground, their memory choice): the ask on its way answers that too.
     * Main thread.
     */
    private func holdGrantForToken() {
        let customer = identity.snapshot().value
        if let held = grantHold, held.customer == customer { return }
        let mark = UUID()
        grantHold = (customer, mark)
        security.askForMissingToken { [weak self] brought in
            // Later on the main thread, never inside what ended it: an identify that let the ask go has run its course by then.
            DispatchQueue.main.async {
                guard let self = self, self.grantHold?.mark == mark else { return }
                self.grantHold = nil
                // The token came: identityProofChanged has asked for the grant with it. Someone else, or nobody, since: that change did.
                guard !brought, self.identity.snapshot().value == customer, self.identity.currentToken() == nil else { return }
                self.warmNextCall()
            }
        }
    }

    /// The next call's grant, asked for with what is held now: the ask for the token ended without one. Main thread.
    private func warmNextCall() {
        guard !security.awaitingRequiredProof(), let (module, request) = rtcGrantRequest(callId: nil, session: session) else { return }
        module.warmUp(request, log: rtcLog)
    }

    // MARK: - A call prepared before the tap

    /**
     * THE TAP COSTS ONLY THE DIAL. Measured on production through the KMP
     * demo, tap to the agent's voice took 2.1–3.9 s: the mint 0.19–0.98 s, the
     * registration 0.93–1.92 s, the INVITE to its answer 0.15 s, the answer to
     * the voice 0.65 s. When the app asks (`GraineCalls.prepareCall`, from a
     * screen that offers a call), the next outgoing call is made ready here
     * ahead of the tap — minted (at the gateway with the warm grant, which
     * hands it its id), its candidates gathered, its socket registered — so
     * the tap costs the INVITE onward, about a second. Nothing is dialled, no
     * conversation starts and nothing is billed until the tap.
     *
     * A prepared call carries who is calling, everything the mint does — the
     * customer, the install, the memory choice, the time zone — with the
     * reason and the variables. The tap dials it only when the call it places
     * would mint exactly the same, byte for byte; anything else is let go and
     * prepared at the tap, as before. It is let go, sending nothing more, when
     * the app goes to the background, who is calling changes (identify, sign
     * out, the memory choice, the time zone), four minutes pass, calls go off
     * WebRTC, a call rings, or its socket or registration drops.
     *
     * Asked for while the customer's identity token is on its way, it is
     * prepared once the token comes, with it — or once the refresher's answer,
     * or ten seconds, says it will not (`holdPreparationForToken`): prepared
     * without it, the call the customer places then would not be this one.
     */
    private struct PreparedCall {
        let callId: String
        /// What it was minted with: its mint body for an empty session id, without what renews on its own (RtcMintBody.stable).
        let mint: Data
        /// Who was calling when it was prepared, field by field.
        let identity: IdentityWire.Fields
        let leg: GraineRtcCall
        /// When it was prepared, on the uptime clock.
        let at: Double
        let token: UUID
    }

    /// Older than this, a prepared call is let go: what it holds ages (the credential, the registration).
    static let preparedCallLife: TimeInterval = 240

    /// A new id for a call this app places: `call_` and a lowercase UUID, the same shape on every platform.
    static func newCallId() -> String {
        "call_" + UUID().uuidString.lowercased()
    }

    /**
     * Get this agent's next outgoing call ready (`GraineCalls.prepareCall`):
     * cheap to ask on every screen. A prepared call younger than four minutes
     * that would mint exactly what this one would is kept, and nothing is
     * sent; otherwise it is let go and the call prepared afresh — once the
     * customer's identity token, when one is on its way, has come or will not
     * (`tokenAsked`: that is settled). Nothing while a call rings or is live;
     * without the WebRTC module, on the WebSocket or before the session,
     * nothing — and a call prepared earlier is let go. Main thread.
     */
    func prepareNextCall(reason: String?, own: [String: String], tokenAsked: Bool = false) {
        guard !callInProgress(self) else { return }
        guard let session = session, let (module, _) = rtcGrantRequest(callId: nil, session: session) else {
            return releasePreparedCall()
        }
        let now = uptime()
        preparedLock.lock()
        let held = preparedCall
        preparedLock.unlock()
        if let held = held, now - held.at < Self.preparedCallLife,
           RtcMintBody.stable(outgoingMint(reason: reason, own: own, callId: held.callId)) == held.mint {
            return
        }
        releasePreparedCall()
        if !tokenAsked, holdPreparationForToken(reason: reason, own: own) { return }
        // The warm grant's id, when there is one: the prepared call then mints at the gateway.
        let id = nextCallId() ?? Self.newCallId()
        let identity = identityFields(callId: id)
        let request = outgoingRtcRequest(reason: reason, own: own, identity: identity, session: session)
        let leg = module.makeCall(request)
        let token = UUID()
        preparedLock.lock()
        preparedCall = PreparedCall(callId: id, mint: RtcMintBody.stable(request.mintBody("")), identity: identity, leg: leg, at: now, token: token)
        preparedLock.unlock()
        leg.onPrepared = { [weak self] state in self?.preparedCallReported(state, token: token) }
        leg.prepare()
        afterDelay(Self.preparedCallLife) { [weak self] in self?.releasePreparedCall(token: token) }
    }

    /// A call `prepareCall` asked for while the customer's identity token was on its way: what to prepare, and for whom.
    private struct PreparationHold {
        var reason: String?
        var own: [String: String]
        /// Who was calling when it was asked for, field by field.
        let identity: IdentityWire.Fields
        let mark: UUID
    }

    /**
     * A CALL PREPARED AHEAD OF THE TAP WAITS FOR THE TOKEN TOO, as the next
     * call's grant does (`holdGrantForToken`): with the customer's identity
     * token on its way (`AppVerification.missingTokenDue`), nothing is
     * prepared yet — the app's refresher is asked, or the refresh on its way
     * joined, without anyone waiting — and the call is prepared once that ask
     * ends: with the token it brought, or as it is when it brought none or
     * ten seconds went by. True when it is held. Asked again meanwhile for the
     * same caller: the ask on its way prepares what was asked for last. In
     * the background by then, or another caller (any field the mint carries):
     * nothing is prepared — the app asks again when its screen shows. Main
     * thread.
     */
    private func holdPreparationForToken(reason: String?, own: [String: String]) -> Bool {
        guard security.missingTokenDue() else {
            preparationHold = nil
            return false
        }
        let identity = identityFields(callId: nil)
        if var held = preparationHold, held.identity == identity {
            held.reason = reason
            held.own = own
            preparationHold = held
            return true
        }
        let mark = UUID()
        preparationHold = PreparationHold(reason: reason, own: own, identity: identity, mark: mark)
        security.askForMissingToken { [weak self] _ in
            // Later on the main thread, never inside what ended it: an identify that let the ask go has run its course by then.
            DispatchQueue.main.async {
                guard let self = self, let held = self.preparationHold, held.mark == mark else { return }
                self.preparationHold = nil
                guard self.foreground, self.identityFields(callId: nil) == held.identity else { return }
                self.prepareNextCall(reason: held.reason, own: held.own, tokenAsked: true)
            }
        }
        return true
    }

    /**
     * The id of the call being placed, when it is the prepared one: younger
     * than four minutes, still able to carry a call, and minting exactly what
     * this call mints — the agent, who is calling (every field), the reason,
     * the variables. Otherwise nil, and the prepared call is let go: the call
     * is prepared at the tap, as before. Main thread.
     */
    func preparedCallId(reason: String?, own: [String: String]) -> String? {
        preparedLock.lock()
        let held = preparedCall
        preparedLock.unlock()
        guard let call = held else { return nil }
        if uptime() - call.at < Self.preparedCallLife, RtcMintBody.stable(outgoingMint(reason: reason, own: own, callId: call.callId)) == call.mint {
            return call.callId
        }
        releasePreparedCall(token: call.token)
        return nil
    }

    /// The prepared leg, for the call dialling it now (its id, minting exactly `mint`): from here it is that call's. Else nil. Any thread.
    func takePreparedCall(id: String?, mint: Data) -> GraineRtcCall? {
        preparedLock.lock()
        guard let call = preparedCall, let id = id, call.callId == id else {
            preparedLock.unlock()
            return nil
        }
        preparedCall = nil
        preparedLock.unlock()
        call.leg.onPrepared = nil
        let age = uptime() - call.at
        guard call.mint == RtcMintBody.stable(mint), age < Self.preparedCallLife else {
            call.leg.hangUp()
            return nil
        }
        if config.debug { GraineLog.trace("webrtc dial: prepared \(Int(age))s ago") }
        return call.leg
    }

    /// Let the prepared call go — the one `token` names, or whichever is held — sending nothing more: nothing was ever dialled. Any thread.
    func releasePreparedCall(token: UUID? = nil) {
        preparedLock.lock()
        guard let call = preparedCall, token == nil || call.token == token else {
            preparedLock.unlock()
            return
        }
        preparedCall = nil
        preparedLock.unlock()
        call.leg.onPrepared = nil
        call.leg.hangUp()
    }

    /// Who is calling changed in any field the mint carries (the customer, the install, the memory choice, the time zone): a call prepared for who it was is let go.
    private func releasePreparedCallForAnotherCaller() {
        preparedLock.lock()
        let held = preparedCall
        preparedLock.unlock()
        guard let call = held, identityFields(callId: call.callId) != call.identity else { return }
        releasePreparedCall(token: call.token)
    }

    private func preparedCallReported(_ state: GraineRtcPreparedState, token: UUID) {
        switch state {
        case let .ready(milliseconds, direct):
            if config.debug { GraineLog.trace("webrtc prepared: \(milliseconds) ms (\(direct ? "direct" : "web"))") }
        case .lost:
            // Its socket or registration dropped, or its mint was refused: let go without a word; the tap prepares afresh.
            releasePreparedCall(token: token)
        }
    }

    /// What an outgoing call carries besides who is calling (GraineCalls' rule): who called, the reason, the call's own variables, then the app's.
    private func outgoingVariables(reason: String?, own: [String: String]) -> (all: [(String, String)], call: [(String, String)]) {
        (CallEngine.variables(sdk: currentVariables(), whoCalled: "customer", reason: reason, own: own),
         CallEngine.variables(sdk: [:], whoCalled: "customer", reason: reason, own: own))
    }

    /// The mint body (for an empty session id) of an outgoing call with this id, as GraineCalls would place it now.
    func outgoingMint(reason: String?, own: [String: String], callId: String) -> Data {
        let variables = outgoingVariables(reason: reason, own: own)
        return RtcMintBody.json(publishableKey: config.publishableKey, sessionId: "", callVariables: variables.call, variables: variables.all,
                                identity: identityFields(callId: callId), credentials: security)
    }

    private func outgoingRtcRequest(reason: String?, own: [String: String], identity: IdentityWire.Fields, session: GraineSessionConfig) -> GraineRtcRequest {
        let variables = outgoingVariables(reason: reason, own: own)
        let setup = CallEngine.Setup(
            publishableKey: config.publishableKey,
            baseUrl: config.baseUrl,
            variables: variables.all,
            contextFrame: { nil },
            session: { $0(session) },
            runAction: { _, _, answer in answer(.refused("")) },
            callVariables: variables.call,
            identity: identity,
            security: security,
            tokens: clientTokens
        )
        return CallConversation.rtcRequest(setup: setup, session: session, debug: config.debug)
    }

    /// GraineCalls' call is ringing or live (whichever agent's). Main thread.
    static func callLive(for agent: GraineInApp) -> Bool {
        #if os(iOS)
        return GraineCalls.existing?.state.isLive ?? false
        #else
        return false
        #endif
    }

    /// GraineCalls' call while it rings for this agent. Main thread.
    static func callRinging(for agent: GraineInApp) -> String? {
        #if os(iOS)
        guard let calls = GraineCalls.existing, calls.state == .ringing, calls.callAgent === agent else { return nil }
        return calls.callId
        #else
        return nil
        #endif
    }

    /**
     * A call Graine (or the app's server) rang: a grant for exactly its id,
     * asked for while it rings — and again, by `warmCalls`, when who the
     * customer is changes while it rings — so that a mint made for it once it
     * is answered (the leg made again for the new customer, a redial) goes to
     * the gateway. Not ready by then, and that mint takes the web route, as
     * before. `session`: the one the ring was prepared with (perhaps the kept
     * one, on a cold start). Main thread.
     */
    func warmCalls(ringing callId: String, session: GraineSessionConfig?) {
        guard let (module, request) = rtcGrantRequest(callId: callId, session: session ?? self.session) else { return }
        module.warmUp(request, log: rtcLog)
    }

    /**
     * The id the call about to be placed with this agent carries: the one its
     * warm grant was asked for, while that grant is usable — so the call
     * mints at the gateway and names itself exactly as a web-route mint
     * would. Before this launch's settings are here, the ones kept on the
     * device say who the customer is from now, as they do for the call itself
     * (`sessionStandingIn`). Nil: the call takes an id of its own. Main thread.
     */
    func nextCallId() -> String? {
        guard let (module, request) = rtcGrantRequest(callId: nil, session: sessionStandingIn()) else { return nil }
        return module.nextCallId(request)
    }

    /**
     * The WebRTC module and what a grant is asked for with — the key and who
     * the customer is, and `callId` when the grant is for a call that rang —
     * or nil where a call would not try WebRTC: the module missing or unable
     * to run, no session yet, the dashboard's switch on the WebSocket, the app
     * asking for it. `ahead`: asked for before this launch's settings, the
     * customer read by the trait the kept ones name (`identityFields`).
     */
    private func rtcGrantRequest(callId: String?, session: GraineSessionConfig?, ahead: String? = nil) -> (GraineRtcModule, GraineRtcRequest)? {
        guard let module = rtcModule(), module.isSupported, let session = session,
              !(session.webcallAgentId.isEmpty && session.agentId.isEmpty) else { return nil }
        var requested = GraineCallTransport.auto
        #if os(iOS)
        if let calls = GraineCalls.existing { requested = calls.config.callTransport }
        #endif
        guard CallTransportChoice.decide(requested: requested, dashboard: session.calls?.audioTransport, rtcAvailable: true) == .webrtc else { return nil }
        let key = config.publishableKey
        let identity = identityFields(callId: callId, ahead: ahead)
        let security = self.security
        var request = GraineRtcRequest(
            baseUrl: config.baseUrl,
            // A grant needs no control channel; empty when an install's session named no host.
            controlHost: CallConversation.controlHost(session, baseUrl: config.baseUrl) ?? "",
            mintBody: { sessionId in
                RtcMintBody.json(publishableKey: key, sessionId: sessionId, callVariables: [], variables: [], identity: identity,
                                 credentials: security)
            },
            sdkVersion: GraineVersion.name,
            debug: config.debug,
            // A grant request to the web route carries the agent's server token (CLIENT-TOKENS.md §2.2).
            clientTokens: GraineRtcTokens(clientTokens)
        )
        // A grant's renewal hears what the call session says of the app and the user, as a mint does.
        request.mintAnswered = { status, data in
            security.heard(status: status, body: JSON.object(from: data), identityValue: identity.value)
        }
        return (module, request)
    }

    /// The module's warm-up lines, to the debug log when the app runs with debug on.
    private var rtcLog: ((String) -> Void)? {
        config.debug ? { GraineLog.trace("rtc: " + $0) } : nil
    }

    // MARK: - The device, for the calls Graine rings

    /**
     * Tell Graine this device's VoIP token from every agent whose workspace
     * rings the app — each with its own key, so every one of them can ring
     * this device. The token is the device's; the registration is each
     * agent's. Main thread.
     */
    func registerDeviceEverywhere(token: String, appId: String, apnsEnvironment: String, now: Date = Date()) {
        for agent in peers {
            agent.registerDevice(token: token, appId: appId, apnsEnvironment: apnsEnvironment, now: now)
        }
    }

    /**
     * This agent's registration (`/api/embed/devices`), when its session says
     * Graine rings this app and one is due (DeviceRegistration): a new token, a
     * new customer, time zone or version, or a day since the last — or, with
     * `force`, now (the same registration again, with the identity token it
     * lacked). An identity token the app has not given yet is waited for
     * first, in the background (`AppVerification.awaitMissingToken`).
     */
    func registerDevice(token: String, appId: String, apnsEnvironment: String, now: Date = Date(), force: Bool = false) {
        lastRegistration = (token, appId, apnsEnvironment)
        // A sign-out on its way goes first: landing after this registration, a whole-install one would unlink the customer
        // it registers. It is made once that is answered (signOutAnswered).
        guard !signingOut else {
            registrationWaiting = true
            return
        }
        guard let calls = sessionOrCached?.calls, calls.ringsThisPlatform else { return }
        let f = identityFields(callId: nil)
        let appVersion = config.appVersion ?? (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""
        let fingerprint = DeviceRegistration.fingerprint(token: token, fields: [
            ("install", f.installId ?? ""), ("app", appId), ("env", apnsEnvironment), ("tz", f.timezone),
            ("version", appVersion), ("sdk", GraineVersion.name), ("identity", f.value ?? ""),
        ])
        let agentName = name
        let store = defaults
        let made = registrationsNow
        guard force || DeviceRegistration.due(last: DeviceRegistration.load(store, agent: agentName), fingerprint: fingerprint, now: now) else { return }
        var fields: [(String, WireJSON)] = [
            ("installId", .string(f.installId ?? installId)),
            ("platform", .string("ios")),
            ("appId", .string(appId)),
            ("token", .string(token)),
            ("tokenKind", .string("voip")),
            ("apnsEnvironment", .string(apnsEnvironment)),
            ("timezone", .string(f.timezone)),
            ("appVersion", .string(appVersion)),
            ("sdkVersion", .string(GraineVersion.name)),
        ]
        if let value = f.value { fields.append(("identity", IdentityWire.who(value, keptField: f.keptField))) }
        // An agent that verifies users takes a registration without the customer's identity token as anonymous — and
        // unlinks their rings from this phone: one the app has not given yet is asked for first (10 s at most, unseen).
        security.awaitMissingToken { [weak self] in
            guard let self = self else { return }
            // Someone else meanwhile, or nobody, or a sign-out sent since: their own registration follows it; this one is not sent.
            guard self.identity.snapshot().value == f.value, self.registrationsNow == made else { return }
            // Sent without a token for this customer: sent again, once, when one arrives for them (registerAgainWithToken).
            self.noteRegistration(customer: f.value, pushToken: token, appId: appId, apnsEnvironment: apnsEnvironment)
            self.requests.post("/api/embed/devices", fields) { [weak self] result in
                // Signed out since: the link it made has gone, and whoever is signed in now registers for themselves.
                if let self = self, self.registrationsNow != made { return }
                switch result {
                case .success(let body):
                    DeviceRegistration(fingerprint: fingerprint, at: now).save(store, agent: agentName)
                    // `{ok, trusted?, reason?}`: registered either way, but an untrusted device is not rung for the customer.
                    if JSON.unwrap(body["trusted"]).flatMap({ JSON.bool($0) }) == false {
                        GraineLog.warning("This device is registered for calls but not linked to the signed-in customer (\(JSON.nonEmpty(body["reason"]) ?? "untrusted")).")
                    }
                case .failure(let error):
                    GraineLog.warning("This device could not be registered for calls: \(error.message)")
                }
            }
        }
    }

    /// A registration that named a customer and carried no identity token for them: what to send again once one arrives.
    private struct TokenlessRegistration {
        let customer: String
        let pushToken: String
        let appId: String
        let apnsEnvironment: String
    }

    /// This agent's last registration, when it went without the customer's identity token. Under `registrationLock`.
    private var tokenlessRegistration: TokenlessRegistration?
    /// Moves on with every sign-out of this install: what a registration sent before one is answered after it is not kept. Under `registrationLock`.
    private var registrations = 0
    private let registrationLock = NSLock()

    private var registrationsNow: Int {
        registrationLock.lock()
        defer { registrationLock.unlock() }
        return registrations
    }

    /// What the registration about to go says of the customer: named without their token, it is kept to be sent again; anything else clears it.
    private func noteRegistration(customer value: String?, pushToken: String, appId: String, apnsEnvironment: String) {
        let lacking = value.flatMap { identity.proof(for: $0).token == nil ? $0 : nil }
        registrationLock.lock()
        tokenlessRegistration = lacking.map {
            TokenlessRegistration(customer: $0, pushToken: pushToken, appId: appId, apnsEnvironment: apnsEnvironment)
        }
        registrationLock.unlock()
    }

    /**
     * The identity token changed — given with `identify`, by `setIdentityToken`
     * or by the refresher. When this agent's last registration named this same
     * customer without a token (an agent that verifies users took it as
     * anonymous, unlinking their rings from this phone), it is sent again now,
     * once, with the token. Another customer since, or nobody: nothing is ever
     * sent for the last one.
     */
    private func registerAgainWithToken() {
        registrationLock.lock()
        guard let last = tokenlessRegistration else {
            registrationLock.unlock()
            return
        }
        guard identity.snapshot().value == last.customer else {
            tokenlessRegistration = nil
            registrationLock.unlock()
            return
        }
        guard identity.proof(for: last.customer).token != nil else {
            registrationLock.unlock()
            return
        }
        tokenlessRegistration = nil
        registrationLock.unlock()
        registerDevice(token: last.pushToken, appId: last.appId, apnsEnvironment: last.apnsEnvironment, force: true)
    }

    // MARK: - Calls the agent will make (contract §4.2)

    /// The rules for booking calls, from the session (the last one kept before it loads): `scheduleCall` checks them first.
    public var schedulingRules: GraineSchedulingRules {
        sessionOrCached?.schedulingRules ?? GraineSchedulingRules()
    }

    /**
     * Whether this agent can be booked from the app now — what the SDK's own
     * "Book a call" follows, and what an app's own button should: Graine rings
     * this iPhone (`calls.hosted`, and `calls.platforms` empty or naming iOS),
     * the agent lets customers book, and the customer is identified with the
     * trait the agent's Identity setting names (otherwise a booking is refused
     * with `identityRequired`). Each agent answers for itself.
     *
     * False until this launch's session has arrived when a customer is
     * identified, since it names the trait that identifies them — so do not
     * read it once at launch: read it again in `onSessionReady` and after
     * `identify`.
     */
    public var bookingAvailable: Bool {
        Booking.available(calls: sessionOrCached?.calls, identified: identifiedNow() == true)
    }

    /// Why the booking sheet cannot book now, as its line; nil when it can. Never "sign in" while the session that says so is still to come.
    var bookingBlocked: String? {
        let who = identifiedNow()
        return Booking.blocked(calls: sessionOrCached?.calls, identified: who == true, identityKnown: who != nil)
    }

    /**
     * Whether the customer is identified with the trait the agent's Identity
     * setting names: nil while that cannot be told yet — identify() was given
     * someone, and this launch's session, which names the trait, has not
     * arrived (the one kept on the device does not say).
     */
    private func identifiedNow() -> Bool? {
        if session != nil { return identity.snapshot().value != nil }
        return identity.hasTraits ? nil : false
    }

    /**
     * Why this agent cannot be booked from the app now, as a code — nil while
     * `bookingAvailable` is true. First match wins: `not_loaded` (the agent's
     * configuration has not loaded yet: a first launch, before the session
     * arrives), `rings_not_set_up` (Graine does not ring this app's iPhones —
     * the workspace has no push credentials for this app's bundle ID, or iOS is
     * not among the platforms it rings), `scheduling_off` (the agent does not let
     * customers book calls), `not_identified` (the customer is not identified with the
     * trait the agent's Identity setting names). `not_loaded` is "not yet",
     * never a final answer — it also covers a customer identified before this
     * launch's session arrived, since the session names the trait — so read it
     * again in `onSessionReady` and after `identify`, rather than once at launch.
     */
    public var bookingUnavailableReason: String? {
        let session = sessionOrCached
        let who = identifiedNow()
        return Booking.unavailableReason(calls: session?.calls, loaded: session != nil, identified: who == true, identityKnown: who != nil)
    }

    /**
     * The times the SDK's booking sheet would offer on the day holding `day`,
     * oldest first — for a picker of your own: every 5 minutes, from the
     * earliest the rules allow (`minLeadMinutes` from `now`, on the next
     * 5-minute mark) to the latest (`maxDaysAhead` days from `now`), the day
     * counted in `calendar`'s time zone (the device's) — and, when the agent
     * has a calling window (`schedulingRules.callingWindow`), only the times
     * inside it: its days, from its start up to, not including, its end, on
     * the device's clock. Empty for a day the sheet does not offer: before
     * today, beyond `maxDaysAhead`, a day the window leaves out, or today once
     * its last time has passed. Graine checks the window again when the call
     * is booked (`outsideWindow`); whether the customer can book at all is
     * `bookingAvailable`.
     */
    public func bookingSlots(day: Date, now: Date = Date(), calendar: Calendar = .current) -> [Date] {
        Booking.slots(schedulingRules, day: day, now: now, calendar: calendar)
    }

    /**
     * Ask the agent to call this customer at `date` — Graine rings this device
     * then, as a call on the system's call screen. `reason` (120 characters) is
     * what the agent is told the call is for; it never appears in the push.
     * Returns the booked call (status `scheduled`).
     *
     * Checked here first, before anything is sent (`schedulingRules`):
     * `schedulingOff` when the agent does not let customers book, `tooSoon`
     * before `earliest(now:)`, `tooFar` after `latest(now:)`. Then the server's:
     * `outsideWindow` (the agent's calling hours, in this device's time zone),
     * `tooManyPending`, `identityRequired`, `rateLimited` (`retryAfterSeconds`).
     * It waits for the agent's settings first; `identityRequired` too when
     * someone else was identified while they loaded — a call is never booked
     * for a customer who did not ask for it.
     */
    public func scheduleCall(at date: Date, reason: String? = nil) async throws -> GraineScheduledCall {
        // A session that could not be loaded is its own refusal, never `schedulingOff`; a customer replaced while it
        // loaded is never booked a call they did not ask for.
        let customer = try await customerAfterSession()
        try GraineInApp.check(date, against: schedulingRules, now: Date())
        var fields: [(String, WireJSON)] = [("installId", .string(installId))]
        if let value = customer.value { fields.append(("identity", .object([("value", .string(value))]))) }
        fields.append(("at", .string(Scheduling.isoTime(date))))
        if let why = Scheduling.clippedReason(reason) { fields.append(("reason", .string(why))) }
        fields.append(("timezone", .string(deviceTimezone())))
        // What the app has set (setVariables, GraineConfig.variables) goes with the booking: the ring may wake the app
        // before it has set anything again, and the agent still greets the person with them. The first 12 by name.
        let variables = await MainActor.run { self.currentVariables() }.sorted { $0.key < $1.key }.prefix(12)
        if !variables.isEmpty { fields.append(("variables", .object(variables.map { ($0.key, .string($0.value)) }))) }
        let body = try await requests.post("/api/embed/calls/schedule", fields)
        guard let call = Scheduling.booked(body) else {
            throw GraineServiceError(code: .unknown("unreadable_answer"), message: "The booking was accepted, but its answer did not describe the call.", status: 200)
        }
        // The chat's upcoming-calls card shows it at once.
        onMain { self.chat.refreshUpcomingCalls() }
        return call
    }

    /// This customer's calls still to come (this install's, when nobody is identified), upcoming first. Waits for the
    /// agent's settings (they name the trait that identifies the customer); when they could not be loaded, throws that
    /// reason — `network`, `unavailable`, `invalidKey`, `originRefused` — never this install's calls alone.
    public func scheduledCalls() async throws -> [GraineScheduledCall] {
        try await withCheckedThrowingContinuation { continuation in
            listScheduledCalls { continuation.resume(with: $0) }
        }
    }

    /**
     * Call one off. Only this customer's own calls (this install's, when nobody
     * is identified); `notFound` for anything else. Returns the call's status
     * afterwards — `cancelled`. Waits for the agent's settings, as
     * `scheduledCalls()` does, and throws their own reason when they could not
     * be loaded.
     */
    @discardableResult
    public func cancelScheduledCall(id: String) async throws -> GraineCallStatus {
        try await withCheckedThrowingContinuation { continuation in
            cancelScheduledCall(id: id) { continuation.resume(with: $0) }
        }
    }

    /**
     * START ONE OF YOUR OUTREACH WORKFLOWS FOR THE USER THIS APP SIGNED IN — a
     * welcome call after sign-up, a follow-up after an order — with no server
     * of your own (0.14.4). The workflow must have "Your app can start this"
     * on (its Connect tab); `workflow` is its exact name or its id (`owf_…`).
     *
     * The run is for the identified user — `identify` with the agent's
     * identity trait first — never for anyone `data` names. `data`: the
     * contact fields the workflow allows — text (200 characters), numbers,
     * yes/no; at most 12 (the first 12 by name). Anything else is left out,
     * never refused.
     *
     * `idempotencyKey`: two calls with the same key start one run. Without
     * one the SDK makes one for the call, and asks once more with it when a
     * request got no answer.
     *
     * Returns the run — `alreadyRunning` when the user already had one of
     * this workflow under way (that run, never a second). Throws
     * `GraineServiceError`: `invalidRequest` (no workflow, a key that is not
     * one) and `identityRequired` (nobody identified, or someone else
     * identified while the agent's settings loaded: nothing is asked) on the
     * device; from Graine `notAllowed`, `notVerified`, `rateLimited`
     * (`retryAfterSeconds`), `unavailable`, `invalidRequest` (a field the
     * workflow needs that your app may not send); `network` when no answer
     * came twice; the session's own refusal when it could not be loaded.
     */
    public func startWorkflow(_ workflow: String, data: [String: Any] = [:], idempotencyKey: String? = nil) async throws -> GraineWorkflowRun {
        guard let name = Workflows.name(workflow) else {
            throw GraineServiceError(code: .invalidRequest, message: Workflows.nameMessage)
        }
        if let given = idempotencyKey, !Workflows.isIdempotencyKey(given) {
            throw GraineServiceError(code: .invalidRequest, message: Workflows.keyMessage)
        }
        let key = idempotencyKey ?? Workflows.newKey()
        // For the customer identified when it was asked: one replaced while the session loaded never has a run started
        // for them (customerAfterSession refuses with identityRequired), and the value checked is the value sent.
        guard let value = try await customerAfterSession().value else {
            throw GraineServiceError(code: .identityRequired, message: identity.missingIdentityMessage)
        }
        let fields: [(String, WireJSON)] = [
            ("installId", .string(installId)),
            ("identity", .object([("value", .string(value))])),
            ("workflow", .string(name)),
            ("data", .object(Workflows.fields(data))),
            ("idempotencyKey", .string(key)),
        ]
        let body: [String: Any]
        do {
            body = try await requests.post(Workflows.route, fields)
        } catch let error as GraineServiceError where error.code == .network {
            // No answer: the start may have been made or not. The same key again is answered with
            // the run it made, or makes it now — never two.
            try await Task.sleep(nanoseconds: UInt64(Workflows.retryDelay * 1_000_000_000))
            body = try await requests.post(Workflows.route, fields)
        }
        guard let run = Workflows.run(body) else {
            throw GraineServiceError(code: .unknown("unreadable_answer"), message: "The workflow was started, but its run id did not come back.", status: 200)
        }
        return run
    }

    /// The local checks `scheduleCall` makes before it asks — refused in the booking sheet's words, the same on every SDK.
    static func check(_ date: Date, against rules: GraineSchedulingRules, now: Date) throws {
        guard rules.usersCanBook else {
            throw GraineServiceError(code: .schedulingOff, message: Booking.errorLine(.schedulingOff, rules: rules))
        }
        if date < rules.earliest(now: now) {
            throw GraineServiceError(code: .tooSoon, message: Booking.errorLine(.tooSoon, rules: rules))
        }
        if date > rules.latest(now: now) {
            throw GraineServiceError(code: .tooFar, message: Booking.errorLine(.tooFar, rules: rules))
        }
    }

    /**
     * `scheduledCalls()`, for code that answers on a callback (the chat's card). After the session, so the identity is
     * known. Always the calls of whoever is signed in when it answers: when the customer changed while the list was on
     * its way it is asked for again, at most `again` times — the calls of the one who left are never the next one's to see.
     */
    func listScheduledCalls(again: Int = 3, _ done: @escaping (Result<[GraineScheduledCall], GraineServiceError>) -> Void) {
        loadSession { [weak self] session in
            guard let self = self else { return }
            // A session that could not be loaded is its own refusal — never this install's calls alone, in place of the customer's.
            guard session != nil else { return done(.failure(self.sessionRefusal())) }
            let customer = self.identity.snapshot().value
            self.requests.post("/api/embed/calls/list", self.ownCallsFields(customer)) { [weak self] result in
                guard let self = self else { return done(result.map { Scheduling.listed($0) }) }
                guard self.identity.sameCustomer(customer, self.identity.snapshot().value) else {
                    if again > 0 { return self.listScheduledCalls(again: again - 1, done) }
                    return done(.failure(GraineServiceError(code: .identityRequired, message: GraineInApp.someoneElseIdentified)))
                }
                done(result.map { Scheduling.listed($0) })
            }
        }
    }

    /// `cancelScheduledCall(id:)` on a callback: the status afterwards (`{ok, status?}`; `cancelled` when the answer says none).
    func cancelScheduledCall(id: String, _ done: @escaping (Result<GraineCallStatus, GraineServiceError>) -> Void) {
        loadSession { [weak self] session in
            guard let self = self else { return }
            // As listScheduledCalls: the session's own refusal, never a cancel asked as this install alone.
            guard session != nil else { return done(.failure(self.sessionRefusal())) }
            self.requests.post("/api/embed/calls/cancel", self.ownCallsFields(self.identity.snapshot().value) + [("callId", .string(id))]) { result in
                done(result.map { body in JSON.nonEmpty(body["status"]).map { GraineCallStatus(wire: $0) } ?? .cancelled })
            }
        }
    }

    /// Whose calls: the install, and the customer when one is identified.
    private func ownCallsFields(_ customer: String?) -> [(String, WireJSON)] {
        var fields: [(String, WireJSON)] = [("installId", .string(installId))]
        if let value = customer { fields.append(("identity", .object([("value", .string(value))]))) }
        return fields
    }

    /// One answer of the session route, as a test hands it: its status and body, or — no answer at all — the system's words for why.
    struct SessionReply {
        var status: Int
        var data: Data?
        var failure: String?
    }

    /**
     * `POST /api/embed/session`, like every embed request: the key, and the
     * app's declaration (APP-IDENTITY.md §1.1 — its id and Team ID; the debug
     * token in development mode) — and, with server tokens in play, the newest
     * token (CLIENT-TOKENS.md §2.3): a new connection, so it goes with a usable
     * token or waits at most 10 s for one; refused for the token, it asks for a
     * fresh one and is sent once more. Through the network seam, so tests answer it.
     */
    private func fetchSession(_ completion: @escaping (Result<GraineSessionConfig, Error>) -> Void) {
        guard URL(string: GraineProtocol.trimTrailingSlashes(config.baseUrl) + "/api/embed/session") != nil else {
            completion(.failure(GraineError("baseUrl \"\(config.baseUrl)\" is not a URL.")))
            return
        }
        requests.send("/api/embed/session", [], patient: true, newConnection: true) { status, body, headers in
            completion(GraineInApp.session(status: status, body: body, headers: headers))
        }
    }

    /// The session, or why there is none, from a test's reply.
    static func session(from reply: SessionReply) -> Result<GraineSessionConfig, Error> {
        if let failure = reply.failure {
            // No answer came back: `network`, in the system's own words.
            return .failure(GraineServiceError(code: .network, message: failure))
        }
        return session(status: reply.status, body: JSON.object(from: reply.data), headers: [:])
    }

    /// The session, or why there is none — as every request that needed it hands it on.
    static func session(status: Int, body: [String: Any]?, headers: [String: String]) -> Result<GraineSessionConfig, Error> {
        if status <= 0 {
            // No answer came back: `network`.
            return .failure(GraineServiceError(code: .network, message: "Graine could not be reached. Check the connection and try again."))
        }
        // Refused for the server token or the publishable key: Graine's own sentence (or the SDK's), never the allowed-domains one.
        if let refusal = ClientTokenRules.refusal(status: status, object: body) { return .failure(refusal) }
        if let message = GraineSessionConfig.errorMessage(status: status, body: body) {
            // A refusal keeps its code and status — what memory, booking and the rest hand on — with the session's own sentence.
            let refusal = GraineServiceError.from(status: status, body: body, headers: headers)
            return .failure(GraineServiceError(code: refusal.code, message: message, status: status,
                                               retryAfterSeconds: refusal.retryAfterSeconds, reason: refusal.reason))
        }
        return .success(GraineSessionConfig.parse(body ?? [:]))
    }

    // MARK: - The design, light or dark

    /**
     * The device switched appearance (or reported it for the first time). The
     * engine's host view reports it from inside the window, where the app's own
     * override applies; the lifecycle reads it again on each return. Main thread.
     */
    func deviceAppearanceChanged(dark: Bool?) {
        if dark == deviceDark { return }
        deviceDark = dark
        repickTheme()
    }

    /// Main thread. Tells listeners only when the tokens actually changed.
    private func repickTheme() {
        let next = session?.design?.tokens(deviceDark: deviceDark)
        stateLock.lock()
        let changed = next != themeValue
        themeValue = next
        stateLock.unlock()
        if changed, next != nil { notifyListeners { $0.onTheme(next) } }
    }

    // MARK: - The app's lifecycle

    /// Main thread. `true` on return to the foreground, `false` on entering the background.
    func onForegroundChange(_ watch: @escaping (Bool) -> Void) -> () -> Void {
        let id = UUID()
        foregroundWatchers[id] = watch
        return { [weak self] in
            guard let self = self else { return }
            self.onMain { self.foregroundWatchers.removeValue(forKey: id) }
        }
    }

    /// Main thread. Internal so tests can send the app away and back.
    func setForeground(_ value: Bool) {
        if foreground == value { return }
        foreground = value
        // Server tokens are never asked for in the background; back in front, one close to its expiry is refreshed.
        clientTokens.setForeground(value)
        if value {
            // A sign-out that never got through goes now, not only at the next launch; this agent's registration waits for it.
            owedTries = 0
            signOutStillOwed()
        }
        for watch in Array(foregroundWatchers.values) { watch(value) }
        if value {
            // Back after a while: the grant for the next tap may be half spent (warmCalls asks only then).
            warmCalls()
            // And the app's pass may have less than six hours left, or an outage's retries were spent (APP-IDENTITY.md §3.3).
            security.foregroundReturned()
        } else {
            // Away: nobody taps a call in the background. The call prepared for the tap is let go, and one waiting for a token.
            releasePreparedCall()
            preparationHold = nil
        }
    }

    /// The device's time zone changed (every request carries it): a call prepared under the old one is let go, and the next call's grant asked for the new.
    func timeZoneChanged() {
        releasePreparedCallForAnotherCaller()
        warmCalls()
    }

    #if os(iOS)
    /**
     * Background, not inactive. iOS reports `inactive` for the app switcher, a
     * pulled-down notification and — the one that matters — the moment a
     * permission dialog appears; ending on it would hang up the call that asked
     * for the microphone.
     */
    private func watchLifecycle() {
        foreground = UIApplication.shared.applicationState != .background
        // Launched in the background (a VoIP push woke the app): no token is refreshed until it comes to the front.
        clientTokens.setForeground(foreground)
        deviceAppearanceChanged(dark: GraineInApp.windowIsDark())
        tapCapture.attach(to: GraineVoice.keyWindow())
        let center = NotificationCenter.default
        lifecycleTokens.append(center.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // The window exists by now on a cold start, and may be a new one after a scene came back.
            self?.tapCapture.attach(to: GraineVoice.keyWindow())
        })
        lifecycleTokens.append(center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.setForeground(false) })
        lifecycleTokens.append(center.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.setForeground(true)
            // The customer may have switched to dark in Control Centre while the app was away.
            self?.deviceAppearanceChanged(dark: GraineInApp.windowIsDark())
        })
    }

    /**
     * Fetch the faces the design draws with, in either scheme — except a
     * family the app ships itself, which wins over the download (DESIGN.md
     * "Fonts"): one it maps in `GraineConfig.fonts`, or one it bundles under
     * the family's own name. Asked before anything of ours is registered, so
     * a family found installed here is the app's.
     */
    private func loadFonts(for design: GraineDesign) {
        let own = config.fonts.keys
        let wanted = GraineFonts.faces(for: design, origin: config.baseUrl).filter { face in
            !own.contains { $0.caseInsensitiveCompare(face.family) == .orderedSame }
                && UIFont.fontNames(forFamilyName: face.family).isEmpty
        }
        fonts.load(wanted)
    }

    /// The key window's light or dark; nil when it has not said.
    static func windowIsDark() -> Bool? {
        isDark(GraineVoice.keyWindow()?.traitCollection.userInterfaceStyle ?? UITraitCollection.current.userInterfaceStyle)
    }

    static func isDark(_ style: UIUserInterfaceStyle) -> Bool? {
        switch style {
        case .dark: return true
        case .light: return false
        default: return nil
        }
    }
    #endif

    // MARK: - Helpers

    func onMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }

    static func wallClockMs() -> Int64 {
        Int64((Date().timeIntervalSince1970 * 1000).rounded())
    }

    /// Milliseconds on a clock that never jumps: for timers, never for timestamps.
    static func uptimeMs() -> Double {
        ProcessInfo.processInfo.systemUptime * 1000
    }

    /// An error as one sentence for a developer: its description, or its type and case.
    static func describe(_ error: Error) -> String {
        if let localized = error as? LocalizedError, let text = localized.errorDescription, !text.isEmpty {
            return text
        }
        if type(of: error) is NSError.Type {
            return (error as NSError).localizedDescription
        }
        return String(describing: error)
    }
}

/// A registered handler, and the token that lets only its own unregister remove it.
struct RegisteredAction {
    typealias Run = ([String: Any], @escaping (GraineActionResult) -> Void) throws -> Void
    let token: UUID
    let run: Run
}

/// One action in flight: answered at most once, whichever of the handler and the deadline comes first.
private final class ActionCall {
    var done = false
    var deadline: DispatchWorkItem?
}

private final class WeakListener {
    weak var value: GraineListener?
    init(_ value: GraineListener) { self.value = value }
}

struct GraineError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
