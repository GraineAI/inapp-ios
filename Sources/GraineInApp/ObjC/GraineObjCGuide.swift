#if os(iOS)
import QuartzCore
import UIKit

/*
 * THE GUIDE IN THE APP, FOR A BRIDGE (contract page-guide/1 §10; iOS SDK 0.16.0) — how Compose Multiplatform's
 * `Modifier.graineTarget` (ai.graine:inapp-kmp-compose) marks what it draws, and how a bridge gives the guide its veto,
 * its router, and a chat of its own to step aside. A mark is described once as JSON and asked what it holds now — as
 * JSON — when the guide looks; the guide acts only through the blocks it was given. Main thread, all of it. A bridge
 * built against an older SDK asks for the class (NSClassFromString) before using it.
 */

/// A mark a bridge made. `remove` it when its element leaves the screen; `changed` when what it holds changed.
@objc(GraineObjCGuideMark)
public final class GraineObjCGuideMark: NSObject {
    private let mark: GraineGuideMark
    /// What the bridge last said the element holds, kept a moment: forgotten when the bridge says it changed.
    private let read: GuideBridgeState?

    init(_ mark: GraineGuideMark, read: GuideBridgeState? = nil) {
        self.mark = mark
        self.read = read
    }

    @objc(remove)
    public func remove() {
        mark.remove()
    }

    @objc(changed)
    public func changed() {
        read?.forget()
        mark.changed()
    }
}

@objc(GraineObjCGuide)
public final class GraineObjCGuide: NSObject {
    /**
     * Mark an element. `json`: `{"name", "role"?, "description"?, "route"?, "readable"?, "protected"?}` — `role` one of
     * button, link, textbox, switch, checkbox, radio, combobox, tab, menuitem, region; absent or unknown, it follows
     * from the blocks given, as `GraineGuideTarget.role` does (onText a textbox, onToggle a switch, onChoose a combobox,
     * a route a link, onTap a button, else a region).
     * `space`: the view the frame is measured in (a Compose host's view); nil, the key window. `state` answers, when
     * the guide looks, in points: `{"frame": [x, y, width, height] | null, "shown"?, "disabled"?, "selected"?,
     * "required"?, "error"?, "text"?, "on"?, "options"?, "chosen"?}`. The blocks are all the guide may do: `onText`
     * gets the whole new text each tick of typing, `onToggle` on or off, `onChoose` one of the options' words.
     * `scrollIntoView` and `scrollBy` move the list the element is in, as `GraineGuideTarget`'s do, in points.
     */
    @objc(markJSON:space:state:onTap:onText:onToggle:onChoose:scrollIntoView:scrollBy:)
    public static func mark(
        json: String,
        space: NSObject?,
        state: @escaping () -> String,
        onTap: (() -> Void)?,
        onText: ((String) -> Void)?,
        onToggle: ((Bool) -> Void)?,
        onChoose: ((String) -> Void)?,
        scrollIntoView: (() -> Void)?,
        scrollBy: ((Double, @escaping (Double) -> Void) -> Void)?
    ) -> GraineObjCGuideMark {
        let o = JSON.object(from: json) ?? [:]
        let route = JSON.nonEmpty(o["route"])
        let role = GraineGuideRole(rawValue: JSON.string(o["role"]))
            ?? (onText != nil ? .textbox : onToggle != nil ? .switch : onChoose != nil ? .combobox
                : route != nil ? .link : onTap != nil ? .button : .region)
        let read = GuideBridgeState(state)
        weak var host = space as? UIView
        // Whatever the guide does, what the mark holds is read again: the bridge's state may have moved under it.
        func then<T>(_ block: ((T) -> Void)?) -> ((T) -> Void)? {
            block.map { run in { value in run(value); read.forget() } }
        }
        let target = GraineGuideTarget(
            name: JSON.string(o["name"]),
            role: role,
            description: JSON.nonEmpty(o["description"]),
            frame: { read.frame },
            space: space == nil ? nil : { host },
            shown: { read.flag("shown", otherwise: true) },
            disabled: { read.flag("disabled") },
            selected: { read.flag("selected") },
            required: { read.flag("required") },
            error: { read.text("error") },
            readable: JSON.flag(o["readable"]),
            protected: JSON.flag(o["protected"]),
            route: route,
            text: { read.text("text") },
            isOn: role == .switch || role == .checkbox ? { read.flag("on") } : nil,
            options: role == .combobox ? { read.options } : nil,
            chosen: role == .combobox ? { read.text("chosen") } : nil,
            onTap: onTap.map { tap in { tap(); read.forget() } },
            onText: then(onText),
            onToggle: then(onToggle),
            onChoose: then(onChoose),
            scrollIntoView: scrollIntoView.map { scroll in { scroll(); read.forget() } },
            scrollBy: scrollBy.map { move in
                { points, done in
                    move(Double(points)) { went in
                        read.forget()
                        done(CGFloat(went))
                    }
                }
            }
        )
        return GraineObjCGuideMark(GraineGuide.register(target), read: read)
    }

    /**
     * Asked before every action the guide takes in this app, after the dashboard and the mark allowed it, with the
     * action as JSON: `{"name", "ref"?, "target"?, "screen"?, "arguments"}`. Only `answer(YES)` within 2 seconds lets it
     * go. Nil removes it.
     */
    @objc(setBeforeAction:)
    public static func setBeforeAction(_ veto: ((String, @escaping (Bool) -> Void) -> Void)?) {
        guard let veto = veto else { return GraineGuide.beforeAction(deferred: nil) }
        GraineGuide.beforeAction(deferred: { action, done in veto(GraineObjCGuide.json(action), done) })
    }

    /// The app's router, for `page_navigate`: open the screen `to` names, and answer whether it did. Nil removes it.
    @objc(setRouter:)
    public static func setRouter(_ router: ((String) -> Bool)?) {
        GraineGuide.onNavigate(router)
    }

    /// A chat the app shows in its own screen: told when the guide is about to show the person something.
    @objc(setStepAside:)
    public static func setStepAside(_ stepAside: (() -> Void)?) {
        GraineGuide.onStepAside = stepAside
    }

    static func json(_ action: GraineGuideAction) -> String {
        var o: [String: Any] = ["name": action.name, "arguments": JSON.normalize(action.arguments)]
        if let ref = action.ref { o["ref"] = ref }
        if let target = action.target { o["target"] = target }
        if let screen = action.screen { o["screen"] = screen }
        return JSON.string(from: o) ?? "{\"name\":\"\(action.name)\"}"
    }
}

/// What a bridge's mark holds, read once for each look (a frame's worth) rather than once for every question.
final class GuideBridgeState {
    private let state: () -> String
    private var kept: [String: Any]?
    private var keptAt: CFTimeInterval = 0

    init(_ state: @escaping () -> String) {
        self.state = state
    }

    private var now: [String: Any] {
        let t = CACurrentMediaTime()
        if let kept = kept, t - keptAt < 0.016 { return kept }
        let fresh = JSON.object(from: state()) ?? [:]
        kept = fresh
        keptAt = t
        return fresh
    }

    func forget() {
        kept = nil
    }

    var frame: CGRect? {
        guard let raw = JSON.unwrap(now["frame"]) as? [Any], raw.count == 4 else { return nil }
        let n = raw.compactMap { JSON.unwrap($0).flatMap(JSON.number)?.doubleValue }
        guard n.count == 4, n.allSatisfy(\.isFinite) else { return nil }
        return CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
    }

    func flag(_ key: String, otherwise: Bool = false) -> Bool {
        guard let v = JSON.unwrap(now[key]), !(v is NSNull) else { return otherwise }
        return JSON.bool(v) ?? otherwise
    }

    func text(_ key: String) -> String? {
        guard let v = JSON.unwrap(now[key]), !(v is NSNull) else { return nil }
        return JSON.string(v)
    }

    var options: [String] {
        (JSON.unwrap(now["options"]) as? [Any] ?? []).map { JSON.string($0) }
    }
}
#endif
