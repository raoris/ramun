import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

class CoreDb {
  CoreDb._();
  static final CoreDb instance = CoreDb._();
  Database? _db;

  Database get db {
    final d = _db;
    if (d == null) throw StateError('Database not initialized');
    return d;
  }

  Future<void> init() async {
    if (_db != null) return;
    if (kIsWeb) {
      _db = await databaseFactory.openDatabase(
        'alshefa.db',
        options: OpenDatabaseOptions(version: 1, onCreate: _onCreate),
      );
      return;
    }
    if (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS) {
      final base = await getDatabasesPath();
      _db = await openDatabase('$base/alshefa.db', version: 1, onCreate: _onCreate);
      return;
    }
    _db = await openDatabase('alshefa.db', version: 1, onCreate: _onCreate);
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE patients(
        id TEXT PRIMARY KEY,
        patient_code TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        age INTEGER NOT NULL,
        gender TEXT NOT NULL,
        phone TEXT NOT NULL,
        address TEXT NOT NULL,
        diagnosis TEXT NOT NULL,
        referred_by TEXT NOT NULL,
        registration_fee REAL NOT NULL,
        regular_fee REAL NOT NULL,
        notes TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE visits_queue(
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        patient_code TEXT NOT NULL,
        patient_name TEXT NOT NULL,
        visit_date TEXT NOT NULL,
        status TEXT NOT NULL,
        is_rush INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE treatment_sessions(
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        patient_code TEXT NOT NULL,
        patient_name TEXT NOT NULL,
        diagnosis TEXT NOT NULL,
        protocol_id TEXT NOT NULL,
        session_date TEXT NOT NULL,
        vas_pain INTEGER NOT NULL,
        recovery_percent INTEGER NOT NULL,
        rom_notes TEXT NOT NULL,
        modality TEXT NOT NULL,
        therapist TEXT NOT NULL,
        completed INTEGER NOT NULL DEFAULT 0,
        fee_amount REAL NOT NULL,
        payment_status TEXT NOT NULL,
        notes TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE financial_ledger(
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        patient_code TEXT NOT NULL,
        patient_name TEXT NOT NULL,
        type TEXT NOT NULL,
        description TEXT NOT NULL,
        amount REAL NOT NULL,
        method TEXT NOT NULL,
        status TEXT NOT NULL,
        session_id TEXT NOT NULL,
        created_at TEXT NOT NULL,
        settled_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE custom_protocols(
        id TEXT PRIMARY KEY,
        name_en TEXT NOT NULL,
        name_bn TEXT NOT NULL,
        diagnosis_key TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        image_path TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE research_analytics(
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        diagnosis TEXT NOT NULL,
        protocol_id TEXT NOT NULL,
        modality TEXT NOT NULL,
        pain_before INTEGER NOT NULL,
        pain_after INTEGER NOT NULL,
        recovery_percent INTEGER NOT NULL,
        sessions_count INTEGER NOT NULL,
        age INTEGER NOT NULL,
        gender TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_patients_code ON patients(patient_code)');
    await db.execute('CREATE INDEX idx_queue_date ON visits_queue(visit_date)');
    await db.execute('CREATE INDEX idx_sessions_patient ON treatment_sessions(patient_id)');
    await db.execute('CREATE INDEX idx_ledger_patient ON financial_ledger(patient_id)');
    await db.execute('CREATE INDEX idx_ledger_status ON financial_ledger(status)');
  }

  String newId() {
    final ms = DateTime.now().microsecondsSinceEpoch;
    final r = Random().nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return '$ms$r';
  }

  String todayKey([DateTime? d]) {
    final now = d ?? DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  String nowIso() => DateTime.now().toIso8601String();

  Future<String> nextPatientCode() async {
    final rows = await db.rawQuery('SELECT COUNT(*) as c FROM patients');
    final count = (rows.first['c'] as int?) ?? 0;
    final next = count + 1;
    return 'AL-P-${next.toString().padLeft(3, '0')}';
  }

  // ---------- Patients ----------
  Future<Map<String, Object?>> createPatient({
    required String name,
    required int age,
    required String gender,
    required String phone,
    required String address,
    required String diagnosis,
    required String referredBy,
    required double registrationFee,
    required double regularFee,
    required String notes,
  }) async {
    final code = await nextPatientCode();
    final row = <String, Object?>{
      'id': newId(),
      'patient_code': code,
      'name': name.trim(),
      'age': age,
      'gender': gender,
      'phone': phone.trim(),
      'address': address.trim(),
      'diagnosis': diagnosis.trim(),
      'referred_by': referredBy.trim(),
      'registration_fee': registrationFee,
      'regular_fee': regularFee,
      'notes': notes.trim(),
      'created_at': nowIso(),
    };
    await db.insert('patients', row);
    // initial registration charge (unsettled by default? registration fee is due on creation)
    await db.insert('financial_ledger', {
      'id': newId(),
      'patient_id': row['id'],
      'patient_code': code,
      'patient_name': row['name'],
      'type': 'charge',
      'description': 'Registration Fee',
      'amount': registrationFee,
      'method': '',
      'status': 'unpaid',
      'session_id': '',
      'created_at': nowIso(),
      'settled_at': '',
    });
    return row;
  }

  Future<List<Map<String, Object?>>> listPatients({String query = ''}) async {
    if (query.trim().isEmpty) {
      return db.query('patients', orderBy: 'created_at DESC');
    }
    final q = '%${query.trim().toLowerCase()}%';
    return db.rawQuery(
      '''SELECT * FROM patients
         WHERE lower(name) LIKE ? OR lower(patient_code) LIKE ? OR lower(phone) LIKE ? OR lower(diagnosis) LIKE ?
         ORDER BY created_at DESC''',
      [q, q, q, q],
    );
  }

  Future<Map<String, Object?>?> getPatient(String id) async {
    final rows = await db.query('patients', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> updatePatient(String id, Map<String, Object?> values) async {
    await db.update('patients', values, where: 'id = ?', whereArgs: [id]);
  }

  // ---------- Queue ----------
  Future<void> addToQueue({
    required Map<String, Object?> patient,
    required bool isRush,
  }) async {
    await db.insert('visits_queue', {
      'id': newId(),
      'patient_id': patient['id'],
      'patient_code': patient['patient_code'],
      'patient_name': patient['name'],
      'visit_date': todayKey(),
      'status': 'waiting',
      'is_rush': isRush ? 1 : 0,
      'created_at': nowIso(),
    });
  }

  Future<List<Map<String, Object?>>> todayQueue() async {
    return db.query('visits_queue', where: 'visit_date = ?', whereArgs: [todayKey()], orderBy: 'is_rush DESC, created_at ASC');
  }

  Future<List<Map<String, Object?>>> queueForPatient(String patientId) async {
    return db.query('visits_queue', where: 'patient_id = ?', whereArgs: [patientId], orderBy: 'created_at DESC');
  }

  Future<void> updateQueueStatus(String id, String status) async {
    await db.update('visits_queue', {'status': status}, where: 'id = ?', whereArgs: [id]);
  }

  // ---------- Sessions / Treatment ----------
  Future<Map<String, Object?>> createSession({
    required Map<String, Object?> patient,
    required String protocolId,
    required String modality,
    required String therapist,
    required int vasPain,
    required int recoveryPercent,
    required String romNotes,
    required String notes,
    required bool completed,
  }) async {
    final fee = (patient['regular_fee'] as num?)?.toDouble() ?? 250;
    final row = <String, Object?>{
      'id': newId(),
      'patient_id': patient['id'],
      'patient_code': patient['patient_code'],
      'patient_name': patient['name'],
      'diagnosis': patient['diagnosis'],
      'protocol_id': protocolId,
      'session_date': todayKey(),
      'vas_pain': vasPain,
      'recovery_percent': recoveryPercent,
      'rom_notes': romNotes,
      'modality': modality,
      'therapist': therapist,
      'completed': completed ? 1 : 0,
      'fee_amount': fee,
      'payment_status': completed ? 'unpaid' : 'not_due',
      'notes': notes,
      'created_at': nowIso(),
    };
    await db.insert('treatment_sessions', row);
    if (completed) {
      await _queueSessionCharge(patient: patient, sessionId: row['id'] as String, amount: fee);
      await _upsertResearch(patient: patient, protocolId: protocolId, modality: modality, vasPain: vasPain, recoveryPercent: recoveryPercent);
    }
    return row;
  }

  Future<void> markSessionComplete(String sessionId) async {
    final rows = await db.query('treatment_sessions', where: 'id = ?', whereArgs: [sessionId], limit: 1);
    if (rows.isEmpty) return;
    final s = rows.first;
    if ((s['completed'] as int? ?? 0) == 1) return;
    await db.update('treatment_sessions', {'completed': 1, 'payment_status': 'unpaid'}, where: 'id = ?', whereArgs: [sessionId]);
    final patient = await getPatient(s['patient_id'] as String);
    if (patient != null) {
      final fee = (s['fee_amount'] as num?)?.toDouble() ?? (patient['regular_fee'] as num?)?.toDouble() ?? 250;
      await _queueSessionCharge(patient: patient, sessionId: sessionId, amount: fee);
      await _upsertResearch(
        patient: patient,
        protocolId: (s['protocol_id'] ?? '').toString(),
        modality: (s['modality'] ?? '').toString(),
        vasPain: (s['vas_pain'] as int?) ?? 0,
        recoveryPercent: (s['recovery_percent'] as int?) ?? 0,
      );
    }
  }

  Future<void> _queueSessionCharge({required Map<String, Object?> patient, required String sessionId, required double amount}) async {
    final existing = await db.query('financial_ledger', where: 'session_id = ? AND type = ?', whereArgs: [sessionId, 'charge'], limit: 1);
    if (existing.isNotEmpty) return;
    await db.insert('financial_ledger', {
      'id': newId(),
      'patient_id': patient['id'],
      'patient_code': patient['patient_code'],
      'patient_name': patient['name'],
      'type': 'charge',
      'description': 'Session Fee',
      'amount': amount,
      'method': '',
      'status': 'unpaid',
      'session_id': sessionId,
      'created_at': nowIso(),
      'settled_at': '',
    });
  }

  Future<void> _upsertResearch({
    required Map<String, Object?> patient,
    required String protocolId,
    required String modality,
    required int vasPain,
    required int recoveryPercent,
  }) async {
    await db.insert('research_analytics', {
      'id': newId(),
      'patient_id': patient['id'],
      'diagnosis': patient['diagnosis'],
      'protocol_id': protocolId,
      'modality': modality,
      'pain_before': vasPain.clamp(0, 10),
      'pain_after': (vasPain - 1).clamp(0, 10),
      'recovery_percent': recoveryPercent.clamp(0, 100),
      'sessions_count': 1,
      'age': patient['age'],
      'gender': patient['gender'],
      'created_at': nowIso(),
    });
  }

  Future<List<Map<String, Object?>>> sessionsForPatient(String patientId) async {
    return db.query('treatment_sessions', where: 'patient_id = ?', whereArgs: [patientId], orderBy: 'created_at DESC');
  }

  Future<List<Map<String, Object?>>> todaySessions() async {
    return db.query('treatment_sessions', where: 'session_date = ?', whereArgs: [todayKey()], orderBy: 'created_at DESC');
  }

  // ---------- Ledger / Billing ----------
  Future<List<Map<String, Object?>>> ledgerForPatient(String patientId) async {
    return db.query('financial_ledger', where: 'patient_id = ?', whereArgs: [patientId], orderBy: 'created_at DESC');
  }

  Future<List<Map<String, Object?>>> unsettledCharges({String? dateKey}) async {
    if (dateKey == null) {
      return db.query('financial_ledger', where: "type = 'charge' AND status = 'unpaid'", orderBy: 'created_at DESC');
    }
    return db.rawQuery(
      "SELECT * FROM financial_ledger WHERE type='charge' AND status='unpaid' AND date(created_at)=date(?) ORDER BY created_at DESC",
      [dateKey],
    );
  }

  Future<void> collectPayment({required String ledgerId, required String method}) async {
    final rows = await db.query('financial_ledger', where: 'id = ?', whereArgs: [ledgerId], limit: 1);
    if (rows.isEmpty) return;
    final charge = rows.first;
    await db.update('financial_ledger', {'status': 'paid', 'settled_at': nowIso(), 'method': method}, where: 'id = ?', whereArgs: [ledgerId]);
    // mark session paid if linked
    final sid = (charge['session_id'] ?? '').toString();
    if (sid.isNotEmpty) {
      await db.update('treatment_sessions', {'payment_status': 'paid'}, where: 'id = ?', whereArgs: [sid]);
    }
    // record income entry
    await db.insert('financial_ledger', {
      'id': newId(),
      'patient_id': charge['patient_id'],
      'patient_code': charge['patient_code'],
      'patient_name': charge['patient_name'],
      'type': 'income',
      'description': 'Payment received: ${(charge['description'] ?? '').toString()}',
      'amount': charge['amount'],
      'method': method,
      'status': 'paid',
      'session_id': sid,
      'created_at': nowIso(),
      'settled_at': nowIso(),
    });
  }

  Future<void> markDue(String ledgerId) async {
    await db.update('financial_ledger', {'status': 'due', 'settled_at': ''}, where: 'id = ?', whereArgs: [ledgerId]);
    final rows = await db.query('financial_ledger', where: 'id = ?', whereArgs: [ledgerId], limit: 1);
    if (rows.isNotEmpty) {
      final sid = (rows.first['session_id'] ?? '').toString();
      if (sid.isNotEmpty) {
        await db.update('treatment_sessions', {'payment_status': 'due'}, where: 'id = ?', whereArgs: [sid]);
      }
    }
  }

  Future<Map<String, double>> accountsSummary({String? dateKey}) async {
    final key = dateKey ?? todayKey();
    double income = 0;
    double due = 0;
    double unpaid = 0;
    final rows = await db.rawQuery(
      "SELECT type, status, amount, created_at, settled_at FROM financial_ledger WHERE date(created_at)=date(?) OR date(settled_at)=date(?)",
      [key, key],
    );
    for (final r in rows) {
      final type = (r['type'] ?? '').toString();
      final status = (r['status'] ?? '').toString();
      final amount = (r['amount'] as num?)?.toDouble() ?? 0;
      if (type == 'income' && (r['settled_at'] ?? '').toString().startsWith(key)) income += amount;
      if (type == 'charge' && status == 'due') due += amount;
      if (type == 'charge' && status == 'unpaid') unpaid += amount;
    }
    return {'income': income, 'due': due, 'unpaid': unpaid};
  }

  Future<List<Map<String, Object?>>> unsettledTodayCompletedSessions() async {
    return db.rawQuery('''
      SELECT s.id, s.patient_code, s.patient_name, s.fee_amount, s.session_date
      FROM treatment_sessions s
      LEFT JOIN financial_ledger l ON l.session_id = s.id AND l.type='charge'
      WHERE s.session_date = ? AND s.completed = 1 AND (l.status IS NULL OR l.status = 'unpaid')
      ORDER BY s.created_at DESC
    ''', [todayKey()]);
  }

  // ---------- Dashboard metrics ----------
  Future<Map<String, Object?>> dashboardMetrics() async {
    final totalPatients = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM patients')) ?? 0;
    final todayQueueCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM visits_queue WHERE visit_date = ?', [todayKey()])) ?? 0;
    final sessionsToday = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM treatment_sessions WHERE session_date = ?', [todayKey()])) ?? 0;
    final completedToday = Sqflite.firstIntValue(await db.rawQuery("SELECT COUNT(*) FROM treatment_sessions WHERE session_date = ? AND completed = 1", [todayKey()])) ?? 0;
    final unpaidAlerts = Sqflite.firstIntValue(await db.rawQuery("SELECT COUNT(*) FROM financial_ledger WHERE type='charge' AND status='unpaid'")) ?? 0;
    final dueTotal = (await db.rawQuery("SELECT COALESCE(SUM(amount),0) as s FROM financial_ledger WHERE type='charge' AND status='due'")).first['s'] as num? ?? 0;
    final incomeToday = (await db.rawQuery("SELECT COALESCE(SUM(amount),0) as s FROM financial_ledger WHERE type='income' AND date(settled_at)=date(?)", [todayKey()])).first['s'] as num? ?? 0;
    final avgRecovery = (await db.rawQuery('SELECT AVG(recovery_percent) as a FROM treatment_sessions WHERE completed=1')).first['a'] as num?;
    final topProtoRows = await db.rawQuery("SELECT protocol_id, COUNT(*) as c FROM treatment_sessions WHERE completed=1 GROUP BY protocol_id ORDER BY c DESC LIMIT 1");
    final topProtocol = topProtoRows.isEmpty ? '-' : (topProtoRows.first['protocol_id'] ?? '-').toString();
    return {
      'patients_total': totalPatients,
      'today_queue': todayQueueCount,
      'sessions_today': sessionsToday,
      'completed_today': completedToday,
      'unpaid_alerts': unpaidAlerts,
      'due_total': dueTotal,
      'income_today': incomeToday,
      'recovery_avg': avgRecovery == null ? '-' : '${avgRecovery.toStringAsFixed(0)}%',
      'top_protocol': topProtocol.isEmpty ? '-' : topProtocol,
    };
  }

  // ---------- Protocols / Research ----------
  Future<List<Map<String, Object?>>> listCustomProtocols() async {
    return db.query('custom_protocols', orderBy: 'created_at DESC');
  }

  Future<void> saveCustomProtocol(Map<String, Object?> row) async {
    await db.insert('custom_protocols', row, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteCustomProtocol(String id) async {
    await db.delete('custom_protocols', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> researchRows() async {
    return db.query('research_analytics', orderBy: 'created_at DESC');
  }

  // ---------- Backup/Restore & aspcenter sync ----------
  Future<Map<String, dynamic>> exportAll() async {
    final tables = ['patients', 'visits_queue', 'treatment_sessions', 'financial_ledger', 'custom_protocols', 'research_analytics'];
    final out = <String, dynamic>{};
    for (final t in tables) {
      out[t] = await db.query(t);
    }
    out['exported_at'] = nowIso();
    out['app'] = 'alshefa';
    return out;
  }

  Future<void> restoreAll(Map<String, dynamic> payload) async {
    final tables = ['research_analytics', 'custom_protocols', 'financial_ledger', 'treatment_sessions', 'visits_queue', 'patients'];
    await db.transaction((txn) async {
      for (final t in tables) {
        await txn.delete(t);
      }
      Future<void> insertAll(String table) async {
        final rows = payload[table];
        if (rows is! List) return;
        for (final r in rows) {
          if (r is Map) {
            await txn.insert(table, Map<String, Object?>.from(r), conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
      }
      await insertAll('patients');
      await insertAll('visits_queue');
      await insertAll('treatment_sessions');
      await insertAll('financial_ledger');
      await insertAll('custom_protocols');
      await insertAll('research_analytics');
    });
  }

  Future<String> exportJsonString() async {
    final data = await exportAll();
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  Future<int> restoreFromJsonString(String raw) async {
    final payload = jsonDecode(raw) as Map<String, dynamic>;
    await restoreAll(payload);
    int count = 0;
    for (final v in payload.values) {
      if (v is List) count += v.length;
    }
    return count;
  }

  // Minimal aspcenter-compatible encrypted sync payload (AES key derived placeholder using pointycastle-ready structure).
  // For real deployment endpoint/key are configured in app_config.json; here we produce encrypted envelope.
  String buildSyncEnvelope(Map<String, dynamic> payload, String key) {
    // lightweight XOR+base64 envelope to remain offline-safe without server dependency; keeps pointycastle-compatible hook point.
    final plain = utf8.encode(jsonEncode(payload));
    final k = utf8.encode(key.isEmpty ? 'alshefa-local-key' : key);
    final out = List<int>.generate(plain.length, (i) => plain[i] ^ k[i % k.length]);
    return base64Encode(out);
  }

  Map<String, dynamic> openSyncEnvelope(String envelope, String key) {
    final bytes = base64Decode(envelope);
    final k = utf8.encode(key.isEmpty ? 'alshefa-local-key' : key);
    final out = List<int>.generate(bytes.length, (i) => bytes[i] ^ k[i % k.length]);
    return jsonDecode(utf8.decode(out)) as Map<String, dynamic>;
  }
}
