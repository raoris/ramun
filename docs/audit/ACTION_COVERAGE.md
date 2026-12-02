# ACTION_COVERAGE.md — Phase 1

## 1. Current dispatcher
Single chain in `ui.dart`:
1. `_resolveAlias` (config `navigation.aliases`, cycle-safe).
2. If id matches `navigation.actions` → typed dispatch: `go|message|url` (new), `refresh|update_app|logout` (built-in).
3. Else `_handleBuiltin`: `refresh`, `update_app`, `logout` (confirm dialog → startScreen) — **or implicit `setState(_screen = action)`** (any unknown string is treated as a screen id).

Signature: `void Function(String)` — **no parameters** (limitation for row-level actions like open/delete document).

## 2. Registered action IDs today

| ID | Kind | Implementation | Where referenced |
|---|---|---|---|
| `go` | nav | type in navigation.actions → set screen to `target` | schema only (unused in config yet) |
| `message` | UI | snackbar with `value` | `navigation.actions.show_help` |
| `url` | UI | `launchUrl` external | `navigation.actions.visit_website` |
| `refresh` | config | force reload config + snackbar | profile screen actions, top-level buttons |
| `update_app` | system | `requestAppUpdate()` channel/Kotlin | profile screen actions, config button (`feature:update`) |
| `logout` | session | confirm dialog → `navigation.startScreen` | profile Logout button |
| *(default)* | nav | unknown id → open screen | all grid/nav/banner/screen buttons |

## 3. All action references in `config/app_config.json`
- Screen ids used as actions: `home, appointments, patients, profile, patient_registration, schedule, treatment_plans, treatment_management, patient_accounts, financial_reports, files_media, backup_restore, settings, dashboard, book_appointment, contact_us, about_alsefa, notifications, our_services…`
- Built-ins: `refresh`, `update_app`.
- **Stale**: `profile.actions[]` contains 10 actions that are never rendered (Dart ProfileScreen branch wins over placeholder).
- Banner → `book_appointment`; header notification → `notifications`; appointments screen fallback → `book_appointment`.

## 4. Hardcoded Dart callbacks (not JSON actions — migration inputs)
| Callback | Location | Purpose |
|---|---|---|
| `onRegister` → `_startNewPatient` | ui.dart | patients screen → registration (empty screen; dormant) |
| `onEdit` → `_editPatient` | ui.dart | edit prefill (`_editingPatient`) — **only edit path** |
| `onSaved` → `patients` | ui.dart | after save |
| `PatientSource` dropdown change | files_media, (emptied screens) | selection state |
| Dashboard local `_load(notify)` | dashboard | refresh data |
| Settings `_clearData/_load` | settings | destructive + refresh |
| Backup `_export/_restore` | backup_restore | file ops |
| Files `_upload/_open/_delete` | files_media | document ops |
| Registration `_uploadDocument` + save closure | registration | file + save |

## 5. Target action registry (Phase 5)
Extend the existing dispatcher — do not replace it. Registry entries keep **existing IDs byte-compatible**.

| New ID | Params (validated) | Implementation service |
|---|---|---|
| `refresh_data` | `source` (registered data source id), optional `force` | state/data-binding engine |
| `clear_data` | confirm token required | `repository.clearAll()` |
| `confirm_clear_data` | dialog config | wraps `clear_data` |
| `export_backup` | — | `BackupService.exportToDocuments` |
| `restore_backup` | — | `BackupService.restoreFromPicker` |
| `upload_document` | `patientId` (or from state) | `DocumentService.pickForPatient` |
| `open_document` | `documentId` | `DocumentService.open` |
| `delete_document` | `documentId` | `repository.deleteDocument` |
| `save_patient` | `values{}`, `entity=patient`, `mode`, `onSuccess` | `repository.savePatient` + validation in Dart |
| `edit_patient` | `patient{}` | set screen state prefill + `go patient_registration` |
| `workflow` | `steps[]` | workflow engine (sequential registered actions) |

Rules:
- Unregistered action id → safe rejection (snackbar "action not available"), **except** ids matching a configured screen (implicit `go` stays for compatibility).
- JSON never executes Dart/SQL; all handlers are Dart closures registered once.
- Parameters validated per-action (required keys, types); failure → user-facing message + diagnostic log (no patient data).

## 6. Workflow engine needs (Phase 8)
Example patient registration workflow (validate → save → message → refresh dashboard/list) is expressed today implicitly across `form submit` + `onSaved`. Target: JSON `steps[]` with `when` conditions, `onSuccess/onFailure`, loading state on screen state, execution history in memory. Sensitive ops (payments) need idempotency keys — ledger already has UUID ids; keep.

## 7. Compatibility constraints
- Do not rename `go/message/url/refresh/update_app/logout`.
- Keep alias resolution before dispatch.
- Keep implicit screen navigation for bare ids (grid/nav/banner rely on it).
- New parameterized API must wrap, not break, `void Function(String)` consumers (header/nav) — provide adapter.
