import 'dart:convert';

/// Wire-format envelope for everything sent over the Bluetooth GATT
/// characteristics.
///
/// Fields:
///   `t`  = [WireMessageType] index
///   `b`  = primary body string (message text, pairing code, or messageId
///          for reactions)
///   `f`  = optional boolean flag (pairing accept/reject)
///   `x`  = optional extra string (emoji for reactions; empty = clear)
///   `ts` = epoch milliseconds
///
/// Wire size matters on BLE (small MTU), so keys are single letters.
enum WireMessageType {
  text,
  typingStart,
  typingStop,
  pairRequest,
  pairResponse,
  reaction,
}

class WireEnvelope {
  final WireMessageType type;
  final String body;
  final bool? flag;
  final String? extra; // emoji for reaction envelopes; null otherwise
  final DateTime timestamp;

  WireEnvelope({
    required this.type,
    required this.timestamp,
    this.body = '',
    this.flag,
    this.extra,
  });

  factory WireEnvelope.text(String body) => WireEnvelope(
        type: WireMessageType.text,
        body: body,
        timestamp: DateTime.now(),
      );

  factory WireEnvelope.typingStart() => WireEnvelope(
        type: WireMessageType.typingStart,
        timestamp: DateTime.now(),
      );

  factory WireEnvelope.typingStop() => WireEnvelope(
        type: WireMessageType.typingStop,
        timestamp: DateTime.now(),
      );

  factory WireEnvelope.pairRequest(String code) => WireEnvelope(
        type: WireMessageType.pairRequest,
        body: code,
        timestamp: DateTime.now(),
      );

  factory WireEnvelope.pairResponse(String code, bool accept) => WireEnvelope(
        type: WireMessageType.pairResponse,
        body: code,
        flag: accept,
        timestamp: DateTime.now(),
      );

  /// [messageId] is the id of the message being reacted to.
  /// [emoji] is the reaction emoji, or empty string to clear the reaction.
  factory WireEnvelope.reaction(String messageId, String emoji) => WireEnvelope(
        type: WireMessageType.reaction,
        body: messageId,
        extra: emoji, // empty string = clear reaction
        timestamp: DateTime.now(),
      );

  List<int> toBytes() {
    final map = <String, dynamic>{
      't': type.index,
      'b': body,
      'ts': timestamp.millisecondsSinceEpoch,
    };
    if (flag != null) map['f'] = flag;
    if (extra != null) map['x'] = extra;
    return utf8.encode(jsonEncode(map));
  }

  static WireEnvelope? tryDecode(List<int> bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final typeIndex = decoded['t'] as int;
      if (typeIndex < 0 || typeIndex >= WireMessageType.values.length) {
        return null;
      }
      return WireEnvelope(
        type: WireMessageType.values[typeIndex],
        body: decoded['b'] as String? ?? '',
        flag: decoded['f'] as bool?,
        extra: decoded['x'] as String?,
        timestamp: DateTime.fromMillisecondsSinceEpoch(
          decoded['ts'] as int? ?? DateTime.now().millisecondsSinceEpoch,
        ),
      );
    } catch (_) {
      return null;
    }
  }
}
