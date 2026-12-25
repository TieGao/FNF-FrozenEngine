package backend;

import objects.HitErrorBar;
import flixel.util.FlxSave;
import flixel.input.keyboard.FlxKey;
import flixel.input.gamepad.FlxGamepadInputID;

import states.TitleState;

// Add a variable here and it will get automatically saved
@:structInit class SaveVariables {
	// Mobile and Mobile Controls Releated [Psych Engine Mobile 1.0.4 OG]
	public var extraButtons:String = "NONE"; // mobile extra button option
	public var hitboxPos:Bool = true; // hitbox extra button position option
	public var dynamicColors:Bool = true; // yes cause its cool -Karim
	public var controlsAlpha:Float = defaultControlsAlpha();
	public var screensaver:Bool = false;
	public var wideScreen:Bool = false;
	public var hitboxType:String = "Gradient";
	public var popUpRating:Bool = true;
	public var vsync:Bool = false;
	public var gameOverVibration:Bool = false;
	public var fpsRework:Bool = false;
	//PE 1.0.4 OG
	public var downScroll:Bool = false;
	public var middleScroll:Bool = false;
	// 长条（sustain）绘制在 strum 判定键下方，而不是盖在它上面（参考 NF / Forever Engine）
	public var sustainBehindStrums:Bool = false;
	// 多K(>4键)居中时是否仍按K数缩小音符；false = 保持 4K 尺寸、整条音轨等比加宽（仍居中）
	public var centerMultiKeyScale:Bool = true;
	public var opponentStrums:Bool = true;
	public var showFPS:Bool = true;
	public var flashing:Bool = true;
	public var autoPause:Bool = true;
	public var antialiasing:Bool = true;
	public var noteSkin:String = 'Default';
	public var splashSkin:String = 'Psych';
	public var holdCoverSkin:String = 'Default';//FE
	public var customUI:String = 'Default';
	public var forceNumberColor:Bool = false;
	public var noteAlpha:Float = 0.9;
	public var splashAlpha:Float = 0.8;//FE
	public var holdcoverAlpha:Float = 0.8;//FE
	public var lowQuality:Bool = false;
	public var shaders:Bool = true;
	/**
	 * GPU 贴图缓存（Raltyro 的 GPU Caching），三态：
	 *   disabled = 只用内存，CPU 像素常驻；
	 *   auto     = 加载时只把像素标记为不可读，首次绘制上传后由 openfl 丢 CPU 副本；
	 *   full     = 加载时立刻上传成纹理并丢掉 CPU 副本（NovaFlare 式，最省内存，显存小的卡慎用）。
	 */
	public var gpuCaching:String = 'disabled';

	public var preloadTextureToVRAM:String = 'auto';
	public var keepSongAssetsOnFreeplay:Bool = true; //打完歌回到 Freeplay 时**不立刻**清理贴图缓存。
	/**
	 * BF 用旧 sparrow 美术（`characters/bf-legacy.json`）。
	 * 默认 false = V-Slice 分尸图版；部分 mod 的舞台 / 脚本按老 BF 图集写，关掉这项能兜底。
	 * 只影响引擎内置的 `bf`，mod 自带 characters/bf.json 时不会被顶掉（见 Character.changeCharacter）。
	 */
	public var legacyBF:Bool = false;
	public var framerate:Int = 60;
	public var updaterate:Int = 60; // 已废弃：TPS/FPS 拆分在本引擎无效（fixedTimestep = false），仅保留存档兼容
	public var unlimitedFPS:Bool = false;
	public var devideDrawAndUpdate:Bool = false; // 已废弃：同上，选项已注释，字段留着读旧存档不报错
	// 闲置节能（FPS 减速器）：无输入一段时间后压低帧率省电，逻辑见 backend.IdleFPSManager
	public var idleFPSReducer:Bool = true;
	public var idleFPSTime:Int = 60;   // 触发闲置的秒数（10~600）
	public var idleFPSValue:Int = 15;  // 节能模式的帧率上限（5~60）
	public var camZooms:Bool = true;
	public var hideHud:Bool = false;
	// 游戏内 HUD / Lua 文本是否跟随语言字体（默认否，见 backend.GameFont）
	public var gameFontFollowLanguage:Bool = false;
	// HUD 文本是否使用译文；开启「游戏内字体跟随语言」时自动视为开启（见 backend.GameFont.usesTranslations）
	public var hudTranslations:Bool = false;
	public var showMS:Bool = true;
	public var oldFreeplay:Bool = false;
	public var skipDeath:Bool = false;
	public var noteOffset:Int = 0;
	// 在 ClientPrefs.hx 的 SaveVariables 中
	public var arrowRGB:Array<Array<FlxColor>> = [
		[0xFFC24B99, 0xFFFFFFFF, 0xFF3C1F56], // 0 - 左
		[0xFF00FFFF, 0xFFFFFFFF, 0xFF1542B7], // 1 - 下
		[0xFF12FA05, 0xFFFFFFFF, 0xFF0A4447], // 2 - 上
		[0xFFF9393F, 0xFFFFFFFF, 0xFF651038], // 3 - 右
		// 多K额外颜色 (4-15)
		[0xFFFF8C00, 0xFFFFFFFF, 0xFF4A2800], // 4 - 橙色
		[0xFFFF00FF, 0xFFFFFFFF, 0xFF4A004A], // 5 - 品红
		[0xFFFFD700, 0xFFFFFFFF, 0xFF4A3F00], // 6 - 金色
		[0xFF00FF7F, 0xFFFFFFFF, 0xFF004A25], // 7 - 春绿
		[0xFF8B00FF, 0xFFFFFFFF, 0xFF29004A], // 8 - 紫色
		[0xFFFF4500, 0xFFFFFFFF, 0xFF4A1400], // 9 - 橙红
		[0xFF00CED1, 0xFFFFFFFF, 0xFF003E3F], // 10 - 深天蓝
		[0xFFFF1493, 0xFFFFFFFF, 0xFF4A062C], // 11 - 深粉
		[0xFFFFFF00, 0xFFFFFFFF, 0xFF4A4A00], // 12 - 黄色
		[0xFF7FFF00, 0xFFFFFFFF, 0xFF264A00], // 13 - 亮绿
		[0xFF1E90FF, 0xFFFFFFFF, 0xFF092B4A], // 14 - 道奇蓝
		[0xFFFF6EB4, 0xFFFFFFFF, 0xFF4A2136]  // 15 - 热粉
	];
	public var arrowRGBPixel:Array<Array<FlxColor>> = [
		// 4K 基础颜色 (像素风格 - 更鲜艳/亮眼)
		[0xFFE276FF, 0xFFFFF9FF, 0xFF60008D], // 0 - 左 (紫色)
		[0xFF3DCAFF, 0xFFF4FFFF, 0xFF003060], // 1 - 下 (蓝色)
		[0xFF71E300, 0xFFF6FFE6, 0xFF003100], // 2 - 上 (绿色)
		[0xFFFF884E, 0xFFFFFAF5, 0xFF6C0000], // 3 - 右 (红色)
		[0xFFFFA500, 0xFFFFF5E6, 0xFF4A2F00], // 4 - 橙色
		[0xFFFF6B9D, 0xFFFFF0F5, 0xFF4A001F], // 5 - 粉色
		[0xFF00E5FF, 0xFFF0FFFF, 0xFF00454A], // 6 - 青色
		[0xFFB8FF00, 0xFFF5FFE6, 0xFF354A00], // 7 - 黄绿
		[0xFFFF00D4, 0xFFFFF0FC, 0xFF4A003D], // 8 - 洋红
		[0xFF4DD0FF, 0xFFF0FAFF, 0xFF00334A], // 9 - 天蓝
		[0xFFFFD740, 0xFFFFFCF0, 0xFF4A3C00], // 10 - 金色
		[0xFF69F0AE, 0xFFF0FFF5, 0xFF004A25], // 11 - 薄荷
		[0xFFD9A0FF, 0xFFFCF0FF, 0xFF3D004A], // 12 - 薰衣草
		[0xFFFF8A80, 0xFFFFF5F5, 0xFF4A1A00], // 13 - 珊瑚
		[0xFF80D8A0, 0xFFF0FFF5, 0xFF004A2F], // 14 - 翡翠
		[0xFFFF80B0, 0xFFFFF0F5, 0xFF4A0020], // 15 - 玫瑰
	];

	// 旧版（legacy）音符贴图的 HSV 着色参数，[轨道][hue(-180~180), saturation(-100~100), brightness(-100~100)]。
	// 只有被判定为 legacy 的音符贴图才会用到（见 backend.NoteSkinStyle / shaders.NoteHSV）；
	// 全 0 = 不改色，连 shader 都不挂。
	public var arrowHSV:Array<Array<Int>> = [
		[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0],
		[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0],
		[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0],
		[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]
	];

	public var ghostTapping:Bool = true;
	// 对手模式专用：脚本 / 舞台回调名跟随 note 所属侧（打 dad 的 note 发 opponentNoteHit），
	// 而不是跟随"谁在打"。只换回调名，计分 / 血量 / 动画不受影响。
	public var swapNoteHitCallbacks:Bool = false;
	public var timeBarType:String = 'Time Left';
	public var scoreZoom:Bool = true;
	public var Counter:Bool = true;
	public var noReset:Bool = false;
	public var healthBarAlpha:Float = 1;
	public var hitsoundVolume:Float = 0;
	public var hitsound:String = 'hitsound';
	public var pauseMusic:String = 'Tea Time';
	public var checkForUpdates:Bool = true;
	/**
	 * 更新通道，决定能收到哪一档更新：
	 *  - `major`   跨 0.x.0（大版本），收一切正式版 / 热修
	 *  - `minor`   只在同一 0.x 内（小版本），不跨大版本
	 *  - `patch`   只收当前 0.x.x 下的 hotfix / coldfix
	 *  - `preview` 大版本 + 预览版（pre-release）
	 */
	public var updateChannel:String = 'major';
	/** 点更新提示条时的行为：`announcement` = 先看公告面板，`browser` = 直接开下载页。 */
	public var updateClickAction:String = 'announcement';
	/**
	 * 已经点过「跳过」的更新公告 key（`engine:<版本>` / `pack:<包路径>:<版本>`）。
	 * 同一条公告只烦玩家一次；换版本 key 变了，自然会重新提示。
	 */
	public var skippedUpdateAnnouncements:Array<String> = [];
	public var comboStacking:Bool = true;
	/**
	 * 判定弹窗（rating / combo / 数字 / 毫秒文本）画在哪：
	 *   'UI'           → camHUD，固定在屏幕上（原版行为）
	 *   'BF' / 'GF'    → camGame，跟随角色世界中点
	 *   'Stage'        → camGame，场景中心（PE 0.4.2 的 FlxG.width * 0.55 + 屏幕中线）
	 */
	public var judgementPopupPos:String = 'UI';

	/**
	 * 判定方式（命中时刻与判定线的时间差从哪里取）：
	 *   'Vanilla' → 原版口径：note.strumTime 与逐帧插值的 Conductor.songPosition 之差（默认，行为不变）
	 *   'YAxis'   → 视觉口径：note 精灵当前 y 与对应 StrumNote 判定线的偏差，按滚动速度换算回毫秒
	 *   'Hybrid'  → 两套都算；评级档位不一致时以 Vanilla 为准（档位一致时才采用 Y 轴数值）
	 */
	public var judgementMode:String = 'Vanilla';

	// 同屏数量限制：0 或 100 表示不限制
	public var maxNoteSplashes:Int = 8;     // 每条轨道同时存活的 note splash 上限
	public var maxJudgementPopups:Int = 15; // 同屏判定弹窗组数上限

	//FE Options
	public var centerPause:Bool = false;
	public var coolBackdrop:Bool = true;
	public var customColor:Bool = true;
	public var healthText:Bool = true;
	public var ImpStory:Bool = false;
	public var freeplayspace:Bool = false;
	/**
	 * Freeplay 主背景（menuDesat）切模组文件夹时的过渡特效：
	 *   'fade'   → 旧图快照压在新图之上淡出，快照层自带一次 BlurFilter 失焦（默认）
	 *   'mosaic' → 先用 MosaicEffect 糊成马赛克再换图
	 * 两个分支都在 FreeplayState.changeBackground() 里，改这个值即可互换。
	 */
	public var freeplayBgTransition:String = 'fade';
	public var saveFreeplayCache:Bool = true;
	/**
	 * Freeplay 的谱面信息解析放到后台线程。
	 *
	 * 桌面默认开：曲库上千份谱面时，转化全塞主线程会把 240fps 压到 70 多；
	 * 丢给 worker 后帧率和推条速度可以同时保住（实测 770 档从 9s 降到约 5s，且不掉帧）。
	 * 失败兜底：3 秒超时自动降级为同步解析，本会话不再派新任务，所以最坏情况只是「回到旧行为」。
	 *
	 * 移动端默认关：这套只在桌面验证过，后台持续 CPU 在手机上还要考虑发热与耗电。
	 * 开关只影响普通谱面；自定义谱面走转换器，仍留在主线程。
	 */
	#if desktop
	public var freeplayThreadedParse:Bool = true;
	#else
	public var freeplayThreadedParse:Bool = false;
	#end
	public var globalspace:Bool = false;
	public var cardGlow:Bool = true; // 新增：在 Freeplay 卡片下显示呼吸发光
	public var freeplayModFolder:Bool = true; // 使用模组文件夹管理器隔离歌曲
	/**
	 * Freeplay 上次选择的来源：'vanilla'（原版）/ 'mods'（模组）。
	 * 原版与模组**不混排**，这个值决定进 Freeplay 时打开哪一栏；
	 * 首次进入（freeplaySourceChosen = false）会先弹出来源选择器让玩家选。
	 */
	public var freeplaySource:String = 'all';
	/** 来源的二级细分：vanilla → 内容包资源根（或 '__vanilla_base__'）；mods → 模组目录名；空 = 该来源全部。 */
	public var freeplaySourceSub:String = '';
	/** 上次浏览的模组文件夹（Mods.currentModDirectory）；启动 Mods.loadTopMod() 之后用它恢复。 */
	public var freeplayLastModFolder:String = '';
	/** 是否已经选过来源分类 —— 首次进入 Freeplay 的来源选择引导只弹一次。 */
	public var freeplaySourceChosen:Bool = false;
	/**
	 * Freeplay 列表项（搜索 / 模组选择 / 回放选择）的背景风格。
	 *   'blur'  → FlxFilteredSprite + BlurFilter 柔光面板（默认）
	 *   'win8'  → 直角扁平色块
	 *   'win10' → 实色块 + 顶边高光
	 */
	public var freeplayListStyle:String = 'blur';
	public var scoreScreen:Bool = true;
	public var optionstype:String = 'new';
	public var colorMode:String = 'dark';
	/**
	 * UI 强调色：选中、开关、滑块、徽章、描边等交互态的主色。
	 * 深浅色模式共用同一个值，不再按 colorMode 分两套。
	 */
	public var uiAccent:FlxColor = 0xFF4CC2FF;
	/** 强调色的次要槽位：只用于悬停与轻量反馈 */
	public var uiAccentHover:FlxColor = 0xFF67CBFF;
	/**
	 * 控件主题：决定设置界面里的"按键元素"用哪套风格。
	 *   'auto'  → 跟随界面（Win10 界面用 Win10 控件，Win8 Charm 边栏用 Win8 控件）
	 *   'win10' → 全部用 Win10 风格
	 *   'win8'  → 全部用 Win8 风格
	 */
	public var controlTheme:String = 'auto';
	public var gradientTimeBar:Bool = true;
	public var guideLineAlpha:Float = 0.0;
	// Chart Helper HUD（NPS / BPM / Section / Step）：每项一个开关，整组永远居中
	public var showNPS:Bool = false;
	public var showBPM:Bool = false;
	public var showSection:Bool = false;
	public var showStep:Bool = false;
	// 整组相对屏幕中心的偏移，在 NoteOffsetState 里拖拽调整
	public var chartHelperOffsetX:Int = 0;
	public var chartHelperOffsetY:Int = 0;
	public var modInfoBox:Bool = true;
	public var toolBar:Bool = true;
	public var freeplaySearch:Bool = true;
	/**
	 * Freeplay 搜索的两种形态：
	 *   false → 顶部搜索框只当入口，点开独立的 SearchSubState
	 *   true  → 输入直接过滤 Freeplay 列表本身（不弹窗）
	 */
	public var freeplaySearchInline:Bool = true;
	// Freeplay 右下角补充信息（音乐人 / 谱师 / 游玩次数）
	public var freeplaySongMeta:Bool = true;
	// Freeplay 右侧展示元素开关（默认全开）
	public var freeplayStars:Bool = true;        // 官方星星评级（压在专辑封面上沿）
	public var freeplayAlbumArt:Bool = true;     // 专辑封面（没配角色立绘时顶在右侧同一个槽位）
	public var freeplayDiffCarousel:Bool = true; // 难度方块（右下角可点的难度条）
	// 练习模式 / botplay 是否计入游玩次数（默认不计）
	public var countPracticePlays:Bool = false;
	public var charmPause:Bool = false;
	// 暂停菜单（substates.NewPauseSubState）的动画与输入开关
	public var pauseSkipFadeIn:Bool = false;            // 跳过开场滑入动画
	public var pauseSkipFadeOut:Bool = false;           // 跳过关闭滑出动画
	public var pauseDoubleEnterSkip:Bool = false;       // 关闭动画期间双击 accept 键瞬时关闭
	public var pauseUnlockInputDuringAnim:Bool = false; // 开场动画期间也允许操作
	public var legacyMouseWheelScroll:Bool = false; //是否启用旧版鼠标滚轮行为（滚轮滚动数值选项时改变数值，滚轮滚动选项列表时滚动列表）
	/**
	 * 音符 / 溅射各自一套「体系」三态开关（注意两条互相独立）：
	 *   auto   —— 引擎自己判：皮肤 json → 谱面声明 → 像素甄别，皮肤按"谱面 arrowSkin 优先"取；
	 *   legacy —— 强制旧版：贴图沿用谱面指定的（旧谱通常自带），着色一律走 HSV；
	 *   new    —— 强制新版：忽略谱面的 arrowSkin / splashSkin，改用玩家皮肤，着色一律走 RGB。
	 * 取值见 backend.NoteSkinStyle 的 AUTO / LEGACY / RGB（存的是 'auto' / 'legacy' / 'new'）。
	 */
	public var noteTheme:String = 'auto';
	public var splashTheme:String = 'auto';
	// 特殊音符（Hurt Note、自带贴图的 note type）是否也套 RGB / HSV 着色。
	// 默认关：这类贴图多是烤色图（颜色已经画进图里），着色只会把它改错。
	public var specialNoteShading:Bool = false;
	public var customChartFolder:String = 'custom';
	public var customChartModFolder:String = '';
	public var customChartStage:String = 'audiostage';
	public var customChartPlayer:String = 'bf';
	public var customChartOpponent:String = 'dad';
	public var customChartGirlfriend:String = 'gf';
	public var customChartTrackSplit:Bool = false;
	public var customChartSwapSides:Bool = false;

	public var msInErrorBar:Bool = false; // 是否在误差条上显示ms文本
	public var hitBarBlockCounter:Bool = false; // 是否在误差条每个评级色块下方显示命中计数
	public var pointerType:String = "triangle"; // 误差条指针样式
	
	public var totalPlaytime:Float = 0;        // 累计总时长（秒）
	public var sessionStartTime:Float = 0;     // 本次会话开始时间（毫秒时间戳）

	// 新增统计变量
	public var totalScore:Int = 0;             // 累计总分
	public var totalPlays:Int = 0;             // 总游玩次数
	public var totalSongsCleared:Int = 0;      // 通关歌曲总数（不包括失败）
	public var totalMarvelous:Int = 0;         // 累计 Marvelous 数
	public var totalSicks:Int = 0;             // 累计 Sick 数
	public var totalGoods:Int = 0;             // 累计 Good 数
	public var totalBads:Int = 0;              // 累计 Bad 数
	public var totalShits:Int = 0;             // 累计 Shit 数
	public var totalMisses:Int = 0;            // 累计 Miss 数
	public var highestScore:Int = 0;           // 历史最高分（单首歌曲）
	public var highestCombo:Int = 0;           // 历史最高连击
	public var bestAccuracy:Float = 0;         // 历史最高准确率
	public var perfectClears:Int = 0;          // 完美通关次数（FC/无Miss）
	public var fullComboCount:Int = 0;         // Full Combo 次数
	public var songsByDifficulty:Array<Int> = [0, 0, 0]; // 各难度通关次数 [Easy, Normal, Hard]

	public var gameplaySettings:Map<String, Dynamic> = [
		'scrollspeed' => 1.0,
		'scrolltype' => 'multiplicative', 
		// anyone reading this, amod is multiplicative speed mod, cmod is constant speed mod, and xmod is bpm based speed mod.
		// an amod example would be chartSpeed * multiplier
		// cmod would just be constantSpeed = chartSpeed
		// and xmod basically works by basing the speed on the bpm.
		// iirc (beatsPerSecond * (conductorToNoteDifference / 1000)) * noteSize (110 or something like that depending on it, prolly just use note.height)
		// bps is calculated by bpm / 60
		// oh yeah and you'd have to actually convert the difference to seconds which I already do, because this is based on beats and stuff. but it should work
		// just fine. but I wont implement it because I don't know how you handle sustains and other stuff like that.
		// oh yeah when you calculate the bps divide it by the songSpeed or rate because it wont scroll correctly when speeds exist.
		// -kade
		'songspeed' => 1.0,
		'healthgain' => 1.0,
		'healthloss' => 1.0,
		'instakill' => false,
		'practice' => false,
		'botplay' => false,
		'opponentplay' => 'player',
		'mirrornotes' => false
	];

	public var comboOffset:Array<Int> = [0, 0, 0, 0];
	public var ratingOffset:Int = 0;
	public var marvelousWindow:Float = 22.5;
	// Marvelous 判定开关；关闭后落在 Marvelous 窗口内的命中按 Sick 结算
	public var marvelousEnabled:Bool = true;
	public var sickWindow:Float = 45.0;
	public var goodWindow:Float = 90.0;
	public var badWindow:Float = 135.0;
	public var safeFrames:Float = 10.0;

	public var guitarHeroSustains:Bool = true;
	public var discordRPC:Bool = true;
	public var loadingScreen:Bool = true;
	public var language:String = 'en-US';

	//FE Advanced Options
	public var saveReplays:Bool = true;
	public var replayQuality:Bool = true;
	public var luadebugPrint:Bool = true;
	// 把 trace（命令行）输出同步画到屏幕上，默认关闭
	public var screenLog:Bool = false;
	// 把 trace 同时写进 crash/latest.log
	public var sessionLog:Bool = true;
	// 保留多少份历史会话日志（crash/log_时间戳.log）；0 = 不留、50 = 不限制
	public var sessionLogMax:Int = 30;
	// 崩溃时用全屏蓝屏界面呈现（关 = 保持原生弹窗）
	public var blueScreen:Bool = false;
	// 蓝屏停留秒数，到点自动回标题界面（0 = 只等按键）
	public var blueScreenTime:Int = 15;
	// 屏幕日志单行存活秒数，到点淡出消失
	public var screenLogLifetime:Int = 2;
	// lua 静态解析模式：native（不解析）/ check（只校验语法）/ preload（抽资源预载）
	public var luaScriptParser:String = 'native';

	public var beamparticle:Bool = false;
	public var particleAmount:Int = 1;
	public var particleSpeed:Float = 1.5;
	public var particleTrail:Int = 36;

	public var hitErrorBarVisible:Bool = false;
	public var hitBarLines:Int = 5;
	public var hitBarLineTime:Float = 2.0;
	public var kb:Bool = false;
	public var kbalpha:Float = 1.0;
	public var kbsize:Float = 1.0;
	public var kbOffsetX:Float = 0.0;
	public var kbOffsetY:Float = 0.0;
	public var keyboardAlpha:Float = 1.0;
	public var keyboardBGColor:FlxColor = FlxColor.BLACK;
	// 键位描边色。旧版描边是画白色再乘主体色，等价于"边缘永远等于主体色"，
	// 拆出来之后默认给白色，键盘默认带一圈白边。
	public var keyboardEdgeColor:FlxColor = FlxColor.WHITE;
	// 键雨（TimeDis）颜色。旧版直接复用主体色，默认黑保持原样。
	public var keyboardRainColor:FlxColor = FlxColor.BLACK;
	public var keyboardTextColor:FlxColor = FlxColor.WHITE;
	public var keyboardTimeDisplay:Bool = true;
	public var keyboardTime:Float = 500.0;
	public var hitErrorBarOffsetX:Int = 0;
	public var hitErrorBarOffsetY:Int = 0;
	public var noteSustainsOffset:Float = 0.0;
	public var legacymp:Bool = true;
	public var useSystemCursor:Bool = #if mobile true #else false #end;
	public var showEarlyLate:Bool = true;
	public var showCombo:Bool = false;
	public var forceNoteSkins:Bool = false;
	public var forceSplashSkins:Bool = false;
	public var forceNoteRGB:Bool = false;
	public var blurEffects:Bool = true;
	public var skipResultExitAnim:Bool = false;
	// 游玩期间禁用 hxcpp 的 GC：只关掉分配器的主动回收，堆真不够时仍会回收，不会 OOM
	public var disablePlayStateGC:Bool = false;

	/** 每次场景切换都做一次 full GC（+堆整理）：把已经释放的贴图真正还给系统，代价是切换时可能有几十毫秒停顿。 */
	public var frequentGC:Bool = false;

	/**
	 * 歌曲音轨流式加载：边播边解码，长曲不再整轨 PCM 进内存（Inst+人声通常省 60~90MB/首）。
	 * 只影响游玩 / Freeplay 试听 / 编辑器试玩；谱面编辑器波形仍走整解码（要读 buffer.data）。
	 * lime 没有流式能力时自动退回整轨解码，开关也不显示。
	 */
	public var streamAudio:Bool = true;

	public var songText:Bool = true;
	public var songInfoTextSize:Float = 1.0;
	
	public var showHC:Bool = true;
	public var showCB:Bool = true;
	public var showMiss:Bool = true;
	public var showTNH:Bool = true;

	// 判定计数器布局：left / center / right / split
	public var counterPos:String = 'left';
	// left / center / right 三者共用的微调偏移
	public var counterOffsetX:Int = 0;
	public var counterOffsetY:Int = 0;
	// split 模式顶部块（Total Notes Hit + Combo）独立偏移
	public var counterSplitTopX:Int = 0;
	public var counterSplitTopY:Int = 0;
	// split 模式底部块（5 个 rating）独立偏移
	public var counterSplitBottomX:Int = 0;
	public var counterSplitBottomY:Int = 0;

	public var showEngineVer:Bool = true;
	public var showDifficulty:Bool = true;

	public var relaxAudioNumber:Int = 16;
	public var relaxAudioDisplayQuality:Int = 4;
	public var audioDisplayUpdate:Float = 33.0;
	public var audioGain:Float = 1.5;
	public var transitionType:String = "fade";

	// loading 屏是否用城市插画当背景；关则沿用 funkay 盖板（过渡幕布始终是 funkay，不受此开关影响）
	public var loadingCityBg:Bool = false;
	
	public var renderResolution:Dynamic = "1280x720";
	public var useDpiSettings:Bool = true;
	public var dpiSettingsAsked:Bool = false;
	public var showStage:Bool = true;

	public var showOS:Bool = false; // show os in fps counter
	public var showTPS:Bool = false;
	public var showMEMPeak:Bool = false;
	public var showApi:Bool = false;
	public var showState:Bool = false; // show current state / sub state in fps counter

	public var luatextantialiasing = true;
	public var keLike:Bool = false;
	public var clipoffset:Float = 0;
	public var optionPreview:Bool = true;

	/**
	 * 触屏设备默认显示虚拟按键。
	 * js 上静态初始化早于 `FlxG.html5` 建立，字段初始化里直接读 `FlxG.onMobile` 会拿到 undefined。
	 */
	static function defaultControlsAlpha():Float
	{
		#if js
		try
		{
			var front:Dynamic = FlxG.html5;
			return (front != null && front.onMobile) ? 0.6 : 0;
		}
		catch (_:Dynamic) return 0;
		#else
		return FlxG.onMobile ? 0.6 : 0;
		#end
	}
}

class ClientPrefs {
	public static var data:SaveVariables = {};
	public static var defaultData:SaveVariables = {};

	//Every key has two binds, add your key bind down here and then add your control on options/ControlsSubState.hx and Controls.hx
	public static var keyBinds:Map<String, Array<FlxKey>> = [
		//Key Bind, Name for ControlsSubState
		'note_up'		=> [W, UP],
		'note_left'		=> [A, LEFT],
		'note_down'		=> [S, DOWN],
		'note_right'	=> [D, RIGHT],

		// 5K —— 单列：D F G H J（中间五键，双手自然展开）
		'note_5k_1'     => [D],
		'note_5k_2'     => [F],
		'note_5k_3'     => [SPACE],
		'note_5k_4'     => [J],
		'note_5k_5'     => [K],

		// 6K —— 单列：S D F  J K L（左右各三键，中间留空）
		'note_6k_1'     => [S],
		'note_6k_2'     => [D],
		'note_6k_3'     => [F],
		'note_6k_4'     => [J],
		'note_6k_5'     => [K],
		'note_6k_6'     => [L],

		// 7K —— 单列：S D F  H J K L（中央留空便于识别）
		'note_7k_1'     => [S],
		'note_7k_2'     => [D],
		'note_7k_3'     => [F],
		'note_7k_4'     => [H],
		'note_7k_5'     => [J],
		'note_7k_6'     => [K],
		'note_7k_7'     => [L],

		// 8K —— 单列：A S D F  J K L M（左右各四键，全部字母）
		'note_8k_1'     => [A],
		'note_8k_2'     => [S],
		'note_8k_3'     => [D],
		'note_8k_4'     => [F],
		'note_8k_5'     => [J],
		'note_8k_6'     => [K],
		'note_8k_7'     => [L],
		'note_8k_8'     => [M],

		// 9K —— 两列：左 Q W E R / 右 U I O P
		'note_9k_1'     => [Q],
		'note_9k_2'     => [W],
		'note_9k_3'     => [E],
		'note_9k_4'     => [R],
		'note_9k_5'     => [U],
		'note_9k_6'     => [I],
		'note_9k_7'     => [O],
		'note_9k_8'     => [P],
		'note_9k_9'     => [Y],

		// 10K —— 两列：左 Q W E R T / 右 Y U I O P
		'note_10k_1'    => [Q],
		'note_10k_2'    => [W],
		'note_10k_3'    => [E],
		'note_10k_4'    => [R],
		'note_10k_5'    => [T],
		'note_10k_6'    => [Y],
		'note_10k_7'    => [U],
		'note_10k_8'    => [I],
		'note_10k_9'    => [O],
		'note_10k_10'   => [P],

		// 11K —— 两列：左 Q W E R T / 右 Y U I O P G
		'note_11k_1'    => [Q],
		'note_11k_2'    => [W],
		'note_11k_3'    => [E],
		'note_11k_4'    => [R],
		'note_11k_5'    => [T],
		'note_11k_6'    => [Y],
		'note_11k_7'    => [U],
		'note_11k_8'    => [I],
		'note_11k_9'    => [O],
		'note_11k_10'   => [P],
		'note_11k_11'   => [G],

		// 12K —— 两列：左 A S D F G H / 右 J K L Z X C
		'note_12k_1'    => [A],
		'note_12k_2'    => [S],
		'note_12k_3'    => [D],
		'note_12k_4'    => [F],
		'note_12k_5'    => [G],
		'note_12k_6'    => [H],
		'note_12k_7'    => [J],
		'note_12k_8'    => [K],
		'note_12k_9'    => [L],
		'note_12k_10'   => [Z],
		'note_12k_11'   => [X],
		'note_12k_12'   => [C],

		// 13K —— 两列：左 Q W E R T A S / 右 Y U I O P H J
		'note_13k_1'    => [Q],
		'note_13k_2'    => [W],
		'note_13k_3'    => [E],
		'note_13k_4'    => [R],
		'note_13k_5'    => [T],
		'note_13k_6'    => [A],
		'note_13k_7'    => [S],
		'note_13k_8'    => [Y],
		'note_13k_9'    => [U],
		'note_13k_10'   => [I],
		'note_13k_11'   => [O],
		'note_13k_12'   => [H],
		'note_13k_13'   => [J],

		// 14K —— 两列：左 Q W E R T A S D / 右 Y U I O P H J K
		'note_14k_1'    => [Q],
		'note_14k_2'    => [W],
		'note_14k_3'    => [E],
		'note_14k_4'    => [R],
		'note_14k_5'    => [T],
		'note_14k_6'    => [A],
		'note_14k_7'    => [S],
		'note_14k_8'    => [D],
		'note_14k_9'    => [Y],
		'note_14k_10'   => [U],
		'note_14k_11'   => [I],
		'note_14k_12'   => [O],
		'note_14k_13'   => [H],
		'note_14k_14'   => [J],

		// 15K —— 两列：左 Q W E R T A S D F / 右 Y U I O P H J K L
		'note_15k_1'    => [Q],
		'note_15k_2'    => [W],
		'note_15k_3'    => [E],
		'note_15k_4'    => [R],
		'note_15k_5'    => [T],
		'note_15k_6'    => [A],
		'note_15k_7'    => [S],
		'note_15k_8'    => [D],
		'note_15k_9'    => [F],
		'note_15k_10'   => [Y],
		'note_15k_11'   => [U],
		'note_15k_12'   => [I],
		'note_15k_13'   => [O],
		'note_15k_14'   => [H],
		'note_15k_15'   => [J],

		// 16K —— 两列：左 Q W E R T A S D F G / 右 Y U I O P H J K L B
		'note_16k_1'    => [Q],
		'note_16k_2'    => [W],
		'note_16k_3'    => [E],
		'note_16k_4'    => [R],
		'note_16k_5'    => [T],
		'note_16k_6'    => [A],
		'note_16k_7'    => [S],
		'note_16k_8'    => [D],
		'note_16k_9'    => [F],
		'note_16k_10'   => [G],
		'note_16k_11'   => [Y],
		'note_16k_12'   => [U],
		'note_16k_13'   => [I],
		'note_16k_14'   => [O],
		'note_16k_15'   => [H],
		'note_16k_16'   => [J],

		'ui_up'			=> [W, UP],
		'ui_left'		=> [A, LEFT],
		'ui_down'		=> [S, DOWN],
		'ui_right'		=> [D, RIGHT],

		'accept'		=> [SPACE, ENTER],
		'back'			=> [BACKSPACE, ESCAPE],
		'pause'			=> [ENTER, ESCAPE],
		'reset'			=> [R],

		'volume_mute'	=> [ZERO],
		'volume_up'		=> [NUMPADPLUS, PLUS],
		'volume_down'	=> [NUMPADMINUS, MINUS],

		'debug_1'		=> [SEVEN],
		'debug_2'		=> [EIGHT],

		'fullscreen'	=> [F11]
	];
	
	public static var gamepadBinds:Map<String, Array<FlxGamepadInputID>> = [
		'note_up'		=> [DPAD_UP, Y],
		'note_left'		=> [DPAD_LEFT, X],
		'note_down'		=> [DPAD_DOWN, A],
		'note_right'	=> [DPAD_RIGHT, B],

		'note_5k_1'     => [DPAD_LEFT],
		'note_5k_2'     => [DPAD_DOWN],
		'note_5k_3'     => [DPAD_RIGHT],
		'note_5k_4'     => [A],
		'note_5k_5'     => [B],
		
		// 6k (使用 D-Pad + ABXY)
		'note_6k_1'     => [DPAD_LEFT],
		'note_6k_2'     => [DPAD_DOWN],
		'note_6k_3'     => [DPAD_RIGHT],
		'note_6k_4'     => [A],
		'note_6k_5'     => [B],
		'note_6k_6'     => [X],
		
		// 7k (使用 D-Pad + ABXY + 肩键)
		'note_7k_1'     => [DPAD_LEFT],
		'note_7k_2'     => [DPAD_DOWN],
		'note_7k_3'     => [DPAD_RIGHT],
		'note_7k_4'     => [A],
		'note_7k_5'     => [B],
		'note_7k_6'     => [X],
		'note_7k_7'     => [Y],
		
		// 8k (使用 D-Pad + ABXY + 肩键)
		'note_8k_1'     => [DPAD_LEFT],
		'note_8k_2'     => [DPAD_DOWN],
		'note_8k_3'     => [DPAD_RIGHT],
		'note_8k_4'     => [A],
		'note_8k_5'     => [B],
		'note_8k_6'     => [X],
		'note_8k_7'     => [Y],
		'note_8k_8'     => [LEFT_SHOULDER],
		
		// 9k (D-Pad + ABXY + 肩键 + 扳机)
		'note_9k_1'     => [DPAD_LEFT],
		'note_9k_2'     => [DPAD_DOWN],
		'note_9k_3'     => [DPAD_RIGHT],
		'note_9k_4'     => [A],
		'note_9k_5'     => [B],
		'note_9k_6'     => [X],
		'note_9k_7'     => [Y],
		'note_9k_8'     => [LEFT_SHOULDER],
		'note_9k_9'     => [RIGHT_SHOULDER],
		
		// 10k (上面 + 扳机)
		'note_10k_1'    => [DPAD_LEFT],
		'note_10k_2'    => [DPAD_DOWN],
		'note_10k_3'    => [DPAD_RIGHT],
		'note_10k_4'    => [A],
		'note_10k_5'    => [B],
		'note_10k_6'    => [X],
		'note_10k_7'    => [Y],
		'note_10k_8'    => [LEFT_SHOULDER],
		'note_10k_9'    => [RIGHT_SHOULDER],
		'note_10k_10'   => [LEFT_TRIGGER],
		
		// 11k (使用摇杆方向 + 所有按键)
		'note_11k_1'    => [DPAD_LEFT],
		'note_11k_2'    => [DPAD_DOWN],
		'note_11k_3'    => [DPAD_RIGHT],
		'note_11k_4'    => [A],
		'note_11k_5'    => [B],
		'note_11k_6'    => [X],
		'note_11k_7'    => [Y],
		'note_11k_8'    => [LEFT_SHOULDER],
		'note_11k_9'    => [RIGHT_SHOULDER],
		'note_11k_10'   => [LEFT_TRIGGER],
		'note_11k_11'   => [RIGHT_TRIGGER],
		
		// 12k (使用左右摇杆方向)
		'note_12k_1'    => [DPAD_LEFT],
		'note_12k_2'    => [DPAD_DOWN],
		'note_12k_3'    => [DPAD_RIGHT],
		'note_12k_4'    => [A],
		'note_12k_5'    => [B],
		'note_12k_6'    => [X],
		'note_12k_7'    => [Y],
		'note_12k_8'    => [LEFT_SHOULDER],
		'note_12k_9'    => [RIGHT_SHOULDER],
		'note_12k_10'   => [LEFT_TRIGGER],
		'note_12k_11'   => [RIGHT_TRIGGER],
		'note_12k_12'   => [LEFT_STICK_DIGITAL_UP],
		
		// 13k (更多摇杆方向)
		'note_13k_1'    => [DPAD_LEFT],
		'note_13k_2'    => [DPAD_DOWN],
		'note_13k_3'    => [DPAD_RIGHT],
		'note_13k_4'    => [A],
		'note_13k_5'    => [B],
		'note_13k_6'    => [X],
		'note_13k_7'    => [Y],
		'note_13k_8'    => [LEFT_SHOULDER],
		'note_13k_9'    => [RIGHT_SHOULDER],
		'note_13k_10'   => [LEFT_TRIGGER],
		'note_13k_11'   => [RIGHT_TRIGGER],
		'note_13k_12'   => [LEFT_STICK_DIGITAL_UP],
		'note_13k_13'   => [LEFT_STICK_DIGITAL_DOWN],
		
		// 14k
		'note_14k_1'    => [DPAD_LEFT],
		'note_14k_2'    => [DPAD_DOWN],
		'note_14k_3'    => [DPAD_RIGHT],
		'note_14k_4'    => [A],
		'note_14k_5'    => [B],
		'note_14k_6'    => [X],
		'note_14k_7'    => [Y],
		'note_14k_8'    => [LEFT_SHOULDER],
		'note_14k_9'    => [RIGHT_SHOULDER],
		'note_14k_10'   => [LEFT_TRIGGER],
		'note_14k_11'   => [RIGHT_TRIGGER],
		'note_14k_12'   => [LEFT_STICK_DIGITAL_UP],
		'note_14k_13'   => [LEFT_STICK_DIGITAL_DOWN],
		'note_14k_14'   => [LEFT_STICK_DIGITAL_LEFT],
		
		// 15k
		'note_15k_1'    => [DPAD_LEFT],
		'note_15k_2'    => [DPAD_DOWN],
		'note_15k_3'    => [DPAD_RIGHT],
		'note_15k_4'    => [A],
		'note_15k_5'    => [B],
		'note_15k_6'    => [X],
		'note_15k_7'    => [Y],
		'note_15k_8'    => [LEFT_SHOULDER],
		'note_15k_9'    => [RIGHT_SHOULDER],
		'note_15k_10'   => [LEFT_TRIGGER],
		'note_15k_11'   => [RIGHT_TRIGGER],
		'note_15k_12'   => [LEFT_STICK_DIGITAL_UP],
		'note_15k_13'   => [LEFT_STICK_DIGITAL_DOWN],
		'note_15k_14'   => [LEFT_STICK_DIGITAL_LEFT],
		'note_15k_15'   => [LEFT_STICK_DIGITAL_RIGHT],
		
		// 16k
		'note_16k_1'    => [DPAD_LEFT],
		'note_16k_2'    => [DPAD_DOWN],
		'note_16k_3'    => [DPAD_RIGHT],
		'note_16k_4'    => [A],
		'note_16k_5'    => [B],
		'note_16k_6'    => [X],
		'note_16k_7'    => [Y],
		'note_16k_8'    => [LEFT_SHOULDER],
		'note_16k_9'    => [RIGHT_SHOULDER],
		'note_16k_10'   => [LEFT_TRIGGER],
		'note_16k_11'   => [RIGHT_TRIGGER],
		'note_16k_12'   => [LEFT_STICK_DIGITAL_UP],
		'note_16k_13'   => [LEFT_STICK_DIGITAL_DOWN],
		'note_16k_14'   => [LEFT_STICK_DIGITAL_LEFT],
		'note_16k_15'   => [LEFT_STICK_DIGITAL_RIGHT],
		'note_16k_16'   => [RIGHT_STICK_DIGITAL_UP],
		
		
		'ui_up'			=> [DPAD_UP, LEFT_STICK_DIGITAL_UP],
		'ui_left'		=> [DPAD_LEFT, LEFT_STICK_DIGITAL_LEFT],
		'ui_down'		=> [DPAD_DOWN, LEFT_STICK_DIGITAL_DOWN],
		'ui_right'		=> [DPAD_RIGHT, LEFT_STICK_DIGITAL_RIGHT],
		
		'accept'		=> [A, START],
		'back'			=> [B],
		'pause'			=> [START],
		'reset'			=> [BACK]
	];
	public static var defaultKeys:Map<String, Array<FlxKey>> = null;
	public static var defaultButtons:Map<String, Array<FlxGamepadInputID>> = null;

	public static function resetKeys(controller:Null<Bool> = null) //Null = both, False = Keyboard, True = Controller
	{
		if(controller != true)
			for (key in keyBinds.keys())
				if(defaultKeys.exists(key))
					keyBinds.set(key, defaultKeys.get(key).copy());

		if(controller != false)
			for (button in gamepadBinds.keys())
				if(defaultButtons.exists(button))
					gamepadBinds.set(button, defaultButtons.get(button).copy());
	}

	public static function clearInvalidKeys(key:String)
	{
		var keyBind:Array<FlxKey> = keyBinds.get(key);
		var gamepadBind:Array<FlxGamepadInputID> = gamepadBinds.get(key);
		while(keyBind != null && keyBind.contains(NONE)) keyBind.remove(NONE);
		while(gamepadBind != null && gamepadBind.contains(NONE)) gamepadBind.remove(NONE);
	}

	public static function loadDefaultKeys()
	{
		defaultKeys = keyBinds.copy();
		defaultButtons = gamepadBinds.copy();
	}

	/**
	 * Freeplay 视图状态（来源分类 / 二级细分 / 最近模组文件夹 / 是否选过来源）即时落盘。
	 * 不走 saveSettings()：那个会连 controls_v3 一起重写一遍，而切分类这种操作
	 * 频率不低，没必要连带写第二份存档。
	 */
	public static function saveFreeplayViewState():Void
	{
		for (key in ['freeplaySource', 'freeplaySourceSub', 'freeplayLastModFolder', 'freeplaySourceChosen'])
			Reflect.setField(FlxG.save.data, key, Reflect.field(data, key));
		FlxG.save.flush();
	}

	public static function saveSettings() {
		for (key in Reflect.fields(data))
			Reflect.setField(FlxG.save.data, key, Reflect.field(data, key));

		#if ACHIEVEMENTS_ALLOWED Achievements.save(); #end
		FlxG.save.flush();

		//Placing this in a separate save so that it can be manually deleted without removing your Score and stuff
		var save:FlxSave = new FlxSave();
		save.bind('controls_v3', CoolUtil.getSavePath());
		save.data.keyboard = keyBinds;
		save.data.gamepad = gamepadBinds;
		save.flush();
		FlxG.log.add("Settings saved!");
	}

	/**
	 * 统一应用帧率 / lime 帧调度。loadPrefs() 与三套设置菜单的即时生效都走这里。
	 * 传 idleFps（仅 backend.IdleFPSManager 调用）= 闲置节能档：强制 BALANCED + 关 vsync，
	 * 帧率压到 idleFps（UNCAPPED 档无视 frameRate，必须临时切走）；无参调用即恢复常规档。
	 *
	 * unlimitedFPS 用 lime 8.4.0 官方的 FrameProfile.UNCAPPED：主循环忽略 window.frameRate，
	 * 一帧结束立刻开下一帧（UncapMode.SOFT 保留常规事件处理）。必须同时关掉 vsync，
	 * 否则 realVSyncActive 仍把每帧锁在显示器刷新率。
	 *
	 * 别写成 `FlxG.drawFramerate = 0`：本机 lime 8.4.0 的
	 * SDLApplication::ApplyMainLoopSettings() 把 <= 0 的帧率当成 effectiveFrameRate = 1.0
	 * （约 1 FPS），flixel 6.2.1 那边还会算出 _stepMS / _maxAccumulation = Inf。
	 */
	public static function applyFrameTiming(?idleFps:Int):Void
	{
		#if (!html5 && !switch)
		if (FlxG.stage != null && FlxG.stage.application != null)
		{
			final app = FlxG.stage.application;
			if (idleFps != null)
			{
				// 闲置节能档：UNCAPPED 完全无视 frameRate，必须临时切回 BALANCED；
				// vsync 一并关掉，防止显示器刷新率把 idle 帧率顶回去。唤醒走无参路径还原。
				app.configureFrameTiming(lime.app.FrameProfile.BALANCED,
					{uncapMode: lime.app.UncapMode.OFF}, lime.app.VSyncMode.OFF);
			}
			else if (data.unlimitedFPS)
			{
				app.configureFrameTiming(lime.app.FrameProfile.UNCAPPED,
					{uncapMode: lime.app.UncapMode.SOFT}, lime.app.VSyncMode.OFF);
				return;
			}
			else
			{
				app.configureFrameTiming(lime.app.FrameProfile.BALANCED,
					{uncapMode: lime.app.UncapMode.OFF},
					data.vsync ? lime.app.VSyncMode.ON : lime.app.VSyncMode.OFF);
			}
		}
		#end

		// 无限制帧率时不动 FlxG.*Framerate：它们只决定 stage.frameRate 与固定步长，
		// 而 UNCAPPED 由 lime 主循环直接放行，写这些值只会带来抖动。
		if (idleFps == null && data.unlimitedFPS) return;

		// TPS / FPS 拆分（devideDrawAndUpdate + updaterate）已注释掉，只留一档帧率。
		//
		// flixel 6.2.1 里 updateFramerate 并不是"更新线程"：它只写 FlxGame._stepMS / _stepSeconds
		// （FlxG.hx:693-694），真正"一帧里多跑几次 update"是 FlxGame.onEnterFrame 的固定步长累加器
		// （FlxGame.hx:494-514：累加器满一次 _stepMS 才 step()，帧末统一 draw() 一次），
		// 而那条分支只在 FlxG.fixedTimestep == true 时才会走 —— 本引擎 Main.hx:245 设了
		// fixedTimestep = false，每帧只 step() 一次，updateFramerate 不参与逻辑，拆分等于空转。
		//
		// 两个字段仍写同一个值，不能只写 draw：set_drawFramerate 在 draw > update 时会
		// FlxG.log.warn（FlxG.hx:702-705），而 flixel 的 WARNING 样式 openConsole = true
		// （LogFrontEnd.hx:29），调试版会直接把 flixel 控制台弹出来。
		final fps = (idleFps != null)
			? Std.int(FlxMath.bound(idleFps, 5, 60))
			: Std.int(FlxMath.bound(data.framerate, 30, 480));
		FlxG.updateFramerate = fps;
		FlxG.drawFramerate = fps;
	}

	/** GPU Caching 取值归一化：老存档是 Bool，现在只认 disabled / auto / full。 */
	public static function normalizeGpuCaching(?value:Dynamic):String
	{
		if (Std.isOfType(value, Bool)) return (cast value) ? 'auto' : 'disabled';
		var s:String = (value == null) ? '' : Std.string(value).toLowerCase();
		return (s == 'auto' || s == 'full') ? s : 'disabled';
	}

	public static function loadPrefs() {
		#if ACHIEVEMENTS_ALLOWED Achievements.load(); #end

		for (key in Reflect.fields(data))
			if (key != 'gameplaySettings' && Reflect.hasField(FlxG.save.data, key))
				Reflect.setField(data, key, Reflect.field(FlxG.save.data, key));

		// arrowHSV 是后加的键：老存档没有它（走默认值）。万一存的是短数组 / 空数组，
		// 这里是唯一能补齐的地方 —— NoteHSV / 编辑器都会按下标 0~15 直接读，越界会炸。
		var savedHSV:Array<Array<Int>> = data.arrowHSV;
		if (savedHSV == null || savedHSV.length < 16)
		{
			var fixedHSV:Array<Array<Int>> = [];
			for (i in 0...16)
			{
				var row:Array<Int> = (savedHSV != null && i < savedHSV.length) ? savedHSV[i] : null;
				if (row != null && row.length >= 3) fixedHSV.push([row[0], row[1], row[2]]);
				else fixedHSV.push([0, 0, 0]);
			}
			data.arrowHSV = fixedHSV;
		}

		// 三态体系开关只认 auto/legacy/new，老存档没这两个键（走默认 auto）、手改的 json 里
		// 写错一个字母就会让整条判定链哑掉，这里统一收口。
		// 键名从 noteSystem / splashSystem 改成 noteTheme / splashTheme（英文「体系」用 theme 更准）：
		// 老存档里还是旧键，读不到新键就搬一次，别把玩家的选择重置回 auto。
		if (!Reflect.hasField(FlxG.save.data, 'noteTheme'))
		{
			var oldNoteTheme:Dynamic = Reflect.field(FlxG.save.data, 'noteSystem');
			if (oldNoteTheme != null) data.noteTheme = Std.string(oldNoteTheme);
		}
		if (!Reflect.hasField(FlxG.save.data, 'splashTheme'))
		{
			var oldSplashTheme:Dynamic = Reflect.field(FlxG.save.data, 'splashSystem');
			if (oldSplashTheme != null) data.splashTheme = Std.string(oldSplashTheme);
		}

		data.noteTheme = NoteSkinStyle.normalizeMode(data.noteTheme);
		data.splashTheme = NoteSkinStyle.normalizeMode(data.splashTheme);

		// GPU Caching 从 Bool 换成三态字符串（disabled/auto/full）。老存档里还是 cacheOnGPU:Bool，
		// 新键缺失时读老键做一次映射，别把老用户的选择重置掉。
		var savedGpu:Dynamic = Reflect.hasField(FlxG.save.data, 'gpuCaching')
			? Reflect.field(FlxG.save.data, 'gpuCaching')
			: Reflect.field(FlxG.save.data, 'cacheOnGPU');
		data.gpuCaching = normalizeGpuCaching(savedGpu);

		if (!Reflect.hasField(FlxG.save.data, 'customChartTrackSplit')
			&& Reflect.hasField(FlxG.save.data, 'customChart8KTo4K'))
			data.customChartTrackSplit = Reflect.field(FlxG.save.data, 'customChart8KTo4K');

		if (Reflect.hasField(FlxG.save.data, 'keOptions') && !Reflect.hasField(FlxG.save.data, 'optionstype'))
		{
			var oldValue:Dynamic = Reflect.field(FlxG.save.data, 'keOptions');
			data.optionstype = normalizeOptionType(oldValue == true ? 'new' : 'psych');
		}
		else if (Reflect.hasField(FlxG.save.data, 'optionstype'))
		{
			data.optionstype = normalizeOptionType(Reflect.field(FlxG.save.data, 'optionstype'));
		}
		else
		{
			data.optionstype = normalizeOptionType(data.optionstype);
		}

		// 更新通道取代了旧的 betaUpdates 开关：老存档里开着 beta 的用户直接落到 preview，
		// 其余走默认 major（与旧的"有新版就提示"行为一致）。手改 json 写错值会让检查
		// 永远筛不出更新，这里一并收口。
		if (!Reflect.hasField(FlxG.save.data, 'updateChannel'))
		{
			var oldBeta:Dynamic = Reflect.field(FlxG.save.data, 'betaUpdates');
			if (oldBeta != null && Std.isOfType(oldBeta, Bool) && (cast oldBeta:Bool))
				data.updateChannel = 'preview';
		}
		var channel:String = data.updateChannel;
		if (channel != 'major' && channel != 'minor' && channel != 'patch' && channel != 'preview')
			data.updateChannel = 'major';

		var clickAction:String = data.updateClickAction;
		if (clickAction != 'announcement' && clickAction != 'browser')
			data.updateClickAction = 'announcement';
		
		if(Main.fpsVar != null)
			Main.fpsVar.visible = data.showFPS;

		#if (!html5 && !switch)
		FlxG.autoPause = ClientPrefs.data.autoPause;

		if(FlxG.save.data.framerate == null) {
			final refreshRate:Int = FlxG.stage.application.window.displayMode.refreshRate;
			data.framerate = Std.int(FlxMath.bound(refreshRate, 60, 240));
		}
		#end

		// 分辨率设置：统一交给 Main.applyRenderResolution
		#if (cpp || hl)
		if (ClientPrefs.data != null)
		{
			var wide:Bool = Reflect.hasField(data, 'wideScreen') && cast Reflect.field(data, 'wideScreen');
			Main.applyRenderResolution(data.renderResolution, wide, !data.useDpiSettings);
		}
		#end

		applyFrameTiming();

		if(FlxG.save.data.gameplaySettings != null)
		{
			var savedMap:Map<String, Dynamic> = FlxG.save.data.gameplaySettings;
			for (name => value in savedMap)
				data.gameplaySettings.set(name, value);
		}
		
		// flixel automatically saves your volume!
		if(FlxG.save.data.volume != null)
			FlxG.sound.volume = FlxG.save.data.volume;
		if (FlxG.save.data.mute != null)
			FlxG.sound.muted = FlxG.save.data.mute;

		#if DISCORD_ALLOWED DiscordClient.check(); #end

		// controls on a separate save file
		var save:FlxSave = new FlxSave();
		save.bind('controls_v3', CoolUtil.getSavePath());
		if(save != null)
		{
			if(save.data.keyboard != null)
			{
				var loadedControls:Map<String, Array<FlxKey>> = save.data.keyboard;
				for (control => keys in loadedControls)
					if(keyBinds.exists(control)) keyBinds.set(control, keys);
			}
			if(save.data.gamepad != null)
			{
				var loadedControls:Map<String, Array<FlxGamepadInputID>> = save.data.gamepad;
				for (control => keys in loadedControls)
					if(gamepadBinds.exists(control)) gamepadBinds.set(control, keys);
			}
			reloadVolumeKeys();
		}

		// 设置读完后同步一次 UI 主题（colorMode）
		UITheme.refresh();
	}

	inline public static function getGameplaySetting(name:String, defaultValue:Dynamic = null, ?customDefaultValue:Bool = false):Dynamic
	{
		if(!customDefaultValue) defaultValue = defaultData.gameplaySettings.get(name);

		var value:Dynamic = data.gameplaySettings.exists(name) ? data.gameplaySettings.get(name) : defaultValue;
		if (name == 'opponentplay')
		{
			if (Std.isOfType(value, Bool))
				return value ? 'opponent' : 'player';
			if (value == null)
				return 'player';
			return value;
		}

		return /*PlayState.isStoryMode ? defaultValue : */ value;
	}

	public static function normalizeOptionType(type:Dynamic):String
	{
		if (type == null)
			return 'new';

		var normalized = Std.string(type).trim().toLowerCase();
		switch (normalized)
		{
			case 'psych', 'classic', 'legacy': return 'psych';
			case 'ke', 'keoptions', 'keoptionsmenu': return 'ke';
			case 'new', 'optionsstate', 'options', 'win10', 'win10style': return 'new';
			default: return 'new';
		}
	}

	public static function getOptionType():String
	{
		return normalizeOptionType(data.optionstype);
	}

	public static function reloadVolumeKeys()
	{
		TitleState.muteKeys = keyBinds.get('volume_mute').copy();
		TitleState.volumeDownKeys = keyBinds.get('volume_down').copy();
		TitleState.volumeUpKeys = keyBinds.get('volume_up').copy();
		toggleVolumeKeys(true);
	}
	public static function toggleVolumeKeys(?turnOn:Bool = true)
	{
		final emptyArray = [];
		FlxG.sound.muteKeys = turnOn ? TitleState.muteKeys : emptyArray;
		FlxG.sound.volumeDownKeys = turnOn ? TitleState.volumeDownKeys : emptyArray;
		FlxG.sound.volumeUpKeys = turnOn ? TitleState.volumeUpKeys : emptyArray;
	}
}
