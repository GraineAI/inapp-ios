import Foundation

/*
 * THE PAGE GUIDE IN AN APP — contract page-guide/1 §10 (sdk/contract/page-guide.md), the rules every app SDK keeps
 * the same: how the guide shows an element and what it says beside it, how a value is typed, which marked parts of a
 * screen the agent is shown and how, which element a request names and why one is refused, how several steps are
 * checked and answered — and every answer's words.
 *
 * A port of sdk/inapp/app-guide.ts, line for line. sdk/contract/app-guide.json holds that file's answers to fixed
 * cases; AppGuideContractTests runs this file over them. Change the reference first, regenerate, then this.
 *
 * Pure: Foundation only, no view, no clock — proven by `swift test` on a Mac.
 */
enum AppGuide {
    static let version = 1

    // MARK: - The limits it shares with the website (PAGE_GUIDE_LIMITS)

    enum Limits {
        static let elementName = 80
        static let snapshotDescription = 160
        static let options = 8
        static let snapshotElements = 80
        static let readChars = 1_500
        static let vetoMs = 2_000
        static let steps = 8
        /// The words of a highlight's note.
        static let note = 80
    }

    // MARK: - 10.4 What the person sees

    /// Every number the guide is drawn by, in points. A phone has no cursor, so neither has the guide: a ring closes in
    /// on what it shows, or glides there from what it showed before, with a tag beside it that says what it is doing; a
    /// tap is a spot that spreads in the element; then ring and tag rest and fade.
    enum Motion {
        /// The ring reaches an element in this long: gliding from the one before, or closing in from this far around it.
        static let reachMs = 320.0
        static let reachFrom = 16.0
        /// The tag pops in over this long, its words appearing one character this far apart, all within labelWordsMs.
        static let labelPopMs = 240.0
        static let labelCharMs = 22
        static let labelWordsMs = 360
        static let labelFrom = 0.6
        static let labelNameMax = 28
        /// Nothing the guide draws stands nearer than this to the screen's edges.
        static let edge = 8.0
        /// The tap: a spot from pressFrom to pressTo of pressSize points.
        static let pressMs = 280.0
        static let pressSize = 28.0
        static let pressFrom = 0.35
        static let pressTo = 1.7
        static let restMs = 1_600.0
        static let fadeMs = 220.0
        static let highlightMs = 2_400.0
        /// In a typed conversation no voice goes with the ring: what the guide pointed at or highlighted keeps it this long at most.
        static let stayMs = 30_000.0
        /// A note beside the ring: its card is at most this wide. It, and the tag, stand this far from the element.
        static let noteWide = 260.0
        static let noteGap = 14.0
        /// With a note the ring stays as long as reading it takes: this, and this for each character.
        static let noteReadMs = 1_400.0
        static let noteCharMs = 60.0
        static let typeTickMs = 45
        static let typeAllMs = 900
        /// What was changed is read back after this long: an app shows it on its next frame, or puts it back.
        static let settleMs = 120.0
    }

    /// Where the person has a pointer of their own over the app — an iPad with a trackpad or a mouse, nowhere else —
    /// the guide has one too: the website's arrow, riding beside theirs on a spring, flying to what it shows and back.
    enum Pointer {
        static let offsetX = 16.0
        static let offsetY = 16.0
        static let followResponse = 0.2
        static let followDamping = 0.6
        static let speed = 800.0
        static let flightMinMs = 450.0
        static let flightMaxMs = 1_100.0
        static let arcRatio = 0.2
        static let arcMax = 80.0
        static let swell = 0.25
        static let restAngle = -135.0
        static let wideTarget = 240.0
        static let wideInset = 96.0
        static let labelOffsetX = 14.0
        static let labelOffsetY = 18.0
        /// The arrow dips to this as it presses.
        static let pressScale = 0.86
    }

    struct Point: Equatable {
        var x: Double
        var y: Double
    }

    struct Size: Equatable {
        var width: Double
        var height: Double
    }

    struct Rect: Equatable {
        var x: Double
        var y: Double
        var width: Double
        var height: Double
    }

    struct FlightFrame: Equatable {
        var x: Double
        var y: Double
        /// The direction it travels at this moment, in degrees (screen axes). 0 when it has nowhere to go.
        var heading: Double
        /// How far the arrow is turned from its rest: towards its heading in flight, none at either end.
        var turn: Double
        /// 1 at either end, 1 + swell at mid-flight.
        var scale: Double
    }

    static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        max(lo, min(hi, v))
    }

    /// JavaScript's Math.round: halves go up (towards +∞), exactly — never Swift's away-from-zero.
    static func jsRound(_ x: Double) -> Double {
        guard x.isFinite else { return x }
        let down = x.rounded(.down)
        return x - down >= 0.5 ? down + 1 : down
    }

    /// Eased in and out: 3t² − 2t³ of t held to 0…1.
    static func easeInOut(_ t: Double) -> Double {
        let u = clamp(t, 0, 1)
        return u * u * (3 - 2 * u)
    }

    /**
     * Where the ring is on its way to an element's, t from 0 to 1 of reachMs: gliding from where it was, or closing in
     * from reachFrom around it when it wasn't on the screen. The tag glides with it, from its own place to its next.
     */
    static func reachAt(_ from: Rect?, _ to: Rect, _ t: Double) -> Rect {
        let far = Motion.reachFrom
        let a = from ?? Rect(x: to.x - far, y: to.y - far, width: to.width + 2 * far, height: to.height + 2 * far)
        let s = easeInOut(t)
        func on(_ p: Double, _ q: Double) -> Double { p + (q - p) * s }
        return Rect(x: on(a.x, to.x), y: on(a.y, to.y), width: on(a.width, to.width), height: on(a.height, to.height))
    }

    /// Where a tap shows on an element: the middle of what is on the screen of it.
    static func tapSpot(_ frame: Rect, _ view: Size) -> Point {
        func mid(_ at: Double, _ size: Double, _ all: Double) -> Double { jsRound((clamp(at, 0, all) + clamp(at + size, 0, all)) / 2) }
        return Point(x: mid(frame.x, frame.width, view.width), y: mid(frame.y, frame.height, view.height))
    }

    /// How long the tag's words take to appear: a character every labelCharMs, never longer than labelWordsMs.
    static func labelWordsMs(_ words: String) -> Int {
        min(Motion.labelWordsMs, words.count * Motion.labelCharMs)
    }

    /// A highlight's note as it is shown: one line of plain text, at most 80 characters. "" for none.
    static func noteText(_ raw: Any?) -> String {
        (JSON.unwrap(raw) as? String).map { cut(oneLine($0), Limits.note) } ?? ""
    }

    /// How long a highlight stays: with a note, as long as reading it takes.
    static func highlightMs(_ note: String) -> Double {
        note.isEmpty ? Motion.highlightMs : max(Motion.highlightMs, Motion.noteReadMs + Motion.noteCharMs * Double(note.count))
    }

    /// How long an action's ring stays, with its tag or its note: `ms`; then, in a typed conversation, up to `stayMs`.
    struct Shows: Equatable {
        var ms: Double
        var stayMs: Double
    }

    /**
     * How long an action's ring stays, with its tag or its note, once the guide has shown what it was asked to (a
     * highlight's counts from its start). In a typed conversation what it pointed at or highlighted stays on, so it is
     * still there when the answer is read: that ends — never before `ms` — with a touch of the person's own, when they
     * open the chat again or say something new, when the guide shows something else, and with the element or the
     * conversation. What only said what the guide was doing ("Tapping Continue") goes as in a call.
     */
    static func showsFor(_ name: String, _ note: String, typed: Bool) -> Shows {
        let shows = name == "page_point" || name == "page_highlight"
        return Shows(ms: name == "page_highlight" ? highlightMs(note) : Motion.restMs, stayMs: typed && shows ? Motion.stayMs : 0)
    }

    /**
     * The line of the ring around an element: `out` beyond it and `line` thick. Where the element ends on the screen,
     * so does its ring: a row as wide as the phone has a whole one, just inside the edges. One that runs off the screen
     * takes its ring with it.
     */
    static func ringAround(_ frame: Rect, _ view: Size, out: Double, line: Double) -> Rect {
        let half = line / 2, right = frame.x + frame.width, bottom = frame.y + frame.height
        let x = max(frame.x - out, min(frame.x, 0) + half)
        let y = max(frame.y - out, min(frame.y, 0) + half)
        return Rect(x: x, y: y,
                    width: max(0, min(right + out, max(right, view.width) - half) - x),
                    height: max(0, min(bottom + out, max(bottom, view.height) - half) - y))
    }

    /// Where a note's card, or the tag, stands: under its element (0), above it (1), right of it (2), left of it (3), or
    /// over its lower end (-1).
    struct NotePlace: Equatable {
        var side: Int
        var x: Double
        var y: Double
    }

    /**
     * Where a note, or the tag, stands beside its element: the first side — under, above, right, left — where all of it
     * is on the screen and it covers nothing `taken`; with none free, the first where it is all on the screen; with none
     * at all, over the lower end of the element itself. It stays on the `side` it stands on (-1: none yet) while it is
     * whole there, so it doesn't jump about as the screen scrolls; `taken` is only asked for when a side is chosen.
     */
    static func notePlace(_ frame: Rect, _ note: Size, _ view: Size, side: Int = -1, taken: () -> [Rect]) -> NotePlace {
        let edge = Motion.edge, gap = Motion.noteGap
        func within(_ v: Double, _ size: Double, _ all: Double) -> Double { jsRound(max(edge, min(all - edge - size, v))) }
        let x = within(frame.x + (frame.width - note.width) / 2, note.width, view.width)
        let y = within(frame.y + (frame.height - note.height) / 2, note.height, view.height)
        let at = [
            Point(x: x, y: jsRound(frame.y + frame.height + gap)),
            Point(x: x, y: jsRound(frame.y - gap - note.height)),
            Point(x: jsRound(frame.x + frame.width + gap), y: y),
            Point(x: jsRound(frame.x - gap - note.width), y: y),
        ]
        func whole(_ p: Point) -> Bool {
            p.x >= edge && p.y >= edge && p.x + note.width <= view.width - edge && p.y + note.height <= view.height - edge
        }
        if at.indices.contains(side), whole(at[side]) { return NotePlace(side: side, x: at[side].x, y: at[side].y) }
        let fits = at.indices.filter { whole(at[$0]) }
        guard let first = fits.first else {
            return NotePlace(side: -1, x: x, y: within(frame.y + frame.height - gap - note.height, note.height, view.height))
        }
        let held = taken()
        let best = fits.first { i in
            let card = Rect(x: at[i].x, y: at[i].y, width: note.width, height: note.height)
            return !held.contains { overlaps(card, $0) }
        } ?? first
        return NotePlace(side: best, x: at[best].x, y: at[best].y)
    }

    /// What a screen reader hears of a note.
    static func spokenNote(_ guide: String, _ note: String) -> String {
        "\(guide): \(note)"
    }

    /// What the guide is doing, for its tag.
    enum Doing: String {
        case tap, type, choose, read, open

        var words: String {
            switch self {
            case .tap: return "Tapping"
            case .type: return "Typing in"
            case .choose: return "Choosing"
            case .read: return "Reading"
            case .open: return "Opening"
            }
        }
    }

    /// The tag: the guide's name; while it acts, what it is doing and to what — "Ava · Tapping Continue".
    static func labelText(_ guide: String, _ doing: Doing?, _ element: String?) -> String {
        guard let doing = doing else { return guide }
        let name = cut(oneLine(element ?? ""), Motion.labelNameMax)
        return "\(guide) · \(doing.words)\(name.isEmpty ? "" : " " + name)"
    }

    /// What a screen reader hears, politely, as the guide shows something.
    static func spokenText(_ guide: String, _ doing: Doing?, _ element: String) -> String {
        let name = oneLine(element)
        guard let doing = doing else { return "\(guide) is pointing at \(name)" }
        return "\(guide) is \(doing.words.lowercased()) \(name)"
    }

    // MARK: - 10.4 The chat, folded away

    /// The agent's words above the bar while the guide has the chat folded away; `live`: still arriving.
    struct FoldedWords: Equatable {
        var text: String
        var live: Bool
    }

    /**
     * The words above the bar while the guide has the chat folded away: the agent's latest since the person's last, on
     * one line and without the marks of their formatting. nil while there are none: the bar alone says the chat is there.
     */
    static func foldedWords(_ turns: [GraineChatTurn]) -> FoldedWords? {
        for t in turns.reversed() {
            guard t.role == .agent, !t.restored, t.channel != .voice else { return nil }
            let text = oneLine(ChatMarkdown.plainText(ChatMarkdown.blocks(t.text, live: t.live)))
            if !text.isEmpty { return FoldedWords(text: text, live: t.live) }
        }
        return nil
    }

    // MARK: - 10.4 Beside the person's own pointer (an iPad)

    /// How long a flight from `from` to `to` takes, in whole milliseconds.
    static func flightMs(_ from: Point, _ to: Point) -> Int {
        let d = hypot(to.x - from.x, to.y - from.y)
        return Int(jsRound(clamp(d / Pointer.speed * 1000, Pointer.flightMinMs, Pointer.flightMaxMs)))
    }

    /// An angle in degrees, brought into (−180, 180].
    static func normalizeDegrees(_ a: Double) -> Double {
        var x = a.truncatingRemainder(dividingBy: 360)
        if x <= -180 { x += 360 }
        if x > 180 { x -= 360 }
        return x
    }

    /**
     * Where the arrow is at time t (0 = leaving `from`, 1 = arriving at `to`): on a quadratic curve whose control
     * point is the middle of the straight line, raised by the arc, travelled with easeInOut; turning to face where it
     * goes, most at mid-flight, and swelling with sin(πt).
     */
    static func flightAt(_ from: Point, _ to: Point, _ t: Double) -> FlightFrame {
        let time = clamp(t, 0, 1)
        let d = hypot(to.x - from.x, to.y - from.y)
        let arc = min(d * Pointer.arcRatio, Pointer.arcMax)
        let cx = (from.x + to.x) / 2
        let cy = (from.y + to.y) / 2 - arc
        let s = easeInOut(time)
        let u = 1 - s
        let x = u * u * from.x + 2 * u * s * cx + s * s * to.x
        let y = u * u * from.y + 2 * u * s * cy + s * s * to.y
        let dx = 2 * u * (cx - from.x) + 2 * s * (to.x - cx)
        let dy = 2 * u * (cy - from.y) + 2 * s * (to.y - cy)
        let moving = d >= 0.5 && hypot(dx, dy) > 1e-9
        let heading = moving ? atan2(dy, dx) * 180 / Double.pi : 0
        let bell = sin(Double.pi * time)
        let turn = moving ? normalizeDegrees(heading - Pointer.restAngle) * bell : 0
        return FlightFrame(x: x, y: y, heading: heading, turn: turn, scale: 1 + Pointer.swell * bell)
    }

    /// Where the tip lands on an element: its middle, or near the start of a wide one; never within `edge` of the sides.
    static func tipFor(_ frame: Rect, _ view: Size) -> Point {
        let x = frame.width > Pointer.wideTarget ? frame.x + Pointer.wideInset : frame.x + frame.width / 2
        let y = frame.y + frame.height / 2
        return Point(
            x: clamp(jsRound(x), Motion.edge, max(Motion.edge, view.width - Motion.edge)),
            y: clamp(jsRound(y), Motion.edge, max(Motion.edge, view.height - Motion.edge))
        )
    }

    /// The label's top-left corner relative to the tip: right and below; near the right or bottom edge, the other side.
    static func labelOffset(_ tip: Point, _ label: Size, _ view: Size) -> Point {
        Point(
            x: tip.x + Pointer.labelOffsetX + label.width > view.width - Motion.edge ? -(label.width + Motion.edge) : Pointer.labelOffsetX,
            y: tip.y + Pointer.labelOffsetY + label.height > view.height - Motion.edge ? -(label.height + Motion.edge) : Pointer.labelOffsetY
        )
    }

    // MARK: - Text

    /// JavaScript's `\s`: what a /\s+/u split and a [\s…] class take as space.
    static func isSpace(_ v: UInt32) -> Bool {
        switch v {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF: return true
        default: return false
        }
    }

    /// Whitespace of any kind collapsed to single spaces, and trimmed.
    static func oneLine(_ s: String) -> String {
        var words: [String] = []
        var current = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            if isSpace(u.value) {
                if !current.isEmpty {
                    words.append(String(current))
                    current = String.UnicodeScalarView()
                }
            } else {
                current.append(u)
            }
        }
        if !current.isEmpty { words.append(String(current)) }
        return words.joined(separator: " ")
    }

    /// At most `max` characters (graphemes): a longer one keeps max − 1 and ends with "…".
    static func cut(_ s: String, _ max: Int) -> String {
        let g = Array(s)
        return g.count <= max ? s : String(g.prefix(Swift.max(0, max - 1))) + "…"
    }

    /// The key a name is matched by: one line, lower case.
    static func nameKey(_ s: String) -> String {
        oneLine(s).lowercased()
    }

    /**
     * What the field holds after each tick as the value is typed: a few characters a tick, the whole value within
     * typeAllMs (all at once under Reduce Motion). The first tick replaces what was there.
     */
    static func typingSteps(_ value: String, reduced: Bool) -> [String] {
        let g = Array(value)
        if g.isEmpty { return [""] }
        let ticks = reduced ? 1 : max(1, min(g.count, Motion.typeAllMs / Motion.typeTickMs))
        let size = (g.count + ticks - 1) / ticks
        var out: [String] = []
        var shown = size
        while true {
            out.append(String(g.prefix(min(shown, g.count))))
            if shown >= g.count { return out }
            shown += size
        }
    }

    private static let formatting: Set<UInt32> = Set("-\u{2013}()./+,".unicodeScalars.map(\.value))

    /// Has the field taken the value? Exactly, or when only what an app's own formatting changes differs: spaces,
    /// punctuation and capital letters. While the guide types, the same says whether the field still holds its text.
    static func typedTakes(_ want: String, _ got: String) -> Bool {
        if want == got { return true }
        func plain(_ v: String) -> String {
            var out = String.UnicodeScalarView()
            for u in v.unicodeScalars where !isSpace(u.value) && !formatting.contains(u.value) { out.append(u) }
            return String(out).lowercased()
        }
        return plain(want) == plain(got)
    }

    private static let onWords: Set<String> = ["on", "true", "yes", "checked", "check", "1", "select", "selected"]
    private static let offWords: Set<String> = ["off", "false", "no", "unchecked", "uncheck", "0", "clear", "deselect"]

    /// The words that turn a switch or checkbox on, or off: nil for anything else.
    static func onOffOf(_ option: String) -> Bool? {
        let k = nameKey(option)
        if onWords.contains(k) { return true }
        if offWords.contains(k) { return false }
        return nil
    }

    private static let payment: NSRegularExpression = {
        // The website's PG_PAY, case-insensitive (contract §3.2).
        let pattern = "(^|[^a-z])(cc|card|cvv|cvc|csc|cvv2|iban|expiry|exp)([^a-z]|$)|card.?num|credit.?card|security.?code|mm\\s*/\\s*yy"
        // swiftlint:disable:next force_try
        return try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }()

    /// A field whose words say it holds a card's number, expiry or security code, or a bank account: protected.
    static func looksLikePayment(_ words: String) -> Bool {
        let range = NSRange(words.startIndex..<words.endIndex, in: words)
        return payment.firstMatch(in: words, options: [], range: range) != nil
    }

    private static let secret: NSRegularExpression = {
        let pattern = "(^|[^a-z])(pass(words?|wd|codes?|phrases?)|pass phrases?|otps?|one[\\s_-]?time[\\s_-]?(passwords?|passcodes?|codes?|pins?)"
            + "|m-?pins?|t-?pins?|(upi|atm|login|transaction|security|secret)[\\s_-]?pins?)([^a-z]|$)"
        // swiftlint:disable:next force_try
        return try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }()

    // swiftlint:disable:next force_try
    private static let joined = try! NSRegularExpression(pattern: "([a-z])([A-Z])")

    /**
     * A field whose words say it holds a secret that opens an account or moves money: a password, passcode or pass
     * phrase, a one-time code, or a PIN such as an MPIN or a UPI PIN — never a bare "PIN" (a postal PIN code). Words
     * written together ("newPassword") are read apart. Protected whatever its mark says.
     */
    static func looksLikeSecret(_ words: String) -> Bool {
        let all = NSRange(words.startIndex..<words.endIndex, in: words)
        let apart = joined.stringByReplacingMatches(in: words, options: [], range: all, withTemplate: "$1 $2")
        let range = NSRange(apart.startIndex..<apart.endIndex, in: apart)
        return secret.firstMatch(in: apart, options: [], range: range) != nil
    }

    /// A field the guide never reads, types into or changes, by its words alone: payment details, or a secret.
    static func looksPrivate(_ words: String) -> Bool {
        looksLikePayment(words) || looksLikeSecret(words)
    }

    // MARK: - 10.2 What the app marks, and 10.3 what the agent sees

    /// What a marked element is. A role the agent knows from websites; `region` is text to read.
    enum Role: String, CaseIterable {
        case button, link, textbox, `switch`, checkbox, radio, combobox, tab, menuitem, region

        /// A switch, checkbox, radio button or list: what `page_select` changes.
        var choosable: Bool { self == .switch || self == .checkbox || self == .radio || self == .combobox }
    }

    /// What the dashboard allows in apps: tap (click), type (fill), choose (select), open screens (navigate).
    struct Allow: Equatable {
        var click = false
        var fill = false
        var select = false
        var navigate = false

        static let none = Allow()
        static let all = Allow(click: true, fill: true, select: true, navigate: true)

        /// Leniently, as the session carries it: only `true` allows.
        init(json: Any?) {
            let o = JSON.unwrap(json) as? [String: Any] ?? [:]
            func yes(_ key: String) -> Bool {
                guard let v = JSON.unwrap(o[key]) else { return false }
                return JSON.bool(v) == true
            }
            click = yes("click")
            fill = yes("fill")
            select = yes("select")
            navigate = yes("navigate")
        }

        init(click: Bool = false, fill: Bool = false, select: Bool = false, navigate: Bool = false) {
            self.click = click
            self.fill = fill
            self.select = select
            self.navigate = navigate
        }

        func allows(_ need: OptIn) -> Bool {
            switch need {
            case .click: return click
            case .fill: return fill
            case .select: return select
            case .navigate: return navigate
            }
        }

        var json: [String: Any] { ["click": click, "fill": fill, "select": select, "navigate": navigate] }
    }

    enum OptIn: String {
        case click, fill, select, navigate

        /// What the agent is told isn't turned on.
        var verb: String {
            switch self {
            case .click: return "Tapping"
            case .fill: return "Typing"
            case .select: return "Choosing"
            case .navigate: return "Opening screens"
            }
        }
    }

    /// One element the app marked, as the SDK sees it at this moment. Frames in the screen's points.
    struct Target {
        /// Its ref is "e" + id, the same while it stays on screen; never reused in the app's lifetime.
        var id: Int
        var name: String
        var role: Role
        var description: String? = nil
        /// Nil before it is laid out.
        var frame: Rect?
        /// False when it is hidden, or covered by another screen.
        var shown: Bool = true
        var disabled = false
        var required = false
        var invalid = false
        var error: String? = nil
        var selected = false
        /// A switch or checkbox: on or off.
        var on: Bool? = nil
        /// A text field's text, or a region's words.
        var text: String? = nil
        var readable = false
        /// A password or payment field: listed by its name only.
        var protected = false
        var options: [String]? = nil
        var chosen: String? = nil
        var route: String? = nil
        /// What the app lets the guide do with it.
        var tap = false
        var type = false
        var choose = false
        /// It can move the list it is in: one a toolkit draws itself (Compose), which is no scroll view the SDK can find.
        var scrolls = false

        var ref: String { "e\(id)" }
    }

    /// One element as the agent sees it (contract §3's PageElement).
    struct Element: Equatable {
        var ref: String
        var role: String
        var name: String
        var target: String? = nil
        var description: String? = nil
        var state: [String]? = nil
        var value: String? = nil
        var options: [String]? = nil
        var href: String? = nil
        var can: [String]? = nil
        var error: String? = nil

        var json: [String: Any] {
            var o: [String: Any] = ["ref": ref, "role": role, "name": name]
            if let v = target { o["target"] = v }
            if let v = description { o["description"] = v }
            if let v = state { o["state"] = v }
            if let v = value { o["value"] = v }
            if let v = options { o["options"] = v }
            if let v = href { o["href"] = v }
            if let v = can { o["can"] = v }
            if let v = error { o["error"] = v }
            return o
        }

        init(ref: String, role: String, name: String) {
            self.ref = ref
            self.role = role
            self.name = name
        }

        /// From the wire form (a snapshot the tests hold).
        init?(json: [String: Any]) {
            guard let ref = json["ref"] as? String, let role = json["role"] as? String, let name = json["name"] as? String else { return nil }
            self.init(ref: ref, role: role, name: name)
            target = json["target"] as? String
            description = json["description"] as? String
            state = json["state"] as? [String]
            value = json["value"] as? String
            options = json["options"] as? [String]
            href = json["href"] as? String
            can = json["can"] as? [String]
            error = json["error"] as? String
        }
    }

    /// What an app sends as `page` beside its screen (§3's snapshot, without a path).
    struct Snapshot: Equatable {
        var elements: [Element]
        var omitted: Int? = nil
        var scrolled: Int? = nil

        var json: [String: Any] {
            var o: [String: Any] = ["version": AppGuide.version, "elements": elements.map(\.json)]
            if let v = omitted { o["omitted"] = v }
            if let v = scrolled { o["scrolled"] = v }
            return o
        }
    }

    /// A snapshot's elements are kept within this many bytes as `elementCost` counts them.
    static let snapshotBudget = 11_000

    /// The value of a readable target, in a snapshot.
    static let valueMax = 160

    /**
     * What an element costs of the budget, a count every platform reproduces exactly: 24, plus each text field's UTF-8
     * bytes + 12, each option's + 4, each state's and permission's + 3.
     */
    static func elementCost(_ e: Element) -> Int {
        var n = 24
        for v in [e.ref, e.role, e.name, e.target, e.description, e.value, e.href, e.error] {
            if let v = v { n += v.utf8.count + 12 }
        }
        for o in e.options ?? [] { n += o.utf8.count + 4 }
        for s in e.state ?? [] { n += s.utf8.count + 3 }
        for c in e.can ?? [] { n += c.utf8.count + 3 }
        return n
    }

    private static let stateOrder = [
        "disabled", "checked", "unchecked", "expanded", "collapsed", "selected", "current",
        "required", "invalid", "empty", "filled", "protected", "offscreen",
    ]

    static func laidOut(_ t: Target) -> Bool {
        guard let f = t.frame else { return false }
        return f.width > 0 && f.height > 0
    }

    static func overlaps(_ a: Rect, _ b: Rect) -> Bool {
        a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height
    }

    /// How far a frame is outside the view: the gap across, plus the gap down.
    private static func gapTo(_ f: Rect, _ v: Rect) -> Double {
        let across = max(0, v.x - (f.x + f.width), f.x - (v.x + v.width))
        let down = max(0, v.y - (f.y + f.height), f.y - (v.y + v.height))
        return across + down
    }

    /// Reading order: rows of 8 points from the top, then left to right, then the earlier mark. Laid-out targets only.
    private static func readingOrder(_ a: Target, _ b: Target) -> Double {
        guard let fa = a.frame, let fb = b.frame else { return Double(a.id - b.id) }
        let rows = (fa.y / 8).rounded(.down) - (fb.y / 8).rounded(.down)
        if rows != 0 { return rows }
        let across = fa.x - fb.x
        if across != 0 { return across }
        return Double(a.id - b.id)
    }

    /// One marked element as the agent sees it (masking comes after, on the whole frame).
    static func element(_ t: Target, offscreen: Bool, allow: Allow) -> Element? {
        let name = cut(oneLine(t.name), Limits.elementName)
        if name.isEmpty { return nil }
        var e = Element(ref: t.ref, role: t.role.rawValue, name: name)
        let description = t.description.map { cut(oneLine($0), Limits.snapshotDescription) } ?? ""
        // The runtime shows a description only beside a target's name: every marked element is one.
        if !description.isEmpty {
            e.target = name
            e.description = description
        }
        var states = Set<String>()
        if t.disabled { states.insert("disabled") }
        if t.role == .switch || t.role == .checkbox, let on = t.on { states.insert(on ? "checked" : "unchecked") }
        if t.selected { states.insert("selected") }
        if t.required { states.insert("required") }
        if t.invalid { states.insert("invalid") }
        if t.role == .textbox && !t.protected { states.insert(oneLine(t.text ?? "").isEmpty ? "empty" : "filled") }
        if t.protected { states.insert("protected") }
        if offscreen { states.insert("offscreen") }
        let state = stateOrder.filter { states.contains($0) }
        if !state.isEmpty { e.state = state }
        if !t.protected {
            if t.readable, let text = t.text, !oneLine(text).isEmpty {
                e.value = cut(oneLine(text), valueMax)
            } else if t.role == .combobox, let chosen = t.chosen, !oneLine(chosen).isEmpty {
                e.value = cut(oneLine(chosen), Limits.elementName)
            }
        }
        if t.role == .combobox || t.role == .radio, let raw = t.options, !raw.isEmpty {
            let options = Array(raw.map { cut(oneLine($0), Limits.elementName) }.filter { !$0.isEmpty }.prefix(Limits.options))
            if !options.isEmpty { e.options = options }
        }
        if let route = t.route, route.hasPrefix("/"), !route.hasPrefix("//") { e.href = cut(route, 200) }
        var can: [String] = []
        if !t.disabled {
            if t.tap && allow.click { can.append("click") }
            if t.type && t.role == .textbox && !t.protected && allow.fill { can.append("fill") }
            if t.choose && !t.protected && allow.select && t.role.choosable { can.append("select") }
        }
        if !can.isEmpty { e.can = can }
        if t.invalid, let error = t.error, !oneLine(error).isEmpty { e.error = cut(oneLine(error), Limits.snapshotDescription) }
        return e
    }

    /**
     * The snapshot of a screen: the marked elements on it in reading order, then those scrolled out of view (nearest
     * first, `offscreen`); never one hidden, covered or not laid out. At most 80, within the budget; the rest counted.
     */
    static func snapshot(view: Rect, targets: [Target], allow: Allow, scrolled: Double? = nil) -> Snapshot {
        let shown = targets.filter { $0.shown && laidOut($0) }
        let inView = shown.filter { overlaps($0.frame!, view) }.sorted { readingOrder($0, $1) < 0 }
        let out = shown.filter { !overlaps($0.frame!, view) }.sorted { a, b in
            let gap = gapTo(a.frame!, view) - gapTo(b.frame!, view)
            return gap != 0 ? gap < 0 : readingOrder(a, b) < 0
        }
        var elements: [Element] = []
        var spent = 0
        var listed = 0
        var considered = 0
        for (t, offscreen) in inView.map({ ($0, false) }) + out.map({ ($0, true) }) {
            guard let e = element(t, offscreen: offscreen, allow: allow) else { continue }
            considered += 1
            if listed >= Limits.snapshotElements { continue }
            let cost = elementCost(e)
            if spent + cost > snapshotBudget { continue }
            elements.append(e)
            spent += cost
            listed += 1
        }
        var snap = Snapshot(elements: elements)
        if considered > listed { snap.omitted = considered - listed }
        if let s = scrolled, s.isFinite { snap.scrolled = Int(clamp(jsRound(s), 0, 100)) }
        return snap
    }

    /// How far down a list the person has scrolled, 0–100: nil when it does not scroll.
    static func scrolledPercent(offsetY: Double, contentHeight: Double, viewHeight: Double) -> Int? {
        let most = contentHeight - viewHeight
        guard most > 0 else { return nil }
        return Int(clamp(jsRound(100 * offsetY / most), 0, 100))
    }

    // MARK: - 10.5 What the agent may do

    static let actionNames = [
        "page_point", "page_highlight", "page_scroll", "page_read", "page_click", "page_fill", "page_select", "page_navigate", "page_steps",
    ]

    /// The permission each needs from the dashboard; nil = always, where the guide is on.
    static func optIn(_ name: String) -> OptIn? {
        switch name {
        case "page_click": return .click
        case "page_fill": return .fill
        case "page_select": return .select
        case "page_navigate": return .navigate
        default: return nil
        }
    }

    /// The actions an app registers while the guide is on: point, highlight, scroll, read and steps always; the rest as allowed.
    static func actionsFor(_ allow: Allow) -> [String] {
        actionNames.filter { name in
            guard let need = optIn(name) else { return true }
            return allow.allows(need)
        }
    }

    static func ok(_ data: [String: Any], _ message: String) -> GraineActionResult {
        GraineActionResult(status: .ok, message: message, data: data)
    }

    static func refused(_ reason: String, _ data: [String: Any], _ message: String) -> GraineActionResult {
        var d = data
        d["reason"] = reason
        return GraineActionResult(status: .refused, message: message, data: d)
    }

    static func failed(_ data: [String: Any], _ message: String) -> GraineActionResult {
        GraineActionResult(status: .error, message: message, data: data)
    }

    /// “Words”, quoted as the agent repeats them.
    static func quote(_ s: String) -> String {
        "\u{201C}\(s)\u{201D}"
    }

    private static func label(_ t: Target) -> String {
        cut(oneLine(t.name), Limits.elementName)
    }

    private static func named(_ t: Target, _ ref: Any) -> [String: Any] {
        ["ref": ref, "name": label(t)]
    }

    struct Found {
        var target: Target?
        var ref: String
        /// "not_found" or "gone"; nil when found.
        var why: String?
    }

    /**
     * The element a request names: a ref from the snapshot ("e12"), or a marked element's name in any case (the first
     * in reading order). A ref handed out once whose element left the screen is `gone`; anything else `not_found`.
     */
    static func findTarget(_ raw: Any?, _ targets: [Target], lastId: Int, view: Rect) -> Found {
        let ref = (JSON.unwrap(raw) as? String).map(oneLine) ?? ""
        if ref.isEmpty { return Found(target: nil, ref: "", why: "not_found") }
        if let id = refNumber(ref) {
            if let t = targets.first(where: { $0.id == id }) { return Found(target: t, ref: ref, why: nil) }
            return Found(target: nil, ref: ref, why: id >= 1 && id <= lastId ? "gone" : "not_found")
        }
        let key = nameKey(ref)
        let named = targets.filter { nameKey($0.name) == key }
        if named.isEmpty { return Found(target: nil, ref: ref, why: "not_found") }
        let placed = named.filter(laidOut)
        let inView = placed.filter { $0.shown && overlaps($0.frame!, view) }.sorted { readingOrder($0, $1) < 0 }
        let t = inView.first ?? placed.sorted { readingOrder($0, $1) < 0 }.first ?? named[0]
        return Found(target: t, ref: t.ref, why: nil)
    }

    /// "e" and 1–9 ASCII digits → its number.
    private static func refNumber(_ ref: String) -> Int? {
        let scalars = Array(ref.unicodeScalars)
        guard scalars.count >= 2, scalars.count <= 10, scalars[0] == "e" else { return nil }
        var n = 0
        for u in scalars.dropFirst() {
            guard u.value >= 0x30, u.value <= 0x39 else { return nil }
            n = n * 10 + Int(u.value - 0x30)
        }
        return n
    }

    /// What the guide says it did not find.
    static func notFoundAnswer(_ found: Found) -> GraineActionResult {
        refused(found.why ?? "not_found", ["ref": found.ref.isEmpty ? NSNull() : found.ref as Any],
                found.why == "gone" ? "That element is no longer on the screen." : "There is no \(quote(found.ref)) on this screen.")
    }

    /**
     * Why this element cannot take this action, or nil when it can — the website guide's order: protected, the
     * dashboard's permission, shown, the read rule, disabled, the kind of element; then the app's own say.
     */
    static func refusalFor(_ name: String, _ t: Target, _ allow: Allow, _ ref: String) -> GraineActionResult? {
        let data = named(t, ref)
        let q = quote(label(t))
        let acting = name == "page_click" || name == "page_fill" || name == "page_select"
        if t.protected && name != "page_point" && name != "page_highlight" && name != "page_scroll" {
            return refused("protected", data, "\(q) is a password or payment field \u{2014} the guide never reads, types into or changes those.")
        }
        if let need = optIn(name), need != .navigate, !allow.allows(need) {
            return refused("not_allowed", data, "\(need.verb) isn't turned on for \(q).")
        }
        if !t.shown || !laidOut(t) { return refused("hidden", data, "\(q) isn't visible on the screen right now.") }
        if name == "page_read" && t.role == .textbox && !t.readable {
            return refused("not_allowed", data, "What is typed in \(q) isn't read \u{2014} only fields the app marks readable.")
        }
        if !acting { return nil }
        if t.disabled { return refused("disabled", data, "\(q) is disabled.") }
        if name == "page_fill" && t.role != .textbox { return refused("unsupported", data, "\(q) isn't a field that takes text.") }
        if name == "page_select" && !t.role.choosable {
            return refused("unsupported", data, "\(q) isn't a list, checkbox, radio button or switch.")
        }
        if name == "page_click" && !t.tap { return refused("not_allowed", data, "The app doesn't let the guide tap \(q) \u{2014} the person can.") }
        if name == "page_fill" && !t.type {
            return refused("not_allowed", data, "The app doesn't let the guide type into \(q) \u{2014} the person can.")
        }
        if name == "page_select" && !t.choose {
            return refused("not_allowed", data, "The app doesn't let the guide change \(q) \u{2014} the person can.")
        }
        return nil
    }

    /// What `page_read` answers for an element: its text when it may be read, else the words on it (its name).
    static func readAnswer(_ t: Target, _ ref: String) -> GraineActionResult {
        let name = label(t)
        let text: String
        if t.readable, let own = t.text, !own.isEmpty { text = cut(own, Limits.readChars) } else { text = name }
        return ok(["ref": ref, "name": name, "text": text], "Read \(quote(name)).")
    }

    /// What `page_read` with no ref answers: the words of every element in view, in reading order, within readChars.
    static func readScreenAnswer(_ snapshot: Snapshot) -> GraineActionResult {
        var lines: [String] = []
        for e in snapshot.elements where !(e.state ?? []).contains("offscreen") {
            if let v = e.value, !v.isEmpty { lines.append("\(e.name): \(v)") } else { lines.append(e.name) }
        }
        let text = cut(lines.joined(separator: "\n"), Limits.readChars)
        return ok(["text": text], text.isEmpty ? "There is no text on screen." : "Read what is on screen.")
    }

    enum Choice {
        case index(Int)
        case on(Bool)
        case answer(GraineActionResult)
    }

    /// The option a `page_select` names: a list's by its words in any case; for a switch, checkbox or radio, on or off.
    static func chooseOption(_ t: Target, _ option: Any?, _ ref: String) -> Choice {
        let data = named(t, ref)
        let q = quote(label(t))
        let words = optionWords(option)
        if t.role == .combobox {
            let want = nameKey(words)
            guard let index = (t.options ?? []).firstIndex(where: { nameKey($0) == want }) else {
                return .answer(refused("not_found", data, "\(q) has no option \(quote(words))."))
            }
            return .index(index)
        }
        guard let on = onOffOf(words) else { return .answer(refused("unsupported", data, "Choose \u{201C}on\u{201D} or \u{201C}off\u{201D} for \(q).")) }
        if t.role == .radio && !on { return .answer(refused("unsupported", data, "A radio button is turned off by choosing another one.")) }
        let now = t.role == .radio ? t.selected : (t.on ?? false)
        if now == on { return .answer(ok(data, "\(q) is already \(on ? "on" : "off").")) }
        return .on(on)
    }

    /// JavaScript's `option == null ? "" : String(option)`, for what JSON can carry.
    private static func optionWords(_ option: Any?) -> String {
        guard let v = JSON.unwrap(option), !(v is NSNull) else { return "" }
        if let s = v as? String { return s }
        if let b = JSON.bool(v) { return b ? "true" : "false" }
        if JSON.number(v) != nil { return JSON.string(v) }
        return String(describing: v)
    }

    /// Whether the element shows the choice, read back settleMs after it was made. `now`: the element as it is by then,
    /// nil when it left the screen with the choice (a sheet that closes once something is chosen): it took it. A list
    /// that doesn't say what is chosen is taken at its word.
    static func choiceShows(_ now: Target?, _ options: [String], _ chosen: Choice) -> Bool {
        guard let now = now else { return true }
        switch chosen {
        case .index(let i):
            guard let said = now.chosen else { return true }
            return nameKey(said) == nameKey(options.indices.contains(i) ? options[i] : "")
        case .on(let on):
            return (now.role == .radio ? now.selected : now.on ?? on) == on
        case .answer:
            return false
        }
    }

    /// The answer once a choice was made: what it says, by kind.
    static func choseAnswer(_ t: Target, _ ref: String, _ chosen: Choice, took: Bool) -> GraineActionResult {
        let data = named(t, ref)
        let q = quote(label(t))
        // A radio button is chosen by its tap: one that doesn't say it is the current one was tapped, no more.
        if !took && t.role == .radio { return ok(data, "Tapped \(q).") }
        if !took { return failed(data, "\(q) didn't change.") }
        switch chosen {
        case .index(let i):
            let options = t.options ?? []
            return ok(data, "Chose \(quote(oneLine(i >= 0 && i < options.count ? options[i] : ""))) in \(q).")
        case .on(let on):
            return ok(data, t.role == .radio ? "Chose \(q)." : "Turned \(q) \(on ? "on" : "off").")
        case .answer(let answer):
            return answer
        }
    }

    /// The answer once a value was typed.
    static func typedAnswer(_ t: Target, _ ref: String, want: String, got: String, cutTo: Int?) -> GraineActionResult {
        let data = named(t, ref)
        let q = quote(label(t))
        if !typedTakes(want, got) { return failed(data, "\(q) didn't take that value.") }
        let tail = cutTo.map { " It takes at most \($0) characters, so the rest was left out." } ?? ""
        return ok(data, "Typed into \(q).\(tail)")
    }

    /// The person took over while the guide was acting: what was left undone stays undone.
    static func takenOverAnswer(_ t: Target?, _ ref: String?) -> GraineActionResult {
        let data: [String: Any] = t.map { named($0, ref.map { $0 as Any } ?? NSNull()) } ?? [:]
        return refused("taken_over", data, "The person took over the screen (a touch of their own) before it was done. Ask them before going on.")
    }

    /// What the guide answers once it showed or did what was asked: pointed, highlighted, scrolled into view or tapped.
    static func doneAnswer(_ name: String, _ t: Target, _ ref: String) -> GraineActionResult {
        let q = quote(label(t))
        let said: String
        switch name {
        case "page_point": said = "Pointing at \(q)."
        case "page_highlight": said = "Highlighted \(q)."
        case "page_scroll": said = "Scrolled \(q) into view."
        default: said = "Tapped \(q)."
        }
        return ok(named(t, ref), said)
    }

    /// What the guide answers once it drew a ring around an element, with the note beside it when there is one.
    static func highlightedAnswer(_ t: Target, _ ref: String, note: String) -> GraineActionResult {
        ok(named(t, ref), "Highlighted \(quote(label(t)))\(note.isEmpty ? "" : " with the note \(quote(note))").")
    }

    /// The element left the screen while the guide was on its way to it.
    static func leftAnswer(_ t: Target, _ ref: String) -> GraineActionResult {
        refused("gone", named(t, ref), "\(quote(label(t))) left the screen.")
    }

    /// The app's veto said no, threw, or did not answer in time.
    static func vetoedAnswer(_ data: [String: Any]) -> GraineActionResult {
        refused("vetoed", data, "The app didn't allow that.")
    }

    /// An action that reached an app whose guide is off.
    static func offAnswer() -> GraineActionResult {
        refused("not_allowed", [:], "The guide isn't on in this app.")
    }

    enum Navigation {
        case to(String)
        case answer(GraineActionResult)
    }

    /// `page_navigate`: what to hand the app's router, or the refusal. `to` may be a marked element's name with a route.
    static func navigateTarget(_ to: Any?, _ targets: [Target], _ allow: Allow, hasRouter: Bool) -> Navigation {
        if !allow.navigate { return .answer(refused("not_allowed", [:], "Opening screens isn't turned on in this app.")) }
        let said = (JSON.unwrap(to) as? String).map(oneLine) ?? ""
        if said.isEmpty { return .answer(refused("not_found", [:], "Say which screen to open.")) }
        if !hasRouter { return .answer(refused("not_allowed", ["to": said], "This app doesn't let the guide open screens.")) }
        let link = targets.first { t in
            guard let route = t.route, route.hasPrefix("/") else { return false }
            return nameKey(t.name) == nameKey(said)
        }
        return .to(link?.route ?? said)
    }

    /// What the router's answer means.
    static func navigatedAnswer(_ to: String, took: Bool) -> GraineActionResult {
        took ? ok(["to": to], "Opened \(quote(to)).") : refused("not_a_page", ["to": to], "\(quote(to)) isn't a screen the app opens.")
    }

    /**
     * After a tap, or a screen the app's router opened, the screen is read back before the answer leaves, as a field is
     * after typing: the agent then hears what the tap did, not only that it tapped. The guide looks every `lookMs`, and
     * answers once what the agent would see has been the same for `stillMs` and no screen is on its way in (ScreenRest)
     * — at most `mostMs` later, and within `answerMs` of the request: before a conversation answers in the app's place
     * that the action did not finish (`CallWire.actionAnswerMs`).
     */
    enum ReadBack {
        static let lookMs = 40.0
        static let stillMs = 120.0
        static let mostMs = 1_000.0
        static let answerMs = 5_300.0
    }

    /// Whether the screen is read back before this answer leaves: a tap ran, or the router opened a screen — in several
    /// steps, when the last one done was either. Not when the person took over, or the time had run out.
    static func readsScreenBack(_ name: String, _ r: GraineActionResult) -> Bool {
        if name == "page_click" || name == "page_navigate" { return r.status == .ok }
        let why = r.data["reason"] as? String
        guard name == "page_steps", why != "taken_over", why != "late" else { return false }
        let last = (r.data["steps"] as? [[String: Any]])?.last { $0["status"] as? String == "ok" }?["action"] as? String
        return last == "click" || last == "navigate"
    }

    /// How long the screen may be looked at, so long after the request came.
    static func screenLookMs(sinceRequest ms: Double) -> Double {
        clamp(ReadBack.answerMs - ms, 0, ReadBack.mostMs)
    }

    /// The screen at rest, look by look: nothing on its way in, and the same seen for `stillMs` — or `mostMs` gone.
    struct ScreenRest<Seen: Equatable> {
        private let mostMs: Double
        private var since = 0.0
        private var seen: Seen?

        init(mostMs: Double = ReadBack.mostMs) {
            self.mostMs = mostMs
        }

        /// One look, so long after the first: what the agent would see, and whether another screen is still on its way in.
        mutating func look(at: Double, _ now: Seen, moving: Bool) -> Bool {
            if moving || now != seen {
                since = at
                seen = moving ? nil : now
            }
            return at >= mostMs || (!moving && at - since >= ReadBack.stillMs)
        }
    }

    /// The answer as it leaves: when the app's screen is another one than the request found, it says which, by its title
    /// when it has one, and names it in `data.screen`.
    static func withScreen(_ r: GraineActionResult, was: GraineScreen?, now: GraineScreen?) -> GraineActionResult {
        guard let now = now else { return r }
        if let was = was, was.screen == now.screen, (was.title ?? "") == (now.title ?? "") { return r }
        let name = oneLine(now.screen), title = oneLine(now.title ?? "")
        let words = cut(title.isEmpty ? name : title, Limits.elementName)
        if words.isEmpty { return r }
        var data = r.data
        data["screen"] = cut(name.isEmpty ? words : name, Limits.elementName)
        return GraineActionResult(status: r.status, message: "\(r.message) The screen is now \(quote(words)).", data: data)
    }

    enum ScrollDirection: String {
        case up, down, top, bottom
    }

    /// The direction words `page_scroll` takes with no ref.
    static func scrollDirection(_ raw: Any?) -> ScrollDirection? {
        guard let s = JSON.unwrap(raw) as? String else { return nil }
        return ScrollDirection(rawValue: nameKey(s))
    }

    /**
     * `page_scroll` with a direction moves the screen's main list: its scroll view. A toolkit that draws its own lists
     * (Compose) has none, so its marks move them (`scrolls`): each is asked to move the list it is in by `scrollToGo`,
     * in the order of `scrollersFor`, until one of them went somewhere; then again with what is on the screen now, for
     * the points still to go. At most `asks` moves for one action, answered within `ms` with what was done by then.
     */
    enum Scroll {
        /// Of the screen's height, for a list whose own isn't known: shorter than the screen (its bars), so none of it is skipped.
        static let part = 0.6
        /// To an end: this many screens at most.
        static let screens = 20.0
        static let asks = 20
        static let ms = 3_000.0
    }

    /// Whether the screen's scroll view is moved before the marks are asked: one that takes half the screen or more is
    /// its main list. A smaller one (a web view in a card, a long text field) comes after the lists the marks are in.
    static func listGoesFirst(_ list: Rect?, _ view: Rect) -> Bool {
        guard let l = list else { return false }
        return l.width * l.height * 2 >= view.width * view.height
    }

    /// The points still to go once the list has gone `gone` of them (down is more than 0): most of a screen, or to an
    /// end. 0 when it is there.
    static func scrollToGo(_ direction: ScrollDirection, viewHeight: Double, gone: Double) -> Double {
        let all = viewHeight * (direction == .up || direction == .down ? Scroll.part : Scroll.screens)
        let left = all - abs(gone)
        if left < 1 { return 0 }
        return direction == .up || direction == .top ? -left : left
    }

    /// The marks to ask, by id: those on the screen that can move the list they are in. The one that stays on the
    /// screen longest first — going down the lowest, going up the highest. One in no list (a bar's button) goes
    /// nowhere, and the next is asked.
    static func scrollersFor(_ direction: ScrollDirection, _ view: Rect, _ targets: [Target]) -> [Int] {
        let up = direction == .up || direction == .top
        return targets.compactMap { t -> (id: Int, at: Double)? in
            guard t.scrolls, t.shown, laidOut(t), let f = t.frame, overlaps(f, view) else { return nil }
            return (t.id, up ? f.y : -(f.y + f.height))
        }
        .sorted { $0.at == $1.at ? $0.id < $1.id : $0.at < $1.at }
        .map(\.id)
    }

    /// The bar floats over the app, so a list runs on under it, and the agent's words stand above it (`words`: two lines
    /// of them). What the guide is about to show comes to stand `gap` clear of both, when its list can go that far.
    enum Clear {
        static let words = 60.0
        static let gap = 24.0
    }

    /// A part of a list's height, on the screen.
    private typealias Part = (low: Double, high: Double)

    /**
     * How far the list an element is in has to go on (down is more than 0) for the element to stand clear of the SDK's
     * own bars, and of the words above them: into the free part of the list, above a bar or below it, that is nearest
     * and tall enough; with none, its start goes to the top of the tallest. 0 when no bar is in its way: it stands
     * clear, or the list would bring it to the same place without one. `list`: where the list shows, or the whole screen
     * for a mark that moves its list itself.
     */
    static func clearBy(_ frame: Rect, _ list: Rect, _ bars: [Rect]) -> Double {
        let whole: Part = (list.y, list.y + list.height)
        var free = [whole]
        for b in bars where b.x < frame.x + frame.width && frame.x < b.x + b.width {
            free = free.flatMap { p -> [Part] in
                let above: Part = (p.low, min(p.high, b.y - Clear.words)), below: Part = (max(p.low, b.y + b.height), p.high)
                return [above, below].filter { $0.high > $0.low }
            }
        }
        let by = goInto(frame, free)
        return abs(by - goInto(frame, [whole])) < 1 ? 0 : by
    }

    private static func goInto(_ frame: Rect, _ parts: [Part]) -> Double {
        let gap = Clear.gap, start = frame.y, end = frame.y + frame.height
        if parts.contains(where: { start >= $0.low && end <= $0.high }) { return 0 }
        let fits = parts.filter { frame.height + 2 * gap <= $0.high - $0.low }
            .map { start - gap < $0.low ? start - gap - $0.low : end + gap - $0.high }
        if let near = fits.min(by: { abs($0) < abs($1) }) { return near }
        guard let tallest = parts.max(by: { $0.high - $0.low < $1.high - $1.low }) else { return 0 }
        // One that fills it stays as it is.
        return start <= tallest.low && end >= tallest.high ? 0 : start - gap - tallest.low
    }

    /// A chat beside the app — on a wide screen, its window above the bar or its panel — stands on what the guide is about to
    /// show: the middle of what the screen has of the element is under it. It folds away then, as a phone's does.
    static func chatCovers(_ frame: Rect, _ view: Rect, _ chat: Rect) -> Bool {
        let left = max(frame.x, view.x), right = min(frame.x + frame.width, view.x + view.width)
        let top = max(frame.y, view.y), bottom = min(frame.y + frame.height, view.y + view.height)
        if right <= left || bottom <= top { return false }
        let x = (left + right) / 2, y = (top + bottom) / 2
        return x >= chat.x && x <= chat.x + chat.width && y >= chat.y && y <= chat.y + chat.height
    }

    static func scrolledAnswer(_ direction: ScrollDirection?, moved: Bool) -> GraineActionResult {
        guard let d = direction else {
            return refused("unsupported", [:], "Scroll to an element (its ref), or up, down, to the top or to the bottom.")
        }
        if !moved { return refused("unsupported", ["direction": d.rawValue], "There is nothing to scroll that way on this screen.") }
        return ok(["direction": d.rawValue], d == .up || d == .down ? "Scrolled \(d.rawValue)." : "Scrolled to the \(d.rawValue).")
    }

    // MARK: - 10.6 Several steps

    enum Steps {
        static let budgetMs = 4_500.0
        static let guardMs = 5_000.0
    }

    enum StepKind: String, CaseIterable {
        case point, highlight, scroll, click, fill, select, navigate
    }

    enum Plan {
        case steps(kinds: [StepKind], steps: [[String: Any]])
        case answer(GraineActionResult)
    }

    /// The steps a request asks for, by kind — or the refusal that does nothing.
    static func planSteps(_ raw: Any?) -> Plan {
        let list = JSON.unwrap(raw) as? [Any] ?? []
        let n = list.count
        if n == 0 { return .answer(refused("unsupported", [:], "Give the steps to do, in order.")) }
        if n > Limits.steps {
            return .answer(refused("unsupported", ["steps": n],
                                   "At most \(Limits.steps) steps at a time: send the first \(Limits.steps), then the rest."))
        }
        var kinds: [StepKind] = []
        var steps: [[String: Any]] = []
        for (i, s) in list.enumerated() {
            let step = JSON.unwrap(s) as? [String: Any]
            var kindWord = ""
            if let action = step?["action"] as? String {
                kindWord = nameKey(action)
                if kindWord.hasPrefix("page_") { kindWord = String(kindWord.dropFirst(5)) }
            }
            guard let step = step, let kind = StepKind(rawValue: kindWord) else {
                return .answer(refused("unsupported", ["step": i + 1],
                                       "Step \(i + 1) isn't one the guide does in steps: point, highlight, scroll, click, fill, select or navigate. Read on its own."))
            }
            kinds.append(kind)
            var args: [String: Any] = [:]
            // A step brings no note: the next one would take it away before it is read.
            for (k, v) in step where k != "action" && k != "note" { args[k] = v }
            steps.append(args)
        }
        return .steps(kinds: kinds, steps: steps)
    }

    /// The most a step may take: reaching its element, a press, the typing, reading back, and a scroll when it is out of
    /// view.
    static func stepCostMs(_ kind: StepKind, reach: Double, offscreen: Bool) -> Double {
        var ms = kind == .navigate ? 400 : kind == .highlight || kind == .scroll ? 300 : reach + 120
        if kind == .click || kind == .select || kind == .fill { ms += Motion.pressMs }
        if kind == .fill { ms += Double(Motion.typeAllMs) }
        if kind == .select || kind == .fill { ms += Motion.settleMs }
        if offscreen && kind != .navigate { ms += 1000 }
        return ms
    }

    /// Whether step k (from 0) may start: the first always; a later one while it, plus the worst overrun so far, fits.
    static func stepFits(_ k: Int, elapsedMs: Double, costMs: Double, overMs: Double) -> Bool {
        k == 0 || elapsedMs + costMs + overMs <= Steps.budgetMs
    }

    struct StepLine {
        var step: Int
        var action: StepKind
        var status: String
        var ref: String? = nil
        var name: String? = nil
        var to: String? = nil
        var reason: String? = nil
        var message: String? = nil

        var json: [String: Any] {
            var o: [String: Any] = ["step": step, "action": action.rawValue, "status": status]
            if let v = ref { o["ref"] = v }
            if let v = name { o["name"] = v }
            if let v = to { o["to"] = v }
            if let v = reason { o["reason"] = v }
            if let v = message { o["message"] = v }
            return o
        }
    }

    /// One step's line in the answer.
    static func stepLine(_ k: Int, _ kind: StepKind, _ r: GraineActionResult?) -> StepLine {
        let d = r?.data ?? [:]
        var line = StepLine(step: k + 1, action: kind, status: r?.status.rawValue ?? "error")
        func text(_ key: String) -> String? {
            guard let s = d[key] as? String, !s.isEmpty else { return nil }
            return s
        }
        line.ref = text("ref")
        line.name = text("name")
        line.to = text("to")
        line.reason = text("reason")
        if let m = r?.message, !m.isEmpty { line.message = m }
        return line
    }

    private static func span(_ a: Int, _ b: Int) -> String {
        a == b ? "step \(a)" : "steps \(a)\u{2013}\(b)"
    }

    /// Why the steps ended (nil: all done).
    enum StepsEnd: String {
        case left, time, taken, late, stopped
    }

    /// The whole answer to page_steps: what was done, why it stopped, what is left — the website's words, with a screen.
    static func stepsAnswer(_ n: Int, _ done: [StepLine], _ why: StepsEnd?, at: Int, _ r: GraineActionResult?) -> GraineActionResult {
        var said: [String] = []
        var okCount = 0
        for line in done where line.status == "ok" {
            okCount += 1
            if let m = line.message { said.append(m) }
        }
        var left: [Int] = []
        var i = why == .late ? done.count + 1 : at + (why == .stopped ? 1 : 0)
        while i < n {
            left.append(i + 1)
            i += 1
        }
        var data: [String: Any] = ["steps": done.map(\.json), "done": okCount, "of": n]
        if !left.isEmpty { data["left"] = left }
        var tail = ""
        if let first = left.first, let last = left.last {
            let words = span(first, last)
            tail = " " + words.prefix(1).uppercased() + words.dropFirst() + (left.count > 1 ? " weren't" : " wasn't") + " done."
        }
        let joined = said.joined(separator: " ")
        guard let why = why else { return ok(data, (n == 1 ? "Done. " : "Did all \(n) steps. ") + joined) }
        switch why {
        case .left:
            return ok(data, "\(joined) Step \(at) may open another screen, so the rest wait for it.\(tail)")
        case .time:
            return ok(data, "Did \(span(1, at)) of \(n): \(joined)\(tail) Send them in another page_steps.")
        case .taken:
            data["reason"] = "taken_over"
            let lead = okCount > 0 ? "Did \(span(1, okCount)): \(joined) Then the" : "The"
            return GraineActionResult(status: .refused, message: "\(lead) person took over the screen (a touch of their own).\(tail) Ask them before going on.", data: data)
        case .late:
            data["reason"] = "late"
            let lead = okCount > 0 ? joined + " " : ""
            return GraineActionResult(
                status: .error,
                message: "\(lead)Step \(done.count + 1) was still going when the time ran out \u{2014} check the screen before going on.\(tail)",
                data: data
            )
        case .stopped:
            if let reason = r?.data["reason"] as? String, !reason.isEmpty { data["reason"] = reason } else { data["reason"] = "failed" }
            let lead = okCount > 0 ? "Did \(span(1, at)): \(joined) " : ""
            let because = (r?.message).flatMap { $0.isEmpty ? nil : $0 } ?? "it couldn't be done."
            return GraineActionResult(status: r?.status ?? .error, message: "\(lead)Stopped at step \(at + 1): \(because)\(tail)", data: data)
        }
    }

    /// After a step that may take the person to another screen (an opened screen, or a tap on a link or a route), the rest wait.
    static func stepMayLeave(_ kind: StepKind, _ t: Target?) -> Bool {
        if kind == .navigate { return true }
        guard kind == .click, let t = t else { return false }
        return t.role == .link || (t.route?.hasPrefix("/") ?? false)
    }
}
