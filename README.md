# Stwdiu Official Plugins

Official plugin registry for [Stwdiu](https://github.com/twdoor/stwdiu).

Users can enable **Settings → Plugins → Official plugins** inside Stwdiu (Linux, Windows, and Android) to browse, install, update, and remove plugins directly from this repository with SHA-256 verification.

## Available Plugins

| Folder | ID | Version | Description |
| --- | --- | --- | --- |
| [`plugins/story-studio`](plugins/story-studio) | `official.story-studio` | `1.0.2` | Scene templates with custom fields, Prose Inspector side panel, Story Dashboard, `timeline` & `progress` live Markdown blocks, commands, hooks, Sepia Study theme, and Chapbook export style. |
| [`plugins/character-sheet`](plugins/character-sheet) | `official.character-sheet` | `1.0.2` | Structured character dossier template with creation fields (role, age, goal, conflict) and styled overview, arc, background, and relationship sections. |
| [`plugins/worldbuilding-pack`](plugins/worldbuilding-pack) | `official.worldbuilding-pack` | `1.0.2` | Location and Faction templates with custom fields plus a live `callout` Markdown block and quick-insert command for lore notes. |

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
