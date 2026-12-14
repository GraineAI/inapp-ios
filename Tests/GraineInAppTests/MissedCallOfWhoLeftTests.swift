#if os(iOS)
import Foundation
import Testing
@testable import GraineInApp

/*
 * THE CALL A CUSTOMER MISSED IS THEIRS (a client's app, 14 Dec 2026): when they sign out, or someone else signs in on the
 * phone, "Missed call" and "Call back" go with them — the next customer is never shown who rang for the last one, nor
 * calls back on their behalf. The calls are iOS-only code, so this runs on a simulator, as StageVoiceTests does. The same
 * cases as the Android SDK's (MultiAgentTest.kt).
 */
@MainActor
@Suite(.serialized) struct MissedCallOfWhoLeftTests {
    /// An app has one set of calls (`GraineCalls.process`): the same for every test here, emptied before each.
    private func calls(_ home: GraineInApp) -> GraineCalls {
        let calls = GraineCalls.process(home: home)
        calls.dismissMissedCall()
        return calls
    }

    private func missed(by agent: GraineInApp, _ callId: String = "call_1") -> GraineMissedCall {
        GraineMissedCall(callId: callId, callerName: "Asha", reason: "payment_due", hosted: true, agent: agent.name)
    }

    @Test func aCustomerWhoSignsOutTakesTheirMissedCallWithThem() {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        let calls = calls(rig.graine)
        rig.session()
        rig.graine.identify(["user_id": "P-1"])
        calls.keepMissed(missed(by: rig.graine))
        #expect(calls.missedCall?.callId == "call_1")
        rig.graine.identify(nil)
        #expect(calls.missedCall == nil)
    }

    @Test func theNextCustomerIsNotShownTheLastOnesMissedCall() {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        let calls = calls(rig.graine)
        rig.session()
        rig.graine.identify(["user_id": "P-1"])
        calls.keepMissed(missed(by: rig.graine))
        rig.graine.identify(["user_id": "P-2"])
        #expect(calls.missedCall == nil)
        // Their own is kept, as ever.
        calls.keepMissed(missed(by: rig.graine, "call_2"))
        #expect(calls.missedCall?.callId == "call_2")
    }

    @Test func theSameCustomerSaidAgainKeepsTheirs() {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        let calls = calls(rig.graine)
        rig.session()
        rig.graine.identify(["user_id": "P-1"])
        calls.keepMissed(missed(by: rig.graine))
        // An app says who is signed in again and again: with more about them, or after it comes to the front.
        rig.graine.identify(["user_id": "P-1", "plan": "gold"])
        #expect(calls.missedCall?.callId == "call_1")
        calls.dismissMissedCall()
    }

    @Test func aCallMissedWithNobodySignedInStaysWhenSomeoneSignsIn() {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        let calls = calls(rig.graine)
        rig.session()
        calls.keepMissed(missed(by: rig.graine))
        // It rang the phone for nobody in particular: nobody left.
        rig.graine.identify(["user_id": "P-1"])
        #expect(calls.missedCall?.callId == "call_1")
        calls.dismissMissedCall()
    }

    @Test func eitherAgentsMissedCallGoesWhenTheCustomerOfBothSignsOut() {
        let phone = KeptInMemory()
        let agents = TwoAgents(kept: phone)
        let calls = calls(agents.support)
        agents.support.finishSession(agents.settings("agent-support"))
        agents.sales.finishSession(agents.settings("agent-sales"))
        agents.support.identify(["user_id": "P-1"])
        calls.keepMissed(missed(by: agents.sales))
        agents.support.identify(nil)
        #expect(calls.missedCall == nil, "the sales agent rang this customer too")
    }
}
#endif
