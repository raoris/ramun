import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alsefa/src/config_validator.dart';

String _repoConfig() =>
    File('../config/app_config.json').readAsStringSync();

String _repoBundled() =>
    File('assets/default_config.json').readAsStringSync();

Map<String, dynamic> _decoded([String? payload]) {
  return jsonDecode(payload ?? _repoConfig()) as Map<String, dynamic>;
}

void main() {
  group('ConfigValidator — real payloads', () {
    test('repository config/app_config.json is valid', () {
      final result = ConfigValidator.validatePayload(_repoConfig());
      expect(result.errors, isEmpty,
          reason: 'errors: ${result.errors.join(' | ')}');
      expect(result.isValid, isTrue);
    });

    test('bundled assets/default_config.json is valid', () {
      final result = ConfigValidator.validatePayload(_repoBundled());
      expect(result.errors, isEmpty,
          reason: 'errors: ${result.errors.join(' | ')}');
      expect(result.isValid, isTrue);
    });
  });

  group('ConfigValidator — rejection cases', () {
    test('rejects malformed JSON', () {
      final result = ConfigValidator.validatePayload('{ not json');
      expect(result.isValid, isFalse);
      expect(result.errors.first, contains('invalid JSON'));
    });

    test('rejects non-object root', () {
      final result = ConfigValidator.validatePayload('[1,2,3]');
      expect(result.isValid, isFalse);
    });

    test('rejects unsupported schemaVersion', () {
      final json = _decoded();
      json['schemaVersion'] = 99;
      final result = ConfigValidator.validate(json);
      expect(result.isValid, isFalse);
      expect(result.errors.join(' '), contains('schemaVersion'));
    });

    test('rejects missing minimumAppVersion', () {
      final json = _decoded();
      json['minimumAppVersion'] = 'abc';
      final result = ConfigValidator.validate(json);
      expect(result.isValid, isFalse);
      expect(result.errors.join(' '), contains('minimumAppVersion'));
    });

    test('rejects unknown component type', () {
      final json = _decoded();
      final screens = json['screens'] as List<dynamic>;
      (screens.first as Map<String, dynamic>)['components'] = <dynamic>[
        <String, dynamic>{'type': 'holo_deck', 'text': 'hi'},
      ];
      final result = ConfigValidator.validate(json);
      expect(result.isValid, isFalse);
      expect(result.errors.join(' '), contains('holo_deck'));
    });

    test('rejects component without type', () {
      final json = _decoded();
      final screens = json['screens'] as List<dynamic>;
      (screens.first as Map<String, dynamic>)['components'] = <dynamic>[
        <String, dynamic>{'text': 'no type'},
      ];
      final result = ConfigValidator.validate(json);
      expect(result.isValid, isFalse);
      expect(result.errors.join(' '), contains('missing type'));
    });

    test('rejects duplicate screen ids', () {
      final json = _decoded();
      final screens = json['screens'] as List<dynamic>;
      screens.add(Map<String, dynamic>.from(screens.first as Map));
      final result = ConfigValidator.validate(json);
      expect(result.isValid, isFalse);
      expect(result.errors.join(' '), contains('duplicate screen id'));
    });

    test('rejects dangling action reference', () {
      final json = _decoded();
      final banner = json['banner'] as Map<String, dynamic>;
      banner['action'] = 'does_not_exist';
      final result = ConfigValidator.validate(json);
      expect(result.isValid, isFalse);
      expect(result.errors.join(' '), contains('does_not_exist'));
    });

    test('rejects alias targeting unknown screen', () {
      final json = _decoded();
      final nav = json['navigation'] as Map<String, dynamic>;
      final aliases = nav['aliases'] as Map<String, dynamic>;
      aliases['oops'] = 'ghost_screen';
      final result = ConfigValidator.validate(json);
      expect(result.isValid, isFalse);
      expect(result.errors.join(' '), contains('ghost_screen'));
    });

    test('rejects navigation action with unknown type', () {
      final json = _decoded();
      final nav = json['navigation'] as Map<String, dynamic>;
      final actions = nav['actions'] as Map<String, dynamic>;
      actions['weird'] = <String, dynamic>{'type': 'launch_missiles'};
      final result = ConfigValidator.validate(json);
      expect(result.isValid, isFalse);
      expect(result.errors.join(' '), contains('launch_missiles'));
    });

    test('rejects go action without target', () {
      final json = _decoded();
      final nav = json['navigation'] as Map<String, dynamic>;
      final actions = nav['actions'] as Map<String, dynamic>;
      actions['broken_go'] = <String, dynamic>{'type': 'go'};
      final result = ConfigValidator.validate(json);
      expect(result.isValid, isFalse);
      expect(result.errors.join(' '), contains('broken_go'));
    });

    test('rejects module depending on unknown module', () {
      final json = _decoded();
      json['modules'] = <dynamic>[
        <String, dynamic>{
          'id': 'alpha',
          'dependsOn': <String>['missing_module'],
        },
      ];
      final result = ConfigValidator.validate(json);
      expect(result.isValid, isFalse);
      expect(result.errors.join(' '), contains('missing_module'));
    });

    test('rejects module minSchema above config schema', () {
      final json = _decoded();
      json['modules'] = <dynamic>[
        <String, dynamic>{'id': 'future_mod', 'minSchema': 42},
      ];
      final result = ConfigValidator.validate(json);
      expect(result.isValid, isFalse);
      expect(result.errors.join(' '), contains('minSchema'));
    });

    test('accepts a valid module definition', () {
      final json = _decoded();
      json['modules'] = <dynamic>[
        <String, dynamic>{
          'id': 'schedule',
          'name': 'Schedule',
          'screens': <String>['schedule', 'appointments'],
          'dependsOn': <String>[],
          'minSchema': 1,
        },
      ];
      final result = ConfigValidator.validate(json);
      expect(result.errors, isEmpty,
          reason: 'errors: ${result.errors.join(' | ')}');
      expect(result.isValid, isTrue);
    });

    test('grid item referencing unknown module is a warning, not an error', () {
      final json = _decoded();
      final grid = json['grid'] as Map<String, dynamic>;
      final items = grid['items'] as List<dynamic>;
      (items.first as Map<String, dynamic>)['module'] = 'nope';
      final result = ConfigValidator.validate(json);
      expect(result.isValid, isTrue);
      expect(result.warnings.join(' '), contains('nope'));
    });
  });
}
