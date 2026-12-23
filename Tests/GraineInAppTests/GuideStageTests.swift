#if os(iOS)
import Foundation
import Testing
import UIKit
@testable import GraineInApp

/*
 * 0.16.0, THE GUIDE ON A REAL SCREEN (contract page-guide/1 §10.2, §10.4) — what a mark says of the view it is on and
 * how it is used, and what the guide draws: a ring with its tag and its note, which keep to their element, glide to the
 * next and stay on the screen; an arrow only beside a pointer. Runs on an iOS simulator (UIKit): xcodebuild test -scheme
 * GraineInApp -destination 'platform=iOS Simulator,…' -only-testing:GraineInAppTests/GuideStageTests
 */
@MainActor
@Suite(.serialized) struct GuideStageTests {
    private func scene() -> (UIWindow, UIView) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        root.view.frame = window.bounds
        return (window, root.view)
    }

    private func mark(_ view: UIView, _ name: String, readable: Bool = false, onTap: (() -> Void)? = nil) -> ViewMark {
        let made = GraineGuide.mark(view, name: name, readable: readable, onTap: onTap)
        return GuideRegistry.shared.entry(made.id) as! ViewMark
    }

    private func pause(_ ms: Int) async {
        try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000)
    }

    // MARK: The marks

    @Test func aControlSaysWhatItIsAndIsUsedThroughItsOwnActions() throws {
        let (window, screen) = scene()
        let button = UIButton(frame: CGRect(x: 20, y: 100, width: 200, height: 44))
        let toggle = UISwitch(frame: CGRect(x: 20, y: 160, width: 51, height: 31))
        let times = UISegmentedControl(items: ["Morning", "Evening"])
        times.frame = CGRect(x: 20, y: 210, width: 240, height: 32)
        let name = UITextField(frame: CGRect(x: 20, y: 260, width: 240, height: 34))
        for v in [button, toggle, times, name] as [UIView] { screen.addSubview(v) }
        var heard: [String] = []
        button.addAction(UIAction { _ in heard.append("button") }, for: .touchUpInside)
        toggle.addAction(UIAction { _ in heard.append("switch \(toggle.isOn)") }, for: .valueChanged)
        times.addAction(UIAction { _ in heard.append("times \(times.selectedSegmentIndex)") }, for: .valueChanged)
        name.addAction(UIAction { _ in heard.append(name.text ?? "") }, for: .editingChanged)
        let marks = [mark(button, "Continue"), mark(toggle, "Offers"), mark(times, "Best time"), mark(name, "Your name")]
        defer { marks.forEach { GuideRegistry.shared.remove($0.id) } }

        let seen = try marks.map { try #require($0.target(in: window)) }
        #expect(seen.map(\.role) == [.button, .switch, .combobox, .textbox])
        #expect(seen[0].tap && !seen[1].tap && !seen[2].tap && !seen[3].tap)
        #expect(seen[1].on == false && seen[1].choose)
        #expect(seen[2].options == ["Morning", "Evening"] && seen[2].chosen == nil && seen[2].choose)
        #expect(seen[3].type)
        #expect(seen[0].frame == AppGuide.Rect(x: 20, y: 100, width: 200, height: 44))

        #expect(marks[0].tap())
        #expect(marks[1].choose(.on(true)))
        #expect(marks[2].choose(.index(1)))
        #expect(marks[3].type("Ri", replacing: true) == "Ri")
        #expect(marks[3].type("ya", replacing: false) == "Riya")
        #expect(heard == ["button", "switch true", "times 1", "Ri", "Riya"])
    }

    @Test func aSecretFieldIsProtectedWhateverItsMarkSaysAndNothingOfItLeaves() throws {
        let (window, screen) = scene()
        let secret = UITextField(frame: CGRect(x: 20, y: 100, width: 240, height: 34))
        secret.isSecureTextEntry = true
        secret.text = "246810"
        let card = UITextField(frame: CGRect(x: 20, y: 150, width: 240, height: 34))
        card.textContentType = .creditCardNumber
        card.text = "246810"
        for v in [secret, card] { screen.addSubview(v) }
        let marks = [mark(secret, "Account key", readable: true), mark(card, "Field", readable: true)]
        defer { marks.forEach { GuideRegistry.shared.remove($0.id) } }
        let seen = try marks.map { try #require($0.target(in: window)) }
        #expect(seen.allSatisfy { $0.protected && !$0.readable })
        let allow = AppGuide.Allow(json: ["click": true, "fill": true, "select": true, "navigate": true])
        let sent = AppGuide.snapshot(view: AppGuide.Rect(x: 0, y: 0, width: 390, height: 844), targets: seen, allow: allow, scrolled: nil)
        let words = String(describing: sent.json)
        #expect(words.contains("Account key"))
        #expect(!words.contains("246810"))
    }

    @Test func aViewThatDoesNotShowHasNoPlace() {
        let (window, screen) = scene()
        let box = UIView(frame: CGRect(x: 0, y: 100, width: 390, height: 200))
        let label = UILabel(frame: CGRect(x: 20, y: 20, width: 200, height: 40))
        box.addSubview(label)
        screen.addSubview(box)
        let m = mark(label, "Order summary", readable: true)
        defer { GuideRegistry.shared.remove(m.id) }
        #expect(m.place(in: window) == AppGuide.Rect(x: 20, y: 120, width: 200, height: 40))
        box.isHidden = true
        #expect(m.place(in: window) == nil)
        box.isHidden = false
        box.graineGuidePrivate = true
        #expect(m.place(in: window) == nil, "kept private")
        box.graineGuidePrivate = false
        #expect(m.place(in: window) != nil)
        box.removeFromSuperview()
        #expect(m.place(in: window) == nil)
    }

    // MARK: Out of sight

    @Test func theAppOutOfSightAndBackIsNoticedAndTheScreenSentAgain() {
        let stage = GraineGuideStage.shared
        let was = stage.away
        stage.away = false
        var heard = 0
        let stop = GuideRegistry.shared.listen { heard += 1 }
        defer {
            stop()
            stage.away = was
        }
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        #expect(stage.away && heard == 1)
        #expect(stage.list == nil)
        var moved: Bool?
        stage.scrollList(.down) { moved = $0 }
        #expect(moved == false, "answered at once: nothing scrolls where nobody sees it")
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        #expect(!stage.away && heard == 2)
    }

    @Test func anActIsHeardToEndWithoutFrames() async {
        let (window, _) = scene()
        let b = GuideBuddyView(frame: window.bounds)
        window.addSubview(b)
        let f = AppGuide.Rect(x: 40, y: 300, width: 200, height: 48)
        var ends: [String] = []
        b.hold(1, "Ava · Tapping Continue", color: .systemTeal, reduced: false, stop: nil, place: { f }, taken: { [] }) { reached in
            ends.append("there \(reached)")
            b.press(at: AppGuide.Point(x: 140, y: 324), dips: false) { ends.append("tapped") }
        }
        // Its window closes on the way: no frame of it comes any more.
        b.removeFromSuperview()
        await pause(250)
        #expect(ends.isEmpty)
        await pause(1_200)
        #expect(ends == ["there true", "tapped"])
    }

    // MARK: Brought into view

    @Test func aViewBelowTheEdgeIsScrolledToWhateverItsColumnSaysOfItsWidth() throws {
        let (window, screen) = scene()
        let scroll = UIScrollView()
        let column = UIStackView()
        column.axis = .vertical
        for v in [scroll, column] { v.translatesAutoresizingMaskIntoConstraints = false }
        screen.addSubview(scroll)
        scroll.addSubview(column)
        // The column is pinned to the scroll view's own sides: its content has no width.
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: screen.topAnchor), scroll.bottomAnchor.constraint(equalTo: screen.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: screen.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: screen.trailingAnchor),
            column.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            column.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -400),
            column.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor),
            column.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor),
        ])
        let rows = (0..<30).map { _ in UILabel() }
        for r in rows {
            r.heightAnchor.constraint(equalToConstant: 60).isActive = true
            column.addArrangedSubview(r)
        }
        window.layoutIfNeeded()
        #expect(scroll.contentSize.width == 0)
        let far = mark(rows[20], "Delivery")
        defer { GuideRegistry.shared.remove(far.id) }
        #expect(far.scrollIntoView(animated: false))
        let at = try #require(far.place(in: window))
        #expect(at.y + at.height <= 844 - 24 && at.y > 0, "all of it shows, clear of the edge")
        #expect(!far.scrollIntoView(animated: false), "in view, it stays put")
        // Back up: the first row again.
        let first = mark(rows[0], "Summary")
        defer { GuideRegistry.shared.remove(first.id) }
        #expect(first.scrollIntoView(animated: false))
        #expect(scroll.contentOffset.y == -scroll.adjustedContentInset.top)
    }

    @Test func aScrollViewGoesJustFarEnoughAndNeverPastItsEnds() {
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 300, height: 600))
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.contentInset = UIEdgeInsets(top: 50, left: 0, bottom: 80, right: 0)
        scroll.contentSize = CGSize(width: 900, height: 3_000)
        scroll.contentOffset = CGPoint(x: 0, y: 1_000)
        // It shows 1,050 to 1,520.
        func to(_ y: CGFloat, _ height: CGFloat, x: CGFloat = 0, _ width: CGFloat = 100) -> CGPoint {
            guideOffset(scroll, showing: CGRect(x: x, y: y, width: width, height: height))
        }
        #expect(to(1_100, 100).y == 1_000, "in view")
        #expect(to(1_500, 100).y == 1_104, "below: its end 24 above the edge")
        #expect(to(1_000, 100).y == 926, "above: its start 24 under the edge")
        #expect(to(2_980, 20).y == 2_480, "the last of it: no farther than the end")
        #expect(to(0, 20).y == -50, "the first of it: the top")
        #expect(to(900, 900).y == 1_000, "taller than the view, and it fills it")
        #expect(to(1_400, 900).y == 1_326, "taller than the view: its start")
        #expect(to(1_100, 100, x: 500).x == 300, "across, the same way")
        // By whole pages where it pages.
        scroll.contentInset = .zero
        scroll.isPagingEnabled = true
        scroll.contentOffset = CGPoint(x: 0, y: 600)
        #expect(to(1_900, 40).y == 1_800)
        #expect(to(700, 40).y == 600)
    }

    @Test func aListInsideAListIsTakenThereOnce() throws {
        let (window, screen) = scene()
        let outer = UIScrollView(frame: screen.bounds)
        let inner = UIScrollView(frame: CGRect(x: 0, y: 600, width: 390, height: 400))
        for s in [outer, inner] { s.contentInsetAdjustmentBehavior = .never }
        outer.contentSize = CGSize(width: 390, height: 3_000)
        inner.contentSize = CGSize(width: 390, height: 2_000)
        let row = UILabel(frame: CGRect(x: 0, y: 1_200, width: 390, height: 40))
        inner.addSubview(row)
        outer.addSubview(inner)
        screen.addSubview(outer)
        let m = mark(row, "Row")
        defer { GuideRegistry.shared.remove(m.id) }
        #expect(m.scrollIntoView(animated: false))
        #expect(inner.contentOffset.y == 864, "its end (1,240) 24 above the edge of a list 400 tall")
        let at = try #require(m.place(in: window))
        #expect(at.y + at.height <= 844 - 24 && at.y > 0)
        #expect(outer.contentOffset.y < 400, "the outer one goes only as far as the inner one leaves")
    }

    // MARK: What lies in front

    /// Lets a touch through, but on what it shows: a toast's window.
    private final class ToastWindow: UIWindow {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            let hit = super.hitTest(point, with: event)
            return hit === self || hit === rootViewController?.view ? nil : hit
        }
    }

    @Test func aDialogInAWindowOfItsOwnIsInFrontAndAToastIsNot() {
        let (app, _) = scene()
        let (dialog, _) = scene()
        let toast = ToastWindow(frame: app.bounds)
        toast.rootViewController = UIViewController()
        toast.isHidden = false
        toast.rootViewController?.view.addSubview(UIButton(frame: CGRect(x: 95, y: 402, width: 200, height: 40)))
        func front(_ over: UIWindow...) -> UIWindow { GraineGuideStage.front(of: app, among: [app] + over) }
        #expect(front() === app)
        #expect(front(toast) === app, "beside the toast, a touch is the app's")
        #expect(front(dialog) === dialog)
        #expect(front(dialog, toast) === dialog)
        dialog.isHidden = true
        #expect(front(dialog) === app)
    }

    @Test func aListUnderADialogIsLeftAlone() {
        let (window, screen) = scene()
        let list = UIScrollView(frame: screen.bounds)
        list.contentSize = CGSize(width: 390, height: 3_000)
        screen.addSubview(list)
        let stage = GraineGuideStage.shared
        #expect(stage.mainScroll(window) === list)
        // Drawn over the screen in its own window, as Compose draws one: every touch is the dialog's.
        let dialog = UIView(frame: screen.bounds)
        screen.addSubview(dialog)
        #expect(stage.mainScroll(window) == nil)
        // A card over a part of the list leaves the list.
        dialog.frame = CGRect(x: 0, y: 500, width: 390, height: 344)
        #expect(stage.mainScroll(window) === list)
    }

    // MARK: The ring, its tag and its note

    private final class Where {
        var rect: AppGuide.Rect?
        init(_ rect: AppGuide.Rect?) { self.rect = rect }
    }

    private func buddy() -> (GuideBuddyView, UIView) {
        let (window, _) = scene()
        let b = GuideBuddyView(frame: window.bounds)
        window.addSubview(b)
        // The note's card is the only view of its with an edge; the other is the tag.
        return (b, b.subviews.first { $0.layer.borderWidth > 0 }!)
    }

    private func tag(_ b: GuideBuddyView) -> UIView { b.subviews.first { $0.layer.borderWidth == 0 }! }

    /// So much time goes by on the screen, a frame every 20 ms.
    private func frames(_ b: GuideBuddyView, _ ms: Double) async {
        let end = CACurrentMediaTime() + ms / 1000
        while CACurrentMediaTime() < end {
            await pause(20)
            b.tick()
        }
    }

    @Test func theRingAndItsNoteKeepToTheirElement() async {
        let (b, card) = buddy()
        let at = Where(AppGuide.Rect(x: 40, y: 300, width: 300, height: 44))
        b.ring(7, note: "Best for small teams", color: .systemTeal, ms: 60_000, reduced: true, place: { at.rect }, taken: { [] })
        #expect(b.ringed == 7 && b.note == "Best for small teams")
        #expect(!card.isHidden)
        #expect(card.frame.minY == 358, "under it (300 to 344), 14 points away")
        #expect(card.frame.width <= 260 && card.frame.minX >= 8 && card.frame.maxX <= 382)
        // The person scrolls: the note goes with it, on the side it stood on.
        at.rect?.y = 500
        await pause(30)
        b.tick()
        #expect(card.frame.minY == 558)
        // Scrolled off the screen, it doesn't show; back, it does.
        at.rect?.y = -200
        await pause(30)
        b.tick()
        #expect(card.isHidden)
        at.rect?.y = 300
        await pause(30)
        b.tick()
        #expect(!card.isHidden)
        // Its element gone, it goes.
        at.rect = nil
        await pause(30)
        b.tick()
        #expect(b.ringed == nil)
        await pause(400)
        b.tick()
        #expect(card.isHidden)
        b.removeFromSuperview()
    }

    @Test func aNoteStandsClearOfWhatIsTakenAndLongWordsWrap() {
        let (b, card) = buddy()
        let words = String(repeating: "small teams ", count: 7).trimmingCharacters(in: .whitespaces)
        let element = AppGuide.Rect(x: 40, y: 500, width: 300, height: 44)
        // The keyboard's place, just under the element.
        b.ring(1, note: AppGuide.noteText(words), color: .systemTeal, ms: 60_000, reduced: true, place: { element },
               taken: { [AppGuide.Rect(x: 0, y: 560, width: 390, height: 284)] })
        #expect(card.frame.maxY == 486, "above it, 14 points away")
        #expect(card.frame.width <= 260 && card.frame.height > 40, "two lines or more")
        b.removeFromSuperview()
    }

    @Test func theSameElementAgainKeepsItsNoteAndAnotherTakesTheRing() {
        let (b, card) = buddy()
        let first = AppGuide.Rect(x: 40, y: 300, width: 300, height: 44), second = AppGuide.Rect(x: 40, y: 600, width: 300, height: 44)
        b.ring(1, note: "Best for small teams", color: .systemTeal, ms: 60_000, reduced: true, place: { first }, taken: { [] })
        b.ring(1, note: nil, color: .systemTeal, ms: 1_000, reduced: true, place: { first }, taken: { [] })
        #expect(b.note == "Best for small teams")
        b.ring(1, note: "For ten people", color: .systemTeal, ms: 1_000, reduced: true, place: { first }, taken: { [] })
        #expect(b.note == "For ten people")
        b.ring(2, note: nil, color: .systemTeal, ms: 60_000, reduced: true, place: { second }, taken: { [] })
        #expect(b.ringed == 2 && b.note.isEmpty && card.isHidden)
        b.removeFromSuperview()
    }

    @Test func aPhoneIsShownARingAndATagAndNeverAnArrow() async {
        let (b, card) = buddy()
        let tag = tag(b)
        let element = AppGuide.Rect(x: 20, y: 300, width: 350, height: 44)
        var there: Bool?
        b.hold(7, "Ava · Tapping Continue", color: .systemTeal, reduced: false, stop: { false }, place: { element }, taken: { [] }) { there = $0 }
        #expect(b.ringed == 7 && b.tagged && there == nil)
        await frames(b, AppGuide.Motion.reachMs + 60)
        #expect(there == true)
        #expect(b.seen == 0 && b.tip == nil, "no arrow")
        #expect(!tag.isHidden && tag.alpha == 1)
        #expect(tag.frame.minY == 358, "under it (300 to 344), 14 points away")
        #expect(abs(tag.frame.midX - 195) <= 1 && tag.frame.minX >= 8 && tag.frame.maxX <= 382)
        #expect(card.isHidden)
        var tapped = false
        b.press(at: AppGuide.tapSpot(element, AppGuide.Size(width: 390, height: 844)), dips: false) { tapped = true }
        await frames(b, AppGuide.Motion.pressMs + 60)
        #expect(tapped && b.seen == 0)
        // It rests, then ring and tag fade together.
        b.rest(200, back: { nil })
        await frames(b, 120)
        #expect(b.ringed == 7 && tag.alpha == 1)
        await frames(b, 100 + AppGuide.Motion.fadeMs + 100)
        #expect(b.ringed == nil && !b.tagged && tag.isHidden)
        b.removeFromSuperview()
    }

    @Test func theyGlideToTheNextElementAndKeepToIt() async {
        let (b, _) = buddy()
        let tag = tag(b)
        let first = AppGuide.Rect(x: 20, y: 200, width: 350, height: 44)
        let next = Where(AppGuide.Rect(x: 20, y: 500, width: 350, height: 44))
        b.hold(1, "Ava · Typing in Your name", color: .systemTeal, reduced: false, stop: nil, place: { first }, taken: { [] }) { _ in }
        await frames(b, AppGuide.Motion.reachMs + 60)
        #expect(tag.frame.minY == 258)
        b.hold(2, "Ava · Tapping Continue", color: .systemTeal, reduced: false, stop: nil, place: { next.rect }, taken: { [] }) { _ in }
        #expect(tag.frame.minY < 300, "it sets off from where it was")
        await frames(b, AppGuide.Motion.reachMs / 2)
        #expect(tag.frame.minY > 270 && tag.frame.minY < 550, "on its way: \(tag.frame.minY)")
        await frames(b, AppGuide.Motion.reachMs)
        #expect(b.ringed == 2 && tag.frame.minY == 558)
        // The person scrolls: the tag goes with the element, and hides while that is off the screen.
        next.rect?.y = 400
        await frames(b, 40)
        #expect(tag.frame.minY == 458)
        next.rect?.y = -200
        await frames(b, 40)
        #expect(tag.isHidden)
        // Gone, both go.
        next.rect = nil
        await frames(b, AppGuide.Motion.fadeMs + 80)
        #expect(b.ringed == nil && !b.tagged)
        b.removeFromSuperview()
    }

    @Test func aTouchOnTheWayTakesThemOffAndNothingIsTapped() async {
        let (b, _) = buddy()
        let element = AppGuide.Rect(x: 20, y: 300, width: 350, height: 44)
        var touched = false
        var there: Bool?
        b.hold(1, "Ava · Tapping Pay", color: .systemTeal, reduced: false, stop: { touched }, place: { element }, taken: { [] }) { there = $0 }
        await frames(b, 80)
        touched = true
        await frames(b, 40)
        #expect(there == false)
        b.rest(0, back: { nil })
        await frames(b, AppGuide.Motion.fadeMs + 80)
        #expect(b.ringed == nil && tag(b).isHidden)
        b.removeFromSuperview()
    }

    @Test func withLessMotionTheyAreThereAtOnce() {
        let (b, _) = buddy()
        let element = AppGuide.Rect(x: 20, y: 300, width: 350, height: 44)
        var there: Bool?
        b.hold(1, "Ava", color: .systemTeal, reduced: true, stop: nil, place: { element }, taken: { [] }) { there = $0 }
        #expect(there == true && b.ringed == 1)
        #expect(tag(b).frame.minY == 358 && tag(b).alpha == 1 && b.seen == 0)
        b.removeFromSuperview()
    }

    @Test func aLongNameNeverMakesTheTagWiderThanTheScreen() {
        let (b, _) = buddy()
        let words = AppGuide.labelText("Aarogya Health Assistant", .tap, "Continue to choose your plan")
        b.hold(1, words, color: .systemTeal, reduced: true, stop: nil, place: { AppGuide.Rect(x: 20, y: 300, width: 350, height: 44) }, taken: { [] }) { _ in }
        #expect(tag(b).frame.minX == 8 && tag(b).frame.width == 374 && tag(b).frame.minY == 358)
        b.removeFromSuperview()
    }

    @Test func theTagAndANoteNeverShareAPlace() async {
        let (b, card) = buddy()
        let element = AppGuide.Rect(x: 40, y: 300, width: 300, height: 44)
        b.ring(1, note: "Best for small teams", color: .systemTeal, ms: 60_000, reduced: true, place: { element }, taken: { [] })
        #expect(card.frame.minY == 358)
        // The guide taps what it just wrote about: the note stays under it, the tag goes above.
        b.hold(1, "Ava · Tapping Best plan", color: .systemTeal, reduced: true, stop: nil, place: { element }, taken: { [] }) { _ in }
        #expect(card.frame.minY == 358 && tag(b).frame.maxY == 286)
        // The other way round: it points, then writes.
        b.hold(2, "Ava", color: .systemTeal, reduced: true, stop: nil, place: { element }, taken: { [] }) { _ in }
        #expect(card.isHidden && tag(b).frame.minY == 358)
        b.ring(2, note: "Best for small teams", color: .systemTeal, ms: 60_000, reduced: true, place: { element }, taken: { [] })
        #expect(tag(b).frame.minY == 358 && card.frame.maxY == 286)
        // The tag's time is up; the note's isn't.
        b.rest(0, back: { nil })
        await frames(b, AppGuide.Motion.fadeMs + 80)
        #expect(tag(b).isHidden && b.ringed == 2 && !card.isHidden && card.alpha == 1)
        // A highlight elsewhere never carries the last act's words along.
        b.hold(3, "Ava · Tapping Continue", color: .systemTeal, reduced: true, stop: nil, place: { element }, taken: { [] }) { _ in }
        b.ring(4, note: "", color: .systemTeal, ms: 60_000, reduced: true, place: { AppGuide.Rect(x: 40, y: 600, width: 300, height: 44) }, taken: { [] })
        #expect(b.ringed == 4 && !b.tagged)
        b.removeFromSuperview()
    }

    // MARK: Beside a pointer

    @Test func theArrowFliesLabelsRestsAndGoesAndTheRingKeepsItsOwnTime() async {
        let (b, card) = buddy()
        let element = AppGuide.Rect(x: 40, y: 300, width: 300, height: 44), view = AppGuide.Size(width: 390, height: 844)
        var there: Bool?
        b.fly(from: AppGuide.Point(x: 100, y: 100), to: AppGuide.Point(x: 136, y: 322), "Ava · Tapping Continue", view, stop: { false }) { there = $0 }
        #expect(b.seen == 1 && tag(b).isHidden)
        await frames(b, AppGuide.Pointer.flightMinMs + 60)
        #expect(there == true && b.tip == AppGuide.Point(x: 136, y: 322))
        #expect(!tag(b).isHidden && !b.tagged)
        b.rest(200, back: { nil })
        b.ring(1, note: "Best for small teams", color: .systemTeal, ms: 60_000, reduced: true, place: { element }, taken: { [] })
        // Past the arrow's rest and its fade.
        await frames(b, 200 + AppGuide.Motion.fadeMs + 120)
        #expect(b.seen == 0 && tag(b).isHidden)
        #expect(b.ringed == 1 && !card.isHidden && card.alpha == 1)
        b.removeFromSuperview()
    }

    @Test func thePointerGoneTheRingTakesOver() async {
        let (b, _) = buddy()
        b.ride(to: AppGuide.Point(x: 200, y: 200))
        #expect(b.seen == 1)
        b.leavePointer()
        await frames(b, AppGuide.Motion.fadeMs + 60)
        #expect(b.seen == 0)
        b.hold(1, "Ava", color: .systemTeal, reduced: true, stop: nil, place: { AppGuide.Rect(x: 20, y: 300, width: 350, height: 44) }, taken: { [] }) { _ in }
        #expect(b.seen == 0 && b.ringed == 1 && b.tagged)
        b.removeFromSuperview()
    }
}
#endif
