Frozen Engine's content/ folder.

Direct children are categories, not packs:

	content/CustomCharts/   player charts
	content/VanillaSongs/   official extra song sets (Erect / PicoMix / BFMix / Collab)
	content/NMVMODS/        NightmareVision mods (NMV build only)

1) CustomCharts — one folder per category, one per song:

	content/CustomCharts/<category>/<song>/<song>.json   (must match folder name)
	content/CustomCharts/<category>/<song>/Inst.ogg      (audio.ogg also works)
	content/CustomCharts/<category>/<song>/Voices.ogg    (vocals.ogg / vocal.ogg also work)

   Extra difficulties: <song>-<difficulty>.json (lowercase), e.g. MySong-hard.json
   Appears in Freeplay -> source filter -> CustomCharts.

2) VanillaSongs — official packs, shipped as separate zips.
   Just extract one into the folder that contains the executable; the archive
   already carries its content/VanillaSongs/<Pack>/ path. Don't dig into it.
   PicoMix needs Erect installed AND enabled.
   Each pack carries a pack.json with its own version (e.g. "version": "1.0.0").
   Mods menu -> CONTENT shows it under the pack name; updating a pack means
   overwriting the whole folder, pack.json included.
   Appears in Freeplay -> source filter -> Vanilla.

3) NMVMODS — NightmareVision mods, one mod per folder, NMV build only:

	content/NMVMODS/<mod>/meta.json
	content/NMVMODS/<mod>/data/weeks/*.json
	content/NMVMODS/<mod>/songs/<song>/

   Copy the mod's content/<mod>/ tree from the NMV release in here.
   Appears in Freeplay -> source filter -> NMVMODS.

Toggling: Mods menu -> CONTENT tab. No restart. Written to contentList.txt.

This is NOT the same as mods/. Content here never overrides engine assets;
mods/ is for that, and mods need a restart.

Full guide: docs/tutorials/content-packs-EN.md
中文教程:   docs/tutorials/content-packs-ZH.md

maybe u can put sth more interesting here :D
也许未来还有更多更好玩的东西呢:D

如果你下载的是额外包压缩包，直接解压到游戏根目录即可，不用手动整理目录。
