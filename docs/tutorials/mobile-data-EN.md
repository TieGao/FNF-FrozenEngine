# Mobile: Data Packs and BootData

Psych Engine Mobile used to bundle every asset inside the APK/IPA, then copy them out on first launch so they could be modified — which doubled the storage use. Frozen Engine moves the vanilla song data out of the APK and keeps only what's required to boot, so the app itself stays small.

That means you can ignore the base data entirely and play mods only. But if you want the vanilla songs — or Erect / PicoMix / BFMix / Collab — keep reading.

On desktop you only install the extra packs when you want them; the base game is already there.

## Why there is an extra step

| What | Where it lives | Who puts it there |
| --- | --- | --- |
| Engine assets (UI, fonts, shaders, touch controls) | data root | APK installs them automatically on first launch |
| Base game data (`assets/week2` and friends) | data root | **You**, via a data pack |
| Content packs (`content/VanillaSongs/*`) | data root | Optional, via a data pack |
| Mods (`mods/*`) | data root | Optional, via a zip or a file manager |

The marker the game checks is `assets/week2`. If that folder is missing, the main menu shows a notice and some songs will refuse to start.

![Missing base data notice](img/bootdata-notice.png)

## Which file to download

From the same release page as the APK:

| File | Contents | Size | Needed? |
| --- | --- | --- | --- |
| `FrozenEngine-mobile-base.zip` | Original game data, unpacked into `assets/` | ~450 MB | **Yes**, at least once |
| `FrozenEngine-Erect-extra.zip` | `content/VanillaSongs/Erect` | ~250 MB | Optional |
| `FrozenEngine-PicoMix-extra.zip` | `content/VanillaSongs/PicoMix` (needs Erect) | ~120 MB | Optional |
| `FrozenEngine-BFMix-extra.zip` | `content/VanillaSongs/BFMix` | ~20 MB | Optional |
| `FrozenEngine-Collab-extra.zip` | `content/VanillaSongs/Collab` | ~25 MB | Optional |
| `FrozenEngine-mobile-customcharts.zip` | `content/CustomCharts` | ~20 MB | Optional |

Some builds also publish `FrozenEngine-mobile-content-<Pack>.zip` and a single `FrozenEngine-mobile-data-full.zip` that bundles everything. They contain the same trees — import whichever set your release provides.

The `-extra.zip` files are the same ones desktop users install manually — the format is identical, so you can import them on either platform.

Keep the zips on the phone (Downloads is fine). You don't need to extract them yourself — a few taps in the in-game import and it deploys and installs everything for you.

## Importing

1. Launch the game. If base data is missing, the main menu shows a notice — tap it.
2. You can also start it any time from **Mods → IMPORT DATA**. Yes, it recognizes most mods too, and it reads 7z and rar archives.
3. The screen shows your current data root and what is already installed.
4. Tap **Import more data / mod packs**.

![BootData import screen](img/bootdata-import.png)

5. Pick a zip (or rar/7z, see below) with the system file picker.
6. The game scans the archive first, then extracts with a progress line. Large packs take a few minutes on slower storage.

![Import progress](img/bootdata-progress.png)

When it finishes you get one of these messages:

| Message | Meaning |
| --- | --- |
| Import finished | Everything expected was written |
| Content pack imported. Base game data is still missing | You imported a song pack but not `mobile-base` — import the base pack too |
| Data pack incomplete (base game data missing) | The archive didn't contain `assets/week2`. You picked the wrong file or a truncated download |

Restart the game after importing base data. Content packs and mods are picked up when you enter Freeplay, so a restart is optional for those.

## What the importer accepts

The archive structure is checked before extraction:

- **Official packs** must have `assets/`, `content/` or `mods/` at the top level. Anything else is rejected as "unexpected file in data pack".
- **Player mod packs** are detected and remapped into `mods/<zip name>/`, so a zip containing `data/`, `images/`, `scripts/` at its root still works.
- Archives with a single wrapping folder are unwrapped automatically.
- Junk files (`__MACOSX`, `.DS_Store`, `Thumbs.db`, `desktop.ini`) are skipped silently.

So the safe rule is: download the official pack, don't repack it, don't rename the inner folders.

### rar and 7z

The Android build can read `.rar` and `.7z` through a native decoder, not just zip. If a format is not supported on your device the game says so instead of failing silently. Zip is still the recommended choice — it streams, uses less memory, and avoids potential compatibility issues.

## Where things end up

```text
/sdcard/.FrozenEngine/          # data root
├─ assets/                      # engine + base game data
├─ content/
│  ├─ VanillaSongs/
│  └─ CustomCharts/
├─ mods/
├─ contentList.txt
└─ modsList.txt
```

Two exceptions:

- **Replays** are kept in the app's private directory as a deliberate anti-cheat measure — outside the data root, so they can't be edited from a file manager.
- Old installs that used the private directory are migrated on first run: the game copies the old tree over, skipping files the new pack already provides, so an old asset can't overwrite a newer one.

Do not move `assets` into `content`, and do not put `mods` inside `assets`. Same rules as desktop.

## Managing packs after the first import

- **Enabling/disabling** content packs works exactly like desktop: Mods menu → **CONTENT** tab. No restart.
- **Removing** a pack means deleting its folder from the data root with a file manager. The entry disappears from `contentList.txt` on the next launch.
- **Re-importing** an updated pack overwrites files with the same path and leaves everything else alone, so it's safe to import a new version over an old one.

## Common problems

**"Base game data not installed" won't go away**

- You imported a content pack only. Import `FrozenEngine-mobile-base.zip`.
- The import was interrupted. Re-import; the game stops on incomplete writes and lists the first failed files.

**Importer says it can't recognize the archive**

- The zip has an extra wrapping folder and no recognizable root — unpack it once on a PC and re-zip the contents, or import the official pack instead.
- You renamed folders inside the archive (`assets` → `Assets`). Case matters.

**Game can't see mods imported as a zip**

- They were remapped into `mods/<zip name>/`. Check the Mods menu, then enable them and restart.

**Storage full mid-import**

- The base pack alone is ~450 MB compressed and larger once extracted. Keep at least 2 GB free before importing.

**Can't find the data root in a file manager**

- `.FrozenEngine` starts with a dot, so it's a hidden folder. Turn on "show hidden files" in your file manager first.
- On Android 11+ scoped storage applies as well. Use the in-game import flow, which has its own access, or grant the file manager MANAGE_EXTERNAL_STORAGE.
