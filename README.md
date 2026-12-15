# GraineInApp for iOS

The Graine in-app agent for native iOS (Swift, iOS 15+, no dependencies). The
agent sees the screen you describe, acts through actions you register, draws
components, and talks by voice. The call runs in a page Graine hosts, inside a
1×1 invisible `WKWebView` this SDK owns, so every audio fix (TURN relay, media
watchdog, WebSocket fallback) reaches your app without a release. Phone-style
calls on CallKit and VoIP pushes run natively instead — see
[Calls](#calls-callkit--voip-push).

## Install

In Xcode: **File → Add Package Dependencies…**, enter
`https://github.com/GraineAI/inapp-ios`, and add the `GraineInApp` library to
your app target. In a `Package.swift`:

```swift
.package(url: "https://github.com/GraineAI/inapp-ios", from: "0.15.10")
```

Integration guide: https://www.graine.ai/docs/in-app/ios

Add to `Info.plist`, because your app is the one asking for the microphone:

```xml
<key>NSMicrophoneUsageDescription</key>
<string>Used to talk to the in-app assistant.</string>
```

In the dashboard, add `app://` to the agent's **Allowed domains** (Embed &
Widgets). Without it, every session is refused with a 403 — unless the agent
lists your app under *Your apps* with *Only my apps* on, which needs no `app://`
([Secure your agent](#secure-your-agent-your-app-and-your-users)).

**App Store privacy.** The SDK ships a privacy manifest that declares the
required-reason APIs it calls — system uptime, for timing, and `UserDefaults`,
for its call settings — and no tracking; Xcode adds it to your app's privacy
report. What your app collects through the agent (the customer's voice, and
what you report to it) is yours to declare in your App Store privacy details.

## Set up once, at launch

```swift
import GraineInApp

@main
struct MyApp: App {
    init() {
        GraineInApp.configure(GraineConfig(
            baseUrl: "https://www.graine.ai",
            publishableKey: "pk_live_…",
            appVersion: "2.4.0",
            debug: false            // true in debug builds: bridge traffic + page console in the log
        ))
    }
    var body: some Scene { WindowGroup { RootView() } }
}
```

**On your own Graine install**, `baseUrl` is your install's dashboard address
(`https://agents.example.com`), in every `GraineConfig` — every named agent's
too. The SDK then opens conversations only where your install says: if its
answer names no conversation address (`wsHost`), the chat or call does not
open and says why — it never falls back to Graine's cloud. On Graine's cloud
keep `https://www.graine.ai`.

## Several agents in one app

Configure each agent under a name, with its own publishable key, and hand the
one a screen talks to to its views:

```swift
GraineInApp.configure(GraineConfig(baseUrl: "https://www.graine.ai", publishableKey: "pk_live_support…"))       // the default
GraineInApp.configure(GraineConfig(baseUrl: "https://www.graine.ai", publishableKey: "pk_live_sales…"), name: "sales")

GraineChatView(graine: GraineInApp.named("sales"))      // on Plans
GraineAgentBar()                                        // elsewhere: the default agent
GraineInApp.shared.calls.startCall(reason: "upgrade", agent: "sales")
```

Each agent has its own design, chat, voice bar, actions, and scheduling and
memory requests. The customer, the device and the screen are the app's:
`identify` on any agent identifies them for every agent (`identify(nil)` signs
out everywhere), and `setScreen`, `track` and taps reach every agent. One
conversation at a time across agents. A ring Graine sends rings with the
agent it is from.

## Tell it who and where

```swift
let graine = GraineInApp.shared
graine.identify(["name": user.firstName, "plan": user.plan])     // nil on sign-out
graine.setVariables(["app_version": "4.2.0"])                     // nil under a key removes it
graine.setScreen(GraineScreen(
    screen: "signup_email",
    title: "Your email address",
    journey: .init(name: "Sign-up", step: 2, of: 4),
    fields: [GraineField(name: "email", label: "Email", value: email, status: .invalid, error: "Not recognised")]
))
graine.track("otp_retry")                                          // context, never a nudge
```

Values are masked on the device (PAN, email, card, phone, Aadhaar) before they
leave it; report real values. `GraineMasking.addRule(pattern:token:)` adds your own.

A form that changes one field at a time can say just that:
`graine.updateField(GraineField(name: "email", value: email, status: .invalid))`,
`graine.removeField("otp")`, and `graine.clearScreen("signup_email")` in a
screen's teardown (it clears only if that screen is still the one described).
Taps on controls with an accessibility identifier (or a button's label) reach
the agent as `tap:<name>` — never a value — at most two a second
(`GraineConfig.captureTaps`, on by default); name a SwiftUI control with
`.graineTap("pay")`, or call `graine.tap("pay")`.

## Who the customer is, and memory

```swift
graine.identify(["user_id": user.id, "name": user.firstName])            // after sign-in and at every launch; memory on by default
graine.identify(["user_id": user.id], memory: false)                     // this customer: not remembered
graine.setMemory(true)                                                   // change their mind later
let kept = try await graine.memories()                                   // what the agent remembers about them
let deleted = try await graine.forgetMemory()                            // delete what the agent remembers about them
graine.identify(nil)                                                     // sign-out
```

The agent's **Who is the user?** setting (Agent → Memory, in the dashboard) names
the trait that says who the customer is — `user_id` unless you chose `email`,
`phone` or a custom trait. Send exactly that key, before the chat or a call
opens. Its value is sent only to identify the customer, never in the prompt's
variables or the screen context; Graine stores it so your team can see who each
conversation was with, and keeps memory under a one-way key made from it. A
placeholder (`"guest"`, `"null"`, a masked value) is nobody: that conversation
is anonymous and has no memory. The memory choice is remembered for each
customer on the device. `graine.installId` is this install's id, kept in the
Keychain through reinstalls.

**How memory reaches the agent.** At the start of each chat, Talk session or
call — in-app calls in both directions too — the agent gets what it remembers
about the customer: after its prompt for a prompt agent, in the flow's Briefing
(which every step reads) for a flow agent. During the conversation it looks
again only when the customer refers to an earlier one ("last time", "I told
you"). New facts are ready about a minute after a conversation ends.
`memory: false` keeps a customer out of memory entirely, from their next
conversation. What is kept, the settings and the prompt lines that make the
agent use it: https://www.graine.ai/docs/in-app/memory

## Secure your agent: your app and your users

Two protections, each turned on per agent in the dashboard (Agent → Embed &
Widgets → Install), each with a report-only stage before it refuses anyone:

- **Your apps** — which apps may use the agent's publishable key. The SDK
  declares your app on every request by itself (its bundle id and Team ID): list
  it under *Your apps* and turn on *Only my apps*. With *Require a verified
  app*, the app also proves it is yours with Apple's App Attest.
- **Verified users** — the identity you give with `identify` is proven by an
  identity token: an HMAC your server computes with the agent's user secret, or
  the ID token (JWT) of your own sign-in.

### Identify with a token

```swift
let graine = GraineInApp.shared

// After sign-in, and at every launch: the token your server issued for this user.
graine.identify(["user_id": user.id, "name": user.firstName], identityToken: tokens.graine)

// Your app refreshed the token itself:
graine.setIdentityToken(newToken)

// Or let the SDK ask when the token runs out — a JWT with less than a minute left
// before a conversation, an answer saying it expired, or a refused request (sent again once).
// Signed in without a token yet? For an agent that verifies users the SDK also asks before a
// conversation (or a request for the customer) while none is held, and waits up to 10 seconds:
graine.identityTokenRefresher = {
    try? await api.graineIdentityToken()   // nil keeps the token the SDK holds
}

graine.identify(nil)   // sign-out: the token, and Graine's pass for this user, go with them
```

For an HMAC token, your server computes HMAC-SHA256 over the identity value — the
value of the trait the agent's **Who is the user?** setting names, as you pass it
to `identify` — with the agent's user secret, and returns 64 hex characters (or
base64). The secret stays on your server: never ship it in the app.

The token is held in memory only and sent only with the identity it was given
for — never in prompt variables, the screen context, a URL or a log. Another
customer signing in, or `identify(nil)`, drops it in the same step; `identify`
with the same customer and no token keeps it. A conversation that has started is
never cut by a token expiring.

### Prove the app with App Attest

1. In Xcode, select your app target → **Signing & Capabilities** → **+
   Capability** → **App Attest**.
2. The entitlement's environment is `development` for builds Xcode installs and
   `production` for TestFlight and the App Store — Apple uses production for
   every distributed build, whatever the file says. Development builds are
   accepted only while the agent's *Allow development builds* is on.
3. Prove the app once at first launch, so the first conversation does not wait:

```swift
Task { _ = await GraineInApp.shared.prepareAppVerification() }
```

The proof is a pass this install keeps in the Keychain for 24 hours, renewed in
the background when less than 6 hours are left (at launch, when the app comes
back, and when a call rings). If Apple or Graine cannot be reached, the SDK keeps
the pass it holds and tries again — 30 seconds, 2 minutes and 10 minutes later,
then the next time the app comes to the foreground.

### Test devices and debug builds

The Simulator cannot run App Attest. A debug build (`DEBUG`, or the Simulator)
sends a debug token instead of proving itself — made once per install, kept with
the install id, and logged once:

```
Graine debug token for this install: gdt_… — register it under Agent → Embed & Widgets → Install → Development → Debug tokens to use this build while "Require a verified app" is on.
```

`GraineInApp.shared.debugToken` reads it in code. A release build never makes,
logs or sends one, unless you opt it in:

```swift
GraineInApp.configure(GraineConfig(
    baseUrl: "https://www.graine.ai",
    publishableKey: "pk_live_…",
    debugTokenMode: .always      // an internal QA build; .never: a debug build proves itself like a release one
))
```

### What Graine made of it

```swift
let verification = GraineInApp.shared.verification   // @Published
// verification.app:  .off · .checking · .verified · .testBuild · .debugToken · .unverified (appReason)
// verification.user: .off · .verified · .testUser · .unverified · .invalid (userReason)
```

A request the agent refuses throws `GraineServiceError` with `.appNotAllowed`
(this app is not one of the agent's apps — final, never retried),
`.appNotVerified` or `.identityUnverified`; for the last two the SDK proves the
app or asks `identityTokenRefresher`, and asks once more, before you see them.
The chat and the calls report a refusal through `onError`.

Objective-C and Kotlin Multiplatform: `identify:identityToken:`,
`setIdentityToken:`, `setIdentityTokenRefresher:` (a block handed a completion),
`prepareAppVerificationWithCompletion:`, `verificationApp` / `verificationUser`
with `observeVerification:`, and `debugTokenMode` / `debugToken` on `GraineObjC`.

## Server tokens

The strongest mode: your server vouches for the signed-in user. It mints a
short-lived token for one user of one agent — `POST /v2/client-tokens` with
your secret API key: the `agent_id`, the `user_id` your app passes to
`identify()`, the `scopes` the app needs (`chat`, `call`, `memory`, `booking`,
`workflows`) and a `ttl_seconds` of 60–3600 — and the SDK sends it with every
request to Graine. Once the agent's **Require server tokens** is enforced
(Embed & Widgets), the publishable key alone opens nothing.

```swift
let graine = GraineInApp.configure(GraineConfig(
    baseUrl: "https://www.graine.ai",
    publishableKey: "pk_live_…",
    // Your server mints it for the signed-in user; nil when there is none right now.
    tokenProvider: { try await backend.graineToken() }
))
```

- The SDK asks at start, again shortly before the token expires (in the
  background, with a little jitter, and after a failure again in 2, 4, 8 …
  60 seconds), when a call rings, and when Graine refuses a token — one
  question at a time, however many requests wait for it, never on the main
  thread. Nothing is asked while the app is in the background; back in front,
  a token close to its expiry is refreshed. The SDK reads only the token's
  `iat` and `exp`, and never keeps it on the device.
- Throwing, or no answer within 15 seconds, counts as nil.
- A token is one user's: when `identify()` names another user, or nobody, the
  token held is let go — a sign-out still carries it — and a fresh one is asked
  for before anything connects for who it is now.
- A token that expires never ends, pauses or reconnects a live chat or call:
  tokens are checked when a conversation starts. A new conversation waits at
  most 10 seconds for a fresh one, then goes with the newest it has.
- Refused for its token (`tokenRequired`, `tokenInvalid`, `tokenExpired`), a
  request asks for a fresh token and goes once more — only with a different
  one. `tokenScope` and `keyRevoked` are final. A request throws the code, with
  `GraineServiceError.reason` saying which part failed; a chat that cannot
  connect is `.failed` (0.14.5; `.offline` before) with `chat.error` and does
  not retry by itself; a call
  that cannot start ends with the code at the start of its error, and never
  moves from WebRTC to the WebSocket.
- Without a `tokenProvider` nothing is sent and nothing changes.

| Code | What it means |
| --- | --- |
| `tokenRequired` | The agent requires a server token and none came with the request: set `tokenProvider` |
| `tokenInvalid` | The token could not be checked — `reason`: `malformed`, `signature`, `unknown_key`, `issuer` or `not_yet_valid` |
| `tokenExpired` | The token expired, and a fresh one did not come in time |
| `tokenScope` | The token is another agent's (`agent`) or another user's (`user`), or lacks the scope this needs (`scope`) |
| `keyRevoked` | This publishable key was revoked: update the app with the agent's new key |

Objective-C (and Kotlin Multiplatform, which binds it):
`configureWithBaseUrl:…chatCloseDelaySeconds:tokenProvider:` takes a
`void (^)(void (^done)(NSString * _Nullable token))` block. React Native and
Flutter apps whose own code fetches the tokens push each one to the native call
engine with `GraineCallsHost.shared.setClientToken(_:)` (their packages do it)
and hear `needClientToken` when one is refused; an agent configured with its
own `tokenProvider` keeps its own.

## Let the agent act

```swift
let unregister = graine.registerAction("set_reminder") { args in
    let minutes = args["minutes"] as? Int ?? 15
    reminders.schedule(minutes: minutes)
    return .ok("Reminder set for \(minutes) minutes from now")
}
graine.registerAction("upload_document", deferred: { args, done in
    upload(args) { ok in done(ok ? .ok("Uploaded") : .error("Upload failed")) }
})
print(graine.checkActions())   // usable / undeclared / unhandled
```

Handlers run on the main thread and must answer within six seconds. Declare
each action on the agent in the dashboard as well.

## The call, and the default UI

```swift
RootView()
    .overlay(GraineAgentBar(
        initialOffset: savedOffset,
        onPlacementChange: { savedOffset = $0 }      // persist where the customer dragged it
    ))
    .overlay(alignment: .bottom) {
        GraineWidgetView().padding(.horizontal, 12).padding(.bottom, 96)
    }
```

`GraineAgentBar` mounts the engine in the key window when it first appears
(`autoAttach`), names the network ("Weak connection", "No connection",
"Reconnecting…"), shows the dashboard's loader while connecting and while the
agent thinks, can be dragged, and rises above the keyboard. A connect says
where it is: a retry is the loader's "reconnecting" moment, a long one says
"Still connecting…" (never over words the brand chose), and one nothing could
carry says "Couldn’t connect · tap to retry". Its microphone
starts the call and then mutes it; its end button hangs up — or, with no call,
closes: pass `onClose:` to take the bar away when your app shows it on demand.
Anything in `.accessory { … }` rides with it.

Without the bar: `graine.voice.attach(to: window)` once, then
`graine.voice.start()` / `.end()` / `.setMuted(_:)`. `GraineVoice` is an
`ObservableObject`, so your own SwiftUI can draw from `connected`, `connecting`,
`phase` (idle, connecting, reconnecting, thinking, speaking, listening),
`quality`, `online`, `reconnecting`, `connectivity`, `captions` (with the CC
switch `captionsOn`: `setCaptionsOn(_:)`, `clearCaptions()`), and a connect's
own progress: `connectStage` (registering, dialling, retrying, switching),
`slowConnect` (waited on past `GraineConfig.Timing.slowConnectMs`, 4 s by
default) and `callFailed` (neither transport could carry it; `start()` tries
again). A voice UI of your own calls `voice.viewOpened()` / `viewClosed()` as it
comes and goes, so a slow page load is reported while it is open.
`GraineListener` (held weakly) reports the same events, plus components
(`onWidget`), friction (`onFriction`) and errors.

Friction: when the customer sits on a screen with a field outstanding during a
call or a chat (45s by default, from the dashboard, overridable with
`GraineConfig.friction` / `configureFriction`), the agent is told
`stalled_on_step`. Call `noteInteraction()` when the customer does something
that is not a field edit.

The bar draws the agent's components itself, above the bar — unless your app
mounts its own `GraineWidgetView`, which then draws them alone.
`graine.reopenComponent()` puts back the last one the customer closed. Drawing
one yourself (from `onWidget`)? Answer it with
`graine.answerComponent(widgetId:data:summary:)` — the structured answer and the
sentence that is the customer's turn, on the conversation that is live.

A component made with **Start blank** in the dashboard (kind `blank`) is drawn
from its blocks: a heading, text, a picture as wide as the card, a divider and
buttons, in order and in the component's look (its accent, corners, density,
image size and button style). A tap on a button answers the agent with
`["action": content]` and the button's words as the customer's sentence. To
draw one in your own design, read `widget.blocks` (`[GraineWidgetBlock]`, new
in 0.14.8): only what can be drawn arrives, each block carries only its own
field — `content` for a heading, text or button, `imageUrl` for an image, a
full URL on the agent's origin — and every `id` is unique.

```swift
ForEach(widget.blocks) { block in
    switch block.type {
    case .heading: Text(block.content ?? "").font(.headline)
    case .text: Text(block.content ?? "")
    case .image: MyPicture(url: block.imageUrl)
    case .divider: Divider()
    case .button:
        Button(block.content ?? "") {
            let words = block.content ?? ""
            graine.answerComponent(widgetId: widget.id, data: ["action": words], summary: words)
        }
    }
}
```

## The chat

The bar offers what the dashboard offers (Embed & Widgets → What visitors
get): the call, the chat, or both with a switch between them —
`GraineAgentBar(surface: .chat)` opens on the chat when both are allowed. As a
screen of its own:

```swift
NavigationLink("Ask our assistant") { GraineChatView() }          // SwiftUI
present(GraineChatViewController(), animated: true)                // UIKit
```

Or draw your own from `graine.chat` (`GraineChat`, an `ObservableObject`):
`open()` when the customer is in the chat, `send(_:)`, `close()` when they
leave, `clear()` to empty the screen (the conversation goes on), and `turns`
(one per message, each reply its own), `status` and `typing`. A message typed while offline is shown at once and sent when the
chat is back, and one typed before the agent's welcome is over goes right
after it (its `delivery` is `.sending` until then); a dropped connection is made again on its own, then waits for
the customer (or `retry()`). `GraineChatView` leaving the screen (or a bar
showing the chat) does not end the conversation: with no window showing it,
the chat stays connected for 15 seconds after it left the last screen (or after
the last message, when that came later) — `GraineConfig.chatCloseDelaySeconds`
and `chat.closeDelaySeconds` set another, 0 to 300 — so opening it again in
that time continues where it was, with no new welcome. When Graine ends a conversation
itself (idle, or the session's time limit) the lines stay, the header says
"Disconnected", and the next open or message connects again. One conversation at a time: the chat ends a call
and a call closes the chat. `GraineListener.onChatMessage(_:)` hears each
reply (`proactive` when the agent spoke up unasked). Where Graine rings your
customers, the chat window shows their booked calls on an **Upcoming calls**
card, with Cancel (`chat.upcomingCalls`, `cancelUpcomingCall(id:)`).

### Conversations continue

A customer you `identify(_:)` who comes back — later today, tomorrow, on their
other phone — finds the chat where they left it, and the agent picks up from
there instead of greeting them again. The chat opens with the recent messages
(the last 50, kept for a while after the last one), earlier calls show as one
"Voice call · 6:05 PM" row, and day lines say Today, Yesterday or the date.
Drawing your own chat? `turn.restored` marks a message from an earlier
conversation and `turn.channel` (`.chat`, `.voice`) where it was said;
`GraineChatRows.build(chat.turns)` gives the rows to draw (day lines, one row per earlier call).
`try await chat.newConversation()` starts a fresh thread (the header of
`GraineChatView` offers it while an earlier conversation is on screen); what
the agent remembers about the customer stays. `forgetMemory()` clears the chat
on screen too. Anonymous customers, and those with memory off, start fresh
every time; each agent in your app keeps its own conversation. When a
reconnect starts a new conversation under earlier lines, the chat window says
"Disconnected · new conversation" rather than greeting a second time (a
welcome nobody answered is replaced instead). The marker is the window's own
row, never one of `chat.turns`: a chat of your own reads it from
`chat.newConversationBefore` (or builds its rows with
`GraineChatRows.build(chat.turns, newConversationBefore:)`), and calls
`chat.shown(_:)` as its screen appears and goes. Each turn carries the
session it was said in (`turn.session`, the id Execution Logs shows), and
`chat.sessions` lists them, oldest first, with `chat.sessionId` the current
one — for a "past conversations" list of your own.

### The chat window's style

How the chat window looks — its header, bubbles, times, wallpaper, chips,
cards, composer, typing indicator, welcome and end-of-chat rating — is chosen
in the dashboard (**Chat window → Style**: Classic, Soft, Bold, Glass, Minimal,
Crisp, Cozy, Calm, Compact, Lively, each tunable piece by piece) and drawn by
`GraineChatView` and the bar's chat with no code. A few pieces are yours to give:

```swift
let chat = GraineInApp.shared.chat

// What the conversation is about, under the header or atop the thread (never sent to the agent).
chat.pin(GraineChatPin(title: "Your plan", subtitle: "Renews on 14 Nov", badge: "Active"))
chat.pin(nil)

// Your app handles attachments: the paperclip shows where the style draws one.
chat.onAttach = { presentPicker() }

// The end-of-chat rating, once the customer gives it.
chat.onRated = { rating in print(rating.style, rating.value, rating.scale) }
```

The agent can suggest replies for its message — chips the customer taps to
answer — and end the conversation, after which the window asks for a rating
where the style does. Drawing your own chat? `chat.quickReplies` and
`chat.sendQuickReply(_:)` (a tap is the customer's own message),
`chat.ended`, `chat.rating` and `chat.rate(style:value:)` (thumbs `1`/`0`,
stars and emoji `1`–`5`). The agent's words may carry light formatting
(bold, italics, lists, links, code); the window draws it, and a long press
copies a message's words. The call button and the microphone in the chat
show where the agent takes calls and the bar can place one.

## A bigger chat window

How big the bar's chat opens is set per agent in the dashboard — **Embed &
Widgets → Appearance → Chat window → Window size** — and the bar draws it with
no code:

| Size | On an iPhone | On an iPad |
|---|---|---|
| Compact | The window above the bar, as always | The same |
| Large | A sheet over most of the screen, the app dimmed behind it; drag it down or tap outside to close | A panel 420 wide in the bottom corner |
| Full screen | The whole screen, closed with the chevron at the top left | The whole screen |

Your app can choose otherwise, for every chat or for one:

```swift
GraineInApp.configure(GraineConfig(baseUrl: "https://www.graine.ai", publishableKey: "pk_live_…", chatSize: .large))

GraineInApp.shared.chat.open(size: .full)   // opens the chat now, at this size, this once
```

The size passed to `open(size:)` wins until the chat closes, then
`GraineConfig.chatSize`, then the dashboard's. A mounted `GraineAgentBar` moves
to the chat when you open it this way, and switching between the call and the
chat keeps the size. `GraineChatView` and `GraineChatViewController` stay as
they are, for a chat you place yourself.

## Calls (CallKit + VoIP push)

A WhatsApp-style call with your agent — the customer calling it, or your agent
ringing the customer — on the system's own call screen: the lock screen,
Bluetooth, the call going on with the screen off. `GraineInApp.shared.calls`
runs the call's audio in your app's own process (the platform's echo canceller,
no web view), over the same conversation as the in-app agent, so the agent
still sees the screen you describe and runs your actions.

**In Xcode**: Signing & Capabilities → **Push Notifications**, and **Background
Modes** → *Audio, AirPlay, and Picture in Picture* and *Voice over IP*. That
is, in `Info.plist`:

```xml
<key>UIBackgroundModes</key>
<array><string>audio</string><string>voip</string></array>
<key>NSMicrophoneUsageDescription</key>
<string>Used to talk to the assistant.</string>
```

**At launch, every launch** (iOS wakes a terminated app for a VoIP push and
delivers it once this has run):

```swift
let calls = GraineInApp.configure(GraineConfig(baseUrl: "https://www.graine.ai", publishableKey: "pk_live_…")).calls
calls.configure(GraineCallsConfig(
    displayName: "Acme Assistant",      // what the call shows; a push's caller_name wins
    ringtoneSound: nil,                 // a sound file in your bundle, or the system ringtone
    includesCallsInRecents: false,
    ringTimeout: 30                     // seconds before an unanswered ring is missed
))
calls.enableVoIPPushes { token in       // hex; nil when invalidated
    myServer.saveVoipToken(token)
}
calls.addListener(self)
```

**When Graine rings your customers** (your workspace uploaded its push
credentials under In-app calling, in the dashboard), that is all: call
`calls.enableVoIPPushes()` at launch — no `onToken` needed — and the SDK
registers the token with Graine, rings the calls Graine sends, and tells
Graine what became of each. Customers can book a call when the agent allows it:

```swift
let rules = graine.schedulingRules                 // usersCanBook, earliest(now:), latest(now:), …
let call = try await graine.scheduleCall(at: tomorrowAt6pm, reason: "Follow-up")   // status .scheduled
let upcoming = try await graine.scheduledCalls()  // [GraineScheduledCall], upcoming first
let status = try await graine.cancelScheduledCall(id: call.id)                          // .cancelled
```

`scheduleCall` checks the rules before it sends anything. A refusal is a
`GraineServiceError` with a typed `code`: `.schedulingOff`, `.tooSoon`,
`.tooFar`, then the server's `.outsideWindow` (the agent's calling hours, in
the phone's time zone), `.tooManyPending`, `.rateLimited` (with
`retryAfterSeconds`).

**The customer calls the agent**: `calls.startCall(reason: "support", variables: ["ticket": "T-1043"])`
returns the call's id (nil while another call is live). The agent hears
`who_called = "customer"` and `call_reason`.

**Test calls on a real iPhone.** The iPhone Simulator has no call screen and ends
every call as it starts, so the SDK places none there: a call, or a ring, ends
`.failed` at once with "Calls need a real iPhone: …", and `GraineCallView` says
the same (0.15.8). Chat, the voice bar and booking a call work there.

**The agent rings the customer**: your server sends a VoIP push (APNs headers
`apns-push-type: voip`, `apns-topic: <your bundle id>.voip`) with string keys:

```json
{ "type": "agent_call", "call_id": "c_123", "reason": "payment_due",
  "caller_name": "Acme", "variables": "{\"name\":\"Asha\"}" }
```

`type` and `call_id` are required. It rings through CallKit; answering opens
the conversation with `who_called = "agent"` (`"scheduled"` for a call Graine
rang at a booked time), `call_reason` and the variables. Every push is reported to CallKit before its completion runs, as
iOS requires — a malformed one, or one that arrives while a call is live, is
reported and ended at once. An app with its own `PKPushRegistry` passes the
payload to `calls.reportIncomingCall(payload:completion:)` instead.

**Tell your server what happened** (`GraineCallsListener`, held weakly, every
method optional):

```swift
func onCallOutcome(_ outcome: GraineCallOutcome, callId: String) {
    // .answered · .declined · .missed (ring timeout, or busy) ·
    // .ended(.local | .remote | .failed) · .failed(reason) — it never connected
}
func onIncomingCall(_ call: GraineIncomingCall) {}
func onCallState(_ state: GraineCallState, callId: String?) {}
```

In the call: `calls.end()`, `setMuted(_:)`, `setSpeaker(_:)` (the loudspeaker
by default — `speakerByDefault` — unless a headset, a car or AirPlay is the
route) and `answer()`. `GraineCalls` is an `ObservableObject` — `state`,
`callId`, `callerName`, `muted`, `speakerOn`, `agentSpeaking`, `agentLevel`
(the agent's voice level, 0–1), `isReconnecting` (a WebRTC call getting its
connection back), `caption`, `transcript`, `connectedAt`, `hosted`, `connection` (the call's
connection report), `endCause` (why it ended) — and
`GraineCallView()` is a ready call screen for while your app is open, drawn in
the brand's design (Web components → Design → Call screen): every state —
ringing ("Scheduled call" for a call
Graine rang for a booking), connecting, the call, ended, and a missed ring,
which stays as "Missed call" with Call back (`calls.callBack()`) and Close
(`calls.dismissMissedCall()`):

```swift
.fullScreenCover(isPresented: .constant(calls.showsCallScreen)) { GraineCallView() }
```

The system's own call screen shows the call's name and, unless you set
`iconTemplateImageData`, the brand's launcher glyph. One call at a time: starting one ends any call `voice` holds, and
`voice.start()` refuses while one is live. `endOnBackground` is `voice`'s
setting; a native call keeps going in the background, as a phone call does.

### Permissions and setup: what the SDK does, what your app adds

**The SDK does by itself:** the CallKit provider and the PushKit registry,
every VoIP push reported to CallKit as iOS requires, the call's audio session
(voice processing, Bluetooth, the loudspeaker by default; started by the SDK
when CallKit has not within 3 s), the microphone asked for when a
call starts without it, the VoIP token registered with Graine and every
outcome reported — and a check of your setup at `configure`, each problem
logged once as a warning (`Calls setup (code): …`, subsystem `ai.graine.inapp`)
with the exact fix.

**Your app adds** only what an SDK cannot add to an app: the Push
Notifications capability, Background Modes *Audio* and *Voice over IP*, and
`NSMicrophoneUsageDescription` (above); `calls.enableVoIPPushes()` at every
launch; and, if you like, the microphone asked for at a moment you choose
rather than at the first call:

```swift
// Onboarding, or a "Call me" screen — never needed at launch.
let p = await calls.requestCallPermissions()
// p.microphone: .granted · .denied (not asked yet) · .blocked (only Settings can change it)
// p.notifications, p.fullScreen: .notNeeded — CallKit rings, and draws its own full screen
if p.microphone == .blocked { calls.openCallSettings(.microphone) }   // the app's page in Settings
```

`calls.callPermissions` reads them at any time (again when the app returns to
the foreground); `allGranted` is true when each is granted or not needed.
`requestCallPermissions(completion:)` is the same with a completion handler.

**What is still missing**, in plain words — the same list the log shows:

```swift
for problem in calls.callSetupProblems { print(problem.code, problem.message) }
```

| Code | What it means |
| --- | --- |
| `microphone_usage_missing` | No `NSMicrophoneUsageDescription`: iOS closes the app when a call asks for the microphone |
| `background_audio_missing` | No `audio` background mode: a call goes silent when the screen locks |
| `background_voip_missing` | No `voip` background mode: iOS does not wake the app for a ring |
| `push_entitlement_missing` | The build is signed without Push Notifications (read from development and ad hoc builds) |
| `voip_pushes_not_enabled` | `enableVoIPPushes()` not called 15 seconds after `configure`: calls can't ring |
| `no_voip_token` | No VoIP token 15 seconds after `enableVoIPPushes()` (never reported on the simulator) |
| `microphone_blocked` | Only Settings can let calls hear the customer |
| `hosted_ringing_off` | Graine can't ring this phone: no push credentials uploaded for this app's bundle ID |

A problem is never an exception: calls still work where they can.
Objective-C: `callPermissionsJSON`, `requestCallPermissionsJSONWithCompletion:`,
`openCallSettings:` and `callSetupProblemsJSON` on `GraineObjCCalls`.

**Frameworks**: the React Native (`@graineai/inapp-react-native-calls`) and
Flutter (`graine_inapp`) packages carry these same calls and drive them
through `GraineCallsHost` (permissions and the setup check included). In
those apps, use the package's own API; the host is not called directly.

### Calls on WebRTC (optional)

Add the WebRTC module and these calls carry their audio over WebRTC instead of
the WebSocket: a jitter buffer and loss concealment keep the agent's voice
steady on a network that drops or delays packets, and the platform's echo
canceller runs on the call. It is its own package, so an app that does not add
it never downloads it, and `GraineInApp` keeps no dependencies:

```swift
.package(url: "https://github.com/GraineAI/inapp-ios-rtc", from: "0.15.10")
```

In Xcode, add `https://github.com/GraineAI/inapp-ios-rtc` and its
`GraineInAppRTC` library to the same target as `GraineInApp`. With CocoaPods,
both lines name the repository and the tag, because the CocoaPods registry takes
no new versions:

```ruby
pod 'GraineInApp', :git => 'https://github.com/GraineAI/inapp-ios.git', :tag => '0.15.10'
pod 'GraineInAppRTC', :git => 'https://github.com/GraineAI/inapp-ios-rtc.git', :tag => '0.15.10'
```

**One `Info.plist` entry, and nothing else**: `NSCameraUsageDescription`. WebRTC
contains camera code, and App Store processing refuses a build that has it without
the entry (ITMS-90683); calls are audio only, so say that the camera is never
turned on. No code and no new capability: the calls find the module by
themselves. (A build that strips code nothing references can call
`GraineRTC.install()` at launch.)

- **What the person notices.** The same ring, the same call screen, the same
  "Connecting…". On a weak or changing network the agent's voice holds up
  instead of stalling and catching up. Today the agent's voice on this path is
  telephone quality.
- **When WebRTC cannot carry a call** — a network that blocks it, a server that
  turns it down — the call continues on the WebSocket inside the same call: no
  second ring; the screen says "Connecting…" a moment longer. A call the agent
  cannot take at all (no credit left, the agent switched off) ends with that
  reason, as it does without the module.
- **Choosing.** `GraineCallsConfig(callTransport: .auto)` is the default:
  WebRTC when the module is in the app. `.websocket` keeps the WebSocket;
  `.webrtc` asks for WebRTC wherever it can carry the call. The agent's **In-app
  call audio** setting in the dashboard can move its calls back to the WebSocket
  without an app release.
- **Which one ran.** `calls.transport` (`.webrtc` or `.websocket`) and
  `calls.transportFallbackReason` (`mint_failed`, `register_failed`,
  `no_response`, `no_answer`, `ice_timeout` or `error`) for a call that tried
  WebRTC and did not use it. Objective-C: `callTransport`, `transport`,
  `transportFallbackReason` on `GraineObjCCalls`, as strings.
- **Size.** About 12 MB more installed on an arm64 iPhone, about 6 MB more to
  download — almost all of it the WebRTC library.
- **Licences.** The module ships a prebuilt WebRTC library: add its
  `THIRD-PARTY-NOTICES.md` to your app's open-source notices. If another package
  in your app pins `webrtc-xcframework` to a different version, the two cannot
  be resolved together; leave the module out (calls stay on the WebSocket) or
  align the versions.

## The agent's face (Avatar)

When the agent has **Avatar** turned on in the dashboard (Embed & Widgets → Appearance), a call can show the
agent's live talking face. It speaks with the agent's own voice, its lips in sync with every word: while it is on screen the call's
own copy of the voice is silenced, and the voice moves to the face only at a pause. If the face's connection
drops for 2 seconds, it cannot be shown, or your view leaves the screen, the call's voice comes back at once —
the customer never hears the agent twice, and never hears nothing. With no avatar view on screen, nothing is
connected and the call is voice-only, exactly as before. Avatar minutes are charged on top of the call, only
while the face is on screen (see Avatar in the docs).

Place a view where the face goes — transparent when there is none, so put the agent's usual picture behind it:

```swift
// SwiftUI
@ObservedObject var face = GraineAvatar.shared

ZStack {
    Image("agent").resizable().scaledToFill()
    if face.state.showsFace { GraineAvatarFace() }
}
.frame(width: 220, height: 275)
.clipShape(RoundedRectangle(cornerRadius: 24))

// UIKit
let faceView = GraineAvatarView()          // add it to your layout
GraineAvatar.shared.onStateChange = { state in faceView.isHidden = !state.showsFace }
```

`GraineAvatar.shared.state.phase` is `.off`, `.available` (a face is ready: show your view) or `.live` (the face
carries the voice); `reason` says why it is off — `busy`, `off`, `failed`, `stalled`, `unsupported`, …

- **Assistant-bar calls** (`GraineVoice`) draw the face with the core SDK alone: the call's engine is laid over
  your avatar view.
- **Native calls** (`GraineCalls`) draw it with the WebRTC module: add `GraineInAppRTC`; a call on the voice
  socket says `unsupported` and stays voice-only. The SDK's own call screen draws the face when you opt in:
  `GraineInApp.shared.calls.showsAvatar = true`.

## Booking a call from your app

When your workspace has Graine ring its customers and the agent lets them book
(Calls & scheduling, in the dashboard), the SDK draws the booking screen itself
— "Call me at…" with no screen of your own:

```swift
if graine.bookingAvailable {                    // rung here, booking on, the customer identified
    if let call = await graine.presentBooking(reason: "Card replacement") {
        print("Booked:", call.id, call.at as Any)   // nil: closed without booking
    }
}
```

The sheet is drawn in the agent's design, light or dark: the day (chips from
today to the furthest day the agent allows), the time on the system's time
wheel (every 5 minutes, and only times the agent's rules allow), the phone's
time zone, "What's it about? (optional)" — 120 characters, kept with the call
for the agent, never in the push; `reason` fills it — and **Book call**. A
refusal stays in the sheet as one line: "Pick a time at least 5 minutes from
now", "Pick a time within 14 days", "That time is outside the hours we can call
— pick another", "You already have 3 calls booked — cancel one first", "Sign
in to book a call", "Couldn't book just now — try again". Once it is booked,
the sheet says when the agent will call, and Done closes it. A sheet on an
iPhone, a centred panel on an iPad.

- **SwiftUI**: `.graineBookingSheet(isPresented: $booking) { call in … }`, or
  `GraineBookingView { call in … }` wherever you present it yourself.
- **UIKit**: `present(GraineBookingViewController { call in … }, animated: true)`.
- **Objective-C**: `[graine presentBookingWithReason:nil completion:^(GraineObjCScheduledCall *call) { … }];`

`bookingAvailable` is each agent's own: true only when Graine rings this iPhone
(the workspace's In-app calling, for iOS), the agent lets customers book, and
the customer is identified with the trait the agent's Identity setting names
(otherwise a booking is refused with `identityRequired`). The SDK's chat window
follows the same rule: **Book a call** under the booked calls in its Upcoming
calls card, or on its own in the card's place when none are booked — and none
when the design hides the booked-calls card. To list or cancel calls in your
own screens, `scheduledCalls()` and `cancelScheduledCall(id:)`.

## The brand's design

The look is chosen in the dashboard (Web components → Design) and arrives with
the session, already resolved into light and dark tokens. The bar, the
components, the loader and `GraineLauncher` draw them — nothing to configure:

```swift
RootView()
    .overlay(alignment: .bottomTrailing) { GraineLauncher().padding(20) }
```

`GraineAgentBar` is the voice bar the dashboard's Garage previews, element by
element: the design's colours, corners, outline, shadow or hard offset, glass,
icon style (the SDK's own icons, drawn from their paths) and motion — the
status meter moves at the design's pace, and arrivals rise with its easing.
A design with window chrome (Desktop Buddy's) opens the caption and every
component as a desktop window: a title bar with traffic lights and a
monospaced title.
The design's typeface is loaded by the SDK itself: it fetches the faces the
design uses from Graine, keeps them on disk, registers them and redraws, and
until they arrive (or if they never do) draws the system font at the same
weight. Your app names no font. A family your app ships itself wins and is
never downloaded — map it to your font's registered name with
`GraineConfig(…, fonts: ["Inter": "InterVariable"])` if the two differ.

The brand's logo, wherever it stands in for the launcher glyph (the launcher,
the bar's avatar), is drawn whole — fitted into the largest square its shape
holds, never cropped — on the plate the dashboard chose for it
(`GraineNativeAppearance.logoPlate`): the accent, or white with a hairline.

The launcher places the call on a tap and ends it on the next; pass `action:`
to open your own UI instead. `"auto"` follows the device's light or dark, and switches with it. An app that
draws its own UI reads the same tokens from `graine.theme` (or `onTheme`).

## Tests

Pure logic lives in `Sources/GraineInApp/Core` (Foundation only) and is tested
on a Mac against `contract/fixtures.json`, `contract/rn-parity.json`,
`contract/design.json`, `contract/native-calls.json` and
`contract/client-tokens.json` (the server tokens' codes, what a token says about
its own life and when each is refreshed) —
answers generated by the React Native SDK itself, which every Graine SDK must
reproduce. With Xcode, `swift test`.
With only the Command Line Tools, SwiftPM does not put swift-testing on the
runner's framework path, so pass it:

```sh
DEVELOPER_DIR=/Library/Developer/CommandLineTools swift test \
  -Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -rpath -Xlinker /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -rpath -Xlinker /Library/Developer/CommandLineTools/Library/Developer/usr/lib
```

A whole call can also be run against your agent from a Mac, end to end, with a
spoken WAV standing in for the microphone. Opt-in, and the key only from the
environment:

```sh
GRAINE_LIVE_E2E=1 GRAINE_E2E_KEY=<publishable key> swift test --filter NativeCallLiveTests
```

(`GRAINE_E2E_WAV` names a 16 kHz mono PCM16 WAV; without it the test makes one with `say`.)
