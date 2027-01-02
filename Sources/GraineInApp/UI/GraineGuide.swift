#if os(iOS)
import SwiftUI
import UIKit

/*
 * THE PAGE GUIDE IN YOUR APP (contract page-guide/1 §10) — what the app marks, and its say.
 *
 * The guide sees only what you mark, and acts only through your own code: a tap runs the action you gave, typing goes
 * through the field's own editing, a choice through your setter. It never makes a touch of its own, never takes a
 * picture of the screen and never uses accessibility automation. Nothing here does anything until the dashboard turns
 * the guide on for apps (Embed & Widgets → Page guide → In your apps) and a conversation is open.
 *
 * Main thread, all of it.
 */

/// What a marked element is (contract §10.2). Follows from what the mark has, unless you say.
public enum GraineGuideRole: String, CaseIterable {
    case button, link, textbox, `switch`, checkbox, radio, combobox, tab, menuitem, region

    var core: AppGuide.Role { AppGuide.Role(rawValue: rawValue) ?? .button }
}

/**
 * A mark for anything else — a view you draw yourself, another UI toolkit (Compose Multiplatform registers its
 * `Modifier.graineTarget` through this): where it is, what it holds, and what the guide may do with it. Every closure
 * is asked on the main thread, when the guide looks.
 */
public struct GraineGuideTarget {
    public var name: String
    /**
     * What it is. Nil, the default, follows from what it has: a text it can set is a textbox, on/off a switch, options
     * a combobox, a route a link, a tap a button, a text it may not read out a textbox, anything else a region.
     */
    public var role: GraineGuideRole?
    /// Told to the agent beside it (at most 160 characters).
    public var description: String?
    /// Where it is now, in `space`'s points — the key window's when there is no `space`; nil before it is laid out.
    public var frame: () -> CGRect?
    /// The view `frame` is measured in.
    public var space: (() -> UIView?)?
    /// Whether it is on screen now (default: yes, while it has a frame).
    public var shown: () -> Bool
    public var disabled: () -> Bool
    /// A tab or radio button that is the current one.
    public var selected: () -> Bool
    public var required: () -> Bool
    /// Why it is invalid, in your words: invalid while there is one.
    public var error: () -> String?
    /// The agent may read its text (`text`). Never for a protected one.
    public var readable: Bool
    /// A password or payment field: listed by its name only; never read, typed into or changed.
    public var protected: Bool
    /// The screen it opens ("/orders"), shown to the agent as a link.
    public var route: String?
    /// A field's text, or a block's words.
    public var text: (() -> String?)?
    /// A switch or checkbox: on or off.
    public var isOn: (() -> Bool)?
    /// A list's options, and the chosen one.
    public var options: (() -> [String])?
    public var chosen: (() -> String?)?
    /// Run by `page_click`.
    public var onTap: (() -> Void)?
    /// Set by `page_fill`, a few characters at a time: the whole new text each time.
    public var onText: ((String) -> Void)?
    /// Set by `page_select` with on / off.
    public var onToggle: ((Bool) -> Void)?
    /// Set by `page_select` with an option's words (one of `options`).
    public var onChoose: ((String) -> Void)?
    /// Brings it into view (its list scrolled). Asked before each action on it: one that is in view already stays put.
    public var scrollIntoView: (() -> Void)?
    /**
     * Moves the list it is in by so many points — down is more than 0 — and answers how far it went once it is still:
     * 0 when the list can't go that way, or it is in none. For a list you draw yourself: `page_scroll` up, down, to the
     * top and to the bottom move it through the marks in it. A UIScrollView, or SwiftUI's lists, need none.
     */
    public var scrollBy: ((CGFloat, @escaping (CGFloat) -> Void) -> Void)?

    public init(
        name: String,
        role: GraineGuideRole? = nil,
        description: String? = nil,
        frame: @escaping () -> CGRect?,
        space: (() -> UIView?)? = nil,
        shown: @escaping () -> Bool = { true },
        disabled: @escaping () -> Bool = { false },
        selected: @escaping () -> Bool = { false },
        required: @escaping () -> Bool = { false },
        error: @escaping () -> String? = { nil },
        readable: Bool = false,
        protected: Bool = false,
        route: String? = nil,
        text: (() -> String?)? = nil,
        isOn: (() -> Bool)? = nil,
        options: (() -> [String])? = nil,
        chosen: (() -> String?)? = nil,
        onTap: (() -> Void)? = nil,
        onText: ((String) -> Void)? = nil,
        onToggle: ((Bool) -> Void)? = nil,
        onChoose: ((String) -> Void)? = nil,
        scrollIntoView: (() -> Void)? = nil,
        scrollBy: ((CGFloat, @escaping (CGFloat) -> Void) -> Void)? = nil
    ) {
        self.name = name
        self.role = role
        self.description = description
        self.frame = frame
        self.space = space
        self.shown = shown
        self.disabled = disabled
        self.selected = selected
        self.required = required
        self.error = error
        self.readable = readable
        self.protected = protected
        self.route = route
        self.text = text
        self.isOn = isOn
        self.options = options
        self.chosen = chosen
        self.onTap = onTap
        self.onText = onText
        self.onToggle = onToggle
        self.onChoose = onChoose
        self.scrollIntoView = scrollIntoView
        self.scrollBy = scrollBy
    }

    /// The role it is: the one given, else what follows from what it has (Android's rule, the same order).
    var kind: GraineGuideRole {
        if let role { return role }
        if onText != nil { return .textbox }
        if isOn != nil || onToggle != nil { return .switch }
        if options != nil || onChoose != nil { return .combobox }
        if route != nil { return .link }
        if onTap != nil { return .button }
        if text != nil && !readable { return .textbox }
        return .region
    }
}

/// A mark the app made. Keep it while its element is on screen; `remove()` when it goes (a UIKit mark also goes with its view).
public final class GraineGuideMark {
    let id: Int

    init(id: Int) {
        self.id = id
    }

    /// The guide no longer sees it.
    public func remove() {
        let id = self.id
        GraineGuideMarks.onMain { GuideRegistry.shared.remove(id) }
    }

    /// What it holds changed (a `GraineGuideTarget`'s text, state or place): the screen goes to the agent again.
    public func changed() {
        GraineGuideMarks.onMain { GuideRegistry.shared.changed() }
    }
}

/// The guide's API for your app (contract §10.2, §10.7). Main thread.
public enum GraineGuide {
    /**
     * Mark a UIKit view for the guide, by the name the person sees on it. A control is used through its own actions:
     * a UIControl's tap is `sendActions` (its primary action, else touch-up-inside); a UITextField or UITextView is
     * typed into; a UISwitch is switched (then `.valueChanged`); a UISegmentedControl's segments are its options.
     * `onTap` replaces the tap; a view that is no control is tapped only with one. The mark goes with the view.
     */
    @discardableResult
    public static func mark(
        _ view: UIView,
        name: String,
        role: GraineGuideRole? = nil,
        description: String? = nil,
        readable: Bool = false,
        protected: Bool = false,
        route: String? = nil,
        onTap: (() -> Void)? = nil
    ) -> GraineGuideMark {
        let options = ViewMark.Options(name: name, role: role, description: description, readable: readable,
                                       protected: protected, route: route, onTap: onTap)
        return GraineGuideMark(id: GraineGuideMarks.onMainSync { GuideRegistry.shared.mark(view, options) })
    }

    /// Mark anything else with a frame and handlers (`GraineGuideTarget`). `remove()` it when it leaves the screen.
    @discardableResult
    public static func register(_ target: GraineGuideTarget) -> GraineGuideMark {
        GraineGuideMark(id: GraineGuideMarks.onMainSync { GuideRegistry.shared.add(CustomMark(target)) })
    }

    /**
     * Asked before every action the guide takes in this app, after the dashboard and the mark allowed it: only `true`
     * lets it go (`false`, or a throw, refuses it: `vetoed`). Nil removes it.
     */
    public static func beforeAction(_ veto: ((GraineGuideAction) throws -> Bool)?) {
        GraineGuideMarks.onMain {
            GuideRegistry.shared.veto = veto.map { check in { action, done in done((try? check(action)) == true) } }
        }
    }

    /// The same, answered later (a question to your server): `done(true)` within 2 seconds lets it go.
    public static func beforeAction(deferred veto: ((GraineGuideAction, @escaping (Bool) -> Void) -> Void)?) {
        GraineGuideMarks.onMain { GuideRegistry.shared.veto = veto }
    }

    /// Your router, for `page_navigate`: open the screen `to` names (a route, or a screen's name), and answer whether it did.
    public static func onNavigate(_ router: ((String) -> Bool)?) {
        GraineGuideMarks.onMain { GuideRegistry.shared.router = router }
    }

    /**
     * A chat your app shows in its own screen: called as the guide is about to show the person something, so the chat
     * can step aside (fold to its button) the way the SDK's own chat does on a phone. Once an answer, and only while
     * the chat is open: one the person opens again during the same answer stays. The conversation is kept until 30
     * seconds after the guide's last action. The SDK's own chat needs none.
     */
    public static var onStepAside: (() -> Void)? {
        get { GuideRegistry.shared.onStepAside }
        set { GraineGuideMarks.onMain { GuideRegistry.shared.onStepAside = newValue } }
    }
}

public extension UIView {
    /// Nothing inside this view is listed for the guide or reached by it (a card form, a private note).
    var graineGuidePrivate: Bool {
        get { (objc_getAssociatedObject(self, &GuideRegistry.privateKey) as? NSNumber)?.boolValue ?? false }
        set {
            objc_setAssociatedObject(self, &GuideRegistry.privateKey, NSNumber(value: newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            GuideRegistry.shared.changed()
        }
    }
}

/// The main thread, for the guide's API.
enum GraineGuideMarks {
    static func onMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread { block() } else { DispatchQueue.main.async(execute: block) }
    }

    static func onMainSync<T>(_ block: () -> T) -> T {
        if Thread.isMainThread { return block() }
        return DispatchQueue.main.sync(execute: block)
    }
}

// MARK: - The marks

/// One mark, whatever made it: what the guide sees of it now, and how it is used. Main thread.
protocol GuideEntry: AnyObject {
    var id: Int { get set }
    /// The view it sits on, when it has one (to find its scroll view and the screen it is on).
    var anchor: UIView? { get }
    /// Gone for good (its view went): the registry forgets it.
    var dead: Bool { get }
    /// What the guide sees of it in this window, its frame in the window's points; nil when it is on no screen here.
    func target(in window: UIWindow) -> AppGuide.Target?
    /// Where it is in this window now, while it shows: what a ring around it follows, asked every frame.
    func place(in window: UIWindow) -> AppGuide.Rect?
    func tap() -> Bool
    func text() -> String?
    func type(_ chunk: String, replacing: Bool) -> String?
    func choose(_ choice: AppGuide.Choice) -> Bool
    /// Bring it into view; true when something moved, or may.
    func scrollIntoView(animated: Bool) -> Bool
    /// Move the list it is in; `done` with how far it went.
    func scroll(by points: Double, done: @escaping (Double) -> Void)
}

extension GuideEntry {
    /// A view's lists are scroll views: the stage finds those itself.
    func scroll(by points: Double, done: @escaping (Double) -> Void) { done(0) }
}

/// The frame of a view in a window's points, when it is in that window and laid out.
func guideFrame(of view: UIView, in window: UIWindow) -> AppGuide.Rect? {
    guard view.window === window, view.bounds.width > 0, view.bounds.height > 0 else { return nil }
    let r = view.convert(view.bounds, to: window)
    return AppGuide.Rect(x: Double(r.minX), y: Double(r.minY), width: Double(r.width), height: Double(r.height))
}

/// Whether a view can be seen: in a window, not hidden or transparent anywhere up its chain, nothing private around it.
func guideVisible(_ view: UIView) -> Bool {
    guard view.window != nil else { return false }
    var v: UIView? = view
    while let current = v, !(current is UIWindow) {
        if current.isHidden || current.alpha < 0.01 || current.graineGuidePrivate { return false }
        v = current.superview
    }
    return true
}

/// The scroll views around a view, nearest first.
func guideScrollViews(around view: UIView) -> [UIScrollView] {
    var out: [UIScrollView] = []
    var v = view.superview
    while let current = v {
        if let s = current as? UIScrollView, s.isScrollEnabled { out.append(s) }
        v = current.superview
    }
    return out
}

/// Bring a view into view through the scroll views around it, clear of the SDK's own bar over them; true when one moved.
func guideScroll(_ view: UIView, animated: Bool) -> Bool {
    var moved = false
    let bars = view.window.map { GraineGuideStage.shared.standing(in: $0) } ?? []
    // How far the views inside this one still have to take it.
    var ahead = CGPoint.zero
    for scroll in guideScrollViews(around: view) {
        let from = scroll.contentOffset
        let to = guideOffset(scroll, showing: view.convert(view.bounds, to: scroll).offsetBy(dx: -ahead.x, dy: -ahead.y),
                             under: bars.map { scroll.convert($0, from: nil) })
        if abs(to.x - from.x) < 1, abs(to.y - from.y) < 1 { continue }
        scroll.setContentOffset(to, animated: animated)
        if animated { ahead = CGPoint(x: ahead.x + to.x - from.x, y: ahead.y + to.y - from.y) }
        moved = true
    }
    return moved
}

/**
 * Where a scroll view goes to show a part of its content: just as far as it takes, 24 points clear of its top or bottom,
 * and by whole pages where it pages. What is in view stays put, and so does a part taller than the view that fills it.
 * With one of the SDK's bars in its way, clear of that (`AppGuide.clearBy`): `bars`, in the scroll view's own points.
 * Worked out here: `scrollRectToVisible` does nothing in a view whose content has no width of its own (a column pinned to
 * the screen's sides).
 */
func guideOffset(_ scroll: UIScrollView, showing part: CGRect, under bars: [CGRect] = []) -> CGPoint {
    let inset = scroll.adjustedContentInset
    let seen = scroll.bounds.inset(by: inset)
    /// Along one way: how far to go on from `at`.
    func along(_ at: CGFloat, _ low: CGFloat, _ high: CGFloat, seen: (low: CGFloat, high: CGFloat), clear: CGFloat, page: CGFloat, ends: (CGFloat, CGFloat)) -> CGFloat {
        if low >= seen.low, high <= seen.high { return at }
        if low <= seen.low, high >= seen.high { return at }
        var to = at
        if scroll.isPagingEnabled, page > 0 {
            to = ((low + high) / 2 / page).rounded(.down) * page
        } else if low - clear < seen.low || high - low + 2 * clear > seen.high - seen.low {
            to += low - clear - seen.low
        } else {
            to += high + clear - seen.high
        }
        return min(max(to, ends.0), max(ends.0, ends.1))
    }
    let down = (-inset.top, scroll.contentSize.height + inset.bottom - scroll.bounds.height)
    let past = scroll.isPagingEnabled ? 0 : CGFloat(AppGuide.clearBy(AppGuide.Rect(part), AppGuide.Rect(seen), bars.map { AppGuide.Rect($0) }))
    return CGPoint(
        x: along(scroll.contentOffset.x, part.minX, part.maxX, seen: (seen.minX, seen.maxX), clear: 0, page: scroll.bounds.width,
                 ends: (-inset.left, scroll.contentSize.width + inset.right - scroll.bounds.width)),
        y: past != 0 ? min(max(scroll.contentOffset.y + past, down.0), max(down.0, down.1))
            : along(scroll.contentOffset.y, part.minY, part.maxY, seen: (seen.minY, seen.maxY), clear: 24, page: scroll.bounds.height, ends: down)
    )
}

extension AppGuide.Rect {
    init(_ r: CGRect) {
        self.init(x: Double(r.minX), y: Double(r.minY), width: Double(r.width), height: Double(r.height))
    }
}

/// The words a text field's protection is judged by (the website's card rule, and the apps' secret words): its name, hint, label and content type.
func guideLooksPrivate(_ view: UIView, name: String) -> Bool {
    var words = [name, view.accessibilityLabel ?? "", view.accessibilityIdentifier ?? ""]
    var secure = false
    var type: String?
    if let f = view as? UITextField {
        secure = f.isSecureTextEntry
        words.append(f.placeholder ?? "")
        type = f.textContentType?.rawValue
    } else if let t = view as? UITextView {
        secure = t.isSecureTextEntry
        type = t.textContentType?.rawValue
    }
    if secure { return true }
    if let type = type {
        let lower = type.lowercased()
        if lower.contains("password") || lower.contains("creditcard") || lower == "onetimecode" { return true }
        words.append(type)
    }
    return AppGuide.looksPrivate(words.joined(separator: " "))
}

/**
 * The UIKit fields in a window that hold a password or payment details (`guideLooksPrivate`), found once a snapshot. A
 * SwiftUI mark sits behind its view and cannot see what kind of field it is: a `SecureField`, or a field with a
 * password or card content type, is the UIKit field under it.
 */
enum GuidePrivateFields {
    private static var kept: (window: ObjectIdentifier, at: CFTimeInterval, frames: [CGRect])?

    static func frames(in window: UIWindow) -> [CGRect] {
        let now = CACurrentMediaTime()
        if let kept, kept.window == ObjectIdentifier(window), now - kept.at < 0.1 { return kept.frames }
        var found: [CGRect] = []
        func walk(_ view: UIView, depth: Int) {
            guard depth < 64, !view.isHidden, view.alpha > 0.01 else { return }
            if view is UITextField || view is UITextView {
                if guideLooksPrivate(view, name: "") { found.append(view.convert(view.bounds, to: window)) }
                return
            }
            for sub in view.subviews { walk(sub, depth: depth + 1) }
        }
        walk(window, depth: 0)
        kept = (ObjectIdentifier(window), now, found)
        return found
    }

    /// Such a field covers most of `rect` (or `rect` most of it): the view a mark sits behind is that field.
    static func under(_ rect: CGRect, in window: UIWindow) -> Bool {
        guard rect.width > 0, rect.height > 0 else { return false }
        return frames(in: window).contains { field in
            let both = field.intersection(rect)
            guard !both.isNull, both.width > 0, both.height > 0 else { return false }
            return both.width * both.height >= 0.5 * min(field.width * field.height, rect.width * rect.height)
        }
    }
}

/// A UIKit view marked with `GraineGuide.mark`.
final class ViewMark: GuideEntry {
    struct Options {
        var name: String
        var role: GraineGuideRole?
        var description: String?
        var readable: Bool
        var protected: Bool
        var route: String?
        var onTap: (() -> Void)?
    }

    var id = 0
    weak var view: UIView?
    var options: Options

    init(_ view: UIView, _ options: Options) {
        self.view = view
        self.options = options
    }

    var anchor: UIView? { view }
    var dead: Bool { view == nil }

    private var role: AppGuide.Role {
        if let r = options.role { return r.core }
        switch view {
        case is UISwitch: return .switch
        case is UISegmentedControl: return .combobox
        case is UITextField, is UITextView, is UISearchBar: return .textbox
        case let b as UIButton where b.accessibilityTraits.contains(.link): return .link
        case is UIControl: return .button
        case is UILabel: return .region
        default: return options.onTap != nil ? .button : .region
        }
    }

    private var isTextInput: Bool { view is UITextField || view is UITextView }

    func place(in window: UIWindow) -> AppGuide.Rect? {
        guard let view = view, guideVisible(view) else { return nil }
        return guideFrame(of: view, in: window)
    }

    func target(in window: UIWindow) -> AppGuide.Target? {
        guard let view = view else { return nil }
        let role = self.role
        var t = AppGuide.Target(id: id, name: options.name, role: role, frame: guideFrame(of: view, in: window))
        t.description = options.description
        t.shown = guideVisible(view)
        t.route = options.route
        let control = view as? UIControl
        t.disabled = control.map { !$0.isEnabled } ?? false
        t.selected = (role == .tab || role == .radio) && (control?.isSelected ?? false)
        t.protected = options.protected || (isTextInput && guideLooksPrivate(view, name: options.name))
        t.readable = options.readable && !t.protected
        switch view {
        case let f as UITextField:
            t.text = f.text
            t.type = f.isEnabled
        case let tv as UITextView:
            t.text = tv.text
            t.type = tv.isEditable
        case let l as UILabel:
            t.text = l.text
        case let s as UISwitch:
            t.on = s.isOn
            t.choose = true
        case let seg as UISegmentedControl:
            let titles = (0..<seg.numberOfSegments).map { seg.titleForSegment(at: $0) ?? "" }
            t.options = titles
            t.chosen = seg.selectedSegmentIndex >= 0 && seg.selectedSegmentIndex < titles.count ? titles[seg.selectedSegmentIndex] : nil
            t.choose = true
        default:
            break
        }
        if role == .radio { t.choose = options.onTap != nil || (control != nil && !isTextInput) }
        t.tap = options.onTap != nil || (control != nil && !isTextInput && !(view is UISwitch) && !(view is UISegmentedControl))
        return t
    }

    func tap() -> Bool {
        if let tap = options.onTap {
            tap()
            return true
        }
        guard let control = view as? UIControl, control.window != nil else { return false }
        control.sendActions(for: control.allControlEvents.contains(.primaryActionTriggered) ? .primaryActionTriggered : .touchUpInside)
        return true
    }

    func text() -> String? {
        switch view {
        case let f as UITextField: return f.text ?? ""
        case let t as UITextView: return t.text ?? ""
        default: return nil
        }
    }

    func type(_ chunk: String, replacing: Bool) -> String? {
        switch view {
        case let f as UITextField: return GuideTyping.type(f, chunk, replacing: replacing)
        case let t as UITextView: return GuideTyping.type(t, chunk, replacing: replacing)
        default: return nil
        }
    }

    func choose(_ choice: AppGuide.Choice) -> Bool {
        switch (view, choice) {
        case (let s as UISwitch, .on(let on)):
            s.setOn(on, animated: !UIAccessibility.isReduceMotionEnabled)
            s.sendActions(for: .valueChanged)
            return true
        case (let seg as UISegmentedControl, .index(let i)):
            guard i >= 0, i < seg.numberOfSegments else { return false }
            seg.selectedSegmentIndex = i
            seg.sendActions(for: .valueChanged)
            return true
        case (_, .on(true)) where role == .radio:
            return tap()
        default:
            return false
        }
    }

    func scrollIntoView(animated: Bool) -> Bool {
        guard let view = view else { return false }
        return guideScroll(view, animated: animated)
    }
}

/// A mark registered with a frame and handlers.
final class CustomMark: GuideEntry {
    var id = 0
    let spec: GraineGuideTarget

    init(_ spec: GraineGuideTarget) {
        self.spec = spec
    }

    var anchor: UIView? { spec.space?() }
    var dead: Bool { false }

    func place(in window: UIWindow) -> AppGuide.Rect? {
        let space = spec.space?()
        if let space = space, space.window !== window || !guideVisible(space) { return nil }
        guard spec.shown(), let raw = spec.frame(), raw.width > 0, raw.height > 0 else { return nil }
        let r = space.map { $0.convert(raw, to: window) } ?? raw
        return AppGuide.Rect(x: Double(r.minX), y: Double(r.minY), width: Double(r.width), height: Double(r.height))
    }

    func target(in window: UIWindow) -> AppGuide.Target? {
        var frame: AppGuide.Rect?
        if let raw = spec.frame(), raw.width > 0, raw.height > 0 {
            var r = raw
            if let space = spec.space?() {
                guard space.window === window else { return nil }
                r = space.convert(raw, to: window)
            }
            frame = AppGuide.Rect(x: Double(r.minX), y: Double(r.minY), width: Double(r.width), height: Double(r.height))
        }
        var t = AppGuide.Target(id: id, name: spec.name, role: spec.kind.core, frame: frame)
        t.description = spec.description
        let space = spec.space?()
        t.shown = spec.shown() && (space.map(guideVisible) ?? true)
        t.disabled = spec.disabled()
        t.selected = spec.selected()
        t.required = spec.required()
        if let error = spec.error() {
            t.invalid = true
            t.error = error
        }
        t.protected = spec.protected || (spec.kind == .textbox && AppGuide.looksPrivate(spec.name))
        t.readable = spec.readable && !t.protected
        t.route = spec.route
        t.text = spec.text?()
        t.on = spec.isOn?()
        t.options = spec.options?()
        t.chosen = spec.chosen?()
        t.tap = spec.onTap != nil
        t.type = spec.onText != nil && spec.text != nil
        t.choose = spec.onChoose != nil || spec.onToggle != nil || (spec.kind == .radio && spec.onTap != nil)
        t.scrolls = spec.scrollBy != nil
        return t
    }

    func tap() -> Bool {
        guard let tap = spec.onTap else { return false }
        tap()
        return true
    }

    func text() -> String? { spec.text?() }

    func type(_ chunk: String, replacing: Bool) -> String? {
        guard let set = spec.onText, let get = spec.text else { return nil }
        let now = replacing ? chunk : (get() ?? "") + chunk
        set(now)
        return get() ?? now
    }

    func choose(_ choice: AppGuide.Choice) -> Bool {
        switch choice {
        case .on(let on):
            if let toggle = spec.onToggle {
                toggle(on)
                return true
            }
            if spec.kind == .radio, on, let tap = spec.onTap {
                tap()
                return true
            }
            return false
        case .index(let i):
            guard let choose = spec.onChoose, let options = spec.options?(), i >= 0, i < options.count else { return false }
            choose(options[i])
            return true
        case .answer:
            return false
        }
    }

    func scrollIntoView(animated: Bool) -> Bool {
        if let scroll = spec.scrollIntoView {
            scroll()
            return true
        }
        guard let space = spec.space?() else { return false }
        return guideScroll(space, animated: animated)
    }

    func scroll(by points: Double, done: @escaping (Double) -> Void) {
        guard let move = spec.scrollBy else { return done(0) }
        move(CGFloat(points)) { went in done(Double(went)) }
    }
}

/// Typing through a field's own editing: its delegate asked first, as a key press asks it, then the text set and the field's
/// own events sent. A delegate that answers no (it formats as it goes, or refuses) keeps what it did.
enum GuideTyping {
    static func type(_ field: UITextField, _ chunk: String, replacing: Bool) -> String {
        let current = (field.text ?? "") as NSString
        let range = replacing ? NSRange(location: 0, length: current.length) : NSRange(location: current.length, length: 0)
        if let delegate = field.delegate,
           delegate.textField?(field, shouldChangeCharactersIn: range, replacementString: chunk) == false {
            return field.text ?? ""
        }
        field.text = current.replacingCharacters(in: range, with: chunk)
        field.sendActions(for: .editingChanged)
        NotificationCenter.default.post(name: UITextField.textDidChangeNotification, object: field)
        return field.text ?? ""
    }

    static func type(_ view: UITextView, _ chunk: String, replacing: Bool) -> String {
        let current = (view.text ?? "") as NSString
        let range = replacing ? NSRange(location: 0, length: current.length) : NSRange(location: current.length, length: 0)
        if let delegate = view.delegate, delegate.textView?(view, shouldChangeTextIn: range, replacementText: chunk) == false {
            return view.text ?? ""
        }
        view.text = current.replacingCharacters(in: range, with: chunk)
        view.delegate?.textViewDidChange?(view)
        NotificationCenter.default.post(name: UITextView.textDidChangeNotification, object: view)
        return view.text ?? ""
    }
}

// MARK: - SwiftUI

/// What a SwiftUI mark says, renewed with each update of its view.
struct GuideProbeSpec {
    var name: String
    var role: GraineGuideRole
    var description: String?
    var route: String?
    var disabled = false
    var selected = false
    var required = false
    var error: String?
    var readable = false
    var protected = false
    var text: String?
    var textBinding: Binding<String>?
    var isOn: Binding<Bool>?
    var options: [String]?
    var chosen: String?
    var onChoose: ((String) -> Void)?
    var onTap: (() -> Void)?

    /// What the agent would see change.
    var signature: String {
        [name, role.rawValue, description ?? "", route ?? "", "\(disabled)\(selected)\(required)\(readable)\(protected)", error ?? "",
         textBinding?.wrappedValue ?? text ?? "", isOn.map { "\($0.wrappedValue)" } ?? "", (options ?? []).joined(separator: "\u{1}"),
         chosen ?? "", onTap == nil ? "" : "t", onChoose == nil ? "" : "c"].joined(separator: "\u{2}")
    }
}

/// The UIView a SwiftUI mark puts behind its view: its frame is the view's, and it is on screen while the view is.
final class GuideProbeView: UIView, GuideEntry {
    var id = 0
    var spec: GuideProbeSpec? {
        didSet {
            guard spec?.signature != oldValue?.signature || (spec == nil) != (oldValue == nil) else { return }
            if spec == nil { GuideRegistry.shared.remove(id) } else if window != nil { GuideRegistry.shared.keep(self) }
            GuideRegistry.shared.changed()
        }
    }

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
        if window != nil, spec != nil { GuideRegistry.shared.keep(self) } else { GuideRegistry.shared.remove(id) }
        GuideRegistry.shared.changed()
    }

    var anchor: UIView? { self }
    var dead: Bool { false }

    func place(in window: UIWindow) -> AppGuide.Rect? {
        guard spec != nil, guideVisible(self) else { return nil }
        return guideFrame(of: self, in: window)
    }

    func target(in window: UIWindow) -> AppGuide.Target? {
        guard let s = spec else { return nil }
        var t = AppGuide.Target(id: id, name: s.name, role: s.role.core, frame: guideFrame(of: self, in: window))
        t.description = s.description
        t.shown = guideVisible(self)
        t.route = s.route
        t.disabled = s.disabled
        t.selected = s.selected
        t.required = s.required
        if let error = s.error {
            t.invalid = true
            t.error = error
        }
        t.protected = s.protected || (s.role == .textbox && (AppGuide.looksPrivate(s.name)
            || GuidePrivateFields.under(convert(bounds, to: window), in: window)))
        t.readable = s.readable && !t.protected
        t.text = s.textBinding?.wrappedValue ?? s.text
        t.on = s.isOn?.wrappedValue
        t.options = s.options
        t.chosen = s.chosen
        t.tap = s.onTap != nil
        t.type = s.textBinding != nil
        t.choose = s.isOn != nil || s.onChoose != nil || (s.role == .radio && s.onTap != nil)
        return t
    }

    func tap() -> Bool {
        guard let tap = spec?.onTap else { return false }
        tap()
        return true
    }

    func text() -> String? { spec?.textBinding?.wrappedValue }

    func type(_ chunk: String, replacing: Bool) -> String? {
        guard let binding = spec?.textBinding else { return nil }
        binding.wrappedValue = replacing ? chunk : binding.wrappedValue + chunk
        return binding.wrappedValue
    }

    func choose(_ choice: AppGuide.Choice) -> Bool {
        guard let s = spec else { return false }
        switch choice {
        case .on(let on):
            if let binding = s.isOn {
                binding.wrappedValue = on
                return true
            }
            if s.role == .radio, on, let tap = s.onTap {
                tap()
                return true
            }
            return false
        case .index(let i):
            guard let choose = s.onChoose, let options = s.options, i >= 0, i < options.count else { return false }
            choose(options[i])
            return true
        case .answer:
            return false
        }
    }

    func scrollIntoView(animated: Bool) -> Bool {
        guideScroll(self, animated: animated)
    }
}

private struct GuideProbe: UIViewRepresentable {
    let spec: GuideProbeSpec?

    func makeUIView(context: Context) -> GuideProbeView {
        GuideProbeView(frame: .zero)
    }

    func updateUIView(_ view: GuideProbeView, context: Context) {
        view.spec = spec
    }

    static func dismantleUIView(_ view: GuideProbeView, coordinator: ()) {
        view.spec = nil
    }
}

private struct GuidePrivateKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var graineGuidePrivate: Bool {
        get { self[GuidePrivateKey.self] }
        set { self[GuidePrivateKey.self] = newValue }
    }
}

private struct GuideTargetModifier: ViewModifier {
    let spec: GuideProbeSpec
    @Environment(\.graineGuidePrivate) private var isPrivate

    func body(content: Content) -> some View {
        content.background(GuideProbe(spec: isPrivate ? nil : spec))
    }
}

public extension View {
    /**
     * Mark this view for the guide by the name the person sees on it (contract §10.2). With `onTap`, `page_click` runs
     * it — pass the same action as the button's. `readable` + `text`: the agent may read the words (a summary, a
     * status). Its role follows from what it has, unless you say.
     */
    func graineTarget(
        _ name: String,
        role: GraineGuideRole? = nil,
        description: String? = nil,
        route: String? = nil,
        disabled: Bool = false,
        selected: Bool = false,
        required: Bool = false,
        error: String? = nil,
        readable: Bool = false,
        protected: Bool = false,
        text: String? = nil,
        onTap: (() -> Void)? = nil
    ) -> some View {
        let resolved = role ?? (route != nil ? .link : onTap != nil ? .button : .region)
        return modifier(GuideTargetModifier(spec: GuideProbeSpec(
            name: name, role: resolved, description: description, route: route, disabled: disabled, selected: selected,
            required: required, error: error, readable: readable, protected: protected, text: text, onTap: onTap
        )))
    }

    /// A text field the guide may type into (`page_fill` sets the binding, a few characters at a time).
    func graineTarget(
        _ name: String,
        text: Binding<String>,
        description: String? = nil,
        readable: Bool = false,
        protected: Bool = false,
        disabled: Bool = false,
        required: Bool = false,
        error: String? = nil
    ) -> some View {
        modifier(GuideTargetModifier(spec: GuideProbeSpec(
            name: name, role: .textbox, description: description, disabled: disabled, required: required, error: error,
            readable: readable, protected: protected, textBinding: text
        )))
    }

    /// A switch or checkbox the guide may turn on or off (`page_select` sets the binding).
    func graineTarget(
        _ name: String,
        isOn: Binding<Bool>,
        role: GraineGuideRole = .switch,
        description: String? = nil,
        disabled: Bool = false
    ) -> some View {
        modifier(GuideTargetModifier(spec: GuideProbeSpec(
            name: name, role: role, description: description, disabled: disabled, isOn: isOn
        )))
    }

    /// A list the guide may choose in (`page_select` calls `onChoose` with one of `options`).
    func graineTarget(
        _ name: String,
        options: [String],
        chosen: String?,
        onChoose: @escaping (String) -> Void,
        description: String? = nil,
        disabled: Bool = false
    ) -> some View {
        modifier(GuideTargetModifier(spec: GuideProbeSpec(
            name: name, role: .combobox, description: description, disabled: disabled, options: options, chosen: chosen,
            onChoose: onChoose
        )))
    }

    /// Nothing inside is listed for the guide or reached by it (a card form, a private note).
    func graineGuidePrivate(_ isPrivate: Bool = true) -> some View {
        environment(\.graineGuidePrivate, isPrivate)
    }
}

// MARK: - The registry

/// Every mark, the app's veto and router. Main thread.
final class GuideRegistry {
    static let shared = GuideRegistry()
    static var privateKey: UInt8 = 0

    private(set) var lastId = 0
    private var entries: [Int: GuideEntry] = [:]
    /// Probes are kept weakly by their view (SwiftUI owns them).
    private var probes: [Int: Weak] = [:]
    var veto: ((GraineGuideAction, @escaping (Bool) -> Void) -> Void)?
    var router: ((String) -> Bool)?
    var onStepAside: (() -> Void)?
    /// Each agent whose guide is on: told when the marks change.
    private var listeners: [UUID: () -> Void] = [:]

    private struct Weak {
        weak var probe: GuideProbeView?
    }

    /// A new mark, or the same view's again (its ref kept).
    func mark(_ view: UIView, _ options: ViewMark.Options) -> Int {
        if let existing = entries.values.first(where: { ($0 as? ViewMark)?.view === view }) as? ViewMark {
            existing.options = options
            changed()
            return existing.id
        }
        return add(ViewMark(view, options))
    }

    @discardableResult
    func add(_ entry: GuideEntry) -> Int {
        lastId += 1
        entry.id = lastId
        entries[lastId] = entry
        changed()
        return lastId
    }

    /// A probe on screen: its id from its first time there, a new one after it left.
    func keep(_ probe: GuideProbeView) {
        if probe.id != 0, probes[probe.id]?.probe === probe { return }
        lastId += 1
        probe.id = lastId
        probes[lastId] = Weak(probe: probe)
    }

    func remove(_ id: Int) {
        guard id != 0 else { return }
        let had = entries.removeValue(forKey: id) != nil || probes.removeValue(forKey: id) != nil
        if had { changed() }
    }

    /// The marks that are anything now, the dead let go.
    func all() -> [GuideEntry] {
        for (id, e) in entries where e.dead { entries.removeValue(forKey: id) }
        for (id, p) in probes where p.probe == nil || p.probe?.window == nil { probes.removeValue(forKey: id) }
        let views: [GuideEntry] = probes.values.compactMap { $0.probe }
        return Array(entries.values) + views
    }

    func entry(_ id: Int) -> GuideEntry? {
        if let e = entries[id], !e.dead { return e }
        if let p = probes[id]?.probe, p.window != nil { return p }
        return nil
    }

    func listen(_ hear: @escaping () -> Void) -> () -> Void {
        let id = UUID()
        listeners[id] = hear
        return { [weak self] in GraineGuideMarks.onMain { self?.listeners.removeValue(forKey: id) } }
    }

    /// The marks changed (one came or went, a value changed, the person scrolled): each agent's screen is sent again soon.
    func changed() {
        GraineGuideMarks.onMain {
            for hear in Array(self.listeners.values) { hear() }
        }
    }
}
#endif
