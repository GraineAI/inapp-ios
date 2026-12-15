#if os(iOS)
import Foundation
import Testing
import UIKit
@testable import GraineInApp

/*
 * "COULDN’T LOAD", ON AN APP OPENED WITH NO NETWORK. The voice bar's page comes
 * from the agent's settings, so when they did not come there is no page: a
 * retry asks for them again, and so does a new tap on Talk, which an app that
 * draws its own button has nothing else for. Runs on an iOS simulator.
 */
@MainActor
@Suite(.serialized) struct VoiceRetryTests {
    private final class Line {
        var up = false
        var asked = 0
    }

    private func opened(_ line: Line) -> GraineInApp {
        let graine = GraineInApp(config: GraineConfig(baseUrl: "https://example.invalid", publishableKey: "pk_test"))
        graine.sessionFetch = { done in
            line.asked += 1
            if line.up {
                done(.success(GraineSessionConfig.parse(["agentId": "agent-1", "webcallAgentId": "web-1"])))
            } else {
                done(.failure(GraineServiceError(code: .network, message: "offline", status: 0)))
            }
        }
        graine.voice.micAllowed = { true }
        return graine
    }

    @Test func aTapOnTalkAfterAFailedLoadStartsItOver() async throws {
        let line = Line()
        let graine = opened(line)
        let voice = graine.voice
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        voice.attach(to: view)
        defer { voice.detach(); withExtendedLifetime(graine) {} }
        try await eventually("no network: the load fails") { voice.connectivity == .failed }

        // Still none: the tap asked again, and it says so again.
        var before = line.asked
        voice.start()
        #expect(line.asked == before + 1)
        try await eventually("it fails again") { voice.connectivity == .failed }

        // The network is back: the same tap loads the agent.
        line.up = true
        before = line.asked
        voice.start()
        #expect(line.asked == before + 1)
        try await eventually("the settings came") { graine.session != nil }
        #expect(voice.connectivity != .failed)
        #expect(voice.connecting, "the call waits for the page, and goes as it is ready")
    }

    @Test func aRetryAfterAFailedLoadAsksForTheSettingsAgain() async throws {
        let line = Line()
        let graine = opened(line)
        let voice = graine.voice
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        voice.attach(to: view)
        defer { voice.detach(); withExtendedLifetime(graine) {} }
        try await eventually("no network: the load fails") { voice.connectivity == .failed }
        line.up = true
        let before = line.asked
        voice.retry()
        #expect(line.asked == before + 1)
        try await eventually("the settings came") { graine.session != nil }
        #expect(voice.connectivity != .failed)
    }
}
#endif
