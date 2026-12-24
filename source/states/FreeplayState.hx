package states;

import backend.WeekData;
import backend.Highscore;
import backend.Song;
import backend.SongArtConfig;
import backend.SongMetaConfig;
import backend.SongInfoParser;
import backend.CustomChartData;
import backend.CustomChartMetadata;
import backend.StageData;
import backend.SongCredits;
import backend.SongCredits.SongCreditsContext;

import objects.HealthIcon;
import objects.MessageBox;

// Freeplay 专用组件全在 states.freeplay 下，一条通配导入省得逐个维护
import states.freeplay.*;

import backend.AlbumConfig;
import options.GameplayChangersSubstate;
import options.objects.win10.Win10SearchBar;
import substates.ResetScoreSubState;

import flixel.math.FlxMath;
import flixel.math.FlxRect;
import flixel.util.FlxDestroyUtil;
import flixel.FlxBasic;

import shaders.MosaicEffect;
import shapeEx.SlantQuad;

import haxe.Json;

import flixel.addons.display.FlxBackdrop;

import openfl.filters.BlurFilter;
import openfl.display.BlendMode;
import backend.FlxFilteredSprite;
import openfl.filters.BitmapFilterQuality;

#if sys
import sys.io.File;
#if sys
import sys.FileSystem;
#end
#end

class FreeplayState extends MusicBeatState
{
    public var songs:Array<NewSongMetaData> = [];
    // 只保留当前可视范围的卡片对象；歌曲全集仍由 songs 元数据保存。
    var cards:Array<FreeplayCard> = [];
    
    // 用于模组文件夹管理
    var allSongs:Array<NewSongMetaData> = []; // 所有歌曲
    var songsByFolder:Map<String, Array<NewSongMetaData>> = new Map(); // 按模组分类的歌曲

    /** 原版「基础周」（assets 侧）的筛选键 —— 这些歌的 contentRoot 为 null。 */
    public static inline var SOURCE_VANILLA_BASE:String = '__vanilla_base__';
    /** ModFolder 一级来源筛选：'all' | 'vanilla' | 'mods'。CustomCharts 走 content 模式，不在这里。 */
    public static var sourceFilter:String = 'all';
    /** 二级细分：vanilla → 内容包资源根（SOURCE_VANILLA_BASE = 仅基础周）；mods → 模组目录名；null = 该来源全部。 */
    public static var sourceSubFilter:String = null;

    // ===================== 评级应用动画（官方 rankAnim 移植） =====================
    /** PlayState.endSong 升档时写入，FreeplayState.create 消费后清空 */
    public static var pendingRankAnim:{ song:String, folder:String, mode:String, newRank:FreeplayRank, oldRank:FreeplayRank } = null;

    /** 仅当徽章升档（newRank > oldRank 且非 NONE）时挂起动画；其余情况清掉残留 */
    public static function checkPendingRankAnim(song:String, oldBestPct:Float, newPct:Float, folder:String, mode:String):Void
    {
        var oldRank:FreeplayRank = FreeplayRank.fromAccuracy(oldBestPct);
        var newRank:FreeplayRank = FreeplayRank.fromAccuracy(newPct);
        if (newRank > oldRank && newRank != FreeplayRank.NONE)
            pendingRankAnim = { song: song, folder: folder == null ? '' : folder, mode: mode, newRank: newRank, oldRank: oldRank };
        else
            pendingRankAnim = null;
    }

    public static var curSelected:Int = 0;
    /**
     * 开歌 / 进编辑器前对「选中歌身份 + 搜索关键词」做的快照，回到 Freeplay 时消费一次。
     * 关键：过滤视图下 songs 只是子集，下标和全量列表**不是一套**。回来时列表按全量重建，
     * 光靠 static curSelected 就会落到「全量列表的第 N 首」而不是刚玩的那首。
     */
    public static var pendingReturnSongKey:String = null;
    /** 上一次生效的搜索关键词原文（保留大小写），回来时回填搜索框 */
    public static var pendingReturnFilter:String = '';
    var lerpSelected:Float = 0;
    // 用于鼠标滚动/拖拽的滚动位置（以索引像素为单位，spacing 为每项高度）
    public var cardScrollPos:Float = 0;
    var cardScroller:backend.MouseMove;
    inline static var CARD_SPACING:Int = 80;
    // 右下角署名文字（曲师/谱师/游玩次数）的文本框宽度与右边距
    inline static var SONG_META_FIELD_WIDTH:Float = 750;
    inline static var SONG_META_RIGHT_MARGIN:Float = 20;
	public var curDifficulty:Int = -1;
	private static var lastDifficultyName:String = Difficulty.getDefault();
    
    var space:FlxSprite;
    var starsBG:FlxBackdrop;
    var starsFG:FlxBackdrop;
    
    /**
     * Freeplay 主背景。用 FlxFilteredSprite 而不是 FlxSprite：过渡时的旧图快照要能挂
     * openfl 的 BlurFilter（切文件夹时的失焦淡出），以后想给背景加别的滤镜也是同一个入口。
     */
    var menuBg:FlxFilteredSprite;
    var intendedColor:Int;

    /** 渐变过渡期间压在新背景之上的旧图快照；过渡结束（或下一次切换）立刻摘掉销毁。 */
    var menuBgPrev:FlxFilteredSprite;
    var bgFadeTween:FlxTween;
    /**
     * 待解码的新背景图。`loadGraphic` 是同步解码 + 上传，卡顿就发生在那一下 ——
     * 渐变模式先让旧图快照铺满一帧，下一帧再换图，这一下就被完全盖住了。
     */
    var pendingBgGraphic:Dynamic = null;

    var bgEffect:MosaicEffect;
    var bgEffectTween:FlxTween;
    
    var cornerGlow:FlxSprite;
    
    // 独立的艺术图显示模块
    var songArtDisplay:SongArtDisplay;
    var characterArtDisplay:CharacterArtDisplay;
    var albumArtDisplay:AlbumArtDisplay;
    /** 官方星星难度显示（仅原版 + 拓展包），摆位锚在封面/立绘槽上方。 */
    var difficultyStars:DifficultyStars;
    var difficultyCarousel:DifficultyCarousel;

    var scoreBG:FlxFilteredSprite;
    var scoreText:FlxText;
    var diffText:FlxText;
    var noteCountText:FlxText;
    /** 右上信息区第三行：BPM: 基础 (最低~最高)。原先是 RATING，难度系数已交给下方难度方块。 */
    var bpmText:FlxText;
    var modFolderText:FlxText;
    /** ModFolder 入口的平行四边形底与描边（SlantQuad，宽度随文字长度重建） */
    var modFolderBg:SlantQuad;
    var modFolderOutline:SlantQuad;
    var modFolderHovered:Bool = false;
    var modFolderVisualState:Int = -1;
    var modFolderFrameWidth:Float = -1;
    static inline var MOD_FOLDER_BTN_X:Float = 4;
    static inline var MOD_FOLDER_BTN_H:Float = 38;
    static inline var MOD_FOLDER_SKEW:Float = 10;
    static inline var MOD_FOLDER_PAD_X:Float = 6;
    static inline var MOD_FOLDER_BORDER:Float = 2;
    static inline var MOD_FOLDER_TEXT_Y:Float = 50;
    static inline var MOD_FOLDER_FADE:Float = 0.1;
    // 右下角补充信息（音乐人 / 谱师 / 游玩次数），纯文字，无面板
    var musicanText:FlxText;
    var charterText:FlxText;
    var playCountText:FlxText;
    var lerpScore:Int = 0;
    var lerpRating:Float = 0;
    var intendedScore:Int = 0;
    var intendedRating:Float = 0;
    // Personal Best 行的 FC 档位（SFC/GFC/FC/SDCB/Clear），随 changeDiff 与子状态关闭刷新
    var intendedFC:String = "";

    /** 谱面加载失败时的全局提示条（objects.MessageBox），再次失败会先关掉上一条 */
    var loadErrorToast:MessageBox = null;

    /** 空列表提示（没有歌 / 筛不到 / 内容包空），顶栏照常可用 */
    var emptyHint:FlxText = null;
    /** 空列表的具体原因，由 loadSongs / 切换来源时写入 */
    var emptyReason:String = '';

    var bottomString:String;
    var bottomText:FlxText;
    var bottomBG:FlxFilteredSprite;
    var toolBar:ToolBar;
    
    var topBar:FlxFilteredSprite;
    
    var instPlaying:Int = -1;
    /** 试听播完了（music.onComplete 打的标记），下一帧在 update 里按循环模式处理 */
    var previewCompletePending:Bool = false;
    public static var vocals:FlxSound = null;
    public static var opponentVocals:FlxSound = null;
    var holdTime:Float = 0;
    var stopMusicPlay:Bool = false;

    // ---- 评级应用动画运行时状态 ----
    var rankAnimActive:Bool = false;
    var rankAnimCard:FreeplayCard = null;
    /**
     * 评级动画专用前景层。黑幕 / 爆线 / 目标卡 / 火花 全在这里，组内 add 顺序 = 画序。
     * 别改回"对 state 的 members 做 remove + add"那套 —— FlxGroup.add() 会优先填
     * remove 挖出来的 null 槽，卡片会被塞回原位（黑幕之下），整段动画就全被压暗了。
     */
    var rankFx:FlxTypedGroup<FlxBasic>;
    var rankOverlay:FlxSprite;
    var rankSparks:FlxSprite;
    var rankSparksAdd:FlxSprite;
    var rankVignette:FlxSprite;
    /** 动画锁卡前记录的成员原位置，slam 回原位用 */
    var rankAnimOrigPos:Array<{ spr:FlxSprite, x:Float, y:Float }> = [];
    
    var mouseOverCard:Int = -1;
    // 卡片点击：按下只记录候选卡与按下位置，松手时位移小于阈值才算点击（拖拽不误触）。
    // 松手处理放在 update 主体而不是 updateMouseInteraction —— 按下后不动鼠标直接松开时
    // 不会再进那个函数（它有鼠标位移/按下/滚轮的触发门槛），点击会被吞掉。
    var cardPressedIndex:Int = -1;
    var cardPressY:Float = 0;
    inline static var CARD_CLICK_SLOP:Float = 12;
    var visibleCardMin:Int = 0;
    var visibleCardMax:Int = -1;
    // 卡片绘制的锚点：懒加载的卡片插入到它之前，保证始终画在背景/信息栏的底层。
    var cardLayer:FlxSprite;
    /**
     * 卡片层的"下锚点"：音频频谱这类**必须压在卡片下面**的后景元素插在它之前。
     * 卡片统一插在 cardLayer 之前，两个锚点把区间切开 —— 层序不再取决于 add 时机
     * （此前频谱直接 add 到 state 末尾，音乐播放中重建一次就跑到卡片上面去了）。
     */
    var cardUnderLayer:FlxSprite;
    
    public var musicPlayer:MusicPlayerLegacy;

    var replayButton:FlxSprite;
    // Replay 按钮的悬停基准尺寸。origin 不动（故意留左上角）：setGraphicSize 已把 offset
    // 补偿到居中，改 origin 会把 offset 的补偿拆掉、按钮整体位移。
    static inline var REPLAY_BTN_SCALE:Float = 0.5;
    // 按下时回落到哪一档。用 Boolean 记录"这一下是从按钮上按下去的"，
    // 松手时才据此决定要不要触发，避免"别处按下、拖到按钮上松手"也算点击。
    var replayPressed:Bool = false;
    var modTextPressed:Bool = false;
    
    var freeplaySongCache:Map<String, Dynamic> = new Map<String, Dynamic>();
    var freeplayCacheDirty:Bool = false;
    var menuBgGraphicCache:Map<String, Dynamic> = new Map<String, Dynamic>();

    // ===================== 转化调度：单难度任务 + 时间预算 =====================
    /**
     * 待解析任务按歌分桶。桶内顺序就是执行顺序（当前难度排最前，其余按入队顺序）。
     * 用「歌 → 桶」而不是扁平队列：挑「离选中最近的一首」时每帧只比较歌曲数（几百次），
     * 滚出窗口时整桶丢弃是 O(1)，同歌连续读盘对 OS 缓存也友好。
     */
    var preloadBySong:Map<NewSongMetaData, Array<Dynamic>> = new Map();
    /** 还有待办的歌 —— pickNearestPendingSong 只遍历它 */
    var pendingSongs:Array<NewSongMetaData> = [];
    /** 歌 → 当前 songs 下标；换来源 / 重建列表时刷新 */
    var songIndexMap:Map<NewSongMetaData, Int> = new Map();
    /** 歌 → 回填所需的上下文（只在不写缓存、按可视窗口补解析时用到） */
    var songPreloadCtx:Map<NewSongMetaData, Dynamic> = new Map();
    /** 卡片脏标记：完成一项只打标记，每帧末尾统一刷一次，避免一帧刷十次 FlxText */
    var dirtyCards:Array<Bool> = [];
    var dirtySelected:Bool = false;
    /** 窗口模式上次扫过的下标，避免每帧重扫可视范围 */
    var lastWindowSelected:Int = -1;

    /** 距上次「有意义的输入」的时间；决定用 3ms 还是 8ms 预算 */
    var idleInput:Float = 0;
    /** 队列连续为空的时长，用于空闲后落盘 */
    var idleSinceEmpty:Float = 0;
    var lastCacheSaveAt:Float = 0;

    /**
     * 每帧分给转化的比例（占「目标帧时间」的比例，不是固定毫秒）。
     * 固定 8ms 在 240fps 下等于两帧，会直接把帧率压到 80 —— 必须跟着 drawFramerate 走。
     */
    static inline var PRELOAD_SHARE_ACTIVE:Float = 0.30;
    /** 静止 1s 后放宽（此时没有滚动，掉一点点帧也看不出来） */
    static inline var PRELOAD_SHARE_IDLE:Float = 0.60;
    /** 预算硬上限，防止低帧率下把整帧吃掉 */
    static inline var PRELOAD_BUDGET_CAP:Float = 8.0;
    /** 预算下限，保证总有推进 */
    static inline var PRELOAD_BUDGET_FLOOR:Float = 0.8;
    /** 单帧最多处理多少档，防止极短谱面把一帧占满 */
    static inline var PRELOAD_MAX_ITEMS:Int = 32;
    /** 不写缓存时只解析选中谱面 ±PRELOAD_WINDOW 首 */
    static inline var PRELOAD_WINDOW:Int = 10;
    /** 超出这个距离还没轮到就直接丢弃 */
    static inline var PRELOAD_DROP_DIST:Int = 16;
    /** 队列空闲多久后允许落盘 */
    static inline var CACHE_SAVE_IDLE:Float = 3.0;
    /** 两次落盘的最小间隔（转一半退出也不至于全丢） */
    static inline var CACHE_SAVE_INTERVAL:Float = 8.0;
    /** 转化还在进行中也强制落盘的最长间隔 */
    static inline var CACHE_SAVE_FORCE:Float = 15.0;

    // ===================== 转换进度提示 =====================
    /** 本轮待处理难度总数（内容包解析 / 谱面转换都算，按难度计） */
    var convertTotal:Int = 0;
    /** 已处理完的难度数 */
    var convertDone:Int = 0;
    /** 进度条显示的单调值：窗口模式下 convertTotal 会收缩，这里只增不减，避免条倒退 */
    var convertShown:Float = 0;
    /** 本轮剖析是否已经出过报告（队列跑空时打一次） */
    var profileDumped:Bool = false;

    /** 代际号：换来源 / 离开界面时 ++，后台线程回来的旧结果按它丢弃 */
    var preloadEpoch:Int = 0;

    #if (cpp && lime_threads)
    /** 后台解析：同一时刻只跑一个 —— hxcpp 的 GC 是全局 stop-the-world，并发只会互相拖 */
    var threadedBusy:Bool = false;
    var threadedAt:Float = 0;
    var threadedTask:Dynamic = null;
    /** 超时过一次就永久降级同步，不再派新任务。做成 static：坏机器只在本次进程里付一次 3s，
     *  而不是每进一次 Freeplay 都白等一遍。 */
    static var threadedDead:Bool = false;
    /** 后台结果队列：lime 的 ThreadPool 回调本来就派回主线程，直接 push 不用加锁 */
    static var threadedResults:Array<Dynamic> = [];
    #end
    /** 常驻提示（objects.MessageBox.showProgress），底部那根条就是进度 */
    var convertToast:MessageBox = null;
        
    var updateTimer:Float = 0;
    var updateInterval:Float = 0.033; // 约 30fps 刷新卡片位置（视觉上足够平滑）

    public var inModFolderSelector:Bool = false; // 当前是否在模组文件夹选择器中

    /** 已经点了 ModFolder 面板的「模组菜单」、正在切去 ModsMenu：本界面不再处理输入。 */
    var leavingForModsMenu:Bool = false;

    /**
     * 来源 / 文件夹切换后需要整体重建一次卡片。
     * onModFolderChanged 是在选择器还开着的时候调的，那时 inModFolderSelector 还是 true，
     * updateCardsPosition 会直接返回 —— 卡片既没建也没刷新，会停在旧一首的内容上。
     * 这里记一个待办，等选择器关掉后的第一帧统一重建。
     */
    var cardsNeedRefresh:Bool = false;
    /** 首启引导：界面建完的第一帧拉起来源选择器（create 里直接开会拿到半成品布局）。 */
    var pendingSourcePicker:Bool = false;

    /**
     * 顶部搜索栏（Win10 手感）。
     * SubState 模式：只读，点击只当入口打开 SearchSubState。
     * 过滤器模式：直接可输入，边打边过滤 songs 本身。
     */
    var searchBar:Win10SearchBar;
    /** 过滤器模式下的命中计数（"12 / 340"）；SubState 模式下为 null */
    var searchCountText:FlxText = null;
    /**
     * 过滤视图的基准列表（= 应用来源 / 内容包筛选之后的那份）。
     * 非 null 表示 songs 是它按关键词过滤出来的子集；关键词清空时整份还原。
     */
    var filterBaseSongs:Array<NewSongMetaData> = null;
    /** 已生效的关键词，避免同一串字符反复重建列表 */
    var filterAppliedQuery:String = '';
    /** 关键词原文（保留大小写）。只给搜索框回填 / 跨状态还原用，匹配一律走小写版 filterAppliedQuery */
    var filterRawQuery:String = '';
    /**
     * 搜索框 onChange 只把关键词记在这里，真正的列表重建留到下一帧 update 开头。
     * 输入事件是在帧末（成员 update）派发的，当场重建会先销毁全部卡片、新卡要等下一帧才建，
     * 连续打字时列表会一直闪空白。放到帧首就紧跟 updateCardScroll，同帧建卡。
     */
    var pendingFilterQuery:String = null;
    /**
     * 搜索框刚把键盘交回来的那一帧，按键不能同时被当成菜单操作。
     * PsychUIInputText 是在 ESC / 回车里**自己**清 focusOn 的，等 handleKeyboardInput 跑到时
     * 那句 `focusOn == null` 已经成立 —— 一次 ESC 会退到主菜单、一次回车会直接开歌。
     * 这个短窗口把那一帧的 BACK / ENTER / SPACE 统统吞掉（同 OptionsState 的 searchEnterHandled）。
     */
    var searchKeyGuard:Float = 0;

    /**
     * 是否处于 Content（自定义谱面）浏览模式。
     * Paths.currentChartCategory 是唯一的模式标志：非空 = Content，空 = 默认 Mods 体系。
     * 这里只读不回填 —— 回填会让已经切回 Mods 的界面被上一轮残留重新拉进 Content。
     */
    public function isContentMode():Bool
    {
        return Paths.currentChartCategory != null && Paths.currentChartCategory.length > 0;
    }

    /** 当前浏览的分类是不是「自定义谱面」（而非 VanillaSongs 这类内容包）。 */
    public function isCustomChartMode():Bool
    {
        return Paths.isCustomChartCategory();
    }

    /**
     * 进入 Content 模式的唯一入口：浏览指定分类（空 = 设置里的默认分类）。
     * 模式标志、谱面上下文、资源 mod 目录一次写全，避免出现半套状态。
     */
    public function enterContentMode(?category:String):Void
    {
        var target:String = category;
        if (target == null || target.length == 0) target = ClientPrefs.data.customChartFolder;
        if (target == null || target.length == 0) target = 'custom';

        Paths.setChartContext(target, null);
        Mods.currentModDirectory = ClientPrefs.data.customChartModFolder;
        onModFolderChanged();
    }

    /**
     * 退出 Content 模式、回到默认 Mods 体系的唯一入口；folder 为空 = 显示全部模组。
     * 必须把谱面上下文显式清空，否则下次进入 Freeplay 还会被当成 Content。
     */
    public function exitContentMode(?folder:String):Void
    {
        Paths.setChartContext(null, null);
        Mods.currentModDirectory = (folder == null || folder.length == 0) ? null : folder;
        onModFolderChanged();
    }

    /**
     * 按来源筛选歌曲 —— ModFolder 一级 / 二级菜单的落点。
     * filter：'all'（原版 + 模组）/ 'vanilla'（仅原版，含 assets 基础周与 content/VanillaSongs 内容包）/ 'mods'（仅模组）。
     * sub：vanilla 传内容包资源根（SOURCE_VANILLA_BASE = 仅基础周）、mods 传模组目录名，null = 该来源全部。
     * CustomCharts 不走这里，仍由 enterContentMode 处理。
     */
    public function applySourceFilter(filter:String, sub:String = null):Void
    {
        sourceFilter = (filter == null || filter.length == 0) ? 'all' : filter;
        sourceSubFilter = (sub != null && sub.length > 0) ? sub : null;
        // 选完就写进全局存档：重启仍停在同一来源，首启引导也不会再弹
        ClientPrefs.data.freeplaySource = sourceFilter;
        ClientPrefs.data.freeplaySourceSub = (sourceSubFilter == null) ? '' : sourceSubFilter;
        ClientPrefs.data.freeplaySourceChosen = true;
        ClientPrefs.saveFreeplayViewState();
        Paths.setChartContext(null, null);
        Mods.currentModDirectory = null;
        onModFolderChanged();
    }

    /** 当前来源筛选是否命中这首歌。原版与模组靠 folder 区分：空 folder = 原版。 */
    function matchesSourceFilter(song:NewSongMetaData):Bool
    {
        if (song == null) return false;

        if (sourceFilter == 'vanilla')
        {
            if (song.folder != null && song.folder.length > 0) return false;
            if (sourceSubFilter == null) return true;
            if (sourceSubFilter == SOURCE_VANILLA_BASE) return song.contentRoot == null;
            return song.contentRoot == sourceSubFilter;
        }
        if (sourceFilter == 'mods')
        {
            if (song.folder == null || song.folder.length == 0) return false;
            if (sourceSubFilter == null) return true;
            return song.folder == sourceSubFilter;
        }
        return true;
    }

    override function create()
    {
        if (!ClientPrefs.data.keepSongAssetsOnFreeplay)
        {
            Paths.clearStoredMemory();
            Paths.clearUnusedMemory();
        }
        persistentUpdate = true;
        PlayState.isStoryMode = false;
        freeplaySongCache = loadFreeplaySongCache();
        // 增量落盘的计时基准：不设的话第一帧就会判定「距上次写盘很久」直接写一次
        lastCacheSaveAt = haxe.Timer.stamp();
        idleSinceEmpty = 0;
        idleInput = 0;
        lastWindowSelected = -1;
        WeekData.reloadWeekFiles(false);
        // 恢复上次的来源：原版与模组不再混排，进 Freeplay 直接落在上次那一栏
        if (ClientPrefs.data.freeplaySource != null && ClientPrefs.data.freeplaySource.length > 0)
            sourceFilter = ClientPrefs.data.freeplaySource;
        sourceSubFilter = (ClientPrefs.data.freeplaySourceSub != null && ClientPrefs.data.freeplaySourceSub.length > 0)
            ? ClientPrefs.data.freeplaySourceSub : null;
        options.keoptions.KEOptionsMenu.isFreeplay = true;
        options.keoptions.KEOptionsMenu.onPlayState = false;

        #if DISCORD_ALLOWED
        DiscordClient.changePresence("In the Freeplay Menu", null);
        #end

        // 一首都没有也照样把界面建出来：顶栏（来源 / 模组文件夹 / 工具栏）必须留着，
        // 玩家才能在界面里切到别的模组或内容包，而不是被全屏错误页卡到只能重启。
        var hasSongs:Bool = loadSongs();

        Mods.loadTopMod();
        // 存档里记的"上次浏览的模组文件夹"优先于 loadTopMod 的"第一个启用模组"
        if (!isContentMode() && ClientPrefs.data.freeplayLastModFolder != null
            && ClientPrefs.data.freeplayLastModFolder.length > 0)
            Mods.currentModDirectory = ClientPrefs.data.freeplayLastModFolder;
        if (isContentMode())
            Mods.currentModDirectory = ClientPrefs.data.customChartModFolder;

        SongArtConfig.loadAllConfigs();
        SongMetaConfig.loadAllConfigs();
        // 艺术图与背景按当前歌曲懒加载，避免歌曲/模组数量把 Freeplay 入口峰值推高。

        // 从 PlayState / 编辑器回来：先按快照还原过滤视图与选中歌，再做下面的下标钳制。
        // 这一步必须在 buildBackground / initializeSelection 之前 —— 它俩都按 curSelected 取歌。
        restoreReturnSelection();

        if (curSelected >= songs.length || curSelected < 0)
            curSelected = 0;

        buildBackground();
        buildArtDisplays();
        // 星星火焰评级：紧跟封面之后 add —— 层级在封面之上、但在卡片和右上信息文本之下
        // （PLAYER/RATING 那两行要压在评级上面，所以必须比 buildInfoPanel 早）
        buildDifficultyStars();
        buildCardLayer();
        buildInfoPanel();
        buildSearchBar();
        buildStatusOverlay();
        buildBottomBar();
        buildEmptyHint();

        if (hasSongs)
            initializeSelection();
        else
        {
            // 空列表：难度码位先落回 0，免得 Difficulty.getString(-1) 取到空串
            curDifficulty = 0;
            updateEmptyState();
        }

        FlxG.mouse.visible = true;

        // 整个存档第一次进 Freeplay：先让玩家选原版还是模组，别把两堆歌混在一个列表里
        pendingSourcePicker = !ClientPrefs.data.freeplaySourceChosen;

        startRankAnimIfPending();

        super.create();
    }

    /**
     * 收集周定义并展开成歌曲列表（含 ModFolder 分组与来源筛选）。
     * 返回 false 表示没有可显示的歌曲 —— 注意这里**不再切 ErrorState**：
     * 界面照建（顶栏可用），由调用方决定显示空列表提示。
     */
    private function loadSongs():Bool
    {
        if (WeekData.weeksList.length < 1 && !isContentMode())
        {
            emptyReason = Language.getPhrase('freeplay_empty_no_weeks', 'No weeks found. Check your mods folder.');
            return false;
        }

        for (i in 0...WeekData.weeksList.length)
        {
            if (weekIsLocked(WeekData.weeksList[i])) continue;

            var leWeek:WeekData = WeekData.weeksLoaded.get(WeekData.weeksList[i]);

            WeekData.setDirectoryFromWeek(leWeek);
            for (song in leWeek.songs)
            {
                var colors:Array<Int> = song[2];
                if (colors == null || colors.length < 3)
                    colors = [146, 113, 253];
                addSong(song[0], i, song[1], FlxColor.fromRGB(colors[0], colors[1], colors[2]));
            }
        }

        allSongs = songs.copy();
        if (ClientPrefs.data.freeplayModFolder)
        {
            for (song in allSongs)
            {
                var folder = (song.folder == null || song.folder.length == 0) ? "base" : song.folder;
                if (!songsByFolder.exists(folder))
                    songsByFolder.set(folder, []);
                songsByFolder.get(folder).push(song);
            }
        }

        if (isContentMode())
        {
            songs = [];
            Paths.currentChartDirectory = null;
            #if sys
            loadCustomChartSongs();
            #end
        }
        else if (sourceFilter != 'all')
        {
            var filtered:Array<NewSongMetaData> = [];
            for (song in allSongs)
                if (matchesSourceFilter(song)) filtered.push(song);
            songs = filtered;
        }

        if (songs.length == 0)
        {
            emptyReason = isContentMode()
                ? Language.getPhrase('freeplay_empty_no_charts', 'No custom charts in this folder.')
                : Language.getPhrase('freeplay_empty_no_songs', 'No songs match the current filter.');
            return false;
        }

        emptyReason = '';
        return true;
    }

    /** 背景：menuDesat 底图 + 马赛克 shader + freeplayspace 的星空与角光。 */
    private function buildBackground():Void
    {
        // 空列表时没有选中歌可参考，退回当前模组目录
        var folder:String = (curSelected >= 0 && curSelected < songs.length)
            ? songs[curSelected].folder : Mods.currentModDirectory;
        var menuBgGraphic:Dynamic = getMenuDesatGraphicForFolder(folder);
        // loadGraphic 的返回类型是 FlxSprite，链式写法会被推断成父类，这里分两行
        menuBg = new FlxFilteredSprite();
        menuBg.loadGraphic(menuBgGraphic);
        menuBg.antialiasing = ClientPrefs.data.antialiasing;
        menuBg.alpha = 1;
        add(menuBg);
        menuBg.screenCenter();

        bgEffect = new MosaicEffect();
        applyBackgroundShaderMode();

        if (!ClientPrefs.data.freeplayspace) return;

        space = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        space.antialiasing = ClientPrefs.data.antialiasing;
        space.updateHitbox();
        space.scrollFactor.set();
        space.alpha = 1;
        add(space);

        starsBG = new FlxBackdrop(Paths.image('starBG'));
        starsBG.setPosition(111.3, 67.95);
        starsBG.antialiasing = true;
        starsBG.updateHitbox();
        starsBG.scrollFactor.set();
        starsBG.alpha = 1;
        add(starsBG);

        starsFG = new FlxBackdrop(Paths.image('starFG'));
        starsFG.setPosition(54.3, 59.45);
        starsFG.updateHitbox();
        starsFG.antialiasing = true;
        starsFG.scrollFactor.set();
        starsFG.alpha = 1;
        add(starsFG);

        cornerGlow = new FlxSprite().loadGraphic(Paths.image('freeplay/backGlow'));
        cornerGlow.antialiasing = true;
        cornerGlow.updateHitbox();
        cornerGlow.scrollFactor.set();
        cornerGlow.color = FlxColor.RED;
        cornerGlow.alpha = 0.7;
        cornerGlow.x = FlxG.width - cornerGlow.width + 100;
        cornerGlow.y = FlxG.height - cornerGlow.height + 120;
        add(cornerGlow);
    }

    /** 歌曲图 / 角色图 / 专辑封面三个右侧展示层。 */
    private function buildArtDisplays():Void
    {
        characterArtDisplay = new CharacterArtDisplay();
        add(characterArtDisplay);

        songArtDisplay = new SongArtDisplay();
        add(songArtDisplay);

        // 专辑封面：没配 characterArt 的歌由它顶上右侧同一个位置（判断在 showCharacterForIndex）
        albumArtDisplay = new AlbumArtDisplay();
        add(albumArtDisplay);
    }

    /**
     * 官方星星难度显示（只给原版周 + VanillaSongs 拓展包，判断在 updateDifficultyStars）。
     * 摆位不在这里定 —— DifficultyStars 自己按专辑封面的可见矩形算（星星行居中压在上沿）。
     * add 的时机决定层级：这里在封面之后、卡片与右上信息文本之前，所以文字压在评级上面。
     */
    private function buildDifficultyStars():Void
    {
        // 设置里关掉就不建 —— 顺手省掉一次图集加载；所有调用点都判了 null
        if (!ClientPrefs.data.freeplayStars) return;

        difficultyStars = new DifficultyStars();
        add(difficultyStars);
        updateStarsAnchor();
    }

    /**
     * 卡片层级锚点 + 滚动控制器。
     * 卡片是懒加载的：ensureCard 会把新卡插到 cardLayer 之前，保证画在背景之上、UI 之下。
     */
    private function buildCardLayer():Void
    {
        initializeCardSlots();

        cardUnderLayer = new FlxSprite();
        cardUnderLayer.visible = false;
        cardUnderLayer.active = false;
        add(cardUnderLayer);

        cardLayer = new FlxSprite();
        cardLayer.visible = false;
        cardLayer.active = false;
        add(cardLayer);

        cardScrollPos = curSelected * CARD_SPACING;
        cardScroller = createCardScroller();
        add(cardScroller);
    }

    /** 右上角成绩区 + 右下角曲目信息 + 顶栏 + 难度 carousel。 */
    private function buildInfoPanel():Void
    {
        scoreText = new FlxText(FlxG.width * 0.7, 85, 0, "", 32);
        scoreText.antialiasing = ClientPrefs.data.antialiasing;
        scoreText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, RIGHT);

        scoreBG = new FlxFilteredSprite(scoreText.x - 6, 85);
        scoreBG.makeGraphic(1, 66, 0xFF000000);
        scoreBG.alpha = 0.8;
        scoreBG.filters = [new BlurFilter(40, 40, BitmapFilterQuality.HIGH)];
        add(scoreBG);
        add(scoreText);

        diffText = new FlxText(scoreText.x, scoreText.y + 36, 0, "", 24);
        diffText.antialiasing = ClientPrefs.data.antialiasing;
        diffText.font = scoreText.font;
        add(diffText);

        // 难度默认由下方 carousel 展示。这个控件留着不删 —— changeDiff 和
        // positionHighscore 还在写它的 text / x；carousel 被设置关掉时靠它顶上，
        // 否则关掉难度方块后就完全看不到当前难度了。
        diffText.visible = !ClientPrefs.data.freeplayDiffCarousel;

        noteCountText = new FlxText(scoreText.x, scoreText.y + 66, 0, "", 20);
        noteCountText.antialiasing = ClientPrefs.data.antialiasing;
        noteCountText.font = scoreText.font;
        noteCountText.color = 0xFFAAAAAA;
        add(noteCountText);

        // Note 数下面一行：BPM: 基础 (最低~最高)。
        // 原来这里是 "RATING: x" —— 难度系数已经由下方难度方块展示，这一行让给 BPM
        // （卡面上的 BPM 指示器已移除，见 FreeplayCard）。
        bpmText = new FlxText(scoreText.x, scoreText.y + 90, 0, "", 20);
        bpmText.antialiasing = ClientPrefs.data.antialiasing;
        bpmText.font = scoreText.font;
        bpmText.color = 0xFFAAAAAA;
        add(bpmText);

        // 右下角补充信息：音乐人 / 谱师 / 游玩次数（FE 风格，纯文字，无面板）
        // 往下挪，给难度 carousel 让位（carousel 占 FlxG.height*0.75 上下各 28px）
        musicanText = makeSongMetaText(FlxG.height - 140);
        charterText = makeSongMetaText(FlxG.height - 116);
        playCountText = makeSongMetaText(FlxG.height - 92);
        add(musicanText);
        add(charterText);
        add(playCountText);

        if (ClientPrefs.data.freeplayspace)
        {
            topBar = new FlxFilteredSprite(0, 0 );
            topBar.loadGraphic(Paths.image('freeplay/topBar'));
            topBar.alpha = 0.8;
            add(topBar);
        }
        else
        {
            topBar = new FlxFilteredSprite(-100, -75);
            topBar.makeGraphic(FlxG.width + 200, 185, 0xFF000000);
            topBar.filters = [new BlurFilter(40, 40, BitmapFilterQuality.HIGH)];
            topBar.alpha = 0.75;
            add(topBar);
        }

        // 必须在 topBar 之后 add —— 卡片都插在 cardLayer 之前，只有排在 topBar 后面的
        // 元素才画在卡片之上。中心 x 取 FlxG.width - 200，和角色图/专辑封面的中心对齐。
        // 设置里关掉就不建；键盘左右切难度照旧，点击相关的调用点都判了 null。
        if (ClientPrefs.data.freeplayDiffCarousel)
        {
            difficultyCarousel = new DifficultyCarousel(FlxG.width - 200, FlxG.height * 0.75);
            add(difficultyCarousel);
        }
    }

    /** 顶部搜索栏（Win10 风格搜索框）。过滤器模式常驻可输入，SubState 模式只当入口。 */
    private function buildSearchBar():Void
    {
        if (!ClientPrefs.data.freeplaySearch) return;

        var barW:Float = 320;
        var barH:Float = 34;
        searchBar = new Win10SearchBar((FlxG.width - barW) * 0.5, 8, barW, barH, 15, true, true, Paths.font('vcr.ttf'));
        searchBar.setPlaceholder(Language.getPhrase('freeplay_search_placeholder', 'Search songs...'));
        searchBar.readOnly = !ClientPrefs.data.freeplaySearchInline;
        searchBar.onChange = function(_oldText:String, newText:String) pendingFilterQuery = newText;
        // 失焦 / 回车都要让 BACK 让位一帧，否则同帧的 controls.BACK 会直接退到主菜单
        searchBar.onUnfocus = function() searchKeyGuard = 0.1;
        searchBar.onSubmit = function(_) searchKeyGuard = 0.1;
        if (searchBar.readOnly)
            searchBar.onClick = function() openSearchSubstate();
        add(searchBar);

        // 从 PlayState 回来时把上次的关键词填回搜索框。
        // setText 不触发 onChange，列表在 create 早期（restoreReturnSelection）就已经还原好了。
        if (filterRawQuery.length > 0) searchBar.setText(filterRawQuery);

        // 命中计数只服务过滤器模式；SubState 模式下没有"列表被筛掉"这回事
        if (ClientPrefs.data.freeplaySearchInline)
        {
            searchCountText = new FlxText(0, 0, 0, '', 14);
            searchCountText.antialiasing = ClientPrefs.data.antialiasing;
            searchCountText.setFormat(Paths.font('vcr.ttf'), 14, FlxColor.GRAY, LEFT);
            searchCountText.x = (FlxG.width + barW) * 0.5 + 12;
            searchCountText.y = 8 + (barH - 14) * 0.5;
            searchCountText.scrollFactor.set();
            searchCountText.visible = false;
            add(searchCountText);
            // 还原的过滤视图要一进来就把 "N / 总数" 显示出来
            updateSearchCount();
        }
    }

    /** 左上角来源标签（平行四边形按钮框，宽度随文字长度变化）。 */
    private function buildStatusOverlay():Void
    {
        var selectedSong:NewSongMetaData = (curSelected >= 0 && curSelected < songs.length) ? songs[curSelected] : null;
        modFolderText = new FlxText(10, MOD_FOLDER_TEXT_Y, 0, getModFolderDisplayText(selectedSong), 24);
        modFolderText.antialiasing = ClientPrefs.data.antialiasing;
        modFolderText.setFormat(Paths.font("vcr.ttf"), 24, ToolBarButton.COLOR_LABEL, LEFT);
        add(modFolderText);
        rebuildModFolderFrame();
    }

    /** 更新来源标签文字并按新宽度重建平行四边形按钮框。 */
    private function setModFolderText(value:String):Void
    {
        if (modFolderText == null) return;
        modFolderText.text = value;
        rebuildModFolderFrame();
    }

    /** 按当前文字宽度重建底/描边；宽度没变时复用现有精灵。 */
    private function rebuildModFolderFrame():Void
    {
        if (modFolderText == null) return;

        var textW:Float = (modFolderText.textField != null) ? modFolderText.textField.textWidth : modFolderText.width;
        if (textW < 0) textW = 0;
        var frameW:Float = Math.ceil(textW + 2 * (MOD_FOLDER_SKEW + MOD_FOLDER_PAD_X));
        var textH:Float = modFolderText.height;
        if (textH <= 0) textH = 24;

        modFolderText.x = MOD_FOLDER_BTN_X + MOD_FOLDER_SKEW + MOD_FOLDER_PAD_X;
        modFolderText.y = MOD_FOLDER_TEXT_Y;

        if (modFolderBg != null && modFolderOutline != null && Math.abs(frameW - modFolderFrameWidth) < 0.5)
            return;

        var frameY:Float = MOD_FOLDER_TEXT_Y + (textH - MOD_FOLDER_BTN_H) * 0.5;
        var slant:Float = Math.sqrt(MOD_FOLDER_SKEW * MOD_FOLDER_SKEW + MOD_FOLDER_BTN_H * MOD_FOLDER_BTN_H);
        var ox:Float = MOD_FOLDER_BORDER * (slant / MOD_FOLDER_BTN_H);

        var newOutline:SlantQuad = new SlantQuad(MOD_FOLDER_BTN_X - ox, frameY - MOD_FOLDER_BORDER,
            frameW + ox * 2, MOD_FOLDER_BTN_H + MOD_FOLDER_BORDER * 2, MOD_FOLDER_SKEW,
            ToolBarButton.COLOR_OUTLINE, 1);
        var newBg:SlantQuad = new SlantQuad(MOD_FOLDER_BTN_X, frameY, frameW, MOD_FOLDER_BTN_H,
            MOD_FOLDER_SKEW, ToolBarButton.COLOR_NORMAL, 1);

        if (modFolderOutline != null)
        {
            FlxTween.cancelTweensOf(modFolderOutline);
            remove(modFolderOutline, true);
            modFolderOutline.destroy();
        }
        if (modFolderBg != null)
        {
            FlxTween.cancelTweensOf(modFolderBg);
            remove(modFolderBg, true);
            modFolderBg.destroy();
        }

        modFolderOutline = newOutline;
        modFolderBg = newBg;
        modFolderFrameWidth = frameW;

        var textIndex:Int = members.indexOf(modFolderText);
        if (textIndex < 0)
        {
            add(newOutline);
            add(newBg);
        }
        else
        {
            insert(textIndex, newOutline);
            insert(textIndex + 1, newBg);
        }

        modFolderVisualState = -1;
        refreshModFolderVisual();
    }

    /** 按悬停 / 按下 / 禁用状态刷新按钮框配色，状态未变不重复起 tween。 */
    private function refreshModFolderVisual():Void
    {
        if (modFolderBg == null || modFolderOutline == null || modFolderText == null) return;

        var canPick:Bool = ClientPrefs.data.freeplayModFolder || (songs != null && songs.length == 0);
        var state:Int = !canPick ? 3 : (modTextPressed ? 2 : (modFolderHovered ? 1 : 0));
        if (state == modFolderVisualState) return;
        modFolderVisualState = state;

        var wantBg:FlxColor = ToolBarButton.COLOR_NORMAL;
        var wantOutline:FlxColor = ToolBarButton.COLOR_OUTLINE;
        var wantLabel:FlxColor = ToolBarButton.COLOR_LABEL;
        var bgAlpha:Float = 1;
        var outlineAlpha:Float = 1;
        var labelAlpha:Float = 1;

        switch (state)
        {
            case 2:
                wantBg = UITheme.accent;
                wantOutline = UITheme.accent;
                wantLabel = UITheme.textOnAccent;
            case 1:
                wantBg = FlxColor.interpolate(ToolBarButton.COLOR_NORMAL, UITheme.accent, 0.22);
                wantOutline = UITheme.accentHover;
                wantLabel = FlxColor.WHITE;
            case 3:
                bgAlpha = 0.45;
                outlineAlpha = 0.45;
                labelAlpha = 0.65;
            default:
        }

        modFolderBg.alpha = bgAlpha;
        modFolderOutline.alpha = outlineAlpha;
        modFolderText.alpha = labelAlpha;

        FlxTween.cancelTweensOf(modFolderBg);
        FlxTween.cancelTweensOf(modFolderOutline);
        FlxTween.cancelTweensOf(modFolderText);

        if (state == 2)
        {
            modFolderBg.color = wantBg;
            modFolderOutline.color = wantOutline;
            modFolderText.color = wantLabel;
        }
        else
        {
            FlxTween.color(modFolderBg, MOD_FOLDER_FADE, modFolderBg.color, wantBg, {ease: FlxEase.quadOut});
            FlxTween.color(modFolderOutline, MOD_FOLDER_FADE, modFolderOutline.color, wantOutline, {ease: FlxEase.quadOut});
            FlxTween.color(modFolderText, MOD_FOLDER_FADE, modFolderText.color, wantLabel, {ease: FlxEase.quadOut});
        }
    }

    /**
     * 空列表提示层：只有文字，不铺黑幕 —— 顶栏（来源 / 模组文件夹 / 工具栏）
     * 必须保持可见可点，玩家才能自己切到有歌的模组或内容包。
     */
    private function buildEmptyHint():Void
    {
        emptyHint = new FlxText(0, FlxG.height * 0.36, FlxG.width, '', 24);
        emptyHint.antialiasing = ClientPrefs.data.antialiasing;
        emptyHint.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
        emptyHint.borderSize = 1.5;
        emptyHint.scrollFactor.set();
        emptyHint.visible = false;
        add(emptyHint);
    }

    /** 空列表时没有更具体原因可写，就按当前浏览模式给一句话。 */
    private function defaultEmptyReason():String
        return isContentMode()
            ? Language.getPhrase('freeplay_empty_no_charts', 'No custom charts in this folder.')
            : Language.getPhrase('freeplay_empty_no_songs', 'No songs match the current filter.');

    /** songs 是否为空 → 刷新空列表提示、并把「有歌才有意义」的控件收起来。 */
    private function updateEmptyState():Void
    {
        var empty:Bool = (songs == null || songs.length == 0);

        if (emptyHint != null)
        {
            emptyHint.visible = empty;
            if (empty)
            {
                var reason:String = (emptyReason != null && emptyReason.length > 0)
                    ? emptyReason
                    : defaultEmptyReason();

                emptyHint.text = Language.getPhrase('freeplay_empty_title', 'NO SONGS AVAILABLE')
                    + '\n\n' + reason;
                // 搜索把列表筛空时，玩家该改的是关键词而不是模组 —— 别再提示去左上角换包
                if (filterAppliedQuery.length == 0)
                    emptyHint.text += '\n\n' + Language.getPhrase('freeplay_empty_hint',
                        'Pick another mod or content pack from the folder name in the top-left corner.');
                emptyHint.screenCenter(X);
            }
            else
                emptyHint.text = '';
        }

        // 难度轮盘是按选中歌的难度表建的，没有歌时留着只会显示上一首的档位
        if (difficultyCarousel != null)
            difficultyCarousel.visible = !empty;
    }

    /** 底部提示条 + ToolBar + Replay 按钮 + 试听播放器。 */
    private function buildBottomBar():Void
    {
        bottomString = Language.getPhrase("freeplay_tip", "Press SPACE to listen to the Song / Press CTRL to open the Gameplay Changers Menu / Press RESET to Reset your Score and Accuracy.");
        var size:Int = 16;

        if (ClientPrefs.data.toolBar)
        {
            toolBar = new ToolBar(this, FlxG.width + 200, 50);
            add(toolBar);

            bottomBG = new FlxFilteredSprite(0, FlxG.height - 26);
            bottomBG.makeGraphic(FlxG.width, 26, 0xFF000000);
            bottomBG.alpha = 0;
            add(bottomBG);

            bottomText = new FlxText(bottomBG.x, bottomBG.y + 4, FlxG.width, bottomString, size);
            bottomText.alpha = 0;
            bottomText.setFormat(Paths.font("vcr.ttf"), size, FlxColor.WHITE, CENTER);
            bottomText.scrollFactor.set();
            add(bottomText);
        }
        else
        {
            bottomBG = new FlxFilteredSprite(0, FlxG.height - 26);
            bottomBG.makeGraphic(FlxG.width +200, 30, 0xFF000000);
            bottomBG.alpha = 0.6;
            bottomBG.filters = [new BlurFilter(4, 4, BitmapFilterQuality.HIGH)];
            add(bottomBG);

            bottomText = new FlxText(bottomBG.x, bottomBG.y + 4, FlxG.width, bottomString, size);
            bottomText.antialiasing = ClientPrefs.data.antialiasing;
            bottomText.setFormat(Paths.font("vcr.ttf"), size, FlxColor.WHITE, CENTER);
            bottomText.scrollFactor.set();
            add(bottomText);
        }

        replayButton = new FlxSprite(FlxG.width - 200, 0);
        replayButton.loadGraphic(Paths.image('replay'));
        replayButton.antialiasing = ClientPrefs.data.antialiasing;
        replayButton.scrollFactor.set();
        replayButton.setGraphicSize(200, 100);
        replayButton.updateHitbox();
        replayButton.alpha = 0.8;
        add(replayButton);

        musicPlayer = new MusicPlayerLegacy(this);
        add(musicPlayer);
    }

    /** 首屏选中项：颜色 / 难度列表 / 成绩 / 艺术图 / 卡片摆位一次定好。 */
    private function initializeSelection():Void
    {
        menuBg.color = songs[curSelected].color;
        intendedColor = menuBg.color;
        lerpSelected = curSelected;

        curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(lastDifficultyName)));

        // 内容根 + 变体 / 难度表要在第一批 Highscore / Difficulty 查询之前写好，
        // 否则 PicoMix 的档位键会拼成 base 的（-easy 而不是 -pico-easy）。
        applySelectionContext(songs[curSelected]);

        changeDiff();
        // carousel 在 create 早期就 new 出来了，但那时 Difficulty.list 还没定；
        // 这里（loadFromWeek / setCustomDifficultyList 之后）才是首次填充。
        rebuildDifficultyCarousel();
        showArtForIndex(curSelected, false);
        showCharacterForIndex(curSelected, false);
        updateCornerGlow();
        updateCardsPosition();
        updateCardsRating();
        updateSongInfoTexts();
    }


    override function closeSubState()
    {
        persistentUpdate = true;
        // 子状态期间本 state 暂停更新，鼠标的按下/松开事件都没被处理，
        // 恢复更新前先丢掉过期的输入状态，否则第一帧会被误判成拖拽而取消跳转
        if (cardScroller != null)
            cardScroller.resetInputState();
        cardPressedIndex = -1; // 卡片点击候选同理，防止子状态残留的按下被当成松手点击
        super.closeSubState();

        // 选择器关掉了才允许重建卡片（切换期间 inModFolderSelector 会挡住全部摆位逻辑）
        if (cardsNeedRefresh && !inModFolderSelector)
            refreshCardsAfterSourceChange();

        refreshCurrentSelectionAfterSubState();
    }

    private function refreshCurrentSelectionAfterSubState():Void
    {
        if (songs == null || songs.length == 0)
            return;

        if (curSelected < 0 || curSelected >= songs.length)
            curSelected = 0;

        updateSongInfoTexts();
        updateCardDifficultyInfo();
        refreshIntendedFC(); // 重置成绩后 FC 也可能被清掉，重读一次（要在 updateTexts 之前）
        updateTexts();
        rebuildDifficultyCarousel();

        updateCardsRating();
        // 选中卡可能落在可视范围之外（子状态里滚动过），单独补一次
        if (curSelected >= 0 && curSelected < cards.length && cards[curSelected] != null)
            cards[curSelected].updateRatingSprite();
    }

    public function addSong(songName:String, weekNum:Int, songCharacter:String, color:Int)
    {
        var song = new NewSongMetaData(songName, weekNum, songCharacter, color);
        
        var weekData = WeekData.weeksLoaded.get(WeekData.weeksList[weekNum]);
        var difficulties:Array<String> = [];
        
        if (weekData != null)
        {
            WeekData.setDirectoryFromWeek(weekData);
            Difficulty.loadFromWeek(weekData);
            
            if (weekData.difficulties != null && weekData.difficulties.length > 0)
            {
                var diffStr:String = weekData.difficulties;
                difficulties = diffStr.split(',');
                for (i in 0...difficulties.length)
                {
                    difficulties[i] = difficulties[i].trim();
                }
                Difficulty.copyFrom(difficulties);
            }
            else
            {
                difficulties = Difficulty.defaultList.copy();
            }

            // 从 week.json 的 songs 元组里取音乐人 / 谱师（旧版 3 元组会返回 null）
            var songEntry:Array<Dynamic> = WeekData.findSongEntry(weekData, songName);
            if (songEntry != null)
            {
                song.songMusican = WeekData.getSongMusican(songEntry);
                song.songCharters = WeekData.getSongCharters(songEntry);
                song.contentRoot = weekData.contentRoot;
                song.variant = weekData.variant;
                song.variantLabel = weekData.variantLabel;
                #if sys
                applyMetadataCredits(song, weekData);
                #end
            }
        }
        else
        {
            trace('WARNING: Week data not found for week index $weekNum');
            difficulties = Difficulty.defaultList.copy();
        }

        applyVariantLabel(song);
        // 变体必须在算缓存键之前定下来：同名歌（Bopeebo）分布在 base / Erect / PicoMix，
        // 变体包改成标准档位后光靠 "folder|歌名" 会互相覆盖。
        var cacheKey:String = getFreeplaySongCacheKey(songName, song.folder, song.variant);

        var cachedEntry:Dynamic = freeplaySongCache.get(cacheKey);
        if (cachedEntry != null)
        {
            song.difficultyInfo = buildSongInfoMapFromCache(cachedEntry, difficulties);
            var missingDiffs:Array<String> = getMissingDifficulties(cachedEntry, difficulties, songName, song.folder, weekData);
            if (missingDiffs.length == 0)
            {
                songs.push(song);
                return;
            }
            var pendingDiffs:Array<String> = filterPendingDifficulties(songName, song.folder, weekData, missingDiffs);
            enqueueChartDiffs(song, weekData, cacheKey, pendingDiffs);
            songs.push(song);
            return;
        }

        var pendingDiffs:Array<String> = filterPendingDifficulties(songName, song.folder, weekData, difficulties);
        enqueueChartDiffs(song, weekData, cacheKey, pendingDiffs);
        songs.push(song);
    }

    /**
     * 把一首歌待解析的难度逐个入队。
     * 每个难度 = 一个独立任务 —— 旧实现是「一首歌的全部难度塞进一帧」，
     * 单帧 10~30ms，进去后连着掉两百多帧。
     */
    private function enqueueChartDiffs(song:NewSongMetaData, weekData:WeekData, cacheKey:String, diffs:Array<String>):Void
    {
        if (song == null || diffs == null || diffs.length == 0) return;

        // 窗口模式滚回来时要能重新入队，这里把上下文留一份
        songPreloadCtx.set(song, {weekData: weekData, cacheKey: cacheKey, diffs: diffs.copy()});

        // 不写缓存（只看可视范围）时先不铺开：让第一帧的 ensureWindowPreload
        // 按选中位置只补 ±PRELOAD_WINDOW，省掉几百个建完就丢的任务对象。
        if (!ClientPrefs.data.saveFreeplayCache) return;

        for (diffName in diffs)
        {
            enqueuePreloadTask({
                kind: 'chart',
                song: song,
                diffName: diffName,
                weekData: weekData,
                cacheKey: cacheKey,
                weight: 1
            });
        }
    }

    /**
     * 入队单个任务，并把它的进度权重累进总量。
     * 同一档已经在队列里就不重复入队（窗口模式会反复扫可视范围）。
     */
    private function enqueuePreloadTask(task:Dynamic):Void
    {
        var bucket:Array<Dynamic> = preloadBySong.get(task.song);
        if (bucket == null)
        {
            bucket = [];
            preloadBySong.set(task.song, bucket);
            pendingSongs.push(task.song);
        }

        for (existing in bucket)
        {
            if (existing.kind == task.kind && existing.diffName == task.diffName)
                return;
        }

        // 当前难度排最前：卡片上显示的正是这一档的时长 / 键数
        var currentDiff:String = Difficulty.getString(curDifficulty, false);
        if (task.kind == 'chart' && currentDiff != null && task.diffName == currentDiff)
            bucket.unshift(task);
        else
            bucket.push(task);

        convertTotal += (task.weight == null) ? 1 : task.weight;
    }

    /**
     * 剔除已确认没有谱面文件的难度。
     * isParsedSongInfoValid 会把解析失败（bpm 0）判为无效以便自愈，代价是坏谱面每轮都会
     * 被重新入队；这里靠 SongInfoParser 的缺失记录把它挡掉，只让真正缺文件的难度试一次。
     */
    private function filterPendingDifficulties(songName:String, folder:String, weekData:WeekData, difficulties:Array<String>):Array<String>
    {
        var pending:Array<String> = [];
        for (diffName in difficulties)
        {
            if (!SongInfoParser.isChartMissing(songName, folder, diffName, weekData))
                pending.push(diffName);
        }
        return pending;
    }

    #if sys
    private function loadCustomChartSongs():Void
    {
        var category:String = Paths.currentChartCategory;
        if (category == null || category.length == 0) category = ClientPrefs.data.customChartFolder;
        if (category == null || category.length == 0) category = 'custom';
        for (customSong in CustomChartData.load(category))
        {
            var displayName:String = (customSong.displayName != null && customSong.displayName.length > 0) ? customSong.displayName : customSong.name;
            // 数据包 meta.json 自带配色时用它，否则沿用默认紫色
            var chartColor:Int = (customSong.color != null) ? customSong.color : FlxColor.fromRGB(146, 113, 253);
            var chart:NewSongMetaData = new NewSongMetaData(displayName, -1, 'bf', chartColor);
            chart.folder = '';
            chart.customChart = new CustomChartMetadata(customSong);
            chart.difficultyInfo = cast chart.customChart.difficultyInfo;
            songs.push(chart);

            var missingInfo:Array<String> = [];
            for (difficulty in chart.customChart.difficulties)
            {
                // 已确认转换失败的难度不再入队，否则每轮都会重试同一批坏谱面
                if (!isParsedSongInfoValid(chart.difficultyInfo.get(difficulty))
                    && !CustomChartData.isChartFailed(chart.customChart.song, difficulty))
                    missingInfo.push(difficulty);
            }
            // 单难度任务：一首 3 档的歌 = 3 格，且每档可被时间预算截断。
            // 不写缓存时同样先不铺开 —— 交给 ensureWindowPreload 按选中位置补。
            if (ClientPrefs.data.saveFreeplayCache)
            {
                for (difficulty in missingInfo)
                {
                    enqueuePreloadTask({
                        kind: 'custom',
                        song: chart,
                        diffName: difficulty,
                        weekData: null,
                        cacheKey: null,
                        weight: 1
                    });
                }
            }
        }
    }

    #end

    private function loadCustomChart(index:Int):Bool
    {
        #if !sys
        return false;
        #else
        if (index < 0 || index >= songs.length || songs[index].customChart == null || !songs[index].customChart.isValid())
            return false;

        var chart:NewSongMetaData = songs[index];
        try
        {
            // Paths.currentChartCategory 保持"浏览分类"不动（可能是 'custom' 聚合），
            // 只写当前这首的目录与变体标志 —— 换回 Freeplay 时才能回到原来那一级列表。
            var difficultyName:String = Difficulty.getString(curDifficulty, false);
            var lowerDifficulty:String = difficultyName == null ? '' : difficultyName.toLowerCase();
            var hasVSlice:Bool = chart.customChart.category != null && chart.customChart.category.toLowerCase() == 'v_slice';
            var audioSuffix:String = hasVSlice && (lowerDifficulty == 'erect' || lowerDifficulty == 'pico') ? lowerDifficulty : null;
            Paths.setChartContext(Paths.currentChartCategory, chart.customChart.directory, hasVSlice, audioSuffix,
                chart.customChart.contentRoot, chart.customChart.artist, chart.customChart.charter);
            Mods.currentModDirectory = ClientPrefs.data.customChartModFolder;
            PlayState.chartCategory = Paths.currentChartCategory;
            PlayState.chartDirectory = Paths.currentChartDirectory;
            PlayState.chartHasVSliceMetadata = Paths.currentChartHasVSliceMetadata;
            PlayState.chartAudioSuffix = Paths.currentChartAudioSuffix;
            PlayState.chartContentRoot = Paths.currentContentRoot;
            PlayState.chartMetadataArtist = Paths.currentChartMetaArtist;
            PlayState.chartMetadataCharter = Paths.currentChartMetaCharter;
            var loaded:SwagSong = cast CustomChartData.loadChart(chart.customChart.song, difficultyName);

            if (loaded == null) return false;
            PlayState.SONG = loaded;
            // SONG.song 用"基础歌名"（内容包 = 数据目录名），不能用卡片显示名：
            // events / 音轨 / 舞台查找都按基础歌名拼路径。
            PlayState.SONG.song = chart.customChart.song.name;
            Song.loadedSongName = chart.customChart.song.name;
            // 与 Song.loadFromJson 对齐：先定下舞台的 directory，LoadingState.loadNextDirectory()
            // 才会把 currentLevel 设成它（内容包的舞台图在 <包>/week<N>/images/ 下）。
            StageData.loadDirectory(PlayState.SONG);
            return true;
        }
        catch (e:Dynamic)
        {
            trace('Failed to load custom chart: $e');
            return false;
        }
        #end
    }
    #if sys
    /**
     * 内容包 / base 歌的署名从包内 metadata 读（week 元组通常没有第 4/5 项）。
     * 内容包取 <contentRoot>/shared/data/<歌>；base 取 assets/shared/data/<歌>；mod 歌暂不走这里。
     */
    function applyMetadataCredits(song:NewSongMetaData, weekData:WeekData):Void
    {
        if (song == null) return;

        var songLower:String = Paths.formatToSongPath(song.songName);
        var dir:String = null;
        if (song.contentRoot != null && song.contentRoot.length > 0)
            dir = '${song.contentRoot}/shared/data/$songLower';
        else if (weekData == null || weekData.folder == null || weekData.folder.length == 0)
            dir = Paths.getSharedPath('data/$songLower');

        if (dir == null) return;
        var credits = CustomChartData.readMetadataCredits(dir);
        if (credits == null) return;
        song.metaArtist = credits.artist;
        song.metaCharter = credits.charter;
    }
    #end

    /**
     * 变体标签（week.json 的 variantLabel，如 'Pico Mix'）只改展示名。
     * songName 保持原样 —— 谱面 / 音轨 / 存档 / 回放全是按它拼的。
     */
    private function applyVariantLabel(song:NewSongMetaData):Void
    {
        if (song == null) return;
        var label:String = song.variantLabel;
        song.displayName = (label != null && label.length > 0)
            ? '${song.songName} ($label)'
            : song.songName;
    }

    private function getFreeplaySongCacheKey(songName:String, folder:String, ?variant:String):String
    {
        // 变体包的歌名与原曲重名（Bopeebo 同时存在于 base / Erect / PicoMix），
        // 档位名又已经统一成 Easy/Normal/Hard —— 不带变体前缀的话，两条缓存条目
        // 会共用同一个键、同名字段互相覆盖，显示出来的 BPM / 评级会串。
        // 无变体时不加前缀，base / mod 的旧键保持不变，不触发全量重算。
        var prefix:String = (variant != null && variant.length > 0) ? variant + '|' : '';
        return prefix + (folder == null ? '' : folder) + '|' + songName;
    }

    private function isSongCacheEntryValid(entry:Dynamic, difficulties:Array<String>):Bool
    {
        if (entry == null || entry.data == null) return false;
        for (diffName in difficulties)
        {
            if (Reflect.field(entry.data, diffName) == null) return false;
        }
        return true;
    }

    private function buildSongInfoMapFromCache(entry:Dynamic, difficulties:Array<String>):Map<String, ParsedSongInfo>
    {
        var result:Map<String, ParsedSongInfo> = new Map();
        if (entry == null || entry.data == null)
            return result;

        for (diffName in difficulties)
        {
            var info:Dynamic = Reflect.field(entry.data, diffName);
            if (isParsedSongInfoValid(info))
                result.set(diffName, cast info);
        }
        return result;
    }

    /**
     * 缓存里仍然缺的难度。
     * entry.missing 记的是「已确认解析失败 + 当时的谱面时间戳」：谱面没改动就不再重试，
     * 改动过（或后来补上，时间戳从 0 变成非 0）会自动重新入队。
     */
    private function getMissingDifficulties(entry:Dynamic, difficulties:Array<String>, songName:String, folder:String, weekData:WeekData):Array<String>
    {
        var missing:Array<String> = [];
        if (entry == null || entry.data == null)
            return difficulties.copy();

        for (diffName in difficulties)
        {
            if (isParsedSongInfoValid(Reflect.field(entry.data, diffName))) continue;
            if (isMissingRecorded(entry, songName, folder, diffName, weekData)) continue;
            missing.push(diffName);
        }
        return missing;
    }

    /** 缓存里记过这个难度失败、且谱面自那以后没被改动过 → 不再重试。 */
    private function isMissingRecorded(entry:Dynamic, songName:String, folder:String, diffName:String, weekData:WeekData):Bool
    {
        if (entry == null || entry.missing == null) return false;
        if (!Reflect.hasField(entry.missing, diffName)) return false;

        var recorded:Float = Reflect.field(entry.missing, diffName);
        return SongInfoParser.getChartStamp(songName, folder, diffName, weekData) == recorded;
    }

    /** 缓存条目必须具备的字段，与 cacheFieldFor 写入的字段一一对应。 */
    static var CACHE_REQUIRED_FIELDS:Array<String> = [
        'bpm', 'bpmMin', 'bpmMax', 'length', 'formattedLength', 'noteCount', 'keyCount',
        'playerNoteCount', 'opponentNoteCount', 'difficultyRating',
        'difficultyRatingPlayer', 'difficultyRatingOpponent',
        'difficultyRatingCoop', 'ratingText', 'ratingColor'
    ];

    private function isParsedSongInfoValid(info:Dynamic):Bool
    {
        if (info == null)
            return false;

        var requiredFields:Array<String> = CACHE_REQUIRED_FIELDS;
        for (field in requiredFields)
        {
            if (!Reflect.hasField(info, field) || Reflect.field(info, field) == null)
                return false;
        }

        // album 只要求"键存在"，不要求非空 —— 没有专辑的歌写的就是 null。
        // 这同时是缓存格式的门：加 album 之前写的缓存条目没有这个键，会被判无效、
        // 整条重新解析一次。少了它，旧缓存永远命中，专辑封面一直拿不到 id。
        if (!Reflect.hasField(info, 'album'))
            return false;

        // starRating 同 album 的先例：加字段前的老缓存没有这个键，判无效重算一次，
        // 否则旧缓存永远命中、官方星星永远显示不出来。
        if (!Reflect.hasField(info, 'starRating'))
            return false;

        // 谱面解析失败时 SongInfoParser 会兜一份 getDefaultInfo()（bpm 0 / 时长 0），
        // 它的字段是齐的、能通过上面所有检查 —— 一旦被当成"有效"写进缓存就再也重算不了，
        // 之后就算修好解析逻辑，Freeplay 上也永远显示 BPM/LENGTH/KEYS: --、评级 0。
        // 变体难度（'Pico Easy' 那轮拼不出 -pico-easy 时的表现）就是这么把空值焊死进缓存的，
        // 所以这里把 bpm <= 0 也判为"没解析成功"：每轮重新入队重算，缓存能自愈。
        var cachedBpm:Float = Reflect.field(info, 'bpm');
        if (cachedBpm <= 0)
            return false;

        return true;
    }

    /** 单个难度的缓存字段。字段表必须与 CACHE_REQUIRED_FIELDS 保持一致。 */
    private function cacheFieldFor(info:ParsedSongInfo):Dynamic
    {
        if (info == null) return null;
        return {
            bpm: info.bpm,
            // BPM 变化范围（右上角 "BPM: 基础 (最低~最高)"）。漏写会让缓存条目永远缺键、
            // 每次都走不到括号；已加进 requiredFields，旧缓存条目会被判无效重算一次。
            bpmMin: info.bpmMin,
            bpmMax: info.bpmMax,
            length: info.length,
            formattedLength: info.formattedLength,
            noteCount: info.noteCount,
            // 必须与 requiredFields 保持一致：漏写会让缓存条目永远缺这个字段，
            // 卡片 KEYS 变成 --，而且因为校验也漏了它，旧条目一直"有效"、不会重算。
            keyCount: info.keyCount,
            playerNoteCount: info.playerNoteCount,
            opponentNoteCount: info.opponentNoteCount,
            difficultyRating: info.difficultyRating,
            difficultyRatingPlayer: info.difficultyRatingPlayer,
            difficultyRatingOpponent: info.difficultyRatingOpponent,
            difficultyRatingCoop: info.difficultyRatingCoop,
            ratingText: info.ratingText,
            ratingColor: info.ratingColor,
            // 缓存必须带上 album，否则开了 saveFreeplayCache 的玩家拿不到封面。
            // 注意 isParsedSongInfoValid 的 requiredFields 不能加它 —— 老缓存没这个字段。
            album: info.album,
            // 官方星数同理：漏写会让缓存条目缺键、星星显示不出来。
            starRating: info.starRating
        };
    }

    private function loadFreeplaySongCache():Map<String, Dynamic>
    {
        var cache:Map<String, Dynamic> = new Map();
        if (!ClientPrefs.data.saveFreeplayCache)
            return cache;

        #if sys 
        var cachePath:String = 'freeplaySongCache.json';
        if (FileSystem.exists(cachePath))
        {
            try
            {
                var raw:String = File.getContent(cachePath);
                var parsed:Dynamic = Json.parse(raw);
                if (parsed != null)
                {
                    for (key in Reflect.fields(parsed))
                    {
                        var entry:Dynamic = Reflect.field(parsed, key);
                        if (entry != null && entry.data != null)
                            cache.set(key, entry);
                    }
                }
            }
            catch(e:Dynamic)
            {
                trace('Failed to load Freeplay cache: $e');
            }
        }
        #end
        return cache;
    }

    private function saveFreeplaySongCache():Void
    {
        if (!ClientPrefs.data.saveFreeplayCache)
            return;
        #if sys 
        var cachePath:String = 'freeplaySongCache.json';
        var tempPath:String = cachePath + '.tmp';
        // 缓存只是加速用的旁路数据，落盘失败（目录只读 / 空间不足 / 文件被占用）
        // 不能把整个 Freeplay 拖崩 —— 记一行 trace 就放弃本次会话的写入。
        try
        {
            var output = File.write(tempPath, false);
            output.writeString('{');
            var isFirst:Bool = true;
            for (key in freeplaySongCache.keys())
            {
                var entry:Dynamic = freeplaySongCache.get(key);
                if (entry == null || entry.data == null)
                    continue;

                if (!isFirst)
                    output.writeString(',');
                output.writeString(Json.stringify(key));
                output.writeString(':');
                output.writeString(Json.stringify(entry));
                isFirst = false;
            }
            output.writeString('}');
            output.close();

            if (FileSystem.exists(cachePath))
                FileSystem.deleteFile(cachePath);
            FileSystem.rename(tempPath, cachePath);
            trace('cache saved');
        }
        catch (e:Dynamic)
        {
            trace('Failed to save Freeplay cache: $e');
        }
        freeplayCacheDirty = false;
        #end
    }

    private function getMenuDesatGraphicForFolder(folder:String):Dynamic
    {
        var key:String = folder == null ? '' : folder;
        var cached:Dynamic = menuBgGraphicCache.get(key);
        if (cached != null)
            return cached;

        return cacheMenuDesatGraphic(folder);
    }

    // 预热所有模组的 menuDesat：当前没有调用点（背景是按选中歌懒加载的），先留着备用。
    // private function cacheMenuBgGraphics():Void
    // {
    //     var folderSet:Map<String, Bool> = new Map<String, Bool>();
    //     for (song in songs)
    //     {
    //         var folder:String = song.folder == null ? '' : song.folder;
    //         if (folderSet.get(folder) == null)
    //             folderSet.set(folder, true);
    //     }
    //
    //     for (folder in folderSet.keys())
    //         cacheMenuDesatGraphic(folder);
    // }

    private function cacheMenuDesatGraphic(folder:String):Dynamic
    {
        var key:String = folder == null ? '' : folder;
        if (menuBgGraphicCache.get(key) != null)
            return menuBgGraphicCache.get(key);

        #if MODS_ALLOWED
        var oldModDir:String = Mods.currentModDirectory;
        if (folder == null || folder == '' || folder == "base")
            Mods.currentModDirectory = null;
        else
            Mods.currentModDirectory = folder;
        #end

        var graphic:Dynamic = Paths.image('menuDesat');
        #if MODS_ALLOWED
        if (graphic == null)
        {
            Mods.currentModDirectory = null;
            graphic = Paths.image('menuDesat');
        }
        Mods.currentModDirectory = oldModDir;
        #end

        menuBgGraphicCache.set(key, graphic);
        return graphic;
    }

    function weekIsLocked(name:String):Bool
    {
        var leWeek:WeekData = WeekData.weeksLoaded.get(name);
        return (!leWeek.startUnlocked && leWeek.weekBefore.length > 0 && (!StoryMenuState.weekCompleted.exists(leWeek.weekBefore) || !StoryMenuState.weekCompleted.get(leWeek.weekBefore)));
    }

    function updateCardsRating()
    {
        if (songs.length == 0) return;
        var start:Int = Std.int(Math.max(0, visibleCardMin));
        var end:Int = Std.int(Math.min(songs.length - 1, visibleCardMax));
        if (end < start) return;
        for (i in start...end + 1)
        {
            var card:FreeplayCard = cards[i];
            if (card != null) card.updateRatingSprite();
        }
    }

    /**
     * 这首歌的谱面/存档键应该带的变体标识。
     * 优先用歌自带的 variant；只拿到内容根时（Content 模式里的内容包谱面）按包反查 ——
     * 与 Paths.setContentRoot 的解析口径保持一致，徽章才不会和存档键脱节。
     */
    private function getSongVariant(song:NewSongMetaData):String
    {
        if (song == null) return null;
        if (song.variant != null && song.variant.length > 0) return song.variant;
        var root:String = song.contentRoot;
        if ((root == null || root.length == 0) && song.customChart != null) root = song.customChart.contentRoot;
        return (root != null && root.length > 0) ? WeekData.getVariantForContentRoot(root) : null;
    }

    /**
     * 这首歌真实拥有的难度名（按已解析的谱面信息）。
     * 还没解析出任何难度时返回 null —— 卡片会退回全局 Difficulty.list。
     */
    private function getSongDifficultyNames(song:NewSongMetaData):Array<String>
    {
        if (song == null || song.difficultyInfo == null) return null;
        var names:Array<String> = [];
        for (name in song.difficultyInfo.keys())
            if (name != null && name.length > 0) names.push(name);
        return names.length > 0 ? names : null;
    }

    private function applyCardSongInfo(index:Int, card:FreeplayCard):Void
    {
        if (card == null || index < 0 || index >= songs.length) return;

        var song:NewSongMetaData = songs[index];
        // 谱面信息是异步预载的，难度名列表可能在建卡之后才齐 —— 这里跟着顺手更新
        card.variant = getSongVariant(song);
        card.diffNames = getSongDifficultyNames(song);
        var diffInfo:ParsedSongInfo = song.difficultyInfo.get(Difficulty.getString(curDifficulty, false));
        if (diffInfo != null)
            card.updateDifficultyInfo(diffInfo.formattedLength, diffInfo.keyCount);
        else
            card.updateDifficultyInfo("0:00", 0);

        card.updateRatingSprite();
    }

    inline function computeVisibleCardRange():Void
    {
        if (inModFolderSelector) return;
        if (songs.length == 0)
        {
            visibleCardMin = 0;
            visibleCardMax = -1;
            return;
        }

        visibleCardMin = Std.int(Math.floor(lerpSelected - 5));
        if (visibleCardMin < 0) visibleCardMin = 0;
        visibleCardMax = Std.int(Math.ceil(lerpSelected + 5));
        if (visibleCardMax >= songs.length) visibleCardMax = songs.length - 1;
    }

    private function initializeCardSlots():Void
    {
        cards = [];
        for (i in 0...songs.length) cards.push(null);
        visibleCardMin = 0;
        visibleCardMax = -1;

        // 脏标记与「歌 → 下标」索引必须跟着列表一起重建，否则转化完成的卡片刷不到
        dirtyCards = [];
        for (i in 0...songs.length) dirtyCards.push(false);
        dirtySelected = false;
        lastWindowSelected = -1;
        rebuildSongIndexMap();
    }

    private function ensureCard(index:Int):FreeplayCard
    {
        if (index < 0 || index >= songs.length) return null;
        var card:FreeplayCard = cards[index];
        if (card != null) return card;

        var oldModDir:String = Mods.currentModDirectory;
        Mods.currentModDirectory = songs[index].folder;
        // 内容包歌的卡片素材（如 Collab 的 sserafim 图标）在包资源根下 —— ALL 视图里
        // currentContentRoot 是空的，建卡期间临时切到这首歌的包根，getPath 加性回退不会误伤
        var oldContentRoot:String = Paths.currentContentRoot;
        var songContentRoot:String = songs[index].contentRoot;
        if (songContentRoot != null && songContentRoot.length > 0)
            Paths.currentContentRoot = songContentRoot;
        card = new FreeplayCard(0, 0, songs[index].songName, songs[index].songCharacter,
            songs[index].displayName, getSongVariant(songs[index]), getSongDifficultyNames(songs[index]));
        card.targetY = index;
        cards[index] = card;
        // 建完立刻补内容（时长 / 键数 / 徽章），别让它停在占位状态
        applyCardSongInfo(index, card);
        Paths.currentContentRoot = oldContentRoot;
        Mods.currentModDirectory = oldModDir;
        // 懒加载会让卡片在后续帧才创建：FlxGroup.draw 按 members 顺序绘制，
        // 直接 add 会排在背景/分数栏之后。这里显式插到背景组之前，保证卡片仍在底层。
        if (cardLayer != null) insert(members.indexOf(cardLayer), card);
        else add(card);
        return card;
    }

    private function releaseCard(index:Int):Void
    {
        if (index < 0 || index >= cards.length) return;
        var card:FreeplayCard = cards[index];
        if (card == null) return;
        // 评级动画期间卡片被搬到了前景层，这里销毁会让动画持着一张死卡
        if (card == rankAnimCard) return;
        if (mouseOverCard == index) mouseOverCard = -1;
        if (cardPressedIndex == index) cardPressedIndex = -1;
        remove(card);
        card.destroy();
        cards[index] = null;
    }

    function updateCardsPosition()
    {
        if (songs.length == 0 || inModFolderSelector) return;

        var oldMin:Int = visibleCardMin;
        var oldMax:Int = visibleCardMax;
        computeVisibleCardRange();

        if (oldMax >= 0)
        {
            for (i in oldMin...oldMax + 1)
                if (i < visibleCardMin || i > visibleCardMax) releaseCard(i);
        }

        for (i in visibleCardMin...visibleCardMax + 1)
        {
            var card:FreeplayCard = ensureCard(i);
            if (card != null) card.updatePosition(lerpSelected, curSelected);
        }
    }

    // ===================== 评级应用动画编排 =====================
    // 对照官方 rankAnimStart → rankDisplayNew → rankAnimSlam：
    // 黑幕渐入 + 相机推近 → 徽章从巨幅缩入爆点 + 火花 + rank-in 音效 → 相机脉冲/卡片歪头
    // → 黑幕退出 + per-rank 音效 + 卡片甩回原位 + 震屏 + zoom 弹回 + vignette 闪色。
    //
    // 画序一律交给 rankFx 组内部（从下到上：黑幕 → 爆线 → 目标卡 → 火花），
    // state 这一层只用 insert 把组整体压到最顶层，不再逐个成员挪位置。

    function startRankAnimIfPending():Void
    {
        var pending = pendingRankAnim;
        pendingRankAnim = null; // 消费即清，防止残留到下次进 Freeplay
        if (pending == null || songs.length == 0) return;

        // 按歌名 + 模组目录找目标歌（搜索过滤 / 列表变化时可能找不到，直接放弃）
        // pending.song 是 Song.loadedSongName = formatToSongPath 后的形态，两端必须归一化再比
        var targetIndex:Int = -1;
        for (i in 0...songs.length)
        {
            var f:String = songs[i].folder == null ? '' : songs[i].folder;
            if (Paths.formatToSongPath(songs[i].songName) == pending.song && f == pending.folder)
            {
                targetIndex = i;
                break;
            }
        }
        if (targetIndex < 0) return;

        var card:FreeplayCard = ensureCard(targetIndex);
        if (card == null || !card.hasBadgeAtlas) return;

        rankAnimActive = true;
        rankAnimCard = card;

        // 静默选中目标歌（contentRoot / 难度 / 背景 / 立绘同步照常走 changeSelection）
        changeSelection(targetIndex - curSelected, false);
        cardScrollPos = targetIndex * CARD_SPACING;
        lerpSelected = targetIndex;
        updateCardsPosition();

        // ---- 前景层（画序全靠组内顺序）----
        // 组整体插到 members 尾部 = 最顶层。这里必须用 insert 而不是 add：
        // add 会去填空槽，位置不确定，可能被塞到 UI 下面。
        rankFx = new FlxTypedGroup<FlxBasic>();
        insert(members.length, rankFx);

        // 黑幕（组内最底层）。2 倍屏：slam 阶段相机 zoom 会降到 0.8（视野超出屏幕），单屏尺寸会露边
        rankOverlay = new FlxSprite().makeGraphic(FlxG.width * 2, FlxG.height * 2, FlxColor.BLACK);
        rankOverlay.setPosition(-FlxG.width * 0.5, -FlxG.height * 0.5);
        rankOverlay.scrollFactor.set();
        rankOverlay.alpha = 0;
        rankFx.add(rankOverlay);

        // 爆线（官方 rankVignette：640×360 白色边缘渐变，靠 ADD + rank 色上色）。
        // 提前建好压在卡片下面，slam 时只调 alpha —— 那会儿再算插入位置容易插错层。
        rankVignette = new FlxSprite();
        var vignetteGraphic = Paths.image('freeplay/rankVignette');
        if (vignetteGraphic != null)
        {
            rankVignette.loadGraphic(vignetteGraphic);
            // 素材只有 640×360；这一拍镜头正从 0.8 弹回 1，按 1.4 倍铺，缩到 0.8 那帧也不会露边
            rankVignette.setGraphicSize(FlxG.width * 1.4, FlxG.height * 1.4);
            rankVignette.updateHitbox();
            rankVignette.screenCenter();
            rankVignette.scrollFactor.set();
            rankVignette.blend = BlendMode.ADD;
            rankVignette.alpha = 0;
            rankFx.add(rankVignette);
        }
        else
        {
            // 素材缺失不该连累整个 Freeplay（进不了界面比少一个特效严重得多）
            rankVignette = null;
        }

        // 目标卡搬进前景层（在爆线之后 add → 画在爆线之上）。
        // remove 用 splice，别留 null 槽给后面的 add 复用。
        remove(card, true);
        rankFx.add(card);

        // ---- 锁卡 + 记录原布局 ----
        card.animLock = true;
        rankAnimOrigPos = [];
        for (spr in card.members)
        {
            if (spr == null) continue;
            FlxTween.cancelTweensOf(spr);
            rankAnimOrigPos.push({spr: spr, x: spr.x, y: spr.y});
            // 列表里卡片是 0.6/0.8 的半透明；半透明卡片压在黑幕上看着就像"被压暗了"，动画期间拉满
            spr.alpha = 1;
        }

        if (FlxG.sound.music != null)
            FlxTween.tween(FlxG.sound.music, {volume: 0}, 0.4);

        FlxG.camera.zoom = 1;
        FlxTween.tween(FlxG.camera, {zoom: 1.85}, 0.5, {ease: FlxEase.sineIn});
        FlxTween.tween(rankOverlay, {alpha: 0.9}, 0.5);

        // 目标卡居中（官方是直接 setPosition，靠黑幕渐入 + zoom 推近掩盖瞬移）
        // 偏移按整卡尺寸算 —— 宽度要把右侧色块算进去（FreeplayCard.CARD_W 是含色块的总宽）
        var dx:Float = (FlxG.width * 0.5 - FreeplayCard.CARD_W * 0.5) - card.bgSprite.x;
        var dy:Float = (FlxG.height * 0.5 - FreeplayCard.CARD_H * 0.5) - card.bgSprite.y;
        card.shiftCard(dx, dy);

        // 徽章先定格旧 rank（官方用 fakeRanking 承担，这里复用同一张）
        if (pending.oldRank != FreeplayRank.NONE)
        {
            card.ratingSprite.visible = true;
            card.ratingSprite.color = 0xFFFFFFFF;
            card.ratingSprite.alpha = 1;
            card.ratingSprite.animation.play(pending.oldRank.animName, true, false, 0);
            card.ratingSprite.animation.onFinish.removeAll(); // 旧徽章定格在最后一帧（旧 finishCallback = null 的信号等价写法）
            card.ratingSprite.animation.curAnim.finish();
        }
        else
        {
            card.ratingSprite.visible = false;
        }

        // ---- 0.5s：徽章爆点 ----
        new FlxTimer().start(0.5, function(_)
        {
            card.ratingSprite.visible = true;
            card.ratingSprite.color = 0xFFFFFFFF;
            card.ratingSprite.alpha = 1;
            card.ratingSprite.animation.play(pending.newRank.animName, true, false, 0);
            card.ratingSprite.animation.onFinish.removeAll(); // 覆盖语义等价迁移：清残留再挂
            card.ratingSprite.animation.onFinish.add(function(name:String)
            {
                // 官方徽章是非循环闪烁，播完停帧即可
            });
            // 放大到 20 倍时故意不 updateHitbox：offset 留在 1 倍的值，视觉中心就钉在
            // 卡片的徽章槽上，于是看起来是"从巨幅缩进槽里"；结尾补一次 updateHitbox 收正。
            card.ratingSprite.scale.set(20, 20);
            FlxTween.tween(card.ratingSprite.scale, {x: FreeplayCard.BADGE_SCALE, y: FreeplayCard.BADGE_SCALE}, 0.1, {ease: FlxEase.quadOut,
                onComplete: function(_) card.ratingSprite.updateHitbox()});

            // 火花（tint 旧 rank 色；旧档为空时用新 rank 色）
            var sparkColor:FlxColor = (pending.oldRank != FreeplayRank.NONE) ? pending.oldRank.freeplayColor : pending.newRank.freeplayColor;
            spawnRankSparks(card.ratingSprite.getMidpoint(), sparkColor);

            FlxG.sound.play(Paths.sound(pending.newRank.rankInSound), 0.7);

            FlxG.camera.zoom = 1.3;
            FlxTween.tween(FlxG.camera, {zoom: 1.5}, 0.3, {ease: FlxEase.backInOut});

            card.setCardAngle(-3);
            for (spr in card.members)
                if (spr != null) FlxTween.tween(spr, {angle: 0}, 0.5, {ease: FlxEase.backOut});
            FlxG.camera.shake(0.005, 0.15);
        });

        // ---- 1.1s：slam 归位 ----
        new FlxTimer().start(1.1, function(_)
        {
            FlxG.sound.play(Paths.sound(pending.newRank.slamSound), 0.7);

            if (rankOverlay != null)
            {
                FlxTween.tween(rankOverlay, {alpha: 0}, 0.3, {ease: FlxEase.expoIn,
                    onComplete: function(_)
                    {
                        // 回调里别再走 clearRankOverlay：那里会 cancelTweensOf，正在收尾的 tween 被就地处决容易踩迭代
                        if (rankFx != null) rankFx.remove(rankOverlay, true);
                        rankOverlay.destroy();
                        rankOverlay = null;
                    }});
            }

            // 卡片甩回原位
            for (rec in rankAnimOrigPos)
            {
                FlxTween.cancelTweensOf(rec.spr);
                FlxTween.tween(rec.spr, {x: rec.x, y: rec.y, angle: 0}, 0.5, {ease: FlxEase.expoOut});
            }

            FlxG.camera.shake(0.004, 0.2);
            FlxG.camera.zoom = 0.8;
            FlxTween.tween(FlxG.camera, {zoom: 1}, 0.8, {ease: FlxEase.elasticOut,
                onComplete: function(_) FlxG.camera.zoom = 1});

            // 大边缘爆线（新 rank 色）：ADD 叠加，边缘亮、中心透明
            if (rankVignette != null)
            {
                rankVignette.color = pending.newRank.freeplayColor;
                rankVignette.alpha = 1;
                FlxTween.tween(rankVignette, {alpha: 0}, 0.6, {ease: FlxEase.expoOut,
                    onComplete: function(_)
                    {
                        if (rankFx != null) rankFx.remove(rankVignette, true);
                        rankVignette.destroy();
                        rankVignette = null;
                    }});
            }
        });

        // ---- 1.9s：收尾（等 zoom elastic 结束再还权给 update） ----
        new FlxTimer().start(1.9, function(_)
        {
            finishRankAnim();
        });
    }

    function spawnRankSparks(mid:FlxPoint, color:FlxColor):Void
    {
        if (rankFx == null) return;

        rankSparks = new FlxSprite();
        rankSparks.frames = Paths.getSparrowAtlas('freeplay/sparks');
        rankSparks.animation.addByPrefix('sparks', 'sparks', 24, false);
        rankSparks.blend = BlendMode.ADD;
        rankSparks.scale.set(0.7, 0.7);
        rankSparks.updateHitbox();
        rankSparks.setPosition(mid.x - rankSparks.width / 2, mid.y - rankSparks.height / 2);
        rankSparks.color = color;
        rankFx.add(rankSparks); // 组内最后 add = 画在卡片之上

        rankSparksAdd = new FlxSprite();
        rankSparksAdd.frames = Paths.getSparrowAtlas('freeplay/sparksadd');
        rankSparksAdd.animation.addByPrefix('sparks add', 'sparks add', 24, false);
        rankSparksAdd.blend = BlendMode.ADD;
        rankSparksAdd.scale.set(0.7, 0.7);
        rankSparksAdd.updateHitbox();
        rankSparksAdd.setPosition(mid.x - rankSparksAdd.width / 2, mid.y - rankSparksAdd.height / 2);
        rankSparksAdd.color = color;
        rankFx.add(rankSparksAdd);

        function hideWhenDone(spr:FlxSprite, anim:String):Void
        {
            spr.animation.play(anim, true, false, 0);
            spr.animation.onFinish.add(function(name:String)
            {
                // 这里绝不能 destroy：回调返回后 flixel 还会继续 onFinish.dispatch，
                // 销毁过的动画控制器会在信号分发上炸空引用（flixel #2782 同类坑）
                spr.visible = false;
            });
        }
        hideWhenDone(rankSparks, 'sparks');
        hideWhenDone(rankSparksAdd, 'sparks add');
    }

    /** 从前景层摘掉再销毁（必须 splice：留 null 槽会让后面的 add 又把对象塞回原位置）。 */
    function detachRankFx(spr:FlxSprite):Void
    {
        if (spr == null) return;
        if (rankFx != null) rankFx.remove(spr, true);
        spr.destroy();
    }

    function clearRankSparks():Void
    {
        // 火花只藏不销毁（见 finishCallback 注释），统一在这里清理
        if (rankSparks != null) { detachRankFx(rankSparks); rankSparks = null; }
        if (rankSparksAdd != null) { detachRankFx(rankSparksAdd); rankSparksAdd = null; }
    }

    /** 爆线 / 黑幕平时靠 tween 的 onComplete 收尾；tween 被打断就会留在屏幕上，收尾时补一刀。 */
    function clearRankVignette():Void
    {
        if (rankVignette == null) return;
        FlxTween.cancelTweensOf(rankVignette);
        detachRankFx(rankVignette);
        rankVignette = null;
    }

    function clearRankOverlay():Void
    {
        if (rankOverlay == null) return;
        FlxTween.cancelTweensOf(rankOverlay);
        detachRankFx(rankOverlay);
        rankOverlay = null;
    }

    function finishRankAnim():Void
    {
        var card:FreeplayCard = rankAnimCard;
        rankAnimCard = null;
        rankAnimActive = false;
        clearRankSparks();
        clearRankVignette();
        clearRankOverlay();

        if (card != null)
        {
            card.animLock = false;
            card.setCardAngle(0);
            card.ratingSprite.scale.set(FreeplayCard.BADGE_SCALE, FreeplayCard.BADGE_SCALE);
            card.ratingSprite.updateHitbox();
            // 卡片搬回状态层（背景组之前）；先从前景层摘掉，别让 rankFx.destroy 顺手销毁它
            if (rankFx != null) rankFx.remove(card, true);
            if (cardLayer != null) insert(members.indexOf(cardLayer), card);
            else add(card);
        }

        // 前景层成员已全部摘除；组本身也要从 members 里拿掉（destroy 不会自动脱父）
        if (rankFx != null)
        {
            remove(rankFx, true);
            rankFx.destroy();
            rankFx = null;
        }

        rankAnimOrigPos = [];
        updateCardsPosition();
        updateCardsRating();
    }

    function updateTexts()
    {
        if (songs == null || songs.length == 0)
        {
            // 空列表：别在右上角挂一条 "PERSONAL BEST: 0 (0.00%)"
            scoreText.text = '';
            positionHighscore();
            return;
        }

        var ratingSplit:Array<String> = Std.string(CoolUtil.floorDecimal(lerpRating * 100, 2)).split('.');
        if(ratingSplit.length < 2) ratingSplit.push('');
        
        while(ratingSplit[1].length < 2) ratingSplit[1] += '0';
            
        var pbText:String = Language.getPhrase('personal_best', 'PERSONAL BEST: {1} ({2}%)', [lerpScore, ratingSplit.join('.')]);
        // 功能上线后刷新过纪录的曲目才带 FC（SFC/GFC/FC/SDCB/Clear）；老存档读到空串、显示不变
        if (intendedFC != null && intendedFC.length > 0)
            pbText += ' [${intendedFC}]';
        scoreText.text = pbText;
        positionHighscore();
    }

    function positionHighscore()
    {
        scoreText.x = FlxG.width - scoreText.width - 6;
        scoreBG.scale.x = FlxG.width - scoreText.x + 6;
        scoreBG.x = FlxG.width - (scoreBG.scale.x / 2);
        diffText.x = Std.int(scoreBG.x + (scoreBG.width / 2));
        diffText.x -= diffText.width / 2;
    }

    /** 重读 Personal Best 的 FC 档位（changeDiff / 子状态关闭后调用）。老存档曲目没有 FC，读到空串、显示保持原样。 */
    function refreshIntendedFC():Void
    {
        if (curSelected >= 0 && curSelected < songs.length)
            intendedFC = Highscore.getRatingFC(songs[curSelected].songName, curDifficulty, songs[curSelected].folder, ClientPrefs.getGameplaySetting('opponentplay'));
        else
            intendedFC = "";
    }
    
    function updateCornerGlow()
    {
        if (cornerGlow == null) return;

        if (songs == null || songs.length == 0 || curSelected < 0 || curSelected >= songs.length)
        {
            FlxTween.cancelTweensOf(cornerGlow);
            cornerGlow.alpha = 0;
            return;
        }

        var targetColor = songs[curSelected].color;
        FlxTween.cancelTweensOf(cornerGlow);
        FlxTween.color(cornerGlow, 0.5, cornerGlow.color, targetColor);
    }

    function getModeDifficultyRating(diffInfo:ParsedSongInfo):Float
    {
        if (diffInfo == null) return 0.0;
        var mode:String = ClientPrefs.getGameplaySetting('opponentplay');
        switch (mode)
        {
            case 'opponent': return diffInfo.difficultyRatingOpponent;
            case 'coop': return diffInfo.difficultyRatingCoop;
            case 'coop-split': return diffInfo.difficultyRatingCoop;
            default: return diffInfo.difficultyRatingPlayer;
        }
    }

    function updateCardDifficultyInfo()
    {
        if (songs.length == 0) return;
        var currentDiffName = Difficulty.getString(curDifficulty, false);
        var start:Int = Std.int(Math.max(0, visibleCardMin));
        var end:Int = Std.int(Math.min(songs.length - 1, visibleCardMax));
        if (end < start) return;

        for (i in start...end + 1)
        {
            var card:FreeplayCard = cards[i];
            if (card == null) continue;
            var diffInfo:ParsedSongInfo = songs[i].difficultyInfo.get(currentDiffName);
            if (diffInfo != null)
                card.updateDifficultyInfo(diffInfo.formattedLength, diffInfo.keyCount);
            else
                card.updateDifficultyInfo("0:00", 0);
        }
    }
    
    function updateSongInfoTexts()
    {
        if (songs == null || songs.length == 0 || curSelected < 0 || curSelected >= songs.length)
        {
            if (noteCountText != null)
                noteCountText.text = Language.getPhrase('freeplay_notes_missing', 'NOTES: --');
            if (bpmText != null)
                bpmText.text = Language.getPhrase('freeplay_bpm_missing', 'BPM: --');
            updateSongMetaTexts();
            return;
        }

        var currentSong = songs[curSelected];
        var currentDiffName = Difficulty.getString(curDifficulty, false);
        
        var diffInfo = currentSong.difficultyInfo.get(currentDiffName);
        
        if (diffInfo != null)
        {
            noteCountText.text = Language.getPhrase('freeplay_notes_side', 'PLAYER: {1} / OPPONENT: {2}', [diffInfo.playerNoteCount, diffInfo.opponentNoteCount]);
            bpmText.text = formatBpmText(diffInfo.bpm, diffInfo.bpmMin, diffInfo.bpmMax);
        }
        else
        {
            noteCountText.text = Language.getPhrase('freeplay_notes_missing', 'NOTES: --');
            bpmText.text = Language.getPhrase('freeplay_bpm_missing', 'BPM: --');
        }

        updateSongMetaTexts();
    }

    /** BPM 显示值：整数就写整数，带小数保留一位（和卡面上原来的口径一致）。 */
    private function formatBpmValue(bpm:Float):String
    {
        return (Math.round(bpm) == bpm) ? Std.string(Math.round(bpm)) : Std.string(FlxMath.roundDecimal(bpm, 1));
    }

    /**
     * 右上信息区的 BPM 行：`BPM: 基础 (最低~最高)`。
     * 谱面没有变速（min == max）时不写括号，避免出现 "BPM: 150 (150~150)" 这种废话。
     */
    private function formatBpmText(bpm:Float, bpmMin:Float, bpmMax:Float):String
    {
        // 少数谱面主 BPM 写 0、只在分节里给变速 —— 拿最高值兜底，别把有 BPM 的歌显示成 --
        var base:Float = (bpm > 0) ? bpm : bpmMax;
        if (base <= 0) return Language.getPhrase('freeplay_bpm_missing', 'BPM: --');

        var value:String = formatBpmValue(base);
        var low:Float = (bpmMin > 0) ? bpmMin : base;
        var high:Float = (bpmMax > 0) ? bpmMax : base;
        if (Math.abs(high - low) >= 0.05)
            value = '$value (${formatBpmValue(low)}~${formatBpmValue(high)})';

        return Language.getPhrase('freeplay_bpm', 'BPM: {1}', [value]);
    }

    function makeSongMetaText(y:Float):FlxText
    {
        // FlxText 固定字段宽 + RIGHT 对齐时，文本右边界 = x + 字段宽。
        // 所以 x 必须由「屏宽 - 字段宽 - 右边距」推出来；若沿用 300 宽时代的
        // x = FlxG.width - 320 再配 750 宽，整行会被推到屏幕右侧外面（看不见）。
        var t:FlxText = new FlxText(FlxG.width - SONG_META_FIELD_WIDTH - SONG_META_RIGHT_MARGIN, y, SONG_META_FIELD_WIDTH, "", 18);
        t.setFormat(Paths.font("vcr.ttf"), 18, 0xFFAAAAAA, RIGHT, OUTLINE, FlxColor.BLACK);
        t.borderSize = 1;
        t.antialiasing = ClientPrefs.data.antialiasing;
        t.scrollFactor.set();
        return t;
    }

    /**
     * 右下角补充信息：音乐人 / 谱师 / 游玩次数。
     * 曲师 / 谱师走 backend.SongCredits 的统一优先级链（metadata > songMeta.json > 谱面内嵌 > week 元组）。
     */
    function updateSongMetaTexts()
    {
        if (musicanText == null || charterText == null || playCountText == null) return;

        if (!ClientPrefs.data.freeplaySongMeta)
        {
            musicanText.visible = charterText.visible = playCountText.visible = false;
            return;
        }
        musicanText.visible = charterText.visible = playCountText.visible = true;

        if (songs == null || songs.length == 0 || curSelected < 0 || curSelected >= songs.length)
        {
            musicanText.text = "";
            charterText.text = "";
            playCountText.text = "";
            return;
        }

        var song:NewSongMetaData = songs[curSelected];

        var ctx:SongCreditsContext = {
            songName: song.songName,
            diffName: Difficulty.getString(curDifficulty, false),
            diffIdx: curDifficulty,
            modFolder: song.folder,
            weekMusican: song.songMusican,
            weekCharters: song.songCharters
        };
        if (song.customChart != null)
        {
            ctx.metadataArtist = song.customChart.artist;
            ctx.metadataCharter = song.customChart.charter;
        }
        else if (song.metaArtist != null || song.metaCharter != null)
        {
            // 内容包 / base 歌：署名来自包内 metadata（addSong 时解析）
            ctx.metadataArtist = song.metaArtist;
            ctx.metadataCharter = song.metaCharter;
        }

        var musican:String = SongCredits.getArtist(ctx);
        musicanText.text = (musican != null && musican.length > 0)
            ? Language.getPhrase('freeplay_musican', 'BY: {1}', [musican]) : "";

        var charter:String = SongCredits.getCharter(ctx);
        charterText.text = (charter != null && charter.length > 0)
            ? Language.getPhrase('freeplay_charter', 'CHARTER: {1}', [charter]) : "";

        var songLowercase:String = Paths.formatToSongPath(song.songName);
        var plays:Int = Highscore.getPlayCount(songLowercase, curDifficulty, song.folder, ClientPrefs.getGameplaySetting('opponentplay'));
        playCountText.text = Language.getPhrase('freeplay_plays', 'PLAYS: {1}', [plays]);
    }
    
    public function togglePlaySong():Void
    {
        if (curSelected < 0 || curSelected >= songs.length) return;

        // 如果已经在播放音乐，则停止
        if (musicPlayer.playingMusic)
        {
            releasePreviewAudio();
            if (FlxG.sound.music != null)
            {
                FlxG.sound.music.stop();
                FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);
                FlxTween.tween(FlxG.sound.music, {volume: 1}, 1);
            }
            
            if (ClientPrefs.data.toolBar && toolBar != null)
            {
                toolBar.setNormalMode();
            }
            instPlaying = -1; // 重置播放状态
            return;
        }
        
        // ========== 开始播放音乐 ==========
        var songName:String = songs[curSelected].songName;
        var songLowercase:String = Paths.formatToSongPath(songName);
        var poop:String = Highscore.formatSong(songLowercase, curDifficulty);
        
        try
        {
            destroyFreeplayVocals();

            #if sys
            // 试听前先确认谱面文件存在，否则 Song.loadFromJson 抛出的 assets 错误很难定位
            if (songs[curSelected].customChart == null || !songs[curSelected].customChart.isValid())
            {
                var chartPath:String = Paths.modsJson(songLowercase + '/' + poop);
                if (Paths.resolveCasePath(chartPath) == null)
                {
                    chartPath = Paths.json(songLowercase + '/' + poop);
                    if (Paths.resolveCasePath(chartPath) == null)
                        throw new haxe.Exception('Chart file not found: $poop');
                }
            }
            #end

            loadCurrentChartIntoPlayState();
            
            #if DISCORD_ALLOWED
            DiscordClient.changePresence("Freeplay - Listening to " + songName, null);
            #end
            
            // 停止当前音乐
            if (FlxG.sound.music != null)
                FlxG.sound.music.stop();
            
            // 播放器音乐 (Inst)
            FlxG.sound.playMusic(Paths.inst(PlayState.SONG.song, true, Paths.currentChartCategory, ClientPrefs.data.streamAudio), 0.7, false);
            FlxG.sound.music.pause(); // 先暂停，等用户点击播放
            
            // 音乐结束回调：这里只打标记，真正的处理放到下一帧（见 handlePreviewComplete）。
            // 不能在回调里重建 FlxG.sound.music —— FlxSound.stopped() 是「先 onComplete(),
            // 后 cleanup()」，cleanup 会把当前 channel 停掉，刚起的新音频会被一起掐灭。
            FlxG.sound.music.onComplete = function()
            {
                previewCompletePending = true;
            };
            
            // ========== 加载人声 ==========
            // 玩家 Vocals
            if (PlayState.SONG.needsVoices)
            {
                vocals = new FlxSound();
                try
                {
                    var playerVocals:String = getVocalFromCharacter(PlayState.SONG.player1);
                    var loadedVocals = Paths.voices(PlayState.SONG.song, (playerVocals != null && playerVocals.length > 0) ? playerVocals : 'Player', true, null, ClientPrefs.data.streamAudio);
                    if(loadedVocals == null) loadedVocals = Paths.voices(PlayState.SONG.song, null, true, null, ClientPrefs.data.streamAudio);
                    
                    if(loadedVocals != null && loadedVocals.length > 0)
                    {
                        vocals.load(loadedVocals);
                        FlxG.sound.list.add(vocals);
                        vocals.persist = vocals.looped = true;
                        vocals.volume = 0.8;
                        vocals.play();
                        vocals.pause();
                    }
                    else vocals = FlxDestroyUtil.destroy(vocals);
                }
                catch(e:Dynamic)
                {
                    vocals = FlxDestroyUtil.destroy(vocals);
                }
                
                // 对手 Vocals
                opponentVocals = new FlxSound();
                try
                {
                    var oppVocals:String = getVocalFromCharacter(PlayState.SONG.player2);
                    var loadedVocals = Paths.voices(PlayState.SONG.song, (oppVocals != null && oppVocals.length > 0) ? oppVocals : 'Opponent', true, null, ClientPrefs.data.streamAudio);
                    
                    if(loadedVocals != null && loadedVocals.length > 0)
                    {
                        opponentVocals.load(loadedVocals);
                        FlxG.sound.list.add(opponentVocals);
                        opponentVocals.persist = opponentVocals.looped = true;
                        opponentVocals.volume = 0.8;
                        opponentVocals.play();
                        opponentVocals.pause();
                    }
                    else opponentVocals = FlxDestroyUtil.destroy(opponentVocals);
                }
                catch(e:Dynamic)
                {
                    opponentVocals = FlxDestroyUtil.destroy(opponentVocals);
                }
            }
            else
            {
                // 无声音轨，创建空声音
                vocals = new FlxSound();
                vocals.load(Paths.voices(PlayState.SONG.song, "empty"));
                FlxG.sound.list.add(vocals);
                
                opponentVocals = new FlxSound();
                opponentVocals.load(Paths.voices(PlayState.SONG.song, "empty"));
                FlxG.sound.list.add(opponentVocals);
            }
            
            // 更新音乐播放器状态
            musicPlayer.playingMusic = true;
            // 试听期间不再走鼠标命中逻辑，悬停态要在这里清掉，否则会一直亮着
            setHoveredCard(-1);
            musicPlayer.curTime = 0;
            musicPlayer.switchPlayMusic();
            musicPlayer.pauseOrResume(true); // 默认暂停，等待用户点击播放
            
            instPlaying = curSelected; // 记录当前播放的歌曲索引
            
            if (ClientPrefs.data.toolBar && toolBar != null)
            {
                toolBar.setMusicPlayerMode(songName, songs[curSelected].color);
            }
        }
        catch(e:haxe.Exception)
        {
            trace('ERROR: ${e.message}');
            FlxG.sound.play(Paths.sound('cancelMenu'));
        }
    }

    public function stopMusicAndReset():Void
    {
        if (musicPlayer.playingMusic)
        {
            releasePreviewAudio();
            FlxG.sound.play(Paths.sound('cancelMenu'));
            
            FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);
            FlxTween.tween(FlxG.sound.music, {volume: 1}, 1);
            
            if (ClientPrefs.data.toolBar && toolBar != null)
            {
                toolBar.setNormalMode();
            }
        }
    }

    public function prevSong():Void
    {
        if (musicPlayer.playingMusic)
        {
            releasePreviewAudio();
            FlxG.sound.music.stop();
            
            var newIndex = curSelected - 1;
            if (newIndex < 0) newIndex = songs.length - 1;
            
            changeSelection(newIndex - curSelected);
            togglePlaySong();
        }
    }

    public function nextSong():Void
    {
        if (musicPlayer.playingMusic)
        {
            releasePreviewAudio();
            FlxG.sound.music.stop();
            
            var newIndex = curSelected + 1;
            if (newIndex >= songs.length) newIndex = 0;
            
            changeSelection(newIndex - curSelected);
            togglePlaySong();
        }
    }

    // ===================== 播放器循环模式 =====================

    /**
     * 试听播完后的分支。只放一次时行为和以前完全一样（退回普通栏 + 恢复菜单曲）。
     * 注意调用点：FreeplayState.update 里对 previewCompletePending 的轮询。
     */
    private function handlePreviewComplete():Void
    {
        if (musicPlayer == null || !musicPlayer.playingMusic) return;

        switch (MusicPlayerLegacy.loopMode)
        {
            case MusicPlayerLegacy.LOOP_ONE:
                restartPreviewSong();
            case MusicPlayerLegacy.LOOP_ALL:
                nextSong();
            case MusicPlayerLegacy.LOOP_SHUFFLE:
                randomPreviewSong();
            default:
                // 全关 = 只放一次
                releasePreviewAudio();
                if (FlxG.sound.music != null)
                    FlxG.sound.music.time = 0;
                if (ClientPrefs.data.toolBar && toolBar != null)
                    toolBar.setNormalMode();
        }
    }

    /**
     * 单曲循环：原地从头再放。不重读谱面 / 不重新加载音频（那样每循环一次都要卡一下）。
     * 播完之后 FlxSound 已经 cleanup 成「没有 channel、时间 0」，play() 等于从头起。
     */
    private function restartPreviewSong():Void
    {
        if (FlxG.sound.music == null) return;

        FlxG.sound.music.time = 0;
        FlxG.sound.music.play();
        // 人声是 looped=true 的独立音轨，得手动拉回 0，否则会跟着自己的循环漂移
        if (vocals != null) vocals.time = 0;
        if (opponentVocals != null) opponentVocals.time = 0;

        if (musicPlayer != null)
        {
            musicPlayer.curTime = 0;
            musicPlayer.pauseOrResume(true);
        }
    }

    /** 随机播放：播完随机换一首接着放（流程和 nextSong 一样，只是下标是摇出来的）。 */
    private function randomPreviewSong():Void
    {
        if (musicPlayer == null || !musicPlayer.playingMusic) return;

        if (songs.length < 2)
        {
            restartPreviewSong();
            return;
        }

        releasePreviewAudio();
        FlxG.sound.music.stop();

        changeSelection(randomOtherSongIndex() - curSelected);
        togglePlaySong();
    }

    /**
     * Toolbar 的 RANDOM 按钮：普通模式下随机选中一首（不自动试听、不进播放器模式）。
     * @return 这次点击有没有真的换歌（只有一首歌时返回 false，交给按钮放取消音）
     */
    public function randomSelectSong():Bool
    {
        if (musicPlayer == null || musicPlayer.playingMusic) return false;
        if (songs.length < 2) return false;

        // 音效交给 ToolBar 的按钮统一放，这里别再叠一层 scrollMenu
        changeSelection(randomOtherSongIndex() - curSelected, false);
        return true;
    }

    /**
     * 随机挑一个「不是当前这首」的下标。只有一首歌时返回当前下标。
     * 先摇几次，摇不中再顺序兜底 —— 别写 while(idx == curSelected) 那种，
     * 列表只有一首（或随机源退化）时会死循环。
     */
    private function randomOtherSongIndex():Int
    {
        if (songs.length < 2 || curSelected < 0 || curSelected >= songs.length)
            return (curSelected >= 0 && curSelected < songs.length) ? curSelected : 0;

        for (_ in 0...12)
        {
            var idx:Int = FlxG.random.int(0, songs.length - 1);
            if (idx != curSelected) return idx;
        }
        return (curSelected + 1) % songs.length;
    }

    override function update(elapsed:Float)
    {
        // 空列表也要跑 update：BACK 返回主菜单、点左上角切来源都靠这里处理输入。
        // （以前这里对「没有任何周」直接 return，因为那时已经切到 ErrorState 了）
        if (musicPlayer == null)
            return;

        // 试听播完（onComplete 打的标记）：循环模式的分支在这里走。
        // 必须在音频回调之外处理，见 togglePlaySong 里 onComplete 的注释。
        if (previewCompletePending)
        {
            previewCompletePending = false;
            handlePreviewComplete();
        }

        // 已经切去 ModsMenu（淡出过渡中）：只推进过渡和成员，不再响应任何输入 ——
        // 否则同一帧的 ACCEPT / BACK 会在状态真正切走前又开一次歌或退主菜单。
        if (leavingForModsMenu)
        {
            super.update(elapsed);
            return;
        }

        // 首启引导：等界面建完的第一帧再拉选择器。开完这一帧直接收手 ——
        // 否则同一帧的按键会先被选择器吃掉、再被下面 handleKeyboardInput 处理一次。
        if (pendingSourcePicker)
        {
            pendingSourcePicker = false;
            if (!inModFolderSelector)
            {
                openModFolderSelector();
                super.update(elapsed);
                return;
            }
        }

        updateBackgroundScroll();
        // 放在输入处理之前：本帧刚请求的换图要等下一帧（那时快照层已经盖住屏幕）
        applyPendingBackground();
        if (searchKeyGuard > 0) searchKeyGuard -= elapsed;

        if (rankAnimActive)
        {
            // 评级应用动画期间：锁输入 / 锁卡片摆位 / 锁音乐回升。
            // 跳过 super.update 会把所有成员的 update 一起跳掉，帧动画（徽章闪烁 / 火花）
            // 会冻在第一帧 —— 这里手动推进这几个动画成员。
            if (rankAnimCard != null)
            {
                rankAnimCard.updateRankHue(elapsed);
                rankAnimCard.ratingSprite.update(elapsed);
            }
            if (rankSparks != null) rankSparks.update(elapsed);
            if (rankSparksAdd != null) rankSparksAdd.update(elapsed);
            return;
        }

        if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.7 && !musicPlayer.playingMusic)
            FlxG.sound.music.volume += 0.5 * elapsed;

        // 搜索框输入 → 列表重建。必须排在 updateCardScroll 之前：卡片刚被全部销毁时，
        // 同一帧的摆位就能把新卡建出来，不会闪出一帧空列表。
        if (pendingFilterQuery != null)
        {
            var appliedQuery:String = pendingFilterQuery;
            pendingFilterQuery = null;
            applySongFilter(appliedQuery);
        }

        // 来源 / 文件夹切换后的卡片重建：选择器关掉后第一帧补上，
        // 不让卡片停在旧列表（或占位 BPM/LENGTH）的状态上。
        if (cardsNeedRefresh && !inModFolderSelector)
            refreshCardsAfterSourceChange();

        // 转化预算靠它判断「玩家是否在操作」：有滚动 / 点击 / 按键就回落到 3ms，
        // 完全静止 1 秒后放宽到 8ms。
        idleInput += elapsed;
        if (FlxG.mouse.justPressed || FlxG.mouse.wheel != 0 || FlxG.keys.pressed.ANY)
            idleInput = 0;

        updateScoreLerp(elapsed);
        updateCardScroll(elapsed);
        updateTextsThrottled(elapsed);
        processPreloadQueue(elapsed);
        // 搜索框拿着键盘焦点时，拖选输入框里的文字不该把列表也拖着滚
        if (cardScroller != null)
            cardScroller.inputAllow = (searchBar == null || !searchBar.isFocused());
        handleMouseInput();
        handleKeyboardInput(elapsed);

        // toolBar 已经 add() 进了 state，末尾的 super.update() 会更新它；
        // 这里再手动调一次等于一帧走两遍 —— 按钮输入的锁定计时会被对半砍，别再加回来。
        if (!musicPlayer.playingMusic && toolBar != null)
            toolBar.setNormalMode();

        super.update(elapsed);
    }

    /** freeplayspace 的星空横向滚动。 */
    private function updateBackgroundScroll():Void
    {
        if (!ClientPrefs.data.freeplayspace) return;

        starsBG.x -= 0.05;
        starsFG.x -= 0.15;

        if (starsBG.x < -starsBG.width) starsBG.x = 0;
        if (starsFG.x < -starsFG.width) starsFG.x = 0;
    }

    /** Personal Best 数字向目标值缓动。 */
    private function updateScoreLerp(elapsed:Float):Void
    {
        lerpScore = Math.floor(FlxMath.lerp(intendedScore, lerpScore, Math.exp(-elapsed * 24)));
        lerpRating = FlxMath.lerp(intendedRating, lerpRating, Math.exp(-elapsed * 12));

        if (Math.abs(lerpScore - intendedScore) <= 10)
            lerpScore = intendedScore;
        if (Math.abs(lerpRating - intendedRating) <= 0.01)
            lerpRating = intendedRating;
    }

    /** 滚动位置 → lerpSelected → 卡片摆位；顺带推进彩P 的色相循环。 */
    private function updateCardScroll(elapsed:Float):Void
    {
        var desiredIndex:Float = cardScrollPos / CARD_SPACING;
        lerpSelected = FlxMath.lerp(desiredIndex, lerpSelected, Math.exp(-elapsed * 9.6));

        if (Math.abs(lerpSelected - desiredIndex) < 0.0001)
            lerpSelected = desiredIndex;

        updateCardsPosition();

        // 彩P 色相循环由 State 每帧驱动（卡片自身无 update）
        for (i in visibleCardMin...visibleCardMax + 1)
            if (i >= 0 && i < cards.length && cards[i] != null)
                cards[i].updateRankHue(elapsed);
    }

    /** 成绩文本按 updateInterval 节流刷新，避免每帧重建字符串。 */
    private function updateTextsThrottled(elapsed:Float):Void
    {
        updateTimer += elapsed;
        if (updateTimer < updateInterval) return;

        updateTexts();
        updateTimer = 0;
    }

    /**
     * 每帧按时间预算推进转化。
     * 预算：滚动 / 刚有操作时 3ms，静止 1s 后放宽到 8ms —— 静止帧本来就有富余，
     * 白白省下一半墙钟时间又不影响手感。
     */
    private function processPreloadQueue(elapsed:Float):Void
    {
        // 增量落盘：队列空闲后写一次，另外每 15s 强写一次 —— 转化途中崩溃/强退
        // 最多丢最后 15 秒，而不是整轮白转。
        flushCacheIfDue();

        // 后台解析的结果先收回来（没有开启线程时这两句是空函数）
        drainThreadedResults();
        checkThreadedTimeout();

        // 开了后台解析且还有任务在跑：这一帧什么都不做，等结果回来。
        // 少了这一句，主线程会在 worker 干活的间隙退化成同步解析 —— 等于白开线程。
        #if (cpp && lime_threads)
        var threadedPending:Bool = ClientPrefs.data.freeplayThreadedParse && !threadedDead && threadedBusy;
        #else
        var threadedPending:Bool = false;
        #end

        // 不写缓存时只解析可视范围：必须在两个分支之前，否则队列一空就再也补不上
        // （下面会提前 return）。它内部按 curSelected 变化去重，每帧调用是廉价的。
        if (!ClientPrefs.data.saveFreeplayCache) ensureWindowPreload();

        if (pendingSongs.length == 0 && !threadedPending)
        {
            idleSinceEmpty += elapsed;
            flushDirtyCards();
            if (convertToast != null && idleSinceEmpty >= 0.5) finishConvertToast();
            #if (debug || SONGINFO_PROFILE)
            // 队列跑空就出报告（比放在 destroy 里可靠：直接关窗口时 destroy 不会走）
            if (!profileDumped && idleSinceEmpty >= 1.0)
            {
                profileDumped = true;
                trace('[Freeplay] 本轮转化完成：${convertDone}/${convertTotal} 档，目标 ${FlxG.drawFramerate}fps');
                SongInfoParser.dumpProfile();
                SongInfoParser.resetProfile();
            }
            #end
            return;
        }
        idleSinceEmpty = 0;

        // 提示单独占一帧：转化是同步阻塞的，同帧创建的话要等它跑完才画得出来。
        // 不写缓存（只解析可视范围）时不弹提示 —— 那种模式下转化是随滚动持续回填的，
        // 挂个常驻条只会一直闪。
        if (convertToast == null && ClientPrefs.data.saveFreeplayCache)
        {
            beginConvertToast();
            return;
        }

        if (threadedPending) return;

        var scrolling:Bool = Math.abs(lerpSelected - cardScrollPos / CARD_SPACING) > 0.5;
        var busy:Bool = (idleInput < 1.0) || scrolling;

        // 预算按「目标帧时间的百分比」算，不写死毫秒。
        // 240fps 目标 → 帧时间 4.17ms → 滚动时 1.25ms / 静止 2.5ms，帧率基本不受影响。
        var targetFps:Int = (FlxG.drawFramerate > 0) ? FlxG.drawFramerate : 60;
        var frameMs:Float = 1000.0 / targetFps;
        var budget:Float = frameMs * (busy ? PRELOAD_SHARE_ACTIVE : PRELOAD_SHARE_IDLE);
        if (budget > PRELOAD_BUDGET_CAP) budget = PRELOAD_BUDGET_CAP;
        if (budget < PRELOAD_BUDGET_FLOOR) budget = PRELOAD_BUDGET_FLOOR;

        var target:NewSongMetaData = pickNearestPendingSong();
        if (target == null) return;

        var bucket:Array<Dynamic> = preloadBySong.get(target);
        if (bucket == null)
        {
            pendingSongs.remove(target);
            return;
        }

        var start:Float = haxe.Timer.stamp();
        var done:Int = 0;
        while (bucket.length > 0 && done < PRELOAD_MAX_ITEMS)
        {
            var task:Dynamic = bucket.shift();
            var dispatched:Bool = runPreloadTask(task);
            convertDone += (task.weight == null) ? 1 : task.weight;
            done++;

            // 交给后台线程了：一帧只派一个，等结果回来再继续
            if (dispatched) break;

            // 至少做完一项再判预算，保证极小谱面不会把一帧占死
            if ((haxe.Timer.stamp() - start) * 1000.0 >= budget) break;
        }

        if (bucket.length == 0)
        {
            preloadBySong.remove(target);
            pendingSongs.remove(target);
            #if sys
            // 自定义谱面的 info 缓存按整首落盘：单难度化后每档都写一次会把 IO 翻三倍
            if (target.customChart != null)
                CustomChartData.flushInfoCache(target.customChart.song);
            #end
        }

        flushDirtyCards();
        if (convertToast != null) convertToast.setProgress(displayProgress());
    }

    /** 挑「离当前选中最近」的一首待办 —— 滚动改了 curSelected，下一帧自然换桶，不用排序。 */
    private function pickNearestPendingSong():NewSongMetaData
    {
        var best:NewSongMetaData = null;
        var bestDist:Int = 0x7FFFFFFF;
        for (song in pendingSongs)
        {
            var idx:Null<Int> = songIndexMap.get(song);
            var dist:Int = (idx == null) ? 0x7FFFFFFF
                : (idx > curSelected ? idx - curSelected : curSelected - idx);
            if (best == null || dist < bestDist)
            {
                bestDist = dist;
                best = song;
            }
        }
        return best;
    }

    /**
     * 单个任务的实际工作：一个难度（普通谱面）或一档自定义谱面。
     * 返回 true = 已经派给后台线程，本帧不再占时间。
     */
    private function runPreloadTask(task:Dynamic):Bool
    {
        var song:NewSongMetaData = task.song;
        if (song == null) return false;

        if (task.kind == 'custom')
        {
            try
            {
                #if sys
                if (song.customChart == null) return false;
                CustomChartData.preloadOneInfo(song.customChart.song, task.diffName);
                song.customChart.difficultyInfo = song.customChart.song.info;
                song.difficultyInfo = cast song.customChart.difficultyInfo;
                #end
                markCardDirty(song);
            }
            catch (e:Dynamic)
            {
                trace('Failed to preload custom chart info: $e');
            }
            return false;
        }

        // 先试后台线程：路径解析留在主线程（避开 Mods/Paths 两个全局），只把读+解析丢出去
        if (tryThreadedParse(task)) return true;

        try
        {
            applyChartInfo(task, SongInfoParser.preloadDifficulty(song.songName, song.folder, task.diffName, task.weekData));
        }
        catch (e:Dynamic)
        {
            trace('Failed to preload song info: $e');
        }
        return false;
    }

    /**
     * 把一档的解析结果写回歌曲 + 缓存，并打脏标记。
     * 主线程同步 / 后台线程回调两条路共用，保证两条路的结果落法完全一致。
     */
    private function applyChartInfo(task:Dynamic, info:ParsedSongInfo):Void
    {
        if (task == null || info == null) return;
        var song:NewSongMetaData = task.song;
        if (song == null) return;

        // 合并进已有的 map，不能整体替换：命中缓存时任务只覆盖「缺的那几档」，
        // 替换会把已经解析好的评级丢掉 —— 症状是难度评级时有时无。
        if (song.difficultyInfo == null)
            song.difficultyInfo = new Map<String, ParsedSongInfo>();
        song.difficultyInfo.set(task.diffName, info);

        if (ClientPrefs.data.saveFreeplayCache && task.cacheKey != null)
        {
            var entry:Dynamic = freeplaySongCache.get(task.cacheKey);
            if (entry == null || entry.data == null)
                entry = {data: {}};

            Reflect.setField(entry.data, task.diffName, cacheFieldFor(info));

            // 仍然解析不出来的难度连同谱面时间戳一起记下，下次进 Freeplay 不再重试。
            // 谱面改动后时间戳会变，isMissingRecorded 就会放行重新解析。
            if (!isParsedSongInfoValid(info))
            {
                if (entry.missing == null) entry.missing = {};
                Reflect.setField(entry.missing, task.diffName,
                    SongInfoParser.getChartStamp(song.songName, song.folder, task.diffName, task.weekData));
            }

            freeplaySongCache.set(task.cacheKey, entry);
            freeplayCacheDirty = true;
        }

        markCardDirty(song);
    }

    // ===================== 后台解析（可选，默认关） =====================
    #if (cpp && lime_threads)
    /**
     * 派一个后台解析任务，成功返回 true。
     *
     * 边界很硬：worker 只做 File.getContent + Json.parse + 纯计算；
     * 不碰 Paths / Mods / Assets / trace / 任何 flixel 对象。
     * 路径解析必须留在主线程（resolveChartPathFor 内部会临时改写两个全局）。
     */
    private function tryThreadedParse(task:Dynamic):Bool
    {
        if (!ClientPrefs.data.freeplayThreadedParse) return false;
        if (threadedDead || threadedBusy) return false;

        var song:NewSongMetaData = task.song;
        if (song == null) return false;

        var resolved = SongInfoParser.resolveChartPathFor(song.songName, song.folder, task.diffName, task.weekData);
        // 缺谱面、或只存在于编译期资源索引里（Assets.getText 不是线程安全的）→ 交回同步路径
        if (resolved.path == null) return false;

        // 官方星数的 metadata 路径也留在主线程解析（同 resolveChartPathFor 的全局边界）
        var metadataPath:String = SongInfoParser.resolveMetadataPathFor(song.songName, song.folder, task.diffName, task.weekData);

        var mode:String = SongInfoParser.resolveDifficultyMode();
        var mirror:Null<Bool> = cast ClientPrefs.getGameplaySetting('mirrornotes', false, true);
        var epoch:Int = preloadEpoch;

        // 先置忙再建 Future：万一 lime 没真开线程（lime_threads 未定义时 Future 会同步执行），
        // onComplete 会在构造过程中就触发，顺序反了就会永远卡在「忙」。
        threadedBusy = true;
        threadedAt = haxe.Timer.stamp();
        threadedTask = task;

        var diffName:String = task.diffName;
        var future = new lime.app.Future<ParsedSongInfo>(
            function() return SongInfoParser.parseChartFile(resolved.path, mode, false, mirror, metadataPath, diffName),
            true // ★ 第二参才是 useThreads（LoadingState 传的是 isIntrusive，别照抄）
        );
        future.onComplete(function(info:ParsedSongInfo)
        {
            threadedResults.push({task: task, info: info, epoch: epoch});
        });
        future.onError(function(err:Dynamic)
        {
            threadedResults.push({task: task, info: null, epoch: epoch});
        });
        return true;
    }

    /** 主线程每帧取回结果 —— lime 的 ThreadPool 把回调派回主线程，这里不需要加锁。 */
    private function drainThreadedResults():Void
    {
        if (threadedResults.length == 0) return;

        var batch:Array<Dynamic> = threadedResults;
        threadedResults = [];

        for (result in batch)
        {
            if (result.epoch != preloadEpoch) continue; // 换来源 / 离开界面了，结果作废

            threadedBusy = false;
            threadedTask = null;

            if (result.info != null)
            {
                applyChartInfo(result.task, result.info);
                continue;
            }

            // 线程里搞不定（磁盘路径读不到 / 解析异常）：回主线程同步重试一次
            try
            {
                var t:Dynamic = result.task;
                applyChartInfo(t, SongInfoParser.preloadDifficulty(t.song.songName, t.song.folder, t.diffName, t.weekData));
            }
            catch (e:Dynamic)
            {
                trace('Failed to preload song info (sync retry): $e');
            }
        }
    }

    /** 卡死（网络盘 / 杀软锁文件）时没法 kill 原生线程，只能本会话降级同步。 */
    private function checkThreadedTimeout():Void
    {
        if (!threadedBusy) return;
        if (haxe.Timer.stamp() - threadedAt < 3.0) return;

        threadedDead = true;
        threadedBusy = false;
        trace('Freeplay: 后台解析超时，本会话降级为同步解析');

        // 超时的那个任务补一次同步，别把这一档弄丢
        var t:Dynamic = threadedTask;
        threadedTask = null;
        if (t != null)
        {
            try
            {
                applyChartInfo(t, SongInfoParser.preloadDifficulty(t.song.songName, t.song.folder, t.diffName, t.weekData));
            }
            catch (e:Dynamic)
            {
                trace('Failed to preload song info (timeout retry): $e');
            }
        }
    }
    #else
    private inline function drainThreadedResults():Void {}

    private inline function checkThreadedTimeout():Void {}

    private inline function tryThreadedParse(task:Dynamic):Bool
        return false;
    #end

    /** 只打脏标记，真正的刷新留到每帧末尾统一做（一帧完成 10 档时不能刷 10 次 FlxText）。 */
    private function markCardDirty(song:NewSongMetaData):Void
    {
        var idx:Null<Int> = songIndexMap.get(song);
        if (idx == null) return;

        if (idx >= visibleCardMin && idx <= visibleCardMax && idx < dirtyCards.length)
            dirtyCards[idx] = true;
        if (idx == curSelected) dirtySelected = true;
    }

    /** 把本帧变脏的卡片 / 选中项统一刷一次。 */
    private function flushDirtyCards():Void
    {
        for (i in 0...dirtyCards.length)
        {
            if (!dirtyCards[i]) continue;
            dirtyCards[i] = false;
            if (i < cards.length && cards[i] != null) applyCardSongInfo(i, cards[i]);
        }

        if (dirtySelected)
        {
            dirtySelected = false;
            updateSongInfoTexts();
            // album 和评级数字都是异步到达的，到了要一起刷新
            showCharacterForIndex(curSelected, false);
            // 官方星数也是随谱面解析异步到达的，到了补一次
            updateDifficultyStars();
            if (difficultyCarousel != null)
                difficultyCarousel.refreshRatings(carouselRatingProvider);
        }
    }

    /** 进度只增不减：窗口模式下 convertTotal 会随窗口收缩，直接除会让条倒退。 */
    private inline function displayProgress():Float
    {
        var raw:Float = convertTotal > 0 ? Math.min(1, convertDone / convertTotal) : 1;
        if (raw > convertShown) convertShown = raw;
        return convertShown;
    }

    /**
     * 不写缓存时只解析「选中 ± PRELOAD_WINDOW」，滚太远的待办直接丢。
     * 只在换选中或队列空了时重扫，避免每帧几十次 Reflect 校验。
     */
    private function ensureWindowPreload():Void
    {
        if (songs.length == 0) return;
        // 只在选中项变了时重扫：否则每帧 20 多首歌 × 3 档 × 14 个字段的 Reflect 校验白烧
        if (curSelected == lastWindowSelected) return;
        lastWindowSelected = curSelected;

        var from:Int = Std.int(Math.max(0, curSelected - PRELOAD_WINDOW));
        var to:Int = Std.int(Math.min(songs.length - 1, curSelected + PRELOAD_WINDOW));
        for (i in from...to + 1)
            enqueueWindowSong(songs[i]);

        dropFarPendingTasks();
    }

    private function enqueueWindowSong(song:NewSongMetaData):Void
    {
        if (song == null || preloadBySong.exists(song)) return;

        if (song.customChart != null)
        {
            #if sys
            for (difficulty in song.customChart.difficulties)
            {
                if (isParsedSongInfoValid(song.difficultyInfo.get(difficulty))) continue;
                if (CustomChartData.isChartFailed(song.customChart.song, difficulty)) continue;
                enqueuePreloadTask({kind: 'custom', song: song, diffName: difficulty, weekData: null, cacheKey: null, weight: 1});
            }
            #end
            return;
        }

        var ctx:Dynamic = songPreloadCtx.get(song);
        if (ctx == null) return;

        for (diffName in (ctx.diffs:Array<String>))
        {
            if (isParsedSongInfoValid(song.difficultyInfo.get(diffName))) continue;
            if (SongInfoParser.isChartMissing(song.songName, song.folder, diffName, ctx.weekData)) continue;
            enqueuePreloadTask({
                kind: 'chart',
                song: song,
                diffName: diffName,
                weekData: ctx.weekData,
                cacheKey: ctx.cacheKey,
                weight: 1
            });
        }
    }

    private function dropFarPendingTasks():Void
    {
        var i:Int = pendingSongs.length - 1;
        while (i >= 0)
        {
            var song:NewSongMetaData = pendingSongs[i];
            var idx:Null<Int> = songIndexMap.get(song);
            if (idx != null)
            {
                var dist:Int = idx > curSelected ? idx - curSelected : curSelected - idx;
                if (dist > PRELOAD_DROP_DIST)
                {
                    var bucket:Array<Dynamic> = preloadBySong.get(song);
                    convertTotal -= (bucket == null) ? 0 : bucket.length;
                    if (convertTotal < convertDone) convertTotal = convertDone;
                    preloadBySong.remove(song);
                    pendingSongs.splice(i, 1);
                }
            }
            i--;
        }
    }

    /** 队列空闲一段时间 / 距上次写盘超过 15s 才落盘：转化到一半退出也只丢最后十几秒的成果。 */
    private function flushCacheIfDue():Void
    {
        if (!freeplayCacheDirty || !ClientPrefs.data.saveFreeplayCache) return;

        var now:Float = haxe.Timer.stamp();
        if (now - lastCacheSaveAt < CACHE_SAVE_INTERVAL) return;
        // 还在跑的时候只在间隔够长（15s）时写；闲着就 3s 后收尾
        if (idleSinceEmpty < CACHE_SAVE_IDLE && now - lastCacheSaveAt < CACHE_SAVE_FORCE) return;

        saveFreeplaySongCache();
        freeplayCacheDirty = false;
        lastCacheSaveAt = now;
    }

    /** 清空全部待办（换来源 / 离开界面）。 */
    private function clearPreloadQueue():Void
    {
        preloadBySong.clear();
        pendingSongs = [];
        songPreloadCtx.clear();
        idleSinceEmpty = 0;
        lastWindowSelected = -1;
        profileDumped = false;
        preloadEpoch++;
        #if (cpp && lime_threads)
        // 换来源/离开界面：还在跑的后台解析结果一律作废
        threadedBusy = false;
        threadedTask = null;
        threadedResults = [];
        #end
    }

    private function rebuildSongIndexMap():Void
    {
        songIndexMap.clear();
        for (i in 0...songs.length) songIndexMap.set(songs[i], i);
    }

    // ========================= 转换进度提示 =========================

    /** 挂出常驻提示：标题 + 说明，底部那根条就是进度。 */
    private function beginConvertToast():Void
    {
        convertToast = MessageBox.showProgress(
            Language.getPhrase('freeplay_converter_title', 'Song Converter'),
            Language.getPhrase('freeplay_converter_body', 'Please wait while converting songs...'));
        convertToast.setProgress(displayProgress());
    }

    /** 队列清空：条拉满，稍停一下自己缩回去。 */
    private function finishConvertToast():Void
    {
        if (convertToast == null) return;
        convertDone = convertTotal;
        convertToast.setProgress(1);
        convertToast.closeIn(1.2);
        convertToast = null; // 之后交给 MessageBox 自己滑出销毁
        convertShown = 0;    // 下一轮（换来源后的回填）从 0 重新走，不接着上一轮的满条
    }

    /** 丢弃进度并立刻收起（切换来源 / 离开 Freeplay 时）。 */
    private function resetConvertProgress():Void
    {
        convertTotal = 0;
        convertDone = 0;
        convertShown = 0;
        if (convertToast != null)
        {
            convertToast.close();
            convertToast = null;
        }
    }

    /** 鼠标：卡片命中 / 卡片点击 / Replay / 搜索 / 来源标签 / 难度方块。 */
    private function handleMouseInput():Void
    {
        if (!musicPlayer.playingMusic)
        {
            if (FlxG.mouse.deltaViewX != 0 || FlxG.mouse.deltaViewY != 0 || FlxG.mouse.justPressed || FlxG.mouse.wheel != 0)
                updateMouseInteraction();
        }

        // 卡片点击松手生效：按下时的卡片还在（位移小于阈值）才算点击，选中或直接开歌；
        // 拖拽列表（位移超出阈值）松手后不触发，避免误触。
        if (FlxG.mouse.justReleased)
        {
            if (!musicPlayer.playingMusic && cardPressedIndex != -1
                && Math.abs(FlxG.mouse.y - cardPressY) < CARD_CLICK_SLOP)
            {
                if (cardPressedIndex != curSelected)
                {
                    curSelected = cardPressedIndex;
                    changeSelection();
                    FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
                }
                else
                {
                    selectSong();
                }

                if (cardScroller != null)
                    cardScroller.tweenData = curSelected * CARD_SPACING;
            }
            cardPressedIndex = -1;
        }

        // replay 按钮交互：悬停放大、按住缩回原大小 + 提亮。
        // 命中区随 scale 变（FlxG.mouse.overlaps 走未缩放的 AABB）——鼠标划过边缘时会
        // 出现"刚放大就脱出命中区"的抖动，用户基本察觉不到，先不动。
        var replayHover:Bool = FlxG.mouse.overlaps(replayButton);
        if (replayHover && FlxG.mouse.justPressed)
            replayPressed = true;

        if (replayPressed)
        {
            replayButton.alpha = 1.0;
            replayButton.scale.set(REPLAY_BTN_SCALE, REPLAY_BTN_SCALE);
        }
        else if (replayHover)
        {
            replayButton.alpha = 1.0;
            replayButton.scale.set(0.55, 0.55);
        }
        else
        {
            replayButton.alpha = 0.8;
            replayButton.scale.set(REPLAY_BTN_SCALE, REPLAY_BTN_SCALE);
        }

        // 点空白处 / 点列表：先把键盘焦点从搜索框收回来（Win10 的行为）。
        // 不吞这次点击 —— 卡片才是主要交互，逼玩家点两次会很烦。
        if (searchBar != null && FlxG.mouse.justPressed && !searchBar.isHovered())
            searchBar.unfocus();

        // 松手生效：按下时指针在按钮上（replayPressed）且松手时仍在上面才算点击
        if (FlxG.mouse.justReleased && replayPressed && FlxG.mouse.overlaps(replayButton)
            && curSelected >= 0 && curSelected < songs.length)
        {
            FlxG.sound.play(Paths.sound('confirmMenu'), 0.7);
            persistentUpdate = false;
            openSubState(new LoadReplaySubState(
                this,
                songs[curSelected].songName,
                songs[curSelected].folder,
                Difficulty.getString(curDifficulty),
                songs[curSelected].contentRoot,
                songs[curSelected].variant
            ));
        }

        if (FlxG.mouse.justReleased)
            replayPressed = false;

        // Mod 文本同理：按住时提亮，松手仍在文本上才打开选择器。
        // 空列表时无论设置开没开都允许点 —— 这是玩家切到别的模组 / 内容包的入口。
        var canPickFolder:Bool = ClientPrefs.data.freeplayModFolder || songs.length == 0;
        var modTextHover:Bool = canPickFolder && modFolderBg != null
            && modFolderBg.containsScreen(FlxG.mouse.x, FlxG.mouse.y);
        if (modTextHover && FlxG.mouse.justPressed)
            modTextPressed = true;
        modFolderHovered = modTextHover;

        if (modTextPressed && FlxG.mouse.justReleased && modTextHover && !musicPlayer.playingMusic && !inModFolderSelector)
            openModFolderSelector();

        // 处理完才清空
        if (FlxG.mouse.justReleased)
            modTextPressed = false;

        refreshModFolderVisual();

        // 点难度方块：点别的块 = 切难度（音效由 changeDiff -> setSelected 放），
        // 点当前选中的那块 = 直接开始这首歌。
        if (FlxG.mouse.justPressed && difficultyCarousel != null && songs.length > 0)
        {
            var hitDiff:Int = difficultyCarousel.tryClick();
            if (hitDiff >= 0)
            {
                if (hitDiff == curDifficulty)
                {
                    selectSong();
                }
                else
                {
                    changeDiff(hitDiff - curDifficulty);
                    _updateSongLastDifficulty();
                    updateCardDifficultyInfo();
                }
            }
        }
    }

    /** 键盘：切歌 / 切难度 / 返回 / 确认 / 试听 / 重置成绩。 */
    private function handleKeyboardInput(elapsed:Float):Void
    {
        var shiftMult:Int = 1;
        if(FlxG.keys.pressed.SHIFT && !musicPlayer.playingMusic) shiftMult = 3;

        if (!musicPlayer.playingMusic && PsychUIInputText.focusOn == null && !inModFolderSelector)
        {
            if(songs.length > 1)
            {
                if(FlxG.keys.justPressed.HOME)
                {
                    curSelected = 0;
                    changeSelection();
                    holdTime = 0;
                }
                else if(FlxG.keys.justPressed.END)
                {
                    curSelected = songs.length - 1;
                    changeSelection();
                    holdTime = 0;
                }
                if (controls.UI_UP_P)
                {
                    changeSelection(-shiftMult);
                    holdTime = 0;
                }
                if (controls.UI_DOWN_P)
                {
                    changeSelection(shiftMult);
                    holdTime = 0;
                }

                if(controls.UI_DOWN || controls.UI_UP)
                {
                    var checkLastHold:Int = Math.floor((holdTime - 0.5) * 10);
                    holdTime += elapsed;
                    var checkNewHold:Int = Math.floor((holdTime - 0.5) * 10);

                    if(holdTime > 0.5 && checkNewHold - checkLastHold > 0)
                        changeSelection((checkNewHold - checkLastHold) * (controls.UI_UP ? -shiftMult : shiftMult));
                }
            }

            // 切难度与歌曲数量无关：筛选到只剩一首时也要能换档
            if (Difficulty.list.length > 1)
            {
                if (controls.UI_LEFT_P)
                {
                    changeDiff(-1);
                    _updateSongLastDifficulty();
                    updateCardDifficultyInfo();
                }
                else if (controls.UI_RIGHT_P)
                {
                    changeDiff(1);
                    _updateSongLastDifficulty();
                    updateCardDifficultyInfo();
                }
            }
        }

        if (!inModFolderSelector && (controls.BACK || FlxG.mouse.justPressedRight))
        {
            // 搜索框还吃键盘时这一下属于「退出输入」，不是「返回主菜单」。
            // searchKeyGuard 覆盖 ESC 已经清掉 focusOn 的那一帧（见字段注释）。
            if (PsychUIInputText.focusOn != null || searchKeyGuard > 0)
                return;

            // 过滤中：这一下先退出过滤视图（回到完整列表），别一步退到主菜单
            if (filterBaseSongs != null && filterAppliedQuery.length > 0)
            {
                pendingFilterQuery = '';
                if (searchBar != null) searchBar.setText('');
                FlxG.sound.play(Paths.sound('cancelMenu'));
                return;
            }

            if (musicPlayer.playingMusic)
            {
                releasePreviewAudio();
                FlxG.sound.play(Paths.sound('cancelMenu'));

                FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);
                FlxTween.tween(FlxG.sound.music, {volume: 1}, 1);
            }
            else
            {
                persistentUpdate = false;
                FlxG.sound.play(Paths.sound('cancelMenu'));
                MusicBeatState.switchState(new MainMenuState());
            }
        }
        else if (!inModFolderSelector && PsychUIInputText.focusOn == null)
        {
            if(FlxG.keys.justPressed.CONTROL || FlxG.mouse.justPressedMiddle && !musicPlayer.playingMusic)
            {
                persistentUpdate = false;
                openSubState(new GameplayChangersSubstate());
            }
            else if (FlxG.keys.justPressed.ENTER && !musicPlayer.playingMusic && searchKeyGuard <= 0)
            {
                selectSong();
            }
            else if (FlxG.keys.justPressed.SPACE && searchKeyGuard <= 0)
            {
                togglePlaySong();
            }
        }

        if (!inModFolderSelector && PsychUIInputText.focusOn == null && controls.RESET && !musicPlayer.playingMusic)
        {
            if (curSelected < 0 || curSelected >= songs.length)
            {
                FlxG.sound.play(Paths.sound('cancelMenu'));
            }
            else
            {
                persistentUpdate = false;
                openSubState(new ResetScoreSubState(songs[curSelected].songName, curDifficulty, songs[curSelected].songCharacter, -1, songs[curSelected].folder));
                FlxG.sound.play(Paths.sound('scrollMenu'));
            }
        }
    }
    
    function updateMouseInteraction()
    {
        if (cards.length == 0) return;
        if (inModFolderSelector) return;

        var newMouseOverCard:Int = -1;
        // 顶部栏与底部提示条区域不参与卡片命中
        if (FlxG.mouse.y < FlxG.height - 50 && FlxG.mouse.y > 85)
        {
            computeVisibleCardRange();
            for (i in visibleCardMin...visibleCardMax + 1)
            {
                var card:FreeplayCard = cards[i];
                if (card != null && card.checkMouseOver())
                {
                    newMouseOverCard = i;
                    break;
                }
            }
        }

        setHoveredCard(newMouseOverCard);

        if (FlxG.mouse.justPressed && newMouseOverCard != -1)
        {
            // 按下只记录候选卡，不立刻选中 / 不立刻开歌 —— 统一在松手时判定
            // （见 update 主体的松手处理），拖拽列表时不会误触选中已按下的卡片。
            cardPressedIndex = newMouseOverCard;
            cardPressY = FlxG.mouse.y;
        }
    }

    /** 切换卡片悬停态。updatePosition 每帧重算 alpha，所以悬停只能靠状态位，不能直接 setAlpha。 */
    function setHoveredCard(index:Int):Void
    {
        if (index == mouseOverCard) return;

        if (mouseOverCard >= 0 && mouseOverCard < cards.length && cards[mouseOverCard] != null)
            cards[mouseOverCard].setHovered(false);
        if (index >= 0 && index < cards.length && cards[index] != null)
            cards[index].setHovered(true);

        mouseOverCard = index;
    }
    
    /**
     * 把当前选中歌的谱面读进 PlayState.SONG。
     * 自定义谱面走转换；普通歌 / 内容包走 Song.loadFromJson（内容包带上资源根与变体）。
     * 失败时抛异常，由调用方决定是显示错误还是回退。
     */
    private function loadCurrentChartIntoPlayState():Void
    {
        var songLowercase:String = Paths.formatToSongPath(songs[curSelected].songName);
        var poop:String = Highscore.formatSong(songLowercase, curDifficulty);

        Mods.currentModDirectory = songs[curSelected].folder;
        Paths.currentChartDirectory = null;

        if (songs[curSelected].customChart != null && songs[curSelected].customChart.isValid())
        {
            if (!loadCustomChart(curSelected))
                throw new haxe.Exception('Unable to convert custom chart');
        }
        else
        {
            // 普通歌 / 内容包歌：清空自定义谱面上下文；内容包把资源根 + 变体带上
            Paths.setChartContext(null, null, false, null, songs[curSelected].contentRoot,
                songs[curSelected].metaArtist, songs[curSelected].metaCharter, songs[curSelected].variant);
            PlayState.clearChartContext();
            Song.loadFromJson(poop, songLowercase);
        }

        PlayState.isStoryMode = false;
        PlayState.storyDifficulty = curDifficulty;
    }

    /**
     * 把当前选中的谱面加载进 PlayState.SONG（进入游戏 / 编辑器的公共部分）。
     * 成功返回 true；失败时弹一条 MessageBox（右上角 toast）并返回 false。
     */
    function loadSongIntoPlayState():Bool
    {
        if (curSelected < 0 || curSelected >= songs.length) return false;

        try
        {
            loadCurrentChartIntoPlayState();

            if (!isContentMode())
                trace('CURRENT WEEK: ' + WeekData.getWeekFileName());
        }
        catch(e:haxe.Exception)
        {
            trace('ERROR! ${e.message}');
            trace(e.stack); // 完整栈只留给控制台，通知条里放不下

            var songLowercase:String = Paths.formatToSongPath(songs[curSelected].songName);
            var errorStr:String = e.message;
            if(errorStr.contains('There is no TEXT asset with an ID of') && errorStr.indexOf(songLowercase) >= 0)
                errorStr = 'Missing file: ' + errorStr.substring(errorStr.indexOf(songLowercase), errorStr.length-1);

            // 折成三四行就够看了，再长会把通知条撑到半个屏幕
            if (errorStr.length > 160) errorStr = errorStr.substr(0, 157) + '...';

            // 连点失败卡片会堆一串提示，先把上一条关掉
            if (loadErrorToast != null && MessageBox.active.indexOf(loadErrorToast) >= 0)
                loadErrorToast.close();
            loadErrorToast = MessageBox.show('Failed to load the song', 'Error: ' + errorStr, MESSAGE, null, 8);

            FlxG.sound.play(Paths.sound('cancelMenu'));

            return false;
        }

        return true;
    }

    /**
     * 游玩次数 +1。键走 Highscore.formatSong，保证模组隔离与 opponentplay 分档一致。
     * 练习模式 / botplay 默认不计（ClientPrefs.data.countPracticePlays）。
     */
    function countSongPlay():Void
    {
        if (curSelected < 0 || curSelected >= songs.length) return;

        var isPractice:Bool = ClientPrefs.getGameplaySetting('practice') == true;
        var isBotplay:Bool = ClientPrefs.getGameplaySetting('botplay') == true;
        if ((isPractice || isBotplay) && !ClientPrefs.data.countPracticePlays) return;

        var songLowercase:String = Paths.formatToSongPath(songs[curSelected].songName);
        Highscore.savePlayCount(songLowercase, curDifficulty, songs[curSelected].folder, ClientPrefs.getGameplaySetting('opponentplay'));
    }

    /**
     * 离开 Freeplay 前的公共前置：停试听、把谱面读进 PlayState.SONG、
     * 换过模组目录就释放旧图形、准备加载屏。
     * 返回 false 表示谱面加载失败（错误已用 MessageBox 弹出），界面保持可操作。
     */
    private function prepareSongLoad():Bool
    {
        releasePreviewAudio();

        if (!loadSongIntoPlayState()) return false;

        // 离开前留快照：回来时列表按全量重建，过滤视图里的下标不能直接复用
        pendingReturnSongKey = (curSelected >= 0 && curSelected < songs.length) ? songKeyOf(songs[curSelected]) : null;
        pendingReturnFilter = (searchBar != null) ? searchBar.getText() : filterRawQuery;

        persistentUpdate = false;

        @:privateAccess
        if (PlayState._lastLoadedModDirectory != Mods.currentModDirectory)
            Paths.freeGraphicsFromMemory();

        LoadingState.prepareToSong();
        return true;
    }

    /** 进 PlayState / 编辑器之后的收尾：标记离开、销毁试听人声、刷新 Discord。 */
    private function finishSongLoad():Void
    {
        stopMusicPlay = true;
        destroyFreeplayVocals();
        #if (MODS_ALLOWED && DISCORD_ALLOWED)
        DiscordClient.loadModRPC();
        #end
    }

    /**
     * 从 Freeplay 直接进入谱面编辑器（Toolbar 的 EDITOR 按钮）。
     * ChartingState 从 PlayState.SONG 读谱，所以必须先加载成功。
     */
    public function openChartEditor():Void
    {
        #if sys
        if (!prepareSongLoad()) return;

        LoadingState.loadAndSwitchState(new states.editors.ChartingState(), false);
        finishSongLoad();
        #end
    }

    function selectSong()
    {
        if (curSelected < 0 || curSelected >= songs.length) return;
        backend.Bread.crumb('FP.selectSong ' + songs[curSelected].songName);

        if (!prepareSongLoad()) return;

        countSongPlay();

        if (ClientPrefs.data.transitionType == "fade") FlxTransitionableState.skipNextTransOut = true;
        LoadingState.loadAndSwitchState(new PlayState());
        #if !SHOW_LOADING_SCREEN FlxG.sound.music.stop(); #end
        finishSongLoad();
    }
    
    function getVocalFromCharacter(char:String)
    {
        try
        {
            var path:String = Paths.getPath('characters/$char.json', TEXT);
            var character:Dynamic = Json.parse(Paths.assetText(path));
            return character.vocals_file;
        }
        catch (e:Dynamic) {}
        return null;
    }

    public static function destroyFreeplayVocals():Void
    {
        var playerVocals:FlxSound = vocals;
        vocals = null;
        if (playerVocals != null)
        {
            playerVocals.onComplete = null;
            playerVocals.stop();
            playerVocals.persist = false;
            FlxDestroyUtil.destroy(playerVocals);
        }

        var opponent:FlxSound = opponentVocals;
        opponentVocals = null;
        if (opponent != null)
        {
            opponent.onComplete = null;
            opponent.stop();
            opponent.persist = false;
            FlxDestroyUtil.destroy(opponent);
        }
    }

    private function releasePreviewAudio():Void
    {
        // 音乐回调闭包会捕获整个 FreeplayState，必须先断开再销毁音频。
        if (FlxG.sound.music != null)
            FlxG.sound.music.onComplete = null;
        // 已经停了就别留着「播完」的标记，否则下一帧会拿旧标记去走循环分支
        previewCompletePending = false;
        if (musicPlayer != null && musicPlayer.playingMusic)
            musicPlayer.stopMusic();
        destroyFreeplayVocals();
        instPlaying = -1;
    }

    function changeDiff(change:Int = 0)
    {
        if (musicPlayer.playingMusic || curSelected < 0 || curSelected >= songs.length)
            return;
        
        curDifficulty = FlxMath.wrap(curDifficulty + change, 0, Difficulty.list.length-1);
        
        #if !switch
        var highscoreMode:String = ClientPrefs.getGameplaySetting('opponentplay');
        // 用只读版：切难度会反复读，getScore/getRating 对缺失键会写回存档并 flush
        intendedScore = Highscore.peekScore(songs[curSelected].songName, curDifficulty, songs[curSelected].folder, highscoreMode);
        intendedRating = Highscore.peekRating(songs[curSelected].songName, curDifficulty, songs[curSelected].folder, highscoreMode);
        refreshIntendedFC();
        #end

        lastDifficultyName = Difficulty.getString(curDifficulty, false);
        var displayDiff:String = Difficulty.getString(curDifficulty);
        if (Difficulty.list.length > 1)
            diffText.text = '< ' + displayDiff.toUpperCase() + ' >';
        else
            diffText.text = displayDiff.toUpperCase();

        positionHighscore();
        // 顺带把空列表提示 / 难度轮盘的可见性对一遍（名单变了就会走这里）
        updateEmptyState();

        updateCardDifficultyInfo();
        updateSongInfoTexts();
        // 专辑是按难度取的（原版每个变体一个 album），换难度要重挑一次封面
        showCharacterForIndex(curSelected, false);
        // 官方星星跟难度走（ratings 按难度档），和封面同节奏刷
        updateDifficultyStars();

        if (difficultyCarousel != null)
        {
            // 只有用户主动切（change != 0）才响 —— create / changeSelection 里的
            // 无参 changeDiff() 不该出声
            difficultyCarousel.setSelected(curDifficulty, change != 0);
            difficultyCarousel.refreshRatings(carouselRatingProvider);
        }
    }

    function openSearchSubstate()
    {
        if (musicPlayer.playingMusic || songs.length == 0) return;
        if (searchBar != null) searchBar.unfocus();
        persistentUpdate = false;
        openSubState(new SearchSubState(songs, function(song:NewSongMetaData) {
            // ★ 打开搜索界面的那一帧，MouseMove 已经把本次鼠标按下记成了“待拖拽”，
            //   而搜索期间本 state 不更新，这个状态会一直残留到点击搜索结果之后。
            //   若不清掉，恢复更新的第一帧会被判成“开始拖拽”并 cancelMoveTo()，
            //   把下面设置的 tweenData 跳转取消掉（表现为只选中卡片、列表不滚动）。
            if (cardScroller != null) cardScroller.resetInputState();

            for (i in 0...songs.length) {
                if (songs[i] == song) {
                    curSelected = i;
                    changeSelection(0, true);
                    break;
                }
            }
            persistentUpdate = true;
        }));
    }

    // ===================== 过滤器模式（搜索直接筛 Freeplay 本体） =====================

    /**
     * 关键词是否命中一首歌。
     * 支持空格分隔的多词 AND（"bope pico" 能命中 'Bopeebo (Pico Mix)'），
     * 匹配域与老 SearchSubState 一致：路径歌名 / 展示名 / 模组目录，外加变体标签。
     */
    private function songMatchesQuery(song:NewSongMetaData, query:String):Bool
    {
        if (song == null) return false;

        var hay:String = '';
        if (song.songName != null) hay += song.songName.toLowerCase();
        if (song.displayName != null) hay += '\n' + song.displayName.toLowerCase();
        if (song.folder != null) hay += '\n' + song.folder.toLowerCase();
        if (song.variantLabel != null) hay += '\n' + song.variantLabel.toLowerCase();

        for (token in query.split(' '))
        {
            if (token.length == 0) continue;
            if (hay.indexOf(token) < 0) return false;
        }
        return true;
    }

    /** 过滤视图 / 回来还原共用的纯数据筛选（不碰界面）：把 base 按关键词过一遍。 */
    private function filterSongsByQuery(base:Array<NewSongMetaData>, query:String):Array<NewSongMetaData>
    {
        var matched:Array<NewSongMetaData> = [];
        for (song in base)
            if (query.length == 0 || songMatchesQuery(song, query)) matched.push(song);
        return matched;
    }

    /**
     * 歌的唯一身份键：跨状态还原选中项只能靠它。
     * 过滤视图的下标和全量列表不是一套，回来时光用 curSelected 会指到别的歌上。
     */
    public static function songKeyOf(song:NewSongMetaData):String
    {
        if (song == null) return '';
        return song.songName
            + '\n' + (song.folder == null ? '' : song.folder)
            + '\n' + (song.contentRoot == null ? '' : song.contentRoot)
            + '\n' + (song.variant == null ? '' : song.variant)
            + '\n' + (song.customChart == null || song.customChart.directory == null ? '' : song.customChart.directory);
    }

    /** 按身份键找下标；同一首被多个周收录时取离 hint（旧下标）最近的那个，避免跳远。 */
    private static function indexBySongKey(list:Array<NewSongMetaData>, key:String, hint:Int):Int
    {
        var best:Int = -1;
        var bestDist:Int = 0;
        for (i in 0...list.length)
        {
            if (songKeyOf(list[i]) != key) continue;
            var dist:Int = (i > hint) ? i - hint : hint - i;
            if (best < 0 || dist < bestDist)
            {
                best = i;
                bestDist = dist;
            }
        }
        return best;
    }

    /**
     * 从 PlayState / 编辑器回来时还原上一次的过滤视图与选中歌。
     * 顺序很关键：先在**全量**列表里按歌身份定位（这时还没过滤），再套关键词过滤，
     * 最后在过滤结果里重新求一次下标 —— 反过来做就会拿到过滤前的旧下标。
     */
    private function restoreReturnSelection():Void
    {
        var key:String = pendingReturnSongKey;
        var rawQuery:String = pendingReturnFilter;
        pendingReturnSongKey = null;
        pendingReturnFilter = '';

        if (key != null && key.length > 0 && songs.length > 0)
        {
            var idx:Int = indexBySongKey(songs, key, curSelected);
            if (idx >= 0) curSelected = idx;
        }

        var query:String = (rawQuery == null) ? '' : rawQuery.toLowerCase().trim();
        if (query.length == 0) return;
        if (!ClientPrefs.data.freeplaySearch || !ClientPrefs.data.freeplaySearchInline) return;
        if (songs.length == 0) return;

        var matched:Array<NewSongMetaData> = filterSongsByQuery(songs, query);
        // 一首都没命中就别还原了：不能把玩家丢进空列表，还留个说不清的过滤态
        if (matched.length == 0) return;

        var keep:NewSongMetaData = (curSelected >= 0 && curSelected < songs.length) ? songs[curSelected] : null;

        filterBaseSongs = songs.copy();
        filterAppliedQuery = query;
        filterRawQuery = rawQuery.trim();
        songs = matched;

        curSelected = (keep == null) ? 0 : songs.indexOf(keep);
        if (curSelected < 0) curSelected = 0;
    }

    /** 过滤器模式下每次输入都走这里：重建 songs 子集并把界面同步过去。 */
    private function applySongFilter(rawQuery:String):Void
    {
        if (!ClientPrefs.data.freeplaySearchInline) return;

        var query:String = (rawQuery == null) ? '' : rawQuery.toLowerCase().trim();
        filterRawQuery = (rawQuery == null) ? '' : rawQuery.trim();
        if (query == filterAppliedQuery) return;
        filterAppliedQuery = query;

        // 试听中筛选：列表换了，试听索引会指到别的歌上，先停掉
        if (musicPlayer != null && musicPlayer.playingMusic)
            releasePreviewAudio();

        if (filterBaseSongs == null)
        {
            // 关键词本来就是空的：没进过滤状态，什么都不用做
            if (query.length == 0)
            {
                updateSearchCount();
                return;
            }
            filterBaseSongs = songs.copy();
        }

        // 记住当前选中的歌（对象引用），过滤后它还在结果里就继续保持选中
        var keep:NewSongMetaData = (curSelected >= 0 && curSelected < songs.length) ? songs[curSelected] : null;

        songs = filterSongsByQuery(filterBaseSongs, query);

        // 已物化的卡片全部摘掉重建（它们按旧下标摆位，留着会显示错歌）
        for (i in 0...cards.length)
            releaseCard(i);
        cards = [];
        mouseOverCard = -1;
        cardPressedIndex = -1;
        visibleCardMin = 0;
        visibleCardMax = -1;

        var target:Int = 0;
        var sameSelection:Bool = false;
        if (keep != null)
        {
            for (i in 0...songs.length)
            {
                if (songs[i] == keep)
                {
                    target = i;
                    sameSelection = true;
                    break;
                }
            }
        }
        curSelected = target;

        initializeCardSlots();

        // 列表被筛空就收掉滚动控制器；从空恢复到非空时重建；只是长度变了就改上限。
        // 不整体重建 —— 重建会把拖拽 / 惯性状态一起清掉，边打字边重建会明显顿。
        if (songs.length == 0)
        {
            resetCardScroller();
        }
        else if (cardScroller == null)
        {
            cardScroller = createCardScroller();
            add(cardScroller);
        }
        else
        {
            cardScroller.moveLimit = [0, Math.max(0, (songs.length - 1) * CARD_SPACING)];
            cardScroller.resetInputState();
        }

        lerpSelected = target;
        cardScrollPos = target * CARD_SPACING;
        if (cardScroller != null)
            cardScroller.tweenData = cardScrollPos;

        emptyReason = (songs.length == 0 && query.length > 0)
            ? Language.getPhrase('freeplay_empty_no_match', 'No songs match your search.')
            : '';
        updateEmptyState();
        updateSearchCount();

        if (songs.length == 0)
            return;

        // 选中歌没变时只需要重摆卡片：背景 / 封面 / 难度 / 成绩都是同一首的，别重复读盘
        if (sameSelection)
        {
            updateCardsPosition();
            updateCardsRating();
            return;
        }

        // 换了一首：走完整的切歌流程（难度表 / 难度记忆 / 背景色 / 封面立绘 / 难度轮盘全在里面）
        changeSelection(0, false);
    }

    /**
     * 清掉过滤视图、把 songs 还原成基准列表。
     * 换来源 / 换模组文件夹时必须调 —— 否则新列表会被旧基准整片盖回去。
     */
    private function resetSearchFilter():Void
    {
        filterBaseSongs = null;
        filterAppliedQuery = '';
        filterRawQuery = '';
        pendingFilterQuery = null;
        if (searchBar != null) searchBar.setText('');
        if (searchCountText != null) searchCountText.visible = false;
    }

    /** 右上角"命中 / 总数"提示。只在过滤器模式、且确实有关键词时显示。 */
    private function updateSearchCount():Void
    {
        if (searchCountText == null) return;

        var active:Bool = filterBaseSongs != null && filterAppliedQuery.length > 0;
        searchCountText.visible = active;
        if (!active) return;

        searchCountText.text = '${songs.length} / ${filterBaseSongs.length}';
        searchCountText.color = (songs.length == 0) ? FlxColor.fromRGB(220, 90, 90) : FlxColor.GRAY;
    }

    function changeSelection(change:Int = 0, playSound:Bool = true)
    {
        if (songs.length == 0) return;
        
        var previousFolder:String = Mods.currentModDirectory;

        curSelected = FlxMath.wrap(curSelected + change, 0, songs.length-1);
        var targetScroll:Float = curSelected * CARD_SPACING;
        var maxScroll = Math.max(0, (songs.length - 1) * CARD_SPACING);
        targetScroll = Math.max(0, Math.min(targetScroll, maxScroll));
        if (cardScroller != null && !inModFolderSelector)
            cardScroller.tweenData = targetScroll;

        Mods.currentModDirectory = isContentMode() ? ClientPrefs.data.customChartModFolder : songs[curSelected].folder;
        Paths.currentChartDirectory = songs[curSelected].customChart == null ? null : songs[curSelected].customChart.directory;
        setModFolderText(getModFolderDisplayText(songs[curSelected]));
        if (musicPlayer.playingMusic)
            return;
        _updateSongLastDifficulty();
        
        if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

        var newColor:Int = songs[curSelected].color;
        if(newColor != intendedColor)
        {
            intendedColor = newColor;
            FlxTween.cancelTweensOf(menuBg);
            FlxTween.color(menuBg, 0.5, menuBg.color, intendedColor);
        }

        updateCornerGlow();

        if (songs[curSelected].folder != previousFolder)
        {
            var newMenuBgGraphic:Dynamic = getMenuDesatGraphicForFolder(songs[curSelected].folder);
            if (newMenuBgGraphic != null && newMenuBgGraphic != menuBg.graphic)
            {
                changeBackground(newMenuBgGraphic);
            }
        }
        
        if (!isContentMode())
        {
            // 浏览普通歌 / 内容包歌时同步资源根与变体，卡片与角色图才能取到包内资源，
            // 档位键（Highscore / 谱面文件名）也才带得上变体后缀
            Paths.setContentRoot(songs[curSelected].contentRoot, songs[curSelected].variant);
            PlayState.storyWeek = songs[curSelected].week;
            var weekData = WeekData.weeksLoaded.get(WeekData.weeksList[PlayState.storyWeek]);
            if (weekData != null)
            {
                WeekData.setDirectoryFromWeek(weekData);

                if (weekData.difficulties != null && weekData.difficulties.length > 0)
                {
                    var diffStr:String = weekData.difficulties;
                    var customDiffs:Array<String> = diffStr.split(',');
                    for (i in 0...customDiffs.length)
                    {
                        customDiffs[i] = customDiffs[i].trim();
                    }
                    Difficulty.copyFrom(customDiffs);
                }
                else
                {
                    Difficulty.loadFromWeek(weekData);
                }
            }
            else
            {
                Difficulty.loadFromWeek();
            }
        }
        else
        {
            // Content 模式的内容包谱面也要带回自己的资源根（变体由包反查），
            // 否则切歌时 Highscore / 谱面键会沿用上一首的上下文。
            var contentRoot:String = songs[curSelected].contentRoot;
            if ((contentRoot == null || contentRoot.length == 0) && songs[curSelected].customChart != null)
                contentRoot = songs[curSelected].customChart.contentRoot;
            Paths.setContentRoot(contentRoot, songs[curSelected].variant);
            setCustomDifficultyList(songs[curSelected]);
        }
        
        var savedDiff:String = songs[curSelected].lastDifficulty;
        var lastDiff:Int = Difficulty.list.indexOf(lastDifficultyName);
        
        if (savedDiff != null && Difficulty.list.contains(savedDiff))
        {
            curDifficulty = Difficulty.list.indexOf(savedDiff);
        }
        else if (lastDiff > -1 && lastDiff < Difficulty.list.length)
        {
            curDifficulty = lastDiff;
        }
        else
        {
            curDifficulty = 0;
        }
        
        if (curDifficulty == -1 || curDifficulty >= Difficulty.list.length)
            curDifficulty = 0;
        
        // 出图必须排在 changeDiff() 之前：changeDiff 会用 animated=false 先摆一次图
        // （它要处理按难度换封面的情况），同图已显示时 display 的守卫会直接返回，
        // 后面这里带动画的调用就再也放不出来了 —— 入场动画会被同一个帧里的静态出图吃掉。
        showArtForIndex(curSelected, true);
        showCharacterForIndex(curSelected, true);

        changeDiff();
        _updateSongLastDifficulty();

        // 难度列表刚按周/谱面重设过，carousel 得跟着重建；且必须放在 curDifficulty
        // 定稿之后 —— 上面那句 changeDiff() 就是定稿点。
        rebuildDifficultyCarousel();

        updateEmptyState();
    }

    // ===================== 背景切换：渐变 / 马赛克 =====================

    /** 渐变过渡时长（秒）。旧图淡出的同时新图直接落位，中间不闪黑。 */
    static inline var BG_FADE_DURATION:Float = 0.35;
    /**
     * 渐变过渡里给「旧图快照层」挂的模糊半径，0 = 关掉（纯淡出）。
     *
     * 只算一次（FlxFilteredSprite 的 filterDirty 机制），不是逐帧重算 —— 逐帧改半径等于
     * 每帧重跑一遍全屏高斯，720p 就要 6 个 pass，得不偿失。
     * 半径越大，滤镜缓冲的 padding 越大（结果纹理约 (w+2r)×(h+2r)，另加两张 ping-pong）。
     */
    static inline var BG_FADE_BLUR:Float = 8;
    /** 马赛克过渡糊到多大再换图（沿用原来的 48，观感就是靠这个值）。 */
    static inline var BG_MOSAIC_STRENGTH:Float = 48;

    /** 背景切换用马赛克而不是渐变。 */
    inline static function useMosaicBackgroundTransition():Bool
    {
        return ClientPrefs.data.freeplayBgTransition == 'mosaic';
    }

    /**
     * 按当前模式决定主背景挂不挂 MosaicEffect。
     * 渐变模式把 shader 摘掉：少一次全屏自定义着色，也避免「滤镜 + shader」这条
     * 没验证过的组合出现在默认路径上（马赛克模式自己不会设 filters）。
     */
    private function applyBackgroundShaderMode():Void
    {
        if (menuBg == null || bgEffect == null) return;
        if (useMosaicBackgroundTransition()) menuBg.shader = bgEffect.shader;
        else menuBg.shader = null;
    }

    /**
     * 背景切换的唯一入口，按 ClientPrefs.data.freeplayBgTransition 分流。
     * 目前只有「切模组文件夹」会走到这里（同一文件夹内换歌只改 color 染色）。
     */
    function changeBackground(newGraphic:Dynamic):Void
    {
        if (menuBg == null || newGraphic == null || newGraphic == menuBg.graphic) return;

        cancelBackgroundTransition();
        applyBackgroundShaderMode();

        if (useMosaicBackgroundTransition()) changeBackgroundMosaic(newGraphic);
        else changeBackgroundFade(newGraphic);
    }

    /** 立刻收掉进行中的过渡：快照层丢弃、马赛克强度归位。 */
    private function cancelBackgroundTransition():Void
    {
        pendingBgGraphic = null;
        if (bgFadeTween != null)
        {
            bgFadeTween.cancel();
            bgFadeTween = null;
        }
        destroyBackgroundSnapshot();

        if (bgEffectTween != null)
        {
            bgEffectTween.cancel();
            bgEffectTween = null;
        }
        if (bgEffect != null)
            bgEffect.setStrength(MosaicEffect.DEFAULT_STRENGTH, MosaicEffect.DEFAULT_STRENGTH);
    }

    /** 摘掉并销毁旧图快照层（过渡结束 / 被下一次切换顶掉）。 */
    private function destroyBackgroundSnapshot():Void
    {
        if (menuBgPrev == null) return;
        var prev:FlxFilteredSprite = menuBgPrev;
        menuBgPrev = null;
        // 先从成员里摘出来：FlxGroup.destroy() 之后 members 会被置 null，那时就摘不掉了
        if (members != null && members.indexOf(prev) >= 0)
            remove(prev, true);
        prev.destroy();
    }

    /**
     * 渐变：旧图留一层快照压在 menuBg 上淡出，新图下一帧落位。
     *
     * 不走「淡到黑再淡回来」——那会闪一次黑；快照层只是多一个 sprite 引用同一张 FlxGraphic，
     * 不复制像素。挂一次 BlurFilter 让旧图在淡出时失焦，比纯 alpha 更像镜头换焦。
     */
    function changeBackgroundFade(newGraphic:Dynamic):Void
    {
        var prevGraphic = menuBg.graphic;
        if (prevGraphic == null)
        {
            // 还没有底图（缺 menuDesat）：没有可淡出的旧层，直接落位
            menuBg.loadGraphic(newGraphic);
            menuBg.screenCenter();
            return;
        }

        var prev:FlxFilteredSprite = new FlxFilteredSprite();
        prev.loadGraphic(prevGraphic);
        prev.antialiasing = menuBg.antialiasing;
        prev.color = menuBg.color;
        prev.scrollFactor.copyFrom(menuBg.scrollFactor);
        prev.alpha = 1;
        // 位置先按未挂滤镜的真实尺寸定好：滤镜的绘制矩阵是另算的，width/height 读的仍是原图
        prev.screenCenter();

        if (BG_FADE_BLUR > 0)
            prev.filters = [new BlurFilter(BG_FADE_BLUR, BG_FADE_BLUR, BitmapFilterQuality.LOW)];

        // 插到 menuBg 正上方。add() 是追加到末尾，会盖住卡片和右上信息栏
        var bgIndex:Int = (members != null) ? members.indexOf(menuBg) : -1;
        if (bgIndex < 0) add(prev);
        else insert(bgIndex + 1, prev);

        menuBgPrev = prev;
        // 新图留到下一帧再解码：那一帧旧图快照已经 alpha=1 铺满屏，解码卡顿被完全盖住
        pendingBgGraphic = newGraphic;
    }

    /** 消费上一帧埋下的换图请求：解码完成后才开始淡出（顺序反了就等于没遮住卡顿）。 */
    private function applyPendingBackground():Void
    {
        if (pendingBgGraphic == null) return;
        var graphic:Dynamic = pendingBgGraphic;
        pendingBgGraphic = null;
        if (menuBg == null || graphic == menuBg.graphic)
        {
            // 没换成：快照层不能留在场上（alpha 还是 1，会把背景永久冻住）
            destroyBackgroundSnapshot();
            return;
        }

        menuBg.loadGraphic(graphic);
        menuBg.screenCenter();

        if (menuBgPrev == null) return;
        bgFadeTween = FlxTween.tween(menuBgPrev, {alpha: 0}, BG_FADE_DURATION, {
            ease: FlxEase.quadOut,
            onComplete: function(_) {
                bgFadeTween = null;
                destroyBackgroundSnapshot();
            }
        });
    }

    /** 马赛克：先糊到最大再换图，最后退回来（原有效果，逻辑没动）。 */
    function changeBackgroundMosaic(newGraphic:Dynamic):Void
    {
        if (menuBg.shader == null && bgEffect != null) menuBg.shader = bgEffect.shader;

        bgEffectTween = FlxTween.num(MosaicEffect.DEFAULT_STRENGTH, BG_MOSAIC_STRENGTH, 0.25, {type: ONESHOT, ease: FlxEase.quadIn}, function(v:Float)
        {
            bgEffect.setStrength(v, v);
        });

        bgEffectTween.onComplete = function(twn:FlxTween)
        {
            menuBg.loadGraphic(newGraphic);
            menuBg.screenCenter();

            bgEffectTween = FlxTween.num(BG_MOSAIC_STRENGTH, MosaicEffect.DEFAULT_STRENGTH, 0.35, {type: ONESHOT, ease: FlxEase.quadOut}, function(v:Float)
            {
                bgEffect.setStrength(v, v);
            });

            bgEffectTween.onComplete = function(twn2:FlxTween)
            {
                bgEffectTween = null;
            };
        };
    }

    function showArtForIndex(index:Int, animated:Bool)
    {
        if (index < 0 || index >= songs.length) return;
        songArtDisplay.showArt(songs[index].songName, songs[index].folder, animated);
    }

    function showCharacterForIndex(index:Int, animated:Bool)
    {
        if (index < 0 || index >= songs.length) return;

        // 角色图优先：配了 characterArt 就显示它，否则用专辑封面顶上同一个位置。
        // 这个判断放在宿主而不是组件里 —— 两个组件互不知道对方，编排留给宿主。
        // 设置里关掉封面展示就一律不显示（星星评级仍按 getShowRect 的槽位常数对齐）。
        var hasChar:Bool = characterArtDisplay.showCharacter(songs[index].songName, songs[index].folder, animated);
        if (hasChar || !ClientPrefs.data.freeplayAlbumArt)
            albumArtDisplay.hide();
        else
            albumArtDisplay.showAlbum(getAlbumIdForCurrentDiff(index), songs[index].folder, animated);

        // 封面尺寸可能随歌变（少数封面不是正方形），评级跟着重新锚一次
        updateStarsAnchor();
    }

    /**
     * 取当前难度对应的专辑 id。当前难度没写 album 就回退到默认难度那一档。
     * 难度信息是异步解析的，没到之前返回 null（封面先不显示，到了会再调一次）。
     */
    function getAlbumIdForCurrentDiff(index:Int):String
    {
        if (index < 0 || index >= songs.length) return null;

        // difficultyInfo 的 key 是原始难度名，不是译文 —— 所以传 false。
        var info:ParsedSongInfo = songs[index].difficultyInfo.get(Difficulty.getString(curDifficulty, false));
        if (info != null && info.album != null) return info.album;

        var baseInfo:ParsedSongInfo = songs[index].difficultyInfo.get(Difficulty.getDefault());
        return baseInfo == null ? null : baseInfo.album;
    }

    /**
     * 把星星火焰评级锚到当前专辑封面上：星星行左右居中、底边压在封面上沿。
     *
     * 锚的是封面"落定"后的可见矩形（AlbumArtDisplay.getShowRect），不是 x/y ——
     * 封面有 0.3s 滑入 tween，读实时坐标会让评级跟着飞出屏幕。
     * 角色立绘顶替封面时封面只是隐藏、矩形没变，评级照样待在同一个槽位上。
     */
    function updateStarsAnchor():Void
    {
        if (difficultyStars == null || albumArtDisplay == null) return;

        var rect:FlxRect = albumArtDisplay.getShowRect();
        if (rect == null) return;

        difficultyStars.alignToAlbum(rect);
        // FlxRect.get 是对象池，用完必须还，否则每次切歌漏一个
        rect.put();
    }

    /**
     * 官方星星难度显示。只给原版周 + VanillaSongs 拓展包：folder 为空且非自定义谱面
     * （自定义谱面的 folder 也是空，靠 customChart 区分）；第三方模组曲一概不显示。
     * 星数取当前难度 metadata 的官方 ratings（starRating，随谱面解析异步到达），
     * 没解析到 / 键缺失 / 0 星都不显示。
     */
    function updateDifficultyStars():Void
    {
        if (difficultyStars == null) return;

        updateStarsAnchor();

        var starRating:Int = -1;
        if (curSelected >= 0 && curSelected < songs.length)
        {
            var song:NewSongMetaData = songs[curSelected];
            var isVanilla:Bool = (song.folder == null || song.folder.length == 0) && song.customChart == null;
            if (isVanilla)
            {
                // difficultyInfo 的 key 是原始难度名，传 false（和封面/轮盘同一套约定）
                var info:ParsedSongInfo = song.difficultyInfo.get(Difficulty.getString(curDifficulty, false));
                if (info != null) starRating = info.starRating;
            }
        }

        if (starRating > 0)
        {
            // 同值不重设 —— setter 会重播帧段动画，异步多次刷新不能让星星反复重转
            if (difficultyStars.difficulty != starRating)
                difficultyStars.difficulty = starRating;
            difficultyStars.visible = difficultyStars.atlasOK;
        }
        else
        {
            difficultyStars.visible = false;
        }
    }

    /** 难度列表变了就重建 carousel（块数、名字都跟着变）。 */
    function rebuildDifficultyCarousel():Void
    {
        if (difficultyCarousel == null) return;
        difficultyCarousel.rebuild(Difficulty.list, curDifficulty);
        difficultyCarousel.refreshRatings(carouselRatingProvider);
    }

    /** carousel 每块下面的评级数字。负数 = 这一档还没解析出来。 */
    function carouselRatingProvider(index:Int):Float
    {
        if (curSelected < 0 || curSelected >= songs.length) return -1;

        // 和 updateCardDifficultyInfo 一样按原始难度名查 —— difficultyInfo 的 key 不是译文。
        var info:ParsedSongInfo = songs[curSelected].difficultyInfo.get(Difficulty.getString(index, false));
        if (info == null) return -1;
        return getModeDifficultyRating(info);
    }

    inline private function _updateSongLastDifficulty()
    {
        if (curSelected >= 0 && curSelected < songs.length)
        {
            songs[curSelected].lastDifficulty = Difficulty.getString(curDifficulty, false);
        }
    }

    private function setCustomDifficultyList(song:NewSongMetaData):Void
    {
        if (song != null && song.customChart != null && song.customChart.difficulties.length > 0)
            Difficulty.copyFrom(song.customChart.difficulties);
        else
            Difficulty.resetList();
    }

    /**
     * 把「当前选中歌」的资源根 / 变体 / 难度表写回全局（Paths / Difficulty / Mods）。
     *
     * 所有 Highscore 键与谱面文件名都靠 Difficulty.getFilePath() 拼，而它取的是全局
     * Paths.currentContentVariant。切来源（onModFolderChanged）不会走 changeSelection，
     * 所以必须在这里补一次，否则：
     *   - PicoMix 的卡拿 null 变体拼键 → 读到 base 同名歌的成绩；
     *   - Erect 这类「难度名内嵌变体」的包被重置成 Easy/Normal/Hard → 徽章与 BPM 全错。
     */
    private function applySelectionContext(song:NewSongMetaData):Void
    {
        if (song == null) return;

        if (isContentMode())
        {
            Mods.currentModDirectory = ClientPrefs.data.customChartModFolder;
            var root:String = song.contentRoot;
            if ((root == null || root.length == 0) && song.customChart != null)
                root = song.customChart.contentRoot;
            Paths.setContentRoot(root, song.variant);
            setCustomDifficultyList(song);
            return;
        }

        Mods.currentModDirectory = song.folder;
        Paths.setContentRoot(song.contentRoot, song.variant);
        PlayState.storyWeek = song.week;

        var weekData:WeekData = null;
        if (song.week >= 0 && song.week < WeekData.weeksList.length)
            weekData = WeekData.weeksLoaded.get(WeekData.weeksList[song.week]);

        if (weekData != null)
        {
            WeekData.setDirectoryFromWeek(weekData);
            if (weekData.difficulties != null && weekData.difficulties.length > 0)
            {
                var customDiffs:Array<String> = weekData.difficulties.split(',');
                for (i in 0...customDiffs.length)
                    customDiffs[i] = customDiffs[i].trim();
                Difficulty.copyFrom(customDiffs);
            }
            else
                Difficulty.loadFromWeek(weekData);
        }
        else
            Difficulty.loadFromWeek();
    }

    function getModFolderDisplayText(?song:NewSongMetaData):String
    {
        if (song != null && song.customChart != null && song.customChart.isValid())
        {
            var category:String = Paths.currentChartCategory;
            if (category == null || category.length == 0 || category == 'custom')
                category = song.customChart.sourceFolder;
            if (category == null || category.length == 0)
                category = 'custom';
            if (category.startsWith('VanillaSongs/'))
                return 'Vanilla: ' + category.substring('VanillaSongs/'.length);
            return 'Chart Folder: ' + category;
        }

        if (sourceFilter == 'vanilla')
        {
            if (sourceSubFilter == null || sourceSubFilter == SOURCE_VANILLA_BASE)
                return 'Vanilla';
            var slash:Int = sourceSubFilter.lastIndexOf('/');
            return 'Vanilla: ' + (slash >= 0 ? sourceSubFilter.substring(slash + 1) : sourceSubFilter);
        }
        if (sourceFilter == 'mods')
        {
            if (sourceSubFilter == null || sourceSubFilter.length == 0)
                return 'Mods';
            return 'Mod: ' + sourceSubFilter;
        }

        var folder:String = song != null ? song.folder : Mods.currentModDirectory;
        if (folder == null || folder.length == 0)
            folder = 'ALL';
        return 'Mod: ' + folder;
    }

    function openModFolderSelector()
    {
        var modFolder = new ModFolderSubstate(this);
        inModFolderSelector = true;
        openSubState(modFolder);
    }

    /**
     * 首启引导被 ESC 关掉、而不是真的选了一栏：给个兜底分类并落盘，
     * 别让玩家每次进 Freeplay 都被这个选择器拦一次。
     */
    public function onSourcePickerDismissed():Void
    {
        if (ClientPrefs.data.freeplaySourceChosen) return;

        var hasMods:Bool = false;
        for (song in allSongs)
            if (song.folder != null && song.folder.length > 0)
            {
                hasMods = true;
                break;
            }
        applySourceFilter(hasMods ? 'mods' : 'vanilla', null);
    }

    /**
     * 把"要压在卡片下面"的后景元素挂进 state（音频频谱用）。
     * 插在 cardUnderLayer 之前 —— 卡片一律插在 cardLayer 之前，所以无论谁先建，
     * 频谱都恒在卡片之下。
     */
    public function attachBelowCards(spr:FlxBasic):Void
    {
        if (spr == null || members == null) return;
        if (members.indexOf(spr) >= 0) return;
        var idx:Int = (cardUnderLayer != null) ? members.indexOf(cardUnderLayer) : -1;
        if (idx >= 0) insert(idx, spr);
        else add(spr);
    }

    /**
     * ModFolder 面板的「模组菜单」快捷入口。
     * 选中歌与搜索词先做快照（和进 PlayState 同一套），ModsMenu 的 BACK
     * 用 new FreeplayState() 回来时，restoreReturnSelection() 会按全量列表还原选中项。
     */
    public function openModsMenu():Void
    {
        #if !MODS_ALLOWED
        return;
        #else
        if (leavingForModsMenu) return;
        leavingForModsMenu = true;
        inModFolderSelector = false;

        releasePreviewAudio();

        pendingReturnSongKey = (curSelected >= 0 && curSelected < songs.length) ? songKeyOf(songs[curSelected]) : null;
        pendingReturnFilter = (searchBar != null) ? searchBar.getText() : filterRawQuery;

        MusicBeatState.switchState(new ModsMenuState(null, true));
        #end
    }

    /**
     * 供 ModFolderSubstate 显示「该模组下有多少首歌」。folder 为空表示全部。
     */
    public function getSongCountForFolder(?folder:String = null):Int
    {
        if (folder == null || folder.length == 0)
            return (allSongs != null) ? allSongs.length : ((songs != null) ? songs.length : 0);

        if (songsByFolder != null && songsByFolder.exists(folder))
        {
            var list:Array<NewSongMetaData> = songsByFolder.get(folder);
            return (list != null) ? list.length : 0;
        }
        return 0;
    }

    public function onModFolderChanged()
    {
        // 换来源就退出过滤视图，否则下面重设的 songs 会被旧基准整片盖回去。
        resetSearchFilter();
        // 队列项持有旧歌曲元数据；筛选变化后必须丢弃，不能让旧任务继续占内存。
        clearPreloadQueue();
        // 换分类后进度条的前提（总数）也作废，连同提示一起清掉
        resetConvertProgress();
        // 换了来源，上一个来源的原因（比如「没有任何周」）不再适用
        emptyReason = '';
        if (isContentMode())
        {
            songs = [];
            Paths.currentChartDirectory = null;
            #if sys
            loadCustomChartSongs();
            #end
        }
        else if (sourceFilter != 'all')
        {
            // 来源筛选（ModFolder 一级 / 二级选的）：从 allSongs 里按来源过一遍。
            // allSongs 只含原版与模组的歌 —— CustomCharts 走上面的 content 分支。
            Paths.currentChartDirectory = null;
            songs = [];
            for (song in allSongs)
                if (matchesSourceFilter(song)) songs.push(song);
        }
        else if (ClientPrefs.data.freeplayModFolder)
        {
            Paths.currentChartDirectory = null;
            var folder:String = Mods.currentModDirectory;
            if (folder == null || folder.length == 0)
            {
                songs = allSongs.copy();
            }
            else
            {
                if (songsByFolder.exists(folder))
                    songs = songsByFolder.get(folder).copy();
                else
                    songs = [];
            }
        }
        else
        {
            // 没开模组文件夹筛选时也要回到全部歌曲，否则从 Content 切回来会残留谱面列表
            Paths.currentChartDirectory = null;
            songs = allSongs.copy();
        }

        // 只销毁已物化的卡片，歌曲元数据数组不受影响。
        for (i in 0...cards.length)
            releaseCard(i);
        cards = [];
        mouseOverCard = -1;
        cardPressedIndex = -1;
        visibleCardMin = 0;
        visibleCardMax = -1;

        // 选择器还开着（inModFolderSelector = true）时上面的 updateCardsPosition 是空转，
        // 卡片只能等关掉之后再建 —— 这里挂个待办，保证一定会重建一遍。
        cardsNeedRefresh = true;

        // 记下这次浏览的模组文件夹，下次启动直接回到这里
        if (!isContentMode())
        {
            ClientPrefs.data.freeplayLastModFolder = (Mods.currentModDirectory == null) ? '' : Mods.currentModDirectory;
            ClientPrefs.saveFreeplayViewState();
        }

        curSelected = 0;
        var selectedSong:NewSongMetaData = songs.length > 0 ? songs[curSelected] : null;
        setModFolderText(getModFolderDisplayText(selectedSong));

        if (songs.length == 0)
        {
            resetCardScroller();
            // 切到的这一项一首歌都没有：顶栏留着，中间给出原因，别让界面看起来像卡死
            updateEmptyState();
            return;
        }

        initializeCardSlots();

        // 重置滚动控制器
        resetCardScroller();

        if (curSelected >= 0 && curSelected < songs.length)
        {
            menuBg.color = songs[curSelected].color;
            intendedColor = menuBg.color;
        }

        updateCornerGlow();
        updateCardsPosition();
        // 来源已经换了：先把新选中歌的资源根 / 变体 / 难度表写回全局，再算卡片与难度轮盘。
        // 这一步以前只在 initializeSelection / changeSelection 里做 —— 切文件夹后没人写，
        // 卡片徽章就会用 null（或上一个包）的变体去拼 Highscore 键，读到 base 同名歌的成绩。
        applySelectionContext(songs[curSelected]);
        changeDiff();
        updateCardsRating();
        updateSongInfoTexts();
        showArtForIndex(curSelected, false);
        showCharacterForIndex(curSelected, false);
        rebuildDifficultyCarousel();
        updateEmptyState();
        if (toolBar != null)
            toolBar.refreshChartModeButtons();
    }

    /**
     * 来源切换后的完整卡片重建：清空已物化的卡片，按新列表重新摆位并把
     * BPM / 时长 / 键数 / 评级徽章补上。由 update() 在卡片待刷新且选择器已关闭时调用。
     */
    private function refreshCardsAfterSourceChange():Void
    {
        cardsNeedRefresh = false;

        for (i in 0...cards.length)
            releaseCard(i);
        cards = [];
        mouseOverCard = -1;
        cardPressedIndex = -1;
        visibleCardMin = 0;
        visibleCardMax = -1;

        if (songs.length == 0)
        {
            visibleCardMin = 0;
            visibleCardMax = -1;
            updateEmptyState();
            return;
        }

        initializeCardSlots();

        if (cardScrollPos > (songs.length - 1) * CARD_SPACING)
            cardScrollPos = Math.max(0, (songs.length - 1) * CARD_SPACING);

        updateCardsPosition();
        updateCardDifficultyInfo();
        updateCardsRating();
        updateEmptyState();
    }

    /** 卡片列表的滚动控制器。create 与来源切换后重建走同一份参数。 */
    private function createCardScroller():backend.MouseMove
    {
        var scroller:backend.MouseMove = new backend.MouseMove(this, 'cardScrollPos',
            [0, Math.max(0, (songs.length - 1) * CARD_SPACING)], [[0, FlxG.width], [0, FlxG.height]],
            function() { computeVisibleCardRange(); updateCardsPosition(); });
        scroller.useLerp = true;
        scroller.lerpSmooth = 12;
        scroller.dragSensitivity = 1.6;
        scroller.deceleration = 0.94;
        scroller.mouseWheelSensitivity = -200.0;
        return scroller;
    }

    function resetCardScroller():Void
    {
        if (cardScroller != null)
        {
            remove(cardScroller);
            cardScroller.destroy();
            cardScroller = null;
        }
        
        cardScrollPos = 0;
        lerpSelected = 0;
        
        if (songs.length > 0)
        {
            cardScroller = createCardScroller();
            add(cardScroller);
            cardScroller.tweenData = 0;
        }
    }

    override function destroy():Void
    {
        if (freeplayCacheDirty)
            saveFreeplaySongCache();

        // 焦点还挂在搜索框上就交还回去，否则下一个界面收不到键盘输入
        if (searchBar != null && PsychUIInputText.focusOn == searchBar.input)
            PsychUIInputText.focusOn = null;

        releasePreviewAudio();
        clearPreloadQueue();
        // 提示条挂在 FlxG.game 上，不随 state 自动消失，离开界面时主动收掉
        resetConvertProgress();
        #if (debug || SONGINFO_PROFILE)
        // 转化耗时汇总：读文件 / 解析+转换 / 统计 / 评级 四段占比，用来决定下一步优化重心
        SongInfoParser.dumpProfile();
        SongInfoParser.resetProfile();
        #end
        if (cardScroller != null)
        {
            remove(cardScroller);
            cardScroller.destroy();
            cardScroller = null;
        }
        if (bgEffectTween != null)
        {
            bgEffectTween.cancel();
            bgEffectTween = null;
        }
        if (bgFadeTween != null)
        {
            bgFadeTween.cancel();
            bgFadeTween = null;
        }
        // 快照层是 state 成员，super.destroy() 会统一销毁，这里只断引用别留悬垂
        menuBgPrev = null;
        pendingBgGraphic = null;
        menuBgGraphicCache.clear();
        cards = [];
        if (modFolderBg != null) FlxTween.cancelTweensOf(modFolderBg);
        if (modFolderOutline != null) FlxTween.cancelTweensOf(modFolderOutline);
        if (modFolderText != null) FlxTween.cancelTweensOf(modFolderText);

        super.destroy();

        // 返回普通菜单时没有下一状态替我们做资源边界清理；进入 PlayState 则交给其加载阶段保护预加载资源。
        if (!stopMusicPlay)
        {
            Paths.clearStoredMemory();
            Paths.clearUnusedMemory();
        }

        FlxG.autoPause = ClientPrefs.data.autoPause;
        if (!FlxG.sound.music.playing && !stopMusicPlay)
            FlxG.sound.playMusic(Paths.music('freakyMenu'));

        AlbumConfig.reset();
    }
}   
