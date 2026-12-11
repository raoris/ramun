import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:pointycastle/asn1/asn1_parser.dart';
import 'package:pointycastle/asn1/primitives/asn1_bit_string.dart';
import 'package:pointycastle/asn1/primitives/asn1_integer.dart';
import 'package:pointycastle/asn1/primitives/asn1_sequence.dart';
import 'package:pointycastle/export.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _configUrl =
    'https://raw.githubusercontent.com/raoris/ramun/main/config/app_config.json';
const _signatureUrl =
    'https://raw.githubusercontent.com/raoris/ramun/main/config/app_config.sig';
const _bundledAsset = 'assets/app_config.json';
const _payloadKey = 'alshefa.stark.config.payload';
const _etagKey = 'alshefa.stark.config.etag';

const _publicKeyPem = '''
-----BEGIN PUBLIC KEY-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA7YSgJtCM10wGraoZOgId
YorPxjoSItEzWL5I1P4+qIKmh+0ceJqilxEPMzBxIiC+Zg+piX7VJRvgytMkYs2O
0mUJdTFXG/AtDJk2HeY4q/YXlmdEuSMH4HYgsJG2zaCeFLXxJ6dWqlx79V9H6qF5
K8dgUUVsQs4Rqyb2ujjGz5oaMfoXzBTGbJ56K97G1K6NrFzuaK58PzxNA2Za/OO6
rSQXr7TmQGSibE+XMIoaSq/PX16jjTe9Pg7gnvTaZILLQEJNm8I4U/pVdkyNKg2z
YA2dMZUp4ba4nSPMDFZ6YU7gdpXoKQPdoZH8m5OfwllDXSjEVWHX17cIvufeBdiF
SQIDAQAB
-----END PUBLIC KEY-----
''';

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
      if (!_verify(response.body, sig.body)) {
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

  bool _verify(String payload, String signatureBase64) {
    try {
      final key = _parsePublicKey(_publicKeyPem);
      final signature = RSASignature(Uint8List.fromList(base64.decode(signatureBase64.trim())));
      final verifier = RSASigner(SHA256Digest(), '0609608648016503040201');
      verifier.init(false, PublicKeyParameter<RSAPublicKey>(key));
      return verifier.verifySignature(Uint8List.fromList(utf8.encode(payload)), signature);
    } catch (_) {
      return false;
    }
  }

  RSAPublicKey _parsePublicKey(String pem) {
    final encoded = pem
        .replaceAll('-----BEGIN PUBLIC KEY-----', '')
        .replaceAll('-----BEGIN RSA PUBLIC KEY-----', '')
        .replaceAll('-----END PUBLIC KEY-----', '')
        .replaceAll('-----END RSA PUBLIC KEY-----', '')
        .replaceAll(RegExp(r'\s'), '');
    final topLevel = ASN1Parser(Uint8List.fromList(base64.decode(encoded))).nextObject() as ASN1Sequence;
    final keySequence = pem.contains('RSA PUBLIC KEY')
        ? topLevel
        : ASN1Parser(Uint8List.fromList((topLevel.elements![1] as ASN1BitString).stringValues!)).nextObject() as ASN1Sequence;
    final modulus = keySequence.elements![0] as ASN1Integer;
    final exponent = keySequence.elements![1] as ASN1Integer;
    return RSAPublicKey(modulus.integer!, exponent.integer!);
  }
}
