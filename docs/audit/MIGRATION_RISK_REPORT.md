# MIGRATION_RISK_REPORT.md — Phase 1

Severity: **H** = could break working features/data · **M** = visible regression likely · **L** = minor.

| # | Risk | Sev | Where | Mitigation |
|---|---|---|---|---|
| R1 | **Patient data loss/corruption** if form engine mis-maps fields or drops validators (age/weight/fee parsing, createdAt preservation, syncStatus, enqueue-in-tx) | H | Phase 7 registration | Reproduce every validator exactly; JSON field ids = model names; keep `repository.savePatient` as the only write path; parity checklist vs current 367-line screen; test via Actions + manual device pass before removing old screen |
| R2 | **Home screen visual regression** (most visible): banner 9 px top gap, 8 px grid gap, breakpoints 1300→8 / 900→6 / 600→4, aspect 1, radius, colors | H | Phase 9 home | Renderer must gain exact `padding`, `maxWidth:none`, `responsiveColumns`; replicate via config; side-by-side screenshot check before deleting `home_view.dart` |
| R3 | **Emptied-screen route breakage**: deleting 5 files while ui.dart/config still reference ids/aliases; implicit `setState(screen)` fallback must keep resolving | M | Phase 9 | Keep all screen ids in config; replace branches with renderer (empty components → must render *nothing*, not fallback — add explicit empty semantics); audit all aliases first (done: 6 aliases) |
| R4 | **Edit-patient path loss**: `_editingPatient` only set by emptied patients screen (already dormant); registration edit branch must keep working if re-enabled | M | Phase 7/9 | Preserve `edit_patient` action + prefill in state store; document dormancy |
| R5 | **No automated tests (0 files)** — regressions only caught by build success + manual use | H | all phases | Add `flutter_test` unit tests in CI (signature verify, validator, form rules, action registry) — Actions-only, per rules; build remains gate |
| R6 | **No local analyze** — syntax/type errors surface only after ~10 min Actions run | M | all phases | Small reviewable commits per phase; grep-level self-review before push; keep phases independently revertable |
| R7 | **Signature/rebase push conflicts** (`Update remote config signature` commits on every config change) | L | every config push | Always `git pull --rebase` before push (established practice) |
| R8 | **Invalid config activation** (bad component type, dangling action) could blank screens remotely | H | Phase 2/19 | Staged activation: verify signature → parse → validate (components/actions/modules/deps) → only then replace cache; last-known-good already exists (`alsefa.config.payload`) — extend it to *reject* invalid payloads instead of caching them |
| R9 | **Silent unknown-component rendering** (today: falls back to text) could show wrong layout after remote change | M | Phase 4 | Registry lookup + visible diagnostic component + validator hard-fail for unknown types in strict mode |
| R10 | **Destructive actions from JSON** (clear_data) — a malicious/erroneous config could trigger data wipe | H | Phase 5 | Action registry keeps `clear_all` requiring explicit `confirm` param + dialog in Dart; signature requirement remains the trust anchor; never auto-run workflows at screen render |
| R11 | **Performance**: config grew to 17 KB and will grow with forms/modules; full re-parse on refresh; grid rebuilds | L | Phase 2 | Keep single parse (already O(n)); avoid per-frame rebuilds in new stateful components; monitor APK/config size in Actions |
| R12 | **Footer/pinned-button layout** (profile Logout) differs from scroll flow — easy to regress | M | Phase 9 profile | Renderer gains `footer[]` rendered outside scroll area; verify on device |
| R13 | **Dormant code in emptied screens** (state, DB methods, timers) still compiles — deleting too early breaks imports (`modules_ui.dart` exports, ui.dart branches, `PatientSource` users) | M | Phase 9/10 | Dependency audit (grep refs) before each deletion; delete in order: ui.dart branch → config check → file → exports |
| R14 | **Workflow/action parameter injection** (e.g. `save_patient` with arbitrary values map) | M | Phase 5/7 | Strict param validation; entity whitelists (`patient` only); no SQL/eval ever; values sanitized through model constructors |
| R15 | **Offline behavior change**: new components must not require network (data sources = SQLite only; config fetch already offline-safe) | M | Phase 6 | Data sources restricted to repository; no new HTTP beyond existing config fetch |
| R16 | **`GIT_USER_EMAIL` secret** may be missing → signature commit step fails → build fails | M | CI | Verify secret exists in repo settings (cannot check from here); if missing, builds fail loudly at sign step |
| R17 | **RBAC/audit are greenfield** — schema tables (`app_users`, `settings`) exist but unused; implementing auth now could break single-user offline flow | M | Phase 10 | Keep no-auth default; RBAC behind feature flag; permission checks at service level only when roles configured |
| R18 | **Dual config copies** (`config/app_config.json` vs `assets/default_config.json`) must stay in sync — drift breaks offline fallback | M | all config edits | Edit both in same commit (established); validator compares schema versions |

## Top-5 pre-approval checklist
1. R1 (form parity) — highest data risk → migrate registration **last**, after form engine proven on a harmless form (e.g. settings fields).
2. R2 (home visuals) → home migration first among screens but only after renderer supports exact layout primitives.
3. R8 (invalid config) → validator + staged activation must land **before** large config expansions.
4. R5 (no tests) → add CI unit tests alongside Phase 2.
5. R10 (destructive actions) → confirm-gated registry before any new action ships.
