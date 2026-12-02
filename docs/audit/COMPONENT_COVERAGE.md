# COMPONENT_COVERAGE.md — Phase 1

## 1. Implemented components (11) — `server_ui.dart`

| # | Type | Properties (current) | Used in config? |
|---|---|---|---|
| 1 | `heading` | text, level(1-3), sizeDp, weight, align, color | yes |
| 2 | `text` | text, sizeDp, weight, align, maxLines, muted, color | yes |
| 3 | `icon` | icon, sizeDp, align, color | yes |
| 4 | `banner` | title, headline, body, icon, action, heightDp, cornerRadiusDp, color, **tap action** | no (only home uses config.banner via Dart) |
| 5 | `card` | title, subtitle/body, icon, action, cornerRadiusDp, color, chevron if action | yes |
| 6 | `button` | label, action, style(primary/secondary/text/danger), icon, fullWidth, align | yes |
| 7 | `buttons` | items[] of button | no |
| 8 | `grid` | columns, spacingDp, cornerRadiusDp, aspectRatio, items[](id,label,icon,action,visible) | no (home uses config.grid via Dart) |
| 9 | `list` | items[] of card | yes |
| 10 | `divider` | heightDp, color | no |
| 11 | `spacer` | heightDp | yes |

Shared behaviors: `visible` flag and `feature` gate on every component; unknown type silently renders as `text`; children not supported (no nesting except `list→card`, `buttons→button`).

Config actually uses: `heading, text, icon, card, list, button, spacer` (7 of 11). `banner, buttons, grid, divider` implemented but unused in JSON.

## 2. Required-vs-available gap analysis

### Layout (required: container, row, column, stack, wrap, grid, scroll_view, padding, spacer, divider)
- **Available**: grid, spacer, divider.
- **Missing**: row, column, container, padding, stack, wrap, scroll_view. → **row + column + container (with padding/color/border/radius) are Phase-4 essentials** (profile/footer layouts, stat rows, dashboard header rows).

### Display (heading, text, icon, image, avatar, card, banner, badge, list, table, data_card, statistic_card, progress, empty/error/loading state)
- **Available**: heading, text, icon, card, banner, list.
- **Missing**: image (app uses icon glyphs only — icon-based `image` with optional network URL), avatar, badge, table (static rows), `statistic_card`/`stats` (dashboard/settings — needs data binding), `progress_indicator`, `empty_state`, `error_state`, `loading_state`, `version` (profile Version text).

### Navigation (menu, navigation_item, tabs, breadcrumb, action_menu)
- **Available**: none as components (nav lives in shell).
- **Missing**: `menu` (profile-style rows with icon+chevron), `tabs` (self-contained stateful). Shell bottom-nav/rail stays Dart (reads config).

### Form (form, text_field, number/email/phone/password fields, dropdown, checkbox, radio, switch, date/time pickers, file picker, multiline)
- **Available**: none — one hardcoded form exists in `patient_registration_screen.dart`.
- **Missing**: entire category. → **Phase 7**: single `form` component whose `fields[]` drive generic field widgets; field types map to Flutter input types; `file` field type wraps `DocumentService.pickForPatient`. Standalone field components only needed if forms are composed from separate components — decision: fields live *inside* `form` only (safer state handling).

### Advanced (conditional, repeater, expansion, stepper, chart, filter_panel, search_field, pagination, confirmation_dialog)
- **Missing**: all. Priority for target screens:
  - `conditional` (visibility by state/feature) — cheap, high value.
  - `filter_panel`/`search_field` — needed if patients list is rebuilt in JSON.
  - `confirmation_dialog` — logic stays as registered `confirm_*` actions, not a component.
  - `chart`, `repeater`, `pagination` — defer (no current UI uses them).

## 3. Component versioning / compatibility
- No component schema versions exist. Config has `schemaVersion` (1–2) only.
- Unknown component today = silent text fallback (violates "reject unsupported types safely / do not silently render incorrect layouts").
- **Plan**: registry-based lookup; unknown type → render `error_state`-style diagnostic box (non-crashing) and report via validator; validator rejects configs referencing unregistered types when strict mode is on.

## 4. Registry design (to implement, extends existing renderer — no second renderer)
- `ComponentRegistry.register(type, builder)` called once at startup with all built-ins.
- Builder signature receives shared `RenderContext` (config, screen state, repository handle, action runner, child-builder) — enables nesting and data binding without duplicated styling code.
- Existing 11 builders move into registry unchanged (behavior preserved).
- Validation asks the registry — single source of truth for supported types.

## 5. Styling properties required for "no screen-specific Dart styling"
Common props to standardize on every component: `color`, `backgroundColor`, `paddingDp`, `marginDp`, `cornerRadiusDp`, `borderColor`, `visible`, `feature`, `align`, `sizeDp`, `weight`. ALSEFA defaults always come from `Palette` so JSON omits them unless overriding.
