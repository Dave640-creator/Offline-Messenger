# Offline Messenger

A Flutter chat app that works entirely over Bluetooth — no internet, no
Firebase, no backend. Two nearby phones discover each other, connect, and
exchange messages in real time, with full history saved locally in SQLite.

## Project layout (clean architecture)

```
lib/
  models/             Plain data classes (ChatMessage, BluetoothDeviceInfo, WireEnvelope)
  services/           Bluetooth, SQLite, permissions, and foreground-service logic — no UI code
  state/               ChangeNotifier providers connecting services to screens
  screens/             HomeScreen (scan/discover), ChatScreen (conversation)
  widgets/             Reusable UI pieces (bubbles, device cards, status badge, pairing overlay)
  theme.dart           Centralized colors/type
  main.dart             App entry point
android/app/src/main/kotlin/.../
  BluetoothForegroundService.kt   Keeps the BLE connection alive while backgrounded
  MainActivity.kt                  Method channel bridge for the above
```

UI never talks to `flutter_blue_plus` or `sqflite` directly — it only calls
into `ChatProvider` / `ScanProvider`, which call into `BluetoothService` /
`DatabaseService`. That separation is what makes each layer swappable.

## Setup

1. Install Flutter (3.x) and run `flutter doctor` to confirm your
   toolchain.
2. From this folder: `flutter create . --org com.offlinemessenger --project-name offline_messenger`
   — this generates the native `ios/` project scaffold and fills in the
   rest of `android/` (gradle files, etc.) that aren't practical to
   hand-write outside a real Flutter SDK. **The `--org` flag matters
   here**: the Kotlin files in `android/app/src/main/kotlin/com/offlinemessenger/app/`
   and the `<service android:name=".BluetoothForegroundService">` entry
   in `AndroidManifest.xml` assume the app's package/applicationId is
   `com.offlinemessenger.app`. If you use a different org or already ran
   `flutter create` with different values, either match it to that, or
   move the Kotlin files to your actual package path and update the
   `package` declaration at the top of both `.kt` files to match.
3. Merge the keys in `ios_Info_plist_additions.plist` into the generated
   `ios/Runner/Info.plist`.
4. `flutter pub get`
5. `flutter run` on two physical devices (BLE doesn't work in most
   simulators/emulators — see below).

## ⚠️ One real gap you need to close: BLE peripheral mode

This is important enough that it shouldn't be buried in code comments.

BLE chat between two phones needs one device to advertise a GATT service
(the **peripheral**, like a server) and the other to scan and connect to it
(the **central**, like a client). `flutter_blue_plus` — the package used
here — only implements the **central** side. It can scan, connect, read,
write, and subscribe to notifications, but it cannot make a phone advertise
its own GATT service and respond to writes.

I've structured `BluetoothService` so this is a single, clearly-marked
integration point (`startAdvertising` / `stopAdvertising` in
`lib/services/bluetooth_service.dart`), with everything else — scanning,
connecting, sending, receiving, UI — already wired against the *result* of
that integration, not against any particular plugin. Two practical paths
to finish it:

- **Swap in `bluetooth_low_energy`** (or a similar plugin that implements
  GATT peripheral mode on both Android and iOS), and implement
  `startAdvertising`/`stopAdvertising` to add the chat service and forward
  incoming writes through `WireEnvelope.tryDecode(bytes)`, routing the
  result the same way `connectToDevice`'s notify listener already does
  (text envelopes to the message stream, typing envelopes to the typing
  stream, **and pairing envelopes to the pairing stream — see below**).
  This is the lowest-effort path to a real working build.
- **Write small native modules** (Kotlin `BluetoothGattServer` on Android,
  `CBPeripheralManager` on iOS) if you need tighter control than a plugin
  gives you, and bridge them via Platform Channels.

Until that's filled in, one phone can scan and "see" a peer only once the
peer is advertising — so for a first test, treat one phone as primarily
the "host" (gets the peripheral code working first) and the other as the
"scanner" using the already-complete central-side code in this repo.

## Pairing confirmation

Any device advertising the chat service is connectable by default on BLE,
which means without some confirmation step, "Offline Messenger" is really
"anyone within ~10-30 meters can message you" -- not great for a chat app.
To close that gap, every connection now goes through a short handshake
before it's treated as trusted:

1. The connecting (central/client) side generates a random 6-digit code
   and sends it as a `WireMessageType.pairRequest` envelope.
2. Both devices show the code on screen (`PairingOverlay` widget) -- the
   side that generated it sees "share/compare this code", the side that
   received it sees the code plus Accept/Reject buttons.
3. The connection only reaches `DeviceConnectionState.connected` -- and
   the chat screen only unlocks -- once a `pairResponse{accept: true}`
   envelope comes back. A 30-second timeout treats no response as a
   rejection.

This is implemented end-to-end on the central/client side already (see
`BluetoothService.connectToDevice` and `_generatePairingCode`). The
*receiving* side of the handshake -- showing the Accept/Reject prompt to
a user being connected *to* -- depends on peripheral mode existing at
all, so it'll start working automatically once that gap (above) is
closed; no further protocol changes needed.

This is a lightweight "did a human on both ends confirm this" check, not
cryptographic pairing -- there's no key exchange, and the code travels
in plaintext over the already-established GATT link. It stops casual/
accidental connections and a same-room stranger silently connecting, but
it would not stop a determined attacker actively monitoring the BLE
traffic. That tradeoff felt right for a local chat app; flag it if your
use case needs stronger guarantees.

## Keeping the connection alive in the background (Android)

Android can suspend or kill a backgrounded app's process within seconds
to a few minutes (the exact timing varies a lot by OEM), which silently
drops the BLE connection. `BluetoothForegroundService.kt` addresses this:
once a connection reaches `connected`, `ChatProvider` calls into it via
`ForegroundServiceController` (a thin Dart wrapper over a MethodChannel)
to start a foreground service with a persistent "Connected to [name]"
notification, which meaningfully extends how long Android lets the
process keep running unattended. The service is stopped again on
disconnect or when the chat screen disposes.

A few things worth knowing:
- **This only covers leaving the chat screen / backgrounding while still
  technically "in the app."** `ChatProvider.dispose()` stops the service
  when the chat screen itself is torn down (e.g. back button), not when
  the whole app is merely backgrounded (e.g. home button, switching
  apps) -- in the backgrounded-but-still-on-the-chat-screen case, the
  service *should* keep running and keep the connection alive, since
  `dispose()` hasn't fired. If you find the connection still drops when
  backgrounding without leaving the screen, check `adb logcat` for
  whether Android killed the foreground service anyway (more aggressive
  OEM battery management, e.g. some Xiaomi/Samsung power-saving modes,
  can still kill foreground services despite the elevated priority) --
  that's an OS/OEM-level battery restriction the app can mitigate but
  not fully override.
- **iOS has no equivalent.** It manages backgrounded Bluetooth through
  the `bluetooth-central`/`bluetooth-peripheral` background modes
  declared in `ios_Info_plist_additions.plist` instead, which is a
  different (and more limited) mechanism. `ForegroundServiceController`
  is a no-op on iOS so the Dart code doesn't need to branch on platform,
  but the actual background-survival behavior will differ between the
  two platforms.
- It requires `POST_NOTIFICATIONS` permission on Android 13+, requested
  automatically right before the service starts
  (`PermissionService.requestNotificationPermission`). If denied, the
  service still starts (so the connection-keeping benefit isn't lost),
  it just won't show the notification.

## Why BLE instead of classic Bluetooth (RFCOMM/SPP)

Classic Bluetooth socket libraries (`flutter_bluetooth_serial` and similar)
are Android-only and largely unmaintained — they won't run on iOS at all.
BLE works on both platforms and is the actively-maintained path, at the
cost of the central/peripheral split explained above. If you only ever
need Android-to-Android, swapping the whole `BluetoothService` for a
classic-socket implementation is also a reasonable option, and the same
clean separation (UI → provider → service) means nothing outside that one
file would need to change.

## Features implemented

- Device discovery scoped to this app's own chat service UUID, so the
  list doesn't fill with unrelated nearby BLE gadgets
- Connect / disconnect with live status (Searching / Connecting /
  Confirm pairing code / Connected / Disconnected / Failed)
- A pairing confirmation handshake gating every connection, so the app
  doesn't silently connect to any device in range (see above)
- Real-time send/receive over GATT write + notify characteristics, using
  a small JSON envelope (`lib/models/wire_envelope.dart`) instead of raw
  text, so chat messages and control signals (typing, pairing) share one
  protocol
- Full chat history persisted in SQLite, reloaded instantly on reopening
  a conversation
- Vibration on incoming message
- Optimistic send with per-message status (sending → sent/failed)
- Live typing indicator: outgoing keystrokes are debounced into
  `typingStart`/`typingStop` envelopes (`ChatProvider.onInputChanged`,
  wired to the message field's `onChanged`), and incoming signals drive
  the animated indicator with a 6-second idle-timeout safety net in case
  a `typingStop` envelope is ever lost
- A native Android foreground service that keeps the BLE connection
  alive while the app is backgrounded (see above for what it does and
  doesn't cover)

## Known follow-ups

- Peripheral/advertising mode (above) — the one blocking item for a fully
  working two-phone build; once it's in, both the message protocol and
  the pairing handshake work without further changes
- Message chunking for payloads near/over the negotiated BLE MTU (long
  messages aren't split/reassembled yet)
- Multi-conversation list / device nickname persistence
- Delivery acknowledgment: `MessageStatus.sent` currently just means the
  local GATT write didn't throw, not that the peer actually received it
  -- a small `ack` envelope replying with the message id would make
  "delivered" an honest status instead of an inferred one
- `AppLifecycleState`-aware foreground-service handling, so the service
  distinguishes "user backgrounded the whole app while still on the chat
  screen" (should keep running) from "user navigated away from the chat
  screen" (should stop) more precisely than the current dispose()-based
  stop
