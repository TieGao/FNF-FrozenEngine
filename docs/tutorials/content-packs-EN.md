# Custom Charts and Content

Everything the player can add without writing a mod lives under `content/`. This page covers the three categories, how to install a chart, where the official extra packs go, and how NMV mods work on the NMV build.

## Three categories, three purposes

`content/` is scanned at runtime. Its direct children are **categories**, not packs:

| Category | Purpose | Who uses it |
| --- | --- | --- |
| `CustomCharts/` | Player charts. One folder per category, one per song. | You |
| `VanillaSongs/` | Official extra song sets, built and released by us. | Us |
| `NMVMODS/` | NightmareVision mods. NMV build only. | NMV players |

Categories show up in the Mods menu's **CONTENT** tab, where each entry can be toggled on or off. Charts and packs are **not** mods: they don't override engine assets, and toggling them does not require a restart.

![CONTENT tab](img/content-tab.png)

## Custom charts

This is the part aimed at players: drop in a folder, get a song.

```text
content/CustomCharts/<category>/<song>/
├─ <song>.json      # chart, must match the folder name
├─ Inst.ogg         # instrumental
└─ Voices.ogg       # vocals
```

That's the minimum. Details:

- **Category** is any folder name. It becomes an entry in Freeplay's *CustomCharts* source. Group your songs however you like — by pack, by artist, by difficulty.
- **`<song>.json` must match the song folder name.** The loader pairs chart and audio by that name. `MySong/` with `mysong.json` won't load.
- **Audio aliases:** `Inst.ogg` or `audio.ogg` (osu default) for the instrumental; `Voices.ogg`, `vocals.ogg` or `vocal.ogg` for vocals.
- **Extra difficulties:** `<song>-<difficulty>.json`, lowercase, next to the base chart — e.g. `MySong-hard.json`. A lone `MySong.json` is treated as the default difficulty.
- **One song per folder.** Don't put two songs together, and don't leave the chart loose in the category folder.

Where it appears: Freeplay → source filter → **CustomCharts** → your category. Difficulty tabs come from the chart files you provided.

To hide a whole category without deleting it, toggle it in Mods → **CONTENT**.

## Official extra packs

The four extra packs are released **separately** from the engine, because they're large:

```text
FrozenEngine-Erect-extra.zip
FrozenEngine-PicoMix-extra.zip
FrozenEngine-BFMix-extra.zip
FrozenEngine-Collab-extra.zip
```

Extract an archive into the folder that contains the executable. Each one already carries its own `content/VanillaSongs/<Pack>/` path, so the result is:

```text
FrozenEngine.exe
content/
└─ VanillaSongs/
   ├─ Erect/
   ├─ PicoMix/
   └─ ...
```

That's all you need to do — you never touch the inside of a pack. Two things worth knowing:

- **PicoMix needs Erect.** Install both and keep both enabled, or PicoMix's stages and characters will be missing.
- **Freeplay location:** source filter → **Vanilla** → pick the pack, or **ALL VANILLA** for everything. Toggling happens in Mods → **CONTENT**, no restart.

If you extracted and the pack doesn't appear, you almost certainly ended up with `content/VanillaSongs/Erect/content/VanillaSongs/Erect/` — see the mistakes section.

### Pack versions

Each pack carries a `pack.json` at its root that states its own version and the minimum engine it needs:

```json
{
  "name": "Erect",
  "version": "1.0.0",
  "minEngineVersion": "0.6.12"
}
```

`version` is the pack version; `minEngineVersion` is the oldest engine that can run it (optional — omit it to skip the check).

Where to see it: Mods → **CONTENT** shows `v1.0.0` under the name on each card, and the detail panel on the right repeats it in the top-right corner as `v1.0.0   (engine >= v0.6.12)`. **If the running engine is older than the pack requires, that line turns red** — the pack moved ahead, or the engine did.

To update a pack, overwrite the whole folder: `pack.json` comes along and the version updates itself. Compare against the version on the release page to tell whether you're behind. Packs without a `pack.json` simply show no version line and skip the engine check — nothing breaks.

## NMV mods (NMV build)

On the NMV build, `content/NMVMODS/` holds NightmareVision mods, one folder per mod:

```text
content/NMVMODS/<mod>/
├─ meta.json              # { "name": "...", "description": "..." }
├─ data/weeks/*.json      # week definitions, NMV schema
├─ songs/<song>/          # Inst.ogg / Voices.ogg / data/normal.json / <song>.hx
├─ scripts/               # global scripts, loaded with PlayState
├─ stages/                # stage json / hx
└─ images|music|sounds|shaders|fonts|data/
```

Only `meta.json`, `songs/` and `data/weeks/` really matter at minimum — the rest is optional content the pack can reference.

**Installing one:** copy the mod's `content/<mod>/` tree from the NMV release into `content/NMVMODS/<mod>/`. It's the same layout, one level deeper. On Android you can also zip that tree (top level `content/NMVMODS/<mod>/`) and import it through BootData like any other data pack.

**Playing it:** Freeplay → source filter → **NMVMODS** → pick the pack. The entry only appears when at least one pack is installed, and the name shown comes from `meta.json`, not from the folder name. While a pack is selected, Freeplay lists only that pack's songs.

**Difficulty tabs** are collected from the charts inside the pack, not declared in the week file: every `songs/<song>/data/<difficulty>.json` (or `songs/<song>/<difficulty>.json`) becomes a tab, with the default difficulty first. Add a chart file and the tab appears.

Two limitations to be aware of:

- The whole pack is unlocked at once. NMV's Cosmicube / bean unlock system is not ported.
- Week JSON is converted on load (NMV's song tuple has an extra portrait field). Don't hand-edit week files to match what FE displays — edit them in NMV's format.

The reference implementation is the mobile repository's **`NMV-Features`** branch; desktop keeps its own NMV branch. The regular build doesn't include this category's wiring — `content/NMVMODS/` is just a placeholder there.

## Common mistakes

**Chart doesn't appear at all**

- Wrong depth: `content/CustomCharts/MySong/` (missing the category level).
- The chart is loose in the category folder instead of inside a song folder.

**Song is listed but won't start, or has no audio**

- Chart name and song folder name differ (`MySong/` + `mysong.json`).
- Audio isn't named `Inst` / `Voices` — `inst`, `Instrumental`, `Inst (1)` are all treated as different files.
- For extra difficulties: the file must be `<song>-<difficulty>.json`, all lowercase.

**Extra pack doesn't show up**

- You extracted twice: `content/VanillaSongs/Erect/content/VanillaSongs/Erect/`.
- You dropped only the pack's inner folders and lost the `content/VanillaSongs/` path.
- The pack is disabled — check Mods → **CONTENT**.

**PicoMix songs are broken**

- Erect is not installed, or is disabled.

**NMV pack doesn't appear**

- You're on the regular build. NMVMODS only works on the NMV build.
- The folder is one level short: `content/NMVMODS/songs/...` instead of `content/NMVMODS/<mod>/songs/...`.
- `meta.json` is missing or invalid — the pack is skipped when its name can't be read.

**Toggling does nothing**

- You're in the **MODS** tab, not **CONTENT**. Mods need a restart; content doesn't.
- `contentList.txt` is read-only, or the game sits in `Program Files`. Move it somewhere writable.

## Troubleshooting

- The game writes a log next to the executable; scanning problems are reported there before the main menu appears.
- Freeplay rescans `content/` on every entry, so you can add or remove a chart, go back to the main menu and re-enter without restarting.
- If one song is broken while the rest of the pack works, open the chart editor and load that chart directly — missing audio and malformed sections are reported more clearly there.
- Deleting `contentList.txt` resets every toggle to enabled on the next launch. It doesn't delete any files.
