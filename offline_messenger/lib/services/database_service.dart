import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/chat_message.dart';
import '../models/known_peer.dart';

/// Handles all local persistence for chat history using SQLite.
///
/// One table holds every message across all peer devices, keyed by
/// [ChatMessage.deviceId] so each conversation can be loaded independently.
/// A second table, [knownPeersTable], tracks every device this app has
/// ever successfully paired with -- a display name (defaulting to
/// whatever the device advertised, overridable by the user) and a
/// last-seen timestamp, so the home screen can show a "Recent" list
/// instead of relying entirely on whoever happens to be in scan range
/// right now.
///
/// This is the only class in the app that talks to the database --
/// screens and other services go through here, never touch `sqflite`
/// directly.
class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal();

  static const String knownPeersTable = 'known_peers';

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'offline_messenger.db');

    return openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE messages (
            id TEXT PRIMARY KEY,
            deviceId TEXT NOT NULL,
            text TEXT NOT NULL,
            isMe INTEGER NOT NULL,
            timestamp INTEGER NOT NULL,
            status INTEGER NOT NULL,
            reaction TEXT
          )
        ''');
        // Speeds up "load conversation for device X, ordered by time" queries.
        await db.execute(
          'CREATE INDEX idx_messages_deviceId ON messages(deviceId)',
        );
        await _createKnownPeersTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          // v1 -> v2: added per-message reactions and the known-peers
          // table (recent conversations + nicknames). ALTER TABLE ADD
          // COLUMN is safe here -- SQLite fills existing rows with NULL,
          // which is exactly "no reaction set" for messages that
          // predate this feature.
          await db.execute('ALTER TABLE messages ADD COLUMN reaction TEXT');
          await _createKnownPeersTable(db);
        }
      },
    );
  }

  Future<void> _createKnownPeersTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $knownPeersTable (
        deviceId TEXT PRIMARY KEY,
        nickname TEXT,
        defaultName TEXT NOT NULL,
        lastSeen INTEGER NOT NULL
      )
    ''');
  }

  /// Inserts a new message, or overwrites it if the same id already exists
  /// (used when updating a message's delivery status or reaction).
  Future<void> insertMessage(ChatMessage message) async {
    final db = await database;
    await db.insert(
      'messages',
      message.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Updates only the reaction column for a specific message -- cheaper
  /// than a full replace when only the emoji changed.
  Future<void> updateMessageReaction(String messageId, String? emoji) async {
    final db = await database;
    await db.update(
      'messages',
      {'reaction': emoji},
      where: 'id = ?',
      whereArgs: [messageId],
    );
  }

  /// Loads full conversation history with a given peer device, oldest first.
  Future<List<ChatMessage>> loadMessages(String deviceId) async {
    final db = await database;
    final rows = await db.query(
      'messages',
      where: 'deviceId = ?',
      whereArgs: [deviceId],
      orderBy: 'timestamp ASC',
    );
    return rows.map((row) => ChatMessage.fromMap(row)).toList();
  }

  /// Returns the most recent message per known device.
  /// Used by the home screen's "Recent" section.
  Future<Map<String, ChatMessage>> loadLastMessagePerDevice() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT m.* FROM messages m
      WHERE m.timestamp = (
        SELECT MAX(timestamp) FROM messages WHERE deviceId = m.deviceId
      )
    ''');
    final result = <String, ChatMessage>{};
    for (final row in rows) {
      final msg = ChatMessage.fromMap(row);
      result[msg.deviceId] = msg;
    }
    return result;
  }

  Future<void> clearConversation(String deviceId) async {
    final db = await database;
    await db.delete('messages', where: 'deviceId = ?', whereArgs: [deviceId]);
  }

  // -----------------------------------------------------------------------
  // Known peers (recent conversations + nicknames)
  // -----------------------------------------------------------------------

  /// Upserts a peer record. Called on every successful pairing so the
  /// device is always in the recent-conversations list after its first
  /// confirmed connection.
  Future<void> upsertKnownPeer(KnownPeer peer) async {
    final db = await database;
    await db.insert(
      knownPeersTable,
      peer.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Loads all known peers sorted by most recently seen first -- the
  /// natural order for a "Recent conversations" list.
  Future<List<KnownPeer>> loadKnownPeers() async {
    final db = await database;
    final rows = await db.query(
      knownPeersTable,
      orderBy: 'lastSeen DESC',
    );
    return rows.map((row) => KnownPeer.fromMap(row)).toList();
  }

  /// Lets the user rename a peer. The original advertised name is kept
  /// in [KnownPeer.defaultName] so it's recoverable if the nickname is
  /// cleared later.
  Future<void> updateNickname(String deviceId, String? nickname) async {
    final db = await database;
    await db.update(
      knownPeersTable,
      {'nickname': nickname},
      where: 'deviceId = ?',
      whereArgs: [deviceId],
    );
  }

  Future<void> deleteKnownPeer(String deviceId) async {
    final db = await database;
    await db.delete(
      knownPeersTable,
      where: 'deviceId = ?',
      whereArgs: [deviceId],
    );
  }
}
