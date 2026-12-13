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
import '../src/ui_ota_service.dart';
import '../src/update_service.dart';

class ApiRequest {
  ApiRequest({required this.id, required this.api, required this.action, required this.payload});
  final String id;
  final String api;
  final String action;
  final Map<String, dynamic> payload;

  factory ApiRequest.fromJson(dynamic raw) {
    final map = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    return ApiRequest(
      id: (map['id'] ?? '').toString(),
      api: (map['api'] ?? '').toString(),
      action: (map['action'] ?? '').toString(),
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
        return _data(req.action, req.payload);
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

  Future<dynamic> _data(String action, Map<String, dynamic> p) async {
    final db = CoreDb.instance;
    switch (action) {
      case 'config.get':
        final force = p['forceRefresh'] == true;
        final config = await _config.load(forceRefresh: force);
        return config;
      case 'protocols.list':
        final raw = await rootBundle.loadString('assets/protocols.json');
        final decoded = jsonDecode(raw);
        return decoded is List ? decoded : <dynamic>[];
      case 'dashboard.summary':
        return db.dashboardSummary();
      case 'patients.list':
        return db.listPatients(q: (p['q'] ?? '').toString());
      case 'patients.get':
        return db.getPatient((p['id'] ?? '').toString());
      case 'patients.nextCode':
        return {'code': await db.nextPatientCode()};
      case 'patients.create':
        return db.createPatient(
          name: (p['name'] ?? '').toString(),
          age: (p['age'] as num?)?.toInt() ?? 0,
          gender: (p['gender'] ?? 'Male').toString(),
          phone: (p['phone'] ?? '').toString(),
          address: (p['address'] ?? '').toString(),
          diagnosis: (p['diagnosis'] ?? '').toString(),
          protocolCode: (p['protocolCode'] ?? '').toString(),
          notes: (p['notes'] ?? '').toString(),
        );
      case 'queue.today':
        return db.todayQueue();
      case 'queue.add':
        final patientId = (p['patientId'] ?? '').toString();
        final patient = await db.getPatient(patientId);
        if (patient == null) throw const ApiException('not_found', 'Patient not found');
        await db.addToQueue(patient);
        return {'ok': true};
      case 'queue.updateStatus':
        await db.updateQueueStatus((p['id'] ?? '').toString(), (p['status'] ?? 'waiting').toString());
        return {'ok': true};
      case 'sessions.forPatient':
        return db.sessionsForPatient((p['patientId'] ?? '').toString());
      case 'sessions.today':
        return db.todaySessions();
      case 'sessions.all':
        return db.allSessions();
      case 'sessions.due':
        return db.dueSessions();
      case 'sessions.unpaidCompleted':
        return db.unpaidCompletedSessions();
      case 'sessions.complete':
        final patient = await db.getPatient((p['patientId'] ?? '').toString());
        if (patient == null) throw const ApiException('not_found', 'Patient not found');
        return db.completeSession(
          patient: patient,
          protocolCode: (p['protocolCode'] ?? '').toString(),
          vas: (p['vas'] as num?)?.toInt() ?? 0,
          recovery: (p['recovery'] as num?)?.toInt() ?? 0,
          painArea: (p['painArea'] ?? '').toString(),
          notes: (p['notes'] ?? '').toString(),
          bill: (p['bill'] as num?)?.toDouble() ?? 0,
          paid: (p['paid'] as num?)?.toDouble() ?? 0,
          discount: (p['discount'] as num?)?.toDouble() ?? 0,
          therapist: (p['therapist'] ?? '').toString(),
        );
      case 'sessions.collectDue':
        await db.collectDue(
          sessionId: (p['sessionId'] ?? p['id'] ?? '').toString(),
          amount: (p['amount'] as num?)?.toDouble() ?? 0,
          discount: (p['discount'] as num?)?.toDouble() ?? 0,
        );
        return {'ok': true};
      case 'expenses.today':
        return db.todayExpenses();
      case 'expenses.all':
        return db.allExpenses();
      case 'expenses.add':
        await db.addExpense(
          title: (p['title'] ?? '').toString(),
          category: (p['category'] ?? 'General').toString(),
          amount: (p['amount'] as num?)?.toDouble() ?? 0,
          notes: (p['notes'] ?? '').toString(),
        );
        return {'ok': true};
      case 'cashLock.get':
        return db.getCashLock((p['date'] ?? CoreDb.todayKey()).toString());
      case 'cashLock.list':
        return db.cashLocks();
      case 'cashLock.lock':
        await db.lockCash(
          cash: (p['cash'] as num?)?.toDouble() ?? 0,
          expense: (p['expense'] as num?)?.toDouble() ?? 0,
          net: (p['net'] as num?)?.toDouble() ?? 0,
          note: (p['note'] ?? '').toString(),
        );
        return {'ok': true};
      case 'followUps.list':
        return db.followUpCandidates();
      case 'rushBuckets.get':
        final buckets = await db.rushHourBuckets();
        return [for (var hour = 10; hour <= 20; hour++) <String, Object?>{'hour': hour, 'count': buckets[hour] ?? 0}];
      case 'backup.export':
        return {'text': await db.exportEncryptedBackup(password: (p['password'] ?? 'aspcenter').toString())};
      case 'backup.exportPlain':
        return db.exportPlain();
      case 'backup.restoreEncrypted':
        final count = await db.restoreEncryptedBackup((p['text'] ?? '').toString(), password: (p['password'] ?? 'aspcenter').toString());
        return {'restored': count};
      case 'backup.restorePlain':
        final payload = p['payload'] is Map ? Map<String, dynamic>.from(p['payload'] as Map) : <String, dynamic>{};
        final count = await db.restorePlain(payload);
        return {'restored': count};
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
      case 'cameraCutout':
        return hardware.getCameraLocation();
      case 'permissions.status':
        return {'camera': 'unsupported', 'location': 'unsupported', 'storage': 'granted'};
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
