import Combine
import Foundation

/*
 * THE SDK FOR OBJECTIVE-C — and for anything that reaches Swift through the
 * Objective-C runtime: Kotlin Multiplatform (ai.graine:inapp-kmp) and other
 * bridges. `GraineObjC` wraps the same instance `GraineInApp` is, with
 * Foundation types (NSString, NSDictionary, NSNumber, NSDate, NSError) and
 * completion blocks in place of Swift's async and enums.
 *
 *     GraineObjC *graine = [GraineObjC configureWithBaseUrl:@"https://www.graine.ai" publishableKey:@"pk_live_…"];
 *     [graine identify:@{ @"user_id": user.id, @"name": user.name }];
 *     [graine scheduledCallsWithCompletion:^(NSArray<GraineObjCScheduledCall *> *calls, NSError *error) { … }];
 *
 * Every selector is fixed with `@objc(…)`: a bridge binds to them by name, so
 * a renamed Swift parameter must never move one. The `…JSON` methods carry
 * what Foundation values cannot carry exactly across a bridge (a whole number
 * against a boolean, a key that is absent against one that is null): JSON text
 * in, JSON text out, with times as epoch milliseconds.
 *
 * Errors are NSErrors in `GraineObjC.errorDomain`: `userInfo[@"code"]` is the
 * stable code (`identity_required`, `too_soon`, `network`, `token_scope`… —
 * branch on it), `userInfo[@"reason"]` the server's one word beside it when it
 * gave one (`scope`, `signature`…), `userInfo[@"retryAfterSeconds"]` how long
 * a rate limit asked to wait (when it said), `localizedDescription` the
 * sentence, and `code` the HTTP status (0 when no answer came back).
 *
 * Several agents: `configureWithBaseUrl:…name:` starts one under its own name
 * and key, `named:` finds it; each facade is its agent's (`chat`, `voice`, its
 * actions and requests), while who the user is, the screen and the phone's
 * calls are the app's.
 */

// MARK: - What crosses the bridge

/// Foundation values ⇄ the SDK's, and the facade's JSON. Pure, so `swift test` proves it on a Mac.
enum ObjCBridge {
    static let errorDomain = "ai.graine.inapp"

    /// Any error the SDK throws, as the facade's NSError.
    static func nsError(_ error: Error) -> NSError {
        let service = (error as? GraineServiceError)
            ?? GraineServiceError(code: .unknown("server_error"), message: GraineInApp.describe(error))
        var info: [String: Any] = [NSLocalizedDescriptionKey: service.message, "code": service.code.wire]
        if let wait = service.retryAfterSeconds { info["retryAfterSeconds"] = wait }
        if let reason = service.reason { info["reason"] = reason }
        return NSError(domain: errorDomain, code: service.status, userInfo: info)
    }

    /// The facade's token block — `done` answered once, from any thread — as the SDK's provider; nil for none.
    static func tokenFetch(_ block: ((@escaping (String?) -> Void) -> Void)?) -> ClientTokens.Fetch? {
        guard let block = block else { return nil }
        return { done in block { token in done(token) } }
    }

    /// A JSON object from text; nil for nil, blank or anything that is not an object.
    static func object(_ text: String?) -> [String: Any]? {
        JSON.object(from: text)
    }

    /// Any value as JSON text — never a crash: what cannot be written becomes its text, as JSON.normalize does.
    static func text(_ value: Any?) -> String {
        let clean = JSON.normalize(value)
        guard JSONSerialization.isValidJSONObject(clean) || clean is NSNull || clean is String || clean is NSNumber,
              let data = try? JSONSerialization.data(withJSONObject: clean, options: [.fragmentsAllowed]),
              let out = String(data: data, encoding: .utf8) else { return "null" }
        return out
    }

    static func millis(_ date: Date?) -> Any {
        guard let date = date else { return NSNull() }
        return NSNumber(value: Int64((date.timeIntervalSince1970 * 1000).rounded()))
    }

    /**
     * A day as a bridge names it: `YYYY-MM-DD`, its start in `calendar`'s time
     * zone (the device's), or a full ISO-8601 time, the moment itself (its day
     * is the one it falls on there). Nil for anything else — a date that does
     * not exist (2026-02-30) included.
     */
    static func day(_ text: String, calendar: Calendar = .current) -> Date? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { return ChatHistory.time(s) }
        let parts = s.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var wanted = DateComponents()
        wanted.year = parts[0]
        wanted.month = parts[1]
        wanted.day = parts[2]
        guard let date = calendar.date(from: wanted) else { return nil }
        // The calendar rolls an impossible date over (February 30th is March 2nd): that is not the day asked for.
        let got = calendar.dateComponents([.year, .month, .day], from: date)
        guard got.year == parts[0], got.month == parts[1], got.day == parts[2] else { return nil }
        return calendar.startOfDay(for: date)
    }

    // MARK: Screens

    /// A screen from its dictionary (`screen`, `title`, `journey`, `fields`, `error`, `data`, `availableActions`); nil without `screen`.
    static func screen(_ o: [String: Any]?) -> GraineScreen? {
        guard let o = o, let id = JSON.nonEmpty(o["screen"]) else { return nil }
        var journey: GraineScreen.Journey?
        if let j = JSON.unwrap(o["journey"]) as? [String: Any], let name = JSON.nonEmpty(j["name"]) {
            journey = GraineScreen.Journey(name: name, step: int(j["step"]), of: int(j["of"]), next: JSON.nonEmpty(j["next"]))
        }
        let fields = ((JSON.unwrap(o["fields"]) as? [Any]) ?? []).compactMap { field(JSON.unwrap($0) as? [String: Any]) }
        let actions = (JSON.unwrap(o["availableActions"]) as? [Any])?.compactMap { JSON.nonEmpty($0) }
        return GraineScreen(
            screen: id,
            title: JSON.nonEmpty(o["title"]),
            journey: journey,
            fields: fields,
            error: JSON.nonEmpty(o["error"]),
            data: (JSON.unwrap(o["data"]) as? [String: Any]) ?? [:],
            availableActions: actions
        )
    }

    /// A field from its dictionary (`name`, `label`, `value`, `status`, `error`, `optional`); nil without `name`.
    static func field(_ o: [String: Any]?) -> GraineField? {
        guard let o = o, let name = JSON.nonEmpty(o["name"]) else { return nil }
        return GraineField(
            name: name,
            label: JSON.nonEmpty(o["label"]),
            value: JSON.text(o["value"]),
            status: JSON.nonEmpty(o["status"]).flatMap { GraineField.Status(rawValue: $0.lowercased()) },
            error: JSON.nonEmpty(o["error"]),
            isOptional: JSON.unwrap(o["optional"]).flatMap { JSON.bool($0) } ?? false
        )
    }

    // MARK: What the SDK answers, as the facade's JSON

    /// The verification as the facade's JSON: `{app, appReason, user, userReason}` (null reasons when there are none).
    static func verification(_ v: GraineVerification) -> [String: Any] {
        ["app": v.app.rawValue, "appReason": v.appReason ?? NSNull(), "user": v.user.rawValue, "userReason": v.userReason ?? NSNull()]
    }

    static func memory(_ m: GraineMemory) -> [String: Any] {
        ["id": m.id, "text": m.text, "createdAt": millis(m.createdAt), "updatedAt": millis(m.updatedAt)]
    }

    static func scheduledCall(_ c: GraineScheduledCall) -> [String: Any] {
        [
            "id": c.id,
            "at": millis(c.at),
            "status": c.status.wire,
            "source": c.source.map { $0.wire as Any } ?? NSNull(),
            "reason": c.reason.map { $0 as Any } ?? NSNull(),
        ]
    }

    /// A run `startWorkflow` answered, for a bridge: `{runId, workflowId, alreadyRunning}`.
    static func workflowRun(_ r: GraineWorkflowRun) -> [String: Any] {
        [
            "runId": r.runId,
            "workflowId": r.workflowId.map { $0 as Any } ?? NSNull(),
            "alreadyRunning": r.alreadyRunning,
        ]
    }

    static func session(_ s: GraineSessionConfig) -> [String: Any] {
        var o: [String: Any] = [
            "agentId": s.agentId,
            "webcallAgentId": s.webcallAgentId,
            "memoryEnabled": s.memoryEnabled.map { NSNumber(value: $0) as Any } ?? NSNull(),
            "declaredActions": s.declaredActions.sorted(),
        ]
        if let identity = s.identity {
            o["identity"] = ["field": identity.field, "devicesPerUser": identity.devicesPerUser]
        }
        if let c = s.calls {
            o["calls"] = [
                "hosted": c.hosted,
                "platforms": c.platforms,
                "ringTimeoutSeconds": c.ringTimeoutSeconds.map { $0 as Any } ?? NSNull(),
                "callName": c.callName.map { $0 as Any } ?? NSNull(),
                "usersCanBook": c.usersCanBook,
                "maxDaysAhead": c.maxDaysAhead.map { $0 as Any } ?? NSNull(),
                "minLeadMinutes": c.minLeadMinutes.map { $0 as Any } ?? NSNull(),
                "maxPendingPerUser": c.maxPendingPerUser.map { $0 as Any } ?? NSNull(),
                // The agent's calling window as the SDK read it — {start, end, days} — or null: none.
                "callingWindow": c.callingWindow.map { ["start": $0.start, "end": $0.end, "days": $0.days] as Any } ?? NSNull(),
            ] as [String: Any]
        }
        return o
    }

    /// A chat turn in WIRE.md's words: `user` / `agent`, and `sending` for a message waiting to go.
    static func turn(_ t: GraineChatTurn) -> [String: Any] {
        [
            "id": t.id,
            "role": t.role == .customer ? "user" : "agent",
            "text": t.text,
            "live": t.live,
            "delivery": t.delivery.rawValue,
            "at": millis(t.at),
            "proactive": t.proactive,
            "restored": t.restored,
            "channel": t.channel.rawValue,
            "session": t.session.map { $0 as Any } ?? NSNull(),
        ]
    }

    /// A chat session as `sessionsJSON` and the snapshot carry it: its times in milliseconds since the Unix epoch.
    static func session(_ s: GraineChatSession) -> [String: Any] {
        [
            "id": s.id.map { $0 as Any } ?? NSNull(),
            "startedAt": millis(s.startedAt),
            "endedAt": millis(s.endedAt),
            "channel": s.channel.rawValue,
            "turns": s.turns,
            "current": s.current,
        ]
    }

    /**
     * The chat's word as the facade has always said it — `idle`, `connecting`, `online`,
     * `reconnecting`, `offline` — from the link's state (`GraineChat.linkStatus`): a bridge
     * built before 0.14.5 reads these. The words every SDK uses are `phase`'s.
     */
    static func chatStatus(_ s: GraineChatStatus) -> (word: String, attempt: Int) {
        switch s {
        case .idle: return ("idle", 0)
        case .connecting: return ("connecting", 0)
        case .connected: return ("online", 0)
        case .reconnecting(let attempt): return ("reconnecting", attempt)
        case .failed: return ("offline", 0)
        // Never the link's own; the facade said them as the link was then.
        case .offline: return ("idle", 0)
        case .disconnected: return ("disconnected", 0)
        }
    }

    /// The voice bar's road in the calls' words: `webrtc` or `websocket` (GraineTransport's raw values are the wire's `rtc` / `ws`).
    static func transportWord(_ t: GraineTransport) -> String {
        t == .webrtc ? GraineCallTransport.webrtc.rawValue : GraineCallTransport.websocket.rawValue
    }

    /// The chat's word for a bridge: `disconnected` while Graine's own end of the conversation stands (`GraineChat.disconnected`), else the status's.
    static func chatStatus(_ s: GraineChatStatus, disconnected: Bool) -> (word: String, attempt: Int) {
        disconnected ? ("disconnected", 0) : chatStatus(s)
    }

    /**
     * The design's tokens as the contract spells them — the session's `light`
     * or `dark` set, keys and words exactly as every SDK reads them (Android's
     * `ThemeTokens.toJson()`): for a bridge drawing UI of its own.
     */
    static func theme(_ t: GraineThemeTokens) -> [String: Any] {
        // Whole numbers whole, as Android writes them; the rest in their shortest decimal form — Foundation's
        // writer spells -0.026 with seventeen digits, which its own reader then lands one step off.
        func n(_ d: Double) -> Any {
            if d.isFinite, d.rounded() == d, abs(d) < 1e15 { return Int(d) }
            return NSDecimalNumber(string: "\(d)")
        }
        let c = t.colors
        let f = t.font
        func shadow(_ s: GraineThemeTokens.Shadow?) -> Any {
            guard let s = s else { return NSNull() }
            return ["y": n(s.y), "blur": n(s.blur), "spread": n(s.spread), "opacity": n(s.opacity), "color": s.color] as [String: Any]
        }
        var o: [String: Any] = [
            "v": 1,
            "preset": t.preset,
            "scheme": t.scheme,
            "colors": [
                "background": c.background, "surface": c.surface, "surfaceRaised": c.surfaceRaised, "text": c.text,
                "textMuted": c.textMuted, "border": c.border, "accent": c.accent, "onAccent": c.onAccent,
                "accentSoft": c.accentSoft, "success": c.success, "warning": c.warning, "danger": c.danger,
                "userBubble": c.userBubble, "userBubbleText": c.userBubbleText, "agentBubble": c.agentBubble,
                "agentBubbleText": c.agentBubbleText, "scrim": c.scrim,
            ],
            "font": [
                "body": f.body, "heading": f.heading,
                "scale": ["caption": n(f.scale.caption), "body": n(f.scale.body), "title": n(f.scale.title), "display": n(f.scale.display)],
                "weights": ["body": f.weights.body, "strong": f.weights.strong, "title": f.weights.title],
                "letterSpacing": ["body": n(f.letterSpacing.body), "title": n(f.letterSpacing.title)],
                "lineHeight": ["body": n(f.lineHeight.body), "title": n(f.lineHeight.title)],
            ] as [String: Any],
            "shape": [
                "radius": ["sm": n(t.shape.radius.sm), "md": n(t.shape.radius.md), "lg": n(t.shape.radius.lg), "xl": n(t.shape.radius.xl)],
                "borderWidth": n(t.shape.borderWidth),
                "launcher": t.shape.launcher.rawValue,
            ] as [String: Any],
            "spacing": ["unit": n(t.spacing.unit), "cardPadding": n(t.spacing.cardPadding), "gap": n(t.spacing.gap)],
            "elevation": [
                "card": shadow(t.elevation.card),
                "floating": shadow(t.elevation.floating),
                "hardOffset": t.elevation.hardOffset.map { ["x": n($0.x), "y": n($0.y)] as Any } ?? NSNull(),
            ] as [String: Any],
            "motion": ["durationMs": Int(t.motion.durationMs.rounded()), "easing": t.motion.easing, "bounce": n(t.motion.bounce)] as [String: Any],
            "icons": [
                "style": t.icons.style,
                "stroke": n(t.icons.stroke),
                "launcher": t.icons.launcher.map { ["id": $0.id, "path": $0.path, "stroke": $0.stroke] as Any } ?? NSNull(),
            ] as [String: Any],
            "glass": t.glass.map { ["blur": n($0.blur), "surfaceOpacity": n($0.surfaceOpacity)] as Any } ?? NSNull(),
            "bubbles": t.bubbles.rawValue,
            "chrome": t.chrome.rawValue,
        ]
        // Only what the server sent: a design from before these tokens writes without them, as Android's does.
        if let chat = t.chat {
            var words: [String: Any] = [
                "title": chat.title, "subtitle": chat.subtitle, "avatar": chat.avatar, "placeholder": chat.placeholder,
                "showTimestamps": chat.showTimestamps, "suggestions": chat.suggestions,
                "background": chat.background, "pattern": chat.pattern, "patternColor": chat.patternColor,
                "headerBackground": chat.headerBackground, "headerText": chat.headerText, "headerSubtext": chat.headerSubtext,
                "composerBackground": chat.composerBackground, "composerText": chat.composerText,
                "composerPlaceholder": chat.composerPlaceholder, "composerBorder": chat.composerBorder,
                "size": chat.size.rawValue,
                "showUpcomingCalls": chat.showUpcomingCalls, "upcomingTitle": chat.upcomingTitle,
                "showHistory": chat.showHistory, "newConversation": chat.newConversation,
            ]
            // The chat window v2's pieces (`header`, `bubbles`, … `glass`), always complete: classic from an older server.
            for (key, value) in ChatStyles.json(chat.style, number: n) { words[key] = value }
            o["chat"] = words
        }
        if let call = t.call {
            o["call"] = [
                "background": call.background, "backgroundTo": call.backgroundTo.map { $0 as Any } ?? NSNull(),
                "text": call.text, "textMuted": call.textMuted,
                "avatar": call.avatar, "avatarShape": call.avatarShape, "avatarFill": call.avatarFill, "avatarText": call.avatarText,
                "buttonFill": call.buttonFill, "buttonIcon": call.buttonIcon,
                "buttonActiveFill": call.buttonActiveFill, "buttonActiveIcon": call.buttonActiveIcon,
                "endFill": call.endFill, "endIcon": call.endIcon, "endShape": call.endShape,
                "acceptFill": call.acceptFill, "acceptIcon": call.acceptIcon,
                "declineFill": call.declineFill, "declineIcon": call.declineIcon,
                "callbackFill": call.callbackFill, "callbackIcon": call.callbackIcon,
                "captions": call.captions, "timer": call.timer, "controls": call.controls, "ringtone": call.ringtone,
                "statusText": [
                    "ringing": call.statusText.ringing, "connecting": call.statusText.connecting, "ended": call.statusText.ended,
                    "scheduled": call.statusText.scheduled, "missed": call.statusText.missed,
                    "outgoing": call.statusText.outgoing, "reconnecting": call.statusText.reconnecting,
                ],
            ] as [String: Any]
            // The look (contract/DESIGN.md "Call screen" → "The look"), as the session spelled it.
            var look = callLook(call.look, number: n)
            look.merge([
                "preset": call.preset, "layout": call.layout, "avatarSize": n(call.avatarSize), "rings": call.rings,
                "buttonStyle": call.buttonStyle, "buttonShape": call.buttonShape, "buttonSize": n(call.buttonSize),
                "buttonLabels": call.buttonLabels, "visualizer": call.visualizer, "visualizerSensitivity": n(call.visualizerSensitivity),
                "captionStyle": call.captionStyle, "captionPosition": call.captionPosition,
                "nameSize": n(call.nameSize), "nameWeight": call.nameWeight, "statusSize": n(call.statusSize), "statusWeight": call.statusWeight,
                "states": call.states.mapValues { callLook($0, number: n) as Any },
            ]) { _, new in new }
            o["call"] = (o["call"] as? [String: Any] ?? [:]).merging(look) { old, _ in old }
        }
        return o
    }

    /// One moment's look as a dictionary, the session's spelling.
    static func callLook(_ l: GraineCallLook, number n: (Double) -> Any) -> [String: Any] {
        func action(_ a: GraineCallLook.Action) -> [String: Any] {
            ["fill": a.fill, "fillAlpha": n(a.fillAlpha), "icon": a.icon, "stroke": a.stroke.map { $0 as Any } ?? NSNull(),
             "activeFill": a.activeFill, "activeIcon": a.activeIcon]
        }
        let names = ["answer", "decline", "end", "callback", "mute", "speaker", "chat", "close"]
        return [
            "backdrop": [
                "type": l.backdrop.type, "stops": l.backdrop.stops.map { ["color": $0.color, "at": n($0.at)] as [String: Any] },
                "angle": n(l.backdrop.angle), "motion": l.backdrop.motion, "intensity": n(l.backdrop.intensity), "scrim": n(l.backdrop.scrim),
            ] as [String: Any],
            "ink": l.ink, "text": l.text, "textMuted": l.textMuted, "avatarRingColor": l.avatarRingColor,
            "actions": Dictionary(uniqueKeysWithValues: names.map { ($0, action(l.actions[$0]) as Any) }),
            "visualizerColor": l.visualizerColor, "captionFill": l.captionFill, "captionFillAlpha": n(l.captionFillAlpha),
        ]
    }

    static func callState(_ s: GraineCallState) -> (word: String, endReason: String?) {
        switch s {
        case .idle: return ("idle", nil)
        case .ringing: return ("ringing", nil)
        case .connecting: return ("connecting", nil)
        case .active: return ("active", nil)
        case .ended(let reason): return ("ended", reason.rawValue)
        }
    }

    /**
     * A call's outcome as WIRE.md has it: why (`busy` or `no_answer` for a
     * miss, who ended a call that connected, why one never did), how long a
     * call that connected lasted, whether Graine rang it, the agent it was
     * with by name, when known, and how it connected (`connection`, the
     * report's JSON), when anything of it was known.
     */
    static func outcome(
        _ outcome: GraineCallOutcome, callId: String, busy: Bool, connectedSeconds: Double?, hosted: Bool, agent: String? = nil,
        connection: GraineCallConnection? = nil, cause: String? = nil
    ) -> [String: Any] {
        var o: [String: Any] = ["callId": callId, "outcome": outcome.wire, "hosted": hosted]
        if let agent = agent { o["agent"] = agent }
        if let connection = connection { o["connection"] = connection.json }
        // Who or what ended it (GraineCallEndCause), on the outcome that ends it.
        if let cause = cause, outcome.endReason != nil || outcome.error != nil { o["cause"] = cause }
        switch outcome {
        case .missed: o["reason"] = busy ? "busy" : "no_answer"
        case .ended(let reason):
            o["reason"] = reason.rawValue
            if let s = connectedSeconds { o["durationSeconds"] = Int(max(0, s).rounded()) }
        case .failed(let why): o["reason"] = String((why.isEmpty ? "failed" : why).prefix(200))
        case .answered, .declined: break
        }
        return o
    }

    static func actionResult(status: String, message: String, data: [String: Any]) -> GraineActionResult {
        GraineActionResult(status: GraineActionResult.Status(rawValue: status.lowercased()) ?? .error, message: message, data: data)
    }

    static func int(_ v: Any?) -> Int? {
        guard let raw = JSON.unwrap(v), let n = JSON.number(raw), n.doubleValue.isFinite else { return nil }
        return n.intValue
    }
}

/// Blocks and weakly held listeners, told on the main thread. Main thread only.
final class ObjCObservers<Listener: AnyObject> {
    private var blocks: [UUID: () -> Void] = [:]
    private var listeners: [WeakBox] = []

    private final class WeakBox {
        weak var value: Listener?
        init(_ value: Listener) { self.value = value }
    }

    func add(_ block: @escaping () -> Void) -> GraineObjCRegistration {
        let id = UUID()
        blocks[id] = block
        return GraineObjCRegistration { [weak self] in self?.onMain { self?.blocks.removeValue(forKey: id) } }
    }

    func add(listener: Listener) {
        listeners.removeAll { $0.value == nil || $0.value === listener }
        listeners.append(WeakBox(listener))
    }

    func remove(listener: Listener) {
        listeners.removeAll { $0.value == nil || $0.value === listener }
    }

    /// Every block, then every listener still alive.
    func notify(_ tell: (Listener) -> Void) {
        for block in Array(blocks.values) { block() }
        for box in listeners { if let l = box.value { tell(l) } }
    }

    var isEmpty: Bool { blocks.isEmpty && listeners.allSatisfy { $0.value == nil } }

    private func onMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread { block() } else { DispatchQueue.main.async(execute: block) }
    }
}

// MARK: - Small value types

/// What `register…` and `observe…` return: `unregister` stops it. Idempotent.
@objc(GraineObjCRegistration)
public final class GraineObjCRegistration: NSObject {
    private var stop: (() -> Void)?

    init(_ stop: @escaping () -> Void) {
        self.stop = stop
    }

    @objc(unregister)
    public func unregister() {
        let s = stop
        stop = nil
        s?()
    }
}

/// What an action handler answers. The agent speaks about exactly this, so tell the truth.
@objc(GraineObjCActionResult)
public final class GraineObjCActionResult: NSObject {
    /// `ok`, `refused` or `error`.
    @objc public let status: String
    @objc public let message: String
    @objc public let data: [String: Any]

    init(status: String, message: String, data: [String: Any]) {
        self.status = status
        self.message = message
        self.data = data
    }

    /// It happened.
    @objc(ok:)
    public static func ok(_ message: String) -> GraineObjCActionResult { GraineObjCActionResult(status: "ok", message: message, data: [:]) }

    /// It happened, with a structured result the agent can reason about.
    @objc(ok:data:)
    public static func ok(_ message: String, data: [String: Any]) -> GraineObjCActionResult { GraineObjCActionResult(status: "ok", message: message, data: data) }

    /// It will not happen, and why.
    @objc(refused:)
    public static func refused(_ message: String) -> GraineObjCActionResult { GraineObjCActionResult(status: "refused", message: message, data: [:]) }

    /// It was tried and failed.
    @objc(error:)
    public static func error(_ message: String) -> GraineObjCActionResult { GraineObjCActionResult(status: "error", message: message, data: [:]) }

    var result: GraineActionResult { ObjCBridge.actionResult(status: status, message: message, data: data) }
}

/// One thing the agent remembers about the signed-in user (already redacted).
@objc(GraineObjCMemory)
public final class GraineObjCMemory: NSObject {
    @objc public let identifier: String
    @objc public let text: String
    @objc public let createdAt: Date?
    @objc public let updatedAt: Date?

    init(_ m: GraineMemory) {
        identifier = m.id
        text = m.text
        createdAt = m.createdAt
        updatedAt = m.updatedAt
    }
}

/// A call booked to ring this user (or this install) later.
@objc(GraineObjCScheduledCall)
public final class GraineObjCScheduledCall: NSObject {
    @objc public let identifier: String
    /// When it rings; nil only when the server's time could not be read.
    @objc public let at: Date?
    /// `scheduled`, `ringing`, `answered`, `completed`, `declined`, `missed`, `failed`, `cancelled`, `expired`, `no_device` — or a newer word.
    @objc public let status: String
    /// `agent`, `sdk` (booked from the app), `dashboard`, `api`; nil when the server does not say.
    @objc public let source: String?
    @objc public let reason: String?
    /// Still to come: scheduled, or ringing right now.
    @objc public let isUpcoming: Bool
    /// It can still be called off.
    @objc public let canCancel: Bool

    init(_ c: GraineScheduledCall) {
        identifier = c.id
        at = c.at
        status = c.status.wire
        source = c.source?.wire
        reason = c.reason
        isUpcoming = c.isUpcoming
        canCancel = c.canCancel
    }
}

/// What the dashboard says about the agent.
@objc(GraineObjCSession)
public final class GraineObjCSession: NSObject {
    @objc public let agentId: String
    /// Whether the agent remembers its users; nil when the server does not say.
    @objc public let memoryEnabled: NSNumber?
    /// The trait that names the user: `user_id` unless the dashboard chose another.
    @objc public let identityField: String
    @objc public let devicesPerUser: Int
    /// Users may book calls from the app.
    @objc public let usersCanBook: Bool
    /// Graine rings this workspace's users itself.
    @objc public let hostedRinging: Bool
    /// The name the agent's calls ring with, when the dashboard set one.
    @objc public let callName: String?
    /// The session as the facade's JSON (`sessionJSON`).
    @objc public let json: String

    init(_ s: GraineSessionConfig) {
        agentId = s.agentId
        memoryEnabled = s.memoryEnabled.map { NSNumber(value: $0) }
        identityField = s.identitySettings.field
        devicesPerUser = s.identitySettings.devicesPerUser
        usersCanBook = s.calls?.usersCanBook ?? false
        hostedRinging = s.calls?.hosted ?? false
        callName = s.calls?.callName
        json = ObjCBridge.text(ObjCBridge.session(s))
    }
}

/**
 * Everything the SDK reports that is not a state, for an Objective-C app:
 * `name` and its `payload` (`json` is the same payload as JSON text). Names:
 * `sessionReady`, `caption`, `voiceEnded`, `widget`, `widgetPending`,
 * `chatMessage`, `actionRequested`, `actionCompleted`, `friction`,
 * `micDenied`, `theme` (the design's tokens, as `themeJSON` has them), `error`.
 * Main thread. Held weakly.
 */
@objc(GraineObjCListener)
public protocol GraineObjCListener: AnyObject {
    @objc(graineEvent:payload:json:)
    func graineEvent(_ name: String, payload: [String: Any], json: String)
}

// MARK: - The facade

@objc(GraineObjC)
public final class GraineObjC: NSObject {
    let graine: GraineInApp
    private let events = ObjCObservers<GraineObjCListener>()
    private var eventBlocks: [UUID: (String, String) -> Void] = [:]
    private lazy var relay = ObjCEventRelay(self)
    /// The `verification` event's subscription, for the facade's life.
    private var verificationWatch: AnyCancellable?

    /// The chat.
    @objc public private(set) lazy var chat = GraineObjCChat(graine: graine)
    /// Native calls (CallKit and VoIP pushes).
    @objc public private(set) lazy var calls = GraineObjCCalls(graine: graine)
    /// The voice bar's call.
    @objc public private(set) lazy var voice = GraineObjCVoice(graine: graine)

    init(graine: GraineInApp) {
        self.graine = graine
        super.init()
        graine.addListener(relay)
        // Every change of what Graine made of the app and the user, as the `verification` event.
        verificationWatch = graine.$verification.dropFirst().removeDuplicates().sink { [weak self] next in
            self?.onMain { self?.emit("verification", ObjCBridge.verification(next)) }
        }
    }

    private static let lock = NSLock()
    /// One facade per agent, made the first time it is asked for. Agents live as long as the app.
    private static var facades: [ObjectIdentifier: GraineObjC] = [:]

    /// The error domain of every NSError the facade hands out.
    @objc(errorDomain)
    public static var errorDomain: String { ObjCBridge.errorDomain }

    /// Start the default agent — `GraineInApp.configure`. Call once, at launch; a second call returns the first.
    @objc(configureWithBaseUrl:publishableKey:)
    public static func configure(baseUrl: String, publishableKey: String) -> GraineObjC {
        configure(GraineConfig(baseUrl: baseUrl, publishableKey: publishableKey))
    }

    /// Start the SDK with build-time prompt variables.
    @objc(configureWithBaseUrl:publishableKey:variables:)
    public static func configure(baseUrl: String, publishableKey: String, variables: [String: Any]?) -> GraineObjC {
        configure(GraineConfig(baseUrl: baseUrl, publishableKey: publishableKey, variables: variables ?? [:]))
    }

    /**
     * Start the SDK with every option, for a bridge: `transport` is `ws`,
     * `rtc` or nil (the dashboard decides); `variablesJSON` a JSON object.
     */
    @objc(configureWithBaseUrl:publishableKey:appVersion:debug:endOnBackground:captureTaps:transport:variablesJSON:)
    public static func configure(
        baseUrl: String, publishableKey: String, appVersion: String?, debug: Bool, endOnBackground: Bool,
        captureTaps: Bool, transport: String?, variablesJSON: String?
    ) -> GraineObjC {
        configure(config(
            baseUrl: baseUrl, publishableKey: publishableKey, appVersion: appVersion, debug: debug,
            endOnBackground: endOnBackground, captureTaps: captureTaps, transport: transport, variablesJSON: variablesJSON
        ))
    }

    /**
     * Start an agent by name, with every option, for a bridge — its own key,
     * its own chat, actions and requests (`GraineInApp.configure(_:name:)`).
     * An empty name is the default agent. A second call for a name already
     * configured returns that agent unchanged. Never nil.
     */
    @objc(configureWithBaseUrl:publishableKey:appVersion:debug:endOnBackground:captureTaps:transport:variablesJSON:name:)
    public static func configure(
        baseUrl: String, publishableKey: String, appVersion: String?, debug: Bool, endOnBackground: Bool,
        captureTaps: Bool, transport: String?, variablesJSON: String?, name: String
    ) -> GraineObjC? {
        configure(config(
            baseUrl: baseUrl, publishableKey: publishableKey, appVersion: appVersion, debug: debug,
            endOnBackground: endOnBackground, captureTaps: captureTaps, transport: transport, variablesJSON: variablesJSON
        ), name: name)
    }

    /**
     * `configure…name:` with the chat window's size, for a bridge: `compact`,
     * `large` or `full` (nil, or any other word, follows the dashboard's
     * Window size). A second call for a name already configured returns that
     * agent unchanged. Never nil.
     */
    @objc(configureWithBaseUrl:publishableKey:appVersion:debug:endOnBackground:captureTaps:transport:variablesJSON:name:chatSize:)
    public static func configure(
        baseUrl: String, publishableKey: String, appVersion: String?, debug: Bool, endOnBackground: Bool,
        captureTaps: Bool, transport: String?, variablesJSON: String?, name: String, chatSize: String?
    ) -> GraineObjC? {
        configure(config(
            baseUrl: baseUrl, publishableKey: publishableKey, appVersion: appVersion, debug: debug,
            endOnBackground: endOnBackground, captureTaps: captureTaps, transport: transport, variablesJSON: variablesJSON,
            chatSize: chatSize
        ), name: name)
    }

    /**
     * `configure…name:chatSize:` with how long the chat stays connected once
     * no screen shows it, in seconds (`GraineConfig.chatCloseDelaySeconds`):
     * 15 by default, 0 closes it as the last screen leaves, at most 300 — a
     * value outside 0…300 is clamped. A second call for a name already
     * configured returns that agent unchanged. Never nil.
     */
    @objc(configureWithBaseUrl:publishableKey:appVersion:debug:endOnBackground:captureTaps:transport:variablesJSON:name:chatSize:chatCloseDelaySeconds:)
    public static func configure(
        baseUrl: String, publishableKey: String, appVersion: String?, debug: Bool, endOnBackground: Bool,
        captureTaps: Bool, transport: String?, variablesJSON: String?, name: String, chatSize: String?, chatCloseDelaySeconds: Int
    ) -> GraineObjC? {
        configure(config(
            baseUrl: baseUrl, publishableKey: publishableKey, appVersion: appVersion, debug: debug,
            endOnBackground: endOnBackground, captureTaps: captureTaps, transport: transport, variablesJSON: variablesJSON,
            chatSize: chatSize, chatCloseDelaySeconds: chatCloseDelaySeconds
        ), name: name)
    }

    /**
     * `configure…name:chatSize:chatCloseDelaySeconds:` with server tokens
     * (`GraineConfig.tokenProvider`), for a bridge: `tokenProvider` fetches a
     * fresh token from the app's server — which mints it with
     * `POST /v2/client-tokens` and its secret API key for the signed-in user —
     * and hands it to `done` once, from any thread, or nil when none can be had
     * right now. Called on a background thread and never given anything; no
     * answer within 15 seconds counts as nil, and a later answer is ignored.
     * The SDK asks at start, shortly before the token expires, when a call
     * rings and when Graine refuses a token; every request to Graine carries
     * the newest one. Nil: no server tokens, as the other selectors. A second
     * call for a name already configured returns that agent unchanged. Never
     * nil. New in 0.14.4.
     */
    @objc(configureWithBaseUrl:publishableKey:appVersion:debug:endOnBackground:captureTaps:transport:variablesJSON:name:chatSize:chatCloseDelaySeconds:tokenProvider:)
    public static func configure(
        baseUrl: String, publishableKey: String, appVersion: String?, debug: Bool, endOnBackground: Bool,
        captureTaps: Bool, transport: String?, variablesJSON: String?, name: String, chatSize: String?, chatCloseDelaySeconds: Int,
        tokenProvider: ((@escaping (String?) -> Void) -> Void)?
    ) -> GraineObjC? {
        configure(config(
            baseUrl: baseUrl, publishableKey: publishableKey, appVersion: appVersion, debug: debug,
            endOnBackground: endOnBackground, captureTaps: captureTaps, transport: transport, variablesJSON: variablesJSON,
            chatSize: chatSize, chatCloseDelaySeconds: chatCloseDelaySeconds, tokenProvider: tokenProvider
        ), name: name)
    }

    /**
     * The same, saying whether the page guide may work in this build: `false`
     * keeps it off whatever the dashboard says (nothing is offered, sent or
     * drawn); `true` is what every other selector does. Never nil. New in 0.16.0.
     */
    @objc(configureWithBaseUrl:publishableKey:appVersion:debug:endOnBackground:captureTaps:transport:variablesJSON:name:chatSize:chatCloseDelaySeconds:tokenProvider:pageGuide:)
    public static func configure(
        baseUrl: String, publishableKey: String, appVersion: String?, debug: Bool, endOnBackground: Bool,
        captureTaps: Bool, transport: String?, variablesJSON: String?, name: String, chatSize: String?, chatCloseDelaySeconds: Int,
        tokenProvider: ((@escaping (String?) -> Void) -> Void)?, pageGuide: Bool
    ) -> GraineObjC? {
        configure(config(
            baseUrl: baseUrl, publishableKey: publishableKey, appVersion: appVersion, debug: debug,
            endOnBackground: endOnBackground, captureTaps: captureTaps, transport: transport, variablesJSON: variablesJSON,
            chatSize: chatSize, chatCloseDelaySeconds: chatCloseDelaySeconds, tokenProvider: tokenProvider, pageGuide: pageGuide
        ), name: name)
    }

    static func configure(_ config: GraineConfig, name: String = GraineAgentRegistry.defaultName) -> GraineObjC {
        facade(for: GraineInApp.configure(config, name: agentName(name)))
    }

    static func config(
        baseUrl: String, publishableKey: String, appVersion: String?, debug: Bool, endOnBackground: Bool,
        captureTaps: Bool, transport: String?, variablesJSON: String?, chatSize: String? = nil,
        chatCloseDelaySeconds: Int = ChatWire.closeDelaySeconds, tokenProvider: ((@escaping (String?) -> Void) -> Void)? = nil,
        pageGuide: Bool = true
    ) -> GraineConfig {
        var made = GraineConfig(
            baseUrl: baseUrl,
            publishableKey: publishableKey,
            variables: ObjCBridge.object(variablesJSON) ?? [:],
            transport: transport.flatMap { GraineTransport(rawValue: $0) },
            appVersion: appVersion,
            endOnBackground: endOnBackground,
            debug: debug,
            captureTaps: captureTaps,
            chatSize: chatSize.flatMap { GraineChatSize(rawValue: $0) },
            chatCloseDelaySeconds: chatCloseDelaySeconds
        )
        // The block answers through `done`, straight to the token manager: the first answer counts, a late one is ignored.
        made.tokenFetch = ObjCBridge.tokenFetch(tokenProvider)
        made.pageGuide = pageGuide
        return made
    }

    /// The facade over the agent configured under `name` (here or from Swift), or nil.
    @objc(named:)
    public static func named(_ name: String) -> GraineObjC? {
        GraineInApp.named(agentName(name)).map { facade(for: $0) }
    }

    /// A name as agents are kept: trimmed; empty is the default.
    static func agentName(_ name: String) -> String {
        GraineAgentRegistry.normalise(name)
    }

    /// The facade over the default agent (else the first configured); nil before any is configured (from here, or from Swift).
    @objc(current)
    public static var current: GraineObjC? {
        GraineInApp.current.map { facade(for: $0) }
    }

    /// The name this agent was configured under: `default` for the default agent.
    @objc public var name: String { graine.name }

    static func facade(for graine: GraineInApp) -> GraineObjC {
        lock.lock()
        defer { lock.unlock() }
        let key = ObjectIdentifier(graine)
        if let existing = facades[key] { return existing }
        let made = GraineObjC(graine: graine)
        facades[key] = made
        return made
    }

    // MARK: Who, and memory

    /// This install's id, kept in the Keychain. The agent never sees it.
    /// This iOS SDK's version. A bridge asks it to tell which SDK the app really linked: Kotlin and Xcode resolve
    /// theirs separately, and nothing else would notice them drifting apart. New in 0.14.10, so an older SDK has
    /// no such selector, which says as much.
    @objc public var sdkVersion: String { GraineVersion.name }
    @objc public var installId: String { graine.installId }

    /// The current user's memory choice (true until they turn it off).
    @objc public var memoryChoice: Bool { graine.memoryChoice }

    /// Who is signed in; nil signs out. Keeps the user's memory choice.
    @objc(identify:)
    public func identify(_ traits: [String: Any]?) {
        graine.identify(traits.map { $0.mapValues { Optional($0) } })
    }

    /// Who is signed in, and whether their conversations are remembered.
    @objc(identify:memory:)
    public func identify(_ traits: [String: Any]?, memory: Bool) {
        graine.identify(traits.map { $0.mapValues { Optional($0) } }, memory: memory)
    }

    /// `identify:` for a bridge: the traits as a JSON object; nil or `null` signs out.
    @objc(identifyJSON:)
    public func identifyJSON(_ traitsJSON: String?) {
        identify(ObjCBridge.object(traitsJSON))
    }

    @objc(identifyJSON:memory:)
    public func identifyJSON(_ traitsJSON: String?, memory: Bool) {
        identify(ObjCBridge.object(traitsJSON), memory: memory)
    }

    @objc(setMemory:)
    public func setMemory(_ enabled: Bool) {
        graine.setMemory(enabled)
    }

    // MARK: Your app and your users

    /**
     * Who is signed in, with the identity token that proves it to an agent
     * that verifies users (`GraineInApp.identify(_:memory:identityToken:)`):
     * the HMAC your server computes, or your sign-in's ID token. Held in
     * memory only, sent only with that identity. nil traits sign out.
     */
    @objc(identify:identityToken:)
    public func identify(_ traits: [String: Any]?, identityToken: String?) {
        graine.identify(traits.map { $0.mapValues { Optional($0) } }, identityToken: identityToken)
    }

    @objc(identify:memory:identityToken:)
    public func identify(_ traits: [String: Any]?, memory: Bool, identityToken: String?) {
        graine.identify(traits.map { $0.mapValues { Optional($0) } }, memory: memory, identityToken: identityToken)
    }

    /// `identify:identityToken:` for a bridge: the traits as a JSON object; nil or `null` signs out.
    @objc(identifyJSON:identityToken:)
    public func identifyJSON(_ traitsJSON: String?, identityToken: String?) {
        identify(ObjCBridge.object(traitsJSON), identityToken: identityToken)
    }

    @objc(identifyJSON:memory:identityToken:)
    public func identifyJSON(_ traitsJSON: String?, memory: Bool, identityToken: String?) {
        identify(ObjCBridge.object(traitsJSON), memory: memory, identityToken: identityToken)
    }

    /// Replace the identity token for the identity that is signed in (`GraineInApp.setIdentityToken`); nil clears it.
    @objc(setIdentityToken:)
    public func setIdentityToken(_ token: String?) {
        graine.setIdentityToken(token)
    }

    /**
     * The identity-token refresher for a bridge (`GraineInApp.identityTokenRefresher`):
     * the block is handed a completion to call once — from any thread — with a
     * fresh token, or nil to keep the one held. Asked at most once every 30
     * seconds for the same customer and never twice at once. While no token is
     * held, an agent that verifies users has it asked before a conversation or
     * a request for the customer, which waits up to 10 seconds for the
     * completion. nil removes it.
     */
    @objc(setIdentityTokenRefresher:)
    public func setIdentityTokenRefresher(_ refresher: ((@escaping (String?) -> Void) -> Void)?) {
        guard let refresher = refresher else {
            graine.identityTokenRefresher = nil
            return
        }
        graine.identityTokenRefresher = {
            await withCheckedContinuation { continuation in
                let once = Once<String?> { continuation.resume(returning: $0) }
                DispatchQueue.main.async { refresher { once.call($0) } }
            }
        }
    }

    /// Whether a refresher is set.
    @objc public var hasIdentityTokenRefresher: Bool { graine.identityTokenRefresher != nil }

    /**
     * Prove this app now (`GraineInApp.prepareAppVerification`). The block
     * hears the verdict on the main thread: `off`, `verified`, `testBuild`,
     * `debugToken` or `unverified`.
     */
    @objc(prepareAppVerificationWithCompletion:)
    public func prepareAppVerification(completion: @escaping (String) -> Void) {
        Task { [graine] in
            let verdict = await graine.prepareAppVerification()
            await MainActor.run { completion(verdict.rawValue) }
        }
    }

    /// What Graine made of this app (`GraineInApp.verification.app`): `off`, `checking`, `verified`, `testBuild`, `debugToken`, `unverified`.
    @objc public var verificationApp: String { objcOnMainSync { self.graine.verification.app.rawValue } }

    /// Why the app is `unverified`, as the server said it; nil otherwise.
    @objc public var verificationAppReason: String? { objcOnMainSync { self.graine.verification.appReason } }

    /// What Graine made of the identity (`GraineInApp.verification.user`): `off`, `verified`, `testUser`, `unverified`, `invalid`.
    @objc public var verificationUser: String { objcOnMainSync { self.graine.verification.user.rawValue } }

    /// Why the identity is `unverified` or `invalid`, as the server said it (`missing`, `expired`, `signature`…); nil otherwise.
    @objc public var verificationUserReason: String? { objcOnMainSync { self.graine.verification.userReason } }

    /// The verification as JSON `{app, appReason, user, userReason}`, for a bridge.
    @objc public var verificationJSON: String { objcOnMainSync { ObjCBridge.text(ObjCBridge.verification(self.graine.verification)) } }

    /// For a bridge: `observer` hears the verification's JSON on the main thread after every change, until the registration is stopped.
    @objc(observeVerification:)
    public func observeVerification(_ observer: @escaping (String) -> Void) -> GraineObjCRegistration {
        let watching = graine.$verification.dropFirst().removeDuplicates().sink { next in
            let json = ObjCBridge.text(ObjCBridge.verification(next))
            DispatchQueue.main.async { observer(json) }
        }
        return GraineObjCRegistration { watching.cancel() }
    }

    /**
     * Development mode (`GraineInApp.debugTokenMode`): `automatic` (a debug
     * build sends its debug token instead of proving itself; a release build
     * never), `always` (a release build too), `never` (a debug build proves
     * itself like a release one). A word it does not know is ignored.
     */
    @objc public var debugTokenMode: String {
        get { graine.debugTokenMode.rawValue }
        set {
            guard let mode = GraineDebugTokenMode(rawValue: newValue.trimmingCharacters(in: .whitespaces).lowercased()) else { return }
            graine.debugTokenMode = mode
        }
    }

    /// This install's debug token while development mode is on, else nil (`GraineInApp.debugToken`).
    @objc public var debugToken: String? { graine.debugToken }

    /**
     * Forget everything the agent remembers about the signed-in user. The
     * block hears how many memories were deleted, or the error
     * (`identity_required`, `device_limit`…).
     */
    @objc(forgetMemoryWithCompletion:)
    public func forgetMemory(completion: @escaping (Int, NSError?) -> Void) {
        Task { [graine] in
            do {
                let deleted = try await graine.forgetMemory()
                await MainActor.run { completion(deleted, nil) }
            } catch {
                await MainActor.run { completion(0, ObjCBridge.nsError(error)) }
            }
        }
    }

    /// What the agent remembers about the signed-in user, newest first.
    @objc(memoriesWithCompletion:)
    public func memories(completion: @escaping ([GraineObjCMemory]?, NSError?) -> Void) {
        Task { [graine] in
            do {
                let list = try await graine.memories()
                await MainActor.run { completion(list.map { GraineObjCMemory($0) }, nil) }
            } catch {
                await MainActor.run { completion(nil, ObjCBridge.nsError(error)) }
            }
        }
    }

    /// `memoriesWithCompletion:` for a bridge: a JSON array of `{id, text, createdAt, updatedAt}` (epoch ms).
    @objc(memoriesJSONWithCompletion:)
    public func memoriesJSON(completion: @escaping (String?, NSError?) -> Void) {
        Task { [graine] in
            do {
                let list = try await graine.memories()
                await MainActor.run { completion(ObjCBridge.text(list.map { ObjCBridge.memory($0) }), nil) }
            } catch {
                await MainActor.run { completion(nil, ObjCBridge.nsError(error)) }
            }
        }
    }

    /// Prompt variables from the app's data. Merged; NSNull under a key removes it; nil clears all.
    @objc(setVariables:)
    public func setVariables(_ values: [String: Any]?) {
        graine.setVariables(values.map { $0.mapValues { $0 is NSNull ? nil : Optional($0) } })
    }

    @objc(setVariablesJSON:)
    public func setVariablesJSON(_ json: String?) {
        setVariables(ObjCBridge.object(json))
    }

    /** Every variable the agent will receive, merged in precedence order (`GraineInApp.currentVariables()`). */
    @objc public var currentVariables: [String: String] { graine.currentVariables() }

    /// `currentVariables` as a JSON object, for a bridge.
    @objc public var currentVariablesJSON: String { ObjCBridge.text(graine.currentVariables()) }

    // MARK: The screen

    /// What the user is looking at: `screen`, `title`, `journey`, `fields`, `error`, `data`, `availableActions`. Nil: nothing.
    @objc(setScreen:)
    public func setScreen(_ screen: [String: Any]?) {
        graine.setScreen(ObjCBridge.screen(screen))
    }

    @objc(setScreenJSON:)
    public func setScreenJSON(_ json: String?) {
        setScreen(ObjCBridge.object(json))
    }

    /// One field changed: `name`, `label`, `value`, `status`, `error`, `optional`.
    @objc(updateField:)
    public func updateField(_ field: [String: Any]) {
        if let f = ObjCBridge.field(field) { graine.updateField(f) }
    }

    @objc(updateFieldJSON:)
    public func updateFieldJSON(_ json: String) {
        updateField(ObjCBridge.object(json) ?? [:])
    }

    @objc(removeField:)
    public func removeField(_ name: String) {
        graine.removeField(name)
    }

    /// The user left a screen; with an id, only if it is still the one described.
    @objc(clearScreen:)
    public func clearScreen(_ screenId: String?) {
        graine.clearScreen(screenId)
    }

    /// A product event that informs without interrupting.
    @objc(track:data:)
    public func track(_ name: String, data: [String: Any]?) {
        graine.track(name, data: data ?? [:])
    }

    /// `track:data:` for a bridge: the data as a JSON object.
    @objc(trackEvent:dataJSON:)
    public func trackEvent(_ name: String, dataJSON: String?) {
        graine.track(name, data: ObjCBridge.object(dataJSON) ?? [:])
    }

    /// Something worth speaking up about: the agent may speak first, on the live chat or call (`GraineInApp.reportEvent`).
    @objc(reportEvent:detail:data:)
    public func reportEvent(_ name: String, detail: String?, data: [String: Any]?) {
        graine.reportEvent(name, detail: detail, data: data ?? [:])
    }

    /// `reportEvent:detail:data:` for a bridge: the data as a JSON object.
    @objc(reportEvent:detail:dataJSON:)
    public func reportEvent(_ name: String, detail: String?, dataJSON: String?) {
        graine.reportEvent(name, detail: detail, data: ObjCBridge.object(dataJSON) ?? [:])
    }

    @objc(tap:)
    public func tap(_ name: String) {
        graine.tap(name)
    }

    @objc(noteInteraction)
    public func noteInteraction() {
        graine.noteInteraction()
    }

    // MARK: What the agent may do

    /**
     * Something the agent can do in the app. The handler runs on the main
     * thread with the arguments, and calls `answer` once, from any thread,
     * within six seconds.
     */
    @objc(registerAction:handler:)
    public func registerAction(
        _ name: String,
        handler: @escaping ([String: Any], @escaping (GraineObjCActionResult) -> Void) -> Void
    ) -> GraineObjCRegistration {
        let unregister = graine.registerAction(name, deferred: { args, done in
            handler(args) { done($0.result) }
        })
        return GraineObjCRegistration(unregister)
    }

    /**
     * `registerAction:handler:` for a bridge: the arguments arrive as a JSON
     * object; `answer` takes the status (`ok`, `refused`, `error`), the message
     * and the structured result as a JSON object (or nil).
     */
    @objc(registerJSONAction:handler:)
    public func registerJSONAction(
        _ name: String,
        handler: @escaping (String, @escaping (String, String, String?) -> Void) -> Void
    ) -> GraineObjCRegistration {
        let unregister = graine.registerAction(name, deferred: { args, done in
            handler(ObjCBridge.text(args)) { status, message, dataJSON in
                done(ObjCBridge.actionResult(status: status, message: message, data: ObjCBridge.object(dataJSON) ?? [:]))
            }
        })
        return GraineObjCRegistration(unregister)
    }

    // MARK: Calls the agent will make

    /// Book a call for `at`; the block hears the booked call or the refusal (`scheduling_off`, `too_soon`, `outside_window`…).
    @objc(scheduleCallAt:reason:completion:)
    public func scheduleCall(at: Date, reason: String?, completion: @escaping (GraineObjCScheduledCall?, NSError?) -> Void) {
        Task { [graine] in
            do {
                let call = try await graine.scheduleCall(at: at, reason: reason)
                await MainActor.run { completion(GraineObjCScheduledCall(call), nil) }
            } catch {
                await MainActor.run { completion(nil, ObjCBridge.nsError(error)) }
            }
        }
    }

    /// `scheduleCallAt:reason:completion:` for a bridge: the call as JSON `{id, at, status, source, reason}`.
    @objc(scheduleCallJSONAt:reason:completion:)
    public func scheduleCallJSON(at: Date, reason: String?, completion: @escaping (String?, NSError?) -> Void) {
        Task { [graine] in
            do {
                let call = try await graine.scheduleCall(at: at, reason: reason)
                await MainActor.run { completion(ObjCBridge.text(ObjCBridge.scheduledCall(call)), nil) }
            } catch {
                await MainActor.run { completion(nil, ObjCBridge.nsError(error)) }
            }
        }
    }

    /// The calls still to come, soonest first.
    @objc(scheduledCallsWithCompletion:)
    public func scheduledCalls(completion: @escaping ([GraineObjCScheduledCall]?, NSError?) -> Void) {
        Task { [graine] in
            do {
                let list = try await graine.scheduledCalls()
                await MainActor.run { completion(list.map { GraineObjCScheduledCall($0) }, nil) }
            } catch {
                await MainActor.run { completion(nil, ObjCBridge.nsError(error)) }
            }
        }
    }

    @objc(scheduledCallsJSONWithCompletion:)
    public func scheduledCallsJSON(completion: @escaping (String?, NSError?) -> Void) {
        Task { [graine] in
            do {
                let list = try await graine.scheduledCalls()
                await MainActor.run { completion(ObjCBridge.text(list.map { ObjCBridge.scheduledCall($0) }), nil) }
            } catch {
                await MainActor.run { completion(nil, ObjCBridge.nsError(error)) }
            }
        }
    }

    /// Call one off. The block hears the call's status afterwards (`cancelled`), or the error (`not_found`…).
    @objc(cancelScheduledCall:completion:)
    public func cancelScheduledCall(_ callId: String, completion: @escaping (String?, NSError?) -> Void) {
        Task { [graine] in
            do {
                let status = try await graine.cancelScheduledCall(id: callId)
                await MainActor.run { completion(status.wire, nil) }
            } catch {
                await MainActor.run { completion(nil, ObjCBridge.nsError(error)) }
            }
        }
    }

    /**
     * Start one of your outreach workflows for the signed-in user (0.14.4) —
     * `GraineInApp.startWorkflow`, for Objective-C and a bridge: `dataJSON`
     * is a JSON object of the workflow's fields (nil for none), and the block
     * hears the run as JSON `{runId, workflowId, alreadyRunning}`, or the
     * error (`not_allowed`, `identity_required`, `not_verified`,
     * `rate_limited`, `unavailable`, `invalid_request`, `network`).
     */
    @objc(startWorkflowJSON:dataJSON:idempotencyKey:completion:)
    public func startWorkflowJSON(_ workflow: String, dataJSON: String?, idempotencyKey: String?, completion: @escaping (String?, NSError?) -> Void) {
        Task { [graine] in
            do {
                let run = try await graine.startWorkflow(workflow, data: ObjCBridge.object(dataJSON) ?? [:], idempotencyKey: idempotencyKey)
                await MainActor.run { completion(ObjCBridge.text(ObjCBridge.workflowRun(run)), nil) }
            } catch {
                await MainActor.run { completion(nil, ObjCBridge.nsError(error)) }
            }
        }
    }

    /**
     * Whether this agent can be booked from the app now: Graine rings this
     * iPhone, the agent lets customers book, and the customer is identified.
     * `presentBookingWithReason:completion:` shows the SDK's booking sheet.
     */
    @objc public var bookingAvailable: Bool { graine.bookingAvailable }

    /**
     * Why this agent cannot be booked now (`GraineInApp.bookingUnavailableReason`):
     * `not_loaded`, `rings_not_set_up`, `scheduling_off` or `not_identified`;
     * nil while `bookingAvailable` is YES.
     */
    @objc public var bookingUnavailableReason: String? { graine.bookingUnavailableReason }

    /**
     * The times the SDK's booking sheet would offer on `isoDay` — `YYYY-MM-DD`,
     * a day in the device's time zone (a full ISO-8601 time names its day) — as
     * a JSON array of ISO-8601 times with the device's offset
     * (`GraineInApp.bookingSlots`): every 5 minutes from the earliest the rules
     * allow to the latest, only inside the agent's calling window when it has
     * one. `[]` for a day the sheet does not offer, or a day that cannot be read.
     */
    @objc(bookingSlotsJSONForDay:)
    public func bookingSlotsJSON(forDay isoDay: String) -> String {
        guard let day = ObjCBridge.day(isoDay) else { return "[]" }
        return ObjCBridge.text(graine.bookingSlots(day: day).map { Scheduling.isoTime($0) })
    }

    // MARK: Components the agent draws

    /**
     * The component the agent drew that nobody has answered or closed, as JSON
     * `{id, kind, data, fallbackText, preset}` (`GraineInApp.components.current`);
     * nil when there is none. Answer it with the chat's
     * `answerWidgetWithId:dataJSON:summary:`, close it with `dismissWidgetWithId:`.
     */
    @objc public var componentJSON: String? {
        objcOnMainSync {
            self.graine.components.current.map { w in
                ObjCBridge.text(["id": w.id, "kind": w.kind, "data": w.data, "fallbackText": w.fallbackText, "preset": w.preset.rawValue] as [String: Any])
            }
        }
    }

    /// The agent asked for a component and its content is loading (`GraineInApp.components.pending`): draw a loader.
    @objc public var componentPending: Bool { objcOnMainSync { self.graine.components.pending } }

    /// The kind of the component on its way while `componentPending` ("" when the agent did not say).
    @objc public var componentPendingKind: String { objcOnMainSync { self.graine.components.pendingKind } }

    /// For a bridge: `observer` runs on the main thread after every change to the component or its loading, until the registration is stopped.
    @objc(observeComponent:)
    public func observeComponent(_ observer: @escaping () -> Void) -> GraineObjCRegistration {
        objcOnMainSync {
            let watching = self.graine.components.objectWillChange.sink { _ in DispatchQueue.main.async(execute: observer) }
            return GraineObjCRegistration { watching.cancel() }
        }
    }

    // MARK: The session, and what the SDK reports

    /// The agent's configuration, once it has loaded.
    @objc public var session: GraineObjCSession? { graine.session.map { GraineObjCSession($0) } }

    /// The session as JSON, for a bridge; nil before it has loaded.
    @objc public var sessionJSON: String? { graine.session.map { ObjCBridge.text(ObjCBridge.session($0)) } }

    /**
     * The brand's design tokens to draw right now (`GraineInApp.theme`) as the
     * contract's token JSON, for a bridge drawing UI of its own; nil before the
     * session loads and when it carries no design. The `theme` event says when
     * they change (the session arriving, the device switching light and dark).
     */
    @objc public var themeJSON: String? { graine.theme.map { ObjCBridge.text(ObjCBridge.theme($0)) } }

    /// Hear every event (held weakly). Main thread.
    @objc(addListener:)
    public func addListener(_ listener: GraineObjCListener) {
        onMain { self.events.add(listener: listener) }
    }

    @objc(removeListener:)
    public func removeListener(_ listener: GraineObjCListener) {
        onMain { self.events.remove(listener: listener) }
    }

    /// Every event as its name and its payload's JSON, for a bridge, until the registration is stopped. Main thread.
    @objc(observeEvents:)
    public func observeEvents(_ observer: @escaping (String, String) -> Void) -> GraineObjCRegistration {
        let id = UUID()
        onMain { self.eventBlocks[id] = observer }
        return GraineObjCRegistration { [weak self] in self?.onMain { self?.eventBlocks.removeValue(forKey: id) } }
    }

    /// Main thread.
    func emit(_ name: String, _ payload: [String: Any]) {
        let json = ObjCBridge.text(payload)
        for block in Array(eventBlocks.values) { block(name, json) }
        events.notify { $0.graineEvent(name, payload: payload, json: json) }
    }

    func onMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread { block() } else { DispatchQueue.main.async(execute: block) }
    }
}

/// The SDK's listener, turned into the facade's events. Held by the facade (the SDK holds listeners weakly).
final class ObjCEventRelay: GraineListener {
    private weak var facade: GraineObjC?

    init(_ facade: GraineObjC) {
        self.facade = facade
    }

    func onSessionReady(_ session: GraineSessionConfig) { facade?.emit("sessionReady", ObjCBridge.session(session)) }
    func onCaption(role: GraineRole, text: String, live: Bool) {
        facade?.emit("caption", ["role": role == .agent ? "agent" : "user", "text": text, "live": live])
    }
    func onEnded() { facade?.emit("voiceEnded", [:]) }
    func onWidget(_ widget: [String: Any]) { facade?.emit("widget", ["widget": widget]) }
    func onWidgetPending(_ hint: [String: Any]) { facade?.emit("widgetPending", ["hint": hint]) }
    func onMicDenied(reason: String) { facade?.emit("micDenied", ["reason": reason]) }
    func onActionRequested(name: String) { facade?.emit("actionRequested", ["name": name]) }
    func onActionCompleted(name: String, result: GraineActionResult) {
        facade?.emit("actionCompleted", ["name": name, "status": result.status.rawValue, "message": result.message])
    }
    func onFriction(_ signal: GraineFrictionSignal) {
        facade?.emit("friction", ["name": signal.name, "screen": signal.screen, "detail": signal.detail])
    }
    func onChatMessage(_ turn: GraineChatTurn) { facade?.emit("chatMessage", ["turn": ObjCBridge.turn(turn)]) }
    func onTheme(_ tokens: GraineThemeTokens?) { facade?.emit("theme", tokens.map { ObjCBridge.theme($0) } ?? [:]) }
    func onError(_ message: String) { facade?.emit("error", ["message": message]) }
}
