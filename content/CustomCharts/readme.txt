Frozen Engine's CustomCharts folder.

One folder per category, one folder per song:

	content/CustomCharts/<category>/<song>/<song>.json
	content/CustomCharts/<category>/<song>/Inst.ogg
	content/CustomCharts/<category>/<song>/Voices.ogg

Audio aliases accepted:
	Inst:   Inst.ogg   | audio.ogg (osu default)
	Voices: Voices.ogg | vocals.ogg | vocal.ogg (Camellia 2.7.5 default)

Rules:
	- <song>.json must match the song folder name.
	- One song per folder. Don't put the chart directly in the category folder.
	- Extra difficulties: <song>-<difficulty>.json (lowercase), e.g. MySong-hard.json
	- Categories appear in Freeplay's CustomCharts source and in Mods -> CONTENT.

This is NOT the same as mods/. Charts placed here show up in Freeplay's
CustomCharts source; mods/ is for overriding engine assets.

Full guide: docs/tutorials/content-packs-EN.md
中文教程:   docs/tutorials/content-packs-ZH.md

maybe u can put sth more interesting here :D
也许未来还有更多更好玩的东西呢:D
