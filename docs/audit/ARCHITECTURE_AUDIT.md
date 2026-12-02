# ARCHITECTURE_AUDIT.md — Phase 1
Date: 2026-12-02 · Commit audited: `2a1efad` · Release: v1.0.73

## 1. Project overview

| Item | Value |
|---|---|
| App | ALSEFA Physiotherapy Center |
| Framework | Flutter (stable), Dart SDK `>=3.0.0 <4.0.0` |
| Platform | Android only (ARM64 release builds) |
| App ID | `com.example.helloworld` (unchanged, must preserve) |
| minSdk / target / compile | 24 / 36 / 36 |
| Build | GitHub Actions only (`.github/workflows/build-release.yml`) |
| Release convention | `v1.0.<run_number>` (versionCode = run number) |
| Tests | **0 test files exist** (`flutter_test` declared, unused) |
| Local builds | Prohibited — Actions is the only verification path |
| Code size | 38 Dart files, 6,508 lines (engine≈1,900 / data≈2,000 / screens≈1,800 / misc≈800) |

## 2. Three-layer architecture (current)

### Layer 1 — Remote configuration
- `config/app_config.json` (17 KB, 21 screens) + `config/app_config.sig` (RSA-SHA256, base64).
- Signed by GitHub Actions on every push (`CONFIG_SIGNING_PRIVATE_KEY` secret, committed as `raoris`/`GIT_USER_EMAIL`).
- Verified in `configservice.dart` with embedded RSA public key (pointycastle). **No bypass exists — must stay.**
- Fetch flow: cached-first startup (`forceRefresh:false` → ETag/304), then background refresh (`forceRefresh:true`).
- Fallback chain: verified remote → last-known-good cache (`alsefa.config.payload`) → bundled `assets/default_config.json`.
- Config sections: `schemaVersion(2)`, `minimumAppVersion`, `theme.light/dark`, `features{refresh,update,footer}`, `branding`, `header`, `banner`, `grid` (6 items), `navigation{startScreen,aliases,actions}`, `bottomNavigation` (4 items), `screens[21]`, top-level `components`.
- Screen schema: `id, title, message, icon, actions[], components[]`. 6 screens carry components; 15 have empty components.

### Layer 2 — Dynamic UI renderer
- `server_ui.dart` (490 lines): `ServerDrivenScreen` renders `components[]` with 11 types:
  `heading, text, icon, banner, card, button, buttons, grid, list, divider, spacer`.
- Visibility: `visible` flag + `feature` gate per component.
- Styling helpers: `colorFromHex`, `fontWeight`, `textAlign`, `alignment` parsing.
- Unknown type falls back to `text` (silent, no diagnostics).
- `ui.dart` routing order: (1) config screen with ≥1 component → renderer, (2) hardcoded Dart branch, (3) `PlaceholderScreen` fallback.
- Screen area: top-aligned, max width 1440 (outer), renderer inner max 960, padding `16,16,16,24`.

### Layer 3 — Dart core
| File | Lines | Role |
|---|---|---|
| `data/repository.dart` | 846 | `AlsefaRepository` interface + `SqliteRepository` (CRUD, sync queue, dashboard summary, export/import, clearAll, legacy migration) |
| `data/models.dart` | 730 | Patient, DocumentRecord, Visit, Treatment, SessionRecord, LedgerEntry, SyncQueueItem, AppUser (+ JSON) |
| `data/database.dart` | 226 | Schema v1, 9 tables, indexes, upgrade/downgrade policy |
| `config.dart` | 394 | Palette, Banner, Grid, Nav, Header, Screen, UiComponent, NavigationConfig models |
| `server_ui.dart` | 490 | Renderer (above) |
| `ui.dart` | 444 | App shell state, config load, action dispatcher, screen router |
| `shell.dart` | 222 | `iconFor`, `AlsefaHeader`, `AlsefaBottomNav`, `AlsefaRail` |
| `patient_registration_screen.dart` | 367 | Full form: 13 controllers, validators, save/edit, file upload, 30 s timestamp |
| `configservice.dart` | 143 | Fetch/verify/cache (above) |
| Module screens | ~1,515 | 11 files under `modules/` |
| `home_view.dart` | 138 | Banner + responsive grid (8/6/4/columns) |
| `profile.dart` | 156 | Brand block + version + bottom Logout button |
| `placeholder_screen.dart` | 68 | Icon/title/message/actions fallback |
| `update.dart` | 35 | Method channel → `AppUpdater.kt` |
| Native | — | `AppUpdater.kt` (release fetch, APK download, validate, install), `MainActivity.kt` (channel + onResume resume-pending-install) |

### Build/CI pipeline (preserve)
Push → sign config (commit if changed) → JDK 17 → Android SDK 36 → Gradle 9.5 → Flutter stable → `flutter build apk --release --target-platform android-arm64` → debug APK → artifacts → `softprops/action-gh-release` with `v1.0.<run>`.

## 3. Current runtime flow

1. `main()` → `AlsefaApp` → `ConfigService.load(forceRefresh:false)` (cached/bundled) → render.
2. Post-frame: background `load(forceRefresh:true)` + `requestAppUpdate()`.
3. `_handleAction(action)`: resolve alias → `navigation.actions` typed dispatch (`go|message|url|refresh|update_app|logout`) → else `setState(_screen = action)`.
4. Router: components → renderer; else Dart branch; else placeholder.
5. Header/nav/grid/banner actions all funnel into `_handleAction`.

## 4. Notable existing state (recent history)

- 5 screens emptied to `SizedBox.shrink()` by explicit user decision: patients, appointments/schedule, treatment, patient_accounts, financial_reports (Dart logic above `build()` still present but unreachable in part; state/data methods remain).
- Home grid reduced to 6 approved items; banner top gap 9 px; content top-aligned.
- Profile: Logout moved to bottom; refresh/account-info removed.
- Config: `navigation.aliases` + `navigation.actions` (go/message/url) added; startup loads cached config first.
- `GIT_USER_EMAIL` secret required by workflow (presence unverified).

## 5. Gaps vs target architecture

| Target | Current status |
|---|---|
| Module registry / module metadata | **Absent** — modules only implicit via grid/nav items |
| Component registry | **Absent** — hardcoded `switch` in `server_ui.dart` |
| Action registry | **Absent** — `if/else` chain in `ui.dart._handleBuiltin` |
| Workflow engine | **Absent** |
| Event bus | **Absent** |
| Data binding / data sources | **Absent** — each screen hand-codes repository calls |
| Dynamic form engine | **Absent** — one hardcoded form screen |
| State management | Ad-hoc `setState` per screen; no screen state store |
| Schema/config validation | Only `schemaVersion` range check; no structural validation |
| RBAC / permissions | `app_users` table exists, unused; no auth |
| Audit trail | **Absent** |
| Feature flags | Partial — `features` map gates 3 flags + per-component `feature` |
| Tests | **0** |
| Diagnostics | Errors surfaced as SnackBars only |

## 6. Constraints carried forward

1. Do not change app ID, signing, release convention, package structure.
2. Do not bypass ECDSA/RSA signature verification; never embed private key.
3. Do not redesign approved ALSEFA UI (palette `#E8F3F2`, teal theme, header, banner, 6-item grid, 4-item bottom nav, no Home search bar).
4. No local build/run/analyze — GitHub Actions only.
5. Offline-first: SQLite + cached config must keep working with no network.
6. No arbitrary code/SQL execution from JSON.
7. Do not delete screens before dependency audit (this report set).
