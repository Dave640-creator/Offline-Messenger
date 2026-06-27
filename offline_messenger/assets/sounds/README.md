# Sound Assets

Place your notification sound files here:

  assets/sounds/message_received.mp3   ← incoming message ping
  assets/sounds/message_sent.mp3       ← outgoing message whoosh (optional)

## Where to get free sounds

- https://mixkit.co/free-sound-effects/message/
- https://freesound.org (search "message notification")
- https://notificationsounds.com

Download as MP3, rename to `message_received.mp3` and place in this folder.

## If you skip this step

The app will still work — SoundService catches the asset-load error
silently and falls back to vibration-only mode. No crash, no visible
error to the user.
