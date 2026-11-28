# Getting Started

If you have played Psych Engine before, nothing here will surprise you. This page is the short version: get the game running, find your way around the menus, and install a mod without breaking anything.

## Installing

### From a release (recommended)

1. Open the [Releases](https://github.com/TieGao/FNF-FrozenEngine/releases/latest) page.
2. Download the archive for your platform:

   | Platform | File |
   | --- | --- |
   | Windows | `FrozenEngine-Windows.zip` |
   | Linux | `FrozenEngine-Linux.zip` |
   | Linux ARM64 | `FrozenEngine-Linux-arm64.zip` |
   | macOS Intel | `FrozenEngine-macOS-x86_64.zip` |
   | macOS Apple Silicon | `FrozenEngine-macOS-arm64.zip` |

3. Extract it to a folder you can write to. **Avoid `C:\Program Files`** — the game writes saves, logs and list files next to itself.
4. Run the executable:

   ```text
   Windows: FrozenEngine.exe
   Linux:   ./FrozenEngine
   macOS:   FrozenEngine.app
   ```

There is no installer and nothing is written to the registry. To uninstall, delete the folder. Saves live in your system's application data directory, not in the game folder.

> [!NOTE]
> macOS builds are unsigned. On first launch, right-click the app and choose **Open** instead of double-clicking, or allow it in System Settings → Privacy & Security.

### Building from source

See [docs/BUILDING.md](../BUILDING.md). You need Haxe 4.3.4+, and on Windows, Visual Studio 2022 with the C++ workload. Allow 15–30 minutes for the first build.

### Android

The Android build is a separate repository: [FNF-FrozenEngine-Mobile](https://github.com/TieGao/FNF-FrozenEngine-Mobile). It needs an extra data import step on first launch — see [Mobile data packs](mobile-data-EN.md).

## What you get on first launch

The game creates a few files next to the executable the first time it runs:

```text
FrozenEngine.exe
assets/              # engine assets (do not edit)
content/             # song packs and custom charts
mods/                # your mods
contentList.txt      # category and pack toggles
modsList.txt         # mod load order and enabled state
logs/                # runtime logs
```

You normally never edit `contentList.txt` or `modsList.txt` by hand — the in-game menus do it for you.

## Menus

The main menu has four entries plus Options:

![Main menu](../img/MainMenu.png)

| Entry | What it does |
| --- | --- |
| **Story Mode** | Play weeks in order. Week scores are tracked per difficulty, and finished weeks can be replayed as a full run. |
| **Freeplay** | Pick any song. Source filter on the left: *Vanilla* (base weeks + content packs), *Mods*, *CustomCharts*. |
| **Mods** | Two tabs: **MODS** for `mods/`, **CONTENT** for `content/`. Toggle, reorder, open each mod's settings. |
| **Credits** | Credits and links. |
| **Options** | Everything else: gameplay, graphics, language, keybinds, note colors, HUD. |

### Keys

Default bindings, all rebindable in Options → Controls:

| Action | Keyboard |
| --- | --- |
| Menu navigation | Arrow keys or W A S D |
| Confirm | Enter |
| Back | Esc or Backspace |
| Pause (in song) | Enter or Esc |
| Notes (4K) | W A S D or ↑ ← ↓ → |

Note keys and menu keys are separate bindings even though they share defaults, so remapping one does not break the other. 5K–9K charts get their own key rows in Options → Controls.

### Options worth knowing about

- **Language** — English, Português (BR), 简体中文, 繁體中文. Changing it does not restart the game.
- **Downscroll / Middlescroll** — under Gameplay.
- **Note offset / Combo offset** — fine-tune timing here rather than in your head.
- **GPU caching** — under Graphics. Leave it on unless you are debugging missing textures.
- **Unlimited FPS** — experimental. Removes the framerate cap and turns off vsync; only enable it if your display handles the tearing. **Idle FPS Saver** next to it lowers the framerate when you stop pressing keys, which is usually the better trade on laptops.
- **Keyboard viewer colors** — Customize → Keyboard, with a color picker for the four lanes.

![Options](../img/Options.png)

Settings are saved immediately. There is no Apply button.

## Installing mods

1. Put the mod folder into `mods/`:

   ```text
   mods/
   └─ MyMod/
      ├─ data/
      ├─ images/
      ├─ songs/
      └─ scripts/
   ```

   The folder name is the mod's identity. Don't rename it after enabling it.

2. Launch the game, open **Mods**, stay on the **MODS** tab.
3. Use the toggle to enable it. A restart prompt appears — **mods are mounted at startup, so a restart is required.**
4. After restarting, the mod's songs appear in Freeplay under the *Mods* source, and its settings (if any) appear in Options.

![Mods menu](../img/ModsMenu.png)

Load order matters: mods higher in `modsList.txt` win when two mods override the same file. Use the move buttons in the Mods menu to reorder, then restart.

### Mods vs content

- A **mod** lives in `mods/`, overrides engine assets, and can hook into songs, characters and stages — restart to apply.
- **Content** lives in `content/`: your own charts in `CustomCharts/`, the official extra packs in `VanillaSongs/`, NMV mods in `NMVMODS/`. No restart, and nothing outside its own folder is overridden.

If a download is laid out like a mod (`scripts/`, `data/`, replacement images), it's a mod. If it's a song folder holding a chart and audio, it's a custom chart. See [Custom charts and content](content-packs-EN.md) for the full rules.

## Saves

Saves, scores, replays and settings live in the system application data directory:

```text
Windows: %APPDATA%\ShadowMario\FrozenEngine\
Linux:   ~/.local/share/ShadowMario/FrozenEngine/
macOS:   ~/Library/Application Support/ShadowMario/FrozenEngine/
```

Deleting that folder resets everything: scores, week progress, settings, replays and unlocked content. Back it up before switching builds if you care about your scores.

Replays are stored separately from the save file and are deliberately kept out of reach of the game folder on mobile builds.

## When something goes wrong

1. Check `logs/` next to the executable — the last lines usually name the missing file or the failing script.
2. If the game crashes on startup after adding a mod, remove that mod folder and retry. A broken mod fails at mount time, before the main menu.
3. If charts load but audio doesn't, verify file names against [the naming table](content-packs-EN.md#chart-naming-reference).
4. For a black screen with sound, disable GPU caching in Options → Graphics and restart.

Bug reports are welcome at [Issues](https://github.com/TieGao/FNF-FrozenEngine/issues) — include the log and your OS.
