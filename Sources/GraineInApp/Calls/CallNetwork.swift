import Foundation

/**
 * The call's network on URLSession: the ticket POST and the voice WebSocket
 * (`URLSessionWebSocketTask`, with the ticket in the subprotocol header).
 * Foundation only — the same code runs on a phone and in the Mac's live test.
 *
 * No `Origin` header is sent, as for every in-app call: the agent's Allowed
 * domains must contain `app://`.
 *
 * WHICH CONNECTION A REQUEST GOES ON. A URLSession keeps a finished request's
 * connection for the next one. One that has rested may be dead without the
 * phone knowing — the network in between let go of it and told nobody — and a
 * request put on it is sent and never answered, which is not heard of until its
 * time runs out. (22 December 2026, on Android: a chat opened two minutes after
 * its app took 33 seconds, three dead connections one after the other. A new one
 * answered in one. Measured on that network the same day, fifteen seconds' rest
 * was enough.) So a session is used for `reuse` and then let go of, with what it
 * kept; and a request that got no answer takes every session made before it along.
 */
final class URLSessionCallNetwork: CallNetwork {
    /// How long a session is used again: the requests of one moment — the app opening, a conversation starting —
    /// share its connections; an older one costs less to make again (a tenth of a second) than to trust.
    static let reuse: TimeInterval = 10

    /// How long a request may take: a call's or a chat's, or — on a slow network — the agent's settings
    /// (15 s without a byte, 30 s in all: what the session always had).
    private enum Patience {
        case conversation, settings
        var silence: TimeInterval { self == .settings ? 15 : 10 }
        var whole: TimeInterval { self == .settings ? 30 : 15 }
    }

    /// Which connection a request goes on.
    private enum Line {
        /// One of a session made a moment ago (`reuse`), else a new one. Every request but the two below.
        case recent
        /// Whatever there is, else a new one: what a tapped call asks first — a tap waits for no handshake it need not.
        case kept
        /// A new one, always: for a request whose twin got no answer.
        case new
    }

    /// One URLSession — so the connections it keeps — since when, and the how-manieth.
    private struct Made {
        let session: URLSession
        let since: Date
        let number: Int
    }

    private let lock = NSLock()
    private var sessions: [Patience: Made] = [:]
    private var made = 0
    /// The wall clock: it goes on while the phone sleeps, as a connection's rest does.
    private let clock: () -> Date
    /// What the waits of `Patience` are multiplied by, read at each request: a test is impatient with the one it means to lose.
    private let waits: () -> Double

    init(clock: @escaping () -> Date = { Date() }, waits: @escaping () -> Double = { 1 }) {
        self.clock = clock
        self.waits = waits
    }

    deinit {
        sessions.values.forEach { $0.session.finishTasksAndInvalidate() }
    }

    func postPatiently(_ url: URL, body: Data, completion: @escaping (Int, Data?, [String: String]) -> Void) {
        send(url, body: body, .settings, on: .recent, completion: completion)
    }

    func post(_ url: URL, body: Data, completion: @escaping (Int, Data?) -> Void) {
        postWithHeaders(url, body: body) { status, data, _ in completion(status, data) }
    }

    func postWithHeaders(_ url: URL, body: Data, completion: @escaping (Int, Data?, [String: String]) -> Void) {
        send(url, body: body, .conversation, on: .recent, completion: completion)
    }

    func postAtTap(_ url: URL, body: Data, completion: @escaping (Int, Data?, [String: String]) -> Void) {
        send(url, body: body, .conversation, on: .kept, completion: completion)
    }

    func postAfresh(_ url: URL, body: Data, completion: @escaping (Int, Data?, [String: String]) -> Void) {
        send(url, body: body, .conversation, on: .new, completion: completion)
    }

    private func send(_ url: URL, body: Data, _ patience: Patience, on line: Line,
                      completion: @escaping (Int, Data?, [String: String]) -> Void) {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: patience.silence * waits())
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        lock.lock()
        defer { lock.unlock() }
        // Made and started under the lock: a session let go of meanwhile takes no new request (it would raise).
        let session = self.session(patience, line)
        let newest = made
        session.dataTask(with: request) { [weak self] data, response, error in
            if let error = error {
                // No answer. (A host that refuses or is not found has said so: it is no reason to doubt the others'.)
                let why = (error as? URLError)?.code
                if why == .timedOut || why == .networkConnectionLost { self?.lost(upTo: newest) }
                completion(0, nil, [:])
                return
            }
            let http = response as? HTTPURLResponse
            var headers: [String: String] = [:]
            for (name, value) in http?.allHeaderFields ?? [:] {
                if let n = name as? String, let v = value as? String { headers[n.lowercased()] = v }
            }
            completion(http?.statusCode ?? 0, data, headers)
        }.resume()
    }

    /// The session for a request on `line`. The one it replaces finishes what is on its way, then goes. Under the lock.
    private func session(_ patience: Patience, _ line: Line) -> URLSession {
        let now = clock()
        let current = sessions[patience]
        if let current = current {
            let age = now.timeIntervalSince(current.since)
            switch line {
            case .recent where age >= 0 && age < URLSessionCallNetwork.reuse: return current.session
            case .kept: return current.session
            default: break
            }
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = patience.silence * waits()
        configuration.timeoutIntervalForResource = patience.whole * waits()
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: configuration)
        made += 1
        sessions[patience] = Made(session: session, since: now, number: made)
        current?.session.finishTasksAndInvalidate()
        return session
    }

    /// A request got no answer: no session made up to `newest` is used again. One made since — for its twin — is.
    private func lost(upTo newest: Int) {
        lock.lock()
        defer { lock.unlock() }
        for (patience, made) in sessions where made.number <= newest {
            sessions[patience] = nil
            made.session.finishTasksAndInvalidate()
        }
    }

    func openSocket(_ url: URL, protocols: [String], events: CallSocketEvents) -> CallSocket {
        URLSessionCallSocket(url: url, protocols: protocols, events: events)
    }
}

/// One voice WebSocket. Reports opened once, then frames, then closed exactly once.
final class URLSessionCallSocket: NSObject, CallSocket, URLSessionWebSocketDelegate {
    private let events: CallSocketEvents
    private let lock = NSLock()
    private var finished = false
    private var session: URLSession!
    private var task: URLSessionWebSocketTask!

    init(url: URL, protocols: [String], events: CallSocketEvents) {
        self.events = events
        super.init()
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.name = "ai.graine.calls.socket"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        // The session holds its delegate strongly until invalidated — done in `finish`.
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: queue)
        task = protocols.isEmpty ? session.webSocketTask(with: url) : session.webSocketTask(with: url, protocols: protocols)
        // Agent frames are ~13 KB of base64; leave generous room.
        task.maximumMessageSize = 4 * 1024 * 1024
        task.resume()
        receive()
    }

    func send(_ text: String) {
        guard !isFinished else { return }
        task.send(.string(text)) { [weak self] error in
            if let error = error { self?.finish(byServer: false, detail: GraineInApp.describe(error)) }
        }
    }

    func close() {
        guard markFinished() else { return }
        task.cancel(with: .normalClosure, reason: nil)
        session.finishTasksAndInvalidate()
    }

    private func receive() {
        task.receive { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let message):
                switch message {
                case .string(let text): self.deliver(text)
                case .data(let data): if let text = String(data: data, encoding: .utf8) { self.deliver(text) }
                @unknown default: break
                }
                self.receive()
            case .failure(let error):
                self.finish(byServer: false, detail: GraineInApp.describe(error))
            }
        }
    }

    private func deliver(_ text: String) {
        guard !isFinished else { return }
        events.received(text)
    }

    // MARK: - URLSessionWebSocketDelegate

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        guard !isFinished else { return }
        events.opened()
    }

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
        reason: Data?
    ) {
        let why = reason.flatMap { String(data: $0, encoding: .utf8) }.flatMap { $0.isEmpty ? nil : $0 }
        finish(byServer: true, detail: why ?? "closed (\(closeCode.rawValue))", code: closeCode.rawValue)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let http = (task.response as? HTTPURLResponse)?.statusCode
        let detail: String
        if let status = http, status >= 400 {
            detail = "The conversation was refused (\(status))."
        } else if let error = error {
            detail = GraineInApp.describe(error)
        } else {
            detail = "The connection closed."
        }
        finish(byServer: false, detail: detail)
    }

    // MARK: - Once

    private var isFinished: Bool {
        lock.lock()
        defer { lock.unlock() }
        return finished
    }

    /// True for the first caller only.
    private func markFinished() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if finished { return false }
        finished = true
        return true
    }

    private func finish(byServer: Bool, detail: String?, code: Int? = nil) {
        guard markFinished() else { return }
        // A close frame can arrive just before the error that ends the task: its code still goes with it (read before
        // the cancel), so a reader that tells one close from another — the chat's 4408 and 4410 — is not misled.
        let code = code ?? (task.closeCode == .invalid ? nil : task.closeCode.rawValue)
        task.cancel()
        session.finishTasksAndInvalidate()
        events.closed(byServer, detail, code)
    }
}
