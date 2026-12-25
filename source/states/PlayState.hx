package states;

import backend.Highscore;
import backend.StageData;
import backend.WeekData;
import backend.WeekReplay;
import backend.Song;
import backend.Rating;
import backend.PlayMode;

import flixel.FlxBasic;
import flixel.FlxObject;
import flixel.FlxSubState;
import flixel.util.FlxSort;
import flixel.util.FlxStringUtil;
import flixel.input.keyboard.FlxKey;
import openfl.events.KeyboardEvent;

import cutscenes.DialogueBoxPsych;
import cutscenes.PixelDialogueBox;

import states.StoryMenuState;
import states.OldFreeplayState;
#if sys
import states.editors.ChartingState;
import states.editors.CharacterEditorState;
#end

import substates.NewPauseSubState;
import substates.PauseSubState;
import substates.GameOverSubstate;
import substates.ResultsScreen;

#if !flash
#end

import shaders.ErrorHandledShader;

import objects.VideoSprite;
import objects.Note.EventNote;
import objects.*;
import states.stages.*;

#if LUA_ALLOWED
import psychlua.*;
#else
import psychlua.LuaUtils;
import psychlua.HScript;
#end

#if HSCRIPT_ALLOWED
import psychlua.HScript.HScriptInfos;
import crowplexus.iris.Iris;
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Printer;
#end

import backend.Replay as FrameReplay;
import backend.Bread;



/**
 * This is where all the Gameplay stuff happens and is managed
 *
 * here's some useful tips if you are making a mod in source:
 *
 * If you want to add your stage to the game, copy states/stages/Template.hx,
 * and put your stage code there, then, on PlayState, search for
 * "switch (curStage)", and add your stage to that list.
 *
 * If you want to code Events, you can either code it on a Stage file or on PlayState, if you're doing the latter, search for:
 *
 * "function eventPushed" - Only called *one time* when the game loads, use it for precaching events that use the same assets, no matter the values
 * "function eventPushedUnique" - Called one time per event, use it for precaching events that uses different assets based on its values
 * "function eventEarlyTrigger" - Used for making your event start a few MILLISECONDS earlier
 * "function triggerEvent" - Called when the song hits your event's timestamp, this is probably what you were looking for
**/
class PlayState extends MusicBeatState
{
	public static var STRUM_X = 42;
	public static var STRUM_X_MIDDLESCROLL = -278;

	public static var ratingStuff:Array<Dynamic> = [
		['You Suck!', 0.2], //From 0% to 19%
		['Shit', 0.4], //From 20% to 39%
		['Bad', 0.5], //From 40% to 49%
		['Bruh', 0.6], //From 50% to 59%
		['Meh', 0.69], //From 60% to 68%
		['Nice', 0.7], //69%
		['Good', 0.8], //From 70% to 79%
		['Great', 0.9], //From 80% to 89%
		['Sick!', 1], //From 90% to 99%
		['Perfect!!', 1] //The value on this one isn't used actually, since Perfect is always "1"
	];

	//event variables
	private var isCameraOnForcedPos:Bool = false;
	#if STAGE_ERECT
	private var erectCameraTargetTween:FlxTween;
	private var erectCameraZoomTween:FlxTween;
	private var erectCameraBopEnabled:Bool = false;
	private var erectCameraBopRate:Int = 4;
	private var erectCameraBopIntensity:Float = 1;
	#end

	public var boyfriendMap:Map<String, Character> = new Map<String, Character>();
	public var dadMap:Map<String, Character> = new Map<String, Character>();
	public var gfMap:Map<String, Character> = new Map<String, Character>();

	#if HSCRIPT_ALLOWED
	public var hscriptArray:Array<HScript> = [];
	#end

	public var BF_X:Float = 770;
	public var BF_Y:Float = 100;
	public var DAD_X:Float = 100;
	public var DAD_Y:Float = 100;
	public var GF_X:Float = 400;
	public var GF_Y:Float = 130;

	public var songSpeedTween:FlxTween;
	public var songSpeed(default, set):Float = 1;
	public var songSpeedType:String = "multiplicative";
	public var noteKillOffset:Float = 350;

	public var playbackRate(default, set):Float = 1;

	public var boyfriendGroup:FlxSpriteGroup;
	public var dadGroup:FlxSpriteGroup;
	public var gfGroup:FlxSpriteGroup;
	public static var curStage:String = '';
	public static var stageUI(default, set):String = "normal";
	public static var uiPrefix:String = "";
	public static var uiPostfix:String = "";
	public static var isPixelStage(get, never):Bool;

	@:noCompletion
	static function set_stageUI(value:String):String
	{
		uiPrefix = uiPostfix = "";
		if (value != "normal")
		{
			uiPrefix = value.split("-pixel")[0].trim();
			if (value == "pixel" || value.endsWith("-pixel")) uiPostfix = "-pixel";
		}
		return stageUI = value;
	}

	@:noCompletion
	static function get_isPixelStage():Bool
		return stageUI == "pixel" || stageUI.endsWith("-pixel");

	public static var SONG:SwagSong = null;
	public static var isStoryMode:Bool = false;
	public static var storyWeek:Int = 0;
	public static var storyPlaylist:Array<String> = [];
	public static var storyDifficulty:Int = 1;
	public static var inResults:Bool = false;

	public var spawnTime:Float = 2000;

	public var inst:FlxSound;
	public var vocals:FlxSound;
	public var opponentVocals:FlxSound;

	public var dad:Character = null;
	public var gf:Character = null;
	public var boyfriend:Character = null;

	public var notes:NoteRenderLayer;
	public var sustainLayer:NoteRenderLayer; // sustain 的绘制镜像层（仅 sustainBehindStrums 开启时创建）
	public var unspawnNotes:Array<Note> = [];
	public var eventNotes:Array<EventNote> = [];
	/** 已收进 eventNotes 的事件签名，用于折叠「内嵌 + 外置文件」里完全相同的条目（见 makeEvent） */
	private var eventKeys:Map<String, Bool> = new Map<String, Bool>();
	private var eventDuplicates:Int = 0;

	public var camFollow:FlxObject;
	private static var prevCamFollow:FlxObject;

	public var strumLineNotes:FlxTypedGroup<StrumNote> = new FlxTypedGroup<StrumNote>();
	public var opponentStrums:FlxTypedGroup<StrumNote> = new FlxTypedGroup<StrumNote>();
	public var playerStrums:FlxTypedGroup<StrumNote> = new FlxTypedGroup<StrumNote>();
	public var grpNoteSplashes:FlxTypedGroup<NoteSplash> = new FlxTypedGroup<NoteSplash>();
	public var noteHoldCover:NoteHoldCover;

	public var camZooming:Bool = false;
	public var camZoomingMult:Float = 1;
	public var camZoomingDecay:Float = 1;
	private var curSong:String = "";

	public var gfSpeed:Int = 1;
	// 血条本体完全沿用 PE 1.0.4：0~2、初始 1、setter 内直接写 backing field。
	// split coop 的双血条是独立 HUD（见 playerHealth/opponentHealth），绝不接管 health，
	// 否则脚本读 ps.health 会读到 side 的 0~1 值（Nene 的 25% 抬刀就是这么被误触发的）。
	public var health(default, set):Float = 1;
	/** split coop 专用 HUD 数值：每侧各自 0~2（与 health 同尺度），只影响显示，不参与死亡判定 */
	public var playerHealth:Float = 1;
	public var opponentHealth:Float = 1;
	public var combo:Int = 0;
	public var highestCombo:Int = 0;

	public var healthBar:Bar;
	public var healthBarP1:Bar;
	public var healthBarP2:Bar;
	public var timeBar:Bar;
	var songPercent:Float = 0;

	public var ratingsData:Array<Rating> = Rating.loadDefault();

	private var generatedMusic:Bool = false;
	public var endingSong:Bool = false;
	public var startingSong:Bool = false;
	private var updateTime:Bool = true;
	public static var changedDifficulty:Bool = false;
	public static var chartingMode:Bool = false;

	//Gameplay settings
	public var healthGain:Float = 1;
	public var healthLoss:Float = 1;

	public var guitarHeroSustains:Bool = false;
	public var instakillOnMiss:Bool = false;
	public var cpuControlled:Bool = false;
	public var practiceMode:Bool = false;
	public var opponentMode(default, set):PlayMode = PlayMode.PLAYER;
	public var swapPlayerOpponent:Bool = false;
	public static var lastKeyBindIndex:Int = 0;
	public var pressMissDamage:Float = 0.05;

	public var judgementCounterPlayer:objects.JudgementCounter;
	public var judgementCounterOpponent:objects.JudgementCounter;
	public var hitErrorBarPlayer:HitErrorBar;
	public var hitErrorBarOpponent:HitErrorBar;

	public var playerCombo:Int = 0;
	public var opponentCombo:Int = 0;
	public var playerHighestCombo:Int = 0;
	public var opponentHighestCombo:Int = 0;
	public var playerSongHits:Int = 0;
	public var opponentSongHits:Int = 0;
	public var playerRatingsData:Array<Rating> = Rating.loadDefault();
	public var opponentRatingsData:Array<Rating> = Rating.loadDefault();
	public var playerSongMisses:Int = 0;
	public var opponentSongMisses:Int = 0;


	private function getStrumGroup(note:Note):FlxTypedGroup<StrumNote>
	{
		// Opponent mode only changes which notes the player hits.
		// It does not swap the visual side of the notes.
		return note.mustPress ? playerStrums : opponentStrums;
	}

	private function getStrumForKey(key:Int, keyBindIndex:Int = 0):StrumNote
	{
		if (isCoopMode() && keyBindIndex > 0)
			return opponentStrums.members[key];
		if (isOpponentMode())
			return opponentStrums.members[key];
		return playerStrums.members[key];
	}

	public var botplaySine:Float = 0;
	public var replaySine:Float = 0;   // ← 新增
	public var botplayTxt:FlxText;
	public var frameReplayTxt:FlxText;

	public var iconP1:HealthIcon;
	public var iconP2:HealthIcon;
	public var camHUD:FlxCamera;
	public var camGame:FlxCamera;
	public var camOther:FlxCamera;
	public var cameraSpeed:Float = 1;

	public var songScore:Int = 0;
	public var songHits:Int = 0;
	public var songMisses:Int = 0;
	// 统计是否已记录，防止 endSong 被重复调用时重复计入全局存档
	var statsRecorded:Bool = false;
	public var scoreTxt:FlxText;

	//KE replay system
	public static var frameRep:FrameReplay;
	// 跨状态切换时 frameRep 会被上一个 PlayState 的 destroy 清空，回放数据先经这里中转
	public static var pendingReplay:FrameReplay = null;
	public static var loadRep:Bool = false;
	public static var inReplay:Bool = false; 
	public static var replayFileName:String = "";

	public static var chartCategory:String = null;
	public static var chartDirectory:String = null;
	public static var chartHasVSliceMetadata:Bool = false;
	public static var chartAudioSuffix:String = null;
	// 内容包资源根（如 content/VanillaSongs/Erect），供 content 谱面的舞台 / 角色 / 图片 / events 定位。
	public static var chartContentRoot:String = null;
	// 当前谱面 metadata 的曲师 / 谱师，暂停界面取数用（见 backend.SongCredits）。
	public static var chartMetadataArtist:String = null;
	public static var chartMetadataCharter:String = null;

	// 回放时按录制时的 mirror 开关还原谱面；null = 用玩家当前设置
	public static var replayMirrorOverride:Null<Bool> = null;

	/**
	 * 清空自定义谱面上下文。加载普通歌 / 剧情歌时必须调用 ——
	 * 这四个字段是 static，不清就会把上一首自定义谱面的来源残留到下一首，
	 * 进而在 create() / 结算页里被当成"本曲谱面来源"重新写回 Paths。
	 */
	public static function clearChartContext():Void
	{
		chartCategory = null;
		chartDirectory = null;
		chartHasVSliceMetadata = false;
		chartAudioSuffix = null;
		chartContentRoot = null;
		chartMetadataArtist = null;
		chartMetadataCharter = null;
	}

	var scoreTxtColorTween:FlxTween;
	var scoreTxtDefaultColor:FlxColor = 0xFFFFFFFF;

	// New modular UI objects (migrated out of inline PlayState code)
	var healthTextObj:objects.HealthText;
	var judgementCounterObj:objects.JudgementCounter;
	var songInfoTextObj:objects.SongInfoText;
	var chartHelperObj:objects.ChartHelper;

	var timeTxt:FlxText;
	var scoreTxtTween:FlxTween;

	public static var campaignScore:Int = 0;
	public static var campaignMisses:Int = 0;
	public static var campaignMarvelous:Int = 0;
	public static var campaignSicks:Int = 0;
	public static var campaignGoods:Int = 0;
	public static var campaignBads:Int = 0;
	public static var campaignShits:Int = 0;
	/** 整周累计的判定权重和 / 物量（Σ totalNotesHit、Σ totalPlayed），用于算周准确率。 */
	public static var campaignNotesHit:Float = 0;
	public static var campaignPlayed:Int = 0;

	// —— 周目身份快照：selectWeek 时写死，结算只认这里 ——
	// storyWeek 是 loadedWeeks 的下标（会跳过 hiddenUntilUnlocked 的周），
	// 而 WeekData.getWeekFileName() 吃的是 weeksList 下标，两者会错位，所以不能事后反推。
	public static var campaignWeekFile:String = null;
	public static var campaignModFolder:String = null;
	public static var campaignVariant:String = null;
	public static var campaignSongCount:Int = 0;
	/** 周目逐曲判定快照（结算页左右切换打击图表用）。项：{ song:String, judgments:Array<Dynamic> }，judgment = [hitDiff, rating, strumTime] */
	public static var campaignCharts:Array<{song:String, judgments:Array<Dynamic>}> = [];
	public static var seenCutscene:Bool = false;
	public static var deathCounter:Int = 0;

	public var defaultCamZoom:Float = 1.05;

    private var maxPoolSize:Int = 50; // 仅用于 comboGroup 弹窗池预热（precreatePoolObjects）
	// NoteSplash 预热上限，与 combo 弹窗池无关
	private static inline var MAX_SPLASH_WARMUP:Int = 128;
	// 旧 SpritePool 已由容器自带的 recycle() 取代，这里只记录是否已预热过
	private var poolsWarmed:Bool = false;

	static function makePooledSprite():FlxSprite return new FlxSprite();
	static function makeNoteSplash():NoteSplash return new NoteSplash();

	/**
	 * 复刻原 SpritePool.resetObject 的重置语义，供组内对象复用前调用。
	 * 注意 applyStageVelocity 是增量修改 velocity，复用前必须清零。
	 */
	private function resetPooledSprite(spr:FlxSprite):Void
	{
		spr.alpha = 1;
		spr.visible = true;
		spr.exists = true;
		spr.alive = true;
		spr.active = true;
		spr.velocity.set(0, 0);
		spr.acceleration.set(0, 0);
		spr.scale.set(1, 1);
		spr.offset.set(0, 0);
		spr.flipX = false;
		spr.flipY = false;
		spr.color = 0xFFFFFF;
		spr.angle = 0;
		FlxTween.cancelTweensOf(spr);
	}

	/**
	 * 把刚从组内对象池复用的对象挪到 members 数组末尾，恢复“越晚出现越靠上”的绘制顺序。
	 *
	 * 组内对象池（recycle）取的是 members 里第一个 exists == false 的对象，它会保留自己
	 * 最初入组时的下标。于是新弹出的判定可能捡到“更早那条、已经消失的判定”腾出来的低位
	 * 下标，被画在“更早、但还没消失”的判定下面 —— 看起来就是判定弹窗图层错乱。
	 *
	 * 注意：这里只做数组搬运，不碰 length（成员数不变），也不走 onMemberAdd/onMemberRemove
	 * （两个目标容器都是普通 FlxTypedGroup，没有 container 记账，安全）。
	 */
	private static function movePooledToFront<T:FlxBasic>(members:Array<T>, obj:T):Void
	{
		if (members == null || obj == null) return;
		var index:Int = members.indexOf(obj);
		if (index < 0 || index == members.length - 1) return;
		members.splice(index, 1);
		members.push(obj);
	}

	/**
	 * 命中/丢失后把 Note 从场上撤下（kill，交给 GC）。
	 * 与原版 1.0.4 一致：这里不 destroy —— HScript/Lua 回调（onSpawnNote / goodNoteHit / noteMiss）
	 * 可能把 Note 对象交给 mod 长期持有，destroy 会当场掏空其内部字段；
	 * cancelTweensOf 是给 mod 可能施加的 tween 兜底（原版没有，FE 加固）。
	 */
	private static function discardNote(note:Note):Void
	{
		if (note == null) return;
		FlxTween.cancelTweensOf(note);
		note.kill();
	}

	// 判定弹窗组注册表：每组 = 一次 popUpScore 创建的全部精灵，队首即最旧（按创建先后入队）
	private var activePopupGroups:Array<Array<FlxSprite>> = [];

	/**
	 * NoteSplash 每轨限流：统计该轨当前存活的 splash，超出上限则挤掉最旧的。
	 *
	 * 「最旧」判定依据：spawnNoteSplash 每次 recycle 后都会 movePooledToFront 把新对象挪到
	 * members 末尾，因此同轨存活对象的 members 下标越小越旧。
	 * 用 exists && alive 统计（kill 只置位不摘除成员，正是池复用依赖的语义）。
	 */
	private function enforceNoteSplashLimit(lane:Int):Void
	{
		var limit:Int = ClientPrefs.data.maxNoteSplashes;
		if (limit <= 0 || limit >= 100) return; // 0 或 100 = 不限制

		var alive:Array<NoteSplash> = [];
		for (s in grpNoteSplashes.members)
			if (s != null && s.exists && s.alive && s.lane == lane) alive.push(s);

		while (alive.length >= limit)
			alive.shift().kill(); // 挤掉该轨最旧的一个
	}

	/**
	 * 判定弹窗组限流：先剔除已消失的组，再按上限挤掉最旧的一组。
	 *
	 * 组以锚点（rating 精灵）的存活性判断死活——kill / destroy 都会把 exists 置 false，
	 * 因此不必逐个 hook 各精灵的死亡回调（它们的 tween 完成时间并不一致）。
	 * 淘汰时按既有死亡语义处理：FlxText 摘除+销毁，其余 kill 回池（与正常淡出一致）。
	 */
	private function enforceJudgementPopupLimit():Void
	{
		var i:Int = activePopupGroups.length - 1;
		while (i >= 0)
		{
			var g:Array<FlxSprite> = activePopupGroups[i];
			if (g.length == 0 || g[0] == null || !g[0].exists || !g[0].alive)
				activePopupGroups.splice(i, 1);
			i--;
		}

		var limit:Int = ClientPrefs.data.maxJudgementPopups;
		if (limit <= 0 || limit >= 100) return; // 0 或 100 = 不限制

		while (activePopupGroups.length >= limit)
		{
			var oldest:Array<FlxSprite> = activePopupGroups.shift();
			for (spr in oldest)
			{
				if (spr == null) continue;
				FlxTween.cancelTweensOf(spr); // 先掐断淡出 tween，防止其 onComplete 二次处理
				if (Std.isOfType(spr, FlxText))
				{
					if (comboGroup.members.contains(spr)) comboGroup.remove(spr);
					spr.destroy();
				}
				else spr.kill();
			}
		}
	}

	// how big to stretch the pixel art assets
	public static var daPixelZoom:Float = 6;
	private var singAnimations:Array<String> = ['singLEFT', 'singDOWN', 'singUP', 'singRIGHT'];

	public var inCutscene:Bool = false;
	public var skipCountdown:Bool = false;
	public var songLength:Float = 0;

	public var boyfriendCameraOffset:Array<Float> = null;
	public var opponentCameraOffset:Array<Float> = null;
	public var girlfriendCameraOffset:Array<Float> = null;

	#if DISCORD_ALLOWED
	// Discord RPC variables
	var storyDifficultyText:String = "";
	var detailsText:String = "";
	var detailsPausedText:String = "";
	#end

	//Achievement shit
	var keysPressed:Array<Int> = [];
	var boyfriendIdleTime:Float = 0.0;
	var boyfriendIdled:Bool = false;

	// Lua shit
	public static var instance:PlayState;
	#if LUA_ALLOWED public var luaArray:Array<FunkinLua> = []; #end

	#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
	private var luaDebugGroup:FlxTypedGroup<psychlua.DebugLuaText>;
	#end
	public var introSoundsSuffix:String = '';

	// Less laggy controls
	public var keysArray:Array<String>;
	public var songName:String;

	// Callbacks for stages
	public var startCallback:Void->Void = null;
	public var endCallback:Void->Void = null;

	private static var _lastLoadedModDirectory:String = '';
	public static var nextReloadAll:Bool = false;

	private var modInfoBox:ModInfoBox;
	var hitErrorBar:HitErrorBar;
	public var keyboardViewer:KeyboardViewer;
	public var keys:Int = 4; // 键位数量，用于KeyboardViewer显示
	public var strumGuideLine:StrumGuideLine;

		// 新增 - 非combo stacking模式
		var numAlpha:Array<FlxTween> = [];        // 数字淡出tween
		var numScaleX:Array<FlxTween> = [];       // 数字X轴缩放tween
		var numScaleY:Array<FlxTween> = [];       // 数字Y轴缩放tween

		var ratingAlpha:FlxTween;                 // 评级淡出tween
		var ratingScaleX:FlxTween;                // 评级X轴缩放tween
		var ratingScaleY:FlxTween;                // 评级Y轴缩放tween+

		var comboSprAlpha:FlxTween;               // Combo淡出tween
		var comboSprScaleX:FlxTween;              // Combo X轴缩放tween
		var comboSprScaleY:FlxTween;              // Combo Y轴缩放tween

	override public function create()
	{
		Bread.crumb('PS.create enter song=' + SONG.song + ' stage=' + SONG.stage + ' gf=' + SONG.gfVersion + ' p1=' + SONG.player1 + ' p2=' + SONG.player2);
		// 谱面上下文一律以 Paths 为准：Freeplay / 编辑器 / 回放进入前都已显式写好，
		// 普通歌与剧情模式写的是 null。不再从 static chartCategory 回填 ——
		// 那是上一首歌的残留，会把普通歌误判成自定义谱面（套用自定义舞台 / 角色 / 分轨）。
		chartCategory = Paths.currentChartCategory;
		chartDirectory = Paths.currentChartDirectory;
		chartHasVSliceMetadata = Paths.currentChartHasVSliceMetadata;
		chartAudioSuffix = Paths.currentChartAudioSuffix;
		chartContentRoot = Paths.currentContentRoot;
		chartMetadataArtist = Paths.currentChartMetaArtist;
		chartMetadataCharter = Paths.currentChartMetaCharter;

		// 结算页发起的回放：接管 pendingReplay 里的回放数据
		if (pendingReplay != null)
		{
			frameRep = pendingReplay;
			pendingReplay = null;
			loadRep = true;
		}

		 // ========== 回放系统初始化 ==========
	if (loadRep && frameRep != null)
    {
        trace('=== REPLAY MODE INITIALIZATION ===');
		var replayData:Dynamic = frameRep.replay;
		trace('Loading replay: ' + frameRep.path);
		trace('Song: ' + replayData.songName);
        
        // 设置游戏模式（从replay数据中读取）
		opponentMode = replayData.opponentMode; // normalize 内部兜底旧档 / 缺失值
        trace('Opponent mode set to: ' + opponentMode);
        
        // 设置回放模式标志
        inReplay = true;
        cpuControlled = false; // 回放模式下禁用自动播放
        practiceMode = false;
        
		// 初始化回放数据
		frameRep.startPlayback();
        
        trace('Replay mode activated with ${frameRep.replay.frameData.length} entries');
    }

		// 回放时按录制时的 mirror 开关还原谱面；非回放时清空，避免 static 残留到下一首
		replayMirrorOverride = (loadRep && frameRep != null && frameRep.replay != null)
			? (frameRep.replay.mirrorNotes == true) : null;

		FlxG.mouse.visible = false;
	
		//trace('Playback Rate: ' + playbackRate);
		_lastLoadedModDirectory = Mods.currentModDirectory;
		Paths.clearStoredMemory();
		if(nextReloadAll)
		{
			Paths.clearUnusedMemory();
			Language.reloadPhrases();
		}
		nextReloadAll = false;

		startCallback = startCountdown;
		endCallback = endSong;

		// for lua
		instance = this;

		PauseSubState.songName = null; //Reset to default
		playbackRate = ClientPrefs.getGameplaySetting('songspeed');
		// 自定义谱面专属覆盖（舞台 / 角色 / 交换左右 / 分轨）：只有 content/CustomCharts 下的谱面才套用。
		var pureChartMode:Bool = Paths.isCustomChartCategory();
		// 谱面上下文（含内容包）：只用来决定舞台资源目录的预加载来源，与"是否自定义谱面"无关。
		var chartContextMode:Bool = Paths.currentChartCategory != null && Paths.currentChartCategory.length > 0;
		if (pureChartMode)
		{
			SONG.stage = ClientPrefs.data.customChartStage;
			SONG.player1 = ClientPrefs.data.customChartPlayer;
			SONG.player2 = ClientPrefs.data.customChartOpponent;
			SONG.gfVersion = ClientPrefs.data.customChartGirlfriend;
			swapPlayerOpponent = ClientPrefs.data.customChartSwapSides;
			if (Song.shouldSplitCustomTracks(SONG, ClientPrefs.data.customChartTrackSplit))
			{
				var splitColumns:Int = Song.getPlayableColumnCount(SONG, true);
				SONG.mania = splitColumns - 1;
				SONG.keyCount = splitColumns;
				SONG.keycount = splitColumns;
			}
		}

		var totalKeys:Int = Note.getColumnsPerPlayer(SONG);
		keysArray = [];
		for (i in 1...totalKeys + 1)
		{
			keysArray.push('note_${totalKeys}k_$i');
		}
		// 实际键位数：coop 两侧各一套（不再写死 4/8，6K/9K 才对得上）
		keys = totalKeys * (isCoopMode() ? 2 : 1);

		if(FlxG.sound.music != null)
			FlxG.sound.music.stop();

		// Gameplay settings
		healthGain = ClientPrefs.getGameplaySetting('healthgain');
		healthLoss = ClientPrefs.getGameplaySetting('healthloss');
		instakillOnMiss = ClientPrefs.getGameplaySetting('instakill');
		// 回放必须按录制时的模式 / 开关还原，不能被当前设置覆盖（否则对手、coop 回放会打到另一侧）
		if (!loadRep)
		{
			practiceMode = ClientPrefs.getGameplaySetting('practice');
			cpuControlled = ClientPrefs.getGameplaySetting('botplay');
			opponentMode = ClientPrefs.getGameplaySetting('opponentplay');
		}
		guitarHeroSustains = ClientPrefs.data.guitarHeroSustains;

		// var gameCam:FlxCamera = FlxG.camera;
		camGame = initPsychCamera();
		camHUD = new FlxCamera();
		camOther = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		camOther.bgColor.alpha = 0;

		FlxG.cameras.add(camHUD, false);
		FlxG.cameras.add(camOther, false);

		persistentUpdate = true;
		persistentDraw = true;

		Conductor.mapBPMChanges(SONG);
		Conductor.bpm = SONG.bpm;

		#if DISCORD_ALLOWED
		// String that contains the mode defined here so it isn't necessary to call changePresence for each mode
		storyDifficultyText = Difficulty.getString();

		if (isStoryMode)
			detailsText = "Story Mode: " + WeekData.getCurrentWeek().weekName;
		else
			detailsText = "Freeplay";

		// String for when the game is paused
		detailsPausedText = "Paused - " + detailsText;
		#end

		GameOverSubstate.resetVariables();
		songName = Paths.formatToSongPath(SONG.song);
		if(chartContextMode)
		{
			StageData.loadDirectory(SONG);
		}
		if(SONG.stage == null || SONG.stage.length < 1)
			SONG.stage = StageData.vanillaSongStage(Paths.formatToSongPath(Song.loadedSongName));

		if(ClientPrefs.data.showStage)
			curStage = SONG.stage;
		else
			curStage = "";
		var stageData:StageFile = StageData.getStageFile(curStage);
		Bread.crumb('PS stage json ok objects=' + (stageData.objects == null ? -1 : stageData.objects.length));
		defaultCamZoom = stageData.defaultZoom;

		stageUI = "normal";
		if (stageData.stageUI != null && stageData.stageUI.trim().length > 0)
			stageUI = stageData.stageUI;
		else if (stageData.isPixelStage == true) //Backward compatibility
			stageUI = "pixel";

		BF_X = stageData.boyfriend[0];
		BF_Y = stageData.boyfriend[1];
		GF_X = stageData.girlfriend[0];
		GF_Y = stageData.girlfriend[1];
		DAD_X = stageData.opponent[0];
		DAD_Y = stageData.opponent[1];

		if(stageData.camera_speed != null)
			cameraSpeed = stageData.camera_speed;

		boyfriendCameraOffset = stageData.camera_boyfriend;
		if(boyfriendCameraOffset == null) //Fucks sake should have done it since the start :rolling_eyes:
			boyfriendCameraOffset = [0, 0];

		opponentCameraOffset = stageData.camera_opponent;
		if(opponentCameraOffset == null)
			opponentCameraOffset = [0, 0];

		girlfriendCameraOffset = stageData.camera_girlfriend;
		if(girlfriendCameraOffset == null)
			girlfriendCameraOffset = [0, 0];

		boyfriendGroup = new FlxSpriteGroup(BF_X, BF_Y);
		dadGroup = new FlxSpriteGroup(DAD_X, DAD_Y);
		gfGroup = new FlxSpriteGroup(GF_X, GF_Y);

		StageData.newStage(curStage);
		if(isPixelStage) introSoundsSuffix = '-pixel';

		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		luaDebugGroup = new FlxTypedGroup<psychlua.DebugLuaText>();
		luaDebugGroup.visible = ClientPrefs.data.luadebugPrint;
		luaDebugGroup.cameras = [camOther];
		add(luaDebugGroup);
		
		#end

		if (!stageData.hide_girlfriend)
		{
			if(SONG.gfVersion == null || SONG.gfVersion.length < 1) SONG.gfVersion = 'gf'; //Fix for the Chart Editor
			Bread.crumb('PS gf begin ' + SONG.gfVersion);
			gf = new Character(0, 0, SONG.gfVersion);
			Bread.crumb('PS gf done');
			startCharacterPos(gf);
			gfGroup.scrollFactor.set(0.95, 0.95);
			if((ClientPrefs.data.customChartGirlfriend != "NONE" && pureChartMode) || !pureChartMode)gfGroup.add(gf);
		}

		Bread.crumb('PS dad begin ' + SONG.player2);
		dad = new Character(0, 0, SONG.player2);
		Bread.crumb('PS dad done');
		startCharacterPos(dad, true);
		if((ClientPrefs.data.customChartOpponent != "NONE" && pureChartMode) || !pureChartMode)dadGroup.add(dad);

		Bread.crumb('PS bf begin ' + SONG.player1);
		boyfriend = new Character(0, 0, SONG.player1, true);
		Bread.crumb('PS bf done');
		startCharacterPos(boyfriend);
		if((ClientPrefs.data.customChartPlayer != "NONE" && pureChartMode) || !pureChartMode)boyfriendGroup.add(boyfriend);

		Bread.crumb('PS objects begin');
		if(stageData.objects != null && stageData.objects.length > 0)
		{
			var list:Map<String, FlxSprite> = StageData.addObjectsToState(stageData.objects, !stageData.hide_girlfriend ? gfGroup : null, dadGroup, boyfriendGroup, this);
			for (key => spr in list)
				if(!StageData.reservedNames.contains(key))
					variables.set(key, spr);
		}
		else
		{
			add(gfGroup);
			add(dadGroup);
			add(boyfriendGroup);
		}
		Bread.crumb('PS stage+chars added');
		
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		// "SCRIPTS FOLDER" SCRIPTS
		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'scripts/'))
			for (file in FileSystem.readDirectory(folder))
			{
				#if LUA_ALLOWED
				if(file.toLowerCase().endsWith('.lua'))
					new FunkinLua(folder + file);
				#end

				#if HSCRIPT_ALLOWED
				if(file.toLowerCase().endsWith('.hx'))
					initHScript(folder + file);
				#end
			}

		// 内容包自带脚本（content/<包>/scripts/** 含一级子目录；stages/ 为包根目录的舞台脚本，
		// 对齐 PE 惯例 —— startHScriptsNamed 只查 mods/ 与 assets/shared/，内容包的 stages/ 走这里补扫）
		if (Paths.currentContentRoot != null && Paths.currentContentRoot.length > 0)
		{
			var contentScriptsDir:String = Paths.currentContentRoot + '/scripts';
			var scriptDirs:Array<String> = [];
			if (FileSystem.exists(contentScriptsDir) && FileSystem.isDirectory(contentScriptsDir))
			{
				scriptDirs.push(contentScriptsDir);
				for (sub in FileSystem.readDirectory(contentScriptsDir))
				{
					var subPath:String = contentScriptsDir + '/' + sub;
					if (FileSystem.isDirectory(subPath)) scriptDirs.push(subPath);
				}
			}
			var packStagesDir:String = Paths.currentContentRoot + '/stages';
			if (FileSystem.exists(packStagesDir) && FileSystem.isDirectory(packStagesDir)) scriptDirs.push(packStagesDir);
			for (scriptDir in scriptDirs)
					for (file in FileSystem.readDirectory(scriptDir))
					{
						#if LUA_ALLOWED
						if(file.toLowerCase().endsWith('.lua'))
							new FunkinLua(scriptDir + '/' + file);
						#end

						#if HSCRIPT_ALLOWED
						if(file.toLowerCase().endsWith('.hx'))
							initHScript(scriptDir + '/' + file);
						#end
					}
		}
		#end
			
		var camPos:FlxPoint = FlxPoint.get(girlfriendCameraOffset[0], girlfriendCameraOffset[1]);
		if(gf != null)
		{
			camPos.x += gf.getGraphicMidpoint().x + gf.cameraPosition[0];
			camPos.y += gf.getGraphicMidpoint().y + gf.cameraPosition[1];
		}

		if(dad.curCharacter.startsWith('gf')) {
			// 教程：GF 当对手。这里必须带上角色自身的 positionArray ——
			// 上一处 setPosition 已经把 startCharacterPos 加过的偏移清掉了
			// （sparrow 版 gf 的 position 是 [0,0] 所以看不出问题，atlas 版是 [149,307]，清掉就整个高 307px 飞到天上）
			dad.setPosition(GF_X + dad.positionArray[0], GF_Y + dad.positionArray[1]);
			if(gf != null)
				gf.visible = false;
		}
		
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		// STAGE SCRIPTS
		#if LUA_ALLOWED startLuasNamed('stages/' + curStage + '.lua'); #end
		#if HSCRIPT_ALLOWED startHScriptsNamed('stages/' + curStage + '.hx'); #end

		// CHARACTER SCRIPTS
		if(gf != null) startCharacterScripts(gf.curCharacter);
		startCharacterScripts(dad.curCharacter);
		startCharacterScripts(boyfriend.curCharacter);
		#end

		videoGroup = new FlxSpriteGroup();
		uiGroup = new FlxSpriteGroup();
		comboGroup = new FlxSpriteGroup();
		noteGroup = new FlxTypedGroup<FlxBasic>();
		add(videoGroup);
		add(comboGroup);
		add(uiGroup);
		add(noteGroup);

		Conductor.songPosition = -Conductor.crochet * 5 + Conductor.offset;
		var showTime:Bool = (ClientPrefs.data.timeBarType != 'Disabled');
		timeTxt = new FlxText(STRUM_X + (FlxG.width / 2) - 248, 19, 400, "", 32);
		timeTxt.setFormat(GameFont.resolve("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		timeTxt.scrollFactor.set();
		timeTxt.alpha = 0;
		timeTxt.borderSize = 2;
		timeTxt.visible = updateTime = showTime;
		timeTxt.antialiasing = ClientPrefs.data.antialiasing;
		if(ClientPrefs.data.downScroll) timeTxt.y = FlxG.height - 44;
		if(ClientPrefs.data.timeBarType == 'Song Name') timeTxt.text = SONG.song;

		if(ClientPrefs.data.customColor && ClientPrefs.data.gradientTimeBar) {
			timeBar = new GradientTimeBar(0, timeTxt.y + (timeTxt.height / 4), 'timeBar', function() return songPercent, 0, 1);
		} else {
			// 使用普通Bar
			timeBar = new Bar(0, timeTxt.y + (timeTxt.height / 4), 'timeBar', function() return songPercent, 0, 1);
		}
		timeBar.scrollFactor.set();
		timeBar.screenCenter(X);
		timeBar.alpha = 0;
		timeBar.visible = showTime;
		uiGroup.add(timeBar);
		uiGroup.add(timeTxt);

		strumGuideLine = new StrumGuideLine();
		uiGroup.insert(0,strumGuideLine);
		// 长条画在 strum 判定键下面（参考 NF 的 sustainLayer）：单开一层插在 strums 之前，
		// 只持有 sustain 的引用用于绘制，逻辑更新仍由 notes 组负责。
		if (ClientPrefs.data.sustainBehindStrums)
		{
			sustainLayer = new NoteRenderLayer();
			sustainLayer.drawTaps = false;
			sustainLayer.driveUpdate = false;
			sustainLayer.ownsMembers = false;
			noteGroup.add(sustainLayer);
		}
		noteGroup.add(strumLineNotes);

		if(ClientPrefs.data.timeBarType == 'Song Name')
		{
			timeTxt.size = 24;
			timeTxt.y += 3;
		}

		generateSong();

		noteGroup.add(grpNoteSplashes);

		camFollow = new FlxObject();
		camFollow.setPosition(camPos.x, camPos.y);
		camPos.put();

		if (prevCamFollow != null)
		{
			camFollow = prevCamFollow;
			prevCamFollow = null;
		}
		add(camFollow);

		FlxG.camera.follow(camFollow, LOCKON, 0);
		FlxG.camera.zoom = defaultCamZoom;
		FlxG.camera.snapToTarget();

		FlxG.worldBounds.set(0, 0, FlxG.width, FlxG.height);
		moveCameraSection();

		if (isSplitCoopMode())
		{
			// 双血条只是 HUD：两侧各自 0~2，初始 1（半满，与原版总血条一致）。
			// 死亡判定仍走原版 health（见 doDeathCheck），这里不做任何劫持。
			playerHealth = 1;
			opponentHealth = 1;

			var healthY:Float = FlxG.height * (!ClientPrefs.data.downScroll ? 0.79 : 0.21);
			healthBarP1 = new Bar(0, healthY, 'healthBar', function() return playerHealth, 0, 2);
			healthBarP1.x = FlxG.width - 20 - healthBarP1.width;
			healthBarP1.leftToRight = false;
			healthBarP1.scrollFactor.set();
			healthBarP1.visible = !ClientPrefs.data.hideHud;
			healthBarP1.alpha = ClientPrefs.data.healthBarAlpha;
			uiGroup.add(healthBarP1);

			healthBarP2 = new Bar(20, healthY, 'healthBar', function() return opponentHealth, 0, 2);
			healthBarP2.leftToRight = true;
			healthBarP2.scrollFactor.set();
			healthBarP2.visible = !ClientPrefs.data.hideHud;
			healthBarP2.alpha = ClientPrefs.data.healthBarAlpha;
			uiGroup.add(healthBarP2);

			healthBar = new Bar(0, FlxG.height * (!ClientPrefs.data.downScroll ? 0.89 : 0.11), 'healthBar', function() return health, 0, 2);
			healthBar.visible = false;

			reloadHealthBarColors();
		}
		else
		{
		healthBar = new Bar(0, FlxG.height * (!ClientPrefs.data.downScroll ? 0.89 : 0.11), 'healthBar', function() return health, 0, 2);
		healthBar.screenCenter(X);
		if (isOpponentMode()) healthBar.leftToRight = true;
		 else healthBar.leftToRight = false;
		healthBar.scrollFactor.set();
		healthBar.visible = !ClientPrefs.data.hideHud;
		healthBar.alpha = ClientPrefs.data.healthBarAlpha;
		reloadHealthBarColors();
		uiGroup.add(healthBar);
		}

		iconP1 = new HealthIcon(boyfriend.healthIcon, true);
		iconP1.y = (isSplitCoopMode() ? healthBarP1.y - 7 : healthBar.y) - 75;
		iconP1.visible = !ClientPrefs.data.hideHud;
		iconP1.alpha = ClientPrefs.data.healthBarAlpha;
		uiGroup.add(iconP1);

		iconP2 = new HealthIcon(dad.healthIcon, false);
		iconP2.y = (isSplitCoopMode() ? healthBarP2.y - 7 : healthBar.y) - 75;
		iconP2.visible = !ClientPrefs.data.hideHud;
		iconP2.alpha = ClientPrefs.data.healthBarAlpha;
		uiGroup.add(iconP2);

		refreshSplitCoopIconFrames();

		scoreTxt = new FlxText(0, healthBar.y + 40, FlxG.width, "", 20);
		scoreTxt.setFormat(GameFont.resolve("vcr.ttf"), 20, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		scoreTxt.scrollFactor.set();
		scoreTxt.borderSize = 1.25;
		scoreTxt.visible = !ClientPrefs.data.hideHud;
		scoreTxt.antialiasing = ClientPrefs.data.antialiasing;
		uiGroup.add(scoreTxt);

		botplayTxt = new FlxText(400, healthBar.y - 90, FlxG.width - 800, (GameFont.usesTranslations() ? Language.getPhrase("Botplay") : "Botplay").toUpperCase(), 32);
		botplayTxt.setFormat(GameFont.resolve("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		botplayTxt.scrollFactor.set();
		botplayTxt.borderSize = 1.25;
		botplayTxt.visible = cpuControlled;
		botplayTxt.antialiasing = ClientPrefs.data.antialiasing;
		uiGroup.add(botplayTxt);

		frameReplayTxt = new FlxText(400, healthBar.y - 90, FlxG.width - 800, "REPLAY", 32);
		frameReplayTxt.antialiasing = ClientPrefs.data.antialiasing;
		frameReplayTxt.setFormat(GameFont.resolve("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		frameReplayTxt.scrollFactor.set();
		frameReplayTxt.borderSize = 1.25;
		frameReplayTxt.visible = inReplay && frameRep != null;
		uiGroup.add(frameReplayTxt);

		// Instantiate modular UI objects (migrated to objects/)
		healthTextObj = new objects.HealthText(this);
		songInfoTextObj = new objects.SongInfoText(this);
		chartHelperObj = new objects.ChartHelper(this);
		if (isSplitCoopMode())
		{
			judgementCounterPlayer = new objects.JudgementCounter(this, "player");
			judgementCounterOpponent = new objects.JudgementCounter(this, "opponent");
		}


		var totalKeys:Int = Note.getColumnsPerPlayer(SONG);
		keyboardViewer = new KeyboardViewer(
			FlxG.width/2 + ClientPrefs.data.kbOffsetX, 
			FlxG.height - 150 + ClientPrefs.data.kbOffsetY, 
			totalKeys  // 传入歌曲键位数，coop模式会在KeyboardViewer内部自动变为8
		);
		keyboardViewer.antialiasing = ClientPrefs.data.antialiasing;
		keyboardViewer.cameras = [camOther];
		if (ClientPrefs.data.kb) add(keyboardViewer);
		if (ClientPrefs.data.hitErrorBarVisible)
		{
			if (isSplitCoopMode())
			{
				hitErrorBarPlayer = new HitErrorBar();
				hitErrorBarPlayer.playbackRate = playbackRate;
				hitErrorBarPlayer.screenCenter();
				hitErrorBarPlayer.x = FlxG.width / 2 - 325;
				hitErrorBarPlayer.y = FlxG.height * 0.27 + ClientPrefs.data.hitErrorBarOffsetY;
				if (ClientPrefs.data.downScroll)
					hitErrorBarPlayer.y = FlxG.height - 100 + ClientPrefs.data.hitErrorBarOffsetY;
				uiGroup.add(hitErrorBarPlayer);

				hitErrorBarOpponent = new HitErrorBar();
				hitErrorBarOpponent.playbackRate = playbackRate;
				hitErrorBarOpponent.screenCenter();
				hitErrorBarOpponent.x = FlxG.width / 2 - hitErrorBarOpponent.width - 175;
				hitErrorBarOpponent.y = hitErrorBarPlayer.y;
				uiGroup.add(hitErrorBarOpponent);
			}
			else
			{
				hitErrorBar = new HitErrorBar();
				hitErrorBar.playbackRate = playbackRate;
				hitErrorBar.screenCenter(X);
				hitErrorBar.x += ClientPrefs.data.hitErrorBarOffsetX - 5;
				hitErrorBar.y = FlxG.height * 0.3 + ClientPrefs.data.hitErrorBarOffsetY; // 顶部10%位置
				if (ClientPrefs.data.downScroll)
        		 hitErrorBar.y = FlxG.height - 100 + ClientPrefs.data.hitErrorBarOffsetY;
				uiGroup.add(hitErrorBar);
			}
		}
		createModInfoBox();

		if(ClientPrefs.data.downScroll)
		{
			botplayTxt.y = healthBar.y + 70;
			frameReplayTxt.y = healthBar.y + 70;
		}
		
		videoGroup.cameras = [camHUD];
		uiGroup.cameras = [camHUD];
		noteGroup.cameras = [camHUD];
		comboGroup.cameras = [camHUD];

		startingSong = true;

		reloadTimeBarAndTextColors();
		reloadCounterColors();

		#if LUA_ALLOWED
		for (notetype in noteTypes)
			startLuasNamed('custom_notetypes/' + notetype + '.lua');
		for (event in eventsPushed)
			startLuasNamed('custom_events/' + event + '.lua');
		#end

		#if HSCRIPT_ALLOWED
		for (notetype in noteTypes)
			startHScriptsNamed('custom_notetypes/' + notetype + '.hx');
		for (event in eventsPushed)
			startHScriptsNamed('custom_events/' + event + '.hx');
		#end
		noteTypes = null;
		eventsPushed = null;

		// SONG SPECIFIC SCRIPTS
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'data/$songName/'))
			for (file in FileSystem.readDirectory(folder))
			{
				#if LUA_ALLOWED
				if(file.toLowerCase().endsWith('.lua'))
					new FunkinLua(folder + file);
				#end

				#if HSCRIPT_ALLOWED
				if(file.toLowerCase().endsWith('.hx'))
					initHScript(folder + file);
				#end
			}

		// 内容包的 per-song 脚本（与 base 侧同构：content/<包>/shared/data/<歌>/ 下的 .lua/.hx）
		#if sys
		if (Paths.currentContentRoot != null && Paths.currentContentRoot.length > 0)
		{
			var songDir:String = Paths.currentContentRoot + '/shared/data/$songName';
			if (FileSystem.exists(songDir) && FileSystem.isDirectory(songDir))
				for (file in FileSystem.readDirectory(songDir))
				{
					#if LUA_ALLOWED
					if(file.toLowerCase().endsWith('.lua'))
						new FunkinLua(songDir + '/' + file);
					#end
					#if HSCRIPT_ALLOWED
					if(file.toLowerCase().endsWith('.hx'))
						initHScript(songDir + '/' + file);
					#end
				}
		}
		#end
		#end

		if(eventNotes.length > 0)
		{
			for (event in eventNotes) event.strumTime -= eventEarlyTrigger(event);
			eventNotes.sort(sortByTime);
		}

		startCallback();
		RecalculateRating(false, false);

		FlxG.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyPress);
		FlxG.stage.addEventListener(KeyboardEvent.KEY_UP, onKeyRelease);

		//PRECACHING THINGS THAT GET USED FREQUENTLY TO AVOID LAGSPIKES
		if(ClientPrefs.data.hitsoundVolume > 0) Paths.sound(ClientPrefs.data.hitsound);
		if(!ClientPrefs.data.ghostTapping) for (i in 1...4) Paths.sound('missnote$i');
		Paths.image('alphabet');

		if (PauseSubState.songName != null)
			Paths.music(PauseSubState.songName);
		else if(Paths.formatToSongPath(ClientPrefs.data.pauseMusic) != 'none')
			Paths.music(Paths.formatToSongPath(ClientPrefs.data.pauseMusic));

		resetRPC();

		stagesFunc(function(stage:BaseStage) stage.createPost());
		callOnScripts('onCreatePost');

		// 真正预热：每一列都 spawn 一次
		var splashColumns:Int = Note.getColumnsPerPlayer(SONG);
		if (isCoopMode()) splashColumns *= 2;

		var warmupSplashes:Array<NoteSplash> = [];
		for (i in 0...splashColumns)
		{
			var s:NoteSplash = new NoteSplash();
			s.spawnSplashNote(0, 0, i);   // 关键，让它加载该列贴图/动画
			s.alpha = 0.000001;           // 不能用 0，否则不渲染、不预热
			s.update(0.0001);             // 强制走一帧动画初始化
			grpNoteSplashes.add(s);
			warmupSplashes.push(s);
		}

		// 预热数量跟随「每轨上限 × 轨道数」，封顶 MAX_SPLASH_WARMUP。
		// maxNoteSplashes 为 0 或 100 = 不限：按预热上限算（组内池本身无上限，欠预热只是偶发分配）。
		var perLaneLimit:Int = ClientPrefs.data.maxNoteSplashes;
		if (perLaneLimit <= 0 || perLaneLimit >= 100) perLaneLimit = MAX_SPLASH_WARMUP;
		var splashWarmupCount:Int = Std.int(Math.min(MAX_SPLASH_WARMUP, perLaneLimit * splashColumns));
		var blankCount:Int = Std.int(Math.max(0, splashWarmupCount - splashColumns));
		for (i in 0...blankCount)
		{
			var blank:NoteSplash = grpNoteSplashes.recycle(NoteSplash, makeNoteSplash);
			blank.kill();
		}

		// 下一帧把预热用的 splash 收回去（kill 后留在组里，等 recycle 复用）
		new FlxTimer().start(0.05, function(_) {
			for (s in warmupSplashes)
				if (s != null) s.kill();
			warmupSplashes = null;
		});

		super.create();
		if (!loadRep && !inReplay)
		{
			frameRep = new FrameReplay("");
			frameRep.startRecording();
		}

		// 使用新的 JudgementCounter 模块替代旧的 createCounterUI
		if (judgementCounterObj == null && !isSplitCoopMode()) judgementCounterObj = new objects.JudgementCounter(this);

		// 这里不再补 Paths.clearUnusedMemory()：释放已经在上面那次 clearStoredMemory() 做过了 ——
		// 它按「代际 + useCount」挑图，有 sprite 引用的、以及本次刚预载还没被接管的（pin 住的）
		// 都不会被收走。到这里本局的图都已经挂在对象上，再扫一遍没有收益；
		// cacheCountdown / cachePopUpScore 随后还要用预载好的 note 图，更不能提前清。

		cacheCountdown();
		cachePopUpScore();

		syncJudgementPopupLayer();

		if(eventNotes.length < 1) checkEventNote();
	}

	function set_songSpeed(value:Float):Float
	{
		if(generatedMusic)
		{
			var ratio:Float = value / songSpeed; //funny word huh
			if(ratio != 1)
			{
				for (note in notes.members) note.resizeByRatio(ratio);
				for (note in unspawnNotes) note.resizeByRatio(ratio);
			}
		}
		songSpeed = value;
		noteKillOffset = Math.max(Conductor.stepCrochet, 350 / songSpeed * playbackRate);
		return value;
	}

	function set_playbackRate(value:Float):Float
	{
		#if FLX_PITCH
		if(generatedMusic)
		{
			vocals.pitch = value;
			opponentVocals.pitch = value;
			FlxG.sound.music.pitch = value;

			var ratio:Float = playbackRate / value; //funny word huh
			if(ratio != 1)
			{
				for (note in notes.members) note.resizeByRatio(ratio);
				for (note in unspawnNotes) note.resizeByRatio(ratio);
			}
		}
		playbackRate = value;
		// 判定条的 ms 文本动画按播放速率缩放，速率变了要同步（HitErrorBar 不再反查 PlayState）
		if (hitErrorBar != null) hitErrorBar.playbackRate = value;
		if (hitErrorBarPlayer != null) hitErrorBarPlayer.playbackRate = value;
		if (hitErrorBarOpponent != null) hitErrorBarOpponent.playbackRate = value;
		FlxG.animationTimeScale = value;
		Conductor.offset = Reflect.hasField(PlayState.SONG, 'offset') ? (PlayState.SONG.offset / value) : 0;
		Conductor.safeZoneOffset = (ClientPrefs.data.safeFrames / 60) * 1000 * value;
		#if VIDEOS_ALLOWED
		// 必须走 VideoSprite.setRate()：视频已销毁时底层 bitmap 为 null（歌曲结束时这里正好会被写一次）
		if(videoCutscene != null) videoCutscene.setRate(value);
		#end
		setOnScripts('playbackRate', playbackRate);
	#else
		playbackRate = 1.0; // ensuring -Crow
	#end
		return playbackRate;
	}

	#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
	public function addTextToDebug(text:String, color:FlxColor) {
		Sys.println(text); // 命令行始终照旧

		// 调试打印关掉时拦在入口：不 recycle FlxText、不做文字光栅化、不推挤已有行。
		// 光靠 visible=false 只省了渲染，每次打印的排版 + 贴图重建照样发生。
		luaDebugGroup.visible = ClientPrefs.data.luadebugPrint;
		if(!ClientPrefs.data.luadebugPrint) return;

		var newText:psychlua.DebugLuaText = luaDebugGroup.recycle(psychlua.DebugLuaText);
		newText.text = text;
		newText.color = color;
		newText.disableTime = 6;
		newText.alpha = 1;
		newText.setPosition(10, 8 - newText.height);

		luaDebugGroup.forEachAlive(function(spr:psychlua.DebugLuaText) {
			spr.y += newText.height + 2;
		});
		luaDebugGroup.add(newText);
	}
	#end

	public function reloadHealthBarColors() {
		if (isSplitCoopMode() && healthBarP1 != null && healthBarP2 != null) {
			healthBarP1.setColors(FlxColor.WHITE , FlxColor.fromRGB(boyfriend.healthColorArray[0], boyfriend.healthColorArray[1], boyfriend.healthColorArray[2]));
			healthBarP2.setColors(FlxColor.fromRGB(dad.healthColorArray[0], dad.healthColorArray[1], dad.healthColorArray[2]),FlxColor.WHITE);
			return;
		}
		else{
		healthBar.setColors(
			FlxColor.fromRGB(dad.healthColorArray[0], dad.healthColorArray[1], dad.healthColorArray[2]),
			FlxColor.fromRGB(boyfriend.healthColorArray[0], boyfriend.healthColorArray[1], boyfriend.healthColorArray[2])
		);
		}
	}

	public function reloadTimeBarAndTextColors() {
    if(ClientPrefs.data.customColor){
        var opponentColor:FlxColor = FlxColor.fromRGB(dad.healthColorArray[0], dad.healthColorArray[1], dad.healthColorArray[2]);
        var playerColor:FlxColor = FlxColor.fromRGB(boyfriend.healthColorArray[0], boyfriend.healthColorArray[1], boyfriend.healthColorArray[2]);
        
        // 更新TimeBar颜色
        if (timeBar != null) {
            if(Std.isOfType(timeBar, GradientTimeBar)) {
                // 渐变TimeBar - 更新渐变颜色
                var gradientBar:GradientTimeBar = cast timeBar;
                gradientBar.updateGradientColors(opponentColor, playerColor);
            } else if(Std.isOfType(timeBar, Bar)) {
                // 普通Bar - 设置单色
                var bar:Bar = cast timeBar;
                bar.setColors(opponentColor);
            }
        }
        
        if (scoreTxt != null) {
            scoreTxt.color = opponentColor;
        }
        
        if (botplayTxt != null) {
            botplayTxt.color = opponentColor;
        }
    } else {
        if (timeBar != null) {
            if(Std.isOfType(timeBar, GradientTimeBar)) {
                var gradientBar:GradientTimeBar = cast timeBar;
                gradientBar.updateGradientColors(0xFFFFFFFF, 0xFFFFFFFF);
            } else if(Std.isOfType(timeBar, Bar)) {
                var bar:Bar = cast timeBar;
                bar.setColors(0xFFFFFFFF);
            }
        }
    }
	}

	public function addCharacterToList(newCharacter:String, type:Int) {
		switch(type) {
			case 0:
				if(!boyfriendMap.exists(newCharacter)) {
					var newBoyfriend:Character = new Character(0, 0, newCharacter, true);
					boyfriendMap.set(newCharacter, newBoyfriend);
					boyfriendGroup.add(newBoyfriend);
					startCharacterPos(newBoyfriend);
					newBoyfriend.alpha = 0.00001;
					startCharacterScripts(newBoyfriend.curCharacter);
				}

			case 1:
				if(!dadMap.exists(newCharacter)) {
					var newDad:Character = new Character(0, 0, newCharacter);
					dadMap.set(newCharacter, newDad);
					dadGroup.add(newDad);
					startCharacterPos(newDad, true);
					newDad.alpha = 0.00001;
					startCharacterScripts(newDad.curCharacter);
				}

			case 2:
				if(gf != null && !gfMap.exists(newCharacter)) {
					var newGf:Character = new Character(0, 0, newCharacter);
					newGf.scrollFactor.set(0.95, 0.95);
					gfMap.set(newCharacter, newGf);
					gfGroup.add(newGf);
					startCharacterPos(newGf);
					newGf.alpha = 0.00001;
					startCharacterScripts(newGf.curCharacter);
				}
		}
	}

	function startCharacterScripts(name:String)
	{
		// Lua
		#if LUA_ALLOWED
		var doPush:Bool = false;
		var luaFile:String = 'characters/$name.lua';
		var replacePath:String = Paths.getPath(luaFile, TEXT);
		if(Paths.assetExists(replacePath))
		{
			luaFile = replacePath;
			doPush = true;
		}
		else
		{
			luaFile = Paths.getSharedPath(luaFile);
			if(Paths.assetExists(luaFile))
				doPush = true;
		}

		if(doPush)
		{
			for (script in luaArray)
			{
				if(script.scriptName == luaFile)
				{
					doPush = false;
					break;
				}
			}
			if(doPush) new FunkinLua(luaFile);
		}
		#end

		// HScript
		#if HSCRIPT_ALLOWED
		var doPush:Bool = false;
		var scriptFile:String = 'characters/' + name + '.hx';
		#if MODS_ALLOWED
		var replacePath:String = Paths.modFolders(scriptFile);
		if(FileSystem.exists(replacePath))
		{
			scriptFile = replacePath;
			doPush = true;
		}
		else
		#end
		{
			// 角色脚本可以放在内容包里（<包>/shared/characters/<名>.hx）：getPath 依次试
			// 当前包 → 依赖包 → assets/shared。mods 那段在上面已经优先处理过了。
			scriptFile = Paths.getPath(scriptFile, TEXT, null, true);
			if(FileSystem.exists(scriptFile))
				doPush = true;
		}

		if(doPush)
		{
			if(Iris.instances.exists(scriptFile))
				doPush = false;

			if(doPush) initHScript(scriptFile);
		}
		#end
	}

	public function getLuaObject(tag:String):Dynamic
		return variables.get(tag);

	function startCharacterPos(char:Character, ?gfCheck:Bool = false) {
		if(gfCheck && char.curCharacter.startsWith('gf')) { //IF DAD IS GIRLFRIEND, HE GOES TO HER POSITION
			char.setPosition(GF_X, GF_Y);
			char.scrollFactor.set(0.95, 0.95);
			char.danceEveryNumBeats = 2;
		}
		char.x += char.positionArray[0];
		char.y += char.positionArray[1];
	}

	public var videoCutscene:VideoSprite = null;
	/** PlayState.destroy() 执行中：此时 videoGroup 正在遍历销毁成员，禁止再改它的 members */
	public var isDestroyingState:Bool = false;

	#if VIDEOS_ALLOWED
	// 上一帧的暂停状态，用于检测 paused 边沿、同步视频播放
	var _videoPauseState:Bool = false;
	#end

	public function startVideo(name:String, forMidSong:Bool = false, canSkip:Bool = true, loop:Bool = false, playOnLoad:Bool = true, group:String = "", place = 0)
	{
		#if VIDEOS_ALLOWED
		inCutscene = !forMidSong;
		canPause = forMidSong;

		var foundFile:Bool = false;
		var fileName:String = Paths.video(name);

		if (Paths.assetExists(fileName, BINARY))
			foundFile = true;

		if (foundFile)
		{
			videoCutscene = new VideoSprite(fileName, forMidSong, canSkip, loop);
			if(forMidSong) videoCutscene.setRate(playbackRate);

			var thisVideo:VideoSprite = videoCutscene;

			// Finish callback
			if (!forMidSong)
			{
				function onVideoEnd()
				{
					if (!isDead && generatedMusic && PlayState.SONG.notes[Std.int(curStep / 16)] != null && !endingSong && !isCameraOnForcedPos)
					{
						moveCameraSection();
						FlxG.camera.snapToTarget();
					}
					// 只在仍指向本实例时清空：连续播两个视频时，旧视频的回调不该抹掉新引用
					if (videoCutscene == thisVideo) videoCutscene = null;
					canPause = true;
					inCutscene = false;
					startAndEnd();
				}
				videoCutscene.finishCallback = onVideoEnd;
				videoCutscene.onSkip = onVideoEnd;
			}

			// 视频销毁后清掉宿主引用：mid-song 视频播完没有 finishCallback，
			// 否则 videoCutscene 会一直指向已销毁实例（bitmap 已空）。
			thisVideo.onDestroyed = function()
			{
				// state 正在销毁时 videoGroup 自己也在遍历销毁成员，此时改 members 会跳过元素
				if(!isDestroyingState && videoGroup != null && videoGroup.members != null && videoGroup.members.contains(thisVideo))
					videoGroup.remove(thisVideo, true);

				if(videoCutscene == thisVideo) videoCutscene = null;
			};
			if (GameOverSubstate.instance != null && isDead) GameOverSubstate.instance.add(videoCutscene);
			else if (group == "videoGroup")	
			{
				videoCutscene.cameras = [camHUD];
				videoGroup.add(videoCutscene);
			}
			else
			{
				videoCutscene.cameras = [FlxG.cameras.list[FlxG.cameras.list.length -1]];
				add(videoCutscene);
			}
			if (playOnLoad)
				videoCutscene.play();
			return videoCutscene;
		}
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		else addTextToDebug("Video not found: " + fileName, FlxColor.RED);
		#else
		else FlxG.log.error("Video not found: " + fileName);
		#end
		#else
		FlxG.log.warn('Platform not supported!');
		startAndEnd();
		#end
		return null;
	}

	function startAndEnd()
	{
		if(endingSong)
			endSong();
		else
			startCountdown();
	}

	var dialogueCount:Int = 0;
	public var psychDialogue:DialogueBoxPsych;
	public var pixelDialogue:PixelDialogueBox;
	//You don't have to add a song, just saying. You can just do "startDialogue(DialogueBoxPsych.parseDialogue(Paths.json(songName + '/dialogue')))" and it should load dialogue.json
	public function startDialogue(dialogueFile:DialogueFile, ?song:String = null):Void
	{
		// TO DO: Make this more flexible, maybe?
		if(psychDialogue != null || pixelDialogue != null) return;

		if(dialogueFile.dialogue.length > 0) {
			inCutscene = true;

			// Vanilla pixel covers (Pico Mix senpai/roses) use the Week 6 pixel box, not the speech bubble
			if(dialogueFile.pixel == true) {
				pixelDialogue = new PixelDialogueBox(dialogueFile, song);
				pixelDialogue.scrollFactor.set();
				if(endingSong) {
					pixelDialogue.finishThing = function() {
						pixelDialogue = null;
						endSong();
					}
				} else {
					pixelDialogue.finishThing = function() {
						pixelDialogue = null;
						startCountdown();
					}
				}
				pixelDialogue.nextDialogueThing = startNextDialogue;
				pixelDialogue.skipDialogueThing = skipDialogue;
				pixelDialogue.cameras = [camHUD];
				add(pixelDialogue);
				return;
			}

			psychDialogue = new DialogueBoxPsych(dialogueFile, song);
			psychDialogue.scrollFactor.set();
			if(endingSong) {
				psychDialogue.finishThing = function() {
					psychDialogue = null;
					endSong();
				}
			} else {
				psychDialogue.finishThing = function() {
					psychDialogue = null;
					startCountdown();
				}
			}
			psychDialogue.nextDialogueThing = startNextDialogue;
			psychDialogue.skipDialogueThing = skipDialogue;
			psychDialogue.cameras = [camHUD];
			add(psychDialogue);
		} else {
			FlxG.log.warn('Your dialogue file is badly formatted!');
			startAndEnd();
		}
	}

	var startTimer:FlxTimer;
	var finishTimer:FlxTimer = null;

	// For being able to mess with the sprites on Lua
	public var countdownReady:FlxSprite;
	public var countdownSet:FlxSprite;
	public var countdownGo:FlxSprite;
	public static var startOnTime:Float = 0;

	function cacheCountdown()
	{
		var introAssets:Map<String, Array<String>> = new Map<String, Array<String>>();
		var introImagesArray:Array<String> = switch(stageUI) {
			case "pixel": ['pixelUI/ready-pixel', 'pixelUI/set-pixel', 'pixelUI/date-pixel'];
			case "normal": ["ready", "set" ,"go"];
			default: ['${uiPrefix}UI/ready${uiPostfix}', '${uiPrefix}UI/set${uiPostfix}', '${uiPrefix}UI/go${uiPostfix}'];
		}
		introAssets.set(stageUI, introImagesArray);
		var introAlts:Array<String> = introAssets.get(stageUI);
		for (asset in introAlts) Paths.image(asset);

		Paths.sound('intro3' + introSoundsSuffix);
		Paths.sound('intro2' + introSoundsSuffix);
		Paths.sound('intro1' + introSoundsSuffix);
		Paths.sound('introGo' + introSoundsSuffix);
	}

	public function startCountdown()
	{
		if(startedCountdown) {
			callOnScripts('onStartCountdown');
			return false;
		}

		seenCutscene = true;
		inCutscene = false;
		var ret:Dynamic = callOnScripts('onStartCountdown', null, true);
		if(ret != LuaUtils.Function_Stop) {
			if (skipCountdown || startOnTime > 0) skipArrowStartTween = true;

			canPause = true;
			generateStaticArrows(0);
			generateStaticArrows(1);
			for (i in 0...playerStrums.length) {
				setOnScripts('defaultPlayerStrumX' + i, playerStrums.members[i].x);
				setOnScripts('defaultPlayerStrumY' + i, playerStrums.members[i].y);
			}
			for (i in 0...opponentStrums.length) {
				setOnScripts('defaultOpponentStrumX' + i, opponentStrums.members[i].x);
				setOnScripts('defaultOpponentStrumY' + i, opponentStrums.members[i].y);
				//if(ClientPrefs.data.middleScroll) opponentStrums.members[i].visible = false;
			}

			startedCountdown = true;
			Conductor.songPosition = -Conductor.crochet * 5 + Conductor.offset;
			setOnScripts('startedCountdown', true);
			callOnScripts('onCountdownStarted');

			var swagCounter:Int = 0;
			if (startOnTime > 0) {
				clearNotesBefore(startOnTime);
				setSongTime(startOnTime - 350);
				return true;
			}
			else if (skipCountdown)
			{
				setSongTime(0);
				return true;
			}
			moveCameraSection();

			startTimer = new FlxTimer().start(Conductor.crochet / 1000 / playbackRate, function(tmr:FlxTimer)
			{
				characterBopper(tmr.loopsLeft);

				var introAssets:Map<String, Array<String>> = new Map<String, Array<String>>();
				var introImagesArray:Array<String> = switch(stageUI) {
					case "pixel": ['pixelUI/ready-pixel', 'pixelUI/set-pixel', 'pixelUI/date-pixel'];
					case "normal": ["ready", "set" ,"go"];
					default: ['${uiPrefix}UI/ready${uiPostfix}', '${uiPrefix}UI/set${uiPostfix}', '${uiPrefix}UI/go${uiPostfix}'];
				}
				introAssets.set(stageUI, introImagesArray);

				var introAlts:Array<String> = introAssets.get(stageUI);
				var antialias:Bool = (ClientPrefs.data.antialiasing && !isPixelStage);
				var tick:Countdown = THREE;

				switch (swagCounter)
				{
					case 0:
						FlxG.sound.play(Paths.sound('intro3' + introSoundsSuffix), 0.6);
						tick = THREE;
					case 1:
						countdownReady = createCountdownSprite(introAlts[0], antialias);
						FlxG.sound.play(Paths.sound('intro2' + introSoundsSuffix), 0.6);
						tick = TWO;
					case 2:
						countdownSet = createCountdownSprite(introAlts[1], antialias);
						FlxG.sound.play(Paths.sound('intro1' + introSoundsSuffix), 0.6);
						tick = ONE;
					case 3:
						countdownGo = createCountdownSprite(introAlts[2], antialias);
						FlxG.sound.play(Paths.sound('introGo' + introSoundsSuffix), 0.6);
						tick = GO;
					case 4:
						tick = START;
				}

				if(!skipArrowStartTween)
				{
					var middleActive:Bool = middleScrollActive();
					notes.forEachAlive(function(note:Note) {
						var cpuNote:Bool = noteIsCpuSide(note);
						if(ClientPrefs.data.opponentStrums || !cpuNote)
						{
							note.copyAlpha = false;
							note.alpha = ClientPrefs.data.noteAlpha;
							if(middleActive && cpuNote)
								note.alpha *= 0.35;
						}
					});
				}

				stagesFunc(function(stage:BaseStage) stage.countdownTick(tick, swagCounter));
				callOnLuas('onCountdownTick', [swagCounter]);
				callOnHScript('onCountdownTick', [tick, swagCounter]);

				swagCounter += 1;
			}, 5);
		}
		return true;
	}

	inline private function createCountdownSprite(image:String, antialias:Bool):FlxSprite
	{
		var spr:FlxSprite = new FlxSprite().loadGraphic(Paths.image(image));
		spr.cameras = [camHUD];
		spr.scrollFactor.set();
		spr.updateHitbox();

		if (PlayState.isPixelStage)
			spr.setGraphicSize(Std.int(spr.width * daPixelZoom));

		spr.screenCenter();
		spr.antialiasing = antialias;
		insert(members.indexOf(noteGroup), spr);
		FlxTween.tween(spr, {/*y: spr.y + 100,*/ alpha: 0}, Conductor.crochet / 1000, {
			ease: FlxEase.cubeInOut,
			onComplete: function(twn:FlxTween)
			{
				remove(spr);
				spr.destroy();
			}
		});
		return spr;
	}

	public function addBehindGF(obj:FlxBasic)
	{
		insert(members.indexOf(gfGroup), obj);
	}
	public function addBehindBF(obj:FlxBasic)
	{
		insert(members.indexOf(boyfriendGroup), obj);
	}
	public function addBehindDad(obj:FlxBasic)
	{
		insert(members.indexOf(dadGroup), obj);
	}

	public function clearNotesBefore(time:Float)
	{
		var i:Int = unspawnNotes.length - 1;
		while (i >= 0) {
			var daNote:Note = unspawnNotes[i];
			if(daNote.strumTime - 350 < time)
			{
				daNote.active = false;
				daNote.visible = false;
				daNote.ignoreNote = true;

				daNote.kill();
				unspawnNotes.remove(daNote);
				daNote.destroy();
			}
			--i;
		}

		i = notes.length - 1;
		while (i >= 0) {
			var daNote:Note = notes.members[i];
			if(daNote.strumTime - 350 < time)
			{
				daNote.active = false;
				daNote.visible = false;
				daNote.ignoreNote = true;
				invalidateNote(daNote);
			}
			--i;
		}
	}

	// fun fact: Dynamic Functions can be overriden by just doing this
	// `updateScore = function(miss:Bool = false) { ... }
	// its like if it was a variable but its just a function!
	// cool right? -Crow
	public dynamic function updateScore(miss:Bool = false, scoreBop:Bool = true)
	{
		var ret:Dynamic = callOnScripts('preUpdateScore', [miss], true);
		if (ret == LuaUtils.Function_Stop)
			return;

		updateScoreText();
		if (!miss && !cpuControlled && scoreBop)
			doScoreBop();

		callOnScripts('onUpdateScore', [miss]);
	}

	public dynamic function updateScoreText()
	{
		var percent:Float = CoolUtil.floorDecimal(ratingPercent * 100, 2);
		// HUD 走不走译文由「HUD 使用翻译 / 游戏内字体跟随语言」决定（字体没有 CJK 字形时硬上译文只会变方块）
		var tr:Bool = GameFont.usesTranslations();
		var str:String = tr ? Language.getPhrase('rating_$ratingName', ratingName) : ratingName;
		var impstr:String = str;
		if(totalPlayed != 0)
		{
			var fc:String = tr ? Language.getPhrase(ratingFC) : ratingFC;
			str += ' (${percent}%) - ' + fc;
			impstr = '${percent}%' + ' [$fc]';
		}

		var tempScore:String;
		if(!instakillOnMiss)
			tempScore = tr
				? Language.getPhrase('score_text', 'Score: {1} | Combo Breaks: {2} | Accuracy: {3}', [songScore, songMisses, impstr])
				: 'Score: $songScore | Combo Breaks: $songMisses | Accuracy: $impstr';
		else
			tempScore = tr
				? Language.getPhrase('score_text_instakill', 'Score: {1} | Rating: {2}', [songScore, str])
				: 'Score: $songScore | Rating: $str';
		scoreTxt.text = tempScore;
	}

	public dynamic function fullComboFunction()
	{
		var marvelous:Int = ratingsData[0].hits;
		var sicks:Int = ratingsData[1].hits;
		var goods:Int = ratingsData[2].hits;
		var bads:Int = ratingsData[3].hits;
		var shits:Int = ratingsData[4].hits;
		var totalHits:Int = marvelous + sicks + goods + bads + shits;

		if (judgementCounterObj != null) judgementCounterObj.refresh();

		ratingFC = "";
		if(songMisses == 0)
		{
			if (bads > 0 || shits > 0) ratingFC = 'FC';
			else if (goods > 0) ratingFC = 'GFC';
			else if (sicks > 0 || marvelous > 0) ratingFC = 'SFC';
		}
		else {
			if (songMisses < 10) ratingFC = 'SDCB';
			else ratingFC = 'Clear';
		}
	}
public function reloadCounterColors()
	{
		// Delegate counter/health/song color refresh to modules
		if (isSplitCoopMode())
		{
			if (judgementCounterPlayer != null) judgementCounterPlayer.refresh();
			if (judgementCounterOpponent != null) judgementCounterOpponent.refresh();
		}
		else if (judgementCounterObj != null) judgementCounterObj.refresh();
		if (healthTextObj != null) healthTextObj.refresh();
		if (songInfoTextObj != null) songInfoTextObj.refresh();
	}

	function getOpponentHealthColor():FlxColor {
    if(dad != null && dad.healthColorArray != null) {
        var colors:Array<Int> = dad.healthColorArray;
        if(colors.length >= 3) {
            return FlxColor.fromRGB(colors[0], colors[1], colors[2]);
        }
    }
    return 0xFF149DFF;
}

	function updateHealthTextPosition()
    {
		// Delegate to modular HealthText
		if (healthTextObj != null) healthTextObj.refresh();
    }

	public function doScoreBop():Void {
		if(!ClientPrefs.data.scoreZoom)
			return;
		if(ClientPrefs.data.customColor){
		if (judgementCounterObj != null) judgementCounterObj.refresh();
		if (healthTextObj != null) healthTextObj.refresh();
		if (songInfoTextObj != null) songInfoTextObj.refresh();
	}
		if(scoreTxtTween != null)
			scoreTxtTween.cancel();

		scoreTxt.scale.x = 1.075;
		scoreTxt.scale.y = 1.075;
		scoreTxtTween = FlxTween.tween(scoreTxt.scale, {x: 1, y: 1}, 0.2, {
			onComplete: function(twn:FlxTween) {
				scoreTxtTween = null;
			}
		});
	}

	public function setSongTime(time:Float)
	{
		FlxG.sound.music.pause();
		vocals.pause();
		opponentVocals.pause();

		FlxG.sound.music.time = time - Conductor.offset;
		#if FLX_PITCH FlxG.sound.music.pitch = playbackRate; #end
		FlxG.sound.music.play();

		if (Conductor.songPosition < vocals.length)
		{
			vocals.time = time - Conductor.offset;
			#if FLX_PITCH vocals.pitch = playbackRate; #end
			vocals.play();
		}
		else vocals.pause();

		if (Conductor.songPosition < opponentVocals.length)
		{
			opponentVocals.time = time - Conductor.offset;
			#if FLX_PITCH opponentVocals.pitch = playbackRate; #end
			opponentVocals.play();
		}
		else opponentVocals.pause();
		Conductor.songPosition = time;
	}

	public function startNextDialogue() {
		dialogueCount++;
		callOnScripts('onNextDialogue', [dialogueCount]);
	}

	public function skipDialogue() {
		callOnScripts('onSkipDialogue', [dialogueCount]);
	}

	function startSong():Void
	{
		startingSong = false;

		// 游玩期间禁用 GC 的主动回收以减少卡顿；离开游玩时在 endSong/destroy 里恢复
		#if cpp
		if (ClientPrefs.data.disablePlayStateGC) cpp.vm.Gc.enable(false);
		#end
		
		if (modInfoBox != null && modInfoBox.shouldDisplay)
    {
        modInfoBox.slideIn();
    }

		@:privateAccess
		FlxG.sound.playMusic(inst._sound, 1, false);
		#if FLX_PITCH FlxG.sound.music.pitch = playbackRate; #end
		if (finishSong != null) FlxG.sound.music.onComplete = () -> finishSong();
		vocals.play();
		opponentVocals.play();

		setSongTime(Math.max(0, startOnTime - 500) + Conductor.offset);
		startOnTime = 0;

		if(paused) {
			//trace('Oopsie doopsie! Paused sound');
			FlxG.sound.music.pause();
			vocals.pause();
			opponentVocals.pause();
		}

		stagesFunc(function(stage:BaseStage) stage.startSong());

		// Song duration in a float, useful for the time left feature
		songLength = FlxG.sound.music.length;
		FlxTween.tween(timeBar, {alpha: 1}, 0.5, {ease: FlxEase.circOut});
		FlxTween.tween(timeTxt, {alpha: 1}, 0.5, {ease: FlxEase.circOut});

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence (with Time Left)
		if(autoUpdateRPC) DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter(), true, songLength);
		#end
		setOnScripts('songLength', songLength);
		callOnScripts('onSongStart');
	}

	private var noteTypes:Array<String> = [];
	private var eventsPushed:Array<String> = [];
	private var totalColumns: Int = 4;

	private function refreshColumnCount():Void
	{
		totalColumns = Note.getColumnsPerPlayer(SONG);
	}

	private function generateSong():Void
	{
		// 流式音轨：有 funkin.vis 分析器的舞台要整轨 PCM，这里按舞台一次性决定
		var streamAudio:Bool = ClientPrefs.data.streamAudio && !Paths.audioVisNeeded;

		// FlxG.log.add(ChartParser.parse());
		// 皮肤解算结果按 (texture|postfix) 缓存了一整局：换歌前清掉，避免 noteTheme / 谱面
		// arrowSkin 变了还命中旧结果（postfix 不变时键会撞）。
		Note.resetSkinCache();
		refreshColumnCount();
		songSpeed = PlayState.SONG.speed;
		songSpeedType = ClientPrefs.getGameplaySetting('scrolltype');
		switch(songSpeedType)
		{
			case "multiplicative":
				songSpeed = SONG.speed * ClientPrefs.getGameplaySetting('scrollspeed');
			case "constant":
				songSpeed = ClientPrefs.getGameplaySetting('scrollspeed');
		}

		var songData = SONG;
		Conductor.bpm = songData.bpm;

		curSong = songData.song;

		vocals = new FlxSound();
		opponentVocals = new FlxSound();
		try
		{
			if (songData.needsVoices)
			{
				var playerVocals = Paths.voices(songData.song, (boyfriend.vocalsFile == null || boyfriend.vocalsFile.length < 1) ? 'Player' : boyfriend.vocalsFile, true, Paths.currentChartCategory, streamAudio);
				vocals.load(playerVocals != null ? playerVocals : Paths.voices(songData.song, null, true, Paths.currentChartCategory, streamAudio));
				
				var oppVocals = Paths.voices(songData.song, (dad.vocalsFile == null || dad.vocalsFile.length < 1) ? 'Opponent' : dad.vocalsFile, true, Paths.currentChartCategory, streamAudio);
				if(oppVocals != null && oppVocals.length > 0) opponentVocals.load(oppVocals);
			}
		}
		catch (e:Dynamic) {}

		#if FLX_PITCH
		vocals.pitch = playbackRate;
		opponentVocals.pitch = playbackRate;
		#end
		FlxG.sound.list.add(vocals);
		FlxG.sound.list.add(opponentVocals);

		inst = new FlxSound();
		try
		{
			inst.load(Paths.inst(songData.song, true, Paths.currentChartCategory, streamAudio));
		}
		catch (e:Dynamic) {}
		FlxG.sound.list.add(inst);

		notes = new NoteRenderLayer();
		if (ClientPrefs.data.sustainBehindStrums) notes.drawSustains = false; // sustain 交给 sustainLayer 画
		noteGroup.add(notes);

		noteHoldCover = new NoteHoldCover();
		noteGroup.add(noteHoldCover);

		// 变体的事件不能混入 base 的事件：events.json 的查找只按歌名、不带变体后缀，
		// 沿用 base 那份的话 strumTime 是 base BPM 的，套在变体音轨上会整体错位。
		// 所以变体优先读 events-<变体>.json（各首已按自己的 base/erect BPM 换算过），读不到才回退。
		// 后缀取 getAudioVariant() 而不是 chartAudioSuffix：后者不认 nightmare，
		// 而 nightmare 与 erect 共用音轨，同样得拿 erect 的事件。
		var eventsChart:SwagSong = null;
		var eventVariant:String = Difficulty.getAudioVariant();
		var eventSuffix:String = (eventVariant != null && eventVariant.length > 0) ? '-' + eventVariant.toLowerCase() : null;
		if (eventSuffix != null)
		{
			// 两段 try 必须分开写：getChart 对缺失文件是抛异常，共用一段会把 base 回退一起吞掉
			try { eventsChart = Song.getChart('events' + eventSuffix, songName); }
			catch (e:Dynamic) {}
		}
		if (eventsChart == null)
		{
			try { eventsChart = Song.getChart('events', songName); }
			catch (e:Dynamic) {}
		}
		// 读取口径对齐 PE 1.0.4：外置文件无条件读，内嵌事件在下方 songData.events 再读一次。
		// 两边同时有条目时，完全相同的（同毫秒 + 同事件名 + 同 v1/v2）在 makeEvent 里折叠成一条，
		// 避免同一事件触发两次（镜头叠加、音效叠放、脚本 onEvent 跑两遍）。
		eventKeys = new Map<String, Bool>();
		eventDuplicates = 0;
		if(eventsChart != null)
			for (event in eventsChart.events) //Event Notes
				for (i in 0...event[1].length)
					makeEvent(event, i);

		var oldNote:Note = null;
		var sectionsData:Array<SwagSection> = PlayState.SONG.notes;
		var middleActive:Bool = middleScrollActive(); // coop 下恒 false
		
		// Apply mirror notes if enabled
		// 回放时优先用录制时的 mirror 设置，保证 noteData 与录制一致
		var mirrorOn:Bool = (replayMirrorOverride != null)
			? (replayMirrorOverride == true)
			: (ClientPrefs.getGameplaySetting('mirrornotes') == true);
		if (mirrorOn)
		{
			for (sec in sectionsData)
			{
				if(sec == null || sec.sectionNotes == null) continue;
				for(i in 0...sec.sectionNotes.length)
				{
					var note = sec.sectionNotes[i];
					if(note == null) continue;
					if(note[1] == null) continue;
					var data:Int = Std.int(note[1]);
					if(data < 0) continue;
					var base = Math.floor(data / totalColumns) * totalColumns;
					var col = data % totalColumns;
					note[1] = base + totalColumns - 1 - col;
				}
			}
		}
		
		var ghostNotesCaught:Int = 0;
		// 幽灵音清理索引：列|是否玩家|类型|时间 → 已生成的 note。
		// 原实现是「每个 note 都全量扫 unspawnNotes」的 O(n²)：Malody 转换出来的谱面会把
		// 整首歌塞进一个 section（ex9 单 section 14199 个 note → 约 1 亿次比较），
		// 移动端直接卡死在 generateSong 里（主版也要 5 秒）。
		var ghostIndex:Map<String, Note> = new Map();
		var daBpm:Float = Conductor.bpm;
	
		for (section in sectionsData)
		{
			if (section.changeBPM != null && section.changeBPM && section.bpm != null && daBpm != section.bpm)
				daBpm = section.bpm;

			for (i in 0...section.sectionNotes.length)
			{
				final songNotes: Array<Dynamic> = section.sectionNotes[i];
				var spawnTime: Float = songNotes[0];
				var noteData:Int = Std.int(songNotes[1]);
				if (swapPlayerOpponent)
					noteData = noteData < totalColumns ? noteData + totalColumns : noteData - totalColumns;
				var noteColumn: Int = Std.int(noteData % totalColumns);
				var holdLength: Float = songNotes[2];
				var noteType: String = !Std.isOfType(songNotes[3], String) ? Note.defaultNoteTypes[songNotes[3]] : songNotes[3];
				if (Math.isNaN(holdLength))
					holdLength = 0.0;

				var gottaHitNote:Bool = (noteData < totalColumns);

				// CLEAR ANY POSSIBLE GHOST NOTES
				// 语义与原全量扫描一致：同列 + 同阵营 + 同类型 + 时间完全相等（原来用
				// |diff| < FlxMath.EPSILON，等价于精确相等）就删掉旧的。索引只留最近一个 ——
				// 同一个键本来就不可能同时存在两个（上一个已经在生成时就删了）。
				var ghostKey:String = '$noteColumn|${gottaHitNote ? 1 : 0}|$noteType|$spawnTime';
				if (i != 0)
				{
					var evilNote:Note = ghostIndex.get(ghostKey);
					if (evilNote != null && unspawnNotes.remove(evilNote))
					{
						if (evilNote.tail.length > 0)
							for (tail in evilNote.tail)
							{
								tail.destroy();
								unspawnNotes.remove(tail);
							}
						evilNote.destroy();
						ghostNotesCaught++;
					}
				}

				var swagNote:Note = new Note(spawnTime, noteColumn, oldNote);

				var isAlt: Bool = section.altAnim && !gottaHitNote;
				swagNote.gfNote = (section.gfSection && gottaHitNote == section.mustHitSection);
				swagNote.animSuffix = isAlt ? "-alt" : "";
				swagNote.mustPress = gottaHitNote;
				swagNote.sustainLength = holdLength;
				swagNote.noteType = noteType;
	
				swagNote.scrollFactor.set();
				unspawnNotes.push(swagNote);
				ghostIndex.set(ghostKey, swagNote);

				var curStepCrochet:Float = 60 / daBpm * 1000 / 4.0;
				final roundSus:Int = Math.round(swagNote.sustainLength / curStepCrochet);
				if(roundSus > 0)
				{
					for (susNote in 0...roundSus)
					{
						oldNote = unspawnNotes[Std.int(unspawnNotes.length - 1)];

						var sustainNote:Note = new Note(spawnTime + (curStepCrochet * susNote), noteColumn, oldNote, true);
						sustainNote.animSuffix = swagNote.animSuffix;
						sustainNote.mustPress = swagNote.mustPress;
						sustainNote.gfNote = swagNote.gfNote;
						sustainNote.noteType = swagNote.noteType;
						sustainNote.scrollFactor.set();
						sustainNote.parent = swagNote;
						unspawnNotes.push(sustainNote);
						swagNote.tail.push(sustainNote);

						sustainNote.correctionOffset = swagNote.height / 2;
						if(!PlayState.isPixelStage)
						{
							if(oldNote.isSustainNote)
							{
								oldNote.scale.y *= Note.SUSTAIN_SIZE / oldNote.frameHeight;
								oldNote.scale.y /= playbackRate;
								oldNote.resizeByRatio(curStepCrochet / Conductor.stepCrochet);
							}

							if(ClientPrefs.data.downScroll)
								sustainNote.correctionOffset = 0;
						}
						else if(oldNote.isSustainNote)
						{
							oldNote.scale.y /= playbackRate;
							oldNote.resizeByRatio(curStepCrochet / Conductor.stepCrochet);
						}

					if(middleActive)
					{
						// CPU 侧被挤到屏幕边缘，人类操作的一侧居中（对手模式下互换）
						if(noteIsCpuSide(sustainNote))
						{
							sustainNote.x += 310;
							if(noteColumn > 1) //Up and Right
								sustainNote.x += FlxG.width / 2 + 25;
						}
						else sustainNote.x += FlxG.width / 2;
					}
					else if (sustainNote.mustPress) sustainNote.x += FlxG.width / 2; // general offset
					}
				}

				if(middleActive)
				{
					// CPU 侧被挤到屏幕边缘，人类操作的一侧居中（对手模式下互换）
					if(noteIsCpuSide(swagNote))
					{
						swagNote.x += 310;
						if(noteColumn > 1) //Up and Right
						{
							swagNote.x += FlxG.width / 2 + 25;
						}
					}
					else swagNote.x += FlxG.width / 2;
				}
				else if (swagNote.mustPress)
				{
					swagNote.x += FlxG.width / 2; // general offset
				}
				if(!noteTypes.contains(swagNote.noteType))
					noteTypes.push(swagNote.noteType);

				oldNote = swagNote;
			}
		}
		trace('["${SONG.song.toUpperCase()}" CHART INFO]: Ghost Notes Cleared: $ghostNotesCaught');
		for (event in songData.events) //Event Notes
			for (i in 0...event[1].length)
				makeEvent(event, i);

		if (eventDuplicates > 0)
			trace('["${SONG.song.toUpperCase()}" EVENT INFO]: Duplicated events collapsed: $eventDuplicates');

		unspawnNotes.sort(sortByTime);
		generatedMusic = true;
	}

	// called only once per different event (Used for precaching)
	function eventPushed(event:EventNote) {
		eventPushedUnique(event);
		#if STAGE_ERECT
		if (event.event == 'Set Camera Zoom' || event.event == 'Set Camera Bop')
		{
			// 这套混音使用独立的相机节奏，避免与默认的四拍变焦叠加。
			erectCameraBopEnabled = true;
			camZoomingMult = 0;
		}
		#end
		if(eventsPushed.contains(event.event)) {
			return;
		}

		stagesFunc(function(stage:BaseStage) stage.eventPushed(event));
		eventsPushed.push(event.event);
	}

	// called by every event with the same name
	function eventPushedUnique(event:EventNote) {
		switch(event.event) {
			case "Change Character":
				var charType:Int = 0;
				switch(event.value1.toLowerCase()) {
					case 'gf' | 'girlfriend':
						charType = 2;
					case 'dad' | 'opponent':
						charType = 1;
					default:
						var val1:Int = Std.parseInt(event.value1);
						if(Math.isNaN(val1)) val1 = 0;
						charType = val1;
				}

				var newCharacter:String = event.value2;
				addCharacterToList(newCharacter, charType);

			case 'Play Sound':
				Paths.sound(event.value1); //Precache sound
		}
		stagesFunc(function(stage:BaseStage) stage.eventPushedUnique(event));
	}

	function eventEarlyTrigger(event:EventNote):Float {
		var returnedValue:Null<Float> = callOnScripts('eventEarlyTrigger', [event.event, event.value1, event.value2, event.strumTime], true);
		if(returnedValue != null && returnedValue != 0) {
			return returnedValue;
		}

		switch(event.event) {
			case 'Kill Henchmen': //Better timing so that the kill sound matches the beat intended
				return 280; //Plays 280ms before the actual position
		}
		return 0;
	}

	public static function sortByTime(Obj1:Dynamic, Obj2:Dynamic):Int
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1.strumTime, Obj2.strumTime);

	/**
	 * 事件去重签名：毫秒（取整到 1ms）+ 事件名 + value1 + value2。
	 * 供 PlayState 折叠内嵌/外置重复条目，编辑器合并外置事件时也用同一套判断。
	 */
	public static function eventSignature(strumTime:Float, eventName:String, value1:String, value2:String):String
		return '${Math.round(strumTime * 1000)}|$eventName|$value1|$value2';

	function makeEvent(event:Array<Dynamic>, i:Int)
	{
		var strumTime:Float = event[0] + ClientPrefs.data.noteOffset;
		var eventName:String = event[1][i][0];
		var value1:String = event[1][i][1];
		var value2:String = event[1][i][2];

		// 同一条事件既内嵌在谱面里、又出现在外置 events 文件里时只留一条。
		// 实例：spaghetti 的 events.json 与谱面内嵌的 468 条完全一致（它只是 V-Slice 导入时
		// 顺手导出的副本），不折叠的话 468 条全部触发两次 —— ZoomCamera 会套两层 tween、
		// sserafim 那套灯光/换色事件会跑两遍。
		var key:String = eventSignature(strumTime, eventName, value1, value2);
		if (eventKeys.exists(key))
		{
			eventDuplicates++;
			return;
		}
		eventKeys.set(key, true);

		var subEvent:EventNote = {
			strumTime: strumTime,
			event: eventName,
			value1: value1,
			value2: value2
		};
		eventNotes.push(subEvent);
		eventPushed(subEvent);
		callOnScripts('onEventPushed', [subEvent.event, subEvent.value1 != null ? subEvent.value1 : '', subEvent.value2 != null ? subEvent.value2 : '', subEvent.strumTime]);
	}

	public var skipArrowStartTween:Bool = false; //for lua
	private function generateStaticArrows(player:Int):Void
	{
		var middleActive:Bool = middleScrollActive(); // coop 下恒 false
		var cpuSide:Bool = strumGroupIsCpuSide(player); // 该组是否为 CPU 自动演奏的一侧
		var screenWidthRatio:Float = FlxG.width / 1280.0;
		var strumLineX:Float = middleActive ? STRUM_X_MIDDLESCROLL * screenWidthRatio : STRUM_X * screenWidthRatio * screenWidthRatio * screenWidthRatio * screenWidthRatio;
		var strumLineY:Float = ClientPrefs.data.downScroll ? (FlxG.height - 150) : 50;
		var columns:Int = totalColumns > 0 ? totalColumns : Note.getColumnsPerPlayer(SONG);
		// 多K居中关闭按K缩放后音轨总宽不再是 4K 的 4*BASE_SWAG_WIDTH → 重解人类侧起点让整条轨道
		// 仍以屏幕中线居中（终点 x0 = strumLineX + 50 + FlxG.width/2，两侧模式一致）。
		// 按K缩放时 columns*spacing 恒为 4K 总宽，shift 为 0，原布局分毫不动；CPU 侧维持贴边布局不动。
		if(middleActive && !cpuSide)
		{
			var laneWidth:Float = columns * Note.getNoteSpacing(columns);
			strumLineX += (Note.BASE_SWAG_WIDTH * 4 - laneWidth) / 2;
		}
		for (i in 0...columns)
		{
			// FlxG.log.add(i);
			var targetAlpha:Float = ClientPrefs.data.noteAlpha;
			if (cpuSide)
			{
				if(!ClientPrefs.data.opponentStrums) targetAlpha = 0;
				else if(middleActive) targetAlpha = 0.35;
			}

			var babyArrow:StrumNote = new StrumNote(strumLineX, strumLineY, i, player);
			babyArrow.downScroll = ClientPrefs.data.downScroll;
			if (!isStoryMode && !skipArrowStartTween)
			{
				//babyArrow.y -= 10;
				babyArrow.alpha = 0;
				FlxTween.tween(babyArrow, {/*y: babyArrow.y + 10,*/ alpha: targetAlpha}, 1, {ease: FlxEase.circOut, startDelay: 0.5 + (0.2 * i)});
			}
			else babyArrow.alpha = targetAlpha;

			if (player == 1)
				playerStrums.add(babyArrow);
			else
				opponentStrums.add(babyArrow);

			// 视觉分组（谁在左半屏谁在右半屏）仍由 player 决定，与 getStrumGroup() 保持一致；
			// middlescroll 只是在此之上把 CPU 侧挤到屏幕边缘、把人类操作的一侧拉到屏幕中央。
			// 必须在 babyArrow.playerPosition() 之前做，因为 playerPosition 会再加 (FlxG.width / 2) * player。
			if (middleActive)
			{
				if (cpuSide)
				{
					if (player > 0) babyArrow.x -= FlxG.width / 2; // 抵消 playerPosition 给 player 组加的右半屏基准
					babyArrow.x += 310 * screenWidthRatio;
					if(i > 1) { //Up and Right
						babyArrow.x += FlxG.width / 2 + 25 * screenWidthRatio;
					}
				}
				else if (player < 1)
				{
					babyArrow.x += FlxG.width / 2; // opponent 组没有右半屏基准，补上才能居中（对手模式下它由人类操作）
				}
			}

			strumLineNotes.add(babyArrow);
			babyArrow.playerPosition();
		}
	}

	override function openSubState(SubState:FlxSubState)
	{
		stagesFunc(function(stage:BaseStage) stage.openSubState(SubState));
		if (paused)
		{
			if (FlxG.sound.music != null)
			{
				FlxG.sound.music.pause();
				vocals.pause();
				opponentVocals.pause();
			}
			FlxTimer.globalManager.forEach(function(tmr:FlxTimer) if(!tmr.finished) tmr.active = false);
			FlxTween.globalManager.forEach(function(twn:FlxTween) if(!twn.finished) twn.active = false);
		}

		super.openSubState(SubState);
	}

	public var canResync:Bool = true;
	override function closeSubState()
	{
		super.closeSubState();
		
		stagesFunc(function(stage:BaseStage) stage.closeSubState());
		if (paused)
		{
			if (FlxG.sound.music != null && !startingSong && canResync)
			{
				resyncVocals();
			}
			FlxTimer.globalManager.forEach(function(tmr:FlxTimer) if(!tmr.finished) tmr.active = true);
			FlxTween.globalManager.forEach(function(twn:FlxTween) if(!twn.finished) twn.active = true);

			paused = false;
			callOnScripts('onResume');
			resetRPC(startTimer != null && startTimer.finished);
		}
	}

	#if DISCORD_ALLOWED
	override public function onFocus():Void
	{
		super.onFocus();
		if (!paused && health > 0)
		{
			resetRPC(Conductor.songPosition > 0.0);
		}
	}

	override public function onFocusLost():Void
	{
		super.onFocusLost();
		if (!paused && health > 0 && autoUpdateRPC)
		{
			DiscordClient.changePresence(detailsPausedText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter());
		}
	}
	#end

	// Updating Discord Rich Presence.
	public var autoUpdateRPC:Bool = true; //performance setting for custom RPC things
	function resetRPC(?showTime:Bool = false)
	{
		#if DISCORD_ALLOWED
		if(!autoUpdateRPC) return;

		if (showTime)
			DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter(), true, songLength - Conductor.songPosition - ClientPrefs.data.noteOffset);
		else
			DiscordClient.changePresence(detailsText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter());
		#end
	}

	function resyncVocals():Void
	{
		if(finishTimer != null) return;

		trace('resynced vocals at ' + Math.floor(Conductor.songPosition));

		FlxG.sound.music.play();
		#if FLX_PITCH FlxG.sound.music.pitch = playbackRate; #end
		Conductor.songPosition = FlxG.sound.music.time + Conductor.offset;

		var checkVocals = [vocals, opponentVocals];
		for (voc in checkVocals)
		{
			if (FlxG.sound.music.time < vocals.length)
			{
				voc.time = FlxG.sound.music.time;
				#if FLX_PITCH voc.pitch = playbackRate; #end
				voc.play();
			}
			else voc.pause();
		}
	}

	public var paused:Bool = false;
	public var canReset:Bool = true;
	var startedCountdown:Bool = false;
	var canPause:Bool = true;
	var freezeCamera:Bool = false;
	var allowDebugKeys:Bool = true;

	// Chart Helper / HScript 用：MusicBeatState 里的 curSection / curStep 是 private
	public function getSectionIndex():Int
	{
		return curSection;
	}

	public function getStepIndex():Int
	{
		return curStep;
	}

	override public function update(elapsed:Float)
	{
	if(ClientPrefs.data.skipDeath&& health <=0)  
	{	
		openPauseMenu();
		PauseSubState.restartSong();
	}
	#if VIDEOS_ALLOWED
	// 视频跟随游戏暂停：只在 paused 发生变化的那一帧切换，避免每帧重复调用
	if (videoCutscene != null && !videoCutscene.alreadyDestroyed)
	{
		if (paused != _videoPauseState)
		{
			_videoPauseState = paused;
			if (paused) videoCutscene.pause();
			else videoCutscene.resume();
		}
	}
	else if (videoCutscene == null)
		_videoPauseState = paused; // 无视频时保持同步，避免新视频建立瞬间被误暂停
	#end
		if(!inCutscene && !paused && !freezeCamera) {
			FlxG.camera.followLerp = 0.04 * cameraSpeed * playbackRate;
			var idleAnim:Bool = (boyfriend.getAnimationName().startsWith('idle') || boyfriend.getAnimationName().startsWith('danceLeft') || boyfriend.getAnimationName().startsWith('danceRight'));
			if(!startingSong && !endingSong && idleAnim) {
				boyfriendIdleTime += elapsed;
				if(boyfriendIdleTime >= 0.15) { // Kind of a mercy thing for making the achievement easier to get as it's apparently frustrating to some playerss
					boyfriendIdled = true;
				}
			} else {
				boyfriendIdleTime = 0;
			}
		}
		else FlxG.camera.followLerp = 0;
		callOnScripts('onUpdate', [elapsed]);

		super.update(elapsed);

		if (loadRep && frameRep != null && !paused && !endingSong && !startingSong && generatedMusic)
		{
			frameRep.processReplayFrames(Conductor.songPosition, this);
		}

		if (!loadRep && !inReplay && frameRep != null && !practiceMode && !cpuControlled && generatedMusic)
			frameRep.recordFrame(Conductor.songPosition, keysArray);

		setOnScripts('curDecStep', curDecStep);
		setOnScripts('curDecBeat', curDecBeat);

		if(botplayTxt != null && botplayTxt.visible) {
			botplaySine += 180 * elapsed;
			botplayTxt.alpha = 1 - Math.sin((Math.PI * botplaySine) / 180);
		}
		if (frameReplayTxt != null && frameReplayTxt.visible) {
			replaySine += 180 * elapsed;
			frameReplayTxt.alpha = 1 - Math.sin((Math.PI * replaySine) / 180);
		}

 		if (controls.PAUSE && startedCountdown && canPause || FlxG.mouse.justPressedRight || FlxG.mouse.justPressedMiddle)
		{
			var ret:Dynamic = callOnScripts('onPause', null, true);
			if(ret != LuaUtils.Function_Stop) {
				openPauseMenu();
			}
		}

		if(!endingSong && !inCutscene && allowDebugKeys)
		{
			#if sys
			if (controls.justPressed('debug_1'))
				openChartEditor();
			else if (controls.justPressed('debug_2'))
				openCharacterEditor();
			#end
		}

		if (healthBar.bounds.max != null && health > healthBar.bounds.max)
			health = healthBar.bounds.max;

		updateIconsScale(elapsed);
		updateIconsPosition();

		if (startedCountdown && !paused)
		{
			Conductor.songPosition += elapsed * 1000 * playbackRate;
			if (Conductor.songPosition >= Conductor.offset)
			{
				Conductor.songPosition = FlxMath.lerp(FlxG.sound.music.time + Conductor.offset, Conductor.songPosition, Math.exp(-elapsed * 5));
				var timeDiff:Float = Math.abs((FlxG.sound.music.time + Conductor.offset) - Conductor.songPosition);
				if (timeDiff > 1000 * playbackRate)
					Conductor.songPosition = Conductor.songPosition + 1000 * FlxMath.signOf(timeDiff);
			}
		}

		if (startingSong)
		{
			if (startedCountdown && Conductor.songPosition >= Conductor.offset)
				startSong();
			else if(!startedCountdown)
				Conductor.songPosition = -Conductor.crochet * 5 + Conductor.offset;
		}
		else if (!paused && updateTime)
		{
			var curTime:Float = Math.max(0, Conductor.songPosition - ClientPrefs.data.noteOffset);
			songPercent = (curTime / songLength);

			var songCalc:Float = (songLength - curTime);
			if(ClientPrefs.data.timeBarType == 'Time Elapsed') songCalc = curTime;

			var secondsTotal:Int = Math.floor(songCalc / 1000);
			if(secondsTotal < 0) secondsTotal = 0;

			if(ClientPrefs.data.timeBarType != 'Song Name')
				timeTxt.text = FlxStringUtil.formatTime(secondsTotal, false);
		}

		if (camZooming)
		{
			FlxG.camera.zoom = FlxMath.lerp(defaultCamZoom, FlxG.camera.zoom, Math.exp(-elapsed * 3.125 * camZoomingDecay * playbackRate));
			camHUD.zoom = FlxMath.lerp(1, camHUD.zoom, Math.exp(-elapsed * 3.125 * camZoomingDecay * playbackRate));
		}

		FlxG.watch.addQuick("secShit", curSection);
		FlxG.watch.addQuick("beatShit", curBeat);
		FlxG.watch.addQuick("stepShit", curStep);

		// RESET = Quick Game Over Screen
		if (!ClientPrefs.data.noReset && controls.RESET && canReset && !inCutscene && startedCountdown && !endingSong)
		{
			health = 0;
			trace("RESET = True");
		}
		doDeathCheck();

		if (unspawnNotes[0] != null)
		{
			var time:Float = spawnTime * playbackRate;
			if(songSpeed < 1) time /= songSpeed;
			if(unspawnNotes[0].multSpeed < 1) time /= unspawnNotes[0].multSpeed;

			while (unspawnNotes.length > 0 && unspawnNotes[0].strumTime - Conductor.songPosition < time)
			{
				var dunceNote:Note = unspawnNotes[0];
				notes.insert(0, dunceNote);
				if (sustainLayer != null && dunceNote.isSustainNote) sustainLayer.insert(0, dunceNote);
				dunceNote.spawned = true;

				callOnLuas('onSpawnNote', [notes.members.indexOf(dunceNote), dunceNote.noteData, dunceNote.noteType, dunceNote.isSustainNote, dunceNote.strumTime]);
				callOnHScript('onSpawnNote', [dunceNote]);

				var index:Int = unspawnNotes.indexOf(dunceNote);
				unspawnNotes.splice(index, 1);
			}
		}

		if (generatedMusic)
		{
			if(!inCutscene)
			{
				if(!cpuControlled)
					keysCheck();
				else
					playerDance();

				if(notes.length > 0)
				{
					if(startedCountdown)
					{
						var fakeCrochet:Float = (60 / SONG.bpm) * 1000;
						var i:Int = 0;
						while(i < notes.length)
						{
							var daNote:Note = notes.members[i];
							if(daNote == null) continue;

					var strumGroup:FlxTypedGroup<StrumNote> = getStrumGroup(daNote);
					var strum:StrumNote = strumGroup.members[daNote.noteData];
					daNote.followStrumNote(strum, fakeCrochet, songSpeed / playbackRate);

					if(noteIsHuman(daNote))
					{
						if(cpuControlled && !daNote.blockHit && daNote.canBeHit && (daNote.isSustainNote || daNote.strumTime <= Conductor.songPosition))
							goodNoteHit(daNote);
					}
					else if (isOpponentMode())
					{
						// 对手模式：CPU 打玩家侧，时间到就直接算命中
						if (!daNote.blockHit && daNote.strumTime <= Conductor.songPosition)
							opponentNoteHit(daNote);
					}
					else if (daNote.wasGoodHit && !daNote.hitByOpponent && !daNote.ignoreNote)
					{
						opponentNoteHit(daNote);
					}

					if(daNote.isSustainNote && strum.sustainReduce) daNote.clipToStrumNote(strum);

					if (Conductor.songPosition - daNote.strumTime > noteKillOffset)
					{
						if (noteIsHuman(daNote) && !cpuControlled && !daNote.ignoreNote && !endingSong && (daNote.tooLate || !daNote.wasGoodHit))
							noteMiss(daNote);

						daNote.active = daNote.visible = false;
						invalidateNote(daNote);
					}
					if(daNote.exists) i++;
					}
				}
				else
				{
					notes.forEachAlive(function(daNote:Note)
					{
						daNote.canBeHit = false;
						daNote.wasGoodHit = false;
					});
				}
				}
			}
			checkEventNote();
		}

		#if debug
		if(!endingSong && !startingSong) {
			if (FlxG.keys.justPressed.ONE) {
				KillNotes();
				FlxG.sound.music.onComplete();
			}
			if(FlxG.keys.justPressed.TWO) { //Go 10 seconds into the future :O
				setSongTime(Conductor.songPosition + 10000);
				clearNotesBefore(Conductor.songPosition);
			}
		}
		#end
	
		if (healthTextObj != null) healthTextObj.refresh();
		if (isSplitCoopMode())
		{
			if (judgementCounterPlayer != null) judgementCounterPlayer.refresh();
			if (judgementCounterOpponent != null) judgementCounterOpponent.refresh();
		}
		else if (judgementCounterObj != null) judgementCounterObj.refresh();

		if (chartHelperObj != null) chartHelperObj.refresh();

		setOnScripts('botPlay', cpuControlled);
		callOnScripts('onUpdatePost', [elapsed]);
	}

	// Health icon updaters
	public dynamic function updateIconsScale(elapsed:Float)
	{
		var mult:Float = FlxMath.lerp(1, iconP1.scale.x, Math.exp(-elapsed * 9 * playbackRate));
		iconP1.scale.set(mult, mult);
		iconP1.updateHitbox();

		var mult:Float = FlxMath.lerp(1, iconP2.scale.x, Math.exp(-elapsed * 9 * playbackRate));
		iconP2.scale.set(mult, mult);
		iconP2.updateHitbox();
	}

	public dynamic function updateIconsPosition()
	{
		var iconOffset:Int = 26;
		if(!isSplitCoopMode())
		{
		iconP1.x = healthBar.barCenter + (150 * iconP1.scale.x - 150) / 2 - iconOffset;
		iconP2.x = healthBar.barCenter - (150 * iconP2.scale.x) / 2 - iconOffset * 2;
		}
		else
		{
			iconP1.x = (150 * iconP1.scale.x) / 2 + iconOffset + 1000;
			iconP2.x = (150 * iconP2.scale.x) / 2 - iconOffset * 2;
		}
		
	}

	var iconsAnimations:Bool = true;

	function openPauseMenu()
	{
		FlxG.camera.followLerp = 0;
		persistentUpdate = false;
		persistentDraw = true;
		paused = true;

		#if VIDEOS_ALLOWED
		// 暂停子状态会停掉 PlayState.update()，所以要在打开菜单前同步暂停 mid-song 视频。
		if (videoCutscene != null && videoCutscene.waiting && !videoCutscene.alreadyDestroyed)
		{
			_videoPauseState = paused;
			videoCutscene.pause();
		}
		#end

		if(FlxG.sound.music != null) {
			FlxG.sound.music.pause();
			vocals.pause();
			opponentVocals.pause();
		}
		if(!cpuControlled)
		{
			for (note in playerStrums)
				if(note.animation.curAnim != null && note.animation.curAnim.name != 'static')
				{
					note.playAnim('static');
					note.resetAnim = 0;
				}
		}
		if (ClientPrefs.data.charmPause)
		{
			openSubState(new NewPauseSubState());
		}
		else
		{
			openSubState(new PauseSubState());
		}

		#if DISCORD_ALLOWED
		if(autoUpdateRPC) DiscordClient.changePresence(detailsPausedText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter());
		#end
	}

	#if sys
	function openChartEditor()
	{
		canResync = false;
		FlxG.camera.followLerp = 0;
		persistentUpdate = false;
		chartingMode = true;
		paused = true;

		if(FlxG.sound.music != null)
			FlxG.sound.music.stop();
		if(vocals != null)
			vocals.pause();
		if(opponentVocals != null)
			opponentVocals.pause();

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Chart Editor", null, null, true);
		DiscordClient.resetClientID();
		#end

		MusicBeatState.switchState(new ChartingState());
	}

	function openCharacterEditor()
	{
		canResync = false;
		FlxG.camera.followLerp = 0;
		persistentUpdate = false;
		paused = true;

		if(FlxG.sound.music != null)
			FlxG.sound.music.stop();
		if(vocals != null)
			vocals.pause();
		if(opponentVocals != null)
			opponentVocals.pause();

		#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end
		MusicBeatState.switchState(new CharacterEditorState(SONG.player2));
	}
	#end

	public var isDead:Bool = false; //Don't mess with this on Lua!!!
	public var gameOverTimer:FlxTimer;
	function doDeathCheck(?skipHealthCheck:Bool = false) {
		// 与原版 PE 1.0.4 完全一致：只看总 health。
		// split coop 的 side 血量是纯 HUD，绝不能参与死亡判定（旧实现里某侧见底 + 另一侧也见底
		// 会在 Fatal Finale 这类长曲里被误判成直接死亡）。
		var shouldDie:Bool = ((skipHealthCheck && instakillOnMiss) || health <= 0);

	if (shouldDie && !practiceMode && !isDead && gameOverTimer == null && !ClientPrefs.data.skipDeath)
		{
			var ret:Dynamic = callOnScripts('onGameOver', null, true);
			if(ret != LuaUtils.Function_Stop)
			{
				FlxG.animationTimeScale = 1;
				boyfriend.stunned = true;
				deathCounter++;

				paused = true;
				canResync = false;
				canPause = false;
				#if VIDEOS_ALLOWED
				if(videoCutscene != null)
				{
					videoCutscene.destroy();
					videoCutscene = null;
				}
				#end

				persistentUpdate = false;
				persistentDraw = false;
				FlxTimer.globalManager.clear();
				FlxTween.globalManager.clear();
				FlxG.camera.filters = [];

				if(GameOverSubstate.deathDelay > 0)
				{
					gameOverTimer = new FlxTimer().start(GameOverSubstate.deathDelay, function(_)
					{
						vocals.stop();
						opponentVocals.stop();
						FlxG.sound.music.stop();
						openSubState(new GameOverSubstate(boyfriend));
						gameOverTimer = null;
					});
				}
				else
				{
					vocals.stop();
					opponentVocals.stop();
					FlxG.sound.music.stop();
					openSubState(new GameOverSubstate(boyfriend));
				}

				// MusicBeatState.switchState(new GameOverState(boyfriend.getViewPosition().x, boyfriend.getViewPosition().y));

				#if DISCORD_ALLOWED
				// Game Over doesn't get his its variable because it's only used here
				if(autoUpdateRPC) DiscordClient.changePresence("Game Over - " + detailsText, SONG.song + " (" + storyDifficultyText + ")", iconP2.getCharacter());
				#end
				isDead = true;
				return true;
			}
		}
		return false;
	}

	public function checkEventNote() {
		while(eventNotes.length > 0) {
			var leStrumTime:Float = eventNotes[0].strumTime;
			if(Conductor.songPosition < leStrumTime) {
				return;
			}

			var value1:String = '';
			if(eventNotes[0].value1 != null)
				value1 = eventNotes[0].value1;

			var value2:String = '';
			if(eventNotes[0].value2 != null)
				value2 = eventNotes[0].value2;

			triggerEvent(eventNotes[0].event, value1, value2, leStrumTime);
			eventNotes.shift();
		}
	}

	public function triggerEvent(eventName:String, value1:String, value2:String, strumTime:Float) {
		var flValue1:Null<Float> = Std.parseFloat(value1);
		var flValue2:Null<Float> = Std.parseFloat(value2);
		if(Math.isNaN(flValue1)) flValue1 = null;
		if(Math.isNaN(flValue2)) flValue2 = null;

		switch(eventName) {
			case 'Hey!':
				var value:Int = 2;
				switch(value1.toLowerCase().trim()) {
					case 'bf' | 'boyfriend' | '0':
						value = 0;
					case 'gf' | 'girlfriend' | '1':
						value = 1;
				}

				if(flValue2 == null || flValue2 <= 0) flValue2 = 0.6;

				if(value != 0) {
					if(dad.curCharacter.startsWith('gf')) { //Tutorial GF is actually Dad! The GF is an imposter!! ding ding ding ding ding ding ding, dindinding, end my suffering
						dad.playAnim('cheer', true);
						dad.specialAnim = true;
						dad.heyTimer = flValue2;
					} else if (gf != null) {
						gf.playAnim('cheer', true);
						gf.specialAnim = true;
						gf.heyTimer = flValue2;
					}
				}
				if(value != 1) {
					boyfriend.playAnim('hey', true);
					boyfriend.specialAnim = true;
					boyfriend.heyTimer = flValue2;
				}

			case 'Set GF Speed':
				if(flValue1 == null || flValue1 < 1) flValue1 = 1;
				gfSpeed = Math.round(flValue1);

			case 'Add Camera Zoom':
				if(ClientPrefs.data.camZooms && FlxG.camera.zoom < 1.35) {
					if(flValue1 == null) flValue1 = 0.015;
					if(flValue2 == null) flValue2 = 0.03;

					FlxG.camera.zoom += flValue1;
					camHUD.zoom += flValue2;
				}

			case 'Play Animation':
				//trace('Anim to play: ' + value1);
				var char:Character = dad;
				switch(value2.toLowerCase().trim()) {
					case 'bf' | 'boyfriend':
						char = boyfriend;
					case 'gf' | 'girlfriend':
						char = gf;
					default:
						if(flValue2 == null) flValue2 = 0;
						switch(Math.round(flValue2)) {
							case 1: char = boyfriend;
							case 2: char = gf;
						}
				}

				if (char != null)
				{
					char.playAnim(value1, true);
					char.specialAnim = true;
				}

			#if STAGE_ERECT
			case 'Set Camera Target':
				setErectCameraTarget(value1, value2);

			case 'Set Camera Zoom':
				setErectCameraZoom(value1, value2);

			case 'Set Camera Bop':
				setErectCameraBop(value1, value2);
			#end

			case 'Camera Follow Pos':
				if(camFollow != null)
				{
					isCameraOnForcedPos = false;
					if(flValue1 != null || flValue2 != null)
					{
						isCameraOnForcedPos = true;
						if(flValue1 == null) flValue1 = 0;
						if(flValue2 == null) flValue2 = 0;
						camFollow.x = flValue1;
						camFollow.y = flValue2;
					}
				}

			case 'Alt Idle Animation':
				var char:Character = dad;
				switch(value1.toLowerCase().trim()) {
					case 'gf' | 'girlfriend':
						char = gf;
					case 'boyfriend' | 'bf':
						char = boyfriend;
					default:
						var val:Int = Std.parseInt(value1);
						if(Math.isNaN(val)) val = 0;

						switch(val) {
							case 1: char = boyfriend;
							case 2: char = gf;
						}
				}

				if (char != null)
				{
					char.idleSuffix = value2;
					char.recalculateDanceIdle();
				}

			case 'Screen Shake':
				var valuesArray:Array<String> = [value1, value2];
				var targetsArray:Array<FlxCamera> = [camGame, camHUD];
				for (i in 0...targetsArray.length) {
					var split:Array<String> = valuesArray[i].split(',');
					var duration:Float = 0;
					var intensity:Float = 0;
					if(split[0] != null) duration = Std.parseFloat(split[0].trim());
					if(split[1] != null) intensity = Std.parseFloat(split[1].trim());
					if(Math.isNaN(duration)) duration = 0;
					if(Math.isNaN(intensity)) intensity = 0;

					if(duration > 0 && intensity != 0) {
						targetsArray[i].shake(intensity, duration);
					}
				}


			case 'Change Character':
				var charType:Int = 0;
				switch(value1.toLowerCase().trim()) {
					case 'gf' | 'girlfriend':
						charType = 2;
					case 'dad' | 'opponent':
						charType = 1;
					default:
						charType = Std.parseInt(value1);
						if(Math.isNaN(charType)) charType = 0;
				}

				switch(charType) {
					case 0:
						if(boyfriend.curCharacter != value2) {
							if(!boyfriendMap.exists(value2)) {
								addCharacterToList(value2, charType);
							}

							var lastAlpha:Float = boyfriend.alpha;
							boyfriend.alpha = 0.00001;
							boyfriend = boyfriendMap.get(value2);
							boyfriend.alpha = lastAlpha;
							iconP1.changeIcon(boyfriend.healthIcon);
						}
						setOnScripts('boyfriendName', boyfriend.curCharacter);

					case 1:
						if(dad.curCharacter != value2) {
							if(!dadMap.exists(value2)) {
								addCharacterToList(value2, charType);
							}

							var wasGf:Bool = dad.curCharacter.startsWith('gf-') || dad.curCharacter == 'gf';
							var lastAlpha:Float = dad.alpha;
							dad.alpha = 0.00001;
							dad = dadMap.get(value2);
							if(!dad.curCharacter.startsWith('gf-') && dad.curCharacter != 'gf') {
								if(wasGf && gf != null) {
									gf.visible = true;
								}
							} else if(gf != null) {
								gf.visible = false;
							}
							dad.alpha = lastAlpha;
							iconP2.changeIcon(dad.healthIcon);
						}
						setOnScripts('dadName', dad.curCharacter);

					case 2:
						if(gf != null)
						{
							if(gf.curCharacter != value2)
							{
								if(!gfMap.exists(value2)) {
									addCharacterToList(value2, charType);
								}

								var lastAlpha:Float = gf.alpha;
								gf.alpha = 0.00001;
								gf = gfMap.get(value2);
								gf.alpha = lastAlpha;
							}
							setOnScripts('gfName', gf.curCharacter);
						}
				}
				reloadHealthBarColors();

			if(ClientPrefs.data.customColor){
                reloadTimeBarAndTextColors();
                reloadCounterColors();
            }

			case 'Change Scroll Speed':
				if (songSpeedType != "constant")
				{
					if(flValue1 == null) flValue1 = 1;
					if(flValue2 == null) flValue2 = 0;

					var newValue:Float = SONG.speed * ClientPrefs.getGameplaySetting('scrollspeed') * flValue1;
					if(flValue2 <= 0)
						songSpeed = newValue;
					else
						songSpeedTween = FlxTween.tween(this, {songSpeed: newValue}, flValue2 / playbackRate, {ease: FlxEase.linear, onComplete:
							function (twn:FlxTween)
							{
								songSpeedTween = null;
							}
						});
				}

			case 'Set Property':
				try
				{
					var trueValue:Dynamic = value2.trim();
					if (trueValue == 'true' || trueValue == 'false') trueValue = trueValue == 'true';
					else if (flValue2 != null) trueValue = flValue2;
					else trueValue = value2;

					var split:Array<String> = value1.split('.');
					if(split.length > 1) {
						LuaUtils.setVarInArray(LuaUtils.getPropertyLoop(split), split[split.length-1], trueValue);
					} else {
						LuaUtils.setVarInArray(this, value1, trueValue);
					}
				}
				catch(e:Dynamic)
				{
					var len:Int = e.message.indexOf('\n') + 1;
					if(len <= 0) len = e.message.length;
					#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
					addTextToDebug('ERROR ("Set Property" Event) - ' + e.message.substr(0, len), FlxColor.RED);
					#else
					FlxG.log.warn('ERROR ("Set Property" Event) - ' + e.message.substr(0, len));
					#end
				}

			case 'Play Sound':
				if(flValue2 == null) flValue2 = 1;
				FlxG.sound.play(Paths.sound(value1), flValue2);
		}

		stagesFunc(function(stage:BaseStage) stage.eventCalled(eventName, value1, value2, flValue1, flValue2, strumTime));
		callOnScripts('onEvent', [eventName, value1, value2, strumTime]);
	}

	#if STAGE_ERECT
	private function getErectEase(name:String):Dynamic
	{
		var easing:Dynamic = Reflect.field(FlxEase, name);
		return (easing != null) ? easing : FlxEase.linear;
	}

	private function setErectCameraTarget(value1:String, value2:String):Void
	{
		if (camFollow == null) return;

		var targetData:Array<String> = (value1 == null ? '' : value1).split(',');
		var targetName:String = targetData[0].trim().toLowerCase();
		if (targetName.length == 0)
		{
			if (erectCameraTargetTween != null) erectCameraTargetTween.cancel();
			erectCameraTargetTween = null;
			isCameraOnForcedPos = false;
			FlxG.camera.target = camFollow;
			return;
		}

		var target:Character = null;
		var targetType:Int = -1;
		switch (targetName)
		{
			case 'bf' | 'boyfriend' | '0': target = boyfriend; targetType = 0;
			case 'dad' | 'opponent' | '1': target = dad; targetType = 1;
			case 'gf' | 'girlfriend' | '2': target = gf; targetType = 2;
		}

		var targetX:Float = 0;
		var targetY:Float = 0;
		if (target != null)
		{
			var midpoint = target.getMidpoint();
			switch (targetType)
			{
				case 0:
					targetX = midpoint.x - target.cameraPosition[0] + boyfriendCameraOffset[0] - 100;
					targetY = midpoint.y + target.cameraPosition[1] + boyfriendCameraOffset[1] - 100;
				case 1:
					targetX = midpoint.x + target.cameraPosition[0] + opponentCameraOffset[0] + 150;
					targetY = midpoint.y + target.cameraPosition[1] + opponentCameraOffset[1] - 100;
				case 2:
					targetX = midpoint.x + target.cameraPosition[0] + girlfriendCameraOffset[0];
					targetY = midpoint.y + target.cameraPosition[1] + girlfriendCameraOffset[1];
			}
		}

		if (targetData.length > 1)
		{
			var offsetX:Float = Std.parseFloat(targetData[1].trim());
			if (!Math.isNaN(offsetX)) targetX += offsetX;
		}
		if (targetData.length > 2)
		{
			var offsetY:Float = Std.parseFloat(targetData[2].trim());
			if (!Math.isNaN(offsetY)) targetY += offsetY;
		}

		isCameraOnForcedPos = true;
		if (erectCameraTargetTween != null) erectCameraTargetTween.cancel();
		var transition:Array<String> = (value2 == null ? '' : value2).split(',');
		var steps:Float = transition.length > 0 ? Std.parseFloat(transition[0].trim()) : 0;
		if (Math.isNaN(steps) || steps <= 0)
		{
			erectCameraTargetTween = null;
			FlxG.camera.target = camFollow;
			camFollow.setPosition(targetX, targetY);
			return;
		}

		var easeName:String = (transition.length > 1) ? transition[1].trim() : 'linear';
		var easing:Float->Float = cast getErectEase(easeName);
		var duration:Float = Conductor.stepCrochet * steps / 1000 / Math.max(0.001, playbackRate);
		FlxG.camera.target = null;
		// camFollow 保持"世界坐标"语义（与常规 follow 一致，scroll = camFollow - 半屏），
		// 过渡期间先停 follow、直接 tween scroll；结束时恢复 follow，锚点已落在终点。
		camFollow.setPosition(targetX, targetY);
		erectCameraTargetTween = FlxTween.tween(FlxG.camera.scroll, {x: targetX - FlxG.width / 2, y: targetY - FlxG.height / 2}, duration, {ease: easing, onComplete: function(_) {
			erectCameraTargetTween = null;
			FlxG.camera.target = camFollow;
		}});
	}

	private function setErectCameraZoom(value1:String, value2:String):Void
	{
		var zoomData:Array<String> = (value1 == null ? '' : value1).split(',');
		var targetZoom:Float = zoomData.length > 0 ? Std.parseFloat(zoomData[0].trim()) : Math.NaN;
		if (Math.isNaN(targetZoom)) return;
		if (zoomData.length > 1 && zoomData[1].trim().toLowerCase() == 'stage')
		{
			var stageData:StageFile = StageData.getStageFile(curStage);
			if (stageData != null) targetZoom *= stageData.defaultZoom;
		}

		camZoomingMult = 0;
		erectCameraBopEnabled = true;
		if (erectCameraZoomTween != null) erectCameraZoomTween.cancel();
		var transition:Array<String> = (value2 == null ? '' : value2).split(',');
		var steps:Float = transition.length > 0 ? Std.parseFloat(transition[0].trim()) : 0;
		if (Math.isNaN(steps) || steps <= 0)
		{
			erectCameraZoomTween = null;
			defaultCamZoom = targetZoom;
			return;
		}

		var easeName:String = (transition.length > 1) ? transition[1].trim() : 'linear';
		var easing:Float->Float = cast getErectEase(easeName);
		var duration:Float = Conductor.stepCrochet * steps / 1000 / Math.max(0.001, playbackRate);
		erectCameraZoomTween = FlxTween.tween(this, {defaultCamZoom: targetZoom}, duration, {ease: easing, onComplete: function(_) { erectCameraZoomTween = null; }});
	}

	private function setErectCameraBop(value1:String, value2:String):Void
	{
		var rate:Float = (value1 == null || value1.trim().length == 0) ? 4 : Std.parseFloat(value1.trim());
		var intensity:Float = (value2 == null || value2.trim().length == 0) ? 1 : Std.parseFloat(value2.trim());
		if (Math.isNaN(rate)) rate = 4;
		if (Math.isNaN(intensity)) intensity = 1;
		erectCameraBopRate = Std.int(Math.max(0, Math.round(rate)));
		erectCameraBopIntensity = intensity;
		erectCameraBopEnabled = true;
		camZoomingMult = 0;
		camZooming = true;
	}
	#end

	public function moveCameraSection(?sec:Null<Int>):Void {
		if(sec == null) sec = curSection;
		if(sec < 0) sec = 0;

		if(SONG.notes[sec] == null) return;

		if (gf != null && SONG.notes[sec].gfSection)
		{
			moveCameraToGirlfriend();
			callOnScripts('onMoveCamera', ['gf']);
			return;
		}

		var isDad:Bool = (SONG.notes[sec].mustHitSection != true);
		moveCamera(isDad);
		if (isDad)
			callOnScripts('onMoveCamera', ['dad']);
		else
			callOnScripts('onMoveCamera', ['boyfriend']);
	}
	
	public function moveCameraToGirlfriend()
	{
		camFollow.setPosition(gf.getMidpoint().x, gf.getMidpoint().y);
		camFollow.x += gf.cameraPosition[0] + girlfriendCameraOffset[0];
		camFollow.y += gf.cameraPosition[1] + girlfriendCameraOffset[1];
		tweenCamIn();
	}

	var cameraTwn:FlxTween;
	public function moveCamera(isDad:Bool)
	{
		if(isDad)
		{
			if(dad == null) return;
			camFollow.setPosition(dad.getMidpoint().x + 150, dad.getMidpoint().y - 100);
			camFollow.x += dad.cameraPosition[0] + opponentCameraOffset[0];
			camFollow.y += dad.cameraPosition[1] + opponentCameraOffset[1];
			tweenCamIn();
		}
		else
		{
			if(boyfriend == null) return;
			camFollow.setPosition(boyfriend.getMidpoint().x - 100, boyfriend.getMidpoint().y - 100);
			camFollow.x -= boyfriend.cameraPosition[0] - boyfriendCameraOffset[0];
			camFollow.y += boyfriend.cameraPosition[1] + boyfriendCameraOffset[1];

			if (songName == 'tutorial' && cameraTwn == null && FlxG.camera.zoom != 1)
			{
				cameraTwn = FlxTween.tween(FlxG.camera, {zoom: 1}, (Conductor.stepCrochet * 4 / 1000), {ease: FlxEase.elasticInOut, onComplete:
					function (twn:FlxTween)
					{
						cameraTwn = null;
					}
				});
			}
		}
	}

	public function tweenCamIn() {
		if (songName == 'tutorial' && cameraTwn == null && FlxG.camera.zoom != 1.3) {
			cameraTwn = FlxTween.tween(FlxG.camera, {zoom: 1.3}, (Conductor.stepCrochet * 4 / 1000), {ease: FlxEase.elasticInOut, onComplete:
				function (twn:FlxTween) {
					cameraTwn = null;
				}
			});
		}
	}

	public function finishSong(?ignoreNoteOffset:Bool = false):Void
	{
		updateTime = false;
		FlxG.sound.music.volume = 0;

		vocals.volume = 0;
		vocals.pause();
		opponentVocals.volume = 0;
		opponentVocals.pause();

		if(ClientPrefs.data.noteOffset <= 0 || ignoreNoteOffset) {
			endCallback();
		} else {
			finishTimer = new FlxTimer().start(ClientPrefs.data.noteOffset / 1000, function(tmr:FlxTimer) {
				endCallback();
			});
		}
	}


	public var transitioning = false;
	public function endSong():Void
	{
		#if cpp
		if (ClientPrefs.data.disablePlayStateGC) cpp.vm.Gc.enable(true);
		#end
		//Should kill you if you tried to cheat
		if(!startingSong)
		{
			notes.forEachAlive(function(daNote:Note)
			{
				if(daNote.strumTime < songLength - Conductor.safeZoneOffset)
					health -= 0.05 * healthLoss;
			});
			for (daNote in unspawnNotes)
			{
				if(daNote != null && daNote.strumTime < songLength - Conductor.safeZoneOffset)
					health -= 0.05 * healthLoss;
			}

			if(doDeathCheck()) {
				return;
			}
		}

		timeBar.visible = false;
		timeTxt.visible = false;
		canPause = false;
		endingSong = true;
		camZooming = false;
		inCutscene = false;
		updateTime = false;

		deathCounter = 0;
		seenCutscene = false;

		#if ACHIEVEMENTS_ALLOWED
		// 回放不该解锁任何成就（周回放会连触发 3-7 次）
		if (!loadRep && !inReplay)
		{
			var weekNoMiss:String = WeekData.getWeekFileName() + '_nomiss';
			checkForAchievement([weekNoMiss, 'ur_bad', 'ur_good', 'hype', 'two_keys', 'toastie' #if BASE_GAME_FILES, 'debugger' #end]);
		}
		#end

		var ret:Dynamic = callOnScripts('onEndSong', null, true);
		if(ret != LuaUtils.Function_Stop && !transitioning)
		{
			#if !switch
			var percent:Float = ratingPercent;
			if(Math.isNaN(percent)) percent = 0;

			// 只在非回放模式下保存分数
			if (!loadRep && !inReplay)
			{
				var mode:String = isPlayerMode() ? null : Std.string(opponentMode);

				// saveScore 前抓旧档最佳 accuracy（跨难度，与 FreeplayCard 口径一致），供升档判定
				var oldBest:Float = 0;
				if (!isStoryMode && !practiceMode && !cpuControlled)
				{
					var songKey:String = Song.loadedSongName.toLowerCase().replace(" ", "-");
					for (d in 0...Difficulty.list.length)
					{
						var r:Float = Highscore.getRating(songKey, d, Mods.currentModDirectory, mode);
						if (r > oldBest) oldBest = r;
					}
				}

				Highscore.saveScore(Song.loadedSongName, songScore, storyDifficulty, percent, Mods.currentModDirectory, mode, ratingFC);

				// accuracy 更高但 score 没破纪录时 saveScore 不会写 rating，这里补齐，
				// 否则应用动画播完徽章会被存档旧值顶回去
				if (percent > Highscore.getRating(Song.loadedSongName, storyDifficulty, Mods.currentModDirectory, mode))
				{
					Highscore.setRating(Highscore.formatSong(Song.loadedSongName, storyDifficulty, Mods.currentModDirectory, mode), percent);
					// FC 跟着这次刷新 accuracy 纪录的游玩一起落盘（空串由 setRatingFC 自行拦截）
					Highscore.setRatingFC(Highscore.formatSong(Song.loadedSongName, storyDifficulty, Mods.currentModDirectory, mode), ratingFC);
				}

				// 升档才回 Freeplay 播评级应用动画（checkPendingRankAnim 内部判断 newRank > oldRank）
				// oldFreeplay 回的是旧界面，挂起会残留到下次进新 Freeplay 时误触发，直接跳过
				if (!isStoryMode && !practiceMode && !cpuControlled && !ClientPrefs.data.oldFreeplay)
					FreeplayState.checkPendingRankAnim(Song.loadedSongName, oldBest * 100, percent * 100, Mods.currentModDirectory, mode);
			}
			#end
			
			playbackRate = 1;

			#if sys
			if (chartingMode)
			{
				openChartEditor();
				return; 
			}
			#end

			// ========== 保存回放数据（普通游戏模式） ==========
			if (!loadRep && !inReplay && !practiceMode && !cpuControlled && ClientPrefs.data.saveReplays)
			{
				try
				{
						frameRep.finishRecording(this);
						frameRep.SaveReplay();
						trace('Frame replay saved successfully with ' + frameRep.replay.frameData.length + ' frames');
				}
				catch (e:Dynamic)
				{
					trace('Error saving replay: ' + e);
				}
			}
			
			// ========== 记录本曲统计与周目累计 ==========
			// 放在这里而不是结算页里：周目中途不弹结算页，统计也不能漏
			if (!loadRep && !inReplay && !statsRecorded)
			{
				statsRecorded = true;
				recordSongStats();
				accumulateCampaignStats();
				// 周目逐曲图表快照（结算页左右切换用）；回放被上面的 guard 挡住，不会混进来
				if (isStoryMode) snapshotCampaignChart();
			}

			// ========== 根据模式显示结算界面 ==========
			// 周目只在最后一首歌结束时结算，中途直接进下一首；周回放全程不弹结算
			var showResults:Bool = ClientPrefs.data.scoreScreen && (!isStoryMode || storyPlaylist.length <= 1)
				&& !WeekReplay.isActive();
			if (showResults)
			{	
				if (ClientPrefs.data.blurEffects)
				{
				camGame.filters = [null];
				camHUD.filters = [null];
				camGame.filters = [new BlurFilter(8, 8, BitmapFilterQuality.HIGH)];
				camHUD.filters = [new BlurFilter(8, 8, BitmapFilterQuality.HIGH)];
				}

				if (vocals != null) vocals.stop();
				if (opponentVocals != null) opponentVocals.stop();
				if (FlxG.sound.music != null) FlxG.sound.music.stop();
				
				paused = true;
				canPause = false;
				inResults = true;
				transitioning = true;
				
				// 判断当前模式并打开对应的结果界面
				if (loadRep || inReplay)
				{
					// 回放模式：使用 REPLAY_END 模式
					trace('Opening replay end results screen');
					
					// 如果有存储的回放文件名，传递它
					if (replayFileName != null && replayFileName.length > 0)
					{
						openSubState(new ResultsScreen(REPLAY_END, replayFileName));
					}
					else
					{
						openSubState(new ResultsScreen(REPLAY_END));
					}
				}
				else
				{
					// 普通游戏模式：使用 NORMAL 模式
					trace('Opening normal results screen');
					openSubState(new ResultsScreen(NORMAL));
				}
			}
			else
			{
				proceedToNextState();
			}
		}
	}

	/**
	 * 把本曲统计记进全局存档（每首歌一次，与是否弹结算页无关）
	 */
	function recordSongStats():Void
	{
		if (ratingsData == null || ratingsData.length < 5) return;

		var marvelous:Int = ratingsData[0].hits;
		var sicks:Int = ratingsData[1].hits;
		var goods:Int = ratingsData[2].hits;
		var bads:Int = ratingsData[3].hits;
		var shits:Int = ratingsData[4].hits;
		var accuracy:Float = ratingPercent * 100;
		var diffIndex:Int = getDifficultyStatIndex(Difficulty.getString());

		ClientPrefs.data.totalScore += songScore;
		ClientPrefs.data.totalPlays++;
		ClientPrefs.data.totalSongsCleared++;

		ClientPrefs.data.totalMarvelous += marvelous;
		ClientPrefs.data.totalSicks += sicks;
		ClientPrefs.data.totalGoods += goods;
		ClientPrefs.data.totalBads += bads;
		ClientPrefs.data.totalShits += shits;
		ClientPrefs.data.totalMisses += songMisses;

		if (songScore > ClientPrefs.data.highestScore) ClientPrefs.data.highestScore = songScore;
		if (highestCombo > ClientPrefs.data.highestCombo) ClientPrefs.data.highestCombo = highestCombo;
		if (accuracy > ClientPrefs.data.bestAccuracy) ClientPrefs.data.bestAccuracy = accuracy;

		if (songMisses == 0 && shits == 0 && bads == 0) ClientPrefs.data.perfectClears++;
		if (songMisses == 0) ClientPrefs.data.fullComboCount++;

		if (diffIndex >= 0 && diffIndex < ClientPrefs.data.songsByDifficulty.length)
			ClientPrefs.data.songsByDifficulty[diffIndex]++;

		ClientPrefs.saveSettings();
	}

	/**
	 * 把本曲统计累加进周目累计，供周目结算显示
	 */
	function accumulateCampaignStats():Void
	{
		if (!isStoryMode || ratingsData == null || ratingsData.length < 5) return;

		campaignScore += songScore;
		campaignMisses += songMisses;
		campaignMarvelous += ratingsData[0].hits;
		campaignSicks += ratingsData[1].hits;
		campaignGoods += ratingsData[2].hits;
		campaignBads += ratingsData[3].hits;
		campaignShits += ratingsData[4].hits;
		// 周准确率直接用本曲的累计值，口径与结算页 ratingPercent 完全一致
		campaignNotesHit += totalNotesHit;
		campaignPlayed += totalPlayed;
	}

	/**
	 * 周目每首歌结束时抓一份判定历史，供结算页左右切换各曲打击图表。
	 * 结构对齐 HitGraph.history：[hitDiff, rating, strumTime]。
	 * 必须在 endSong 统计块里调 —— 此时 finishRecording() 已跑完，frameData 是全的。
	 */
	function snapshotCampaignChart():Void
	{
		var judgments:Array<Dynamic> = [];
		if (frameRep != null && frameRep.replay != null && frameRep.replay.frameData != null)
		{
			for (frame in frameRep.replay.frameData)
			{
				if (frame.noteJudgments == null) continue;
				for (judgment in frame.noteJudgments)
					judgments.push([judgment.hitDiff, judgment.rating, judgment.strumTime]);
			}
		}
		var songName:String = Song.loadedSongName;
		if (songName == null || songName.length == 0) songName = SONG.song;
		campaignCharts.push({song: songName, judgments: judgments});
	}

	/** 开始新周目时清空全部周目累加器（含身份快照）。 */
	public static function resetCampaignStats():Void
	{
		campaignScore = 0;
		campaignMisses = 0;
		campaignMarvelous = 0;
		campaignSicks = 0;
		campaignGoods = 0;
		campaignBads = 0;
		campaignShits = 0;
		campaignNotesHit = 0;
		campaignPlayed = 0;
		campaignWeekFile = null;
		campaignModFolder = null;
		campaignVariant = null;
		campaignSongCount = 0;
		campaignCharts = [];
	}

	/**
	 * 整周 FC 判定。
	 *
	 * 单曲口径：miss == 0 才算 FC，miss >= 10 记 Clear。
	 * 周目按物量放大：miss 阈值 = 歌曲数 × 10（单歌 Clear 的 10 个 miss）。
	 */
	public static function computeWeekRatingFC(misses:Int, bads:Int, shits:Int, goods:Int, songCount:Int):String
	{
		if (songCount <= 0) return 'Clear';
		if (misses >= songCount * 10) return 'Clear';
		if (misses > 0) return 'SDCB';
		if (bads > 0 || shits > 0) return 'FC';
		if (goods > 0) return 'GFC';
		return 'SFC';
	}

	/**
	 * 难度归一到 songsByDifficulty 的下标 [Easy, Normal, Hard]
	 */
	function getDifficultyStatIndex(difficulty:String):Int
	{
		var diffLower:String = difficulty != null ? difficulty.toLowerCase() : '';
		if (diffLower.indexOf('easy') >= 0) return 0;
		if (diffLower.indexOf('normal') >= 0) return 1;
		if (diffLower.indexOf('hard') >= 0) return 2;
		return 1;
	}

	// 辅助函数：查找最近的回放文件
	#if sys
	function findReplayFile():String
	{
		try
		{
			var replayDir = "assets/replays/";
			if (FileSystem.exists(replayDir))
			{
				var files = FileSystem.readDirectory(replayDir);
				files.sort(function(a:String, b:String):Int {
					try {
						var aPath = replayDir + a;
						var bPath = replayDir + b;
						var aStat = FileSystem.stat(aPath);
						var bStat = FileSystem.stat(bPath);
						return Std.int(bStat.mtime.getTime() - aStat.mtime.getTime());
					} catch(e:Dynamic) {
						return 0;
					}
				});
				
				// 找到第一个新版或旧版回放文件
				for (file in files) {
					if (file.endsWith(".replay") || file.endsWith(".kadeReplay")) {
						trace('Found latest replay: $file');
						return file;
					}
				}
			}
		}
		catch(e:Dynamic)
		{
			trace('Error finding replay file: $e');
		}
		return null;
	}
	#end

	public function proceedToNextState():Void
	{
		// 确保游戏音乐已经停止
		if (vocals != null) vocals.stop();
		if (opponentVocals != null) opponentVocals.stop();
		if (FlxG.sound.music != null) FlxG.sound.music.stop();

		// 周回放接管：必须在下面的"清理回放变量"之前，也必须在 story 分支之前。
		// transitioning 必写 —— 舞台脚本会二次调 endSong()，不设会连跳两首。
		if (WeekReplay.isActive())
		{
			transitioning = true;
			WeekReplay.advance();
			return;
		}
		
		// 清理回放相关变量
		if (loadRep || inReplay)
		{
			loadRep = false;
			inReplay = false;
			frameRep = null;
			replayFileName = null;
			if (frameReplayTxt != null)
			{
				frameReplayTxt.visible = false;
			}
		}
		
		if (isStoryMode)
		{
			storyPlaylist.remove(storyPlaylist[0]);

			if (storyPlaylist.length <= 0)
			{
				Mods.loadTopMod();
				FlxG.sound.playMusic(Paths.music('freakyMenu'));
				#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end

				canResync = false;
				MusicBeatState.switchState(new StoryMenuState());

				if(!ClientPrefs.getGameplaySetting('practice') && !ClientPrefs.getGameplaySetting('botplay')) {
					var weekFile:String = (campaignWeekFile != null && campaignWeekFile.length > 0)
						? campaignWeekFile : WeekData.getWeekFileName();

					StoryMenuState.weekCompleted.set(weekFile, true);

					var diffName:String = (storyDifficulty >= 0 && storyDifficulty < Difficulty.list.length)
						? Difficulty.list[storyDifficulty] : Difficulty.getDefault();
					var weekAcc:Float = (campaignPlayed > 0) ? (campaignNotesHit / campaignPlayed) : 0;
					if (Math.isNaN(weekAcc)) weekAcc = 0;
					var weekFC:String = computeWeekRatingFC(campaignMisses, campaignBads, campaignShits, campaignGoods, campaignSongCount);

					Highscore.saveWeekResult(weekFile, campaignScore, diffName, campaignModFolder, campaignVariant, weekAcc, weekFC);

					FlxG.save.data.weekCompleted = StoryMenuState.weekCompleted;
					FlxG.save.flush();
				}
				changedDifficulty = false;
			}
			else
			{
				var difficulty:String = Difficulty.getFilePath();

				trace('LOADING NEXT SONG');
				trace(Paths.formatToSongPath(PlayState.storyPlaylist[0]) + difficulty);

				FlxTransitionableState.skipNextTransIn = true;
				FlxTransitionableState.skipNextTransOut = true;
				prevCamFollow = camFollow;

				WeekData.applyContentRoot(WeekData.getCurrentWeek());
				Song.loadFromJson(PlayState.storyPlaylist[0] + difficulty, PlayState.storyPlaylist[0]);
				FlxG.sound.music.stop();

				canResync = false;
				LoadingState.prepareToSong();
				LoadingState.loadAndSwitchState(new PlayState(), false, false);
			}
		}
		else
		{
			trace('WENT BACK TO FREEPLAY??');
				
			Mods.loadTopMod();
			#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end

			canResync = false;
			if(!ClientPrefs.data.oldFreeplay)
			{
				MusicBeatState.switchState(new FreeplayState());
			}
			else
			{
				MusicBeatState.switchState(new OldFreeplayState());
			}
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
			
			changedDifficulty = false;
		}
		transitioning = true;
	}
		
	public function KillNotes() {
		while(notes.length > 0) {
			var daNote:Note = notes.members[0];
			daNote.active = false;
			daNote.visible = false;
			invalidateNote(daNote);
		}
		unspawnNotes = [];
		eventNotes = [];
	}

	public var totalPlayed:Int = 0;
	public var totalNotesHit:Float = 0.0;

	public var showCombo:Bool = ClientPrefs.data.showCombo;
	public var showComboNum:Bool = true;
	public var showRating:Bool = true;

	public var videoGroup:FlxSpriteGroup;
	// Stores Ratings and Combo Sprites in a group
	public var comboGroup:FlxSpriteGroup;
	// Stores HUD Objects in a Group
	public var uiGroup:FlxSpriteGroup;
	// Stores Note Objects in a Group
	public var noteGroup:FlxTypedGroup<FlxBasic>;
	private function cachePopUpScore() 
	{
		var uiFolder:String = getUIFolderInfo().folder;
		
		// 只有在combo stacking模式下才预热对象池
		if (ClientPrefs.data.comboStacking && !poolsWarmed)
			precreatePoolObjects();
		
		// 缓存评级图片
		for (rating in ratingsData)
		{
			Paths.image(uiFolder + rating.image + uiPostfix);
			
			// 如果是Forever皮肤，预缓存特殊版本
			if (ClientPrefs.data.customUI != null && ClientPrefs.data.customUI.toLowerCase().contains("forever"))
			{
				Paths.image(uiFolder + rating.image + "-e" + uiPostfix);
				Paths.image(uiFolder + rating.image + "-l" + uiPostfix);
				Paths.image(uiFolder + "marvelous" + uiPostfix);
				Paths.image(uiFolder + "goldennum0" + uiPostfix);
			}
		}
		
		var el:String = 'ratings/';
		if (isPixelStage) el = el + "pixelUI/";
		// 缓存early和late图片
		Paths.image(el + 'early' + uiPostfix);
		Paths.image(el + 'late' + uiPostfix);
		
		// 缓存数字图片
		for (i in 0...10)
		{
			Paths.image(uiFolder + 'num' + i + uiPostfix);
			if (ClientPrefs.data.customUI != null && ClientPrefs.data.customUI.toLowerCase().contains("forever"))
			{
				Paths.image(uiFolder + 'goldennum' + i + uiPostfix);
			}
		}
		
		// 缓存combo图片
		if (Paths.fileExists('images/' + uiFolder + 'combo' + uiPostfix + '.png', IMAGE))
		{
			Paths.image(uiFolder + 'combo' + uiPostfix);
		}
	}

	/**
	 * 判定弹窗是否使用自定义位置（BF / GF / Stage）。
	 * 默认 'UI' 走 PE104 原始逻辑：comboGroup 保持 create 里设的 camHUD，位置用 screenCenter()。
	 */
	private function hasCustomJudgementPopupPos():Bool
	{
		var mode:String = ClientPrefs.data.judgementPopupPos;
		return mode == 'BF' || mode == 'GF' || mode == 'Stage';
	}

	/**
	 * 同步判定弹窗组（comboGroup）的相机与绘制层级，只在 create 里调用一次。
	 * 默认 'UI' 不强制改镜头组（沿用 create 里设的 camHUD）；
	 * BF / GF / Stage 才把整组切到 camGame 并提到 state 成员末尾：
	 * comboGroup 是在角色之前 add 的，不挪会被 BF / GF 以及舞台 createPost() 加的前景道具盖住。
	 */
	private function syncJudgementPopupLayer():Void
	{
		if (comboGroup == null || camHUD == null || camGame == null) return;
		if (!hasCustomJudgementPopupPos()) return;

		var cams:Array<FlxCamera> = comboGroup.cameras;
		// 目标相机变了才重设：FlxSpriteGroup.set_cameras 会逐个子元素传播（池里已 kill 的也一并同步）
		if (cams == null || cams.length != 1 || cams[0] != camGame) comboGroup.cameras = [camGame];

		if (members != null)
		{
			var idx:Int = members.indexOf(comboGroup);
			if (idx >= 0 && idx != members.length - 1)
			{
				// remove(x, true) + insert(length) 才是「挪到末尾」；直接 add 会被塞回原来的 null 空槽
				remove(comboGroup, true);
				insert(members.length, comboGroup);
			}
		}
	}

	/**
	 * Y 轴判定：按 note 精灵当前 y 与所属 StrumNote 判定线的偏差，反推「strumTime - songPosition」毫秒差（歌曲时间轴口径）。
	 * 与 Note.followStrumNote() 的摆位公式互逆：
	 *   y = strumY + offsetY + correctionOffset + sin(strumDirection) * distance
	 *   distance = 0.45 * (songPosition - strumTime) * (songSpeed / playbackRate) * multSpeed * (downScroll ? 1 : -1)
	 * 拿不到 strum / 不跟随判定线（copyY = false）/ 几何退化时返回 null，调用方退回 Vanilla。
	 */
	private function getYAxisNoteDiff(note:Note):Null<Float>
	{
		if (note == null || note.isSustainNote) return null;
		var strumGroup:FlxTypedGroup<StrumNote> = getStrumGroup(note);
		if (strumGroup == null || note.noteData < 0 || note.noteData >= strumGroup.members.length) return null;
		var strum:StrumNote = strumGroup.members[note.noteData];
		if (strum == null || !note.copyY) return null;

		var sinDir:Float = Math.sin(strum.direction * Math.PI / 180);
		if (Math.abs(sinDir) < 0.0001) return null;

		var baseY:Float = strum.y + note.offsetY + note.correctionOffset;
		var dist:Float = (note.y - baseY) / sinDir;
		var dirFactor:Float = strum.downScroll ? 1 : -1;
		var pixelsPerSongMs:Float = 0.45 * (songSpeed / playbackRate) * note.multSpeed * dirFactor;
		if (Math.abs(pixelsPerSongMs) < 0.0001) return null;

		// dist = pixelsPerSongMs * (songPosition - strumTime) → strumTime - songPosition = -dist / pixelsPerSongMs
		return -dist / pixelsPerSongMs;
	}

	/**
	 * 判定弹窗精灵的初始定位：默认 UI 用 PE104 的 screenCenter()；
	 * 自定义位置（BF / GF / Stage）只把纵向基准换成场景基准 popupBase.y，横向随后由 placement 覆盖。
	 */
	private function centerJudgementPopupSprite(spr:FlxSprite, popupBase:{x:Float, y:Float}):Void
	{
		if (popupBase == null) spr.screenCenter();
		else spr.y = popupBase.y - spr.height * 0.5;
	}

	/**
	 * 自定义判定弹窗位置（BF / GF / Stage）的定位基准：
	 *   'BF'/'GF' : x / y = 角色世界中点（弹窗钉在场景里，随镜头滚动）
	 *   'Stage'   : 按 PE 0.4.2 的取法 —— FlxG.width * 0.55 + 屏幕中线（世界坐标）
	 * 角色缺失（自定义谱面把 BF / GF 关掉）时退回 'Stage' 的基准，避免弹窗跑到 (0, 0)。
	 */
	private function getJudgementPopupBase():{x:Float, y:Float}
	{
		var mode:String = ClientPrefs.data.judgementPopupPos;

		if (mode == 'BF' && boyfriend != null)
		{
			var mid:FlxPoint = boyfriend.getMidpoint();
			return {x: mid.x - 200, y: mid.y - 200};
		}
		if (mode == 'GF' && gf != null)
		{
			var gfMid:FlxPoint = gf.getMidpoint();
			return {x: gfMid.x - 200, y: gfMid.y - 200};
		}
		return {x: FlxG.width * 0.55, y: FlxG.height * 0.5};
	}

    private function popUpScore(note:Note = null, rawNoteDiff:Null<Float> = null, ?side:String):Void 
	{
        if (combo >= highestCombo) highestCombo = combo;
		var effectiveNoteDiff:Float = 0;
		if (!cpuControlled)
		{
			effectiveNoteDiff = (rawNoteDiff != null) ? rawNoteDiff : note.strumTime - Conductor.songPosition + ClientPrefs.data.ratingOffset;
		}
		var recordedJudgment:backend.Replay.NoteJudgment = null;
		if (inReplay && frameRep != null && frameRep.hasJudgments)
			recordedJudgment = frameRep.getRecordedJudgment(note.strumTime, note.noteData);

		if (recordedJudgment != null)
		{
			// Use the original player's actual hit timing from recording
			effectiveNoteDiff = recordedJudgment.hitDiff * playbackRate;
		}
		else
		{
			effectiveNoteDiff = cpuControlled ? 0 : note.strumTime - Conductor.songPosition + ClientPrefs.data.ratingOffset;
		}
		// strumTime / songPosition 都在歌曲时间轴上，倍速下要除以 playbackRate 才是玩家的真实偏差。
		// 判定窗口（45ms 等）按真实时间定义，所以判定 / 显示 / 误差条 / 录制必须共用这个口径，
		// 否则高倍速下 ms 文本显示的是 真实值 × playbackRate（60+ 仍判 sick）。
		var realNoteDiff:Float = effectiveNoteDiff / playbackRate;
		var isSus:Bool = note.isSustainNote;
		// 判定方式（judgementMode）：Vanilla 就是上面的原版口径，不动它；
		// YAxis 用 note 精灵与判定线的 y 轴偏差折算回毫秒；Hybrid 两套都算，评级档位不一致时以 Vanilla 为准。
		var judgeMode:String = ClientPrefs.data.judgementMode;
		if (!cpuControlled && recordedJudgment == null && judgeMode != 'Vanilla' && !note.isSustainNote)
		{
			var yNoteDiff:Null<Float> = getYAxisNoteDiff(note);
			if (yNoteDiff != null)
			{
				var yRealNoteDiff:Float = (yNoteDiff + ClientPrefs.data.ratingOffset) / playbackRate;
				if (judgeMode == 'YAxis')
				{
					realNoteDiff = yRealNoteDiff;
				}
				else if (judgeMode == 'Hybrid')
				{
					var vanillaRating:Rating = Conductor.judgeNote(ratingsData, Math.abs(realNoteDiff));
					var yRating:Rating = Conductor.judgeNote(ratingsData, Math.abs(yRealNoteDiff));
					if (vanillaRating == yRating || (vanillaRating != null && yRating != null && vanillaRating.name == yRating.name))
						realNoteDiff = yRealNoteDiff;
				}
			}
		}
		if (ClientPrefs.data.hitErrorBarVisible) 
		{
			var targetHitErrorBar:HitErrorBar = getSideHitErrorBar(note);
			if (targetHitErrorBar != null && (!isSus)) targetHitErrorBar.registerHit(-realNoteDiff);
		}
		var noteDiff = Math.abs(realNoteDiff);
        vocals.volume = 1;
		if(!isPlayerMode() && opponentVocals != null)
			opponentVocals.volume = 1;
		if (isSplitCoopMode() && side == null)
			side = getSideFromNote(note);
		if (side == null) side = "player";
		var displayCombo:Int = if (isSplitCoopMode()) getSideCombo(side) else combo;
        
        // 清理旧的显示（非combo stacking模式保持原有逻辑）
        var shouldCleanupManually:Bool = false;
        
        for (spr in comboGroup)
        {
            if(spr == null) continue;
            if (Std.isOfType(spr, FlxText))
            {
                comboGroup.remove(spr);
                spr.destroy();
                break;
            }
        }
        
        if (!ClientPrefs.data.comboStacking && comboGroup.members.length > 0)
        {
            shouldCleanupManually = true;
            for (spr in comboGroup)
            {
                if(spr == null) continue;
                comboGroup.remove(spr);
                spr.destroy();
            }
        }
        
		// 判定评级
		// 判定弹窗位置：默认 'UI' 沿用 PE104 的 placement + screenCenter()；
		// BF / GF / Stage 用场景基准（相机已在 create 里设好）
		var customPopupPos:Bool = hasCustomJudgementPopupPos();
		var popupBase = customPopupPos ? getJudgementPopupBase() : null;
		var placement:Float = (side == "player" && isSplitCoopMode()) ? FlxG.width * 0.8 : FlxG.width * 0.35;
		if (popupBase != null) placement = popupBase.x;
		var daRating:Rating = Conductor.judgeNote(ratingsData, noteDiff);
		if (!note.ratingDisabled)
		{
			var sideRatings:Array<Rating> = getSideRatingsData(side);
			var sideRatingIndex:Int = getRatingIndexByName(daRating.name, sideRatings);
			if (sideRatingIndex >= 0) sideRatings[sideRatingIndex].hits++;
		}
		
        totalNotesHit += daRating.ratingMod;
        note.ratingMod = daRating.ratingMod;
        if(!note.ratingDisabled) daRating.hits++;
        note.rating = daRating.name;
        
		if(frameRep != null) frameRep.recordJudgment(note.strumTime, note.noteData, realNoteDiff, daRating.name, note.isSustainNote);
		
        if(daRating.noteSplash && !note.noteSplashData.disabled)
            spawnNoteSplashOnNote(note);
        
        if(!cpuControlled) 
        {
            songScore += daRating.score;
            if(!note.ratingDisabled)
            {
                songHits++;
                totalPlayed++;
                // Chart Helper 的 NPS：记一次命中时间戳（同 Kade / NovaFlare 的 notesHitArray）
                if(chartHelperObj != null) chartHelperObj.registerHit();
                RecalculateRating(false);
            }
        }
        
        // 判定弹窗组限流：计分已在上面完成，此处只影响视觉，超限则先挤掉最旧的一组
        enforceJudgementPopupLimit();
        
        // 获取UI信息
        var uiInfo = getUIFolderInfo();
        var uiFolder:String = uiInfo.folder;
        var antialias:Bool = uiInfo.antialias;
        
        // 处理Forever套系逻辑
        var foreverLogic = processForeverUILogic(daRating, noteDiff, realNoteDiff);
        var ratingImageToUse:String = foreverLogic.imageName;
        var useGoldenNumbers:Bool = foreverLogic.useGoldenNumbers;
        
        // ========== 创建或复用评级精灵 ==========
        var rating:FlxSprite;
        
        // 只有combo stacking模式才使用对象池（comboGroup 自带的 recycle）
        if (ClientPrefs.data.comboStacking) {
            rating = comboGroup.recycle(FlxSprite, makePooledSprite);
            rating.cameras = comboGroup.cameras; // recycle 不走 preAdd，需手动同步相机
            movePooledToFront(comboGroup.members, rating); // 复用对象保留下标会压住更早的判定
            resetPooledSprite(rating);
        } else {
            rating = new FlxSprite();
        }
        
        var ratingPath:String = uiFolder + ratingImageToUse + uiPostfix;
        
        // 图片回退逻辑
        if (!Paths.fileExists('images/' + ratingPath + '.png', IMAGE) && uiFolder != "")
        {
            if (ratingImageToUse.contains("-e") || ratingImageToUse.contains("-l"))
            {
                ratingPath = uiFolder + daRating.image + uiPostfix;
                if (!Paths.fileExists('images/' + ratingPath + '.png', IMAGE))
                {
                    var fallback:String = (stageUI != "normal") ? uiPrefix + "UI/" : "";
                    ratingPath = fallback + daRating.image + uiPostfix;
                }
            }
            else
            {
                var fallback:String = (stageUI != "normal") ? uiPrefix + "UI/" : "";
                ratingPath = fallback + daRating.image + uiPostfix;
            }
        }
        
        rating.loadGraphic(Paths.image(ratingPath));
        centerJudgementPopupSprite(rating, popupBase);
        rating.x = placement - 40 + ClientPrefs.data.comboOffset[0];
		rating.y -= 60 + ClientPrefs.data.comboOffset[1];
        if (ClientPrefs.data.comboStacking) {
			rating.acceleration.y = 550 * playbackRate * playbackRate;
			applyStageVelocity(rating);}
        rating.visible = (!ClientPrefs.data.hideHud && showRating);
        rating.antialiasing = antialias;

		var earlyLateSpr:FlxSprite = null;
		if (!ClientPrefs.data.hideHud && daRating.name != "marvelous" && daRating.name != "sick" && ClientPrefs.data.customUI.toLowerCase().contains("forever") && ClientPrefs.data.showEarlyLate)
		{
			// 判断是early还是late
			var isLate:Bool = realNoteDiff > 0;
			var earlyLateType:String = isLate ? "early" : "late";
			var earlyLatePath:String = "ratings/" + earlyLateType + uiPostfix;
			
			if (isPixelStage) earlyLatePath = "ratings/" + uiPrefix + "UI/" + earlyLateType + uiPostfix;
			else earlyLatePath = "ratings/" + earlyLateType + uiPostfix;

			// 图片回退逻辑
			if (!Paths.fileExists('images/' + earlyLatePath + '.png', IMAGE) && uiFolder != "")
			{
				var fallback:String = (stageUI != "normal") ? uiPrefix + "UI/" : "";
				if (isPixelStage) earlyLatePath = fallback + "ratings/" + earlyLateType + uiPostfix;
				else earlyLatePath = fallback + earlyLateType + uiPostfix;
			}
			
			// 从对象池获取或创建新精灵
			if (ClientPrefs.data.comboStacking) {
				earlyLateSpr = comboGroup.recycle(FlxSprite, makePooledSprite);
				earlyLateSpr.cameras = comboGroup.cameras; // recycle 不走 preAdd，需手动同步相机
				movePooledToFront(comboGroup.members, earlyLateSpr); // 复用对象保留下标会压住更早的判定
				resetPooledSprite(earlyLateSpr);
			} else {
				earlyLateSpr = new FlxSprite();
			}
			
			earlyLateSpr.loadGraphic(Paths.image(earlyLatePath));
			centerJudgementPopupSprite(earlyLateSpr, popupBase);
			earlyLateSpr.visible = ClientPrefs.data.showEarlyLate;
			
			// 设置位置（在评级旁边）
			earlyLateSpr.x = placement + ClientPrefs.data.comboOffset[0] + 175;
			earlyLateSpr.y -= 10 + ClientPrefs.data.comboOffset[1];
			
			if (ClientPrefs.data.comboStacking) {
				earlyLateSpr.acceleration.y = 550 * playbackRate * playbackRate;
				applyStageVelocity(earlyLateSpr);
			}
			
			earlyLateSpr.visible = (!ClientPrefs.data.hideHud && showRating);
			earlyLateSpr.antialiasing = antialias;
			
			// 调整大小
			if (!PlayState.isPixelStage)
			{
				earlyLateSpr.setGraphicSize(Std.int(earlyLateSpr.width * 0.7));
			}
			else
			{
				earlyLateSpr.setGraphicSize(Std.int(earlyLateSpr.width * daPixelZoom * 0.85));
			}
			earlyLateSpr.updateHitbox();
			
			comboGroup.insert(comboGroup.length, earlyLateSpr);
		}	
        
        // ========== 创建毫秒文本（不使用对象池） ==========
        var msText:FlxText = null;
        if (!ClientPrefs.data.hideHud && ClientPrefs.data.showMS && !ClientPrefs.data.msInErrorBar)
        {
            msText = new FlxText(0, 0, 0, "", 16);
            msText.antialiasing = ClientPrefs.data.antialiasing;
			msText.setFormat(GameFont.resolve('pixel-latin.ttf'), 16, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
            
			var msTiming:Float = Math.round(realNoteDiff * 100) / 100;
            msText.text = (msTiming >= 0 ? "+" : "") + msTiming + Language.getPhrase('ms', 'ms');
            
            if (ClientPrefs.data.customColor)
            {
                switch(daRating.name)
                {
                    case 'sick': msText.color = FlxColor.CYAN;
                    case 'good': msText.color = FlxColor.LIME;
                    case 'bad': msText.color = FlxColor.RED;
                    case 'shit': msText.color = FlxColor.RED;
                }
            }
            centerJudgementPopupSprite(msText, popupBase);
            msText.x = placement + ClientPrefs.data.comboOffset[0] + 175;
            msText.y -= ClientPrefs.data.comboOffset[1];
        }
        
        // ========== 创建或复用Combo精灵 ==========
        var comboSpr:FlxSprite;
        
        if (ClientPrefs.data.comboStacking && showCombo) {
            comboSpr = comboGroup.recycle(FlxSprite, makePooledSprite);
            comboSpr.cameras = comboGroup.cameras; // recycle 不走 preAdd，需手动同步相机
            movePooledToFront(comboGroup.members, comboSpr); // 复用对象保留下标会压住更早的判定
            resetPooledSprite(comboSpr);
        } else {
            comboSpr = new FlxSprite();
        }
        
        if (showCombo) {
            var comboPath:String = uiFolder + 'combo' + uiPostfix;
            if (!Paths.fileExists('images/' + comboPath + '.png', IMAGE))
            {
                var fallback:String = (stageUI != "normal") ? uiPrefix + "UI/" : "";
                comboPath = fallback + 'combo' + uiPostfix;
            }
            comboSpr.loadGraphic(Paths.image(comboPath));
            centerJudgementPopupSprite(comboSpr, popupBase);
            comboSpr.x = placement + ClientPrefs.data.comboOffset[0];
            comboSpr.y = comboSpr.y + 120 - ClientPrefs.data.comboOffset[1];
			if (ClientPrefs.data.comboStacking) {
            comboSpr.acceleration.y = FlxG.random.int(550, 600) * playbackRate * playbackRate;
            comboSpr.velocity.y -= FlxG.random.int(140, 160) * playbackRate;
            comboSpr.velocity.x += FlxG.random.int(1, 10) * playbackRate;
			}
            comboSpr.visible = (!ClientPrefs.data.hideHud && showCombo && displayCombo > 9);
            comboSpr.antialiasing = antialias;
        }
        
        comboGroup.insert(comboGroup.length,rating);
        if (msText != null && !ClientPrefs.data.msInErrorBar) comboGroup.insert(comboGroup.length,msText);
		if (showCombo) comboGroup.insert(comboGroup.length,comboSpr);

        // 调整大小
        if (!PlayState.isPixelStage)
        {
            rating.setGraphicSize(Std.int(rating.width * 0.7));
            if (showCombo) comboSpr.setGraphicSize(Std.int(comboSpr.width * 0.65));
        }
        else
        {
            rating.setGraphicSize(Std.int(rating.width * daPixelZoom * 0.85));
            if (showCombo) comboSpr.setGraphicSize(Std.int(comboSpr.width * daPixelZoom * 0.85));
        }
        if (showCombo) comboSpr.updateHitbox();
        rating.updateHitbox();
        
        // ========== 创建或复用数字精灵 ==========
        var separatedScore:String = Std.string(displayCombo).lpad('0', 3);
        var xThing:Float = 0;
        var createdNumbers:Array<FlxSprite> = [];
        
        for (i in 0...separatedScore.length)
        {
            var digit:Int = Std.parseInt(separatedScore.charAt(i));
            var numPath:String;
            
            // Forever套系金色数字逻辑
            if (useGoldenNumbers)
            {
                numPath = uiFolder + 'goldennum' + digit + uiPostfix;
                if (!Paths.fileExists('images/' + numPath + '.png', IMAGE))
                {
                    numPath = uiFolder + 'num' + digit + uiPostfix;
                }
            }
            else
            {
                numPath = uiFolder + 'num' + digit + uiPostfix;
            }
            
            // 数字图片回退
            if (!Paths.fileExists('images/' + numPath + '.png', IMAGE) && uiFolder != "")
            {
                var fallback:String = (stageUI != "normal") ? uiPrefix + "UI/" : "";
                numPath = fallback + 'num' + digit + uiPostfix;
            }
            
            // 从对象池获取或创建新数字精灵（只有combo stacking模式才使用对象池）
            var numScore:FlxSprite;
            
            if (ClientPrefs.data.comboStacking) {
                numScore = comboGroup.recycle(FlxSprite, makePooledSprite);
                numScore.cameras = comboGroup.cameras; // recycle 不走 preAdd，需手动同步相机
                movePooledToFront(comboGroup.members, numScore); // 复用对象保留下标会压住更早的判定
                resetPooledSprite(numScore);
            } else {
                numScore = new FlxSprite();
            }
            
            numScore.loadGraphic(Paths.image(numPath));
            centerJudgementPopupSprite(numScore, popupBase);
            // 以末位数字为锚点向右对齐：3 位及以下位置与原来完全一致，4~5 位向左扩展，
            // 不把 combo 字样的位置推走（否则会压到右侧的 ms 文本 / 靠近屏幕边缘）
            numScore.x = placement + 43 * i - 43 * (separatedScore.length - 1) - 4 + ClientPrefs.data.comboOffset[2];
			numScore.y = numScore.y + 80 - ClientPrefs.data.comboOffset[3]; 

			if (!PlayState.isPixelStage) numScore.setGraphicSize(Std.int(numScore.width * 0.5));
			else numScore.setGraphicSize(Std.int(numScore.width * daPixelZoom));
            
            // 数字着色
            if (ClientPrefs.data.customColor && ClientPrefs.data.customUI == "Frozen" || ClientPrefs.data.forceNumberColor)
            {
                switch(daRating.name)
                {
                    case 'sick': numScore.color = 0x00FFFF;
                    case 'good': numScore.color = 0x00FF00;
                    case 'bad': numScore.color = 0xFF0000;
                    case 'shit': numScore.color = 0x690000;
                }
            }
            
            numScore.updateHitbox();
            
            // 设置velocity
			if (ClientPrefs.data.comboStacking) {
				numScore.acceleration.y = FlxG.random.int(200, 300) * playbackRate * playbackRate;
				applyStageVelocity(numScore, 0.6);}
            numScore.visible = !ClientPrefs.data.hideHud;
            numScore.antialiasing = antialias;
            
           
            comboGroup.insert(comboGroup.length,numScore);
            createdNumbers.push(numScore);

            
            if(numScore.x > xThing ) xThing = numScore.x;
        }
        
        if (showCombo && comboSpr != null) {
            comboSpr.x = xThing + 50;
        }
        
        // 注册本组弹窗（rating 为锚点，队首最旧），供下一组创建时统计与淘汰
        var popupGroup:Array<FlxSprite> = [rating];
        if (earlyLateSpr != null) popupGroup.push(earlyLateSpr);
        if (showCombo && comboSpr != null) popupGroup.push(comboSpr);
        if (msText != null) popupGroup.push(msText);
        for (n in createdNumbers) popupGroup.push(n);
        activePopupGroups.push(popupGroup);
        
        // 根据combo stacking模式处理动画和对象回收
        if (ClientPrefs.data.comboStacking) {
            
            for (numScore in createdNumbers) {
                FlxTween.tween(numScore, {alpha: 0}, 0.2 / playbackRate, {
                    onComplete: function(tween:FlxTween) {
                        numScore.kill(); // kill 后留在 comboGroup 里，等下次 recycle 复用
                    },
                    startDelay: Conductor.crochet * 0.002 / playbackRate
                });
            }
            
            // 评级动画 - 完成后归还到对象池
            			
                FlxTween.tween(rating, {alpha: 0}, 0.15 / playbackRate, {
                    onComplete: function(tween:FlxTween) {
                        rating.kill();
                    },
                    startDelay: Conductor.crochet * 0.0015 / playbackRate
                });
            
            // Combo动画 - 完成后归还到对象池
            if (showCombo) {
                FlxTween.tween(comboSpr, {alpha: 0}, 0.12 / playbackRate, {
                    onComplete: function(tween:FlxTween) {
                        comboSpr.kill();
                    },
                    startDelay: Conductor.crochet * 0.0012 / playbackRate
                });
	
            }
            
              if (earlyLateSpr != null)
			{
				FlxTween.tween(earlyLateSpr, {alpha: 0}, 0.15 / playbackRate, {
					onComplete: function(tween:FlxTween) {
						if (ClientPrefs.data.comboStacking) {
							earlyLateSpr.kill();
						} else {
							earlyLateSpr.destroy();
						}
					},
					startDelay: Conductor.crochet * 0.0015 / playbackRate
				});
			}

            if (msText != null)
            {
                FlxTween.tween(msText, {alpha: 0}, 0.2 / playbackRate, {
                    onComplete: function(tween:FlxTween) {
                        if (comboGroup.members.contains(msText)) {
                            comboGroup.remove(msText);
						}
                        msText.destroy(); // 文本对象直接销毁
                    },
                    startDelay: Conductor.crochet * 0.002 / playbackRate
                });
            }
       } else {
    for (i in 0...createdNumbers.length) {
        var numScore = createdNumbers[i];
        // 保存原始缩放
        var originalScaleX:Float = numScore.scale.x;
        var originalScaleY:Float = numScore.scale.y;
        
        numScore.scale.x += 0.07;
        numScore.scale.y += 0.07;
        
        // 打断已有的tween
        if (numScaleX[i] != null) {
            numScaleX[i].cancel();
        }
        if (numScaleY[i] != null) {
            numScaleY[i].cancel();
        }
        if (numAlpha[i] != null) {
            numAlpha[i].cancel();
        }
        
        numScaleX[i] = FlxTween.tween(numScore.scale, {x: originalScaleX}, 0.2 / playbackRate);
        numScaleY[i] = FlxTween.tween(numScore.scale, {y: originalScaleY}, 0.2 / playbackRate);
        
        // 淡出并销毁（与popUpScore中的延迟淡出一致）
        numAlpha[i] = FlxTween.tween(numScore, {alpha: 0}, 0.2 / playbackRate, {
            onComplete: function(tween:FlxTween) {
                if (comboGroup.members.contains(numScore)) {
                    comboGroup.remove(numScore);
                }
                numScore.destroy();
            },
            startDelay: Conductor.crochet * 0.002 / playbackRate
        });
    }
    
    // 评级动画 - 添加放大回缩效果
    var ratingOriginalScaleX:Float = rating.scale.x;
    var ratingOriginalScaleY:Float = rating.scale.y;
    
    // 先瞬间放大
    rating.scale.x += 0.07;
    rating.scale.y += 0.07;
    
    // 打断已有的tween
    if (ratingScaleX != null) {
        ratingScaleX.cancel();
    }
    if (ratingScaleY != null) {
        ratingScaleY.cancel();
    }
    if (ratingAlpha != null) {
        ratingAlpha.cancel();
    }
    
    // 回缩动画
    ratingScaleX = FlxTween.tween(rating.scale, {x: ratingOriginalScaleX}, 0.2 / playbackRate);
    ratingScaleY = FlxTween.tween(rating.scale, {y: ratingOriginalScaleY}, 0.2 / playbackRate);
    
    // 淡出动画
    ratingAlpha = FlxTween.tween(rating, {alpha: 0}, 0.2 / playbackRate, {
        startDelay: Conductor.crochet * 0.001 / playbackRate
    });
    
    // Combo动画
    if (showCombo) {
        var comboOriginalScaleX:Float = comboSpr.scale.x;
        var comboOriginalScaleY:Float = comboSpr.scale.y;
        
        // 先瞬间放大
        comboSpr.scale.x = comboOriginalScaleX + 0.07;
        comboSpr.scale.y = comboOriginalScaleY + 0.07;
        
        // 打断已有的tween
        if (comboSprScaleX != null) {
            comboSprScaleX.cancel();
        }
        if (comboSprScaleY != null) {
            comboSprScaleY.cancel();
        }
        if (comboSprAlpha != null) {
            comboSprAlpha.cancel();
        }
        
        // 回缩动画
        comboSprScaleX = FlxTween.tween(comboSpr.scale, {x: comboOriginalScaleX}, 0.2 / playbackRate);
        comboSprScaleY = FlxTween.tween(comboSpr.scale, {y: comboOriginalScaleY}, 0.2 / playbackRate);
        
        // 淡出并销毁
        comboSprAlpha = FlxTween.tween(comboSpr, {alpha: 0}, 0.2 / playbackRate, {
            onComplete: function(tween:FlxTween) {
                if (comboGroup.members.contains(comboSpr)) {
                    comboGroup.remove(comboSpr);
                }
                comboSpr.destroy();
                
                if (comboGroup.members.contains(rating)) {
                    comboGroup.remove(rating);
                }
                rating.destroy();
            },
            startDelay: Conductor.crochet * 0.002 / playbackRate
        });
    } else {
        // rating已经在上面处理了淡出，这里只需要在淡出完成后销毁rating
        // 注意：需要确保rating的淡出动画完成后销毁，避免重复销毁
        
        // 打断之前的销毁tween（如果有）
        if (ratingAlpha != null) {
            ratingAlpha.cancel();
        }
        
        // 重新创建淡出动画，确保销毁逻辑
        ratingAlpha = FlxTween.tween(rating, {alpha: 0}, 0.2 / playbackRate, {
            onComplete: function(tween:FlxTween) {
                if (comboGroup.members.contains(rating)) {
                    comboGroup.remove(rating);
                }
                rating.destroy();
            },
            startDelay: Conductor.crochet * 0.002 / playbackRate
        });
    }

	    if (earlyLateSpr != null) {
        var earlyLateOriginalScaleX:Float = earlyLateSpr.scale.x;
        var earlyLateOriginalScaleY:Float = earlyLateSpr.scale.y;
        
        // 先瞬间放大
        earlyLateSpr.scale.x += 0.07;
        earlyLateSpr.scale.y += 0.07;
        
        // 回缩动画
        FlxTween.tween(earlyLateSpr.scale, {x: earlyLateOriginalScaleX}, 0.2 / playbackRate);
        FlxTween.tween(earlyLateSpr.scale, {y: earlyLateOriginalScaleY}, 0.2 / playbackRate);
        
        // 淡出并销毁
        FlxTween.tween(earlyLateSpr, {alpha: 0}, 0.2 / playbackRate, {
            onComplete: function(tween:FlxTween) {
                if (comboGroup.members.contains(earlyLateSpr)) {
                    comboGroup.remove(earlyLateSpr);
                }
                earlyLateSpr.destroy();
            },
            startDelay: Conductor.crochet * 0.0015 / playbackRate
        });
    }

    // MS文本动画
    if (msText != null) {
        FlxTween.tween(msText, {alpha: 0}, 0.2 / playbackRate, {
            onComplete: function(tween:FlxTween) {
                if (comboGroup.members.contains(msText)) {
                    comboGroup.remove(msText);
                }
                msText.destroy();
            },
            startDelay: Conductor.crochet * 0.001 / playbackRate
        });
    }

	}
	}


	public var strumsBlocked:Array<Bool> = [];
	private function onKeyPress(event:KeyboardEvent):Void
	{
	 if (loadRep || inReplay)
        return;
		var eventKey:FlxKey = event.keyCode;
		var key:Int = getKeyFromEvent(keysArray, eventKey);

		if (!controls.controllerMode)
		{
			#if debug
			//Prevents crash specifically on debug without needing to try catch shit
			@:privateAccess if (!FlxG.keys._keyListMap.exists(eventKey)) return;
			#end

			if(FlxG.keys.checkStatus(eventKey, JUST_PRESSED)) keyPressed(key, PlayState.lastKeyBindIndex);
		}
	}

	public function keyPressed(key:Int, ?keyBindIndex:Int = -1)
	{
		if(cpuControlled || paused || inCutscene || key < 0 || !generatedMusic || endingSong || boyfriend.stunned) return;
		if (!inReplay && (loadRep)) return; // 只在非replay模式下跳过loadRep
		recordFrameInput(key, keyBindIndex, true);

		if (keyboardViewer != null) {
			keyboardViewer.pressed(key, keyBindIndex >= 0 ? keyBindIndex : 0);
		}

		var ret:Dynamic = callOnScripts('onKeyPressPre', [key]);
		if(ret == LuaUtils.Function_Stop) return;

		// more accurate hit time for the ratings?
		var lastTime:Float = Conductor.songPosition;
		if(Conductor.songPosition >= 0) Conductor.songPosition = FlxG.sound.music.time + Conductor.offset;

		// obtain notes that the player can hit
		var plrInputNotes:Array<Note> = notes.members.filter(function(n:Note):Bool {
			var canHit:Bool = n != null && !strumsBlocked[n.noteData] && n.canBeHit && !n.tooLate && !n.wasGoodHit && !n.blockHit;
			return canHit && !n.isSustainNote && n.noteData == key && noteIsHuman(n, keyBindIndex);
		});
		plrInputNotes.sort(sortHitNotes);

		if (plrInputNotes.length != 0) { // slightly faster than doing `> 0` lol
			var funnyNote:Note = plrInputNotes[0]; // front note

			if (plrInputNotes.length > 1) {
				var doubleNote:Note = plrInputNotes[1];

				if (doubleNote.noteData == funnyNote.noteData) {
					// if the note has a 0ms distance (is on top of the current note), kill it
					if (Math.abs(doubleNote.strumTime - funnyNote.strumTime) < 1.0)
						invalidateNote(doubleNote);
					else if (doubleNote.strumTime < funnyNote.strumTime)
					{
						// replace the note if its ahead of time (or at least ensure "doubleNote" is ahead)
						funnyNote = doubleNote;
					}
				}
			}
			goodNoteHit(funnyNote);
		}
		else
		{
			if (ClientPrefs.data.ghostTapping)
				callOnScripts('onGhostTap', [key]);
			else
				noteMissPress(key);
		}

		// Needed for the  "Just the Two of Us" achievement.
		//									- Shadow Mario
		if(!keysPressed.contains(key)) keysPressed.push(key);

		//more accurate hit time for the ratings? part 2 (Now that the calculations are done, go back to the time it was before for not causing a note stutter)
		Conductor.songPosition = lastTime;

		var spr:StrumNote = getStrumForKey(key, keyBindIndex);
		if(strumsBlocked[key] != true && spr != null && spr.animation.curAnim.name != 'confirm')
		{
			spr.playAnim('pressed');
			spr.resetAnim = 0;
		}
		callOnScripts('onKeyPress', [key]);
	}

	public static function sortHitNotes(a:Note, b:Note):Int
	{
		if (a.lowPriority && !b.lowPriority)
			return 1;
		else if (!a.lowPriority && b.lowPriority)
			return -1;

		return FlxSort.byValues(FlxSort.ASCENDING, a.strumTime, b.strumTime);
	}

	private function onKeyRelease(event:KeyboardEvent):Void
	{
		var eventKey:FlxKey = event.keyCode;
		var key:Int = getKeyFromEvent(keysArray, eventKey);
		if(!controls.controllerMode && key > -1) keyReleased(key, PlayState.lastKeyBindIndex);
	}

	public function keyReleased(key:Int, ?keyBindIndex:Int = 0)
	{
		if(cpuControlled || !startedCountdown || paused || key < 0) return;
		recordFrameInput(key, keyBindIndex, false);

		if (keyboardViewer != null) {
			keyboardViewer.released(key, keyBindIndex >= 0 ? keyBindIndex : 0);
		}
		var ret:Dynamic = callOnScripts('onKeyReleasePre', [key]);
		if(ret == LuaUtils.Function_Stop) return;

		var spr:StrumNote = getStrumForKey(key, keyBindIndex);
		if(spr != null)
		{
			spr.playAnim('static');
			spr.resetAnim = 0;
		}
		callOnScripts('onKeyRelease', [key]);
	}

	private function recordFrameInput(key:Int, keyBindIndex:Int, pressed:Bool):Void
	{
		if (loadRep || inReplay || frameRep == null || key < 0 || key >= keysArray.length) return;

		var bindNames:Array<String> = keysArray.length == 4
			? ['note_left', 'note_down', 'note_up', 'note_right']
			: keysArray;
		var binds:Array<FlxKey> = Controls.instance.keyboardBinds.get(bindNames[key]);
		if (binds == null || binds.length == 0) return;

		var bindIndex:Int = keyBindIndex >= 0 && keyBindIndex < binds.length ? keyBindIndex : 0;
		frameRep.recordInput(binds[bindIndex], pressed);
	}

	public static function getKeyFromEvent(arr:Array<String>, key:FlxKey):Int
	{
		PlayState.lastKeyBindIndex = -1;
		if(key != NONE)
		{
			// 遍历传入的 keysArray（动态生成的）
			for (i in 0...arr.length)
			{
				var note:Array<FlxKey> = Controls.instance.keyboardBinds[arr[i]];
				if (note != null)
				{
					for (j in 0...note.length)
						if(key == note[j])
						{
							PlayState.lastKeyBindIndex = j;
							return i;
						}
				}
			}
			
			// 回退：尝试匹配 4K 键位（兼容性）
			var legacyKeys:Array<String> = ['note_left', 'note_down', 'note_up', 'note_right'];
			for (i in 0...legacyKeys.length)
			{
				var note:Array<FlxKey> = Controls.instance.keyboardBinds[legacyKeys[i]];
				if (note != null)
				{
					for (j in 0...note.length)
						if(key == note[j])
						{
							PlayState.lastKeyBindIndex = j;
							return i;
						}
				}
			}
		}
		return -1;
	}

	// Hold notes
	private function keysCheck():Void
	{
		// 键位数只由曲谱决定。不能用 playerStrums.length：mod 往 playerStrums 追加自定义 strum
		// （本仓库里 SpaceNote.lua 加空格键、ShitnoHell.lua 加 4 条）后它会变成 5/8，键名随之切到
		// note_5k_*/note_8k_*，玩家真实的 note_left/down/up/right 不再进 holdArray →
		// holdArray[n.noteData] 恒 false → 所有普通长条都判不出「按住」。
		var totalKeys:Int = totalColumns > 0 ? totalColumns : playerStrums.length;
		var holdArray:Array<Bool> = [];
		var holdArrayAlt:Array<Bool> = [];
		var pressArray:Array<Bool> = [];
		var pressArrayAlt:Array<Bool> = [];
		var releaseArray:Array<Bool> = [];
		var releaseArrayAlt:Array<Bool> = [];

		for (i in 0...totalKeys)
		{
			// 根据键位数决定键名格式
			var key:String;
			if (totalKeys == 4)
			{
				// 4K 使用 legacy 键名
				var legacyKeys:Array<String> = ['note_left', 'note_down', 'note_up', 'note_right'];
				key = legacyKeys[i];
			}
			else
			{
				// 5K+ 使用动态键名
				key = 'note_${totalKeys}k_${i+1}';
			}
			
			holdArray.push(controls.pressedKeyIndex(key, 0));
			holdArrayAlt.push(controls.pressedKeyIndex(key, 1));
			pressArray.push(controls.justPressedKeyIndex(key, 0));
			pressArrayAlt.push(controls.justPressedKeyIndex(key, 1));
			releaseArray.push(controls.justReleasedKeyIndex(key, 0));
			releaseArrayAlt.push(controls.justReleasedKeyIndex(key, 1));
		}


		// TO DO: Find a better way to handle controller inputs, this should work for now
		if(controls.controllerMode && (pressArray.contains(true) || pressArrayAlt.contains(true)))
			for (i in 0...pressArray.length)
			{
				if(pressArray[i] && strumsBlocked[i] != true)
					keyPressed(i, 0);
				if(pressArrayAlt[i] && strumsBlocked[i] != true)
					keyPressed(i, 1);
			}

		if (startedCountdown && !inCutscene && !boyfriend.stunned && generatedMusic)
		{
			if (notes.length > 0) {
				for (n in notes) { // I can't do a filter here, that's kinda awesome
					var canHit:Bool = (n != null && !strumsBlocked[n.noteData] && n.canBeHit
						&& noteIsHuman(n) && !n.tooLate && !n.wasGoodHit && !n.blockHit);

					if (guitarHeroSustains)
						canHit = canHit && n.parent != null && n.parent.wasGoodHit;

					if (canHit && n.isSustainNote) {
						var released:Bool = true;
						if (isCoopMode())
							released = !((n.mustPress ? holdArray[n.noteData] : holdArrayAlt[n.noteData]));
						else
							released = !(holdArray[n.noteData] || holdArrayAlt[n.noteData]);

						if (!released)
							goodNoteHit(n);
					}

					/*if (cpuControlled && opponentMode == "opponent" && n.mustPress && !strumsBlocked[n.noteData] && n.canBeHit && !n.tooLate && !n.wasGoodHit && !n.blockHit && n.isSustainNote) {
						var released:Bool = !(holdArray[n.noteData] || holdArrayAlt[n.noteData]);
						if (!released) {
							n.wasGoodHit = true;
							opponentNoteHit(n);
						}
					}*/
				}
			}

			if ((!holdArray.contains(true) && !holdArrayAlt.contains(true)) || endingSong)
				playerDance();

			#if ACHIEVEMENTS_ALLOWED
			else checkForAchievement(['oversinging']);
			#end
		}

		// TO DO: Find a better way to handle controller inputs, this should work for now
		if((controls.controllerMode || strumsBlocked.contains(true)) && (releaseArray.contains(true) || releaseArrayAlt.contains(true)))
			for (i in 0...releaseArray.length)
				if(releaseArray[i] || releaseArrayAlt[i] || strumsBlocked[i] == true)
					keyReleased(i, releaseArrayAlt[i] ? 1 : 0);
	}

	function noteMiss(daNote:Note):Void { //You didn't hit the key and let it go offscreen, also used by Hurt Notes
		//Dupe note remove
		notes.forEachAlive(function(note:Note) {
			if (daNote != note && noteIsHuman(daNote) && daNote.noteData == note.noteData && daNote.isSustainNote == note.isSustainNote && Math.abs(daNote.strumTime - note.strumTime) < 1)
				invalidateNote(note);
		});

		noteMissCommon(daNote.noteData, daNote);
		stagesFunc(function(stage:BaseStage) stage.noteMiss(daNote));
		var result:Dynamic = callOnLuas('noteMiss', [notes.members.indexOf(daNote), daNote.noteData, daNote.noteType, daNote.isSustainNote]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript('noteMiss', [daNote]);

		if(scoreTxt != null) {
			if(scoreTxtColorTween != null) {
				scoreTxtColorTween.cancel();
			}
			
			if(ClientPrefs.data.customColor){
				scoreTxtColorTween = FlxTween.color(scoreTxt, 0.1, scoreTxt.color, 0xFFFF1512, {
					onComplete: function(twn:FlxTween) {
						new FlxTimer().start(0.4, function(tmr:FlxTimer) 
						{
							FlxTween.color(scoreTxt, 0.1, scoreTxt.color, getOpponentHealthColor());
						});
					}
				});
			}
			else {
				scoreTxtColorTween = FlxTween.color(scoreTxt, 0.1, scoreTxt.color, 0xFFFF1512, {
					onComplete: function(twn:FlxTween) {
						new FlxTimer().start(0.4, function(tmr:FlxTimer) 
						{
							FlxTween.color(scoreTxt, 0.1, scoreTxt.color, 0xFFFFFFFF);
						});
					}
				});
			}
		}
	}

	function noteMissPress(direction:Int = 1):Void //You pressed a key when there was no notes to press for this key
	{
		if(ClientPrefs.data.ghostTapping) return; //fuck it

		noteMissCommon(direction);
		FlxG.sound.play(Paths.soundRandom('missnote', 1, 3), FlxG.random.float(0.1, 0.2));
		stagesFunc(function(stage:BaseStage) stage.noteMissPress(direction));
		callOnScripts('noteMissPress', [direction]);
	}

	function noteMissCommon(direction:Int, note:Note = null)
	{
		// score and data
		var subtract:Float = pressMissDamage;
		if(note != null) subtract = note.missHealth;

		// GUITAR HERO SUSTAIN CHECK LOL!!!!
		if (note != null && guitarHeroSustains && note.parent == null) {
			if(note.tail.length > 0) {
				note.alpha = 0.35;
				for(childNote in note.tail) {
					childNote.alpha = note.alpha;
					childNote.missed = true;
					childNote.canBeHit = false;
					childNote.ignoreNote = true;
					childNote.tooLate = true;
				}
				note.missed = true;
				note.canBeHit = false;

				//subtract += 0.385; // you take more damage if playing with this gameplay changer enabled.
				// i mean its fair :p -Crow
				subtract *= note.tail.length + 1;
				// i think it would be fair if damage multiplied based on how long the sustain is -[REDACTED]
			}

			if (note.missed)
				return;
		}
		if (note != null && guitarHeroSustains && note.parent != null && note.isSustainNote) {
			if (note.missed)
				return;

			var parentNote:Note = note.parent;
			if (parentNote.wasGoodHit && parentNote.tail.length > 0) {
				for (child in parentNote.tail) if (child != note) {
					child.missed = true;
					child.canBeHit = false;
					child.ignoreNote = true;
					child.tooLate = true;
				}
			}
		}

		if(instakillOnMiss)
		{
			muteVoiceForSide(note);
			doDeathCheck(true);
		}

		var lastCombo:Int = combo;
		combo = 0;

		var healthLossAmount:Float = subtract * healthLoss;
		// 总血量永远按原版走（判定 / 脚本 / 事件都以 health 为准）
		health -= healthLossAmount;
		if (isSplitCoopMode())
		{
			// side 血量只同步 HUD，不再反过来接管 health
			var damageSide:String = "player";
			if (note != null && noteShouldUseOpponentSide(note)) damageSide = "opponent";
			addSideHealth(damageSide, -healthLossAmount);
			if (!endingSong)
			{
				if (damageSide == "opponent") opponentSongMisses++;
				else playerSongMisses++;
			}
		}
		songScore -= 10;
		if(!endingSong) songMisses++;
		totalPlayed++;
		RecalculateRating(true);

		if(ClientPrefs.data.replayQuality) frameRep.recordJudgment(note.strumTime, note.noteData, 0, 'miss', note.isSustainNote);

		// play character anims：谁在唱这条 note 谁播 miss（与 goodNoteHit 的角色选择保持同一口径）
		var char:Character = boyfriend;
		if(note != null && !note.mustPress) char = dad;
		if((note != null && note.gfNote) || (SONG.notes[curSection] != null && SONG.notes[curSection].gfSection)) char = gf;

		if(char != null && (note == null || !note.noMissAnimation))
		{
			var postfix:String = '';
			if(note != null) postfix = note.animSuffix;

			var idx:Int = (note != null) ? Note.getNoteDirectionIndex(Note.getColumnsPerPlayer(), note.noteData) : Std.int(Math.abs(direction) % singAnimations.length);
			var animToPlay:String;
			if(char.hasMissAnimations)
				animToPlay = singAnimations[idx] + 'miss' + postfix;
			else
				animToPlay = singAnimations[idx] + postfix;

			char.playAnim(animToPlay, true);

			// Set character to gray color on miss
			var originalColor:FlxColor = char.color;
			if(!char.hasMissAnimations) char.color = FlxColor.GRAY;
			new FlxTimer().start(0.5, function(tmr:FlxTimer) {
				char.color = originalColor;
			});

			if(char != gf && lastCombo > 5 && gf != null && gf.hasAnimation('sad'))
			{
				gf.playAnim('sad');
				gf.specialAnim = true;
			}
		}
		muteVoiceForSide(note);
	}

	function opponentNoteHit(note:Note):Void
	{
		// 对手模式 + 开了交换时，CPU 打的这条（BF 侧）发 goodNoteHit
		var hitEvent:String = shouldSwapHitCallbacks() ? 'goodNoteHit' : 'opponentNoteHit';

		var result:Dynamic = callOnLuas(hitEvent + 'Pre', [notes.members.indexOf(note), Math.abs(note.noteData), note.noteType, note.isSustainNote]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) result = callOnHScript(hitEvent + 'Pre', [note]);

		if(result == LuaUtils.Function_Stop) return;

		if (songName != 'tutorial')
			camZooming = true;

		if(note.noteType == 'Hey!')
		{
			// 谁在唱这条 note 谁播动画：玩家侧 = BF，对手侧 = dad（与谁操作无关）
			var heyChar:Character = note.mustPress ? boyfriend : dad;
			if(note.gfNote) heyChar = gf;
			if(heyChar.hasAnimation('hey'))
			{
				heyChar.playAnim('hey', true);
				heyChar.specialAnim = true;
				heyChar.heyTimer = 0.6;
			}
		}
		else if(!note.noAnimation)
		{
			var char:Character = note.mustPress ? boyfriend : dad;
			var animToPlay:String = singAnimations[Note.getNoteDirectionIndex(Note.getColumnsPerPlayer(), note.noteData)] + note.animSuffix;
			if(note.gfNote) char = gf;

			if(char != null)
			{
				var canPlay:Bool = true;
				if(note.isSustainNote)
				{
					var holdAnim:String = animToPlay + '-hold';
					if(char.animation.exists(holdAnim)) animToPlay = holdAnim;
					if(char.getAnimationName() == holdAnim || char.getAnimationName() == holdAnim + '-loop') canPlay = false;
				}

				if(canPlay) char.playAnim(animToPlay, true);
				char.holdTimer = 0;
			}
		}

		if(opponentVocals.length <= 0) vocals.volume = 1;
		if(!isPlayerMode() && opponentVocals != null) opponentVocals.volume = 1;
		// 动画永远落在 note 所属的一侧（对手模式下 CPU 打的是 BF 侧，所以这里是 false）
		var isDadStrum:Bool = !note.mustPress;
		strumPlayAnim(isDadStrum, Std.int(Math.abs(note.noteData)), Conductor.stepCrochet * 1.25 / 1000 / playbackRate);
		note.hitByOpponent = true;
		note.wasGoodHit = true; 
		
		if (hitEvent == 'goodNoteHit')
			stagesFunc(function(stage:BaseStage) stage.goodNoteHit(note));
		else
			stagesFunc(function(stage:BaseStage) stage.opponentNoteHit(note));
		var result:Dynamic = callOnLuas(hitEvent, [notes.members.indexOf(note), Math.abs(note.noteData), note.noteType, note.isSustainNote]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript(hitEvent, [note]);

		if (note.isSustainNote && noteHoldCover != null)
		{
			if (noteShouldUseOpponentSide(note))
				noteHoldCover.onOpponentNoteHit(Std.int(Math.abs(note.noteData)), note.isSustainNote, note);
			else
				noteHoldCover.onPlayerNoteHit(Std.int(Math.abs(note.noteData)), note.isSustainNote, note);
		}
		if (!note.isSustainNote) invalidateNote(note);
	}

	public function goodNoteHit(note:Note, replayRawNoteDiff:Null<Float> = null):Void
	{
		if(note.wasGoodHit) return;
		if(cpuControlled && note.ignoreNote) return;

		// 除纯 player 模式外，玩家都在打对手侧（或两侧），镜头缩放按玩家命中触发
		if (!isPlayerMode() && songName != "tutorial") camZooming = true;

		var isSus:Bool = note.isSustainNote; //GET OUT OF MY HEAD, GET OUT OF MY HEAD, GET OUT OF MY HEAD
		var leData:Int = Math.round(Math.abs(note.noteData));
		var leType:String = note.noteType;
		// 对手模式 + 开了交换时，回调名跟随 note 所属侧（人类打的是 dad 侧 → 发 opponentNoteHit）
		var hitEvent:String = shouldSwapHitCallbacks() ? 'opponentNoteHit' : 'goodNoteHit';

		var result:Dynamic = callOnLuas(hitEvent + 'Pre', [notes.members.indexOf(note), leData, leType, isSus]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) result = callOnHScript(hitEvent + 'Pre', [note]);

		if(result == LuaUtils.Function_Stop) return;

		note.wasGoodHit = true;

		if (note.hitsoundVolume > 0 && !note.hitsoundDisabled)
			FlxG.sound.play(Paths.sound(note.hitsound), note.hitsoundVolume);

		if(!note.hitCausesMiss) //Common notes
		{
			if(!note.noAnimation)
			{
				var animToPlay:String = singAnimations[Note.getNoteDirectionIndex(Note.getColumnsPerPlayer(), note.noteData)] + note.animSuffix;

				var char:Character = boyfriend;
				var animCheck:String = 'hey';
				if(note.gfNote)
				{
					char = gf;
					animCheck = 'cheer';
				}
				else if (!note.mustPress)
				{
					char = dad;
					animCheck = 'hey';
				}

				if(char != null)
				{
					var canPlay:Bool = true;
					if(note.isSustainNote)
					{
						var holdAnim:String = animToPlay + '-hold';
						if(char.animation.exists(holdAnim)) animToPlay = holdAnim;
						if(char.getAnimationName() == holdAnim || char.getAnimationName() == holdAnim + '-loop') canPlay = false;
					}
	
					if(canPlay) char.playAnim(animToPlay, true);
					char.holdTimer = 0;

					// Reset color if it was gray from miss
					if(char.color == FlxColor.GRAY) char.color = FlxColor.WHITE;

					if(note.noteType == 'Hey!')
					{
						if(char.hasAnimation(animCheck))
						{
							char.playAnim(animCheck, true);
							char.specialAnim = true;
							char.heyTimer = 0.6;
						}
					}
				}
			}

			if(!cpuControlled)
			{
				var spr = getStrumGroup(note).members[note.noteData];
				if(spr != null) spr.playAnim('confirm', true);
			}
			else strumPlayAnim(!note.mustPress, Std.int(Math.abs(note.noteData)), Conductor.stepCrochet * 1.25 / 1000 / playbackRate);
			restoreVoiceForSide(note);

			if (!note.isSustainNote)
			{
				var hitSide:String = "player";
				if (isSplitCoopMode())
				{
					hitSide = getSideFromNote(note);
					if (hitSide == "opponent")
					{
						opponentCombo++;
						if(opponentCombo > opponentHighestCombo) opponentHighestCombo = opponentCombo;
						if(opponentCombo > 99999) opponentCombo = 99999;
					}
					else
					{
						playerCombo++;
						if(playerCombo > playerHighestCombo) playerHighestCombo = playerCombo;
						if(playerCombo > 99999) playerCombo = 99999;
					}
					if(!note.ratingDisabled)
					{
						if(hitSide == "opponent") opponentSongHits++;
						else playerSongHits++;
					}
				}
				combo++;
				if(combo > 99999) combo = 99999;
				popUpScore(note, replayRawNoteDiff, hitSide);
			}
			var gainHealth:Bool = true; // prevent health gain, *if* sustains are treated as a singular note
			if (guitarHeroSustains && note.isSustainNote) gainHealth = false;
			if (gainHealth)
			{
				// 与 miss 同策略：总血量走原版，split coop 额外同步自己那侧的 HUD
				health += note.hitHealth * healthGain;
				if (isSplitCoopMode())
				{
					var gainSide:String = noteShouldUseOpponentSide(note) ? "opponent" : "player";
					addSideHealth(gainSide, note.hitHealth * healthGain);
				}
			}

		}
		else //Notes that count as a miss if you hit them (Hurt notes for example)
		{
			if(!note.noMissAnimation)
			{
				switch(note.noteType)
				{
					case 'Hurt Note':
						if(boyfriend.hasAnimation('hurt'))
						{
							boyfriend.playAnim('hurt', true);
							boyfriend.specialAnim = true;
						}
				}
			}

			noteMiss(note);
			if(!note.noteSplashData.disabled && !note.isSustainNote) spawnNoteSplashOnNote(note);
		}

				if (note.isSustainNote && noteHoldCover != null)
			{
				if (noteShouldUseOpponentSide(note))
					noteHoldCover.onOpponentNoteHit(Std.int(Math.abs(note.noteData)), note.isSustainNote, note);
				else
					noteHoldCover.onPlayerNoteHit(Std.int(Math.abs(note.noteData)), note.isSustainNote, note);
			}

		if (hitEvent == 'goodNoteHit')
			stagesFunc(function(stage:BaseStage) stage.goodNoteHit(note));
		else
			stagesFunc(function(stage:BaseStage) stage.opponentNoteHit(note));
		var result:Dynamic = callOnLuas(hitEvent, [notes.members.indexOf(note), leData, leType, isSus]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript(hitEvent, [note]);

		if (shouldFireOpponentEvents(note))
			triggerOpponentEventsForHumanHit(note);

		if(!note.isSustainNote) invalidateNote(note);
	}

	public function invalidateNote(note:Note):Void {
		note.kill();
		notes.remove(note, true); // KillNotes 的 while 依赖这里让 notes.length 递减，必须保留
		if (sustainLayer != null) sustainLayer.remove(note, true); // 绘制镜像层同步移出，否则会画出已销毁的 note
		discardNote(note);
	}

	public function spawnNoteSplashOnNote(note:Note) {
		if(note != null) {
			var strum:StrumNote = getStrumGroup(note).members[note.noteData];
			if(strum != null)
				spawnNoteSplash(strum.x, strum.y, note.noteData, note, strum);
		}
	}

	public function spawnNoteSplash(x:Float = 0, y:Float = 0, ?data:Int = 0, ?note:Note, ?strum:StrumNote) {
		// disabled 必须在 recycle 之前挡掉：spawnSplashNote 内部才 return 的话，对象已被
		// recycle + resetPooledSprite（alpha/visible/exists 已复原），会留下一个满 alpha 的残留 splash。
		if (note != null && note.noteSplashData.disabled) return;

		// 先按轨道限流，再取对象。data 就是 strum 组下标（spawnNoteSplashOnNote 用它索引 strum），
		// 即轨道号；不能对 colArray.length 取模，8K 会把 0/4、1/5… 并成同一轨
		var lane:Int = data;
		enforceNoteSplashLimit(lane);

		// 直接从 grpNoteSplashes 自己的池里取（死掉的 splash 留在组内，天然可复用）
		var splash:NoteSplash = grpNoteSplashes.recycle(NoteSplash, makeNoteSplash);
		movePooledToFront(grpNoteSplashes.members, splash); // 同 comboGroup：复用对象保留下标会盖住新 splash
		resetPooledSprite(splash);
		splash.babyArrow = strum;
		splash.lane = lane; // 必须在 spawnSplashNote 之前记录：它会随机化 noteData
		splash.spawnSplashNote(x, y, data, note);
	}

	override function destroy() {
		isDestroyingState = true;

		if (psychlua.CustomSubstate.instance != null)
		{
			closeSubState();
			resetSubState();
		}

		#if LUA_ALLOWED
		for (lua in luaArray)
		{
			lua.call('onDestroy', []);
			lua.stop();
		}
		luaArray = null;
		FunkinLua.customFunctions.clear();
		#end

		#if HSCRIPT_ALLOWED
		for (script in hscriptArray)
			if(script != null)
			{
				if(script.exists('onDestroy')) script.call('onDestroy');
				script.destroy();
			}

		hscriptArray = null;
		#end
		#if STAGE_ERECT
		if (erectCameraTargetTween != null) erectCameraTargetTween.cancel();
		if (erectCameraZoomTween != null) erectCameraZoomTween.cancel();
		#end
		stagesFunc(function(stage:BaseStage) stage.destroy());

		#if VIDEOS_ALLOWED
		if(videoCutscene != null)
		{
			videoCutscene.destroy();
			videoCutscene = null;
		}
		#end

		FlxG.stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyPress);
		FlxG.stage.removeEventListener(KeyboardEvent.KEY_UP, onKeyRelease);

		FlxG.camera.filters = [];

		#if FLX_PITCH FlxG.sound.music.pitch = 1; #end
		FlxG.animationTimeScale = 1;

		Note.globalRgbShaders = [];
		backend.NoteTypesConfig.clearNoteTypesData();

		if (frameRep != null)
		{
			frameRep.stopRecording();
			frameRep = null;
		}

		NoteSplash.configs.clear();
		activePopupGroups = [];
		instance = null;

		if (chartHelperObj != null)
		{
			chartHelperObj.destroy();
			chartHelperObj = null;
		}

		if (modInfoBox != null)
		{
			modInfoBox.destroy();
			modInfoBox = null;
		}
		if (strumGuideLine != null)
		{
			strumGuideLine.destroy();
			strumGuideLine = null;
		}

		keyboardViewer.save();

		// 脚本用 makeLuaSprite 建过、但没有 addLuaSprite 的精灵只登记在 variables 里（MusicBeatState 的
		// 实例字段，不是 static）：state 销毁时它们只会变成垃圾，而 FlxSprite 的引用计数只有在 destroy()
		// 里才减 —— 不显式销毁，这些图集就永远挂在 useCount=1 上，Paths 的待释放队列再也收不走
		// （Fatal Finale 实测：舞台脚本建了 112 个精灵只 add 了几个，退出后 104 张 / 2.61GB 卡在待释放）。
		if (variables != null && variables.keys().hasNext())
		{
			var luaSprites:Array<FlxBasic> = [];
			for (obj in variables)
			{
				// 只碰精灵：这张表里还混着 FlxTween / FlxTimer / Sound，销毁它们会坏别人的事
				if (Std.isOfType(obj, FlxSprite)) luaSprites.push(cast obj);
			}
			for (spr in luaSprites)
			{
				if (spr != null && members != null && !members.contains(spr))
					spr.destroy();   // 已经 add 进 state 的由 super.destroy() 负责
			}
			variables.clear();
		}

		// 兜底：任何离开 PlayState 的路径都恢复 GC（含切歌、退回菜单、异常退出）
		#if cpp
		if (ClientPrefs.data.disablePlayStateGC) cpp.vm.Gc.enable(true);
		#end
		super.destroy();
	}

	var lastStepHit:Int = -1;
	override function stepHit()
	{
		super.stepHit();

		if(curStep == lastStepHit) {
			return;
		}

		lastStepHit = curStep;
		setOnScripts('curStep', curStep);
		callOnScripts('onStepHit');
	}

	var lastBeatHit:Int = -1;

	override function beatHit()
	{
		if(lastBeatHit >= curBeat) {
			//trace('BEAT HIT: ' + curBeat + ', LAST HIT: ' + lastBeatHit);
			return;
		}

		if (generatedMusic)
			notes.sort(FlxSort.byY, ClientPrefs.data.downScroll ? FlxSort.ASCENDING : FlxSort.DESCENDING);

		iconP1.scale.set(1.2, 1.2);
		iconP2.scale.set(1.2, 1.2);

		iconP1.updateHitbox();
		iconP2.updateHitbox();

		characterBopper(curBeat);

		super.beatHit();
		lastBeatHit = curBeat;

		#if STAGE_ERECT
		if (erectCameraBopEnabled && erectCameraBopRate > 0 && ClientPrefs.data.camZooms
			&& curBeat % erectCameraBopRate == 0 && FlxG.camera.zoom < 1.35)
		{
			FlxG.camera.zoom += 0.015 * erectCameraBopIntensity;
			camHUD.zoom += 0.03 * erectCameraBopIntensity;
			camZooming = true;
		}
		#end

		setOnScripts('curBeat', curBeat);
		callOnScripts('onBeatHit');
	}

	public function characterBopper(beat:Int):Void
	{
		if (gf != null && beat % Math.round(gfSpeed * gf.danceEveryNumBeats) == 0 && !gf.getAnimationName().startsWith('sing') && !gf.stunned)
			gf.dance();
		if (boyfriend != null && beat % boyfriend.danceEveryNumBeats == 0 && !boyfriend.getAnimationName().startsWith('sing') && !boyfriend.stunned)
			boyfriend.dance();
		if (dad != null && beat % dad.danceEveryNumBeats == 0 && !dad.getAnimationName().startsWith('sing') && !dad.stunned)
			dad.dance();
	}

	public function playerDance():Void
	{
		var anim:String = boyfriend.getAnimationName();
		if(boyfriend.holdTimer > Conductor.stepCrochet * (0.0011 #if FLX_PITCH / FlxG.sound.music.pitch #end) * boyfriend.singDuration && anim.startsWith('sing') && !anim.endsWith('miss'))
			boyfriend.dance();
	}

	override function sectionHit()
	{
		if (SONG.notes[curSection] != null)
		{
			if (generatedMusic && !endingSong && !isCameraOnForcedPos)
				moveCameraSection();

			if (camZooming && #if STAGE_ERECT !erectCameraBopEnabled && #end FlxG.camera.zoom < 1.35 && ClientPrefs.data.camZooms)
			{
				FlxG.camera.zoom += 0.015 * camZoomingMult;
				camHUD.zoom += 0.03 * camZoomingMult;
			}

			if (SONG.notes[curSection].changeBPM)
			{
				Conductor.bpm = SONG.notes[curSection].bpm;
				setOnScripts('curBpm', Conductor.bpm);
				setOnScripts('crochet', Conductor.crochet);
				setOnScripts('stepCrochet', Conductor.stepCrochet);
			}
			setOnScripts('mustHitSection', SONG.notes[curSection].mustHitSection);
			setOnScripts('altAnim', SONG.notes[curSection].altAnim);
			setOnScripts('gfSection', SONG.notes[curSection].gfSection);
		}
		super.sectionHit();

		setOnScripts('curSection', curSection);
		callOnScripts('onSectionHit');
	}

	#if LUA_ALLOWED
	public function startLuasNamed(luaFile:String)
	{
		var luaToLoad:String = Paths.getPath(luaFile, TEXT);
		if(!Paths.assetExists(luaToLoad))
			luaToLoad = Paths.getSharedPath(luaFile);

		if(Paths.assetExists(luaToLoad))
		{
			for (script in luaArray)
				if(script.scriptName == luaToLoad) return false;

			new FunkinLua(luaToLoad);
			return true;
		}
		return false;
	}
	#end

	#if HSCRIPT_ALLOWED
	public function startHScriptsNamed(scriptFile:String)
	{
		#if MODS_ALLOWED
		var scriptToLoad:String = Paths.modFolders(scriptFile);
		if(!FileSystem.exists(scriptToLoad))
			scriptToLoad = Paths.getSharedPath(scriptFile);
		#else
		var scriptToLoad:String = Paths.getSharedPath(scriptFile);
		#end

		if(FileSystem.exists(scriptToLoad))
		{
			if (Iris.instances.exists(scriptToLoad)) return false;

			initHScript(scriptToLoad);
			return true;
		}
		return false;
	}

	public function initHScript(file:String)
	{
		var newScript:HScript = null;
		try
		{
			newScript = new HScript(null, file);
			if (newScript.exists('onCreate')) newScript.call('onCreate');
			trace('initialized hscript interp successfully: $file');
			hscriptArray.push(newScript);
		}
		catch(e:IrisError)
		{
			var pos:HScriptInfos = cast {fileName: file, showLine: false};
			Iris.error(Printer.errorToString(e, false), pos);
			var newScript:HScript = cast (Iris.instances.get(file), HScript);
			if(newScript != null)
				newScript.destroy();
		}
	}
	#end

	public function callOnScripts(funcToCall:String, args:Array<Dynamic> = null, ignoreStops = false, exclusions:Array<String> = null, excludeValues:Array<Dynamic> = null):Dynamic {
		var returnVal:Dynamic = LuaUtils.Function_Continue;
		if(args == null) args = [];
		if(exclusions == null) exclusions = [];
		if(excludeValues == null) excludeValues = [LuaUtils.Function_Continue];

		var result:Dynamic = callOnLuas(funcToCall, args, ignoreStops, exclusions, excludeValues);
		if(result == null || excludeValues.contains(result)) result = callOnHScript(funcToCall, args, ignoreStops, exclusions, excludeValues);
		return result;
	}

	public function callOnLuas(funcToCall:String, args:Array<Dynamic> = null, ignoreStops = false, exclusions:Array<String> = null, excludeValues:Array<Dynamic> = null):Dynamic {
		var returnVal:Dynamic = LuaUtils.Function_Continue;
		#if LUA_ALLOWED
		if(args == null) args = [];
		if(exclusions == null) exclusions = [];
		if(excludeValues == null) excludeValues = [LuaUtils.Function_Continue];

		var arr:Array<FunkinLua> = [];
		for (script in luaArray)
		{
			if(script.closed)
			{
				arr.push(script);
				continue;
			}

			if(exclusions.contains(script.scriptName))
				continue;

			var myValue:Dynamic = script.call(funcToCall, args);
			if((myValue == LuaUtils.Function_StopLua || myValue == LuaUtils.Function_StopAll) && !excludeValues.contains(myValue) && !ignoreStops)
			{
				returnVal = myValue;
				break;
			}

			if(myValue != null && !excludeValues.contains(myValue))
				returnVal = myValue;

			if(script.closed) arr.push(script);
		}

		if(arr.length > 0)
			for (script in arr)
				luaArray.remove(script);
		#end
		return returnVal;
	}

	public function callOnHScript(funcToCall:String, args:Array<Dynamic> = null, ?ignoreStops:Bool = false, exclusions:Array<String> = null, excludeValues:Array<Dynamic> = null):Dynamic {
		var returnVal:Dynamic = LuaUtils.Function_Continue;

		#if HSCRIPT_ALLOWED
		if(exclusions == null) exclusions = new Array();
		if(excludeValues == null) excludeValues = new Array();
		excludeValues.push(LuaUtils.Function_Continue);

		var len:Int = hscriptArray.length;
		if (len < 1)
			return returnVal;

		for(script in hscriptArray)
		{
			@:privateAccess
			if(script == null || !script.exists(funcToCall) || exclusions.contains(script.origin))
				continue;

			var callValue = script.call(funcToCall, args);
			if(callValue != null)
			{
				var myValue:Dynamic = callValue.returnValue;

				if((myValue == LuaUtils.Function_StopHScript || myValue == LuaUtils.Function_StopAll) && !excludeValues.contains(myValue) && !ignoreStops)
				{
					returnVal = myValue;
					break;
				}

				if(myValue != null && !excludeValues.contains(myValue))
					returnVal = myValue;
			}
		}
		#end

		return returnVal;
	}

	public function setOnScripts(variable:String, arg:Dynamic, exclusions:Array<String> = null) {
		if(exclusions == null) exclusions = [];
		setOnLuas(variable, arg, exclusions);
		setOnHScript(variable, arg, exclusions);
	}

	public function setOnLuas(variable:String, arg:Dynamic, exclusions:Array<String> = null) {
		#if LUA_ALLOWED
		if(exclusions == null) exclusions = [];
		for (script in luaArray) {
			if(exclusions.contains(script.scriptName))
				continue;

			script.set(variable, arg);
		}
		#end
	}

	public function setOnHScript(variable:String, arg:Dynamic, exclusions:Array<String> = null) {
		#if HSCRIPT_ALLOWED
		if(exclusions == null) exclusions = [];
		for (script in hscriptArray) {
			if(exclusions.contains(script.origin))
				continue;

			script.set(variable, arg);
		}
		#end
	}

	function strumPlayAnim(isDad:Bool, id:Int, time:Float) {
		var spr:StrumNote = null;
		if(isDad) {
			spr = opponentStrums.members[id];
		} else {
			spr = playerStrums.members[id];
		}

		if(spr != null) {
			spr.playAnim('confirm', true);
			spr.resetAnim = time;
		}
	}

	public var ratingName:String = '?';
	public var ratingPercent:Float;
	public var ratingFC:String;
	public function RecalculateRating(badHit:Bool = false, scoreBop:Bool = true) {
		setOnScripts('score', songScore);
		setOnScripts('misses', songMisses);
		setOnScripts('hits', songHits);
		setOnScripts('combo', combo);

		var ret:Dynamic = callOnScripts('onRecalculateRating', null, true);
		if(ret != LuaUtils.Function_Stop)
		{
			ratingName = '?';
			if(totalPlayed != 0) //Prevent divide by 0
			{
				// Rating Percent
				ratingPercent = Math.min(1, Math.max(0, totalNotesHit / totalPlayed));
				//trace((totalNotesHit / totalPlayed) + ', Total: ' + totalPlayed + ', notes hit: ' + totalNotesHit);

				// Rating Name
				ratingName = ratingStuff[ratingStuff.length-1][0]; //Uses last string
				if(ratingPercent < 1)
					for (i in 0...ratingStuff.length-1)
						if(ratingPercent < ratingStuff[i][1])
						{
							ratingName = ratingStuff[i][0];
							break;
						}
			}
			fullComboFunction();
		}
		setOnScripts('rating', ratingPercent);
		setOnScripts('ratingName', ratingName);
		setOnScripts('ratingFC', ratingFC);
		setOnScripts('totalPlayed', totalPlayed);
		setOnScripts('totalNotesHit', totalNotesHit);
		updateScore(badHit, scoreBop); // score will only update after rating is calculated, if it's a badHit, it shouldn't bounce
	}

	#if ACHIEVEMENTS_ALLOWED
	private function checkForAchievement(achievesToCheck:Array<String> = null)
	{
		if(chartingMode) return;

		var usedPractice:Bool = (ClientPrefs.getGameplaySetting('practice') || ClientPrefs.getGameplaySetting('botplay'));
		if(cpuControlled) return;

		for (name in achievesToCheck) {
			if(!Achievements.exists(name)) continue;

			var unlock:Bool = false;
			if (name != WeekData.getWeekFileName() + '_nomiss') // common achievements
			{
				switch(name)
				{
					case 'ur_bad':
						unlock = (ratingPercent < 0.2 && !practiceMode);

					case 'ur_good':
						unlock = (ratingPercent >= 1 && !usedPractice);

					case 'oversinging':
						unlock = (boyfriend.holdTimer >= 10 && !usedPractice);

					case 'hype':
						unlock = (!boyfriendIdled && !usedPractice);

					case 'two_keys':
						unlock = (!usedPractice && keysPressed.length <= 2);

					case 'toastie':
						unlock = (ClientPrefs.data.gpuCaching == 'disabled' && !ClientPrefs.data.shaders && ClientPrefs.data.lowQuality && !ClientPrefs.data.antialiasing);

					#if BASE_GAME_FILES
					case 'debugger':
						unlock = (songName == 'test' && !usedPractice);
					#end
				}
			}
			else // any FC achievements, name should be "weekFileName_nomiss", e.g: "week3_nomiss";
			{
				if(isStoryMode && campaignMisses + songMisses < 1 && Difficulty.getString().toUpperCase() == 'HARD'
					&& storyPlaylist.length <= 1 && !changedDifficulty && !usedPractice)
					unlock = true;
			}

			if(unlock) Achievements.unlock(name);
		}
	}
	#end

	#if (!flash && sys)
	public var runtimeShaders:Map<String, Array<String>> = new Map<String, Array<String>>();
	#end
	public function createRuntimeShader(shaderName:String):ErrorHandledRuntimeShader
	{
		#if (!flash && sys)
		if(!ClientPrefs.data.shaders) return new ErrorHandledRuntimeShader(shaderName);

		if(!runtimeShaders.exists(shaderName) && !initLuaShader(shaderName))
		{
			FlxG.log.warn('Shader $shaderName is missing!');
			return new ErrorHandledRuntimeShader(shaderName);
		}

		var arr:Array<String> = runtimeShaders.get(shaderName);
		return new ErrorHandledRuntimeShader(shaderName, arr[0], arr[1]);
		#else
		FlxG.log.warn("Platform unsupported for Runtime Shaders!");
		return null;
		#end
	}

	public function initLuaShader(name:String, ?glslon:Int = 120)
	{
		if(!ClientPrefs.data.shaders) return false;

		#if (!flash && sys)
		if(runtimeShaders.exists(name))
		{
			FlxG.log.warn('Shader $name was already initialized!');
			return true;
		}

		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'shaders/'))
		{
			var frag:String = folder + name + '.frag';
			var vert:String = folder + name + '.vert';
			var found:Bool = false;
			if(FileSystem.exists(frag))
			{
				frag = File.getContent(frag);
				found = true;
			}
			else frag = null;

			if(FileSystem.exists(vert))
			{
				vert = File.getContent(vert);
				found = true;
			}
			else vert = null;

			if(found)
			{
				runtimeShaders.set(name, [frag, vert]);
				//trace('Found shader $name!');
				return true;
			}
		}
			#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
			addTextToDebug('Missing shader $name .frag AND .vert files!', FlxColor.RED);
			#else
			FlxG.log.warn('Missing shader $name .frag AND .vert files!');
			#end
		#else
		FlxG.log.warn('This platform doesn\'t support Runtime Shaders!');
		#end
		return false;
	}

	function createModInfoBox():Void
	{
		if (SONG == null) return;
		
		// 获取对手颜色
		var opponentColor:FlxColor;
		
		if (dad != null && dad.healthColorArray != null && dad.healthColorArray.length >= 3)
		{
			// 使用 dad 的血条颜色
			opponentColor = FlxColor.fromRGB(
				dad.healthColorArray[0],
				dad.healthColorArray[1],
				dad.healthColorArray[2]
			);
			//trace('Using dad color: R=${dad.healthColorArray[0]}, G=${dad.healthColorArray[1]}, B=${dad.healthColorArray[2]}');
		}
		else
		{
			// 默认颜色
			opponentColor = FlxColor.fromString('#7E1C4A');
			//trace('Using default color for info box');
		}
		
		// 创建 ModInfoBox
		modInfoBox = new ModInfoBox(SONG.song, opponentColor);
		
		// 只有需要显示时才添加到舞台
		if (modInfoBox.shouldDisplay)
		{
			modInfoBox.cameras = [camOther];
			add(modInfoBox);
			//trace('ModInfoBox created for song: ${SONG.song}');
		}
		else
		{
			modInfoBox = null; // 如果不显示，设为 null
			//trace('No ModInfoBox for song: ${SONG.song}');
		}
	}

	/**
	 * 获取UI文件夹路径和抗锯齿设置
	 */
	private function getUIFolderInfo():{folder:String, antialias:Bool}
	{
		return JudgementPopup.getUIFolderInfo(stageUI, isPixelStage);
	}

	/**
	 * 处理Forever套系的特殊逻辑
	 * @return 返回要使用的评级图片名称和是否使用金色数字
	 */
	private function processForeverUILogic(daRating:Rating, noteDiff:Float, rawNoteDiff:Float):{imageName:String, useGoldenNumbers:Bool}
	{
		return JudgementPopup.resolveRating(daRating, ratingFC, noteDiff, rawNoteDiff);
	}

	/**
	 * 根据场景设置velocity
	 */
	private function applyStageVelocity(sprite:FlxSprite, multiplier:Float = 1.0):Void
	{
		JudgementPopup.applyStageVelocity(sprite, SONG.stage, playbackRate, multiplier);
	}

  // 预创建池对象：四个池共用 comboGroup（都是裸 FlxSprite），一次预热 maxPoolSize 个即可
    private function precreatePoolObjects():Void {
        if (maxPoolSize <= 0 || !ClientPrefs.data.comboStacking) return;

        for (i in 0...maxPoolSize) {
            var spr = comboGroup.recycle(FlxSprite, makePooledSprite);
            spr.cameras = comboGroup.cameras; // recycle 不走 preAdd，需手动同步相机
            spr.kill();                       // kill 后留在组里，等待被 recycle 复用
        }

        poolsWarmed = true;
    }

	// ============ 模式判定（唯一入口，调用方不要再自己拼字符串比较） ============
	// opponentMode 存的是 PlayMode，赋值时自动归一化（旧存档的 bool / 空值都能兜住）

	function set_opponentMode(value:PlayMode):PlayMode
	{
		return opponentMode = PlayMode.normalize(value);
	}

	public function isPlayerMode():Bool
		return opponentMode.isPlayer();

	public function isOpponentMode():Bool
		return opponentMode.isOpponent();

	public function isCoopMode():Bool
		return opponentMode.isCoop();

	public function isSplitCoopMode():Bool
		return opponentMode.isSplitCoop();

	/** 该侧（mustPress）是否由玩家操作；keyBindIndex 0 = 玩家侧、1 = 对手侧（coop 用） */
	public function sideIsHuman(mustPress:Bool, keyBindIndex:Int = -1):Bool
		return opponentMode.sideIsHuman(mustPress, keyBindIndex);

	// middlescroll 是否真正生效。coop 两侧都由人类操作，没有理由只把一侧居中 → 静默失效。
	public function middleScrollActive():Bool
	{
		return ClientPrefs.data.middleScroll && !isCoopMode();
	}

	// 该 strum 组是否为 CPU 自动演奏（非人类操作）的一侧。player: 0 = opponentStrums, 1 = playerStrums
	public function strumGroupIsCpuSide(player:Int):Bool
	{
		return !sideIsHuman(player == 1);
	}

	// 该 note 是否属于 CPU 自动演奏（非人类操作）的一侧
	public function noteIsCpuSide(note:Note):Bool
	{
		return note != null && !noteIsHuman(note);
	}

	// 血条 setter：结构照搬 PE 1.0.4（(default, set) → setter 内 health = value 写的是 backing field，
	// 不会递归）。唯一新增：split coop 下图标帧交给各自 side 的双血条决定，避免被总血条覆盖。
	function set_health(value:Float):Float // You can alter how icon animations work here
	{
		value = FlxMath.roundDecimal(value, 5); //Fix Float imprecision
		if(!iconsAnimations || healthBar == null || !healthBar.enabled || healthBar.valueFunction == null)
		{
			health = value;
			return health;
		}

		// update health bar
		health = value;
		var newPercent:Null<Float> = FlxMath.remapToRange(FlxMath.bound(healthBar.valueFunction(), healthBar.bounds.min, healthBar.bounds.max), healthBar.bounds.min, healthBar.bounds.max, 0, 100);
		healthBar.percent = (newPercent != null ? newPercent : 0);

		if (isSplitCoopMode())
		{
			refreshSplitCoopIconFrames();
			return health;
		}

		if (isOpponentMode())
		{
			iconP1.animation.curAnim.curFrame = (healthBar.percent > 80) ? 1 : 0; //If health is under 20%, change player icon to frame 1 (losing icon), otherwise, frame 0 (normal)
			iconP2.animation.curAnim.curFrame = (healthBar.percent < 20) ? 1 : 0; //If health is over 80%, change opponent icon to frame 1 (losing icon), otherwise, frame 0 (normal)
		}
		else
		{
			iconP1.animation.curAnim.curFrame = (healthBar.percent < 20) ? 1 : 0; //If health is under 20%, change player icon to frame 1 (losing icon), otherwise, frame 0 (normal)
			iconP2.animation.curAnim.curFrame = (healthBar.percent > 80) ? 1 : 0; //If health is over 80%, change opponent icon to frame 1 (losing icon), otherwise, frame 0 (normal)
		}
		return health;
	}

	/**
	 * split coop 的每侧 HUD 血量（0~2，与 health 同尺度）。
	 * 只做显示：clamp 到 0~2，见底也不触发任何死亡逻辑 —— 死亡只认原版 health。
	 */
	private function addSideHealth(side:String, amount:Float):Void
	{
		if (side == "player")
		{
			playerHealth = FlxMath.bound(playerHealth + amount, 0, 2);
			if (healthBarP1 != null)
			{
				var p1:Null<Float> = FlxMath.remapToRange(playerHealth, healthBarP1.bounds.min, healthBarP1.bounds.max, 0, 100);
				healthBarP1.percent = (p1 != null ? p1 : 0);
			}
		}
		else
		{
			opponentHealth = FlxMath.bound(opponentHealth + amount, 0, 2);
			if (healthBarP2 != null)
			{
				var p2:Null<Float> = FlxMath.remapToRange(opponentHealth, healthBarP2.bounds.min, healthBarP2.bounds.max, 0, 100);
				healthBarP2.percent = (p2 != null ? p2 : 0);
			}
		}

		refreshSplitCoopIconFrames();
	}

	private function refreshSplitCoopIconFrames():Void
	{
		if (iconP1 != null && iconP2 != null && healthBarP1 != null && healthBarP2 != null)
		{
			if (iconP1.animation.curAnim != null)
				iconP1.animation.curAnim.curFrame = (healthBarP1.percent < 20) ? 1 : 0;
			if (iconP2.animation.curAnim != null)
				iconP2.animation.curAnim.curFrame = (healthBarP2.percent < 20) ? 1 : 0;
		}
	}

	private function getSideHealthColor(side:String):FlxColor
	{
		return (side == "opponent") ? getOpponentHealthColor() : FlxColor.fromRGB(boyfriend.healthColorArray[0], boyfriend.healthColorArray[1], boyfriend.healthColorArray[2]);
	}

	private function getSideCombo(side:String):Int
	{
		return (side == "opponent") ? opponentCombo : playerCombo;
	}

	private function getSideHighestCombo(side:String):Int
	{
		return (side == "opponent") ? opponentHighestCombo : playerHighestCombo;
	}

	private function getSideTotalHits(side:String):Int
	{
		return (side == "opponent") ? opponentSongHits : playerSongHits;
	}

	private function getSideMisses(side:String):Int
	{
		return (side == "opponent") ? opponentSongMisses : playerSongMisses;
	}

	private function getSideRatingsData(side:String):Array<Rating>
	{
		return (side == "opponent") ? opponentRatingsData : playerRatingsData;
	}

	/** 该 note 是否由玩家操作（Note / 外部对象也用它，别再各自抄一份模式判断） */
	public function noteIsHuman(note:Note, keyBindIndex:Int = -1):Bool
	{
		if (note == null) return false;
		return sideIsHuman(note.mustPress, keyBindIndex);
	}

	private function noteShouldUseOpponentSide(note:Note):Bool
	{
		return !note.mustPress;
	}

	private function getMissedSide(note:Note):String
	{
		if (note == null)
			return "player";
		return getSideFromNote(note);
	}

	private function muteVoiceForSide(note:Note):Void
	{
		var side:String = getMissedSide(note);
		if (side == "player")
		{
			if (vocals != null) vocals.volume = 0;
		}
		else
		{
			if (opponentVocals != null) opponentVocals.volume = 0;
		}
	}

	private function restoreVoiceForSide(note:Note):Void
	{
		var side:String = getMissedSide(note);
		if (side == "player")
		{
			if (vocals != null) vocals.volume = 1;
		}
		else
		{
			if (opponentVocals != null) opponentVocals.volume = 1;
		}
	}

	private function getSideFromNote(note:Note):String
	{
		return noteShouldUseOpponentSide(note) ? "opponent" : "player";
	}

	private function getSideHitErrorBar(note:Note):HitErrorBar
	{
		if (!isSplitCoopMode()) return hitErrorBar;
		return noteShouldUseOpponentSide(note) ? (hitErrorBarOpponent != null ? hitErrorBarOpponent : hitErrorBar) : (hitErrorBarPlayer != null ? hitErrorBarPlayer : hitErrorBar);
	}

	private function getRatingIndexByName(name:String, ratings:Array<Rating>):Int
	{
		for (i in 0...ratings.length)
			if (ratings[i].name == name)
				return i;
		return -1;
	}

	/**
	 * 对手模式下是否把两套命中回调名对调。
	 * 关（默认）：回调跟随"谁在打"——人类命中发 goodNoteHit，CPU 命中发 opponentNoteHit。
	 * 开：回调跟随 note 所属侧——人类打 dad 的 note 发 opponentNoteHit，CPU 打 BF 的 note 发 goodNoteHit。
	 * 只换脚本 / 舞台回调名，计分、血量、combo、角色动画一律不受影响。
	 */
	public function shouldSwapHitCallbacks():Bool
	{
		return isOpponentMode() && ClientPrefs.data.swapNoteHitCallbacks;
	}

	/** 玩家打的是对手侧时（opponent / coop），要补发对手侧的 note 事件 */
	private function shouldFireOpponentEvents(note:Note):Bool
	{
		// 开了回调交换时，goodNoteHit 自己就派发了 opponentNoteHit*，不能再补发一次
		return !note.mustPress && !isPlayerMode() && !shouldSwapHitCallbacks();
	}

	private function triggerOpponentEventsForHumanHit(note:Note):Void
	{
		var result:Dynamic = callOnLuas('opponentNoteHitPre', [notes.members.indexOf(note), Math.abs(note.noteData), note.noteType, note.isSustainNote]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll)
			result = callOnHScript('opponentNoteHitPre', [note]);

		if(result == LuaUtils.Function_Stop) return;

		note.hitByOpponent = true;
		if (note.isSustainNote && noteHoldCover != null)
		{
			if (noteShouldUseOpponentSide(note))
				noteHoldCover.onOpponentNoteHit(Std.int(Math.abs(note.noteData)), note.isSustainNote, note);
			else
				noteHoldCover.onPlayerNoteHit(Std.int(Math.abs(note.noteData)), note.isSustainNote, note);
		}

		stagesFunc(function(stage:BaseStage) stage.opponentNoteHit(note));
		var result2:Dynamic = callOnLuas('opponentNoteHit', [notes.members.indexOf(note), Math.abs(note.noteData), note.noteType, note.isSustainNote]);
		if(result2 != LuaUtils.Function_Stop && result2 != LuaUtils.Function_StopHScript && result2 != LuaUtils.Function_StopAll)
			callOnHScript('opponentNoteHit', [note]);
	}

	/**
	* 回放系统专用 - 应用录制的按键输入
	* 使用与正常按键处理相同的逻辑
	*/
	public function replayApplyInput(frameTime:Float, pressLanes:Array<Int>, releaseLanes:Array<Int>, heldLanes:Array<Bool>):Void
	{
		if (cpuControlled || paused || inCutscene || !generatedMusic || endingSong || boyfriend.stunned) return;
		if (!inReplay && !loadRep) return; // 只在回放模式下工作
		
		var originalSongPos:Float = Conductor.songPosition;

		// 处理长按 (Hold) - 使用与 keysCheck 相同的逻辑
		if (heldLanes != null && startedCountdown && !boyfriend.stunned) {
			var len:Int = notes.length;
			var i:Int = 0;
			while (i < len) {
				var daNote:Note = cast notes.members[i];
				if (daNote != null && daNote.exists && daNote.alive) {
					var canHit:Bool = (daNote != null && !strumsBlocked[daNote.noteData] && daNote.canBeHit
						&& noteIsHuman(daNote) && !daNote.tooLate && !daNote.wasGoodHit && !daNote.blockHit);
					
					if (guitarHeroSustains)
						canHit = canHit && daNote.parent != null && daNote.parent.wasGoodHit;
					
					if (canHit && daNote.isSustainNote) {
						var released:Bool = !heldLanes[daNote.noteData];
						if (!released) {
							// 使用录制的时间差
							var diff:Float = frameTime - daNote.strumTime + ClientPrefs.data.ratingOffset;
							goodNoteHit(daNote, diff);
						}
					}
				}
				i++;
			}
		}
	}

	/**
	* 辅助方法：查找指定键位和时间点可以击打的Note
	*/
	private function findNoteToHit(lane:Int, frameTime:Float):Note
	{
		var bestNote:Note = null;
		var i:Int = 0;
		while (i < notes.length) {
			var n:Note = notes.members[i];
			if (n != null && n.exists && n.alive) {
				var tooLateAt:Bool = n.strumTime < frameTime - Conductor.safeZoneOffset && !n.wasGoodHit;
				var canBeHitAt:Bool = (n.strumTime > frameTime - (Conductor.safeZoneOffset * n.lateHitMult)
					&& n.strumTime < frameTime + (Conductor.safeZoneOffset * n.earlyHitMult));
				
				if (strumsBlocked[n.noteData] != true
					&& noteIsHuman(n)
					&& canBeHitAt
					&& !tooLateAt
					&& !n.wasGoodHit
					&& !n.blockHit
					&& !n.isSustainNote
					&& n.noteData == lane)
				{
					if (bestNote == null || n.strumTime < bestNote.strumTime) {
						bestNote = n;
					}
				}
			}
			i++;
		}
		return bestNote;
	}

}
