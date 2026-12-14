import Foundation
import Testing
@testable import GraineInApp

/*
 * A PHONE SEVERAL PEOPLE SIGN IN ON (a client's app, 14 Dec 2026): whoever signs in is linked to it, so the calls booked for
 * them ring — also when they had just signed out — and nothing of the customer before is ever shown to them.
 * The same cases as the Android SDK's (MultiAgentTest.kt).
 */

private let devices = "/api/embed/devices"
private let signout = "/api/embed/identity/signout"
private let list = "/api/embed/calls/list"

/// What the phone's push token, and every change of who is signed in, sets off in an app (GraineCalls.registerDevice).
private func register(_ graine: GraineInApp) {
    graine.registerDeviceEverywhere(token: "abc123", appId: "com.acme.app", apnsEnvironment: "sandbox")
}

/// Who each registration sent was for, in order; nil: nobody.
private func registered(_ network: RoutedNetwork) -> [String?] {
    network.bodies(devices).map { ($0["identity"] as? [String: Any])?["value"] as? String }
}

private let rings: [String: Any] = ["calls": ["hosted": true]]

@Suite @MainActor struct TheSameCustomerBackTests {
    @Test func aCustomerWhoSignsOutAndBackInIsRegisteredAgain() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session(rings)
        rig.graine.identify(["user_id": "P-1"])
        register(rig.graine)
        #expect(registered(rig.network) == ["P-1"])
        rig.graine.identify(nil)
        rig.graine.identify(["user_id": "P-1"])
        register(rig.graine)
        #expect(registered(rig.network) == ["P-1", "P-1"], "the sign-out took their link off this phone: without a new one their calls never ring")
        register(rig.graine)
        #expect(registered(rig.network).count == 2, "once is enough")
    }

    @Test func aCustomerBackBeforeTheirSignOutIsAnsweredIsRegisteredAfterIt() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session(rings)
        rig.graine.identify(["user_id": "P-1"])
        register(rig.graine)
        rig.network.holding = [signout]
        rig.graine.identify(nil)
        register(rig.graine)
        rig.graine.identify(["user_id": "P-1"])
        register(rig.graine)
        #expect(registered(rig.network) == ["P-1"], "the sign-out first, or it would take the new link away")
        rig.network.release(signout)
        #expect(registered(rig.network) == ["P-1", "P-1"])
    }

    @Test func aRegistrationAnsweredAfterItsCustomerLeftIsNotRemembered() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session(rings)
        rig.graine.identify(["user_id": "P-1"])
        rig.network.holding = [devices]
        register(rig.graine)
        rig.network.holding = []
        // Gone before the answer came back; the phone is registered for nobody, and only then does the first answer arrive.
        rig.graine.identify(nil)
        register(rig.graine)
        rig.network.release(devices)
        rig.graine.identify(["user_id": "P-1"])
        register(rig.graine)
        #expect(registered(rig.network) == ["P-1", nil, "P-1"])
    }

    @Test func aSignOutOfTheWholePhoneHasEveryAgentRegisterAgain() throws {
        let phone = KeptInMemory()
        let first = TwoAgents(kept: phone)
        first.support.finishSession(first.settings("agent-support"))
        first.sales.finishSession(first.settings("agent-sales"))
        first.support.identify(["user_id": "P-1"])

        // The next launch: the sales agent's settings are slow, and another customer signs in meanwhile.
        let next = TwoAgents(kept: phone)
        next.support.finishSession(next.settings("agent-support"))
        next.support.identify(["user_id": "P-2"])
        register(next.support)
        #expect(registered(next.supportNetwork) == ["P-2"])
        next.sales.finishSession(next.settings("agent-sales"))
        let out = try #require(next.salesNetwork.bodies(signout).first)
        #expect(out["identity"] == nil, "the sales agent's sign-out of the whole phone")
        #expect(registered(next.supportNetwork) == ["P-2", "P-2"], "it took every customer's link off it, so the support agent registers again")
        #expect(registered(next.salesNetwork) == ["P-2"])
    }

    /// One for the whole phone takes every agent's links off it, also the one made while it was on its way.
    @Test func aRegistrationMadeWhileTheWholePhoneIsSignedOutIsMadeAgain() throws {
        let phone = KeptInMemory()
        let first = TwoAgents(kept: phone)
        first.support.finishSession(first.settings("agent-support"))
        first.sales.finishSession(first.settings("agent-sales"))
        first.support.identify(["user_id": "P-1"])

        let next = TwoAgents(kept: phone)
        next.support.finishSession(next.settings("agent-support"))
        next.support.identify(["user_id": "P-2"])
        next.salesNetwork.holding = [signout]
        next.sales.finishSession(next.settings("agent-sales"))
        register(next.support)
        #expect(registered(next.supportNetwork) == ["P-2"], "made while the sales agent's sign-out is on its way")
        next.salesNetwork.holding = []
        next.salesNetwork.release(signout)
        #expect(registered(next.supportNetwork) == ["P-2", "P-2"])
        #expect(registered(next.salesNetwork) == ["P-2"])
    }
}

@Suite @MainActor struct AnEarlySignOutTests {
    @Test func aSignOutSaidBeforeTheAgentsSettingsArrivedGoesAtTheNextLaunchThoughTheAppSaysNothingThen() throws {
        let phone = KeptInMemory()
        let first = PlatformRig(kept: phone)
        defer { first.sandbox.clean() }
        first.session()
        first.graine.identify(["user_id": "P-1"])

        // Opened with no network: the customer signs out, and the app is closed before the settings ever arrive.
        let offline = PlatformRig(kept: phone)
        defer { offline.sandbox.clean() }
        offline.graine.identify(nil)
        #expect(offline.network.bodies(signout).isEmpty, "nothing can be sent yet")

        // The next launch shows the app's sign-in screen: it has nobody to identify, so it says nothing.
        let third = PlatformRig(kept: phone)
        defer { third.sandbox.clean() }
        third.session()
        #expect(third.network.bodies(signout).count == 1)

        let fourth = PlatformRig(kept: phone)
        defer { fourth.sandbox.clean() }
        fourth.session()
        #expect(fourth.network.bodies(signout).isEmpty, "answered: nothing is owed any more")
    }

    /// Signed out with no network, and the app stays open: their calls would ring on this phone until its next launch.
    @Test func aSignOutThatNeverGotThroughGoesAgainWhileTheAppRuns() throws {
        let phone = KeptInMemory()
        let rig = PlatformRig(kept: phone)
        defer { rig.sandbox.clean() }
        rig.session()
        rig.graine.identify(["user_id": "P-1"])
        rig.network.replies[signout] = (503, nil)
        rig.graine.identify(nil)
        rig.scheduler.advance(10)
        let spent = rig.network.bodies(signout).count
        rig.network.replies[signout] = nil
        rig.scheduler.advance(30)
        #expect(rig.network.bodies(signout).count == spent + 1)
        // Answered: nothing is owed, however long the app runs, or at its next launch.
        rig.scheduler.advance(7_200)
        rig.graine.setForeground(false)
        rig.graine.setForeground(true)
        #expect(rig.network.bodies(signout).count == spent + 1)
        let next = PlatformRig(kept: phone)
        defer { next.sandbox.clean() }
        next.session()
        #expect(next.network.bodies(signout).isEmpty)
    }

    /// An app without access to the Keychain (a simulator build with no entitlements), or a phone not unlocked since it
    /// started: what is owed is still remembered while the app runs.
    @Test func aSignOutStillOwedIsSentAgainWhereTheKeychainKeepsNothing() throws {
        let phone = KeptInMemory()
        phone.failWrites = true
        let rig = PlatformRig(kept: phone)
        defer { rig.sandbox.clean() }
        rig.session()
        rig.graine.identify(["user_id": "P-1"])
        rig.network.replies[signout] = (503, nil)
        rig.graine.identify(nil)
        rig.scheduler.advance(10)
        let spent = rig.network.bodies(signout).count
        rig.network.replies[signout] = nil
        rig.scheduler.advance(30)
        #expect(rig.network.bodies(signout).count == spent + 1)
        rig.scheduler.advance(7_200)
        rig.graine.setForeground(false)
        rig.graine.setForeground(true)
        #expect(rig.network.bodies(signout).count == spent + 1, "answered: nothing is owed any more")
    }

    @Test func aSignOutStillOwedGoesAsSoonAsTheAppComesToTheFront() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session()
        rig.graine.identify(["user_id": "P-1"])
        rig.network.replies[signout] = (503, nil)
        rig.graine.identify(nil)
        rig.scheduler.advance(10)
        let spent = rig.network.bodies(signout).count
        rig.network.replies[signout] = nil
        rig.graine.setForeground(false)
        rig.graine.setForeground(true)
        #expect(rig.network.bodies(signout).count == spent + 1)
    }

    @Test func aSignOutSaidBeforeTheSettingsArrivedGoesAsTheAppComesToTheFront() throws {
        let phone = KeptInMemory()
        let first = PlatformRig(kept: phone)
        defer { first.sandbox.clean() }
        first.session()
        first.graine.identify(["user_id": "P-1"])
        // Opened with no network; the customer signs out, and the app stays open.
        let offline = PlatformRig(kept: phone)
        defer { offline.sandbox.clean() }
        offline.graine.identify(nil)
        var asked = 0
        offline.graine.sessionFetch = { _ in asked += 1 }
        offline.graine.setForeground(false)
        offline.graine.setForeground(true)
        #expect(asked == 1, "the settings are asked for again")
        offline.session()
        #expect(offline.network.bodies(signout).count == 1, "and who left is settled as they come")
    }

    /// An app that clears its state at launch and then restores who was signed in: nobody left.
    @Test func nobodyForAMomentAtLaunchIsNoSignOut() throws {
        let phone = KeptInMemory()
        let first = PlatformRig(kept: phone)
        defer { first.sandbox.clean() }
        first.session()
        first.graine.identify(["user_id": "P-1"])
        let second = PlatformRig(kept: phone)
        defer { second.sandbox.clean() }
        second.graine.identify(nil)
        second.graine.identify(["user_id": "P-1"])
        second.session()
        #expect(second.network.bodies(signout).isEmpty)
        let third = PlatformRig(kept: phone)
        defer { third.sandbox.clean() }
        third.session()
        #expect(third.network.bodies(signout).isEmpty)
    }
}

@Suite @MainActor struct BookedCallsAreTheirCustomersTests {
    /// Each customer's own booked call, as Graine answers them.
    private func answerByCustomer(_ rig: PlatformRig) {
        let at = Scheduling.isoTime(Date().addingTimeInterval(86_400))
        rig.network.respond[list] = { body in
            let who = (JSON.object(from: body)?["identity"] as? [String: Any])?["value"] as? String
            let calls = who.map { #"{"id":"call-of-\#($0)","at":"\#(at)","status":"scheduled"}"# } ?? ""
            return (200, Data(#"{"calls":[\#(calls)]}"#.utf8))
        }
    }

    private func eventually(_ what: String, _ check: @MainActor () -> Bool) async throws {
        for _ in 0..<200 {
            if check() { return }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        Issue.record("never: \(what)")
    }

    @Test func aListAnsweredAfterAnotherCustomerSignedInIsTheirsNeverTheLastOnes() async throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session(rings)
        answerByCustomer(rig)
        rig.graine.identify(["user_id": "P-1"])
        rig.network.holding = [list]
        let graine = rig.graine
        let asked = Task { try await graine.scheduledCalls().map(\.id) }
        try await eventually("asked for the first customer") { rig.network.bodies(list).count == 1 }
        // The second signs in before the answer is back.
        rig.graine.identify(["user_id": "P-2"])
        rig.network.holding = []
        rig.network.release(list)
        #expect(try await asked.value == ["call-of-P-2"])

        // The same customer, written another way, is no change: asked once.
        let before = rig.network.bodies(list).count
        rig.network.holding = [list]
        let again = Task { try await graine.scheduledCalls().map(\.id) }
        try await eventually("asked again") { rig.network.bodies(list).count == before + 1 }
        rig.graine.identify(["user_id": " P-2 "])
        rig.network.holding = []
        rig.network.release(list)
        #expect(try await again.value == ["call-of-P-2"])
        #expect(rig.network.bodies(list).count == before + 1)
    }

    /// A list an app draws of its own, with no chat open: the last customer's goes, and this one's takes its place.
    @Test func theUpcomingCallsFollowWhoIsSignedIn() async throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session(rings)
        answerByCustomer(rig)
        rig.graine.identify(["user_id": "P-1"])
        rig.graine.chat.refreshUpcomingCalls()
        try await eventually("the first customer's") { rig.graine.chat.upcomingCalls.map(\.id) == ["call-of-P-1"] }
        rig.graine.identify(["user_id": "P-2"])
        #expect(rig.graine.chat.upcomingCalls.isEmpty, "gone at once")
        try await eventually("the second customer's, without the app asking") { rig.graine.chat.upcomingCalls.map(\.id) == ["call-of-P-2"] }
        let asked = rig.network.bodies(list).count
        rig.graine.identify(nil)
        try await Task.sleep(nanoseconds: 60_000_000)
        #expect(rig.graine.chat.upcomingCalls.isEmpty)
        #expect(rig.network.bodies(list).count == asked, "nobody signed in: nothing is asked")
        // And whoever signs in after a sign-out has theirs, too.
        rig.graine.identify(["user_id": "P-1"])
        try await eventually("the next customer's, after a sign-out") { rig.graine.chat.upcomingCalls.map(\.id) == ["call-of-P-1"] }
    }
}

/// Two agents of one app that keep across launches what one phone keeps.
@MainActor
final class TwoAgents {
    let registry = GraineAgentRegistry()
    let sandbox = Sandbox()
    let supportNetwork = RoutedNetwork()
    let salesNetwork = RoutedNetwork()
    let support: GraineInApp
    let sales: GraineInApp

    init(kept: KeptInMemory) {
        func agent(_ name: String, _ key: String, _ network: RoutedNetwork, _ sandbox: Sandbox, _ registry: GraineAgentRegistry) -> GraineInApp {
            GraineInApp(
                config: GraineConfig(baseUrl: "https://www.graine.ai", publishableKey: key),
                installIds: MemoryInstallIdStore("3f2504e0-4f89-11d3-9a0c-0305e82c3301"), defaults: sandbox.defaults,
                sessionCache: SessionCache(directory: sandbox.folder, agent: name),
                network: network, chatScheduler: ManualScheduler(), name: name, registry: registry,
                kept: { kept.store($0) }
            )
        }
        support = agent("default", "pk_test_support", supportNetwork, sandbox, registry)
        sales = agent("sales", "pk_test_sales", salesNetwork, sandbox, registry)
        registry.add(support)
        registry.add(sales)
    }

    func settings(_ agentId: String) -> Result<GraineSessionConfig, Error> {
        .success(GraineSessionConfig.parse(["agentId": agentId, "calls": ["hosted": true]]))
    }

    deinit { sandbox.clean() }
}
