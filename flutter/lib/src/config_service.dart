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
