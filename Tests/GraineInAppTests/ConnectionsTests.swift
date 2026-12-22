import Foundation
import Network
import Testing
@testable import GraineInApp

/*
 * WHICH CONNECTION A REQUEST GOES ON (URLSessionCallNetwork), with real ones: a
 * small server on this Mac that says which of its connections it answered on,
 * and can go silent on every one it has, as a network that let go of them does.
 */

/// Answers each request with the number of the connection it came on.
private final class CountingServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "ai.graine.tests.server")
    private var connections: [NWConnection] = []
    private var silentUpTo = 0
    let url: URL

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        // Set before it starts: the queue is the only one that reads what it writes.
        var accept: ((NWConnection) -> Void)?
        listener.newConnectionHandler = { accept?($0) }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success, let port = listener.port else { throw URLError(.cannotConnectToHost) }
        // Built, so no address is written into the package as text.
        var parts = URLComponents()
        parts.scheme = "http"
        parts.host = "127.0.0.1"
        parts.port = Int(port.rawValue)
        parts.path = "/api/embed/ticket"
        url = parts.url!
        queue.sync {
            accept = { [weak self] connection in
                guard let self = self else { return connection.cancel() }
                self.connections.append(connection)
                let number = self.connections.count
                connection.start(queue: self.queue)
                self.read(connection, number, Data())
            }
        }
    }

    /// Every connection there is goes silent: what is sent on it is never answered. New ones are answered.
    func goSilent() { queue.sync { silentUpTo = connections.count } }
    var count: Int { queue.sync { connections.count } }
    func stop() { queue.sync { listener.cancel(); connections.forEach { $0.cancel() } } }

    private func read(_ connection: NWConnection, _ number: Int, _ had: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, done, error in
            guard let self = self, let data = data, error == nil else { return }
            var bytes = had + data
            if let end = bytes.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: bytes[..<end.lowerBound], as: UTF8.self).lowercased()
                let length = head.components(separatedBy: "\r\n").first { $0.hasPrefix("content-length:") }
                    .flatMap { Int($0.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) } ?? 0
                if bytes.distance(from: end.upperBound, to: bytes.endIndex) >= length {
                    bytes = Data(bytes[(end.upperBound + length)...])
                    if number > self.silentUpTo {
                        let body = "\(number)"
                        let answer = "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: \(body.utf8.count)\r\n\r\n\(body)"
                        connection.send(content: Data(answer.utf8), completion: .contentProcessed { _ in })
                    }
                }
            }
            if !done { self.read(connection, number, bytes) }
        }
    }
}

@Suite struct ConnectionsTests {
    /// The clock the network reads, moved by the test.
    private final class Clock: @unchecked Sendable { var now = Date(timeIntervalSince1970: 1_000_000) }

    /// How patient the next request is: as in an app, but for the one a test means to lose — so a busy Mac loses no other.
    private final class Waits: @unchecked Sendable { var next = 1.0 }

    private typealias Post = (URL, Data, @escaping (Int, Data?, [String: String]) -> Void) -> Void

    /// One POST: the number of the connection it was answered on; nil when there was no answer.
    private func ask(_ url: URL, _ post: Post) async -> Int? {
        await withCheckedContinuation { back in
            post(url, Data("{}".utf8)) { status, data, _ in
                back.resume(returning: status == 200 ? data.flatMap { Int(String(decoding: $0, as: UTF8.self)) } : nil)
            }
        }
    }

    @Test func theRequestsOfOneMomentShareTheirConnection() async throws {
        let server = try CountingServer(), clock = Clock()
        defer { server.stop() }
        let network = URLSessionCallNetwork(clock: { clock.now })
        #expect(await ask(server.url, network.postWithHeaders) == 1)
        clock.now += URLSessionCallNetwork.reuse - 1
        #expect(await ask(server.url, network.postWithHeaders) == 1)
        #expect(server.count == 1)
    }

    @Test func aConnectionThatHasRestedIsNotUsedAgain() async throws {
        let server = try CountingServer(), clock = Clock()
        defer { server.stop() }
        let network = URLSessionCallNetwork(clock: { clock.now })
        #expect(await ask(server.url, network.postWithHeaders) == 1)
        clock.now += URLSessionCallNetwork.reuse
        #expect(await ask(server.url, network.postWithHeaders) == 2)
        #expect(await ask(server.url, network.postWithHeaders) == 2, "which the next shares")
        clock.now -= 3_600
        #expect(await ask(server.url, network.postWithHeaders) == 3, "the phone's clock put back: how long it rested cannot be told")
        // The agent's settings, patiently, go by the same rule.
        #expect(await ask(server.url, network.postPatiently) == 4)
        #expect(await ask(server.url, network.postPatiently) == 4)
        clock.now += URLSessionCallNetwork.reuse
        #expect(await ask(server.url, network.postPatiently) == 5)
    }

    @Test func aTappedCallTakesTheConnectionThereIsWhateverItsAge() async throws {
        let server = try CountingServer(), clock = Clock()
        defer { server.stop() }
        let network = URLSessionCallNetwork(clock: { clock.now })
        #expect(await ask(server.url, network.postAtTap) == 1)
        clock.now += 240
        #expect(await ask(server.url, network.postAtTap) == 1, "no handshake at the tap")
        #expect(await ask(server.url, network.postWithHeaders) == 2, "and the next request makes its own, as ever")
    }

    @Test func aRequestThatGotNoAnswerTakesTheOthersAlong() async throws {
        let server = try CountingServer(), clock = Clock(), waits = Waits()
        defer { server.stop() }
        let network = URLSessionCallNetwork(clock: { clock.now }, waits: { waits.next })
        #expect(await ask(server.url, network.postWithHeaders) == 1)
        #expect(await ask(server.url, network.postPatiently) == 2)
        server.goSilent()
        waits.next = 0.03
        #expect(await ask(server.url, network.postWithHeaders) == nil)
        waits.next = 1
        #expect(await ask(server.url, network.postWithHeaders) == 3, "the very next is answered, on a new one")
        #expect(await ask(server.url, network.postPatiently) == 4, "what was made before it is not trusted either")
        #expect(await ask(server.url, network.postAtTap) == 3)
    }

    @Test func aHostThatRefusesIsNoReasonToDoubtTheOthers() async throws {
        let server = try CountingServer(), gone = try CountingServer()
        defer { server.stop() }
        gone.stop()
        let network = URLSessionCallNetwork()
        #expect(await ask(server.url, network.postWithHeaders) == 1)
        #expect(await ask(gone.url, network.postWithHeaders) == nil)
        #expect(await ask(server.url, network.postWithHeaders) == 1, "one agent's server is down, another's is not")
    }

    @Test func oneMadeNewIsNewAndItsTwinsLateEndLeavesItAlone() async throws {
        let server = try CountingServer(), clock = Clock(), waits = Waits()
        defer { server.stop() }
        let network = URLSessionCallNetwork(clock: { clock.now }, waits: { waits.next })
        #expect(await ask(server.url, network.postWithHeaders) == 1)
        server.goSilent()
        waits.next = 0.05
        let (answers, answered) = AsyncStream.makeStream(of: Int.self)
        network.postWithHeaders(server.url, body: Data("{}".utf8)) { status, _, _ in answered.yield(status) }
        waits.next = 1
        #expect(await ask(server.url, network.postAfresh) == 2)
        #expect(await answers.first { _ in true } == 0, "no answer")
        #expect(await ask(server.url, network.postWithHeaders) == 2, "its connection is good, and used")
    }

    @Test func theRunningRequestsOfASessionLetGoOfAreFinished() async throws {
        let server = try CountingServer()
        defer { server.stop() }
        let network = URLSessionCallNetwork()
        // Many at once, every other one letting go of the session the rest are on: all are answered, none is cut off.
        let answered = await withTaskGroup(of: Int?.self) { group in
            for n in 0..<40 {
                group.addTask { await self.ask(server.url, n.isMultiple(of: 2) ? network.postAfresh : network.postWithHeaders) }
            }
            return await group.reduce(into: 0) { sum, one in if one != nil { sum += 1 } }
        }
        #expect(answered == 40)
    }
}

/// Requests answered when the test says, first and second told apart.
private final class HeldNetwork: CallNetwork {
    private(set) var asked: [String] = []
    /// Whose answer each request is, let go of once given — as URLSession does.
    private var answers: [((Int, Data?, [String: String]) -> Void)?] = []

    func post(_ url: URL, body: Data, completion: @escaping (Int, Data?) -> Void) { postWithHeaders(url, body: body) { s, d, _ in completion(s, d) } }
    func postWithHeaders(_ url: URL, body: Data, completion: @escaping (Int, Data?, [String: String]) -> Void) { asked.append("recent"); answers.append(completion) }
    func postAtTap(_ url: URL, body: Data, completion: @escaping (Int, Data?, [String: String]) -> Void) { asked.append("kept"); answers.append(completion) }
    func postAfresh(_ url: URL, body: Data, completion: @escaping (Int, Data?, [String: String]) -> Void) { asked.append("new"); answers.append(completion) }
    func openSocket(_ url: URL, protocols: [String], events: CallSocketEvents) -> CallSocket { fatalError("no socket here") }

    func answer(_ request: Int, _ status: Int) {
        let hear = answers[request]
        answers[request] = nil
        hear?(status, Data("\(request)".utf8), ["retry-after": "\(request)"])
    }
}

@Suite struct AskTwiceTests {
    private let network = HeldNetwork()
    private let scheduler = ManualScheduler()
    private let url = URL(string: "https://www.graine.ai/api/embed/ticket")!

    private final class Heard { var answers: [String] = []; var again = 0 }

    private func ask(tapped: Bool = false) -> Heard {
        let heard = Heard()
        AskTwice(network, scheduler, again: { heard.again += 1 }).post(url, body: Data("{}".utf8), tapped: tapped) { status, data, headers in
            heard.answers.append("\(status) of \(data.map { String(decoding: $0, as: UTF8.self) } ?? "-"), \(headers["retry-after"] ?? "-")")
        }
        return heard
    }

    @Test func anAnswerInTimeIsTheAnswerWhateverItSays() {
        for (n, status) in [200, 401, 403, 429, 500, 503].enumerated() {
            let heard = ask()
            scheduler.advance(1.4)
            network.answer(n, status)
            scheduler.advance(60)
            #expect(heard.answers == ["\(status) of \(n), \(n)"])
            #expect(heard.again == 0)
        }
        #expect(network.asked == Array(repeating: "recent", count: 6))
        #expect(scheduler.waiting == 0, "no timer left behind")
    }

    @Test func aTappedCallsFirstTakesTheConnectionThereIs() {
        _ = ask(tapped: true)
        scheduler.advance(1.5)
        #expect(network.asked == ["kept", "new"])
    }

    @Test func withNoAnswerItIsAskedOnceMoreAndTheFirstAnswerCounts() {
        let heard = ask()
        scheduler.advance(1.49)
        #expect(network.asked == ["recent"])
        scheduler.advance(0.01)
        #expect(network.asked == ["recent", "new"])
        #expect(heard.again == 1)
        scheduler.advance(60)
        #expect(network.asked.count == 2, "once more, and no more")
        network.answer(1, 200)
        #expect(heard.answers == ["200 of 1, 1"])
        network.answer(0, 200)
        #expect(heard.answers.count == 1, "the other's is nobody's")
    }

    @Test func aFirstThatWasOnlySlowIsAsGood() {
        let heard = ask()
        scheduler.advance(1.5)
        network.answer(0, 200)
        network.answer(1, 200)
        #expect(heard.answers == ["200 of 0, 0"])
    }

    @Test func oneThatFailsWhileTheOtherIsOnItsWayDecidesNothing() {
        for (dead, alive) in [(0, 1), (3, 2)] {
            let heard = ask()
            scheduler.advance(1.5)
            network.answer(dead, 0)
            #expect(heard.answers.isEmpty)
            network.answer(alive, 200)
            #expect(heard.answers == ["200 of \(alive), \(alive)"])
        }
    }

    @Test func oneThatFailsAtOnceIsNotSentAgain() {
        let heard = ask()
        network.answer(0, 0)
        scheduler.advance(60)
        #expect(network.asked == ["recent"], "the phone has no network, and said so")
        #expect(heard.answers == ["0 of 0, 0"])
        // Both lost: that is the answer, once.
        let both = ask()
        scheduler.advance(1.5)
        network.answer(1, 0)
        network.answer(2, 0)
        #expect(both.answers == ["0 of 2, 2"])
    }

    @Test func nothingIsKeptOnceItIsOver() {
        weak var gone: AskTwice?
        do {
            let one = AskTwice(network, scheduler)
            one.post(url, body: Data()) { _, _, _ in }
            gone = one
        }
        #expect(gone != nil)
        network.answer(0, 200)
        scheduler.advance(2)
        #expect(gone == nil)
    }
}
