import Foundation
import Testing
@testable import GraineInApp

/// WHAT THE DEBUG LOG SHOWS, against sdk/contract/debug-log.json: every case, the same on every SDK.
@Suite struct DebugLineContractTests {
    @Test func theRuleIsTheSharedOne() throws {
        let contract = try ContractFile.load("debug-log.json")
        #expect(Set(try #require(contract["shown"] as? [String])) == DebugLine.shown)
        #expect(Set(try #require(contract["ownMessages"] as? [String])) == DebugLine.ownMessages)
        #expect(try #require(contract["consoleMarkers"] as? [String]) == DebugLine.consoleMarkers)
        #expect(try #require(contract["objects"] as? [String: [String]]).mapValues { Set($0) } == DebugLine.objects)
    }

    @Test func everyMessageShowsWhatTheContractSays() throws {
        let cases = try #require(try ContractFile.load("debug-log.json")["messages"] as? [[String: Any]])
        #expect(cases.count == 19)
        for one in cases {
            let name = try #require(one["name"] as? String)
            let raw = try #require(one["raw"] as? String)
            let line = try #require(one["line"] as? String)
            guard let message = JSON.object(from: raw) else {
                #expect(DebugLine.of(raw) == line, "\(name)")
                continue
            }
            let type = try #require(message["type"] as? String)
            #expect(DebugLine.of(raw) == (line.isEmpty ? type : "\(type) \(line)"), "\(name)")
            #expect(DebugLine.fields(message) == line, "\(name)")
        }
    }

    @Test func aConsoleLineThatCarriesSpeechKeepsItsMarkerOnly() throws {
        let cases = try #require(try ContractFile.load("debug-log.json")["console"] as? [[String: String]])
        #expect(cases.count == 5)
        for one in cases { #expect(DebugLine.console(try #require(one["line"])) == one["shown"]) }
    }

    @Test func whatTheAppAnswersIsLoggedByItsFieldNames() {
        let result = GraineProtocol.out(GraineProtocol.Out.appActionResult, ["action_id": "a-1", "result": ["phone": "9811111111"]])
        #expect(GraineProtocol.redactForLog(result) == "action_id=a-1 result={phone}")
        #expect(!EngineScripts.socketTrace.contains("d.data.slice"))
    }
}
