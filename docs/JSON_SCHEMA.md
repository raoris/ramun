# JSON_SCHEMA.md — Remote Configuration Schema
Status: Phase 2 (initial). Schema version: **2**. Signed payload: `config/app_config.json`.

All remote configuration is ECDSA/RSA verified (`config/app_config.sig`) and then validated by
`ConfigValidator` before it may replace the last-known-good cache.

## Root object

| Key | Type | Required | Description |
|---|---|---|---|
| `schemaVersion` | int 1–2 | ✅ | Unsupported values reject the payload |
| `minimumAppVersion` | int ≥ 0 | ✅ | Below this build → "newer version available" snackbar |
| `theme` | object | ✅ | `mode: light\|dark`, `light`/`dark` palette objects |
| `features` | map<string,bool> | ✅ | Feature flags, gated per component via `feature` |
| `branding` | object | ✅ | appName, brand, subtitle |
| `header` | object | ✅ | brand, logo, title, subtitle, showNotification, notificationAction, heightDp |
| `banner` | object | ✅ | title, headline, body, image, action, heightDp, cornerRadiusDp, backgroundColor |
| `grid` | object | ✅ | columns, spacingDp, cornerRadiusDp, items[] |
| `navigation` | object | ✅ | startScreen, aliases{}, actions{} |
| `bottomNavigation` | object | ✅ | heightDp, items[] |
| `screens` | array | ✅ | Screen definitions (unique `id`) |
| `modules` | array | ⬜ Phase 2+ | Module metadata (see below) |

## Screen object

| Key | Type | Default | Description |
|---|---|---|---|
| `id` | string | — | Route id (unique) |
| `title` | string | "Alsefa" | Fallback title |
| `message` | string | "" | Fallback message |
| `icon` | string | ic_placeholder | Fallback icon |
| `actions` | ActionConfig[] | [] | Buttons on fallback view: `{label, action, style}` |
| `components` | Component[] | [] | Renderer output; non-empty → server-driven screen |
| `footer` | Component[] | [] | **New** — pinned below scroll area (e.g. profile Logout) |
| `padding` | `{top,bottom,horizontal}` | 16/24/16 | **New** — screen content insets |
| `maxWidth` | int | 960 | **New** — inner content max width; `0` = unconstrained (full width, e.g. home) |
| `centerX` | bool | false | **New** — horizontally center inner content |
| `spacingDp` | int | 12 | **New** — gap between consecutive components (home: 8) |
| `silent` | bool | false | **New** — render nothing (retired stub screens) |

## Navigation object

```json
"navigation": {
  "startScreen": "home",
  "aliases": { "treatment_management": "treatment_plans" },
  "actions": {
    "show_help":  { "type": "message", "value": "..." },
    "visit_website": { "type": "url", "value": "https://..." },
    "go_somewhere": { "type": "go", "target": "screen_id", "params": {} }
  }
}
```

- `type` ∈ `go | message | url | refresh | update_app | logout` (Phase 5+ adds `workflow`).
- Any action id not in `actions` falls through to implicit navigation (screen id).
- Alias chains are resolved cycle-safely before dispatch.

## Component object (base)

| Key | Type | Description |
|---|---|---|
| `type` | string | **Required.** Must be a registered type (Phase 2 list below) |
| `visible` | bool (default true) | Conditional visibility |
| `feature` | string | Visible only if `features[name]` is true |
| `action` | string | Tap action (validated against screens/aliases/actions) |
| `source` | `banner \| grid` | Merge top-level `banner`/`grid` section; **source wins** over component keys (inline copies kept as fallback for APKs < v1.0.75) |
| `responsiveColumns` | object | grid/stats: `{"1300":8,"900":6,"600":4}` — width≥key → columns, desc order, else `columns` |
| `color`, `backgroundColor`, `borderColor` | hex string | Palette overrides |
| `paddingDp`, `marginDp`, `cornerRadiusDp`, `sizeDp` | int | Layout/styling (Phase 4 standardization) |

**Registered types (19 built-ins):**
`heading, text, icon, banner, card, button, buttons, grid, list, divider, spacer, version, stats, container, row, field, progress, badge, image`
Unknown types **reject the payload** (safe fallback to last-known-good), including nested `children[]`.

**Notable component props:**
- `icon`: `circle`, `containerDp`, `background`, `borderColor`, `borderWidth`, `shadow` (avatar-style circle, e.g. profile)
- `heading`/`text`: `letterSpacing`; `heading` also `paddingDp` (bottom padding, e.g. 8 to match legacy section titles)
- `button`: `color`, `foregroundColor`, `borderColor`, `heightDp`, `cornerRadiusDp`, `fontSizeDp`, `weight`, `iconSizeDp`, `fullWidth`, `align` (all opt-in; absent → Material defaults)
- `grid`: `style: "tonal"` (FilledButton.tonal tiles, e.g. dashboard quick modules), `iconFor: "action"` (derive icon from action name via legacy `iconForAction` mapping), `aspectRatio`, plus merged `source` keys
- `list`: static `items[{title,subtitle,icon,action}]` **or** dynamic rows via `source` (data source id). Dynamic mode: `title`/`subtitle`/`icon` are templates resolved per row (e.g. `"title": "{{name}}"`), `search` (bool) adds a live filter field bound to `q_<source>`, plus `searchLabel`, `searchHint`, `emptyText`, `rowAction: {action, setForm:{formKey: template}}` (row tap → copy row values into the form → navigate), `rowActions: [{icon, action, confirm, confirmTitle, tooltip, setForm}]` (trailing icon buttons with optional confirm dialog)
- `row`: `children[]` (recursive components), `justify` (`start|center|end|spaceBetween|spaceAround|spaceEvenly`), `align` (`start|center|end`), `gapDp` (8); child `flex` (int > 0 → `Expanded`)
- `version`: shows `Version <PackageInfo.version>` (`package_info_plus`)
- `stats`: `data` (source id), `items[{label,value,labelSizeDp,valueSizeDp}]`, `columns`, `responsiveColumns`, `aspectRatio` (default 2.2), `spacingDp`, `loading` (progress card on first load while data is pending)
- `container`/`card`: `children[]` (recursive components — with `children` a card becomes a generic content box), `paddingDp` (card 14), `cornerRadiusDp`, `color`, `borderColor`, `spacingDp`; card also `titleSizeDp` and optional `icon` (omit → no avatar row)
- `divider`: `thicknessDp`, `indentDp`, `endIndentDp`
- `spacer`: `heightDp` (vertical, default 16) and/or `widthDp` (horizontal, row-safe)
- `field` (text input): **required** `bind` (form key), `label`, `hint`, `inputType` (`text|number|phone|email|password|date`), `required` (validation + `*` marker), `initial`, `multiline`
- `progress`: `value` (literal or `{{key}}` template), `max` (default 1 → value/max), `data` (source for templates), `style: circular`, `thicknessDp`, `label`, `backgroundColor`
- `badge` (status pill): `label`, `tone` (`primary|success|warning|danger|muted`), `color`, `backgroundColor`, `sizeDp`, `paddingHDp`, `paddingVDp`, `cornerRadiusDp`
- `image`: `url` (http) or `asset`, `heightDp`, `widthDp` (omit → stretch), `cornerRadiusDp`, `fit` (`cover|contain|fill`), `icon`/`iconSizeDp` (fallback), `align`

**Color tokens:** any `color`/`borderColor` may use `$primary $secondary $accent $surface $background $onSurface $onPrimary $muted $border` (theme palette, dark-mode safe) instead of a hex.

**Templates:** `text`/`heading`/`button` labels and `stats` values support `{{feature:name}}` (→ `configured`/`ready for integration`), `{{key}}` (from the component's `data` source map; doubles format as whole numbers when integral), `{{money:key}}` (→ `৳` + two decimals, identical to legacy `formatMoney`), and `{{form:key}}` (live value of a `field` bound to `key`).

**Data sources (registered in `ui.dart::_resolveData` + `RecordStore`):** `backup_status` → `{offline_mode, pending_sync}`, `dashboard_summary` → `{patients, todayVisits, todaySessions, completedSessions, documents, treatments, income, expenses, balance, pendingSync, …}`, and entity lists `patients`, `documents`, `visits`, `treatments`, `sessions`, `ledger` → `{items: [row, …]}` (search text from `q_<source>` form key; patient-owned entities scoped by the `patientId` form key). More sources are added as screens migrate.

**Actions:** built-ins now include `refresh_data` (invalidate data cache; nav action may set snackbar `value`), `clear_data` (confirm + wipe local DB) and `submit_form` (validates required `field` bindings of the current screen, then shows the nav action's `value`; form values persist for `{{form:key}}`).

## Swipe (module pager)

Any screen can become a horizontally swipeable module: a single reusable
Dart `PageView` engine (`swipe_pager.dart::ModulePager`) renders the
listed pages. Swipe direction works both ways (left↔right). Page order,
ids, visibility and enable/disable are pure JSON — add, remove or
reorder pages without rebuilding the APK (referenced screens must
already exist with components or be known screens).

```json
"swipe": {
  "enabled": true,
  "indicator": true,
  "pages": [
    {"screen": "patients_list", "visible": true},
    {"screen": "patient_registration"},
    {"screen": "reports", "visible": false}
  ]
}
```

| Key | Type | Description |
|---|---|---|
| `enabled` | bool (default true) | `false` → no swiping; first visible page renders statically |
| `indicator` | bool (default true) | Dots overlay at the bottom center of the pager |
| `indicatorBottomDp` | number (default 3) | Bottom offset of indicator overlay |
| `indicatorDotDp` | number (default 7) | Dot diameter |
| `indicatorGapDp` | number (default 4) | Touch-padding around each dot |
| `indicatorPaddingHDp` / `indicatorPaddingVDp` | number | Inner padding of indicator pill (defaults 10/6) |
| `indicatorBgOpacity` | number (0..1, default 0.92) | Indicator pill background opacity |
| `pages[].screen` | string | **Required.** Screen id rendered as that page |
| `pages[].visible` | bool (default true) | Hidden pages are skipped entirely |

Rules:
- Each module keeps its **own** page index (stored in the app shell), so
  switching modules and coming back restores the exact page.
- Each page keeps its **vertical scroll position** (`PageStorageKey`)
  and form state (shared `formData`) across page/module switches.
- Pages render **without their own swipe config** — pagers never nest.
- Unknown page screen ids are a validation **warning** (placeholder
  renders). Unknown component types remain hard errors.
- Zero config change for existing screens: no `swipe` key → no pager.

## Module object (Phase 2 schema, Phase 3 activation)

```json
"modules": [{
  "id": "schedule",
  "name": "Schedule & Appointment",
  "description": "",
  "version": 1,
  "icon": "ic_schedule",
  "enabled": true,
  "homeVisible": true,
  "screens": ["schedule", "appointments"],
  "actions": [],
  "dataSources": [],
  "events": [],
  "permissions": [],
  "dependsOn": ["patient_registration"],
  "minSchema": 1
}]
```

Validation rules:
- `id` unique, non-empty.
- `dependsOn` must reference existing modules (error).
- `minSchema` must not exceed payload `schemaVersion` (error).
- `screens`/`actions` referencing unknown ids → warning.
- Grid/nav items accept optional `"module": "<id>"`; visibility = `item.visible && module.enabled && module.homeVisible` (Phase 3).
- **Disabling a module never deletes data.**

## Validation & activation flow

```
fetch → ECDSA verify → ConfigValidator.validatePayload
      ├─ invalid → throw → keep last-known-good cache (invalid cache is dropped)
      └─ valid → parse → cache (etag) → activate
```

Blocking errors: malformed JSON, unsupported schema, duplicate/missing screen ids,
unknown component types, unknown action references, bad alias/action targets,
malformed module definitions, dangling `dependsOn`.
Warnings (non-blocking): unknown `feature` refs, unknown `module` refs, module screens/actions not found.

## Compatibility

- Older APK + newer config: rejected only if schema/component/action unknown → old config stays active.
- Newer APK + older config: defaults fill missing keys (all new keys optional).
