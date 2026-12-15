import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../hardware_system.dart';
import '../src/config_service.dart';
import '../src/core_db.dart';
import '../src/update_service.dart';

class ApiRequest {
  ApiRequest({required this.id, required this.api, required this.action, required this.payload, required this.token});
  final String id;
  final String api;
  final String action;
  final String token;
  final Map<String, dynamic> payload;

  factory ApiRequest.fromJson(dynamic raw) {
    final map = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    return ApiRequest(
      id: (map['id'] ?? '').toString(),
      api: (map['api'] ?? '').toString(),
      action: (map['action'] ?? map['method'] ?? '').toString(),
      token: (map['token'] ?? '').toString(),
      payload: map['payload'] is Map ? Map<String, dynamic>.from(map['payload'] as Map) : <String, dynamic>{},
    );
  }
}

class ApiEngine {
  ApiEngine({
    required this.hardware,
    required this.onNavigate,
    required this.onBack,
    required this.onExit,
    required this.onEvent,
  });

  final HardwareSystem hardware;
  final Future<dynamic> Function(String route, Map<String, dynamic> args) onNavigate;
  final Future<dynamic> Function() onBack;
  final Future<dynamic> Function() onExit;
  final void Function(String name, Map<String, dynamic> data) onEvent;

  static const allowedApis = {'data', 'device', 'navigation', 'system', 'storage', 'event'};
  final _updates = UpdateService.instance;
  final _config = StarkConfigService();

  Future<Map<String, dynamic>> handle(String rawMessage) async {
    String? id;
    try {
      final decoded = jsonDecode(rawMessage);
      final req = ApiRequest.fromJson(decoded);
      id = req.id;
      if (req.id.isEmpty) throw const ApiException('bad_request', 'Missing request id');
      if (!allowedApis.contains(req.api)) throw ApiException('forbidden_api', 'API not allowed: ${req.api}');
      final result = await _dispatch(req);
      return {'id': req.id, 'ok': true, 'result': _sanitize(result)};
    } on ApiException catch (e) {
      return {'id': id ?? '', 'ok': false, 'error': {'code': e.code, 'message': e.message, 'details': _sanitize(e.details)}};
    } catch (e) {
      return {'id': id ?? '', 'ok': false, 'error': {'code': 'internal_error', 'message': e.toString()}};
    }
  }

  Future<dynamic> _dispatch(ApiRequest req) async {
    switch (req.api) {
      case 'data':
        return _data(req);
      case 'device':
        return _device(req.action, req.payload);
      case 'navigation':
        return _navigation(req.action, req.payload);
      case 'system':
        return _system(req.action, req.payload);
      case 'storage':
        return _storage(req.action, req.payload);
      case 'event':
        return _event(req.action, req.payload);
      default:
        throw ApiException('forbidden_api', 'API not allowed: ${req.api}');
    }
  }

  Future<String> _roleFor(ApiRequest req, {bool required = true}) async {
    final session = await CoreDb.instance.sessionByToken(req.token);
    if (session != null) return (session['role'] ?? '').toString();
    if (!required) return 'guest';
    throw const ApiException('unauthorized', 'Login required');
  }

  void _require(CoreDb db, String role, String permission) {
    if (role == 'guest') throw const ApiException('unauthorized', 'Login required');
    if (!db.roleCan(role, permission)) throw const ApiException('forbidden', 'Permission denied');
  }

  Future<dynamic> _data(ApiRequest req) async {
    final action = req.action;
    final p = req.payload;
    final db = CoreDb.instance;
    switch (action) {
      case 'auth.login':
        final role = (p['role'] ?? '').toString();
        final pin = (p['pin'] ?? '').toString();
        return db.login(role: role, pin: pin);
      case 'auth.logout':
        await db.logout(req.token);
        return {'ok': true};
      case 'auth.me':
        final role = await _roleFor(req, required: false);
        return {'role': role, 'authenticated': role != 'guest'};
      case 'config.get':
        final force = p['forceRefresh'] == true;
        final config = await _config.load(forceRefresh: force);
        return config;
      case 'protocols.list':
        final raw = await rootBundle.loadString('assets/protocols.json');
        final decoded = jsonDecode(raw);
        final builtIn = decoded is List ? decoded : <dynamic>[];
        final custom = await db.listCustomProtocols();
        return {'builtin': builtIn, 'custom': custom};
      case 'protocols.save': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        final row = {
          'code': (p['code'] ?? '').toString().trim(),
          'name_en': (p['name_en'] ?? '').toString().trim(),
          'name_bn': (p['name_bn'] ?? '').toString().trim(),
          'region': (p['region'] ?? '').toString().trim(),
          'steps_json': jsonEncode(p['steps'] is List ? p['steps'] : const []),
          'indications_json': jsonEncode(p['indications'] is List ? p['indications'] : const []),
          'contra_json': jsonEncode(p['contraindications'] is List ? p['contraindications'] : const []),
          'advice_json': jsonEncode(p['home_advice'] is List ? p['home_advice'] : const []),
          'tags_json': jsonEncode(p['tags'] is List ? p['tags'] : const []),
          'created_at': CoreDb.instance.nowIso(),
          'updated_at': CoreDb.instance.nowIso(),
        };
        if ((row['code'] as String).isEmpty || (row['name_en'] as String).isEmpty) {
          throw const ApiException('bad_request', 'code and name_en are required');
        }
        await db.saveCustomProtocol(row);
        await db.audit(role: role, action: 'protocol.save', entity: 'custom_protocols', entityId: row['code'].toString());
        return {'ok': true};
      }
      case 'protocols.delete': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        final code = (p['code'] ?? '').toString();
        await db.deleteCustomProtocol(code);
        await db.audit(role: role, action: 'protocol.delete', entity: 'custom_protocols', entityId: code);
        return {'ok': true};
      }
      case 'dashboard.summary': {
        final role = await _roleFor(req);
        _require(db, role, 'dashboard.basic');
        final summary = await db.dashboardSummary();
        if (role == 'therapist') {
          return {'todayCount': summary['todayCount'], 'queueCount': summary['queueCount'], 'waiting': summary['waiting']};
        }
        if (role == 'receptionist') {
          return {'cash': summary['cash'], 'due': summary['due'], 'queueCount': summary['queueCount'], 'todayCount': summary['todayCount'], 'waiting': summary['waiting'], 'unpaid': summary['unpaid']};
        }
        return summary;
      }
      case 'patients.list': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.read' : 'dashboard.basic');
        return db.listPatients(q: (p['q'] ?? '').toString());
      }
      case 'patients.get': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.read' : 'dashboard.basic');
        return db.getPatient((p['id'] ?? '').toString());
      }
      case 'patients.nextCode': {
        final role = await _roleFor(req);
        _require(db, role, 'patients.write');
        return {'code': await db.nextPatientCode()};
      }
      case 'patients.create': {
        final role = await _roleFor(req);
        _require(db, role, 'patients.write');
        final row = await db.createPatient(
          name: (p['name'] ?? '').toString(),
          age: (p['age'] as num?)?.toInt() ?? 0,
          gender: (p['gender'] ?? 'Male').toString(),
          phone: (p['phone'] ?? '').toString(),
          address: (p['address'] ?? '').toString(),
          diagnosis: (p['diagnosis'] ?? '').toString(),
          protocolCode: (p['protocolCode'] ?? '').toString(),
          notes: (p['notes'] ?? '').toString(),
        );
        await db.audit(role: role, action: 'patient.create', entity: 'patients', entityId: (row['id'] ?? '').toString(), details: {'patient_code': row['patient_code']});
        return row;
      }
      case 'queue.today': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'queue.read' : 'dashboard.basic');
        return db.todayQueue();
      }
      case 'queue.add': {
        final role = await _roleFor(req);
        _require(db, role, 'queue.write');
        final patientId = (p['patientId'] ?? '').toString();
        final patient = await db.getPatient(patientId);
        if (patient == null) throw const ApiException('not_found', 'Patient not found');
        await db.addToQueue(patient);
        await db.audit(role: role, action: 'queue.add', entity: 'visits_queue', entityId: patientId);
        return {'ok': true};
      }
      case 'queue.updateStatus': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.write' : 'queue.write');
        await db.updateQueueStatus((p['id'] ?? '').toString(), (p['status'] ?? 'waiting').toString());
        await db.audit(role: role, action: 'queue.status', entity: 'visits_queue', entityId: (p['id'] ?? '').toString(), details: {'status': p['status']});
        return {'ok': true};
      }
      case 'sessions.forPatient': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.read' : 'dashboard.basic');
        final rows = await db.sessionsForPatient((p['patientId'] ?? '').toString());
        return role == 'therapist' ? _redactMoneyRows(rows) : rows;
      }
      case 'sessions.today': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.read' : 'dashboard.basic');
        final rows = await db.todaySessions();
        return role == 'therapist' ? _redactMoneyRows(rows) : rows;
      }
      case 'sessions.all': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.read' : 'dashboard.basic');
        final rows = await db.allSessions();
        return role == 'therapist' ? _redactMoneyRows(rows) : rows;
      }
      case 'sessions.due': {
        final role = await _roleFor(req);
        _require(db, role, 'billing.view_due');
        return db.dueSessions();
      }
      case 'sessions.unpaidCompleted': {
        final role = await _roleFor(req);
        _require(db, role, 'billing.view_due');
        return db.unpaidCompletedSessions();
      }
      case 'sessions.complete': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.write' : 'dashboard.basic');
        final patient = await db.getPatient((p['patientId'] ?? '').toString());
        if (patient == null) throw const ApiException('not_found', 'Patient not found');
        final row = await db.completeSession(
          patient: patient,
          protocolCode: (p['protocolCode'] ?? '').toString(),
          vas: (p['vas'] as num?)?.toInt() ?? 0,
          recovery: (p['recovery'] as num?)?.toInt() ?? 0,
          painArea: (p['painArea'] ?? '').toString(),
          notes: (p['notes'] ?? '').toString(),
          bill: (p['bill'] as num?)?.toDouble() ?? 0,
          paid: (p['paid'] as num?)?.toDouble() ?? 0,
          discount: (p['discount'] as num?)?.toDouble() ?? 0,
          therapist: role,
          paymentMethod: (p['paymentMethod'] ?? 'cash').toString(),
        );
        await db.audit(role: role, action: 'session.complete', entity: 'treatment_sessions', entityId: (row['id'] ?? '').toString(), details: {'patient_id': patient['id']});
        return role == 'therapist' ? _redactMoneyRow(row) : row;
      }
      case 'sessions.collectDue': {
        final role = await _roleFor(req);
        _require(db, role, 'billing.collect');
        await db.collectDue(
          sessionId: (p['sessionId'] ?? p['id'] ?? '').toString(),
          amount: (p['amount'] as num?)?.toDouble() ?? 0,
          discount: (p['discount'] as num?)?.toDouble() ?? 0,
          collectedBy: role,
          method: (p['method'] ?? p['paymentMethod'] ?? 'cash').toString(),
          note: (p['note'] ?? '').toString(),
        );
        await db.audit(role: role, action: 'payment.collect', entity: 'treatment_sessions', entityId: (p['sessionId'] ?? p['id'] ?? '').toString(), details: {'amount': p['amount'], 'discount': p['discount'], 'method': p['method'] ?? p['paymentMethod']});
        return {'ok': true};
      }
      case 'payments.forSession': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.read' : 'billing.view_due');
        final rows = await db.paymentsForSession((p['sessionId'] ?? '').toString());
        return role == 'therapist' ? _redactMoneyRows(rows) : rows;
      }
      case 'documents.list': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.read' : 'dashboard.basic');
        return db.listDocuments(patientId: (p['patientId'] ?? '').toString());
      }
      case 'documents.add': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.write' : 'patients.write');
        final row = await db.addDocument(patientId: (p['patientId'] ?? '').toString(), sessionId: (p['sessionId'] ?? '').toString(), kind: (p['kind'] ?? 'document').toString(), title: (p['title'] ?? '').toString(), filePath: (p['filePath'] ?? '').toString(), note: (p['note'] ?? '').toString());
        await db.audit(role: role, action: 'document.add', entity: 'patient_documents', entityId: (row['id'] ?? '').toString(), details: {'patientId': p['patientId']});
        return row;
      }
      case 'documents.delete': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.write' : 'patients.write');
        await db.deleteDocument((p['id'] ?? '').toString());
        await db.audit(role: role, action: 'document.delete', entity: 'patient_documents', entityId: (p['id'] ?? '').toString());
        return {'ok': true};
      }
      case 'finance.report': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        return db.financeReport(fromDate: (p['fromDate'] ?? '').toString(), toDate: (p['toDate'] ?? '').toString());
      }
      case 'db.migrationBackups': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        return db.db.query('migration_backups', orderBy: 'created_at DESC', limit: 20);
      }
      case 'expenses.today': {
        final role = await _roleFor(req);
        _require(db, role, 'dashboard.basic');
        if (role == 'therapist') throw const ApiException('forbidden', 'Permission denied');
        return db.todayExpenses();
      }
      case 'expenses.all': {
        final role = await _roleFor(req);
        _require(db, role, 'dashboard.basic');
        if (role == 'therapist') throw const ApiException('forbidden', 'Permission denied');
        return db.allExpenses();
      }
      case 'expenses.add': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        await db.addExpense(
          title: (p['title'] ?? '').toString(),
          category: (p['category'] ?? 'General').toString(),
          amount: (p['amount'] as num?)?.toDouble() ?? 0,
          notes: (p['notes'] ?? '').toString(),
        );
        await db.audit(role: role, action: 'expense.add', entity: 'expenses', entityId: '', details: {'title': p['title'], 'amount': p['amount']});
        return {'ok': true};
      }
      case 'cashLock.get': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        return db.getCashLock((p['date'] ?? CoreDb.instance.todayKey()).toString());
      }
      case 'cashLock.list': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        return db.cashLocks();
      }
      case 'cashLock.lock': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        final date = (p['date'] ?? CoreDb.instance.todayKey()).toString();
        await db.lockCash(
          cash: (p['cash'] as num?)?.toDouble() ?? 0,
          expense: (p['expense'] as num?)?.toDouble() ?? 0,
          net: (p['net'] as num?)?.toDouble() ?? 0,
          note: (p['note'] ?? '').toString(),
          date: date,
        );
        await db.audit(role: role, action: 'cashlock.lock', entity: 'cash_locks', entityId: date);
        return {'ok': true};
      }
      case 'cashLock.autoLockPrevious': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        final count = await db.autoLockPreviousDays();
        if (count > 0) await db.audit(role: role, action: 'cashlock.autolock', entity: 'cash_locks', entityId: CoreDb.instance.todayKey(), details: {'count': count});
        return {'locked': count};
      }
      case 'followUps.list': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.read' : 'dashboard.basic');
        return db.followUpCandidates();
      }
      case 'appointments.list': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.read' : 'dashboard.basic');
        return db.listAppointments(date: (p['date'] ?? '').toString());
      }
      case 'appointments.create': {
        final role = await _roleFor(req);
        _require(db, role, 'appointments.write');
        final row = await db.createAppointment(patientId: (p['patientId'] ?? '').toString(), date: (p['date'] ?? '').toString(), time: (p['time'] ?? '').toString(), reason: (p['reason'] ?? '').toString());
        await db.audit(role: role, action: 'appointment.create', entity: 'appointments', entityId: (row['id'] ?? '').toString(), details: {'patientId': p['patientId']});
        return row;
      }
      case 'appointments.updateStatus': {
        final role = await _roleFor(req);
        _require(db, role, 'appointments.write');
        await db.updateAppointmentStatus((p['id'] ?? '').toString(), (p['status'] ?? 'scheduled').toString());
        await db.audit(role: role, action: 'appointment.status', entity: 'appointments', entityId: (p['id'] ?? '').toString(), details: {'status': p['status']});
        return {'ok': true};
      }
      case 'patients.discharge': {
        final role = await _roleFor(req);
        if (role != 'admin' && role != 'receptionist') throw const ApiException('forbidden', 'Permission denied');
        await db.dischargePatient(patientId: (p['patientId'] ?? '').toString(), reason: (p['reason'] ?? '').toString(), byRole: role);
        await db.audit(role: role, action: 'patient.discharge', entity: 'patients', entityId: (p['patientId'] ?? '').toString(), details: {'reason': p['reason']});
        return {'ok': true};
      }
      case 'patients.discharge.get': {
        final role = await _roleFor(req);
        _require(db, role, role == 'therapist' ? 'clinical.read' : 'dashboard.basic');
        return db.getDischarge((p['patientId'] ?? '').toString());
      }
      case 'audit.list': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        return db.listAuditLogs(limit: (p['limit'] as num?)?.toInt() ?? 200);
      }
      case 'research.export': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        final anonymized = p['anonymized'] == true;
        if (!anonymized && p['confirm'] != true) {
          throw const ApiException('confirmation_required', 'Explicit confirmation required for identifiable export');
        }
        final payload = await db.exportResearch(anonymized: anonymized, fromDate: (p['fromDate'] ?? '').toString(), toDate: (p['toDate'] ?? '').toString());
        final format = (p['format'] ?? 'json').toString().toLowerCase();
        await db.audit(role: role, action: anonymized ? 'research.export_anonymized' : 'research.export_full', entity: 'research', entityId: '', details: {'format': format, 'from': p['fromDate'], 'to': p['toDate']});
        if (format == 'csv') {
          return {'format': 'csv', 'text': _toCsv(payload), 'payload': payload};
        }
        return {'format': 'json', 'text': const JsonEncoder.withIndent('  ').convert(payload), 'payload': payload};
      }
      case 'rushBuckets.get': {
        final role = await _roleFor(req);
        _require(db, role, 'dashboard.basic');
        final buckets = await db.rushHourBuckets();
        return [for (var hour = 8; hour <= 21; hour++) <String, Object?>{'hour': hour, 'count': buckets[hour] ?? 0}];
      }
      case 'backup.export': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        final text = await db.exportEncryptedBackup(password: (p['password'] ?? 'aspcenter').toString());
        await db.audit(role: role, action: 'backup.export', entity: 'backup', entityId: '');
        return {'text': text};
      }
      case 'backup.exportPlain': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        await db.audit(role: role, action: 'backup.export_plain', entity: 'backup', entityId: '');
        return db.exportPlain();
      }
      case 'backup.restoreEncrypted': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        final count = await db.restoreEncryptedBackup((p['text'] ?? '').toString(), password: (p['password'] ?? 'aspcenter').toString());
        await db.audit(role: role, action: 'backup.restore', entity: 'backup', entityId: '', details: {'restored': count});
        return {'restored': count};
      }
      case 'backup.restorePlain': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        final payload = p['payload'] is Map ? Map<String, dynamic>.from(p['payload'] as Map) : <String, dynamic>{};
        final count = await db.restorePlain(payload);
        await db.audit(role: role, action: 'backup.restore_plain', entity: 'backup', entityId: '', details: {'restored': count});
        return {'restored': count};
      }
      case 'db.clearAll': {
        final role = await _roleFor(req);
        if (role != 'admin') throw const ApiException('forbidden', 'Permission denied');
        if (p['confirm'] != true) throw const ApiException('confirmation_required', 'Confirmation required');
        final n = await db.clearOperationalData();
        await db.audit(role: role, action: 'db.clear_all', entity: 'db', entityId: '', details: {'deleted': n});
        return {'ok': true, 'deleted': n};
      }
      default:
        throw ApiException('unknown_action', 'Unknown data action: $action');
    }
  }

  Future<dynamic> _device(String action, Map<String, dynamic> p) async {
    switch (action) {
      case 'info':
        final info = await PackageInfo.fromPlatform();
        return {
          'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
          'isAndroid': !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
          'version': info.version,
          'buildNumber': info.buildNumber,
          'packageName': info.packageName,
        };
      case 'haptic':
        return hardware.haptic((p['kind'] ?? 'light').toString());
      case 'shareText':
        return hardware.shareText((p['subject'] ?? 'ALSEFA').toString(), (p['text'] ?? '').toString());
      case 'canAuthenticate':
        return hardware.canAuthenticate();
      case 'permissions.status':
        return {'location': 'unsupported', 'storage': 'granted'};
      case 'permissions.request':
        return {'requested': (p['permissions'] ?? []).toString(), 'status': 'unsupported'};
      default:
        throw ApiException('unknown_action', 'Unknown device action: $action');
    }
  }

  Future<dynamic> _navigation(String action, Map<String, dynamic> p) async {
    switch (action) {
      case 'go':
        return onNavigate((p['route'] ?? 'dashboard').toString(), Map<String, dynamic>.from(p['args'] is Map ? p['args'] as Map : const {}));
      case 'back':
        return onBack();
      case 'home':
        return onNavigate('dashboard', const {});
      case 'exit':
        return onExit();
      case 'openExternal':
        final url = (p['url'] ?? '').toString();
        final uri = Uri.tryParse(url);
        if (uri == null) throw const ApiException('bad_request', 'Invalid URL');
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        return {'ok': ok};
      default:
        throw ApiException('unknown_action', 'Unknown navigation action: $action');
    }
  }

  Future<dynamic> _system(String action, Map<String, dynamic> p) async {
    switch (action) {
      case 'info':
        final info = await PackageInfo.fromPlatform();
        return {'app': 'ALSEFA', 'version': info.version, 'buildNumber': info.buildNumber, 'platform': kIsWeb ? 'web' : defaultTargetPlatform.name};
      case 'hardware.navigation':
        return hardware.manageSystemNavigation();
      case 'update.check':
        final info = await _updates.checkForUpdate();
        if (info == null) return {'available': false, 'supported': false};
        return {'available': info.available, 'latestTag': info.latestTag, 'latestCode': info.latestCode, 'currentCode': info.currentCode, 'releaseUrl': info.releaseUrl, 'error': info.error, 'supported': true};
      case 'update.install':
        final status = await _updates.downloadAndInstall();
        return {'status': status};
      case 'ota.refreshConfig':
        final config = await _config.load(forceRefresh: true);
        return config;
      case 'ota.refreshUi': {
        final ui = WebUiBundleService();
        final bundle = await ui.load(forceRefresh: true);
        return {'ok': bundle != null, 'files': bundle?.keys.toList() ?? const []};
      }
      case 'openAppSettings':
        return {'ok': false, 'message': 'Not supported'};
      default:
        throw ApiException('unknown_action', 'Unknown system action: $action');
    }
  }

  Future<dynamic> _storage(String action, Map<String, dynamic> p) async {
    switch (action) {
      case 'prefs.get':
        final prefs = await SharedPreferences.getInstance();
        return {'value': prefs.get((p['key'] ?? '').toString())};
      case 'prefs.set':
        final prefs = await SharedPreferences.getInstance();
        final key = (p['key'] ?? '').toString();
        final value = p['value'];
        if (value is bool) await prefs.setBool(key, value);
        else if (value is int) await prefs.setInt(key, value);
        else if (value is double) await prefs.setDouble(key, value);
        else if (value is List) await prefs.setStringList(key, value.map((e) => e.toString()).toList());
        else await prefs.setString(key, value?.toString() ?? '');
        return {'ok': true};
      case 'prefs.remove':
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove((p['key'] ?? '').toString());
        return {'ok': true};
      case 'pickFile':
        final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json', 'txt', 'alsefa'], withData: true);
        if (result == null || result.files.isEmpty) return {'cancelled': true};
        final file = result.files.single;
        final text = file.bytes == null ? null : utf8.decode(file.bytes!, allowMalformed: true);
        return {'cancelled': false, 'name': file.name, 'text': text};
      case 'saveText':
        final name = (p['name'] ?? 'alsefa-export.txt').toString();
        final text = (p['text'] ?? '').toString();
        final bytes = Uint8List.fromList(utf8.encode(text));
        final path = await FilePicker.platform.saveFile(dialogTitle: 'Save file', fileName: name, bytes: bytes);
        return {'ok': path != null, 'path': path, 'name': name, 'bytes': bytes.length};
      case 'saveTextDialog':
        final name = (p['name'] ?? 'alsefa-export.txt').toString();
        final text = (p['text'] ?? '').toString();
        final bytes = Uint8List.fromList(utf8.encode(text));
        final path = await FilePicker.platform.saveFile(dialogTitle: 'Save file', fileName: name, bytes: bytes);
        return {'ok': path != null, 'path': path};
      case 'readAsset':
        final path = (p['path'] ?? '').toString();
        if (!path.startsWith('assets/web/')) throw const ApiException('forbidden_path', 'Asset path not allowed');
        return {'text': await rootBundle.loadString(path)};
      default:
        throw ApiException('unknown_action', 'Unknown storage action: $action');
    }
  }

  Future<dynamic> _event(String action, Map<String, dynamic> p) async {
    switch (action) {
      case 'emit':
        final name = (p['name'] ?? '').toString();
        final data = p['data'] is Map ? Map<String, dynamic>.from(p['data'] as Map) : <String, dynamic>{'value': p['data']};
        onEvent(name, data);
        return {'ok': true};
      case 'ping':
        return {'pong': true, 'ts': DateTime.now().toIso8601String()};
      default:
        throw ApiException('unknown_action', 'Unknown event action: $action');
    }
  }



  String _toCsv(Map<String, dynamic> payload) {
    final sessions = (payload['sessions'] is List) ? (payload['sessions'] as List) : const [];
    if (sessions.isEmpty) return 'no_data\n';
    final keys = <String>{};
    for (final row in sessions.whereType<Map>()) { keys.addAll(row.keys.map((e)=>e.toString())); }
    final cols = keys.toList()..sort();
    String esc(Object? v){ final s=(v??'').toString().replaceAll('"','""'); return '"$s"'; }
    final buf = StringBuffer();
    buf.writeln(cols.join(','));
    for (final row in sessions.whereType<Map>()) {
      buf.writeln(cols.map((c)=>esc(row[c])).join(','));
    }
    return buf.toString();
  }
  List<Map<String, Object?>> _redactMoneyRows(List<Map<String, Object?>> rows) => rows.map(_redactMoneyRow).toList();
  Map<String, Object?> _redactMoneyRow(Map<String, Object?> row) {
    final copy = Map<String, Object?>.from(row);
    for (final k in ['bill_amount','paid_amount','due_amount','discount_amount','payment_status','amount','total_cash','total_expense','net_profit','net','cash','due','expense']) {
      copy.remove(k);
    }
    return copy;
  }
  dynamic _sanitize(dynamic value) {
    if (value == null || value is num || value is bool || value is String) return value;
    if (value is DateTime) return value.toIso8601String();
    if (value is Uint8List) return base64Encode(value);
    if (value is Map) {
      return {for (final e in value.entries) e.key.toString(): _sanitize(e.value)};
    }
    if (value is Iterable) return value.map(_sanitize).toList();
    return value.toString();
  }
}

class ApiException implements Exception {
  const ApiException(this.code, this.message, [this.details]);
  final String code;
  final String message;
  final dynamic details;
}
