/// A Bluetooth peer this device has previously paired with successfully.
///
/// Stored in the `known_peers` SQLite table so the home screen can show
/// a "Recent" list even when no devices are currently in scan range --
/// the user can see who they've talked to before without needing everyone
/// to be discoverable at the same moment.
///
/// Two name fields exist intentionally:
/// - [defaultName]: whatever the device advertised at time of first
///   pairing. Kept read-only so there's always a recoverable fallback.
/// - [nickname]: a user-assigned override (set from the chat screen's
///   rename dialog). Null until the user sets one. The UI shows
///   [displayName], which prefers [nickname] over [defaultName].
class KnownPeer {
  final String deviceId;
  final String? nickname;
  final String defaultName;
  final DateTime lastSeen;

  KnownPeer({
    required this.deviceId,
    required this.defaultName,
    required this.lastSeen,
    this.nickname,
  });

  /// The name the UI should display: user's nickname if set, otherwise
  /// the advertised device name.
  String get displayName => nickname?.isNotEmpty == true ? nickname! : defaultName;

  KnownPeer copyWith({
    String? nickname,
    bool clearNickname = false,
    DateTime? lastSeen,
  }) {
    return KnownPeer(
      deviceId: deviceId,
      defaultName: defaultName,
      lastSeen: lastSeen ?? this.lastSeen,
      nickname: clearNickname ? null : (nickname ?? this.nickname),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'deviceId': deviceId,
      'nickname': nickname,
      'defaultName': defaultName,
      'lastSeen': lastSeen.millisecondsSinceEpoch,
    };
  }

  factory KnownPeer.fromMap(Map<String, dynamic> map) {
    return KnownPeer(
      deviceId: map['deviceId'] as String,
      nickname: map['nickname'] as String?,
      defaultName: map['defaultName'] as String,
      lastSeen: DateTime.fromMillisecondsSinceEpoch(map['lastSeen'] as int),
    );
  }
}
