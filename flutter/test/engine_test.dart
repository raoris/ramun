import 'package:alsefa/engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EngineExpression', () {
    final context = <String, dynamic>{
      'summary': {'unpaid': 2, 'cash': 1500.0, 'waiting': 0},
      'row': {'due': 300.0, 'patient_code': 'AL-102'},
      'currency': '৳',
    };

    test('paths, arithmetic and comparisons', () {
      expect(EngineExpression.evaluate('summary.unpaid > 0', context), true);
      expect(EngineExpression.evaluate('row.due * 2', context), 600.0);
      expect(EngineExpression.evaluate('summary.waiting > 0 || summary.unpaid > 0', context), true);
      expect(EngineExpression.evaluate('!(summary.unpaid > 0)', context), false);
    });

    test('interpolation and coalesce', () {
      expect(EngineExpression.resolve('\${summary.cash}', context), 1500.0);
      expect(EngineExpression.resolve('Due \${row.due}', context), 'Due 300');
      expect(EngineExpression.resolve('\${currency}\${row.due}', context), '৳300');
      expect(EngineExpression.evaluate('missing ?? 5', context), 5);
    });

    test('null-safe path resolution', () {
      expect(EngineExpression.evaluate('missing.deep.value', context), null);
      expect(EngineExpression.resolve('\${missing.deep.value}', context), null);
      expect(EngineExpression.stringify(EngineExpression.resolve('\${missing.deep.value}', context)), '');
    });
  });

  group('JSON models', () {
    test('role permissions', () {
      final role = EngineRole.fromJson({'id': 'admin', 'label': 'ADMIN', 'pin': '1234', 'allow': ['*']});
      expect(role.can('anything'), true);
      final therapist = EngineRole.fromJson({'id': 'therapist', 'label': 'THERAPIST', 'pin': '3333', 'allow': ['dashboard'], 'hide': ['money']});
      expect(therapist.can('dashboard'), true);
      expect(therapist.can('ledgers'), false);
      expect(therapist.hides('money'), true);
    });

    test('navigation visibility', () {
      final nav = NavItem.fromJson({'id': 'research', 'label': 'Research', 'route': 'research', 'icon': 'science', 'order': 40, 'roles': ['admin']});
      expect(nav.visibleFor('admin'), true);
      expect(nav.visibleFor('therapist'), false);
    });

    test('screen spec parses nodes and actions', () {
      final spec = ScreenSpec.fromJson({
        'id': 'dues',
        'title': 'OUTSTANDING DUES',
        'body': [
          {'type': 'title', 'text': 'OUTSTANDING'},
          {
            'type': 'list',
            'source': 'db:dueSessions',
            'item': {'type': 'button', 'label': 'PAY', 'action': {'type': 'method', 'name': 'quickPay'}},
          },
        ],
      });
      expect(spec.id, 'dues');
      expect(spec.body.length, 2);
      expect(spec.body[1].type, 'list');
    });
  });
}
