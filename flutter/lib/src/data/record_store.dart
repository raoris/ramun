import 'models.dart';
import 'repository.dart';

String _localTimeNow() {
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final hour12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
  final ampm = now.hour >= 12 ? 'PM' : 'AM';
  return '${now.year.toString().padLeft(4, '0')}-${two(now.month)}-${two(now.day)} ${two(hour12)}:${two(now.minute)} $ampm';
}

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
    'appointments',
    'expenses',
    'payments',
    'audit_logs',
    'research_projects',
    'experiments',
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
      case 'appointments':
      case 'expenses':
      case 'payments':
      case 'audit_logs':
      case 'research_projects':
      case 'experiments':
        rows = await _repo.queryRows(entity, patientId: patientId);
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

  Future<String> _nextPatientId() async {
    final existing = await _repo.patients();
    var maxN = 0;
    for (final p in existing) {
      final id = p.id.trim();
      final n = int.tryParse(id);
      if (n != null && n > maxN) maxN = n;
    }
    final next = maxN + 1;
    return next.toString().padLeft(3, '0');
  }

  /// Save (insert/update) a row. Missing id/createdAt/updatedAt are
  /// filled automatically for supported entities.
  Future<Map<String, dynamic>> save(String entity, Map<String, dynamic> row) async {
    final data = Map<String, dynamic>.from(row);
    final now = nowIso();
    var id = (data['id'] ?? '').toString().trim();
    if (id.isEmpty) {
      id = entity == 'patients' ? await _nextPatientId() : newId();
    }
    data['id'] = id;
    data['createdAt'] = (data['createdAt'] ?? '').toString().trim().isEmpty
        ? now
        : data['createdAt'];
    if (entity != 'audit_logs') {
      data['updatedAt'] = now;
      data['syncStatus'] = (data['syncStatus'] ?? '').toString().trim().isEmpty ? 'pending' : data['syncStatus'];
    } else {
      data['createdAt'] = (data['createdAt'] ?? '').toString().trim().isEmpty ? now : data['createdAt'];
    }
    // normalize common text fields
    for (final key in const ['name','phone','address','gender','bp','diagnosis','preferredTime','patientName','therapist','status','category','description','method','reference','receivedBy','recordedBy','title','objective','methodology','hypothesis','result','notes']) {
      if (data.containsKey(key) && data[key] != null) data[key] = data[key].toString().trim();
    }
    if (entity == 'appointments') {
      data['appointmentAt'] = (data['appointmentAt'] ?? '').toString().trim().isEmpty ? _localTimeNow() : data['appointmentAt'];
      data['status'] = (data['status'] ?? '').toString().trim().isEmpty ? 'scheduled' : data['status'];
      data['checkedInAt'] = data['checkedInAt'] ?? '';
      data['completedAt'] = data['completedAt'] ?? '';
    }
    if (entity == 'expenses') {
      data['occurredAt'] = (data['occurredAt'] ?? '').toString().trim().isEmpty ? now : data['occurredAt'];
      data['recordedBy'] = (data['recordedBy'] ?? '').toString().trim().isEmpty ? 'Admin' : data['recordedBy'];
      data['category'] = (data['category'] ?? '').toString().trim().isEmpty ? 'General' : data['category'];
    }
    if (entity == 'payments') {
      data['occurredAt'] = (data['occurredAt'] ?? '').toString().trim().isEmpty ? now : data['occurredAt'];
      data['receivedBy'] = (data['receivedBy'] ?? '').toString().trim().isEmpty ? 'Admin' : data['receivedBy'];
      data['method'] = (data['method'] ?? '').toString().trim().isEmpty ? 'Cash' : data['method'];
    }
    if (entity == 'research_projects') {
      data['status'] = (data['status'] ?? '').toString().trim().isEmpty ? 'planned' : data['status'];
    }
    if (entity == 'experiments') {
      data['status'] = (data['status'] ?? '').toString().trim().isEmpty ? 'planned' : data['status'];
    }
    if (entity == 'patients') {
      data['firstFee'] = (data['firstFee'] ?? '').toString().trim().isEmpty
          ? 300
          : data['firstFee'];
      data['recordedAt'] = (data['recordedAt'] ?? '').toString().trim().isEmpty
          ? now
          : data['recordedAt'];
      data['preferredTime'] = (data['preferredTime'] ?? '').toString().trim().isEmpty
          ? _localTimeNow()
          : data['preferredTime'];
    }
    switch (entity) {
      case 'patients':
        final saved = Patient.fromJson(data);
        await _repo.savePatient(saved);
        return saved.toJson();
      case 'documents':
        final saved = DocumentRecord.fromJson(data);
        await _repo.saveDocument(saved);
        return saved.toJson();
      case 'visits':
        final saved = Visit.fromJson(data);
        await _repo.saveVisit(saved);
        return saved.toJson();
      case 'treatments':
        final saved = Treatment.fromJson(data);
        await _repo.saveTreatment(saved);
        return saved.toJson();
      case 'sessions':
        final saved = SessionRecord.fromJson(data);
        await _repo.saveSession(saved);
        return saved.toJson();
      case 'ledger':
        final saved = LedgerEntry.fromJson(data);
        await _repo.saveLedger(saved);
        return saved.toJson();
      case 'appointments':
      case 'expenses':
      case 'payments':
      case 'research_projects':
      case 'experiments':
      case 'audit_logs':
      case 'app_users':
      case 'settings':
        await _repo.upsertRow(entity, data);
        return data;
      default:
        throw ArgumentError('Unknown record entity: $entity');
    }
  }

  Future<void> delete(String entity, String id) async {
    switch (entity) {
      case 'patients':
        await _repo.deletePatient(id);
        return;
      case 'documents':
        await _repo.deleteDocument(id);
        return;
      case 'ledger':
        await _repo.deleteLedger(id);
        return;
      case 'appointments':
      case 'expenses':
      case 'payments':
      case 'research_projects':
      case 'experiments':
      case 'settings':
      case 'app_users':
        await _repo.deleteRow(entity, id);
        return;
      default:
        throw ArgumentError('Delete not supported for entity: $entity');
    }
  }
}
