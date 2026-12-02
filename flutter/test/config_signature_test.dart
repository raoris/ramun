import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alsefa/src/configservice.dart';

void main() {
  group('ECDSA/RSA configuration signature', () {
    final payload = File('../config/app_config.json').readAsStringSync();
    final signature = File('../config/app_config.sig').readAsStringSync();

    test('valid signature verifies', () {
      expect(verifyConfigSignature(payload, signature), isTrue);
    });

    test('tampered payload is rejected', () {
      final tampered = payload.replaceFirst('"ALSEFA"', '"HACKED"');
      expect(tampered, isNot(equals(payload)));
      expect(verifyConfigSignature(tampered, signature), isFalse);
    });

    test('tampered signature is rejected', () {
      final tamperedSignature = signature.replaceFirst(
        signature.substring(0, 8),
        'AAAAAAAA',
      );
      expect(verifyConfigSignature(payload, tamperedSignature), isFalse);
    });

    test('garbage inputs are rejected without throwing', () {
      expect(verifyConfigSignature('not json', 'not sig'), isFalse);
      expect(verifyConfigSignature('', ''), isFalse);
    });
  });
}
