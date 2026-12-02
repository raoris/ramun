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

import 'config.dart';
import 'config_validator.dart';

const _configUrl =
    'https://raw.githubusercontent.com/raoris/ramun/main/config/app_config.json';
const _signatureUrl =
    'https://raw.githubusercontent.com/raoris/ramun/main/config/app_config.sig';
const _bundledConfig = 'assets/default_config.json';
const _payloadKey = 'alsefa.config.payload';
const _etagKey = 'alsefa.config.etag';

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

RSAPublicKey _parsePublicKey(String pem) {
  final encoded = pem
      .replaceAll('-----BEGIN PUBLIC KEY-----', '')
      .replaceAll('-----BEGIN RSA PUBLIC KEY-----', '')
      .replaceAll('-----END PUBLIC KEY-----', '')
      .replaceAll('-----END RSA PUBLIC KEY-----', '')
      .replaceAll(RegExp(r'\s'), '');
  final topLevel = ASN1Parser(Uint8List.fromList(base64.decode(encoded)))
      .nextObject() as ASN1Sequence;
  final keySequence = pem.contains('RSA PUBLIC KEY')
      ? topLevel
      : ASN1Parser(
              Uint8List.fromList((topLevel.elements![1] as ASN1BitString).stringValues!),
            )
          .nextObject() as ASN1Sequence;
  final modulus = keySequence.elements![0] as ASN1Integer;
  final exponent = keySequence.elements![1] as ASN1Integer;
  return RSAPublicKey(modulus.integer!, exponent.integer!);
}

bool verifyConfigSignature(String payload, String signatureBase64) {
  try {
    final key = _parsePublicKey(_publicKeyPem);
    final signature = RSASignature(
      Uint8List.fromList(base64.decode(signatureBase64.trim())),
    );
    final verifier = RSASigner(SHA256Digest(), '0609608648016503040201');
    verifier.init(false, PublicKeyParameter<RSAPublicKey>(key));
    return verifier.verifySignature(
      Uint8List.fromList(utf8.encode(payload)),
      signature,
    );
  } catch (_) {
    return false;
  }
}

class ConfigService {
  ConfigService(
    this._preferences, {
    http.Client? client,
    Uri? configUri,
    Uri? signatureUri,
  })  : _client = client ?? http.Client(),
        _configUri = configUri ?? Uri.parse(_configUrl),
        _signatureUri = signatureUri ?? Uri.parse(_signatureUrl);

  final SharedPreferences _preferences;
  final http.Client _client;
  final Uri _configUri;
  final Uri _signatureUri;

  Future<RemoteConfig> load({bool forceRefresh = false}) async {
    RemoteConfig? cached;
    final cachedPayload = _preferences.getString(_payloadKey);
    if (cachedPayload != null) {
      try {
        // Never trust a cached payload that fails validation: drop it and
        // fall back to a fresh fetch or the bundled configuration.
        if (ConfigValidator.validatePayload(cachedPayload).isValid) {
          cached = RemoteConfig.fromPayload(cachedPayload);
        } else {
          await _preferences.remove(_payloadKey);
          await _preferences.remove(_etagKey);
        }
      } catch (_) {
        cached = null;
      }
    }

    try {
      final headers = <String, String>{};
      if (!forceRefresh) {
        final etag = _preferences.getString(_etagKey);
        if (etag != null) headers['If-None-Match'] = etag;
      }
      final response = await _client
          .get(_configUri, headers: headers)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 304 && cached != null) return cached;
      if (response.statusCode != 200) {
        throw Exception('Config request failed: ${response.statusCode}');
      }

      final signatureResponse = await _client
          .get(_signatureUri)
          .timeout(const Duration(seconds: 15));
      if (signatureResponse.statusCode != 200) {
        throw Exception('Signature request failed: ${signatureResponse.statusCode}');
      }
      if (!verifyConfigSignature(response.body, signatureResponse.body)) {
        throw Exception('Config signature verification failed');
      }

      // Staged activation: an invalid payload must never replace the
      // last-known-good configuration.
      final validation = ConfigValidator.validatePayload(response.body);
      if (!validation.isValid) {
        throw Exception('Config validation failed: ${validation.summary}');
      }

      final parsed = RemoteConfig.fromPayload(response.body);
      if (parsed.schemaVersion < 1 || parsed.schemaVersion > 2) {
        throw Exception('Unsupported config schema: ${parsed.schemaVersion}');
      }

      await _preferences.setString(_payloadKey, response.body);
      final etag = response.headers['etag'];
      if (etag != null) await _preferences.setString(_etagKey, etag);
      return parsed;
    } catch (_) {
      if (cached != null) return cached;
      return bundled();
    }
  }

  Future<RemoteConfig> bundled() async {
    final payload = await rootBundle.loadString(_bundledConfig);
    return RemoteConfig.fromPayload(payload);
  }

  void dispose() => _client.close();
}
