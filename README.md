# Stwdiu Official Plugins

Official plugin registry for [Stwdiu](https://github.com/twdoor/stwdiu).

Users can enable **Settings → Plugins → Official plugins** inside Stwdiu (Linux, Windows, and Android) to browse, install, update, and remove plugins directly from this repository with SHA-256 verification.

## Available Plugins

| Folder | ID | Version | Description |
| --- | --- | --- | --- |
| [`plugins/kanban`](plugins/kanban) | `official.kanban` | `1.0.0` | Interactive drag-and-drop Kanban boards saved per vault, with custom columns, priority tags, and 1-click vault chapter/document import. |
| [`plugins/canvas`](plugins/canvas) | `official.canvas` | `1.0.0` | GPU-accelerated infinite whiteboard and branching mind maps saved per vault, with sticky notes, shapes, connectors, freehand pen, and vault doc import. |
| [`plugins/export-styles`](plugins/export-styles) | `official.export-styles` | `1.0.0` | Six print & eBook layouts for PDF/EPUB export: A5 Pocket Book, B5 Monograph, Pocket Chapbook, Academic Thesis (A4), Two-Column Magazine (A4), and Large Print (A4). |
| [`plugins/theme-pack`](plugins/theme-pack) | `official.theme-pack` | `1.0.0` | Six curated color palettes (Sepia Study, Nordic Night, Forest Ink, Rosé Pine, Warm Paper, Nordic Paper) selectable from Settings → Appearance → Theme. |
| [`plugins/writing-sprints`](plugins/writing-sprints) | `official.writing-sprints` | `1.0.0` | Pomodoro focus timer side panel & tracker page, live sprint word counter, and vault word goal pacing. |

## Adding or Updating a Plugin

1. Add or edit a plugin folder under `plugins/<slug>/` with a valid `plugin.toml` (`version = 2` recommended).
   - Use an `official.<slug>` plugin ID (note `twome.*` and `stwdiu.*` are reserved for built-in templates).
   - Set `plugin_version` (e.g. `"1.0.0"`), bump it whenever you ship changes so Stwdiu detects updates.
   - Keep all files inside the plugin folder self-contained (relative paths only, no symlinks).
2. Regenerate [`registry.json`](registry.json) with SHA-256 file hashes:
   ```bash
   python3 scripts/build-registry.py
   ```
3. Verify everything matches before committing:
   ```bash
   python3 scripts/build-registry.py --check
   ```

## How Stwdiu Installs From This Repository

When **Official plugins** is toggled on in **Settings → Plugins**, Stwdiu fetches:

```text
https://raw.githubusercontent.com/twdoor/stwdiu-plugins/main/registry.json
```

When you click **Install** or **Update**, Stwdiu downloads each listed file into a staging directory, verifies every file's SHA-256 digest against `registry.json`, validates the plugin manifest and Lua script in isolation, and atomically installs it into your global `plugins/` directory.
