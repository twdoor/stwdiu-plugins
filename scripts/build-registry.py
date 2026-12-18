#!/usr/bin/env python3
"""Generate or verify registry.json for official Stwdiu plugins."""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLUGINS_DIR = ROOT / "plugins"
REGISTRY_PATH = ROOT / "registry.json"
REPO_URL = "https://github.com/twdoor/stwdiu-plugins"

FOLDER_RE = re.compile(r"^[a-z0-9][a-z0-9_-]*$")
SEGMENT_RE = re.compile(r"^[a-z][a-z0-9_-]*$")
ALLOWED_PERMISSIONS = {"vault.read", "vault.write", "editor.write"}
ALLOWED_SECTION_LAYOUTS = {
    "card",
    "fields",
    "grid",
    "callout",
    "checklist",
    "banner",
    "quote",
    "collapsed",
}
ALLOWED_SECTION_TONES = {"neutral", "accent", "success", "warning", "danger"}
MAX_FILE_BYTES = 2 * 1024 * 1024
MAX_PLUGIN_BYTES = 8 * 1024 * 1024


def valid_plugin_id(plugin_id: str) -> bool:
    if not plugin_id or plugin_id.startswith("twome.") or plugin_id.startswith("stwdiu."):
        return False
    return all(SEGMENT_RE.match(seg) for seg in plugin_id.split("."))


def capability_summary(manifest: dict) -> list[str]:
    version = manifest.get("version", 1)
    parts: list[str] = []
    if version == 1:
        parts.append("1 template")
        return parts

    def add_count(items: list, singular: str, plural: str) -> None:
        n = len(items)
        if n == 1:
            parts.append(f"1 {singular}")
        elif n > 1:
            parts.append(f"{n} {plural}")

    add_count(manifest.get("templates", []), "template", "templates")
    add_count(manifest.get("commands", []), "command", "commands")
    add_count(manifest.get("views", []), "view", "views")
    add_count(manifest.get("blocks", []), "block", "blocks")
    add_count(manifest.get("themes", []), "theme", "themes")
    add_count(manifest.get("export_templates", []), "export style", "export styles")
    hooks = manifest.get("hooks", {})
    if any(hooks.get(k) for k in ("on_open", "on_save", "on_create")):
        parts.append("hooks")
    if manifest.get("entry"):
        parts.append("Lua")
    return parts


def collect_plugin(folder: Path) -> dict:
    slug = folder.name
    if not FOLDER_RE.match(slug):
        raise ValueError(f"Invalid plugin folder name: {slug}")

    manifest_path = folder / "plugin.toml"
    if not manifest_path.is_file():
        raise ValueError(f"{slug}: missing plugin.toml")

    manifest = tomllib.loads(manifest_path.read_text(encoding="utf-8"))
    manifest_version = int(manifest.get("version", 1))
    if manifest_version not in (1, 2):
        raise ValueError(f"{slug}: unsupported manifest version {manifest_version}")

    plugin_id = str(manifest.get("id", "")).strip()
    if not valid_plugin_id(plugin_id):
        raise ValueError(f"{slug}: invalid or reserved plugin id {plugin_id!r}")

    name = str(manifest.get("name", "")).strip()
    if not name:
        raise ValueError(f"{slug}: missing plugin name")

    permissions = list(manifest.get("permissions", []))
    for perm in permissions:
        if perm not in ALLOWED_PERMISSIONS:
            raise ValueError(f"{slug}: unknown permission {perm!r}")

    for tpl in manifest.get("templates", []):
        style_rel = tpl.get("style")
        if style_rel:
            style_path = folder / style_rel
            if not style_path.is_file():
                raise ValueError(f"{slug}: missing template style {style_rel}")
            style_doc = tomllib.loads(style_path.read_text(encoding="utf-8"))
            for sec_name, sec in style_doc.get("sections", {}).items():
                layout = sec.get("layout")
                if layout and layout not in ALLOWED_SECTION_LAYOUTS:
                    raise ValueError(f"{slug}: invalid layout {layout!r} in section {sec_name!r}")
                tone = sec.get("tone")
                if tone and tone not in ALLOWED_SECTION_TONES:
                    raise ValueError(f"{slug}: invalid tone {tone!r} in section {sec_name!r}")

    files: list[dict] = []
    total_bytes = 0
    for path in sorted(folder.rglob("*")):
        if path.is_dir():
            continue
        if path.is_symlink():
            raise ValueError(f"{slug}: symlinks are not allowed ({path})")
        rel = path.relative_to(folder)
        if any(part.startswith(".") for part in rel.parts):
            continue
        data = path.read_bytes()
        if len(data) > MAX_FILE_BYTES:
            raise ValueError(f"{slug}: {rel.as_posix()} exceeds {MAX_FILE_BYTES} bytes")
        total_bytes += len(data)
        if total_bytes > MAX_PLUGIN_BYTES:
            raise ValueError(f"{slug}: total size exceeds {MAX_PLUGIN_BYTES} bytes")
        files.append(
            {
                "path": rel.as_posix(),
                "sha256": hashlib.sha256(data).hexdigest(),
                "size": len(data),
            }
        )

    entry = {
        "id": plugin_id,
        "folder": slug,
        "name": name,
        "description": str(manifest.get("description", "")).strip(),
        "author": manifest.get("author"),
        "plugin_version": manifest.get("plugin_version"),
        "manifest_version": manifest_version,
        "min_app_version": manifest.get("min_app_version", "0.8.0"),
        "icon": manifest.get("icon"),
        "permissions": permissions,
        "capabilities": capability_summary(manifest),
        "files": files,
    }
    return {k: v for k, v in entry.items() if v is not None}


def build_registry() -> dict:
    if not PLUGINS_DIR.is_dir():
        raise ValueError(f"Missing plugins directory: {PLUGINS_DIR}")
    entries: list[dict] = []
    seen_ids: set[str] = set()
    for folder in sorted(PLUGINS_DIR.iterdir()):
        if not folder.is_dir() or folder.name.startswith("."):
            continue
        entry = collect_plugin(folder)
        if entry["id"] in seen_ids:
            raise ValueError(f"Duplicate plugin id: {entry['id']}")
        seen_ids.add(entry["id"])
        entries.append(entry)
    return {
        "version": 1,
        "repository": REPO_URL,
        "plugins": entries,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check",
        action="store_true",
        help="Exit non-zero if registry.json is missing or out of date.",
    )
    args = parser.parse_args()

    rendered = json.dumps(build_registry(), indent=2, ensure_ascii=False) + "\n"
    if args.check:
        if not REGISTRY_PATH.is_file():
            print("registry.json does not exist. Run scripts/build-registry.py", file=sys.stderr)
            return 1
        current = REGISTRY_PATH.read_text(encoding="utf-8")
        if current != rendered:
            print("registry.json is out of date. Run scripts/build-registry.py", file=sys.stderr)
            return 1
        print(f"registry.json is valid and up to date ({len(json.loads(rendered)['plugins'])} plugins).")
        return 0

    REGISTRY_PATH.write_text(rendered, encoding="utf-8")
    print(f"Wrote {REGISTRY_PATH} ({len(json.loads(rendered)['plugins'])} plugins).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
