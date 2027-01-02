## 0.16.4

- **In a typed chat, the guide's answer stays in sight.** The ring stays on what the agent points at until the person
  touches the screen, writes again or is shown something else, for up to 30 seconds. While the chat is folded back to the
  bar, the agent's words stand on a card above it. A tap on the card brings the chat back, and the card gives way when it
  would cover what is ringed.
- **After a tap, the agent is told which screen opened.** The guide waits for the next screen to be there and sends what
  it shows before the agent speaks again, so your agent says something is in the basket when the basket shows it. Call
  `setScreen` with a title on each of your screens, and the agent hears that name too.
- **What the guide shows comes out from behind the voice bar.** When your list runs on under the bar, or under the agent's
  words above it, the guide scrolls the element clear of both before it rings it.
- **On an iPad, the chat steps aside when it is in the way.** One that fills the screen folds back to the bar while the
  guide shows something, as on an iPhone. One that stands beside your app folds only when it, or the keyboard, covers
  what the guide is about to show.
- **Fixed: the guide scrolls your app's list while a big chat is open.** With the chat as a sheet or a full screen, or
  beside your app on an iPad, it could not.
- **Fixed: a large or full-screen chat keeps its header in sight while the person types**, with the message field right
  above the keyboard.
- **Fixed: VoiceOver reads the whole chat in a sheet, a panel and a full screen**: the title, the messages, the field and
  every button. Before, it reached only Send.
- **The voice bar as a view controller** (`GraineObjC`) opens a large or full-screen chat over the whole app, whatever the
  size of the view it is in. `voiceBarViewController(name:onReach:onClose:)` is new: it says how much room the bar takes,
  for a layout that draws the bar only inside the room it gives.
- There is nothing to change in your app. Update `GraineInAppRTC` beside `GraineInApp`, both to 0.16.4.

## 0.16.3

- **The same library as 0.16.2, with the new number.** Every Graine library has the same version, and this one changes how
  the Android library loads an agent's typeface. Nothing in `GraineInApp` or `GraineInAppRTC` changed, and there is
  nothing to change in your app. Update both together.

## 0.16.2

- **A new chat under earlier messages is marked "New conversation".** When the conversation on screen can't go on and the
  agent starts a new one, a quiet line shows where it begins. The line used to say "Disconnected · new conversation",
  though the chat was connected. A screen reader says "A new conversation started." There is nothing to change in your
  app: a chat you draw with `GraineChatRows.build` shows the new words too.
- Nothing else changes. Update `GraineInAppRTC` beside `GraineInApp`, both to 0.16.2.

## 0.16.1

- **The debug log no longer holds what was said, or any value.** With `debug: true`, the in-app voice bar wrote its
  messages with the words of the conversation and the values your app and the agent exchange. The log now shows what
  happened and in which order: a sentence is its length (`text=text(20)`), your app's data is its field names
  (`result={balance, name}`), and Graine's own words, such as a call's stage or how it travels, stay as they were.
- Calls, chats and the page guide work as in 0.16.0, and there is nothing to change in your app. Update `GraineInAppRTC`
  beside `GraineInApp`, both to 0.16.1.

## 0.16.0

- **The page guide works in your app.** Turn on **In your apps** under **Embed & Widgets → Page guide**, and the agent
  shows people around your screens, as it does on your website: a ring closes in on the control it means, a small tag
  beside it says what it is doing ("Ava · Tapping Continue"), and where you allow it, it taps, types and chooses for them
  while they watch. There is no cursor on a phone. A touch of the person's own stops it at once, and it does nothing while
  your app is out of sight.
- **It can highlight a control with a few words beside it**, such as "Best for small teams". Ring and note follow the
  control as the screen scrolls, and the note keeps clear of the voice bar and the keyboard.
- **It scrolls for them**: to a control that is out of view, and the screen's main list up, down, to the top or to the
  bottom when they ask. A list you draw yourself moves through the marks in it, with `GraineGuideTarget`'s `scrollBy`.
- **It sees only what you mark**: `.graineTarget(…)` in SwiftUI, `GraineGuide.mark(…)` for UIKit views, and
  `GraineGuide.register(…)` for anything you draw yourself. `.graineGuidePrivate()` and `UIView.graineGuidePrivate`
  keep a part of a screen from it. It acts only through your own code: a mark's tap action, a field's own editing, your
  bindings. It never reads or types into a secure field, a card field, or one named like a password, a one-time code
  or a PIN such as a UPI PIN.
- **Your app decides.** `GraineGuide.beforeAction` is asked before every action, and only `true` lets it go.
  `GraineGuide.onNavigate` opens your screens; without it, the guide opens none.
- **On an iPhone, the chat folds back to the bar** while the guide shows something on the screen. The conversation is
  kept, the bar says "Tap to show the chat", and one tap brings it back. A chat your app shows itself gets
  `GraineGuide.onStepAside`.
- **On an iPad with a trackpad or mouse, the guide has an arrow of its own**, which rides beside the person's pointer and
  flies to what it shows. With Reduce Motion the ring and its tag are there at once. VoiceOver says what it shows.
- Nothing changes until you turn it on in the dashboard; `GraineConfig(pageGuide: false)` keeps it off in a build. From
  Objective-C: `GraineObjCGuide`. Update `GraineInAppRTC` beside `GraineInApp`, both to 0.16.0.

## 0.15.13

- **The same library as 0.15.12, with the new number.** Every Graine library has the same version, and this one changes
  the times in Kotlin Multiplatform. Nothing in `GraineInApp` or `GraineInAppRTC` changed, and there is nothing to change
  in your app. Update both together.

## 0.15.12

- **A chat opened well after your app no longer waits on a dropped connection.** A phone keeps a finished request's
  connection and puts the next request on it. A network may drop a connection that rests without telling the phone, and
  a request on it is never answered: a chat could then stay on "Connecting" for ten seconds or more. The SDK now uses a
  connection again for ten seconds only. When no answer comes within a second and a half, it asks once more on a new
  connection and takes the first answer.
- **A call on the voice socket has the same second try.** A WebRTC call already had it. Nothing is added when the user
  taps: a call's first request goes out as before.
- **An open chat notices when its connection has gone.** Graine answers the chat every 25 seconds. When nothing at all
  has arrived for 50 seconds, the chat reconnects by itself, and a message the user sent meanwhile goes again on the new
  connection.
- **With `debug: true`, the log says both**: `no answer yet: asked once more, on a new connection`, and
  `the connection closed` with `nothing arrived for 50 seconds`.
- Nothing to change in your app. Update `GraineInAppRTC` beside `GraineInApp`, both to 0.15.12.

## 0.15.11

- **With `debug: true`, the log says what each chat is doing**, in the Xcode console:
  `chat "support": waiting for the call to end; it connects then`, `connected`, `the agent's first message arrived`, and
  the reason when a chat closes. What the user and the agent say is not in these lines.
- **The log names the agent of a chat that Graine refused.** That line is there with or without `debug`.
- Chats and calls work as in 0.15.10. Nothing to change in your app. Update `GraineInAppRTC` beside `GraineInApp`, both to
  0.15.11.

## 0.15.10

- **A Talk button of your own works after your app was opened with no network.** The agent cannot load then, and
  `voice.start()` waited for a page that never came, also once the network was back. It now loads the agent again
  (`voice.connectivity` was `.failed`), and the call starts as soon as it is ready. The SDK's own voice bar already did
  this when its "Couldn't load · tap to retry" was tapped.
- Nothing to change in your app. Update `GraineInAppRTC` beside `GraineInApp`, both to 0.15.10.

## 0.15.9

- **A call tapped the moment your app opens is the signed-in user's.** The agent's settings load as the app opens, and
  they say which of the traits you give `identify(...)` names the user. A call placed before they were there started
  without the user: Call History said that the app sent no user ID, and the agent did not remember them. The call still
  starts at once, on the settings the phone kept from the last launch, and it now carries the user, their memory choice,
  their identity token and the agent's default variables.
- **A call tapped in the first seconds after your app opens connects sooner.** What a call needs to reach the agent is
  now asked for as soon as your app says who the user is, instead of once the agent's settings have loaded. If the
  network loses that request, the SDK asks again after a second and a half.
- **A call that Graine rings starts the moment it is answered, as before.** When the ring woke a closed app, the call now
  carries all of that too.
- **The chat carries the user as well** when the settings cannot be loaded and it connects on the ones the phone kept.
- Call `identify(...)` as soon as your app knows who is signed in, right after `configure`. Nothing else to change.
- **A ring your app hands over on the iPhone Simulator always ends as `failed`**, saying that calls need a real iPhone.
  When the Simulator reset its own call service in that moment, the ring could end as `missed`, and `GraineCallView`
  offered to call back.
- Update `GraineInAppRTC` beside `GraineInApp`, both to 0.15.9.

## 0.15.8

- **On the iPhone Simulator, a call says that calls need a real iPhone.** Apple's Simulator has no call screen: it ends
  every call a moment after it starts, and an app that had placed one could close a few seconds later. The SDK now asks
  the Simulator for none. `startCall(...)` returns the call's id, as on an iPhone, and the call ends at once:
  `onCallOutcome` hears `.failed("Calls need a real iPhone: the iOS Simulator has no call screen and ends every call as
  it starts.")`, `GraineCallView` says "Calls need a real iPhone" for four seconds, and the log says why. The microphone
  is not asked for, and nothing is sent.
- **A ring there ends the same way**, for an app that hands one over itself (`reportIncomingCall(payload:)`). It used to
  end as `declined`, though nobody had declined it.
- **`prepareCall(...)` does nothing on the Simulator**: there is no call to get ready for.
- **Nothing changes on an iPhone.** On the Simulator, chat, the voice bar, the agent's components and booking a call work
  as before.
- Nothing to change in your app. Update `GraineInAppRTC` beside `GraineInApp`, both to 0.15.8.

## 0.15.7

- **A user who signs out is signed out on this phone, even after the app restarts or is installed again.** The SDK now
  keeps, one-way and in the Keychain beside the install id, who each agent last signed in on this install. When your
  app next says who is signed in — `identify(...)` with someone else, or `identify(nil)` — the user who left is signed
  out then, so the phone is no longer rung for their booked calls. A sign-out that got no answer (no network) is sent
  again when the app comes to the front, a few times while it stays open, and at the next launch. Call `identify(nil)`
  when a user signs out, and `identify(...)` or `identify(nil)` at every launch.
- **The next user's device registration waits for the last user's sign-out**, so the phone is rung for the new user
  from the start.
- **A user who signs out and back in is rung again straight away.** Signing out takes the user's link off the phone, and
  the SDK now puts it back whenever they return: the same user, one who is back before the sign-out was answered, and
  for every agent of an app with several. Until now that could wait for the next day's registration.
- **`identify(nil)` counts without a network.** Said before the agent's settings had loaded, with the app closed after
  it, it is kept: the user is signed out at the next launch that reaches Graine.
- **One user's calls never show for the next.** `scheduledCalls()` asked for one user answers for whoever is signed in
  when it comes back. `chat.upcomingCalls` empties the moment the user changes, and fills with the new user's calls.
  `calls.missedCall` goes with the user it rang for.
- **The agent's welcome comes first in the chat.** A message typed before the welcome is over, while the chat connects
  or just after, waits for it, at most 2 seconds, and goes right after it: the welcome is drawn above the message, never
  under it as if it answered it. The same holds each time the chat reconnects.
- **A busy moment adds no connections.** When Graine answers the chat's ticket with 429 (busy), the chat no longer
  tries another way in, which was refused as well: that try fails, and the chat asks again on its usual back-off.
- **`devicesPerUser` is the number set in the dashboard.** An agent set to 6 to 10 devices per user was read as 5. Only
  the number your app reads was wrong: how many devices a user has is decided by Graine.
- **With CocoaPods, name the repository and the tag:**
  `pod 'GraineInApp', :git => 'https://github.com/GraineAI/inapp-ios.git', :tag => '0.15.7'`, and the same for
  `GraineInAppRTC` from `inapp-ios-rtc.git`. The CocoaPods registry takes no new versions since 2 December 2026, and the
  newest `GraineInApp` there is 0.14.5. Swift Package Manager is as before.
- Nothing else to change in your app. Update `GraineInAppRTC` beside `GraineInApp`, both to 0.15.7.

## 0.15.6

- **A WebRTC call to a server that is slow to answer connects, instead of continuing on the standard connection.** A
  dial the server has acknowledged but not answered within half a second is cancelled and made once more on a fresh
  connection. When the server was only slow, the second dial was cancelled the same way just as its answer came, and
  the call continued on the standard connection; when that answer crossed the cancel, the credential the call was
  using ended with it and the next registration was refused. Once a dial of a call has missed its half second, every
  later dial of that call now waits 3 seconds for its answer. A server that never answers still moves the call to the
  standard connection, 3 seconds later, with `transportFallbackReason` `no_answer`.
- **A registration refused on a fresh connection asks for a new credential**, once per call, and the call goes on over
  WebRTC. A call's first registration that is refused continues on the standard connection, as before.
- Nothing to change in your app. The change is in `GraineInAppRTC`: update it beside `GraineInApp`, both to 0.15.6.

## 0.15.5

- **The agent's greeting no longer waits out its hold when the call's control connection reconnects.** The agent
  waits to greet until your app's call audio is really playing, which the SDK tells it over the call's control
  connection. If that connection closed and opened again before the agent was heard, the word could go with it,
  and the greeting then started only once the wait ran out, about four seconds later. The SDK now says it again on
  the reopened connection. Nothing to change in your app.
- **An app on its own Graine install never falls back to Graine's own socket host.** When your `baseUrl` is your
  install's, a session that names no socket host is an error your app sees, never a connection to Graine's cloud.
  Apps on Graine's platform are unchanged.
- `GraineInAppRTC` moves to 0.15.5 beside it: the two always share a version. Update both together.

## 0.15.4

- **The face is drawn inside the avatar view.** On the voice bar's calls the agent's face now plays inside your
  `GraineAvatarView` / `GraineAvatarFace`, under anything else in it, so whatever you draw above it (your transcript,
  your buttons, the SDK's bar) is drawn over the face. Before, it was drawn over the whole window. The native call's
  face sits under the view's other subviews too. Nothing to change in your app.
- **The face stage.** `GraineAvatarStage` (SwiftUI) and `GraineAvatarStageViewController` (UIKit): the agent's face
  edge to edge with the call drawn over it — name and role, LIVE and the call's duration, the line being said, the
  component the agent drew, and Call, Mute, Chat, End (Cancel, Decline) and Speaker. `onChat` draws the Chat button,
  `onClose` a close control; neither ends a call.
- **All of it is public state:** `GraineInApp.stage` (`GraineStage`, `GraineStageState`, `GraineStageCall`,
  `GraineStagePhase`, `GraineStageControl`, `GraineStageCalls`, `GraineStageCaption`), and for Objective-C and bridges
  `stageStateJSON`, `observeStage:` and the stage's actions.
- **The voice bar's loudspeaker:** `GraineVoice.speaker` and `setSpeaker(_:)` (loudspeaker or earpiece for the call; the
  next one starts on the loudspeaker again), and `GraineVoice.startedAt`, when the call went live.
- `GraineInAppRTC` moves to 0.15.4 beside it: the two always share a version. Update both together.

## 0.15.3

- **Booked calls have sound when the app was closed, and so does a call placed right after launch.** The calling
  library the SDK uses fixes the audio settings it applies to every call once per launch, copying them from your app's
  audio session the first time it is used. When that happened before a call had set its mode — a booked call ringing an
  app that was not running, or a tap a moment after launch — every call in that launch was silent and ended after
  about five seconds. The SDK now gives the calling library the call's own settings (play and record, voice chat,
  Bluetooth headsets) before every call, and sets the call's mode as soon as a booked call rings: nothing is activated
  and no microphone is used before the person answers. Nothing to change in your app.
- **A booked call carries your app's variables.** `scheduleCall(at:reason:)` sends the variables your app has set
  (`setVariables` and `GraineConfig.variables`, the first 12 by name) with the booking, so the agent greets the person
  by name even when the call is what starts your app.
- `GraineInAppRTC` moves to 0.15.3 beside it: the two always share a version. Update both together.

## 0.15.2

- **The agent's face now shows in Kotlin Multiplatform apps (and any bridge using the Objective-C facade).** The face's
  state observer (`observeAvatar:`) lived only as long as the caller kept the registration it returned; Kotlin
  Multiplatform drops it, so the app never heard the face become available, placed no avatar view, and the face never
  showed. The observer now lives until its registration is stopped. Nothing to change in your app.
- `GraineInAppRTC` moves to 0.15.2 beside it, unchanged: the two always share a version. Update both together.

## 0.15.1

- **Talk works on an agent that admits only your apps.** The voice bar's call page now asks the SDK for what its own
  web address cannot get — the agent's settings and the call's tickets — and the SDK fetches them as your app, with its
  declaration and proof, exactly as its own requests. An agent with Allowed domains `app://` only, "Only my apps" and
  "Require a verified app" now places Talk calls over WebRTC (and its standard-audio fallback), judged as your app;
  nothing in the agent's settings is relaxed. Nothing to change in your app.
- `GraineInAppRTC` moves to 0.15.1 beside it, unchanged: the two always share a version. Update both together.

## 0.15.0

- **The agent's face (Avatar).** When the agent has Avatar turned on in the dashboard, a call can show its live talking
  face. Place a `GraineAvatarView` (UIKit) or `GraineAvatarFace()` (SwiftUI) where the face should go, and follow
  `GraineAvatar.shared.state` (`off`, `available`, `live`, with a `reason` when off). Assistant-bar calls draw it with
  the core SDK alone. The SDK's call screen draws it when you set `GraineCalls.showsAvatar = true` (off by default);
  native calls need `GraineInAppRTC` and a call on WebRTC — otherwise the state's reason is `unsupported` and the call
  is voice-only.
- **The voice moves to the face at a pause, never mid-sentence,** and comes back to the call at once if the face's
  connection drops for 2 seconds, it cannot be shown, or the avatar view leaves the screen. The customer never hears the
  agent twice, and never hears nothing.
- **Nothing changes for an app that does not place an avatar view:** a face nobody can see is never connected, and the call
  stays voice-only, exactly as before.
- `GraineInAppRTC` moves to 0.15.0 beside it: a native call shows the face only with it. Update both together.

## 0.14.12

- **A call the customer places reaches the agent's voice sooner.** A tap no longer waits for the SIP registration or for
  CallKit to activate the call's audio before it dials: both run beside the dial. The agent's greeting still waits until
  the phone says its audio is playing, and the phone now says so sooner. The change is in `GraineInAppRTC`: update it beside
  `GraineInApp`.
- **A call the person answers keeps its order, however long it rang.** Nothing is dialled and nothing plays until they pick
  up; then its audio, then the dial, registered first.
- **If a dial ahead of its registration is refused**, it is made once more, registered first, and the app registers first
  until it restarts. Nothing to do.
- **`tap_to_voice_ms` counts from the tap**, including the moment the system takes to hand the call over, so it can read a
  little longer for the same call than it did.

## 0.14.11

- **A call whose audio would not start now recovers.** On a WebRTC call, the phone's audio unit could fail to start after
  CallKit had activated the call's audio. WebRTC does not try again by itself, and the SDK's restart could not bring it
  back, so the call connected, nothing played, the agent heard nothing, and the call ended after about 5 seconds with "The
  call's audio could not start." The SDK now asks for the audio unit again at once, up to five times, while the agent's
  greeting waits for the audio; the call's `audio` row says `unit_failed` when it was needed. The change is in
  `GraineInAppRTC`: update it beside `GraineInApp`.

## 0.14.10

- **The Objective-C facade says its version (`GraineObjC.sdkVersion`).** Kotlin Multiplatform reads it to tell an app when
  Xcode links an older iOS SDK than `inapp-kmp` is built for. Nothing else changes. `GraineInAppRTC` moves to 0.14.10
  beside it, with no change of its own.

## 0.14.9

- **The calls setup check names the app, not the agent.** `GraineCalls.callSetupProblems` reported `hosted_ringing_off`
  with "no push credentials for iOS are uploaded for this agent". Push credentials belong to the workspace, one set per
  app, and Graine rings an iPhone only with the set saved for its own bundle ID, so the sentence now reads "no agent's
  workspace has iOS push credentials for this app's bundle ID". The code and the fix it names (Workspace settings →
  In-app calling) are unchanged; nothing else changes. `GraineInAppRTC` moves to 0.14.9 beside it, with no change of
  its own.

## 0.14.8

- **Components made with "Start blank" are drawn on iPhone.** A component built from blocks in the dashboard (kind `blank`) showed the agent's fallback sentence in `GraineWidgetView`, the bar and the chat; it is now drawn from its blocks, in order and in the component's look — its accent, corners, density and the phone's grammar: a heading, bold and larger; text; a picture as wide as the card at the look's image size (small, medium or large; the design's image shape when it sets one), cropped, with a neutral placeholder while it loads or when it cannot; a hairline divider; and buttons in the look's button style — filled, outline or a row. A tap on a button answers the agent as the dashboard's preview does: the data `["action": content]` and the button's words as the customer's sentence, through your app's "When they tap" action first when the component has one. One with no block to draw still shows the fallback sentence.
- **The blocks, for a component you draw in your own design.** `GraineWidget.blocks` (`[GraineWidgetBlock]`) lists a `blank` component's headings, text, images, dividers and buttons in order — empty for any other kind. Each `GraineWidgetBlock` has an `id` (the dashboard's own, else `block-<n>`; unique, so `ForEach(widget.blocks)` keys on it), a `type` (`GraineWidgetBlockType`: `heading`, `text`, `image`, `divider`, `button` — raw values are the dashboard's words) and only the field its type uses: `content` for a heading, text or button, `imageUrl` for an image, as a full URL — a path on the dashboard's own site is on the agent's origin, as the SDK's other component pictures are. A block of a type this version does not know, a heading, text or button without words, and an image without a picture are left out, as on every Graine SDK. Answer a button with `answerComponent(widgetId: widget.id, data: ["action": content], summary: content)`.

## 0.14.7

- **No anonymous call rows at launch while your app fetches the identity token.** With GraineInAppRTC in the app, the SDK fetches the next call's credential ahead of the tap — when the agent's settings arrive, when the customer changes, when the app comes back — and `GraineCalls.prepareCall` gets a call ready. When your app identifies the customer without an identity token and fetches it afterwards, `identityTokenRefresher` is set and the agent verifies users, these requests no longer go out without the token while it is on its way: the SDK asks your refresher (the same refresh a conversation would wait for — never twice at once, at most once every 30 seconds per customer), holds nothing up, and sends them once the token arrives. A refresher that returns nil or takes longer than 10 seconds lets them go without it, as before, so the first tap stays fast. The agent's Security log no longer shows "No identity token" call rows for these customers at launch, and a call `prepareCall` got ready now carries the token, so the tap uses it. Nothing changes when the token is passed to `identify`, no refresher is set, or the agent does not verify users. Answering a call that rings never waits for the token.

## 0.14.6

- **The first conversation waits for the identity token your app is still fetching.** When your app calls `identify` without a token and fetches it afterwards, and the agent verifies users, the SDK now asks `identityTokenRefresher` before a conversation starts — the chat, the voice bar, a call the customer places — and before a request for the customer (memories, past sessions, `chat.newConversation()`, booked calls and bookings, `startWorkflow`), and waits up to 10 seconds for it. That conversation then goes verified, where the first one could start anonymous. A refresher that returns nil lets it go at once; one that takes longer than 10 seconds lets it go without a token, later conversations do not wait for it again, and the token it brings later is used from then on. Answering a call that rings never waits. Nothing changes when nobody is identified, a token is already held, no refresher is set, or the agent does not verify users. The refresher is still never asked twice at once, and a token it returns now also reaches agents configured later, as one given to `setIdentityToken` does.
- **Another customer gets their own token.** "At most once every 30 seconds" now counts per customer: when another customer signs in (or after a sign-out), their first conversation asks the refresher at once, and a token still on its way for the last customer is dropped — it never reaches the next one.
- **Booked calls keep ringing this phone when the token comes late.** This device's registration for the calls Graine rings now waits for the identity token too, for an agent that verifies users (up to 10 seconds, out of sight); and a registration that went without one is sent again, once, when a token for the same customer arrives — by `setIdentityToken`, `identify` or the refresher. A token that arrives after another customer signed in sends nothing for the last one.

## 0.14.5

- **The chat's status in the words every Graine SDK uses.** `GraineChat.status` says `idle`, `connecting`, `connected`, `reconnecting`, `offline`, `failed` or `disconnected` (`GraineChatStatus.wire` spells each): `.connected` is what `.online` was — `.online` still compiles, as a deprecated alias of `.connected` — a chat that gave up says `.failed` and one Graine ended says `.disconnected`, where both said `.offline`, and `.offline` now means a message waiting with nothing connecting it. A `switch` over every case without a `default` needs the new ones. The Objective-C facade's `status` keeps its words; `phase` (and the snapshot's `phase`) says the new ones.
- **A native call's phase.** `GraineCalls.phase` (`GraineCallPhase`) says where the call is in the word every Graine SDK uses: `idle`, `ringing`, `calling` (the customer's call before the agent answers), `connecting`, `active`, `reconnecting`, `ended` or `missed`. Objective-C: `GraineObjCCalls.phase`, and `phase` in `snapshotJSON`.
- **`reportEvent` reaches a native call.** An event reported while a native call with the agent is connected is told to that call's agent, on the call's own channel — the WebRTC control channel or the voice socket — where it was dropped before. Update `GraineInAppRTC` beside `GraineInApp` (same code, same version).
- **`reportEvent` is held to 8 KB.** An event bigger than `GraineInApp.reportEventMaxBytes` (8192 bytes of JSON — its name, detail, pacing keys and data) is never sent, on any conversation: Graine would close the conversation it was sent on. `GraineListener.onError` hears why, with its size, and the SDK logs it.

## 0.14.4

- **`startWorkflow`: your app starts a workflow.** `GraineInApp.startWorkflow(_:data:idempotencyKey:)` starts one of your outreach workflows for the signed-in customer (the workflow needs **Your app can start this** on), with the fields the workflow allows — never who the run is for, never where it sends. It answers a `GraineWorkflowRun` (`runId`, `workflowId`, `alreadyRunning`): the customer's run already under way comes back (`alreadyRunning`), never a second. Every call carries an idempotency key — yours, or one the SDK makes — and a request that got no answer is asked once more with it, never twice started. New codes: `GraineErrorCode.notAllowed`, `.notVerified`. Objective-C and bridges: `startWorkflowJSON:dataJSON:idempotencyKey:completion:`.
- **Your app and your users.** An agent can now accept only your apps and only verified users (Agent → Embed & Widgets → Install), each off until you turn it on and with a report-only stage first. The SDK declares your app on every request by itself — its bundle id and Team ID. `identify(_:memory:identityToken:)` takes the identity token that proves who the customer is (the HMAC your server computes, or your sign-in's ID token): held in memory only, sent only inside that identity, and dropped with it when another customer signs in or `identify(nil)` signs out. `setIdentityToken(_:)` replaces it; `identityTokenRefresher` lets the SDK ask for a fresh one when it runs out (at most once every 30 seconds, never twice at once). With *Require a verified app*, the app proves itself with App Attest — add the App Attest capability, and call `prepareAppVerification()` at first launch; the pass it earns is kept for 24 hours and renewed in the background, and an outage keeps the pass held. `verification` publishes what Graine made of both. New error codes `appNotAllowed`, `appNotVerified` and `identityUnverified` (`GraineServiceError.reason` says why); the SDK proves the app or refreshes the token and asks once more before you see the last two. Every new API has its Objective-C mirror on `GraineObjC`. Update `GraineInAppRTC` beside `GraineInApp`.
- **Development mode.** A debug build (`DEBUG`, or the Simulator) sends a debug token instead of proving itself with App Attest — made once per install, logged once, readable as `debugToken`; register it on the agent to use the build while *Require a verified app* is on. A release build never makes, logs or sends one unless you set `GraineConfig.debugTokenMode = .always`; `.never` makes a debug build prove itself.
- **Server tokens.** `GraineConfig.tokenProvider` — an async function that returns a short-lived token your server mints for the signed-in user (`POST /v2/client-tokens`), or nil — and every request to Graine carries it: the agent's settings, the chat's and a call's tickets, WebRTC calls, device registration, bookings, memory and past sessions. The SDK asks at start, shortly before the token expires (with jitter, backing off after a failure, never while the app is in the background), when a call rings and when Graine refuses a token; a new conversation waits at most 10 seconds for a fresh one, and a token that expires never ends a live chat or call. Without a provider nothing changes. Update `GraineInAppRTC` beside `GraineInApp`.
- **New codes:** `GraineErrorCode.tokenRequired`, `tokenInvalid`, `tokenExpired` (the SDK has already asked for a fresh token and tried once more), `tokenScope` and `keyRevoked` (final: update the app with the agent's new key), and `botCheckFailed` (websites only). `GraineServiceError.reason` carries the server's word beside the code (`scope`, `user`, `signature`…). A chat refused for its token or key is `.offline` with `GraineChat.error` and does not retry by itself; a call fails with the code at the start of its error. Objective-C: `configureWithBaseUrl:…chatCloseDelaySeconds:tokenProvider:`, `GraineObjCChat.error`, and `userInfo[@"reason"]` on every error.
- **React Native and Flutter:** `GraineCallsHost.setClientToken(_:)` and the `needClientToken` event bridge their own token managers to the native call engine.

- **Calls start with the agent's voice.** On some iPhones a call connected over WebRTC — most often one answered from a ring on the lock screen, or one placed again right after the last — could connect with nothing heard until the app was reopened. The SDK now counts a call's audio as running only once this call has it, starts it again when the system takes the phone's call audio away during a call and does not give it back within half a second, and checks that the agent's audio actually reaches the speaker: when it does not, the audio is started again, and a call that still cannot be heard ends with "The call's audio could not start." (`endCause` `audioWatch`). Update `GraineInAppRTC` beside `GraineInApp`.
- **Calls on Bluetooth headsets and car kits keep their audio when the device connects mid-call.** Moving a call to AirPods, a car kit or a wired headset — or to the loudspeaker and back — no longer looks like a call that stopped playing: the SDK gives the new route a few seconds to settle before it checks the audio again. A call started while a headset is connected starts on the headset, never the loudspeaker, and `speakerOn` follows it.
- **The agent waits for the phone's audio.** A WebRTC call tells Graine once its audio is playing, so the agent's greeting is never spoken before the customer can hear it — on calls the customer places, rings they answer and redials alike.
- **Calls stay connected on weak networks.** A WebRTC call whose connection drops, moves between Wi-Fi and mobile data, or does not come up at first now reconnects inside the same call — the conversation carries on and nothing is said twice — and a moment without any network is waited out rather than ending the call. On a slow link the SDK waits longer before it decides; on a network that blocks the usual call traffic (some offices and mobile networks) the call connects over a secure connection instead. A call moves to the fallback connection only when WebRTC truly cannot carry its audio. Update `GraineInAppRTC` beside `GraineInApp`.
- **Placing a call tries harder when the network is at fault.** A call that could not be placed because the connection failed on the way is tried a third time on a fresh connection, and never while the phone has no network.
- **`reportEvent`: the agent may speak first.** `GraineInApp.reportEvent(_:detail:data:)` is now public — the customer tapped a reminder, the app opened the chat, and the agent opens with its check-in question. It reaches the live chat, else the in-app voice call; `data` may carry `cooldown_seconds`, `max_per_session` or `quiet`. Objective-C: `reportEvent:detail:data:` and `reportEvent:detail:dataJSON:`.
- **The right reason while the agent's settings load.** `memories()`, `forgetMemory()`, `chat.newConversation()`, past sessions and `scheduleCall` wait for the agent's settings and, when they could not be loaded, throw that reason — `unavailable`, `network`, `invalidKey` or `originRefused`, with Graine's sentence — never `identityRequired` for a customer the app identified; the next call loads them again. `identityRequired` names the trait the agent identifies customers by. 502 and 504 read as `unavailable`.
- **Booking says "not yet".** While a customer is identified and the agent's settings are still to come, `bookingUnavailableReason` is `not_loaded` and the booking sheet never asks them to sign in. Read booking again in `onSessionReady` and after `identify`, rather than once at launch.
- **A request is answered only for the customer who asked.** `memories()`, `forgetMemory()`, `scheduleCall`, `startWorkflow`, `chat.newConversation()` and `chat.sessionTranscript(id:)` asked for one customer, who signs out — another customer signing in on the phone — before the agent's settings arrive, throw `identityRequired`: another customer's memories are never forgotten or shown, nor a call booked in their name.
- **A memory choice is the customer's it was made for.** A choice made before the agent's settings arrived, or taken on by an agent configured later, is never filed for the next customer on the phone — it could turn their "don't remember me" into "remember me".
- **The same customer written another way is the same customer.** Re-identifying a customer spelt another way — `Asha@Example.com` then `asha@example.com`, a phone with and without its country code, a stray space — no longer signs them out (their booked calls kept ringing this phone only by luck), remakes their chat or loses their memory choice: customers are compared as Graine keys them.
- **Booked calls say why when the agent's settings could not load.** `scheduledCalls()` and `cancelScheduledCall(id:)` throw the settings' own reason (`network`, `unavailable`…) instead of answering for this install alone.
- **One rule for a refusal's code, on every SDK.** A code Graine sends wins; otherwise 400/422 `invalidRequest`, 401 `invalidKey`, 403 `originRefused`, 404 `notFound`, 429 `rateLimited`, 502–504 and the CDN's 520–524 `unavailable`, anything else `unknown("http_<status>")`.
- **`reportEvent` data never renames the event.** On a call, as in the chat, the name and detail are the call's own, the pacing keys sit at the event's level and everything else travels under its `data`.
- `bookingAvailable` and `bookingUnavailableReason` read on another thread as the session arrives never say `not_identified` for an identified customer.

## 0.14.3

- **Past sessions, like Execution History.** The signed-in user's earlier sessions with the agent, from Call History, newest first and paged: id, start and end, duration, chat / voice / call, direction, how it ended, message count and a preview, and each one's full transcript on request. Only the user's own sessions, only on a device bound to them. `GraineChat.pastSessions`, `refreshPastSessions()`, `loadMorePastSessions()`, `sessionTranscript(id:)`.
- **A chat session closes with its screen.** When no window shows the chat, its session closes `chatCloseDelaySeconds` later (15 by default, 0 = at once, at most 300), instead of staying connected for 5 idle minutes, so a chat nobody is looking at is never an open, billed session. Opening the chat again continues the conversation from its history. `GraineConfig.chatCloseDelaySeconds`.

## 0.14.1

- **Booking follows the agent's calling hours.** `bookingSlots(day)` and the SDK's booking sheet offer only times inside the agent's calling window, in the user's time zone, so a picker of your own never offers a time Graine would refuse. The window is part of the scheduling rules (`callingWindow`: start, end, days).

## 0.14.0

- **A chat screen that goes away no longer ends the conversation.** `GraineChatView` (and the bar's chat) keeps the conversation connected until it has been idle for 5 minutes — no message either way, Graine's own idle window — instead of hanging up as it disappeared, so the chat shown again continues the same conversation, with no new welcome. `chat.close()` and `endOnBackground` end it as before.
- **"Disconnected" when Graine ends an idle conversation.** A close for inactivity (4408) or at the session's time limit (4410) no longer reconnects by itself into a conversation the customer did not ask for: the lines stay, the header reads *Disconnected*, and the next open or message connects again. A dropped connection still reconnects by itself.
- **No more stacked welcomes.** When the chat connects again and Graine cannot continue the conversation, an opening the customer never answered is replaced by the new one, and after a conversation the customer took part in, a line — *Disconnected · new conversation* — shows where the new one begins. A conversation that continues opens as before. `chat.turns` is unchanged for a chat of your own.
- **Every screen can be your own.** What Graine's chat, voice bar, call screen, booking picker and components draw is now public state: `chat.newConversationBefore` (and `GraineChatRows.build(_:newConversationBefore:)`, the window's own rows), `chat.disconnected`, `chat.wasOnline` and `chat.shown(_:)`; `voice.status`, `voice.error`, `voice.agentLevel`, `voice.micLevel` and `voice.transport`; `calls.reason`, `calls.connection` (`GraineCallConnection`, the call's connection report) and `calls.endCause`; `graine.components` and `dismissComponent(widgetId:)`; `graine.bookingSlots(day:)` and `bookingUnavailableReason`. Each has its Objective-C mirror on the `GraineObjC` facades.
- **Calls start on the loudspeaker.** `GraineCalls.speakerByDefault` (true): a call starts on the loudspeaker unless a headset, a car or AirPlay is the route, which keeps it; set it to false for the earpiece. `setSpeaker(false)` takes the call off the loudspeaker — to the earpiece, or the headset when one is connected — and `speakerOn` follows the route.
- **A call whose audio iOS never started is no longer silent.** iOS gives a call its audio only when the app is not holding its own audio session, so a call placed after the voice bar or a call before could connect with nothing heard. The SDK now lets go of the app's session before each call, and when the audio has not started 3 s after the call could begin, starts it itself; a call whose audio cannot start at all ends with "The call's audio could not start." Each step is in the device log (subsystem `ai.graine.inapp`). Update `GraineInAppRTC` beside `GraineInApp`.
- **Why a call ended.** `GraineCalls.endCause` (`GraineCallEndCause`: `localEnd`, `remoteBye`, `mediaDrop`, `audioWatch`, `providerReset`, `failed`), also on the Objective-C outcome and in the call's details on Graine.
- **WebRTC calls on a slow network.** The quicker way of setting a call up is given 1.5 s before the call is set up the usual way, and WebRTC's 12 s to connect count from when the call has been set up, so a slow setup no longer moves the call to the WebSocket.
- After the agent ends the conversation, `chat.status` is `.idle` (it read `.offline`), as on every other SDK.
- **A chat belongs to whoever was identified when it connected.** Calling `identify` after the chat opened — or for another customer, or `identify(nil)` — used to leave the chat on the connection it opened with, anonymous or someone else's, so Graine could not continue the customer's conversation. Now the chat's lines leave the screen (a line the customer typed and that has not gone out stays, and goes next), and a chat that was connected or connecting reconnects at once as the new identity while the customer is in it; otherwise the next open or message does. The same identity with other traits, or another memory choice, changes nothing on an open chat. The booked calls the chat window shows are fetched again for the new identity.
- **Chat sessions.** Each chat turn carries the session it was said in (`GraineChatTurn.session`, the id Execution Logs shows for that chat connection or call); `chat.sessionId` is the current one, from the server's session frame, and `chat.sessions` (`GraineChatSession`: id, start and end, channel, turn count, current) lists them oldest first, for a "past conversations" list of your own. A line typed before the chat connected joins the session of the connection that sends it. Until Graine sends sessions, `sessionId` is nil and the conversation is one session with no id. Objective-C: `GraineObjCChat.sessionId`, `sessionsJSON`, `GraineObjCChatTurn.session`, and `sessionId`, `sessions` and each turn's `session` in `snapshotJSON`.
- **`GraineCallsHost.setSpeakerByDefault(_:)`** and the `speakerByDefault` option of `configure`, for the React Native and Flutter call packages, as on Android: kept for cold starts, and held until `configure` when set before it.

## 0.13.1

- **A WebRTC call no longer redials while the agent is picking up.** On a slow connection the half-second wait for the agent to answer could start before the server had the call, so a call about to be answered was cancelled and dialled again: a longer *Connecting…*, and at times the agent's greeting captioned twice and an extra, empty call in the call history. The wait now starts once the server confirms it has the call, and a dial that must be made again is always ended on the server first, so each call is answered by one agent. Nothing to change in your app. The change is in `GraineInAppRTC`: update it beside `GraineInApp`, both to 0.13.1.

## 0.13.0

- **Chat window v2.** The chat window is drawn piece by piece from the style chosen in the dashboard (Chat window → Style: Classic, Soft, Bold, Glass, Minimal, Crisp, Cozy, Calm, Compact, Lively, each tunable): the header (surface, accent, gradient or none, its title start or centred, its status line), bubbles (rounded, squircle, tailed or flat, grouped, solid or gradient), times below or inside with sent marks, a wallpaper (a colour, a gradient or a pattern), chips, cards, a bar, pill or floating composer, the typing indicator (the loader, dots, a wave or words), the welcome (centred, a card or a hero), and density. A session from an older server draws the chat exactly as before (Classic). The design's tokens carry every piece: `GraineChatTokens.header`, `.bubbles`, `.timestamps`, `.wallpaper`, `.chips`, `.cards`, `.composer`, `.typing`, `.density`, `.welcome`, `.rating`, `.escalation`, `.glass` and `.preset`.
- **What the conversation is about**: `chat.pin(GraineChatPin(title:subtitle:imageUrl:badge:))` shows a context card under the header or atop the thread, where the style puts it; `chat.pin(nil)` takes it away, `chat.pinned` reads it. Never sent to the agent.
- **Attachments**: set `chat.onAttach` and the paperclip shows where the style draws one; a tap calls it — the SDK sends nothing itself.
- **The agent's suggested replies**: chips under its message (or above the composer), a tap sent as the customer's own message. For a chat of your own: `chat.quickReplies` and `chat.sendQuickReply(_:)` (`GraineQuickReply`).
- **The end of the conversation and its rating**: when the agent ends the conversation, `chat.ended` turns true and the window asks for a rating where the style does (thumbs, stars or faces). The answer is recorded on the conversation and reaches your app: `chat.onRated` and `chat.rating` (`GraineChatRating`). Rate from your own UI with `chat.rate(style:value:)`.
- **A better chat to read**: the agent's reply is revealed smoothly as it arrives; light formatting (bold, italics, lists, links, code) is drawn, never markup; a long press copies a message's words; a message that could not be sent says "Not sent · Tap to retry"; a calm banner says when the chat is reconnecting; scrolled up, a pill brings back the newest message and counts what arrived since. The call button and the microphone in the chat place a call exactly as the bar does, where the agent takes calls. The chat follows the system's text size.
- Objective-C (and Kotlin Multiplatform): `quickReplies`, `sendQuickReply:`, `ended`, `rating`, `rateWithStyle:value:`, `observeRatings:`, `pinned`, `pinWithTitle:subtitle:imageUrl:badge:`, `clearPin` and `setAttachHandler:` on `GraineObjCChat` (with `GraineObjCQuickReply`, `GraineObjCChatRating`, `GraineObjCChatPin`); `snapshotJSON` carries `quickReplies`, `ended`, `rating` and `pin`, and `themeJSON` the chat window's pieces.

## 0.12.0

- **The call screen draws its look from the dashboard.** The Garage's call screen design reaches `GraineCallView` with no app release: ten ready looks, or your own — a backdrop that is a colour, a linear or radial gradient, a mesh of glows or your logo blurred under a tint, drifting or breathing slowly; five layouts (classic, full-bleed, card, orb, minimal); the avatar's size and its ring (pulse, ripple, glow); the agent's voice as bars, a wave or an orb, moving with the agent's real voice level; captions plain, on a card, as a subtitle or as a bubble, in the middle or at the bottom; buttons solid, frosted glass or outlined, round, squircle or pill, at any size from 52 to 80, with or without labels, in a colour each; the name's and status's size and weight; and a look of its own for each moment of a call — a call your app places now has a moment of its own while it connects, saying your connecting words unless the design gives it words of its own. Words and icons always read at 4.5:1 on the backdrop. A design saved before this draws exactly as before. The lock screen's ring is still the system's.
- **The call screen moves with the agent's real voice.** `GraineCalls.agentLevel` (0–1) is how loud the agent is as it is heard — measured from the call's own audio on both WebRTC and the standard connection, eased and updated about ten times a second while it moves — and `GraineCallView`'s bars, wave, orb and rings follow it, scaled by the design's visualiser sensitivity. Draw your own visualiser from it. What the call plays, and when, is unchanged.
- **A WebRTC call that loses its network says "Reconnecting…".** While a connected call on WebRTC brings a lost network path back (it is restarted once; a call that does not come back ends as dropped, as before), `GraineCalls.isReconnecting` is `true`, `GraineCallsListener.onCallReconnecting(_:)` hears it begin and end, and `GraineCallView` shows the design's reconnecting look. Never before a call connects, and `false` again before it ends. A call on the standard connection never reconnects: losing it ends the call, as before. Objective-C: `reconnecting` on `GraineObjCCalls` and in its `snapshotJSON`; the calls host: `reconnecting` in the snapshot, beside `agentSpeaking`. The reconnecting moment is in `GraineInAppRTC` too: update it beside `GraineInApp`, both to 0.12.0.
- **Nothing on the call screen costs battery while it is still.** Motion runs only while the screen is visible and the app active, never under Reduce Motion or when the design has none, and the backdrop comes to rest on a call nobody has touched for 10 seconds.
- **`GraineCallTokens` carries the whole look** (`look`, `GraineCallLook`, its backdrop, buttons and moments; `statusText.outgoing` and `.reconnecting`), for an app that draws its own call screen.

## 0.11.0

- **Calls connect faster.** The SDK now sets each WebRTC call up with Graine's call servers directly, with a short-lived permission it fetches ahead in the background, instead of an extra hop through Graine's web service. A call that can't use it connects exactly as before. Nothing to change in your app. In `GraineInApp` and `GraineInAppRTC` 0.11.0.
- **New, optional: `GraineCalls.shared.prepareCall(reason:variables:agent:)` — the next call set up before the tap.** Call it on a screen with a call button, each time the screen appears; the tap then only dials. Pass the same reason and variables you will pass to `startCall` — anything different and the call is set up at the tap, as before. Nothing is dialled, recorded or billed before the tap: the microphone stays off until the user taps Call. The prepared call is let go when the app goes to the background, when the signed-in user, their memory choice or their time zone changes, after 4 minutes, or when a call rings.
- **Every call reports how it connected**, shown in Execution Logs: WebRTC or the standard connection (and why), whether it was set up ahead, the time from the tap to the agent's first words, and the call's audio quality. Timings only — nothing personal. Nothing to change in your app.

## 0.10.3

- **A stalled WebRTC dial is redialled after half a second, not 3 seconds.** A dial the server has acknowledged is answered within a few dozen milliseconds; one still unanswered half a second after that is cancelled and made once more on a fresh connection, and a second stalled dial continues on the standard connection, with `transportFallbackReason` `no_answer`. 0.10.2's 3 seconds only delayed that fallback. Nothing to change in your app. The change is in `GraineInAppRTC`: update it beside `GraineInApp`, both to 0.10.3.

## 0.10.2

- **Withdrawn the same day — use 0.10.3,** which redials after half a second.
- **A WebRTC call the server acknowledges but never answers is dialled again after 3 seconds.** The engine used to wait out the whole 12-second WebRTC attempt for such a call — a long *Connecting…*, then the call continued without WebRTC — because its 15-second answer ceiling could never fire inside that budget. Now, 3 s after the server's first reply with no answer, the stuck dial is cancelled and made once more on a fresh connection (what a second tap did by hand); a second stuck dial continues on the standard connection, with `transportFallbackReason` `no_answer`. Nothing to change in your app. The fix is in `GraineInAppRTC`: update it beside `GraineInApp`, both to 0.10.2.

## 0.10.1

- No change on iOS: released beside Android 0.10.1, whose SDK registers for pushes itself, to keep every SDK on one version.

## 0.10.0

- **Call permissions, asked when the app chooses.** `calls.requestCallPermissions()` (async, or `requestCallPermissions(completion:)`) asks for the microphone once, at a moment the app chooses — never on its own at launch; a call that starts without it still asks then. `calls.callPermissions` reads them: the microphone `.granted`, `.denied` (not asked yet) or `.blocked` (only Settings can change it); notifications and the full-screen ring `.notNeeded` — CallKit rings and draws its own screen. `allGranted`, and `openCallSettings(_:)` for the app's page in Settings. Types: `GraineCallPermission`, `GraineCallPermissionStatus` (`isSatisfied`), `GraineCallPermissions`.
- **The SDK says what your setup still lacks.** `calls.callSetupProblems` — a list of `GraineCallSetupProblem(code, message)`, each with the exact fix: `microphone_usage_missing`, `background_audio_missing`, `background_voip_missing` (read from Info.plist), `push_entitlement_missing` (from the embedded profile of a development or ad hoc build), `voip_pushes_not_enabled` and `no_voip_token` (15 seconds on; never on the simulator), `microphone_blocked`, `hosted_ringing_off` (no push credentials uploaded for iOS). Each is logged once a launch as a warning. A problem is never an exception: calls still work where they can.
- Objective-C: `callPermissionsJSON`, `requestCallPermissionsJSONWithCompletion:`, `openCallSettings:` and `callSetupProblemsJSON` on `GraineObjCCalls` (Kotlin Multiplatform reads them). `GraineCallsHost`: `callPermissions`, `requestCallPermissions`, `openCallSettings` and `callSetupProblems`, for React Native and Flutter.

## 0.9.0

- **Calls on WebRTC, opt-in.** A new package, `GraineInAppRTC` (`https://github.com/GraineAI/inapp-ios-rtc`, or `pod 'GraineInAppRTC'`): add it beside GraineInApp and the native calls — the ones the customer places and the ones your agent rings — carry their audio over WebRTC, with a jitter buffer, loss concealment and the platform's echo canceller. Nothing else changes in the app; the calls find the module by themselves (`GraineRTC.install()` exists for builds that strip code nothing references). GraineInApp itself still has no dependencies, and an app that does not add the module never downloads it.
- **A call WebRTC cannot carry continues on the WebSocket** inside the same call — no second ring, "Connecting…" a moment longer. A call the agent cannot take at all (no credit left, the agent switched off or deleted) ends with that reason instead of trying again.
- **`GraineCallsConfig.callTransport`**: `.auto` (the default — WebRTC when the module is in the app), `.websocket` or `.webrtc`. The agent's **In-app call audio** setting in the dashboard can keep its calls on the WebSocket without an app release. **`calls.transport`** says which one carried the call and **`calls.transportFallbackReason`** why a call that tried WebRTC did not (`mint_failed`, `register_failed`, `no_response`, `no_answer`, `ice_timeout`, `error`). Objective-C: `callTransport`, `transport` and `transportFallbackReason` on `GraineObjCCalls`; the calls host: the `callTransport` option and `transport` / `transportFallbackReason` in the snapshot.
- With the module in the app, a call Graine rings gets ready while it rings, so answering connects at once; a declined or missed ring lets go of what it prepared.
- **`chat.clear()`** empties the chat on screen, as Android's and Flutter's `clear()` do — the screen only: the conversation goes on, a message still waiting for the connection is still sent, and nothing Graine keeps (the conversation that continues, what the agent remembers) is touched; `newConversation()` starts over. Objective-C: `clear` on `GraineObjCChat`.
- **`answerComponent(widgetId:data:summary:)`** is public: answer a component from a UI of your own, on the conversation that is live — the chat (the structured answer, then the sentence that is the customer's turn), else the call. Objective-C (and Kotlin Multiplatform): `answerWidgetWithId:dataJSON:summary:` on `GraineObjCChat`, beside the chat's upcoming calls — `upcomingCalls` (also in `snapshotJSON`), `refreshUpcomingCalls` and `cancelUpcomingCall:`.
- **The captions switch**, as React Native's: `voice.captionsOn` (on by default), `setCaptionsOn(_:)` and `clearCaptions()`. `GraineAgentBar` shows the line being said only while it is on; what is said stays in `captions` either way, and `clearCaptions()` forgets it without ending the call. Objective-C: `captionsOn`, `setCaptionsOn:` and `clearCaptions` on `GraineObjCVoice`, whose `snapshotJSON` now carries `captionsOn` and `captions`.
- **The design's tokens for a bridge**: `themeJSON` on `GraineObjC` — `theme` as the contract's token JSON (Android's `ThemeTokens.toJson()` shape, the chat's and the call's tokens included) — and a `theme` event when they change (the session arriving, the device switching light and dark). Kotlin Multiplatform's `Graine.theme` reads them.
- Objective-C: `currentVariables` and `currentVariablesJSON` on `GraineObjC` — `currentVariables()`, for an app or a bridge; Kotlin Multiplatform's `Graine.currentVariables()` reads them.
- **The rows a chat window draws, for a chat of your own**: `GraineChatRows.build(turns)` — a bubble per message, one "Voice call · 6:05 PM" row for a run of an earlier call's turns (`GraineChatRow`: `.day`, `.voice`, `.turn`), and a day line (Today, Yesterday, a date) wherever the day changes — with `dayLabel`, `callLabel`, `callSpoken`, `clock`, `offersStarters` and `offersNewConversation`. What `GraineChatView` draws, now public, as React Native's `chatTurnRows`, Android's and Flutter's `ChatRows` and Kotlin Multiplatform's `GraineChatRows`.
- `voice.viewOpened()` / `viewClosed()`, as Flutter's: a voice UI of your own on screen counts as `GraineAgentBar` does — a page still loading behind it is the customer's wait, reported as `slowConnect`.
- **Variables over the ticket's kilobyte are trimmed to fit, not all dropped.** A chat's variables past 1 KB lost the whole set on the way to the agent — and a call's, when its own alone passed it. Now `who_called` and `call_reason` ride first and the biggest of the rest are left off, one at a time, until the rest fit — the same rule on every SDK (React Native's `variablesForTicket`, pinned by the shared vectors).
- **`scheduleCall`'s own refusals say the booking sheet's words.** Booking switched off, too soon and too far — refused before anything is sent — now read "Booking a call isn't available right now", "Pick a time at least 5 minutes from now" ("1 minute" for one, where it said "1 minutes") and "Pick a time within 14 days", the same on every SDK and the website.

## 0.8.0

- **Booking a call, drawn by the SDK.** `presentBooking(reason:)` shows the booking sheet over whatever is on screen — a sheet on an iPhone, a centred panel on an iPad — in the agent's design: the day (chips from today to the furthest day the agent allows), the time (the system's time wheel, every 5 minutes, only times the agent's rules allow), the phone's time zone, "What's it about? (optional)" and **Book call**. It returns the booked call once the sheet closes, or nil when the customer closes it without booking. A refusal stays in the sheet as one line in plain words ("Pick a time at least 5 minutes from now", "That time is outside the hours we can call — pick another", "Sign in to book a call", …). SwiftUI: `.graineBookingSheet(isPresented:graine:reason:onBooked:)` and `GraineBookingView`; UIKit: `GraineBookingViewController`; Objective-C: `presentBookingWithReason:completion:`.
- **`bookingAvailable`**, on each agent (and on `GraineObjC`): Graine rings this iPhone, the agent lets customers book, and the customer is identified with the trait the agent's Identity setting names. Show your own "Call me" button only then.
- **The chat window offers "Book a call"** where booking is available: under the booked calls in the Upcoming calls card, or on its own in the card's place when none are booked — never when the design hides the booked-calls card. A booking refreshes the card.
- **A call never sits on "Connecting".** Everything before the conversation opens — the agent's configuration, the ticket and the connection — now has one 20-second deadline; past it the call fails with "The call could not connect within 20 seconds." Before, each step's own timeout could add up to most of a minute.
- **A call is connected once it can be heard.** If the conversation opens before CallKit has activated the call's audio, the SDK waits 3 seconds, then starts the audio itself, once; still no audio 3 seconds later, the call fails with "The call's audio could not start." instead of staying open and silent. With `debug` on, CallKit activating and deactivating the call's audio is logged.
- **A call starts at once on the configuration the SDK already has** — this launch's, or the one kept on the device — and refreshes it behind the call, instead of waiting for the network first.
- The prompt's variables are no longer added to the ticketed connection's URL — a call's or a chat's — which never read them (they ride the ticket); the direct connection still carries them.

## 0.7.0

- **Every piece of the chat is set in the dashboard** (Embed & Widgets → Appearance → Chat window): **Booked calls** (the Upcoming calls card, and its title), **Earlier messages** and the **New conversation button**. `GraineChatTokens` gains `showUpcomingCalls`, `upcomingTitle`, `showHistory` and `newConversation` — on, and the SDK's words, unless the design says otherwise. With Earlier messages hidden, a customer who comes back finds a chat that opens like a new one (the empty chat, the starters) while the agent still continues the conversation. `chat.newConversation()` and `scheduledCalls()` work whatever the chat shows. The bar's sheet, panel and full screen now offer New conversation as the compact window does.
- A multi-select answers with its button's label, then the names — "Taken: Morning and Evening" — where it said "Let's taken Morning and Evening."; it is the customer's own line in a text chat.
- **Conversations continue.** An identified customer who comes back finds the chat where they left it: the chat restores the earlier conversation the server sends when it opens (no welcome then — the customer types next), followed by anything still waiting to be sent. `GraineChatTurn` gains `restored` and `channel` (`GraineChatChannel`: `.chat`, `.voice`). The chat window draws a day line where the day changes (Today, Yesterday, a date) and an earlier call as one "Voice call · 6:05 PM" row, never its transcript; the starters are not offered on a conversation that continues (`awaitingFirstMessage` is false). `forgetMemory()` also clears the chat on screen — only once it succeeded.
- **A new conversation.** `try await chat.newConversation()`: the chat hangs up, Graine lets go of the conversation it kept for this agent and customer, the chat clears and opens fresh, with the welcome and the starters; memories are untouched. `GraineChatView`'s header offers it (a compose icon, `compose` in the SDK's icons) while an earlier conversation is on screen.
- A multi-select list's button says "Pick 2 more" — not "Pick 2 more to taken" for a list whose button says Taken. A full-screen component that arrived in the chat no longer says "Still listening": that footer is a call's.

- **A bigger chat window.** The dashboard sets how big the bar's chat opens (Embed & Widgets → Appearance → Chat window → Window size): Compact, the window above the bar as before; Large, a sheet over most of an iPhone (the app dimmed behind it, a handle to drag it closed) or a 420-wide panel in an iPad's corner; Full screen, the whole screen with the chevron leading the header. `GraineConfig(chatSize:)` chooses for the app, and `chat.open(size:)` for one open — which also moves a mounted bar to the chat. `GraineChatSize`, `GraineChat.openedSize`, `GraineChatTokens.size`.
- `GraineCallsHost` says which agent each call is with — `agent` (the agent's name) on the snapshot, `incoming`, `outcome` and `action` — and gives the React Native or Flutter app's actions and variables to every agent, so a call with any of them can run them.
- **Several agents in one app.** `GraineInApp.configure(_:name:)` configures more agents beside the default, each with its own publishable key — a support agent in Help, a sales agent on Plans — and `GraineInApp.named(_:)`, `.all` and `.shared` (the default) find them. Hand one to a view: `GraineChatView(graine:)`, `GraineAgentBar(graine:)`, `GraineLauncher(graine:)`, `GraineWidgetView(graine:)`. Each agent has its own design, chat, voice bar, actions, and scheduling and memory requests; the person, the device and the screen are the app's: `identify` on any agent identifies the customer for all of them (`identify(nil)` signs out everywhere), and so do the memory choice, the install id, `setScreen`, `track` and taps. One conversation at a time across agents. `GraineInApp.name`.
- **Calls with several agents.** `calls.startCall(reason:variables:agent:)` calls the agent you name. A ring Graine sends says which agent it is from, and rings with that agent's name, icon, ring and call screen — after a restart too, from the session kept for each agent. The device registers with every agent whose workspace rings the app. `GraineCalls.agent`, `GraineIncomingCall.agentId`, `GraineMissedCall.agent` (a call back goes to the agent that rang).
- `GraineCallsHost` options take `agents` (`{name: {publishableKey, baseUrl?}}`) and `startCall` takes `agent`, for the React Native and Flutter packages.

- **The chat.** A typed conversation with your agent on its own connection: `GraineInApp.shared.chat` (`GraineChat`) — `open()`, `send(_:)`, `close()`, `retry()`, and `turns`, `status` and `typing` to draw from. One bubble per reply (each reply ends on its own end marker, so two replies are never merged), a typing bubble from the customer's message until the first words, a message typed while offline shown at once and sent when the chat is back, and a dropped connection made again on its own (1, 2, 4, 8, 15 and 15 seconds apart, then offline until the customer sends something or you call `retry()`). The agent sees your screen and runs your actions, and the components it draws arrive in the same views as on a call.
- **`GraineChatView`** (SwiftUI) and **`GraineChatViewController`** (UIKit): the chat as a screen, in the brand's design.
- **The bar follows the dashboard's choice of call, chat or both** (Embed & Widgets → What visitors get, and which opens first): a chat-only agent shows the chat window and no microphone, a voice-only agent no switch, and both shows the switch. `GraineAgentBar(surface:)` picks which opens; it can never add a surface the dashboard withheld. One conversation at a time: opening the chat ends a call, starting a call closes the chat, and a native call holds the chat until it is over.
- **The bar draws the agent's components** above itself — unless your app mounts its own `GraineWidgetView`, which then draws them alone, as before. `reopenComponent()` puts back the last component the customer closed.
- **Who the customer is, for memory.** `identify(_:memory:)`: the trait the agent's Identity setting names (`user_id` unless the dashboard says `email`, `phone` or a custom trait) is who the customer is for memory. Its value is sent only on the requests that start a conversation — never in the prompt's variables or the screen context, which no longer carry that trait — and a placeholder ("guest", "null", a masked value) is nobody. `memory: false` keeps a customer's conversations out of memory, and is remembered for them on the device; `setMemory(_:)` changes it; `forgetMemory()` deletes what the agent remembers about them. `identify(nil)` signs out, and so does another customer signing in on the same phone: the device stops being the last customer's.
- **`installId`**: a UUID made on first launch and kept in the Keychain (this device only, through reinstalls), sent with the identity.
- **Calls Graine rings.** When your workspace has Graine ring its customers (In-app calling, in the dashboard), `calls.enableVoIPPushes()` is all the app does: the SDK registers the VoIP token with Graine (on every new token, and at most daily otherwise, with the build's APNs environment), rings Graine's pushes (`hosted: "1"`) exactly as it rings yours, and reports what became of every ring — ringing, answered, declined, missed, failed, ended. `onToken` is now optional; `voipTokenUpdated(_:)` is for an app with its own push registry.
- **Calls the customer books**: `scheduleCall(at:reason:)`, `scheduledCalls()` and `cancelScheduledCall(id:)`, when the agent lets customers book. Refusals are `GraineServiceError` with a typed `code` (`tooSoon`, `tooFar`, `outsideWindow`, `tooManyPending`, `schedulingOff`, …).
- **Every call carries its id and who the customer is** on its ticket, so the conversation is joined to the call that rang, and memory works on calls as in the chat.
- **The call screen is the brand's.** `GraineCallView` draws the design's call tokens: the background or its gradient, the avatar (logo, launcher glyph or initials) in the chosen shape, the design's typeface, the brand's words for each state, the timer and captions when the design shows them, the controls in the design's order and colours — and a transcript control, when the design offers it. A ring Graine sent for a booked call says "Scheduled call"; a ring nobody answered stays as "Missed call" with Call back (`calls.callBack()`) and Close (`dismissMissedCall()`). `calls.showsCallScreen` says when to present it. The last session's design is kept on the device, so a push that wakes a closed app draws in it. Without a design it is the screen it always was. CallKit's own screen shows the call's name and, unless you set `iconTemplateImageData`, the brand's launcher glyph.
- `GraineCalls.hosted`, `.missedCall` and `.transcript`.
- **Screen context**: `updateField(_:)`, `removeField(_:)` and `clearScreen(_:)`; taps on named controls reach the agent as `tap:<name>` (an accessibility identifier, or a button's label — never a value), any other as `tap:screen`, at most two a second and only while a screen is set (`GraineConfig.captureTaps`, on by default); `tap(_:)` and the SwiftUI `.graineTap(_:)` name one yourself. Friction reaches the agent in the chat as on a call.
- `GraineListener.onChatMessage(_:)`: the agent finished a message in the chat (`proactive` when it spoke up unasked).
- `GraineCallsHost`: `setMemory(_:)` and `installId()`, for the React Native and Flutter packages.
- **`memories()`**: what the agent remembers about the signed-in customer (`GraineMemory`: `id`, `text`, `createdAt`, `updatedAt`), newest first — to show people what is kept about them, beside `forgetMemory()`.
- **The chat window, as designed** (Web components → Design → Chat window): its header colours (an accent header's dot in its own text colour), the brand's title and subtitle (or the heading and "Online"), the avatar it chose, a dotted pattern behind the messages, an empty chat that shows the avatar and the title, the brand's starters above the composer until the customer says something, and an **Upcoming calls** card with the customer's booked calls — the time in their own zone and words, and Cancel. `GraineChat.upcomingCalls`, `refreshUpcomingCalls()` and `cancelUpcomingCall(id:)`. Filling a screen, the chat draws no frame.
- **The call screen, as designed**: Graine Classic's before any session; the brand's Call back colours on a missed call, which closes itself after 30 seconds; a ring pulsing from the avatar while it rings; the speaker in the SDK's own icon set; the status line "0:42 · Muted", or "Muted", "Speaking", "Listening" without the timer. The brand's ring (`graine` or `soft`) is written as a sound file for CallKit (an SDK cannot add one to the app's bundle; should the system not find it, the phone's own ringtone rings).
- **Scheduling, owned by the SDK.** `GraineScheduledCall` is `id`, `at` (`Date?`), `status` (`GraineCallStatus`: scheduled, ringing, answered, completed, declined, missed, failed, cancelled, expired, noDevice, or `unknown` with the server's word), `source` (`GraineCallSource`: agent, app, dashboard, api, unknown), `reason`, `isUpcoming` (scheduled or ringing) and `canCancel` (scheduled). `schedulingRules` (`GraineSchedulingRules`, from the session: `usersCanBook`, `minLeadMinutes`, `maxDaysAhead`, `maxPendingPerUser`, `ringTimeoutSeconds`, `callName`, `hostedRinging`, `platforms`, `earliest(now:)`, `latest(now:)`) — and `scheduleCall` checks them before it sends anything (`schedulingOff`, `tooSoon`, `tooFar`). `cancelScheduledCall(id:)` returns the call's status afterwards; `forgetMemory()` returns how many memories were deleted.
- `GraineServiceError` has a typed `code` (`GraineErrorCode`, `unknown` for a word this build does not know, `network` for no answer) and, for `rateLimited`, `retryAfterSeconds` from the server's `Retry-After`.

## 0.6.2

- **A call keeps its own variables, however many the app has.** The ticket carries at most twelve variables and a kilobyte, and everything was dropped when the app's own made it longer — `who_called` and `call_reason` with them. The call's own now go first and the app's are added while they fit, as on Android.
- A call the customer places gets an id of the same shape on every platform: `call_` and a lowercase UUID.

## 0.6.1

- **Answering a call checks the microphone**, as placing one does. CallKit's answer is never held up: once it is fulfilled, a granted microphone connects the call, a refused one ends it `failed` ("The microphone permission was not granted.") after `answered`, and one never asked for is asked for while the call stays connecting — refused, or no answer within 60 seconds, ends it the same way.
- `GraineCallsHost` takes a `debug` option, so React Native and Flutter apps can turn on the SDK's debug log for calls.

## 0.6.0

- **Calls like WhatsApp**, through CallKit and VoIP pushes: `GraineInApp.shared.calls` (`GraineCalls`). The customer calls your agent with `startCall(reason:variables:)`, which returns the call's id, or your agent rings the customer through a VoIP push — `enableVoIPPushes(onToken:)`, or `reportIncomingCall(payload:completion:)` for an app with its own `PKPushRegistry`. Calls use the system's call screen, answer from the lock screen, work over Bluetooth and keep going with the screen off. One call at a time.
- **Every VoIP push rings**, as iOS requires. A push that arrives during a live call is shown and ended at once, and your app hears it as `missed`; one that is not an agent call is ended at once too, and heard as `failed` if it carries a `call_id`. The push your server sends: `type: "agent_call"`, `call_id` (required), `reason`, `caller_name` and `variables` (a JSON object, as a string).
- **The call's audio runs in your app**, with the platform's echo cancellation: the earpiece by default, Bluetooth headsets, `setSpeaker(_:)` and `setMuted(_:)`. Audio starts when CallKit hands it over, and the agent's greeting waits for it. Interruptions and route changes are handled.
- **The same agent and context as the assistant bar**: who the customer is (`identify`, `setVariables`), the current screen, and your registered actions. Each call also sets `who_called` (`"customer"` for `startCall`, `"agent"` for a ring) and `call_reason`; the push's `variables` win over the rest.
- **Outcomes for your server**: `GraineCallsListener` reports every call's outcome with its id — `answered`, `declined`, `missed` (no answer within `ringTimeout`, 30 s by default), `ended(.local | .remote | .failed)` and `failed(reason)` — plus incoming calls and state changes.
- **Your call screen, or the SDK's**: `GraineCalls` is an `ObservableObject` (`state`, `callId`, `callerName`, `muted`, `speakerOn`, `agentSpeaking`, `caption`, `connectedAt`); `GraineCallView` is a SwiftUI call screen with mute, speaker and end, and answer and decline while it rings.
- `GraineCallsConfig`: `displayName`, `ringtoneSound`, `iconTemplateImageData`, `includesCallsInRecents` (off by default) and `ringTimeout`. Your app adds `UIBackgroundModes` `audio` and `voip`, Push Notifications, and `NSMicrophoneUsageDescription`.
- `GraineCallsHost`, for the React Native and Flutter call packages: they drive these same calls through it, and it keeps their options so that a VoIP push that wakes your app rings before any JavaScript or Dart has run. A native app uses `GraineInApp.shared.calls` and never needs it.
- Starting a call ends a conversation in the assistant bar, and the bar cannot start one while a call is live. The assistant bar is otherwise unchanged.
- `GraineSessionConfig.wsHost`, filled in by the server.
- A privacy manifest (`PrivacyInfo.xcprivacy`): the required-reason APIs the SDK calls — system uptime and `UserDefaults` — and no tracking.

Guide: [In-app calling](https://www.graine.ai/docs/in-app/calling).

## 0.5.0

- A connect that says where it is. The engine now reports a connect's stage (`graine:progress`: registering, dialling, retrying, switching, failed — `contract/DESIGN.md`, "Connecting"). The voice bar draws a retry, or a move to the other transport, as the loader's "reconnecting" moment in the brand's own words; after 4 s of waiting on a connect it says "Still connecting…" — but only while the brand's connecting words are the default "Connecting…": a wording the brand chose, often not English, is never replaced. When nothing could carry the call it says "Couldn’t connect · tap to retry", and the microphone (or a tap on the status) places a new call. A stage this build does not know is ignored.
- `GraineVoice.connectStage` (registering, dialling, retrying, switching, or nil outside a connect), `.slowConnect` (the customer has waited on this connect — their bar open with the page not there yet, or a call they asked for not yet answered — past `GraineConfig.Timing.slowConnectMs`, 4 s by default) and `.callFailed` (the last start could not be connected on either transport; cleared by `start()`, an answered call, `end()` and `detach()`), for an app that draws its own bar.
- The brand's logo is drawn whole. Wherever it stands in for the launcher glyph — the launcher, the voice bar's avatar, the chat header's mark — it is fitted into the largest square its shape holds (70% of a circle, a squircle or a pill's height; 80% of a rounded or square shape), proportions kept, never cropped: the avatar drew it filling the circle, which cut a wordmark down to its middle and a square logo's corners off. It sits on its plate, `appearance.logoPlate` (`contract/DESIGN.md`, "The brand's logo"): the accent, or white with a hairline in the design's border colour (a pill's label then in near-black), so a logo in the brand's own colour no longer vanishes on the brand's own accent. Absent, it is the accent, as before. A logo that will not load gives way to the first letter on the accent.
- `GraineNativeAppearance.logoPlate` — `GraineLogoPlate.accent` or `.white` — for an app that draws its own launcher.
- Six new designs in the dashboard — Swiss Grid, Precision, Japandi Calm, Fintech Clear, Bauhaus and Gamified — reach this SDK as tokens, as every design does, with no release; the contract tests read every case in `contract/design.json`, those six included.

## 0.4.0

- Window chrome: the chat, caption and components open as desktop windows when the design says so — Desktop Buddy does. With the design's `chrome` set to `window` (`contract/DESIGN.md`, "Window chrome"), the caption card above the bar and every component card carry a title bar across the top: `surfaceRaised`, outlined below, in the card's own top corners, with the three traffic lights at the left and a centred title in SF Mono, lower case, in `textMuted` — "captions" on the caption; on a component card its own title, which moves up into the bar and is not drawn again below (the rows keep theirs), over a body on `surface` rather than `surfaceRaised`, so the bar reads as a title bar — Desktop Buddy's white window under a grey bar. The chat window (drawn complete, though this package carries calls only and does not show it yet) takes a title bar in place of its header: the heading after the online dot, the collapse chevron at its right end. The "coming" loader and the answered row are unchanged. Every other design draws exactly as before, and so does a session from a server that sends no `chrome`.
- `GraineThemeTokens.chrome` — `GraineDesignChrome.none` or `.window` — for an app that draws its own UI.

## 0.3.0

- The voice bar is the Garage's design, element by element. With a design, `GraineAgentBar` draws exactly what the dashboard's phone preview shows (`contract/DESIGN.md`, "Voice bar"): a 60-point bar on `surface` — frosted with glass — outlined, at `radius.xl`, with the floating shadow or the solid hard offset; the accent avatar with the launcher glyph (else the logo, else the first letter); the name and a status line whose four-bar meter moves at the design's pace (still under Reduce Motion or a design with no motion); a microphone that starts the call and then mutes it; and an end button that hangs up, or closes when there is no call. The line being said rides above it on a caption card, "YOU" over the customer's own lines, and rises into place with the design's easing. The status words are the contract's, in sentence case — including "Thinking…" with the dashboard's loader while the agent works out its answer. Without a design, the bar looks exactly as before.
- Icons in the design's style. The bar's icons are the SDK's own set — microphone, muted, hang up, send, chat, call, chevron, close — drawn from the same path data the dashboard draws, as outline, sharp, filled or duotone at the design's stroke. No emoji or symbol-font stand-ins.
- The design's typeface, loaded by the SDK. The SDK fetches the faces the design draws with from Graine (`/api/embed/font`), keeps them on disk, registers them and redraws the bar, the caption, the launcher and the components in them; until a face arrives, or if it never does, the system font at the same weight, silently. The app names no font. A family the app ships itself (`GraineConfig.fonts`, or bundled under its own name) wins and is never downloaded.
- `GraineVoice.phase` — idle, connecting, reconnecting, thinking, speaking or listening — for an app that draws its own bar.
- `GraineAgentBar(onClose:)`: called after a hang-up, or a close with no call, once the goodbye has left the speaker.
- Transitions use the Garage's curves for the standard and emphasized easings.

## 0.2.0

- Every surface draws the brand's design. The dashboard's Design editor saves a philosophy and a few knobs; the session carries them resolved into light and dark tokens (`GraineSessionConfig.design`), and the bar, the components and the loader draw those tokens as `contract/DESIGN.md` describes — colours, type, corners, outlines, shadows (or the solid offset), glass, bubble style and motion. The SDK never resolves a philosophy itself, so a new one needs no release. Without a design (an older server), everything looks exactly as before.
- `GraineLauncher`: the floating button, in the design's shape (circle, squircle with continuous corners, rounded square, square or pill), accent and glyph — or the brand's logo, else the first letter. The glyph is drawn from its SVG path, so it is on screen in the first frame, offline included.
- `GraineInApp.design` and `.theme` (the tokens for the device's current light or dark, picked again when it switches), `GraineListener.onTheme`, and `GraineGlyph.url` for an app that draws its own launcher from the glyph image.
- `GraineConfig.fonts` maps a design font family to the name the app bundles it under. A family the app does not bundle is drawn in the system font, silently.
- Motion follows the design's duration and easing, and the system's Reduce Motion always wins.

## 0.1.1

- Back in the foreground, an idle engine is told to get ready again (`graine:warm`). The engine keeps its line ready so a tap costs only the call itself, but a phone drops that idle connection while the app is in the background. The SDK now tells the engine when the app returns — only when the page is ready, never during a call.
- Connecting is faster in the hosted engine itself — a warm tap connects in about 0.2 s — with no change to this package.

## 0.1.0

First release.

- `GraineInApp` and `GraineVoice` host Graine's voice engine in a Swift package.
- Screen context, prompt variables and in-app actions, masked on the device before anything leaves it.
- Components the agent draws, the loader, the draggable keyboard-aware bar, friction detection and connection quality.
- Tested against the same contract as the React Native, Android and Flutter SDKs.
