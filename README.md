# Stwdiu Official Plugins

Official plugin registry for [Stwdiu](https://github.com/twdoor/stwdiu).

Users can enable **Settings → Plugins → Official catalog** inside Stwdiu (Linux, Windows, and Android) to browse, install, update, and remove plugins directly from this repository with SHA-256 verification.

## Available Plugins

| Folder | ID | Version | Description |
| --- | --- | --- | --- |
| [`plugins/kanban`](plugins/kanban) | `official.kanban` | `1.2.2` | Create Markdown boards, edit cards in place and drag them between lists. |
| [`plugins/canvas`](plugins/canvas) | `official.canvas` | `1.2.2` | Whiteboard and mind map templates with native editing and vault imports. |
| [`plugins/export-styles`](plugins/export-styles) | `official.export-styles` | `1.0.0` | Six print & eBook layouts for PDF/EPUB export: A5 Pocket Book, B5 Monograph, Pocket Chapbook, Academic Thesis (A4), Two-Column Magazine (A4), and Large Print (A4). |
| [`plugins/theme-pack`](plugins/theme-pack) | `official.theme-pack` | `1.0.0` | Six curated color palettes (Sepia Study, Nordic Night, Forest Ink, Rosé Pine, Warm Paper, Nordic Paper) selectable from Settings → Appearance → Theme. |
| [`plugins/writing-sprints`](plugins/writing-sprints) | `official.writing-sprints` | `1.2.0` | One writing panel with a timer, live word count, goal and session history. |

## Using the interactive plugins

Use Stwdiu 0.9.0-pre.4 or later for the touch gestures, inline editors and links below. Updating the plugin registry alone won’t update the app’s native controls. Boards, whiteboards and mind maps are now documents. There is no migration from the old plugin stores.

### Document links

Type `[[` in a card, note, list heading, whiteboard label or mind map topic to search your vault. Tap a suggestion, or use the arrow keys and press **Enter** or **Tab**. **Esc** dismisses suggestions. Use `[[Prologue|Opening]]` to show a different name. Finish editing, then tap **Opening** to follow the link. Tap outside the link to edit the item.

### Kanban

Choose **New Kanban board** to create a board. **Tools → Kanban** opens your most recent board or prompts for a name if this is your first. Use the sidebar to switch boards.

- Tap **Add a card** or a card’s title to type in place. Press **Enter** or tap outside to save. **Esc** cancels the edit.
- Tap a card to add a note. Append a tag like `#Draft` or link a document with `[[Prologue]]` in the title.
- Tap the circle to check off a task. Swipe to scroll. Press and hold a card to drag it, or drag directly with a mouse.
- Drop a card between tasks to reorder it, over another list to move it, or on the trash icon in the bottom corner to delete it.
- Tap a list heading to rename it. Only empty lists can be deleted.

The file uses `##` headings for lists, Markdown tasks for cards and a two-space indent for a single line of notes. You can read it in any Markdown editor.

### Canvas

Choose **New Whiteboard** or **New Mind map**. Each document stores its drawing in a fenced `stwdiu-canvas` JSON block, and **Import** adds vault documents as linked notes or topics.

- On a **whiteboard**, swipe the tool strip to reveal more tools. Drag on empty space with Select to pan. Tap an object to select it, drag to move it, or tap the selection again to write.
- With a keyboard, use single-key tools (**V** Select, **H** Pan, **N** Note, **R** Rect, **D** Diamond, **O** Ellipse, **A** Arrow/Connect, **L** Line, **P** Draw, **T** Text, **E** Eraser, **Q** Lock tool). Hold **Space** or middle-drag to pan, **Ctrl+scroll** to zoom, **Ctrl+Z** / **Ctrl+Shift+Z** to undo/redo, and **Ctrl+D** to duplicate. Dragging an arrow between two shapes creates a live connector. Double-click any shape, note, link, or empty space to write.
- In a **mind map**, tap a selected topic to rename it. **Fit** brings all branches into view. **Tab** adds a child, **Enter** adds a sibling, and **Delete** removes a selected branch.

### Writing Sprints

Open a draft and choose **Sprints → Start sprint**. On a phone, tap the clock in the draft header to open the panel. The timer and word counter start together. Pause stops both, and the timer shows overtime until you choose **Finish**. The next break starts automatically. Open **History** in the same panel to review sessions. Word totals cover plain text drafts and exclude template documents.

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

When **Official catalog** is toggled on in **Settings → Plugins**, Stwdiu fetches:

```text
https://raw.githubusercontent.com/twdoor/stwdiu-plugins/main/registry.json
```

When you click **Install** or **Update**, Stwdiu downloads each listed file into a staging directory, verifies every file's SHA-256 digest against `registry.json`, validates the plugin manifest and Lua script in isolation, and atomically installs it into your global `plugins/` directory.
