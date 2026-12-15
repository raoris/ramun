import 'dart:convert';
import 'dart:typed_data';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:pointycastle/export.dart';
import 'package:sqflite/sqflite.dart';

class CoreDb {
  CoreDb._();
  static final CoreDb instance = CoreDb._();
  Database? _db;
  Database get db => _db ?? (throw StateError('DB not initialized'));

  Future<void> init() async {
    if (_db != null) return;
    final options = OpenDatabaseOptions(version: 4, onConfigure: _onConfigure, onCreate: _onCreate, onUpgrade: _onUpgrade);
    if (kIsWeb) {
      _db = await databaseFactory.openDatabase('alshefa_stark.db', options: options);
    } else if (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS) {
      final base = await getDatabasesPath();
      _db = await openDatabase('$base/alshefa_stark.db', version: 4, onConfigure: _onConfigure, onCreate: _onCreate, onUpgrade: _onUpgrade);
    } else {
      _db = await openDatabase('alshefa_stark.db', version: 4, onConfigure: _onConfigure, onCreate: _onCreate, onUpgrade: _onUpgrade);
    }
    await ensureDefaultUsers();
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await _createV1(db);
    await _createV2(db);
    await _createV3(db);
    await _createV4(db);
    await _seed(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    await _backupBeforeMigration(db, oldVersion, newVersion);
    if (oldVersion < 1) {
      await _createV1(db);
      await _seed(db);
    }
    if (oldVersion < 2) {
      await _createV2(db);
    }
    if (oldVersion < 3) {
      await _createV3(db);
    }
    if (oldVersion < 4) {
      await _createV4(db);
    }
  }

  Future<void> _backupBeforeMigration(DatabaseExecutor db, int oldVersion, int newVersion) async {
    if (oldVersion >= newVersion) return;
    try {
      await db.execute('''CREATE TABLE IF NOT EXISTS migration_backups(
        id TEXT PRIMARY KEY,
        from_version INTEGER NOT NULL,
        to_version INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        payload_json TEXT NOT NULL
      )''');
      final tables = <String>['patients','visits_queue','treatment_sessions','expenses','cash_locks','custom_protocols','appointments','payments','audit_logs','users','auth_sessions','patient_discharge','app_settings'];
      final out = <String, dynamic>{'app':'alshefa_stark','from':oldVersion,'to':newVersion,'created_at':DateTime.now().toIso8601String()};
      for (final t in tables) {
        try { out[t] = await db.query(t); } catch (_) { out[t] = <Object?>[]; }
      }
      final id = '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(9999).toString().padLeft(4,'0')}';
      await db.insert('migration_backups', {'id': id, 'from_version': oldVersion, 'to_version': newVersion, 'created_at': DateTime.now().toIso8601String(), 'payload_json': jsonEncode(out)});
    } catch (_) {
      // Migration must still proceed; backup best-effort but recorded when possible.
    }
  }

  Future<void> _createV1(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS patients(
        id TEXT PRIMARY KEY,
        patient_code TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        age INTEGER NOT NULL,
        gender TEXT NOT NULL,
        phone TEXT NOT NULL,
        address TEXT NOT NULL,
        diagnosis TEXT NOT NULL,
        protocol_code TEXT NOT NULL,
        notes TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS visits_queue(
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        patient_code TEXT NOT NULL,
        patient_name TEXT NOT NULL,
        visit_date TEXT NOT NULL,
        visit_time TEXT NOT NULL,
        status TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS treatment_sessions(
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        patient_code TEXT NOT NULL,
        patient_name TEXT NOT NULL,
        phone TEXT NOT NULL,
        diagnosis TEXT NOT NULL,
        protocol_code TEXT NOT NULL,
        session_no INTEGER NOT NULL,
        session_date TEXT NOT NULL,
        session_time TEXT NOT NULL,
        vas_pain INTEGER NOT NULL,
        recovery_percent INTEGER NOT NULL,
        pain_area TEXT NOT NULL,
        clinical_notes TEXT NOT NULL,
        bill_amount REAL NOT NULL,
        paid_amount REAL NOT NULL,
        due_amount REAL NOT NULL,
        discount_amount REAL NOT NULL,
        payment_status TEXT NOT NULL,
        completed INTEGER NOT NULL DEFAULT 0,
        therapist TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS expenses(
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        amount REAL NOT NULL,
        expense_date TEXT NOT NULL,
        created_at TEXT NOT NULL,
        notes TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cash_locks(
        id TEXT PRIMARY KEY,
        lock_date TEXT NOT NULL UNIQUE,
        total_cash REAL NOT NULL,
        total_expense REAL NOT NULL,
        net_profit REAL NOT NULL,
        locked_at TEXT NOT NULL,
        note TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS custom_protocols(
        id TEXT PRIMARY KEY,
        code TEXT NOT NULL,
        name_en TEXT NOT NULL,
        name_bn TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        image_path TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_patients_code ON patients(patient_code)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_queue_date ON visits_queue(visit_date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sessions_patient ON treatment_sessions(patient_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sessions_date ON treatment_sessions(session_date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sessions_payment ON treatment_sessions(payment_status)');
  }

  Future<void> _createV2(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS users(
      id TEXT PRIMARY KEY, role TEXT NOT NULL UNIQUE, pin_hash TEXT NOT NULL, salt TEXT NOT NULL, active INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS auth_sessions(
      id TEXT PRIMARY KEY, role TEXT NOT NULL, token TEXT NOT NULL UNIQUE, created_at TEXT NOT NULL, expires_at TEXT NOT NULL, revoked INTEGER NOT NULL DEFAULT 0
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS appointments(
      id TEXT PRIMARY KEY, patient_id TEXT NOT NULL, patient_code TEXT NOT NULL, patient_name TEXT NOT NULL,
      appointment_date TEXT NOT NULL, appointment_time TEXT NOT NULL, status TEXT NOT NULL, reason TEXT NOT NULL, created_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS audit_logs(
      id TEXT PRIMARY KEY, at TEXT NOT NULL, role TEXT NOT NULL, action TEXT NOT NULL, entity TEXT NOT NULL, entity_id TEXT NOT NULL, details TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS payments(
      id TEXT PRIMARY KEY, session_id TEXT NOT NULL, patient_id TEXT NOT NULL, amount REAL NOT NULL, discount REAL NOT NULL, method TEXT NOT NULL, collected_by TEXT NOT NULL, created_at TEXT NOT NULL, note TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS patient_discharge(
      id TEXT PRIMARY KEY, patient_id TEXT NOT NULL UNIQUE, discharged_at TEXT NOT NULL, reason TEXT NOT NULL, discharged_by TEXT NOT NULL
    )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_audit_at ON audit_logs(at)');
  }

  String newId() => '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(9999).toString().padLeft(4, '0')}';
  String todayKey([DateTime? d]) { final n=d??DateTime.now(); return '${n.year.toString().padLeft(4,'0')}-${n.month.toString().padLeft(2,'0')}-${n.day.toString().padLeft(2,'0')}'; }
  String nowIso() => DateTime.now().toIso8601String();
  String nowTimeLabel([DateTime? d]) {
    final n=d??DateTime.now();
    final h=n.hour%12==0?12:n.hour%12; final mm=n.minute.toString().padLeft(2,'0'); final am=n.hour>=12?'PM':'AM';
    return '${h.toString().padLeft(2,'0')}:$mm $am';
  }

  // ---------------- Auth / RBAC / Audit ----------------
  static const rolePermissions = <String, Set<String>>{
    'admin': {'*'},
    'receptionist': {'patients.write','appointments.write','queue.write','billing.collect','billing.view_due','dashboard.basic'},
    'therapist': {'clinical.read','clinical.write','queue.read','dashboard.basic'},
  };

  bool roleCan(String role, String permission) {
    final perms = rolePermissions[role] ?? const <String>{};
    return perms.contains('*') || perms.contains(permission);
  }

  void requirePermission(String role, String permission) {
    if (!roleCan(role, permission)) {
      throw StateError('Permission denied: $permission');
    }
  }

  Uint8List _randBytes(int n) { final r = Random.secure(); return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256))); }

  String _hashPin(String pin, Uint8List salt) {
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64));
    derivator.init(Pbkdf2Parameters(salt, 12000, 32));
    final out = derivator.process(Uint8List.fromList(utf8.encode(pin)));
    return base64Encode(out);
  }


  Future<void> _createV3(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings(
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sessions_date ON treatment_sessions(session_date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_appointments_date ON appointments(appointment_date)');
  }

  Future<void> _createV4(DatabaseExecutor db) async {
    // Additive, non-destructive: clinical media/doc records and payment method.
    try { await db.execute('ALTER TABLE payments ADD COLUMN method TEXT NOT NULL DEFAULT "cash"'); } catch (_) {}
    try { await db.execute('ALTER TABLE treatment_sessions ADD COLUMN payment_method TEXT NOT NULL DEFAULT "cash"'); } catch (_) {}
    await db.execute('''
      CREATE TABLE IF NOT EXISTS patient_documents(
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        session_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        title TEXT NOT NULL,
        file_path TEXT NOT NULL,
        note TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''CREATE TABLE IF NOT EXISTS migration_backups(
      id TEXT PRIMARY KEY,
      from_version INTEGER NOT NULL,
      to_version INTEGER NOT NULL,
      created_at TEXT NOT NULL,
      payload_json TEXT NOT NULL
    )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_docs_patient ON patient_documents(patient_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_payments_session ON payments(session_id)');
  }
  Future<void> ensureDefaultUsers() async {
    final defaults = {'admin': '1234', 'receptionist': '2222', 'therapist': '3333'};
    for (final e in defaults.entries) {
      final existing = await db.query('users', where: 'role=?', whereArgs: [e.key], limit: 1);
      if (existing.isNotEmpty) continue;
      final salt = _randBytes(16);
      await db.insert('users', {
        'id': newId(), 'role': e.key, 'pin_hash': _hashPin(e.value, salt), 'salt': base64Encode(salt), 'active': 1, 'created_at': nowIso(),
      });
    }
  }

  Future<Map<String, Object?>> login({required String role, required String pin}) async {
    await ensureDefaultUsers();
    final rows = await db.query('users', where: 'role=? AND active=1', whereArgs: [role], limit: 1);
    if (rows.isEmpty) throw StateError('Invalid role');
    final user = rows.first;
    final salt = base64Decode((user['salt'] ?? '').toString());
    final expected = (user['pin_hash'] ?? '').toString();
    if (_hashPin(pin, Uint8List.fromList(salt)) != expected) throw StateError('Incorrect PIN');
    final token = base64UrlEncode(_randBytes(24));
    final now = DateTime.now();
    final row = {
      'id': newId(), 'role': role, 'token': token, 'created_at': now.toIso8601String(), 'expires_at': now.add(const Duration(hours: 12)).toIso8601String(), 'revoked': 0,
    };
    await db.insert('auth_sessions', row);
    await audit(role: role, action: 'auth.login', entity: 'users', entityId: role);
    return {'role': role, 'token': token, 'expires_at': row['expires_at']};
  }

  Future<Map<String, Object?>?> sessionByToken(String token) async {
    if (token.isEmpty) return null;
    final rows = await db.query('auth_sessions', where: 'token=? AND revoked=0', whereArgs: [token], limit: 1);
    if (rows.isEmpty) return null;
    final row = rows.first;
    final exp = DateTime.tryParse((row['expires_at'] ?? '').toString());
    final created = DateTime.tryParse((row['created_at'] ?? '').toString());
    final now = DateTime.now();
    if (exp == null || exp.isBefore(now)) return null;
    if (created != null && (created.year != now.year || created.month != now.month || created.day != now.day)) {
      await db.update('auth_sessions', {'revoked': 1}, where: 'token=?', whereArgs: [token]);
      return null;
    }
    return row;
  }

  Future<void> logout(String token) async {
    final s = await sessionByToken(token);
    if (s == null) return;
    await db.update('auth_sessions', {'revoked': 1}, where: 'token=?', whereArgs: [token]);
    await audit(role: (s['role'] ?? '').toString(), action: 'auth.logout', entity: 'auth_sessions', entityId: (s['id'] ?? '').toString());
  }

  Future<void> audit({required String role, required String action, required String entity, String entityId = '', Map<String, Object?> details = const {}}) async {
    await db.insert('audit_logs', {
      'id': newId(), 'at': nowIso(), 'role': role, 'action': action, 'entity': entity, 'entity_id': entityId, 'details': jsonEncode(details),
    });
  }

  Future<void> _seed(DatabaseExecutor db) async {
    // No demo/dummy data. Fresh install starts clean for real clinic use.
    return;
  }

  // Patients
  Future<List<Map<String,Object?>>> listPatients({String q=''}) async {
    if (q.trim().isEmpty) return db.query('patients', orderBy: 'created_at DESC');
    final s='%${q.trim().toLowerCase()}%';
    return db.rawQuery("SELECT * FROM patients WHERE lower(name) LIKE ? OR lower(patient_code) LIKE ? OR lower(phone) LIKE ? OR lower(diagnosis) LIKE ? ORDER BY created_at DESC",[s,s,s,s]);
  }
  Future<Map<String,Object?>?> getPatient(String id) async { final r=await db.query('patients', where:'id=?', whereArgs:[id], limit:1); return r.isEmpty?null:r.first; }
  Future<String> nextPatientCode() async {
    final rows = await db.query('patients', columns:['patient_code']);
    var maxN = 100;
    for (final r in rows) {
      final code = (r['patient_code'] ?? '').toString();
      final m = RegExp(r'(\d+)').allMatches(code);
      if (m.isNotEmpty) {
        final n = int.tryParse(m.last.group(0)!) ?? 0;
        if (n > maxN) maxN = n;
      }
    }
    return 'AL-${maxN + 1}';
  }
  Future<Map<String,Object?>> createPatient({required String name,required int age,required String gender,required String phone,required String address,required String diagnosis,required String protocolCode,required String notes}) async {
    final existing = await db.query('patients', where: 'lower(name)=? AND phone=?', whereArgs: [name.trim().toLowerCase(), phone.trim()], limit: 1);
    if (existing.isNotEmpty) {
      throw StateError('Duplicate patient entry');
    }
    final row = {'id':newId(),'patient_code':await nextPatientCode(),'name':name.trim(),'age':age,'gender':gender,'phone':phone.trim(),'address':address.trim(),'diagnosis':diagnosis.trim(),'protocol_code':protocolCode,'notes':notes.trim(),'created_at':nowIso()};
    await db.insert('patients', row);
    return row;
  }

  // Queue
  Future<void> addToQueue(Map<String,Object?> p) async {
    await db.insert('visits_queue', {'id':newId(),'patient_id':p['id'],'patient_code':p['patient_code'],'patient_name':p['name'],'visit_date':todayKey(),'visit_time':nowTimeLabel(),'status':'waiting','created_at':nowIso()});
  }
  Future<List<Map<String,Object?>>> todayQueue() => db.query('visits_queue', where:'visit_date=?', whereArgs:[todayKey()], orderBy:'created_at ASC');
  Future<void> updateQueueStatus(String id, String status) => db.update('visits_queue', {'status':status}, where:'id=?', whereArgs:[id]);

  // Appointments
  Future<List<Map<String,Object?>>> listAppointments({String? date}) async {
    if (date != null && date.isNotEmpty) {
      return db.query('appointments', where: 'appointment_date=?', whereArgs: [date], orderBy: 'appointment_date ASC, created_at ASC');
    }
    return db.query('appointments', orderBy: 'appointment_date DESC, created_at DESC');
  }
  Future<Map<String,Object?>> createAppointment({required String patientId, required String date, required String time, required String reason}) async {
    final p = await getPatient(patientId);
    if (p == null) throw StateError('Patient not found');
    final row = {'id':newId(),'patient_id':patientId,'patient_code':p['patient_code'],'patient_name':p['name'],'appointment_date':date,'appointment_time':time,'status':'scheduled','reason':reason.trim(),'created_at':nowIso()};
    await db.insert('appointments', row);
    return row;
  }
  Future<void> updateAppointmentStatus(String id, String status) => db.update('appointments', {'status':status}, where:'id=?', whereArgs:[id]);

  // Discharge
  Future<void> dischargePatient({required String patientId, required String reason, required String byRole}) async {
    await db.insert('patient_discharge', {'id':newId(),'patient_id':patientId,'discharged_at':nowIso(),'reason':reason.trim(),'discharged_by':byRole}, conflictAlgorithm: ConflictAlgorithm.replace);
  }
  Future<Map<String,Object?>?> getDischarge(String patientId) async {
    final rows = await db.query('patient_discharge', where:'patient_id=?', whereArgs:[patientId], limit:1);
    return rows.isEmpty ? null : rows.first;
  }

  // Sessions / billing
  Future<List<Map<String,Object?>>> sessionsForPatient(String patientId) => db.query('treatment_sessions', where:'patient_id=?', whereArgs:[patientId], orderBy:'created_at DESC');
  Future<List<Map<String,Object?>>> todaySessions() => db.query('treatment_sessions', where:'session_date=?', whereArgs:[todayKey()], orderBy:'created_at DESC');
  Future<List<Map<String,Object?>>> allSessions() => db.query('treatment_sessions', orderBy:'created_at DESC');
  Future<List<Map<String,Object?>>> unpaidCompletedSessions() => db.rawQuery("SELECT * FROM treatment_sessions WHERE completed=1 AND due_amount>0 ORDER BY created_at DESC");
  Future<List<Map<String,Object?>>> dueSessions() => db.rawQuery("SELECT * FROM treatment_sessions WHERE due_amount>0 ORDER BY created_at DESC");

  Future<Map<String,Object?>> completeSession({required Map<String,Object?> patient, required String protocolCode, required int vas, required int recovery, required String painArea, required String notes, required double bill, required double paid, required double discount, required String therapist, String paymentMethod = 'cash'}) async {
    final prev = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM treatment_sessions WHERE patient_id=?', [patient['id']])) ?? 0;
    final due = (bill - discount - paid).clamp(0, 999999).toDouble();
    final row = <String,Object?>{
      'id':newId(),'patient_id':patient['id'],'patient_code':patient['patient_code'],'patient_name':patient['name'],'phone':patient['phone'],'diagnosis':patient['diagnosis'],'protocol_code':protocolCode,
      'session_no': prev+1,'session_date':todayKey(),'session_time':nowTimeLabel(),'vas_pain':vas,'recovery_percent':recovery,'pain_area':painArea,'clinical_notes':notes.trim(),
      'bill_amount':bill,'paid_amount':paid,'due_amount':due,'discount_amount':discount,'payment_status': due<=0 ? 'paid' : (paid>0?'partial':'unpaid'),'payment_method':paymentMethod,'completed':1,'therapist':therapist,'created_at':nowIso(),
    };
    await db.insert('treatment_sessions', row);
    if (paid > 0 || discount > 0) {
      await db.insert('payments', {'id':newId(),'session_id':row['id'],'patient_id':patient['id'],'amount':paid,'discount':discount,'method':paymentMethod,'collected_by':therapist,'created_at':nowIso(),'note':'Initial session payment'});
    }
    await db.rawUpdate("UPDATE visits_queue SET status='done' WHERE patient_id=? AND visit_date=? AND status!='done'", [patient['id'], todayKey()]);
    return row;
  }

  Future<void> collectDue({required String sessionId, required double amount, double discount=0, String collectedBy='system', String method='cash', String note=''}) async {
    final rows = await db.query('treatment_sessions', where:'id=?', whereArgs:[sessionId], limit:1);
    if (rows.isEmpty) return;
    final srow=rows.first;
    final bill=(srow['bill_amount'] as num).toDouble();
    final prevPaid=(srow['paid_amount'] as num).toDouble();
    final prevDiscount=(srow['discount_amount'] as num).toDouble();
    final newDiscount = (prevDiscount + discount).clamp(0, 999999).toDouble();
    final newPaid = (prevPaid + amount).clamp(0, 999999).toDouble();
    final due = (bill - newDiscount - newPaid).clamp(0, 999999).toDouble();
    await db.transaction((txn) async {
      await txn.update('treatment_sessions', {'paid_amount':newPaid,'discount_amount':newDiscount,'due_amount':due,'payment_status': due<=0?'paid':(newPaid>0?'partial':'unpaid'),'payment_method':method}, where:'id=?', whereArgs:[sessionId]);
      await txn.insert('payments', {'id':newId(),'session_id':sessionId,'patient_id':(srow['patient_id']??'').toString(),'amount':amount,'discount':discount,'method':method,'collected_by':collectedBy,'created_at':nowIso(),'note':note});
    });
  }

  Future<List<Map<String,Object?>>> paymentsForSession(String sessionId) => db.query('payments', where:'session_id=?', whereArgs:[sessionId], orderBy:'created_at DESC');
  Future<List<Map<String,Object?>>> listDocuments({required String patientId}) => db.query('patient_documents', where:'patient_id=?', whereArgs:[patientId], orderBy:'created_at DESC');
  Future<Map<String,Object?>> addDocument({required String patientId, String sessionId='', required String kind, required String title, required String filePath, String note=''}) async {
    final row = {'id':newId(),'patient_id':patientId,'session_id':sessionId,'kind':kind,'title':title,'file_path':filePath,'note':note,'created_at':nowIso()};
    await db.insert('patient_documents', row);
    return row;
  }
  Future<void> deleteDocument(String id) => db.delete('patient_documents', where:'id=?', whereArgs:[id]);
  Future<Map<String,dynamic>> financeReport({String? fromDate, String? toDate}) async {
    String where=''; final args=<Object?>[];
    if (fromDate!=null && fromDate.isNotEmpty){ where += '${where.isEmpty ? '' : ' AND '}session_date >= ?'; args.add(fromDate); }
    if (toDate!=null && toDate.isNotEmpty){ where += '${where.isEmpty ? '' : ' AND '}session_date <= ?'; args.add(toDate); }
    final sessions = await db.query('treatment_sessions', where: where.isEmpty?null:where, whereArgs: args.isEmpty?null:args, orderBy:'session_date DESC');
    final expenses = await db.query('expenses', orderBy:'expense_date DESC');
    double income=0, due=0, discount=0; final byMethod=<String,double>{};
    for(final s in sessions){ income += (s['paid_amount'] as num?)?.toDouble() ?? 0; due += (s['due_amount'] as num?)?.toDouble() ?? 0; discount += (s['discount_amount'] as num?)?.toDouble() ?? 0; final m=((s['payment_method']??'cash').toString()); byMethod[m]=(byMethod[m]??0)+((s['paid_amount'] as num?)?.toDouble() ?? 0); }
    final expenseTotal = expenses.fold<double>(0,(a,r)=>a+((r['amount'] as num?)?.toDouble() ?? 0));
    return {'income':income,'expense':expenseTotal,'net':income-expenseTotal,'due':due,'discount':discount,'byMethod':byMethod,'sessionCount':sessions.length};
  }

  // Expenses
  Future<List<Map<String,Object?>>> todayExpenses() => db.query('expenses', where:'expense_date=?', whereArgs:[todayKey()], orderBy:'created_at DESC');
  Future<List<Map<String,Object?>>> allExpenses() => db.query('expenses', orderBy:'created_at DESC');
  Future<void> addExpense({required String title, required String category, required double amount, required String notes}) async {
    await db.insert('expenses', {'id':newId(),'title':title.trim(),'category':category.trim(),'amount':amount,'expense_date':todayKey(),'created_at':nowIso(),'notes':notes.trim()});
  }

  // Audit / exports
  Future<List<Map<String,Object?>>> listAuditLogs({int limit = 200}) => db.query('audit_logs', orderBy: 'at DESC', limit: limit);

  Future<Map<String, dynamic>> exportResearch({required bool anonymized, String? fromDate, String? toDate}) async {
    String where = '';
    final args = <Object?>[];
    if (fromDate != null && fromDate.isNotEmpty) { where += '${where.isEmpty ? '' : ' AND '}session_date >= ?'; args.add(fromDate); }
    if (toDate != null && toDate.isNotEmpty) { where += '${where.isEmpty ? '' : ' AND '}session_date <= ?'; args.add(toDate); }
    final sessions = await db.query('treatment_sessions', where: where.isEmpty ? null : where, whereArgs: args.isEmpty ? null : args, orderBy: 'session_date DESC, created_at DESC');
    final patients = await db.query('patients', orderBy: 'created_at DESC');
    final mapSession = sessions.map((r) {
      final m = Map<String, Object?>.from(r);
      if (anonymized) {
        m.remove('patient_name');
        m.remove('phone');
        m['patient_code'] = m['patient_code']; // keep code for longitudinal tracking
      }
      return m;
    }).toList();
    final mapPatients = patients.map((r) {
      final m = Map<String, Object?>.from(r);
      if (anonymized) {
        m.remove('name');
        m.remove('phone');
        m.remove('address');
      }
      return m;
    }).toList();
    return {
      'app': 'alshefa_stark',
      'exported_at': nowIso(),
      'mode': anonymized ? 'anonymized' : 'full',
      'from': fromDate,
      'to': toDate,
      'patients': mapPatients,
      'sessions': mapSession,
      'expenses': await db.query('expenses', orderBy:'expense_date DESC'),
    };
  }

  // Summary
  Future<Map<String,dynamic>> dashboardSummary() async {
    final today = todayKey();
    final now = DateTime.now();
    final monthPrefix = '${now.year.toString().padLeft(4,'0')}-${now.month.toString().padLeft(2,'0')}-%';
    final cash = (await db.rawQuery("SELECT COALESCE(SUM(paid_amount),0) s FROM treatment_sessions WHERE session_date=?",[today])).first['s'] as num? ?? 0;
    final monthCash = (await db.rawQuery("SELECT COALESCE(SUM(paid_amount),0) s FROM treatment_sessions WHERE session_date LIKE ?",[monthPrefix])).first['s'] as num? ?? 0;
    final expense = (await db.rawQuery("SELECT COALESCE(SUM(amount),0) s FROM expenses WHERE expense_date=?",[today])).first['s'] as num? ?? 0;
    final due = (await db.rawQuery("SELECT COALESCE(SUM(due_amount),0) s FROM treatment_sessions")).first['s'] as num? ?? 0;
    final todayCount = Sqflite.firstIntValue(await db.rawQuery("SELECT COUNT(*) FROM treatment_sessions WHERE session_date=? AND completed=1",[today])) ?? 0;
    final queueCount = Sqflite.firstIntValue(await db.rawQuery("SELECT COUNT(*) FROM visits_queue WHERE visit_date=?",[today])) ?? 0;
    final waiting = Sqflite.firstIntValue(await db.rawQuery("SELECT COUNT(*) FROM visits_queue WHERE visit_date=? AND status='waiting'",[today])) ?? 0;
    final unpaid = Sqflite.firstIntValue(await db.rawQuery("SELECT COUNT(*) FROM treatment_sessions WHERE completed=1 AND due_amount>0")) ?? 0;
    return {'cash':cash.toDouble(),'monthCash':monthCash.toDouble(),'expense':expense.toDouble(),'net':(cash-expense).toDouble(),'due':due.toDouble(),'todayCount':todayCount,'queueCount':queueCount,'waiting':waiting,'unpaid':unpaid};
  }

  Future<List<Map<String,Object?>>> followUpCandidates() async {
    // absent for more than 3 days: last session > 3 days ago and no session today/future
    return db.rawQuery('''
      SELECT p.*, MAX(s.session_date) as last_session
      FROM patients p
      LEFT JOIN treatment_sessions s ON s.patient_id=p.id
      GROUP BY p.id
      HAVING last_session IS NOT NULL AND date(last_session) < date('now','-3 day')
      ORDER BY last_session ASC
    ''');
  }

  Future<Map<int,int>> rushHourBuckets() async {
    // 8:00 AM to 9:00 PM hourly counts from visits_queue for today
    final rows = await db.rawQuery("SELECT visit_time, created_at FROM visits_queue WHERE visit_date=?", [todayKey()]);
    final map = <int,int>{ for (var h=8; h<=21; h++) h:0 };
    for (final r in rows) {
      final t=(r['visit_time']??'').toString();
      final m = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$').firstMatch(t);
      if (m==null) continue;
      var hour=int.parse(m.group(1)!); final ampm=m.group(3)!;
      if (ampm=='PM' && hour!=12) hour+=12; if (ampm=='AM' && hour==12) hour=0;
      if (map.containsKey(hour)) map[hour]=map[hour]!+1;
    }
    return map;
  }

  // cash lock
  Future<Map<String,Object?>?> getCashLock(String date) async { final r=await db.query('cash_locks', where:'lock_date=?', whereArgs:[date], limit:1); return r.isEmpty?null:r.first; }
  Future<void> lockCash({required double cash, required double expense, required double net, required String note, String? date}) async {
    final d = (date==null || date.isEmpty) ? todayKey() : date;
    await db.insert('cash_locks', {'id':newId(),'lock_date':d,'total_cash':cash,'total_expense':expense,'net_profit':net,'locked_at':nowIso(),'note':note}, conflictAlgorithm: ConflictAlgorithm.replace);
  }
  Future<List<Map<String,Object?>>> cashLocks() => db.query('cash_locks', orderBy:'lock_date DESC');

  Future<Map<String,dynamic>> summaryForDate(String date) async {
    final cash = (await db.rawQuery("SELECT COALESCE(SUM(paid_amount),0) s FROM treatment_sessions WHERE session_date=?",[date])).first['s'] as num? ?? 0;
    final expense = (await db.rawQuery("SELECT COALESCE(SUM(amount),0) s FROM expenses WHERE expense_date=?",[date])).first['s'] as num? ?? 0;
    return {'date':date,'cash':cash.toDouble(),'expense':expense.toDouble(),'net':(cash-expense).toDouble()};
  }

  Future<int> autoLockPreviousDays() async {
    final today = todayKey();
    final rows = await db.rawQuery("SELECT DISTINCT d as day FROM (SELECT session_date as d FROM treatment_sessions UNION SELECT expense_date as d FROM expenses) WHERE d IS NOT NULL AND d < ? ORDER BY d ASC", [today]);
    var count = 0;
    for (final r in rows) {
      final day = (r['day'] ?? '').toString();
      if (day.isEmpty) continue;
      final existing = await getCashLock(day);
      if (existing != null) continue;
      final s = await summaryForDate(day);
      await lockCash(cash: (s['cash'] as num).toDouble(), expense: (s['expense'] as num).toDouble(), net: (s['net'] as num).toDouble(), note: 'Auto lock (midnight catch-up)', date: day);
      count++;
    }
    return count;
  }

  Future<int> clearOperationalData() async {
    var n = 0;
    await db.transaction((txn) async {
      // Keep users/auth schema intact; clear clinic operational data only.
      for (final t in ['patient_documents','patient_discharge','audit_logs','payments','appointments','custom_protocols','cash_locks','expenses','treatment_sessions','visits_queue','patients']) {
        n += await txn.delete(t);
      }
      await txn.delete('app_settings');
    });
    return n;
  }

  // Backup / restore (AES-256-GCM with PBKDF2 from "aspcenter")
  Future<String> exportEncryptedBackup({String password='aspcenter'}) async {
    final payload = await exportPlain();
    final plain = utf8.encode(jsonEncode(payload));
    final salt = _randBytes(16);
    final iv = _randBytes(12);
    final key = _deriveKey(password, salt);
    final cipher = GCMBlockCipher(AESEngine());
    cipher.init(true, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));
    final enc = cipher.process(Uint8List.fromList(plain));
    final out = {'format':'alshefa-aes256gcm-v1','salt':base64Encode(salt),'iv':base64Encode(iv),'data':base64Encode(enc)};
    return const JsonEncoder.withIndent('  ').convert(out);
  }

  Future<int> restoreEncryptedBackup(String raw, {String password='aspcenter'}) async {
    final map = jsonDecode(raw) as Map<String,dynamic>;
    if (map['format'] != 'alshefa-aes256gcm-v1') throw Exception('Unsupported backup format');
    final salt = base64Decode(map['salt'] as String);
    final iv = base64Decode(map['iv'] as String);
    final data = base64Decode(map['data'] as String);
    final key = _deriveKey(password, Uint8List.fromList(salt));
    final cipher = GCMBlockCipher(AESEngine());
    cipher.init(false, AEADParameters(KeyParameter(key), 128, Uint8List.fromList(iv), Uint8List(0)));
    final dec = cipher.process(Uint8List.fromList(data));
    final payload = jsonDecode(utf8.decode(dec)) as Map<String,dynamic>;
    return restorePlain(payload);
  }

  Uint8List _deriveKey(String password, Uint8List salt) {
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64));
    derivator.init(Pbkdf2Parameters(salt, 10000, 32));
    return derivator.process(Uint8List.fromList(utf8.encode(password)));
  }

  Future<Map<String,dynamic>> exportPlain() async {
    final tables = ['patients','visits_queue','treatment_sessions','expenses','cash_locks','custom_protocols','appointments','payments','audit_logs','users','auth_sessions','patient_discharge','patient_documents','app_settings','migration_backups'];
    final out=<String,dynamic>{'app':'alshefa_stark','exported_at':nowIso(), 'version':3};
    for (final t in tables) {
      try { out[t]=await db.query(t); } catch (_) { out[t]=[]; }
    }
    return out;
  }
  Future<int> restorePlain(Map<String,dynamic> payload) async {
    final tables = ['patient_discharge','audit_logs','payments','appointments','custom_protocols','cash_locks','expenses','treatment_sessions','visits_queue','patients','auth_sessions','users'];
    int count=0;
    await db.transaction((txn) async {
      for (final t in tables) { try { await txn.delete(t); } catch (_) {} }
      Future<void> ins(String t) async {
        final rows = payload[t]; if (rows is! List) return;
        for (final r in rows) { if (r is Map) { try { await txn.insert(t, Map<String,Object?>.from(r), conflictAlgorithm: ConflictAlgorithm.replace); count++; } catch (_) {} } }
      }
      for (final t in ['users','auth_sessions','patients','visits_queue','treatment_sessions','expenses','cash_locks','custom_protocols','appointments','payments','audit_logs','patient_discharge','patient_documents','app_settings']) { await ins(t); }
    });
    return count;
  }

  // custom protocols
  Future<List<Map<String,Object?>>> listCustomProtocols() => db.query('custom_protocols', orderBy:'created_at DESC');
  Future<void> saveCustomProtocol(Map<String,Object?> row) => db.insert('custom_protocols', row, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteCustomProtocol(String code) => db.delete('custom_protocols', where: 'code=?', whereArgs: [code]);
}
