#if os(iOS)
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/*
 * WHERE THE GUIDE SHOWS WHAT IT DOES (contract §10.4) — the screen it reads, the ring and the tag it draws above the
 * app, the person's own touches it gives way to, and the arrow beside an iPad's pointer: a screen nobody points at with
 * a pointer never shows one. Main thread.
 *
 * It is drawn in its own layer at the top of the app's window: that never takes a touch (the layer is not
 * interactive), and the app's styles never reach it. Touches are only watched — by a recogniser that recognises
 * alongside every other, and fails at once — so a tap of the person's own reaches the app as it always does and
 * stops the guide (`taken_over`).
 */

/// The SDK's own controls on screen — the bar, its chat, the launcher: a touch there is never the person taking over,
/// and nothing the guide says stands over them. `stays`: it stands over the app while the guide shows something, too —
/// the bar, and what the chat doesn't take along as it folds away. `chat`: the bar's chat, in any of its sizes, which folds
/// away for what the guide shows, and the keyboard it has up with it. `raised`: how far the keyboard has it up.
struct GraineGuideOwnRegion: UIViewRepresentable {
    var stays = false
    var chat = false
    var raised: CGFloat = 0

    func makeUIView(context: Context) -> GuideOwnRegionView {
        let v = GuideOwnRegionView(frame: .zero)
        (v.stays, v.chat, v.raised) = (stays, chat, raised)
        return v
    }

    func updateUIView(_ view: GuideOwnRegionView, context: Context) { (view.stays, view.chat, view.raised) = (stays, chat, raised) }
}

final class GuideOwnRegionView: UIView {
    var stays = false
    var chat = false
    var raised: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        GraineGuideStage.shared.own(self)
    }
}

/// The card with the folded chat's words (`GraineFoldedCard`): where it is, and whether it gives way — what the guide
/// shows is there. Main thread.
final class GuideFoldedPlace: ObservableObject {
    @Published fileprivate(set) var givesWay = false
    fileprivate weak var view: UIView?

    /// Where a touch is the card's, in its window's points: nowhere while it gives way.
    var takes: CGRect? { givesWay ? nil : view?.window.flatMap { rect(in: $0) } }

    fileprivate func rect(in w: UIWindow) -> CGRect? {
        guard let v = view, v.window === w, v.bounds.width > 0, v.bounds.height > 0 else { return nil }
        return v.convert(v.bounds, to: w)
    }
}

/// Behind that card, so the stage knows its place.
struct GuideFoldedRegion: UIViewRepresentable {
    let place: GuideFoldedPlace

    func makeUIView(context: Context) -> UIView {
        let v = UIView(frame: .zero)
        v.isUserInteractionEnabled = false
        v.backgroundColor = .clear
        v.accessibilityElementsHidden = true
        place.view = v
        GraineGuideStage.shared.own(place)
        return v
    }

    func updateUIView(_ view: UIView, context: Context) {}
}

/// Watches touches; never one of its own. Recognises alongside everything and fails at once.
final class GuideTouchRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    var onTouch: ((CGPoint) -> Void)?

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        requiresExclusiveTouchType = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first, let view = view { onTouch?(touch.location(in: view)) }
        state = .failed
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool { false }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { false }
}

final class GraineGuideStage: NSObject, UIGestureRecognizerDelegate {
    static let shared = GraineGuideStage()

    /// Touches of the person's own, not on the SDK's controls, since the app started.
    private(set) var touches = 0
    private weak var window: UIWindow?
    private var watcher: GuideTouchRecognizer?
    private var hover: UIHoverGestureRecognizer?
    private var buddy: GuideBuddyView?
    private var owners: [Weak<GuideOwnRegionView>] = []
    /// The cards with a folded chat's words, and the SDK's own controls where they were as the ring was last drawn.
    private var cards: [Weak<GuideFoldedPlace>] = []
    private var ownLast: [CGRect] = []
    private var screens: [Weak<GraineGuideScreen>] = []
    /// The iPad's pointer, while it is over the app: the only thing that brings an arrow.
    private var pointer: CGPoint?
    /// Something is being shown: the arrow beside the pointer waits.
    private var acting = false
    /// The person's touches when the last act began; nil after one that only points or reads.
    private var actedAt: Int?
    /// The keyboard, while it is up: a note never hides behind it.
    private let keyboard = GraineKeyboardObserver()
    /// A chat folded away just now: where the bar comes to rest, and whether the chat's keyboard leaves with it.
    private struct Fold {
        let to: [CGRect]
        let at: CFTimeInterval
        let keyboardLeaves: Bool
    }
    private var lastFold: Fold?
    /// As long as the chat takes to go; and the bar to come down with its keyboard, at most: a sheet goes first.
    private static let foldTakes = 0.4, comesDownWithin = 1.0
    /// The ring as it was last drawn.
    private var ringLast: CGRect?
    /// How often a mark's own list is asked to go past the bar, at most.
    private static let goes = 3
    private weak var watchedScroll: UIScrollView?
    private var scrollWatch: NSKeyValueObservation?
    /// The main list as last looked for — a walk of the screen's views, done at most once a second for the snapshot.
    private weak var foundScroll: UIScrollView?
    private weak var foundUnder: UIView?
    private var foundAt: CFTimeInterval = -1
    /// The app is out of sight — the phone locked, another app in front — while a call goes on: nothing is listed, and
    /// nothing is done where the person can't see it.
    var away = UIApplication.shared.applicationState == .background {
        didSet { if away != oldValue { GuideRegistry.shared.changed() } }
    }

    private struct Weak<T: AnyObject> {
        weak var value: T?
    }

    override init() {
        super.init()
        for (name, gone) in [(UIApplication.didEnterBackgroundNotification, true), (UIApplication.willEnterForegroundNotification, false)] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.away = gone }
        }
    }

    // MARK: The window

    /// The window the person is on: the app's, or the front one of those it opened over it that take every touch — a
    /// dialog in a window of its own (Compose Multiplatform 1.10's), not a toast's that lets them through.
    static func frontWindow() -> UIWindow? {
        guard let key = GraineVoice.keyWindow(), let scene = key.windowScene else { return GraineVoice.keyWindow() }
        return front(of: key, among: scene.windows)
    }

    static func front(of key: UIWindow, among windows: [UIWindow]) -> UIWindow {
        guard let at = windows.firstIndex(of: key) else { return key }
        return windows[(at + 1)...].last { w in
            // The system's own (the keyboard's) hold no marks.
            let name = NSStringFromClass(type(of: w))
            guard type(of: w) == UIWindow.self || !(name.hasPrefix("UI") || name.hasPrefix("_UI")) else { return false }
            return !w.isHidden && w.alpha > 0.01 && w.rootViewController != nil && takesEveryTouch(w)
        } ?? key
    }

    /// In the middle and near each corner, a touch stays with this window.
    private static func takesEveryTouch(_ w: UIWindow) -> Bool {
        let b = w.bounds
        guard b.width > 0, b.height > 0 else { return false }
        let spots: [(CGFloat, CGFloat)] = [(0.5, 0.5), (0.02, 0.02), (0.98, 0.02), (0.02, 0.98), (0.98, 0.98)]
        return spots.allSatisfy { w.hitTest(CGPoint(x: b.minX + b.width * $0.0, y: b.minY + b.height * $0.1), with: nil) != nil }
    }

    /// The window the person is on now, with the watchers on it.
    @discardableResult
    func attach() -> UIWindow? {
        guard let w = Self.frontWindow() else { return nil }
        if window !== w {
            if let old = watcher { old.view?.removeGestureRecognizer(old) }
            if let old = hover { old.view?.removeGestureRecognizer(old) }
            buddy?.removeFromSuperview()
            buddy = nil
            makeWay(for: nil)
            let watch = GuideTouchRecognizer()
            watch.onTouch = { [weak self] point in self?.touched(at: point) }
            w.addGestureRecognizer(watch)
            watcher = watch
            if w.traitCollection.userInterfaceIdiom == .pad {
                let h = UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:)))
                h.delegate = self
                h.cancelsTouchesInView = false
                w.addGestureRecognizer(h)
                hover = h
            }
            window = w
        }
        return w
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    private func size(_ w: UIWindow) -> AppGuide.Size {
        AppGuide.Size(width: Double(w.bounds.width), height: Double(w.bounds.height))
    }

    var viewRect: AppGuide.Rect {
        guard let w = window ?? Self.frontWindow() else { return AppGuide.Rect(x: 0, y: 0, width: 0, height: 0) }
        return AppGuide.Rect(x: 0, y: 0, width: Double(w.bounds.width), height: Double(w.bounds.height))
    }

    // MARK: The SDK's own controls

    func own(_ view: GuideOwnRegionView) {
        owners.removeAll { $0.value == nil || $0.value === view }
        if view.window != nil { owners.append(Weak(value: view)) }
    }

    func own(_ card: GuideFoldedPlace) {
        cards.removeAll { $0.value == nil || $0.value === card }
        cards.append(Weak(value: card))
    }

    /// Where they are — less the card that gives way: its place is the app's again, for what is ringed there and for a
    /// touch on it.
    func ownRects(_ w: UIWindow) -> [CGRect] {
        let hidden = cards.compactMap { c in c.value.flatMap { $0.givesWay ? $0.rect(in: w) : nil } }
        return owners.flatMap { weak -> [CGRect] in
            guard let v = weak.value, v.window === w, guideVisible(v), v.bounds.width > 0, v.bounds.height > 0 else { return [] }
            return hidden.reduce([v.convert(v.bounds, to: w)]) { left, card in left.flatMap { Self.without(card, $0) } }
        }
    }

    /// What stands over the app while the guide shows something.
    func standing(in w: UIWindow) -> [CGRect] {
        if let fold = folding(in: w) { return fold.to }
        return regions(in: w) { $0.stays }.map(\.at) + chatKeyboard(w)
    }

    /// The same once the chat has folded away: a component the agent drew on the bar itself, and the bar down on its
    /// foot where the keyboard leaves with the chat — not where that is the app's, for a field of its own.
    func rested(in w: UIWindow) -> [CGRect] {
        let leaves = typedInChat(w)
        var on: CGFloat?
        return regions(in: w) { $0.stays && !$0.chat }.sorted { $0.at.maxY > $1.at.maxY }.map { own in
            let at = own.at.offsetBy(dx: 0, dy: on.map { $0 - own.at.maxY } ?? (leaves ? own.view.raised : 0))
            on = at.minY - CGFloat(VoiceBar.stackGap)
            return at
        }
    }

    /// The chat has folded away: what stays over the app counts from now on where it comes to rest.
    func comesToRest(in w: UIWindow) {
        lastFold = Fold(to: rested(in: w), at: CACurrentMediaTime(), keyboardLeaves: typedInChat(w))
    }

    /// The fold still under way; nil once the chat is gone and the bar is down.
    private func folding(in w: UIWindow) -> Fold? {
        guard let fold = lastFold else { return nil }
        let since = CACurrentMediaTime() - fold.at
        if since < Self.foldTakes || since < Self.comesDownWithin && wayDown(fold, in: w) > 1 { return fold }
        lastFold = nil
        return nil
    }

    /// How far the bar still has to come down with the keyboard that leaves.
    private func wayDown(_ fold: Fold, in w: UIWindow) -> CGFloat {
        guard fold.keyboardLeaves, let foot = fold.to.first?.maxY else { return 0 }
        return max(0, foot - (regions(in: w) { $0.stays && !$0.chat }.map(\.at.maxY).max() ?? foot))
    }

    /// The keyboard while the person types in the chat: over the app with it, and gone with it.
    private func chatKeyboard(_ w: UIWindow) -> [CGRect] { typedInChat(w) ? [keyboard.frame].compactMap { $0 } : [] }

    private func typedInChat(_ w: UIWindow) -> Bool {
        guard keyboard.frame != nil, let field = Self.firstResponder(w) else { return false }
        let at = field.convert(field.bounds, to: w)
        return isOwn(field, at: CGPoint(x: at.midX, y: at.midY), in: w) { $0.chat }
    }

    private static func firstResponder(_ v: UIView) -> UIView? {
        v.isFirstResponder ? v : v.subviews.lazy.compactMap { firstResponder($0) }.first
    }

    private func regions(in w: UIWindow, _ which: (GuideOwnRegionView) -> Bool) -> [(view: GuideOwnRegionView, at: CGRect)] {
        owners.compactMap { weak in
            guard let v = weak.value, which(v), v.window === w, guideVisible(v), v.bounds.width > 0, v.bounds.height > 0 else { return nil }
            return (v, v.convert(v.bounds, to: w))
        }
    }

    /// What is left of a control's place above and under a card across it.
    static func without(_ card: CGRect, _ r: CGRect) -> [CGRect] {
        guard r.intersects(card) else { return [r] }
        return [
            CGRect(x: r.minX, y: r.minY, width: r.width, height: max(0, card.minY - r.minY)),
            CGRect(x: r.minX, y: card.maxY, width: r.width, height: max(0, r.maxY - card.maxY)),
        ].filter { $0.height > 0 }
    }

    private func touched(at point: CGPoint) {
        guard let w = window else { return }
        if ownRects(w).contains(where: { $0.contains(point) }) { return }
        touches += 1
        letGo()
    }

    /// The card with the folded chat's words never stands on what the guide shows: while it would, or would come down
    /// over it with the bar, it gives way.
    func makeWay(for ring: CGRect?) {
        ringLast = ring
        for place in cards.compactMap(\.value) {
            var covers = false
            if let ring = ring, let w = place.view?.window, var way = place.rect(in: w) {
                if let fold = folding(in: w) { way.size.height += wayDown(fold, in: w) }
                covers = way.intersects(ring)
            }
            if place.givesWay != covers { place.givesWay = covers }
        }
    }

    /// The ring as it was drawn just now; nil as it goes. What the SDK's own controls do meanwhile — the keyboard, the
    /// card, a component — has the tag and a note look whether their side is still free; past a bar that comes down as
    /// the chat folds away they keep it, and look once it is there.
    private func drew(_ ring: CGRect?) {
        makeWay(for: ring)
        guard ring != nil, let w = window, folding(in: w) == nil else { return }
        let own = ownRects(w)
        if own == ownLast { return }
        ownLast = own
        buddy?.chooseAgain()
    }

    /// Another of the app's screens is on its way in: one is being pushed, presented or left.
    var arriving: Bool {
        guard let root = (window ?? Self.frontWindow())?.rootViewController else { return false }
        return Self.moving(root)
    }

    static func moving(_ root: UIViewController) -> Bool {
        var screens = [root]
        var next = 0
        while next < screens.count && next < 200 {
            let vc = screens[next]
            next += 1
            if vc.transitionCoordinator != nil { return true }
            screens.append(contentsOf: vc.children)
            if let over = vc.presentedViewController, over.presentingViewController === vc { screens.append(over) }
        }
        return false
    }

    // MARK: What the screen shows

    /// The marked elements on screen now; one behind a screen the app presented over it is not shown, and none is while
    /// the app is out of sight.
    func targets() -> [AppGuide.Target] {
        guard let w = attach() else { return [] }
        let top = topScreen(w)
        var out: [AppGuide.Target] = []
        for entry in GuideRegistry.shared.all() {
            guard var t = entry.target(in: w) else { continue }
            if away { t.shown = false }
            if t.shown, let top = top?.view, let anchor = entry.anchor, !anchor.isDescendant(of: top) { t.shown = false }
            out.append(t)
        }
        return out
    }

    /// The screen presented on top of the app — past the SDK's own chat presented over it (that one steps aside when
    /// the guide acts: `GraineGuide.onStepAside`); nil when nothing is.
    func topScreen(_ w: UIWindow) -> UIViewController? {
        var chain: [UIViewController] = []
        var next = w.rootViewController?.presentedViewController
        while let vc = next {
            chain.append(vc)
            next = vc.presentedViewController
        }
        while let last = chain.last, isOwn(last.view) { chain.removeLast() }
        return chain.last
    }

    /// The SDK's own chat is in this view.
    private func isOwn(_ view: UIView?) -> Bool {
        guard let view = view else { return false }
        return owners.contains { $0.value?.isDescendant(of: view) == true }
    }

    /// The screen's main list: the largest scrolling view in sight that is not the SDK's own.
    func mainScroll(_ w: UIWindow) -> UIScrollView? {
        let root: UIView = topScreen(w)?.view ?? w
        let own = ownRects(w)
        var best: (UIScrollView, CGFloat)?
        var queue: [UIView] = [root]
        var next = 0
        while next < queue.count && next < 4_000 {
            let v = queue[next]
            next += 1
            if v === buddy || v.isHidden || v.alpha < 0.01 { continue }
            if let s = v as? UIScrollView, s.isScrollEnabled, s.window === w {
                let inset = s.adjustedContentInset
                let scrolls = s.contentSize.height + inset.top + inset.bottom > s.bounds.height + 1
                let r = s.convert(s.bounds, to: w).intersection(w.bounds)
                let mid = CGPoint(x: r.midX, y: r.midY)
                if scrolls, !r.isNull, r.width > 40, r.height > 40, !isOwn(s, at: mid, in: w), !covered(s, at: r, in: w, own: own) {
                    let area = r.width * r.height
                    if best == nil || area > best!.1 { best = (s, area) }
                }
            }
            queue.append(contentsOf: v.subviews)
        }
        return best?.0
    }

    /// A view in one of the SDK's own — the chat's thread, its field: its middle is on that, and it is drawn over it. The
    /// app's list behind a chat is drawn under it.
    private func isOwn(_ view: UIView, at mid: CGPoint, in w: UIWindow, _ which: (GuideOwnRegionView) -> Bool = { _ in true }) -> Bool {
        regions(in: w, which).contains { $0.at.contains(mid) && Self.isOver(view, $0.view) }
    }

    /// Drawn over another view of the same window: inside it, or in a branch that comes later.
    static func isOver(_ a: UIView, _ b: UIView) -> Bool {
        func path(_ v: UIView) -> [UIView] { sequence(first: v, next: \.superview).reversed() }
        let (mine, other) = (path(a), path(b))
        guard let fork = zip(mine, other).first(where: { $0 !== $1 }) else { return mine.count > other.count }
        let beside = fork.0.superview?.subviews ?? []
        return (beside.firstIndex(of: fork.0) ?? 0) > (beside.firstIndex(of: fork.1) ?? 0)
    }

    /// Something lies over the whole of this list — a dialog drawn in the screen's own window: a touch high, midway and
    /// low in it goes elsewhere. The SDK's own controls don't count: its chat steps aside.
    private func covered(_ s: UIScrollView, at r: CGRect, in w: UIWindow, own: [CGRect]) -> Bool {
        [0.25, 0.5, 0.75].allSatisfy { part in
            let p = CGPoint(x: r.midX, y: r.minY + r.height * part)
            guard !own.contains(where: { $0.contains(p) }), let hit = w.hitTest(p, with: nil) else { return false }
            return !hit.isDescendant(of: s) && !s.isDescendant(of: hit)
        }
    }

    /// The main list for the snapshot: looked for again after a second, or when another screen was presented over it.
    private func mainScrollKept(_ w: UIWindow) -> UIScrollView? {
        let root: UIView = topScreen(w)?.view ?? w
        let now = CACurrentMediaTime()
        if foundUnder === root, now - foundAt < 1, foundScroll.map({ $0.window === w }) ?? true { return foundScroll }
        let s = mainScroll(w)
        foundScroll = s
        foundUnder = root
        foundAt = now
        return s
    }

    /// How far down the main list the person is, 0–100. Watching it, so a scroll sends the screen again.
    func scrolled() -> Double? {
        guard let w = window ?? attach(), let s = mainScrollKept(w) else { return nil }
        if watchedScroll !== s {
            watchedScroll = s
            scrollWatch = s.observe(\.contentOffset, options: []) { _, _ in GuideRegistry.shared.changed() }
        }
        let inset = s.adjustedContentInset
        let percent = AppGuide.scrolledPercent(
            offsetY: Double(s.contentOffset.y + inset.top),
            contentHeight: Double(s.contentSize.height + inset.top + inset.bottom),
            viewHeight: Double(s.bounds.height)
        )
        return percent.map(Double.init)
    }

    /// The main list, where it shows now.
    var list: AppGuide.Rect? {
        guard !away, let w = attach(), let s = mainScroll(w) else { return nil }
        let r = s.convert(s.bounds, to: w).intersection(w.bounds)
        return AppGuide.Rect(x: Double(r.minX), y: Double(r.minY), width: Double(r.width), height: Double(r.height))
    }

    /// The main list moved: most of its height — a whole page where it pages — or to an end.
    func scrollList(_ direction: AppGuide.ScrollDirection, done: @escaping (Bool) -> Void) {
        guard !away, let w = attach(), let s = mainScroll(w) else { return done(false) }
        let inset = s.adjustedContentInset
        let top = -inset.top
        let bottom = max(top, s.contentSize.height + inset.bottom - s.bounds.height)
        var y = s.contentOffset.y
        let most = s.bounds.height * (s.isPagingEnabled ? 1 : 0.8)
        switch direction {
        case .up: y -= most
        case .down: y += most
        case .top: y = top
        case .bottom: y = bottom
        }
        y = min(max(y, top), bottom)
        guard abs(y - s.contentOffset.y) >= 1 else { return done(false) }
        let reduced = UIAccessibility.isReduceMotionEnabled
        s.setContentOffset(CGPoint(x: s.contentOffset.x, y: y), animated: !reduced)
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(reduced ? 50 : 400)) { done(true) }
    }

    /// The element brought into view; with `uncovered`, in sight: a chat beside the app that stands on it there, or has its
    /// keyboard there, folds away as a phone's does, and it comes into view once more. `done` once it is still.
    func bringIntoView(_ id: Int, _ graine: GraineInApp?, uncovered: Bool, done: @escaping () -> Void) {
        bringIntoView(id) { [weak self] in
            guard uncovered, let self = self, self.uncover(id, graine) else { return done() }
            self.bringIntoView(id, done: done)
        }
    }

    /// Clear of the bar over its list, too, when the list can go that far.
    private func bringIntoView(_ id: Int, done: @escaping () -> Void) {
        guard let w = attach(), let entry = GuideRegistry.shared.entry(id) else { return DispatchQueue.main.async(execute: done) }
        let was = entry.place(in: w)
        guard entry.scrollIntoView(animated: !UIAccessibility.isReduceMotionEnabled) else { return DispatchQueue.main.async(execute: done) }
        whenStill(id, in: w, from: was) { [weak self] in
            guard let self = self, let w = self.window else { return done() }
            self.goPastTheBar(id, in: w, done: done)
        }
    }

    /// A mark that moves its list itself (Compose's) came to stand behind the bar: its list goes on, a second at most.
    /// A view's own lists went past it already, as far as they could.
    func goPastTheBar(_ id: Int, in w: UIWindow, done: @escaping () -> Void) {
        goPastTheBar(id, in: w, go: 1, until: CACurrentMediaTime() + 1, done: done)
    }

    /// While such a list is on its own way to the mark it takes no step of ours, and setting off on it, it cuts ours
    /// short: gone less far than asked, it is asked again once the mark is still. No farther then either: its end.
    private func goPastTheBar(_ id: Int, in w: UIWindow, go: Int, until: CFTimeInterval, done: @escaping () -> Void) {
        guard let entry = GuideRegistry.shared.entry(id), let f = entry.place(in: w), entry.target(in: w)?.scrolls == true else { return done() }
        let safe = w.safeAreaInsets
        let screen = w.bounds.inset(by: UIEdgeInsets(top: safe.top, left: 0, bottom: safe.bottom, right: 0))
        let past = AppGuide.clearBy(f, AppGuide.Rect(screen), standing(in: w).map { AppGuide.Rect($0) })
        let left = until - CACurrentMediaTime()
        if past == 0 || left <= 0 { return done() }
        var over = false
        func once(_ went: Double?) {
            if over { return }
            over = true
            guard let went = went, abs(went) < abs(past) - 1, go == 1 || went != 0, go < Self.goes else { return done() }
            whenStill(id, in: w, from: entry.place(in: w), looks: max(1, Int((until - CACurrentMediaTime()) * 20))) { [weak self] in
                guard let self = self else { return done() }
                self.goPastTheBar(id, in: w, go: go + 1, until: until, done: done)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + left) { once(nil) }
        entry.scroll(by: past) { once($0) }
    }

    /// Looks every 50 ms where the element is: the same place three times in a row once it moved — twice when it never
    /// did, being in view already — or so many looks gone: a second.
    private func whenStill(_ id: Int, in w: UIWindow, from was: AppGuide.Rect?, looks most: Int = 20, done: @escaping () -> Void) {
        var last = was
        var moved = false
        var still = 0
        var looks = 0
        func look() {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(50)) { [weak w] in
                guard let w = w else { return done() }
                let now = GuideRegistry.shared.entry(id)?.place(in: w)
                looks += 1
                if now == last {
                    still += 1
                } else {
                    last = now
                    moved = true
                    still = 0
                }
                if still >= (moved ? 3 : 2) || looks >= most { return done() }
                look()
            }
        }
        look()
    }

    // MARK: Shown

    private func buddy(in w: UIWindow) -> GuideBuddyView {
        let b: GuideBuddyView
        if let existing = buddy, existing.superview === w {
            b = existing
        } else {
            b = GuideBuddyView(frame: w.bounds)
            b.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            b.drew = { [weak self] ring in self?.drew(ring) }
            w.addSubview(b)
            buddy = b
        }
        if w.subviews.last !== b { w.bringSubviewToFront(b) }
        return b
    }

    /// Where the arrow starts, when it is the arrow that shows things: a pointer of the person's own is over the app.
    private var arrowFrom: AppGuide.Point? {
        guard let spot = pointerSpot else { return nil }
        guard let b = buddy, b.seen > 0, let tip = b.tip else { return spot }
        return tip
    }

    /// How long it takes to reach this element: the ring's way there, or the arrow's flight.
    func reachMs(to id: Int) -> Double {
        guard let start = arrowFrom, let w = window ?? attach(), let f = GuideRegistry.shared.entry(id)?.place(in: w) else {
            return AppGuide.Motion.reachMs
        }
        return Double(AppGuide.flightMs(start, AppGuide.tipFor(f, size(w))))
    }

    /// The element shown — the ring and its tag, or the arrow and its label beside a pointer — then the tap when acting.
    /// `done(false)`: the person touched before it was done.
    func show(_ id: Int, guide: String, color: UIColor, doing: AppGuide.Doing?, press: Bool, done: @escaping (Bool) -> Void) {
        guard let w = attach(), let t = GuideRegistry.shared.entry(id)?.target(in: w), let f = t.frame else { return done(true) }
        acting = true
        let words = AppGuide.labelText(guide, doing, t.name)
        GraineGuideStage.announce(AppGuide.spokenText(guide, doing, t.name))
        let before = touches
        actedAt = press ? before : nil
        // A touch of the person's own stops an act on its way; pointing goes on.
        let stop: (() -> Bool)? = press ? { [weak self] in self?.touches != before } : nil
        let ended: (Bool) -> Void = { [weak self] reached in
            self?.acting = false
            done(reached && stop?() != true)
        }
        let view = size(w)
        let start = arrowFrom
        let b = buddy(in: w)
        b.tint(color)
        if let start = start {
            let tip = AppGuide.tipFor(f, view)
            b.fly(from: start, to: tip, words, view, stop: stop) { [weak b] reached in
                guard reached, press, let b = b else { return ended(reached) }
                b.press(at: tip, dips: true) { ended(true) }
            }
            return
        }
        let reduced = UIAccessibility.isReduceMotionEnabled
        let on = following(id, w)
        b.hold(id, words, color: color, reduced: reduced, stop: stop, place: on.place, taken: on.taken) { [weak b] reached in
            guard reached, press, !reduced, let b = b else { return ended(reached) }
            b.press(at: AppGuide.tapSpot(on.place() ?? f, view), dips: false) { ended(true) }
        }
    }

    /// A ring around the element, its note beside it, for as long as `shows` says.
    func highlight(_ id: Int, note: String, shows: AppGuide.Shows, guide: String, color: UIColor) {
        guard let w = attach(), place(id, w) != nil else { return }
        let on = following(id, w)
        buddy(in: w).ring(id, note: note, color: color, ms: shows.ms, stayMs: shows.stayMs, reduced: UIAccessibility.isReduceMotionEnabled,
                          place: on.place, taken: on.taken)
        if !note.isEmpty { GraineGuideStage.announce(AppGuide.spokenNote(guide, note)) }
    }

    /// Where this element is whenever it is asked, and what is taken then.
    private func following(_ id: Int, _ w: UIWindow) -> (place: () -> AppGuide.Rect?, taken: () -> [AppGuide.Rect]) {
        ({ [weak self, weak w] in
            guard let self = self, let w = w else { return nil }
            return self.place(id, w)
        }, { [weak self, weak w] in
            guard let self = self, let w = w else { return [] }
            return self.taken(in: w)
        })
    }

    /// Where a marked element is now; nil once it is gone or hidden, or behind a screen the app presented over it.
    private func place(_ id: Int, _ w: UIWindow) -> AppGuide.Rect? {
        guard let entry = GuideRegistry.shared.entry(id), let f = entry.place(in: w) else { return nil }
        if let top = topScreen(w)?.view, let anchor = entry.anchor, !anchor.isDescendant(of: top) { return nil }
        return f
    }

    /// What the tag and a note don't cover, where they can help it: the SDK's own controls, the keyboard, and the edges
    /// the phone keeps to itself (the status bar, the island, the home indicator). While the chat folds away it counts
    /// no more, nor a keyboard that leaves with it; the bar does where it is and where it comes to rest, with the room
    /// there for the answer's words, unless what is ringed has that: the side chosen now is right then.
    func taken(in w: UIWindow) -> [AppGuide.Rect] {
        let b = w.bounds, safe = w.safeAreaInsets
        var out = [
            CGRect(x: 0, y: 0, width: b.width, height: safe.top),
            CGRect(x: 0, y: b.height - safe.bottom, width: b.width, height: safe.bottom),
            CGRect(x: 0, y: 0, width: safe.left, height: b.height),
            CGRect(x: b.width - safe.right, y: 0, width: safe.right, height: b.height),
        ]
        let fold = folding(in: w)
        if fold?.keyboardLeaves != true, let keys = keyboard.frame { out.append(keys) }
        if let fold = fold {
            out += regions(in: w) { $0.stays && !$0.chat }.map(\.at) + fold.to
            if let bar = fold.to.first {
                let room = CGFloat(AppGuide.Clear.words)
                let words = CGRect(x: bar.minX, y: bar.minY - room, width: bar.width, height: room)
                if ringLast?.intersects(words) != true { out.append(words) }
            }
        } else {
            out += ownRects(w)
        }
        return out.filter { $0.width > 0 && $0.height > 0 }.map { AppGuide.Rect($0) }
    }

    /// It rests on what it showed for as long as `shows` says, then fades, the arrow back beside the pointer. The person
    /// took over: at once.
    func rest(_ shows: AppGuide.Shows) {
        acting = false
        let stopped = actedAt.map { $0 != touches } ?? false
        // The pointer may have come or gone while the ring showed something.
        if buddy?.tagged == true { follow() }
        buddy?.rest(stopped ? 0 : shows.ms, stayMs: stopped ? 0 : shows.stayMs,
                    back: { [weak self] in self?.followed() != nil ? self?.pointerSpot : nil })
    }

    /// What stayed on for the person to read beside a typed answer may go: at once, or when its own time is over.
    func letGo() {
        buddy?.letGo()
    }

    static func announce(_ words: String) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement,
                             argument: NSAttributedString(string: words, attributes: [.accessibilitySpeechQueueAnnouncement: true]))
    }

    // MARK: Beside the pointer (iPad)

    func adopt(_ screen: GraineGuideScreen) {
        screens.removeAll { $0.value == nil || $0.value === screen }
        screens.append(Weak(value: screen))
    }

    /// The agent whose arrow rides the pointer: the latest with the guide on and a conversation open.
    private func followed() -> GraineGuideScreen? {
        screens.reversed().compactMap(\.value).first { $0.ridesPointer }
    }

    /// Where the arrow rides. None without a pointer, and none with less motion: the ring shows things then.
    private var pointerSpot: AppGuide.Point? {
        guard let p = pointer, !UIAccessibility.isReduceMotionEnabled else { return nil }
        return AppGuide.Point(x: Double(p.x) + AppGuide.Pointer.offsetX, y: Double(p.y) + AppGuide.Pointer.offsetY)
    }

    @objc private func hovered(_ g: UIHoverGestureRecognizer) {
        switch g.state {
        case .began, .changed: pointer = Self.isPencil(g) ? nil : g.location(in: g.view)
        default: pointer = nil
        }
        follow()
    }

    /// A Pencil held over the screen hovers too, at a height a pointer never has: nobody's pointer.
    private static func isPencil(_ g: UIHoverGestureRecognizer) -> Bool {
        if #available(iOS 16.1, *) { return g.zOffset > 0 }
        return false
    }

    /// The conversation opened or closed, or the pointer moved: the arrow joins it, follows it, or leaves.
    func follow() {
        guard !acting else { return }
        // A conversation with the guide on watches the window from now on: the pointer, and the person's own touches.
        guard let screen = followed(), let w = window ?? attach(), let spot = pointerSpot else {
            buddy?.leavePointer()
            return
        }
        let b = buddy(in: w)
        b.tint(screen.color)
        b.ride(to: spot)
    }

    // MARK: The chat steps aside

    /// So narrow that the chat and what the guide shows don't both fit: the chat folds away.
    static func onPhone(_ width: CGFloat) -> Bool { width < 640 }

    /**
     * Before the guide shows the person something (§10.4). On a phone, and at any width as a sheet or the whole screen,
     * the bar's chat folds back to the bar (`fold`); an iPad's window and panel stand beside the app
     * (`uncover`). A chat the app shows itself hears `GraineGuide.onStepAside` instead: only while it
     * is up, and once an answer, so a chat the person opens again stays until they say something new; its conversation
     * is kept 30 seconds past the guide's last action. Answers whether the app was asked during this answer.
     */
    func stepAside(_ graine: GraineInApp?, asked: Bool) -> Bool {
        let chat = graine?.chatIfMade
        let onPhone = (window ?? attach()).map { Self.onPhone($0.bounds.width) } ?? false
        if onPhone || chat?.barCovers == true { fold(chat) }
        if asked {
            chat?.guideKeep()
            return true
        }
        guard let hook = GuideRegistry.shared.onStepAside, let chat = chat, chat.guideAppChatUp else { return false }
        hook()
        chat.guideKeep()
        return true
    }

    /// The bar's chat folds back to the bar; true when it did just now.
    @discardableResult
    private func fold(_ chat: GraineChat?) -> Bool {
        guard let chat = chat else { return false }
        let was = chat.guideAside
        chat.guideStepAside()
        guard !was, chat.guideAside, let w = window ?? attach() else { return false }
        comesToRest(in: w)
        return true
    }

    /// The element is in its place now, and a chat beside the app stands on it, or has its keyboard there: it folds away.
    private func uncover(_ id: Int, _ graine: GraineInApp?) -> Bool {
        guard let chat = graine?.chatIfMade, !chat.guideAside, let w = window ?? attach(),
              let f = GuideRegistry.shared.entry(id)?.place(in: w), chatCovers(f, in: w) else { return false }
        return fold(chat)
    }

    func chatCovers(_ f: AppGuide.Rect, in w: UIWindow) -> Bool {
        (regions(in: w) { $0.chat }.map(\.at) + chatKeyboard(w)).contains { AppGuide.chatCovers(f, AppGuide.Rect(w.bounds), AppGuide.Rect($0)) }
    }
}

/// One agent's guide on this screen: its name and colour, and the SDK it answers for.
final class GraineGuideScreen: AppGuideScreen {
    weak var graine: GraineInApp?
    let name: String
    let color: UIColor
    private let stage = GraineGuideStage.shared

    init(graine: GraineInApp, settings: AppGuideSettings) {
        self.graine = graine
        name = settings.name
        color = GuideBuddyView.color(settings.color) ?? GuideBuddyView.color(graine.sessionOrCached?.accent)
            ?? GuideBuddyView.color(Appearance.defaultAccent) ?? .systemBlue
        stage.adopt(self)
    }

    /// While a conversation is open, the arrow rides beside an iPad's pointer.
    var ridesPointer: Bool { graine?.guideConversationOpen == true }

    func guideTargets() -> [AppGuide.Target] { stage.targets() }
    var guideView: AppGuide.Rect { stage.viewRect }
    var guideLastId: Int { GuideRegistry.shared.lastId }
    var guideScrolled: Double? { stage.scrolled() }
    var guideTouches: Int { stage.touches }
    var guideReducedMotion: Bool { UIAccessibility.isReduceMotionEnabled }
    func guideReachMs(to id: Int) -> Double { stage.reachMs(to: id) }
    /// The app's own chat was asked to step aside during this answer (`GraineGuideStage.stepAside`).
    private var askedThisAnswer = false
    func guideAnswerBegins() { askedThisAnswer = false }
    func guideStepAside(for action: String) { askedThisAnswer = stage.stepAside(graine, asked: askedThisAnswer) }
    func guideBringIntoView(_ id: Int, uncovered: Bool, done: @escaping () -> Void) {
        stage.bringIntoView(id, graine, uncovered: uncovered, done: done)
    }
    var guideList: AppGuide.Rect? { stage.list }
    func guideScrollList(_ direction: AppGuide.ScrollDirection, done: @escaping (Bool) -> Void) { stage.scrollList(direction, done: done) }
    func guideScroll(_ id: Int, by points: Double, done: @escaping (Double) -> Void) {
        guard let entry = GuideRegistry.shared.entry(id) else { return done(0) }
        entry.scroll(by: points, done: done)
    }

    func guideShow(_ id: Int, doing: AppGuide.Doing?, press: Bool, done: @escaping (Bool) -> Void) {
        stage.adopt(self)
        stage.show(id, guide: name, color: color, doing: doing, press: press, done: done)
    }

    func guideHighlight(_ id: Int, note: String, shows: AppGuide.Shows) {
        stage.highlight(id, note: note, shows: shows, guide: name, color: color)
    }

    func guideRest(_ shows: AppGuide.Shows) { stage.rest(shows) }
    func guideTap(_ id: Int) -> Bool { GuideRegistry.shared.entry(id)?.tap() ?? false }
    func guideText(_ id: Int) -> String? { GuideRegistry.shared.entry(id)?.text() }
    func guideType(_ id: Int, _ chunk: String, replacing: Bool) -> String? { GuideRegistry.shared.entry(id)?.type(chunk, replacing: replacing) }
    func guideChoose(_ id: Int, _ choice: AppGuide.Choice) -> Bool { GuideRegistry.shared.entry(id)?.choose(choice) ?? false }
    var guideHasRouter: Bool { GuideRegistry.shared.router != nil }
    func guideOpen(_ to: String, done: @escaping (Bool) -> Void) { done(GuideRegistry.shared.router?(to) ?? false) }

    func guideVeto(_ action: GraineGuideAction, done: @escaping (Bool) -> Void) {
        guard let veto = GuideRegistry.shared.veto else { return done(true) }
        veto(action, done)
    }

    var guideScreen: GraineScreen? { graine?.screenNow }
    var guideArriving: Bool { stage.arriving }
    func guideSendScreen() { graine?.sendScreenNow() }
    var guideTyped: Bool { graine?.guideTyped == true }

    func guideAfter(_ ms: Double, _ block: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(ms.rounded())), execute: block)
    }

    func guideNowMs() -> Double { ProcessInfo.processInfo.systemUptime * 1000 }

    func guideWatch(_ changed: @escaping () -> Void) -> () -> Void { GuideRegistry.shared.listen(changed) }
}

// MARK: - Drawn

/// What the guide draws: a ring around the element, its tag beside it — what the guide is doing — a tap, and a note's
/// card. And, only beside a pointer of the person's own, the website's arrow with that tag at its tip.
final class GuideBuddyView: UIView {
    /// The ring: a white hairline either side of its line, so it shows on any screen.
    private let ringHost = CALayer()
    private let ringEdge = CAShapeLayer()
    private let ring = CAShapeLayer()
    private let pill = UIView()
    private let label = UILabel()
    private let tap = CAShapeLayer()
    private let card = UIView()
    private let cardText = UILabel()
    private let host = CALayer()
    private let arrow = CAShapeLayer()
    private var link: CADisplayLink?
    private var tracks: [String: Track] = [:]

    /// The element ringed, by its id; nil while none is.
    private(set) var ringed: Int?
    /// The ring as it is drawn now, and its way to its element; nil once there.
    private var ringAt = CGRect.null
    private var ringReach: Reach?
    /// Until when a highlight keeps the ring.
    private var ringUntil: CFTimeInterval = 0
    /// Until when a typed conversation keeps what was pointed at or highlighted, with its tag or its note; 0 once it may
    /// go (`letGo`).
    private var stays: CFTimeInterval = 0
    /// Told where the ring is as it is drawn, before its tag and its note are placed; nil as it goes.
    var drew: ((CGRect?) -> Void)?
    /// The pill is the ring's tag (else the arrow's label), until when, its way to its place and the side it stands on.
    private(set) var tagged = false
    private var tagUntil: CFTimeInterval = 0
    private var tagReach: Reach?
    private var tagSide = -1
    private var tagAt = AppGuide.Rect(x: 0, y: 0, width: 0, height: 0)
    private var tagSize = CGSize.zero
    /// The ring's note ("" for none), the side of its element it stands on, and the width it was measured for.
    private(set) var note = ""
    private var noteSide = -1
    /// What is taken around them changed since they were last placed.
    private var again = false
    private var noteFor: CGFloat = -1

    /// Where the arrow's tip is; nil before it was ever shown.
    private(set) var tip: AppGuide.Point?
    /// How much of the arrow shows.
    private(set) var seen: CGFloat = 0
    private var riding: CGPoint?
    private var velocity = CGPoint.zero
    private var restItem: DispatchWorkItem?

    private struct Track {
        let start: CFTimeInterval
        let duration: CFTimeInterval
        let step: (Double) -> Bool
        let done: (() -> Void)?
    }

    /// On its way since `start`, from where it was — nil: it wasn't on the screen — and how much of it showed there.
    private struct Reach {
        let from: AppGuide.Rect?
        let shown: Double
        let start: CFTimeInterval

        func part(_ now: CFTimeInterval) -> Double { (now - start) * 1000 / AppGuide.Motion.reachMs }
    }

    /// The arrow's tip at (2, 2) of its 22-point box, pointing up and to the left (contract §7's path).
    private static let arrowPath: CGPath = {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 2, y: 2))
        for (x, y) in [(2, 18.6), (6.6, 14.4), (9.7, 21), (12.9, 19.6), (9.9, 13.1), (16.2, 13.1)] { p.addLine(to: CGPoint(x: x, y: y)) }
        p.close()
        return p.cgPath
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        accessibilityElementsHidden = true
        ring.lineWidth = 3
        ringEdge.lineWidth = 5
        ringEdge.fillColor = UIColor.clear.cgColor
        ringEdge.strokeColor = UIColor.white.withAlphaComponent(0.9).cgColor
        ringHost.addSublayer(ringEdge)
        ringHost.addSublayer(ring)
        ringHost.isHidden = true
        ringHost.zPosition = -2
        layer.addSublayer(ringHost)
        tap.lineWidth = 2
        tap.opacity = 0
        let d = CGFloat(AppGuide.Motion.pressSize)
        tap.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        tap.path = UIBezierPath(ovalIn: tap.bounds).cgPath
        layer.addSublayer(tap)
        host.bounds = CGRect(x: 0, y: 0, width: 22, height: 22)
        host.anchorPoint = CGPoint(x: 2.0 / 22.0, y: 2.0 / 22.0)
        host.shadowColor = UIColor.black.cgColor
        host.shadowOpacity = 0.28
        host.shadowRadius = 3
        host.shadowOffset = CGSize(width: 0, height: 1)
        arrow.frame = host.bounds
        arrow.path = Self.arrowPath
        arrow.strokeColor = UIColor.white.cgColor
        arrow.lineWidth = 1.5
        arrow.lineJoin = .round
        host.addSublayer(arrow)
        host.isHidden = true
        layer.addSublayer(host)
        // Under the tag where they meet. White in the dark too, as on a website.
        cardText.numberOfLines = 0
        card.backgroundColor = .white
        card.layer.cornerRadius = 10
        card.layer.borderWidth = 1.5
        card.layer.shadowColor = UIColor.black.cgColor
        card.layer.shadowOpacity = 0.16
        card.layer.shadowRadius = 8
        card.layer.shadowOffset = CGSize(width: 0, height: 4)
        card.layer.zPosition = -1
        card.isHidden = true
        card.addSubview(cardText)
        addSubview(card)
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.numberOfLines = 1
        pill.addSubview(label)
        pill.isHidden = true
        pill.layer.shadowColor = UIColor.black.cgColor
        pill.layer.shadowOpacity = 0.18
        pill.layer.shadowRadius = 4
        pill.layer.shadowOffset = CGSize(width: 0, height: 1)
        addSubview(pill)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// "#RRGGBB" (or "RRGGBB") → a colour; nil for anything else.
    static func color(_ hex: String?) -> UIColor? {
        guard var s = hex?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    func tint(_ c: UIColor) {
        still {
            arrow.fillColor = c.cgColor
            tap.strokeColor = c.cgColor
        }
        pill.backgroundColor = c
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        let light = 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.6
        label.textColor = light ? .black : .white
    }

    /// A layer changed as it is, without Core Animation's own movement.
    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    private var view: AppGuide.Size { AppGuide.Size(width: Double(bounds.width), height: Double(bounds.height)) }

    // MARK: The ring, its tag and its note

    /**
     * The element shown, for what the guide is about to do: ringed, `words` on a tag beside it, both there until `rest`.
     * They glide from the element shown before; else the ring closes in and the tag pops up. With less motion they are
     * there at once. `stop` is asked on the way, and a yes takes them off: `done(false)`.
     */
    func hold(_ id: Int, _ words: String, color c: UIColor, reduced: Bool, stop: (() -> Bool)?,
              place: @escaping () -> AppGuide.Rect?, taken: @escaping () -> [AppGuide.Rect], done: @escaping (Bool) -> Void) {
        arrowOff()
        let now = CACurrentMediaTime()
        let glides = tagged && !pill.isHidden && !reduced
        tagReach = glides ? Reach(from: Self.rect(pill), shown: 1, start: now) : nil
        if ringed != id || !tagged { tagSide = -1 }
        tagged = true
        stays = 0
        // Never longer than several steps may take: `rest` ends it.
        tagUntil = now + AppGuide.Steps.guardMs / 1000
        say(words, pops: !glides, reduced: reduced)
        circle(id, note: nil, color: c, ms: 0, reduced: reduced, place: place, taken: taken)
        if reduced { return done(true) }
        run("reach", ms: AppGuide.Motion.reachMs, step: { [weak self] _ in
            guard stop?() == true else { return true }
            self?.tagUntil = 0
            done(false)
            return false
        }, done: { done(true) })
    }

    /**
     * A rounded ring around an element, keeping to it as it moves, for `ms` from now — then up to `stayMs`, until
     * `letGo` — with `note` beside it ("" for none). Around this very element already, it stays on: as long as either
     * asked for, and with its note unless this one says otherwise (nil: it doesn't). Around another, that one's goes,
     * with its tag.
     */
    func ring(_ id: Int, note words: String?, color c: UIColor, ms: Double, stayMs: Double = 0, reduced: Bool,
              place: @escaping () -> AppGuide.Rect?, taken: @escaping () -> [AppGuide.Rect]) {
        if ringed != id {
            tagOff()
            stays = 0
        }
        stays = max(stays, CACurrentMediaTime() + stayMs / 1000)
        circle(id, note: words, color: c, ms: ms, reduced: reduced, place: place, taken: taken)
    }

    /// What stayed on may go: at once, or when its own time is over.
    func letGo() {
        stays = 0
    }

    /// What is taken around the element changed: the tag and a note look whether their side is still free.
    func chooseAgain() {
        again = true
    }

    /// The side it stands on, unless something came to stand there: it chooses then.
    private func side(_ on: Int, beside f: AppGuide.Rect, _ size: AppGuide.Size, _ taken: () -> [AppGuide.Rect]) -> Int {
        guard again, on >= 0 else { return on }
        let at = AppGuide.notePlace(f, size, view, side: on, taken: { [] })
        let there = AppGuide.Rect(x: at.x, y: at.y, width: size.width, height: size.height)
        return taken().contains { AppGuide.overlaps($0, there) } ? -1 : on
    }

    private func circle(_ id: Int, note words: String?, color c: UIColor, ms: Double, reduced: Bool,
                        place: @escaping () -> AppGuide.Rect?, taken: @escaping () -> [AppGuide.Rect]) {
        let on = ringed == id && tracks["ring"] != nil
        let now = CACurrentMediaTime()
        ringUntil = max(on ? ringUntil : 0, now + ms / 1000)
        ringed = id
        if !on || words != nil {
            note = words ?? ""
            noteSide = -1
            noteFor = -1
        }
        if !on {
            let there = !ringHost.isHidden
            ringReach = reduced ? nil : Reach(from: there ? Self.rect(ringAt) : nil, shown: there ? Double(ringHost.opacity) : 0, start: now)
        }
        tracks.removeValue(forKey: "ring off")
        still {
            ring.fillColor = c.withAlphaComponent(0.08).cgColor
            ring.strokeColor = c.cgColor
            card.layer.borderColor = c.cgColor
        }
        card.alpha = 1
        guard follow(place, taken), !on else { return }
        run("ring", ms: .infinity, step: { [weak self] _ in self?.follow(place, taken) ?? false }, done: nil)
    }

    /// The ring, its tag and its note where the element is now; false once their time is up, or the element is gone.
    private func follow(_ place: () -> AppGuide.Rect?, _ taken: () -> [AppGuide.Rect]) -> Bool {
        let now = CACurrentMediaTime()
        if tagged, now >= max(tagUntil, stays) { tagOff() }
        guard tagged || now < max(ringUntil, stays), let f = place() else {
            ringOff()
            return false
        }
        var around = AppGuide.ringAround(f, view, out: 4, line: Double(ring.lineWidth))
        var shown = 1.0
        if let way = ringReach {
            let t = way.part(now)
            if t < 1 {
                around = AppGuide.reachAt(way.from, around, t)
                shown = way.shown + (1 - way.shown) * AppGuide.easeInOut(t)
            } else {
                ringReach = nil
            }
        }
        let r = CGRect(x: around.x, y: around.y, width: around.width, height: around.height)
        still {
            ringHost.isHidden = false
            ringHost.opacity = Float(shown)
            if ringAt != r {
                ringAt = r
                let path = UIBezierPath(roundedRect: r, cornerRadius: min(12, r.width / 2, r.height / 2)).cgPath
                ring.path = path
                ringEdge.path = path
            }
        }
        drew?(r)
        let inSight = AppGuide.overlaps(f, AppGuide.Rect(x: 0, y: 0, width: view.width, height: view.height))
        if tagged { placeTag(beside: f, inSight, now, taken) }
        placeNote(beside: f, inSight, taken)
        again = false
        return true
    }

    /// The tag beside its element, clear of a note already there; while that is scrolled off the screen it doesn't show.
    private func placeTag(beside f: AppGuide.Rect, _ inSight: Bool, _ now: CFTimeInterval, _ taken: () -> [AppGuide.Rect]) {
        pill.isHidden = !inSight
        guard inSight else { return }
        let size = AppGuide.Size(width: Double(tagSize.width), height: Double(tagSize.height))
        let at = AppGuide.notePlace(f, size, view, side: side(tagSide, beside: f, size, taken),
                                    taken: { taken() + (card.isHidden || note.isEmpty ? [] : [Self.rect(card)]) })
        tagSide = at.side
        tagAt = AppGuide.Rect(x: at.x, y: at.y, width: size.width, height: size.height)
        var r = tagAt
        if let way = tagReach {
            let t = way.part(now)
            if t < 1 { r = AppGuide.reachAt(way.from, tagAt, t) } else { tagReach = nil }
        }
        pill.bounds = CGRect(x: 0, y: 0, width: r.width, height: r.height)
        pill.center = CGPoint(x: r.x + r.width / 2, y: r.y + r.height / 2)
    }

    /// The note beside its element; while that is scrolled off the screen it doesn't show.
    private func placeNote(beside f: AppGuide.Rect, _ inSight: Bool, _ taken: () -> [AppGuide.Rect]) {
        let shows = !note.isEmpty && inSight
        if shows, card.isHidden {
            card.alpha = 0
            run("note", ms: 160, step: { [weak self] t in
                self?.card.alpha = CGFloat(t)
                return true
            }, done: nil)
        }
        card.isHidden = !shows
        guard shows else { return }
        if noteFor != bounds.width { measureNote() }
        let size = AppGuide.Size(width: Double(card.bounds.width), height: Double(card.bounds.height))
        let at = AppGuide.notePlace(f, size, view, side: side(noteSide, beside: f, size, taken), taken: { taken() + (pillAt.map { [$0] } ?? []) })
        noteSide = at.side
        card.frame.origin = CGPoint(x: at.x, y: at.y)
    }

    /// Where the tag is, or is going; or the arrow's label. nil while neither shows.
    private var pillAt: AppGuide.Rect? {
        guard !pill.isHidden, tracks["tag off"] == nil else { return nil }
        return tagged ? tagAt : Self.rect(pill)
    }

    private static func rect(_ r: CGRect) -> AppGuide.Rect {
        AppGuide.Rect(x: Double(r.minX), y: Double(r.minY), width: Double(r.width), height: Double(r.height))
    }

    /// A view's place, however it is scaled.
    private static func rect(_ v: UIView) -> AppGuide.Rect {
        let b = v.bounds, c = v.center
        return AppGuide.Rect(x: Double(c.x - b.width / 2), y: Double(c.y - b.height / 2), width: Double(b.width), height: Double(b.height))
    }

    /// The pill's words, a character at a time, and its size for all of them — never wider than the screen less its
    /// edges; it pops up, or is there already.
    private func say(_ words: String, pops: Bool, reduced: Bool) {
        for track in ["tag off", "pop", "words"] { tracks.removeValue(forKey: track) }
        label.text = words
        label.sizeToFit()
        let most = max(1, bounds.width - 2 * CGFloat(AppGuide.Motion.edge))
        tagSize = CGSize(width: min(ceil(label.bounds.width) + 18, most), height: ceil(label.bounds.height) + 10)
        label.frame = CGRect(x: 9, y: 5, width: tagSize.width - 18, height: tagSize.height - 10)
        pill.layer.cornerRadius = tagSize.height / 2
        pill.transform = .identity
        pill.alpha = 1
        pill.isHidden = false
        if reduced { return }
        let all = Array(words)
        label.text = ""
        run("words", ms: max(1, Double(AppGuide.labelWordsMs(words))), step: { [weak self] t in
            self?.label.text = String(all.prefix(max(1, Int((t * Double(all.count)).rounded(.up)))))
            return true
        }, done: { [weak self] in self?.label.text = words })
        guard pops else { return }
        let from = AppGuide.Motion.labelFrom
        pill.alpha = 0
        run("pop", ms: AppGuide.Motion.labelPopMs, step: { [weak self] t in
            let e = 1 - pow(1 - t, 3)
            let s = CGFloat(from + (1 - from) * e)
            self?.pill.transform = CGAffineTransform(scaleX: s, y: s)
            self?.pill.alpha = CGFloat(e)
            return true
        }, done: nil)
    }

    /// The card's size for its words: at most 260 wide, and never past the screen's edges.
    private func measureNote() {
        noteFor = bounds.width
        let across: CGFloat = 12 + 1.5, down: CGFloat = 8 + 1.5
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2.5
        // Each note reads the way its own words do, whatever the app's language.
        style.baseWritingDirection = .natural
        style.alignment = .natural
        cardText.attributedText = NSAttributedString(string: note, attributes: [
            .font: UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13, weight: .medium), maximumPointSize: 20),
            .foregroundColor: UIColor(red: 17 / 255, green: 24 / 255, blue: 39 / 255, alpha: 1),
            .paragraphStyle: style,
        ])
        let widest = min(CGFloat(AppGuide.Motion.noteWide), bounds.width - 2 * CGFloat(AppGuide.Motion.edge))
        let words = cardText.sizeThatFits(CGSize(width: max(1, widest - 2 * across), height: .greatestFiniteMagnitude))
        let size = CGSize(width: min(widest, ceil(words.width) + 2 * across), height: ceil(words.height) + 2 * down)
        card.frame = CGRect(origin: card.frame.origin, size: size)
        cardText.frame = CGRect(x: across, y: down, width: size.width - 2 * across, height: size.height - 2 * down)
        card.layer.shadowPath = UIBezierPath(roundedRect: card.bounds, cornerRadius: card.layer.cornerRadius).cgPath
    }

    /// The tag fades where it is.
    private func tagOff() {
        guard tagged else { return }
        tagged = false
        for track in ["pop", "words"] { tracks.removeValue(forKey: track) }
        let from = pill.alpha
        run("tag off", ms: AppGuide.Motion.fadeMs, step: { [weak self] t in
            self?.pill.alpha = from * CGFloat(1 - t)
            return true
        }, done: { [weak self] in self?.pill.isHidden = true })
    }

    /// The ring, its tag and its note fade where they are.
    private func ringOff() {
        ringed = nil
        ringReach = nil
        drew?(nil)
        tracks.removeValue(forKey: "note")
        tagOff()
        guard !ringHost.isHidden else { return }
        let from = ringHost.opacity
        run("ring off", ms: AppGuide.Motion.fadeMs, step: { [weak self] t in
            guard let self = self else { return false }
            self.still { self.ringHost.opacity = from * Float(1 - t) }
            self.card.alpha = CGFloat(1 - t)
            return true
        }, done: { [weak self] in
            self?.ringHost.isHidden = true
            self?.card.isHidden = true
        })
    }

    /// A tap: a spot spreads in the element. From the arrow's tip it is a ring, and the arrow dips.
    func press(at p: AppGuide.Point, dips: Bool, _ done: @escaping () -> Void) {
        let m = AppGuide.Motion.self, least = AppGuide.Pointer.pressScale
        still {
            tap.position = CGPoint(x: p.x, y: p.y)
            // A finger's: light, its edge in the guide's colour, so it shows on a button of that colour too.
            tap.fillColor = dips ? UIColor.clear.cgColor : UIColor.white.withAlphaComponent(0.55).cgColor
        }
        run("press", ms: m.pressMs, step: { [weak self] t in
            guard let self = self else { return false }
            self.still {
                let s = CGFloat(m.pressFrom + (m.pressTo - m.pressFrom) * t)
                self.tap.transform = CATransform3DMakeScale(s, s, 1)
                self.tap.opacity = Float((dips ? 0.7 : 0.95) * (1 - t))
            }
            if dips { self.place(at: p, scale: 1 - (1 - least) * (t < 0.5 ? t * 2 : (1 - t) * 2)) }
            return true
        }, done: { [weak self] in
            self?.still { self?.tap.opacity = 0 }
            if dips { self?.place(at: p) }
            done()
        })
    }

    /// It rests for `ms` on what it showed — then up to `stayMs`, until `letGo` — and fades. The arrow goes back beside
    /// the pointer after `ms`, when `back` says where that is.
    func rest(_ ms: Double, stayMs: Double = 0, back: @escaping () -> AppGuide.Point?) {
        if tagged {
            let now = CACurrentMediaTime()
            tagUntil = now + ms / 1000
            stays = max(stays, now + stayMs / 1000)
            return
        }
        guard seen > 0 else { return }
        restItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.restItem = nil
            self.pill.isHidden = true
            if let spot = back() {
                self.ride(to: spot)
            } else {
                self.arrowFades()
            }
        }
        restItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(ms)), execute: item)
    }

    // MARK: The arrow, beside a pointer of the person's own

    private func place(at p: AppGuide.Point, turn: Double = 0, scale: Double = 1) {
        tip = p
        still {
            host.position = CGPoint(x: p.x, y: p.y)
            let t = CATransform3DMakeRotation(CGFloat(turn * .pi / 180), 0, 0, 1)
            host.transform = CATransform3DScale(t, CGFloat(scale), CGFloat(scale), 1)
        }
    }

    private func see(_ much: CGFloat) {
        seen = much
        still {
            host.isHidden = much <= 0
            host.opacity = Float(much)
        }
    }

    /// The flight (`flightAt`), then its label beside the tip. `stop` is asked each frame, and a yes ends it there:
    /// `done(false)`.
    func fly(from: AppGuide.Point, to: AppGuide.Point, _ words: String, _ view: AppGuide.Size, stop: (() -> Bool)?,
             done: @escaping (Bool) -> Void) {
        restItem?.cancel()
        restItem = nil
        riding = nil
        for track in ["fade", "ride"] { tracks.removeValue(forKey: track) }
        tagOff()
        if tracks["tag off"] == nil { pill.isHidden = true }
        place(at: from)
        see(1)
        run("flight", ms: Double(AppGuide.flightMs(from, to)), step: { [weak self] t in
            guard let self = self else { return false }
            if stop?() == true {
                done(false)
                return false
            }
            let f = AppGuide.flightAt(from, to, t)
            self.place(at: AppGuide.Point(x: f.x, y: f.y), turn: f.turn, scale: f.scale)
            return true
        }, done: { [weak self] in
            self?.name(words, at: to, view)
            done(true)
        })
    }

    /// The label pops up beside the tip.
    private func name(_ words: String, at tip: AppGuide.Point, _ view: AppGuide.Size) {
        say(words, pops: true, reduced: false)
        let off = AppGuide.labelOffset(tip, AppGuide.Size(width: Double(tagSize.width), height: Double(tagSize.height)), view)
        pill.bounds = CGRect(origin: .zero, size: tagSize)
        pill.center = CGPoint(x: tip.x + off.x + Double(tagSize.width) / 2, y: tip.y + off.y + Double(tagSize.height) / 2)
    }

    /// The ring shows things now: an arrow at rest on something goes; one beside the pointer stays there.
    private func arrowOff() {
        restItem?.cancel()
        restItem = nil
        if riding == nil, seen > 0 { arrowFades() }
    }

    private func arrowFades() {
        guard tracks["fade"] == nil else { return }
        let from = seen
        run("fade", ms: AppGuide.Motion.fadeMs, step: { [weak self] t in
            self?.see(from * CGFloat(1 - t))
            return true
        }, done: { [weak self] in self?.see(0) })
    }

    /// Beside the pointer: following it on a spring (response 0.2 s, damping 0.6).
    func ride(to spot: AppGuide.Point) {
        if seen < 1 {
            tracks.removeValue(forKey: "fade")
            place(at: spot)
            see(1)
        }
        riding = CGPoint(x: spot.x, y: spot.y)
        guard tracks["ride"] == nil else { return }
        var last = CACurrentMediaTime()
        run("ride", ms: .infinity, step: { [weak self] _ in
            guard let self = self, let target = self.riding, let now = self.tip else { return false }
            let time = CACurrentMediaTime()
            let dt = CGFloat(min(0.05, time - last))
            last = time
            let p = AppGuide.Pointer.self
            let k = pow(2 * .pi / CGFloat(p.followResponse), 2)
            let c = 4 * .pi * CGFloat(p.followDamping) / CGFloat(p.followResponse)
            let a = CGPoint(x: k * (target.x - now.x) - c * self.velocity.x, y: k * (target.y - now.y) - c * self.velocity.y)
            self.velocity = CGPoint(x: self.velocity.x + a.x * dt, y: self.velocity.y + a.y * dt)
            self.place(at: AppGuide.Point(x: now.x + Double(self.velocity.x * dt), y: now.y + Double(self.velocity.y * dt)))
            return true
        }, done: nil)
    }

    /// The pointer left, or the conversation ended: it fades.
    func leavePointer() {
        guard riding != nil else { return }
        riding = nil
        tracks.removeValue(forKey: "ride")
        if restItem == nil { arrowFades() }
    }

    // MARK: Frames

    private func run(_ key: String, ms: Double, step: @escaping (Double) -> Bool, done: (() -> Void)?) {
        let start = CACurrentMediaTime()
        tracks[key] = Track(start: start, duration: ms / 1000, step: step, done: done)
        if link == nil {
            let l = CADisplayLink(target: GuideFrameTicker(self), selector: #selector(GuideFrameTicker.tick))
            l.add(to: .main, forMode: .common)
            link = l
        }
        // No frames come once the app is out of sight, or this drawing has left its window: what waits for the end
        // hears it all the same, then and not when the person is back.
        guard done != nil, ms.isFinite else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(ms) + 60)) { self.end(key, start) }
    }

    private func end(_ key: String, _ start: CFTimeInterval) {
        guard let track = tracks[key], track.start == start else { return }
        tracks.removeValue(forKey: key)
        if track.step(1) { track.done?() }
    }

    func tick() {
        let now = CACurrentMediaTime()
        for (key, track) in tracks {
            guard tracks[key]?.start == track.start else { continue }
            let t = track.duration.isFinite && track.duration > 0 ? min(1, (now - track.start) / track.duration) : 0
            let goOn = track.step(t)
            guard tracks[key]?.start == track.start else { continue }
            if !goOn {
                tracks.removeValue(forKey: key)
            } else if t >= 1 {
                tracks.removeValue(forKey: key)
                track.done?()
            }
        }
        if tracks.isEmpty {
            link?.invalidate()
            link = nil
        }
    }

    override func removeFromSuperview() {
        link?.invalidate()
        link = nil
        super.removeFromSuperview()
    }
}

/// The display link's target, holding the drawing weakly (a display link retains its target).
private final class GuideFrameTicker: NSObject {
    weak var buddy: GuideBuddyView?

    init(_ buddy: GuideBuddyView) {
        self.buddy = buddy
    }

    @objc func tick(_ link: CADisplayLink) {
        guard let buddy = buddy else { return link.invalidate() }
        buddy.tick()
    }
}
#endif
