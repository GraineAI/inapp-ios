import Foundation
import Testing
@testable import GraineInApp

/*
 * 0.16.0, THE GUIDE IN AN APP (contract page-guide/1 §10): its actions run on a screen in memory — the marks, a clock
 * that moves only when told, and a record of what the guide did — in the website's order: found, refused or not,
 * asked of the app's veto, then shown and done, and always answered once; after a tap with the screen read back, and
 * sent to the agent before the answer. The words themselves are the contract's (AppGuideContractTests); these are the
 * moves between them.
 */

/// A screen in memory for the guide.
final class FakeGuideScreen: AppGuideScreen {
    var targets: [AppGuide.Target]
    var view = AppGuide.Rect(x: 0, y: 0, width: 390, height: 844)
    var scrolled: Double?
    var touches = 0
    var reduced = false
    /// The screen the app reported; nil: none.
    var screenNow: GraineScreen? = GraineScreen(screen: "checkout")
    /// Another screen is on its way in.
    var arriving = false
    /// A typed chat, not a call.
    var typedChat = false
    /// What the app does when it is tapped.
    var tapping: (() -> Void)?
    /// What went to the agent, in order: a screen it hadn't been sent, and each answer.
    var sent: [String] = []
    private var sentAs: (screen: GraineScreen?, targets: [AppGuide.Target])?
    /// How long each thing shown was asked to stay, in order.
    private(set) var stayed: [AppGuide.Shows] = []
    /// Nil: no veto, a yes. One that answers later — or never — tests the two seconds.
    var veto: ((GraineGuideAction, @escaping (Bool) -> Void) -> Void)?
    private(set) var vetoAsked: [GraineGuideAction] = []
    var router: ((String) -> Bool)?
    private(set) var opened: [String] = []
    private(set) var asides: [String] = []
    private(set) var shows: [(id: Int, doing: AppGuide.Doing?, press: Bool)] = []
    private(set) var rests = 0
    private(set) var highlights: [Int] = []
    private(set) var notes: [String] = []
    private(set) var tapped: [Int] = []
    private(set) var typed: [String] = []
    private(set) var scrolledScreen: [AppGuide.ScrollDirection] = []
    /// The screen's own scroll view, and whether it can go that way.
    var list: AppGuide.Rect? = AppGuide.Rect(x: 0, y: 100, width: 390, height: 700)
    var listMoves = true
    /// The marks that move the list they are in: asked for so many points, how far it goes. Nil: it never answers.
    var movers: [Int: (Double) -> Double?] = [:]
    private(set) var asked: [(id: Int, points: Double)] = []
    /// While the buddy flies — a touch of the person's own, say.
    var whileFlying: (() -> Void)?
    /// Shown, and never there.
    var showsHang = false
    /// After each tick of typing (its count), once the tick's text is handed back: the person's own edit lands here.
    var afterTyping: ((Int) -> Void)?
    /// An app that shows a choice in its own time, or not at all; nil: at once.
    var choosing: ((Int, AppGuide.Choice) -> Void)?
    /// Each time the buddy rests (after an action that showed it).
    var afterRest: (() -> Void)?
    private(set) var now = 0.0
    private var timers: [(at: Double, seq: Int, run: () -> Void)] = []
    private var seq = 0
    private var watchers: [UUID: () -> Void] = [:]

    init(_ targets: [AppGuide.Target]) {
        self.targets = targets
    }

    private func index(_ id: Int) -> Int? { targets.firstIndex { $0.id == id } }

    func guideTargets() -> [AppGuide.Target] { targets }
    var guideView: AppGuide.Rect { view }
    var guideLastId: Int { targets.map(\.id).max() ?? 0 }
    var guideScrolled: Double? { scrolled }
    var guideTouches: Int { touches }
    var guideReducedMotion: Bool { reduced }
    func guideReachMs(to id: Int) -> Double { 600 }
    /// Answers begun: one request of the agent's each, however many steps.
    private(set) var answersBegun = 0
    func guideAnswerBegins() { answersBegun += 1 }
    func guideStepAside(for action: String) { asides.append(action) }
    /// The elements a chat beside the app may fold away for, as they were brought into view.
    private(set) var uncovered: [Int] = []
    func guideBringIntoView(_ id: Int, uncovered: Bool, done: @escaping () -> Void) {
        if uncovered { self.uncovered.append(id) }
        guideAfter(0, done)
    }

    var guideList: AppGuide.Rect? { list }

    func guideScrollList(_ direction: AppGuide.ScrollDirection, done: @escaping (Bool) -> Void) {
        guard list != nil else { return done(false) }
        scrolledScreen.append(direction)
        guard listMoves else { return done(false) }
        guideAfter(400) { done(true) }
    }

    func guideScroll(_ id: Int, by points: Double, done: @escaping (Double) -> Void) {
        asked.append((id, points))
        guard let went = movers[id]?(points) else { return }
        // Some answer at once, some more than once: the first is heard.
        done(went)
        done(went)
    }

    func guideShow(_ id: Int, doing: AppGuide.Doing?, press: Bool, done: @escaping (Bool) -> Void) {
        shows.append((id, doing, press))
        if showsHang { return }
        let before = touches
        guideAfter(600) { [self] in
            whileFlying?()
            done(touches == before)
        }
    }

    func guideHighlight(_ id: Int, note: String, shows: AppGuide.Shows) {
        highlights.append(id)
        notes.append(note)
        stayed.append(shows)
    }

    func guideRest(_ shows: AppGuide.Shows) {
        rests += 1
        stayed.append(shows)
        afterRest?()
    }

    func guideTap(_ id: Int) -> Bool {
        guard index(id) != nil else { return false }
        tapped.append(id)
        tapping?()
        return true
    }

    func guideText(_ id: Int) -> String? { index(id).flatMap { targets[$0].text } }

    func guideType(_ id: Int, _ chunk: String, replacing: Bool) -> String? {
        guard let i = index(id) else { return nil }
        targets[i].text = (replacing ? "" : targets[i].text ?? "") + chunk
        typed.append(chunk)
        let handedBack = targets[i].text
        afterTyping?(typed.count)
        return handedBack
    }

    func guideChoose(_ id: Int, _ choice: AppGuide.Choice) -> Bool {
        guard let i = index(id), targets[i].choose else { return false }
        if let choosing = choosing {
            choosing(i, choice)
            return true
        }
        switch choice {
        case .index(let k): targets[i].chosen = targets[i].options?[k]
        case .on(let on): targets[i].on = on
        case .answer: return false
        }
        return true
    }

    var guideHasRouter: Bool { router != nil }

    func guideOpen(_ to: String, done: @escaping (Bool) -> Void) {
        opened.append(to)
        done(router?(to) ?? false)
    }

    func guideVeto(_ action: GraineGuideAction, done: @escaping (Bool) -> Void) {
        vetoAsked.append(action)
        guard let veto = veto else { return done(true) }
        veto(action, done)
    }

    var guideScreen: GraineScreen? { screenNow }
    var guideArriving: Bool { arriving }
    var guideTyped: Bool { typedChat }

    /// The SDK's own way of sending it, when a test runs the guide inside one.
    var sending: (() -> Void)?

    func guideSendScreen() {
        sending?()
        if let last = sentAs, last.screen == screenNow, String(describing: last.targets) == String(describing: targets) { return }
        sentAs = (screenNow, targets)
        sent.append("the screen \(screenNow?.screen ?? "nobody named")")
    }

    /// The conversation is on: the agent has this screen.
    func begin() {
        guideSendScreen()
        sent = []
    }

    func guideAfter(_ ms: Double, _ block: @escaping () -> Void) {
        seq += 1
        timers.append((now + ms, seq, block))
    }

    func guideNowMs() -> Double { now }

    func guideWatch(_ changed: @escaping () -> Void) -> () -> Void {
        let id = UUID()
        watchers[id] = changed
        return { [weak self] in self?.watchers.removeValue(forKey: id) }
    }

    /// The marks changed.
    func change() { for w in Array(watchers.values) { w() } }
    var watching: Int { watchers.count }

    /// The clock runs until nothing waits — or for `ms`, ending there.
    func run(for ms: Double? = nil) {
        let end = ms.map { now + $0 } ?? .infinity
        while let i = timers.indices.min(by: { (timers[$0].at, timers[$0].seq) < (timers[$1].at, timers[$1].seq) }),
              timers[i].at <= end {
            let t = timers.remove(at: i)
            now = max(now, t.at)
            t.run()
        }
        if ms != nil { now = end }
    }
}

private func frame(_ y: Double) -> AppGuide.Rect { AppGuide.Rect(x: 20, y: y, width: 200, height: 44) }

private func button(_ id: Int, _ name: String, y: Double = 600, tap: Bool = true, route: String? = nil) -> AppGuide.Target {
    AppGuide.Target(id: id, name: name, role: .button, frame: frame(y), route: route, tap: tap)
}

private func field(_ id: Int, _ name: String, y: Double = 200, text: String = "") -> AppGuide.Target {
    AppGuide.Target(id: id, name: name, role: .textbox, frame: frame(y), text: text, type: true)
}

private func sizes(_ id: Int, y: Double = 300) -> AppGuide.Target {
    AppGuide.Target(id: id, name: "Size", role: .combobox, frame: frame(y), options: ["Small", "Medium", "Large"], chosen: "Small", choose: true)
}

@MainActor
@Suite struct AppGuideRunnerTests {
    /// One action, run to its end on the screen's clock: every answer it gave.
    private func answers(_ screen: FakeGuideScreen, _ name: String, _ args: [String: Any], allow: AppGuide.Allow = .all) -> [GraineActionResult] {
        let runner = AppGuideRunner(screen: screen, allow: allow)
        var got: [GraineActionResult] = []
        runner.run(name, args) {
            got.append($0)
            screen.sent.append($0.message)
        }
        withExtendedLifetime(runner) { screen.run() }
        return got
    }

    private func answer(_ screen: FakeGuideScreen, _ name: String, _ args: [String: Any], allow: AppGuide.Allow = .all) throws -> GraineActionResult {
        let all = answers(screen, name, args, allow: allow)
        #expect(all.count == 1, "answered exactly once")
        return try #require(all.first)
    }

    private func reason(_ r: GraineActionResult) -> String? { r.data["reason"] as? String }

    // MARK: One action

    @Test func aTapIsAskedShownPressedAndDone() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        let r = try answer(screen, "page_click", ["ref": "e1"])
        #expect(r.status == .ok)
        #expect(r.data["ref"] as? String == "e1" && r.data["name"] as? String == "Continue")
        #expect(screen.vetoAsked.map(\.name) == ["page_click"] && screen.vetoAsked.first?.target == "Continue")
        #expect(screen.vetoAsked.first?.screen == "checkout", "the veto hears the screen the app set")
        #expect(screen.asides == ["page_click"] && screen.uncovered == [1], "the chat steps aside once it is allowed, wherever it stands")
        #expect(screen.shows.count == 1 && screen.shows[0].doing == .tap && screen.shows[0].press)
        #expect(screen.tapped == [1])
        #expect(screen.rests == 1, "the buddy rests on what it did")
    }

    @Test func theVetoSaysNoAndNothingMoves() throws {
        let screen = FakeGuideScreen([button(1, "Pay now")])
        screen.veto = { _, done in done(false) }
        let r = try answer(screen, "page_click", ["ref": "e1"])
        #expect(r.status == .refused && reason(r) == "vetoed")
        #expect(r.data["ref"] as? String == "e1" && r.data["name"] as? String == "Pay now")
        #expect(screen.shows.isEmpty && screen.tapped.isEmpty && screen.asides.isEmpty, "nothing shown, nothing done, the chat stays")
    }

    @Test func aVetoThatNeverAnswersIsANoAfterTwoSeconds() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        screen.veto = { _, _ in }
        let runner = AppGuideRunner(screen: screen, allow: .all)
        var got: [GraineActionResult] = []
        runner.run("page_click", ["ref": "e1"]) { got.append($0) }
        withExtendedLifetime(runner) {
            screen.run(for: 1_999)
            #expect(got.isEmpty, "still waiting for the app")
            screen.run(for: 1)
        }
        #expect(got.count == 1 && got.first.flatMap { reason($0) } == "vetoed")
        #expect(screen.tapped.isEmpty && screen.shows.isEmpty)
    }

    @Test func aLateYesAfterTheTwoSecondsChangesNothing() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        var later: ((Bool) -> Void)?
        screen.veto = { _, done in later = done }
        let runner = AppGuideRunner(screen: screen, allow: .all)
        var got: [GraineActionResult] = []
        runner.run("page_click", ["ref": "e1"]) { got.append($0) }
        withExtendedLifetime(runner) {
            screen.run(for: 2_500)
            later?(true)
            screen.run()
        }
        #expect(got.count == 1 && reason(got[0]) == "vetoed")
        #expect(screen.tapped.isEmpty)
    }

    @Test func refusalsComeBeforeTheVetoInTheWebsitesOrder() throws {
        var secret = field(1, "Card number")
        secret.protected = true
        var hidden = button(2, "Later")
        hidden.shown = false
        var off = button(3, "Submit")
        off.disabled = true
        let untappable = button(4, "Delete account", tap: false)
        let screen = FakeGuideScreen([secret, hidden, off, untappable, field(5, "Note")])
        #expect(reason(try answer(screen, "page_fill", ["ref": "e1", "value": "4111"])) == "protected")
        #expect(reason(try answer(screen, "page_fill", ["ref": "e5", "value": "hi"], allow: AppGuide.Allow(click: true))) == "not_allowed")
        #expect(reason(try answer(screen, "page_click", ["ref": "e2"])) == "hidden")
        #expect(reason(try answer(screen, "page_click", ["ref": "e3"])) == "disabled")
        #expect(reason(try answer(screen, "page_click", ["ref": "e4"])) == "not_allowed")
        #expect(reason(try answer(screen, "page_click", ["ref": "e9"])) == "not_found")
        #expect(screen.vetoAsked.isEmpty, "the app is never asked about what the guide won't do")
        #expect(screen.shows.isEmpty && screen.tapped.isEmpty)
    }

    @Test func aTouchOfThePersonsOwnWhileItFliesStopsTheTap() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        screen.whileFlying = { screen.touches += 1 }
        let r = try answer(screen, "page_click", ["ref": "e1"])
        #expect(r.status == .refused && reason(r) == "taken_over")
        #expect(screen.tapped.isEmpty, "nothing is done once the person took over")
    }

    @Test func pointingIsNotStoppedByATouch() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        screen.whileFlying = { screen.touches += 1 }
        let r = try answer(screen, "page_point", ["ref": "e1"])
        #expect(r.status == .ok, "only acting gives way")
        #expect(screen.shows.first?.press == false)
    }

    @Test func anElementThatLeftWhileItFlewIsGone() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        screen.whileFlying = { screen.targets[0].shown = false }
        let r = try answer(screen, "page_click", ["ref": "e1"])
        #expect(r.status == .refused && reason(r) == "gone")
        #expect(screen.tapped.isEmpty)
    }

    @Test func typingGoesAFewCharactersATick() throws {
        let screen = FakeGuideScreen([field(1, "Your name")])
        let r = try answer(screen, "page_fill", ["ref": "e1", "value": "Ava Shah"])
        #expect(r.status == .ok)
        #expect(screen.typed.count > 1, "a person's pace, not all at once")
        #expect(screen.targets[0].text == "Ava Shah")
        #expect(screen.shows.first?.doing == .type)
    }

    @Test func typingUnderReduceMotionIsAtOnce() throws {
        let screen = FakeGuideScreen([field(1, "Your name")])
        screen.reduced = true
        let r = try answer(screen, "page_fill", ["ref": "e1", "value": "Ava Shah"])
        #expect(r.status == .ok)
        #expect(screen.typed == ["Ava Shah"])
    }

    @Test func thePersonChangingTheFieldStopsTheTyping() throws {
        let screen = FakeGuideScreen([field(1, "Your name")])
        screen.afterTyping = { n in if n == 1 { screen.targets[0].text = "Mine" } }
        let r = try answer(screen, "page_fill", ["ref": "e1", "value": "Ava Shah"])
        #expect(r.status == .refused && reason(r) == "taken_over")
        #expect(screen.typed.count == 1, "not a character more")
        #expect(screen.targets[0].text == "Mine", "what they typed stays")
    }

    @Test func aChoiceThatCannotBeMadeOrIsMadeAlreadyIsAnsweredBeforeAnythingMoves() throws {
        let alerts = AppGuide.Target(id: 2, name: "Alerts", role: .switch, frame: frame(400), on: true, choose: true)
        let screen = FakeGuideScreen([sizes(1), alerts])
        let same = try answer(screen, "page_select", ["ref": "e2", "option": "on"])
        #expect(same.status == .ok, "a switch already on is on")
        #expect(screen.vetoAsked.isEmpty && screen.shows.isEmpty)
        let missing = try answer(screen, "page_select", ["ref": "e1", "option": "Huge"])
        #expect(reason(missing) == "not_found")
        #expect(screen.vetoAsked.isEmpty && screen.shows.isEmpty)
        let r = try answer(screen, "page_select", ["ref": "e1", "option": "LARGE"])
        #expect(r.status == .ok)
        #expect(screen.targets[0].chosen == "Large", "a list's option by its words, in any case")
        #expect(screen.shows.count == 1 && screen.shows[0].doing == .choose)
        let off = try answer(screen, "page_select", ["ref": "e2", "option": "off"])
        #expect(off.status == .ok && screen.targets[1].on == false)
    }

    private func alerts(_ id: Int, on: Bool = false) -> AppGuide.Target {
        AppGuide.Target(id: id, name: "Alerts", role: .switch, frame: frame(400), on: on, choose: true)
    }

    @Test func aChoiceTheAppShowsOnItsNextFrameIsMade() throws {
        let screen = FakeGuideScreen([alerts(1), sizes(2)])
        screen.choosing = { i, choice in
            screen.guideAfter(16) {
                if case .on(let on) = choice { screen.targets[i].on = on }
                if case .index(let k) = choice { screen.targets[i].chosen = screen.targets[i].options?[k] }
            }
        }
        let turned = try answer(screen, "page_select", ["ref": "e1", "option": "on"])
        #expect(turned.status == .ok && turned.message == "Turned “Alerts” on.")
        let chose = try answer(screen, "page_select", ["ref": "e2", "option": "Medium"])
        #expect(chose.status == .ok && chose.message == "Chose “Medium” in “Size”.")
    }

    @Test func aChoiceTheAppPutsBackOrIgnoresDidNotChangeAnything() throws {
        let screen = FakeGuideScreen([alerts(1), sizes(2)])
        screen.choosing = { i, choice in
            // The switch turns, and the app turns it back; the list never moves.
            guard case .on(let on) = choice else { return }
            screen.targets[i].on = on
            screen.guideAfter(50) { screen.targets[i].on = !on }
        }
        let turned = try answer(screen, "page_select", ["ref": "e1", "option": "on"])
        #expect(turned.status == .error && turned.message == "“Alerts” didn't change.")
        let chose = try answer(screen, "page_select", ["ref": "e2", "option": "Medium"])
        #expect(chose.status == .error && chose.message == "“Size” didn't change.")
    }

    @Test func aChoiceThatClosesItsSheetIsMade() throws {
        let screen = FakeGuideScreen([sizes(1), button(2, "Continue")])
        screen.choosing = { _, _ in screen.guideAfter(30) { screen.targets.removeFirst() } }
        let r = try answer(screen, "page_select", ["ref": "e1", "option": "Large"])
        #expect(r.status == .ok && r.message == "Chose “Large” in “Size”.")
    }

    @Test func aRadioButtonThatDoesNotSayItIsChosenWasTapped() throws {
        let monthly = AppGuide.Target(id: 1, name: "Monthly", role: .radio, frame: frame(300), tap: true, choose: true)
        let screen = FakeGuideScreen([monthly])
        screen.choosing = { _, _ in }
        #expect(try answer(screen, "page_select", ["ref": "e1", "option": "on"]).message == "Tapped “Monthly”.")
        screen.choosing = { i, _ in screen.guideAfter(16) { screen.targets[i].selected = true } }
        #expect(try answer(screen, "page_select", ["ref": "e1", "option": "on"]).message == "Chose “Monthly”.")
    }

    @Test func aFieldThatWritesItsOwnWayOnItsNextFrameIsNotThePerson() throws {
        let screen = FakeGuideScreen([field(1, "Promo code")])
        screen.afterTyping = { _ in screen.guideAfter(16) { screen.targets[0].text = screen.targets[0].text?.uppercased() } }
        let r = try answer(screen, "page_fill", ["ref": "e1", "value": "save-20 now"])
        #expect(r.status == .ok && r.message == "Typed into “Promo code”.")
        #expect(screen.targets[0].text == "SAVE-20 NOW")
    }

    @Test func aFieldThatRefusesTheTextAMomentLaterDidNotTakeIt() throws {
        let screen = FakeGuideScreen([field(1, "Promo code")])
        screen.reduced = true
        screen.afterTyping = { _ in screen.guideAfter(16) { screen.targets[0].text = "" } }
        let r = try answer(screen, "page_fill", ["ref": "e1", "value": "save20"])
        #expect(r.status == .error && r.message == "“Promo code” didn't take that value.")
        // The person's own words, put there as the last letter went in, are theirs.
        screen.afterTyping = { _ in screen.guideAfter(16) { screen.targets[0].text = "Mine"; screen.touches += 1 } }
        let taken = try answer(screen, "page_fill", ["ref": "e1", "value": "save20"])
        #expect(reason(taken) == "taken_over" && screen.targets[0].text == "Mine")
    }

    @Test func aCodeThatSubmitsItselfWithItsLastDigitIsTyped() throws {
        let screen = FakeGuideScreen([field(1, "Delivery code"), button(2, "Continue")])
        screen.afterTyping = { _ in if screen.targets[0].text == "4821" { screen.guideAfter(16) { screen.targets.removeFirst() } } }
        let r = try answer(screen, "page_fill", ["ref": "e1", "value": "4821"])
        #expect(r.status == .ok && r.message == "Typed into “Delivery code”.")
    }

    @Test func readingNeverMovesTheChat() throws {
        var total = AppGuide.Target(id: 1, name: "Total", role: .region, frame: frame(100), text: "₹1,240")
        total.readable = true
        let screen = FakeGuideScreen([total])
        let r = try answer(screen, "page_read", ["ref": "e1"])
        #expect(r.status == .ok && r.data["text"] as? String == "₹1,240")
        #expect(screen.asides.isEmpty && screen.uncovered.isEmpty, "page_read shows the person nothing")
    }

    @Test func highlightAndScrollNeedNoFlight() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        #expect(try answer(screen, "page_highlight", ["ref": "e1"]).status == .ok)
        #expect(screen.highlights == [1])
        #expect(try answer(screen, "page_scroll", ["ref": "e1"]).status == .ok)
        #expect(screen.shows.isEmpty)
    }

    @Test func aHighlightBringsItsNoteAndAStepNever() throws {
        let screen = FakeGuideScreen([button(1, "Continue"), button(2, "Compare", y: 300)])
        let r = try answer(screen, "page_highlight", ["ref": "e1", "note": "  Takes you\nto payment "])
        #expect(r.status == .ok && r.message == "Highlighted “Continue” with the note “Takes you to payment”.")
        #expect(try answer(screen, "page_highlight", ["ref": "e2", "note": 7]).message == "Highlighted “Compare”.")
        #expect(screen.highlights == [1, 2] && screen.notes == ["Takes you to payment", ""])
        let steps: [[String: Any]] = [["action": "highlight", "ref": "e1", "note": "Never read"], ["action": "highlight", "ref": "e2"]]
        #expect(try answer(screen, "page_steps", ["steps": steps]).status == .ok)
        #expect(screen.notes == ["Takes you to payment", "", "", ""], "the next step would take a note away before it is read")
    }

    @Test func theAppsVetoSeesTheNote() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        screen.veto = { action, answer in answer(action.arguments["note"] as? String != "Not this one") }
        #expect(reason(try answer(screen, "page_highlight", ["ref": "e1", "note": "Not this one"])) == "vetoed")
        #expect(screen.highlights.isEmpty)
        #expect(try answer(screen, "page_highlight", ["ref": "e1", "note": "This one"]).status == .ok)
    }

    @Test func theScreenItselfScrollsAndIsRead() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        let down = try answer(screen, "page_scroll", ["direction": "down"])
        #expect(down.status == .ok && screen.scrolledScreen == [.down])
        let read = try answer(screen, "page_read", [:])
        #expect(read.status == .ok)
        let nowhere = try answer(screen, "page_scroll", [:])
        #expect(nowhere.status == .refused && reason(nowhere) == "unsupported")
    }

    // MARK: The lists the marks are in

    /// A mark that can move its list.
    private func item(_ id: Int, _ name: String, y: Double) -> AppGuide.Target {
        var t = button(id, name, y: y)
        t.scrolls = true
        return t
    }

    @Test func theScreensMainListIsMovedAndTheMarksAreNotAsked() throws {
        let screen = FakeGuideScreen([item(1, "Shoes", y: 300)])
        screen.movers = [1: { $0 }]
        #expect(try answer(screen, "page_scroll", ["direction": "down"]).message == "Scrolled down.")
        #expect(screen.scrolledScreen == [.down] && screen.asked.isEmpty)
        // It is at its end: the list the mark is in goes on.
        screen.listMoves = false
        #expect(try answer(screen, "page_scroll", ["direction": "down"]).status == .ok)
        #expect(screen.scrolledScreen == [.down, .down] && screen.asked.map(\.id) == [1])
    }

    @Test func aSmallScrollViewComesAfterTheListsTheMarksAreIn() throws {
        let screen = FakeGuideScreen([item(1, "Shoes", y: 300)])
        screen.list = AppGuide.Rect(x: 20, y: 200, width: 350, height: 120)
        screen.movers = [1: { $0 }]
        #expect(try answer(screen, "page_scroll", ["direction": "up"]).status == .ok)
        #expect(screen.asked.map(\.id) == [1] && screen.scrolledScreen.isEmpty)
        screen.movers = [1: { _ in 0 }]
        #expect(try answer(screen, "page_scroll", ["direction": "up"]).status == .ok)
        #expect(screen.scrolledScreen == [.up])
    }

    @Test func aMarkInNoListGoesNowhereAndTheNextIsAsked() throws {
        let screen = FakeGuideScreen([item(1, "Back", y: 50), item(2, "Shoes", y: 300), item(3, "Pay", y: 780), button(4, "Help", y: 700)])
        screen.list = nil
        var top = 0.0
        screen.movers = [1: { _ in 0 }, 3: { _ in 0 }, 2: { points in
            // 300 points of list are left below.
            let went = min(points, 300 - top)
            top += went
            return went
        }]
        let r = try answer(screen, "page_scroll", ["direction": "down"])
        #expect(r.status == .ok && r.message == "Scrolled down.")
        #expect(top == 300)
        // The lowest first; then again for what is left, until none of them goes anywhere.
        #expect(screen.asked.map(\.id) == [3, 2, 3, 2, 1])
        #expect(abs(screen.asked[0].points - 844 * 0.6) < 0.01 && abs(screen.asked[3].points - (844 * 0.6 - 300)) < 0.01)
        #expect(screen.touches == 0 && screen.shows.isEmpty)
    }

    @Test func toTheBottomGoesOnWithTheMarksOnTheScreenThen() throws {
        let screen = FakeGuideScreen([item(1, "Item 1", y: 600)])
        screen.list = nil
        // Each goes until it leaves the screen, and the next comes in with it.
        for id in 1...6 {
            screen.movers[id] = { [unowned screen] points in
                guard id < 6 else { return 0 }
                screen.targets = [self.item(id + 1, "Item \(id + 1)", y: 600)]
                return min(points, 700)
            }
        }
        #expect(try answer(screen, "page_scroll", ["direction": "bottom"]).message == "Scrolled to the bottom.")
        #expect(screen.asked.map(\.id) == [1, 2, 3, 4, 5, 6])
        // A list that never ends is left after twenty.
        let endless = FakeGuideScreen([item(1, "Video", y: 600)])
        endless.list = nil
        endless.movers = [1: { _ in 40 }]
        #expect(try answer(endless, "page_scroll", ["direction": "bottom"]).status == .ok)
        #expect(endless.asked.count == 20)
    }

    @Test func aMarkThatNeverAnswersHoldsNothingUp() throws {
        let screen = FakeGuideScreen([item(1, "Shoes", y: 300)])
        screen.list = nil
        screen.movers = [1: { _ in nil }]
        let r = try answer(screen, "page_scroll", ["direction": "down"])
        #expect(r.status == .refused && r.message == "There is nothing to scroll that way on this screen.")
        #expect(screen.guideNowMs() == 3_000)
    }

    @Test func aTouchOfThePersonsOwnEndsTheScroll() throws {
        let screen = FakeGuideScreen([item(1, "Shoes", y: 300)])
        screen.list = nil
        screen.movers = [1: { [unowned screen] _ in
            screen.touches += 1
            return 100
        }]
        #expect(try answer(screen, "page_scroll", ["direction": "down"]).status == .ok, "it did go 100")
        #expect(screen.asked.count == 1)
    }

    @Test func nothingThatScrollsIsSaidAtOnce() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        screen.list = nil
        let r = try answer(screen, "page_scroll", ["direction": "top"])
        #expect(r.status == .refused && reason(r) == "unsupported")
        #expect(screen.guideNowMs() < 3_000 && screen.asked.isEmpty)
    }

    @Test func opensAScreenThroughTheAppsRouter() throws {
        let screen = FakeGuideScreen([button(1, "Settings", route: "/settings")])
        let none = try answer(screen, "page_navigate", ["to": "Settings"])
        #expect(reason(none) == "not_allowed", "no router: the guide opens nothing")
        screen.router = { $0 == "/settings" }
        let r = try answer(screen, "page_navigate", ["to": "settings"])
        #expect(r.status == .ok && r.data["to"] as? String == "/settings", "a mark's name finds its route")
        #expect(screen.asides == ["page_navigate"])
        let unknown = try answer(screen, "page_navigate", ["to": "/nowhere"])
        #expect(reason(unknown) == "not_a_page")
        let notAllowed = try answer(screen, "page_navigate", ["to": "/settings"], allow: AppGuide.Allow(click: true))
        #expect(reason(notAllowed) == "not_allowed")
    }

    @Test func aNameTheGuideDoesNotKnowIsUnsupported() throws {
        let r = try answer(FakeGuideScreen([]), "page_dance", [:])
        #expect(r.status == .refused && reason(r) == "unsupported")
    }

    // MARK: Several steps (§10.6)

    @Test func stepsRunInOrderInOneAnswer() throws {
        let screen = FakeGuideScreen([button(1, "Continue"), field(2, "Your name")])
        let r = try answer(screen, "page_steps", ["steps": [
            ["action": "fill", "ref": "e2", "value": "Ava"],
            ["action": "click", "ref": "e1"],
        ]])
        #expect(r.status == .ok)
        #expect(r.data["done"] as? Int == 2 && r.data["of"] as? Int == 2)
        #expect(screen.targets[1].text == "Ava" && screen.tapped == [1])
        #expect(screen.vetoAsked.map(\.name) == ["page_fill", "page_click"], "each step is asked of the veto")
        #expect(screen.answersBegun == 1, "one answer, however many steps: a chat of the app's own is asked once")
        #expect(screen.asides == ["page_fill", "page_click"], "each step that shows something steps the chat aside")
        _ = try answer(screen, "page_point", ["ref": "e1"])
        #expect(screen.answersBegun == 2, "the next request is a new answer")
    }

    @Test func aTouchBetweenStepsEndsThemAsTaken() throws {
        let screen = FakeGuideScreen([button(1, "Continue"), field(2, "Your name")])
        screen.afterRest = { screen.touches += 1 }
        let r = try answer(screen, "page_steps", ["steps": [
            ["action": "fill", "ref": "e2", "value": "Ava"],
            ["action": "click", "ref": "e1"],
        ]])
        #expect(r.status == .refused && reason(r) == "taken_over")
        #expect(r.data["done"] as? Int == 1 && (r.data["left"] as? [Int]) == [2])
        #expect(screen.tapped.isEmpty)
    }

    @Test func aStepTakenOverEndsThemAsTakenThere() throws {
        let screen = FakeGuideScreen([button(1, "Continue"), field(2, "Your name")])
        screen.whileFlying = { if screen.shows.count == 2 { screen.touches += 1 } }
        let r = try answer(screen, "page_steps", ["steps": [
            ["action": "point", "ref": "e2"],
            ["action": "click", "ref": "e1"],
        ]])
        #expect(r.status == .refused && reason(r) == "taken_over")
        #expect(r.data["done"] as? Int == 1)
        #expect(screen.tapped.isEmpty)
    }

    @Test func aStepThatCannotBeDoneStopsTheRest() throws {
        var off = button(1, "Submit")
        off.disabled = true
        let screen = FakeGuideScreen([off, field(2, "Your name")])
        let r = try answer(screen, "page_steps", ["steps": [
            ["action": "fill", "ref": "e2", "value": "Ava"],
            ["action": "click", "ref": "e1"],
            ["action": "point", "ref": "e2"],
        ]])
        #expect(r.status == .refused && reason(r) == "disabled")
        #expect(r.data["done"] as? Int == 1 && (r.data["left"] as? [Int]) == [3])
    }

    @Test func aTapThatMayOpenAnotherScreenEndsTheSteps() throws {
        let screen = FakeGuideScreen([button(1, "Plans", route: "/plans"), field(2, "Your name")])
        let r = try answer(screen, "page_steps", ["steps": [
            ["action": "click", "ref": "e1"],
            ["action": "fill", "ref": "e2", "value": "Ava"],
        ]])
        #expect(r.status == .ok && (r.data["left"] as? [Int]) == [2])
        #expect(screen.typed.isEmpty, "the rest wait for the next screen")
    }

    @Test func stepsStillGoingAtFiveSecondsAreLate() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        screen.showsHang = true
        let all = answers(screen, "page_steps", ["steps": [["action": "click", "ref": "e1"]]])
        #expect(all.count == 1 && all.first?.status == .error && all.first.flatMap { reason($0) } == "late")
        #expect(screen.now == AppGuide.Steps.guardMs)
    }

    @Test func tooManyStepsAreRefusedWhole() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        let nine = Array(repeating: ["action": "point", "ref": "e1"] as [String: Any], count: 9)
        let r = try answer(screen, "page_steps", ["steps": nine])
        #expect(r.status == .refused && screen.shows.isEmpty)
    }

    // MARK: The screen, read back

    /// The ring's way to the element: the tap comes at its end.
    private let toTheTap = 600.0

    /// The tap opens another screen: one is on its way in, and there `ms` after the tap.
    private func opens(_ next: GraineScreen, in ms: Double, on screen: FakeGuideScreen) {
        screen.tapping = { [unowned screen] in
            screen.guideAfter(30) { screen.arriving = true }
            screen.guideAfter(ms) {
                screen.arriving = false
                screen.screenNow = next
                screen.targets = [button(20, "Pay now", y: 700)]
            }
        }
    }

    /// An action of a runner that goes on, on a clock the test moves: what it answers, as it answers.
    private final class Asked {
        let screen: FakeGuideScreen
        private(set) var runner: AppGuideRunner?
        private(set) var got: [GraineActionResult] = []

        init(_ screen: FakeGuideScreen) {
            self.screen = screen
            runner = AppGuideRunner(screen: screen, allow: .all)
        }

        func ask(_ name: String, _ args: [String: Any]) {
            runner?.run(name, args) { [self] r in
                got.append(r)
                screen.sent.append(r.message)
            }
        }

        func letGo() { runner = nil }
    }

    @Test func aTapThatOpensAScreenIsAnsweredOnceThatIsThere() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        screen.begin()
        opens(GraineScreen(screen: "payment", title: "Pay ₹499"), in: 400, on: screen)
        let asked = Asked(screen)
        asked.ask("page_click", ["ref": "e1"])
        // The next screen is seen at the first look after it came up, and has to rest from there.
        screen.run(for: toTheTap + 400 + AppGuide.ReadBack.stillMs - 1)
        #expect(screen.tapped == [1] && asked.got.isEmpty, "not before it is there, and at rest")
        screen.run(for: AppGuide.ReadBack.lookMs)
        let r = try #require(asked.got.first)
        #expect(r.status == .ok && r.message == "Tapped “Continue”. The screen is now “Pay ₹499”.")
        #expect(r.data as? [String: String] == ["ref": "e1", "name": "Continue", "screen": "payment"])
        #expect(screen.sent == ["the screen payment", r.message], "the agent has the screen before the answer")
        screen.run()
        #expect(asked.got.count == 1)
    }

    @Test func aTapThatChangesNothingIsAnsweredAMomentLaterAndNamesNoScreen() {
        let screen = FakeGuideScreen([button(1, "Continue")])
        screen.begin()
        let asked = Asked(screen)
        asked.ask("page_click", ["ref": "e1"])
        screen.run(for: toTheTap + AppGuide.ReadBack.stillMs - 1)
        #expect(asked.got.isEmpty)
        screen.run(for: 1)
        #expect(asked.got.map(\.message) == ["Tapped “Continue”."])
        #expect(screen.sent == ["Tapped “Continue”."], "nothing new to send")
    }

    @Test func whatATapChangedOnItsOwnScreenIsSentBeforeTheAnswer() throws {
        let screen = FakeGuideScreen([button(1, "Continue"), alerts(2)])
        screen.begin()
        screen.tapping = { [unowned screen] in screen.guideAfter(60) { screen.targets[1].on = true } }
        #expect(try answer(screen, "page_click", ["ref": "e1"]).message == "Tapped “Continue”.")
        #expect(screen.sent == ["the screen checkout", "Tapped “Continue”."])
    }

    @Test func aScreenThatNeverRestsIsAnsweredWithinASecond() {
        var left = AppGuide.Target(id: 2, name: "Seconds left", role: .region, frame: frame(100), text: "0")
        left.readable = true
        let screen = FakeGuideScreen([button(1, "Continue"), left])
        var n = 0
        func tick() {
            n += 1
            screen.targets[1].text = "\(n)"
            screen.guideAfter(50) { tick() }
        }
        screen.tapping = { tick() }
        let asked = Asked(screen)
        asked.ask("page_click", ["ref": "e1"])
        screen.run(for: toTheTap + AppGuide.ReadBack.mostMs - 1)
        #expect(asked.got.isEmpty)
        screen.run(for: 1)
        #expect(asked.got.map(\.message) == ["Tapped “Continue”."])
        // So is one still on its way in: a tap that hands the person to another app, say.
        screen.tapping = { [unowned screen] in screen.arriving = true }
        asked.ask("page_click", ["ref": "e1"])
        screen.run(for: toTheTap + AppGuide.ReadBack.mostMs)
        #expect(asked.got.count == 2 && asked.got.last?.status == .ok)
    }

    @Test func anAppThatReportsNoScreenHasItsMarksReadBack() {
        let screen = FakeGuideScreen([button(1, "Continue"), alerts(2)])
        screen.screenNow = nil
        screen.begin()
        screen.tapping = { [unowned screen] in screen.guideAfter(60) { screen.targets[1].on = true } }
        let asked = Asked(screen)
        asked.ask("page_click", ["ref": "e1"])
        screen.run(for: toTheTap + 60)
        #expect(asked.got.isEmpty)
        screen.run()
        #expect(asked.got.map(\.message) == ["Tapped “Continue”."], "no name to give")
        #expect(asked.got.first?.data as? [String: String] == ["ref": "e1", "name": "Continue"])
        #expect(screen.sent == ["the screen nobody named", "Tapped “Continue”."], "what it changed is there first")
    }

    @Test func nothingIsReadBackAfterAnythingButATapOrAnOpenedScreen() {
        var off = button(2, "Submit")
        off.disabled = true
        let screen = FakeGuideScreen([button(1, "Continue"), off])
        let asked = Asked(screen)
        asked.ask("page_point", ["ref": "e1"])
        screen.run(for: toTheTap)
        #expect(asked.got.map(\.message) == ["Pointing at “Continue”."])
        asked.ask("page_click", ["ref": "e2"])
        #expect(asked.got.last?.status == .refused, "not a tap that ran: at once")
    }

    @Test func theScreenThePersonMovedOnToIsNamedByAnyAnswer() {
        let screen = FakeGuideScreen([button(1, "Continue")])
        screen.begin()
        let asked = Asked(screen)
        asked.ask("page_point", ["ref": "e1"])
        screen.run(for: 300)
        screen.screenNow = GraineScreen(screen: "help")
        screen.run(for: 300)
        #expect(asked.got.last?.message == "Pointing at “Continue”. The screen is now “help”.")
        screen.screenNow = GraineScreen(screen: "help", title: "Help centre")
        asked.ask("page_click", ["ref": "e99"])
        #expect(asked.got.last?.message == "There is no “e99” on this screen.", "one that was there when it was asked isn't news")
        #expect(screen.sent == ["the screen help", asked.got[0].message, "the screen help", asked.got[1].message])
    }

    @Test func aScreenTheRouterOpensIsReadBack() throws {
        let screen = FakeGuideScreen([button(1, "Settings", route: "/settings")])
        screen.begin()
        screen.router = { [unowned screen] _ in
            screen.guideAfter(80) { screen.screenNow = GraineScreen(screen: "settings", title: "Settings") }
            return true
        }
        let r = try answer(screen, "page_navigate", ["to": "/settings"])
        #expect(r.message == "Opened “/settings”. The screen is now “Settings”.")
        #expect(r.data as? [String: String] == ["to": "/settings", "screen": "settings"])
        #expect(screen.sent == ["the screen settings", r.message])
    }

    @Test func severalStepsReadTheScreenBackOnce() throws {
        let screen = FakeGuideScreen([button(1, "Continue"), field(2, "Your name")])
        screen.begin()
        opens(GraineScreen(screen: "payment", title: "Payment"), in: 300, on: screen)
        let r = try answer(screen, "page_steps", ["steps": [
            ["action": "fill", "ref": "e2", "value": "Riya"],
            ["action": "click", "ref": "e1"],
        ]])
        #expect(r.message == "Did all 2 steps. Typed into “Your name”. Tapped “Continue”. The screen is now “Payment”.")
        #expect(screen.sent == ["the screen payment", r.message])
    }

    @Test func goingOffWhileTheScreenIsReadBackAnswersWhatWasDone() {
        let screen = FakeGuideScreen([button(1, "Continue")])
        opens(GraineScreen(screen: "payment", title: "Payment"), in: 100, on: screen)
        let asked = Asked(screen)
        asked.ask("page_click", ["ref": "e1"])
        screen.run(for: toTheTap + 110)
        #expect(asked.got.isEmpty)
        asked.letGo()
        screen.run()
        #expect(asked.got.map(\.message) == ["Tapped “Continue”. The screen is now “Payment”."])
    }

    // MARK: What stays to be read beside a typed answer

    @Test func inATypedConversationWhatWasShownStays() throws {
        let screen = FakeGuideScreen([button(1, "Continue"), field(2, "Your name"), alerts(3)])
        screen.typedChat = true
        for (name, args) in [
            ("page_point", ["ref": "e1"]), ("page_highlight", ["ref": "e1", "note": "Free above ₹999"]), ("page_read", ["ref": "e1"]),
            ("page_click", ["ref": "e1"]), ("page_fill", ["ref": "e2", "value": "Riya"]), ("page_select", ["ref": "e3", "option": "on"]),
        ] {
            #expect(try answer(screen, name, args).status == .ok, "\(name)")
        }
        let stay = AppGuide.Motion.stayMs, rest = AppGuide.Motion.restMs
        #expect(screen.stayed.map(\.stayMs) == [stay, stay, 0, 0, 0, 0])
        #expect(screen.stayed.map(\.ms) == [rest, AppGuide.highlightMs("Free above ₹999"), rest, rest, rest, rest], "each its own time first")
        // On a call the agent's voice goes with it: nothing stays.
        screen.typedChat = false
        _ = try answer(screen, "page_point", ["ref": "e1"])
        _ = try answer(screen, "page_highlight", ["ref": "e1"])
        #expect(screen.stayed.suffix(2).map(\.stayMs) == [0, 0])
    }
}

// MARK: - In the SDK: the dashboard's switch, the context, the actions

@MainActor
@Suite struct AppGuideInTheSdkTests {
    private let appGuide: [String: Any] = ["version": 1, "name": "Ava", "color": "#E11D48", "allow": ["click": true, "fill": true]]

    private func rig(_ screen: FakeGuideScreen) -> PlatformRig {
        let rig = PlatformRig()
        rig.graine.guideScreenMaker = { _, _ in screen }
        return rig
    }

    @Test func theSettingsAreReadLeniently() {
        #expect(AppGuideSettings.parse(appGuide) == AppGuideSettings(name: "Ava", color: "#E11D48", allow: AppGuide.Allow(click: true, fill: true)))
        #expect(AppGuideSettings.parse(["version": 2, "name": "Ava"]) == nil, "another version is not this SDK's")
        #expect(AppGuideSettings.parse(nil) == nil)
        let plain = AppGuideSettings.parse(["version": 1, "name": "  ", "color": "red", "allow": ["click": "yes", "navigate": true]])
        #expect(plain == AppGuideSettings(name: "Guide", color: "", allow: AppGuide.Allow(navigate: true)), "only true allows")
        let long = AppGuideSettings.parse(["version": 1, "name": String(repeating: "a", count: 40)])
        #expect(long?.name.count == 24)
    }

    @Test func onItRegistersTheAllowedActionsAndSendsTheScreen() throws {
        let screen = FakeGuideScreen([button(1, "Continue"), field(2, "Your name")])
        let rig = rig(screen)
        defer { rig.sandbox.clean() }
        rig.session(["appGuide": appGuide])
        #expect(rig.graine.guideSettings?.name == "Ava")
        let names = rig.graine.checkActions().undeclared + rig.graine.checkActions().usable
        #expect(Set(names) == Set(["page_point", "page_highlight", "page_scroll", "page_read", "page_click", "page_fill", "page_steps"]))
        rig.graine.setScreen(GraineScreen(screen: "signup"))
        let frame = try #require(rig.graine.currentContextFrame())
        let context = try #require(frame["context"] as? [String: Any])
        let page = try #require(context["page"] as? [String: Any])
        let elements = try #require(page["elements"] as? [[String: Any]])
        #expect(elements.map { $0["ref"] as? String } == ["e2", "e1"], "in reading order")
        #expect(page["path"] == nil, "a screen has no path")
        #expect(screen.watching == 1, "the SDK watches the marks")
    }

    @Test func aScreensOwnListKeepsTheGuidesActionsBesideIt() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        let rig = rig(screen)
        defer { rig.sandbox.clean() }
        _ = rig.graine.registerAction("apply_coupon") { _ in .ok() }
        rig.session(["appGuide": appGuide])
        rig.graine.setScreen(GraineScreen(screen: "cart", availableActions: ["apply_coupon"]))
        let frame = try #require(rig.graine.currentContextFrame())
        let available = try #require(frame["availableActions"] as? [String])
        #expect(available.first == "apply_coupon")
        #expect(available.contains("page_click") && available.contains("page_steps"))
    }

    @Test func nothingMarkedSendsNoPage() throws {
        let rig = rig(FakeGuideScreen([]))
        defer { rig.sandbox.clean() }
        rig.session(["appGuide": appGuide])
        rig.graine.setScreen(GraineScreen(screen: "home"))
        let context = try #require(rig.graine.currentContextFrame()?["context"] as? [String: Any])
        #expect(context["page"] == nil)
    }

    @Test func theAgentsActionRunsThroughTheGuide() async throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        let rig = rig(screen)
        defer { rig.sandbox.clean() }
        rig.session(["appGuide": appGuide])
        var got: GraineActionResult?
        rig.graine.executeAction(name: "page_click", arguments: ["ref": "e1"]) { got = $0 }
        for _ in 0..<50 where got == nil {
            await Task.yield()
            screen.run()
        }
        #expect(got?.status == .ok)
        #expect(screen.tapped == [1])
    }

    @Test func aChangeOfTheMarksSendsTheScreenAgain() async throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        let rig = rig(screen)
        defer { rig.sandbox.clean() }
        rig.session(["appGuide": appGuide])
        rig.graine.setScreen(GraineScreen(screen: "signup"))
        var frames: [[String: Any]] = []
        let stop = rig.graine.onContext { frames.append($0) }
        defer { stop() }
        let before = frames.count
        screen.targets.append(field(2, "Your name"))
        screen.change()
        for _ in 0..<30 where frames.count == before { try await Task.sleep(nanoseconds: 50_000_000) }
        #expect(frames.count > before, "sent again, within the screen's 400 ms")
        let last = try #require(frames.last?["context"] as? [String: Any])
        #expect(((last["page"] as? [String: Any])?["elements"] as? [Any])?.count == 2)
    }

    private func elements(_ frame: [String: Any]?) -> Int? {
        (((frame?["context"] as? [String: Any])?["page"] as? [String: Any])?["elements"] as? [Any])?.count
    }

    /// Until the 400 ms after the last frame have gone by with nothing waiting for its turn: the next change goes at once.
    private func quiet(_ graine: GraineInApp) async throws {
        var frames = 0, before = -1
        let stop = graine.onContext { _ in frames += 1 }
        defer { stop() }
        while frames != before {
            before = frames
            try await Task.sleep(nanoseconds: 600_000_000)
        }
    }

    @Test func beforeAnAnswerTheScreenGoesAtOnceAndOnlyWhenTheAgentHasNotSeenIt() async throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        let rig = rig(screen)
        defer { rig.sandbox.clean() }
        rig.session(["appGuide": appGuide])
        // The guide coming on sends the marks.
        try await quiet(rig.graine)
        var frames: [[String: Any]] = []
        let stop = rig.graine.onContext { frames.append($0) }
        defer { stop() }
        rig.graine.setScreen(GraineScreen(screen: "signup"))
        #expect(frames.count == 1)
        rig.graine.sendScreenNow()
        #expect(frames.count == 1, "it has this one")
        // Another within 400 ms waits for its turn, and goes now.
        rig.graine.setScreen(GraineScreen(screen: "payment"))
        #expect(frames.count == 1)
        rig.graine.sendScreenNow()
        #expect(frames.count == 2 && (frames.last?["context"] as? [String: Any])?["screen"] as? String == "payment")
        // A mark nobody has told us of yet.
        screen.targets.append(field(2, "Your name"))
        rig.graine.sendScreenNow()
        #expect(frames.count == 3 && elements(frames.last) == 2)
        rig.graine.sendScreenNow()
        #expect(frames.count == 3)
        // Sent early, it isn't sent again when its turn comes; what changes after it is.
        try await Task.sleep(nanoseconds: 600_000_000)
        #expect(frames.count == 3)
        rig.graine.setScreen(GraineScreen(screen: "done"))
        #expect(frames.count == 4, "the pace is free again: at once")
    }

    @Test func inAChatTheScreenATapOpenedGoesBeforeTheAnswer() async throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        let rig = rig(screen)
        defer { rig.sandbox.clean() }
        let graine = rig.graine
        screen.sending = { [weak graine] in graine?.sendScreenNow() }
        rig.session(["appGuide": appGuide])
        graine.setScreen(GraineScreen(screen: "checkout"))
        graine.chat.shown(true)
        let socket = try #require(rig.network.socket)
        socket.open()
        socket.frame(welcome)
        #expect(graine.guideTyped)
        try await quiet(graine)
        socket.clearSent()
        // The app says "loading", then the screen: the second waits for its turn while the answer is on its way.
        screen.tapping = { [unowned screen] in
            for next in [GraineScreen(screen: "loading"), GraineScreen(screen: "payment", title: "Pay ₹499")] {
                graine.setScreen(next)
                screen.screenNow = next
            }
        }
        socket.frame(["type": "app_action", "action": ["action_id": "g1", "name": "page_click", "arguments": ["ref": "e1"]]])
        for _ in 0..<50 where !socket.sentTypes.contains("app_action_result") {
            await Task.yield()
            screen.run()
        }
        #expect(socket.sentTypes == ["app_context", "app_context", "app_action_result"])
        let seen = try #require(socket.sentFrames.dropLast().last?["context"] as? [String: Any])
        #expect(seen["screen"] as? String == "payment")
        let answer = try #require(socket.sentFrames.last)
        #expect(answer["message"] as? String == "Tapped “Continue”. The screen is now “Pay ₹499”.")
        #expect((answer["data"] as? [String: Any])?["screen"] as? String == "payment")
    }

    @Test func offInTheDashboardOrTheAppRegistersNothing() throws {
        let screen = FakeGuideScreen([button(1, "Continue")])
        let off = rig(screen)
        defer { off.sandbox.clean() }
        off.session([:])
        #expect(off.graine.guideSettings == nil)
        #expect(!(off.graine.checkActions().undeclared + off.graine.checkActions().usable).contains("page_click"))

        let graine = GraineInApp(config: GraineConfig(baseUrl: "https://example.invalid", publishableKey: "pk_test", pageGuide: false))
        graine.guideScreenMaker = { _, _ in screen }
        graine.finishSession(.success(GraineSessionConfig.parse(["agentId": "a1", "appGuide": appGuide])))
        #expect(graine.guideSettings == nil, "the app switched it off")
        #expect(graine.checkActions().undeclared.isEmpty && graine.checkActions().usable.isEmpty)
        #expect(screen.watching == 0)
    }

    @Test func theObjectiveCFacadeCarriesTheAppsSwitch() {
        func made(_ pageGuide: Bool? = nil) -> GraineConfig {
            guard let pageGuide else {
                return GraineObjC.config(
                    baseUrl: "https://www.graine.ai", publishableKey: "pk_test_objc", appVersion: nil, debug: false,
                    endOnBackground: true, captureTaps: true, transport: nil, variablesJSON: nil
                )
            }
            return GraineObjC.config(
                baseUrl: "https://www.graine.ai", publishableKey: "pk_test_objc", appVersion: nil, debug: false,
                endOnBackground: true, captureTaps: true, transport: nil, variablesJSON: nil, chatSize: nil,
                chatCloseDelaySeconds: 15, tokenProvider: nil, pageGuide: pageGuide
            )
        }
        #expect(made().pageGuide, "every selector before 0.16.0 leaves it to the dashboard")
        #expect(made(true).pageGuide)
        #expect(!made(false).pageGuide, "Kotlin Multiplatform's GraineConfig(pageGuide = false)")
    }
}

// MARK: - The chat steps aside on a phone (§10.4)

private let welcome: [String: Any] = ["type": "text", "data": "<beginning_of_stream>Hi! How can I help?<end_of_stream>"]

@MainActor
@Suite struct AppGuideChatAsideTests {
    private func onScreen(_ rig: PlatformRig) throws -> FakeSocket {
        rig.session()
        rig.graine.chat.barShows(true)
        rig.graine.chat.shown(true)
        let socket = try #require(rig.network.socket)
        socket.open()
        socket.frame(welcome)
        return socket
    }

    /// What the bar does when the chat folds away or comes back.
    private func follow(_ rig: PlatformRig) {
        let aside = rig.graine.chat.guideAside
        rig.graine.chat.barShows(!aside)
        rig.graine.chat.shown(!aside)
    }

    private func stillUp(_ socket: FakeSocket, _ rig: PlatformRig) -> Bool {
        rig.graine.chat.status == .connected && rig.graine.chat.isOpen && !socket.sent.contains(CallWire.stopFrame)
    }

    @Test func itFoldsAwayAndOneTapBringsItBack() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        _ = try onScreen(rig)
        rig.graine.chat.guideStepAside()
        #expect(rig.graine.chat.guideAside)
        follow(rig)
        rig.graine.chat.guideBringBack()
        #expect(!rig.graine.chat.guideAside)
        follow(rig)
        rig.graine.chat.guideStepAside()
        #expect(!rig.graine.chat.guideAside, "brought back during this answer: it stays")
        rig.graine.chat.send("Go on")
        rig.graine.chat.guideStepAside()
        #expect(rig.graine.chat.guideAside, "something new from the person: the next answer may fold it again")
    }

    @Test func theAppsOwnOpenBringsItBackAndItStaysLikeATapDoes() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        _ = try onScreen(rig)
        rig.graine.chat.guideStepAside()
        follow(rig)
        rig.graine.chat.open()
        #expect(!rig.graine.chat.guideAside)
        follow(rig)
        rig.graine.chat.guideStepAside()
        #expect(!rig.graine.chat.guideAside, "asked for during this answer: it stays")
    }

    @Test func onlyTheBarsChatFolds() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        rig.session()
        rig.graine.chat.shown(true)
        rig.graine.chat.guideStepAside()
        #expect(!rig.graine.chat.guideAside, "a chat in the app's own screen hears onStepAside instead")
    }

    #if os(iOS)
    @Test func aChatThatCoversTheAppFoldsAtAnyWidth() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        _ = try onScreen(rig)
        // No window here: as wide as an iPad's, for all the stage knows.
        _ = GraineGuideStage.shared.stepAside(rig.graine, asked: false)
        #expect(!rig.graine.chat.guideAside, "a window or a panel stands beside the app")
        rig.graine.chat.barCovers = true
        _ = GraineGuideStage.shared.stepAside(rig.graine, asked: false)
        #expect(rig.graine.chat.guideAside)
    }
    #endif

    @Test func foldedAwayTheConversationIsKeptThirtySecondsPastTheGuidesLastAction() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        let socket = try onScreen(rig)
        rig.graine.chat.guideStepAside()
        follow(rig)
        rig.scheduler.advance(20)
        #expect(stillUp(socket, rig), "past the 15-second close delay")
        rig.graine.chat.guideStepAside()
        rig.scheduler.advance(29)
        #expect(stillUp(socket, rig), "the guide's last action keeps it again")
        rig.scheduler.advance(1.1)
        #expect(socket.sent.last == CallWire.stopFrame, "then it is let go as close() lets it go")
        #expect(!rig.graine.chat.disconnected)
    }

    @Test func movingToTheCallForgetsTheFold() throws {
        let rig = PlatformRig()
        defer { rig.sandbox.clean() }
        _ = try onScreen(rig)
        rig.graine.chat.guideStepAside()
        rig.graine.chat.closeConnection()
        #expect(!rig.graine.chat.guideAside)
    }
}
