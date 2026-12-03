import 'models.dart';
import 'repository.dart';

/// Generic entity access for the JSON engine. Written once — which
/// entities appear in lists, and how they are filtered, is driven by
/// config from then on.
class RecordStore {
  RecordStore(this._repo);

  final AlsefaRepository _repo;

  /// Entities the engine can list out of the box.
  static const Set<String> entities = <String>{
    'patients',
    'documents',
    'visits',
    'treatments',
    'sessions',
    'ledger',
  };

  /// Returns rows for [entity]. `query` filters client-side (the
  /// repository applies it server-side for `patients`). `patientId`
  /// scopes patient-owned entities; `documents`/`treatments`/`sessions`
  /// return an empty list without it.
  Future<List<Map<String, dynamic>>> list(
    String entity, {
    String query = '',
    String? patientId,
  }) async {
    final q = query.trim().toLowerCase();
    final scoped = patientId != null && patientId.isNotEmpty;
    late final List<Map<String, dynamic>> rows;
    switch (entity) {
      case 'patients':
        rows = (await _repo.patients(query: query))
            .map((record) => record.toJson())
            .toList();
        return rows;
      case 'documents':
        rows = scoped
            ? (await _repo.documents(patientId!))
                .map((record) => record.toJson())
                .toList()
            : const <Map<String, dynamic>>[];
        break;
      case 'visits':
        rows = (await _repo.visits(patientId: patientId))
            .map((record) => record.toJson())
            .toList();
        break;
      case 'treatments':
        rows = scoped
            ? (await _repo.treatments(patientId!))
                .map((record) => record.toJson())
                .toList()
            : const <Map<String, dynamic>>[];
        break;
      case 'sessions':
        rows = scoped
            ? (await _repo.sessions(patientId!))
                .map((record) => record.toJson())
                .toList()
            : const <Map<String, dynamic>>[];
        break;
      case 'ledger':
        rows = (await _repo.ledger(patientId: patientId))
            .map((record) => record.toJson())
            .toList();
        break;
      default:
        throw ArgumentError('Unknown record entity: $entity');
    }
    if (q.isEmpty) return rows;
    return rows
        .where((row) =>
            row.values.any((value) => value.toString().toLowerCase().contains(q)))
        .toList();
  }
}
