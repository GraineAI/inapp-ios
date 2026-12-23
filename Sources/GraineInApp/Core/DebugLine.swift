import Foundation

/**
 * WHAT THE DEBUG LOG SHOWS OF A MESSAGE — enough to see what happened, never
 * what was said and never a value. A log is copied into tickets and mails, so
 * the words of a conversation and an app's own data have no place in it.
 *
 * One rule for every SDK: sdk/contract/debug-log.json describes it and holds
 * the cases each SDK runs.
 */
enum DebugLine {
    static let shown: Set<String> = ["action_id", "active", "code", "connected", "connecting", "continued", "event", "kept", "live", "memory", "mode", "muted", "ok", "online", "purpose", "reason", "requested", "role", "stage", "state", "status", "transport", "version", "widget_id"]
    static let objects: [String: Set<String>] = [
        "action": ["action_id", "name"],
        "error": ["code", "reason", "status"],
        "event": ["name"],
        "sample": ["quality"],
        "widget": ["component", "kind", "widget_id"],
    ]
    static let ownMessages: Set<String> = ["error", "graine:transport"]
    static let consoleMarkers = ["[YOU interim] ", "[YOU final] ", "[AGENT] ", "[transcript]\n"]

    /// A message as it arrived: its type and its fields.
    static func of(_ raw: String) -> String {
        guard let object = JSON.object(from: raw) else { return text(raw) }
        return "\(object["type"] as? String ?? "") \(fields(object))".trimmingCharacters(in: .whitespaces)
    }

    /// A message's fields, without its type.
    static func fields(_ message: [String: Any]) -> String {
        // Through JSON first: a message on its way out may still hold Swift values.
        guard let m = JSON.object(from: JSON.string(from: message)) else { return "" }
        let own = ownMessages.contains(m["type"] as? String ?? "")
        return m.keys.filter { $0 != "type" }.sorted().map { key -> String in
            if own, key == "message", let said = m[key] as? String { return "\(key)=\(said.prefix(200))" }
            if let inside = objects[key], let object = m[key] as? [String: Any] {
                let parts = object.keys.sorted().map { name -> String in
                    let show = inside.contains(name) || (key == "sample" && !(object[name] is String))
                    return "\(name)=\(value(object[name], show))"
                }
                return "\(key)={\(parts.joined(separator: ", "))}"
            }
            return "\(key)=\(value(m[key], shown.contains(key)))"
        }.joined(separator: " ")
    }

    /// A line of the voice engine's console: one that carries speech keeps its marker and the length.
    static func console(_ line: String) -> String {
        for marker in consoleMarkers {
            if let at = line.range(of: marker) { return line[..<at.upperBound] + text(String(line[at.upperBound...])) }
        }
        return line
    }

    private static func value(_ v: Any?, _ show: Bool) -> String {
        switch v {
        case nil, is NSNull: return "null"
        case let s as String: return show && isWord(s) ? s : text(s)
        case let n as NSNumber:
            // A JSON boolean is an NSNumber too: only its type says which it is.
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return show ? (n.boolValue ? "true" : "false") : "boolean" }
            return show ? n.stringValue : "number"
        case let list as [Any]: return "list(\(list.count))"
        case let object as [String: Any]: return "{\(object.keys.sorted().joined(separator: ", "))}"
        default: return "value"
        }
    }

    private static func text(_ s: String) -> String { "text(\(s.utf16.count))" }

    private static func isWord(_ s: String) -> Bool {
        (1...64).contains(s.utf8.count) && s.utf8.allSatisfy {
            (0x61...0x7A).contains($0) || (0x41...0x5A).contains($0) || (0x30...0x39).contains($0) || "_.:+-".utf8.contains($0)
        }
    }
}
