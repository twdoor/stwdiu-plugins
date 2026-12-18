# Stwdiu Official Plugins

Official plugin registry for [Stwdiu](https://github.com/twdoor/stwdiu).

Users can enable **Settings → Plugins → Official plugins** inside Stwdiu (Linux, Windows, and Android) to browse, install, update, and remove plugins directly from this repository with SHA-256 verification.

## Available Plugins

| Folder | ID | Version | Description |
| --- | --- | --- | --- |
| [`plugins/kanban`](plugins/kanban) | `official.kanban` | `1.1.0` | Plan drafts in columns, search cards in List, or switch to Drag & drop to rearrange them. Import individual vault documents or all matching drafts. |
| [`plugins/canvas`](plugins/canvas) | `official.canvas` | `1.1.0` | Whiteboards and mind maps with notes, shapes, connectors, freehand drawing and vault imports that preserve existing work. |
| [`plugins/export-styles`](plugins/export-styles) | `official.export-styles` | `1.0.0` | Six print & eBook layouts for PDF/EPUB export: A5 Pocket Book, B5 Monograph, Pocket Chapbook, Academic Thesis (A4), Two-Column Magazine (A4), and Large Print (A4). |
| [`plugins/theme-pack`](plugins/theme-pack) | `official.theme-pack` | `1.0.0` | Six curated color palettes (Sepia Study, Nordic Night, Forest Ink, Rosé Pine, Warm Paper, Nordic Paper) selectable from Settings → Appearance → Theme. |
| [`plugins/writing-sprints`](plugins/writing-sprints) | `official.writing-sprints` | `1.1.0` | Pomodoro timer, live word counter, session history and progress toward a vault word goal. |

## Using the interactive plugins

- **Kanban** — Add a card under its destination column. Use **Add another** to keep the column and tag for the next card. **Edit** lets you change either one without dragging. Removing a column moves its cards to the first remaining column.
- **Infinite Canvas** — Use **Canvases** or **Maps** to switch, create or rename workspaces. **Import** adds up to 24 matching documents at a time. Use the whiteboard’s fit control or the mind map’s **Overview** to find off-screen items.
- **Writing Sprints** — **Start** controls the countdown. **Track words** starts an independent count across the vault’s texts. Choose **Finish & log** to save the net change, including any words removed. Pausing the timer leaves the counter running.

## Adding or Updating a Plugin

1. Add or edit a plugin folder under `plugins/<slug>/` with a valid `plugin.toml` (`version = 2` recommended).
   - Use an `official.<slug>` plugin ID (note `twome.*` and `stwdiu.*` are reserved for built-in templates).
   - Set `plugin_version` (e.g. `"1.0.0"`), bump it whenever you ship changes so Stwdiu detects updates.
   - Keep all files inside the plugin folder self-contained (relative paths only, no symlinks).
2. Regenerate [`registry.json`](registry.json) with SHA-256 file hashes:
   ```bash
   python3 scripts/build-registry.py
   ```
3. Check the registry and run the interactive plugin tests with Lua 5.4 or LuaJIT before committing.
   ```bash
   python3 scripts/build-registry.py --check
   lua scripts/test-plugins.lua
   ```

## How Stwdiu Installs From This Repository

When **Official plugins** is toggled on in **Settings → Plugins**, Stwdiu fetches:

```text
https://raw.githubusercontent.com/twdoor/stwdiu-plugins/main/registry.json
```

When you click **Install** or **Update**, Stwdiu downloads each listed file into a staging directory, verifies every file's SHA-256 digest against `registry.json`, validates the plugin manifest and Lua script in isolation, and atomically installs it into your global `plugins/` directory.
