<div align="center">
  <img src="docs/img/FrozenEngineLogo.png" width="620" alt="Frozen Engine logo">
  <h1>Friday Night Funkin': Frozen Engine</h1>
  <p>A Psych Engine 1.0.4 fork built around <b>custom charts</b>, a rebuilt <b>Freeplay</b>, and everyday quality-of-life.</p>

  <p>
    <a href="https://github.com/TieGao/FNF-FrozenEngine/releases/latest"><b>Download</b></a>
    &nbsp;·&nbsp;
    <a href="docs/tutorials/README-EN.md"><b>Tutorials</b></a>
    &nbsp;·&nbsp;
    <a href="docs/BUILDING.md"><b>Build from source</b></a>
    &nbsp;·&nbsp;
    <a href="README-ZH.md">中文</a>
  </p>

  <p>
    <img src="https://img.shields.io/github/v/release/TieGao/FNF-FrozenEngine?label=version" alt="version">
    <img src="https://img.shields.io/badge/base-Psych%201.0.4-8a2be2" alt="Psych 1.0.4">
    <img src="https://img.shields.io/badge/platform-Windows%20%7C%20Linux%20%7C%20macOS%20%7C%20Android-lightgrey" alt="platforms">
  </p>
</div>

---

Hey, I'm TieGao (Ice_Axe), the creator of Frozen Engine (FE). This started as a personal playground for fixes and features I wanted while playing and modding Psych Engine, and it grew into a full engine. Some features are inspired by other engines and Lua mods I enjoy — credit goes to them.

**If you already know Psych Engine, you already know FE.** The `mods/` layout, the Lua/HScript API, the chart editor, the menus — all carried over. FE layers a lot of optimization and interface work on top of Psych. Hope you like it.

> [!NOTE]
> Android build lives in a separate repository: **[FNF-FrozenEngine-Mobile](https://github.com/TieGao/FNF-FrozenEngine-Mobile)**. It needs an extra data-pack step on first launch — see [Mobile data packs](docs/tutorials/mobile-data-EN.md).

## Quick start

1. Grab the latest release for your OS from [Releases](https://github.com/TieGao/FNF-FrozenEngine/releases/latest).
2. Extract it into any folder you'll be able to find again (make sure it's ez to find).
3. Run `FrozenEngine.exe` (or the binary for your platform).

The release ships with the base game. The four extra packs (Erect, PicoMix, BFMix, Collab) are separate downloads. How to install them: **[Custom charts and content](docs/tutorials/content-packs-EN.md)**.

Want to compile it yourself? Follow [docs/BUILDING.md](docs/BUILDING.md).

## What FE adds over Psych

| Area | What you get |
| --- | --- |
| **Custom charts** | Drop a folder into `content/CustomCharts/` and the song shows up in Freeplay — no mod, no pack, no restart. |
| **Content packs** | Official extra song sets (Erect / PicoMix / BFMix / Collab) install by extracting one zip, and toggle in-game without a restart. |
| **Freeplay** | Rebuilt from scratch: source filter (Vanilla / Mods / CustomCharts), search, album & character art, difficulty stars, play ranks, built-in music player. |
| **Story Mode** | Reworked week menu, per-week scores across difficulties, and full-week replays. |
| **Replays** | Record and replay runs, browse them from Freeplay. |
| **Performance** | Reworked texture/memory management, GPU caching, an experimental **Unlimited FPS** mode, and an idle FPS saver. |
| **Quality of life** | Keyboard viewer with a color palette, Win10-style settings, per-mod settings pages, note hold covers, ms text, combo stacking. |
| **Editors** | Chart import from common rhythm-game formats, multi-key notes, a stronger waveform, chart source picker. |

Screenshots, from the current build:

<p align="center">
  <img src="docs/img/MainMenu.png" width="48%" alt="Main menu">
  <img src="docs/img/greatFreeplay.png" width="48%" alt="Freeplay">
</p>
<p align="center">
  <img src="docs/img/replay.png" width="48%" alt="Replays">
  <img src="docs/img/source-filter.png" width="48%" alt="Freeplay source filter">
</p>
<p align="center">
  <img src="docs/img/chart.png" width="48%" alt="Chart editor">
  <img src="docs/img/Skins.png" width="48%" alt="HUD options">
</p>

## Songs and content

`content/` holds songs, one folder per category:

| Folder | What goes in it |
| --- | --- |
| `CustomCharts/` | **Your own charts.** One folder per category, one per song — they show up in Freeplay under *CustomCharts*. |
| `VanillaSongs/` | Our official extra packs: Erect, PicoMix, BFMix, Collab. As easy to install as a mod. |
| `NMVMODS/` | NightmareVision mods, on the NMV build only. One mod per folder. |

A custom chart is just three files:

```text
content/CustomCharts/<category>/<song>/
├─ <song>.json      # chart
├─ Inst.ogg         # instrumental
└─ Voices.ogg       # vocals
```

Full rules, audio aliases and the NMV pack layout: **[Custom charts and content](docs/tutorials/content-packs-EN.md)**.

## Documentation

| Document | For |
| --- | --- |
| [Tutorial index](docs/tutorials/README-EN.md) | Start here |
| [Getting started](docs/tutorials/getting-started-EN.md) | Install, first launch, menus, installing mods |
| [Custom charts and content](docs/tutorials/content-packs-EN.md) | Adding your own charts, installing the extra packs, NMV mods |
| [Mobile data packs](docs/tutorials/mobile-data-EN.md) | Android first-launch data import (BootData) |
| [Building](docs/BUILDING.md) | Compiling from source |
| [Engine API guide](docs/DevelopDocs/engine-api-guide.md) | Internals and extension points |

Chinese versions of the tutorials sit next to each English file as `*-ZH.md`.

## Modding

- Lua and HScript (Iris) scripting, same entry points as Psych.
- Mods go in `mods/`, ordered by `modsList.txt` — the in-game Mods menu handles both.
- Per-mod settings appear in Options once a mod registers them.

## Credits

Frozen Engine is a fork of [Psych Engine](https://github.com/ShadowMario/FNF-PsychEngine) by Shadow Mario. Friday Night Funkin' is by [FunkinCrew](https://github.com/FunkinCrew/Funkin).

**Psych Engine**
* Shadow Mario — main programmer and head of Psych Engine
* Riveren — main artist/animator

**Psych special thanks**
* bbpanzu — ex-team member (programmer)
* crowplexus — HScript Iris, Input System v3, and other PRs
* Kamizeta — creator of Pessy, Psych Engine's mascot
* MaxNeton — loading screen easter egg artist/animator
* Keoiki — note splash animations and Latin alphabet
* SqirraRNG — crash handler and base code for the chart editor's waveform
* EliteMasterEric — runtime shaders support and other PRs
* MAJigsaw77 — .MP4 video loader library (hxvlc)
* iFlicky — composer of Psync, Tea Time and some sound effects
* KadeDev — chart editor fixes and other PRs
* superpowers04 — Lua JIT fork
* CheemsAndFriends — creator of FlxAnimate
* Ezhalt — Pessy's easter egg jingle
* MaliciousBunny — video for the Final Update

**Frozen Engine**
* TieGao (Ice_Axe) — creator and maintainer
* Everyone who reported bugs, sent charts and put up with the experimental builds

---

*JUST ENJOY THE ENGINE LOL <3*
