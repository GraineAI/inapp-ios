import Foundation
import Testing
@testable import GraineInApp

/*
 * THE GUIDE IN AN APP (contract page-guide/1 §10): sdk/contract/app-guide.json — the answers sdk/inapp/app-guide.ts
 * gives to fixed cases — run against this SDK's AppGuide. Every case, never skipped:
 *
 *   node sdk/contract/generate-app-guide.mjs     (after changing the reference)
 *
 * Numbers within 0.001 (the file rounds them to 3 decimals); strings, lists and answers exactly.
 */
@Suite struct AppGuideContractTests {
    private static func file() throws -> [String: Any] {
        try ContractFile.load("app-guide.json")
    }

    private static func section(_ name: String) throws -> [String: Any] {
        try #require(try file()[name] as? [String: Any], "app-guide.json has no \(name)")
    }

    private static func list(_ o: [String: Any], _ key: String) throws -> [[String: Any]] {
        let l = try #require(o[key] as? [[String: Any]], "no \(key)")
        #expect(!l.isEmpty, "\(key) is empty")
        return l
    }

    private static func near(_ a: Double, _ b: Any?) -> Bool {
        guard let n = b as? NSNumber else { return false }
        return abs(a - n.doubleValue) <= 0.0011
    }

    private static func point(_ raw: Any?) throws -> AppGuide.Point {
        let o = try #require(raw as? [String: Any])
        return AppGuide.Point(x: try #require((o["x"] as? NSNumber)?.doubleValue), y: try #require((o["y"] as? NSNumber)?.doubleValue))
    }

    private static func size(_ raw: Any?) throws -> AppGuide.Size {
        let o = try #require(raw as? [String: Any])
        return AppGuide.Size(width: try #require((o["width"] as? NSNumber)?.doubleValue), height: try #require((o["height"] as? NSNumber)?.doubleValue))
    }

    private static func rect(_ raw: Any?) -> AppGuide.Rect? {
        guard let o = raw as? [String: Any], let x = o["x"] as? NSNumber, let y = o["y"] as? NSNumber,
              let w = o["width"] as? NSNumber, let h = o["height"] as? NSNumber else { return nil }
        return AppGuide.Rect(x: x.doubleValue, y: y.doubleValue, width: w.doubleValue, height: h.doubleValue)
    }

    private static func allow(_ raw: Any?) -> AppGuide.Allow {
        AppGuide.Allow(json: raw)
    }

    /// A target as the file writes it.
    static func target(_ raw: Any?) throws -> AppGuide.Target {
        let o = try #require(raw as? [String: Any])
        let roleWord = try #require(o["role"] as? String)
        let role = try #require(AppGuide.Role(rawValue: roleWord))
        var t = AppGuide.Target(
            id: try #require((o["id"] as? NSNumber)?.intValue),
            name: o["name"] as? String ?? "",
            role: role,
            frame: rect(o["frame"])
        )
        func flag(_ key: String) -> Bool { JSON.unwrap(o[key]).flatMap { JSON.bool($0) } ?? false }
        t.description = o["description"] as? String
        t.shown = JSON.unwrap(o["shown"]).flatMap { JSON.bool($0) } ?? true
        t.disabled = flag("disabled")
        t.required = flag("required")
        t.invalid = flag("invalid")
        t.error = o["error"] as? String
        t.selected = flag("selected")
        t.on = JSON.unwrap(o["on"]).flatMap { JSON.bool($0) }
        t.text = o["text"] as? String
        t.readable = flag("readable")
        t.protected = flag("protected")
        t.options = o["options"] as? [String]
        t.chosen = o["chosen"] as? String
        t.route = o["route"] as? String
        t.tap = flag("tap")
        t.type = flag("type")
        t.choose = flag("choose")
        t.scrolls = flag("scrolls")
        return t
    }

    private static func answer(_ r: GraineActionResult) -> [String: Any] {
        ["status": r.status.rawValue, "data": r.data, "message": r.message]
    }

    private static func same(_ a: Any?, _ b: Any?) -> Bool {
        JSON.canonical(a) == JSON.canonical(b)
    }

    // MARK: motion

    private static func numbers(_ of: [String: Any], are mine: [String: Double]) throws {
        let c = try #require(of["constants"] as? [String: Any])
        #expect(Set(c.keys) == Set(mine.keys), "the constants differ: \(Set(c.keys).symmetricDifference(mine.keys))")
        for (k, v) in mine { #expect(near(v, c[k]), "\(k)") }
    }

    @Test func theGuideIsDrawnByTheSameNumbers() throws {
        let m = try Self.section("motion")
        let n = AppGuide.Motion.self
        try Self.numbers(m, are: [
            "reachMs": n.reachMs, "reachFrom": n.reachFrom, "labelPopMs": n.labelPopMs, "labelCharMs": Double(n.labelCharMs),
            "labelWordsMs": Double(n.labelWordsMs), "labelFrom": n.labelFrom, "labelNameMax": Double(n.labelNameMax), "edge": n.edge,
            "pressMs": n.pressMs, "pressSize": n.pressSize, "pressFrom": n.pressFrom, "pressTo": n.pressTo,
            "restMs": n.restMs, "fadeMs": n.fadeMs, "highlightMs": n.highlightMs, "stayMs": n.stayMs, "noteWide": n.noteWide, "noteGap": n.noteGap,
            "noteReadMs": n.noteReadMs, "noteCharMs": n.noteCharMs, "typeTickMs": Double(n.typeTickMs),
            "typeAllMs": Double(n.typeAllMs), "settleMs": n.settleMs,
        ])
        for e in try Self.list(m, "easeInOut") {
            let t = try #require((e["t"] as? NSNumber)?.doubleValue)
            #expect(Self.near(AppGuide.easeInOut(t), e["out"]), "easeInOut(\(t))")
        }
        for c in try Self.list(m, "reaches") {
            let from = Self.rect(c["from"]), to = try #require(Self.rect(c["to"]))
            for at in try Self.list(c, "at") {
                let t = try #require((at["t"] as? NSNumber)?.doubleValue)
                let out = try #require(at["out"] as? [String: Any])
                let r = AppGuide.reachAt(from, to, t)
                #expect(Self.near(r.x, out["x"]) && Self.near(r.y, out["y"]) && Self.near(r.width, out["width"]) && Self.near(r.height, out["height"]),
                        "\(c["name"] ?? "?") at \(t): \(r)")
            }
        }
        for c in try Self.list(m, "tapSpots") {
            let spot = AppGuide.tapSpot(try #require(Self.rect(c["frame"])), try Self.size(c["view"]))
            #expect(spot == (try Self.point(c["out"])), "\(c["name"] ?? "?")")
        }
        for c in try Self.list(m, "labels") {
            let guide = try #require(c["guide"] as? String)
            let doing = (c["doing"] as? String).flatMap(AppGuide.Doing.init(rawValue:))
            let element = c["element"] as? String
            #expect(AppGuide.labelText(guide, doing, element) == c["out"] as? String, "the tag for \(element ?? "")")
            #expect(AppGuide.spokenText(guide, doing, element ?? "") == c["spoken"] as? String, "spoken \(element ?? "")")
        }
        for c in try Self.list(m, "labelWordsMs") {
            let words = try #require(c["words"] as? String)
            #expect(AppGuide.labelWordsMs(words) == (c["ms"] as? NSNumber)?.intValue, "\(words)")
        }
    }

    @Test func theArrowBesideAPointerMovesByTheSameNumbers() throws {
        let m = try Self.section("pointer")
        let n = AppGuide.Pointer.self
        try Self.numbers(m, are: [
            "offsetX": n.offsetX, "offsetY": n.offsetY, "followResponse": n.followResponse, "followDamping": n.followDamping,
            "speed": n.speed, "flightMinMs": n.flightMinMs, "flightMaxMs": n.flightMaxMs, "arcRatio": n.arcRatio, "arcMax": n.arcMax,
            "swell": n.swell, "restAngle": n.restAngle, "wideTarget": n.wideTarget, "wideInset": n.wideInset,
            "labelOffsetX": n.labelOffsetX, "labelOffsetY": n.labelOffsetY, "pressScale": n.pressScale,
        ])
        for e in try Self.list(m, "normalizeDegrees") {
            let a = try #require((e["in"] as? NSNumber)?.doubleValue)
            #expect(Self.near(AppGuide.normalizeDegrees(a), e["out"]), "normalizeDegrees(\(a))")
        }
        for f in try Self.list(m, "flights") {
            let name = f["name"] as? String ?? "?"
            let from = try Self.point(f["from"]), to = try Self.point(f["to"])
            #expect(AppGuide.flightMs(from, to) == (f["ms"] as? NSNumber)?.intValue, "\(name): ms")
            for frame in try Self.list(f, "frames") {
                let t = try #require((frame["t"] as? NSNumber)?.doubleValue)
                let at = AppGuide.flightAt(from, to, t)
                #expect(Self.near(at.x, frame["x"]) && Self.near(at.y, frame["y"]), "\(name) at \(t): place")
                #expect(Self.near(at.heading, frame["heading"]), "\(name) at \(t): heading \(at.heading)")
                #expect(Self.near(at.turn, frame["turn"]), "\(name) at \(t): turn \(at.turn)")
                #expect(Self.near(at.scale, frame["scale"]), "\(name) at \(t): scale")
            }
        }
        for c in try Self.list(m, "tips") {
            let tip = AppGuide.tipFor(try #require(Self.rect(c["frame"])), try Self.size(c["view"]))
            #expect(tip == (try Self.point(c["out"])), "\(c["name"] ?? "?")")
        }
        for c in try Self.list(m, "labelOffsets") {
            let at = AppGuide.labelOffset(try Self.point(c["tip"]), try Self.size(c["label"]), try Self.size(c["view"]))
            #expect(at == (try Self.point(c["out"])), "\(c["name"] ?? "?")")
        }
    }

    @Test func aNoteIsCutTimedAndPlacedAlike() throws {
        let m = try Self.section("motion")
        for c in try Self.list(m, "notes") {
            let note = AppGuide.noteText(c["raw"])
            #expect(note == c["note"] as? String, "note \(c["raw"] ?? "nil")")
            #expect(Self.near(AppGuide.highlightMs(note), c["ms"]), "how long \(note) stays")
            #expect(AppGuide.spokenNote("Ava", note) == c["spoken"] as? String)
        }
        for c in try Self.list(m, "rings") {
            let line = try #require((c["line"] as? NSNumber)?.doubleValue), out = try #require((c["out"] as? NSNumber)?.doubleValue)
            let ring = AppGuide.ringAround(try #require(Self.rect(c["frame"])), try Self.size(c["view"]), out: out, line: line)
            #expect(ring == Self.rect(c["ring"]), "\(c["name"] ?? "?"): \(ring)")
        }
        for c in try Self.list(m, "notePlaces") {
            let name = c["name"] as? String ?? "?"
            let taken = try #require(c["taken"] as? [Any]).map { try #require(Self.rect($0)) }
            let out = try #require(c["out"] as? [String: Any])
            let at = AppGuide.notePlace(try #require(Self.rect(c["frame"])), try Self.size(c["note"]), try Self.size(c["view"]),
                                        side: try #require((c["side"] as? NSNumber)?.intValue), taken: { taken })
            #expect(at.side == (out["side"] as? NSNumber)?.intValue, "\(name): side \(at.side)")
            #expect(Self.near(at.x, out["x"]) && Self.near(at.y, out["y"]), "\(name): \(at.x), \(at.y)")
        }
    }

    @Test func whatWasShownStaysAsLongAsTheContractSays() throws {
        for c in try Self.list(try Self.section("motion"), "shows") {
            let name = try #require(c["name"] as? String), note = try #require(c["note"] as? String), typed = try #require(c["typed"] as? Bool)
            let out = try #require(c["out"] as? [String: Any])
            let got = AppGuide.showsFor(name, note, typed: typed)
            #expect(Self.near(got.ms, out["ms"]) && Self.near(got.stayMs, out["stayMs"]), "\(name) “\(note)” typed=\(typed): \(got)")
        }
    }

    // MARK: the chat, folded away

    @Test func theFoldedChatsWordsAreTheContracts() throws {
        for c in try Self.list(try Self.section("text"), "folded") {
            let name = c["name"] as? String ?? "?"
            let turns = try #require(c["turns"] as? [[String: Any]]).enumerated().map { i, t -> GraineChatTurn in
                #expect(Set(t.keys).isSubset(of: ["role", "text", "live", "restored", "channel"]), "\(name): a turn says what this test does not read")
                return GraineChatTurn(
                    id: "t\(i)", role: try #require(t["role"] as? String) == "agent" ? .agent : .customer, text: try #require(t["text"] as? String),
                    live: t["live"] as? Bool ?? false, delivery: .sent, at: Date(timeIntervalSince1970: 0), proactive: false,
                    restored: t["restored"] as? Bool ?? false, channel: t["channel"] as? String == "voice" ? .voice : .chat
                )
            }
            let out = JSON.unwrap(c["out"]) as? [String: Any]
            let expected = try out.map { AppGuide.FoldedWords(text: try #require($0["text"] as? String), live: try #require($0["live"] as? Bool)) }
            #expect(AppGuide.foldedWords(turns) == expected, "\(name)")
        }
    }

    // MARK: the screen, read back

    private static func screen(_ raw: Any?) -> GraineScreen? {
        guard let o = JSON.unwrap(raw) as? [String: Any], let name = o["screen"] as? String else { return nil }
        return GraineScreen(screen: name, title: o["title"] as? String)
    }

    @Test func theScreenIsReadBackAsTheContractSays() throws {
        let s = try Self.section("screen")
        let n = AppGuide.ReadBack.self
        try Self.numbers(s, are: ["lookMs": n.lookMs, "stillMs": n.stillMs, "mostMs": n.mostMs, "answerMs": n.answerMs])
        #expect(n.answerMs + 100 <= Double(CallWire.actionAnswerMs), "before the conversation answers in its place that it did not finish")
        #expect(AppGuide.Steps.guardMs + n.stillMs <= n.answerMs, "the longest steps still have their screen read back")
        for c in try Self.list(s, "reads") {
            let name = try #require(c["name"] as? String), r = Self.result(try #require(c["r"] as? [String: Any]))
            #expect(AppGuide.readsScreenBack(name, r) == c["out"] as? Bool, "\(name): \(r.message)")
        }
        for c in try Self.list(s, "lookMs") {
            let since = try #require((c["since"] as? NSNumber)?.doubleValue)
            #expect(Self.near(AppGuide.screenLookMs(sinceRequest: since), c["out"]), "after \(since)")
        }
        for c in try Self.list(s, "rests") {
            var rest = AppGuide.ScreenRest<String>(mostMs: (JSON.unwrap(c["most"]) as? NSNumber)?.doubleValue ?? n.mostMs)
            let looks = try #require(c["looks"] as? [[String: Any]])
            let at = try looks.firstIndex { look in
                rest.look(at: try #require((look["at"] as? NSNumber)?.doubleValue), try #require(look["seen"] as? String),
                          moving: try #require(look["moving"] as? Bool))
            }
            #expect(at ?? -1 == (c["out"] as? NSNumber)?.intValue, "at rest: \(c["name"] ?? "?")")
        }
        for c in try Self.list(s, "answers") {
            let r = AppGuide.withScreen(Self.result(try #require(c["r"] as? [String: Any])), was: Self.screen(c["was"]), now: Self.screen(c["now"]))
            #expect(Self.same(Self.answer(r), c["out"]), "the screen named: \(c["name"] ?? "?")\n\(JSON.canonical(Self.answer(r)))")
        }
    }

    // MARK: text

    @Test func textIsCutTypedAndMatchedAlike() throws {
        let x = try Self.section("text")
        for c in try Self.list(x, "oneLine") {
            #expect(AppGuide.oneLine(try #require(c["in"] as? String)) == c["out"] as? String)
        }
        for c in try Self.list(x, "cut") {
            let s = try #require(c["s"] as? String), max = try #require((c["max"] as? NSNumber)?.intValue)
            #expect(AppGuide.cut(s, max) == c["out"] as? String, "cut(\(s), \(max))")
        }
        for c in try Self.list(x, "nameKey") {
            #expect(AppGuide.nameKey(try #require(c["in"] as? String)) == c["out"] as? String)
        }
        for c in try Self.list(x, "typing") {
            let value = try #require(c["value"] as? String), reduced = try #require(c["reduced"] as? Bool)
            #expect(AppGuide.typingSteps(value, reduced: reduced) == c["out"] as? [String], "typing \(value)")
        }
        for c in try Self.list(x, "takes") {
            let want = try #require(c["want"] as? String), got = try #require(c["got"] as? String)
            #expect(AppGuide.typedTakes(want, got) == c["out"] as? Bool, "\(want) / \(got)")
        }
        for c in try Self.list(x, "onOff") {
            let words = try #require(c["in"] as? String)
            let expected = JSON.unwrap(c["out"]).flatMap { $0 is NSNull ? nil : JSON.bool($0) }
            #expect(AppGuide.onOffOf(words) == expected, "onOff(\(words))")
        }
    }

    // MARK: snapshot

    @Test func theAgentSeesTheSameSnapshot() throws {
        let s = try Self.section("snapshot")
        #expect((s["budget"] as? NSNumber)?.intValue == AppGuide.snapshotBudget)
        #expect((s["valueMax"] as? NSNumber)?.intValue == AppGuide.valueMax)
        let form = try #require(s["form"] as? [Any]).map(Self.target)
        for c in try Self.list(s, "cases") {
            let name = c["name"] as? String ?? "?"
            let input = try #require(c["input"] as? [String: Any])
            let view = try #require(Self.rect(input["view"]))
            let targets: [AppGuide.Target]
            if input["targets"] as? String == "form" { targets = form } else { targets = try #require(input["targets"] as? [Any]).map(Self.target) }
            let scrolled = (JSON.unwrap(input["scrolled"]) as? NSNumber)?.doubleValue
            let snap = AppGuide.snapshot(view: view, targets: targets, allow: Self.allow(input["allow"]), scrolled: scrolled)
            #expect(Self.same(snap.json, c["out"]), "\(name):\n\(JSON.canonical(snap.json))\n\(JSON.canonical(c["out"]))")
        }
        for c in try Self.list(s, "costs") {
            let raw = try #require(c["element"] as? [String: Any])
            let e = try #require(AppGuide.Element(json: raw))
            #expect(AppGuide.elementCost(e) == (c["cost"] as? NSNumber)?.intValue, "cost of \(e.name)")
        }
        for c in try Self.list(s, "scrolledPercent") {
            let out = AppGuide.scrolledPercent(
                offsetY: try #require((c["offsetY"] as? NSNumber)?.doubleValue),
                contentHeight: try #require((c["contentHeight"] as? NSNumber)?.doubleValue),
                viewHeight: try #require((c["viewHeight"] as? NSNumber)?.doubleValue)
            )
            #expect(out == (JSON.unwrap(c["out"]) as? NSNumber)?.intValue, "\(c)")
        }
    }

    // MARK: actions

    @Test func everyActionIsAnsweredInTheSameWords() throws {
        let a = try Self.section("actions")
        let phone = AppGuide.Rect(x: 0, y: 0, width: 390, height: 844)
        for c in try Self.list(a, "registered") {
            #expect(AppGuide.actionsFor(Self.allow(c["allow"])) == c["out"] as? [String], "registered for \(c["allow"] ?? "")")
        }
        let targets = try #require(a["targets"] as? [Any]).map(Self.target)
        func byId(_ raw: Any?) throws -> AppGuide.Target {
            let id = try #require((raw as? NSNumber)?.intValue)
            return try #require(targets.first { $0.id == id })
        }
        for c in try Self.list(a, "finds") {
            let f = AppGuide.findTarget(c["raw"], targets, lastId: 20, view: phone)
            #expect(f.ref == c["ref"] as? String, "find \(c["raw"] ?? "nil"): ref")
            #expect(f.target?.id == (JSON.unwrap(c["id"]) as? NSNumber)?.intValue, "find \(c["raw"] ?? "nil"): id")
            #expect(f.why == JSON.unwrap(c["why"]) as? String, "find \(c["raw"] ?? "nil"): why")
        }
        for c in try Self.list(a, "refusals") {
            let t = try byId(c["target"])
            let name = try #require(c["name"] as? String)
            let allow = c["allow"] as? String == "all" ? AppGuide.Allow.all : AppGuide.Allow.none
            let out = AppGuide.refusalFor(name, t, allow, t.ref).map(Self.answer)
            let expected = JSON.unwrap(c["out"]).flatMap { $0 is NSNull ? nil : $0 }
            #expect(Self.same(out, expected), "\(name) on \(t.name) (\(c["allow"] ?? "")): \(JSON.canonical(out))")
        }
        for c in try Self.list(a, "notFound") {
            let f = try #require(c["found"] as? [String: Any])
            let found = AppGuide.Found(target: nil, ref: f["ref"] as? String ?? "", why: f["why"] as? String)
            #expect(Self.same(Self.answer(AppGuide.notFoundAnswer(found)), c["out"]))
        }
        for c in try Self.list(a, "reads") {
            let t = try byId(c["target"])
            #expect(Self.same(Self.answer(AppGuide.readAnswer(t, t.ref)), c["out"]), "read \(t.name)")
        }
        for c in try Self.list(a, "readScreen") {
            let raw = try #require(c["snapshot"] as? [String: Any])
            let elements = try #require(raw["elements"] as? [[String: Any]]).compactMap(AppGuide.Element.init(json:))
            let snap = AppGuide.Snapshot(elements: elements, omitted: (raw["omitted"] as? NSNumber)?.intValue)
            #expect(Self.same(Self.answer(AppGuide.readScreenAnswer(snap)), c["out"]))
        }
        for c in try Self.list(a, "chooses") {
            let t = try byId(c["target"])
            let out: [String: Any]
            switch AppGuide.chooseOption(t, c["option"], t.ref) {
            case .index(let i): out = ["index": i]
            case .on(let on): out = ["on": on]
            case .answer(let r): out = ["answer": Self.answer(r)]
            }
            #expect(Self.same(out, c["out"]), "choose \(c["option"] ?? "nil") in \(t.name): \(JSON.canonical(out))")
        }
        for c in try Self.list(a, "shows") {
            var t = try byId(c["target"])
            let raw = try #require(c["chosen"] as? [String: Any])
            let chosen: AppGuide.Choice = (raw["index"] as? NSNumber).map { .index($0.intValue) } ?? .on(JSON.bool(raw["on"] as Any) ?? false)
            let now = JSON.unwrap(c["now"]) as? [String: Any]
            t.chosen = JSON.unwrap(now?["chosen"]) as? String
            t.on = JSON.unwrap(now?["on"]).flatMap { JSON.bool($0) }
            t.selected = JSON.unwrap(now?["selected"]).flatMap { JSON.bool($0) } ?? false
            #expect(AppGuide.choiceShows(now == nil ? nil : t, t.options ?? [], chosen) == c["out"] as? Bool, "\(JSON.canonical(c))")
        }
        for c in try Self.list(a, "chose") {
            let t = try byId(c["target"])
            let raw = try #require(c["chosen"] as? [String: Any])
            let chosen: AppGuide.Choice = (raw["index"] as? NSNumber).map { .index($0.intValue) } ?? .on(JSON.bool(raw["on"] as Any) ?? false)
            let r = AppGuide.choseAnswer(t, t.ref, chosen, took: try #require(c["took"] as? Bool))
            #expect(Self.same(Self.answer(r), c["out"]), "chose in \(t.name)")
        }
        let first = targets[0]
        for c in try Self.list(a, "typed") {
            let r = AppGuide.typedAnswer(first, "e1", want: try #require(c["want"] as? String), got: try #require(c["got"] as? String),
                                         cutTo: (JSON.unwrap(c["cutTo"]) as? NSNumber)?.intValue)
            #expect(Self.same(Self.answer(r), c["out"]), "typed \(c["want"] ?? "")")
        }
        for c in try Self.list(a, "takenOver") {
            let t: AppGuide.Target? = (JSON.unwrap(c["target"]) as? NSNumber) != nil ? try byId(c["target"]) : nil
            #expect(Self.same(Self.answer(AppGuide.takenOverAnswer(t, t?.ref)), c["out"]))
        }
        for c in try Self.list(a, "done") {
            let t = try byId(c["target"])
            let name = try #require(c["name"] as? String)
            #expect(Self.same(Self.answer(AppGuide.doneAnswer(name, t, t.ref)), c["out"]), "\(name)")
        }
        for c in try Self.list(a, "highlighted") {
            let t = try byId(c["target"])
            let note = try #require(c["note"] as? String)
            #expect(Self.same(Self.answer(AppGuide.highlightedAnswer(t, t.ref, note: note)), c["out"]), "highlighted \(t.name) with “\(note)”")
        }
        for c in try Self.list(a, "left") {
            let t = try byId(c["target"])
            #expect(Self.same(Self.answer(AppGuide.leftAnswer(t, t.ref)), c["out"]))
        }
        for c in try Self.list(a, "vetoed") {
            #expect(Self.same(Self.answer(AppGuide.vetoedAnswer(try #require(c["data"] as? [String: Any]))), c["out"]))
        }
        #expect(Self.same(Self.answer(AppGuide.offAnswer()), a["off"]))
        for c in try Self.list(a, "payment") {
            let words = try #require(c["words"] as? String)
            #expect(AppGuide.looksLikePayment(words) == c["out"] as? Bool, "payment words: \(words)")
        }
        for c in try Self.list(a, "secret") {
            let words = try #require(c["words"] as? String)
            #expect(AppGuide.looksLikeSecret(words) == c["out"] as? Bool, "secret words: \(words)")
            #expect(AppGuide.looksPrivate(words) == c["private"] as? Bool, "private words: \(words)")
        }
        for c in try Self.list(a, "navigate") {
            let out: [String: Any]
            switch AppGuide.navigateTarget(c["to"], targets, Self.allow(c["allow"]), hasRouter: try #require(c["router"] as? Bool)) {
            case .to(let to): out = ["to": to]
            case .answer(let r): out = ["answer": Self.answer(r)]
            }
            #expect(Self.same(out, c["out"]), "navigate \(c["to"] ?? "nil")")
        }
        for c in try Self.list(a, "navigated") {
            let r = AppGuide.navigatedAnswer(try #require(c["to"] as? String), took: try #require(c["took"] as? Bool))
            #expect(Self.same(Self.answer(r), c["out"]))
        }
        for c in try Self.list(a, "scrolls") {
            #expect(AppGuide.scrollDirection(c["raw"])?.rawValue == JSON.unwrap(c["direction"]) as? String, "scroll \(c["raw"] ?? "nil")")
        }
        for c in try Self.list(a, "scrolled") {
            let d = (JSON.unwrap(c["direction"]) as? String).flatMap(AppGuide.ScrollDirection.init(rawValue:))
            let r = AppGuide.scrolledAnswer(d, moved: try #require(c["moved"] as? Bool))
            #expect(Self.same(Self.answer(r), c["out"]))
        }
        let scroll = try #require(a["scrollConstants"] as? [String: Any])
        let mine = ["part": AppGuide.Scroll.part, "screens": AppGuide.Scroll.screens, "asks": Double(AppGuide.Scroll.asks), "ms": AppGuide.Scroll.ms]
        #expect(Set(scroll.keys) == Set(mine.keys))
        for (k, v) in mine { #expect(Self.near(v, scroll[k]), "\(k)") }
        for c in try Self.list(a, "listFirst") {
            #expect(AppGuide.listGoesFirst(Self.rect(c["list"]), try #require(Self.rect(c["view"]))) == (c["out"] as? Bool), "\(c["list"] ?? "nil")")
        }
        for c in try Self.list(a, "scrollToGo") {
            let d = try #require((c["direction"] as? String).flatMap(AppGuide.ScrollDirection.init(rawValue:)))
            let height = try #require((c["viewHeight"] as? NSNumber)?.doubleValue), gone = try #require((c["gone"] as? NSNumber)?.doubleValue)
            #expect(Self.near(AppGuide.scrollToGo(d, viewHeight: height, gone: gone), c["out"]), "\(d) after \(gone)")
        }
        for c in try Self.list(a, "scrollers") {
            let d = try #require((c["direction"] as? String).flatMap(AppGuide.ScrollDirection.init(rawValue:)))
            let ids = AppGuide.scrollersFor(d, try #require(Self.rect(c["view"])), try Self.list(c, "targets").map { try Self.target($0) })
            #expect(ids == (c["out"] as? [NSNumber])?.map(\.intValue), "\(d)")
        }
    }

    @Test func whatIsBehindTheBarIsScrolledClearAlike() throws {
        let a = try Self.section("actions")
        let clear = try #require(a["clearConstants"] as? [String: Any])
        let mine = ["words": AppGuide.Clear.words, "gap": AppGuide.Clear.gap]
        #expect(Set(clear.keys) == Set(mine.keys))
        for (k, v) in mine { #expect(Self.near(v, clear[k]), "\(k)") }
        for c in try Self.list(a, "clear") {
            let bars = try #require(c["bars"] as? [Any]).map { try #require(Self.rect($0)) }
            let by = AppGuide.clearBy(try #require(Self.rect(c["frame"])), try #require(Self.rect(c["list"])), bars)
            #expect(Self.near(by, c["out"]), "\(c["frame"] ?? "?") under \(c["bars"] ?? "?"): \(by)")
        }
    }

    @Test func aChatOnWhatTheGuideShowsIsKnownAlike() throws {
        for c in try Self.list(try Self.section("actions"), "chatCovers") {
            let covers = AppGuide.chatCovers(
                try #require(Self.rect(c["frame"])), try #require(Self.rect(c["view"])), try #require(Self.rect(c["chat"]))
            )
            #expect(covers == (c["out"] as? Bool), "\(c["frame"] ?? "?") under \(c["chat"] ?? "?")")
        }
    }

    // MARK: steps

    @Test func stepsArePlannedTimedAndAnsweredAlike() throws {
        let s = try Self.section("steps")
        let budget = try #require(s["budget"] as? [String: Any])
        #expect(Self.near(AppGuide.Steps.budgetMs, budget["budgetMs"]) && Self.near(AppGuide.Steps.guardMs, budget["guardMs"]))
        for c in try Self.list(s, "plans") {
            let out: [String: Any]
            switch AppGuide.planSteps(c["raw"]) {
            case .steps(let kinds, let steps): out = ["kinds": kinds.map(\.rawValue), "steps": steps]
            case .answer(let r): out = ["answer": Self.answer(r)]
            }
            #expect(Self.same(out, c["out"]), "\(c["name"] ?? "?"): \(JSON.canonical(out))")
        }
        for c in try Self.list(s, "costs") {
            let kindWord = try #require(c["kind"] as? String)
            let kind = try #require(AppGuide.StepKind(rawValue: kindWord))
            let ms = AppGuide.stepCostMs(kind, reach: try #require((c["reach"] as? NSNumber)?.doubleValue), offscreen: try #require(c["offscreen"] as? Bool))
            #expect(Self.near(ms, c["ms"]), "\(kind) cost")
        }
        for c in try Self.list(s, "fits") {
            let fits = AppGuide.stepFits(
                try #require((c["k"] as? NSNumber)?.intValue),
                elapsedMs: try #require((c["elapsedMs"] as? NSNumber)?.doubleValue),
                costMs: try #require((c["costMs"] as? NSNumber)?.doubleValue),
                overMs: try #require((c["overMs"] as? NSNumber)?.doubleValue)
            )
            #expect(fits == c["out"] as? Bool, "\(c)")
        }
        for c in try Self.list(s, "answers") {
            let name = c["name"] as? String ?? "?"
            let n = try #require((c["n"] as? NSNumber)?.intValue)
            let done = try #require(c["done"] as? [[String: Any]]).map(Self.stepLine)
            let why = (JSON.unwrap(c["why"]) as? String).flatMap(AppGuide.StepsEnd.init(rawValue:))
            let at = try #require((c["at"] as? NSNumber)?.intValue)
            let r = (JSON.unwrap(c["r"]) as? [String: Any]).map(Self.result)
            let out = AppGuide.stepsAnswer(n, done, why, at: at, r)
            #expect(Self.same(Self.answer(out), c["out"]), "\(name):\n\(JSON.canonical(Self.answer(out)))\n\(JSON.canonical(c["out"]))")
        }
        for c in try Self.list(s, "leaves") {
            let kindWord = try #require(c["kind"] as? String)
            let kind = try #require(AppGuide.StepKind(rawValue: kindWord))
            let t = try JSON.unwrap(c["target"]).flatMap { $0 is NSNull ? nil : try Self.target($0) }
            #expect(AppGuide.stepMayLeave(kind, t) == c["out"] as? Bool, "\(kind) on \(t?.name ?? "nothing")")
        }
    }

    /// A step's line as the file writes it, through stepLine — so the line rule is tested too.
    private static func stepLine(_ o: [String: Any]) throws -> AppGuide.StepLine {
        let kindWord = try #require(o["action"] as? String)
        let kind = try #require(AppGuide.StepKind(rawValue: kindWord))
        var data: [String: Any] = [:]
        for key in ["ref", "name", "to", "reason"] { if let v = o[key] as? String { data[key] = v } }
        let status = GraineActionResult.Status(rawValue: try #require(o["status"] as? String)) ?? .error
        let line = AppGuide.stepLine(try #require((o["step"] as? NSNumber)?.intValue) - 1, kind,
                                     GraineActionResult(status: status, message: o["message"] as? String ?? "", data: data))
        #expect(Self.same(line.json, o), "step line \(o)")
        return line
    }

    private static func result(_ o: [String: Any]) -> GraineActionResult {
        GraineActionResult(
            status: GraineActionResult.Status(rawValue: o["status"] as? String ?? "") ?? .error,
            message: o["message"] as? String ?? "",
            data: o["data"] as? [String: Any] ?? [:]
        )
    }

    @Test func aStepWithNoAnswerIsAnError() {
        let line = AppGuide.stepLine(0, .click, nil)
        #expect(line.status == "error" && line.message == nil && line.step == 1)
    }
}
