import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'signature_verifier.dart';

const _configUrl =
    'https://raw.githubusercontent.com/raoris/ramun/main/config/app_config.json';
const _signatureUrl =
    'https://raw.githubusercontent.com/raoris/ramun/main/config/app_config.sig';
const _bundledAsset = 'assets/app_config.json';
const _payloadKey = 'alshefa.stark.config.payload';
const _etagKey = 'alshefa.stark.config.etag';

const _webUiUrl =
    'https://raw.githubusercontent.com/raoris/ramun/main/config/web_app.json';
const _webUiSigUrl =
    'https://raw.githubusercontent.com/raoris/ramun/main/config/web_app.sig';
const _webUiPayloadKey = 'alshefa.webui.payload.v1';
const _webUiEtagKey = 'alshefa.webui.etag.v1';

class StarkConfigService {
  StarkConfigService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  Future<Map<String, dynamic>> load({bool forceRefresh = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final cachedPayload = prefs.getString(_payloadKey);
    Map<String, dynamic>? cached;
    if (cachedPayload != null) {
      final parsed = _tryParse(cachedPayload);
      if (_isValid(parsed)) {
        cached = parsed;
      } else {
        await prefs.remove(_payloadKey);
        await prefs.remove(_etagKey);
      }
    }

    try {
      final headers = <String, String>{};
      if (!forceRefresh) {
        final etag = prefs.getString(_etagKey);
        if (etag != null) headers['If-None-Match'] = etag;
      }
      final response = await _client
          .get(Uri.parse(_configUrl), headers: headers)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 304 && cached != null) return cached;
      if (response.statusCode != 200) {
        throw Exception('Config request failed: ${response.statusCode}');
      }
      final sig = await _client
          .get(Uri.parse(_signatureUrl))
          .timeout(const Duration(seconds: 15));
      if (sig.statusCode != 200) {
        throw Exception('Signature request failed: ${sig.statusCode}');
      }
      if (!verifyRsaSha256(response.body, sig.body)) {
        throw Exception('Config signature verification failed');
      }
      final parsed = _tryParse(response.body);
      if (!_isValid(parsed)) {
        throw Exception('Config validation failed');
      }
      await prefs.setString(_payloadKey, response.body);
      final etag = response.headers['etag'];
      if (etag != null) await prefs.setString(_etagKey, etag);
      return parsed!;
    } catch (_) {
      if (cached != null) return cached;
      return _bundled();
    }
  }

  Future<Map<String, dynamic>> _bundled() async {
    final raw = await rootBundle.loadString(_bundledAsset);
    return _tryParse(raw) ?? <String, dynamic>{};
  }

  Map<String, dynamic>? _tryParse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  bool _isValid(Map<String, dynamic>? cfg) {
    if (cfg == null) return false;
    if ((cfg['appName'] ?? '').toString().trim().isEmpty) return false;
    final roles = cfg['roles'];
    if (roles is! List || roles.isEmpty) return false;
    // must look like Stark config, not old screen-driven schema
    if (cfg.containsKey('screens') || cfg.containsKey('navigation')) return false;
    return true;
  }

}

class WebUiBundleService {
  WebUiBundleService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  Future<Map<String, String>?> load({bool forceRefresh = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final cachedPayload = prefs.getString(_webUiPayloadKey);
    Map<String, String>? cached;
    if (cachedPayload != null) {
      final parsed = _parseFiles(cachedPayload);
      if (parsed != null) cached = parsed;
      else {
        await prefs.remove(_webUiPayloadKey);
        await prefs.remove(_webUiEtagKey);
      }
    }
    try {
      final headers = <String, String>{};
      if (!forceRefresh) {
        final etag = prefs.getString(_webUiEtagKey);
        if (etag != null) headers['If-None-Match'] = etag;
      }
      final response = await _client
          .get(Uri.parse(_webUiUrl), headers: headers)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 304 && cached != null) return cached;
      if (response.statusCode != 200) {
        throw Exception('UI bundle request failed: ${response.statusCode}');
      }
      final sig = await _client
          .get(Uri.parse(_webUiSigUrl))
          .timeout(const Duration(seconds: 20));
      if (sig.statusCode != 200) {
        throw Exception('UI bundle signature request failed: ${sig.statusCode}');
      }
      if (!verifyRsaSha256(response.body, sig.body)) {
        throw Exception('UI bundle signature verification failed');
      }
      final parsed = _parseFiles(response.body);
      if (parsed == null) throw Exception('UI bundle validation failed');
      await prefs.setString(_webUiPayloadKey, response.body);
      final etag = response.headers['etag'];
      if (etag != null) await prefs.setString(_webUiEtagKey, etag);
      return parsed;
    } catch (_) {
      return cached;
    }
  }

  Map<String, String>? _parseFiles(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final files = decoded['files'];
      if (files is! Map) return null;
      final out = <String, String>{};
      for (final entry in files.entries) {
        final key = entry.key.toString();
        final val = entry.value;
        if (val is! String) continue;
        if (key.contains('..') || key.startsWith('/')) continue;
        out[key] = val;
      }
      if (!out.containsKey('index.html')) return null;
      return out;
    } catch (_) {
      return null;
    }
  }
}

