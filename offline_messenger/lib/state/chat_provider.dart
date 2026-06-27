import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:vibration/vibration.dart';
import '../models/chat_message.dart';
import '../models/bluetooth_device_info.dart';
import '../models/known_peer.dart';
import '../services/bluetooth_service.dart';
import '../services/database_service.dart';
import '../services/foreground_service_controller.dart';
import '../services/permission_service.dart';
import '../services/sound_service.dart';

/// Holds the state for a single active chat conversation: message list,
/// connection status, the "typing..." indicator, and any in-progress
/// pairing confirmation.
///
/// This is the glue between the Bluetooth stream/service layer and the
/// chat UI -- screens only ever read from / call methods on this class,
/// never touch BluetoothService or DatabaseService directly.
class ChatProvider extends ChangeNotifier {
  final BluetoothService _bluetoothService = BluetoothService();
  final DatabaseService _databaseService = DatabaseService();
  final _uuid = const Uuid();

  BluetoothDeviceInfo? _peerDevice;
  List<ChatMessage> _messages = [];
  DeviceConnectionState _connectionState = DeviceConnectionState.disconnected;
  bool _isPeerTyping = false;
  int? _rssi; // live signal strength, updated every 4s while connected

  String? _outgoingPairingCode;
  String? _incomingPairingCode;

  StreamSubscription<String>? _messageSub;
  StreamSubscription<bool>? _typingSub;
  StreamSubscription<PairingRequest>? _pairingSub;
  StreamSubscription<({String messageId, String emoji})>? _reactionSub;
  StreamSubscription<DeviceConnectionState>? _connectionSub;
  Timer? _rssiTimer;
  Timer? _peerTypingIdleTimer;
  Timer? _outgoingTypingStopTimer;
  bool _sentTypingStart = false;

  final SoundService _soundService = SoundService();

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  DeviceConnectionState get connectionState => _connectionState;
  bool get isPeerTyping => _isPeerTyping;
  BluetoothDeviceInfo? get peerDevice => _peerDevice;
  String? get outgoingPairingCode => _outgoingPairingCode;
  String? get incomingPairingCode => _incomingPairingCode;
  int? get rssi => _rssi;

  String get connectionStatusLabel {
    switch (_connectionState) {
      case DeviceConnectionState.connected:
        return 'Connected';
      case DeviceConnectionState.connecting:
        return 'Connecting…';
      case DeviceConnectionState.awaitingPairing:
        return 'Confirm pairing code';
      case DeviceConnectionState.searching:
        return 'Searching…';
      case DeviceConnectionState.failed:
        return 'Connection failed';
      case DeviceConnectionState.disconnected:
        return 'Disconnected';
    }
  }

  /// Connects to [device], loads any prior history with it from SQLite,
  /// and starts listening for incoming messages.
  Future<bool> openConversation(BluetoothDeviceInfo device) async {
    _peerDevice = device;
    _messages = await _databaseService.loadMessages(device.id);
    notifyListeners();

    _connectionSub?.cancel();
    _connectionSub = _bluetoothService.connectionStateStream.listen((state) {
      _connectionState = state;
      if (state != DeviceConnectionState.awaitingPairing) {
        // Pairing has resolved one way or another (connected, failed,
        // disconnected) -- any displayed code is now stale, so clear it
        // rather than leaving a confirmation prompt stuck on screen.
        _outgoingPairingCode = null;
        _incomingPairingCode = null;
      }

      if (state == DeviceConnectionState.connected) {
        _startForegroundServiceIfPermitted();
        if (_peerDevice != null) _upsertKnownPeer(_peerDevice!);
        _startRssiPolling();
        _soundService.init();
      } else if (state == DeviceConnectionState.disconnected ||
          state == DeviceConnectionState.failed) {
        ForegroundServiceController.stop();
      }

      notifyListeners();
    });

    _messageSub?.cancel();
    _messageSub = _bluetoothService.messageStream.listen(_handleIncoming);

    _typingSub?.cancel();
    _typingSub = _bluetoothService.typingEventStream.listen(_handlePeerTyping);

    _pairingSub?.cancel();
    _pairingSub = _bluetoothService.pairingRequestStream.listen(_handlePairingRequest);

    _reactionSub?.cancel();
    _reactionSub = _bluetoothService.reactionEventStream.listen(_handleReaction);

    return _bluetoothService.connectToDevice(device);
  }

  /// Saves [device] to the known-peers table and updates last-seen time.
  /// Called once a connection becomes fully [DeviceConnectionState.connected]
  /// so "Recent" always reflects devices we've actually confirmed pairing with.
  Future<void> _upsertKnownPeer(BluetoothDeviceInfo device) async {
    final peer = KnownPeer(
      deviceId: device.id,
      defaultName: device.name,
      lastSeen: DateTime.now(),
    );
    await _databaseService.upsertKnownPeer(peer);
  }

  void _handleReaction(({String messageId, String emoji}) event) {
    final index = _messages.indexWhere((m) => m.id == event.messageId);
    if (index == -1) return;
    final updated = event.emoji.isEmpty
        ? _messages[index].copyWith(clearReaction: true)
        : _messages[index].copyWith(reaction: event.emoji);
    _messages[index] = updated;
    _databaseService.updateMessageReaction(
      event.messageId,
      event.emoji.isEmpty ? null : event.emoji,
    );
    notifyListeners();
  }

  /// Sends a reaction emoji to [messageId], also immediately reflecting
  /// it in local state. Pass empty string to clear.
  Future<void> sendReaction(String messageId, String emoji) async {
    // Optimistically update local state first so the UI responds instantly
    // without waiting on the Bluetooth write.
    _handleReaction((messageId: messageId, emoji: emoji));
    await _bluetoothService.sendReaction(messageId, emoji);
  }

  void _startRssiPolling() {
    _rssiTimer?.cancel();
    // Poll every 4 seconds -- frequent enough to show meaningful changes
    // without hammering the BLE stack with constant RSSI reads.
    _rssiTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (_peerDevice == null) return;
      try {
        final rssi = await _bluetoothService.readRssi(_peerDevice!);
        if (rssi != null && rssi != _rssi) {
          _rssi = rssi;
          notifyListeners();
        }
      } catch (_) {}
    });
  }

  Future<void> _startForegroundServiceIfPermitted() async {
    await PermissionService.requestNotificationPermission();
    await ForegroundServiceController.start(
        _peerDevice?.name ?? 'a nearby device');
  }

  void _handlePairingRequest(PairingRequest request) {
    if (request.isIncoming) {
      _incomingPairingCode = request.code;
    } else {
      _outgoingPairingCode = request.code;
    }
    notifyListeners();
  }

  /// Call this when the user taps Accept/Reject on an incoming pairing
  /// request (shown because [incomingPairingCode] is non-null). Sends the
  /// decision back to the peer and clears the local prompt either way.
  Future<void> respondToPairing(bool accept) async {
    final code = _incomingPairingCode;
    if (code == null) return;
    await _bluetoothService.respondToPairing(code, accept);
    _incomingPairingCode = null;
    notifyListeners();
  }

  void _handlePeerTyping(bool isTyping) {
    _isPeerTyping = isTyping;
    notifyListeners();

    _peerTypingIdleTimer?.cancel();
    if (isTyping) {
      // If we don't hear a typingStop (or a real message) within this
      // window, assume the signal was lost and clear the indicator
      // ourselves rather than leaving "typing…" on indefinitely.
      _peerTypingIdleTimer = Timer(const Duration(seconds: 6), () {
        _isPeerTyping = false;
        notifyListeners();
      });
    }
  }

  void _handleIncoming(String text) {
    _peerTypingIdleTimer?.cancel();
    _isPeerTyping = false;

    final message = ChatMessage(
      id: _uuid.v4(),
      deviceId: _peerDevice!.id,
      text: text,
      isMe: false,
      timestamp: DateTime.now(),
      status: MessageStatus.delivered,
    );
    _messages.add(message);
    _databaseService.insertMessage(message);
    _vibrateOnIncoming();
    notifyListeners();
  }

  Future<void> _vibrateOnIncoming() async {
    _soundService.playReceived();
    final hasVibrator = await Vibration.hasVibrator() ?? false;
    if (hasVibrator) Vibration.vibrate(duration: 150);
  }

  /// Call this from the message text field's onChanged callback. Debounces
  /// rapid keystrokes into a single outgoing typingStart envelope, then
  /// fires typingStop automatically once the user pauses for 2 seconds
  /// (or immediately if the field is cleared).
  void onInputChanged(String text) {
    if (_peerDevice == null) return;

    if (text.trim().isEmpty) {
      _outgoingTypingStopTimer?.cancel();
      if (_sentTypingStart) {
        _sentTypingStart = false;
        _bluetoothService.sendTypingStop();
      }
      return;
    }

    if (!_sentTypingStart) {
      _sentTypingStart = true;
      _bluetoothService.sendTypingStart();
    }

    _outgoingTypingStopTimer?.cancel();
    _outgoingTypingStopTimer = Timer(const Duration(seconds: 2), () {
      _sentTypingStart = false;
      _bluetoothService.sendTypingStop();
    });
  }

  /// Sends [text] to the connected peer, optimistically adding it to the
  /// local message list immediately, then updating its status once the
  /// Bluetooth write resolves.
  Future<void> sendMessage(String text) async {
    if (text.trim().isEmpty || _peerDevice == null) return;

    // The message itself implies "stopped typing" on the receiving end
    // (handled in BluetoothService), so just clear our own pending timer
    // and flag here rather than also firing a redundant typingStop write.
    _outgoingTypingStopTimer?.cancel();
    _sentTypingStart = false;

    final message = ChatMessage(
      id: _uuid.v4(),
      deviceId: _peerDevice!.id,
      text: text.trim(),
      isMe: true,
      timestamp: DateTime.now(),
      status: MessageStatus.sending,
    );
    _messages.add(message);
    notifyListeners();

    final success = await _bluetoothService.sendMessage(text.trim());
    final updated = message.copyWith(
      status: success ? MessageStatus.sent : MessageStatus.failed,
    );
    final index = _messages.indexWhere((m) => m.id == message.id);
    if (index != -1) _messages[index] = updated;

    await _databaseService.insertMessage(updated);
    notifyListeners();
  }

  Future<void> disconnect() async {
    await _bluetoothService.disconnect();
    await ForegroundServiceController.stop();
  }

  @override
  void dispose() {
    _messageSub?.cancel();
    _typingSub?.cancel();
    _pairingSub?.cancel();
    _reactionSub?.cancel();
    _connectionSub?.cancel();
    _rssiTimer?.cancel();
    _peerTypingIdleTimer?.cancel();
    _outgoingTypingStopTimer?.cancel();
    // Leaving the chat screen (e.g. back button) should also stop the
    // foreground service -- there's no "connected, but no active chat
    // screen open" state we want to keep the persistent notification
    // running for in this version of the app.
    ForegroundServiceController.stop();
    super.dispose();
  }
}
