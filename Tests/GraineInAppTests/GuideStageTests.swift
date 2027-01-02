#if os(iOS)
import Foundation
import SwiftUI
import Testing
import UIKit
@testable import GraineInApp

/*
 * 0.16.0, THE GUIDE ON A REAL SCREEN (contract page-guide/1 §10.2, §10.4) — what a mark says of the view it is on and
 * how it is used, and what the guide draws: a ring with its tag and its note, which keep to their element, glide to the
 * next, stay on the screen and, beside a typed answer, stay until they may go; the card with that answer, which gives
 * way to what is ringed; an arrow only beside a pointer. Runs on an iOS simulator (UIKit): xcodebuild test -scheme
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

    @Test func aScrollViewGoesPastTheBarOverItsEnd() {
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.contentSize = CGSize(width: 390, height: 3_000)
        scroll.contentOffset = CGPoint(x: 0, y: 1_000)
        // The bar at 738 on the screen, in the list's own points.
        let bar = CGRect(x: 12, y: 1_738, width: 366, height: 60)
        func to(_ y: CGFloat) -> CGFloat {
            guideOffset(scroll, showing: CGRect(x: 20, y: y, width: 350, height: 56), under: [bar]).y
        }
        #expect(to(1_300) == 1_000, "clear of it: it stays put")
        #expect(to(1_730) == 1_132, "behind it: 24 clear of the 60 above the bar")
        #expect(to(2_200) == 1_602, "from below, in one go")
        #expect(to(800) == 776, "above: as without a bar")
        #expect(to(2_940) == 2_156, "the last of it: no farther than the end")
        // A list that pages keeps to whole pages, bar or no bar.
        scroll.isPagingEnabled = true
        scroll.contentOffset = CGPoint(x: 0, y: 844)
        let there = CGRect(x: 12, y: 1_582, width: 366, height: 60)
        #expect(guideOffset(scroll, showing: CGRect(x: 20, y: 1_590, width: 350, height: 56), under: [there]).y == 844, "behind it, on the page in view")
        #expect(guideOffset(scroll, showing: CGRect(x: 20, y: 1_700, width: 350, height: 56), under: [there]).y == 1_688, "on the next page")
    }

    /// A list over the whole screen with the bar floating over its end, and the chat's card above the bar.
    private func listUnderABar() -> (UIWindow, UIScrollView, GuideOwnRegionView, GuideOwnRegionView) {
        let (window, screen) = scene()
        let list = UIScrollView(frame: screen.bounds)
        list.contentInsetAdjustmentBehavior = .never
        list.contentSize = CGSize(width: 390, height: 2_000)
        screen.addSubview(list)
        // All of what the SDK has there as the chat folds away, and the bar: what stays.
        let whole = GuideOwnRegionView(frame: CGRect(x: 12, y: 300, width: 366, height: 498))
        let bar = GuideOwnRegionView(frame: CGRect(x: 12, y: 738, width: 366, height: 60))
        bar.stays = true
        screen.addSubview(whole)
        screen.addSubview(bar)
        return (window, list, whole, bar)
    }

    @Test func whatIsBehindTheBarIsScrolledClearOfItAndTheChatFoldingAwayDoesNotCount() throws {
        let (window, list, whole, bar) = listUnderABar()
        defer { whole.removeFromSuperview(); bar.removeFromSuperview() }
        #expect(GraineGuideStage.shared.standing(in: window) == [bar.frame])
        let behind = UILabel(frame: CGRect(x: 20, y: 730, width: 350, height: 56)), clear = UILabel(frame: CGRect(x: 20, y: 400, width: 350, height: 56))
        list.addSubview(behind)
        list.addSubview(clear)
        let a = mark(behind, "Wallet"), b = mark(clear, "Orders")
        defer { GuideRegistry.shared.remove(a.id); GuideRegistry.shared.remove(b.id) }
        #expect(!b.scrollIntoView(animated: false) && list.contentOffset.y == 0, "under the chat that folds away, in sight without it")
        #expect(a.scrollIntoView(animated: false))
        let at = try #require(a.place(in: window))
        #expect(at.y + at.height == 654)
        #expect(!a.scrollIntoView(animated: false), "clear of it now")
        // Fixed on the screen, in no list: it stays where it is, at once.
        let fixed = UIButton(frame: CGRect(x: 20, y: 740, width: 350, height: 50))
        list.superview?.addSubview(fixed)
        let c = mark(fixed, "Pay")
        defer { GuideRegistry.shared.remove(c.id) }
        #expect(!c.scrollIntoView(animated: false))
    }

    @Test func aMarkThatMovesItsListItselfIsAskedToGoPastTheBar() async throws {
        let (window, _, whole, bar) = listUnderABar()
        defer { whole.removeFromSuperview(); bar.removeFromSuperview() }
        // Its own way brought it to the end of its list: behind the bar.
        var y: CGFloat = 844 - 56
        var asked: [CGFloat] = []
        var answers = true
        let made = GraineGuide.register(GraineGuideTarget(
            name: "Wallet", role: .button, frame: { CGRect(x: 20, y: y, width: 350, height: 56) }, scrollIntoView: {},
            scrollBy: { far, done in
                asked.append(far)
                y -= far
                if answers { done(far) }
            }
        ))
        defer { made.remove() }
        func past() async -> Double {
            let from = CACurrentMediaTime()
            await withCheckedContinuation { done in GraineGuideStage.shared.goPastTheBar(made.id, in: window) { done.resume() } }
            return CACurrentMediaTime() - from
        }
        #expect(await past() < 0.5)
        #expect(asked == [190] && y + 56 == 654)
        // Clear of it: it isn't asked again.
        _ = await past()
        #expect(asked.count == 1)
        // One that never answers is waited for a second at most.
        y = 760
        answers = false
        let waited = await past()
        #expect(waited > 0.9 && waited < 2 && asked.count == 2)
    }

    @Test func aListOnItsOwnWayToTheMarkIsAskedAgainOnceItIsStill() async throws {
        let (window, _, whole, bar) = listUnderABar()
        defer { whole.removeFromSuperview(); bar.removeFromSuperview() }
        var y: CGFloat = 844 - 20
        var asked: [CGFloat] = []
        var takes: (CGFloat) -> CGFloat = { _ in 0 }
        let made = GraineGuide.register(GraineGuideTarget(
            name: "Wallet", role: .button, frame: { CGRect(x: 20, y: y, width: 350, height: 56) }, scrollIntoView: {},
            scrollBy: { far, done in
                asked.append(far)
                let went = takes(far)
                y -= went
                done(went)
            }
        ))
        defer { made.remove() }
        func past() async -> Double {
            let from = CACurrentMediaTime()
            await withCheckedContinuation { done in GraineGuideStage.shared.goPastTheBar(made.id, in: window) { done.resume() } }
            return CACurrentMediaTime() - from
        }
        // Compose's list set off late to bring it in: it takes no step of ours until the mark is there, behind the bar.
        Task {
            for step in [10, 26] as [CGFloat] {
                await pause(60)
                y -= step
            }
            takes = { $0 }
        }
        #expect(await past() < 0.9)
        #expect(asked.count == 2 && y + 56 == 654)
        // At its end: as far as it goes, asked once more, and left there.
        asked = []
        y = 760
        var left: CGFloat = 30
        takes = { far in
            let went = min(far, left)
            left -= went
            return went
        }
        #expect(await past() < 0.6)
        #expect(asked.count == 2 && y == 730)
        // Asked three times at most, however little it goes each time.
        asked = []
        takes = { _ in 2 }
        _ = await past()
        #expect(asked.count == 3 && y == 724)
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

    @Test func aChatBesideTheAppIsKnownToStandOnWhatIsUnderItsMiddle() {
        let (window, screen) = scene()
        let chat = GuideOwnRegionView(frame: CGRect(x: 180, y: 300, width: 200, height: 400))
        screen.addSubview(chat)
        defer { chat.removeFromSuperview() }
        let stage = GraineGuideStage.shared
        func covered(_ x: Double, _ y: Double, _ width: Double) -> Bool {
            stage.chatCovers(AppGuide.Rect(x: x, y: y, width: width, height: 40), in: window)
        }
        #expect(!covered(20, 500, 350), "the bar, or a chat that folded already")
        chat.chat = true
        #expect(covered(20, 500, 350), "across the screen")
        #expect(!covered(20, 500, 200) && !covered(20, 200, 350), "beside it, above it")
        chat.isHidden = true
        #expect(!covered(20, 500, 350))
    }

    @Test func theKeyboardOfAChatBesideTheAppStandsOnItTooWhileItIsTypedIn() {
        let (window, screen) = scene()
        let chat = GuideOwnRegionView(frame: CGRect(x: 180, y: 100, width: 200, height: 300))
        let message = UITextField(frame: CGRect(x: 190, y: 350, width: 180, height: 40))
        let pincode = UITextField(frame: CGRect(x: 20, y: 60, width: 150, height: 40))
        for v in [chat, message, pincode] as [UIView] { screen.addSubview(v) }
        chat.chat = true
        let keys = CGRect(x: 0, y: 500, width: 390, height: 344)
        func keyboard(_ name: Notification.Name) {
            NotificationCenter.default.post(name: name, object: nil, userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: keys)])
        }
        defer {
            keyboard(UIResponder.keyboardWillHideNotification)
            chat.removeFromSuperview()
        }
        let stage = GraineGuideStage.shared
        func covered() -> Bool { stage.chatCovers(AppGuide.Rect(x: 20, y: 700, width: 350, height: 44), in: window) }
        #expect(message.becomeFirstResponder())
        #expect(!covered() && stage.standing(in: window).isEmpty, "no keyboard on the screen")
        keyboard(UIResponder.keyboardWillChangeFrameNotification)
        #expect(covered() && stage.standing(in: window) == [keys], "a button at the foot of the screen")
        #expect(pincode.becomeFirstResponder())
        #expect(!covered() && stage.standing(in: window).isEmpty, "the app's own field: the chat going would not put it away")
    }

    @Test func theBarCountsWhereItComesToRestWhenTheKeyboardLeavesWithTheChat() {
        let (window, screen) = scene()
        // The person types in the chat: the keyboard has the bar 290 up, the chat on it, what the agent drew above that.
        let bar = GuideOwnRegionView(frame: CGRect(x: 12, y: 448, width: 366, height: 60))
        let chat = GuideOwnRegionView(frame: CGRect(x: 12, y: 140, width: 366, height: 300))
        let drawn = GuideOwnRegionView(frame: CGRect(x: 12, y: 32, width: 366, height: 100))
        let message = UITextField(frame: CGRect(x: 30, y: 390, width: 300, height: 40))
        let pincode = UITextField(frame: CGRect(x: 20, y: 520, width: 150, height: 30))
        for v in [bar, chat, drawn, message, pincode] as [UIView] { screen.addSubview(v) }
        for v in [bar, drawn] {
            v.stays = true
            v.raised = 290
        }
        chat.chat = true
        func keyboard(_ name: Notification.Name) {
            let keys = CGRect(x: 0, y: 516, width: 390, height: 328)
            NotificationCenter.default.post(name: name, object: nil, userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: keys)])
        }
        defer {
            keyboard(UIResponder.keyboardWillHideNotification)
            for v in [bar, chat, drawn] { v.removeFromSuperview() }
        }
        let stage = GraineGuideStage.shared
        func on(_ y: CGFloat) -> [CGRect] {
            [CGRect(x: 12, y: y, width: 366, height: 60), CGRect(x: 12, y: y - 108, width: 366, height: 100)]
        }
        #expect(message.becomeFirstResponder())
        keyboard(UIResponder.keyboardWillChangeFrameNotification)
        #expect(stage.rested(in: window) == on(738), "down on its foot, and what the agent drew right on it")
        #expect(pincode.becomeFirstResponder())
        #expect(stage.rested(in: window) == on(448), "up for a field of the app's own, which stays")
    }

    @Test func aNoteChosenAsTheChatFoldsIsRightOnceTheBarIsDown() async {
        let (window, screen) = scene()
        // The bar 290 up with the chat's keyboard, the card for the answer's words on it, a button at the screen's foot.
        let bar = GuideOwnRegionView(frame: CGRect(x: 12, y: 448, width: 366, height: 60))
        let chat = GuideOwnRegionView(frame: CGRect(x: 12, y: 140, width: 366, height: 300))
        let message = UITextField(frame: CGRect(x: 30, y: 390, width: 300, height: 40))
        let pincode = UITextField(frame: CGRect(x: 20, y: 520, width: 150, height: 30))
        let place = GuideFoldedPlace()
        let card = UIHostingController(rootView: GuideFoldedRegion(place: place))
        card.view.frame = CGRect(x: 12, y: 384, width: 366, height: 56)
        for v in [bar, chat, card.view, message, pincode] as [UIView] { screen.addSubview(v) }
        (bar.stays, bar.raised, chat.chat) = (true, 290, true)
        window.layoutIfNeeded()
        await pause(50)
        let keys = CGRect(x: 0, y: 516, width: 390, height: 328)
        func keyboard(_ name: Notification.Name) {
            NotificationCenter.default.post(name: name, object: nil, userInfo: [UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: keys)])
        }
        defer {
            keyboard(UIResponder.keyboardWillHideNotification)
            for v in [bar, chat, card.view] as [UIView] { v.removeFromSuperview() }
        }
        let stage = GraineGuideStage.shared
        func at(_ y: CGFloat) -> AppGuide.Rect { AppGuide.Rect(x: 12, y: Double(y), width: 366, height: 60) }
        func taken(_ r: AppGuide.Rect) -> Bool { stage.taken(in: window).contains(r) }
        /// Which side a note chooses now beside an element this high up, ringed: 0 under it, 1 above it.
        func chosen(_ y: Double) -> Int {
            stage.makeWay(for: CGRect(x: 12, y: y - 8, width: 366, height: 64))
            return AppGuide.notePlace(AppGuide.Rect(x: 20, y: y, width: 350, height: 48), AppGuide.Size(width: 90, height: 30),
                                      AppGuide.Size(width: 390, height: 844), side: -1, taken: { stage.taken(in: window) }).side
        }

        // The keyboard is there for a field of the app's own, and stays: everything as it is.
        #expect(pincode.becomeFirstResponder())
        keyboard(UIResponder.keyboardWillChangeFrameNotification)
        stage.comesToRest(in: window)
        #expect(taken(AppGuide.Rect(keys)) && taken(at(448)) && !taken(at(738)))
        stage.makeWay(for: CGRect(x: 12, y: 662, width: 366, height: 64))
        #expect(!place.givesWay, "the bar stays up, and its card with it")

        // The chat's: it leaves, and the chat on its way out is in nobody's way.
        #expect(message.becomeFirstResponder())
        stage.comesToRest(in: window)
        #expect(!taken(AppGuide.Rect(keys)) && !taken(AppGuide.Rect(chat.frame)) && taken(at(448)) && taken(at(738)))
        #expect(chosen(670) == 1, "never where the bar comes down")
        #expect(place.givesWay, "and the words don't come down over the button")
        #expect(chosen(380) == 1, "a button the app's own layout still has up with the bar: not on the bar either")
        #expect(chosen(610) == 1, "one just above where the words will stand")
        #expect(chosen(300) == 0)
        // As long as the bar is on its way, a sheet's goes down late.
        bar.frame.origin.y = 600
        await pause(500)
        #expect(taken(at(600)) && taken(at(738)))
        bar.frame.origin.y = 738
        keyboard(UIResponder.keyboardWillHideNotification)
        #expect(chosen(670) == 1)
        // It is there. Up again with the keyboard, everything counts where it is.
        bar.frame.origin.y = 448
        keyboard(UIResponder.keyboardWillChangeFrameNotification)
        #expect(taken(at(448)) && !taken(at(738)) && taken(AppGuide.Rect(keys)))
    }

    @Test func theAppsListBehindTheChatIsTheScreensAndTheChatsThreadNever() {
        let (window, screen) = scene()
        let list = UIScrollView(frame: screen.bounds), thread = UIScrollView(frame: CGRect(x: 0, y: 100, width: 390, height: 640))
        list.contentSize = CGSize(width: 390, height: 3_000)
        thread.contentSize = CGSize(width: 390, height: 2_000)
        screen.addSubview(list)
        // The bar's chat in a view of its own: the thread drawn over what says whose it is, as SwiftUI lays them out.
        let bar = UIView(frame: screen.bounds), chat = GuideOwnRegionView(frame: screen.bounds), within = UIView(frame: screen.bounds)
        screen.addSubview(bar)
        bar.addSubview(chat)
        bar.addSubview(within)
        within.addSubview(thread)
        defer { chat.removeFromSuperview() }
        let stage = GraineGuideStage.shared
        #expect(stage.ownRects(window) == [screen.bounds])
        #expect(stage.mainScroll(window) === list, "all of it behind the chat")
        // An iPad's panel over the middle of the list.
        chat.frame = CGRect(x: 100, y: 200, width: 280, height: 600)
        thread.frame = CGRect(x: 100, y: 260, width: 280, height: 480)
        #expect(stage.mainScroll(window) === list)
        list.isHidden = true
        #expect(stage.mainScroll(window) == nil, "the thread is the SDK's own")
        #expect(GraineGuideStage.isOver(thread, chat) && !GraineGuideStage.isOver(chat, thread))
        #expect(GraineGuideStage.isOver(thread, within) && !GraineGuideStage.isOver(within, thread), "inside it")
        #expect(!GraineGuideStage.isOver(list, chat))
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

    // MARK: Beside a typed answer

    private func hold(_ b: GuideBuddyView, _ id: Int, _ element: AppGuide.Rect, _ words: String = "Ava", taken: @escaping () -> [AppGuide.Rect] = { [] }) {
        b.hold(id, words, color: .systemTeal, reduced: true, stop: nil, place: { element }, taken: taken) { _ in }
    }

    @Test func aHighlightStaysPastItsTimeUntilItMayGo() async {
        let (b, card) = buddy()
        let element = AppGuide.Rect(x: 40, y: 300, width: 300, height: 44)
        b.ring(1, note: "Best for small teams", color: .systemTeal, ms: 100, stayMs: 60_000, reduced: true, place: { element }, taken: { [] })
        await frames(b, 100 + AppGuide.Motion.fadeMs + 120)
        #expect(b.ringed == 1 && !card.isHidden && card.alpha == 1, "there is no voice to have gone with it")
        b.letGo()
        await frames(b, AppGuide.Motion.fadeMs + 120)
        #expect(b.ringed == nil && card.isHidden)
        // It may go before its own time is over: it keeps that.
        b.ring(1, note: "", color: .systemTeal, ms: 500, stayMs: 60_000, reduced: true, place: { element }, taken: { [] })
        b.letGo()
        await frames(b, 200)
        #expect(b.ringed == 1)
        await frames(b, 300 + AppGuide.Motion.fadeMs + 120)
        #expect(b.ringed == nil)
        b.removeFromSuperview()
    }

    @Test func whatWasPointedAtStaysWithItsTagUntilSomethingElseIsShown() async {
        let (b, _) = buddy()
        let first = AppGuide.Rect(x: 20, y: 300, width: 350, height: 44), second = AppGuide.Rect(x: 20, y: 500, width: 350, height: 44)
        hold(b, 1, first)
        b.rest(100, stayMs: 60_000, back: { nil })
        await frames(b, 100 + AppGuide.Motion.fadeMs + 120)
        #expect(b.ringed == 1 && b.tagged && tag(b).alpha == 1)
        // A tap that follows rests its own time and goes: done is done.
        hold(b, 2, second, "Ava · Tapping Continue")
        b.rest(100, back: { nil })
        await frames(b, 100 + AppGuide.Motion.fadeMs + 120)
        #expect(b.ringed == nil && !b.tagged)
        // So does a tap on the very element that stayed.
        hold(b, 1, first)
        b.rest(100, stayMs: 60_000, back: { nil })
        hold(b, 1, first, "Ava · Tapping Wallet")
        b.rest(100, back: { nil })
        await frames(b, 100 + AppGuide.Motion.fadeMs + 120)
        #expect(b.ringed == nil && !b.tagged)
        b.removeFromSuperview()
    }

    @Test func theTagFindsItsSideAgainWhenWhatStandsThereChanges() async {
        let (b, _) = buddy()
        let element = AppGuide.Rect(x: 20, y: 500, width: 350, height: 44)
        var taken: [AppGuide.Rect] = []
        hold(b, 1, element, taken: { taken })
        b.rest(100, stayMs: 60_000, back: { nil })
        #expect(tag(b).frame.minY == 558)
        // The bar rises with the answer's card: the tag would be under it.
        taken = [AppGuide.Rect(x: 0, y: 560, width: 390, height: 284)]
        await frames(b, 60)
        #expect(tag(b).frame.minY == 558, "it never jumps about by itself")
        b.chooseAgain()
        await frames(b, 60)
        #expect(tag(b).frame.maxY == 486)
        // The card goes again: under the element is free, and so is above it. It stays.
        taken = []
        b.chooseAgain()
        await frames(b, 60)
        #expect(tag(b).frame.maxY == 486)
        b.removeFromSuperview()
    }

    @Test func theStageHearsWhereTheRingIsAndThatItWent() async {
        let (b, _) = buddy()
        var heard: [CGRect?] = []
        b.drew = { heard.append($0) }
        b.ring(1, note: "", color: .systemTeal, ms: 60, reduced: true, place: { AppGuide.Rect(x: 20, y: 300, width: 350, height: 44) }, taken: { [] })
        let ring = heard.last.flatMap { $0 }
        #expect(ring?.contains(CGRect(x: 20, y: 300, width: 350, height: 44)) == true)
        await frames(b, 60 + AppGuide.Motion.fadeMs + 120)
        #expect(heard.last == .some(nil))
        b.removeFromSuperview()
    }

    @Test func theCardWithTheAnswerGivesWayToWhatIsRinged() async {
        let (window, screen) = scene()
        let stage = GraineGuideStage.shared
        // The bar's whole place, and the card at the top of it.
        let whole = CGRect(x: 16, y: 690, width: 358, height: 122)
        let bar = GuideOwnRegionView(frame: whole)
        screen.addSubview(bar)
        let place = GuideFoldedPlace()
        let card = UIHostingController(rootView: GuideFoldedRegion(place: place))
        card.view.frame = CGRect(x: 16, y: 690, width: 358, height: 56)
        screen.addSubview(card.view)
        window.layoutIfNeeded()
        await pause(50)
        #expect(stage.ownRects(window) == [whole])
        // The ring of a button that stands under it.
        stage.makeWay(for: CGRect(x: 30, y: 650, width: 330, height: 60))
        #expect(place.givesWay)
        #expect(stage.ownRects(window) == [CGRect(x: 16, y: 746, width: 358, height: 66)], "its place is the app's, for a touch too")
        // One clear of it: the card is back.
        stage.makeWay(for: CGRect(x: 30, y: 600, width: 330, height: 60))
        #expect(!place.givesWay && stage.ownRects(window) == [whole])
        stage.makeWay(for: CGRect(x: 30, y: 700, width: 330, height: 30))
        #expect(place.givesWay)
        stage.makeWay(for: nil)
        #expect(!place.givesWay, "the ring went")
        bar.removeFromSuperview()
        card.view.removeFromSuperview()
    }

    @Test func aCardAcrossAControlLeavesWhatIsAboveAndUnderIt() {
        let bar = CGRect(x: 0, y: 100, width: 300, height: 200)
        #expect(GraineGuideStage.without(CGRect(x: 0, y: 150, width: 300, height: 40), bar)
            == [CGRect(x: 0, y: 100, width: 300, height: 50), CGRect(x: 0, y: 190, width: 300, height: 110)])
        #expect(GraineGuideStage.without(CGRect(x: 0, y: 80, width: 300, height: 40), bar) == [CGRect(x: 0, y: 120, width: 300, height: 180)])
        #expect(GraineGuideStage.without(bar, bar).isEmpty)
        #expect(GraineGuideStage.without(CGRect(x: 0, y: 400, width: 300, height: 40), bar) == [bar])
    }

    // MARK: Another screen on its way in

    /// A tab with a screen on a stack, in a window of its own. No window here has a scene, so nothing that slides in ever
    /// arrives: that it is seen while it is on its way is what can be told.
    private func tabbed(_ screens: Int = 1) -> (UIWindow, UITabBarController, UINavigationController) {
        let (window, _) = scene()
        let nav = UINavigationController()
        nav.viewControllers = (0..<screens).map { _ in UIViewController() }
        let tabs = UITabBarController()
        tabs.viewControllers = [nav]
        window.rootViewController = tabs
        window.layoutIfNeeded()
        return (window, tabs, nav)
    }

    @Test func aScreenPushedPresentedOrLeftIsOnItsWay() async {
        let (pushing, tabs, nav) = tabbed()
        await pause(50)
        #expect(!GraineGuideStage.moving(tabs))
        nav.pushViewController(UIViewController(), animated: true)
        #expect(GraineGuideStage.moving(tabs), "pushed, inside a tab")

        let (presenting, over, _) = tabbed()
        await pause(50)
        over.present(UIViewController(), animated: true)
        #expect(GraineGuideStage.moving(over), "presented")

        let (leaving, left, back) = tabbed(2)
        await pause(50)
        #expect(!GraineGuideStage.moving(left))
        back.popViewController(animated: true)
        #expect(GraineGuideStage.moving(left), "left again")
        withExtendedLifetime((pushing, presenting, leaving)) {}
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
