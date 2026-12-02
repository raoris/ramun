# MODULE_DEPENDENCY_MAP.md — Phase 1

## 1. Current state
**No module system exists.** "Modules" are implicit clusters of grid/nav items + screen ids. There is no registry, no enable/disable, no dependency validation, no versioning.

## 2. Implicit modules (derived from config grid + screens)

| Module id (proposed) | Home item | Screens | Data it touches | Depends on |
|---|---|---|---|---|
| `patient_registration` | ✅ #1 | patient_registration | patients, documents, sync_queue | — |
| `schedule` | ✅ #2 | schedule, appointments | visits, patients (selector) | patients (read) |
| `treatment_plans` | ✅ #3 | treatment_plans, treatment_management, exercise_library, patient_progress(→alias) | treatments, sessions, patients | patients (read) |
| `patient_accounts` | ✅ #4 | patient_accounts, patient_progress | patients, ledger | patients |
| `financial_reports` | ✅ #5 | financial_reports, finance(→alias) | ledger, dashboardSummary | ledger |
| `about` | ✅ #6 | about_alsefa | — | — |
| `patients` | nav #3 | patients (emptied), patient_registration edit | patients, documents | — |
| `appointments` | nav #2 | appointments, schedule | visits | patients |
| `profile` | nav #4 | profile | — (version, logout, refresh, update) | config service |
| `dashboard` | screen | dashboard | dashboardSummary aggregate | all entities (read) |
| `files_media` | screen | files_media | documents, patients | patients (read) |
| `backup_restore` | screen | backup_restore | export/import ALL tables | all modules (data) |
| `settings` | screen | settings | sync_queue count, clearAll ALL tables | all (destructive!) |
| `content` (static) | — | book_appointment, our_services, our_therapists, contact_us, notifications, exercise_library | — | — |

## 3. Cross-module dependencies (must go through services, not widgets)

```
schedule ──────── reads ─► PatientService (list/id)
files_media ───── reads ─► PatientService          + DocumentService
treatment_plans ─ reads ─► PatientService
patient_accounts  reads ─► PatientService + LedgerRepository
financial_reports reads ─► LedgerRepository + dashboardSummary
dashboard ─────── reads ─► all repositories (aggregate, read-only)
backup_restore ── ops ───► entire repository (export/import)      [needs all deps enabled]
settings.clear ── ops ───► repository.clearAll()                  [destructive: needs confirm + all deps]
registration ──── writes ► patients + documents + sync_queue      [emits patient.created]
schedule ──────── writes ► visits                                 [emits appointment.*]
```

Shared services already exist and must be reused (not duplicated):
- `AlsefaRepository` (single interface over all tables) — acts as the de-facto service layer; Phase 18 target = thin typed facades (`PatientService`, etc.) **wrapping** it, registered once.
- `DocumentService` (pick/open), `BackupService` (export/restore), `ConfigService`, updater channel.
- `PatientSource` mixin — widget-level helper; becomes obsolete once `patient_picker` component exists.

## 4. Module lifecycle requirements (Phase 3)
- Disabling a module: hides its home/nav items + screens (route → safe empty state), **never touches tables** (no DELETE statements exist per-module today — `clearAll` is global and must remain behind explicit confirm).
- Removing a screen id that is aliased/acted upon elsewhere → validator must flag dangling references before activation.
- Dependencies: `backup_restore`/`settings` implicitly depend on all; validator should warn (not block) when a depended module is disabled.
- Data retention policy: SQLite tables are global, not per-module — retention = "never auto-delete".

## 5. Proposed metadata (per target spec) — to add in Phase 2
```json
"modules": [{
  "id": "schedule", "name": "Schedule & Appointment", "version": 1,
  "icon": "ic_schedule", "enabled": true, "homeVisible": true,
  "screens": ["schedule", "appointments"],
  "actions": [], "dataSources": ["visits"], "permissions": [],
  "dependsOn": ["patient_registration"], "compat": {"minSchema": 2}
}]
```
Grid/nav items gain optional `"module": "<id>"` so visibility = `item.visible && module.enabled && module.homeVisible`.

## 6. Communication rules to enforce
- No screen imports another module's screen file (today `ui.dart` imports everything — acceptable as the *router*, but screens must not).
- Cross-module data only via repository/services or registered data sources.
- Future event bus events (patient.created …) map to existing `sync_queue` enqueue points — no new persistence needed initially.
