import Foundation

/**
 * A CONVERSATION'S TICKET, ASKED AS APP-IDENTITY.md SAYS — for the chat
 * (`mode: "text"`) and the native call on the voice socket alike:
 *
 *   before   what is worth waiting for, waited for (10 s at most): a proof of
 *            the app the agent requires, an identity token about to expire,
 *            one the app has not given yet (not when answering a ring)
 *   sealed   the body leaves with the app's declaration and, inside
 *            `identity`, the token and pass for exactly that value
 *   twice    with no answer in 1.5 s the same goes once more, on a connection
 *            of its own, and the first answer counts (`AskTwice`)
 *   heard    the answer's `verification` is kept (the passes, the public state)
 *   cured    `app_not_verified` / `identity_unverified`: the app proven or the
 *            token refreshed, and the ticket asked once more
 *   refused  the agent's own refusal of the app or the user ends there — the
 *            conversation does not open, and never on the direct socket,
 *            which would be refused the same way
 *
 * Anything else that is not a ticket is for who asked: a deployment that gives
 * none (503, no such route) is reached on the direct socket, and a chat with
 * none for now (`notNow`) tries again. Foundation only.
 */
enum ConversationTicket {
    enum Outcome {
        case ticket(ticket: String, wsUrl: String)
        /// No ticket: a 503 "no gateway here", another answer that carries none, or (0) no answer at all.
        case direct(status: Int)
        /// The agent refused this app or this user, or Graine the server token, the key or the bot check: the conversation does not open.
        case refused(GraineServiceError)
    }

    /// The refusals that are about the app or the user: never answered by the direct socket.
    static let securityCodes: Set<String> = ["app_not_allowed", "app_not_verified", "identity_unverified"]

    /**
     * No ticket for now — no answer at all (0), a busy server (429) or one in
     * trouble — and why, in the developer's words; nil for one that gives none
     * (503, no such route), whose conversations open on the direct socket. A
     * chat's try fails with it and the reconnect ladder asks again: Graine
     * refuses the direct socket without a ticket's proof, so it was one more
     * wait for a certain no — and, under load, one more connection for nothing.
     */
    static func notNow(_ status: Int) -> String? {
        switch status {
        case 0: return "Graine did not answer."
        case 429: return "Graine is busy right now."
        case 503: return nil
        case 500...: return "Graine could not start the chat (HTTP \(status))."
        default: return nil
        }
    }

    /**
     * `fields` is read at each attempt (a retry carries the cured proof).
     * `answering`: the ticket of a ring the customer answered — it never waits
     * for an identity token the app has not given. `tapped`: a call's — its
     * first request takes the connection there is. `again` hears that the ticket
     * is asked for once more. `done` once, on any thread.
     */
    static func ask(
        url: URL,
        fields: @escaping () -> [(String, WireJSON)],
        security: EmbedProof?,
        answering: Bool = false,
        tapped: Bool = false,
        tokens: ClientTokens? = nil,
        network: CallNetwork,
        scheduler: CallScheduler = AskTwice.clock,
        again: @escaping () -> Void = {},
        done: @escaping (Outcome) -> Void
    ) {
        func attempt(cured: Bool) {
            let built = fields()
            let body = Data(WireJSON.object(EmbedSeal.seal(built, security)).text.utf8)
            // Inside the seal, the agent's server token: a new connection waits for a usable one, and a refusal a
            // fresh one can lift goes once more (ClientTokenWire, CLIENT-TOKENS.md §2.2).
            ClientTokenWire.post(tokens, body: body, newConnection: true, send: { json, answer in
                AskTwice(network, scheduler, again: again).post(url, body: json, tapped: tapped, completion: answer)
            }) { status, data, headers in
                let parsed = JSON.object(from: data)
                security?.heard(status: status, body: parsed, identityValue: EmbedSeal.identityValue(built))
                if (200...299).contains(status), let ticket = JSON.nonEmpty(parsed?["ticket"]), let ws = JSON.nonEmpty(parsed?["wsUrl"]) {
                    return done(.ticket(ticket: ticket, wsUrl: ws))
                }
                // Refused for the server token, the key or the bot check: final — the direct socket would only be another way past it.
                if let refusal = ClientTokenRules.refusal(status: status, body: data) { return done(.refused(refusal)) }
                guard status != 0, !(200...299).contains(status), let word = JSON.nonEmpty(parsed?["code"]),
                      securityCodes.contains(word.lowercased()) else { return done(.direct(status: status)) }
                let error = GraineServiceError.from(status: status, body: parsed, headers: headers)
                guard !cured, error.code != .appNotAllowed, let security = security else { return done(.refused(error)) }
                security.cure(error) { retry in
                    if retry { attempt(cured: true) } else { done(.refused(error)) }
                }
            }
        }
        guard let security = security else { return attempt(cured: false) }
        security.beforeConversation(answering: answering) { attempt(cured: false) }
    }
}
