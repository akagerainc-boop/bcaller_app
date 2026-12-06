import 'package:sqflite/sqflite.dart';

import '../domain/bcall_models.dart';

class CallHistoryEntry {
  const CallHistoryEntry({
    required this.id,
    required this.phone,
    required this.receivedAt,
    required this.direction,
    required this.result,
    this.identity,
  });

  final int id;
  final String phone;
  final DateTime receivedAt;
  final String direction;
  final String result;
  final CallerIdentity? identity;
}

class PendingOutboxEntry {
  const PendingOutboxEntry({
    required this.id,
    required this.phone,
    required this.createdAt,
    required this.state,
    required this.emergency,
    required this.requiresConsent,
    this.ticketId,
    this.uploadedAt,
    this.notificationId,
  });

  final int id;
  final String phone;
  final DateTime createdAt;
  final String state;
  final bool emergency;
  final bool requiresConsent;
  final String? ticketId;
  final DateTime? uploadedAt;
  final int? notificationId;
}

class RecentLookupEntry {
  const RecentLookupEntry({
    required this.phone,
    required this.status,
    required this.label,
    required this.lookedUpAt,
  });

  final String phone;
  final String status;
  final String label;
  final DateTime lookedUpAt;
}

class ReportDraftEntry {
  const ReportDraftEntry({
    required this.id,
    required this.phone,
    required this.category,
    required this.note,
    required this.createdAt,
    this.imagePath,
    this.audioPath,
  });

  final int id;
  final String phone;
  final String category;
  final String note;
  final DateTime createdAt;
  final String? imagePath;
  final String? audioPath;
}

abstract interface class IdentityDatabase {
  Future<CallerIdentity?> findIdentity(String e164);
  Future<Map<String, CallerIdentity>> findIdentities(
    Iterable<String> e164Numbers,
  );
  Future<void> putIdentity(CallerIdentity identity, {int version = 0});
  Future<int> getSyncVersion();
  Future<void> beginSnapshotImport();
  Future<void> stageSnapshotPage(List<CallerIdentity> identities, int version);
  Future<void> commitSnapshot(int version);
  Future<void> applyDelta({
    required int fromVersion,
    required int toVersion,
    required List<CallerIdentity> upserts,
    required List<String> deletes,
  });
  Future<int> addPendingNumber(
    String e164,
    DateTime createdAt, {
    bool emergency = false,
    bool requiresConsent = true,
  });
  Future<List<PendingOutboxEntry>> pendingNumbers();
  Future<void> updatePendingNumber(
    int id, {
    String? ticketId,
    DateTime? uploadedAt,
    required String state,
  });
  Future<int> addCall({
    required String e164,
    required DateTime receivedAt,
    required String direction,
    required String result,
  });
  Future<void> updateCallResult(int id, String result);
  Future<void> updateCallsForNumber(String e164, String result);
  Future<List<CallHistoryEntry>> getCallHistory({bool missedOnly = false});
  Future<void> recordLookup({
    required String phone,
    required String status,
    required String label,
    required DateTime lookedUpAt,
  });
  Future<List<RecentLookupEntry>> getRecentLookups({int limit = 5});
  Future<List<HomeAlert>> getHomeAlerts();
  Future<void> replaceHomeAlerts(List<HomeAlert> alerts);
  Future<int> saveReportDraft({
    required String phone,
    required String category,
    required String note,
    required DateTime createdAt,
    String? imagePath,
    String? audioPath,
  });
  Future<List<ReportDraftEntry>> pendingReportDrafts();
  Future<void> markReportSent(int id, String reportId);
  Future<void> deleteReportDraft(int id);
  Future<String?> getLocalSetting(String key);
  Future<void> setLocalSetting(String key, String value);
  Future<void> clearAccountData();
  Future<void> close();
}

class SqliteIdentityDatabase implements IdentityDatabase {
  SqliteIdentityDatabase({String? databasePath}) : _databasePath = databasePath;

  Future<Database>? _opening;
  String? _databasePath;
  static const _databaseName = 'bcall.db';

  Future<Database> get _database => _opening ??= _open();

  void setDatabasePath(String path) {
    if (_opening != null) {
      throw StateError(
        'The database path must be set before opening the database.',
      );
    }
    _databasePath = path;
  }

  Future<Database> _open() async {
    final path = await getDatabasesPath();
    return openDatabase(
      _databasePath ??
          '$path${path.endsWith('/') || path.endsWith(r'\') ? '' : '/'}$_databaseName',
      version: 9,
      onConfigure: (db) => db.execute('PRAGMA journal_mode=WAL'),
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE finished_identity(
            phone_e164 TEXT PRIMARY KEY,
            first_name TEXT NOT NULL,
            last_name TEXT NOT NULL,
            prename TEXT NOT NULL,
            photo_url TEXT,
            photo_rev INTEGER NOT NULL DEFAULT 0,
            source TEXT NOT NULL DEFAULT '',
            verified INTEGER NOT NULL DEFAULT 1,
            updated_version INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE INDEX finished_identity_call_directory_order
          ON finished_identity(CAST(REPLACE(phone_e164, '+', '') AS INTEGER))
        ''');
        await db.execute('''
          CREATE TABLE pending_outbox(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            phone_e164 TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            ticket_id TEXT,
            uploaded_at INTEGER,
            state TEXT NOT NULL,
            notification_id INTEGER,
            is_emergency INTEGER NOT NULL DEFAULT 0,
            requires_consent INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE INDEX pending_outbox_phone_created
          ON pending_outbox(phone_e164, created_at)
        ''');
        await db.execute('''
          CREATE TABLE call_history(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            phone_e164 TEXT NOT NULL,
            received_at INTEGER NOT NULL,
            direction TEXT NOT NULL,
            result TEXT NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX call_history_received ON call_history(received_at DESC)',
        );
        await db.execute('''
          CREATE TABLE recent_lookups(
            phone_e164 TEXT PRIMARY KEY,
            status TEXT NOT NULL,
            label TEXT NOT NULL,
            looked_up_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE report_drafts(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            phone_e164 TEXT NOT NULL,
            category TEXT NOT NULL,
            note TEXT NOT NULL,
            image_path TEXT,
            audio_path TEXT,
            created_at INTEGER NOT NULL,
            state TEXT NOT NULL,
            report_id TEXT
          )
        ''');
        await db.execute(
          'CREATE TABLE local_settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE sync_state(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        await db.execute('''
          CREATE TABLE finished_identity_staging(
            phone_e164 TEXT PRIMARY KEY,
            first_name TEXT NOT NULL,
            last_name TEXT NOT NULL,
            prename TEXT NOT NULL,
            photo_url TEXT,
            photo_rev INTEGER NOT NULL DEFAULT 0,
            source TEXT NOT NULL DEFAULT '',
            verified INTEGER NOT NULL DEFAULT 1,
            updated_version INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE finished_identity_changes(
            phone_e164 TEXT PRIMARY KEY,
            operation TEXT NOT NULL,
            version INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE home_alerts(
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            body TEXT NOT NULL,
            severity TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            starts_at TEXT,
            ends_at TEXT
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE finished_identity_staging(
              phone_e164 TEXT PRIMARY KEY,
              first_name TEXT NOT NULL,
              last_name TEXT NOT NULL,
              prename TEXT NOT NULL,
              photo_url TEXT,
              photo_rev INTEGER NOT NULL DEFAULT 0,
              source TEXT NOT NULL DEFAULT '',
              verified INTEGER NOT NULL DEFAULT 1,
              updated_version INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE finished_identity_changes(
              phone_e164 TEXT PRIMARY KEY,
              operation TEXT NOT NULL,
              version INTEGER NOT NULL
            )
          ''');
        }
        if (oldVersion < 3) {
          await db.execute('''
            CREATE TABLE recent_lookups(
              phone_e164 TEXT PRIMARY KEY,
              status TEXT NOT NULL,
              label TEXT NOT NULL,
              looked_up_at INTEGER NOT NULL
            )
          ''');
          await db.execute('''
            CREATE TABLE report_drafts(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              phone_e164 TEXT NOT NULL,
              category TEXT NOT NULL,
              note TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              state TEXT NOT NULL,
              report_id TEXT
            )
          ''');
          await db.execute(
            'CREATE TABLE local_settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
        }
        if (oldVersion < 4) {
          await db.execute('''
            CREATE TABLE home_alerts(
              id TEXT PRIMARY KEY,
              title TEXT NOT NULL,
              body TEXT NOT NULL,
              severity TEXT NOT NULL,
              updated_at TEXT NOT NULL
            )
          ''');
        }
        if (oldVersion < 5) {
          await db.execute('ALTER TABLE home_alerts ADD COLUMN starts_at TEXT');
          await db.execute('ALTER TABLE home_alerts ADD COLUMN ends_at TEXT');
        }
        if (oldVersion < 6) {
          await db.execute(
            'ALTER TABLE report_drafts ADD COLUMN image_path TEXT',
          );
          await db.execute(
            'ALTER TABLE report_drafts ADD COLUMN audio_path TEXT',
          );
        }
        if (oldVersion < 7) {
          await db.execute('''
            CREATE INDEX finished_identity_call_directory_order
            ON finished_identity(CAST(REPLACE(phone_e164, '+', '') AS INTEGER))
          ''');
        }
        if (oldVersion < 8) {
          await db.execute(
            'ALTER TABLE pending_outbox ADD COLUMN is_emergency INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE pending_outbox ADD COLUMN requires_consent INTEGER NOT NULL DEFAULT 1',
          );
        }
        if (oldVersion < 9) {
          for (final table in [
            'finished_identity',
            'finished_identity_staging',
          ]) {
            final columns = await db.rawQuery('PRAGMA table_info($table)');
            final names = columns
                .map((column) => column['name'])
                .whereType<String>()
                .toSet();
            if (!names.contains('source')) {
              await db.execute(
                "ALTER TABLE $table ADD COLUMN source TEXT NOT NULL DEFAULT ''",
              );
            }
            if (!names.contains('verified')) {
              await db.execute(
                'ALTER TABLE $table ADD COLUMN verified INTEGER NOT NULL DEFAULT 1',
              );
            }
          }
        }
      },
    );
  }

  @override
  Future<CallerIdentity?> findIdentity(String e164) async {
    final rows = await (await _database).query(
      'finished_identity',
      where: 'phone_e164 = ?',
      whereArgs: [e164],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _identityFromRow(rows.single);
  }

  @override
  Future<Map<String, CallerIdentity>> findIdentities(
    Iterable<String> e164Numbers,
  ) async {
    final phones = e164Numbers.toSet().toList(growable: false);
    final matches = <String, CallerIdentity>{};
    final db = await _database;
    for (var start = 0; start < phones.length; start += 900) {
      final end = (start + 900).clamp(0, phones.length);
      final chunk = phones.sublist(start, end);
      final placeholders = List.filled(chunk.length, '?').join(', ');
      final rows = await db.query(
        'finished_identity',
        where: 'phone_e164 IN ($placeholders)',
        whereArgs: chunk,
      );
      for (final row in rows) {
        final identity = _identityFromRow(row);
        matches[identity.phone] = identity;
      }
    }
    return matches;
  }

  @override
  Future<void> putIdentity(CallerIdentity identity, {int version = 0}) async {
    await (await _database).insert(
      'finished_identity',
      _identityToRow(identity, version),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<int> getSyncVersion() async {
    final rows = await (await _database).query(
      'sync_state',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: const ['finished_list_version'],
      limit: 1,
    );
    return rows.isEmpty
        ? 0
        : int.tryParse(rows.single['value']! as String) ?? 0;
  }

  @override
  Future<void> beginSnapshotImport() async {
    await (await _database).delete('finished_identity_staging');
  }

  @override
  Future<void> stageSnapshotPage(
    List<CallerIdentity> identities,
    int version,
  ) async {
    final db = await _database;
    final batch = db.batch();
    for (final identity in identities) {
      batch.insert(
        'finished_identity_staging',
        _identityToRow(identity, version),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> commitSnapshot(int version) async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete('finished_identity');
      await txn.execute(
        '''
        INSERT INTO finished_identity(
          phone_e164, first_name, last_name, prename, photo_url, photo_rev,
          source, verified, updated_version
        )
        SELECT phone_e164, first_name, last_name, prename, photo_url, photo_rev,
          source, verified, ?
        FROM finished_identity_staging
        ''',
        [version],
      );
      await txn.delete('finished_identity_staging');
      await txn.delete('finished_identity_changes');
      await txn.insert('finished_identity_changes', {
        'phone_e164': '',
        'operation': 'reload',
        'version': version,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.rawUpdate('''
        UPDATE call_history
        SET result = CASE
          WHEN phone_e164 IN (SELECT phone_e164 FROM finished_identity)
          THEN 'identified'
          ELSE 'unidentified'
        END
        ''');
      await txn.rawUpdate('''
        UPDATE pending_outbox
        SET state = 'identified'
        WHERE phone_e164 IN (SELECT phone_e164 FROM finished_identity)
        ''');
      await txn.insert('sync_state', {
        'key': 'finished_list_version',
        'value': '$version',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  @override
  Future<void> applyDelta({
    required int fromVersion,
    required int toVersion,
    required List<CallerIdentity> upserts,
    required List<String> deletes,
  }) async {
    if (toVersion < fromVersion) {
      throw ArgumentError.value(
        toVersion,
        'toVersion',
        'Must not move backwards.',
      );
    }
    final db = await _database;
    await db.transaction((txn) async {
      final currentRows = await txn.query(
        'sync_state',
        columns: ['value'],
        where: 'key = ?',
        whereArgs: const ['finished_list_version'],
        limit: 1,
      );
      final currentVersion = currentRows.isEmpty
          ? 0
          : int.tryParse(currentRows.single['value']! as String) ?? 0;
      if (currentVersion != fromVersion) {
        throw StateError(
          'Finished-list version changed during sync (expected $fromVersion, found $currentVersion).',
        );
      }
      for (final identity in upserts) {
        await txn.insert(
          'finished_identity',
          _identityToRow(identity, toVersion),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await txn.insert('finished_identity_changes', {
          'phone_e164': identity.phone,
          'operation': 'upsert',
          'version': toVersion,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await txn.update(
          'call_history',
          {'result': 'identified'},
          where: 'phone_e164 = ?',
          whereArgs: [identity.phone],
        );
        await txn.update(
          'pending_outbox',
          {'state': 'identified'},
          where: 'phone_e164 = ?',
          whereArgs: [identity.phone],
        );
      }
      for (final phone in deletes) {
        await txn.delete(
          'finished_identity',
          where: 'phone_e164 = ?',
          whereArgs: [phone],
        );
        await txn.insert('finished_identity_changes', {
          'phone_e164': phone,
          'operation': 'delete',
          'version': toVersion,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await txn.update(
          'call_history',
          {'result': 'unidentified'},
          where: 'phone_e164 = ?',
          whereArgs: [phone],
        );
      }
      await txn.insert('sync_state', {
        'key': 'finished_list_version',
        'value': '$toVersion',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  @override
  Future<int> addPendingNumber(
    String e164,
    DateTime createdAt, {
    bool emergency = false,
    bool requiresConsent = true,
  }) async {
    final db = await _database;
    final cutoff = createdAt
        .subtract(const Duration(minutes: 10))
        .millisecondsSinceEpoch;
    final recent = await db.query(
      'pending_outbox',
      where: 'phone_e164 = ? AND created_at >= ?',
      whereArgs: [e164, cutoff],
      orderBy: 'created_at DESC',
      limit: 1,
    );
    if (recent.isNotEmpty) {
      final row = recent.single;
      final values = <String, Object?>{
        if (emergency) 'is_emergency': 1,
        if (!requiresConsent) 'requires_consent': 0,
      };
      if (values.isNotEmpty) {
        await db.update(
          'pending_outbox',
          values,
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }
      return row['id']! as int;
    }
    final count =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM pending_outbox'),
        ) ??
        0;
    if (count >= 500) {
      final oldest = await db.query(
        'pending_outbox',
        columns: ['id'],
        orderBy: 'created_at ASC',
        limit: count - 499,
      );
      if (oldest.isNotEmpty) {
        await db.delete(
          'pending_outbox',
          where: 'id IN (${List.filled(oldest.length, '?').join(',')})',
          whereArgs: oldest.map((row) => row['id']).toList(),
        );
      }
    }
    return db.insert('pending_outbox', {
      'phone_e164': e164,
      'created_at': createdAt.toUtc().millisecondsSinceEpoch,
      'state': 'queued',
      'is_emergency': emergency ? 1 : 0,
      'requires_consent': requiresConsent ? 1 : 0,
    });
  }

  @override
  Future<List<PendingOutboxEntry>> pendingNumbers() async {
    final rows = await (await _database).query(
      'pending_outbox',
      where: 'state IN (?, ?)',
      whereArgs: const ['queued', 'uploaded'],
      orderBy: 'created_at ASC',
    );
    return rows.map(_outboxFromRow).toList(growable: false);
  }

  @override
  Future<void> updatePendingNumber(
    int id, {
    String? ticketId,
    DateTime? uploadedAt,
    required String state,
  }) async {
    await (await _database).update(
      'pending_outbox',
      {
        'state': state,
        if (ticketId != null) 'ticket_id': ticketId,
        if (uploadedAt != null)
          'uploaded_at': uploadedAt.toUtc().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<int> addCall({
    required String e164,
    required DateTime receivedAt,
    required String direction,
    required String result,
  }) => _database.then(
    (db) => db.insert('call_history', {
      'phone_e164': e164,
      'received_at': receivedAt.toUtc().millisecondsSinceEpoch,
      'direction': direction,
      'result': result,
    }),
  );

  @override
  Future<void> updateCallResult(int id, String result) async {
    await (await _database).update(
      'call_history',
      {'result': result},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> updateCallsForNumber(String e164, String result) async {
    await (await _database).update(
      'call_history',
      {'result': result},
      where: 'phone_e164 = ?',
      whereArgs: [e164],
    );
  }

  @override
  Future<List<CallHistoryEntry>> getCallHistory({
    bool missedOnly = false,
  }) async {
    final rows = await (await _database).query(
      'call_history',
      where: missedOnly ? 'direction = ?' : null,
      whereArgs: missedOnly ? const ['missed'] : null,
      orderBy: 'received_at DESC',
    );
    final entries = <CallHistoryEntry>[];
    for (final row in rows) {
      final phone = row['phone_e164']! as String;
      entries.add(
        CallHistoryEntry(
          id: row['id']! as int,
          phone: phone,
          receivedAt: DateTime.fromMillisecondsSinceEpoch(
            row['received_at']! as int,
            isUtc: true,
          ),
          direction: row['direction']! as String,
          result: row['result']! as String,
          identity: await findIdentity(phone),
        ),
      );
    }
    return entries;
  }

  @override
  Future<void> recordLookup({
    required String phone,
    required String status,
    required String label,
    required DateTime lookedUpAt,
  }) async {
    await (await _database).insert('recent_lookups', {
      'phone_e164': phone,
      'status': status,
      'label': label,
      'looked_up_at': lookedUpAt.toUtc().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<RecentLookupEntry>> getRecentLookups({int limit = 5}) async {
    if (limit <= 0) return const [];
    final rows = await (await _database).query(
      'recent_lookups',
      orderBy: 'looked_up_at DESC',
      limit: limit,
    );
    return rows
        .map(
          (row) => RecentLookupEntry(
            phone: row['phone_e164']! as String,
            status: row['status']! as String,
            label: row['label']! as String,
            lookedUpAt: DateTime.fromMillisecondsSinceEpoch(
              row['looked_up_at']! as int,
              isUtc: true,
            ),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<List<HomeAlert>> getHomeAlerts() async {
    final rows = await (await _database).query(
      'home_alerts',
      orderBy: 'updated_at DESC',
    );
    return rows
        .map(
          (row) => HomeAlert.fromJson({
            'id': row['id'],
            'title': row['title'],
            'body': row['body'],
            'severity': row['severity'],
            'updatedAt': row['updated_at'],
            'startsAt': row['starts_at'],
            'endsAt': row['ends_at'],
          }),
        )
        .where((alert) => alert.isActiveAt(DateTime.now()))
        .toList(growable: false);
  }

  @override
  Future<void> replaceHomeAlerts(List<HomeAlert> alerts) async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete('home_alerts');
      for (final alert in alerts) {
        await txn.insert('home_alerts', {
          'id': alert.id,
          'title': alert.title,
          'body': alert.body,
          'severity': alert.severity.name,
          'updated_at': alert.updatedAt.toUtc().toIso8601String(),
          'starts_at': alert.startsAt?.toUtc().toIso8601String(),
          'ends_at': alert.endsAt?.toUtc().toIso8601String(),
        });
      }
    });
  }

  @override
  Future<int> saveReportDraft({
    required String phone,
    required String category,
    required String note,
    required DateTime createdAt,
    String? imagePath,
    String? audioPath,
  }) async => (await _database).insert('report_drafts', {
    'phone_e164': phone,
    'category': category,
    'note': note,
    'image_path': imagePath,
    'audio_path': audioPath,
    'created_at': createdAt.toUtc().millisecondsSinceEpoch,
    'state': 'queued',
  });

  @override
  Future<List<ReportDraftEntry>> pendingReportDrafts() async {
    final rows = await (await _database).query(
      'report_drafts',
      where: 'state = ?',
      whereArgs: const ['queued'],
      orderBy: 'created_at ASC',
    );
    return rows
        .map(
          (row) => ReportDraftEntry(
            id: row['id']! as int,
            phone: row['phone_e164']! as String,
            category: row['category']! as String,
            note: row['note']! as String,
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              row['created_at']! as int,
              isUtc: true,
            ),
            imagePath: row['image_path'] as String?,
            audioPath: row['audio_path'] as String?,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> markReportSent(int id, String reportId) async {
    await (await _database).update(
      'report_drafts',
      {'state': 'sent', 'report_id': reportId},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> deleteReportDraft(int id) async {
    await (await _database).delete(
      'report_drafts',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<String?> getLocalSetting(String key) async {
    final rows = await (await _database).query(
      'local_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['value']! as String;
  }

  @override
  Future<void> setLocalSetting(String key, String value) async {
    await (await _database).insert('local_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> clearAccountData() async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete('finished_identity');
      await txn.delete('pending_outbox');
      await txn.delete('call_history');
      await txn.delete('recent_lookups');
      await txn.delete('report_drafts');
      await txn.delete(
        'local_settings',
        where: "key NOT IN (?, ?, ?) AND key NOT LIKE 'blocked:%'",
        whereArgs: const [
          'required_app_version_android',
          'required_app_version_ios',
          'call_directory_block_revision',
        ],
      );
      await txn.delete('finished_identity_staging');
      await txn.delete('sync_state');
      await txn.delete('finished_identity_changes');
    });
  }

  @override
  Future<void> close() async {
    final opening = _opening;
    if (opening == null) return;
    await (await opening).close();
    _opening = null;
  }
}

Map<String, Object?> _identityToRow(CallerIdentity identity, int version) => {
  'phone_e164': identity.phone,
  'first_name': identity.firstName,
  'last_name': identity.lastName,
  'prename': identity.prename,
  'photo_url': identity.photoUrl,
  'photo_rev': identity.photoRevision,
  'source': identity.source,
  'verified': identity.verified ? 1 : 0,
  'updated_version': version,
};

CallerIdentity _identityFromRow(Map<String, Object?> row) => CallerIdentity(
  phone: row['phone_e164']! as String,
  firstName: row['first_name']! as String,
  lastName: row['last_name']! as String,
  prename: row['prename']! as String,
  photoUrl: row['photo_url'] as String?,
  photoRevision: row['photo_rev'] as int? ?? 0,
  source: row['source'] as String? ?? 'admin',
  verified: (row['verified'] as int? ?? 1) == 1,
);

PendingOutboxEntry _outboxFromRow(Map<String, Object?> row) =>
    PendingOutboxEntry(
      id: row['id']! as int,
      phone: row['phone_e164']! as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        row['created_at']! as int,
        isUtc: true,
      ),
      state: row['state']! as String,
      ticketId: row['ticket_id'] as String?,
      uploadedAt: row['uploaded_at'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              row['uploaded_at']! as int,
              isUtc: true,
            ),
      notificationId: row['notification_id'] as int?,
      emergency: row['is_emergency'] == 1,
      requiresConsent: row['requires_consent'] != 0,
    );
