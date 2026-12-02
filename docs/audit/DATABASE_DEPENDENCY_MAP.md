# DATABASE_DEPENDENCY_MAP.md — Phase 1

## 1. Store
- SQLite via `sqflite` (Android) / ffi web fallbacks; file `alsefa.db`, schema version **1**, singleton `AppDatabase`.
- Migration policy: forward-only `_onUpgrade` loop; `_onDowngrade` throws (safe).
- Legacy SharedPreferences patients (`alsefa.patients`) migrated once at startup (`LegacyPatientStore` → `migrateLegacyPatients` → clear).

## 2. Tables (9) and columns (summary)

| Table | Key columns | Indexes | Written by |
|---|---|---|---|
| `patients` | id PK, name, age, gender, bp, address, phone, weightKg, diagnosis, regularFee, firstFee, initialPayment, preferredTime, createdAt, updatedAt, syncStatus | name, gender, diagnosis | savePatient, deletePatient, importAll, clearAll |
| `documents` | id PK, patientId, name, path, mimeType, createdAt, updatedAt, syncStatus | patientId | saveDocument, deleteDocument, … |
| `visits` | id PK, patientId, arrivedAt, sessionAt, status, isRushHour, notes, … | patientId | saveVisit, … |
| `treatments` | id PK, patientId, assessment, plan, checklist, … | patientId | saveTreatment |
| `sessions` | id PK, patientId, treatmentId, dateKey, completed, notes, UNIQUE(patientId,dateKey) | patientId | saveSession, hasSession |
| `ledger` | id PK, patientId?, type, category, description, amount, occurredAt, … | patientId, type | saveLedger, deleteLedger |
| `sync_queue` | id PK, entity, entityId, operation, payload, createdAt, synced | synced | _enqueue (inside every write tx), markSynced |
| `app_users` | id PK, name, email, role, … | — | **unused** (RBAC future) |
| `settings` | id PK, key UNIQUE, value, … | — | **unused** (future KV) |

All writes enqueue to `sync_queue` in the same transaction (offline-sync readiness).

## 3. Repository API (`AlsefaRepository` — 30 methods)
Reads: `patients(filter/search)`, `patient(id)`, `documents(patientId)`, `visits(patientId?)`, `treatments`, `sessions`, `hasSession`, `ledger(patientId?,type?)`, `pendingSyncCount`, `pendingSync`, `dashboardSummary`, `exportAll`.
Writes: `savePatient/DeletePatient`, `saveDocument/DeleteDocument`, `saveVisit`, `saveTreatment`, `saveSession`, `saveLedger/DeleteLedger`, `markSynced`, `importAll`, `clearAll`, `migrateLegacyPatients`.

`dashboardSummary()` returns: `patients, todayVisits, todaySessions, completedSessions, documents, treatments, income, expenses, balance, pendingSync`.

## 4. Screen → repository dependency matrix

| Screen | Methods used |
|---|---|
| home, profile, placeholder, 6 content screens | — (no DB) |
| patient_registration | `savePatient` (+ `DocumentService` → `saveDocument`) |
| dashboard | `dashboardSummary` |
| settings | `pendingSyncCount`, `clearAll` |
| files_media | `patients`, `documents`, `deleteDocument`, `saveDocument` (via pick) |
| backup_restore | `exportAll/importAll` (via BackupService), indirectly `clearAll` never |
| patients (emptied) | `patients`, `savePatient` (dormant) |
| schedule (emptied) | `visits`, `saveVisit`, `patients` (dormant) |
| treatment (emptied) | `treatments`, `saveTreatment`, `sessions`, `saveSession`, `patients` (dormant) |
| patient_accounts (emptied) | `patients`, `ledger` (dormant) |
| financial_reports (emptied) | `ledger`, `dashboardSummary` (dormant) |
| startup (`ui.dart`) | `migrateLegacyPatients` |
| auto-updater | none (native file download) |

## 5. Backup/restore coverage
`BackupService` exports/imports **all entities** from `exportAll()`/`importAll()` — patients, documents, visits, treatments, sessions, ledger, sync_queue (JSON file via file_picker/share). Restores must never run during config changes — only via explicit action.

## 6. Implications for data binding (Phase 6)
Registered data sources must map 1:1 onto repository methods (never raw SQL):
`dashboard_summary`, `pending_sync`, `patients`, `documents(patientId)`, `visits(patientId?)`, `treatments(patientId)`, `ledger(patientId?,type?)`.
Each source: typed return (map/list), defined params, loading/error semantics, permission hook (future RBAC), cache invalidation on relevant actions (`save_patient` → invalidate patients+dashboard_summary).

## 7. Safety notes
- `clearAll()` is the only full-database wipe — must stay behind confirm + registered action.
- No JSON path can reach SQL; repository is the sole DB gateway.
- Data volume: no pagination exists today (`patients()` loads all) — pagination belongs to future data-source params, not SQL from JSON.
- Patient/financial fields must never appear in logs/diagnostics (current code only snackbar-traps errors — keep).
