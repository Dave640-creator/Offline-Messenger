import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';
import '../models/bluetooth_device_info.dart';
import '../models/wire_envelope.dart';

/// Describes a pairing code that needs the user's visual confirmation
/// before the connection is treated as trusted.
class PairingRequest {
  final String code;
  final bool isIncoming;
  PairingRequest({required this.code, required this.isIncoming});
}

/// Core Bluetooth Low Energy service — now with FULL two-way support:
///
///   CENTRAL role  (scanner/client): finds other phones advertising our
///                 chat service and connects to them.
///   PERIPHERAL role (advertiser/server): makes THIS phone discoverable
///                 so other phones running the app can find and connect.
///
/// WHY WE SWITCHED from flutter_blue_plus:
/// flutter_blue_plus only implements the central role. That's why scanning
/// worked but nothing ever appeared — the other phone had no way to
/// advertise itself as an Offline Messenger peer. bluetooth_low_energy
/// supports both roles on Android and iOS, which is what we actually need
/// for two phones to discover each other.
///
/// HOW IT WORKS (two-phone flow):
///   Phone A opens the app → automatically starts ADVERTISING (peripheral)
///   Phone B opens the app → taps "Scan" → finds Phone A → taps to connect
///   Phone B becomes the CENTRAL, Phone A stays PERIPHERAL
///   Both exchange messages via GATT write + notify characteristics
///   Either phone can be central or peripheral in different sessions
class BluetoothService {
  static final BluetoothService _instance = BluetoothService._internal();
  factory BluetoothService() => _instance;
  BluetoothService._internal();

  // ── Custom GATT UUIDs ─────────────────────────────────────────────────
  // These identify our chat service among all BLE traffic nearby.
  static final UUID chatServiceUuid =
      UUID.fromString('6e400001-b5a3-f393-e0a9-e50e24dcca9e');
  static final UUID writeCharUuid =
      UUID.fromString('6e400002-b5a3-f393-e0a9-e50e24dcca9e');
  static final UUID notifyCharUuid =
      UUID.fromString('6e400003-b5a3-f393-e0a9-e50e24dcca9e');

  // ── bluetooth_low_energy managers ─────────────────────────────────────
  final CentralManager _central = CentralManager();
  final PeripheralManager _peripheral = PeripheralManager();

  // ── Connection state ──────────────────────────────────────────────────
  Peripheral? _connectedPeripheral;        // when we're the central
  Central? _connectedCentral;              // when we're the peripheral
  GATTCharacteristic? _writeChar;          // we write outgoing messages here
  GATTCharacteristic? _notifyChar;         // we subscribe to this for incoming
  String? _pendingPairingCode;
  Completer<bool>? _pairingCompleter;
  bool _isAdvertising = false;

  // ── Stream subscriptions ──────────────────────────────────────────────
  StreamSubscription? _scanSub;
  StreamSubscription? _connectionSub;
  StreamSubscription? _characteristicSub;
  StreamSubscription? _writeRequestSub;   // peripheral: incoming writes from central

  // ── Public streams ────────────────────────────────────────────────────
  final _textMessageController   = StreamController<String>.broadcast();
  final _typingEventController   = StreamController<bool>.broadcast();
  final _pairingRequestController= StreamController<PairingRequest>.broadcast();
  final _reactionEventController =
      StreamController<({String messageId, String emoji})>.broadcast();
  final _connectionStateController =
      StreamController<DeviceConnectionState>.broadcast();
  final _scanResultsController   =
      StreamController<List<BluetoothDeviceInfo>>.broadcast();

  Stream<String> get messageStream          => _textMessageController.stream;
  Stream<bool>   get typingEventStream      => _typingEventController.stream;
  Stream<PairingRequest> get pairingRequestStream =>
      _pairingRequestController.stream;
  Stream<({String messageId, String emoji})> get reactionEventStream =>
      _reactionEventController.stream;
  Stream<DeviceConnectionState> get connectionStateStream =>
      _connectionStateController.stream;
  Stream<List<BluetoothDeviceInfo>> get scanResultsStream =>
      _scanResultsController.stream;

  bool get isConnected =>
      _connectedPeripheral != null || _connectedCentral != null;

  // ── Bluetooth state ───────────────────────────────────────────────────

  Future<bool> isBluetoothOn() async {
    final state = await _central.getState();
    return state == BluetoothLowEnergyState.poweredOn;
  }

  Stream<BluetoothLowEnergyState> get adapterState => _central.stateChanged
      .map((e) => e.state);

  // ── PERIPHERAL ROLE: advertise so others can find us ─────────────────

  /// Starts advertising the chat GATT service so other phones running
  /// "Scan Devices" can discover this phone. This is the missing piece
  /// that caused the "nothing appears in scan" bug — without advertising,
  /// the other phone has nothing to find.
  Future<void> startAdvertising({String displayName = 'Offline Messenger'}) async {
    if (_isAdvertising) return;
    try {
      // Define the GATT service with two characteristics:
      //   writeChar: central writes messages TO us (we read them)
      //   notifyChar: we PUSH messages TO the central (it subscribes)
      final writeChar = GATTCharacteristic.mutable(
        uuid: writeCharUuid,
        properties: [
          GATTCharacteristicProperty.write,
          GATTCharacteristicProperty.writeWithoutResponse,
        ],
        permissions: [
          GATTCharacteristicPermission.write,
        ],
        descriptors: [],
      );

      final notifyChar = GATTCharacteristic.mutable(
        uuid: notifyCharUuid,
        properties: [
          GATTCharacteristicProperty.notify,
        ],
        permissions: [
          GATTCharacteristicPermission.read,
        ],
        descriptors: [
          GATTDescriptor.mutable(
            uuid: UUID.fromString('00002902-0000-1000-8000-00805f9b34fb'),
            permissions: [
              GATTDescriptorPermission.read,
              GATTDescriptorPermission.write,
            ],
          ),
        ],
      );

      final service = GATTService(
        uuid: chatServiceUuid,
        isPrimary: true,
        includedServices: [],
        characteristics: [writeChar, notifyChar],
      );

      await _peripheral.addService(service);

      // Listen for incoming writes from the central (their messages to us)
      _writeRequestSub?.cancel();
      _writeRequestSub = _peripheral.characteristicWriteRequested.listen(
        (event) {
          _handleIncomingBytes(event.value);
          // Respond to write requests that need a response
          if (event.characteristic.uuid == writeCharUuid) {
            _peripheral.respondToCharacteristicWriteRequest(
              request: event,
              result: ATTErrorCode.success,
            );
          }
        },
      );

      // Listen for central connecting/disconnecting to us
      _peripheral.connectionStateChanged.listen((event) {
        if (event.state == ConnectionState.connected) {
          _connectedCentral = event.central;
          _connectionStateController.add(DeviceConnectionState.awaitingPairing);
        } else {
          _connectedCentral = null;
          _connectionStateController.add(DeviceConnectionState.disconnected);
          _cleanupConnection();
        }
      });

      await _peripheral.startAdvertising(
        Advertisement(
          name: displayName,
          serviceUUIDs: [chatServiceUuid],
        ),
      );

      _isAdvertising = true;
    } catch (e) {
      _isAdvertising = false;
    }
  }

  Future<void> stopAdvertising() async {
    if (!_isAdvertising) return;
    try {
      await _peripheral.stopAdvertising();
      await _peripheral.removeAllServices();
    } catch (_) {}
    _isAdvertising = false;
  }

  bool get isAdvertising => _isAdvertising;

  // ── CENTRAL ROLE: scan and connect ───────────────────────────────────

  Future<void> startScan({Duration timeout = const Duration(seconds: 15)}) async {
    final discovered = <String, BluetoothDeviceInfo>{};

    _scanSub?.cancel();
    _scanSub = _central.discovered.listen((event) {
      // Only surface devices advertising our specific chat service UUID
      if (event.advertisement.serviceUUIDs.contains(chatServiceUuid)) {
        final name = event.advertisement.name?.isNotEmpty == true
            ? event.advertisement.name!
            : (event.peripheral.uuid.toString());
        discovered[event.peripheral.uuid.toString()] = BluetoothDeviceInfo(
          peripheral: event.peripheral,
          name: name,
          id: event.peripheral.uuid.toString(),
          rssi: event.rssi,
        );
        _scanResultsController.add(discovered.values.toList());
      }
    });

    await _central.startDiscovery(
      serviceUUIDs: [chatServiceUuid],
    );

    Future.delayed(timeout, stopScan);
  }

  Future<void> stopScan() async {
    try {
      await _central.stopDiscovery();
    } catch (_) {}
    await _scanSub?.cancel();
    _scanSub = null;
  }

  // ── Connect (central role) ────────────────────────────────────────────

  Future<bool> connectToDevice(BluetoothDeviceInfo deviceInfo) async {
    _connectionStateController.add(DeviceConnectionState.connecting);
    try {
      final peripheral = deviceInfo.peripheral;

      // Watch for disconnection
      _connectionSub?.cancel();
      _connectionSub = _central.connectionStateChanged.listen((event) {
        if (event.peripheral.uuid == peripheral.uuid &&
            event.state == ConnectionState.disconnected) {
          _connectionStateController.add(DeviceConnectionState.disconnected);
          _cleanupConnection();
        }
      });

      await _central.connect(peripheral);

      // Discover GATT services and characteristics
      await _central.discoverGATT(peripheral);
      final services = await _central.getDiscoveredServices(peripheral);
      final chatService = services.firstWhere(
        (s) => s.uuid == chatServiceUuid,
        orElse: () => throw Exception('Chat service not found'),
      );

      _writeChar = chatService.characteristics.firstWhere(
        (c) => c.uuid == writeCharUuid,
        orElse: () => throw Exception('Write characteristic not found'),
      );
      final notifyChar = chatService.characteristics.firstWhere(
        (c) => c.uuid == notifyCharUuid,
        orElse: () => throw Exception('Notify characteristic not found'),
      );

      // Subscribe to incoming messages from the peripheral
      await _central.setCharacteristicNotifyState(
        peripheral,
        characteristic: notifyChar,
        state: true,
      );

      _characteristicSub?.cancel();
      _characteristicSub =
          _central.characteristicNotified.listen((event) {
        if (event.characteristic.uuid == notifyCharUuid) {
          _handleIncomingBytes(event.value);
        }
      });

      _connectedPeripheral = peripheral;

      // ── Pairing handshake ──────────────────────────────────────────
      final code = _generatePairingCode();
      _pendingPairingCode = code;
      _pairingCompleter = Completer<bool>();
      _connectionStateController.add(DeviceConnectionState.awaitingPairing);
      _pairingRequestController.add(PairingRequest(code: code, isIncoming: false));

      await _writeEnvelope(WireEnvelope.pairRequest(code));

      final accepted = await _pairingCompleter!.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () => false,
      );

      if (!accepted) {
        _connectionStateController.add(DeviceConnectionState.failed);
        await disconnect();
        return false;
      }

      _connectionStateController.add(DeviceConnectionState.connected);
      return true;
    } catch (e) {
      _connectionStateController.add(DeviceConnectionState.failed);
      await _cleanupConnection();
      return false;
    }
  }

  // ── Incoming bytes handler (shared by both roles) ─────────────────────

  void _handleIncomingBytes(Uint8List bytes) {
    final envelope = WireEnvelope.tryDecode(bytes);
    if (envelope == null) return;

    switch (envelope.type) {
      case WireMessageType.text:
        _typingEventController.add(false);
        _textMessageController.add(envelope.body);
        break;
      case WireMessageType.typingStart:
        _typingEventController.add(true);
        break;
      case WireMessageType.typingStop:
        _typingEventController.add(false);
        break;
      case WireMessageType.pairRequest:
        _pairingRequestController
            .add(PairingRequest(code: envelope.body, isIncoming: true));
        break;
      case WireMessageType.pairResponse:
        if (envelope.body == _pendingPairingCode &&
            _pairingCompleter != null &&
            !_pairingCompleter!.isCompleted) {
          _pairingCompleter!.complete(envelope.flag ?? false);
        }
        break;
      case WireMessageType.reaction:
        _reactionEventController.add((
          messageId: envelope.body,
          emoji: envelope.extra ?? '',
        ));
        break;
    }
  }

  // ── Send (works regardless of role) ──────────────────────────────────

  Future<bool> sendMessage(String text) =>
      _writeEnvelope(WireEnvelope.text(text));

  Future<bool> sendReaction(String messageId, String emoji) =>
      _writeEnvelope(WireEnvelope.reaction(messageId, emoji));

  Future<bool> sendTypingStart() =>
      _writeEnvelope(WireEnvelope.typingStart());

  Future<bool> sendTypingStop() =>
      _writeEnvelope(WireEnvelope.typingStop());

  /// Reads the current RSSI (signal strength) of the connected peripheral.
  /// Only works in central role (we're the one who connected to them).
  /// Returns null if not connected or not in central role.
  Future<int?> readRssi(BluetoothDeviceInfo device) async {
    if (_connectedPeripheral == null) return null;
    try {
      return await _central.readRSSI(_connectedPeripheral!);
    } catch (_) {
      return null;
    }
  }

  Future<void> respondToPairing(String code, bool accept) async {
    await _writeEnvelope(WireEnvelope.pairResponse(code, accept));
  }

  /// Writes an envelope. Routes via the correct API depending on whether
  /// we're the central (we write TO the peripheral's write characteristic)
  /// or the peripheral (we notify the central via the notify characteristic).
  Future<bool> _writeEnvelope(WireEnvelope envelope) async {
    final bytes = Uint8List.fromList(envelope.toBytes());
    try {
      if (_connectedPeripheral != null && _writeChar != null) {
        // Central role: write to peripheral
        await _central.writeCharacteristic(
          _connectedPeripheral!,
          characteristic: _writeChar!,
          value: bytes,
          type: GATTCharacteristicWriteType.withResponse,
        );
        return true;
      } else if (_connectedCentral != null) {
        // Peripheral role: notify the central
        await _peripheral.notifyCharacteristicSubscribers(
          characteristic: GATTCharacteristic.mutable(
            uuid: notifyCharUuid,
            properties: [GATTCharacteristicProperty.notify],
            permissions: [GATTCharacteristicPermission.read],
            descriptors: [],
          ),
          value: bytes,
        );
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  String _generatePairingCode() {
    final rand = Random.secure();
    return (100000 + rand.nextInt(900000)).toString();
  }

  // ── Disconnect ────────────────────────────────────────────────────────

  Future<void> disconnect() async {
    if (_connectedPeripheral != null) {
      try {
        await _central.disconnect(_connectedPeripheral!);
      } catch (_) {}
    }
    await _cleanupConnection();
    _connectionStateController.add(DeviceConnectionState.disconnected);
  }

  Future<void> _cleanupConnection() async {
    await _characteristicSub?.cancel();
    await _writeRequestSub?.cancel();
    _characteristicSub = null;
    _writeRequestSub = null;
    _writeChar = null;
    _notifyChar = null;
    _connectedPeripheral = null;
    _connectedCentral = null;
    _pendingPairingCode = null;
    if (_pairingCompleter != null && !_pairingCompleter!.isCompleted) {
      _pairingCompleter!.complete(false);
    }
    _pairingCompleter = null;
  }

  void dispose() {
    _scanSub?.cancel();
    _connectionSub?.cancel();
    _characteristicSub?.cancel();
    _writeRequestSub?.cancel();
    _textMessageController.close();
    _typingEventController.close();
    _pairingRequestController.close();
    _reactionEventController.close();
    _connectionStateController.close();
    _scanResultsController.close();
  }
}
