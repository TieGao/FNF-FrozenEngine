package substates;

import backend.ContentPacks;
import backend.UIControlTheme;
import backend.update.PackTypes.PackDownloadMode;
import backend.update.PackTypes.RemotePack;
import backend.update.PackUpdater;

import flash.net.FileFilter;
import flixel.FlxState;
import options.objects.OptionInput;
import shapeEx.Rect;
import states.editors.content.FileDialogHandler;

#if BOOT_DATA_ALLOWED

/**
 * 内容包管理面板：在线仓库列表 + 下载 / 更新 + 本地 zip 导入。
 *
 * 下载方式二选一（顶部切换）：
 *  - 逐文件：只拉本地哈希对不上的文件，更新省流量；
 *  - 整包：一次请求拿完整 zip，适合首次安装。
 *
 * 列表只展示 update.json 里带下载信息的包；点某一行下载该包，「全部更新」按顺序跑队列。
 */
class PackManagerSubState extends MusicBeatSubstate
{
	static inline var PAD:Float = 26;
	static inline var BTN_H:Float = 42;
	static inline var ROW_H:Float = 62;

	public static var instance:PackManagerSubState = null;

	public static function show(?onChanged:Void->Void, ?startPack:RemotePack):Void
	{
		if (instance != null) return;
		var host:FlxState = FlxG.state;
		if (host == null) return;

		var panel:PackManagerSubState = new PackManagerSubState();
		panel.host = host;
		panel.onChanged = onChanged;
		panel.startPack = startPack;
		host.openSubState(panel);
	}

	var host:FlxState = null;
	var onChanged:Void->Void = null;
	var startPack:RemotePack = null;

	var panelW:Float = 0;
	var panelH:Float = 0;
	var panelX:Float = 0;
	var panelY:Float = 0;

	var scrim:FlxSprite;
	var panelBG:Rect;
	var panelFrame:FlxSprite;
	var accent:Rect;

	var titleText:FlxText;
	var subText:FlxText;
	var statusText:FlxText;
	var modeText:FlxText;

	var rows:Array<PackRow> = [];
	var packs:Array<RemotePack> = [];
	var mode:PackDownloadMode = PER_FILE;

	var modeFileBtn:PackButton;
	var modeZipBtn:PackButton;
	var allBtn:PackButton;
	var importBtn:PackButton;
	var closeBtn:PackButton;
	var cancelBtn:PackButton;

	var scroll:Float = 0;
	var maxScroll:Float = 0;
	var listTop:Float = 0;
	var listH:Float = 0;

	var busy:Bool = false;
	var queue:Array<RemotePack> = [];
	var queueIndex:Int = 0;
	var loaded:Bool = false;
	var loadError:String = null;

	var dlg:FileDialogHandler = null;
	var closing:Bool = false;
	var uiAlive:Bool = true;
	/** 打开前宿主是否在持续更新，关面板时要还原。 */
	var prevPersistentUpdate:Bool = true;

	public function new()
	{
		super();
	}

	override function create():Void
	{
		super.create();
		instance = this;
		OptionInput.bind(this, null);

		if (host != null)
		{
			prevPersistentUpdate = host.persistentUpdate;
			host.persistentUpdate = false;
		}
		FlxG.mouse.visible = true;

		panelW = Math.min(FlxG.width - 100, 900);
		panelH = Math.min(FlxG.height - 80, 620);
		panelX = (FlxG.width - panelW) * 0.5;
		panelY = (FlxG.height - panelH) * 0.5;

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

		titleText = makeText('', 26, UITheme.textPrimary, LEFT, panelW - PAD * 2 - 240);
		titleText.setPosition(panelX + PAD, panelY + 18);
		add(titleText);

		subText = makeText('', 14, UITheme.textSecondary, LEFT, panelW - PAD * 2);
		subText.setPosition(panelX + PAD, panelY + 56);
		add(subText);

		accent = new Rect(panelX + PAD, panelY + 88, panelW - PAD * 2, 2, 0, 0, UITheme.accent, 1);
		accent.scrollFactor.set();
		add(accent);

		// 顶部右侧：下载方式二选一
		modeText = makeText('', 13, UITheme.textMuted, RIGHT, 220);
		modeText.setPosition(panelX + panelW - PAD - 220, panelY + 22);
		add(modeText);

		var modeY:Float = panelY + 46;
		var modeW:Float = 108;
		modeFileBtn = new PackButton(modeW, 34, '', UITheme.control, UITheme.controlHover, UITheme.controlPress, UITheme.textPrimary);
		modeFileBtn.setPos(panelX + panelW - PAD - modeW * 2 - 8, modeY);
		modeFileBtn.addTo(this);

		modeZipBtn = new PackButton(modeW, 34, '', UITheme.control, UITheme.controlHover, UITheme.controlPress, UITheme.textPrimary);
		modeZipBtn.setPos(panelX + panelW - PAD - modeW, modeY);
		modeZipBtn.addTo(this);

		listTop = panelY + 104;
		listH = panelH - 104 - 84;

		statusText = makeText('', 15, UITheme.textSecondary, LEFT, panelW - PAD * 2);
		statusText.setPosition(panelX + PAD, panelY + panelH - 74);
		add(statusText);

		var btnY:Float = panelY + panelH - 20 - BTN_H;
		var gap:Float = 12;

		closeBtn = new PackButton(120, BTN_H, Language.getPhrase('pack_mgr.close', 'Close'), UITheme.control, UITheme.controlHover,
			UITheme.controlPress, UITheme.textPrimary);
		closeBtn.setPos(panelX + panelW - PAD - 120, btnY);
		closeBtn.addTo(this);

		importBtn = new PackButton(180, BTN_H, Language.getPhrase('pack_mgr.import', 'Import zip'), UITheme.control, UITheme.controlHover,
			UITheme.controlPress, UITheme.textPrimary);
		importBtn.setPos(panelX + panelW - PAD - 120 - gap - 180, btnY);
		importBtn.addTo(this);

		allBtn = new PackButton(170, BTN_H, Language.getPhrase('pack_mgr.update_all', 'Update all'), UITheme.accent, UITheme.accentHover,
			UITheme.accentPress, UITheme.textOnAccent);
		allBtn.setPos(panelX + panelW - PAD - 120 - gap - 180 - gap - 170, btnY);
		allBtn.addTo(this);

		cancelBtn = new PackButton(150, BTN_H, Language.getPhrase('pack_mgr.cancel', 'Cancel'), 0xFFB03A3A, 0xFFC94A4A, 0xFF8E2E2E,
			UITheme.textPrimary);
		cancelBtn.setPos(panelX + PAD, btnY);
		cancelBtn.addTo(this);

		titleText.text = Language.getPhrase('pack_mgr.title', 'Content Packs');
		subText.text = Language.getPhrase('pack_mgr.subtitle', 'Pick a pack to install or update, or import a local zip.');
		refreshModeLabel();
		refreshList();
		loadRemote();

		if (startPack != null)
		{
			var pack:RemotePack = startPack;
			startPack = null;
			startOne(pack);
		}
	}

	// ============================================================
	//  数据
	// ============================================================

	function loadRemote():Void
	{
		loaded = false;
		loadError = null;
		statusText.text = Language.getPhrase('pack_mgr.loading', 'Loading pack list…');
		statusText.color = UITheme.textSecondary;

		PackUpdater.loadRemote(function(list) {
			loaded = true;
			packs = list;
			refreshList();
			if (packs.length < 1) statusText.text = Language.getPhrase('pack_mgr.empty', 'No downloadable packs in the manifest.');
			else statusText.text = '';
		}, function(error) {
			loaded = true;
			loadError = error;
			statusText.text = Language.getPhrase('pack_mgr.load_failed', 'Cannot load pack list: {1}', [error]);
			statusText.color = 0xFFFF7A7A;
		});
	}

	function refreshList():Void
	{
		for (row in rows)
		{
			remove(row.bg, true);
			remove(row.nameText, true);
			remove(row.infoText, true);
			remove(row.sizeText, true);
			row.bg.destroy();
			row.nameText.destroy();
			row.infoText.destroy();
			row.sizeText.destroy();
		}
		rows = [];

		if (packs == null) return;

		var contentW:Float = panelW - PAD * 2;
		for (i in 0...packs.length)
		{
			var pack:RemotePack = packs[i];
			var y:Float = listTop + i * (ROW_H + 8) - scroll;

			var row:PackRow = new PackRow();
			row.pack = pack;

			row.bg = new Rect(panelX + PAD, y, contentW, ROW_H, 6, 6, UITheme.control, 1);
			row.bg.scrollFactor.set();
			add(row.bg);

			row.nameText = makeText(pack.name, 19, UITheme.textPrimary, LEFT, contentW - 260);
			row.nameText.setPosition(panelX + PAD + 16, y + 10);
			add(row.nameText);

			row.infoText = makeText('', 13, UITheme.textSecondary, LEFT, contentW - 260);
			row.infoText.setPosition(panelX + PAD + 16, y + 36);
			add(row.infoText);

			row.sizeText = makeText('', 14, UITheme.textMuted, RIGHT, 220);
			row.sizeText.setPosition(panelX + panelW - PAD - 236, y + 22);
			add(row.sizeText);

			rows.push(row);
			refreshRow(row);
			applyRowVisibility(row, y);
		}

		var totalH:Float = packs.length * (ROW_H + 8);
		maxScroll = Math.max(0, totalH - listH);
		scroll = Math.min(scroll, maxScroll);
	}

	function refreshRow(row:PackRow):Void
	{
		var info = ContentPacks.getInfo(row.pack.path);
		var installed:String = info == null ? null : info.version;
		var remote:String = row.pack.version;

		var stateText:String;
		if (installed == null)
			stateText = Language.getPhrase('pack_mgr.not_installed', 'Not installed');
		else if (remote != null && backend.ContentPacks.compareVersions(remote, installed) > 0)
			stateText = Language.getPhrase('pack_mgr.update_from', 'v{1} → v{2}', [installed, remote]);
		else
			stateText = Language.getPhrase('pack_mgr.up_to_date', 'Installed v{1}', [installed]);

		row.infoText.text = stateText;
		row.infoText.updateHitbox();

		var size:Int = mode == PER_FILE ? row.pack.filesSize : row.pack.zipSize;
		row.sizeText.text = size > 0 ? formatSize(size) : '';
		row.sizeText.updateHitbox();
	}

	function refreshModeLabel():Void
	{
		modeText.text = Language.getPhrase('pack_mgr.mode', 'Download mode');
		modeFileBtn.label.text = Language.getPhrase('pack_mgr.mode_file', 'Per file');
		modeZipBtn.label.text = Language.getPhrase('pack_mgr.mode_zip', 'Whole zip');
		refreshModeButtons();
	}

	function refreshModeButtons():Void
	{
		modeFileBtn.active = mode == PER_FILE;
		modeZipBtn.active = mode == ZIP_ARCHIVE;
	}

	// ============================================================
	//  交互
	// ============================================================

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (closing) return;

		var mx:Float = OptionInput.mouseX();
		var my:Float = OptionInput.mouseY();
		var jp:Bool = FlxG.mouse.justPressed;
		var pr:Bool = FlxG.mouse.pressed;
		var jr:Bool = FlxG.mouse.justReleased;

		if (controls.BACK && !busy)
		{
			close();
			return;
		}

		if (busy)
		{
			if (cancelBtn.update(mx, my, jp, pr, jr)) PackUpdater.cancel();
			return;
		}

		if (modeFileBtn.update(mx, my, jp, pr, jr))
		{
			mode = PER_FILE;
			refreshModeButtons();
			for (row in rows) refreshRow(row);
		}
		if (modeZipBtn.update(mx, my, jp, pr, jr))
		{
			mode = ZIP_ARCHIVE;
			refreshModeButtons();
			for (row in rows) refreshRow(row);
		}

		if (closeBtn.update(mx, my, jp, pr, jr))
		{
			close();
			return;
		}
		if (importBtn.update(mx, my, jp, pr, jr))
		{
			pickLocalZip();
			return;
		}
		if (allBtn.update(mx, my, jp, pr, jr))
		{
			startAll();
			return;
		}

		// 列表点击：下载单个包
		if (jp)
		{
			for (row in rows)
			{
				if (mx >= row.bg.x && mx <= row.bg.x + row.bg.width && my >= row.bg.y && my <= row.bg.y + row.bg.height)
				{
					startOne(row.pack);
					return;
				}
			}
		}

		if (FlxG.mouse.wheel != 0 && maxScroll > 0)
		{
			scroll = Math.max(0, Math.min(maxScroll, scroll - FlxG.mouse.wheel * 60));
			layoutRows();
		}
	}

	function layoutRows():Void
	{
		for (i in 0...rows.length)
		{
			var row:PackRow = rows[i];
			var y:Float = listTop + i * (ROW_H + 8) - scroll;
			row.bg.y = y;
			row.nameText.y = y + 10;
			row.infoText.y = y + 36;
			row.sizeText.y = y + 22;
			applyRowVisibility(row, y);
		}
	}

	/** 超出列表视口的行整行隐藏（不做裁剪，见 skill fnf-flixel-scroll-list）。 */
	function applyRowVisibility(row:PackRow, y:Float):Void
	{
		var visibleRow:Bool = y + ROW_H <= listTop + listH + 0.5 && y >= listTop - 0.5;
		row.bg.visible = visibleRow;
		row.nameText.visible = visibleRow;
		row.infoText.visible = visibleRow;
		row.sizeText.visible = visibleRow;
	}

	// ============================================================
	//  任务
	// ============================================================

	function startAll():Void
	{
		var list:Array<RemotePack> = [];
		for (row in rows)
		{
			var info = ContentPacks.getInfo(row.pack.path);
			var installed:String = info == null ? null : info.version;
			if (installed == null || (row.pack.version != null && backend.ContentPacks.compareVersions(row.pack.version, installed) > 0))
				list.push(row.pack);
		}

		if (list.length < 1)
		{
			statusText.text = Language.getPhrase('pack_mgr.all_latest', 'All packs are up to date.');
			statusText.color = UITheme.textSecondary;
			return;
		}

		queue = list;
		queueIndex = 0;
		busy = true;
		statusText.color = UITheme.textSecondary;
		runNext();
	}

	function startOne(pack:RemotePack):Void
	{
		queue = [pack];
		queueIndex = 0;
		busy = true;
		statusText.color = UITheme.textSecondary;
		runNext();
	}

	function runNext():Void
	{
		if (queueIndex >= queue.length)
		{
			busy = false;
			statusText.text = Language.getPhrase('pack_mgr.done_all', 'All selected packs are installed.');
			statusText.color = 0xFF7ED47E;
			refreshList();
			if (onChanged != null) onChanged();
			return;
		}

		var pack:RemotePack = queue[queueIndex];
		PackUpdater.install(pack, mode, function(ratio:Float, status:String) {
			if (!uiAlive) return;
			statusText.text = status;
			statusText.color = UITheme.textSecondary;
			statusText.updateHitbox();
		}, function(error:String) {
			if (!uiAlive) return;
			if (error != null)
			{
				busy = false;
				statusText.text = Language.getPhrase('pack_mgr.failed', '{1} failed: {2}', [pack.name, error]);
				statusText.color = 0xFFFF7A7A;
				refreshList();
				return;
			}
			queueIndex++;
			runNext();
		});
	}

	// ============================================================
	//  本地导入
	// ============================================================

	function pickLocalZip():Void
	{
		if (dlg == null) dlg = new FileDialogHandler();
		// 二进制：别让文件选择器把几百 MB 的 zip 当 UTF-8 文本读一遍
		dlg.readData = false;
		dlg.open(null, Language.getPhrase('pack_mgr.pick_zip', 'Select a content pack zip'),
			[new FileFilter('Zip', '*.zip')], function() {
				var path:String = dlg.path;
				if (path == null || path.length < 1) return;
				busy = true;
				statusText.color = UITheme.textSecondary;
				PackUpdater.installLocalZip(path, function(ratio:Float, status:String) {
					if (!uiAlive) return;
					statusText.text = status;
					statusText.updateHitbox();
				}, function(error:String) {
					if (!uiAlive) return;
					busy = false;
					if (error != null)
					{
						statusText.text = Language.getPhrase('pack_mgr.import_failed', 'Import failed: {1}', [error]);
						statusText.color = 0xFFFF7A7A;
						return;
					}
					statusText.text = Language.getPhrase('pack_mgr.import_done', 'Imported. Reopen the list to see it.');
					statusText.color = 0xFF7ED47E;
					refreshList();
					if (onChanged != null) onChanged();
				});
			}, function() {}, function() {});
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

	static function formatSize(bytes:Int):String
	{
		if (bytes >= 1024 * 1024 * 1024) return '${Math.round(bytes / (1024 * 1024 * 1024) * 10) / 10} GB';
		if (bytes >= 1024 * 1024) return '${Math.round(bytes / (1024 * 1024))} MB';
		if (bytes >= 1024) return '${Math.round(bytes / 1024)} KB';
		return '$bytes B';
	}

	override function close():Void
	{
		if (closing) return;
		closing = true;
		if (busy) PackUpdater.cancel();
		super.close();
	}

	override function destroy():Void
	{
		uiAlive = false;
		OptionInput.unbind(this);
		if (host != null)
		{
			host.persistentUpdate = prevPersistentUpdate;
			host = null;
		}
		if (instance == this) instance = null;
		rows = [];
		super.destroy();
	}
}

private class PackRow
{
	public var pack:RemotePack;
	public var bg:Rect;
	public var nameText:FlxText;
	public var infoText:FlxText;
	public var sizeText:FlxText;

	public function new() {}
}

/** 面板按钮：底色 + 居中文字，按下变暗，松开且仍在按钮上才触发。 */
private class PackButton
{
	public var bg:Rect;
	public var label:FlxText;
	public var active:Bool = false;

	var baseColor:FlxColor;
	var hoverColor:FlxColor;
	var pressColor:FlxColor;
	var down:Bool = false;

	public function new(w:Float, h:Float, text:String, baseColor:FlxColor, hoverColor:FlxColor, pressColor:FlxColor, textColor:FlxColor)
	{
		this.baseColor = baseColor;
		this.hoverColor = hoverColor;
		this.pressColor = pressColor;

		bg = new Rect(0, 0, w, h, 4, 4, baseColor, 1);
		bg.scrollFactor.set();

		label = new FlxText(0, 0, w, text, 15);
		label.setFormat(Paths.font('vcr.ttf'), 15, textColor, CENTER);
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
		var color:FlxColor = pressedNow ? pressColor : (over ? hoverColor : baseColor);
		bg.color = active ? UITheme.accent : color;
		label.alpha = pressedNow ? 0.85 : 1;
		return clicked;
	}
}
#end
