import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';

class AuditLogEntry {
  final int? id;
  final String eventType;
  final String detail;
  final double trustScore;
  final DateTime createdAt;

  const AuditLogEntry({
    this.id,
    required this.eventType,
    required this.detail,
    required this.trustScore,
    required this.createdAt,
  });

  factory AuditLogEntry.fromMap(Map<String, dynamic> map) => AuditLogEntry(
        id: map['id'] as int?,
        eventType: map['event_type'] as String,
        detail: map['detail'] as String,
        trustScore: (map['trust_score'] as num).toDouble(),
        createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      );
}

class ProtectedNote {
  final int? id;
  final String title;
  final String body;
  final DateTime updatedAt;

  const ProtectedNote({
    this.id,
    required this.title,
    required this.body,
    required this.updatedAt,
  });

  factory ProtectedNote.fromMap(Map<String, dynamic> map) => ProtectedNote(
        id: map['id'] as int?,
        title: map['title'] as String,
        body: map['body'] as String,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
      );
}

class VaultSecretItem {
  final int? id;
  final String label;
  final String category;
  final String secretValue;

  const VaultSecretItem({
    this.id,
    required this.label,
    required this.category,
    required this.secretValue,
  });

  factory VaultSecretItem.fromMap(Map<String, dynamic> map) => VaultSecretItem(
        id: map['id'] as int?,
        label: map['label'] as String,
        category: map['category'] as String,
        secretValue: map['secret_value'] as String,
      );
}

class GuardedAppRule {
  final String packageName;
  final String appName;
  final String category;
  final bool isGuarded;
  final bool isEmergencyWhitelisted;

  const GuardedAppRule({
    required this.packageName,
    required this.appName,
    required this.category,
    required this.isGuarded,
    required this.isEmergencyWhitelisted,
  });

  GuardedAppRule copyWith({
    bool? isGuarded,
    bool? isEmergencyWhitelisted,
  }) {
    return GuardedAppRule(
      packageName: packageName,
      appName: appName,
      category: category,
      isGuarded: isGuarded ?? this.isGuarded,
      isEmergencyWhitelisted: isEmergencyWhitelisted ?? this.isEmergencyWhitelisted,
    );
  }

  factory GuardedAppRule.fromMap(Map<String, dynamic> map) => GuardedAppRule(
        packageName: map['package_name'] as String,
        appName: map['app_name'] as String,
        category: map['category'] as String,
        isGuarded: (map['is_guarded'] as int) == 1,
        isEmergencyWhitelisted: (map['is_emergency_whitelisted'] as int) == 1,
      );
}

class OwnerBehavioralProfile {
  final List<double> centroid;
  final List<double> stdDev;
  final int sampleCount;
  final int continualUpdates;
  final String calibrationMode;

  const OwnerBehavioralProfile({
    required this.centroid,
    required this.stdDev,
    required this.sampleCount,
    required this.continualUpdates,
    required this.calibrationMode,
  });
}

/// AES-256 encrypted SQLite persistence powered by SQLCipher.
///
/// Supports an in-memory fallback mode so unit tests execute cleanly without
/// native SQLCipher binaries.
class EncryptedDatabase {
  Database? _db;
  final bool _inMemoryOnly;

  // In-memory store used during unit tests
  OwnerBehavioralProfile? _memProfile;
  final List<AuditLogEntry> _memLogs = [];
  final List<ProtectedNote> _memNotes = [];
  final List<VaultSecretItem> _memSecrets = [];
  final Map<String, GuardedAppRule> _memGuardedApps = {};
  int _memIdCounter = 1;

  EncryptedDatabase._({required bool inMemoryOnly}) : _inMemoryOnly = inMemoryOnly;

  factory EncryptedDatabase.production() => EncryptedDatabase._(inMemoryOnly: false);

  factory EncryptedDatabase.inMemory() {
    final instance = EncryptedDatabase._(inMemoryOnly: true);
    instance._seedDefaultInMemoryData();
    return instance;
  }

  Future<void> open(String password) async {
    if (_inMemoryOnly || _db != null) return;
    final dbFolder = await getDatabasesPath();
    final dbPath = p.join(dbFolder, 'aegispulse_vault.db');
    _db = await openDatabase(
      dbPath,
      password: password,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE owner_profile (
            id INTEGER PRIMARY KEY,
            centroid_json TEXT NOT NULL,
            std_json TEXT NOT NULL,
            sample_count INTEGER NOT NULL,
            continual_updates INTEGER NOT NULL,
            calibration_mode TEXT NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE audit_logs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            event_type TEXT NOT NULL,
            detail TEXT NOT NULL,
            trust_score REAL NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE protected_notes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            body TEXT NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE vault_secrets (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            label TEXT NOT NULL,
            category TEXT NOT NULL,
            secret_value TEXT NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE guarded_apps (
            package_name TEXT PRIMARY KEY,
            app_name TEXT NOT NULL,
            category TEXT NOT NULL,
            is_guarded INTEGER NOT NULL,
            is_emergency_whitelisted INTEGER NOT NULL
          )
        ''');
        await _seedInitialData(db);
      },
    );
  }

  Future<void> _seedInitialData(Database db) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert('protected_notes', {
      'title': 'Zero-Trust Security Checklist',
      'body':
          'Type here during Viva or daily use to verify continuous keystroke cadence. Raw characters never leave the device.',
      'updated_at': now,
    });
    await db.insert('protected_notes', {
      'title': 'Private Recovery Memo',
      'body': 'Hardware security key backup stored in cold safe #2. Behavioral shield active.',
      'updated_at': now - 3600000,
    });
    await db.insert('vault_secrets', {
      'label': 'Primary Banking T-PIN',
      'category': 'Finance',
      'secret_value': '849201 (Protected by >=75% Trust Gate)',
      'updated_at': now,
    });
    await db.insert('vault_secrets', {
      'label': 'Corporate SSH Passphrase',
      'category': 'Developer',
      'secret_value': 'aegis-ed25519-zero-drift-prod',
      'updated_at': now,
    });
    await db.insert('vault_secrets', {
      'label': 'Crypto Hardware Seed Check',
      'category': 'Vault',
      'secret_value': 'maple-orbit-shield-pulse-verify-99',
      'updated_at': now,
    });
  }

  void _seedDefaultInMemoryData() {
    _memNotes.add(ProtectedNote(
      id: _memIdCounter++,
      title: 'Zero-Trust Security Checklist',
      body: 'Type here to verify continuous keystroke dynamics.',
      updatedAt: DateTime.now(),
    ));
    _memSecrets.add(VaultSecretItem(
      id: _memIdCounter++,
      label: 'Primary Banking T-PIN',
      category: 'Finance',
      secretValue: '849201',
    ));
  }

  Future<void> saveOwnerProfile(OwnerBehavioralProfile profile) async {
    if (_inMemoryOnly) {
      _memProfile = profile;
      return;
    }
    final db = _db;
    if (db == null) return;
    await db.insert(
      'owner_profile',
      {
        'id': 1,
        'centroid_json': jsonEncode(profile.centroid),
        'std_json': jsonEncode(profile.stdDev),
        'sample_count': profile.sampleCount,
        'continual_updates': profile.continualUpdates,
        'calibration_mode': profile.calibrationMode,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<OwnerBehavioralProfile?> loadOwnerProfile() async {
    if (_inMemoryOnly) return _memProfile;
    final db = _db;
    if (db == null) return null;
    final rows = await db.query('owner_profile', where: 'id = 1', limit: 1);
    if (rows.isEmpty) return null;
    final row = rows.first;
    return OwnerBehavioralProfile(
      centroid: (jsonDecode(row['centroid_json'] as String) as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(),
      stdDev: (jsonDecode(row['std_json'] as String) as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList(),
      sampleCount: row['sample_count'] as int,
      continualUpdates: row['continual_updates'] as int,
      calibrationMode: row['calibration_mode'] as String,
    );
  }

  Future<void> insertAuditLog(AuditLogEntry entry) async {
    if (_inMemoryOnly) {
      _memLogs.insert(0, entry);
      return;
    }
    final db = _db;
    if (db == null) return;
    await db.insert('audit_logs', {
      'event_type': entry.eventType,
      'detail': entry.detail,
      'trust_score': entry.trustScore,
      'created_at': entry.createdAt.millisecondsSinceEpoch,
    });
  }

  Future<List<AuditLogEntry>> getAuditLogs({int limit = 60}) async {
    if (_inMemoryOnly) return _memLogs.take(limit).toList();
    final db = _db;
    if (db == null) return [];
    final rows = await db.query('audit_logs', orderBy: 'created_at DESC', limit: limit);
    return rows.map(AuditLogEntry.fromMap).toList();
  }

  Future<List<ProtectedNote>> getNotes() async {
    if (_inMemoryOnly) return List.of(_memNotes);
    final db = _db;
    if (db == null) return [];
    final rows = await db.query('protected_notes', orderBy: 'updated_at DESC');
    return rows.map(ProtectedNote.fromMap).toList();
  }

  Future<void> upsertNote(ProtectedNote note) async {
    if (_inMemoryOnly) {
      _memNotes.removeWhere((n) => n.id == note.id);
      _memNotes.insert(0, note);
      return;
    }
    final db = _db;
    if (db == null) return;
    final map = {
      'title': note.title,
      'body': note.body,
      'updated_at': note.updatedAt.millisecondsSinceEpoch,
    };
    if (note.id == null) {
      await db.insert('protected_notes', map);
    } else {
      await db.update('protected_notes', map, where: 'id = ?', whereArgs: [note.id]);
    }
  }

  Future<void> deleteNote(int id) async {
    if (_inMemoryOnly) {
      _memNotes.removeWhere((n) => n.id == id);
      return;
    }
    await _db?.delete('protected_notes', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<VaultSecretItem>> getVaultSecrets() async {
    if (_inMemoryOnly) return List.of(_memSecrets);
    final db = _db;
    if (db == null) return [];
    final rows = await db.query('vault_secrets', orderBy: 'updated_at DESC');
    return rows.map(VaultSecretItem.fromMap).toList();
  }

  Future<void> addVaultSecret(VaultSecretItem item) async {
    if (_inMemoryOnly) {
      _memSecrets.insert(0, item);
      return;
    }
    await _db?.insert('vault_secrets', {
      'label': item.label,
      'category': item.category,
      'secret_value': item.secretValue,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<List<GuardedAppRule>> getGuardedApps() async {
    if (_inMemoryOnly) return _memGuardedApps.values.toList();
    final db = _db;
    if (db == null) return [];
    final rows = await db.query('guarded_apps');
    return rows.map(GuardedAppRule.fromMap).toList();
  }

  Future<void> upsertGuardedApp(GuardedAppRule rule) async {
    if (_inMemoryOnly) {
      _memGuardedApps[rule.packageName] = rule;
      return;
    }
    await _db?.insert(
      'guarded_apps',
      {
        'package_name': rule.packageName,
        'app_name': rule.appName,
        'category': rule.category,
        'is_guarded': rule.isGuarded ? 1 : 0,
        'is_emergency_whitelisted': rule.isEmergencyWhitelisted ? 1 : 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
