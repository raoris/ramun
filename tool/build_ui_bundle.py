#!/usr/bin/env python3
"""Assemble the signed remote UI bundle from the bundled JSON assets.

Source of truth: flutter/assets/json/*.json
Output:          config/ui.json  (signed by CI into config/ui.sig)
"""
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[1]
ASSETS = ROOT / "flutter" / "assets" / "json"
OUT = ROOT / "config" / "ui.json"


def load(path):
    with path.open(encoding="utf-8") as handle:
        return json.load(handle)


def main():
    theme = load(ASSETS / "theme.json")
    roles_doc = load(ASSETS / "roles.json")
    nav_doc = load(ASSETS / "navigation.json")
    index = load(ASSETS / "screens.json")

    screens = {}
    for screen_id in index.get("screens", []):
        path = ASSETS / "screens" / f"{screen_id}.json"
        if not path.exists():
            raise SystemExit(f"missing screen file: {path}")
        screens[str(screen_id)] = load(path)

    shell = load(ASSETS / "shell.json") if (ASSETS / "shell.json").exists() else {"header": [{"type": "brandLockup"}, {"type": "contextLine"}], "showDock": True}

    bundle = {
        "version": index.get("version", 1),
        "schemaVersion": index.get("schemaVersion", 1),
        "meta": {"app": "alsefa", "engine": "stark-json", "compat": "1.x"},
        "theme": theme,
        "roles": roles_doc.get("roles", []),
        "navigation": nav_doc,
        "shell": shell,
        "screens": screens,
    }

    OUT.parent.mkdir(parents=True, exist_ok=True)
    with OUT.open("w", encoding="utf-8") as handle:
        json.dump(bundle, handle, ensure_ascii=False, indent=2)
        handle.write("\n")
    print(f"wrote {OUT} ({len(screens)} screens)")


if __name__ == "__main__":
    main()
