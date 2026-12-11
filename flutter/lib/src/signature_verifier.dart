import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/asn1/asn1_parser.dart';
import 'package:pointycastle/asn1/primitives/asn1_bit_string.dart';
import 'package:pointycastle/asn1/primitives/asn1_integer.dart';
import 'package:pointycastle/asn1/primitives/asn1_sequence.dart';
import 'package:pointycastle/export.dart';

const configPublicKeyPem = '''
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

bool verifyRsaSha256(String payload, String signatureBase64) {
  try {
    final key = parseRsaPublicKey(configPublicKeyPem);
    final signature =
        RSASignature(Uint8List.fromList(base64.decode(signatureBase64.trim())));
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

RSAPublicKey parseRsaPublicKey(String pem) {
  final encoded = pem
      .replaceAll('-----BEGIN PUBLIC KEY-----', '')
      .replaceAll('-----BEGIN RSA PUBLIC KEY-----', '')
      .replaceAll('-----END PUBLIC KEY-----', '')
      .replaceAll('-----END RSA PUBLIC KEY-----', '')
      .replaceAll(RegExp(r'\s'), '');
  final topLevel =
      ASN1Parser(Uint8List.fromList(base64.decode(encoded))).nextObject()
          as ASN1Sequence;
  final keySequence = pem.contains('RSA PUBLIC KEY')
      ? topLevel
      : ASN1Parser(Uint8List.fromList(
              (topLevel.elements![1] as ASN1BitString).stringValues!))
          .nextObject() as ASN1Sequence;
  final modulus = keySequence.elements![0] as ASN1Integer;
  final exponent = keySequence.elements![1] as ASN1Integer;
  return RSAPublicKey(modulus.integer!, exponent.integer!);
}
