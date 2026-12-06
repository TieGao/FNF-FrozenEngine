package states.editors;

import flixel.FlxSubState;
import flixel.util.FlxSave;
import flixel.util.FlxSort;
import flixel.util.FlxSpriteUtil;
import flixel.util.FlxStringUtil;
import flixel.util.FlxDestroyUtil;
import flixel.input.keyboard.FlxKey;

import lime.utils.Assets;
import lime.media.AudioBuffer;

import flash.media.Sound;
import flash.net.FileFilter;
import flash.geom.Rectangle;

import haxe.Json;
import haxe.Exception;
import haxe.io.Bytes;

import states.editors.content.MetaNote;
import states.editors.content.VSlice;
import states.editors.content.ChartConvertCore.ChartImportInfo;
import states.editors.content.ChartImportDialog.ChartConvertOptions;
import states.editors.content.OsuArchiveExtractor.ExtractResult;
import states.editors.content.ChartAudioImportWizard;
import states.editors.content.ChartAudioImportWizard.ChartAudioImportResult;
import states.editors.content.NewChartDialog.NewChartRequest;
import states.editors.content.Prompt;
import states.editors.content.*;
import states.editors.content.ChartMinimap.ChartMinimapPanel;
import states.editors.content.ChartMinimap.ChartMinimapSection;

import substates.ChartSourceSelectSubstate;

import backend.Song;
import backend.StageData;
import backend.Highscore;
import backend.Difficulty;
import backend.Language;

import objects.Character;
import objects.HealthIcon;
import objects.Note;
import objects.StrumNote;

using DateTools;

typedef UndoStruct = {
	var action:UndoAction;
	var data:Dynamic;
}

enum abstract UndoAction(String)
{
	var ADD_NOTE = 'Add Note';
	var DELETE_NOTE = 'Delete Note';
	var MOVE_NOTE = 'Move Note';
	var SELECT_NOTE = 'Select Note';
}

enum abstract ChartingTheme(String)
{
	var LIGHT = 'light';
	var DARK = 'dark';
	var DEFAULT = 'default';
	var VSLICE = 'vslice';
	var CUSTOM = 'custom';
}

enum abstract WaveformTarget(String)
{
	var INST = 'inst';
	var PLAYER = 'voc';
	var OPPONENT = 'opp';
}

class ChartingState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	public static final defaultEvents:Array<Array<String>> =
	[
		['', "Nothing. Yep, that's right."], //Always leave this one empty pls
		['Dadbattle Spotlight', "Used in Dad Battle,\nValue 1: 0/1 = ON/OFF,\n2 = Target Dad\n3 = Target BF"],
		['Hey!', "Plays the \"Hey!\" animation from Bopeebo,\nValue 1: BF = Only Boyfriend, GF = Only Girlfriend,\nSomething else = Both.\nValue 2: Custom animation duration,\nleave it blank for 0.6s"],
		['Set GF Speed', "Sets GF head bopping speed,\nValue 1: 1 = Normal speed,\n2 = 1/2 speed, 4 = 1/4 speed etc.\nUsed on Fresh during the beatbox parts.\n\nWarning: Value must be integer!"],
		['Philly Glow', "Exclusive to Week 3\nValue 1: 0/1/2 = OFF/ON/Reset Gradient\n \nNo, i won't add it to other weeks."],
		['Kill Henchmen', "For Mom's songs, don't use this please, i love them :("],
		['Add Camera Zoom', "Used on MILF on that one \"hard\" part\nValue 1: Camera zoom add (Default: 0.015)\nValue 2: UI zoom add (Default: 0.03)\nLeave the values blank if you want to use Default."],
		['BG Freaks Expression', "Should be used only in \"school\" Stage!"],
		['Trigger BG Ghouls', "Should be used only in \"schoolEvil\" Stage!"],
		['Play Animation', "Plays an animation on a Character,\nonce the animation is completed,\nthe animation changes to Idle\n\nValue 1: Animation to play.\nValue 2: Character (Dad, BF, GF)"],
		['Camera Follow Pos', "Value 1: X\nValue 2: Y\n\nThe camera won't change the follow point\nafter using this, for getting it back\nto normal, leave both values blank."],
		['Alt Idle Animation', "Sets a specified postfix after the idle animation name.\nYou can use this to trigger 'idle-alt' if you set\nValue 2 to -alt\n\nValue 1: Character to set (Dad, BF or GF)\nValue 2: New postfix (Leave it blank to disable)"],
		['Screen Shake', "Value 1: Camera shake\nValue 2: HUD shake\n\nEvery value works as the following example: \"1, 0.05\".\nThe first number (1) is the duration.\nThe second number (0.05) is the intensity."],
		['Change Character', "Value 1: Character to change (Dad, BF, GF)\nValue 2: New character's name"],
		['Change Scroll Speed', "Value 1: Scroll Speed Multiplier (1 is default)\nValue 2: Time it takes to change fully in seconds."],
		['Set Property', "Value 1: Variable name\nValue 2: New value"],
		['Play Sound', "Value 1: Sound file name\nValue 2: Volume (Default: 1), ranges from 0 to 1"]
	];
	
	public static var keysArray:Array<FlxKey> = [ONE, TWO, THREE, FOUR, FIVE, SIX, SEVEN, EIGHT]; //Used for Vortex Editor
	public static var SHOW_EVENT_COLUMN = true;
	public static var GRID_COLUMNS_PER_PLAYER = 4;
	public static var GRID_PLAYERS = 2;
	public static var GRID_SIZE = 40;
	static inline var MIDI_LIVE_NOTE_ID:Int = 0x4D494449; // 'MIDI'，标记实时面板写入的音符
	final BACKUP_EXT = '.bkp';

	public var quantizations:Array<Int> = [
		4,
		8,
		12,
		16,
		20,
		24,
		32,
		48,
		64,
		96,
		192
	];
	public var quantColors:Array<FlxColor> = [
		0xFFDF0000,
		0xFF4040CF,
		0xFFAF00AF,
		0xFFFFAF00,
		0xFFFFFFFF,
		0xFFFFA0FF,
		0xFFFF6030,
		0xFF00CFCF,
		0xFF00CF00,
		0xFF9F9F9F,
		0xFF3F3F3F,
	];
	var curQuant(default, set):Int = 16;
	function set_curQuant(v:Int)
	{
		curQuant = v;
		updateVortexColor();
		return curQuant;
	}
	function updateVortexColor()
		vortexIndicator.color = quantColors[Std.int(FlxMath.bound(quantizations.indexOf(curQuant), 0, quantColors.length - 1))];

	var sectionFirstNoteID:Int = 0;
	var sectionFirstEventID:Int = 0;
	var curSec:Int = 0;

	var chartEditorSave:FlxSave;
	var chartMinimap:ChartMinimap;
	var notePreviewStrip:FlxSprite;
	var notePreviewEnabled:Bool = true;
	/** 预览条只在谱面或选中变化时重建；换节不重建（它是全曲概览，与当前节无关） */
	var previewStripDirty:Bool = true;
	var previewStripCooldown:Float = 0;

	// ---- 性能探针（F3 开关，默认关闭）：按阶段累计耗时，每 60 帧输出一次 ----
	var profOn:Bool = false;
	var profAcc:Map<String, Float> = new Map();
	var profFrames:Int = 0;
	var profT:Float = 0;
	var overlappingNotes:Map<MetaNote, Bool> = new Map();
	/** 拖拽缩略图前音频是否在播放：松手后只恢复本来就在播的情况 */
	var minimapWasPlaying:Bool = false;
	var mainBox:PsychUIBox;
	var mainBoxPosition:FlxPoint = FlxPoint.get(920, 40);
	var infoBox:PsychUIBox;
	var infoBoxPosition:FlxPoint = FlxPoint.get(1000, 360);
	var upperBox:PsychUIBox;
	
	var camUI:FlxCamera;

	var prevGridBg:ChartingGridSprite;
	var gridBg:ChartingGridSprite;
	var nextGridBg:ChartingGridSprite;
	var waveformSprite:FlxSprite; // 人声轨（左半，玩家）
	var waveformSpriteOpp:FlxSprite; // 人声轨（右半，对手）
	var waveformSpriteInst:FlxSprite; // 器乐轨（整条，垫在两条人声下面）
	var audioGeneration:Int = 0;
	var waveformCache:Map<String, Array<Array<Array<Float>>>> = new Map();
	var scrollY:Float = 0;
	
	var zoomList:Array<Float> = [
		0.25,
		0.5,
		1,
		2,
		3,
		4,
		6,
		8,
		12,
		16,
		24
	];
	var curZoom:Float = 1;

	var mustHitIndicator:FlxSprite;
	var eventIcon:FlxSprite;
	var icons:Array<HealthIcon> = [];

	var events:Array<EventMetaNote> = [];
	var notes:Array<MetaNote> = [];

	/**
	 * 从外置 events 文件并进来、只用于显示的事件数组（按引用识别）。
	 * PlayState 现在内嵌与外置都读，这些事件绝不能写回谱面，否则同一事件触发两次。
	 */
	var externalEventData:Array<Dynamic> = [];
	/** 本次编辑的谱面所对应的事件文件后缀（'pico' / 'erect' / 'bf' …）；null = base 的 events.json */
	var eventsSuffix:String = null;
	var eventsSuffixResolved:Bool = false;
	var externalEventsMerged:Bool = false;

	var behindRenderedNotes:FlxTypedGroup<MetaNote> = new FlxTypedGroup<MetaNote>();
	var curRenderedNotes:FlxTypedGroup<MetaNote> = new FlxTypedGroup<MetaNote>();
	var midiGhostNotes:FlxTypedGroup<FlxSprite> = new FlxTypedGroup<FlxSprite>();
	var movingNotes:FlxTypedGroup<MetaNote> = new FlxTypedGroup<MetaNote>();

	var midiLiveSession:MidiLiveSession = null;
	var midiLivePanel:MidiLivePanel = null;
	var eventLockOverlay:FlxSprite;
	var vortexIndicator:FlxSprite;
	var strumLineNotes:FlxTypedGroup<StrumNote> = new FlxTypedGroup<StrumNote>();
	var dummyArrow:FlxSprite;
	var isMovingNotes:Bool = false;
	var movingNotesLastData:Int = 0;
	var movingNotesLastY:Float = 0;
	
	var vocals:FlxSound = new FlxSound();
	var opponentVocals:FlxSound = new FlxSound();

	var timeLine:FlxSprite;
	var infoText:FlxText;

	var autoSaveIcon:FlxSprite;
	var outputTxt:FlxText;

	var selectionStart:FlxPoint = FlxPoint.get();
	var selectionBox:FlxSprite;

	var _shouldReset:Bool = true;
	public function new(?shouldReset:Bool = true)
	{
		this._shouldReset = shouldReset;
		super();
	}

	var bg:FlxSprite;
	var theme:ChartingTheme = DEFAULT;

	var copiedNotes:Array<Dynamic> = [];
	var copiedEvents:Array<Dynamic> = [];
	
	var _keysPressedBuffer:Array<Bool> = [];

	var tipBg:FlxSprite;
	var fullTipText:FlxText;
	
	var vortexEnabled:Bool = false;
	// 三条波形各自独立开关（固定位置：Inst 整条 / Player 左半 / Opponent 右半）
	var waveformInst:Bool = false;
	var waveformPlayer:Bool = false;
	var waveformOpponent:Bool = false;
	// 人声颜色是否跟随角色小图标主色（Inst 不受影响）
	var waveformFollowIcons:Bool = false;
	var chartAudioCategory:String = null;

	override function create()
	{
		if(Difficulty.list.length < 1) Difficulty.resetList();
		_keysPressedBuffer.resize(keysArray.length);

		if(_shouldReset) Conductor.songPosition = 0;
		persistentUpdate = false;
		FlxG.mouse.visible = true;
		FlxG.sound.list.add(vocals);
		FlxG.sound.list.add(opponentVocals);

		vocals.autoDestroy = false;
		vocals.looped = true;
		opponentVocals.autoDestroy = false;
		opponentVocals.looped = true;

		initPsychCamera();
		updateColumnConfig(PlayState.SONG);
		camUI = new FlxCamera();
		camUI.bgColor.alpha = 0;
		FlxG.cameras.add(camUI, false);

		chartEditorSave = new FlxSave();
		chartEditorSave.bind('chart_editor_data', CoolUtil.getSavePath());
		EditorAudioState.load(chartEditorSave);

		bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.scrollFactor.set();
		add(bg);

		if(chartEditorSave.data.autoSave != null) autoSaveCap = chartEditorSave.data.autoSave;
		if(chartEditorSave.data.backupLimit != null) backupLimit = chartEditorSave.data.backupLimit;
		if(chartEditorSave.data.vortex != null) vortexEnabled = chartEditorSave.data.vortex;
		loadWaveformPrefs();

		if(chartEditorSave.data.customBgColor == null) chartEditorSave.data.customBgColor = '303030';
		if(chartEditorSave.data.customGridColors == null || chartEditorSave.data.customGridColors.length < 2)
			chartEditorSave.data.customGridColors = ['DFDFDF', 'BFBFBF'];
		if(chartEditorSave.data.customNextGridColors == null || chartEditorSave.data.customNextGridColors.length < 2)
			chartEditorSave.data.customNextGridColors = ['5F5F5F', '4A4A4A'];
		
		changeTheme(chartEditorSave.data.theme != null ? chartEditorSave.data.theme : DEFAULT, false);

		createGrids();

		// 顺序即绘制顺序：Inst 垫在最底，两条人声盖在上面
		// 三条都用 unique 位图：波形是自绘 pixels，共享位图会被后画的那条覆盖，dispose 时还会误伤别人
		waveformSpriteInst = new FlxSprite(gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0), 0).makeGraphic(1, 1, 0x00FFFFFF, true);
		waveformSpriteInst.scrollFactor.x = 0;
		waveformSpriteInst.visible = false;
		add(waveformSpriteInst);

		waveformSprite = new FlxSprite(gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0), 0).makeGraphic(1, 1, 0x00FFFFFF, true);
		waveformSprite.scrollFactor.x = 0;
		waveformSprite.visible = false;
		add(waveformSprite);

		waveformSpriteOpp = new FlxSprite(gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0), 0).makeGraphic(1, 1, 0x00FFFFFF, true);
		waveformSpriteOpp.scrollFactor.x = 0;
		waveformSpriteOpp.visible = false;
		add(waveformSpriteOpp);

		dummyArrow = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		dummyArrow.setGraphicSize(GRID_SIZE, GRID_SIZE);
		dummyArrow.updateHitbox();
		dummyArrow.scrollFactor.x = 0;
		add(dummyArrow);

		vortexIndicator = new FlxSprite(gridBg.x - GRID_SIZE, FlxG.height/2).loadGraphic(Paths.image('editors/vortex_indicator'));
		vortexIndicator.setGraphicSize(GRID_SIZE);
		vortexIndicator.updateHitbox();
		vortexIndicator.scrollFactor.set();
		vortexIndicator.active = false;
		updateVortexColor();
		add(vortexIndicator);
		add(strumLineNotes);

		add(behindRenderedNotes);
		add(curRenderedNotes);
		add(midiGhostNotes);
		add(movingNotes);

		eventLockOverlay = new FlxSprite(gridBg.x, 0).makeGraphic(1, 1, FlxColor.BLACK);
		eventLockOverlay.alpha = 0.6;
		eventLockOverlay.visible = false;
		eventLockOverlay.scrollFactor.x = 0;
		eventLockOverlay.scale.x = GRID_SIZE;
		eventLockOverlay.updateHitbox();
		add(eventLockOverlay);

		timeLine = new FlxSprite(gridBg.x, 0).makeGraphic(1, 1, FlxColor.WHITE);
		timeLine.setGraphicSize(Std.int(gridBg.width), 4);
		timeLine.updateHitbox();
		timeLine.screenCenter(Y);
		timeLine.scrollFactor.set();
		add(timeLine);
		
		vortexIndicator.visible = strumLineNotes.visible = strumLineNotes.active = vortexEnabled;
		createStrumLineNotes();
		createGridIndicators();
		
		selectionBox = new FlxSprite().makeGraphic(1, 1, FlxColor.CYAN);
		selectionBox.alpha = 0.4;
		selectionBox.blend = ADD;
		selectionBox.scrollFactor.set();
		selectionBox.visible = false;
		add(selectionBox);

		infoBox = new PsychUIBox(infoBoxPosition.x, infoBoxPosition.y, 220, 220, ['Information']);
		infoBox.scrollFactor.set();
		infoBox.cameras = [camUI];
		infoText = new FlxText(15, 15, 230, '', 16);
		infoText.scrollFactor.set();
		infoBox.getTab('Information').menu.add(infoText);
		add(infoBox);

		mainBox = new PsychUIBox(mainBoxPosition.x, mainBoxPosition.y, 300, 280, ['Charting', 'Data', 'Events', 'Note', 'Section', 'Song']);
		mainBox.selectedName = 'Song';
		mainBox.scrollFactor.set();
		mainBox.cameras = [camUI];
		add(mainBox);

		autoSaveIcon = new FlxSprite(50).loadGraphic(Paths.image('editors/autosave'));
		autoSaveIcon.screenCenter(Y);
		autoSaveIcon.scale.set(0.6, 0.6);
		autoSaveIcon.antialiasing = ClientPrefs.data.antialiasing;
		autoSaveIcon.scrollFactor.set();
		autoSaveIcon.alpha = 0;
		add(autoSaveIcon);

		// save data positions for the UI boxes
		if(chartEditorSave.data.mainBoxPosition != null && chartEditorSave.data.mainBoxPosition.length > 1)
			mainBox.setPosition(chartEditorSave.data.mainBoxPosition[0], chartEditorSave.data.mainBoxPosition[1]);
		if(chartEditorSave.data.infoBoxPosition != null && chartEditorSave.data.infoBoxPosition.length > 1)
			infoBox.setPosition(chartEditorSave.data.infoBoxPosition[0], chartEditorSave.data.infoBoxPosition[1]);

		upperBox = new PsychUIBox(40, 40, 330, 300, ['File', 'Edit', 'View']);
		upperBox.scrollFactor.set();
		upperBox.isMinimized = true;
		upperBox.minimizeOnFocusLost = true;
		upperBox.canMove = false;
		upperBox.cameras = [camUI];
		upperBox.bg.visible = false;
		add(upperBox);

		outputTxt = new FlxText(25, FlxG.height - 50, FlxG.width - 50, '', 20);
		outputTxt.borderSize = 2;
		outputTxt.borderStyle = OUTLINE_FAST;
		outputTxt.scrollFactor.set();
		outputTxt.cameras = [camUI];
		outputTxt.alpha = 0;
		add(outputTxt);

		if(PlayState.SONG == null) //Atleast try to avoid crashes
		{
			openNewChart();
		}

		updateJsonData();
		
		// TABS
		////// for main box
		addChartingTab();
		addDataTab();
		addEventsTab();
		addNoteTab();
		addSectionTab();
		addSongTab();
		
		////// for upper box
		addFileTab();
		addEditTab();
		addViewTab();
		//
		notePreviewStrip = new FlxSprite(0, 0).makeGraphic(1, 1, 0x00FFFFFF);
		notePreviewStrip.scrollFactor.set();
		notePreviewStrip.cameras = [camUI];
		notePreviewStrip.visible = false;
		add(notePreviewStrip);

		// 谱面缩略图（密度条）：点击/拖拽跳转时间，齿轮开 Win8 设置面板。
		// 设置跟着编辑器自己的 chart_editor_data 走
		chartMinimap = new ChartMinimap(chartEditorSave);
		chartMinimap.buildSections = buildMinimapSections;
		chartMinimap.getPlayheadPos = function() return FlxG.sound.music != null ? FlxG.sound.music.time : 0;
		chartMinimap.onSeek = seekToMinimapTime;
		chartMinimap.onScrubStart = function()
		{
			minimapWasPlaying = FlxG.sound.music != null && FlxG.sound.music.playing;
			if (minimapWasPlaying) setSongPlaying(false);
		};
		chartMinimap.onScrubEnd = function()
		{
			if (minimapWasPlaying) setSongPlaying(true);
			minimapWasPlaying = false;
		};
		chartMinimap.openSettings = function() openSubState(new ChartMinimapPanel(chartMinimap, camUI));
		chartMinimap.cameras = [camUI];
		add(chartMinimap);

		loadMusic();
		reloadNotesDropdowns();
		if(!_shouldReset)
		{
			vocals.time = opponentVocals.time = FlxG.sound.music.time = Conductor.songPosition - Conductor.offset;
			if(FlxG.sound.music.time >= vocals.length)
				vocals.pause();
			if(FlxG.sound.music.time >= opponentVocals.length)
				opponentVocals.pause();
		}

		reloadNotes();
		updateGridVisibility();

		// CHARACTERS FOR THE DROP DOWNS
		var gameOverCharacters:Array<String> = loadFileList('characters/', 'data/characterList.txt');
		var characterList:Array<String> = gameOverCharacters.filter((name:String) -> (!name.endsWith('-dead') && !name.endsWith('-death')));
		playerDropDown.list = characterList;
		opponentDropDown.list = characterList;
		girlfriendDropDown.list = characterList;

		gameOverCharacters.insert(0, '');
		gameOverCharacters.sort(function(a:String, b:String)
		{
			if((a == '' || a.endsWith('-dead') || a.endsWith('-death')) && !(b == '' || b.endsWith('-dead') || b.endsWith('-death'))) return -1; //Prioritize "-dead" or "-death" characters
			return 0;
		});
		gameOverCharDropDown.list = gameOverCharacters;

		stageDropDown.list = loadFileList('stages/', 'data/stageList.txt');
		onChartLoaded();

		var tipText:FlxText = new FlxText(FlxG.width - 210, FlxG.height - 30, 200, 'Press F1 for Help', 20);
		tipText.cameras = [camUI];
		tipText.setFormat(null, 16, FlxColor.WHITE, RIGHT);
		tipText.borderColor = FlxColor.BLACK;
		tipText.scrollFactor.set();
		tipText.borderSize = 1;
		tipText.active = false;
		add(tipText);

		tipBg = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		tipBg.cameras = [camUI];
		tipBg.scale.set(FlxG.width, FlxG.height);
		tipBg.updateHitbox();
		tipBg.scrollFactor.set();
		tipBg.visible = tipBg.active = false;
		tipBg.alpha = 0.6;
		add(tipBg);
		
		fullTipText = new FlxText(0, 0, FlxG.width - 200);
		fullTipText.setFormat(Paths.font('vcr.ttf'), 24, FlxColor.WHITE, CENTER);
		fullTipText.antialiasing = ClientPrefs.data.antialiasing;
		fullTipText.cameras = [camUI];
		fullTipText.scrollFactor.set();
		fullTipText.visible = fullTipText.active = false;
		var defaultChartingHelp:String = [
			"W/S/Mouse Wheel - Move Conductor's Time",
			"A/D - Change Sections",
			"Q/E - Decrease/Increase Note Sustain Length",
			"Hold Shift/Alt to Increase/Decrease move by 4x",
			"",
			"F12 - Preview Chart",
			"Enter - Playtest Chart",
			"Space - Stop/Resume song",
			"",
			"Alt + Click - Select Note(s)",
			"Shift + Click - Select/Unselect Note(s)",
			"Right Click - Selection Box",
			"",
			"R - Reset Section",
			"Shift + R - Go Back to the Start of the Song",
			"Z/X - Zoom in/out",
			"Left/Right - Change Snap",
			#if FLX_PITCH
			"Left Bracket / Right Bracket - Change Song Playback Rate",
			"ALT + Left Bracket / Right Bracket - Reset Song Playback Rate",
			#end
			"G - Switch Right Panel Tab",
			"",
			"Ctrl + Z - Undo",
			"Ctrl + Y - Redo",
			"Ctrl + X - Cut Selected Notes",
			"Ctrl + C - Copy Selected Notes",
			"Ctrl + V - Paste Copied Notes",
			"Ctrl + A - Select all in current Section",
			"Ctrl + S - Quicksave",
		].join('\n');
		fullTipText.text = Language.getPhrase('charting_help_list', defaultChartingHelp);
		fullTipText.screenCenter();
		add(fullTipText);
		super.create();
	}

	var gridColors:Array<FlxColor>;
	var gridColorsOther:Array<FlxColor>;
	function changeTheme(changeTo:ChartingTheme, ?doSave:Bool = true)
	{
		var oldTheme:ChartingTheme = theme;
		theme = changeTo;
		chartEditorSave.data.theme = changeTo;
		if(doSave) chartEditorSave.flush();

		switch(theme)
		{
			case LIGHT:
				bg.color = 0xFFA0A0A0;
				gridColors = [0xFFDFDFDF, 0xFFBFBFBF];
				gridColorsOther = [0xFF5F5F5F, 0xFF4A4A4A];
			case DARK:
				bg.color = 0xFF222222;
				gridColors = [0xFF3F3F3F, 0xFF2F2F2F];
				gridColorsOther = [0xFF1F1F1F, 0xFF111111];
			case VSLICE:
				bg.color = 0xFF673AB7;
				gridColors = [0xFFD0D0D0, 0xFFAFAFAF];
				gridColorsOther = [0xFF595959, 0xFF464646];
			case CUSTOM:
				bg.color = CoolUtil.colorFromString(chartEditorSave.data.customBgColor);
				gridColors = [CoolUtil.colorFromString(chartEditorSave.data.customGridColors[0]), CoolUtil.colorFromString(chartEditorSave.data.customGridColors[1])];
				gridColorsOther = [CoolUtil.colorFromString(chartEditorSave.data.customNextGridColors[0]), CoolUtil.colorFromString(chartEditorSave.data.customNextGridColors[1])];
			default:
				bg.color = 0xFF303030;
				gridColors = [0xFFDFDFDF, 0xFFBFBFBF];
				gridColorsOther = [0xFF5F5F5F, 0xFF4A4A4A];
		}

		if(theme != oldTheme || theme == CUSTOM)
		{
			if(gridBg != null)
			{
				gridBg.loadGrid(gridColors[0], gridColors[1]);
				gridBg.vortexLineEnabled = vortexEnabled;
				gridBg.vortexLineSpace = GRID_SIZE * 4 * curZoom;
			}
			if(prevGridBg != null)
			{
				prevGridBg.loadGrid(gridColorsOther[0], gridColorsOther[1]);
				prevGridBg.vortexLineEnabled = vortexEnabled;
				prevGridBg.vortexLineSpace = GRID_SIZE * 4 * curZoom;
			}
			if(nextGridBg != null)
			{
				nextGridBg.loadGrid(gridColorsOther[0], gridColorsOther[1]);
				nextGridBg.vortexLineEnabled = vortexEnabled;
				nextGridBg.vortexLineSpace = GRID_SIZE * 4 * curZoom;
			}
		}
	}

	function openNewChart()
	{
		var song:SwagSong = {
			song: 'Test',
			notes: [],
			events: [],
			bpm: 150,
			needsVoices: true,
			speed: 1,
			offset: 0,

			player1: 'bf',
			player2: 'dad',
			gfVersion: 'gf',
			stage: 'stage',
			format: 'psych_v1'
		};
		Song.chartPath = null;
		loadChart(song);
	}

	/**
	 * 新建谱面向导入口：收集存放类型 / 歌名 / BPM（mod 另选模组与 week.json），
	 * 确认后由 createNewChart 落地目录、空谱与音频。
	 */
	function openNewChartWizard()
	{
		openSubState(new NewChartDialog(function(req:NewChartRequest)
		{
			createNewChart(req);
		}));
	}

	/**
	 * 递归建目录（createDirectory 不递归，父目录要先建好）。
	 */
	function mkdirChartRecursive(path:String):Void
	{
		#if sys
		if (FileSystem.exists(path)) return;
		var parent:String = path.substring(0, path.lastIndexOf('/'));
		if (parent.length > 0 && !FileSystem.exists(parent)) mkdirChartRecursive(parent);
		try { FileSystem.createDirectory(path); } catch (e:Dynamic) {}
		#end
	}

	/**
	 * 把新歌追加进 week.json 的 songs 元组（幂等：同名条目已存在则跳过）。
	 */
	function appendSongToWeek(weekPath:String, songName:String):Void
	{
		#if sys
		try
		{
			if (weekPath == null || weekPath.length < 1 || !FileSystem.exists(weekPath)) return;
			var week:Dynamic = Json.parse(File.getContent(weekPath));
			if (week == null || week.songs == null) return;
			for (entry in cast(week.songs, Array<Dynamic>))
			{
				if (entry != null && entry.length > 0 && Std.string(entry[0]) == songName) return;
			}
			var entry:Array<Dynamic> = [songName, 'dad', [146, 113, 253]];
			week.songs.push(entry);
			File.saveContent(weekPath, Json.stringify(week, null, '\t'));
		}
		catch (e:Dynamic)
		{
			showOutput('Warning: could not update week.json: $e', true);
		}
		#end
	}

	/**
	 * 落地一张新谱面：建目录、写空谱、（mod）追加 week 条目、复制音频，最后载入编辑器。
	 */
	function createNewChart(req:NewChartRequest):Void
	{
		#if sys
		try
		{
			var songPath:String = Paths.formatToSongPath(req.songName);
			var isMod:Bool = (req.kind == 'mod');
			var dir:String = isMod ? 'mods/${req.mod}/data/$songPath' : '${Paths.CHART_ROOT}/$songPath';
			dir = StringTools.replace(dir, '\\', '/');
			mkdirChartRecursive(dir);

			var song:SwagSong = {
				song: req.songName,
				notes: [],
				events: [],
				bpm: req.bpm,
				needsVoices: true,
				speed: 1,
				offset: 0,
				player1: 'bf',
				player2: 'dad',
				gfVersion: 'gf',
				stage: 'stage',
				format: 'psych_v1'
			};
			var chartPath:String = '$dir/$songPath.json';
			File.saveContent(chartPath, PsychJsonPrinter.print(song, ['sectionNotes', 'events']));

			if (isMod) appendSongToWeek(req.weekPath, req.songName);

			// 先切到目标模组：人声 postfix 要按这个模组里的角色 JSON 取，不能用上一个模组的
			if (isMod) Mods.currentModDirectory = req.mod;

			var wizard:ChartAudioImportWizard = new ChartAudioImportWizard();
			wizard.importVocals = true;
			// 目标目录是刚建的空目录，同名槽位只可能是上次失败留下的，直接替换
			wizard.overwrite = true;
			applyAudioWizardPostfixes(wizard, song);
			wizard.start(dir, function(res:ChartAudioImportResult)
			{
				chartAudioCategory = null;
				if (isMod)
				{
					Mods.currentModDirectory = req.mod;
					Paths.currentChartCategory = null;
					Paths.currentChartDirectory = dir;
				}
				else
				{
					Paths.currentChartCategory = Paths.CUSTOM_CHART_GROUP;
					Paths.currentChartDirectory = dir;
				}
				Song.chartPath = chartPath;
				loadChart(song);
				applyWizardAudioPaths(res);
				reloadNotesDropdowns();
				prepareReload();
				showOutput('New chart "${req.songName}" created at $chartPath'
					+ (res.anyImported ? '' : ' (audio skipped)') + audioWizardSuffix(res));
			});
		}
		catch (e:Dynamic)
		{
			showOutput('Error creating chart: $e', true);
		}
		#else
		showOutput('New chart creation requires a desktop build.', true);
		#end
	}

	function prepareReload()
	{
		updateJsonData();
		loadMusic();
		reloadNotes();
		onChartLoaded();
		updateHeads(true);
		
		autoSaveTime = 0;
		Conductor.songPosition = 0;
		if(FlxG.sound.music != null) FlxG.sound.music.time = 0;
		curSec = 0;
		loadSection();
		forceDataUpdate = true;
	}

	function onChartLoaded()
	{
		if(PlayState.SONG == null) return;

		// SONG TAB
		songNameInputText.text = PlayState.SONG.song;
		allowVocalsCheckBox.checked = (PlayState.SONG.needsVoices != false);

		bpmStepper.value = PlayState.SONG.bpm;
		scrollSpeedStepper.value = PlayState.SONG.speed;
		audioOffsetStepper.value = Reflect.hasField(PlayState.SONG, 'offset') ? PlayState.SONG.offset : 0;
		Conductor.offset = audioOffsetStepper.value;

		playerDropDown.selectedLabel = PlayState.SONG.player1;
		opponentDropDown.selectedLabel = PlayState.SONG.player2;
		girlfriendDropDown.selectedLabel = PlayState.SONG.gfVersion;
		stageDropDown.selectedLabel = PlayState.SONG.stage;
		StageData.loadDirectory(PlayState.SONG);

		// DATA TAB
		gameOverCharDropDown.selectedLabel = PlayState.SONG.gameOverChar;
		gameOverSndInputText.text = PlayState.SONG.gameOverSound;
		gameOverLoopInputText.text = PlayState.SONG.gameOverLoop;
		gameOverRetryInputText.text = PlayState.SONG.gameOverEnd;

		noRGBCheckBox.checked = (PlayState.SONG.disableNoteRGB == true);

		noteTextureInputText.text = PlayState.SONG.arrowSkin;
		noteSplashesInputText.text = PlayState.SONG.splashSkin;
		if(maniaStepper != null)
		{
			// 从 JSON 读取 mania 信息
			var maniaVal:Int = 4;
			if (Reflect.hasField(PlayState.SONG, 'mania')) {
				maniaVal = Reflect.field(PlayState.SONG, 'mania') + 1;
			} else if (Reflect.hasField(PlayState.SONG, 'keyCount')) {
				maniaVal = Reflect.field(PlayState.SONG, 'keyCount');
			} else if (Reflect.hasField(PlayState.SONG, 'keycount')) {
				maniaVal = Reflect.field(PlayState.SONG, 'keycount');
			}
			maniaStepper.value = Math.max(4, maniaVal);
			GRID_COLUMNS_PER_PLAYER = Std.int(maniaStepper.value);
		}
	}
	
	var noteSelectionSine:Float = 0;
	var selectedNotes:Array<MetaNote> = [];
	var ignoreClickForThisFrame:Bool = false;
	/** 本帧是否已有编辑器 UI 控件响应了鼠标事件（UIEvent 里置位，update 开头清掉） */
	var uiEventThisFrame:Bool = false;
	var outputAlpha:Float = 0;
	var songFinished:Bool = false;

	var fileDialog:FileDialogHandler = new FileDialogHandler();
	var lastFocus:PsychUIInputText;

	var autoSaveTime:Float = 0;
	var autoSaveCap:Int = 2; //in minutes
	var backupLimit:Int = 10;

	var lastBeatHit:Int = 0;
	override function update(elapsed:Float)
	{
		if(profOn) profT = haxe.Timer.stamp();
		if(!fileDialog.completed)
		{
			lastFocus = PsychUIInputText.focusOn;
			return;
		}

		uiEventThisFrame = false; //UI 控件在本帧 super.update 里重新置位

		for (num => key in keysArray)
			_keysPressedBuffer[num] = FlxG.keys.checkStatus(key, JUST_PRESSED);

		if(autoSaveCap > 0)
		{
			autoSaveTime += elapsed / 60.0;
			//trace(autoSaveTime);
			//#if debug if(FlxG.keys.justPressed.J) autoSaveTime += 20/60.0; #end
			if(autoSaveTime >= autoSaveCap #if debug || FlxG.keys.justPressed.NUMPADMULTIPLY #end)
			{
				FlxTween.cancelTweensOf(autoSaveIcon);
				autoSaveTime = 0;
				autoSaveIcon.alpha = 0;
				updateChartData();
				var chartName:String = 'unknown';
				if(Song.chartPath != null)
				{
					chartName = Song.chartPath.replace('\\', '/');
					chartName = chartName.substring(chartName.lastIndexOf('/')+1, chartName.lastIndexOf('.'));
				}
				chartName += DateTools.format(Date.now(), '_%Y-%m-%d_%H-%M-%S');
				var songCopy:SwagSong = Reflect.copy(PlayState.SONG);
				Reflect.setField(songCopy, '__original_path', Song.chartPath);
				var dataToSave:String = haxe.Json.stringify(songCopy);
				//trace(chartName, dataToSave);
				if(!FileSystem.isDirectory('backups')) FileSystem.createDirectory('backups');
				File.saveContent('backups/$chartName.$BACKUP_EXT', dataToSave);

				if(backupLimit > 0)
				{
					var files:Array<String> = FileSystem.readDirectory('backups/').filter((file:String) -> file.endsWith('.$BACKUP_EXT'));
					if(files.length > backupLimit)
					{
						var incorrect:Array<String> = [];
						var map:Map<String, Float> = [];
						for(file in files)
						{
							var split:Array<String> = file.split('_');
							if(split.length > 2) //is properly formatted
							{
								try
								{
									var timeStr:String = split[split.length-1].replace('-', ':');
									timeStr = timeStr.substr(0, timeStr.indexOf('.'));

									var fileJoin:String = split[split.length-2] + ' ' + timeStr;
									var date:Date = Date.fromString(fileJoin);
									//trace(fileJoin, date.getTime());
									map.set(file, date.getTime());
								}
								catch(e:Exception)
								{
									incorrect.push(file);
								}
							}
							else incorrect.push(file);
						}

						if(incorrect.length > 0) files = files.filter((file:String) -> !incorrect.contains(file));
						files.sort(function(a:String, b:String) return map.get(a) > map.get(b) ? 1 : -1);

						while(files.length > backupLimit)
						{
							var file = files.shift();
							//trace('removed $file');
							try
							{
								FileSystem.deleteFile('backups/$file');
							}
							catch(e:Exception) {}
						}
					}
				}

				FlxTween.tween(autoSaveIcon, {alpha: 1}, 0.5, {onComplete: function(_)
					FlxTween.tween(autoSaveIcon, {alpha: 0}, 0.5, {startDelay: 2})
				});
			}
		}

		ClientPrefs.toggleVolumeKeys(PsychUIInputText.focusOn == null);

		var lastTime:Float = Conductor.songPosition;
		outputAlpha = Math.max(0, outputAlpha - elapsed);
		var holdingAlt:Bool = FlxG.keys.pressed.ALT;
		if(FlxG.sound.music != null)
		{
			if(PsychUIInputText.focusOn == null) //If not typing anything
			{
				if(FlxG.keys.justPressed.F12)
				{
					super.update(elapsed);
					openEditorPlayState();
					lastFocus = PsychUIInputText.focusOn;
					return;
				}
				else if(FlxG.keys.justPressed.F1)
				{
					var vis:Bool = !fullTipText.visible;
					tipBg.visible = tipBg.active = fullTipText.visible = fullTipText.active = vis;
				}
				else if(FlxG.keys.justPressed.F3)
				{
					profOn = !profOn;
					profAcc.clear();
					profFrames = 0;
					showOutput('Perf probe: ' + (profOn ? 'ON (F3 to stop)' : 'OFF'));
				}
				else if(FlxG.keys.justPressed.G)
				{
					// G：循环切右上角大分类页签（原来这个键在编辑器里是空的）
					cycleMainBoxTab();
				}

				var goingBack:Bool = false;
				if(FlxG.keys.pressed.RBRACKET || (FlxG.keys.pressed.LBRACKET && (goingBack = true)))
				{
					if(holdingAlt)
					{
						if(playbackRate != 1)
						{
							playbackRate = 1;
							setPitch();
						}
					}
					else
					{
						playbackRate = FlxMath.bound(playbackRate + elapsed * (!goingBack ? 1 : -1), playbackSlider.min, playbackSlider.max);
						setPitch();
					}
					playbackSlider.value = playbackRate;
				}

				if(vortexEnabled && _keysPressedBuffer.contains(true))
				{
					var typeSelected:String = noteTypes[noteTypeDropDown.selectedIndex];
					if(typeSelected != null)
					{
						typeSelected = typeSelected.trim();
						if(typeSelected.length < 1) typeSelected = null;
					}

					var sectionStart:Float = cachedSectionTimes[curSec];
					var strumTime:Float = Conductor.songPosition - sectionStart;
					strumTime -= strumTime % (Conductor.stepCrochet * 16 / curQuant);
					strumTime += sectionStart;

					trace('Vortex editor press at time: $strumTime');
					var deletedNotes:Array<MetaNote> = [];
					var addedNotes:Array<MetaNote> = [];
					for (num => press in _keysPressedBuffer)
					{
						if(!press) continue;

						// Try to find a note to delete first
						var didDelete:Bool = false;
						for (note in curRenderedNotes)
						{
							if(note == null || note.isEvent) continue;

							if(note.songData[1] == num && Math.abs(strumTime - note.strumTime) < 1)
							{
								deletedNotes.push(note);
								didDelete = true;
								break;
							}
						}

						if(didDelete) continue;

						// If no notes were found, add a new in its place
						var didAdd:Bool = false;
						var noteSetupData:Array<Dynamic> = [strumTime, num, 0];
						if(typeSelected != null) noteSetupData.push(typeSelected);
	
						var noteAdded:MetaNote = createNote(noteSetupData);
						for (num in sectionFirstNoteID...notes.length)
						{
							var note = notes[num];
							if(note.strumTime >= strumTime)
							{
								notes.insert(num, noteAdded);
								didAdd = true;
								break;
							}
						}
						if(!didAdd) notes.push(noteAdded);
						addedNotes.push(noteAdded);
					}

					if(deletedNotes.length > 0)
					{
						var wasSelected:Bool = false;
						for (note in deletedNotes)
						{
							if(selectedNotes.contains(note))
							{
								selectedNotes.remove(note);
								wasSelected = true;
							}
							notes.remove(note);
						}
						if(wasSelected) onSelectNote();
						addUndoAction(DELETE_NOTE, {notes: deletedNotes});
					}
					if(addedNotes.length > 0)
						addUndoAction(ADD_NOTE, {notes: addedNotes});

					softReloadNotes(true);
				}
				else if(FlxG.keys.justPressed.A != FlxG.keys.justPressed.D && !holdingAlt)
				{
					if(FlxG.sound.music.playing)
						setSongPlaying(false);

					var shiftAdd:Int = FlxG.keys.pressed.SHIFT ? 4 : 1;

					if(FlxG.keys.justPressed.A)
					{
						if(curSec - shiftAdd < 0) shiftAdd = curSec;

						if(shiftAdd > 0)
						{
							loadSection(curSec - shiftAdd);
							Conductor.songPosition = FlxG.sound.music.time = cachedSectionTimes[curSec] - Conductor.offset + 0.000001;
						}
					}
					else if(FlxG.keys.justPressed.D)
					{
						if(curSec + shiftAdd >= PlayState.SONG.notes.length) shiftAdd = PlayState.SONG.notes.length - curSec - 1;
						
						if(shiftAdd > 0)
						{
							loadSection(curSec + shiftAdd);
							Conductor.songPosition = FlxG.sound.music.time = cachedSectionTimes[curSec] - Conductor.offset + 0.000001;
						}
					}
				}
				else if(FlxG.keys.justPressed.HOME)
				{
					setSongPlaying(false);
					Conductor.songPosition = FlxG.sound.music.time = 0;
					loadSection(0);
				}
				else if(FlxG.keys.justPressed.END)
				{
					setSongPlaying(false);
					Conductor.songPosition = FlxG.sound.music.time = FlxG.sound.music.length - 1;
					loadSection(PlayState.SONG.notes.length - 1);
				}
				else if(FlxG.keys.justPressed.R)
				{
					var timeToGoBack:Float = 0;
					if(!FlxG.keys.pressed.SHIFT) timeToGoBack = cachedSectionTimes[curSec] + (curSec > 0 ? 0.000001 : 0);
					else loadSection(0);
					Conductor.songPosition = FlxG.sound.music.time = vocals.time = opponentVocals.time = timeToGoBack;
				}
				// 鼠标在缩略图上滚轮是缩放时间轴，别同时滚谱面
				else if(FlxG.keys.pressed.W != FlxG.keys.pressed.S
					|| (FlxG.mouse.wheel != 0 && !(chartMinimap != null && chartMinimap.barHovered)))
				{
					if(FlxG.sound.music.playing)
						setSongPlaying(false);

					if(mouseSnapCheckBox.checked && FlxG.mouse.wheel != 0)
					{
						var snap:Float = Conductor.stepCrochet / (curQuant/16) / curZoom;
						var timeAdd:Float = (FlxG.keys.pressed.SHIFT ? 4 : 1) / (holdingAlt ? 4 : 1) * -FlxG.mouse.wheel * snap;
						var time:Float = Math.round((FlxG.sound.music.time + timeAdd) / snap) * snap;
						if(time > 0) time += 0.000001; //goes at the start of a section more properly
						FlxG.sound.music.time = time;
					}
					else if(midiLivePanel == null || !midiLivePanel.mouseOverPanel())
					{
						var speedMult:Float = (FlxG.keys.pressed.SHIFT ? 4 : 1) * (FlxG.mouse.wheel != 0 ? 4 : 1) / (holdingAlt ? 4 : 1);
						if(FlxG.keys.pressed.W || FlxG.mouse.wheel > 0)
							FlxG.sound.music.time -= Conductor.crochet * speedMult * 1.5 * elapsed / curZoom;
						else if(FlxG.keys.pressed.S || FlxG.mouse.wheel < 0)
							FlxG.sound.music.time += Conductor.crochet * speedMult * 1.5 * elapsed / curZoom;
					}

					FlxG.sound.music.time = FlxMath.bound(FlxG.sound.music.time, 0, FlxG.sound.music.length - 1);
					if(FlxG.sound.music.playing) setSongPlaying(!FlxG.sound.music.playing);
				}
				else if(FlxG.keys.justPressed.SPACE)
				{
					setSongPlaying(!FlxG.sound.music.playing);
				}
			}

			if(!songFinished) Conductor.songPosition = FlxMath.bound(FlxG.sound.music.time + Conductor.offset, 0, FlxG.sound.music.length - 1);
			updateScrollY();
		}

		super.update(elapsed);
		if(profOn)
		{
			profAcc.set('ui', (profAcc.get('ui') ?? 0) + (haxe.Timer.stamp() - profT) * 1000);
			profT = haxe.Timer.stamp();
		}

		// 预览条：谱面或选中变化后最多 0.15 秒重建一次，拖动时不会每帧重扫全谱
		previewStripCooldown -= elapsed;
		if(previewStripDirty && previewStripCooldown <= 0)
		{
			previewStripCooldown = 0.15;
			updateNotePreviewStrip();
		}
		
		if(songFinished)
		{
			onSongComplete();
			lastTime = FlxG.sound.music.time;
			songFinished = false;
		}
		else if(FlxG.sound.music != null)
		{
			if(FlxG.sound.music.time >= vocals.length)
				vocals.pause();
			if(FlxG.sound.music.time >= opponentVocals.length)
				opponentVocals.pause();

			while(curSec > 0 && Conductor.songPosition < cachedSectionTimes[curSec])
				loadSection(curSec - 1);
			while(curSec < cachedSectionTimes.length - 1 && Conductor.songPosition >= cachedSectionTimes[curSec + 1])
				loadSection(curSec + 1);
		}

		if(PsychUIInputText.focusOn == null && lastFocus == null)
		{
			var doCut:Bool = false;
			var canContinue:Bool = true;
			if(FlxG.keys.justPressed.ENTER)
			{
				goToPlayState();
				return;
			}
			else if(FlxG.keys.pressed.CONTROL && !isMovingNotes && (FlxG.keys.justPressed.Z || FlxG.keys.justPressed.Y || FlxG.keys.justPressed.X ||
				FlxG.keys.justPressed.C || FlxG.keys.justPressed.V || FlxG.keys.justPressed.A || FlxG.keys.justPressed.S))
			{
				canContinue = false;
				if(FlxG.keys.justPressed.Z)
					undo();
				else if(FlxG.keys.justPressed.Y)
					redo();
				else if((doCut = FlxG.keys.justPressed.X) || FlxG.keys.justPressed.C) // Cut (Ctrl + X) and Copy (Ctrl + C)
				{
					if(selectedNotes.length > 0)
					{
						copiedNotes = [];
						copiedEvents = [];
						var pushedNotes:Array<Array<Dynamic>> = [];

						for (note in selectedNotes)
						{
							if(note == null) continue;

							var copied:Array<Dynamic> = makeNoteDataCopy(note.songData, note.isEvent);
							pushedNotes.push(copied);
							if(note.isEvent) copiedEvents.push(copied);
							else copiedNotes.push(copied);
						}
						pushedNotes.sort((a:Array<Dynamic>, b:Array<Dynamic>) -> FlxSort.byValues(FlxSort.ASCENDING, a[0], b[0]));
						
						var minTime:Float = pushedNotes[0][0];
						for (note in pushedNotes)
							note[0] -= minTime;
					}
				}
				else if(FlxG.keys.justPressed.V) // Paste (Ctrl + V)
				{
					if(copiedNotes.length > 0 || copiedEvents.length > 0)
					{
						selectionBox.visible = false;
						stopMovingNotes();
						resetSelectedNotes();
						selectedNotes = pasteCopiedNotesToSection();
						selectedNotes.sort(PlayState.sortByTime);

						var didFind:Bool = false;
						var minNoteData:Float = Math.POSITIVE_INFINITY;
						for (note in selectedNotes)
						{
							if(note == null || note.isEvent) continue;

							if(minNoteData > note.songData[1]) minNoteData = note.songData[1];
							didFind = true;
						}
						if(!didFind) minNoteData = 0;
						
						var pushedNotes:Array<MetaNote> = [];
						var pushedEvents:Array<EventMetaNote> = [];
						for (note in selectedNotes)
						{
							if(note == null) continue;

							if(!note.isEvent)
							{
								note.changeNoteData(Std.int(note.songData[1] - minNoteData));
								pushedNotes.push(note);
							}
							else pushedEvents.push(cast (note, EventMetaNote));
						}
						addUndoAction(ADD_NOTE, {notes: pushedNotes, events: pushedEvents});
						moveSelectedNotes(Std.int(minNoteData), selectedNotes[0].y);
					}
				}
				else if(FlxG.keys.justPressed.A) // Select All (Ctrl + A)
				{
					var sel = selectedNotes;
					selectedNotes = curRenderedNotes.members.copy();
					addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
					onSelectNote();
					trace('Notes selected: ' + selectedNotes.length);
				}
				else if(FlxG.keys.justPressed.S) // Save (Ctrl + S)
					saveChart();
			}
			
			if(doCut || FlxG.keys.justPressed.DELETE || FlxG.keys.justPressed.BACKSPACE || (isMovingNotes && (FlxG.mouse.justPressedRight || FlxG.keys.justPressed.ESCAPE))) // Delete button
			{
				if(selectedNotes.length > 0)
				{
					var removedNotes:Array<MetaNote> = [];
					var removedEvents:Array<EventMetaNote> = [];
					while(selectedNotes.length > 0)
					{
						var note:MetaNote = selectedNotes[0];
						selectedNotes.shift();
						if(note == null) continue;
		
						var kind:String = !note.isEvent ? 'note' : 'event';
						trace('Removed $kind at time: ${note.strumTime}');
						if(!note.isEvent)
						{
							notes.remove(note);
							removedNotes.push(note);
						}
						else
						{
							var ev:EventMetaNote = cast (note, EventMetaNote);
							events.remove(ev);
							removedEvents.push(ev);
						}
					}
					movingNotes.clear();
					isMovingNotes = false;
					selectedNotes = [];
					onSelectNote();
					softReloadNotes();
					addUndoAction(DELETE_NOTE, {notes: removedNotes, events: removedEvents});
				}
			}
			else if(canContinue)
			{
				if(FlxG.keys.justPressed.LEFT != FlxG.keys.justPressed.RIGHT) //Lower/Higher quant
				{
					if(FlxG.keys.justPressed.LEFT)
						curQuant = quantizations[Std.int(Math.max(quantizations.indexOf(curQuant) - 1, 0))];
					else
						curQuant = quantizations[Std.int(Math.min(quantizations.indexOf(curQuant) + 1, quantizations.length - 1))];
					forceDataUpdate = true;
				}
				else if(FlxG.keys.justPressed.Z != FlxG.keys.justPressed.X) //Decrease/Increase Zoom
				{
					if(FlxG.keys.justPressed.Z)
						curZoom = zoomList[Std.int(Math.max(zoomList.indexOf(curZoom) - 1, 0))];
					else
						curZoom = zoomList[Std.int(Math.min(zoomList.indexOf(curZoom) + 1, zoomList.length - 1))];
	
					notes.sort(PlayState.sortByTime);
					var noteSec:Int = 0;
					var nextSectionTime:Float = cachedSectionTimes[noteSec + 1];
					var curSectionTime:Float = cachedSectionTimes[noteSec];
					for (num => note in notes)
					{
						if(note == null) continue;
			
						while(cachedSectionTimes[noteSec + 1] <= note.strumTime)
						{
							noteSec++;
							nextSectionTime = cachedSectionTimes[noteSec + 1];
							curSectionTime = cachedSectionTimes[noteSec];
						}
						positionNoteYOnTime(note, noteSec);
						note.updateSustainToZoom(cachedSectionCrochets[noteSec] / 4, curZoom);
					}
	
					for (event in events)
					{
						var secNum:Int = 0;
						for (time in cachedSectionTimes)
						{
							if(time > event.strumTime) break;
							secNum++;
						}
						positionNoteYOnTime(event, secNum);
					}
					loadSection();
					showOutput('Zoom: ${Math.round(curZoom * 100)}%');
					updateScrollY();
				}
			}
		}

		if(selectionBox.visible)
		{
			if(FlxG.mouse.releasedRight)
			{
				var sel = selectedNotes.copy();
				updateSelectionBox();
				if(!FlxG.keys.pressed.SHIFT && !holdingAlt)
					resetSelectedNotes();

				var selectionBounds = selectionBox.getScreenBounds(null, camUI);
				for (note in curRenderedNotes)
				{
					if(note == null) continue;

					if(!selectedNotes.contains(note) || holdingAlt /*&& FlxG.overlap(selectionBox, note)*/) //overlap doesnt work here
					{
						var noteBounds = note.getScreenBounds(null, camUI);
						noteBounds.top -= scrollY;
						noteBounds.bottom -= scrollY;

						if(selectionBounds.overlaps(noteBounds))
						{
							if(holdingAlt && selectedNotes.contains(note))
							{
								selectedNotes.remove(note);
								note.colorTransform.redMultiplier = note.colorTransform.greenMultiplier = note.colorTransform.blueMultiplier = 1;
								if(note.animation.curAnim != null) note.animation.curAnim.curFrame = 0;
							}
							else selectedNotes.push(note);
							onSelectNote();
						}
					}
				}
				selectionBox.visible = false;
				addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
			}
			else if(FlxG.mouse.justMoved)
				updateSelectionBox();
		}
		else if(FlxG.mouse.pressedRight && (FlxG.mouse.deltaViewX != 0 || FlxG.mouse.deltaViewY != 0)
			&& !(chartMinimap != null && chartMinimap.mouseOver))
		{
			selectionBox.setPosition(FlxG.mouse.viewX, FlxG.mouse.viewY);
			selectionStart.set(FlxG.mouse.viewX, FlxG.mouse.viewY);
			selectionBox.visible = true;
			updateSelectionBox();
		}
		
		// 点在编辑器 UI 面板上时，本帧不要当成"点空白处"去取消选中的音符/事件。
		// 必须显式传 camUI：不传的话 FlxPointer 用 FlxG.camera 换算鼠标世界坐标，而面板自身相机是 camUI，
		// 而主相机 scroll.y 被 scrollY 顶着走、camUI 不动，两个坐标空间对不上 —— 谱面一滚动 overlaps 就恒为 false，
		// 于是点任何 UI 都会清空选中（按钮是松开才触发的，选中已先被清掉，所以事件加不上、音符改不动）。
		if(FlxG.mouse.justPressed && (isMouseOverUI(mainBox) || isMouseOverUI(infoBox) || isMouseOverUI(upperBox)))
			ignoreClickForThisFrame = true;
		// 谱面缩略图上的点击不能落到网格上（放/删 note）
		else if(FlxG.mouse.justPressed && chartMinimap != null && chartMinimap.mouseOver)
			ignoreClickForThisFrame = true;
		// MIDI Live 面板的点击不能在谱面上落音符 / 清选中
		else if(FlxG.mouse.justPressed && midiLivePanel != null && midiLivePanel.mouseOverPanel())
			ignoreClickForThisFrame = true;

		var minX:Float = gridBg.x;
		if(SHOW_EVENT_COLUMN && lockedEvents) minX += GRID_SIZE;

		if(isMovingNotes && FlxG.mouse.justReleased)
			stopMovingNotes();

		if(FlxG.mouse.x >= minX && FlxG.mouse.x < gridBg.x + gridBg.width)
		{
			var diffX:Float = FlxG.mouse.x - gridBg.x;
			var diffY:Float = FlxG.mouse.y - gridBg.y;
			if(!FlxG.keys.pressed.SHIFT)
				diffY -= diffY % (GRID_SIZE / (curQuant/16));

			if(nextGridBg.visible) diffY = Math.min(diffY, gridBg.height + nextGridBg.height);
			else diffY = Math.min(diffY, gridBg.height);

			if(prevGridBg.visible) diffY = Math.max(diffY, -prevGridBg.height);
			else diffY = Math.max(diffY, 0);

			var noteData:Int = Math.floor(diffX / GRID_SIZE);
			dummyArrow.visible = !selectionBox.visible;
			dummyArrow.x = gridBg.x + noteData * GRID_SIZE;
			if(SHOW_EVENT_COLUMN)
				noteData--;

			if(FlxG.keys.pressed.SHIFT || FlxG.mouse.y >= gridBg.y || !prevGridBg.visible)
				dummyArrow.y = gridBg.y + diffY;
			else
			{
				var t:Float = (diffY - (GRID_SIZE / (curQuant/16)));
				if(FlxG.mouse.y >= gridBg.y) t *= curZoom;
				dummyArrow.y = gridBg.y + t;
			}

			if(isMovingNotes)
			{
				// Move note data
				var nData:Int = Std.int(Math.max(0, noteData));
				if(movingNotesLastData != nData)
				{
					var isFirst:Bool = true;
					var movingNotesMinData:Int = 0;
					var movingNotesMaxData:Int = 0;
					for (note in selectedNotes) //Find boundaries first
					{
						if(note == null || note.isEvent) continue;
	
						var data:Int = note.songData[1];
						if(isFirst || data < movingNotesMinData) movingNotesMinData = data;
						if(data > movingNotesMaxData) movingNotesMaxData = data;
						isFirst = false;
					}

					var diff:Int = nData - movingNotesLastData;
					var maxn:Int = (GRID_PLAYERS * GRID_COLUMNS_PER_PLAYER) - 1;
					movingNotesMinData += diff;
					movingNotesMaxData += diff;
					if(movingNotesMinData < 0)
						diff -= movingNotesMinData;
					else if(movingNotesMaxData > maxn)
						diff -= movingNotesMaxData - maxn;

					for (note in movingNotes)
					{
						if(note == null || note.isEvent) continue; //Events shouldn't change note data as they don't have one

						note.changeNoteData(note.songData[1] + diff);
						positionNoteXByData(note);
					}
				}
				movingNotesLastData = nData;

				// Move note strum time
				if(dummyArrow.y != movingNotesLastY)
				{
					var diff:Float = dummyArrow.y - movingNotesLastY;
					var curSecRow:Int = 0;
					for (note in movingNotes) //Try to figure out new strum time for the notes, DEFINITELY INACCURATE WITH BPM CHANGING, ALTHOUGH UNTESTED
					{
						if(note == null) continue;

						note.chartY += diff;
						var row:Float = (note.chartY / GRID_SIZE) * curZoom;
						while(curSecRow + 1 < cachedSectionRow.length && cachedSectionRow[curSecRow] <= row)
						{
							curSecRow++;
						}

						note.setStrumTime(Math.max(-5000, note.strumTime + (diff * cachedSectionCrochets[curSecRow] / 4) / GRID_SIZE * curZoom));
						positionNoteYOnTime(note, curSecRow);
						if(note.isEvent) cast (note, EventMetaNote).updateEventText();
					}
					movingNotesLastY = dummyArrow.y;
				}
			}
			else if(FlxG.mouse.justPressed && !ignoreClickForThisFrame && !uiEventThisFrame) //UI 已经吃掉这一下就别在谱面上加音符
			{
				if(FlxG.keys.pressed.CONTROL && FlxG.mouse.justPressed)
				{
					if(selectedNotes.length > 0)
						moveSelectedNotes(noteData, dummyArrow.y);
					else
						showOutput('You must select notes to move them!', true);
				}
				else if(FlxG.mouse.x >= gridBg.x && FlxG.mouse.x < gridBg.x + gridBg.width)
				{
					var closeNotes:Array<MetaNote> = curRenderedNotes.members.filter(function(note:MetaNote)
					{
						var chartY:Float = FlxG.mouse.y - note.chartY;
						return ((note.isEvent && noteData < 0) || (!note.isEvent && note.songData[1] == noteData)) && chartY >= 0 && chartY < GRID_SIZE;
					});
					closeNotes.sort(function(a:MetaNote, b:MetaNote) return Math.abs(a.strumTime - FlxG.mouse.y) < Math.abs(b.strumTime - FlxG.mouse.y) ? 1 : -1);

					var closest = closeNotes[0];
					if(closest != null && (!closest.isEvent || !lockedEvents))
					{
						if(FlxG.keys.pressed.SHIFT || holdingAlt) // Select Note/Event
						{
							var sel = selectedNotes.copy();
							if(!selectedNotes.contains(closest))
							{
								selectedNotes.push(closest);
								addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
							}
							else if(!holdingAlt)
							{
								resetSelectedNotes();
								selectedNotes.remove(closest);
								addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
							}
							trace('Notes selected: ' + selectedNotes.length);
						}
						else if(!FlxG.keys.pressed.CONTROL) // Remove Note/Event
						{
							var kind:String = !closest.isEvent ? 'note' : 'event';
							trace('Removed $kind at time: ${closest.strumTime}');
							if(!closest.isEvent)
								notes.remove(closest);
							else
								events.remove(cast (closest, EventMetaNote));

							selectedNotes.remove(closest);
							curRenderedNotes.remove(closest, true);
							addUndoAction(DELETE_NOTE, !closest.isEvent ? {notes: [closest]} : {events: [closest]});
						}
						if(selectedNotes.length == 1) onSelectNote();
						forceDataUpdate = true;
					}
					else if(!holdingAlt && FlxG.mouse.y >= gridBg.y && FlxG.mouse.y < gridBg.y + gridBg.height) // Add note
					{
						var strumTime:Float = (diffY / GRID_SIZE * Conductor.stepCrochet / curZoom) + cachedSectionTimes[curSec];
						if(noteData >= 0)
						{
							trace('Added note at time: $strumTime');
							var didAdd:Bool = false;

							var noteSetupData:Array<Dynamic> = [strumTime, noteData, 0];
							var typeSelected:String = noteTypes[noteTypeDropDown.selectedIndex].trim();
							if(typeSelected != null && typeSelected.length > 0)
								noteSetupData.push(typeSelected);

							var noteAdded:MetaNote = createNote(noteSetupData);
							for (num in sectionFirstNoteID...notes.length)
							{
								var note = notes[num];
								if(note.strumTime >= strumTime)
								{
									notes.insert(num, noteAdded);
									didAdd = true;
									break;
								}
							}
							if(!didAdd) notes.push(noteAdded);

							if(!holdingAlt)
								resetSelectedNotes();

							selectedNotes.push(noteAdded);
							addUndoAction(ADD_NOTE, {notes: [noteAdded]});
						}
						else if(!lockedEvents)
						{
							trace('Added event at time: $strumTime');
							var didAdd:Bool = false;

							var eventAdded:EventMetaNote = createEvent([strumTime, [[eventsList[Std.int(Math.max(eventDropDown.selectedIndex, 0))][0], value1InputText.text, value2InputText.text]]]);
							for (num in sectionFirstEventID...events.length)
							{
								var event = events[num];
								if(event.strumTime >= strumTime)
								{
									events.insert(num, eventAdded);
									didAdd = true;
									break;
								}
							}
							if(!didAdd) events.push(eventAdded);

							if(!holdingAlt)
								resetSelectedNotes();

							selectedNotes.push(eventAdded);
							addUndoAction(ADD_NOTE, {events: [eventAdded]});
						}
						onSelectNote();
						softReloadNotes();
					}
				}
			}
		}
		else if(!ignoreClickForThisFrame)
		{
			// 本帧有任何 UI 控件响应了点击（数值步进器、复选框、下拉项…都只在按下时触发），
			// 说明这一下是点在 UI 上，别当成"点空白取消选中"。
			if(FlxG.mouse.justPressed && !uiEventThisFrame)
				resetSelectedNotes();

			dummyArrow.visible = false;
		}
		ignoreClickForThisFrame = false;

		if(Conductor.songPosition != lastTime || forceDataUpdate)
		{
			var curTime:String = FlxStringUtil.formatTime(Conductor.songPosition / 1000, true);
			var songLength:String = (FlxG.sound.music != null) ? FlxStringUtil.formatTime(FlxG.sound.music.length / 1000, true) : '???';
			var str:String =  '$curTime / $songLength' +
							  '\n\nSection: $curSec' +
							  '\nBeat: $curBeat' +
							  '\nStep: $curStep' +
							  '\n\nBeat Snap: ${curQuant} / 16' +
							  '\nSelected: ${selectedNotes.length}';

			if(str != infoText.text)
			{
				infoText.text = str;
				if(infoText.autoSize) infoText.autoSize = false;
			}

			var vortexPlaying:Bool = (vortexEnabled && FlxG.sound.music != null && FlxG.sound.music.playing);
			var canPlayHitSound:Bool = (FlxG.sound.music != null && FlxG.sound.music.playing && lastTime < Conductor.songPosition);
			var hitSoundPlayer:Bool = (EditorAudioState.effectiveVolume(EditorAudioState.CH_HIT_PLAYER) > 0);
			var hitSoundOpp:Bool = (EditorAudioState.effectiveVolume(EditorAudioState.CH_HIT_OPPONENT) > 0);
			for (note in curRenderedNotes)
			{
				if(note == null || note.isEvent) continue;

				note.alpha = (note.strumTime >= Conductor.songPosition) ? 1 : 0.6;
				if(Conductor.songPosition > note.strumTime && lastTime <= note.strumTime)
				{
					if(canPlayHitSound)
					{
						if(hitSoundPlayer && note.mustPress)
						{
							FlxG.sound.play(Paths.sound(EditorAudioState.hitSound(true)), EditorAudioState.effectiveVolume(EditorAudioState.CH_HIT_PLAYER));
							hitSoundPlayer = false;
						}
						else if(hitSoundOpp && !note.mustPress)
						{
							FlxG.sound.play(Paths.sound(EditorAudioState.hitSound(false)), EditorAudioState.effectiveVolume(EditorAudioState.CH_HIT_OPPONENT));
							hitSoundOpp = false;
						}
					}

					if(vortexPlaying)
					{
						var strumNote:StrumNote = strumLineNotes.members[note.songData[1]];
						if(strumNote != null)
						{
							strumNote.playAnim('confirm', true);
							strumNote.resetAnim = Math.max(Conductor.stepCrochet * 1.25, note.sustainLength) / 1000 / playbackRate;
						}
					}
				}
			}
			forceDataUpdate = false;
			
			// moved from beatHit()
			var metroVol:Float = EditorAudioState.effectiveVolume(EditorAudioState.CH_METRONOME);
			if(metroVol > 0 && lastBeatHit != curBeat)
				FlxG.sound.play(Paths.sound(EditorAudioState.metronomeSound(curBeat % 4 == 0)), metroVol);

			lastBeatHit = curBeat;
		}

		if(selectedNotes.length > 0)
		{
			noteSelectionSine += elapsed;
			var sineValue:Float = 0.75 + Math.cos(Math.PI * noteSelectionSine * (isMovingNotes ? 8 : 2)) / 4;
			//trace(sineValue);

			var qPress = FlxG.keys.justPressed.Q;
			var ePress = FlxG.keys.justPressed.E;
			var addSus = (FlxG.keys.pressed.SHIFT ? 4 : 1) * (Conductor.stepCrochet / 2);
			if(qPress) addSus *= -1;

			if(qPress != ePress && selectedNotes.length != 1)
				susLengthStepper.value += addSus;

			var noteSec:Int = 0;
			for (note in selectedNotes)
			{
				if(note == null || !note.exists) continue;

				if(!note.isEvent)
				{
					if(qPress != ePress)
					{
						while(cachedSectionTimes.length > noteSec + 1 && cachedSectionTimes[noteSec + 1] <= note.strumTime)
							noteSec++;

						note.setSustainLength(note.sustainLength + addSus, cachedSectionCrochets[noteSec] / 4, curZoom);
						if(selectedNotes.length == 1)
							susLengthStepper.value = note.sustainLength;
					}
					note.animation.update(elapsed); //let selected notes be animated for better visibility
				}
				note.colorTransform.redMultiplier = note.colorTransform.greenMultiplier = note.colorTransform.blueMultiplier = sineValue;
			}
		}
		else noteSelectionSine = 0;

		outputTxt.alpha = outputAlpha;
		outputTxt.visible = (outputAlpha > 0);
		FlxG.camera.scroll.y = scrollY;
		lastFocus = PsychUIInputText.focusOn;
		if(profOn) profAcc.set('rest', (profAcc.get('rest') ?? 0) + (haxe.Timer.stamp() - profT) * 1000);
	}

	override function draw()
	{
		if(!profOn)
		{
			super.draw();
			return;
		}

		var t:Float = haxe.Timer.stamp();
		super.draw();
		profAcc.set('draw', (profAcc.get('draw') ?? 0) + (haxe.Timer.stamp() - t) * 1000);

		profFrames++;
		if(profFrames >= 60)
		{
			var parts:Array<String> = [];
			for(k in profAcc.keys())
				parts.push('$k=${Math.round(profAcc.get(k) / profFrames * 100) / 100}');
			var fps:Int = (FlxG.elapsed > 0) ? Std.int(1 / FlxG.elapsed) : 0;
			trace('[prof] fps=$fps ' + parts.join('ms ') + 'ms');
			profAcc.clear();
			profFrames = 0;
		}
	}

	function moveSelectedNotes(noteData:Int = 0, lastY:Float) //This turns selected notes into moving notes
	{
		var originalNotes:Array<MetaNote> = [];
		var originalEvents:Array<EventMetaNote> = [];
		var movedNotes:Array<MetaNote> = [];
		var movedEvents:Array<EventMetaNote> = [];
		for (note in selectedNotes)
		{
			if(note == null) continue;

			if(!note.isEvent)
			{
				notes.remove(note);
				var secNum:Int = 0;
				for (time in cachedSectionTimes)
				{
					if(time > note.strumTime) break;
					secNum++;
				}
				originalNotes.push(note);
				var mov:MetaNote = createNote(note.songData, secNum);
				movingNotes.add(mov);
				movedNotes.push(mov);
			}
			else
			{
				events.remove(cast (note, EventMetaNote));
				originalEvents.push(cast (note, EventMetaNote));
				var mov:EventMetaNote = createEvent(note.songData);
				movingNotes.add(mov);
				movedEvents.push(mov);
			}
		}
		selectedNotes = movingNotes.members.copy();
		isMovingNotes = true;
		movingNotesLastY = lastY;
		movingNotesLastData = noteData;
		movingNotes.sort(cast PlayState.sortByTime);
		addUndoAction(MOVE_NOTE, {originalNotes: originalNotes, originalEvents: originalEvents, movedNotes: movedNotes, movedEvents: movedEvents});
		softReloadNotes();
	}

	function stopMovingNotes() //This turns moving notes into saved notes
	{
		var pushedNotes:Array<MetaNote> = [];
		var pushedEvents:Array<EventMetaNote> = [];
		movingNotes.forEachAlive(function(note:MetaNote)
		{
			if(!note.isEvent)
			{
				notes.push(note);
				pushedNotes.push(note);
			}
			else
			{
				events.push(cast (note, EventMetaNote));
				pushedEvents.push(cast (note, EventMetaNote));
			}
		});
		notes.sort(PlayState.sortByTime);
		events.sort(PlayState.sortByTime);
		movingNotes.clear();
		isMovingNotes = false;
		softReloadNotes();
	}

	function makeNoteDataCopy(originalData:Array<Dynamic>, isEvent:Bool)
	{
		var dataCopy:Array<Dynamic> = originalData.copy();
		if(isEvent)
		{
			var eventGrp:Array<Array<Dynamic>> = cast dataCopy[1].copy();
			for (num => subEvent in eventGrp)
				eventGrp[num] = subEvent.copy();

			dataCopy[1] = eventGrp;
		}
		return dataCopy;
	}

	// 是否指在某个 UI 面板上（面板背景缩到最小化时只剩标签栏高度，所以直接用 bg 的实际矩形）
	function isMouseOverUI(box:PsychUIBox):Bool
	{
		if(box == null || box.bg == null || !box.exists || !box.visible || !box.bg.exists) return false;

		return FlxG.mouse.overlaps(box.bg, camUI);
	}

	function updateScrollY()
	{
		var secStartTime:Null<Float> = cast cachedSectionTimes[curSec];
		var secCrochet:Null<Float> = cast cachedSectionCrochets[curSec];
		var secRows:Null<Float> = cast cachedSectionRow[curSec];
		if(secStartTime == null || secCrochet == null || secRows == null) return;

		scrollY = (((Conductor.songPosition - secStartTime) / secCrochet * GRID_SIZE * 4) + (secRows * GRID_SIZE)) * curZoom - FlxG.height/2;
	}

	// ===== 谱面缩略图（ChartMinimap）=====

	/** 给缩略图提供每个 section 的数据：时间用 cachedSectionTimes，note 数现场从 notes[] 按轨道统计 */
	function buildMinimapSections():Array<ChartMinimapSection>
	{
		if(PlayState.SONG == null || PlayState.SONG.notes == null || cachedSectionTimes == null) return [];

		var secCount:Int = PlayState.SONG.notes.length;
		var songLen:Float = (FlxG.sound.music != null && FlxG.sound.music.length > 0) ? FlxG.sound.music.length : 0;

		// 复用上一轮的对象：这个函数每 0.4 秒跑一次，长曲目重建整首歌的节数据会持续制造垃圾
		var out:Array<ChartMinimapSection> = (chartMinimap != null) ? chartMinimap.sections : null;
		if(out == null) out = [];
		while(out.length > secCount) out.pop();
		while(out.length < secCount) out.push({time: 0, endTime: 0, bpm: 0, noteCount: 0, sideNotes: [for (p in 0...GRID_PLAYERS) 0]});

		for (i in 0...secCount)
		{
			var st:Null<Float> = cast cachedSectionTimes[i];
			if(st == null)
			{
				out.resize(i);
				return out;
			}
			var et:Float = (i + 1 < cachedSectionTimes.length) ? cachedSectionTimes[i + 1] : Math.max(songLen, st + 1);
			var sec:ChartMinimapSection = out[i];
			sec.time = st;
			sec.endTime = et;
			sec.bpm = (i < cachedSectionBPMs.length) ? cachedSectionBPMs[i] : PlayState.SONG.bpm;
			sec.noteCount = 0;
			if(sec.sideNotes.length != GRID_PLAYERS)
				sec.sideNotes = [for (p in 0...GRID_PLAYERS) 0];
			else
				for (p in 0...GRID_PLAYERS) sec.sideNotes[p] = 0;
		}
		if(out.length == 0) return out;

		// notes[] 已按 strumTime 排序：递增指针扫一遍即可 O(N + S)，不再对每个 note 从第 0 节找
		var cols:Int = GRID_COLUMNS_PER_PLAYER;
		var last:Int = out.length - 1;
		var j:Int = 0;
		for (note in notes)
		{
			if(note == null || note.isEvent) continue;
			var t:Float = note.strumTime;
			// 拖动中的 note 可能暂时乱序，允许指针回退，避免统计错节
			while(j > 0 && t < out[j].time) j--;
			while(j < last && t >= out[j].endTime) j++;

			var side:Int = Std.int(note.songData[1] / cols);
			if(side < 0) side = 0;
			else if(side >= GRID_PLAYERS) side = GRID_PLAYERS - 1;

			out[j].noteCount++;
			out[j].sideNotes[side]++;
		}
		return out;
	}

	/** 缩略图跳转：对齐 View > Go to 的做法 —— 定位 curSec + 拉音乐时间 + loadSection() */
	function seekToMinimapTime(ms:Float):Void
	{
		if(FlxG.sound.music == null || PlayState.SONG == null || cachedSectionTimes == null) return;
		ms = FlxMath.bound(ms, 0, FlxG.sound.music.length - 1);

		var target:Int = 0;
		for (i => t in cachedSectionTimes)
		{
			if(t <= ms) target = i;
			else break;
		}
		curSec = target;

		FlxG.sound.music.time = ms;
		Conductor.songPosition = ms;
		loadSection();
	}

	function updateSelectionBox()
	{
		var diffX:Float = FlxG.mouse.viewX - selectionStart.x;
		var diffY:Float = FlxG.mouse.viewY - selectionStart.y;
		selectionBox.setPosition(selectionStart.x, selectionStart.y);

		if(diffX < 0) //Fixes negative X scale
		{
			diffX = Math.abs(diffX);
			selectionBox.x -= diffX;
		}
		if(diffY < 0) //Fixes negative Y scale
		{
			diffY = Math.abs(diffY);
			selectionBox.y -= diffY;
		}
		selectionBox.scale.set(diffX, diffY);
		selectionBox.updateHitbox();
	}

	function showOutput(message:String, isError:Bool = false)
	{
		trace(message);
		outputTxt.text = message;
		outputTxt.y = FlxG.height - outputTxt.height - 30;
		outputAlpha = 4;
		if(isError)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
			outputTxt.color = FlxColor.RED;
		}
		else
		{
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
			outputTxt.color = FlxColor.WHITE;
		}
	}

	function resetSelectedNotes()
	{
		for (note in selectedNotes)
		{
			if(note == null || !note.exists) continue;

			note.colorTransform.redMultiplier = note.colorTransform.greenMultiplier = note.colorTransform.blueMultiplier = 1;
			if(note.animation.curAnim != null) note.animation.curAnim.curFrame = 0;
		}
		selectedNotes = [];
		onSelectNote();
		forceDataUpdate = true;
	}

	function onSelectNote()
	{
		if(selectedNotes.length == 1) //Only one note selected
		{
			var note:MetaNote = selectedNotes[0];
			strumTimeStepper.value = note.strumTime;
			if(!note.isEvent) //Normal note
			{
				if(!note.isEvent)
				{
					susLengthLastVal = susLengthStepper.value = note.sustainLength;
					noteTypeDropDown.selectedIndex = Std.int(Math.max(0, noteTypes.indexOf(note.noteType)));
				}
				else
				{
					susLengthLastVal = susLengthStepper.value = 0;
					noteTypeDropDown.selectedLabel = '';
				}
			}
			else //Event note
			{
				var eventNote:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
				updateSelectedEventText();
			}
		}
		else if(selectedNotes.length > 1)
		{
			susLengthStepper.min = -susLengthStepper.max;
			susLengthLastVal = susLengthStepper.value = 0;
			strumTimeStepper.value = selectedNotes[0].strumTime;
			noteTypeDropDown.selectedLabel = '';
			eventDropDown.selectedLabel = '';
			value1InputText.text = '';
			value2InputText.text = '';
		}
		forceDataUpdate = true;
		previewStripDirty = true;
	}

	function updateSelectedEventText()
	{
		if(selectedNotes.length == 1 && selectedNotes[0].isEvent)
		{
			var eventNote:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
			curEventSelected = Std.int(FlxMath.bound(curEventSelected, 0, eventNote.events.length - 1));
			selectedEventText.text = 'Selected Event: ${curEventSelected + 1} / ${eventNote.events.length}';
			selectedEventText.visible = true;
			
			var myEvent:Array<String> = eventNote.events[curEventSelected];
			if(myEvent != null)
			{
				var eventName:String = (myEvent[0] != null) ? myEvent[0] : '';
				for (num => event in eventsList)
				{
					if(event[0] == eventName)
					{
						eventDropDown.selectedIndex = num;
						break;
					}
				}
				value1InputText.text = (myEvent[1] != null) ? myEvent[1] : '';
				value2InputText.text = (myEvent[2] != null) ? myEvent[2] : '';
			}
		}
		else selectedEventText.visible = false;
	}

	function createStrumLineNotes()
	{
		if(strumLineNotes == null)
			strumLineNotes = new FlxTypedGroup<StrumNote>();
		else
		{
			for (note in strumLineNotes)
			{
				if(note != null) note.destroy();
			}
			strumLineNotes.clear();
		}

		var startX:Float = gridBg.x;
		var startY:Float = FlxG.height/2;
		if(SHOW_EVENT_COLUMN) startX += GRID_SIZE;

		for (i in 0...Std.int(GRID_PLAYERS * GRID_COLUMNS_PER_PLAYER))
		{
			var note:StrumNote = new StrumNote(startX + (GRID_SIZE * i), startY, i % GRID_COLUMNS_PER_PLAYER, 0);
			note.scrollFactor.set();
			note.playAnim('static');
			note.alpha = 0.4;
			note.updateHitbox();
			if(note.width > note.height)
				note.setGraphicSize(GRID_SIZE);
			else
				note.setGraphicSize(0, GRID_SIZE);

			note.updateHitbox();
			note.x += GRID_SIZE/2 - note.width/2;
			note.y += GRID_SIZE/2 - note.height/2;
			strumLineNotes.add(note);
		}
	}

	function createGridIndicators()
	{
		if(eventIcon != null)
		{
			remove(eventIcon, true);
			eventIcon.destroy();
			eventIcon = null;
		}
		if(mustHitIndicator != null)
		{
			remove(mustHitIndicator, true);
			mustHitIndicator.destroy();
			mustHitIndicator = null;
		}
		for (icon in icons)
		{
			if(icon != null)
			{
				remove(icon, true);
				icon.destroy();
			}
		}
		icons = [];

		var columns:Int = 0;
		var iconX:Float = gridBg.x;
		var iconY:Float = 50;
		if(SHOW_EVENT_COLUMN)
		{
			eventIcon = new FlxSprite(0, iconY).loadGraphic(Paths.image('editors/eventIcon'));
			eventIcon.antialiasing = ClientPrefs.data.antialiasing;
			eventIcon.alpha = 0.6;
			eventIcon.setGraphicSize(30, 30);
			eventIcon.updateHitbox();
			eventIcon.scrollFactor.set();
			add(eventIcon);
			eventIcon.x = iconX + (GRID_SIZE * 0.5) - eventIcon.width/2;
			iconX += GRID_SIZE;
			columns++;
		}

		mustHitIndicator = FlxSpriteUtil.drawTriangle(new FlxSprite(0, iconY - 20).makeGraphic(16, 16, FlxColor.TRANSPARENT), 0, 0, 16);
		mustHitIndicator.scrollFactor.set();
		mustHitIndicator.flipY = true;
		mustHitIndicator.offset.x += mustHitIndicator.width/2;
		add(mustHitIndicator);

		var gridStripes:Array<Int> = [];
		for (i in 0...GRID_PLAYERS)
		{
			if(columns > 0) gridStripes.push(columns);
			columns += GRID_COLUMNS_PER_PLAYER;

			var icon:HealthIcon = new HealthIcon();
			icon.autoAdjustOffset = false;
			icon.y = iconY;
			icon.alpha = 0.6;
			icon.scrollFactor.set();
			icon.scale.set(0.3, 0.3);
			icon.updateHitbox();
			icon.ID = i+1;
			add(icon);
			icons.push(icon);
			
			icon.x = iconX + GRID_SIZE * (GRID_COLUMNS_PER_PLAYER/2) - icon.width/2;
			iconX += GRID_SIZE * GRID_COLUMNS_PER_PLAYER;
		}
		if(prevGridBg != null) prevGridBg.stripes = nextGridBg.stripes = gridBg.stripes = gridStripes;
	}

	function rebuildChartLayout()
	{
		createGrids(false);
		createStrumLineNotes();
		createGridIndicators();

		timeLine.setGraphicSize(Std.int(gridBg.width), 4);
		// 三条波形跟着网格走（对手轨的 x 由 updateWaveform 按半宽重算）
		var waveX:Float = gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0);
		waveformSpriteInst.x = waveformSprite.x = waveX;
		waveformSpriteOpp.x = waveX + GRID_SIZE * GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS / 2;
		// 重置虚拟箭头位置
		var startX:Float = gridBg.x;
		if(SHOW_EVENT_COLUMN) startX += GRID_SIZE;
		dummyArrow.x = startX;
		dummyArrow.y = gridBg.y;

		// 重置Vortex指示器位置
		if(vortexIndicator != null) {
			vortexIndicator.x = gridBg.x - GRID_SIZE;
		}
	}

	/**
	 * 把成员挪到指定的绘制位置（members 下标），返回落点下标；不在 members 里返回 -1。
	 * 用 remove(splice) + insert 而不是 remove + add：add() 会先填空槽，挪不动层级。
	 */
	function moveMemberTo(obj:flixel.FlxBasic, index:Int):Int
	{
		var cur:Int = members.indexOf(obj);
		if(cur < 0) return -1;

		if(index > length) index = length;
		if(index < 0) index = 0;
		if(cur == index) return cur;

		remove(obj, true);
		if(cur < index) index--; // 目标在其后方，摘掉自己后整体前移一位
		insert(index, obj);
		return index;
	}

	function createGrids(?autoLoad:Bool = true)
	{
		var destroyed:Bool = false;
		var stripes:Array<Int> = null;
		if(prevGridBg != null)
		{
			stripes = prevGridBg.stripes;
			remove(prevGridBg);
			remove(gridBg);
			remove(nextGridBg);
			prevGridBg = FlxDestroyUtil.destroy(prevGridBg);
			gridBg = FlxDestroyUtil.destroy(gridBg);
			nextGridBg = FlxDestroyUtil.destroy(nextGridBg);
			destroyed = true;
		}

		var columnCount:Int = (GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS) + (SHOW_EVENT_COLUMN ? 1 : 0);
		gridBg = new ChartingGridSprite(columnCount, gridColors[0], gridColors[1]);
		gridBg.screenCenter(X);

		prevGridBg = new ChartingGridSprite(columnCount, gridColorsOther[0], gridColorsOther[1]);
		nextGridBg = new ChartingGridSprite(columnCount, gridColorsOther[0], gridColorsOther[1]);
		prevGridBg.x = nextGridBg.x = gridBg.x;
		prevGridBg.stripes = nextGridBg.stripes = gridBg.stripes = stripes;
		
		if(destroyed)
		{
			insert(getFirstNull(), prevGridBg);
			insert(getFirstNull(), nextGridBg);
			insert(getFirstNull(), gridBg);

			// 绘制顺序（自下而上）固定为：网格 → 波形 → 虚拟箭头 / vortex 指示器 / strumLine → note 组。
			// 波形以前是追加到 members 末尾，一重建就盖住 vortex 和 note；这里整段插回 gridBg 正上方。
			// 注意别用 remove(x) + add(x) 挪层级：add() 会先填回刚腾出的空槽，位置根本不动。
			var stack:Array<flixel.FlxBasic> = [waveformSpriteInst, waveformSprite, waveformSpriteOpp,
				dummyArrow, vortexIndicator, strumLineNotes,
				behindRenderedNotes, curRenderedNotes, midiGhostNotes, movingNotes];
			var nextIndex:Int = members.indexOf(gridBg) + 1;
			for(obj in stack)
			{
				if(obj == null) continue;
				var placed:Int = moveMemberTo(obj, nextIndex);
				if(placed >= 0) nextIndex = placed + 1;
			}
			if(autoLoad) loadSection();
		}
		else
		{
			add(prevGridBg);
			add(nextGridBg);
			add(gridBg);
		}
	}

	var cachedSectionRow:Array<Int>;
	var cachedSectionTimes:Array<Float>;
	var cachedSectionCrochets:Array<Float>;
	var cachedSectionBPMs:Array<Float>;
	function updateColumnConfig(?song:SwagSong):Void
	{
		GRID_COLUMNS_PER_PLAYER = Note.getColumnsPerPlayer(song != null ? song : PlayState.SONG);
	}

	function loadChart(song:SwagSong)
	{
		PlayState.SONG = song;
		// 换谱面就作废外置事件的缓存与后缀解析（Song.chartPath 通常在本函数之后才更新，解析是懒的，不影响）
		eventsSuffixResolved = false;
		eventsSuffix = null;
		externalEventData = [];
		externalEventsMerged = false;
		Paths.currentChartInstPath = null;
		Paths.currentChartVocalsPaths.clear();
		updateColumnConfig(song);
		StageData.loadDirectory(PlayState.SONG);
		Conductor.bpm = PlayState.SONG.bpm;
	}

	/** 当前编辑谱面所在目录（末尾不带斜杠）；未保存的新谱面返回 null */
	function currentChartDir():String
	{
		var path:String = (Song.chartPath != null) ? Song.chartPath.replace('\\', '/') : null;
		if (path == null || path.length < 1) return null;
		var slash:Int = path.lastIndexOf('/');
		return (slash > 0) ? path.substr(0, slash) : null;
	}

	/**
	 * 解析本次编辑的谱面所对应的事件文件后缀（'pico' / 'erect' / 'bf' …），null = base 的 events.json。
	 *
	 * 只看谱面自己（所在目录 + 文件名 + 同目录的 events-*.json），**不看** Difficulty.getAudioVariant()：
	 * 后者取的是全局 Paths.currentContentVariant / PlayState.storyDifficulty，而编辑器从来没设置过它们，
	 * 直接打开变体谱面时会拿到上一次游玩残留的难度，把别变体的事件并进来（还会连带写错保存目标）。
	 */
	function resolveEventsSuffix():String
	{
		if (eventsSuffixResolved) return eventsSuffix;
		eventsSuffixResolved = true;
		eventsSuffix = null;

		if (PlayState.SONG == null) return eventsSuffix;
		var dir:String = currentChartDir();
		if (dir == null) return eventsSuffix;

		var stem:String = Song.chartPath.replace('\\', '/');
		stem = stem.substring(stem.lastIndexOf('/') + 1).toLowerCase();
		if (stem.endsWith('.json')) stem = stem.substr(0, stem.length - 5);

		// 同目录里的 events-<变体>.json 就是候选变体集合（没有候选 = base 谱面）
		var candidates:Array<String> = [];
		try
		{
			for (file in FileSystem.readDirectory(dir))
			{
				var lower:String = file.toLowerCase();
				if (!lower.startsWith('events-') || !lower.endsWith('.json')) continue;
				var name:String = lower.substring(7, lower.length - 5);
				if (name.length > 0 && !candidates.contains(name)) candidates.push(name);
			}
		}
		catch (e:Dynamic) {}

		if (candidates.length > 0)
		{
			// 谱面名 = <歌目录名><-变体>[-难度]；目录名对不上时退一步用歌名去对
			var rest:String = stem;
			var dirName:String = dir.substr(dir.lastIndexOf('/') + 1).toLowerCase();
			if (dirName.length > 0 && rest.startsWith(dirName)) rest = rest.substr(dirName.length);
			else
			{
				var songName:String = Paths.formatToSongPath(PlayState.SONG.song);
				if (songName.length > 0 && rest.startsWith(songName)) rest = rest.substr(songName.length);
			}

			candidates.sort(function(a:String, b:String) return b.length - a.length); // 长名优先，别让短名截胡
			for (name in candidates)
				if (rest.startsWith('-' + name)) return eventsSuffix = name;

			// nightmare 与 erect 共用同一套事件（与 Difficulty.getAudioVariant 同一条规则）
			if ((rest.startsWith('-nightmare') || rest.startsWith('-hmnf')) && candidates.contains('erect'))
				return eventsSuffix = 'erect';
		}

		// 谱面就在当前内容包根下、文件名却没带变体（罕见）：用包变体兜底
		var root:String = Paths.currentContentRoot;
		var packVariant:String = Paths.currentContentVariant;
		if (root != null && root.length > 0 && packVariant != null && packVariant.length > 0)
		{
			var full:String = Song.chartPath.replace('\\', '/').toLowerCase();
			var normRoot:String = root.replace('\\', '/').toLowerCase();
			if (full.startsWith(normRoot + '/')) return eventsSuffix = packVariant.toLowerCase();
		}
		return eventsSuffix;
	}

	/** 读谱面同目录下的事件文件；suffix = null 读 events.json。文件不存在/解析失败返回 null */
	function readEventsFile(dir:String, suffix:String):SwagSong
	{
		var file:String = dir + '/' + ((suffix != null) ? 'events-$suffix' : 'events') + '.json';
		try
		{
			if (!FileSystem.exists(file)) return null;
			var chart:SwagSong = Song.parseJSON(File.getContent(file), file);
			return (chart != null && chart.events != null) ? chart : null;
		}
		catch (e:Dynamic) {}
		return null;
	}

	/**
	 * 变体谱面（bopeebo-pico-normal.json 等）的内嵌 events 一律为空，事件放在外置
	 * events-<变体>.json 里，PlayState 在 generateSong 里会一并读（与 PE 1.0.4 同口径）。
	 * 编辑器也要显示它们，否则事件栏是空的。
	 *
	 * ⚠️ 并进来的数组只用于显示，记在 externalEventData 里，updateChartData() 保存谱面时会剔掉：
	 * 引擎内嵌与外置都读，两边各存一份 = 同一事件触发两次。
	 */
	function mergeExternalEvents(song:SwagSong)
	{
		if (song == null) return;
		if (song.events == null) song.events = [];

		// reloadNotes() 会被反复调用：谱面里还留着上次并进来的就直接复用；
		// 被 updateChartData() 剔过（保存之后）就用内存里这份补回去 —— 不重读文件，
		// 否则还没写回外置文件的编辑会被盘上的旧内容覆盖
		if (externalEventsMerged && externalEventData.length > 0)
		{
			var stillThere:Int = 0;
			for (event in externalEventData)
				if (song.events.contains(event)) stillThere++;
			if (stillThere >= externalEventData.length) return;

			for (event in externalEventData)
				if (!song.events.contains(event)) song.events.push(event);
			return;
		}
		externalEventsMerged = true;
		externalEventData = [];

		var dir:String = currentChartDir();
		if (dir == null) return;

		// 查找顺序与 PlayState 一致：变体文件存在（哪怕为空）就用它，不存在才回退 base
		var suffix:String = resolveEventsSuffix();
		var eventsChart:SwagSong = (suffix != null) ? readEventsFile(dir, suffix) : null;
		if (eventsChart == null) eventsChart = readEventsFile(dir, null);

		if (eventsChart == null || eventsChart.events == null || eventsChart.events.length < 1) return;

		// 谱面内嵌事件里已经有的（同毫秒 + 同事件名 + 同 v1/v2）不再并进来：
		// 引擎两边都会读，编辑器里也不该显示两份（spaghetti 的 events.json 就是内嵌那 468 条的副本）
		var existing:Map<String, Bool> = new Map<String, Bool>();
		for (entry in song.events)
		{
			if (entry == null || entry.length < 2 || !Std.isOfType(entry[1], Array)) continue;
			for (sub in (cast entry[1]:Array<Dynamic>))
			{
				if (sub == null || !Std.isOfType(sub, Array) || sub.length < 1) continue;
				existing.set(PlayState.eventSignature(entry[0], Std.string(sub[0]), Std.string(sub[1]), Std.string(sub[2])), true);
			}
		}

		var count:Int = 0;
		var skipped:Int = 0;
		for (event in eventsChart.events)
		{
			if (event == null) continue;

			var subs:Array<Dynamic> = Std.isOfType(event[1], Array) ? cast event[1] : null;
			var known:Bool = (subs != null && subs.length > 0);
			if (known)
			{
				for (sub in subs)
				{
					if (sub == null || !Std.isOfType(sub, Array) || sub.length < 1)
					{
						known = false;
						break;
					}
					if (!existing.exists(PlayState.eventSignature(event[0], Std.string(sub[0]), Std.string(sub[1]), Std.string(sub[2]))))
					{
						known = false;
						break;
					}
				}
			}
			if (known)
			{
				skipped++;
				continue;
			}

			song.events.push(event);
			externalEventData.push(event);
			count++;
		}
		var msg:String = 'Merged $count event(s) from ${(suffix != null) ? 'events-$suffix.json' : 'events.json'}'
			+ (skipped > 0 ? ' ($skipped already embedded in the chart)' : '') + '.';
		if (outputTxt != null) showOutput(msg);
		else trace(msg);
	}

	function loadMusic(?killAudio:Bool = false)
	{
		setSongPlaying(false);
		var time:Float = Conductor.songPosition;

		if(killAudio)
		{
			var sndsToKill:Array<String> = [];
			for (key => snd in Paths.currentTrackedSounds)
			{
				//trace(key, snd);
				if(key.contains('/songs/${Paths.formatToSongPath(PlayState.SONG.song)}/') && snd != null)
				{
					sndsToKill.push(key);
					snd.close();
				}
			}

			for (key in sndsToKill)
			{
				Assets.cache.clear(key);
				Paths.currentTrackedSounds.remove(key);
				Paths.forgetAsset(key);
			}
		}

		try
		{
			FlxG.sound.playMusic(Paths.inst(PlayState.SONG.song, true, chartAudioCategory), 0);
			FlxG.sound.music.pause();
			FlxG.sound.music.time = time;
			FlxG.sound.music.onComplete = (function() songFinished = true);
		}
		catch(e:Exception)
		{
			FlxG.log.error('Error loading song: $e');
			return;
		}

		@:privateAccess vocals.cleanup(true);
		@:privateAccess opponentVocals.cleanup(true);
		if (PlayState.SONG.needsVoices)
		{
			try
			{
				var playerVocals:Sound = Paths.voices(PlayState.SONG.song, (characterData.vocalsP1 == null || characterData.vocalsP1.length < 1) ? 'Player' : characterData.vocalsP1);
				vocals.load(playerVocals != null ? playerVocals : Paths.voices(PlayState.SONG.song));
				vocals.volume = 0;
				vocals.play();
				vocals.pause();
				vocals.time = time;
				
				var oppVocals:Sound = Paths.voices(PlayState.SONG.song, (characterData.vocalsP2 == null || characterData.vocalsP2.length < 1) ? 'Opponent' : characterData.vocalsP2);
				if(oppVocals != null && oppVocals.length > 0)
				{
					opponentVocals.load(oppVocals);
					opponentVocals.volume = 0;
					opponentVocals.play();
					opponentVocals.pause();
					opponentVocals.time = time;
				}
			}
			catch (e:Dynamic) {}
		}

		#if DISCORD_ALLOWED
		DiscordClient.changePresence('Chart Editor', 'Song: ' + PlayState.SONG.song);
		#end

		updateAudioVolume();
		setPitch();
		_cacheSections();
		audioGeneration++;
		waveformCache.clear();
		updateWaveform();
	}

	function onSongComplete()
	{
		trace('song completed');
		setSongPlaying(false);
		Conductor.songPosition = FlxG.sound.music.time = vocals.time = opponentVocals.time = FlxG.sound.music.length - 1;
		curSec = PlayState.SONG.notes.length - 1;
		forceDataUpdate = true;
	}

	function updateAudioVolume()
	{
		if(FlxG.sound.music != null) FlxG.sound.music.volume = EditorAudioState.effectiveVolume(EditorAudioState.CH_INST);
		if(vocals != null) vocals.volume = EditorAudioState.effectiveVolume(EditorAudioState.CH_PLAYER);
		if(opponentVocals != null) opponentVocals.volume = EditorAudioState.effectiveVolume(EditorAudioState.CH_OPPONENT);
	}

	/**
	 * 从预览（EditorPlayState）回到编辑器时把人声接回来。
	 *
	 * 预览借用的就是编辑器这组 FlxSound，它会改 volume / play / time；更要命的是
	 * FlxSound.startSound() 在 Sound.play() 返回 null（OpenFL 活跃声道打满）时会把 exists 置 false，
	 * 之后该对象所有 play() 都直接早退 —— 症状就是「从预览回来只剩伴奏，得重开编辑器或点 Reload Audio」。
	 * 所以除了还原音量，还要把死掉的 FlxSound 复活，并把时间对回音乐。
	 */
	function restoreVocalsAfterPreview():Void
	{
		updateAudioVolume();
		if(FlxG.sound.music == null) return;

		// 预览退出时 endSong() 已经把两边时间写成同一个值；这里只在音乐没在播时再对一次，
		// 免得从别的子状态（缩略图设置之类）回来时把正在播的人声重启一遍
		if(!FlxG.sound.music.playing)
			vocals.time = opponentVocals.time = FlxG.sound.music.time;

		reviveVocals(vocals, 1);
		reviveVocals(opponentVocals, 2);

		setPitch();
		updateAudioVolume();
	}

	/** exists=false 的 FlxSound 只能重新 load / init 才能再播（play() 会直接早退） */
	function reviveVocals(snd:FlxSound, playerIndex:Int):Void
	{
		if(snd == null || snd.exists) return;

		// 优先按角色 postfix 重新取一次：_sound 可能已经被资源释放 dispose 掉，光 init 救不回来
		if(PlayState.SONG.needsVoices)
		{
			var postfix:String = (playerIndex == 1) ? characterData.vocalsP1 : characterData.vocalsP2;
			if(postfix == null || postfix.length < 1) postfix = (playerIndex == 1) ? 'Player' : 'Opponent';
			var sound:Sound = Paths.voices(PlayState.SONG.song, postfix);
			if(sound != null)
			{
				snd.load(sound);
				return;
			}
		}

		@:privateAccess snd.init(false, false, null);
	}

	var playbackRate:Float = 1;
	function setPitch(?value:Null<Float>)
	{
		#if FLX_PITCH
		if(value == null) value = playbackRate;
		FlxG.sound.music.pitch = value;
		vocals.pitch = value;
		opponentVocals.pitch = value;
		#end
	}

	function setSongPlaying(doPlay:Bool)
	{
		if(FlxG.sound.music == null) return;

		vocals.time = FlxG.sound.music.time;
		opponentVocals.time = FlxG.sound.music.time;

		if(doPlay)
		{
			FlxG.sound.music.play();
			if(FlxG.sound.music.time < vocals.length) vocals.play(true, FlxG.sound.music.time);
			if(FlxG.sound.music.time < opponentVocals.length) opponentVocals.play(true, FlxG.sound.music.time);
			updateAudioVolume();
		}
		else
		{
			FlxG.sound.music.pause();
			vocals.pause();
			opponentVocals.pause();
		}

		for (note in strumLineNotes)
		{
			note.alpha = doPlay ? 1 : 0.4;
			if(!doPlay)
			{
				note.playAnim('static');
				note.resetAnim = 0;
			}
		}
	}

	function reloadNotes()
	{
		var reloadStart:Float = haxe.Timer.stamp();
		mergeExternalEvents(PlayState.SONG);
		selectedNotes = [];
		for (note in notes) if(note != null) note.destroy();
		for (event in events) if(event != null) event.destroy();
		notes = [];
		events = [];
		undoActions = [];

		for (secNum => section in PlayState.SONG.notes)
			for (note in section.sectionNotes)
				if(note != null)
					notes.push(createNote(note, secNum));

		for (eventNum => event in PlayState.SONG.events)
			// 外置文件并进来的事件跳过节尾限制：它们在谱面最后一节之后也有（转 V-Slice 时按音轨长度排的），
			// 被这里筛掉就等于看不见、也存不回去（Save Events 读的是事件栏这份）
			if(event != null && (cachedSectionTimes.length < 1 || externalEventData.contains(event) || event[0] < cachedSectionTimes[cachedSectionTimes.length-1])) //dont spawn events over the time limit
				events.push(createEvent(event));

		notes.sort(PlayState.sortByTime);
		events.sort(PlayState.sortByTime);

		trace('Note count: ${notes.length}');
		trace('Events count: ${events.length}');
		trace('Notes built in ${Std.int((haxe.Timer.stamp() - reloadStart) * 1000)}ms');
		previewStripDirty = true;
		loadSection();
	}

	function createNote(note:Dynamic, ?secNum:Null<Int> = null)
	{
		if(secNum == null) secNum = curSec;
		var section = PlayState.SONG.notes[secNum];

		var daStrumTime:Float = note[0];
		var daNoteData:Int = Std.int(note[1] % GRID_COLUMNS_PER_PLAYER);
		var gottaHitNote:Bool = (note[1] < GRID_COLUMNS_PER_PLAYER);

		var swagNote:MetaNote = new MetaNote(daStrumTime, daNoteData, note);
		swagNote.mustPress = gottaHitNote;
		swagNote.setSustainLength(note[2], cachedSectionCrochets[secNum] / 4, curZoom);
		swagNote.gfNote = (section.gfSection && gottaHitNote == section.mustHitSection);
		swagNote.noteType = note[3];
		swagNote.scrollFactor.x = 0;
		var txt:FlxText = swagNote.findNoteTypeText(swagNote.noteType != null ? noteTypes.indexOf(swagNote.noteType) : 0);
		if(txt != null) txt.visible = showNoteTypeLabels;

		swagNote.updateHitbox();
		if(swagNote.width > swagNote.height)
			swagNote.setGraphicSize(GRID_SIZE);
		else
			swagNote.setGraphicSize(0, GRID_SIZE);

		swagNote.updateHitbox();
		swagNote.active = false;
		positionNoteXByData(swagNote);
		positionNoteYOnTime(swagNote, secNum);
		return swagNote;
	}

	function createEvent(event:Dynamic)
	{
		var daStrumTime:Float = event[0];
		var swagEvent:EventMetaNote = new EventMetaNote(daStrumTime, event);
		swagEvent.x = gridBg.x;
		swagEvent.eventText.x = swagEvent.x - swagEvent.eventText.width - 10;
		swagEvent.scrollFactor.x = 0;
		swagEvent.active = false;

		var secNum:Int = 0;
		for (i in 1...cachedSectionTimes.length)
		{
			if(cachedSectionTimes[i] > daStrumTime) break;
			secNum++;
		}
		positionNoteYOnTime(swagEvent, secNum);
		return swagEvent;
	}

	function _cacheSections()
	{
		var time:Float = 0;
		var row:Int = 0;
		cachedSectionRow = [];
		cachedSectionTimes = [];
		cachedSectionCrochets = [];
		cachedSectionBPMs = [];

		if(PlayState.SONG == null)
		{
			cachedSectionRow.push(0);
			cachedSectionTimes.push(0);
			cachedSectionCrochets.push(0);
			cachedSectionBPMs.push(0);
			return;
		}

		var bpm:Float = PlayState.SONG.bpm;
		var reachedLimit:Bool = false;
		for (secNum => section in PlayState.SONG.notes)
		{
			var secs:Null<Float> = cast section.sectionBeats;
			if(secs == null || Math.isNaN(secs) || secs <= 0) section.sectionBeats = 4;
	
			if(section.changeBPM) bpm = section.bpm;
			var beat:Float = Conductor.calculateCrochet(bpm);
			//trace(secBPM, beat);
			
			cachedSectionRow.push(row);
			cachedSectionTimes.push(time);
			cachedSectionCrochets.push(beat);
			cachedSectionBPMs.push(bpm);

			var lastTime:Float = time;
			var rowRound:Int = Math.round(4 * section.sectionBeats);
			row += rowRound;
			time += beat * (rowRound / 4);

			for (note in section.sectionNotes)
			{
				if(secNum > 0 && note[0] < lastTime) note[0] = lastTime;
				else if(secNum < PlayState.SONG.notes.length && note[0] >= time - 0.000001) note[0] = time - 0.000001;
			}

			if(FlxG.sound.music != null && time >= FlxG.sound.music.length)
			{
				var lastSectionNum:Int = PlayState.SONG.notes.length - 1;
				if(secNum < lastSectionNum) //Delete extra sections
				{
					while(PlayState.SONG.notes.length - 1 > secNum)
					{
						PlayState.SONG.notes.pop();
					}
	
					trace('breaking at section $secNum');
					reachedLimit = true;
					break;
				}
				else if(secNum == lastSectionNum)
				{
					trace('reached limit at section $secNum');
					reachedLimit = true;
				}
			}
		}

		if(FlxG.sound.music != null && !reachedLimit) //Created sections to fill blank space
		{
			var lastSection = PlayState.SONG.notes[PlayState.SONG.notes.length-1];
			var beat:Float = Conductor.calculateCrochet(bpm);
			var sectionBeats:Float = lastSection != null ? lastSection.sectionBeats : 4;
			var rowRound:Int = Math.round(4 * sectionBeats);
			var timeAdd:Float = beat * (rowRound / 4);
			var mustHitSec:Bool = lastSection != null ? lastSection.mustHitSection : true;
			var changeBpmSec:Bool = lastSection != null ? lastSection.changeBPM : false;
			var altAnimSec:Bool = lastSection != null ? lastSection.altAnim : false;
			var gfSec:Bool = lastSection != null ? lastSection.gfSection : false;

			while(!reachedLimit)
			{
				PlayState.SONG.notes.push({
					sectionNotes: [],
					sectionBeats: sectionBeats,
					mustHitSection: mustHitSec,
					bpm: bpm,
					changeBPM: changeBpmSec,
					altAnim: altAnimSec,
					gfSection: gfSec
				});

				cachedSectionRow.push(row);
				cachedSectionTimes.push(time);
				cachedSectionCrochets.push(beat);
				cachedSectionBPMs.push(bpm);

				row += rowRound;
				time += timeAdd;

				if(time >= FlxG.sound.music.length)
				{
					trace('created sections until ${PlayState.SONG.notes.length-1}');
					reachedLimit = true;
				}
			}
		}
		cachedSectionRow.push(row);
		cachedSectionTimes.push(time);
	}

	var showPreviousSection:Bool = true;
	var showNextSection:Bool = true;
	var showNoteTypeLabels:Bool = true;
	var forceDataUpdate:Bool = true;
	function loadSection(?sec:Null<Int> = null)
	{
		if(sec != null) curSec = sec;
		curSec = Std.int(FlxMath.bound(curSec, 0, PlayState.SONG.notes.length-1));
		Conductor.bpm = cachedSectionBPMs[curSec];

		var hei:Float = 0;
		if(curSec > 0)
		{
			prevGridBg.y = cachedSectionRow[curSec-1] * GRID_SIZE * curZoom;
			prevGridBg.rows = 4 * PlayState.SONG.notes[curSec-1].sectionBeats * curZoom;
			prevGridBg.visible = showPreviousSection;
			hei += prevGridBg.height;
			eventLockOverlay.y = prevGridBg.y;
		}
		else prevGridBg.visible = false;

		if(curSec < PlayState.SONG.notes.length - 1)
		{
			nextGridBg.y = cachedSectionRow[curSec+1] * GRID_SIZE * curZoom;
			nextGridBg.rows = 4 * PlayState.SONG.notes[curSec+1].sectionBeats * curZoom;
			nextGridBg.visible = showNextSection;
			hei += nextGridBg.height;
		}
		else nextGridBg.visible = false;

		gridBg.y = cachedSectionRow[curSec] * GRID_SIZE * curZoom;
		gridBg.rows = 4 * PlayState.SONG.notes[curSec].sectionBeats * curZoom;
		hei += gridBg.height;

		if(!prevGridBg.visible) eventLockOverlay.y = gridBg.y;
		eventLockOverlay.scale.y = hei;
		eventLockOverlay.updateHitbox();

		softReloadNotes();
		updateHeads();

		var sec = getCurChartSection();
		if(sec != null)
		{
			mustHitCheckBox.checked = sec.mustHitSection;
			gfSectionCheckBox.checked = sec.gfSection;
			altAnimSectionCheckBox.checked = sec.altAnim;
			changeBpmCheckBox.checked = sec.changeBPM;
			changeBpmStepper.value = Conductor.bpm;
			beatsPerSecStepper.value = sec.sectionBeats;

			strumTimeStepper.step = Conductor.stepCrochet;
			susLengthStepper.step = cachedSectionCrochets[curSec] / 4 / 2;
			susLengthStepper.max = susLengthStepper.step * 128;
			if(selectedNotes.length > 1) susLengthStepper.min = -susLengthStepper.max;
			else susLengthStepper.min = 0;
		}
		prevGridBg.vortexLineEnabled = gridBg.vortexLineEnabled = nextGridBg.vortexLineEnabled = vortexEnabled;
		prevGridBg.vortexLineSpace = gridBg.vortexLineSpace = nextGridBg.vortexLineSpace = GRID_SIZE * 4 * curZoom;
		updateWaveform();
	}

	/** notes[] 始终按 strumTime 排序（所有增删改点末尾都会 sort）：二分找第一个 >= time 的下标 */
	function lowerBoundNoteIndex(time:Float):Int
	{
		var lo:Int = 0;
		var hi:Int = notes.length;
		while(lo < hi)
		{
			var mid:Int = (lo + hi) >> 1;
			var n:MetaNote = notes[mid];
			if(n != null && n.strumTime < time) lo = mid + 1;
			else hi = mid;
		}
		return lo;
	}

	function lowerBoundEventIndex(time:Float):Int
	{
		var lo:Int = 0;
		var hi:Int = events.length;
		while(lo < hi)
		{
			var mid:Int = (lo + hi) >> 1;
			var e:EventMetaNote = events[mid];
			if(e != null && e.strumTime < time) lo = mid + 1;
			else hi = mid;
		}
		return lo;
	}

	function softReloadNotes(onlyCurrent:Bool = false)
	{
		if(!onlyCurrent) behindRenderedNotes.clear();
		curRenderedNotes.clear();

		var minTime:Float = getMinNoteTime(curSec);
		var maxTime:Float = getMaxNoteTime(curSec);

		// 二分出本节区间，避免每次换节都扫全谱
		var start:Int = lowerBoundNoteIndex(minTime);
		var end:Int = lowerBoundNoteIndex(maxTime);
		sectionFirstNoteID = start;

		for (i in start...end)
		{
			var note:MetaNote = notes[i];
			if(note == null) continue;

			curRenderedNotes.add(note);
			note.alpha = (note.strumTime >= Conductor.songPosition) ? 1 : 0.6;
			if(note.hasSustain) note.updateSustainToZoom(cachedSectionCrochets[curSec] / 4, curZoom);
		}

		if(SHOW_EVENT_COLUMN)
		{
			var evStart:Int = lowerBoundEventIndex(minTime);
			var evEnd:Int = lowerBoundEventIndex(maxTime);
			sectionFirstEventID = evStart;

			for (i in evStart...evEnd)
			{
				var event:EventMetaNote = events[i];
				if(event == null) continue;

				curRenderedNotes.add(event);
				event.alpha = (event.strumTime >= Conductor.songPosition) ? 1 : 0.6;
				event.eventText.visible = true;
			}
		}

		if(!onlyCurrent)
		{
			if(prevGridBg.visible) addBehindRange(getMinNoteTime(curSec - 1), getMaxNoteTime(curSec - 1));
			if(nextGridBg.visible) addBehindRange(getMinNoteTime(curSec + 1), getMaxNoteTime(curSec + 1));
		}
		refreshMidiPreview();
	}

	/** 把 [minTime, maxTime) 里的 note / 事件挂到上一节、下一节的半透明层 */
	function addBehindRange(minTime:Float, maxTime:Float):Void
	{
		var start:Int = lowerBoundNoteIndex(minTime);
		var end:Int = lowerBoundNoteIndex(maxTime);
		for (i in start...end)
		{
			var note:MetaNote = notes[i];
			if(note == null) continue;

			behindRenderedNotes.add(note);
			note.alpha = 0.4;
			if(note.hasSustain) note.updateSustainToZoom(cachedSectionCrochets[curSec] / 4, curZoom);
		}

		if(!SHOW_EVENT_COLUMN) return;

		var evStart:Int = lowerBoundEventIndex(minTime);
		var evEnd:Int = lowerBoundEventIndex(maxTime);
		for (i in evStart...evEnd)
		{
			var event:EventMetaNote = events[i];
			if(event == null) continue;

			behindRenderedNotes.add(event);
			event.alpha = 0.4;
			event.eventText.visible = false;
		}
	}

	function getMinNoteTime(sec:Int)
	{
		var minTime:Float = Math.NEGATIVE_INFINITY;
		if(sec > 0)
			minTime = cachedSectionTimes[sec];
		return minTime;
	}

	function getMaxNoteTime(sec:Int)
	{
		var maxTime:Float = Math.POSITIVE_INFINITY;
		if(sec < cachedSectionTimes.length)
			maxTime = cachedSectionTimes[sec + 1];
		return maxTime;
	}

	function positionNoteXByData(note:MetaNote, ?data:Null<Int> = null)
	{
		if(data == null) data = note.songData[1];

		var noteX:Float = gridBg.x + (GRID_SIZE - note.width) / 2;
		if(SHOW_EVENT_COLUMN) noteX += GRID_SIZE;

		noteX += GRID_SIZE * data;
		note.x = noteX;
		//trace(gridBg.x, noteX);
	}

	function positionNoteYOnTime(note:MetaNote, section:Int)
	{
		var time:Float = note.strumTime - cachedSectionTimes[section];
		var noteY:Float = (time / cachedSectionCrochets[section]) * GRID_SIZE * 4 * curZoom;
		noteY += cachedSectionRow[section] * GRID_SIZE * curZoom;
		noteY = Math.max(noteY, -150);
		note.y = noteY + (GRID_SIZE/2 - note.height/2);
		note.chartY = noteY;
		//trace(gridBg.y, noteY);
	}

	// Mirror all notes in the currently loaded song (mirrors each player's columns)
	public static function mirrorAllNotes():Void
	{
		if(PlayState.SONG == null) return;
		var colsPerPlayer = GRID_COLUMNS_PER_PLAYER;
		for (sec in PlayState.SONG.notes)
		{
			if(sec == null || sec.sectionNotes == null) continue;
			for(i in 0...sec.sectionNotes.length)
			{
				var note = sec.sectionNotes[i];
				if(note == null) continue;
				// note is an Array where index 1 is the column/data
				if(note[1] == null) continue;
				var data:Int = Std.int(note[1]);
				if(data < 0) continue;
				// 计算音符所属的轨道（玩家1或玩家2）
				var track:Int = Math.floor(data / colsPerPlayer);
				// 计算在轨道内的列索引
				var col:Int = data % colsPerPlayer;
				// 在轨道内镜像列索引
				var mirroredCol:Int = colsPerPlayer - col - 1;
				// 重新组合：同一轨道 + 镜像后的列索引
				note[1] = track * colsPerPlayer + mirroredCol;
			}
		}
		// Notify user (sound)
		FlxG.sound.play(Paths.sound('confirmMenu'));
	}

	// Swap every note between the Player and Opponent tracks.
	public static function swapAllPlayerTracks():Void
	{
		if(PlayState.SONG == null) return;

		var colsPerPlayer:Int = GRID_COLUMNS_PER_PLAYER;
		var totalColumns:Int = colsPerPlayer * GRID_PLAYERS;
		for (sec in PlayState.SONG.notes)
		{
			if(sec == null || sec.sectionNotes == null) continue;
			for (note in sec.sectionNotes)
			{
				if(note == null || note[1] == null) continue;

				var data:Int = Std.int(note[1]);
				if(data < 0 || data >= totalColumns) continue;
				var side:Int = Math.floor(data / colsPerPlayer);
				var column:Int = data % colsPerPlayer;
				note[1] = ((GRID_PLAYERS - side - 1) * colsPerPlayer) + column;
			}
		}
		FlxG.sound.play(Paths.sound('confirmMenu'));
	}

	var characterData:Dynamic = {};
	function updateJsonData():Void
	{
		for (i in 1...GRID_PLAYERS+1)
		{
			//trace('adding iconP$i');
			var data:CharacterFile = loadCharacterFile(Reflect.field(PlayState.SONG, 'player$i'));
			Reflect.setField(characterData, 'iconP$i', data != null && data.healthicon != null ? data.healthicon : 'face');
			Reflect.setField(characterData, 'vocalsP$i', data != null && data.vocals_file != null ? data.vocals_file : '');
		}
	}
	
	var _lastSec:Int = -1;
	var _lastGfSection:Null<Bool> = null;
	function updateHeads(ignoreCheck:Bool = false):Void
	{
		var curSecData:SwagSection = PlayState.SONG.notes[curSec];
		var isGfSection:Bool = (curSecData != null && curSecData.gfSection == true);
		if(_lastGfSection == isGfSection && _lastSec == curSec && !ignoreCheck) return; //optimization

		for (i in 0...GRID_PLAYERS)
		{
			var icon:HealthIcon = icons[i];
			//trace('changing iconP${icon.ID}');
			var iconName:String = Reflect.field(characterData, 'iconP${icon.ID}');
			icon.changeIcon(iconName);
		}

		if(icons.length > 1)
		{
			var iconP1:HealthIcon = icons[0];
			var iconP2:HealthIcon = icons[1];
			var mustHitSection:Bool = (curSecData != null && curSecData.mustHitSection == true);
			if (isGfSection)
			{
				if (mustHitSection)
					iconP1.changeIcon('gf');
				else
					iconP2.changeIcon('gf');
			}

			if(mustHitSection)
				mustHitIndicator.x = iconP1.x + iconP1.width/2;
			else
				mustHitIndicator.x = iconP2.x + iconP2.width/2;
		}
		_lastGfSection = isGfSection;
		_lastSec = curSec;
	}

	var playbackSlider:PsychUISlider;

	var mouseSnapCheckBox:PsychUICheckBox;
	var ignoreProgressCheckBox:PsychUICheckBox;
	var hitsoundPlayerStepper:PsychUINumericStepper;
	var hitsoundOpponentStepper:PsychUINumericStepper;
	var metronomeStepper:PsychUINumericStepper;

	var instVolumeStepper:PsychUINumericStepper;
	var instMuteCheckBox:PsychUICheckBox;
	var playerVolumeStepper:PsychUINumericStepper;
	var playerMuteCheckBox:PsychUICheckBox;
	var opponentVolumeStepper:PsychUINumericStepper;
	var opponentMuteCheckBox:PsychUICheckBox;

	function syncAudioStepper(stepper:PsychUINumericStepper, index:Int)
	{
		if(stepper.value != EditorAudioState.getVolume(index))
			stepper.value = EditorAudioState.getVolume(index);
	}

	function audioStepperChanged(index:Int, stepper:PsychUINumericStepper)
	{
		EditorAudioState.setVolume(index, stepper.value);
		EditorAudioState.save(chartEditorSave);
		updateAudioVolume();
	}

	function audioMuteChanged(index:Int, checkbox:PsychUICheckBox, stepper:PsychUINumericStepper)
	{
		EditorAudioState.setMuted(index, checkbox.checked);
		EditorAudioState.save(chartEditorSave);
		syncAudioStepper(stepper, index);
		updateAudioVolume();
	}

	function addChartingTab()
	{
		var tab_group = mainBox.getTab('Charting').menu;
		var objX = 10;
		var objY = 10;

		var txt = new FlxText(objX, objY, 280, "Any options here won't actually affect gameplay!");
		txt.alignment = CENTER;
		tab_group.add(txt);

		objY += 25;
		playbackSlider = new PsychUISlider(50, objY, function(v:Float) setPitch(playbackRate = v), 1, 0.1, 5.0, 200);
		playbackSlider.label = 'Playback Rate';
		
		objY += 60;
		mouseSnapCheckBox = new PsychUICheckBox(objX, objY, 'Mouse Scroll Snap', 100, function() chartEditorSave.data.mouseScrollSnap = mouseSnapCheckBox.checked);
		mouseSnapCheckBox.checked = chartEditorSave.data.mouseScrollSnap;

		ignoreProgressCheckBox = new PsychUICheckBox(objX + 150, objY, 'Ignore Progress Warnings', 100, function() chartEditorSave.data.ignoreProgressWarns = ignoreProgressCheckBox.checked);
		ignoreProgressCheckBox.checked = chartEditorSave.data.ignoreProgressWarns;

		objY += 50;
		hitsoundPlayerStepper = new PsychUINumericStepper(objX, objY, 0.1, 0.2, 0, 1, 1);
		hitsoundOpponentStepper = new PsychUINumericStepper(objX + 100, objY, 0.1, 0.2, 0, 1, 1);
		metronomeStepper = new PsychUINumericStepper(objX + 200, objY, 0.1, 0.2, 0, 1, 1);
		syncAudioStepper(hitsoundPlayerStepper, EditorAudioState.CH_HIT_PLAYER);
		syncAudioStepper(hitsoundOpponentStepper, EditorAudioState.CH_HIT_OPPONENT);
		syncAudioStepper(metronomeStepper, EditorAudioState.CH_METRONOME);
		hitsoundPlayerStepper.onValueChange = function() audioStepperChanged(EditorAudioState.CH_HIT_PLAYER, hitsoundPlayerStepper);
		hitsoundOpponentStepper.onValueChange = function() audioStepperChanged(EditorAudioState.CH_HIT_OPPONENT, hitsoundOpponentStepper);
		metronomeStepper.onValueChange = function() audioStepperChanged(EditorAudioState.CH_METRONOME, metronomeStepper);

		objY += 50;
		instVolumeStepper = new PsychUINumericStepper(objX, objY, 0.1, 0.6, 0, 1, 1);
		playerVolumeStepper = new PsychUINumericStepper(objX + 100, objY, 0.1, 1, 0, 1, 1);
		opponentVolumeStepper = new PsychUINumericStepper(objX + 200, objY, 0.1, 1, 0, 1, 1);
		syncAudioStepper(instVolumeStepper, EditorAudioState.CH_INST);
		syncAudioStepper(playerVolumeStepper, EditorAudioState.CH_PLAYER);
		syncAudioStepper(opponentVolumeStepper, EditorAudioState.CH_OPPONENT);
		instVolumeStepper.onValueChange = function() audioStepperChanged(EditorAudioState.CH_INST, instVolumeStepper);
		playerVolumeStepper.onValueChange = function() audioStepperChanged(EditorAudioState.CH_PLAYER, playerVolumeStepper);
		opponentVolumeStepper.onValueChange = function() audioStepperChanged(EditorAudioState.CH_OPPONENT, opponentVolumeStepper);

		objY += 25;
		instMuteCheckBox = new PsychUICheckBox(objX, objY, 'Mute', 60, function() audioMuteChanged(EditorAudioState.CH_INST, instMuteCheckBox, instVolumeStepper));
		playerMuteCheckBox = new PsychUICheckBox(objX + 100, objY, 'Mute', 60, function() audioMuteChanged(EditorAudioState.CH_PLAYER, playerMuteCheckBox, playerVolumeStepper));
		opponentMuteCheckBox = new PsychUICheckBox(objX + 200, objY, 'Mute', 60, function() audioMuteChanged(EditorAudioState.CH_OPPONENT, opponentMuteCheckBox, opponentVolumeStepper));
		instMuteCheckBox.checked = EditorAudioState.isMuted(EditorAudioState.CH_INST);
		playerMuteCheckBox.checked = EditorAudioState.isMuted(EditorAudioState.CH_PLAYER);
		opponentMuteCheckBox.checked = EditorAudioState.isMuted(EditorAudioState.CH_OPPONENT);

		tab_group.add(playbackSlider);
		tab_group.add(mouseSnapCheckBox);
		tab_group.add(ignoreProgressCheckBox);

		tab_group.add(new FlxText(hitsoundPlayerStepper.x, hitsoundPlayerStepper.y - 15, 100, 'Hitsound (Player):'));
		tab_group.add(new FlxText(hitsoundOpponentStepper.x, hitsoundOpponentStepper.y - 15, 100, 'Hitsound (Opp.):'));
		tab_group.add(new FlxText(metronomeStepper.x, metronomeStepper.y - 15, 100, 'Metronome:'));
		tab_group.add(hitsoundPlayerStepper);
		tab_group.add(hitsoundOpponentStepper);
		tab_group.add(metronomeStepper);
		
		tab_group.add(new FlxText(instVolumeStepper.x, instVolumeStepper.y - 15, 100, 'Inst. Volume:'));
		tab_group.add(new FlxText(playerVolumeStepper.x, playerVolumeStepper.y - 15, 100, 'Main Vocals:'));
		tab_group.add(new FlxText(opponentVolumeStepper.x, opponentVolumeStepper.y - 15, 100, 'Opp. Vocals:'));
		tab_group.add(instVolumeStepper);
		tab_group.add(instMuteCheckBox);
		tab_group.add(playerVolumeStepper);
		tab_group.add(playerMuteCheckBox);
		tab_group.add(opponentVolumeStepper);
		tab_group.add(opponentMuteCheckBox);
	}

	var gameOverCharDropDown:PsychUIDropDownMenu;
	var gameOverSndInputText:PsychUIInputText;
	var gameOverLoopInputText:PsychUIInputText;
	var gameOverRetryInputText:PsychUIInputText;
	var noRGBCheckBox:PsychUICheckBox;
	var noteTextureInputText:PsychUIInputText;
	var noteSplashesInputText:PsychUIInputText;
	var maniaStepper:PsychUINumericStepper;
	function addDataTab()
	{
		var tab_group = mainBox.getTab('Data').menu;
		var objX = 10;
		var objY = 25;
		gameOverCharDropDown = new PsychUIDropDownMenu(objX, objY, [''], function(id:Int, character:String)
		{
			PlayState.SONG.gameOverChar = character;
			if(character.length < 1) Reflect.deleteField(PlayState.SONG, 'gameOverChar');
			trace('selected $character');
		});

		objY += 40;
		gameOverSndInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		gameOverSndInputText.onChange = function(old:String, cur:String)
		{
			PlayState.SONG.gameOverSound = cur;
			if(cur.trim().length < 1) Reflect.deleteField(PlayState.SONG, 'gameOverSound');
		}
		objY += 40;
		gameOverLoopInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		gameOverLoopInputText.onChange = function(old:String, cur:String)
		{
			PlayState.SONG.gameOverLoop = cur;
			if(cur.trim().length < 1) Reflect.deleteField(PlayState.SONG, 'gameOverLoop');
		}
		objY += 40;
		gameOverRetryInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		gameOverRetryInputText.onChange = function(old:String, cur:String)
		{
			PlayState.SONG.gameOverEnd = cur;
			if(cur.trim().length < 1) Reflect.deleteField(PlayState.SONG, 'gameOverEnd');
		}

		objY += 35;
		noRGBCheckBox = new PsychUICheckBox(objX, objY, 'Disable Note RGB', 140, updateNotesRGB);
		maniaStepper = new PsychUINumericStepper(objX + 180, objY,  1, Math.max(4, GRID_COLUMNS_PER_PLAYER), 4, 16, 0);
		maniaStepper.onValueChange = function()
		{
			if(PlayState.SONG == null) return;
			var newCols:Int = Std.int(Math.max(4, Math.round(maniaStepper.value)));
			var oldCols:Int = GRID_COLUMNS_PER_PLAYER;

			if (oldCols != newCols) {
				// 重新映射所有音符的列索引
				var newTotal:Int = newCols * GRID_PLAYERS;
				for (section in PlayState.SONG.notes) {
					for (note in section.sectionNotes) {
						if (note == null) continue;
						var data:Int = Std.int(note[1]);
						var player = Math.floor(data / oldCols);
						var col = data % oldCols;
						var newData = player * newCols + Std.int(Math.min(col, newCols - 1));
						// 保证不超出总列数
						if (newData >= newTotal) newData = newTotal - 1;
						if (newData < 0) newData = 0;
						note[1] = newData;
					}
				}
			}

			Reflect.setField(PlayState.SONG, 'mania', newCols - 1);
			Reflect.setField(PlayState.SONG, 'keyCount', newCols);
			Reflect.setField(PlayState.SONG, 'keycount', newCols);
			GRID_COLUMNS_PER_PLAYER = newCols;

			rebuildChartLayout();   // 重建网格与界面元素
			prepareReload();        // 重新加载音符并刷新显示
			showOutput('Mania set to $newCols keys');
		};
		
		objY += 40;
		noteTextureInputText = new PsychUIInputText(objX, objY, 120, '');
		noteTextureInputText.unfocus = function()
		{
			var changed:Bool = false;
			if(PlayState.SONG.arrowSkin != noteTextureInputText.text) changed = true;
			PlayState.SONG.arrowSkin = noteTextureInputText.text.trim();
			if(PlayState.SONG.arrowSkin.trim().length < 1) PlayState.SONG.arrowSkin = null;

			if(changed)
			{
				var textureLoad:String = 'images/${noteTextureInputText.text}.png';
				if(Paths.fileExists(textureLoad, IMAGE) || noteTextureInputText.text.trim() == '')
				{
					for (note in notes)
					{
						if(note == null) continue;
						note.reloadNote(note.texture);
		
						if(note.width > note.height)
							note.setGraphicSize(GRID_SIZE);
						else
							note.setGraphicSize(0, GRID_SIZE);
		
						note.updateHitbox();
					}
					if(noteTextureInputText.text.trim().length > 0) showOutput('Reloaded notes to: "$textureLoad"');
					else showOutput('Reloaded notes to default texture');
					
				}
				else showOutput('ERROR: "$textureLoad" not found.', true);
			}
		};

		noteSplashesInputText = new PsychUIInputText(objX + 140, objY, 120, '');
		noteSplashesInputText.onChange = function(old:String, cur:String)
		{
			PlayState.SONG.splashSkin = cur;
			if(cur.trim().length < 1) PlayState.SONG.splashSkin = null;
		}
	
		tab_group.add(new FlxText(gameOverCharDropDown.x, gameOverCharDropDown.y - 15, 120, 'Game Over Character:'));
		tab_group.add(new FlxText(gameOverSndInputText.x, gameOverSndInputText.y - 15, 180, 'Game Over Death Sound (sounds/):'));
		tab_group.add(new FlxText(maniaStepper.x, maniaStepper.y - 15, 120, 'Mania Keys (min 4):'));
		tab_group.add(new FlxText(gameOverLoopInputText.x, gameOverLoopInputText.y - 15, 180, 'Game Over Loop Music (music/):'));
		tab_group.add(new FlxText(gameOverRetryInputText.x, gameOverRetryInputText.y - 15, 180, 'Game Over Retry Music (music/):'));
		tab_group.add(gameOverSndInputText);
		tab_group.add(gameOverLoopInputText);
		tab_group.add(gameOverRetryInputText);
		tab_group.add(noRGBCheckBox);
		tab_group.add(maniaStepper);

		tab_group.add(new FlxText(noteTextureInputText.x, noteTextureInputText.y - 15, 100, 'Note Texture:'));
		tab_group.add(new FlxText(noteSplashesInputText.x, noteSplashesInputText.y - 15, 120, 'Note Splashes Texture:'));
		tab_group.add(noteTextureInputText);
		tab_group.add(noteSplashesInputText);

		tab_group.add(gameOverCharDropDown); //lowest priority to display properly
	}

	var eventDropDown:PsychUIDropDownMenu;
	var value1InputText:PsychUIInputText;
	var value2InputText:PsychUIInputText;
	var selectedEventText:FlxText;
	var eventDescriptionText:FlxText;

	var eventsList:Array<Array<String>>;
	var curEventSelected:Int = 0;
	function addEventsTab()
	{
		var tab_group = mainBox.getTab('Events').menu;
		var objX = 10;
		var objY = 25;

		eventDropDown = new PsychUIDropDownMenu(objX, objY, [], function(id:Int, character:String)
		{
			var eventSelected:Array<String> = eventsList[id];
			var eventName:String = eventSelected[0];
			var description:String = eventSelected[1];
			eventDescriptionText.text = description;
			if(selectedNotes.length > 1)
			{
				for (note in selectedNotes)
				{
					if(note == null || !note.isEvent) continue;

					var event:EventMetaNote = cast (note, EventMetaNote);
					event.events[event.events.length - 1][0] = eventName;
					event.updateEventText();
				}
			}
			else if(selectedNotes.length == 1 && selectedNotes[0].isEvent)
			{
				var event:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
				event.events[Std.int(FlxMath.bound(curEventSelected, 0, event.events.length - 1))][0] = eventName;
				event.updateEventText();
			}
		});

		function genericEventButton(func:EventMetaNote->Void)
		{
			if(selectedNotes.length == 1)
			{
				if(selectedNotes[0].isEvent)
				{
					var event:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
					func(event);
					updateSelectedEventText();
				}
				else showOutput('Note selected must be an Event!', true);
			}
			else showOutput('You must select a single event to press this button.', true);
		}

		var objX2 = 140;
		var removeButton:PsychUIButton = new PsychUIButton(objX2, objY, '-', function()
		{
			genericEventButton(function(event:EventMetaNote)
			{
				if(event.events.length > 1)
				{
					var selectedEvent = event.events[curEventSelected];
					if(selectedEvent != null)
					{
						event.events.remove(selectedEvent);
						event.updateEventText();
						curEventSelected--;
					}
					else showOutput('No event is selected when you deleted it?? Weird.', true);
				}
				else
				{
					selectedNotes.remove(event);
					events.remove(event);
					curRenderedNotes.remove(event, true);
					addUndoAction(DELETE_NOTE, {events: [event]});
				}
			});
		}, 20);
		var addButton:PsychUIButton = new PsychUIButton(objX2 + 30, objY, '+', function()
		{
			genericEventButton(function(event:EventMetaNote)
			{
				event.events.push([eventsList[Std.int(Math.max(eventDropDown.selectedIndex, 0))][0], value1InputText.text, value2InputText.text]);
				event.updateEventText();
				curEventSelected++;
			});
		}, 20);
		var leftButton:PsychUIButton = new PsychUIButton(objX2 + 80, objY, '<', function()
		{
			genericEventButton(function(event:EventMetaNote) curEventSelected = FlxMath.wrap(curEventSelected - 1, 0, event.events.length - 1));
		}, 20);
		var rightButton:PsychUIButton = new PsychUIButton(objX2 + 110, objY, '>', function()
		{
			genericEventButton(function(event:EventMetaNote) curEventSelected = FlxMath.wrap(curEventSelected + 1, 0, event.events.length - 1));
		}, 20);
		removeButton.normalStyle.bgColor = FlxColor.RED;
		removeButton.normalStyle.textColor = FlxColor.WHITE;
		addButton.normalStyle.bgColor = FlxColor.GREEN;
		addButton.normalStyle.textColor = FlxColor.WHITE;

		selectedEventText = new FlxText(150, objY + 30, 150, '');
		selectedEventText.visible = false;

		function changeEventsValue(str:String, n:Int)
		{
			if(selectedNotes.length > 1)
			{
				for (note in selectedNotes)
				{
					if(note == null || !note.isEvent) continue;

					var event:EventMetaNote = cast (note, EventMetaNote);
					event.events[event.events.length - 1][n] = str;
					event.updateEventText();
				}
			}
			else if(selectedNotes.length == 1 && selectedNotes[0].isEvent)
			{
				var event:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
				event.events[Std.int(FlxMath.bound(curEventSelected, 0, event.events.length - 1))][n] = str;
				event.updateEventText();
			}
		}

		objY += 70;
		value1InputText = new PsychUIInputText(objX, objY, 120, '', 8);
		value1InputText.onChange = function(old:String, cur:String) changeEventsValue(cur, 1);
		value2InputText = new PsychUIInputText(objX + 150, objY, 120, '', 8);
		value2InputText.onChange = function(old:String, cur:String) changeEventsValue(cur, 2);

		objY += 40;
		eventDescriptionText = new FlxText(objX, objY, 280, defaultEvents[0][1]);

		tab_group.add(new FlxText(eventDropDown.x, eventDropDown.y - 15, 80, 'Event:'));
		tab_group.add(new FlxText(value1InputText.x, value1InputText.y - 15, 80, 'Value 1:'));
		tab_group.add(new FlxText(value2InputText.x, value2InputText.y - 15, 80, 'Value 2:'));

		tab_group.add(removeButton);
		tab_group.add(addButton);
		tab_group.add(leftButton);
		tab_group.add(rightButton);
		tab_group.add(selectedEventText);

		tab_group.add(value1InputText);
		tab_group.add(value2InputText);
		tab_group.add(eventDescriptionText);
		
		tab_group.add(eventDropDown); //lowest priority to display properly
	}

	var susLengthLastVal:Float = 0; //used for multiple notes selected
	var susLengthStepper:PsychUINumericStepper;
	var strumTimeStepper:PsychUINumericStepper;
	var noteTypeDropDown:PsychUIDropDownMenu;
	var noteTypes:Array<String>;
	function addNoteTab()
	{
		var tab_group = mainBox.getTab('Note').menu;
		var objX = 10;
		var objY = 25;

		susLengthStepper = new PsychUINumericStepper(objX, objY, Conductor.stepCrochet / 2, 0, 0, Conductor.stepCrochet * 128, 1, 80);
		susLengthStepper.onValueChange = function()
		{
			var halfStep:Float = (Conductor.stepCrochet / 2);
			trace(halfStep, susLengthStepper.value);
			var val:Float = Math.round(susLengthStepper.value / halfStep) * halfStep;
			susLengthStepper.value = val;
			if(susLengthLastVal != susLengthStepper.value)
			{
				if(selectedNotes.length > 1)
				{
					for (note in selectedNotes)
					{
						if(note == null && !note.isEvent) continue;
						note.setSustainLength(note.sustainLength + (susLengthStepper.value - susLengthLastVal), Conductor.stepCrochet, curZoom);
					}
				}
				else if(selectedNotes.length == 1) selectedNotes[0].setSustainLength(susLengthStepper.value, Conductor.stepCrochet, curZoom);
				susLengthLastVal = susLengthStepper.value;
			}
		};

		objY += 40;
		strumTimeStepper = new PsychUINumericStepper(objX, objY, Conductor.stepCrochet, 0, -5000, Math.POSITIVE_INFINITY, 3, 120);
		strumTimeStepper.onValueChange = function()
		{
			if(selectedNotes.length < 1) return;

			var firstTime:Float = selectedNotes[0].strumTime;
			for (note in selectedNotes)
			{
				if(note == null) continue;

				note.setStrumTime(Math.max(-5000, strumTimeStepper.value + (note.strumTime - firstTime)));
				positionNoteYOnTime(note, curSec);

				if(note.isEvent)
				{
					cast (note, EventMetaNote).updateEventText();
				}
			}
			softReloadNotes();
		};
		
		objY += 40;
		noteTypeDropDown = new PsychUIDropDownMenu(objX, objY, [], function(id:Int, changeToType:String)
		{
			var newSelected:Array<MetaNote> = [];
			var typeSelected:String = noteTypes[id].trim();
			for (note in selectedNotes)
			{
				if(note == null || note.isEvent) continue;

				if(typeSelected != null && typeSelected.length > 0)
					note.songData[3] = typeSelected;
				else
					note.songData.remove(note.songData[3]);

				var id:Int = notes.indexOf(note);
				if(id > -1)
				{
					notes[id] = createNote(note.songData, curSec);
					actionReplaceNotes(note, notes[id]);
					newSelected.push(notes[id]);
					note.destroy();
				}
			}
			selectedNotes = newSelected;
			softReloadNotes();
		}, 150);
		
		tab_group.add(new FlxText(susLengthStepper.x, susLengthStepper.y - 15, 80, 'Sustain length:'));
		tab_group.add(new FlxText(strumTimeStepper.x, strumTimeStepper.y - 15, 100, 'Note Hit time (ms):'));
		tab_group.add(new FlxText(noteTypeDropDown.x, noteTypeDropDown.y - 15, 80, 'Note Type:'));
		tab_group.add(susLengthStepper);
		tab_group.add(strumTimeStepper);
		tab_group.add(noteTypeDropDown);
	}

	var mustHitCheckBox:PsychUICheckBox;
	var gfSectionCheckBox:PsychUICheckBox;
	var altAnimSectionCheckBox:PsychUICheckBox;

	var changeBpmCheckBox:PsychUICheckBox;
	var changeBpmStepper:PsychUINumericStepper;
	var beatsPerSecStepper:PsychUINumericStepper;

	function addSectionTab()
	{
		var affectNotes:PsychUICheckBox = null;
		var affectEvents:PsychUICheckBox = null;
		var copyLastSecStepper:PsychUINumericStepper = null;
		var tab_group = mainBox.getTab('Section').menu;
		var objX = 10;
		var objY = 10;
		function copyNotesOnSection(?secOff:Int = 0, ?showMessage:Bool = true) //Used on "Copy Section" and "Copy Last Section" buttons
		{
			var curSectionTime:Null<Float> = cachedSectionTimes[curSec - secOff];
			if(curSectionTime == null)
			{
				//showOutput('ERROR: Unknown section??', true);
				return;
			}

			var nextSectionTime:Null<Float> = cachedSectionTimes[curSec - secOff + 1];
			if(nextSectionTime == null) Math.POSITIVE_INFINITY;

			var notesCopyNum:Int = 0;
			if(affectNotes.checked)
			{
				copiedNotes = [];
				for (note in notes)
				{
					if(note.strumTime >= curSectionTime && note.strumTime < nextSectionTime)
					{
						var dataCopy:Array<Dynamic> = makeNoteDataCopy(note.songData, false);
						dataCopy[0] = note.strumTime - curSectionTime;
						copiedNotes.push(dataCopy);
						notesCopyNum++;
					}
				}
			}

			var eventsCopyNum:Int = 0;
			if(affectEvents.checked)
			{
				copiedEvents = [];
				for (event in events)
				{
					if(event.strumTime >= curSectionTime && event.strumTime < nextSectionTime)
					{
						var dataCopy:Array<Dynamic> = makeNoteDataCopy(event.songData, true);
						dataCopy[0] = event.strumTime - curSectionTime;
						copiedEvents.push(dataCopy);
						eventsCopyNum++;
					}
				}
			}

			if(showMessage)
			{
				if(notesCopyNum == 0 && eventsCopyNum == 0)
				{
					showOutput('Nothing to copy!', true);
					return;
				}

				var str:String = '';
				if(notesCopyNum > 0) str += 'Notes Copied: $notesCopyNum';
				if(eventsCopyNum > 0)
				{
					if(str.length > 0) str += '\n';
					str += 'Events Copied: $eventsCopyNum';
				}
	
				if(str.length > 0) showOutput(str);
			}
		}

		mustHitCheckBox = new PsychUICheckBox(objX, objY, 'Must Hit Sec.', 70, function()
		{
			var sec = getCurChartSection();
			if(sec != null) sec.mustHitSection = mustHitCheckBox.checked;
			updateHeads(true);
		});
		gfSectionCheckBox = new PsychUICheckBox(objX + 100, objY, 'GF Section', 70, function()
		{
			var sec = getCurChartSection();
			if(sec != null) sec.gfSection = gfSectionCheckBox.checked;
			updateHeads(true);
		});
		altAnimSectionCheckBox = new PsychUICheckBox(objX + 200, objY, 'Alt Anim', 70, function()
		{
			var sec = getCurChartSection();
			if(sec != null) sec.altAnim = altAnimSectionCheckBox.checked;
		});

		objY += 40;
		changeBpmCheckBox = new PsychUICheckBox(objX, objY, 'Change BPM', 80, function()
		{
			var sec = getCurChartSection();
			if(sec != null)
			{
				var oldTimes:Array<Float> = cachedSectionTimes.copy();
				sec.changeBPM = changeBpmCheckBox.checked;
				if(!Reflect.hasField(sec, 'bpm')) sec.bpm = changeBpmStepper.value;
				adaptNotesToNewTimes(oldTimes);
			}
		});

		objY += 25;
		changeBpmStepper = new PsychUINumericStepper(objX, objY, 1, 0, 1, 400, 3);
		changeBpmStepper.onValueChange = function()
		{
			var sec = getCurChartSection();
			if(sec != null)
			{
				var oldTimes:Array<Float> = cachedSectionTimes.copy();
				sec.bpm = changeBpmStepper.value;
				sec.changeBPM = true;
				changeBpmCheckBox.checked = true;
				adaptNotesToNewTimes(oldTimes);
			}
		};

		beatsPerSecStepper = new PsychUINumericStepper(objX + 150, objY, 1, 4, 1, 16, 2);
		beatsPerSecStepper.onValueChange = function()
		{
			beatsPerSecStepper.value = Math.round(beatsPerSecStepper.value * 4) / 4;
			var sec = getCurChartSection();
			if(sec != null)
			{
				var oldTimes:Array<Float> = cachedSectionTimes.copy();
				sec.sectionBeats = beatsPerSecStepper.value;
				adaptNotesToNewTimes(oldTimes);
			}
		};

		objY += 40;
		var copyButton:PsychUIButton = new PsychUIButton(objX, objY, 'Copy Section', () -> copyNotesOnSection());
		var pasteButton:PsychUIButton = new PsychUIButton(objX + 100, objY, 'Paste Section', function()
		{
			pasteCopiedNotesToSection(affectNotes.checked, affectEvents.checked);
		});
		var clearButton:PsychUIButton = new PsychUIButton(objX + 200, objY, 'Clear', function()
		{
			for (note in curRenderedNotes)
			{
				if(note == null) continue;

				if(!note.isEvent && affectNotes.checked)
					notes.remove(note);
				if(note.isEvent && affectEvents.checked)
					events.remove(cast (note, EventMetaNote));

				selectedNotes.remove(note);
			}
			softReloadNotes(true);
		});
		clearButton.normalStyle.bgColor = FlxColor.RED;
		clearButton.normalStyle.textColor = FlxColor.WHITE;

		objY += 25;
		affectNotes = new PsychUICheckBox(objX, objY, 'Notes', 60);
		affectNotes.checked = true;
		affectEvents = new PsychUICheckBox(objX + 100, objY, 'Events', 60);

		objY += 32;
		var copyLastSecButton:PsychUIButton = new PsychUIButton(objX, objY, 'Copy Last Section', function()
		{
			var lastCopiedNotes = copiedNotes;
			var lastCopiedEvents = copiedEvents;
			copyNotesOnSection(Std.int(copyLastSecStepper.value), false);
			pasteCopiedNotesToSection(affectNotes.checked, affectEvents.checked);
			copiedNotes = lastCopiedNotes;
			copiedEvents = lastCopiedEvents;
		});
		copyLastSecButton.resize(80, 26);
		copyLastSecStepper = new PsychUINumericStepper(objX + 110, objY + 2, 1, 1, -999, 999, 0);
		
		objY += 40;
		var swapSectionButton:PsychUIButton = new PsychUIButton(objX, objY, 'Swap Section', function()
		{
			var maxData:Int = GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS;
			for (note in curRenderedNotes)
			{
				if(note != null && !note.isEvent)
				{
					var data:Int = note.songData[1] + GRID_COLUMNS_PER_PLAYER;
					if(data >= maxData) data -= maxData;
					note.changeNoteData(data);
					positionNoteXByData(note);
				}
			}
			softReloadNotes(true);
		});
		var duetSectionButton:PsychUIButton = new PsychUIButton(objX + 100, objY, 'Duet Section', function()
		{
			var side:Int = -1;
			for (note in curRenderedNotes.members)
			{
				if(note == null || note.isEvent) continue;

				//First figure out if there are notes on more than one player's sides to cancel operation early
				if(side > -1)
				{
					if(Math.floor(note.songData[1] / GRID_COLUMNS_PER_PLAYER) != side)
					{
						showOutput('You cannot press this button with notes on more than one side.');
						return;
					}
				}
				else side = Math.floor(note.songData[1] / GRID_COLUMNS_PER_PLAYER);
			}

			var pushedNotes:Array<MetaNote> = [];
			for (note in curRenderedNotes.members)
			{
				if(note == null || note.isEvent) continue;

				for (i in 0...GRID_PLAYERS)
				{
					if(i == side) continue;

					var songDataCopy:Array<Dynamic> = note.songData.copy();
					songDataCopy[1] = note.noteData + i * GRID_COLUMNS_PER_PLAYER;
					var newNote = createNote(songDataCopy);
					notes.push(newNote);
					pushedNotes.push(newNote);
				}
			}
			notes.sort(PlayState.sortByTime);
			softReloadNotes(true);
			
			addUndoAction(ADD_NOTE, {notes: pushedNotes});
		});
		var mirrorNotesButton:PsychUIButton = new PsychUIButton(objX + 200, objY, 'Mirror Notes', function()
		{
			var maxData:Int = GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS;
			for (note in curRenderedNotes)
			{
				if(note == null || note.isEvent) continue;

				var data:Int = Std.int(note.songData[1]);
				note.changeNoteData((Math.floor(data / GRID_COLUMNS_PER_PLAYER) * GRID_COLUMNS_PER_PLAYER) + GRID_COLUMNS_PER_PLAYER - note.noteData - 1);
				positionNoteXByData(note);
			}
			softReloadNotes(true);
		});

		tab_group.add(mustHitCheckBox);
		tab_group.add(gfSectionCheckBox);
		tab_group.add(altAnimSectionCheckBox);

		tab_group.add(new FlxText(beatsPerSecStepper.x, beatsPerSecStepper.y - 15, 100, 'Beats per Section:'));
		tab_group.add(changeBpmCheckBox);
		tab_group.add(changeBpmStepper);
		tab_group.add(beatsPerSecStepper);
		
		tab_group.add(copyButton);
		tab_group.add(pasteButton);
		tab_group.add(clearButton);
		tab_group.add(affectNotes);
		tab_group.add(affectEvents);

		tab_group.add(copyLastSecButton);
		tab_group.add(copyLastSecStepper);

		tab_group.add(swapSectionButton);
		tab_group.add(duetSectionButton);
		tab_group.add(mirrorNotesButton);
	}

	function reloadNotesDropdowns()
	{
		// Event drop down
		if(eventDropDown != null)
		{
			eventsList = [];
			var eventFiles:Array<String> = loadFileList('custom_events/', ['.txt']);
			for (file in eventFiles)
			{
				var desc:String = Paths.getTextFromFile('custom_events/$file.txt');
				eventsList.push([file, desc]);
			}

			for (id => event in defaultEvents)
				if(!eventsList.contains(event))
					eventsList.insert(id, event);
			
			var displayEventsList:Array<String> = [];
			for (id => data in eventsList)
			{
				if(id > 0)
					displayEventsList[id] = '$id. ${data[0]}';
				else
					displayEventsList.push('');
			}

			var lastSelected:String = eventDropDown.selectedLabel;
			eventDropDown.list = displayEventsList;
			eventDropDown.selectedLabel = lastSelected;
		}

		// Note type drop down
		if(noteTypeDropDown != null)
		{
			var exts:Array<String> = ['.txt'];
			#if LUA_ALLOWED exts.push('.lua'); #end
			#if HSCRIPT_ALLOWED exts.push('.hx'); #end
			noteTypes = loadFileList('custom_notetypes/', exts);
			for (id => noteType in Note.defaultNoteTypes)
				if(!noteTypes.contains(noteType))
					noteTypes.insert(id, noteType);

			if(Song.chartPath != null && Song.chartPath.length > 0)
			{
				var parentFolder:String = Song.chartPath.replace('\\', '/');
				parentFolder = parentFolder.substr(0, Song.chartPath.lastIndexOf('/')+1);
				var notetypeFile:Array<String> = CoolUtil.coolTextFile(parentFolder + 'notetypes.txt');
				if(notetypeFile.length > 0)
				{
					for (ntTyp in notetypeFile)
					{
						var name:String = ntTyp.trim();
						if(!noteTypes.contains(name))
							noteTypes.push(name);
					}
				}
			}
			
			var displayNoteTypes:Array<String> = noteTypes.copy();
			for (id => key in displayNoteTypes)
			{
				if(id == 0) continue;
				displayNoteTypes[id] = '$id. $key';
			}
			
			var lastSelected:String = noteTypeDropDown.selectedLabel;
			noteTypeDropDown.list = displayNoteTypes;
			noteTypeDropDown.selectedLabel = lastSelected;
		}
	}

	function pasteCopiedNotesToSection(?canCopyNotes:Bool = true, ?canCopyEvents:Bool = true, ?showMessage:Bool = true) //Used on "Paste Section" and "Copy Last Section" buttons
	{
		var curSectionTime:Null<Float> = cachedSectionTimes[curSec];
		if(curSectionTime == null)
		{
			showOutput('ERROR: Unknown section??', true);
			return [];
		}

		var pushedNotes:Array<MetaNote> = [];
		var nts:Array<MetaNote> = [];
		var evs:Array<EventMetaNote> = [];
		if(canCopyNotes && copiedNotes.length > 0)
		{
			for (note in copiedNotes)
			{
				if(note == null) continue;
				var dataCopy:Array<Dynamic> = makeNoteDataCopy(note, false);
				dataCopy[0] += curSectionTime;

				var createdNote = createNote(dataCopy, curSec);
				notes.push(createdNote);
				pushedNotes.push(createdNote);
				nts.push(createdNote);
			}
			notes.sort(PlayState.sortByTime);
		}

		if(canCopyEvents && copiedEvents.length > 0)
		{
			for (event in copiedEvents)
			{
				if(event == null) continue;
				var dataCopy:Array<Dynamic> = makeNoteDataCopy(event, true);
				dataCopy[0] += curSectionTime;

				var createdEvent = createEvent(dataCopy);
				events.push(createdEvent);
				pushedNotes.push(createdEvent);
				evs.push(createdEvent);
			}
			events.sort(PlayState.sortByTime);
		}
		loadSection();
		
		if(showMessage)
		{
			if(nts.length == 0 && evs.length == 0)
			{
				showOutput('Nothing to paste!', true);
				return [];
			}

			var str:String = '';
			if(nts.length > 0) str += 'Notes Added: ${nts.length}';
			if(evs.length > 0)
			{
				if(str.length > 0) str += '\n';
				str += 'Events Added: ${evs.length}';
			}

			if(str.length > 0) showOutput(str);
		}
		addUndoAction(ADD_NOTE, {notes: nts, events: evs});
		return pushedNotes;
	}

	var songNameInputText:PsychUIInputText;
	var allowVocalsCheckBox:PsychUICheckBox;

	var bpmStepper:PsychUINumericStepper;
	var scrollSpeedStepper:PsychUINumericStepper;
	var audioOffsetStepper:PsychUINumericStepper;

	var stageDropDown:PsychUIDropDownMenu;
	var playerDropDown:PsychUIDropDownMenu;
	var opponentDropDown:PsychUIDropDownMenu;
	var girlfriendDropDown:PsychUIDropDownMenu;
	
	function addSongTab()
	{
		var tab_group = mainBox.getTab('Song').menu;
		var objX = 10;
		var objY = 25;

		songNameInputText = new PsychUIInputText(objX, objY, 100, 'None', 8);
		songNameInputText.onChange = function(old:String, cur:String) PlayState.SONG.song = cur;

		allowVocalsCheckBox = new PsychUICheckBox(objX, objY + 20, 'Allow Vocals', 80, function()
		{
			PlayState.SONG.needsVoices = allowVocalsCheckBox.checked;
			loadMusic();
		});
		var reloadAudioButton:PsychUIButton = new PsychUIButton(objX + 120, objY, 'Reload Audio', function() loadMusic(true), 80);

		#if mac
		var reloadJsonButton:PsychUIButton = new PsychUIButton(objX + 205, objY, 'Reload JSON', function()
		{
			var cur = Paths.formatToSongPath(songNameInputText.text);
			var curdiff = Highscore.formatSong(cur, PlayState.storyDifficulty);
			var diff = false;
			var loadedChart:SwagSong = try {
				diff = true;
				Song.getChart(curdiff, cur);
			} catch (e) {
				diff = false;
				Song.getChart(cur, cur);
			}
			if(loadedChart == null || !Reflect.hasField(loadedChart, 'song')) //Check if chart is ACTUALLY a chart and valid
			{
				showOutput('Error: File loaded is not a Psych Engine/FNF 0.2.x.x chart.', true);
				return;
			}

			var func:Void->Void = function()
			{
				loadChart(loadedChart);
				Song.chartPath = diff ? curdiff : cur;
				reloadNotesDropdowns();
				prepareReload();
				showOutput('Opened chart "${diff ? curdiff : cur}" successfully!');
			}
					
			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
			else func();
		}, 80);
		#end

		objY += 65;
		//(x:Float = 0, y:Float = 0, step:Float = 1, defValue:Float = 0, min:Float = -999, max:Float = 999, decimals:Int = 0, ?wid:Int = 60, ?isPercent:Bool = false)
		bpmStepper = new PsychUINumericStepper(objX, objY, 1, 1, 1, 400, 3);
		bpmStepper.onValueChange = function()
		{
			var oldTimes:Array<Float> = cachedSectionTimes.copy();
			PlayState.SONG.bpm = bpmStepper.value;
			adaptNotesToNewTimes(oldTimes);
		};

		scrollSpeedStepper = new PsychUINumericStepper(objX + 90, objY, 0.1, 1, 0.1, 10, 2);
		scrollSpeedStepper.onValueChange = function() PlayState.SONG.speed = scrollSpeedStepper.value;

		audioOffsetStepper = new PsychUINumericStepper(objX + 180, objY, 1, 0, -500, 500, 0);
		audioOffsetStepper.onValueChange = function()
		{
			PlayState.SONG.offset = audioOffsetStepper.value;
			Conductor.offset = audioOffsetStepper.value;
			updateWaveform();
		};

		tab_group.add(new FlxText(songNameInputText.x, songNameInputText.y - 15, 80, 'Song Name:'));
		tab_group.add(songNameInputText);
		tab_group.add(allowVocalsCheckBox);
		tab_group.add(reloadAudioButton);
		#if mac
		tab_group.add(reloadJsonButton);
		#end

		// Find characters
		var characters:Array<String> = [];
		//
		
		objY += 40;
		playerDropDown = new PsychUIDropDownMenu(objX, objY, [''], function(id:Int, character:String)
		{
			PlayState.SONG.player1 = character;
			updateJsonData();
			updateHeads(true);
			loadMusic();
			trace('selected $character');
		});
		stageDropDown = new PsychUIDropDownMenu(objX + 140, objY, [''], function(id:Int, stage:String)
		{
			PlayState.SONG.stage = stage;
			StageData.loadDirectory(PlayState.SONG);
			trace('selected $stage');
		});
		
		opponentDropDown = new PsychUIDropDownMenu(objX, objY + 40, [''], function(id:Int, character:String)
		{
			PlayState.SONG.player2 = character;
			updateJsonData();
			updateHeads(true);
			loadMusic();
			trace('selected $character');
		});
		
		girlfriendDropDown = new PsychUIDropDownMenu(objX, objY + 80, [''], function(id:Int, character:String)
		{
			PlayState.SONG.gfVersion = character;
			trace('selected $character');
		});
		
		tab_group.add(new FlxText(bpmStepper.x, bpmStepper.y - 15, 50, 'BPM:'));
		tab_group.add(new FlxText(scrollSpeedStepper.x, scrollSpeedStepper.y - 15, 80, 'Scroll Speed:'));
		tab_group.add(new FlxText(audioOffsetStepper.x, audioOffsetStepper.y - 15, 100, 'Audio Offset (ms):'));
		tab_group.add(bpmStepper);
		tab_group.add(scrollSpeedStepper);
		tab_group.add(audioOffsetStepper);

		//dropdowns
		tab_group.add(new FlxText(stageDropDown.x, stageDropDown.y - 15, 80, 'Stage:'));
		tab_group.add(new FlxText(playerDropDown.x, playerDropDown.y - 15, 80, 'Player:'));
		tab_group.add(new FlxText(opponentDropDown.x, opponentDropDown.y - 15, 80, 'Opponent:'));
		tab_group.add(new FlxText(girlfriendDropDown.x, girlfriendDropDown.y - 15, 80, 'Girlfriend:'));
		tab_group.add(stageDropDown);
		tab_group.add(girlfriendDropDown);
		tab_group.add(opponentDropDown);
		tab_group.add(playerDropDown);
	}

	function addFileTab()
	{
		var tab = upperBox.getTab('File');
		var tab_group = tab.menu;
		var btnX = tab.x - upperBox.x;
		var btnY = 1;
		var btnWid = Std.int(tab.width);

		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  New', openNewChartWizard, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Open Chart...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open(function()
			{
				try
				{
					var filePath:String = fileDialog.path.replace('\\', '/');
					var loadedChart:SwagSong = Song.parseJSON(fileDialog.data, filePath.substr(filePath.lastIndexOf('/')));
					if(loadedChart == null || !Reflect.hasField(loadedChart, 'song')) //Check if chart is ACTUALLY a chart and valid
					{
						showOutput('Error: File loaded is not a Psych Engine/FNF 0.2.x.x chart.', true);
						return;
					}

					var savedPath:String = fileDialog.path;
					var chartDir:String = filePath.substring(0, filePath.lastIndexOf('/') + 1);

					var func:Void->Void = function()
					{
						// 所有格式统一走音频向导，只对缺 Inst 弹警告；不按谱面格式特化。
						// 声明了音频行的谱面按声明定位；引擎管理的谱面目录可信任同目录音频，
						// 外部散落目录（下载目录混着多首歌）一律要求手动选 Inst / 人声。
						var managedDir:Bool = isManagedChartDirectory(filePath);
						var wizard:ChartAudioImportWizard = new ChartAudioImportWizard();
						wizard.importVocals = true; // 要不要人声由玩家在向导里决定，不看谱面 needsVoices
						wizard.allowFolderScan = managedDir;
						// 管理目录里的同名文件属于这张谱面，可以替换；外部目录绝不覆盖别人的音轨
						wizard.overwrite = managedDir;
						wizard.declaredAudioPath = getDeclaredAudio(filePath);
						applyAudioWizardPostfixes(wizard, loadedChart);
						wizard.start(chartDir, function(res:ChartAudioImportResult)
						{
							var proceed:Void->Void = function()
							{
								// 登记目录必须早于 prepareReload()。
								setChartDirectoryFromPath(filePath);
								loadChart(loadedChart);
								applyWizardAudioPaths(res);
								Song.chartPath = savedPath;
								reloadNotesDropdowns();
								prepareReload();

								var audioMsg:String = res.anyImported
									? 'audio imported (Inst:${res.instPath != null}, P1:${res.playerVocalPath != null}, P2:${res.opponentVocalPath != null})'
									: (res.hasInst ? 'audio detected in chart folder' : 'no audio');
								showOutput('Opened chart "${Song.chartPath}" successfully! ($audioMsg)'
									+ audioWizardSuffix(res));
							};
							loadChartOrWarnNoInst(loadedChart, res, proceed, managedDir);
						});
					}

					if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
					else func();
				}
				catch(e:Exception)
				{
					showOutput('Error: ${e.message}', true);
					trace(e.stack);
				}
			});
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Charts Selecter', function()
		{
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;
			openSubState(new ChartSourceSelectSubstate(function(category:String, path:String, difficulty:String, variant:String)
			{
				var normPath:String = path.replace('\\', '/');

				// VanillaSongs 的谱面要进对应内容包上下文：音轨目录 songs/<歌>-<变体>、
				// 角色/舞台等资源都靠 currentContentRoot 命中（变体优先从文件名推——
				// Erect 包的周定义没写 variant，自动反查推不出来）。其他来源一律清空，
				// 防止上一首的内容包把 inst/voices 的候选路径带偏。
				var packRoot:String = ChartSourceSelectSubstate.vanillaPackRootOf(normPath);
				Paths.setContentRoot(packRoot, (packRoot != null) ? ChartSourceSelectSubstate.vanillaVariantOf(normPath) : null);

				if (category == 'v_slice')
				{
					chartAudioCategory = category;
					Paths.currentChartCategory = category;
					Paths.currentChartDirectory = null;
					Mods.loadTopMod();
					loadVSliceChartFromFolder(normPath, difficulty, variant);
				}
				else if (category == 'assets' || category == 'mods')
				{
					// assets/mods 里的谱面：音频走标准查找链(mods→content→assets),
					// 并把谱面所在目录注册为自定义谱面目录,支持同目录 inst.ogg/voices。
					chartAudioCategory = null;
					Paths.currentChartCategory = null;
					Paths.currentChartDirectory = normPath.substring(0, normPath.lastIndexOf('/'));
					if (category == 'mods')
					{
						// 打开 mods 谱面：把"当前模组"切到该谱面所属的 mod，
						// 之后编辑器里的资源查找（图片/音频/事件）都会先查 mods/<该mod>/ 再回退。
						var modRest:String = normPath.substring('mods/'.length);
						var modSlash:Int = modRest.indexOf('/');
						Mods.currentModDirectory = (modSlash > 0) ? modRest.substring(0, modSlash) : modRest;
					}
					else Mods.loadTopMod();
					loadChartFromAnyPath(normPath);
				}
				else
				{
					chartAudioCategory = category;
					Paths.currentChartCategory = category;
					// 谱面所在目录必须登记：音轨/人声候选靠它定位，而 content 分类里的歌名
					// 不一定等于目录名（osu 用 Title、数据包用目录名之外的显示名）。
					// 数据包布局的 charts/ 由 Paths 上退一级找 song/。
					setChartDirectoryFromPath(normPath);
					Mods.loadTopMod();
					loadChartFromAnyPath(normPath);
				}
			}, function()
			{
				showOutput('Chart source selection cancelled');
			}));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Open Autosave...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			if(!FileSystem.exists('backups/'))
			{
				showOutput('The "backups" folder does not exist.', true);
				return;
			}
			
			var fileList:Array<String> = FileSystem.readDirectory('backups/').filter((file:String) -> file.endsWith('.$BACKUP_EXT'));
			if(fileList.length < 1)
			{
				showOutput('No autosave files found.', true);
				return;
			}

			fileList.sort((a:String, b:String) -> (a.toUpperCase() < b.toUpperCase()) ? 1 : -1); //Sort alphabetically descending
			var maxItems:Int = Std.int(Math.min(5, fileList.length));
			var radioGrp:PsychUIRadioGroup = new PsychUIRadioGroup(0, 0, fileList, 25, maxItems, false, 240);
			radioGrp.checked = 0;

			var hei:Float = radioGrp.height + 160;
			openSubState(new BasePrompt(420, hei, 'Choose an Autosave',
				function(state:BasePrompt) {
					upperBox.isMinimized = true;
					upperBox.bg.visible = false;

					var btn:PsychUIButton = new PsychUIButton(state.bg.x + state.bg.width - 40, state.bg.y, 'X', state.close, 40);
					btn.cameras = state.cameras;
					state.add(btn);

					radioGrp.screenCenter(X);
					radioGrp.y = state.bg.y + 80;
					radioGrp.cameras = state.cameras;
					state.add(radioGrp);

					var btn:PsychUIButton = new PsychUIButton(0, radioGrp.y + radioGrp.height + 20, 'Load', function()
					{
						var autosaveName:String = fileList[radioGrp.checked];
						var path:String = 'backups/$autosaveName';
						state.close();

						if(FileSystem.exists(path))
						{
							try
							{
								var loadedChart:SwagSong = Song.parseJSON(File.getContent(path), autosaveName, null);
								if(loadedChart == null || !Reflect.hasField(loadedChart, '__original_path'))
								{
									showOutput('Error: File loaded is not a valid Psych Engine autosave.', true);
									return;
	
								}
	
								var originalPath:String = Reflect.field(loadedChart, '__original_path');
								Reflect.deleteField(loadedChart, '__original_path');
	
								var func:Void->Void = function()
								{
									Song.chartPath = FileSystem.exists(originalPath) ? originalPath : null;
									loadChart(loadedChart);
									reloadNotesDropdowns();
									prepareReload();
	
									showOutput('Opened autosave "$autosaveName" successfully!');
								}
								
								if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
								else func();
							}
							catch(e:Exception)
							{
								showOutput('Error on loading autosave: ${e.message}', true);
							}
						}
						else showOutput('Error! Autosave file selected could not be found, huh??', true);
					});
					btn.cameras = state.cameras;
					btn.screenCenter(X);
					state.add(btn);
				}
			));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		if(SHOW_EVENT_COLUMN)
		{
			btnY += 20;
			var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Open Events...', function()
			{
				if(!fileDialog.completed) return;
				upperBox.isMinimized = true;
				upperBox.bg.visible = false;
	
				fileDialog.open(function()
				{
					try
					{
						var filePath:String = fileDialog.path.replace('\\', '/');
						var eventsFile:SwagSong = Song.parseJSON(fileDialog.data, filePath.substr(filePath.lastIndexOf('/')));
						if(eventsFile == null || Reflect.hasField(eventsFile, 'scrollSpeed') || eventsFile.events == null)
						{
							showOutput('Error: File loaded is not a Psych Engine chart/events file.', true);
							return;
						}
	
						var loadedEvents:Array<Dynamic> = eventsFile.events;
						if(loadedEvents.length < 1)
						{
							showOutput('Events file loaded is empty.', true);
							return;
						}
	
						openSubState(new BasePrompt('Events Found! Choose an action.',
							function(state:BasePrompt)
							{
								var btnY = 390;
								var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Replace All', function()
								{
									for (event in events)
									{
										if(event != null)
										{
											event.destroy();
											selectedNotes.remove(event);
										}
									}
									undoActions = [];
									events = [];
	
									for (event in loadedEvents)
										events.push(createEvent(event));
	
									softReloadNotes();
									state.close();
									showOutput('Events loaded successfully!');
								});
								btn.normalStyle.bgColor = FlxColor.RED;
								btn.normalStyle.textColor = FlxColor.WHITE;
								btn.screenCenter(X);
								btn.x -= 125;
								btn.cameras = state.cameras;
								state.add(btn);
								
								var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Add', function()
								{
									for (event in loadedEvents)
										events.push(createEvent(event));
	
									softReloadNotes();
									state.close();
									showOutput('Events added successfully!');
								});
								btn.screenCenter(X);
								btn.cameras = state.cameras;
								state.add(btn);
						
								var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Cancel', state.close);
								btn.screenCenter(X);
								btn.x += 125;
								btn.cameras = state.cameras;
								state.add(btn);
							}
						));
					}
					catch(e:Exception)
					{
						showOutput('Error: ${e.message}', true);
						trace(e.stack);
					}
				});
			}, btnWid);
			btn.text.alignment = LEFT;
			tab_group.add(btn);
		}

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			saveChart();
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save as...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			saveChart(false);
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save (Legacy)', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			saveChart(true, true);
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save as (Legacy)...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			saveChart(false, true);
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		if(SHOW_EVENT_COLUMN)
		{
			btnY += 20;
			var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save Events...', function()
			{
				if(!fileDialog.completed) return;
				upperBox.isMinimized = true;

				// 变体谱面的事件属于 events-<变体>.json —— 固定写 events.json 会把 pico/erect 的事件
				// 灌进 base 那份，直接把别的变体的时间轴覆盖掉。
				var suffix:String = resolveEventsSuffix();
				var fileName:String = (suffix != null) ? 'events-$suffix.json' : 'events.json';

				// 存事件栏里看到的那份（含外置并进来的），不取 SONG.events —— 后者已经剔掉了外置事件
				var eventsToSave:Array<Dynamic> = [];
				var inlineCount:Int = 0;
				for (event in events)
				{
					if (event == null) continue;
					eventsToSave.push(event.songData);
					if (!externalEventData.contains(event.songData)) inlineCount++;
				}
				eventsToSave.sort(PlayState.sortByTime);

				// 谱面内嵌事件会和外置文件一起触发：不提示的话用户很容易在这里存出一份重复
				if (inlineCount > 0)
					showOutput('Warning: this chart also has $inlineCount embedded event(s) - they will fire in addition to $fileName.', true);

				fileDialog.save(fileName, PsychJsonPrinter.print({events: eventsToSave, format: 'psych_v1'}, ['events']),
					function() showOutput('Events saved successfully to: ${fileDialog.path}'), null,
					function() showOutput('Error on saving events!', true));
			}, btnWid);
			btn.text.alignment = LEFT;
			tab_group.add(btn);
		}

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Reload Chart', function()
		{
			var func:Void->Void = function()
			{
				if(Song.chartPath == null)
				{
					showOutput('You must save/load a Chart first to Reload it!', true);
					return;
				}
	
				if(FileSystem.exists(Song.chartPath))
				{
					try
					{
						var reloadedChart:SwagSong = Song.parseJSON(File.getContent(Song.chartPath));
						loadChart(reloadedChart);
						reloadNotesDropdowns();
						prepareReload();
						showOutput('Chart reloaded successfully!');
					}
					catch(e:Exception)
					{
						showOutput('Error: ${e.message}', true);
						trace(e.stack);
					}
				}
				else showOutput('You must save/load a Chart first to Reload it!', true);
			}

			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress will be lost', func));
			else func();
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
		
		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save (V-Slice)...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.openDirectory('Save V-Slice Chart/Metadata JSONs', function()
			{
				try
				{
					var path:String = fileDialog.path.replace('\\', '/');

					var chartName:String = Paths.formatToSongPath(PlayState.SONG.song) + '.json';
					chartName = chartName.substring(chartName.lastIndexOf('/')+1, chartName.lastIndexOf('.'));

					var chartFile:String = '$path/$chartName-chart.json';
					var metadataFile:String = '$path/$chartName-metadata.json';

					updateChartData();
					var pack:VSlicePackage = VSlice.export(PlayState.SONG);

					ClientPrefs.toggleVolumeKeys(false);
					openSubState(new BasePrompt('Metadata',
						function(state:BasePrompt)
						{
							var btnX = 640;
							var btnY = 400;
							var btn:PsychUIButton = new PsychUIButton(btnX, btnY, 'Save', function()
							{
								overwriteSavedSomething = false;
								overwriteCheck(chartFile, '$chartName-chart.json', PsychJsonPrinter.print(pack.chart, ['events', 'notes', 'scrollSpeed']), function()
								{
									overwriteCheck(metadataFile, '$chartName-metadata.json', PsychJsonPrinter.print(pack.metadata, ['characters', 'difficulties', 'timeChanges']), function()
									{
										if(overwriteSavedSomething)
											showOutput('Files saved successfully to: $path!');
									});
								});
								state.close();
							});
							btn.normalStyle.bgColor = FlxColor.GREEN;
							btn.normalStyle.textColor = FlxColor.WHITE;
							btn.cameras = state.cameras;
							state.add(btn);
							
							var btn:PsychUIButton = new PsychUIButton(btnX + 100, btnY, 'Cancel', state.close);
							btn.cameras = state.cameras;
							state.add(btn);
							
							var textX = FlxG.width/2 - 155;
							var textY = 360;
							var artistInput:PsychUIInputText = new PsychUIInputText(textX, textY, 120, pack.metadata.artist, 8);
							artistInput.cameras = state.cameras;
							artistInput.onChange = function(old:String, cur:String) pack.metadata.artist = cur;

							var charterInput:PsychUIInputText = new PsychUIInputText(textX + 190, textY, 120, pack.metadata.charter, 8);
							charterInput.cameras = state.cameras;
							charterInput.onChange = function(old:String, cur:String) pack.metadata.charter = cur;
							
							var artistTxt:FlxText = new FlxText(artistInput.x, artistInput.y - 15, 100, 'Artist/Composer:');
							artistTxt.cameras = state.cameras;
							var charterTxt:FlxText = new FlxText(charterInput.x, charterInput.y - 15, 100, 'Charter:');
							charterTxt.cameras = state.cameras;
							state.add(artistTxt);
							state.add(charterTxt);
							state.add(artistInput);
							state.add(charterInput);
						}
					));

					//trace(pack.chart);
					//trace(pack.metadata);
					//trace(chartName, chartFile, metadataFile);
				}
				catch(e:Exception)
				{
					showOutput('Error: ${e.message}', true);
					trace(e.stack);
				}
			});
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Psych to V-Slice...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open('song.json', 'Open a Psych Engine Chart JSON', function()
			{
				var filePath:String = fileDialog.path.replace('\\', '/');
				var loadedChart:SwagSong = Song.parseJSON(fileDialog.data, filePath.substr(filePath.lastIndexOf('/')));
				if(loadedChart == null || !Reflect.hasField(loadedChart, 'song')) //Check if chart is ACTUALLY a chart and valid
				{
					showOutput('Error: File loaded is not a Psych Engine 0.x.x/FNF 0.2.x.x chart.', true);
					return;
				}

				var pack:VSlicePackage = VSlice.export(loadedChart);
				if(pack.chart == null || pack.metadata == null)
				{
					showOutput('Error: Chart loaded is invalid.', true);
					return;
				}

				ClientPrefs.toggleVolumeKeys(false);
				openSubState(new BasePrompt('Metadata',
					function(state:BasePrompt)
					{
						var songName:String = Paths.formatToSongPath(pack.metadata.songName);
						var parentFolder:String = filePath.substring(0, filePath.lastIndexOf('/')+1);
						var artistInput, charterInput, difficultiesInput:PsychUIInputText = null;

						var btnX = 640;
						var btnY = 400;
						var btn:PsychUIButton = new PsychUIButton(btnX, btnY, 'Save', function()
						{
							try
							{
								var diffs:Array<String> = pack.metadata.playData.difficulties;
								if(diffs != null && diffs.length > 0)
								{
									var diffsFound:Array<String> = [];
									var defaultDiff:String = Paths.formatToSongPath(Difficulty.getDefault());
									for (diff in diffs)
									{
										var diffPostfix:String = (diff != defaultDiff) ? '-$diff' : '';
										var chartToFind:String = parentFolder + songName + diffPostfix + '.json';
										if(FileSystem.exists(chartToFind))
										{
											var diffChart:SwagSong = Song.parseJSON(File.getContent(chartToFind), songName + diffPostfix);
											if(diffChart != null)
											{
												var subpack:VSlicePackage = VSlice.export(diffChart);
												var	diffSpeed:Null<Float> = subpack.chart.scrollSpeed.get(diff);
												var diffNotes:Array<VSliceNote> = subpack.chart.notes.get(diff);
												if(diffSpeed != null && diffNotes != null)
												{
													pack.chart.scrollSpeed.set(diff, diffSpeed);
													pack.chart.notes.set(diff, diffNotes);
												}
												//trace(diff, diffSpeed, diffNotes.length);
											}
										}
										else trace('File not found: $chartToFind');
									}
									
									var chartToFind:String = parentFolder + 'events.json';
									if(FileSystem.exists(chartToFind))
									{
										var eventsChart:SwagSong = Song.parseJSON(File.getContent(chartToFind), 'events');
										if(eventsChart != null)
										{
											var subpack:VSlicePackage = VSlice.export(eventsChart);
											if(subpack.chart.events != null && subpack.chart.events.length > 0)
											{
												for (event in subpack.chart.events)
												{
													if(event == null) continue;
													pack.chart.events.push(event);
												}
											}
											@:privateAccess pack.chart.events.sort(VSlice.sortByTime);
										}
									}

									fileDialog.openDirectory('Save V-Slice Chart/Metadata JSONs', function()
									{
										overwriteSavedSomething = false;
										var path:String = fileDialog.path.replace('\\', '/');
										if(path.endsWith('/')) path = path.substr(0, path.length-1);
										overwriteCheck('$path/$songName-chart.json', '$songName-chart.json', PsychJsonPrinter.print(pack.chart, ['events', 'notes', 'scrollSpeed']), function()
										{
											overwriteCheck('$path/$songName-metadata.json', '$songName-metadata.json', PsychJsonPrinter.print(pack.metadata, ['characters', 'difficulties', 'timeChanges']), function()
											{
												if(overwriteSavedSomething)
													showOutput('Files saved successfully to: $path!');
											});
										});
									});
								}
								else showOutput('Error: You need atleast one difficulty to export.', true);
							}
							catch(e:Exception)
							{
								showOutput('Error: ${e.message}', true);
								trace(e.stack);
							}
							state.close();
						});
						btn.normalStyle.bgColor = FlxColor.GREEN;
						btn.normalStyle.textColor = FlxColor.WHITE;
						btn.cameras = state.cameras;
						state.add(btn);
						
						var btn:PsychUIButton = new PsychUIButton(btnX + 100, btnY, 'Cancel', state.close);
						btn.cameras = state.cameras;
						state.add(btn);
						
						var textX = FlxG.width/2 - 180;
						var textY = 360;
						artistInput = new PsychUIInputText(textX, textY, 120, pack.metadata.artist, 8);
						artistInput.cameras = state.cameras;
						artistInput.onChange = function(old:String, cur:String) pack.metadata.artist = cur;
	
						charterInput = new PsychUIInputText(textX + 150, textY, 120, pack.metadata.charter, 8);
						charterInput.cameras = state.cameras;
						charterInput.onChange = function(old:String, cur:String) pack.metadata.charter = cur;

						var diffs:Array<String> = pack.metadata.playData.difficulties;
						if(diffs == null || diffs.length < 0) pack.metadata.playData.difficulties = diffs = ['easy', 'normal', 'hard'];
						difficultiesInput = new PsychUIInputText(textX, textY + 42, 160, diffs.join(', '), 8);
						difficultiesInput.cameras = state.cameras;
						difficultiesInput.forceCase = LOWER_CASE;
						difficultiesInput.onChange = function(old:String, cur:String)
						{
							pack.metadata.playData.difficulties = cur.split(',');

							var diffs:Array<String> = pack.metadata.playData.difficulties;
							for (num => diff in diffs)
								diffs[num] = Paths.formatToSongPath(diff);

							while(diffs.contains('')) //Clear invalids cuz people might be stupid
								diffs.remove('');
						}
						
						var artistTxt:FlxText = new FlxText(artistInput.x, artistInput.y - 15, 100, 'Artist/Composer:');
						artistTxt.cameras = state.cameras;
						var charterTxt:FlxText = new FlxText(charterInput.x, charterInput.y - 15, 100, 'Charter:');
						charterTxt.cameras = state.cameras;
						var difficultiesTxt:FlxText = new FlxText(difficultiesInput.x, difficultiesInput.y - 15, 100, 'Difficulties:');
						difficultiesTxt.cameras = state.cameras;
						state.add(artistTxt);
						state.add(charterTxt);
						state.add(difficultiesTxt);
						state.add(artistInput);
						state.add(charterInput);
						state.add(difficultiesInput);
					}
				));
			});
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  V-Slice to Psych...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open('chart.json', 'Open a V-Slice Chart file', function()
			{
				var chart:VSliceChart = cast Json.parse(fileDialog.data);
				if(chart == null || chart.version == null || chart.notes == null || chart.scrollSpeed == null)
				{
					showOutput('Error: File loaded is not a valid FNF V-Slice chart.', true);
					return;
				}

				fileDialog.open('metadata.json', 'Open a V-Slice Metadata file', function()
				{
					var metadata:VSliceMetadata = cast Json.parse(fileDialog.data);
					if(metadata == null || metadata.version == null || metadata.playData == null || metadata.songName == null ||
						metadata.playData.difficulties == null || metadata.timeChanges == null || metadata.timeChanges.length < 1)
					{
						showOutput('Error: File loaded is not a valid FNF V-Slice metadata.', true);
						return;
					}

					try
					{
						var pack:PsychPackage = VSlice.convertToPsych(chart, metadata);
						if(pack.difficulties != null)
						{
							fileDialog.openDirectory('Save Converted Psych JSONs', function()
							{
								var path:String = fileDialog.path.replace('\\', '/');
								if(!path.endsWith('/')) path += '/';

								var diffs:Array<String> = metadata.playData.difficulties.copy();
								var defaultDiff:String = Paths.formatToSongPath(Difficulty.getDefault());
								function nextChart()
								{
									while(diffs.length > 0)
									{
										var diffName:String = diffs[0];
										diffs.remove(diffName);
										if(!pack.difficulties.exists(diffName)) continue;
		
										var diffPostfix:String = (diffName != defaultDiff) ? '-$diffName' : '';
										var chartData:SwagSong = pack.difficulties.get(diffName);
										var chartName:String = Paths.formatToSongPath(chartData.song) + diffPostfix + '.json';
										overwriteCheck(path + chartName, chartName, PsychJsonPrinter.print(chartData, ['sectionNotes', 'events']), nextChart, true);
										return;
									}
	
									if(pack.events != null)
									{
										overwriteCheck(path + 'events.json', 'events.json', PsychJsonPrinter.print(pack.events, ['events']), function()
										{
											if(overwriteSavedSomething)
												showOutput('Files saved successfully to: ${fileDialog.path}!');
										}, true);
									}
									else if(overwriteSavedSomething)
										showOutput('Files saved successfully to: ${fileDialog.path}!');
								}
								
								overwriteSavedSomething = false;
								nextChart();
							});
						}
						else showOutput('Error: No difficulties found.');
					}
					catch(e:Exception)
					{
						showOutput('Error: ${e.message}', true);
						trace(e.stack);
					}
				});
			});
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
		
		// === 谱面导入（StepMania / osu!mania / Quaver / MIDI / Malody）===
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Import Chart...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open(null, 'Open Chart (.sm/.ssc/.osu/.osz/.qua/.qp/.mid/.mc)',
				[new FileFilter('Chart Files', ChartConverter.FILE_FILTER)], function()
			{
				openChartImportDialog(fileDialog.path.replace('\\', '/'));
			});
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		// === 谱面导出（StepMania / osu!mania / Quaver）===
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Export Chart...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			updateChartData();
			var keys:Int = GRID_COLUMNS_PER_PLAYER;

			ClientPrefs.toggleVolumeKeys(false);
			var dialog:ChartImportDialog = new ChartImportDialog(ChartImportDialog.MODE_EXPORT, keys, keys);
			dialog.onConfirm = function(opts:ChartConvertOptions)
			{
				var targetFormat:String = opts.format;
				if(targetFormat == null) return;
				performChartExport(targetFormat, opts.diff);
			};
			dialog.onCancel = function()
			{
				showOutput('Chart export cancelled');
			};
			openSubState(dialog);
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Update (Legacy)...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open(function()
			{
				var oldSong = PlayState.SONG;
				try
				{
					var filePath:String = fileDialog.path.replace('\\', '/');
					filePath = filePath.substring(filePath.lastIndexOf('/')+1, filePath.lastIndexOf('.'));

					var loadedChart:SwagSong = Song.parseJSON(fileDialog.data, filePath, '');
					if(loadedChart == null || !Reflect.hasField(loadedChart, 'song')) //Check if chart is ACTUALLY a chart and valid
					{
						showOutput('Error: File loaded is not a Psych Engine 0.x.x/FNF 0.2.x.x chart.', true);
						return;
					}

					var fmt:String = loadedChart.format;
					if(fmt == null || fmt.length < 1)
						fmt = loadedChart.format = 'unknown';

					if(!fmt.startsWith('psych_v1'))
					{
						loadedChart.format = 'psych_v1_convert';
						Song.convert(loadedChart);
						File.saveContent(fileDialog.path, PsychJsonPrinter.print(loadedChart, ['sectionNotes', 'events']));
						showOutput('Updated "$filePath" from format "$fmt" to "psych_v1" successfully!');
					}
					else showOutput('Chart is already up-to-date! Format: "$fmt"', true);
				}
				catch(e:Exception)
				{
					showOutput('Error: ${e.message}', true);
					trace(e.stack);
				}
			});
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Preview (F12)', openEditorPlayState, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
		
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Playtest (Enter)', goToPlayState, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Mirror All Notes', function()
		{
			mirrorAllNotes();
			showOutput('All notes mirrored!');
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Swap Player/Opp', function()
		{
			swapAllPlayerTracks();
			prepareReload();
			showOutput('Player and Opponent tracks swapped!');
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Exit', function()
		{
			PlayState.chartingMode = false;
			MusicBeatState.switchState(new states.editors.MasterEditorMenu());
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
			FlxG.mouse.visible = false;
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
	}

	var lockedEvents:Bool = false;
	function addEditTab()
	{
		var tab = upperBox.getTab('Edit');
		var tab_group = tab.menu;
		var btnX = tab.x - upperBox.x;
		var btnY = 1;
		var btnWid = Std.int(tab.width);

		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Undo', undo, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Redo', redo, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Select All', function()
		{
			var sel = selectedNotes;
			selectedNotes = curRenderedNotes.members.copy();
			addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
			onSelectNote();
			trace('Notes selected: ' + selectedNotes.length);
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		if(SHOW_EVENT_COLUMN)
		{
			btnY++;
			btnY += 20;
			var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Lock Events', btnWid);
			btn.onClick = function()
			{
				lockedEvents = !lockedEvents;
				if(lockedEvents) btn.text.text = '  Unlock Events';
				else btn.text.text = '  Lock Events';
				eventLockOverlay.visible = lockedEvents;
	
				if(selectedNotes.length >= 1)
				{
					var sel = selectedNotes;
					var onlyNotes = selectedNotes.filter((note:MetaNote) -> !note.isEvent);
					resetSelectedNotes();
					selectedNotes = onlyNotes;
					addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
					if(selectedNotes.length == 1) onSelectNote();
				}
				softReloadNotes();
			};
			btn.text.alignment = LEFT;
			tab_group.add(btn);
		}
		
		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Autosave Settings...', btnWid);
		btn.onClick = function()
		{
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;
			openSubState(new BasePrompt(400, 160, 'Autosave Settings',
				function(state:BasePrompt)
				{
					var btn:PsychUIButton = new PsychUIButton(state.bg.x + state.bg.width - 40, state.bg.y, 'X', state.close, 40);
					btn.cameras = state.cameras;
					state.add(btn);

					var checkbox:PsychUICheckBox = null;
					var timeStepper:PsychUINumericStepper = null;

					timeStepper = new PsychUINumericStepper(state.bg.x + 50, state.bg.y + 90, 1, autoSaveCap, 1, 30, 0);
					timeStepper.onValueChange = function() {
						autoSaveTime = 0;
						checkbox.checked = true;
						autoSaveCap = chartEditorSave.data.autoSave = Std.int(timeStepper.value);
					};
					timeStepper.cameras = state.cameras;

					checkbox = new PsychUICheckBox(timeStepper.x + 80, timeStepper.y, 'Enabled', 60, function() {
						autoSaveTime = 0;
						autoSaveCap = chartEditorSave.data.autoSave = checkbox.checked ? Std.int(timeStepper.value) : 0;
					});
					checkbox.checked = (autoSaveCap > 0);
					checkbox.cameras = state.cameras;
					
					var maxFileStepper:PsychUINumericStepper = new PsychUINumericStepper(checkbox.x + 140, checkbox.y, 1, backupLimit, 0, 50, 0);
					maxFileStepper.onValueChange = function() {
						autoSaveTime = 0;
						checkbox.checked = true;
						chartEditorSave.data.backupLimit = backupLimit = Std.int(maxFileStepper.value);
					};
					maxFileStepper.cameras = state.cameras;

					var txt1:FlxText = new FlxText(timeStepper.x, timeStepper.y - 15, 100, 'Time (in minutes):');
					txt1.cameras = state.cameras;
					var txt2:FlxText = new FlxText(maxFileStepper.x, maxFileStepper.y - 15, 100, 'File Limit:');
					txt2.cameras = state.cameras;

					state.add(txt1);
					state.add(txt2);
					state.add(checkbox);
					state.add(timeStepper);
					state.add(maxFileStepper);
				}
			));

		};
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Clear All Notes', function()
		{
			var func:Void->Void = function()
			{
				resetSelectedNotes();
				addUndoAction(DELETE_NOTE, {notes: notes.copy()});
				notes = [];
				loadSection();
			}

			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Delete all Notes in the song?', func));
			else func();
		}, btnWid);
		btn.normalStyle.bgColor = FlxColor.RED;
		btn.normalStyle.textColor = FlxColor.WHITE;
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		if(SHOW_EVENT_COLUMN)
		{
			btnY += 20;
			var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Clear All Events', function()
			{
				var func:Void->Void = function()
				{
					resetSelectedNotes();
					addUndoAction(DELETE_NOTE, {events: events.copy()});
					events = [];
					loadSection();
				}
	
				if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Delete all Events in the song?', func));
				else func();
			}, btnWid);
			btn.normalStyle.bgColor = FlxColor.RED;
			btn.normalStyle.textColor = FlxColor.WHITE;
			btn.text.alignment = LEFT;
			tab_group.add(btn);
		}
	}

	var showLastGridButton:PsychUIButton;
	var showNextGridButton:PsychUIButton;
	var noteTypeLabelsButton:PsychUIButton;
	var vortexEditorButton:PsychUIButton;
	function addViewTab()
	{
		var tab = upperBox.getTab('View');
		var tab_group = tab.menu;
		var btnX = tab.x - upperBox.x;
		var btnY = 1;
		var btnWid = Std.int(tab.width);

		if(chartEditorSave.data.notePreview != null)
			notePreviewEnabled = chartEditorSave.data.notePreview;

		showLastGridButton = new PsychUIButton(btnX, btnY, '', function()
		{
			showPreviousSection = !showPreviousSection;
			updateGridVisibility();
		}, btnWid);
		showLastGridButton.text.alignment = LEFT;
		tab_group.add(showLastGridButton);

		btnY += 20;
		showNextGridButton = new PsychUIButton(btnX, btnY, '', function()
		{
			showNextSection = !showNextSection;
			updateGridVisibility();
		}, btnWid);
		showNextGridButton.text.alignment = LEFT;
		tab_group.add(showNextGridButton);

		btnY++;
		btnY += 20;
		noteTypeLabelsButton = new PsychUIButton(btnX, btnY, '', function()
		{
			showNoteTypeLabels = !showNoteTypeLabels;
			updateGridVisibility();
		}, btnWid);
		noteTypeLabelsButton.text.alignment = LEFT;
		tab_group.add(noteTypeLabelsButton);

		btnY++;
		btnY += 20;
		var notePreviewButton:PsychUIButton = null;
		notePreviewButton = new PsychUIButton(btnX, btnY, notePreviewEnabled ? '  Note Preview ON' : '  Note Preview OFF', function()
		{
			notePreviewEnabled = !notePreviewEnabled;
			chartEditorSave.data.notePreview = notePreviewEnabled;
			notePreviewButton.text.text = notePreviewEnabled ? '  Note Preview ON' : '  Note Preview OFF';
			updateNotePreviewStrip();
		}, btnWid);
		notePreviewButton.text.alignment = LEFT;
		tab_group.add(notePreviewButton);

		btnY++;
		btnY += 20;
		vortexEditorButton = new PsychUIButton(btnX, btnY, vortexEnabled ? '  Vortex Editor ON' : '  Vortex Editor OFF', function()
		{
			vortexEnabled = !vortexEnabled;
			chartEditorSave.data.vortex = vortexEnabled;
			vortexIndicator.visible = strumLineNotes.visible = strumLineNotes.active = vortexEnabled;
			vortexEditorButton.text.text = vortexEnabled ? '  Vortex Editor ON' : '  Vortex Editor OFF';

			for (note in strumLineNotes)
			{
				note.playAnim('static');
				note.resetAnim = 0;
			}
			prevGridBg.vortexLineEnabled = gridBg.vortexLineEnabled = nextGridBg.vortexLineEnabled = vortexEnabled;
		}, btnWid);
		vortexEditorButton.text.alignment = LEFT;
		tab_group.add(vortexEditorButton);
		
		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Waveform...', function()
		{
			ClientPrefs.toggleVolumeKeys(false);
			openSubState(new BasePrompt(480, 300, 'Waveform Settings',
				function(state:BasePrompt) {
					upperBox.isMinimized = true;
					upperBox.bg.visible = false;

					var btn:PsychUIButton = new PsychUIButton(state.bg.x + state.bg.width - 40, state.bg.y, 'X', state.close, 40);
					btn.cameras = state.cameras;
					state.add(btn);

					var labelX:Float = state.bg.x + 30;
					var colorLabelX:Float = state.bg.x + 235;
					var inputX:Float = state.bg.x + 330;
					var rowY:Float = state.bg.y + 70;

					function addTrack(target:WaveformTarget, label:String, colorLabel:String, colorKey:String, row:Int):PsychUIInputText
					{
						var y:Float = rowY + row * 30;

						var check:PsychUICheckBox = new PsychUICheckBox(labelX, y, label, 150);
						check.checked = isWaveformTrackOn(target);
						check.onClick = function()
						{
							setWaveformTrack(target, check.checked);
							// 旧键同步成「任意一条开着」，方便旧存档/降级读
							chartEditorSave.data.waveformEnabled = waveformInst || waveformPlayer || waveformOpponent;
							updateWaveform();
						};
						check.cameras = state.cameras;
						state.add(check);

						var colorText:FlxText = new FlxText(colorLabelX, y + 3, 90, colorLabel, 12);
						colorText.cameras = state.cameras;
						state.add(colorText);

						var savedColor:String = Reflect.field(chartEditorSave.data, colorKey);
						if(savedColor == null) savedColor = '';

						var input:PsychUIInputText = new PsychUIInputText(inputX, y, 60, savedColor, 10);
						input.onChange = function(old:String, cur:String)
						{
							Reflect.setField(chartEditorSave.data, colorKey, cur);
							// 只换颜色，不重绘像素（hex 是一格一格敲的）
							applyWaveformColors();
						};
						input.maxLength = 6;
						input.filterMode = ONLY_HEXADECIMAL;
						input.cameras = state.cameras;
						input.forceCase = UPPER_CASE;
						state.add(input);
						return input;
					}

					addTrack(INST, 'Inst', 'Inst Color:', 'waveformColorInst', 0);
					var colPlayerInput:PsychUIInputText = addTrack(PLAYER, 'Player', 'Player Color:', 'waveformColorPlayer', 1);
					var colOppInput:PsychUIInputText = addTrack(OPPONENT, 'Opponent', 'Opp Color:', 'waveformColorOpp', 2);

					var followCheck:PsychUICheckBox = new PsychUICheckBox(labelX, rowY + 98, 'Vocal colors follow character icons', 420);
					followCheck.onClick = function()
					{
						waveformFollowIcons = chartEditorSave.data.waveformFollowIcons = followCheck.checked;
						applyWaveformColors();
						// 跟随图标时两条人声的自定义色暂不生效，置灰提示
						colPlayerInput.alpha = colOppInput.alpha = followCheck.checked ? 0.4 : 1;
					};
					followCheck.cameras = state.cameras;
					followCheck.checked = waveformFollowIcons;
					state.add(followCheck);

					if(waveformFollowIcons)
						colPlayerInput.alpha = colOppInput.alpha = 0.4;

					var hint:FlxText = new FlxText(labelX, rowY + 130, 420, 'Inst = full grid · Player = left half · Opponent = right half', 12);
					hint.color = 0xFF9E9E9E;
					hint.cameras = state.cameras;
					state.add(hint);
				}
			));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Go to...', function()
		{
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;
			openSubState(new BasePrompt(420, 200, 'Go to Time/Section:',
				function(state:BasePrompt)
				{
					var curTime:Float = Conductor.songPosition;
					var currentSec:Int = curSec;

					var timeStepper:PsychUINumericStepper = new PsychUINumericStepper(state.bg.x + 100, state.bg.y + 90, 1, Math.floor(curTime)/1000, 0, FlxG.sound.music.length/1000 - 0.01, 2, 80);
					timeStepper.cameras = state.cameras;
					var sectionStepper:PsychUINumericStepper = new PsychUINumericStepper(timeStepper.x + 160, timeStepper.y, 1, currentSec, 0, PlayState.SONG.notes.length - 1, 0);
					sectionStepper.cameras = state.cameras;

					var txt1:FlxText = new FlxText(timeStepper.x, timeStepper.y - 15, 100, 'Time (in seconds):');
					var txt2:FlxText = new FlxText(sectionStepper.x, sectionStepper.y - 15, 100, 'Section:');
					txt1.cameras = state.cameras;
					txt2.cameras = state.cameras;
					state.add(txt1);
					state.add(txt2);
					state.add(timeStepper);
					state.add(sectionStepper);

					var timeTxt:FlxText = new FlxText(15, state.bg.y + state.bg.height - 75, 230, '', 16);
					timeTxt.alignment = CENTER;
					timeTxt.screenCenter(X);
					timeTxt.cameras = state.cameras;
					state.add(timeTxt);
					function updateTime()
					{
						var tm:String = FlxStringUtil.formatTime(curTime / 1000, true);
						var ln:String = FlxStringUtil.formatTime(FlxG.sound.music.length / 1000, true);
						timeTxt.text = '$tm / $ln';
					}
					updateTime();

					timeStepper.onValueChange = function()
					{
						curTime = timeStepper.value * 1000;
						for (i => time in cachedSectionTimes)
						{
							if(time <= curTime)
								currentSec = i;
							else break;
						}
						updateTime();
					};
					sectionStepper.onValueChange = function()
					{
						currentSec = Std.int(sectionStepper.value);
						curTime = cachedSectionTimes[currentSec] + 0.000001;
						updateTime();
					};

					var btn:PsychUIButton = new PsychUIButton(0, timeTxt.y + 30, 'Go To', function()
					{
						curSec = currentSec;
						FlxG.sound.music.time = FlxMath.bound(curTime, 0, FlxG.sound.music.length - 1);
						loadSection();
						state.close();
					});
					btn.cameras = state.cameras;
					btn.screenCenter(X);
					btn.x -= 60;
					state.add(btn);

					var btn:PsychUIButton = new PsychUIButton(0, btn.y, 'Cancel', state.close);
					btn.cameras = state.cameras;
					btn.screenCenter(X);
					btn.x += 60;
					state.add(btn);
				}
			));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Theme...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			openSubState(new BasePrompt(500, 380, 'Chart Editor Theme',
				function(state:BasePrompt)
				{
					var btn:PsychUIButton = new PsychUIButton(state.bg.x + state.bg.width - 40, state.bg.y, 'X', state.close, 40);
					btn.cameras = state.cameras;
					state.add(btn);

					var btnY = 320;
					var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Light', () -> changeTheme(LIGHT));
					btn.screenCenter(X);
					btn.x -= 180;
					btn.cameras = state.cameras;
					state.add(btn);
			
					var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Dark', () -> changeTheme(DARK));
					btn.screenCenter(X);
					btn.x -= 60;
					btn.cameras = state.cameras;
					state.add(btn);
					
					var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Default', () -> changeTheme(DEFAULT));
					btn.screenCenter(X);
					btn.cameras = state.cameras;
					btn.x += 60;
					state.add(btn);
			
					var btn:PsychUIButton = new PsychUIButton(0, btnY, 'V-Slice', () -> changeTheme(VSLICE));
					btn.screenCenter(X);
					btn.x += 180;
					btn.cameras = state.cameras;
					state.add(btn);

					btnY += 60;
					var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Custom', () -> changeTheme(CUSTOM));
					btn.screenCenter(X);
					btn.x -= 180;
					btn.cameras = state.cameras;
					state.add(btn);

					var customBgC:String = '303030';
					if(chartEditorSave.data.customBgColor != null)
						customBgC = chartEditorSave.data.customBgColor;

					var input:PsychUIInputText = new PsychUIInputText(0, btnY, 80, customBgC, 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x -= 60;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customBgColor = cur;
						changeTheme(CUSTOM);
					}

					var txt:FlxText = new FlxText(input.x, input.y - 15, 120, 'BG Color:');
					txt.cameras = state.cameras;
					state.add(txt);
					state.add(input);

					var customGridC:Array<String> = ['DFDFDF', 'BFBFBF'];
					if(chartEditorSave.data.customGridColors != null && chartEditorSave.data.customGridColors.length > 1)
						customGridC = chartEditorSave.data.customGridColors;

					var input:PsychUIInputText = new PsychUIInputText(0, btnY, 80, customGridC[0], 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x += 60;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customGridColors[0] = cur;
						changeTheme(CUSTOM);
					}

					var txt:FlxText = new FlxText(input.x, input.y - 15, 120, 'Grid Colors:');
					txt.cameras = state.cameras;
					state.add(txt);
					state.add(input);

					var input:PsychUIInputText = new PsychUIInputText(0, btnY + 30, 80, customGridC[1], 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x += 60;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customGridColors[1] = cur;
						changeTheme(CUSTOM);
					}
					state.add(input);

					var customGridOtherC:Array<String> = ['5F5F5F', '4A4A4A'];
					if(chartEditorSave.data.customNextGridColors != null && chartEditorSave.data.customNextGridColors.length > 1)
						customGridOtherC = chartEditorSave.data.customNextGridColors;

					var input:PsychUIInputText = new PsychUIInputText(0, btnY, 80, customGridOtherC[0], 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x += 180;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customNextGridColors[0] = cur;
						changeTheme(CUSTOM);
					}

					var txt:FlxText = new FlxText(input.x, input.y - 15, 120, 'Next Grid Colors:');
					txt.cameras = state.cameras;
					state.add(txt);
					state.add(input);

					var input:PsychUIInputText = new PsychUIInputText(0, btnY + 30, 80, customGridOtherC[1], 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x += 180;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customNextGridColors[1] = cur;
						changeTheme(CUSTOM);
					}
					state.add(input);

					var audioTitle:FlxText = new FlxText(state.bg.x + 20, btnY + 75, 460, 'Audio Theme (applies to metronome + hitsounds):', 14);
					audioTitle.cameras = state.cameras;
					state.add(audioTitle);

					var psychBtn:PsychUIButton = null;
					var funkinBtn:PsychUIButton = null;
					function refreshAudioThemeLabels()
					{
						psychBtn.text.text = EditorAudioState.isFunkin() ? '  Psych Engine' : '> Psych Engine';
						funkinBtn.text.text = EditorAudioState.isFunkin() ? '> Funkin V-Slice' : '  Funkin V-Slice';
					}

					psychBtn = new PsychUIButton(0, btnY + 105, 'Psych Engine', function()
					{
						EditorAudioState.setTheme(PSYCH);
						EditorAudioState.save(chartEditorSave);
						refreshAudioThemeLabels();
					}, 200);
					psychBtn.screenCenter(X);
					psychBtn.x -= 105;
					psychBtn.cameras = state.cameras;
					state.add(psychBtn);

					funkinBtn = new PsychUIButton(0, btnY + 105, 'Funkin V-Slice', function()
					{
						EditorAudioState.setTheme(FUNKIN);
						EditorAudioState.save(chartEditorSave);
						refreshAudioThemeLabels();
					}, 200);
					funkinBtn.screenCenter(X);
					funkinBtn.x += 105;
					funkinBtn.cameras = state.cameras;
					state.add(funkinBtn);

					refreshAudioThemeLabels();
				}
			));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Reset UI Boxes', function()
		{
			mainBox.setPosition(mainBoxPosition.x, mainBoxPosition.y);
			infoBox.setPosition(infoBoxPosition.x, infoBoxPosition.y);
			UIEvent(PsychUIBox.DROP_EVENT, btn); //to force a save
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
	}

	function updateChartData()
	{
		for (secNum => section in PlayState.SONG.notes)
			PlayState.SONG.notes[secNum].sectionNotes = [];

		notes.sort(PlayState.sortByTime);
		var noteSec:Int = 0;
		var nextSectionTime:Float = cachedSectionTimes[noteSec + 1];
		var curSectionTime:Float = cachedSectionTimes[noteSec];

		for (num => note in notes)
		{
			if(note == null) continue;

			while(cachedSectionTimes[noteSec + 1] <= note.strumTime)
			{
				noteSec++;
				nextSectionTime = cachedSectionTimes[noteSec + 1];
				curSectionTime = cachedSectionTimes[noteSec];
			}

			var arr:Array<Dynamic> = PlayState.SONG.notes[noteSec].sectionNotes;
			arr.push(note.songData);
		}

		events.sort(PlayState.sortByTime);

		// 编辑器里删掉的外置事件要从 externalEventData 里摘掉，否则下次 reloadNotes 补回时会被复活
		if (externalEventData.length > 0)
		{
			var alive:Array<Dynamic> = [];
			for (data in externalEventData)
				for (event in events)
					if (event != null && event.songData == data)
					{
						alive.push(data);
						break;
					}
			externalEventData = alive;
		}

		PlayState.SONG.events = [];
		for (event in events)
		{
			if (event == null) continue;
			// 外置事件文件并进来的那些不写回谱面：PlayState 内嵌与外置都读（PE 1.0.4 口径），
			// 两边各存一份会让同一事件触发两次。它们由「Save Events...」单独写回外置文件。
			if (externalEventData.length > 0 && externalEventData.contains(event.songData)) continue;
			PlayState.SONG.events.push(event.songData);
		}
		
		// 确保 mania 信息被正确保存
		// 根据当前 GRID_COLUMNS_PER_PLAYER 更新 mania 字段
		var maniaValue:Int = GRID_COLUMNS_PER_PLAYER - 1;
		Reflect.setField(PlayState.SONG, 'mania', maniaValue);
		Reflect.setField(PlayState.SONG, 'keyCount', GRID_COLUMNS_PER_PLAYER);
		Reflect.setField(PlayState.SONG, 'keycount', GRID_COLUMNS_PER_PLAYER);
		previewStripDirty = true;
	}

	function saveChart(canQuickSave:Bool = true, legacy:Bool = false)
	{
		updateChartData();
		var chartData:String;
		if(legacy)
		{
			// Legacy（0.7.x）输出：lane 转回"相对 + mustHitSection"语义、去掉 format 字段，
			// 并按老引擎的习惯套一层 {"song": {...}}（parseJSON 靠这层包裹认出老格式）。
			// 深拷贝一份再改，不能动编辑器里那份 psych_v1 数据。
			var legacySong:Dynamic = haxe.Json.parse(haxe.Json.stringify(PlayState.SONG));
			Song.convertNoteLanesToLegacy(legacySong, Song.getKeyCount(PlayState.SONG));
			if(Reflect.hasField(legacySong, 'format')) Reflect.deleteField(legacySong, 'format');
			chartData = PsychJsonPrinter.print({song: legacySong}, ['sectionNotes', 'events']);
		}
		else
			chartData = PsychJsonPrinter.print(PlayState.SONG, ['sectionNotes', 'events']);
		if(canQuickSave && Song.chartPath != null)
		{
			File.saveContent(Song.chartPath, chartData);
			showOutput('Chart saved successfully to: ${Song.chartPath}');
		}
		else
		{
			var chartName:String = Paths.formatToSongPath(PlayState.SONG.song) + '.json';
			if(Song.chartPath != null) chartName = Song.chartPath.substr(Song.chartPath.lastIndexOf('/')).trim();
			fileDialog.save(chartName, chartData,
				function()
				{
					var newPath:String = fileDialog.path;
					Song.chartPath = newPath.replace('\\', '/');
					// 另存到了别的目录/变体：事件后缀和合并状态全部作废，下次 reloadNotes 按新路径重解
					eventsSuffixResolved = false;
					eventsSuffix = null;
					externalEventsMerged = false;
					externalEventData = [];
					reloadNotesDropdowns();
					showOutput('Chart saved successfully to: $newPath');

				}, null, function() showOutput('Error on saving chart!', true));
		}
	}
	
	inline function getCurChartSection()
	{
		return PlayState.SONG.notes != null ? PlayState.SONG.notes[curSec] : null;
	}

	function updateNotesRGB()
	{
		PlayState.SONG.disableNoteRGB = noRGBCheckBox.checked;

		for (note in notes)
		{
			if(note == null) continue;

			note.rgbShader.enabled = !noRGBCheckBox.checked;
			if(note.rgbShader.enabled)
			{
				var data = backend.NoteTypesConfig.loadNoteTypeData(note.noteType);
				if(data == null || data.length < 1) continue;

				for (line in data)
				{
					var prop:String = line.property.join('.');
					if(prop == 'rgbShader.enabled')
						note.rgbShader.enabled = line.value;
				}
			}
		}

		for (note in strumLineNotes)
			note.rgbShader.enabled = !noRGBCheckBox.checked;
	}

	function updateGridVisibility()
	{
		showLastGridButton.text.text = showPreviousSection	? '  Hide Last Section' :  '  Show Last Section';
		showNextGridButton.text.text = showNextSection		? '  Hide Next Section' :  '  Show Next Section';

		prevGridBg.visible = (curSec > 0 && showPreviousSection);
		nextGridBg.visible = (curSec < PlayState.SONG.notes.length - 1 && showNextSection);
		
		noteTypeLabelsButton.text.text = showNoteTypeLabels ? '  Hide Note Labels' : '  Show Note Labels';
		for (num => text in MetaNote.noteTypeTexts)
			text.visible = showNoteTypeLabels;
		softReloadNotes();
	}

	function adaptNotesToNewTimes(oldTimes:Array<Float>)
	{
		undoActions = [];
		setSongPlaying(false);
		var gridLerp:Float = FlxMath.bound((scrollY + FlxG.height/2 - gridBg.y) / gridBg.height, 0.000001, 0.999999);
		notes.sort(PlayState.sortByTime);
		_cacheSections();

		var noteSec:Int = 0;
		var oldNextSectionTime:Float = oldTimes[noteSec + 1];
		var oldCurSectionTime:Float = oldTimes[noteSec];
		var nextSectionTime:Float = cachedSectionTimes[noteSec + 1];
		var curSectionTime:Float = cachedSectionTimes[noteSec];

		for (num => note in notes)
		{
			if(note == null || note.strumTime <= 0) continue;

			while(noteSec + 2 < oldTimes.length && oldTimes[noteSec + 1] <= note.strumTime)
			{
				noteSec++;
				oldNextSectionTime = oldTimes[noteSec + 1];
				oldCurSectionTime = oldTimes[noteSec];
				nextSectionTime = cachedSectionTimes[noteSec + 1];
				curSectionTime = cachedSectionTimes[noteSec];

				if(noteSec + 1 >= cachedSectionTimes.length)
				{
					trace('failsafe, cancel early and delete notes after this');
					var changedSelected:Bool = false;
					for(i in num...notes.length)
					{
						var n = notes[num];
						if(n != null)
						{
							if(selectedNotes.contains(n))
							{
								selectedNotes.remove(n);
								changedSelected = true;
							}
							notes.remove(n);
							note.destroy();
						}
					}
					if(changedSelected) onSelectNote();
					loadSection();
					return;
				}
				//trace('changed section: $noteSec, $oldNextSectionTime, $oldCurSectionTime, $nextSectionTime, $curSectionTime');
			}

			var shouldBound:Bool = (note.strumTime >= oldCurSectionTime && note.strumTime < oldNextSectionTime);
			var strumTime:Float = note.strumTime;

			var ratio:Float = (nextSectionTime - curSectionTime) / (oldNextSectionTime - oldCurSectionTime);
			var adaptedStrumTime:Float = ((note.strumTime - oldCurSectionTime) * ratio) + curSectionTime;
			note.setStrumTime(adaptedStrumTime);
			if(shouldBound)
				note.setStrumTime(FlxMath.bound(note.strumTime, curSectionTime, nextSectionTime));

			positionNoteYOnTime(note, noteSec);
			note.updateSustainToStepCrochet(cachedSectionCrochets[noteSec] / 4);
		}
		
		for (event in events)
		{
			var secNum:Int = 0;
			for (time in cachedSectionTimes)
			{
				if(time > event.strumTime) break;
				secNum++;
			}
			positionNoteYOnTime(event, secNum);
		}
		
		var time:Float = FlxMath.remapToRange(gridLerp, 0, 1, cachedSectionTimes[curSec], cachedSectionTimes[curSec + 1]);
		if(Math.isNaN(time))
		{
			time = 0;
			curSec = 0;
		}
		
		if(FlxG.sound.music != null && time >= FlxG.sound.music.length)
		{
			time = FlxG.sound.music.length - 1;
			curSec = PlayState.SONG.notes.length - 1;
		}
		FlxG.sound.music.time = time;
		Conductor.songPosition = time;
		forceDataUpdate = true;
		loadSection();
	}

	public function UIEvent(id:String, sender:Dynamic)
	{
		//trace(id, sender);
		uiEventThisFrame = true;
		switch(id)
		{
			case PsychUIButton.CLICK_EVENT, PsychUIDropDownMenu.CLICK_EVENT:
				ignoreClickForThisFrame = true;

			case PsychUIBox.CLICK_EVENT:
				ignoreClickForThisFrame = true;
				if(sender == upperBox) updateUpperBoxBg();

			case PsychUIBox.MINIMIZE_EVENT:
				if(sender == upperBox)
				{
					upperBox.bg.visible = !upperBox.isMinimized;
					updateUpperBoxBg();
				}

			case PsychUIBox.DROP_EVENT:
				chartEditorSave.data.mainBoxPosition = [mainBox.x, mainBox.y];
				chartEditorSave.data.infoBoxPosition = [infoBox.x, infoBox.y];
		}
	}

	/** G 键：按顺序循环切 mainBox（右上角大分类）的页签 */
	function cycleMainBoxTab():Void
	{
		if(mainBox == null || mainBox.tabs.length < 1) return;

		// 收起状态先展开，否则切了页签也看不到内容
		if(mainBox.isMinimized) mainBox.isMinimized = false;
		mainBox.selectedIndex = (mainBox.selectedIndex + 1) % mainBox.tabs.length;
		// 页签高亮只在鼠标移动/按下时刷新，键盘切换要手动催一次
		mainBox.forceCheckNext = true;
	}

	function updateUpperBoxBg()
	{
		if(upperBox.selectedTab != null)
		{
			var menu = upperBox.selectedTab.menu;
			upperBox.bg.x = upperBox.x + upperBox.selectedIndex * (upperBox.width/upperBox.tabs.length);
			upperBox.bg.setGraphicSize(menu.width, menu.height + 21);
			upperBox.bg.updateHitbox();
		}
	}

	function openEditorPlayState()
	{
		if(FlxG.sound.music == null)
		{
			showOutput('Load a valid song to preview!', true);
			return;
		}
		setSongPlaying(false);
		chartEditorSave.flush(); //just in case a random crash happens before loading

		var startMs:Float = FlxG.sound.music != null ? (FlxG.sound.music.time + Conductor.offset) : Conductor.songPosition;
		openSubState(new EditorPlayState(cast notes, [vocals, opponentVocals], startMs));
		upperBox.isMinimized = true;
		upperBox.visible = mainBox.visible = infoBox.visible = false;
	}

	function goToPlayState()
	{
		persistentUpdate = false;
		FlxG.mouse.visible = false;
		chartEditorSave.flush();

		setSongPlaying(false);
		updateChartData();
		StageData.loadDirectory(PlayState.SONG);
		LoadingState.loadAndSwitchState(new PlayState());
		ClientPrefs.toggleVolumeKeys(true);
	}
	
	override function openSubState(SubState:FlxSubState)
	{
		if(!persistentUpdate) setSongPlaying(false);
		super.openSubState(SubState);
	}

	override function closeSubState()
	{
		ClientPrefs.toggleVolumeKeys(true);
		super.closeSubState();
		upperBox.isMinimized = true;
		upperBox.visible = mainBox.visible = infoBox.visible = true;
		upperBox.bg.visible = false;
		restoreVocalsAfterPreview();
	}

	override function destroy()
	{
		Note.globalRgbShaders = [];
		backend.NoteTypesConfig.clearNoteTypesData();

		for (num => text in MetaNote.noteTypeTexts)
			text.destroy();

		MetaNote.noteTypeTexts = [];
		fileDialog.destroy();

		// 这两条是手动 add 进 FlxG.sound.list 的（不是 state 的成员），不摘掉就每进一次编辑器多两条，
		// Sound 也会被 currentTrackedSounds 一直钉着
		if(vocals != null)
		{
			FlxG.sound.list.remove(vocals);
			vocals.destroy();
		}
		if(opponentVocals != null)
		{
			FlxG.sound.list.remove(opponentVocals);
			opponentVocals.destroy();
		}
		super.destroy();
	}

	/**
	 * 引擎管理的谱面目录（content/CustomCharts、assets、mods）：音频与谱面同放，
	 * 可以信任目录里已有的音频（按 Paths.inst/voices 的候选口径），不必强制手动导入。
	 * 其余路径（下载目录这类混着多首歌的地方）一律当外部目录：不扫描、不猜，要求手选。
	 */
	function isManagedChartDirectory(path:String):Bool
	{
		var p:String = (path == null ? '' : path).replace('\\', '/').toLowerCase();
		var chartRoot:String = Paths.CHART_ROOT.toLowerCase();
		if (p.startsWith(chartRoot + '/') || p.indexOf('/' + chartRoot + '/') >= 0) return true;
		if (p.startsWith('assets/') || p.indexOf('/assets/') >= 0) return true;
		if (p.startsWith('mods/') || p.indexOf('/mods/') >= 0) return true;
		return false;
	}

	/**
	 * 读谱面自己声明的音轨文件，返回绝对路径；谱面没有声明行或声明文件不存在时返回 null。
	 * 目前实现的是 osu 的 AudioFilename 字段；这属于「格式自带音频声明」的通用判据，
	 * 与谱面来源目录无关 —— 有声明行就按它定位，不按通用名猜。
	 */
	function getDeclaredAudio(chartPath:String):Null<String>
	{
		#if sys
		var norm:String = (chartPath == null ? '' : chartPath).replace('\\', '/');
		if (!norm.toLowerCase().endsWith('.osu') || !FileSystem.exists(norm)) return null;
		try
		{
			for (line in File.getContent(norm).split('\n'))
			{
				var trimmed:String = StringTools.trim(line);
				if (trimmed.toLowerCase().indexOf('audiofilename:') != 0) continue;
				var value:String = StringTools.trim(trimmed.substr(trimmed.indexOf(':') + 1));
				if (value.length < 1) return null;
				value = value.replace('\\', '/');
				var slash:Int = value.lastIndexOf('/');
				if (slash >= 0) value = value.substr(slash + 1);
				if (value.length < 1) return null;
				var full:String = norm.substring(0, norm.lastIndexOf('/') + 1) + value;
				return FileSystem.exists(full) ? full : null;
			}
		}
		catch (e:Dynamic)
		{
			trace('[osu] AudioFilename read failed: $e');
		}
		#end
		return null;
	}

	/**
	 * 把谱面文件所在目录登记为「当前谱面目录」。
	 * 音轨 / 人声候选靠它定位（Paths.inst / voices 的 chartDir 分支），
	 * 缺了它就只能按歌名猜路径 —— 自定义谱面的歌名往往不等于目录名（osu 用 Title）。
	 */
	function setChartDirectoryFromPath(filePath:String)
	{
		if (filePath == null || filePath.length < 1) return;
		var norm:String = filePath.replace('\\', '/');
		var slash:Int = norm.lastIndexOf('/');
		Paths.currentChartDirectory = (slash > 0) ? norm.substring(0, slash) : null;
	}

	/**
	 * 人声落地文件名必须和 loadMusic() 里 Paths.voices() 用的 postfix 一致：
	 * 那里取的是角色 JSON 的 vocals_file（缺省 'Player' / 'Opponent'），
	 * 两边不一致的话文件导进来了却永远载不到，听起来就是「人声没导入成功」。
	 */
	function vocalsPostfixFor(chart:SwagSong, playerIndex:Int):String
	{
		var fallback:String = (playerIndex == 1) ? 'Player' : 'Opponent';
		if (chart == null) return fallback;
		var charName:String = Reflect.field(chart, 'player$playerIndex');
		if (charName == null || charName.length < 1) return fallback;
		var data:CharacterFile = loadCharacterFile(charName);
		if (data != null && data.vocals_file != null && data.vocals_file.length > 0) return data.vocals_file;
		return fallback;
	}

	function applyAudioWizardPostfixes(wizard:ChartAudioImportWizard, chart:SwagSong):Void
	{
		wizard.playerPostfix = vocalsPostfixFor(chart, 1);
		wizard.opponentPostfix = vocalsPostfixFor(chart, 2);
	}

	/**
	 * 把向导的结果登记成显式音轨路径。必须在 loadChart() 之后调用（loadChart 会清空这些覆盖项）。
	 * 外部目录里同名槽位被别的歌占着时，向导会把选中的文件存成 *-imported.*，
	 * 只有靠这里指过去才播得到。
	 */
	function applyWizardAudioPaths(res:ChartAudioImportResult):Void
	{
		if (res == null) return;
		Paths.currentChartInstPath = res.instPath;
		Paths.currentChartVocalsPaths.clear();
		// 键必须用向导当时那把（= 落地文件名里的 postfix），不能事后重算
		if (res.playerVocalPath != null)
			Paths.currentChartVocalsPaths.set(res.playerPostfix.toLowerCase(), res.playerVocalPath);
		if (res.opponentVocalPath != null)
			Paths.currentChartVocalsPaths.set(res.opponentPostfix.toLowerCase(), res.opponentVocalPath);

		// 玩家真的导了人声 → 谱面按「有人声」算，不然 loadMusic 会跳过人声轨、白导。
		// 只取消不导时保持谱面原值（取消不等于宣布这首歌没有人声）。
		if ((res.playerVocalPath != null || res.opponentVocalPath != null) && PlayState.SONG != null)
			PlayState.SONG.needsVoices = true;
	}

	/** 向导留下的提示（替换/沿用已有文件、格式不支持、复制失败）拼进同一行输出。 */
	function audioWizardSuffix(res:ChartAudioImportResult):String
	{
		if (res == null || res.warnings == null || res.warnings.length < 1) return '';
		return ' [' + res.warnings.join('; ') + ']';
	}

	/**
	 * 缺 Inst 时谱面会在第一个 section 截断（Conductor 没有音轨不推进）。
	 * 有 Inst 直接 proceed()；否则弹三按钮警告：手动选择音轨 / 导出谱面 JSON / 取消打开。
	 * @param loadedChart 待载入的谱面（导出用）
	 * @param res 音频向导结果，用 hasInst 判断
	 * @param proceed 真正载入编辑器的闭包（setChartDirectoryFromPath → loadChart → prepareReload…）
	 * @param allowPathLookup 仅引擎管理的谱面目录允许按歌名/songs 布局复核；
	 *        外部散落目录必须靠用户手选（混杂目录里按名字命中别人的音轨毫无意义）
	 */
	function loadChartOrWarnNoInst(loadedChart:SwagSong, res:ChartAudioImportResult, proceed:Void->Void, allowPathLookup:Bool = false)
	{
		if (res.hasInst)
		{
			proceed();
			return;
		}

		// 管理目录复核：向导只扫谱面目录，但引擎按歌名/模组/内容包还能解析到音轨
		// （mods/<mod>/songs/<歌>/Inst.ogg、内容包 songs/ 等）。能播就别拦着让用户重导一遍。
		if (allowPathLookup && Paths.hasInst(loadedChart != null ? loadedChart.song : null, true, chartAudioCategory, res.targetDir))
		{
			showOutput('Instrumental resolved by path lookup (outside the chart folder).' + audioWizardSuffix(res));
			proceed();
			return;
		}

		openSubState(new BasePrompt(640, 210,
			'No instrumental (Inst) was selected.\nWithout it the chart stops at the first section.\n\nSelect an audio file, export the chart as JSON, or cancel?',
			function(state:BasePrompt)
			{
				var btnY:Float = state.bg.y + state.bg.height - 60;

				// 手动选择音轨：直接落到规范名 inst.<ext>（引擎下次打开也能自己找到），
				// 规范名已被占用时才退到 selected-inst.<ext>，靠 currentChartInstPath 指过去。
				var selectBtn:PsychUIButton = new PsychUIButton(0, btnY, 'Select Audio', function()
				{
					state.close();
					if (!fileDialog.completed) return;
					fileDialog.open(null, 'Select Instrumental (Inst)', [new FileFilter('Audio (ogg/mp3)', '*.ogg;*.mp3')],
						function()
						{
							var src:String = fileDialog.path.replace('\\', '/');
							if (src.length < 1) return;
							var ext:String = src.toLowerCase().endsWith('.mp3') ? '.mp3' : '.ogg';
							var dir:String = (res.targetDir != null && res.targetDir.length > 0)
								? res.targetDir
								: ((Paths.currentChartDirectory != null ? Paths.currentChartDirectory : '') + '/');
							if (!dir.endsWith('/')) dir += '/';
							var dst:String = dir + 'inst' + ext;
							if (FileSystem.exists(dst))
								dst = dir + 'selected-inst' + ext;
							try
							{
								File.copy(src, dst);
							}
							catch (e:Dynamic)
							{
								showOutput('Error importing audio: $e', true);
								return;
							}
							res.instPath = dst;
							res.hasInst = true;
							res.anyImported = true;
							proceed();
						},
						function() showOutput('Open cancelled: no instrumental selected.'),
						function() showOutput('Error reading audio file.', true)
					);
				});
				selectBtn.normalStyle.bgColor = FlxColor.GREEN;
				selectBtn.normalStyle.textColor = FlxColor.WHITE;
				selectBtn.cameras = state.cameras;
				selectBtn.screenCenter(X);
				selectBtn.x -= 190;
				state.add(selectBtn);

				// 导出谱面 JSON
				var exportBtn:PsychUIButton = new PsychUIButton(0, btnY, 'Export Chart JSON', function()
				{
					state.close();
					if (!fileDialog.completed) return;
					var chartData:String = PsychJsonPrinter.print(loadedChart, ['sectionNotes', 'events']);
					var chartName:String = Paths.formatToSongPath(loadedChart.song) + '.json';
					fileDialog.save(chartName, chartData,
						function() showOutput('Chart exported to: ${fileDialog.path}'),
						null,
						function() showOutput('Error exporting chart!', true));
				});
				exportBtn.normalStyle.bgColor = FlxColor.GREEN;
				exportBtn.normalStyle.textColor = FlxColor.WHITE;
				exportBtn.cameras = state.cameras;
				exportBtn.screenCenter(X);
				state.add(exportBtn);

				// 取消打开
				var cancelBtn:PsychUIButton = new PsychUIButton(0, btnY, 'Cancel', function()
				{
					state.close();
					showOutput('Open cancelled: no instrumental selected.');
				});
				cancelBtn.normalStyle.bgColor = FlxColor.RED;
				cancelBtn.normalStyle.textColor = FlxColor.WHITE;
				cancelBtn.cameras = state.cameras;
				cancelBtn.screenCenter(X);
				cancelBtn.x += 190;
				state.add(cancelBtn);
			}));
	}

	function loadChartFromAnyPath(path:String)
	{
		if (ChartConverter.detectFormat(path) != null)
			openChartImportDialog(path);
		else if (path.toLowerCase().endsWith('.json'))
			loadChartFromFile(path);
		else showOutput('Unsupported chart file: $path', true);
	}

	function loadChartFromFile(filePath:String)
	{
		try
		{
			// 检查文件是否存在
			if (!FileSystem.exists(filePath))
			{
				showOutput('Error: File not found: $filePath', true);
				return;
			}

			var loadedChart:SwagSong = Song.parseJSON(File.getContent(filePath), filePath.substr(filePath.lastIndexOf('/') + 1));
			if (loadedChart == null || !Reflect.hasField(loadedChart, 'song'))
			{
				showOutput('Error: File loaded is not a Psych Engine/FNF chart.', true);
				return;
			}

			var func:Void->Void = function()
			{
				setChartDirectoryFromPath(filePath);
				loadChart(loadedChart);
				Song.chartPath = filePath;
				reloadNotesDropdowns();
				prepareReload();
				showOutput('Opened chart "${filePath}" successfully!');
			};

			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
			else func();
		}
		catch(e:Exception)
		{
			showOutput('Error: ${e.message}', true);
			trace(e.stack);
		}
	}

	function loadVSliceChartFromFolder(folderOrFilePath:String, ?difficulty:String = null, ?variant:Null<String> = null)
	{
		try
		{
			var normalizedPath:String = folderOrFilePath.replace('\\', '/');
			var baseFolder:String = normalizedPath;
			var chartFileName:String = null;
			var metadataFileName:String = null;
			var lowerPath:String = normalizedPath.toLowerCase();

			if (lowerPath.endsWith('.json'))
			{
				var lastSlash:Int = normalizedPath.lastIndexOf('/');
				baseFolder = normalizedPath.substring(0, lastSlash);
				chartFileName = normalizedPath.substring(lastSlash + 1);
				if (chartFileName.toLowerCase().indexOf('metadata') != -1)
				{
					metadataFileName = chartFileName;
					chartFileName = null;
				}
			}

			if (!FileSystem.exists(baseFolder) || !FileSystem.isDirectory(baseFolder))
			{
				showOutput('Error: V-Slice folder not found: $baseFolder', true);
				return;
			}

			var files:Array<String> = FileSystem.readDirectory(baseFolder);
			if (chartFileName == null)
			{
				var wantedVariant:String = variant;
				if (wantedVariant == null && metadataFileName != null)
					wantedVariant = ChartSourceSelectSubstate.getVariantNameFromFile(metadataFileName);

				for (file in files)
				{
					if (file.startsWith('.') || !file.toLowerCase().endsWith('.json') || file.toLowerCase().indexOf('metadata') != -1) continue;
					if (wantedVariant == null || ChartSourceSelectSubstate.getVariantNameFromFile(file).toLowerCase() == wantedVariant.toLowerCase())
					{
						chartFileName = file;
						break;
					}
				}
			}

			if (chartFileName == null && FileSystem.exists('$baseFolder/chart.json')) chartFileName = 'chart.json';
			if (chartFileName == null)
			{
				showOutput('Error: V-Slice chart file not found in: $baseFolder', true);
				return;
			}

			// Match metadata to the selected chart variant before falling back to shared metadata.
			var chartVariant:String = ChartSourceSelectSubstate.getVariantNameFromFile(chartFileName).toLowerCase();
			if (metadataFileName == null)
			{
				for (file in files)
				{
					if (file.startsWith('.') || !file.toLowerCase().endsWith('.json') || file.toLowerCase().indexOf('metadata') == -1) continue;
					if (ChartSourceSelectSubstate.getVariantNameFromFile(file).toLowerCase() == chartVariant)
					{
						metadataFileName = file;
						break;
					}
				}
				if (metadataFileName == null && FileSystem.exists('$baseFolder/metadata.json')) metadataFileName = 'metadata.json';
			}
			
			var chartPath:String = '$baseFolder/$chartFileName';
			var metadataPath:String = '$baseFolder/$metadataFileName';
			
			if (chartFileName == null || !FileSystem.exists(chartPath))
			{
				showOutput('Error: V-Slice chart file not found in: $baseFolder', true);
				return;
			}
			if (metadataFileName == null || !FileSystem.exists(metadataPath))
			{
				showOutput('Error: V-Slice metadata file not found in: $baseFolder', true);
				return;
			}

			var chart:VSliceChart = cast Json.parse(File.getContent(chartPath));
			var metadata:VSliceMetadata = cast Json.parse(File.getContent(metadataPath));
			if(chart == null || chart.version == null || chart.notes == null || chart.scrollSpeed == null)
			{
				showOutput('Error: File loaded is not a valid FNF V-Slice chart.', true);
				return;
			}
			if(metadata == null || metadata.version == null || metadata.playData == null || metadata.songName == null ||
				metadata.playData.difficulties == null || metadata.timeChanges == null || metadata.timeChanges.length < 1)
			{
				showOutput('Error: File loaded is not a valid FNF V-Slice metadata.', true);
				return;
			}

			// Metadata describes the package; notes in the selected chart define its actual difficulties.
			var chartDifficulties:Array<String> = Reflect.fields(chart.notes);
			var availableDifficulties:Array<String> = [];
			for (metaDifficulty in metadata.playData.difficulties)
			{
				for (chartDifficulty in chartDifficulties)
				{
					if (Paths.formatToSongPath(metaDifficulty) == Paths.formatToSongPath(chartDifficulty))
					{
						availableDifficulties.push(chartDifficulty);
						break;
					}
				}
			}
			for (chartDifficulty in chartDifficulties)
				if (availableDifficulties.indexOf(chartDifficulty) == -1) availableDifficulties.push(chartDifficulty);

			if (availableDifficulties.length < 1)
			{
				showOutput('Error: No difficulty found in the selected V-Slice variant.', true);
				return;
			}
			metadata.playData.difficulties = availableDifficulties;

			var pack:PsychPackage = VSlice.convertToPsych(chart, metadata);
			if(pack == null || pack.difficulties == null) return;
			
			var diffs:Array<String> = metadata.playData.difficulties.copy();
			var defaultDiff:String = Paths.formatToSongPath(Difficulty.getDefault());
			var firstChart:SwagSong = null;
			
			// 如果指定了难度，优先使用指定的难度
			if (difficulty != null && difficulty.length > 0)
			{
				var targetDiff:String = Paths.formatToSongPath(difficulty);
				if (pack.difficulties.exists(targetDiff))
				{
					firstChart = pack.difficulties.get(targetDiff);
				}
			}
			
			// 如果没有找到指定难度，使用第一个可用难度
			if (firstChart == null)
			{
				for (diff in diffs)
				{
					if(pack.difficulties.exists(diff))
					{
						firstChart = pack.difficulties.get(diff);
						break;
					}
				}
			}
			
			if(firstChart == null)
			{
				showOutput('Error: No valid difficulty found in the V-Slice chart.', true);
				return;
			}

			var func:Void->Void = function()
			{
				loadChart(firstChart);
				Song.chartPath = chartPath;
				reloadNotesDropdowns();
				prepareReload();
				
				var variantInfo:String = (variant != null && variant != 'default') ? ' (variant: $variant)' : '';
				showOutput('Opened V-Slice chart from "${baseFolder}" successfully!$variantInfo');
			};

			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
			else func();
		}
		catch(e:Exception)
		{
			showOutput('Error: ${e.message}', true);
			trace(e.stack);
		}
	}

	function openChartImportDialog(filePath:String)
	{
		var info:ChartImportInfo = null;
		try
		{
			info = ChartConverter.probe(filePath);
		}
		catch(e:Dynamic)
		{
			showOutput('Error: ${Std.string(e)}', true);
			return;
		}

		ClientPrefs.toggleVolumeKeys(false);
		var dialog:ChartImportDialog = new ChartImportDialog(ChartImportDialog.MODE_IMPORT, info.keys, info.keys, info.diffs, info.formatLabel,
			info.format, info.title, info.midiParts);
		dialog.onConfirm = function(opts:ChartConvertOptions)
		{
			performChartImport(filePath, opts.diff, opts.convertKeys ? opts.targetKeys : info.keys, opts.action, opts.extractAudio,
				opts.midiParts, opts.midiLaneMode, opts.funkinKeys);
		};
		dialog.onCancel = function()
		{
			showOutput('Chart import cancelled');
		};
		openSubState(dialog);
	}

	/**
	 * 统一谱面导入（.sm/.ssc/.osu/.osz/.qua/.qp/.mid/.mc → SwagSong）
	 * ACTION_LOAD 直接载入编辑器；ACTION_SAVE 先存转换后的 Psych JSON 再询问是否载入
	 * @param extractAudio 仅 .osz 有效：保存时把包内音频一起落到输出目录
	 * @param midiPartIds 仅 MIDI：选中的声部 id（null = 优先级最高的那一条）
	 * @param midiLaneMode 仅 MIDI：音高 → 轨道映射
	 * @param funkinKeys true = 转成 FNF 4K+4K 双人布局（每侧 4 轨）
	 */
	function performChartImport(filePath:String, diff:String, targetKeys:Int, action:Int, extractAudio:Bool = false,
			?midiPartIds:Array<Int>, midiLaneMode:String = 'range', funkinKeys:Bool = false)
	{
		try
		{
			var loadedChart:SwagSong = ChartConverter.importChart(filePath, diff, targetKeys, midiPartIds, midiLaneMode, funkinKeys);
			if(loadedChart == null || !Reflect.hasField(loadedChart, 'song'))
			{
				showOutput('Error: Unable to read chart file', true);
				return;
			}

			if(action == ChartImportDialog.ACTION_SAVE)
			{
				// 保存转换后的 Psych JSON（可选继续载入编辑器）
				fileDialog.openDirectory('Save Converted Psych JSON', function()
				{
					var path:String = fileDialog.path.replace('\\', '/');
					if(!path.endsWith('/')) path += '/';

					var chartName:String = Paths.formatToSongPath(loadedChart.song);
					if(chartName == null || chartName.length == 0) chartName = 'converted';
					var savePath:String = path + chartName + '.json';
					var saveData:String = PsychJsonPrinter.print(loadedChart, ['sectionNotes', 'events']);

					overwriteCheck(savePath, chartName + '.json', saveData, function()
					{
						// .osz 里的音频一起落地，省得用户再去解包（失败不影响谱面本身）
						var audioPath:String = extractAudio ? extractOszAudio(filePath, path) : null;
						if(audioPath != null)
							showOutput('Audio extracted to: $audioPath');

						// 所有格式统一：谱面自带音频声明行就按声明定位；保存目标是引擎管理目录时
						// 可信任同目录音频，其余（下载目录混着多首歌）一律要求手动选，不按名字猜。
						var managedOut:Bool = isManagedChartDirectory(path);
						var wizard:ChartAudioImportWizard = new ChartAudioImportWizard();
						wizard.importVocals = true; // 要不要人声由玩家在向导里决定，不看谱面 needsVoices
						wizard.allowFolderScan = managedOut;
						// 谱面就写在这个目录里，同名音轨视为这张谱面的，允许替换
						wizard.overwrite = true;
						// osz 的解包音频即包内 .osu 声明的音轨落地结果，和 .osu 的 AudioFilename 同等对待。
						var declared:String = getDeclaredAudio(filePath);
						wizard.declaredAudioPath = (declared == null) ? audioPath : declared;
						applyAudioWizardPostfixes(wizard, loadedChart);
						wizard.start(path, function(res:ChartAudioImportResult)
						{
						openSubState(new BasePrompt(400, 150, 'Import Complete', function(state:BasePrompt)
						{
							var btnY:Float = state.bg.y + state.bg.height - 70;

							var yesBtn:PsychUIButton = new PsychUIButton(0, btnY, 'Yes, load to editor', function()
							{
								state.close();

								var proceed:Void->Void = function()
								{
									GRID_COLUMNS_PER_PLAYER = funkinKeys ? 4 : targetKeys;
									setChartDirectoryFromPath(savePath);
									loadChart(loadedChart);
									applyWizardAudioPaths(res);
									Song.chartPath = savePath;
									reloadNotesDropdowns();
									rebuildChartLayout();
									prepareReload();
									showOutput('Chart loaded from: ' + savePath
										+ (res.anyImported ? ' (audio imported)' : (res.hasInst ? ' (audio detected)' : ' (no audio)'))
										+ audioWizardSuffix(res));
									maybeOpenMidiLivePanel(filePath, midiPartIds, midiLaneMode, targetKeys, funkinKeys);
								};

								var afterWarn:Void->Void = function()
								{
									if (!ignoreProgressCheckBox.checked)
										openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', proceed));
									else
										proceed();
								};
								loadChartOrWarnNoInst(loadedChart, res, afterWarn, managedOut);
							});
							yesBtn.normalStyle.bgColor = FlxColor.GREEN;
							yesBtn.normalStyle.textColor = FlxColor.WHITE;
							yesBtn.cameras = state.cameras;
							yesBtn.screenCenter(X);
							yesBtn.x -= 100;
							state.add(yesBtn);

							var noBtn:PsychUIButton = new PsychUIButton(0, btnY, 'No, just save', function()
							{
								state.close();
								showOutput('Chart converted and saved successfully: ' + savePath
									+ (res.anyImported ? ' (audio imported)' : '') + audioWizardSuffix(res));
							});
							noBtn.cameras = state.cameras;
							noBtn.screenCenter(X);
							noBtn.x += 100;
							state.add(noBtn);

							var infoTxt:FlxText = new FlxText(0, state.bg.y + 60, state.bg.width,
								'Chart saved successfully!\nWould you like to load it into the editor?', 18);
							infoTxt.setFormat(null, 18, FlxColor.WHITE, CENTER);
							infoTxt.cameras = state.cameras;
							state.add(infoTxt);
						}
						));
						});
					}, true);
				});
			}
			else
			{
				var func:Void->Void = function()
				{
					GRID_COLUMNS_PER_PLAYER = funkinKeys ? 4 : targetKeys;

					// 所有格式统一走音频向导，只对缺 Inst 弹警告；不按谱面格式特化。
					// 声明了音频行就按声明定位；管理目录可信任同目录音频，
					// 外部散落目录（下载目录混着多首歌）一律要求手动选 Inst / 人声。
					var srcDir:String = filePath.substring(0, filePath.lastIndexOf('/') + 1);
					var managedDir:Bool = isManagedChartDirectory(filePath);
					var wizard:ChartAudioImportWizard = new ChartAudioImportWizard();
					wizard.importVocals = true; // 要不要人声由玩家在向导里决定，不看谱面 needsVoices
					wizard.allowFolderScan = managedDir;
					// 管理目录里的同名文件属于这张谱面，可以替换；外部目录绝不覆盖别人的音轨
					wizard.overwrite = managedDir;
					wizard.declaredAudioPath = getDeclaredAudio(filePath);
					applyAudioWizardPostfixes(wizard, loadedChart);
					wizard.start(srcDir, function(res:ChartAudioImportResult)
					{
						var proceed:Void->Void = function()
						{
							setChartDirectoryFromPath(filePath);
							loadChart(loadedChart);
							applyWizardAudioPaths(res);
							Song.chartPath = null;
							reloadNotesDropdowns();
							rebuildChartLayout();
							prepareReload();
							showOutput('${targetKeys}K chart loaded from: ' + filePath
								+ (res.anyImported ? ' (audio imported)' : (res.hasInst ? ' (audio detected)' : ' (no audio)'))
								+ audioWizardSuffix(res));
							maybeOpenMidiLivePanel(filePath, midiPartIds, midiLaneMode, targetKeys, funkinKeys);
						};
						loadChartOrWarnNoInst(loadedChart, res, proceed, managedDir);
					});
				};

				if (!ignoreProgressCheckBox.checked)
					openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
				else
					func();
			}
		}
		catch(e:Dynamic)
		{
			showOutput('Error: ${Std.string(e)}', true);
			trace(e);
		}
	}
	/** MIDI 导入完成后才打开实时面板；其他格式一律不创建会话 */
	function maybeOpenMidiLivePanel(path:String, ?ids:Array<Int>, laneMode:String = 'range', keys:Int = 4, funkinKeys:Bool = false)
	{
		if(ChartConverter.detectFormat(path) != 'mid') return;
		closeMidiLivePanel();
		try
		{
			var session:MidiLiveSession = new MidiLiveSession(path, ids, laneMode, keys, funkinKeys);
			if(session.parts.length <= 0) return;
			// 导入生成的谱面里只有这批音符，后续 Apply 按 midi_live 标记替换它们
			for(note in notes) note.ID = MIDI_LIVE_NOTE_ID;

			midiLiveSession = session;
			midiLivePanel = new MidiLivePanel(session, camUI);
			midiLivePanel.onOptionsChanged = refreshMidiPreview;
			midiLivePanel.onApply = applyMidiLiveNotes;
			midiLivePanel.onClose = closeMidiLivePanel;
			add(midiLivePanel);
			refreshMidiPreview();
			showOutput('MIDI Live panel opened - tune tracks, then Apply to chart');
		}
		catch(e:Dynamic)
		{
			showOutput('Error: Unable to open MIDI Live panel: ${Std.string(e)}', true);
		}
	}

	function closeMidiLivePanel()
	{
		if(midiLivePanel != null)
		{
			remove(midiLivePanel);
			midiLivePanel.destroy();
			midiLivePanel = null;
		}
		midiLiveSession = null;
		refreshMidiPreview();
	}

	/** ghost 只画当前节，不进 notes、不吃点击，也不依赖当前谱面列数（切键数时预览立即对齐） */
	function refreshMidiPreview()
	{
		if(midiGhostNotes == null) return;
		for(ghost in midiGhostNotes.members.copy())
		{
			midiGhostNotes.remove(ghost, true);
			ghost.destroy();
		}
		if(midiLiveSession == null || midiLivePanel == null || !midiLivePanel.previewEnabled) return;
		if(PlayState.SONG == null || cachedSectionTimes.length < 2) return;

		var minTime:Float = getMinNoteTime(curSec);
		var maxTime:Float = getMaxNoteTime(curSec);
		var size:Int = Std.int(GRID_SIZE * 0.7);
		for(data in midiLiveSession.buildSongData())
		{
			var t:Float = data[0];
			if(t < minTime || t >= maxTime) continue;
			var lane:Int = Std.int(data[1]);
			var ghost:FlxSprite = new FlxSprite().makeGraphic(size, size, FlxColor.fromString('0xFF66FF66'), true);
			ghost.alpha = 0.55;
			ghost.scrollFactor.x = 0;
			ghost.x = gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0) + lane * GRID_SIZE + (GRID_SIZE - size) / 2;
			var noteY:Float = ((t - cachedSectionTimes[curSec]) / cachedSectionCrochets[curSec]) * GRID_SIZE * 4 * curZoom
				+ cachedSectionRow[curSec] * GRID_SIZE * curZoom;
			ghost.y = noteY + (GRID_SIZE - size) / 2;
			midiGhostNotes.add(ghost);
		}
	}

	/** 用当前选择替换谱面里上一次 MIDI Live 写入的音符；不改 BPM / section，不重置播放位置 */
	function applyMidiLiveNotes()
	{
		if(midiLiveSession == null || PlayState.SONG == null || cachedSectionTimes.length < 2) return;

		var wantCols:Int = midiLiveSession.funkinKeys ? 4 : midiLiveSession.keys;
		if(wantCols != GRID_COLUMNS_PER_PLAYER)
		{
			GRID_COLUMNS_PER_PLAYER = wantCols;
			Reflect.setField(PlayState.SONG, 'mania', wantCols - 1);
			Reflect.setField(PlayState.SONG, 'keyCount', wantCols);
			Reflect.setField(PlayState.SONG, 'keycount', wantCols);
			rebuildChartLayout();
			for(note in notes) positionNoteXByData(note);
		}

		var lastEnd:Float = cachedSectionTimes[cachedSectionTimes.length - 1] - 0.001;
		var fresh:Array<MetaNote> = [];
		for(data in midiLiveSession.buildSongData())
		{
			var t:Float = data[0];
			if(t < 0) t = 0;
			if(t > lastEnd) continue; // _cacheSections 会把越界 note 夹回节末并写回，这里直接丢弃
			var secNum:Int = 0;
			for(i in 0...(cachedSectionTimes.length - 1))
			{
				if(cachedSectionTimes[i + 1] > t) { secNum = i; break; }
			}
			var note:MetaNote = createNote([t, data[1], data[2]], secNum);
			note.ID = MIDI_LIVE_NOTE_ID;
			fresh.push(note);
		}

		var old:Array<MetaNote> = [];
		for(note in notes)
			if(note != null && note.ID == MIDI_LIVE_NOTE_ID) old.push(note);
		for(note in old)
		{
			notes.remove(note);
			selectedNotes.remove(note);
			curRenderedNotes.remove(note);
		}
		for(note in fresh) notes.push(note);
		notes.sort(PlayState.sortByTime);
		addUndoAction(MOVE_NOTE, {originalNotes: old, movedNotes: fresh, originalEvents: [], movedEvents: []});

		updateChartData();
		softReloadNotes();
		showOutput('MIDI applied: ${fresh.length} notes (Ctrl+Z to undo)');
	}

	function loadFileList(mainFolder:String, ?optionalList:String = null, ?fileTypes:Array<String> = null)
	{
		if(fileTypes == null) fileTypes = ['.json'];

		var fileList:Array<String> = [];
		if(optionalList != null)
		{
			for (file in Mods.mergeAllTextsNamed(optionalList))
			{
				file = file.trim();
				if(file.length > 0 && !fileList.contains(file))
					fileList.push(file);
			}
		}

		for (directory in Mods.directoriesWithContentShared(mainFolder))
		{
			for (file in FileSystem.readDirectory(directory))
			{
				var path = haxe.io.Path.join([directory, file.trim()]);
				if (!FileSystem.isDirectory(path) && !file.startsWith('readme.'))
				{
					for (fileType in fileTypes)
					{
						var fileToCheck:String = file.substr(0, file.length - fileType.length);
						if(fileToCheck.length > 0 && path.endsWith(fileType) && !fileList.contains(fileToCheck))
						{
							fileList.push(fileToCheck);
							break;
						}
					}
				}
			}
		}
		return fileList;
	}
	
	function loadCharacterFile(char:String):CharacterFile
	{
		if(char != null)
		{
			try
			{
				var path:String = Paths.getPath('characters/' + char + '.json', TEXT);
				var unparsedJson:String = Paths.assetText(path);
				return cast Json.parse(unparsedJson);
			}
			catch (e:Dynamic) {}
		}
		return null;
	}
	
	var overwriteSavedSomething:Bool = false;
	function overwriteCheck(savePath:String, overwriteName:String, saveData:String, continueFunc:Void->Void = null, ?continueOnCancel:Bool = false)
	{
		if(FileSystem.exists(savePath))
		{
			openSubState(new Prompt('Overwrite: "$overwriteName"?', function()
			{
				overwriteSavedSomething = true;
				File.saveContent(savePath, saveData);
				if(continueFunc != null) continueFunc();
			},
			continueOnCancel ? (function() if(continueFunc != null) continueFunc()) : null));
		}
		else
		{
			overwriteSavedSomething = true;
			File.saveContent(savePath, saveData);
			if(continueFunc != null) continueFunc();
		}
	}

	// Undo/Redo stuff
	var undoActions:Array<UndoStruct> = [];
	var currentUndo:Int = 0;
	function addUndoAction(action:UndoAction, data:Dynamic)
	{
		previewStripDirty = true;
		function destroyFromArr(arr:Array<MetaNote>)
		{
			if(arr == null || arr.length < 1) return;

			for (note in arr)
				if(note != null)
					note.destroy();
		}

		//trace('pushed action: $action');
		if(currentUndo > 0) undoActions = undoActions.slice(currentUndo);
		currentUndo = 0;
		undoActions.insert(0, {action: action, data: data});
		while(undoActions.length > 15)
		{
			var lastAction:UndoStruct = undoActions.pop();
			if(lastAction != null)
			{
				switch(lastAction.action)
				{
					case DELETE_NOTE:
						destroyFromArr(lastAction.data.notes);
						destroyFromArr(lastAction.data.events);
					case MOVE_NOTE:
						destroyFromArr(lastAction.data.originalNotes);
						destroyFromArr(lastAction.data.originalEvents);
					default:
				}
			}
		}
	}

	function undo()
	{
		if(isMovingNotes || currentUndo >= undoActions.length)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.4);
			return;
		}

		var action:UndoStruct = undoActions[currentUndo];
		switch(action.action)
		{
			case ADD_NOTE:
				actionRemoveNotes(action.data.notes, action.data.events);

			case DELETE_NOTE:
				actionPushNotes(action.data.notes, action.data.events);

			case MOVE_NOTE:
				actionRemoveNotes(action.data.movedNotes, action.data.movedEvents);
				actionPushNotes(action.data.originalNotes, action.data.originalEvents);
				onSelectNote();

			case SELECT_NOTE:
				resetSelectedNotes();
				selectedNotes = action.data.old;
				if(lockedEvents) selectedNotes = selectedNotes.filter((note:MetaNote) -> !note.isEvent);
				onSelectNote();
		}
		showOutput('Undo #${currentUndo+1}: ${action.action}');
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		currentUndo++;
		previewStripDirty = true;
	}
	function redo()
	{
		if(isMovingNotes || currentUndo < 1)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.4);
			return;
		}

		currentUndo--;
		var action:UndoStruct = undoActions[currentUndo];
		switch(action.action)
		{
			case ADD_NOTE:
				actionPushNotes(action.data.notes, action.data.events);

			case DELETE_NOTE:
				actionRemoveNotes(action.data.notes, action.data.events);

			case MOVE_NOTE:
				actionRemoveNotes(action.data.originalNotes, action.data.originalEvents);
				actionPushNotes(action.data.movedNotes, action.data.movedEvents);
				onSelectNote();

			case SELECT_NOTE:
				resetSelectedNotes();
				selectedNotes = action.data.current;
				if(lockedEvents) selectedNotes = selectedNotes.filter((note:MetaNote) -> !note.isEvent);
				onSelectNote();
		}
		showOutput('Redo #${currentUndo+1}: ${action.action}');
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		previewStripDirty = true;
	}

	function actionPushNotes(dataNotes:Array<MetaNote>, dataEvents:Array<EventMetaNote>)
	{
		resetSelectedNotes();
		if(dataNotes != null && dataNotes.length > 0)
		{
			for (note in dataNotes)
			{
				if(note != null)
				{
					notes.push(note);
					selectedNotes.push(note);
					note.songData[0] = note.strumTime;
					note.songData[1] = note.chartNoteData;
				}
			}
			notes.sort(PlayState.sortByTime);
		}
		if(dataEvents != null && dataEvents.length > 0)
		{
			for (event in dataEvents)
			{
				if(event != null)
				{
					events.push(event);
					selectedNotes.push(event);
					event.songData[0] = event.strumTime;
				}
			}
			events.sort(PlayState.sortByTime);
		}
		softReloadNotes();
	}

	function actionRemoveNotes(dataNotes:Array<MetaNote>, dataEvents:Array<EventMetaNote>)
	{
		if(dataNotes != null && dataNotes.length > 0)
		{
			for (note in dataNotes)
			{
				if(note != null)
				{
					notes.remove(note);
					selectedNotes.remove(note);

					if(note.exists)
					{
						note.colorTransform.redMultiplier = note.colorTransform.greenMultiplier = note.colorTransform.blueMultiplier = 1;
						if(note.animation.curAnim != null) note.animation.curAnim.curFrame = 0;
					}
				}

			}
		}
		if(dataEvents != null && dataEvents.length > 0)
		{
			for (event in dataEvents)
			{
				if(event != null)
				{
					trace(events.remove(event));
					selectedNotes.remove(event);

					if(event.exists)
					{
						event.colorTransform.redMultiplier = event.colorTransform.greenMultiplier = event.colorTransform.blueMultiplier = 1;
						if(event.animation.curAnim != null) event.animation.curAnim.curFrame = 0;
					}
				}
			}
		}
		softReloadNotes();
	}

	function actionReplaceNotes(oldNote:MetaNote, newNote:MetaNote)
	{
		for (act in undoActions)
		{
			for (field in Reflect.fields(act.data))
			{
				var fld:Array<MetaNote> = cast Reflect.field(act.data, field);
				if(fld != null && fld.length > 0)
					for (num => actNote in fld)
						if(actNote == oldNote)
							fld[num] = newNote;
			}
		}
	}

	// 检测重叠音符并按时间轴画成细条：选中=黄，重叠=暗红，其它=灰白
	function updateNotePreviewStrip()
	{
		previewStripDirty = false;
		if(!notePreviewEnabled)
		{
			notePreviewStrip.visible = false;
			return;
		}
		if(notes == null || notes.length < 1)
		{
			notePreviewStrip.visible = false;
			return;
		}

		var stripW:Int = FlxG.width - 40;
		var stripH:Int = 8;
		var stripX:Int = 20;
		var stripY:Int = FlxG.height - 8;
		if(Std.int(notePreviewStrip.width) != stripW || Std.int(notePreviewStrip.height) != stripH)
			notePreviewStrip.makeGraphic(stripW, stripH, 0x00FFFFFF);
		notePreviewStrip.setPosition(stripX, stripY);
		notePreviewStrip.visible = true;
		notePreviewStrip.pixels.fillRect(new Rectangle(0, 0, stripW, stripH), 0x00FFFFFF);

		overlappingNotes.clear();
		var lastTime:Float = cachedSectionTimes != null && cachedSectionTimes.length > 0 ? cachedSectionTimes[cachedSectionTimes.length - 1] : 0;
		if(lastTime <= 0) return;

		// 只按 lane(songData[1]) 分组，避开 MetaNote 的 4 键 colArray 假设
		var lanes:Map<Int, Array<MetaNote>> = new Map();
		for(note in notes)
		{
			if(note == null || note.isEvent) continue;
			var lane:Int = note.songData[1];
			if(!lanes.exists(lane)) lanes.set(lane, []);
			lanes.get(lane).push(note);
		}
		// notes[] 已按 strumTime 排序，分组后每个 lane 天然有序，不用再排一次
		for(laneNotes in lanes)
		{
			for(i in 0...laneNotes.length)
			{
				var a:MetaNote = laneNotes[i];
				var aEnd:Float = a.strumTime + a.sustainLength;
				for(j in i + 1...laneNotes.length)
				{
					var b:MetaNote = laneNotes[j];
					if(b.strumTime > aEnd + 2) break;
					var sameInstant:Bool = Math.abs(b.strumTime - a.strumTime) <= 2;
					var holdOverlap:Bool = a.sustainLength > 0 && b.strumTime <= aEnd;
					if(sameInstant || holdOverlap)
					{
						overlappingNotes.set(a, true);
						overlappingNotes.set(b, true);
					}
				}
			}
		}

		// selectedNotes.contains 是 O(S)：全选时每个 note 都扫一遍会退化成 O(N*S)
		var selectedSet:Map<MetaNote, Bool> = new Map();
		for(n in selectedNotes) if(n != null) selectedSet.set(n, true);

		var px = notePreviewStrip.pixels;
		var rect:Rectangle = new Rectangle(0, 0, 1, stripH);
		for(note in notes)
		{
			if(note == null || note.isEvent) continue;
			rect.x = Std.int(FlxMath.bound(note.strumTime / lastTime, 0, 1) * (stripW - 1));
			var c:Int = 0xFF9E9E9E;
			if(overlappingNotes.exists(note)) c = 0xFF8B0000;
			if(selectedSet.exists(note)) c = 0xFFFFFF00;
			px.fillRect(rect, c);
		}
		// 逐像素改完一次性回写，触发一次纹理上传
		notePreviewStrip.pixels = px;
	}

	/** 读回三条波形的开关/颜色。旧存档只有一个总开关 + 目标单选，这里迁移成对应的一条。 */
	function loadWaveformPrefs():Void
	{
		var legacyColor:String = chartEditorSave.data.waveformColor;
		if(legacyColor == null || legacyColor.length < 6) legacyColor = '0000FF';

		if(chartEditorSave.data.waveformColorInst == null) chartEditorSave.data.waveformColorInst = legacyColor;
		if(chartEditorSave.data.waveformColorPlayer == null) chartEditorSave.data.waveformColorPlayer = legacyColor;
		if(chartEditorSave.data.waveformColorOpp == null) chartEditorSave.data.waveformColorOpp = '8B0000';

		if(chartEditorSave.data.waveformFollowIcons != null)
			waveformFollowIcons = chartEditorSave.data.waveformFollowIcons;

		var hasNewFlags:Bool = chartEditorSave.data.waveformShowInst != null
			|| chartEditorSave.data.waveformShowPlayer != null
			|| chartEditorSave.data.waveformShowOpp != null;
		if(hasNewFlags)
		{
			waveformInst = chartEditorSave.data.waveformShowInst == true;
			waveformPlayer = chartEditorSave.data.waveformShowPlayer == true;
			waveformOpponent = chartEditorSave.data.waveformShowOpp == true;
		}
		else if(chartEditorSave.data.waveformEnabled == true)
		{
			var legacyTarget:String = chartEditorSave.data.waveformTarget;
			if(legacyTarget == 'voc') waveformPlayer = true;
			else if(legacyTarget == 'opp') waveformOpponent = true;
			else waveformInst = true;
		}
	}

	function isWaveformTrackOn(t:WaveformTarget):Bool
	{
		return switch(t)
		{
			case INST: waveformInst;
			case PLAYER: waveformPlayer;
			case OPPONENT: waveformOpponent;
		}
	}

	function setWaveformTrack(t:WaveformTarget, on:Bool):Void
	{
		switch(t)
		{
			case INST:
				waveformInst = on;
				chartEditorSave.data.waveformShowInst = on;
			case PLAYER:
				waveformPlayer = on;
				chartEditorSave.data.waveformShowPlayer = on;
			case OPPONENT:
				waveformOpponent = on;
				chartEditorSave.data.waveformShowOpp = on;
		}
	}

	/** Inst 只用自己的自定义色；人声在「跟随图标」时取角色头像主色，太贴近网格底色就调明度保色相。 */
	function waveformColorFor(t:WaveformTarget):Int
	{
		var customKey:String = switch(t)
		{
			case INST: 'waveformColorInst';
			case PLAYER: 'waveformColorPlayer';
			case OPPONENT: 'waveformColorOpp';
		};
		var custom:String = Reflect.field(chartEditorSave.data, customKey);
		if(custom == null || custom.length < 6) custom = (t == OPPONENT ? '8B0000' : '0000FF');
		var customColor:FlxColor = CoolUtil.colorFromString(custom);

		if(t == INST || !waveformFollowIcons || icons == null) return customColor;

		var iconIndex:Int = (t == PLAYER ? 0 : 1);
		if(icons.length <= iconIndex || icons[iconIndex] == null) return customColor;
		return ensureWaveformContrast(icons[iconIndex].getDominantColor());
	}

	function ensureWaveformContrast(color:Int):Int
	{
		var fg:FlxColor = FlxColor.fromInt(color);
		var bg:FlxColor = (gridColors != null && gridColors.length > 0) ? gridColors[0] : 0xFFDFDFDF;
		if(Math.abs(fg.brightness - bg.brightness) >= 0.22) return color;
		return bg.brightness > 0.5 ? fg.getDarkened(0.35) : fg.getLightened(0.35);
	}

	/** 只换颜色，不重绘像素（颜色输入是逐字符敲的） */
	function applyWaveformColors():Void
	{
		if(waveformSprite == null) return;
		waveformSpriteInst.color = waveformColorFor(INST);
		waveformSprite.color = waveformColorFor(PLAYER);
		waveformSpriteOpp.color = waveformColorFor(OPPONENT);
	}

	function hideWaveforms():Void
	{
		if(waveformSprite == null) return;
		waveformSprite.visible = waveformSpriteOpp.visible = waveformSpriteInst.visible = false;
	}

	function getSoundForTarget(t:WaveformTarget):FlxSound
	{
		return switch(t)
		{
			case INST: FlxG.sound.music;
			case PLAYER: vocals;
			case OPPONENT: opponentVocals;
		}
	}

	function sampleWaveform(t:WaveformTarget):Array<Array<Array<Float>>>
	{
		if(curSec < 0 || curSec + 1 >= cachedSectionTimes.length) return [[[0], [0]], [[0], [0]]];
		var key:String = t + '|' + curSec + '|' + audioGeneration + '|' + Std.int(gridBg.height);
		var cached:Array<Array<Array<Float>>> = waveformCache.get(key);
		if(cached != null) return cached;

		var result:Array<Array<Array<Float>>> = [[[0], [0]], [[0], [0]]];
		var sound:FlxSound = getSoundForTarget(t);
		@:privateAccess
		if(sound != null && sound._sound != null && sound._sound.__buffer != null)
		{
			var bytes:Bytes = sound._sound.__buffer.data.toBytes();
			var fresh:Array<Array<Array<Float>>> = [[[0], [0]], [[0], [0]]];
			result = waveformData(sound._sound.__buffer, bytes, cachedSectionTimes[curSec] - Conductor.offset, cachedSectionTimes[curSec+1] - Conductor.offset, 1, fresh, Std.int(gridBg.height));
		}
		waveformCache.set(key, result);
		return result;
	}

	// 波形像素直接画白色，染色交给 sprite.color（三条各自上色）
	function drawWaveformInto(sprite:FlxSprite, data:Array<Array<Array<Float>>>, centerX:Float, width:Int, height:Int)
	{
		if(Std.int(sprite.width) != width || Std.int(sprite.height) != height)
		{
			if(sprite.pixels != null)
			{
				sprite.pixels.dispose();
				sprite.pixels.disposeImage();
			}
			// unique 必须 true：makeGraphic 默认按「尺寸+颜色」共用 FlxGraphic，
			// Player/Opponent 两条同宽同色会拿到同一张位图，后画的那条会覆盖掉前一条
			sprite.makeGraphic(width, height, 0x00FFFFFF, true);
		}
		sprite.pixels.fillRect(new Rectangle(0, 0, width, height), 0x00FFFFFF);

		var gSize:Int = Std.int(GRID_SIZE * 8);
		var hSize:Float = gSize / 2;
		var lminArr:Array<Float> = data[0][0];
		var lmaxArr:Array<Float> = data[0][1];
		var rminArr:Array<Float> = data[1][0];
		var rmaxArr:Array<Float> = data[1][1];
		var length:Int = Std.int(Math.max(Math.max(lminArr.length, lmaxArr.length), Math.max(rminArr.length, rmaxArr.length)));
		for(index in 0...length)
		{
			var lmin:Float = FlxMath.bound((index < lminArr.length ? lminArr[index] : 0) * (gSize / 1.12), -hSize, hSize) / 2;
			var lmax:Float = FlxMath.bound((index < lmaxArr.length ? lmaxArr[index] : 0) * (gSize / 1.12), -hSize, hSize) / 2;
			var rmin:Float = FlxMath.bound((index < rminArr.length ? rminArr[index] : 0) * (gSize / 1.12), -hSize, hSize) / 2;
			var rmax:Float = FlxMath.bound((index < rmaxArr.length ? rmaxArr[index] : 0) * (gSize / 1.12), -hSize, hSize) / 2;
			var leftX:Float = centerX - (lmin + rmin);
			var leftW:Float = (lmin + rmin) + (lmax + rmax);
			if(leftW > 0)
				sprite.pixels.fillRect(new Rectangle(leftX, index, leftW, 1), FlxColor.WHITE);
		}
	}

	function updateWaveform()
	{
		#if (lime_cffi && !macro)
		if(curSec < 0 || curSec + 1 >= cachedSectionTimes.length || !(waveformInst || waveformPlayer || waveformOpponent))
		{
			hideWaveforms();
			return;
		}

		// 固定位置：Inst 整条居中垫底，Player 占左半（玩家列），Opponent 占右半（对手列）
		var width:Int = Std.int(GRID_SIZE * GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS);
		var height:Int = Std.int(gridBg.height);
		var halfW:Int = Std.int(width / 2);
		var oppW:Int = width - halfW;
		var baseX:Float = gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0);

		hideWaveforms();
		waveformSpriteInst.x = waveformSprite.x = baseX;
		waveformSpriteOpp.x = baseX + halfW;
		waveformSpriteInst.y = waveformSprite.y = waveformSpriteOpp.y = gridBg.y;
		// 有人声同屏时 Inst 退成背景；只剩 Inst 时保持原亮度，避免看着发灰
		waveformSpriteInst.alpha = (waveformPlayer || waveformOpponent) ? 0.45 : 1;
		waveformSprite.alpha = waveformSpriteOpp.alpha = 1;

		applyWaveformColors();

		if(waveformInst)
		{
			waveformSpriteInst.visible = true;
			drawWaveformInto(waveformSpriteInst, sampleWaveform(INST), width / 2, width, height);
		}
		if(waveformPlayer)
		{
			waveformSprite.visible = true;
			drawWaveformInto(waveformSprite, sampleWaveform(PLAYER), halfW / 2, halfW, height);
		}
		if(waveformOpponent)
		{
			waveformSpriteOpp.visible = true;
			drawWaveformInto(waveformSpriteOpp, sampleWaveform(OPPONENT), oppW / 2, oppW, height);
		}
		#else
		hideWaveforms();
		#end
	}

	function waveformData(buffer:AudioBuffer, bytes:Bytes, time:Float, endTime:Float, multiply:Float = 1, ?array:Array<Array<Array<Float>>>, ?steps:Float):Array<Array<Array<Float>>>
	{
		#if (lime_cffi && !macro)
		if (buffer == null || buffer.data == null) return [[[0], [0]], [[0], [0]]];

		var khz:Float = (buffer.sampleRate / 1000);
		var channels:Int = buffer.channels;

		var index:Int = Std.int(time * khz);

		var samples:Float = ((endTime - time) * khz);

		if (steps == null) steps = 1280;

		var samplesPerRow:Float = samples / steps;
		var samplesPerRowI:Int = Std.int(samplesPerRow);

		var gotIndex:Int = 0;

		var lmin:Float = 0;
		var lmax:Float = 0;

		var rmin:Float = 0;
		var rmax:Float = 0;

		var rows:Float = 0;

		var simpleSample:Bool = true;//samples > 17200;
		var v1:Bool = false;

		if (array == null) array = [[[0], [0]], [[0], [0]]];

		while (index < (bytes.length - 1)) {
			if (index >= 0) {
				var byte:Int = bytes.getUInt16(index * channels * 2);

				if (byte > 65535 / 2) byte -= 65535;

				var sample:Float = (byte / 65535);

				if (sample > 0)
					if (sample > lmax) lmax = sample;
				else if (sample < 0)
					if (sample < lmin) lmin = sample;

				if (channels >= 2) {
					byte = bytes.getUInt16((index * channels * 2) + 2);

					if (byte > 65535 / 2) byte -= 65535;

					sample = (byte / 65535);

					if (sample > 0) {
						if (sample > rmax) rmax = sample;
					} else if (sample < 0) {
						if (sample < rmin) rmin = sample;
					}
				}
			}

			v1 = samplesPerRowI > 0 ? (index % samplesPerRowI == 0) : false;
			while (simpleSample ? v1 : rows >= samplesPerRow) {
				v1 = false;
				rows -= samplesPerRow;

				gotIndex++;

				var lRMin:Float = Math.abs(lmin) * multiply;
				var lRMax:Float = lmax * multiply;

				var rRMin:Float = Math.abs(rmin) * multiply;
				var rRMax:Float = rmax * multiply;

				if (gotIndex > array[0][0].length) array[0][0].push(lRMin);
					else array[0][0][gotIndex - 1] = array[0][0][gotIndex - 1] + lRMin;

				if (gotIndex > array[0][1].length) array[0][1].push(lRMax);
					else array[0][1][gotIndex - 1] = array[0][1][gotIndex - 1] + lRMax;

				if (channels >= 2)
				{
					if (gotIndex > array[1][0].length) array[1][0].push(rRMin);
						else array[1][0][gotIndex - 1] = array[1][0][gotIndex - 1] + rRMin;

					if (gotIndex > array[1][1].length) array[1][1].push(rRMax);
						else array[1][1][gotIndex - 1] = array[1][1][gotIndex - 1] + rRMax;
				}
				else
				{
					if (gotIndex > array[1][0].length) array[1][0].push(lRMin);
						else array[1][0][gotIndex - 1] = array[1][0][gotIndex - 1] + lRMin;

					if (gotIndex > array[1][1].length) array[1][1].push(lRMax);
						else array[1][1][gotIndex - 1] = array[1][1][gotIndex - 1] + lRMax;
				}

				lmin = 0;
				lmax = 0;

				rmin = 0;
				rmax = 0;
			}

			index++;
			rows++;
			if(gotIndex > steps) break;
		}

		return array;
		#else
		return [[[0], [0]], [[0], [0]]];
		#end
	}

	/**
	 * 执行谱面导出（.sm / .ssc / .osu / .qua），写到用户选的目录
	 * @param diffName 写入文件的难度名
	 */
	function performChartExport(format:String, diffName:String = 'Challenge'):Void
	{
		fileDialog.openDirectory('Save Chart File', function()
		{
			try
			{
				var path:String = fileDialog.path.replace('\\', '/');
				if(!path.endsWith('/')) path += '/';

				var content:String = ChartConverter.exportChart(PlayState.SONG, format, diffName);
				var fileName:String = Paths.formatToSongPath(PlayState.SONG.song) + '.' + format;
				var savePath:String = path + fileName;

				overwriteCheck(savePath, fileName, content, function()
				{
					showOutput('${format.toUpperCase()} file saved successfully: $savePath');
				});
			}
			catch(e:Dynamic)
			{
				showOutput('Error: ${Std.string(e)}', true);
			}
		});
	}

	/**
	 * 从 .osz 里取出音频并复制成 targetDir/inst.<ext>
	 * @return 落地后的音频路径；包里没有音频或解包失败返回 null
	 */
	function extractOszAudio(oszPath:String, targetDir:String):Null<String>
	{
		var result:ExtractResult = OsuArchiveExtractor.extract(oszPath);
		if(result == null) return null;

		var saved:Null<String> = null;
		try
		{
			if(result.audioPath != null)
			{
				var ext:String = result.audioPath.substr(result.audioPath.lastIndexOf('.'));
				var targetPath:String = targetDir + 'inst' + ext;
				if(!FileSystem.exists(targetPath)) File.copy(result.audioPath, targetPath);
				saved = targetPath;
			}
		}
		catch(e:Dynamic)
		{
			trace('OSZ audio copy failed: $e');
		}
		OsuArchiveExtractor.cleanup(result.tempDir);
		return saved;
	}

}

