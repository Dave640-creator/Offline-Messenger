import 'package:just_audio/just_audio.dart';

/// Plays subtle notification sounds for incoming and outgoing messages.
///
/// Designed to be resilient: if the audio asset is missing or the player
/// fails for any reason (e.g. device on silent, asset not bundled yet),
/// the failure is silently swallowed so the rest of the app is unaffected.
/// The user still gets haptic feedback via [ChatProvider._vibrateOnIncoming]
/// regardless of whether sound works.
///
/// Asset paths (place MP3s here before building):
///   assets/sounds/message_received.mp3
///   assets/sounds/message_sent.mp3
class SoundService {
  static final SoundService _instance = SoundService._internal();
  factory SoundService() => _instance;
  SoundService._internal();

  AudioPlayer? _receivedPlayer;
  AudioPlayer? _sentPlayer;
  bool _initialized = false;
  bool _enabled = true;

  bool get enabled => _enabled;
  set enabled(bool value) => _enabled = value;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      _receivedPlayer = AudioPlayer();
      await _receivedPlayer!.setAsset('assets/sounds/message_received.mp3');
      // Pre-load so the first play is instant, not delayed by file I/O.
      await _receivedPlayer!.load();
    } catch (_) {
      // Asset missing or format unsupported -- silent fallback.
      _receivedPlayer = null;
    }
    try {
      _sentPlayer = AudioPlayer();
      await _sentPlayer!.setAsset('assets/sounds/message_sent.mp3');
      await _sentPlayer!.load();
    } catch (_) {
      _sentPlayer = null;
    }
  }

  Future<void> playReceived() async {
    if (!_enabled) return;
    try {
      await _receivedPlayer?.seek(Duration.zero);
      await _receivedPlayer?.play();
    } catch (_) {}
  }

  Future<void> playSent() async {
    if (!_enabled) return;
    try {
      await _sentPlayer?.seek(Duration.zero);
      await _sentPlayer?.play();
    } catch (_) {}
  }

  void dispose() {
    _receivedPlayer?.dispose();
    _sentPlayer?.dispose();
  }
}
