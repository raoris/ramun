import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:alsefa/src/core_db.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('core security/data safety', () {
    test('RBAC matrix', () async {
      final db = CoreDb.instance;
      await db.init();
      expect(db.roleCan('admin', 'anything'), true);
      expect(db.roleCan('receptionist', 'patients.write'), true);
      expect(db.roleCan('receptionist', 'billing.collect'), true);
      expect(db.roleCan('receptionist', 'clinical.write'), false);
      expect(db.roleCan('therapist', 'clinical.read'), true);
      expect(db.roleCan('therapist', 'clinical.write'), true);
      expect(db.roleCan('therapist', 'billing.collect'), false);
      expect(db.roleCan('therapist', 'billing.view_due'), false);
    });

    test('login/logout/session + clearAll preserves auth users', () async {
      final db = CoreDb.instance;
      await db.init();
      final bad = await (() async { try { await db.login(role: 'admin', pin: '0000'); return 'ok'; } catch (_) { return 'err'; } })();
      expect(bad, 'err');

      final session = await db.login(role: 'admin', pin: '1234');
      final token = (session['token'] ?? '').toString();
      expect(token.isNotEmpty, true);
      expect(await db.sessionByToken(token), isNotNull);

      final p = await db.createPatient(name: 'CI Test ${DateTime.now().microsecondsSinceEpoch}', age: 20, gender: 'Female', phone: '0171${DateTime.now().millisecondsSinceEpoch % 10000000}', address: 'X', diagnosis: 'Pain', protocolCode: 'P1', notes: '');
      expect((p['id'] ?? '').toString().isNotEmpty, true);
      final n = await db.clearOperationalData();
      expect(n >= 1, true);
      expect(await db.listPatients(), isEmpty);

      final login2 = await db.login(role: 'admin', pin: '1234');
      expect(login2['role'], 'admin');
      await db.logout((login2['token'] ?? '').toString());
      expect(await db.sessionByToken((login2['token'] ?? '').toString()), isNull);
      await db.logout(token);
      expect(await db.sessionByToken(token), isNull);
    });

    test('migration backup table exists and export includes it', () async {
      final db = CoreDb.instance;
      await db.init();
      final tables = await db.db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='migration_backups'");
      expect(tables.isNotEmpty, true);
      final backup = await db.exportPlain();
      expect(backup.containsKey('migration_backups'), true);
      expect(backup.containsKey('patient_documents'), true);
    });
  });
}
