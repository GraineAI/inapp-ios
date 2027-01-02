import Foundation

/// One of the guide's actions, as the app's veto sees it (contract §10.7): asked before it happens, on the main thread.
public struct GraineGuideAction {
    /// "page_click", "page_fill", …
    public let name: String
    /// The element's ref ("e12"), when the action names one.
    public let ref: String?
    /// The mark's name, when the action names one: what the app called it.
    public let target: String?
    /// The screen the app set (`setScreen`), when there is one.
    public let screen: String?
    /// What the agent asked, as it asked it: `value`, `option`, `to`, `direction`, `note`.
    public let arguments: [String: Any]

    public init(name: String, ref: String?, target: String?, screen: String?, arguments: [String: Any]) {
        self.name = name
        self.ref = ref
        self.target = target
        self.screen = screen
        self.arguments = arguments
    }
}

/**
 * WHAT THE GUIDE NEEDS FROM A SCREEN — its marks as they are now, and a way to show what it does. The iOS
 * screen is GraineGuideStage (UIKit); tests drive the runner with one of their own. Main thread, always.
 */
protocol AppGuideScreen: AnyObject {
    /// The marked elements on screen now, in the screen's points.
    func guideTargets() -> [AppGuide.Target]
    /// The screen's own rectangle, in the same points.
    var guideView: AppGuide.Rect { get }
    /// The highest id handed out so far.
    var guideLastId: Int { get }
    /// How far down the screen's main list the person is, 0–100; nil without one.
    var guideScrolled: Double? { get }
    /// Touches of the person's own — not on the guide's own controls — counted since the start.
    var guideTouches: Int { get }
    /// Reduce Motion is on: typing at once.
    var guideReducedMotion: Bool { get }
    /// How long it takes to reach this element: the ring's way there, or the arrow's flight beside a pointer.
    func guideReachMs(to id: Int) -> Double
    /// A new answer begins: one request of the agent's, however many steps it has. What happens once an answer (a chat
    /// of the app's own asked to step aside) may happen again.
    func guideAnswerBegins()
    /// Before the guide shows the person something: the SDK's chat steps aside where it covers the screen.
    func guideStepAside(for action: String)
    /// The element brought into view by its scroll view; `done` once it is still. `uncovered`: a chat beside the app that
    /// stands on it there folds away.
    func guideBringIntoView(_ id: Int, uncovered: Bool, done: @escaping () -> Void)
    /// The screen's own scroll view, its main list, where it shows now; nil without one.
    var guideList: AppGuide.Rect? { get }
    /// That list scrolled; `done(moved)` once it is still.
    func guideScrollList(_ direction: AppGuide.ScrollDirection, done: @escaping (Bool) -> Void)
    /// The list this mark is in, moved by the mark (down is more than 0); `done` with how far it went once it is still.
    func guideScroll(_ id: Int, by points: Double, done: @escaping (Double) -> Void)
    /// The element shown, and what the guide is doing said beside it (then the tap when `press`); `done(false)` when the
    /// person touched first.
    func guideShow(_ id: Int, doing: AppGuide.Doing?, press: Bool, done: @escaping (Bool) -> Void)
    /// A ring around the element, with a few words of the guide's own beside it ("" for none), for as long as `shows` says.
    func guideHighlight(_ id: Int, note: String, shows: AppGuide.Shows)
    /// It stays on what it showed for as long as `shows` says, then fades.
    func guideRest(_ shows: AppGuide.Shows)
    /// Its tap action run: false when it has none any more.
    func guideTap(_ id: Int) -> Bool
    /// What the field holds now; nil when it is gone.
    func guideText(_ id: Int) -> String?
    /// One tick of typing through the field's own editing — `chunk` replacing all (the first tick) or added at its end.
    /// What the field holds after; nil when it is gone.
    func guideType(_ id: Int, _ chunk: String, replacing: Bool) -> String?
    /// A choice made through the mark's own setter: false when it has none any more. Whether it took it is read back.
    func guideChoose(_ id: Int, _ choice: AppGuide.Choice) -> Bool
    /// Whether the app gave the guide a router.
    var guideHasRouter: Bool { get }
    /// The app's router: `done(opened)`.
    func guideOpen(_ to: String, done: @escaping (Bool) -> Void)
    /// The app's veto, asked: `done(allowed)` — no veto is a yes. The runner holds the time limit.
    func guideVeto(_ action: GraineGuideAction, done: @escaping (Bool) -> Void)
    /// The screen the app reported (`setScreen`); nil before it reports one.
    var guideScreen: GraineScreen? { get }
    /// Another of the app's screens is on its way in.
    var guideArriving: Bool { get }
    /// The screen goes to the agent now, when it hasn't been sent it as it is.
    func guideSendScreen()
    /// The conversation is typed, not a call: no voice goes with what the guide shows.
    var guideTyped: Bool { get }
    /// A moment later, on the main thread.
    func guideAfter(_ ms: Double, _ block: @escaping () -> Void)
    /// Milliseconds on a clock that only goes forward.
    func guideNowMs() -> Double
    /// `changed` runs whenever the marks come, go or change, or the person scrolls: the screen goes to the agent again.
    /// Returns how to stop.
    func guideWatch(_ changed: @escaping () -> Void) -> () -> Void
}

extension AppGuideScreen {
    func guideAnswerBegins() {}
}

/**
 * THE GUIDE'S ACTIONS, RUN (contract §10.5–10.7) — every one checked in the website's order (AppGuide.refusalFor),
 * asked of the app's veto, then shown and done through the screen, and always answered. `page_steps` runs several in
 * one answer within its budget. After a tap or an opened screen the screen is read back, and it goes to the agent before
 * the answer: the agent hears what the tap did, not only that it tapped. Main thread.
 */
final class AppGuideRunner {
    private let screen: AppGuideScreen
    var allow: AppGuide.Allow

    init(screen: AppGuideScreen, allow: AppGuide.Allow) {
        self.screen = screen
        self.allow = allow
    }

    /// The snapshot of the screen as it is now: what the agent sees beside it.
    func snapshot() -> AppGuide.Snapshot {
        AppGuide.snapshot(view: screen.guideView, targets: screen.guideTargets(), allow: allow, scrolled: screen.guideScrolled)
    }

    /// One action, asked for by the agent. `done` exactly once.
    func run(_ name: String, _ arguments: [String: Any], done: @escaping (GraineActionResult) -> Void) {
        let asked = screen.guideNowMs()
        let was = screen.guideScreen
        var answered = false
        let once: (GraineActionResult) -> Void = { [weak self] r in
            if answered { return }
            answered = true
            guard let self = self else { return done(r) }
            // Held until it has answered: what is done is answered, whatever goes off meanwhile.
            self.readBack(name, r, asked: asked) { [self] in
                // The screen first: what the agent reads next is what this left.
                self.screen.guideSendScreen()
                done(AppGuide.withScreen(r, was: was, now: self.screen.guideScreen))
            }
        }
        screen.guideAnswerBegins()
        run(name, arguments, alive: { true }, done: once)
    }

    /// What the agent would see of the app's screen: what the app reported of it, and the marks on it.
    private struct Seen: Equatable {
        let screen: GraineScreen?
        let page: AppGuide.Snapshot
    }

    /// After a tap, or a screen the router opened, the screen is read back as a field is after typing: looked at until it
    /// is at rest, then `done`; at once after anything else.
    private func readBack(_ name: String, _ r: GraineActionResult, asked: Double, done: @escaping () -> Void) {
        let from = screen.guideNowMs()
        let most = AppGuide.readsScreenBack(name, r) ? AppGuide.screenLookMs(sinceRequest: from - asked) : 0
        guard most > 0 else { return done() }
        var rest = AppGuide.ScreenRest<Seen>(mostMs: most)
        func look() {
            let now = Seen(screen: screen.guideScreen, page: snapshot())
            if rest.look(at: screen.guideNowMs() - from, now, moving: screen.guideArriving) { return done() }
            screen.guideAfter(AppGuide.ReadBack.lookMs) { look() }
        }
        look()
    }

    // MARK: - One action

    private func run(_ name: String, _ args: [String: Any], alive: @escaping () -> Bool, done: @escaping (GraineActionResult) -> Void) {
        switch name {
        case "page_steps": steps(args, done: done)
        case "page_navigate": navigate(args, done: done)
        case "page_point", "page_highlight", "page_scroll", "page_read", "page_click", "page_fill", "page_select":
            element(name, args, alive: alive, done: done)
        default:
            done(AppGuide.refused("unsupported", [:], "The guide doesn't do \(AppGuide.quote(name))."))
        }
    }

    /// No ref at all: the screen itself is scrolled or read.
    private static func noRef(_ raw: Any?) -> Bool {
        guard let v = JSON.unwrap(raw), !(v is NSNull) else { return true }
        if let s = v as? String { return s.isEmpty }
        return false
    }

    private func element(_ name: String, _ args: [String: Any], alive: @escaping () -> Bool, done: @escaping (GraineActionResult) -> Void) {
        if (name == "page_scroll" || name == "page_read") && Self.noRef(args["ref"]) {
            let direction = AppGuide.scrollDirection(args["direction"])
            if name == "page_scroll" && direction == nil {
                done(AppGuide.scrolledAnswer(nil, moved: true))
                return
            }
            veto(GraineGuideAction(name: name, ref: nil, target: nil, screen: screen.guideScreen?.screen, arguments: args)) { [weak self] ok in
                guard let self = self else { return }
                guard ok else { return done(AppGuide.vetoedAnswer([:])) }
                if let direction = direction, name == "page_scroll" {
                    self.screen.guideStepAside(for: name)
                    self.scrollScreen(direction, alive: alive) { moved in done(AppGuide.scrolledAnswer(direction, moved: moved)) }
                } else {
                    done(AppGuide.readScreenAnswer(self.snapshot()))
                }
            }
            return
        }
        let found = AppGuide.findTarget(args["ref"], screen.guideTargets(), lastId: screen.guideLastId, view: screen.guideView)
        guard let t = found.target else { return done(AppGuide.notFoundAnswer(found)) }
        if let no = AppGuide.refusalFor(name, t, allow, found.ref) { return done(no) }
        // A choice that cannot be made, or is made already, is answered before anything moves.
        var choice: AppGuide.Choice?
        if name == "page_select" {
            let c = AppGuide.chooseOption(t, args["option"], found.ref)
            if case .answer(let said) = c { return done(said) }
            choice = c
        }
        let action = GraineGuideAction(name: name, ref: found.ref, target: t.name, screen: screen.guideScreen?.screen, arguments: args)
        veto(action) { [weak self] ok in
            guard let self = self else { return }
            guard ok else { return done(AppGuide.vetoedAnswer(["ref": found.ref, "name": AppGuide.cut(AppGuide.oneLine(t.name), AppGuide.Limits.elementName)])) }
            self.act(name, t, found.ref, args, choice, alive: alive, done: done)
        }
    }

    /// The target with this id as it is now, when it is still on screen.
    private func fresh(_ id: Int) -> AppGuide.Target? {
        guard let t = screen.guideTargets().first(where: { $0.id == id }), t.shown, AppGuide.laidOut(t) else { return nil }
        return t
    }

    private func act(
        _ name: String, _ t: AppGuide.Target, _ ref: String, _ args: [String: Any], _ choice: AppGuide.Choice?,
        alive: @escaping () -> Bool, done: @escaping (GraineActionResult) -> Void
    ) {
        let id = t.id
        let acting = name == "page_click" || name == "page_fill" || name == "page_select"
        // Reading shows the person nothing that a chat could be in the way of.
        let shows = name != "page_read"
        if shows { screen.guideStepAside(for: name) }
        let touches = screen.guideTouches
        // Answered, and what was shown rests a moment — or stays to be read beside a typed answer.
        let finish: (GraineActionResult) -> Void = { [weak self] r in
            if let screen = self?.screen { screen.guideRest(AppGuide.showsFor(name, "", typed: screen.guideTyped)) }
            done(r)
        }
        screen.guideBringIntoView(id, uncovered: shows) { [weak self] in
            guard let self = self else { return }
            guard alive() else { return finish(AppGuide.takenOverAnswer(t, ref)) }
            if name == "page_highlight" || name == "page_scroll" {
                guard let now = self.fresh(id) else { return done(AppGuide.leftAnswer(t, ref)) }
                guard name == "page_highlight" else { return done(AppGuide.doneAnswer(name, now, ref)) }
                let note = AppGuide.noteText(args["note"])
                self.screen.guideHighlight(id, note: note, shows: AppGuide.showsFor(name, note, typed: self.screen.guideTyped))
                return done(AppGuide.highlightedAnswer(now, ref, note: note))
            }
            let doing: AppGuide.Doing?
            switch name {
            case "page_click": doing = .tap
            case "page_fill": doing = .type
            case "page_select": doing = .choose
            case "page_read": doing = .read
            default: doing = nil
            }
            self.screen.guideShow(id, doing: doing, press: acting) { [weak self] reached in
                guard let self = self else { return }
                // A touch of the person's own on the way there or during the tap: nothing is done, and they are asked.
                if acting && (!reached || self.screen.guideTouches != touches || !alive()) {
                    return finish(AppGuide.takenOverAnswer(t, ref))
                }
                guard let now = self.fresh(id) else { return finish(AppGuide.leftAnswer(t, ref)) }
                switch name {
                case "page_point":
                    finish(AppGuide.doneAnswer(name, now, ref))
                case "page_read":
                    finish(AppGuide.readAnswer(now, ref))
                case "page_click":
                    finish(self.screen.guideTap(id) ? AppGuide.doneAnswer(name, now, ref) : AppGuide.leftAnswer(now, ref))
                case "page_select":
                    guard let choice = choice, self.screen.guideChoose(id, choice) else { return finish(AppGuide.leftAnswer(now, ref)) }
                    self.screen.guideAfter(AppGuide.Motion.settleMs) { [weak self] in
                        guard let self = self else { return }
                        let took = AppGuide.choiceShows(self.fresh(id), now.options ?? [], choice)
                        finish(AppGuide.choseAnswer(now, ref, choice, took: took))
                    }
                default:
                    self.type(now, ref, args["value"], touches: touches, alive: alive, done: finish)
                }
            }
        }
    }

    /// Typed the way a person types: a few characters a tick through the field's own editing. A touch of the person's
    /// own, or a change they made to the field meanwhile, stops it where it is.
    private func type(
        _ t: AppGuide.Target, _ ref: String, _ raw: Any?, touches: Int, alive: @escaping () -> Bool,
        done: @escaping (GraineActionResult) -> Void
    ) {
        let value: String
        if let v = JSON.unwrap(raw), !(v is NSNull) { value = JSON.string(v) } else { value = "" }
        let ticks = AppGuide.typingSteps(value, reduced: screen.guideReducedMotion)
        var k = 0
        var held: String?
        func tick() {
            if screen.guideTouches != touches || !alive() { return done(AppGuide.takenOverAnswer(t, ref)) }
            // Still the guide's text, however the app writes it: anything else is the person's own.
            if let before = held, let now = screen.guideText(t.id), !AppGuide.typedTakes(before, now) {
                return done(AppGuide.takenOverAnswer(t, ref))
            }
            let chunk = k == 0 ? ticks[0] : String(Array(ticks[k]).dropFirst(Array(ticks[k - 1]).count))
            guard let after = screen.guideType(t.id, chunk, replacing: k == 0) else { return done(AppGuide.leftAnswer(t, ref)) }
            held = after
            k += 1
            if k >= ticks.count { return screen.guideAfter(AppGuide.Motion.settleMs) { readBack() } }
            screen.guideAfter(Double(AppGuide.Motion.typeTickMs)) { tick() }
        }
        /// What the field made of it. One that left the screen with the last letter (a code that submits itself) took it.
        func readBack() {
            let got = fresh(t.id) == nil ? value : screen.guideText(t.id) ?? value
            if screen.guideTouches != touches, !AppGuide.typedTakes(value, got) { return done(AppGuide.takenOverAnswer(t, ref)) }
            done(AppGuide.typedAnswer(t, ref, want: value, got: got, cutTo: nil))
        }
        tick()
    }

    // MARK: - The screen scrolled

    /// `page_scroll` with a direction: the screen's scroll view, and the lists the marks are in. The main one first
    /// (AppGuide.listGoesFirst), the other when that can't go this way.
    private func scrollScreen(_ direction: AppGuide.ScrollDirection, alive: @escaping () -> Bool, done: @escaping (Bool) -> Void) {
        if AppGuide.listGoesFirst(screen.guideList, screen.guideView) {
            screen.guideScrollList(direction) { [weak self] moved in
                guard !moved, let self = self else { return done(moved) }
                self.scrollMarked(direction, alive: alive, done: done)
            }
        } else {
            scrollMarked(direction, alive: alive) { [weak self] moved in
                guard !moved, let self = self else { return done(moved) }
                self.screen.guideScrollList(direction, done: done)
            }
        }
    }

    /// The lists the marks are in, moved by them (AppGuide.Scroll). A touch of the person's own ends it where it is.
    private func scrollMarked(_ direction: AppGuide.ScrollDirection, alive: @escaping () -> Bool, done: @escaping (Bool) -> Void) {
        guard screen.guideTargets().contains(where: \.scrolls) else { return done(false) }
        let view = screen.guideView
        let touches = screen.guideTouches
        var gone = 0.0
        var moves = 0
        var ended = false
        func end() {
            if ended { return }
            ended = true
            done(gone >= 1)
        }
        func move() {
            let left = AppGuide.scrollToGo(direction, viewHeight: view.height, gone: gone)
            guard left != 0, moves < AppGuide.Scroll.asks else { return end() }
            ask(AppGuide.scrollersFor(direction, view, screen.guideTargets())[...], left)
        }
        func ask(_ ids: ArraySlice<Int>, _ left: Double) {
            guard let id = ids.first, alive(), screen.guideTouches == touches else { return end() }
            var answered = false
            screen.guideScroll(id, by: left) { [weak self] went in
                // Heard on the main thread, the first answer only.
                self?.screen.guideAfter(0) {
                    if answered || ended { return }
                    answered = true
                    let far = went.isFinite ? abs(went) : 0
                    if far < 1 { return ask(ids.dropFirst(), left) }
                    gone += far
                    moves += 1
                    move()
                }
            }
        }
        screen.guideAfter(AppGuide.Scroll.ms) { end() }
        move()
    }

    // MARK: - Opening a screen

    private func navigate(_ args: [String: Any], done: @escaping (GraineActionResult) -> Void) {
        switch AppGuide.navigateTarget(args["to"], screen.guideTargets(), allow, hasRouter: screen.guideHasRouter) {
        case .answer(let said):
            done(said)
        case .to(let to):
            veto(GraineGuideAction(name: "page_navigate", ref: nil, target: nil, screen: screen.guideScreen?.screen, arguments: args)) { [weak self] ok in
                guard let self = self else { return }
                guard ok else { return done(AppGuide.vetoedAnswer(["to": to])) }
                self.screen.guideStepAside(for: "page_navigate")
                self.screen.guideOpen(to) { opened in done(AppGuide.navigatedAnswer(to, took: opened)) }
            }
        }
    }

    // MARK: - The app's veto

    /// Only `true`, within the 2 seconds, lets it go.
    private func veto(_ action: GraineGuideAction, _ done: @escaping (Bool) -> Void) {
        var answered = false
        let once: (Bool) -> Void = { ok in
            if answered { return }
            answered = true
            done(ok)
        }
        screen.guideAfter(Double(AppGuide.Limits.vetoMs)) { once(false) }
        screen.guideVeto(action) { ok in
            if Thread.isMainThread { once(ok) } else { DispatchQueue.main.async { once(ok) } }
        }
    }

    // MARK: - Several steps (§10.6)

    private func steps(_ args: [String: Any], done: @escaping (GraineActionResult) -> Void) {
        let kinds: [AppGuide.StepKind]
        let list: [[String: Any]]
        switch AppGuide.planSteps(args["steps"]) {
        case .answer(let said): return done(said)
        case .steps(let k, let s):
            kinds = k
            list = s
        }
        let n = kinds.count
        let started = screen.guideNowMs()
        let touches = screen.guideTouches
        var lines: [AppGuide.StepLine] = []
        var finished = false
        var over = 0.0
        func finish(_ why: AppGuide.StepsEnd?, _ at: Int, _ r: GraineActionResult?) {
            if finished { return }
            finished = true
            done(AppGuide.stepsAnswer(n, lines, why, at: at, r))
        }
        screen.guideAfter(AppGuide.Steps.guardMs) { finish(.late, lines.count, nil) }
        func next(_ k: Int) {
            if finished { return }
            if k >= n { return finish(nil, n, nil) }
            if screen.guideTouches != touches { return finish(.taken, k, nil) }
            let a = list[k]
            let kind = kinds[k]
            let at = screen.guideNowMs()
            let view = screen.guideView
            let target = AppGuide.findTarget(a["ref"], screen.guideTargets(), lastId: screen.guideLastId, view: view).target
            let reach = target.map { screen.guideReachMs(to: $0.id) } ?? AppGuide.Motion.reachMs
            let offscreen = target?.frame.map { !AppGuide.overlaps($0, view) } ?? false
            let cost = AppGuide.stepCostMs(kind, reach: reach, offscreen: offscreen)
            if !AppGuide.stepFits(k, elapsedMs: at - started, costMs: cost, overMs: over) { return finish(.time, k, nil) }
            run("page_" + kind.rawValue, a, alive: { !finished }) { [weak self] r in
                guard let self = self, !finished else { return }
                over = max(over, self.screen.guideNowMs() - at - cost)
                lines.append(AppGuide.stepLine(k, kind, r))
                if r.status == .refused, r.data["reason"] as? String == "taken_over" { return finish(.taken, k, nil) }
                if r.status != .ok { return finish(.stopped, k, r) }
                if AppGuide.stepMayLeave(kind, target) { return finish(k + 1 < n ? .left : nil, k + 1, nil) }
                next(k + 1)
            }
        }
        next(0)
    }
}
