/// Represents a single chat message, either sent by this device or
/// received from the connected peer over Bluetooth.
///
/// Kept deliberately simple (text-only, single conversation per peer)
/// to match the "core feature first" scope of this app. [reaction] is
/// the one piece of "rich" state on top of that -- a single emoji either
/// person can attach to a message (tap-and-hold to pick one), mirroring
/// how most chat apps let you react without needing a full thread/reply
/// model. Since this is always a 1:1 conversation, one reaction slot per
/// message (rather than per-person, per-message) keeps both the data
/// model and the wire protocol simple.
class ChatMessage {
  final String id;
  final String deviceId; // remoteId of the peer this message belongs to
  final String text;
  final bool isMe; // true = sent by this device, false = received
  final DateTime timestamp;
  final MessageStatus status;
  final String? reaction; // a single emoji, or null if no reaction is set

  ChatMessage({
    required this.id,
    required this.deviceId,
    required this.text,
    required this.isMe,
    required this.timestamp,
    this.status = MessageStatus.sent,
    this.reaction,
  });

  /// `clearReaction: true` explicitly sets [reaction] back to null --
  /// plain optional parameters can't distinguish "didn't pass a value"
  /// from "passed null", so this flag is the escape hatch for removing
  /// an existing reaction (vs. [status]-only updates, which never need
  /// to go back to "unset").
  ChatMessage copyWith({
    MessageStatus? status,
    String? reaction,
    bool clearReaction = false,
  }) {
    return ChatMessage(
      id: id,
      deviceId: deviceId,
      text: text,
      isMe: isMe,
      timestamp: timestamp,
      status: status ?? this.status,
      reaction: clearReaction ? null : (reaction ?? this.reaction),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'deviceId': deviceId,
      'text': text,
      'isMe': isMe ? 1 : 0,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'status': status.index,
      'reaction': reaction,
    };
  }

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: map['id'] as String,
      deviceId: map['deviceId'] as String,
      text: map['text'] as String,
      isMe: (map['isMe'] as int) == 1,
      timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int),
      status: MessageStatus.values[map['status'] as int? ?? 0],
      reaction: map['reaction'] as String?,
    );
  }
}

enum MessageStatus { sending, sent, delivered, failed }
