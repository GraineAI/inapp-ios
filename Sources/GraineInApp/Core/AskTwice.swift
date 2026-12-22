import Foundation

/**
 * ASKED ONCE MORE WHEN NO ANSWER COMES — for what a conversation waits on and
 * may be sent twice: a ticket nobody uses lapses by itself. A request the
 * network lost is not heard of for ten seconds, and all that while the customer
 * reads "Connecting". So with no answer in `after` the same goes once more, on a
 * connection of its own, and the first answer is the one, whatever it says; the
 * other's is nobody's. One that fails before then is not sent again: the phone
 * has no network, and said so. A WebRTC call's credential is asked for by the
 * same rule (GraineInAppRTC, askAgain). Foundation only.
 */
final class AskTwice {
    typealias Answer = (Int, Data?, [String: String]) -> Void

    /// As a call's credential: a ticket is answered in well under a second.
    static let after: Double = 1.5
    /// For who has no scheduler of their own: the page's tickets.
    static let clock: CallScheduler = DispatchCallScheduler(queue: DispatchQueue(label: "ai.graine.ticket", qos: .userInitiated))

    private let network: CallNetwork
    private let scheduler: CallScheduler
    private let again: () -> Void
    private let lock = NSLock()
    /// Whose answer it is; nil once it was given.
    private var completion: Answer?
    /// Requests still on their way.
    private var waiting = 1
    private var timer: CallTimer?

    init(_ network: CallNetwork, _ scheduler: CallScheduler, again: @escaping () -> Void = {}) {
        self.network = network
        self.scheduler = scheduler
        self.again = again
    }

    /// One request, once per instance. `tapped`: for a call the customer has tapped, whose first takes the connection there is.
    func post(_ url: URL, body: Data, tapped: Bool = false, completion: @escaping Answer) {
        lock.lock()
        self.completion = completion
        // It holds this instance, and this instance it, until one of them is over: let go of in both (`timer = nil`).
        timer = scheduler.after(AskTwice.after) { [self] in
            lock.lock()
            timer = nil
            let unanswered = self.completion != nil
            if unanswered { waiting += 1 }
            lock.unlock()
            guard unanswered else { return }
            again()
            network.postAfresh(url, body: body, completion: heard)
        }
        lock.unlock()
        if tapped { network.postAtTap(url, body: body, completion: heard) } else { network.postWithHeaders(url, body: body, completion: heard) }
    }

    /// An answer is the answer; a failure is, when no other is on its way.
    private func heard(_ status: Int, _ data: Data?, _ headers: [String: String]) {
        lock.lock()
        waiting -= 1
        let answer = status != 0 || waiting == 0 ? completion : nil
        let pending = answer == nil ? nil : timer
        if answer != nil {
            completion = nil
            timer = nil
        }
        lock.unlock()
        pending?.cancel()
        answer?(status, data, headers)
    }
}
