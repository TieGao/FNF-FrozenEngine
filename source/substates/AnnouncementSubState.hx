package substates;

import backend.MouseMove;
import backend.UIControlTheme;
import backend.UpdateChecker;
import backend.UpdateChecker.UpdateAnnouncement;

import flixel.FlxState;

/**
 * 更新公告面板。
 *
 * 更新提示（右上角 toast）不再直接跳浏览器，而是先弹这一层：正文是可以滚的通知内容，
 * 底部两个选项 —— 「前往下载」开链接、「跳过」只看不下载。两者都会把当前这条记成
 * "已看过"（`UpdateChecker.markSkipped`），所以同一版本只烦一次。
 *
 * 多个条目（引擎 + 若干内容包）排队逐条显示，右上角 `1 / N` 指示进度。
 *
 * 正文用「逐行 FlxText + visible 过滤」做滚动，**不用 clipRect**：
 * `FlxSpriteGroup.clipRect` 下发的是跟着子元素走的帧空间矩形，当不了固定视口
 * （见 skill `flixel-cliprect-coords` / `fnf-flixel-scroll-list`）。
 */
class AnnouncementSubState extends MusicBeatSubstate
{
	static inline var PAD:Float = 28;
	static inline var BTN_H:Float = 42;
	static inline var HEADER_H:Float = 108;
	static inline var FOOTER_H:Float = 78;
	static inline var LINE_GAP:Float = 6;

	public static var instance:AnnouncementSubState = null;

	public static function show(entries:Array<UpdateAnnouncement>):Void
	{
		if (entries == null || entries.length < 1) return;
		if (instance != null) return;

		var host:FlxState = FlxG.state;
		if (host == null) return;

		var panel:AnnouncementSubState = new AnnouncementSubState(entries);
		panel.host = host;
		host.openSubState(panel);
	}

	var entries:Array<UpdateAnnouncement>;
	var index:Int = 0;

	/** 打开它的那个 state；父级更新要在面板期间挂起，否则背后菜单还在吃方向键。 */
	var host:FlxState = null;
	var prevPersistentUpdate:Bool = true;
	var prevMouseVisible:Bool = true;

	var panelW:Float = 0;
	var panelH:Float = 0;
	var panelX:Float = 0;
	var panelY:Float = 0;

	var bodyX:Float = 0;
	var bodyTop:Float = 0;
	var bodyW:Float = 0;
	var bodyH:Float = 0;

	var scrim:FlxSprite;
	var panelBG:Rect;
	var panelFrame:FlxSprite;
	var accent:Rect;

	var titleText:FlxText;
	var subText:FlxText;
	var pageText:FlxText;

	var lines:Array<FlxText> = [];
	/** 每行在正文内容里的纵向偏移（相对正文顶部），与 lines 一一对应。 */
	var linePos:Array<Float> = [];

	var scroller:MouseMove = null;
	/** MouseMove 会按名字反射写这个字段，改名就断。 */
	var scrollPos:Float = 0;
	var contentH:Float = 0;
	var maxScroll:Float = 0;

	var barTrack:FlxSprite;
	var barThumb:FlxSprite;
	static inline var BAR_H:Float = 100; // thumb 基准高，实际靠 scale.y 拉

	var skipBtn:AnnounceButton;
	var goBtn:AnnounceButton;

	var closing:Bool = false;

	public function new(entries:Array<UpdateAnnouncement>)
	{
		super();
		this.entries = entries;
	}

	override function create()
	{
		super.create();

		instance = this;

		// 父级挂起：FlxState.tryUpdate 只看父级自己的 persistentUpdate，
		// 光开子状态是拦不住 MainMenu 继续吃上下键的。
		if (host != null)
		{
			prevPersistentUpdate = host.persistentUpdate;
			host.persistentUpdate = false;
		}
		prevMouseVisible = FlxG.mouse.visible;
		FlxG.mouse.visible = true;

		panelW = Math.min(FlxG.width - 120, 920);
		panelH = Math.min(FlxG.height - 100, 620);
		panelX = (FlxG.width - panelW) * 0.5;
		panelY = (FlxG.height - panelH) * 0.5;

		bodyX = panelX + PAD;
		bodyTop = panelY + HEADER_H;
		bodyW = panelW - PAD * 2 - 14;
		bodyH = panelH - HEADER_H - FOOTER_H;

		scrim = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFF000000, true);
		scrim.scrollFactor.set();
		scrim.alpha = 0.62;
		add(scrim);

		panelBG = new Rect(panelX, panelY, panelW, panelH, 8, 8, UITheme.card, 0.98);
		panelBG.scrollFactor.set();
		add(panelBG);

		panelFrame = UIControlTheme.makeRoundFrameSprite(panelW, panelH, 8);
		panelFrame.setPosition(panelX, panelY);
		panelFrame.scrollFactor.set();
		panelFrame.color = UITheme.divider;
		panelFrame.alpha = 0.9;
		add(panelFrame);

		titleText = makeText('', 26, UITheme.textPrimary, LEFT, panelW - PAD * 2 - 120);
		titleText.setPosition(panelX + PAD, panelY + 20);
		add(titleText);

		subText = makeText('', 14, UITheme.textSecondary, LEFT, panelW - PAD * 2 - 120);
		subText.setPosition(panelX + PAD, panelY + 58);
		add(subText);

		pageText = makeText('', 14, UITheme.textSecondary, RIGHT, 120);
		pageText.setPosition(panelX + panelW - PAD - 120, panelY + 26);
		add(pageText);

		accent = new Rect(panelX + PAD, panelY + HEADER_H - 12, panelW - PAD * 2, 2, 0, 0, UITheme.accent, 1);
		accent.scrollFactor.set();
		add(accent);

		// 滚动条：thumb 用固定高度图 + scale.y，省掉每次重画位图
		barTrack = new FlxSprite(panelX + panelW - PAD - 3, bodyTop).makeGraphic(3, Std.int(bodyH), UITheme.divider, true);
		barTrack.scrollFactor.set();
		barTrack.alpha = 0.45;
		add(barTrack);

		barThumb = new FlxSprite(panelX + panelW - PAD - 3, bodyTop).makeGraphic(3, Std.int(BAR_H), UITheme.accent, true);
		barThumb.scrollFactor.set();
		barThumb.origin.set(0, 0);
		add(barThumb);

		var goW:Float = 176;
		var skipW:Float = 132;
		var btnY:Float = panelY + panelH - 20 - BTN_H;

		skipBtn = new AnnounceButton(skipW, BTN_H, Language.getPhrase('announcement.skip', 'Skip'),
			UITheme.control, UITheme.controlHover, UITheme.controlPress, UITheme.textPrimary);
		skipBtn.setPos(panelX + panelW - PAD - goW - 16 - skipW, btnY);
		skipBtn.addTo(this);

		goBtn = new AnnounceButton(goW, BTN_H, Language.getPhrase('announcement.download', 'Download'),
			UITheme.accent, UITheme.accentHover, UITheme.accentPress, UITheme.textOnAccent);
		goBtn.setPos(panelX + panelW - PAD - goW, btnY);
		goBtn.addTo(this);

		rebuildBody();

		scroller = new MouseMove(this, 'scrollPos', [0, maxScroll],
			[[bodyX, bodyX + bodyW], [bodyTop, bodyTop + bodyH]], layoutLines);
		scroller.useLerp = true;
		scroller.lerpSmooth = 14;
		scroller.mouseWheelSensitivity = -280;
		scroller.dragSensitivity = 1.2;
		scroller.deceleration = 0.92;
		add(scroller);
	}

	// ============================================================
	//  内容
	// ============================================================

	function refreshHeader():Void
	{
		var entry:UpdateAnnouncement = entries[index];
		titleText.text = entry.title;
		titleText.updateHitbox();
		subText.text = entry.subtitle;
		subText.updateHitbox();

		if (entries.length > 1)
		{
			pageText.visible = true;
			pageText.text = Language.getPhrase('announcement.pager', '{1} / {2}', [Std.string(index + 1), Std.string(entries.length)]);
		}
		else
		{
			pageText.visible = false;
			pageText.text = '';
		}
	}

	function rebuildBody():Void
	{
		for (line in lines)
		{
			remove(line, true);
			line.destroy();
		}
		lines = [];
		linePos = [];

		var entry:UpdateAnnouncement = entries[index];
		var body:String = entry.body == null ? '' : entry.body;
		if (body.trim().length < 1)
			body = Language.getPhrase('announcement.no_notes',
				'No notes for this version yet. Click Download to open the releases page.');

		var y:Float = 0;
		var firstLine:Bool = true;
		for (raw in body.split('\n'))
		{
			var text:String = raw == null ? '' : raw.trim();
			if (text.length < 1)
			{
				y += 10; // 空行，不建对象
				continue;
			}

			// `## 新功能` 是显式分段标题；正文第一行如果不像条目（不是 `- ` 开头），按标题排
			var isHeader:Bool = false;
			if (text.startsWith('##'))
			{
				text = text.substr(2).trim();
				if (text.length < 1)
				{
					y += 10;
					continue;
				}
				isHeader = true;
			}
			else if (firstLine && !text.startsWith('-') && text.length <= 32)
			{
				isHeader = true;
			}
			firstLine = false;

			// 标题换 accent 色、字号大一号、前面多留一点空
			if (isHeader) y += 12;

			var line:FlxText = isHeader
				? makeText(text, 17, UITheme.accent, LEFT, bodyW)
				: makeText(text, 16, UITheme.textMuted, LEFT, bodyW);
			line.setPosition(bodyX, bodyTop);
			linePos.push(y);
			lines.push(line);
			add(line);

			y += line.height + (isHeader ? 8 : LINE_GAP);
		}
		contentH = y;

		maxScroll = Math.max(0, contentH - bodyH);
		scrollPos = 0;
		if (scroller != null)
		{
			scroller.resetInputState();
			scroller.moveLimit = [0, maxScroll];
			scroller.target = 0;
			scroller.tweenData = 0;
		}
		layoutLines();

		refreshHeader();
	}

	/** 每帧（或滚动中）按 scrollPos 重排正文；视口外整行隐藏，不做真裁剪。 */
	function layoutLines():Void
	{
		for (i in 0...lines.length)
		{
			var line:FlxText = lines[i];
			var y:Float = bodyTop + linePos[i] - scrollPos;
			line.y = y;
			line.visible = (y + line.height > bodyTop) && (y < bodyTop + bodyH);
		}
		updateBar();
	}

	function updateBar():Void
	{
		if (barTrack == null || barThumb == null) return;

		if (maxScroll <= 0.5 || contentH <= bodyH)
		{
			barTrack.visible = false;
			barThumb.visible = false;
			return;
		}

		barTrack.visible = true;
		barThumb.visible = true;

		var thumbH:Float = Math.max(36, bodyH * (bodyH / contentH));
		barThumb.scale.set(1, thumbH / BAR_H);
		barThumb.y = bodyTop + (bodyH - thumbH) * (scrollPos / maxScroll);
	}

	// ============================================================
	//  交互
	// ============================================================

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (closing) return;

		var mx:Float = FlxG.mouse.x;
		var my:Float = FlxG.mouse.y;
		var jp:Bool = FlxG.mouse.justPressed;
		var pr:Bool = FlxG.mouse.pressed;
		var jr:Bool = FlxG.mouse.justReleased;

		var skipClicked:Bool = skipBtn.update(mx, my, jp, pr, jr);
		var goClicked:Bool = goBtn.update(mx, my, jp, pr, jr);

		if (skipClicked)
		{
			onSkip();
			return;
		}
		if (goClicked)
		{
			onDownload();
			return;
		}

		if (controls.BACK)
		{
			onSkip();
			return;
		}

		if (maxScroll > 0 && scroller != null)
		{
			if (controls.UI_DOWN_P) scroller.tweenData = Math.min(maxScroll, scrollPos + 90);
			else if (controls.UI_UP_P) scroller.tweenData = Math.max(0, scrollPos - 90);
		}
	}

	function onSkip():Void
	{
		if (closing) return;
		remember();
		advance();
	}

	function onDownload():Void
	{
		if (closing) return;
		var url:String = entries[index].url;
		remember();
		if (url != null && url.length > 0) CoolUtil.browserLoad(url);
		advance();
	}

	/** 看过就算过：同一个版本不再提示，换版本 key 会变。 */
	function remember():Void
	{
		UpdateChecker.markSkipped(entries[index].key);
	}

	function advance():Void
	{
		if (index + 1 < entries.length)
		{
			index++;
			rebuildBody();
			return;
		}
		closePanel();
	}

	function closePanel():Void
	{
		if (closing) return;
		closing = true;
		close();
	}

	// ============================================================

	function makeText(text:String, size:Int, color:FlxColor, align:FlxTextAlign, width:Float):FlxText
	{
		var t:FlxText = new FlxText(0, 0, width, text, size);
		t.setFormat(Paths.font('vcr.ttf'), size, color, align);
		t.antialiasing = ClientPrefs.data.antialiasing;
		t.scrollFactor.set();
		t.updateHitbox();
		return t;
	}

	override function destroy():Void
	{
		if (host != null)
		{
			host.persistentUpdate = prevPersistentUpdate;
			host = null;
		}
		FlxG.mouse.visible = prevMouseVisible;

		if (instance == this) instance = null;

		scroller = null;
		lines = [];
		linePos = [];

		super.destroy();
	}
}

/**
 * 公告底部按钮：底色 + 居中文字，按下 0.85 透明度，松开才触发（移出取消）。
 * 不是 FlxSprite，所以由宿主手动 `update()`；两个 sprite 各自进状态绘制树。
 */
private class AnnounceButton
{
	public var bg:Rect;
	public var label:FlxText;

	var baseColor:FlxColor;
	var hoverColor:FlxColor;
	var pressColor:FlxColor;
	var down:Bool = false;

	public function new(w:Float, h:Float, text:String,
		baseColor:FlxColor, hoverColor:FlxColor, pressColor:FlxColor, textColor:FlxColor)
	{
		this.baseColor = baseColor;
		this.hoverColor = hoverColor;
		this.pressColor = pressColor;

		bg = new Rect(0, 0, w, h, 4, 4, baseColor, 1);
		bg.scrollFactor.set();

		label = new FlxText(0, 0, w, text, 17);
		label.setFormat(Paths.font('vcr.ttf'), 17, textColor, CENTER);
		label.antialiasing = ClientPrefs.data.antialiasing;
		label.scrollFactor.set();
		label.updateHitbox();
	}

	public function setPos(x:Float, y:Float):Void
	{
		bg.setPosition(x, y);
		label.setPosition(x, y + (bg.height - label.height) * 0.5);
	}

	public function addTo(state:FlxState):Void
	{
		state.add(bg);
		state.add(label);
	}

	/** 返回 true = 这一帧点中了。 */
	public function update(mx:Float, my:Float, justPressed:Bool, pressed:Bool, justReleased:Bool):Bool
	{
		var over:Bool = mx >= bg.x && mx <= bg.x + bg.width && my >= bg.y && my <= bg.y + bg.height;
		var clicked:Bool = false;

		if (justPressed && over) down = true;
		if (justReleased)
		{
			clicked = down && over;
			down = false;
		}
		if (!pressed) down = false;

		var pressedNow:Bool = down && over;
		bg.color = pressedNow ? pressColor : (over ? hoverColor : baseColor);
		label.alpha = pressedNow ? 0.85 : 1;
		return clicked;
	}
}
