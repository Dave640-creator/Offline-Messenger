import 'package:flutter/foundation.dart';
import '../models/known_peer.dart';
import '../services/database_service.dart';

/// Loads and exposes the list of previously-paired peers for the home
/// screen's "Recent" section. Kept separate from [ScanProvider] so the
/// two concerns (past history vs. live scan) stay independent and the
/// recent list can load instantly from SQLite while scanning is still
/// warming up.
class RecentConversationsProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService();

  List<KnownPeer> _peers = [];
  bool _loading = true;

  List<KnownPeer> get peers => List.unmodifiable(_peers);
  bool get loading => _loading;
  bool get isEmpty => _peers.isEmpty;

  RecentConversationsProvider() {
    load();
  }

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    _peers = await _db.loadKnownPeers();
    _loading = false;
    notifyListeners();
  }

  Future<void> updateNickname(String deviceId, String nickname) async {
    await _db.updateNickname(deviceId, nickname.trim().isEmpty ? null : nickname.trim());
    await load();
  }

  Future<void> deleteConversation(String deviceId) async {
    await _db.deleteKnownPeer(deviceId);
    await _db.clearConversation(deviceId);
    await load();
  }
}
