package states.editors.content;

import states.editors.content.MidiTrackReader.MidiPart;

/**
 * MIDI 导入后常驻在编辑器 camUI 上的实时面板。
 * 它不是 substate —— 打开时编辑器仍能播放 / 翻节 / 编辑，改动只影响 ghost 音符，
 * 直到按 Apply 才写回谱面。没有常驻菜单入口：只在 MIDI 导入成功后由 ChartingState 创建。
 */
class MidiLivePanel extends FlxSpriteGroup
{
	public var previewEnabled:Bool = true;
	public var onOptionsChanged:Null<Void->Void> = null;
	public var onApply:Null<Void->Void> = null;
	public var onClose:Null<Void->Void> = null;

	static inline var PANEL_X:Float = 20;
	static inline var PANEL_Y:Float = 84;
	static inline var PANEL_W:Float = 320;
	static inline var PANEL_H:Float = 416;
	static inline var ROW_H:Float = 22;
	static inline var ROWS_PER_PAGE:Int = 6;

	var session:MidiLiveSession;
	var cam:FlxCamera;
	var page:Int = 0;
	var buttons:Array<MidiLiveButton> = [];
	var rowBgs:Array<FlxSprite> = [];
	var rowTexts:Array<FlxText> = [];
	var mapText:FlxText;
	var keyText:FlxText;
	var funkinText:FlxText;
	var previewText:FlxText;
	var statusText:FlxText;
	var pagerText:FlxText;

	public function new(session:MidiLiveSession, cam:FlxCamera)
	{
		super();
		this.session = session;
		this.cam = cam;
		cameras = [cam];
		scrollFactor.set();

		var bg:FlxSprite = new FlxSprite(PANEL_X, PANEL_Y).makeGraphic(Std.int(PANEL_W), Std.int(PANEL_H),
			FlxColor.fromString('0xFF232323'));
		bg.alpha = 0.94;
		add(bg);
		var border:FlxSprite = new FlxSprite(PANEL_X - 2, PANEL_Y - 2).makeGraphic(Std.int(PANEL_W) + 4,
			Std.int(PANEL_H) + 4, FlxColor.fromString('0xFF555555'));
		add(border);

		var title:String = Language.getPhrase('midi_live_title', 'MIDI Live - {1}',
			[session.path.substring(session.path.lastIndexOf('/') + 1)]);
		add(makeText(PANEL_X + 10, PANEL_Y + 8, PANEL_W - 20, title, 17, FlxColor.WHITE));

		add(makeText(PANEL_X + 10, PANEL_Y + 34, PANEL_W - 20,
			Language.getPhrase('midi_live_tracks', 'Tracks (click to toggle)'), 14, FlxColor.fromString('0xFFAAAAAA')));

		for(i in 0...ROWS_PER_PAGE)
		{
			var y:Float = PANEL_Y + 54 + i * ROW_H;
			var rowBg:FlxSprite = new FlxSprite(PANEL_X + 10, y).makeGraphic(Std.int(PANEL_W - 20), Std.int(ROW_H - 2),
				FlxColor.fromString('0xFF333333'));
			add(rowBg);
			rowBgs.push(rowBg);
			var txt:FlxText = makeText(PANEL_X + 16, y + 3, PANEL_W - 32, '', 13, FlxColor.WHITE);
			add(txt);
			rowTexts.push(txt);
		}

		pagerText = makeText(PANEL_X + 10, PANEL_Y + 190, PANEL_W - 20, '', 13, FlxColor.fromString('0xFFAAAAAA'), CENTER);
		add(pagerText);
		addButton('▲', PANEL_X + 10, PANEL_Y + 190, 30, 22, function() changePage(-1));
		addButton('▼', PANEL_X + PANEL_W - 40, PANEL_Y + 190, 30, 22, function() changePage(1));

		add(makeText(PANEL_X + 10, PANEL_Y + 220, 90, Language.getPhrase('midi_live_mapping', 'Mapping:'), 14,
			FlxColor.fromString('0xFFCCCCCC')));
		addButton(Language.getPhrase('midi_live_range', 'Pitch range'), PANEL_X + 100, PANEL_Y + 218, 100, 24,
			function() setLaneMode(ChartConvertCore.MIDI_LANE_RANGE));
		addButton(Language.getPhrase('midi_live_mod', 'Pitch % keys'), PANEL_X + 206, PANEL_Y + 218, 104, 24,
			function() setLaneMode(ChartConvertCore.MIDI_LANE_MOD));
		mapText = makeText(PANEL_X + 10, PANEL_Y + 246, PANEL_W - 20, '', 12, FlxColor.fromString('0xFF88DDFF'));
		add(mapText);

		add(makeText(PANEL_X + 10, PANEL_Y + 268, 90, Language.getPhrase('midi_live_keys', 'Keys:'), 14,
			FlxColor.fromString('0xFFCCCCCC')));
		addButton('-', PANEL_X + 100, PANEL_Y + 266, 32, 24, function() changeKeys(-1));
		keyText = makeText(PANEL_X + 136, PANEL_Y + 268, 50, '', 15, FlxColor.WHITE, CENTER);
		add(keyText);
		addButton('+', PANEL_X + 190, PANEL_Y + 266, 32, 24, function() changeKeys(1));
		var funkinLabel:String = Language.getPhrase('midi_live_funkin', '4K+4K');
		funkinText = makeText(0, 0, 108, funkinLabel, 13, FlxColor.WHITE, CENTER);
		addButton('', PANEL_X + 232, PANEL_Y + 266, 78, 24, function() toggleFunkin());
		add(funkinText);

		previewText = makeText(0, 0, PANEL_W - 20, '', 14, FlxColor.WHITE, CENTER);
		addButton('', PANEL_X + 10, PANEL_Y + 300, PANEL_W - 20, 26, function() togglePreview());
		add(previewText);

		statusText = makeText(PANEL_X + 10, PANEL_Y + 334, PANEL_W - 20, '', 13, FlxColor.fromString('0xFFAAAAAA'), CENTER);
		add(statusText);

		addButton(Language.getPhrase('midi_live_apply', 'Apply to chart'), PANEL_X + 10, PANEL_Y + 366, 200, 32,
			function() if(onApply != null) onApply(), FlxColor.fromString('0xFF3B82F6'));
		addButton(Language.getPhrase('midi_live_close', 'Close'), PANEL_X + 216, PANEL_Y + 366, 94, 32,
			function() if(onClose != null) onClose(), FlxColor.fromString('0xFF4B5563'));

		refresh();
	}

	function makeText(x:Float, y:Float, w:Float, content:String, size:Int, color:FlxColor, ?align:FlxTextAlign):FlxText
	{
		var txt:FlxText = new FlxText(x, y, w, content, size);
		txt.setFormat(Paths.font('vcr.ttf'), size, color, align == null ? LEFT : align);
		txt.antialiasing = ClientPrefs.data.antialiasing;
		return txt;
	}

	function addButton(label:String, x:Float, y:Float, w:Float, h:Float, cb:Void->Void, ?color:FlxColor):Void
	{
		var bg:FlxSprite = new FlxSprite(x, y).makeGraphic(Std.int(w), Std.int(h),
			(color == null) ? FlxColor.fromString('0xFF4B5563') : color);
		add(bg);
		var txt:FlxText = makeText(x, y + (h - 16) / 2, w, label, 14, FlxColor.WHITE, CENTER);
		add(txt);
		buttons.push({bg: bg, text: txt, x: x, y: y, w: w, h: h, cb: cb});
	}

	function refresh():Void
	{
		var pages:Int = Math.ceil(session.parts.length / ROWS_PER_PAGE);
		if(pages < 1) pages = 1;
		if(page >= pages) page = pages - 1;
		pagerText.text = (pages > 1) ? (Std.string(page + 1) + ' / ' + Std.string(pages)) : '';

		for(i in 0...ROWS_PER_PAGE)
		{
			var idx:Int = page * ROWS_PER_PAGE + i;
			var visible:Bool = idx < session.parts.length;
			rowBgs[i].visible = visible;
			rowTexts[i].visible = visible;
			if(visible) rowTexts[i].text = rowLabel(session.parts[idx], session.selectedIds.contains(session.parts[idx].id));
		}

		mapText.text = (session.laneMode == ChartConvertCore.MIDI_LANE_MOD)
			? Language.getPhrase('midi_live_mod_hint', 'Playing pitch modulo key count')
			: Language.getPhrase('midi_live_range_hint', 'Pitch spread across each track');
		keyText.text = (session.funkinKeys ? '4+4' : Std.string(session.keys) + 'K');

		// 复选按钮的文字画在按钮前面，这里按按钮矩形回写位置（FlxSpriteGroup 子元素坐标是绝对的）
		var funkinBtn:MidiLiveButton = buttons[6];
		funkinText.x = funkinBtn.x;
		funkinText.y = funkinBtn.y + 4;
		funkinText.text = (session.funkinKeys ? '[X] ' : '[ ] ') + Language.getPhrase('midi_live_funkin', '4K+4K');
		funkinText.color = session.funkinKeys ? FlxColor.fromString('0xFF88DDFF') : FlxColor.WHITE;

		var previewBtn:MidiLiveButton = buttons[7];
		previewText.x = previewBtn.x;
		previewText.y = previewBtn.y + 5;
		previewText.text = (previewEnabled ? '[X] ' : '[ ] ')
			+ Language.getPhrase('midi_live_preview', 'Preview ghost notes (live)');
		previewText.color = previewEnabled ? FlxColor.fromString('0xFF88DDFF') : FlxColor.WHITE;

		var count:Int = 0;
		for(part in session.parts)
			if(session.selectedIds.contains(part.id)) count += part.notes.length;
		statusText.text = Language.getPhrase('midi_live_notes', '{1} MIDI notes', [Std.string(count)]);
	}

	function rowLabel(part:MidiPart, selected:Bool):String
	{
		var label:String = (selected ? '[X] ' : '[ ] ') + '#' + Std.string(part.id) + '  ' + part.family
			+ '  ch' + Std.string(part.channel + 1) + '  ' + Std.string(part.notes.length)
			+ '  p' + Std.string(part.pitchMin) + '-' + Std.string(part.pitchMax);
		if(part.echo) label += '  ' + Language.getPhrase('chart_midi_echo', '(echo)');
		return label;
	}

	function changed():Void
	{
		refresh();
		if(onOptionsChanged != null) onOptionsChanged();
	}

	function changePage(delta:Int):Void
	{
		page += delta;
		refresh();
	}

	function setLaneMode(mode:String):Void
	{
		session.laneMode = mode;
		changed();
	}

	function changeKeys(delta:Int):Void
	{
		session.cycleKeys(delta);
		changed();
	}

	function toggleFunkin():Void
	{
		session.funkinKeys = !session.funkinKeys;
		changed();
	}

	function togglePreview():Void
	{
		previewEnabled = !previewEnabled;
		changed();
	}

	public function mouseOverPanel():Bool
	{
		var p:FlxPoint = FlxG.mouse.getViewPosition(cam);
		return p.x >= PANEL_X - 2 && p.x <= PANEL_X + PANEL_W + 2
			&& p.y >= PANEL_Y - 2 && p.y <= PANEL_Y + PANEL_H + 2;
	}

	function inside(btn:MidiLiveButton, x:Float, y:Float):Bool
	{
		return x >= btn.x && x <= btn.x + btn.w && y >= btn.y && y <= btn.y + btn.h;
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);

		var p:FlxPoint = FlxG.mouse.getViewPosition(cam);
		for(btn in buttons)
			btn.bg.color = inside(btn, p.x, p.y) ? 0xC8D8FF : 0xFFFFFF;

		for(i in 0...ROWS_PER_PAGE)
			if(rowBgs[i].visible)
				rowBgs[i].color = (p.x >= PANEL_X + 10 && p.x <= PANEL_X + PANEL_W - 10
					&& p.y >= rowBgs[i].y && p.y <= rowBgs[i].y + ROW_H) ? 0xC8D8FF : 0xFFFFFF;

		if(FlxG.keys.justPressed.ESCAPE)
		{
			if(onClose != null) onClose();
			return;
		}

		if(FlxG.mouse.justReleased)
		{
			for(i in 0...ROWS_PER_PAGE)
			{
				if(!rowBgs[i].visible) continue;
				if(p.x >= PANEL_X + 10 && p.x <= PANEL_X + PANEL_W - 10
					&& p.y >= rowBgs[i].y && p.y <= rowBgs[i].y + ROW_H)
				{
					var idx:Int = page * ROWS_PER_PAGE + i;
					session.togglePart(session.parts[idx].id);
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
					changed();
					return;
				}
			}

			for(btn in buttons)
			{
				if(!inside(btn, p.x, p.y)) continue;
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				btn.cb();
				return;
			}
		}

		if(FlxG.mouse.wheel != 0 && p.x >= PANEL_X + 10 && p.x <= PANEL_X + PANEL_W - 10
			&& p.y >= PANEL_Y + 54 && p.y <= PANEL_Y + 54 + ROWS_PER_PAGE * ROW_H)
		{
			var wheel:Int = FlxG.mouse.wheel;
			changePage(wheel > 0 ? -1 : 1);
		}
	}
}

typedef MidiLiveButton =
{
	var bg:FlxSprite;
	var text:FlxText;
	var x:Float;
	var y:Float;
	var w:Float;
	var h:Float;
	var cb:Void->Void;
}
