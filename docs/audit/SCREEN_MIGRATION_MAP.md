# SCREEN_MIGRATION_MAP.md — Phase 1
Inventory of every screen: route, current implementation, UI elements, logic, DB ops, actions, migration target, risk.

Legend — **Risk**: L=low, M=medium, H=high.

## A. Screens with Dart UI (must migrate)

### 1. `home` — `HomeView` (home_view.dart, 138)
- **UI**: banner (title/headline/body/icon, h=140, radius=8, tap→`book_appointment`), 8 px gap, responsive grid (cols 8/6/4/config, aspect 1, radius from config) with 6 items: patient_registration, schedule, treatment_plans, patient_accounts, financial_reports, about_alsefa. Padding `16,9,16,24`. Top-aligned, max 1440.
- **Logic/DB**: none.
- **Actions**: banner.action, grid item actions (screen ids).
- **Target**: config screen `home` with `components:[banner(source=banner), grid(source=grid, responsiveColumns)]`; needs renderer support for screen padding + full-width (no 960 cap) + responsive column breakpoints.
- **Risk**: **M** — visual regression on the most-seen screen; exact spacing/breakpoints must match.

### 2. `profile` — `ProfileScreen` (profile.dart, 156)
- **UI**: centered column max 410; brand circle 90 px, brand title 24, subtitle 15, `Version x.y.z` (PackageInfo), scroll area; pinned bottom red full-width Logout (48 h, radius 12).
- **Logic**: `onAction('logout')` (confirm dialog in ui.dart).
- **Note**: config screen `profile.actions` holds 10 stale actions (unused while Dart branch wins).
- **Target**: config screen `profile` (centerX, maxWidth 410) + new `version` component + `footer[]` slot for the pinned button.
- **Risk**: **M** — footer layout must not scroll; version component needs PackageInfo.

### 3. `patient_registration` — `PatientRegistrationScreen` (367)
- **UI**: title (New/Edit), subtitle, 13 fields (name, age, bp, address multiline, phone, weight, gender, diagnosis, regularFee, firstFee, initialPayment, preferredTime, recordedAt disabled+auto), upload-document outlined button, Save/Update filled button.
- **Validation**: required×8, age 1–120 int, phone ≥7 chars, weight >0 double, fees >0 double, initialPayment ≥0, firstFee default 300.
- **DB**: `repository.savePatient` (update path preserves createdAt, sets updatedAt, syncStatus pending), enqueue via repo.
- **Logic**: edit prefill from `_editingPatient` (set only by emptied patients screen — currently unreachable), 30 s timestamp timer, `DocumentService.pickForPatient`, `newId()`.
- **Actions**: `onSaved → 'patients'`.
- **Target**: JSON `form` component (entity=patient, field defs + rules) + registered actions `save_patient`, `upload_document`. Prefill from screen state.
- **Risk**: **H** — data integrity; every validator and default must be reproduced exactly; save path must keep enqueue/sync behavior.

### 4. `dashboard` — `DashboardOverviewScreen` (182)
- **UI**: "Overview" title + Refresh button; loading progress bar; 10 stat cards (Patients, Today visits, Today sessions, Completed sessions, Documents, Treatments, Income, Expenses, Net balance, Pending sync) responsive 4/3/2 aspect 1.8; "Quick modules" tonal button grid from config grid items (aspect 1.9).
- **DB**: `repository.dashboardSummary()` (single aggregate call).
- **Actions**: refresh (local), grid item actions.
- **Target**: `stats` component bound to new `dashboard_summary` data source + `grid` (source=grid) + refresh action `refresh_data`.
- **Risk**: **M** — data binding engine required first; money format `৳` via `formatMoney`.

### 5. `settings` — `SettingsScreen` (179)
- **UI**: title; 2 stat cards (Offline mode=Active, Pending sync=N) responsive 2/1; "Readiness" card (3 feature lines: cloud_sync/authentication/roles); Clear-data card (secondary-colored button); Refresh status outlined button.
- **DB**: `pendingSyncCount()`, `clearAll()` (with confirm dialog).
- **Risk**: **M** — `clear_all` is destructive; must keep confirm dialog + registered action, never raw SQL.

### 6. `files_media` — `FilesMediaScreen` (222, uses PatientSource mixin)
- **UI**: title; card with patient dropdown + Upload button; "Documents" title + Refresh; document rows (name, mime-date, open icon, delete icon) or empty text.
- **DB**: `patients()` (dropdown), `documents(patientId)`, `deleteDocument`, `DocumentService.pickForPatient/open`.
- **State**: selected patient id (defaults first patient).
- **Target**: `patient_picker` + `data_list(source=documents)` + actions `upload_document`, `open_document`, `delete_document`, `refresh_data`.
- **Risk**: **M** — per-row actions need parameter passing (documentId); picker state shared across components.

### 7. `backup_restore` — `BackupRestoreScreen` (129)
- **UI**: title; description card + Export (filled) + Restore (outlined); "Last result" card.
- **Logic**: `BackupService.exportToDocuments`, `restoreFromPicker`; result string in state.
- **Target**: static components + actions `export_backup`, `restore_backup`; result bound to screen state `lastResult`.
- **Risk**: **L–M** — file pickers are native; actions must call existing services.

### 8–12. Five emptied screens (build returns `SizedBox.shrink()`)
| Screen | File | Residual code above build |
|---|---|---|
| `patients` | patients_management_screen.dart (137) | search/filter state, `_load`, register/edit callbacks (still wired in ui.dart: `onRegister/_startNewPatient`, `onEdit/_editPatient`) |
| `appointments` + `schedule` | schedule_screen.dart (172) | visit load, mark arrival/start session, PatientSource |
| `treatment_plans`/`treatment_management` | treatment_screen.dart (177) | treatment CRUD |
| `patient_accounts`/`patient_progress` | patient_accounts_screen.dart (118) | account data |
| `financial_reports` | financial_reports_screen.dart (115) | report data |
- **Current behavior**: render nothing (header/nav only) — intentional per user instruction.
- **Route refs**: ui.dart branches (403–412), config `appointments.actions:[book_appointment]`, aliases `patient_progress→patient_accounts`, `treatment_management→treatment_plans`, `finance→financial_reports`.
- **Target**: delete Dart files after audit; config screens render empty (`components: []` → currently triggers `_fallback` with title/message — **behavior difference to resolve**: either add `"empty":true` support or a `spacer` component to keep "renders nothing").
- **Risk**: **M** — removing `onRegister/onEdit` wiring kills the only path to `patient_registration` edit mode; decide: keep edit entry via config action or accept create-only until patients list is rebuilt in JSON.

### 13. Fallback — `PlaceholderScreen` (68)
- Identical visuals to `ServerDrivenScreen._fallback` (icon/title/message/actions).
- **Target**: delete; route all unknown/empty screens through renderer fallback.
- **Risk**: **L**.

## B. Screens already JSON-driven (no migration)
`book_appointment`, `our_services`, `our_therapists`, `contact_us`, `about_alsefa`, `notifications` — 5–8 components each, rendered by `ServerDrivenScreen`.

## C. Screens with no Dart UI and no components (render fallback)
`treatment_plans`, `exercise_library`, `patient_progress`, `appointments`, `patients`, `schedule`, `treatment_management`, `patient_accounts`, `financial_reports`, `files_media`, `backup_restore`, `settings`, `dashboard`, `profile`, `patient_registration` — these currently hit their Dart branches (or empty builds); after migration all become pure config screens.

## D. Shared shell (not screens — preserve)
`AlsefaHeader` (brand+notification bell→`notifications`), `AlsefaBottomNav` (home/appointments/patients/profile), `AlsefaRail` (≥900 px), `PaperBackground` texture, top-aligned 1440 container.

## E. Migration order (recommended)
1. Renderer capabilities (padding/maxWidth/footer/version/stats/data_list/form primitives) — prerequisite.
2. `home` (highest visibility, no logic).
3. `profile` (footer + version).
4. `dashboard` (needs data binding).
5. `settings` (needs actions clear/refresh).
6. `files_media` (needs picker + data list).
7. `backup_restore` (simple actions).
8. `patient_registration` (form engine — highest risk; last among full screens).
9. Five emptied screens (delete files, resolve empty-render semantics + edit-entry path).
10. `placeholder_screen.dart` deletion + ui.dart branch cleanup.
11. Dependency audit re-run → delete `module_item.dart`, `patient_source.dart` if orphaned, prune `modules_ui.dart` exports.

## F. Functionality that must NOT be lost
- Edit-patient path (currently dormant), upload-document from registration, 30 s auto timestamp, logout confirm, clear-data confirm, ETag config refresh, auto-update on launch, offline cached startup, quick-modules from grid, dashboard aggregates, money format ৳, pending-sync visibility.
