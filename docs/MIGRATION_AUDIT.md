# AL-SHEFA Migration Audit / Plan (2026–2041)

## Audit (factual, current repo)
- **App**: Flutter `alsefa` (Android signed release via CI). Entry: `flutter/lib/main.dart` -> `AppScreens`.
- **UI/runtime**: `engine/engine.dart` (JSON config/model/expression + OTA merge), `engine/json_screen.dart` (node renderer). `src/app_screens.dart` (1361 LOC) holds nav/role gating, all dashboards and domain screens (queue, profile/case hub, new patient, 125 guide, research, ledgers, dues, cash lock), dialogs, painters, WhatsApp share.
- **Shell**: `src/stark_hud_shell.dart` hardcoded (header/dock) — not OTA-editable.
- **Config/OTA**: bundled `flutter/assets/json/{theme,roles,navigation,screens/*}.json`; remote signed `config/ui.json` + `config/ui.sig` (RSA-SHA256, `src/signature_verifier.dart`, `src/ui_ota_service.dart` etag+cache+last-good). CI assembles/signs (`tool/build_ui_bundle.py`, `.github/workflows/build-release.yml`).
- **Data**: local SQLite `src/core_db.dart` (patients, visits_queue, treatment_sessions, expenses, cash_locks, custom_protocols), schema v1, seeded demo. **No remote REST API/endpoints in code** (none invented).
- **Auth/RBAC**: local PIN roles (admin/receptionist/therapist) from config; UI-only gating.
- **Updates/tests**: Android updater channel; tests = `smoke_test.dart`, `engine_test.dart` (expression/model only). No flutter/dart toolchain in this workspace.

## Risks/gaps
Monolithic screen logic; hardcoded shell; no schemaVersion/capability gate/migration/audit; RBAC UI-only; no remote API adapter layer; no offline-sync/conflict beyond local DB; limited tests.

## Target (5 primary module boundaries)
`ui_engine.dart` (parser/config/recursive composer/registry/binding/condition/compat/capability), `data_engine.dart` (generic source+REST/DB adapters, cache/offline/auth hooks), `action_engine.dart` (registry/dispatcher/RBAC/confirm/sequence), `hud_components.dart` (universal HUD primitives), `stark_shell.dart` (JSON-driven shell/header/dock/theme/OTA hook). Domain/transport kept as supporting files.

## Phased delivery (one project, staged PRs)
P0 audit/plan · P1 5 modules (compat) · P2 JSON shell/header OTA · P3 composer+schema/capability+safe fallback · P4 data/action registries + DB adapter · P5 migrate all screens to JSON-composed registered capabilities · P6 RBAC enforced in action/data + audit · P7 OTA signed/schema/atomic/last-known-good/offline/rollback · P8 tests/docs/legacy removal after green.

## Status checklist
- [x] P0 audit/plan
- [x] P1 five modules added (compat, no behavior change)
- [x] P2 shell/header JSON-driven (`shell` in bundle + renderer)
- [x] P3 schemaVersion/capability gate + safe fallback
- [x] P4 data/action registries (DB sources/methods registered)
- [ ] P5 screens fully migrated to pure-JSON forms/workflows (domain capabilities still native-registered; requires staged PRs + Flutter CI verification)
- [x] P6 role gating enforced in dispatch + role-filtered nav (UI layer; backend auth required when remote API added)
- [x] P7 signed OTA verify + last-known-good cache + schema gate
- [ ] P8 CI flutter test/build verification & incremental legacy removal

## Safety
Declarative signed JSON only (no code download). No endpoints invented. Incompatible/invalid/tampered config rejected -> last-known-good/bundled fallback. Backend auth/validation authoritative for any future remote API.
