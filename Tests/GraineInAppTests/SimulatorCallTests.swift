import Foundation
import Testing
@_spi(GraineRTC) @testable import GraineInApp
#if os(iOS)
import AVFoundation
import CallKit
#endif

/*
 * A CALL ON THE iPHONE SIMULATOR, WHICH HOLDS NONE (Core/SimulatorCalls.swift, 15 Dec 2026). The system ended every call
 * there as it started, and the app said "Call ended" or "Declined", or closed a few seconds later. Now the call, placed or
 * ringing, ends `failed` at once and says that calls need a real iPhone; nothing of the phone is asked for it.
 */
@Suite struct SimulatorCallWordsTests {
    @Test func theScreenSaysTheReasonInThePlaceOfCallFailed() {
        let design = SurfaceTokens.legacyCall
        #expect(CallScreen.statusWords(design, .ended, ending: .failed) == "Call failed")
        #expect(CallScreen.statusWords(design, .ended, ending: .failed, notice: SimulatorCalls.status) == "Calls need a real iPhone")
        // Only about the end: the next call's screen says its own words.
        #expect(CallScreen.statusWords(design, .outgoing, notice: SimulatorCalls.status) == design.statusText.outgoing)
        #expect(SimulatorCalls.failure.hasPrefix(SimulatorCalls.status), "the app and the screen say the same")
        #expect(SimulatorCalls.holdSeconds > 2, "long enough to read")
    }

    @Test func aBuildForAPhoneNeverTakesThisWay() {
        #if targetEnvironment(simulator)
        #expect(SimulatorCalls.here)
        #else
        #expect(!SimulatorCalls.here)
        #endif
    }
}

#if os(iOS) && targetEnvironment(simulator)
@MainActor
@Suite(.serialized) struct SimulatorCallTests {
    /// Never asked: a permission prompt for a call that cannot be held would be one for nothing.
    private final class Mic: MicPermissionSource {
        let permission: MicPermission
        private(set) var asked = 0
        init(_ permission: MicPermission) { self.permission = permission }
        func request(_ done: @escaping (Bool) -> Void) { asked += 1; done(true) }
    }

    /// What the app is told, in order.
    private final class App: GraineCallsListener {
        private(set) var heard: [String] = []
        func onIncomingCall(_ call: GraineIncomingCall) { heard.append("rings \(call.callId)") }
        func onCallState(_ state: GraineCallState, callId: String?) {
            if case .ended(let reason) = state { heard.append("ended \(reason.rawValue)") } else { heard.append("\(state)") }
        }
        func onCallOutcome(_ outcome: GraineCallOutcome, callId: String) {
            heard.append([outcome.wire, outcome.error, callId].compactMap { $0 }.joined(separator: " | "))
        }
    }

    private struct Phone {
        let rig = PlatformRig()
        let module = FakeRtcModule()
        let mic: Mic
        let app = App()
        let calls: GraineCalls

        @MainActor init(mic permission: MicPermission = .undetermined) {
            mic = Mic(permission)
            let module = self.module
            rig.graine.rtcModule = { module }
            calls = GraineCalls(graine: rig.graine, micPermission: mic)
            calls.addListener(app)
            rig.session()
        }
    }

    /// Everything already on its way to the main queue has run.
    private func settle() async {
        for _ in 0..<3 { await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } } }
    }

    private func waitUntil(_ seconds: Double, _ done: () -> Bool) async {
        let until = Date().addingTimeInterval(seconds)
        while !done(), Date() < until { try? await Task.sleep(nanoseconds: 50_000_000) }
    }

    @Test(arguments: [MicPermission.granted, .undetermined, .denied])
    func aCallTheCustomerPlacesEndsAtOnceAndSaysWhy(_ microphone: MicPermission) async throws {
        let phone = Phone(mic: microphone)
        defer { phone.rig.sandbox.clean() }
        let sent = phone.rig.network.posts.count
        let category = AVAudioSession.sharedInstance().category
        let id = try #require(phone.calls.startCall(reason: "support"))
        #expect(phone.calls.state == .connecting, "the app has the call's id before it hears its end")
        await settle()
        #expect(phone.calls.state == .ended(.failed))
        #expect(phone.calls.endCause == .failed)
        #expect(phone.calls.endNotice == "Calls need a real iPhone")
        #expect(phone.app.heard == ["connecting", "ended failed", "failed | \(SimulatorCalls.failure) | \(id)"])
        #expect(phone.mic.asked == 0, "no prompt for a call that cannot be held")
        #expect(CXCallObserver().calls.isEmpty, "the system was never asked for a call")
        #expect(AVAudioSession.sharedInstance().category == category, "the app's own audio is left alone")
        #expect(phone.rig.network.posts.count == sent, "nothing was sent, so nothing is billed")
        #expect(phone.module.requests.isEmpty && phone.module.calls.isEmpty)
    }

    /// The system ended the ring 0.2 s in, and the app's server was told the customer had declined it.
    @Test func aRingEndsTheSameWayAndNobodyDeclinedIt() async {
        let phone = Phone(mic: .granted)
        defer { phone.rig.sandbox.clean() }
        let category = AVAudioSession.sharedInstance().category
        var completed = false
        phone.calls.reportIncomingCall(payload: ["type": "agent_call", "call_id": "call_ring_1", "caller_name": "Asha"]) { completed = true }
        await settle()
        #expect(completed, "the push's completion runs, as the system asks")
        #expect(phone.app.heard == ["ringing", "ended failed", "failed | \(SimulatorCalls.failure) | call_ring_1"])
        #expect(phone.calls.endNotice == "Calls need a real iPhone")
        #expect(phone.calls.callerName == "Asha")
        #expect(phone.calls.missedCall == nil, "nothing to call back")
        #expect(CXCallObserver().calls.isEmpty)
        #expect(AVAudioSession.sharedInstance().category == category)
        #expect(phone.module.requests.isEmpty, "nothing is prepared for it")
    }

    /// The simulator's CallKit resets as a ring hands it the agent's name and icon. On a slow first launch that came before
    /// the ring had said why it ends, and the screen offered to call back a call nobody had missed.
    @Test func aResetOfTheSimulatorsCallServiceMakesNoMissedCall() async throws {
        let phone = Phone(mic: .granted)
        let service = CXProvider(configuration: CXProviderConfiguration())
        defer { service.invalidate(); phone.rig.sandbox.clean() }
        var completed = 0
        phone.calls.reportIncomingCall(payload: ["type": "agent_call", "call_id": "call_ring_3", "caller_name": "Asha", "hosted": "1"]) { completed += 1 }
        phone.calls.providerDidReset(service)
        await settle()
        #expect(completed == 1)
        #expect(phone.app.heard == ["ringing", "ended failed", "failed | \(SimulatorCalls.failure) | call_ring_3"], "said once")
        #expect(phone.calls.missedCall == nil)
        #expect(phone.calls.endNotice == "Calls need a real iPhone")

        let id = try #require(phone.calls.startCall(reason: "support"))
        phone.calls.providerDidReset(service)
        await settle()
        #expect(Array(phone.app.heard.dropFirst(3)) == ["connecting", "ended failed", "failed | \(SimulatorCalls.failure) | \(id)"])
    }

    @Test func aPushThatIsNoCallSaysSoAsOnAPhone() async {
        let phone = Phone()
        defer { phone.rig.sandbox.clean() }
        var completed = false
        phone.calls.reportIncomingCall(payload: ["type": "marketing", "call_id": "call_ring_2"]) { completed = true }
        await settle()
        #expect(completed)
        #expect(phone.calls.state == .idle)
        #expect(phone.app.heard == ["failed | The push was not an agent call this SDK can ring. | call_ring_2"], "its own reason")
    }

    @Test func theScreenSaysItLongEnoughToReadThenTheCallsAreIdle() async {
        let phone = Phone()
        defer { phone.rig.sandbox.clean() }
        phone.calls.startCall(reason: "support")
        await settle()
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        #expect(phone.calls.showsCallScreen && phone.calls.endNotice != nil, "still there after two seconds")
        await waitUntil(8) { phone.calls.state == .idle }
        #expect(phone.calls.state == .idle)
        #expect(!phone.calls.showsCallScreen)
        #expect(phone.calls.endNotice == nil)
    }

    @Test func callingAgainWhileTheScreenSaysItIsANewCall() async throws {
        let phone = Phone()
        defer { phone.rig.sandbox.clean() }
        let first = try #require(phone.calls.startCall(reason: "support"))
        await settle()
        let second = try #require(phone.calls.startCall(reason: "support"), "a call that ended holds nobody up")
        #expect(second != first)
        #expect(phone.calls.state == .connecting)
        #expect(phone.calls.endNotice == nil, "the new call's screen says its own words")
        await settle()
        #expect(phone.calls.state == .ended(.failed))
        #expect(phone.calls.callId == second)
    }

    @Test func noCallIsPreparedWhereNoneCanBePlaced() async {
        let phone = Phone(mic: .granted)
        defer { phone.rig.sandbox.clean() }
        phone.calls.prepareCall(reason: "support")
        await settle()
        #expect(phone.module.requests.isEmpty)
        #expect(phone.rig.graine.preparedCallId(reason: "support", own: [:]) == nil)
    }
}
#endif
