import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'signature_verifier.dart';

const _bundleUrl =
    'https://raw.githubusercontent.com/raoris/ramun/main/config/ui.json';
const _signatureUrl =
    'https://raw.githubusercontent.com/raoris/ramun/main/config/ui.sig';
const _payloadKey = 'alshefa.ui.payload.v2';
const _etagKey = 'alshefa.ui.etag.v2';

/// Downloads a signed JSON UI bundle (theme, roles, navigation, screens) so
/// layout changes reach installed apps without shipping a new APK.
class UiOtaService {
  UiOtaService({http.Client? client, this.timeout = const Duration(seconds: 8)})
      : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  Future<Map<String, dynamic>?> load({bool forceRefresh = false}) async {
    final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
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
      final response =
          await _client.get(Uri.parse(_bundleUrl), headers: headers).timeout(timeout);
      if (response.statusCode == 304 && cached != null) return cached;
      if (response.statusCode != 200) {
        throw Exception('UI bundle request failed: ${response.statusCode}');
      }
      final sig =
          await _client.get(Uri.parse(_signatureUrl)).timeout(timeout);
      if (sig.statusCode != 200) {
        throw Exception('UI signature request failed: ${sig.statusCode}');
      }
      if (!verifyRsaSha256(response.body, sig.body)) {
        throw Exception('UI bundle signature verification failed');
      }
      final parsed = _tryParse(response.body);
      if (!_isValid(parsed)) {
        throw Exception('UI bundle validation failed');
      }
      await prefs.setString(_payloadKey, response.body);
      final etag = response.headers['etag'];
      if (etag != null) await prefs.setString(_etagKey, etag);
      return parsed;
    } catch (_) {
      return cached;
    }
  }

  Map<String, dynamic>? _tryParse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  bool _isValid(Map<String, dynamic>? bundle) {
    if (bundle == null) return false;
    final schema = bundle['schemaVersion'] ?? bundle['version'];
    if (schema is num && schema > 1) return false;
    final screens = bundle['screens'];
    if (screens is! Map || screens.isEmpty) return false;
    for (final screen in screens.values) {
      if (screen is! Map) return false;
      final body = screen['body'];
      if (body is! List) return false;
      final components = screen['components'];
      if (components != null && components is! Map) return false;
    }
    return true;
  }
}
