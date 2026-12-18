# Stwdiu Official Plugins

Official plugin registry for [Stwdiu](https://github.com/twdoor/stwdiu).

Users can enable **Settings → Plugins → Official plugins** inside Stwdiu (Linux, Windows, and Android) to browse, install, update, and remove plugins directly from this repository with SHA-256 verification.

## Available Plugins

| Folder | ID | Version | Description |
| --- | --- | --- | --- |
| [`plugins/kanban`](plugins/kanban) | `official.kanban` | `1.2.0` | Create Markdown boards, edit cards in place and drag them between lists. |
| [`plugins/canvas`](plugins/canvas) | `official.canvas` | `1.2.0` | Whiteboard and mind map templates with native editing and vault imports. |
| [`plugins/export-styles`](plugins/export-styles) | `official.export-styles` | `1.0.0` | Six print & eBook layouts for PDF/EPUB export: A5 Pocket Book, B5 Monograph, Pocket Chapbook, Academic Thesis (A4), Two-Column Magazine (A4), and Large Print (A4). |
| [`plugins/theme-pack`](plugins/theme-pack) | `official.theme-pack` | `1.0.0` | Six curated color palettes (Sepia Study, Nordic Night, Forest Ink, Rosé Pine, Warm Paper, Nordic Paper) selectable from Settings → Appearance → Theme. |
| [`plugins/writing-sprints`](plugins/writing-sprints) | `official.writing-sprints` | `1.2.0` | One writing panel with a timer, live word count, goal and session history. |

## Using the interactive plugins

The 1.2 testing builds require Stwdiu 0.9.0-pre.2. Boards, whiteboards and mind maps are now documents. There is no migration from the old plugin stores.

### Kanban

Choose **New Kanban board** to create a board. **Tools → Kanban** opens your most recent board or prompts for a name if this is your first. Use the sidebar to switch boards.

- Click **Add a card** in a list and type a title. Press **Enter** to save or **Esc** to cancel.
- Click a card to edit its title and note. Append a tag like `#Draft` or link a document with `[[Prologue]]`.
- Check a task to mark it complete. Drag it to reorder or change lists. The arrows in the editor save the card and move it one list left or right.
- Click a list heading to rename it. Only empty lists can be deleted.

The file uses `##` headings for lists, Markdown tasks for cards and a two-space indent for a single line of notes. You can read it in any Markdown editor.

### Canvas

Choose **New Whiteboard** or **New Mind map**. Each document stores its drawing in a fenced `stwdiu-canvas` JSON block, and **Import** searches vault documents without leaving the drawing.

- **Whiteboard**: Use single-key tools (**V** Select, **H** Pan, **N** Note, **R** Rect, **D** Diamond, **O** Ellipse, **A** Arrow/Connect, **L** Line, **P** Draw, **T** Text, **E** Eraser, **Q** Lock tool). Hold **Space** or middle-drag to pan, **Ctrl+scroll** to zoom, **Ctrl+Z** / **Ctrl+Shift+Z** to undo/redo, and **Ctrl+D** to duplicate. Dragging an arrow between two shapes creates a live connector; double-click any shape, note, link, or empty space to write.
- **Mind map**: Double-click a topic to rename it, **Tab** adds a child, **Enter** adds a sibling, and **Delete** removes a selected branch.

### Writing Sprints

Open a draft and choose **Sprints → Start sprint**. The timer and word counter start together. Pause stops both, and the timer shows overtime until you choose **Finish**. The next break starts automatically. Open **History** in the same panel to review sessions. Word totals cover plain text drafts and exclude template documents.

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
