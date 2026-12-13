# ALSEFA WebView Migration Plan

## Audit (current)
- UI: Flutter/Dart screen builders and JSON renderer (`lib/src/app_screens.dart`, `lib/engine/*`, `lib/stark_shell.dart`, `lib/hud_components.dart`) render all screens in Dart.
- Data/business logic: `lib/src/core_db.dart` (sqflite) owns schema, seed, CRUD, dashboard summary, backup/restore, ledgers/cash lock; `config_service.dart`, `ui_ota_service.dart`, `update_service.dart`, `protocol_research.dart` provide OTA config/protocol/update helpers.
- Native Android: `MainActivity.kt` exposes updater and hardware channels; `AppUpdater.kt` handles signed APK OTA install.
- CI: `validate.yml` (JSON check, pub get, analyze, test) and `build-release.yml` (sign config, JDK/Android/Flutter/Gradle, build signed ARM64 APK, upload app-release.apk, release `v1.0.${run_number}` / `1.0.${run_number}`).

## Target architecture
- **HTML/CSS/JS**: full SPA UI in `flutter/assets/web/` (index + CSS + JS modules/router/state/components). All screens/modules rendered in WebView.
- **Dart (minimal API engine only)**: `ApiEngine` exposes exactly 6 JS APIs via secure WebView bridge: `data`, `device`, `navigation`, `system`, `storage`, `event`.
- **Kotlin/native**: existing updater kept; native capabilities exposed through Dart `system/device` (no direct JS-to-native arbitrary calls).
- **Bridge**: JS `AlsefaBridge.request(api,payload)` -> Promise with requestId, timeout, structured `{ok,id,result|error}`; Dart allowlists only 6 APIs; validates payloads; serializes responses.

## Migration map
- Dashboard/queue/profile/new-patient/guide/research/ledgers/dues/cash-lock/menu/role/backup-restore/update screens -> JS modules using `data()`/`storage()`/`system()`/`navigation()`.
- Existing DB methods -> `data()` operations (`summary`, `patients`, `queue`, `sessions`, `expenses`, `cashLocks`, `protocols`, `backup`, `restore`, `collectDue`, `completeSession`, etc.).
- OTA config/signature verification + app update check/install -> `system()` / `storage()`.
- Hardware/cutout/navigation/safe-area -> `device()` / `system()`.

## Safety
- No local Flutter build/run/analyze; CI only.
- Keep release workflow/version/tag/APK names unchanged.
- Keep local bundled assets offline-first; DB unchanged.
- WebView restricted to local assets + allowlisted bridge APIs.
