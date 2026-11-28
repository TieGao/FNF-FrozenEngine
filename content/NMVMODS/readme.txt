Frozen Engine's NMVMODS folder.

NightmareVision mods go here, one folder per mod:

	content/NMVMODS/<mod>/meta.json          { "name": "...", "description": "..." }
	content/NMVMODS/<mod>/data/weeks/*.json  week definitions (NMV schema)
	content/NMVMODS/<mod>/songs/<song>/      Inst.ogg / Voices.ogg / data/normal.json / <song>.hx
	content/NMVMODS/<mod>/scripts/           global scripts (loaded with PlayState)
	content/NMVMODS/<mod>/stages/            stage json / hx
	content/NMVMODS/<mod>/images|music|sounds|shaders|fonts|data/

Installing: copy the mod's content/<mod>/ tree from an NMV release into
content/NMVMODS/<mod>/. Same layout, one level deeper.

Playing: Freeplay -> source filter -> NMVMODS -> pick the pack. The entry only
shows up when at least one pack is installed, and the displayed name comes from
meta.json.

Difficulty tabs are collected from the charts inside the pack
(songs/<song>/data/<difficulty>.json or songs/<song>/<difficulty>.json), not from
the week file. Adding a chart file adds a tab.

Notes:
	- Packs are unlocked as a whole; NMV's Cosmicube / bean unlock is not ported.
	- Week JSON is converted on load, don't hand-edit it to match FE's display.

Reference implementation: the mobile repository's NMV-Features branch. Desktop
keeps its own NMV branch. On the regular build this folder is a placeholder.

Full guide: docs/tutorials/content-packs-EN.md
中文教程:   docs/tutorials/content-packs-ZH.md
