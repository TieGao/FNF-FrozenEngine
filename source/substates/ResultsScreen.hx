package substates;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.util.FlxColor;
import flixel.sound.FlxSound;
import flixel.util.FlxSpriteUtil;
import options.objects.OptionInput;
#if sys
import sys.FileSystem;
#end

import backend.Replay as FrameReplay;
import backend.HitGraph;
import backend.MetroEase;
import backend.OFLSprite;

enum ResultsMode {
    NORMAL;         // 正常游戏结算
    REPLAY_END;     // 游戏后回放结束
}

/**
 * 结算界面。
 *
 * 交互约定（2026-12 改）：
 * - 点**文字标签**或**周目图表的切换箭头** = 执行对应功能（回放 / 重玩 / 继续 / 切曲）；
 * - 点**空白处** = 退出结算（保留老手感）；
 * - 底部右侧有一行提示写清这条约定，别让玩家靠猜。
 *   之前是「点任意处直接关掉」，导致回放 / 重玩根本点不到。
 *
 * 字体走 `backend.GameFont.resolve("vcr.ttf")`：默认钉死游戏自带的 vcr.ttf，
 * 不跟语言字体替换表走 —— 这份界面是 VCR 风格的等宽排版，换成 CJK 字体既不是这个调性，
 * 字宽也会把对齐全部挤歪。只有玩家打开「游戏内字体跟随语言」时才跟随语言，那时译文才可用
 * （见 `tr()`：字体没有 CJK 字形时硬上译文只会变方块）。
 *
 * 鼠标命中统一走 `options.objects.OptionInput`：界面画在 `camResults`（scroll 0 / zoom 1）上，
 * 而 `FlxG.mouse.overlaps(obj)` 不传相机时指针侧按 `FlxG.camera`（PlayState 的 camGame，有
 * scroll / zoom）换算 → 命中区整块偏移。bind 之后两边统一到 camResults。
 */
class ResultsScreen extends MusicBeatSubstate
{
    // 配色：静止白 / 回放标签青；指针压在可点区域上时统一变金（与周目箭头悬停色一致）
    static var COL_IDLE:FlxColor = FlxColor.WHITE;
    static var COL_REPLAY:FlxColor = 0xFF66FFFF;
    static var COL_HOVER:FlxColor = 0xFFF9CF51;

    /**
     * 入场到这个时刻才接受操作：歌尾那一下连点 / 连续 Enter 不该把结算页直接点掉。
     * 取 1.4 > 最后一个标签落位完成时刻（延迟 0.9 + 时长 0.4 = 1.3）：
     * 等标签站定之后才收输入，点哪块命中区就是画面上那块，不会点到半空中的标签。
     */
    inline static var INPUT_READY_DELAY:Float = 1.4;

    public var background:FlxSprite;
    public var text:FlxText;
    public var comboText:FlxText;
    public var contText:FlxText;
    public var settingsText:FlxText;
    public var replayText:FlxText;
    public var replayLibText:FlxText;
    public var hintText:FlxText;

    public var anotherBackground:FlxSprite;
    public var graph:HitGraph;
    public var graphSprite:OFLSprite;

    public var camResults:FlxCamera;
    
    public var pauseMusic:FlxSound;

    var animationsStarted:Bool = false;
    public var replayToLoad:String = null;
    
    // 模式标识
    var mode:ResultsMode;
    var loadedFrameReplay:FrameReplay = null;
    
    // 存储游戏统计数据
    var gameStats:Dynamic = null;

    // 周目结算：逐曲打击图表切换（数据源 = PlayState.campaignCharts）
    var chartSources:Array<{song:String, judgments:Array<Dynamic>}> = null;
    var curChart:Int = 0;
    var chartTitle:FlxText;
    var chartArrowL:FlxSprite;
    var chartArrowR:FlxSprite;
    // 箭头的点击热区（箭头本体只有 14×14 还带旋转，AABB 不会跟着转，直接判命中窄到点不中）
    var chartHitL:FlxSprite;
    var chartHitR:FlxSprite;

    var actionsReady:Bool = false;
    var readyTime:Float = 0;
    // 已接受一次操作（正在退出 / 重开 / 进回放），后续输入全部忽略 —— 防止双击触发两条路径
    var actionsBusy:Bool = false;

    // 构造函数 - 支持两种模式
    public function new(?mode:ResultsMode, ?replayFile:String = null)
    {
        this.mode = mode != null ? mode : NORMAL;
        this.replayToLoad = replayFile;
        
        super();
        
        camResults = new FlxCamera();
        camResults.bgColor = 0x00000000;
        FlxG.cameras.add(camResults, false);
        cameras = [camResults];
        
        background = new FlxSprite(0, 0).makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
        background.scrollFactor.set();
        background.alpha = 0;
        background.cameras = [camResults];
        add(background);

        text = new FlxText(0, -100, FlxG.width, "");
        text.setFormat(GameFont.resolve("vcr.ttf"), 34, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
        text.borderSize = 4;
        text.scrollFactor.set();
        text.cameras = [camResults];
        text.antialiasing = ClientPrefs.data.antialiasing;
        text.alpha = 0;
        add(text);

        // 根据模式设置标题
        switch(mode) {
            case NORMAL:
                if (PlayState.isStoryMode)
                    text.text = tr('results_title_week', "Week Cleared!");
                else
                    text.text = tr('results_title_song', "Song Cleared!");
                collectGameStats();
                
            case REPLAY_END:
                text.text = tr('results_title_replay', "REPLAY FINISHED");
                text.color = FlxColor.YELLOW;
                collectGameStats();
        }
        
        // 创建通用UI元素
        createCommonUI();
        
        trace('ResultsScreen created. Mode: $mode');
    }

    // 为了兼容旧代码，保留原有的构造函数
    public static function forGameResults():ResultsScreen {
        return new ResultsScreen(NORMAL);
    }

    public static function forReplayEnd():ResultsScreen {
        return new ResultsScreen(REPLAY_END);
    }

    /**
     * 译文可用才取译文。
     * 字体不跟随语言时用的 vcr.ttf 没有 CJK 字形，硬上译文只会显示成方块
     * → 判断口径跟字体走（`GameFont.followsLanguage()`），与 SongInfoText 的难度名处理一致。
     */
    function tr(key:String, fallback:String):String
    {
        return GameFont.followsLanguage() ? Language.getPhrase(key, fallback) : fallback;
    }

    /** 可点标签文案：`继续  [ENTER]` —— 方括号里是等价键位，键盘玩家不用去翻设置。 */
    function actionLabel(key:String, fallback:String, keyName:String):String
    {
        return tr(key, fallback) + '  [$keyName]';
    }
    
    function collectGameStats():Void
    {
        // 回放结束模式下不收集数据（数据已存在）
        if (mode == REPLAY_END && PlayState.frameRep != null) return;
        
        var playState = PlayState.instance;
        if (playState == null) return;
        
        var ratingsData = playState.ratingsData;
        var marvelous:Int = 0;
        var sicks:Int = 0;
        var goods:Int = 0;
        var bads:Int = 0;
        var shits:Int = 0;
        
        if (ratingsData != null && ratingsData.length >= 4) {
            marvelous = ratingsData[0].hits;
            sicks = ratingsData[1].hits;
            goods = ratingsData[2].hits;
            bads = ratingsData[3].hits;
            shits = ratingsData[4].hits;
        }
        
        var misses = playState.songMisses;
        var highestCombo = playState.highestCombo;
        var totalNotesHit = marvelous + sicks + goods + bads + shits;
        var totalNotes = totalNotesHit + misses;
        var accuracy:Float = PlayState.instance.ratingPercent * 100;
        var songScore = playState.songScore;
        var songName = PlayState.SONG.song;
        // 难度名跟字体走：vcr.ttf 没有 CJK 字形，字体不跟语言时拿英文原名
        var difficulty = Difficulty.getString(null, GameFont.followsLanguage());
        var isFullCombo = (misses == 0);
        var isPerfectClear = (misses == 0 && shits == 0 && bads == 0);
        
        // 保存游戏统计数据
        gameStats = {
            songName: songName,
            score: songScore,
            accuracy: accuracy,
            marvelous: marvelous,
            sicks: sicks,
            goods: goods,
            bads: bads,
            shits: shits,
            misses: misses,
            highestCombo: highestCombo,
            totalNotes: totalNotes,
            totalNotesHit: totalNotesHit,
            ratingName: playState.ratingName,
            ratingFC: playState.ratingFC,
            playbackRate: playState.playbackRate,
            difficultyName: difficulty,
            isFullCombo: isFullCombo,
            isPerfectClear: isPerfectClear
        };
        
        // 全局统计由 PlayState 在每首歌结束时记录；周目中途不弹结算页也不会漏
        applyCampaignStats();
    }

    /**
     * 周目结算时用整个周目的累计值覆盖单曲统计
     */
    function applyCampaignStats():Void
    {
        if (!PlayState.isStoryMode || gameStats == null) return;

        gameStats.marvelous = PlayState.campaignMarvelous;
        gameStats.sicks = PlayState.campaignSicks;
        gameStats.goods = PlayState.campaignGoods;
        gameStats.bads = PlayState.campaignBads;
        gameStats.shits = PlayState.campaignShits;
        gameStats.misses = PlayState.campaignMisses;
        gameStats.score = PlayState.campaignScore;
        gameStats.totalNotesHit = gameStats.marvelous + gameStats.sicks + gameStats.goods + gameStats.bads + gameStats.shits;
        gameStats.totalNotes = gameStats.totalNotesHit + gameStats.misses;
        gameStats.accuracy = gameStats.totalNotes > 0 ? (gameStats.totalNotesHit / gameStats.totalNotes) * 100 : 0;
        gameStats.isFullCombo = (gameStats.misses == 0);
        gameStats.isPerfectClear = (gameStats.misses == 0 && gameStats.shits == 0 && gameStats.bads == 0);
        gameStats.difficultyName = Difficulty.getString(null, GameFont.followsLanguage());
    }

    function createCommonUI():Void
    {
        anotherBackground = new FlxSprite(FlxG.width - 500, 45).makeGraphic(450, 240, FlxColor.BLACK);
        anotherBackground.scrollFactor.set();
        anotherBackground.alpha = 0;
        anotherBackground.cameras = [camResults];
        add(anotherBackground);

        graph = new HitGraph(FlxG.width - 500, 45, 450, 240);
        graph.alpha = 0;
        graphSprite = new OFLSprite(FlxG.width - 500, 45, 450, 240, graph);
        graphSprite.scrollFactor.set();
        graphSprite.alpha = 0;
        add(graphSprite);

        // 周目结算：图表上方的当前歌名 + 左右切换箭头。
        // 单曲结算（非 story）不显示 —— 见 updateChartUIVisibility()。
        chartTitle = new FlxText(FlxG.width - 500, 16, 450, "", 18);
        chartTitle.setFormat(GameFont.resolve("vcr.ttf"), 18, FlxColor.GRAY, CENTER, OUTLINE, FlxColor.BLACK);
        chartTitle.borderSize = 2;
        chartTitle.scrollFactor.set();
        chartTitle.cameras = [camResults];
        chartTitle.antialiasing = ClientPrefs.data.antialiasing;
        chartTitle.alpha = 0;
        chartTitle.visible = false;
        add(chartTitle);

        // vcr 无箭头字形，三角用画的（drawTriangle 朝上画，按需旋转）
        chartArrowL = new FlxSprite(FlxG.width - 524, 158).makeGraphic(14, 14, FlxColor.TRANSPARENT);
        FlxSpriteUtil.drawTriangle(chartArrowL, 0, 0, 14, FlxColor.WHITE);
        chartArrowL.angle = -90;
        chartArrowL.scrollFactor.set();
        chartArrowL.cameras = [camResults];
        chartArrowL.alpha = 0;
        chartArrowL.visible = false;
        add(chartArrowL);

        chartArrowR = new FlxSprite(FlxG.width - 40, 158).makeGraphic(14, 14, FlxColor.TRANSPARENT);
        FlxSpriteUtil.drawTriangle(chartArrowR, 0, 0, 14, FlxColor.WHITE);
        chartArrowR.angle = 90;
        chartArrowR.scrollFactor.set();
        chartArrowR.cameras = [camResults];
        chartArrowR.alpha = 0;
        chartArrowR.visible = false;
        add(chartArrowR);

        // 44×44 的透明热区（以箭头中心为中心），命中判定只认热区
        chartHitL = makeHitArea(chartArrowL.x + 7, chartArrowL.y + 7, 44);
        chartHitR = makeHitArea(chartArrowR.x + 7, chartArrowR.y + 7, 44);
        
        // 创建通用的comboText，稍后根据模式填充内容
        comboText = new FlxText(20, FlxG.height + 100, 400, "");
        comboText.setFormat(GameFont.resolve("vcr.ttf"), 28, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        comboText.borderSize = 4;
        comboText.scrollFactor.set();
        comboText.cameras = [camResults];
        comboText.alpha = 0;
        comboText.antialiasing = ClientPrefs.data.antialiasing;
        add(comboText);

        // 底部动作条：三个可点标签（点文字本身 = 执行，等价键位写在文字后面）
        // 都用 autoSize（fieldWidth = 0）：命中区就是文字本身，点文字旁边的空白仍然是「空白处」
        replayLibText = makeActionText('results_view_replay', 'VIEW REPLAY', 'F1', COL_REPLAY, false);
        replayLibText.y = FlxG.height - 100;
        add(replayLibText);

        replayText = makeActionText('results_restart', 'RESTART SONG', 'F2', COL_IDLE, false);
        replayText.y = FlxG.height - 60;
        add(replayText);

        contText = makeActionText('results_continue', 'CONTINUE', 'ENTER', COL_IDLE, true);
        contText.y = FlxG.height - 60;
        add(contText);

        // 提示：右侧图表面板下方那块空白（无别的元素占用），逐条点名「点哪个字干什么」「点哪里退出」
        hintText = new FlxText(FlxG.width - 500, 300, 450, "");
        hintText.setFormat(GameFont.resolve("vcr.ttf"), 15, 0xFFC8C8C8, LEFT, OUTLINE, FlxColor.BLACK);
        hintText.borderSize = 2;
        hintText.scrollFactor.set();
        hintText.cameras = [camResults];
        hintText.alpha = 0;
        hintText.antialiasing = ClientPrefs.data.antialiasing;
        add(hintText);
        updateHintText();

        settingsText = new FlxText(0, FlxG.height + 50, FlxG.width, "");
        settingsText.setFormat(GameFont.resolve("vcr.ttf"), 16, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
        settingsText.borderSize = 2;
        settingsText.scrollFactor.set();
        settingsText.cameras = [camResults];
        settingsText.alpha = 0;
        settingsText.antialiasing = ClientPrefs.data.antialiasing;
        add(settingsText);
    }

    /**
     * 造一个可点标签。
     *
     * fieldWidth 传 0 = autoSize：FlxText 的 width 会等于文字实际宽度，
     * 于是 `OptionInput.overlaps()` 的 AABB 正好贴住文字 —— 点文字旁边的空白不会被算成点标签。
     * ⚠️ autoSize 下 `alignment` 不起作用（文本框自己就贴着文字），右侧那个的 x 由
     * `actionTargetX()` 按 `width` 现算，所以对齐一律写 LEFT。
     * 入场位置由 startAnimations() 决定（右侧的从屏外右，左侧的从屏外左）。
     */
    function makeActionText(key:String, fallback:String, keyName:String, color:FlxColor, rightAligned:Bool):FlxText
    {
        var t = new FlxText(rightAligned ? FlxG.width + 100 : -400, 0, 0, actionLabel(key, fallback, keyName));
        t.setFormat(GameFont.resolve("vcr.ttf"), 28, color, LEFT, OUTLINE, FlxColor.BLACK);
        t.borderSize = 4;
        t.scrollFactor.set();
        t.cameras = [camResults];
        t.alpha = 0;
        t.antialiasing = ClientPrefs.data.antialiasing;
        return t;
    }

    /** 标签入场落位的 x：左侧贴 20，右侧贴屏右 20（autoSize 的宽度要等文字生成后才准）。 */
    function actionTargetX(t:FlxText, rightAligned:Bool):Float
    {
        if (!rightAligned) return 20;
        return FlxG.width - 20 - t.width;
    }

    /** 透明点击热区：size×size，中心落在 (cx, cy)。 */
    function makeHitArea(cx:Float, cy:Float, size:Int):FlxSprite
    {
        var hit = new FlxSprite(cx - size * 0.5, cy - size * 0.5);
        hit.makeGraphic(size, size, FlxColor.TRANSPARENT);
        hit.scrollFactor.set();
        hit.cameras = [camResults];
        hit.alpha = 0;
        add(hit);
        return hit;
    }

    /**
     * 提示行文案。别只写「点击操作」—— 逐个点名可点的字，再点名退出方式。
     * 周目多曲时补一句左右键切图表（跟着箭头可见性变，见 updateChartUIVisibility）。
     */
    function updateHintText():Void
    {
        if (hintText == null) return;

        var lines:Array<String> = [];

        lines.push(tr('results_hint_click_action', "Click the labels to act:"));
        lines.push('  ' + tr('results_hint_keys', "VIEW REPLAY (F1)  |  RESTART SONG (F2)  |  CONTINUE (ENTER)"));

        if (chartArrowsVisible())
            lines.push('  ' + tr('results_hint_arrows', "Click the < > arrows (or press LEFT / RIGHT) to switch chart"));

        lines.push('');
        lines.push(tr('results_hint_click_blank', "CLICK EMPTY SPACE (or press ESC) to EXIT"));

        hintText.text = lines.join('\n');
    }

    override function create()
    {
        super.create();

        // 命中判定统一到 camResults：界面画在这台相机上，指针侧也要按同一台换算
        OptionInput.bind(this, camResults);
        
        FlxG.mouse.visible = true;
        // 根据模式加载数据
        switch(mode) {
            case NORMAL, REPLAY_END:
                if (mode == REPLAY_END && PlayState.frameRep != null) {
                    loadReplayData();
                } else if (mode == NORMAL && PlayState.isStoryMode && PlayState.campaignCharts.length > 0) {
                    // 周目结算：逐曲图表，左右切换（应用统计仍是整个周目的累计值）
                    chartSources = PlayState.campaignCharts;
                    curChart = 0;
                    applyChart();
                } else if (PlayState.frameRep != null && PlayState.frameRep.replay != null) {
                    loadHitData();
                }
                updateUIForGameResults();
        }
        
        // 初始化音乐 (所有模式)
        initMusic();
        
        // 开始动画
        startAnimations();
    }
    
    function loadReplayData():Void
    {
        trace('Loading replay data for REPLAY_END mode');
        
        loadedFrameReplay = PlayState.frameRep;

        if (loadedFrameReplay != null && loadedFrameReplay.isValid()) {
            loadHitData();
            buildStatsFromFrameReplay();
        }
        else {
            trace('Cannot load replay from PlayState.frameRep');
            showError("Cannot load replay data!");
            return;
        }
        
        trace('Replay data loaded successfully');
    }
    
    function updateUIForGameResults():Void
    {
        if (gameStats == null) {
            // 如果 gameStats 为空，尝试从回放数据构建
            if (loadedFrameReplay != null) {
                buildStatsFromFrameReplay();
            }
            return;
        }
        
        var stats = gameStats;
        var mean = calculateMean();
        var ratioText = calculateRatios(stats.sicks, stats.goods, stats.bads);
        var sfText = (PlayState.frameRep != null && PlayState.frameRep.replay != null) ? 'SF: ${PlayState.frameRep.replay.sf} | ' : '';
        
        // 更新comboText
        comboText.text = 
            'Judgements:\n' +
            'Marvelous - ${stats.marvelous}\n' +
            'Sicks - ${stats.sicks}\n' +
            'Goods - ${stats.goods}\n' +
            'Bads - ${stats.bads}\n' +
            'Shits - ${stats.shits}\n\n' +
            'Combo Breaks: ${stats.misses}\n' +
            'Highest Combo: ${stats.highestCombo}\n' +
            'Total Notes Hit: ${stats.totalNotesHit}\n' +
            'Score: ${stats.score}\n' +
            'Accuracy: ${truncateFloat(stats.accuracy, 2)}%\n\n' +
            '${generateLetterRank(stats.accuracy)}\n' +
            'Rate: ${stats.playbackRate}x';
        
        // 更新底部设置文本
        settingsText.text = 
            '${sfText}${ratioText} | Mean: ${mean}ms | Played on ${stats.songName} ${stats.difficultyName}';
    }

    function buildStatsFromFrameReplay():Void
    {
        if (loadedFrameReplay == null) return;

        // 使用新的 ReplayData 结构
        var rep = loadedFrameReplay.replay;
        var marvelous:Int = 0;
        var sicks:Int = 0;
        var goods:Int = 0;
        var bads:Int = 0;
        var shits:Int = 0;
        
        // 从 frameData 中提取判定信息
        if (rep.frameData != null) {
            for (frame in rep.frameData) {
                if (frame.noteJudgments != null) {
                    for (judgment in frame.noteJudgments) {
                        var rating = judgment.rating.toLowerCase();
                        switch (rating) {
                            case "marvelous": marvelous++;
                            case "sick": sicks++;
                            case "good": goods++;
                            case "bad": bads++;
                            case "shit": shits++;
                            default: // ignore
                        }
                    }
                }
            }
        }

        var misses:Int = rep.finalMisses;
        var totalNotes:Int = marvelous + sicks + goods + bads + shits + misses;
        var totalHits:Int = totalNotes - misses;
        
        gameStats = {
            songName: rep.songName,
            score: rep.finalScore,
            accuracy: rep.finalAccuracy,
            marvelous: marvelous,
            sicks: sicks,
            goods: goods,
            bads: bads,
            shits: shits,
            misses: misses,
            highestCombo: totalHits, // 从FrameReplay无法精确计算连击，使用总命中数
            totalNotes: totalNotes,
            totalNotesHit: totalHits,
            ratingName: rep.finalRating != null ? rep.finalRating : "N/A",
            ratingFC: rep.finalRatingFC != null ? rep.finalRatingFC : "N/A",
            playbackRate: 1.0,
            difficultyName: rep.difficultyName != null ? rep.difficultyName : "Normal",
            isFullCombo: misses == 0,
            isPerfectClear: misses == 0 && shits == 0 && bads == 0
        };

        if (mode == REPLAY_END) {
            text.text = '${tr('results_title_replay', "REPLAY FINISHED")}: ${rep.songName}';
        }
    }

    function initMusic()
    {
        // 停止当前音乐
        if (FlxG.sound.music != null) {
            FlxG.sound.music.stop();
        }
        
        var pauseSong:String = getPauseSong();
        var musicPath = (pauseSong != null) ? Paths.music(pauseSong) : Paths.music('breakfast');
        pauseMusic = FlxG.sound.create(musicPath).setup(0, true);  // volume=0, looped=true
        pauseMusic.play(false, FlxG.random.int(0, Std.int(pauseMusic.length / 2)));
        FlxTween.tween(pauseMusic, {volume: 1}, 0.8);
    }

    function getPauseSong():String
    {
        var luaSongName:String = getLuaPauseMusic();
        if (luaSongName != null && luaSongName.length > 0) {
            var formattedLuaSong = Paths.formatToSongPath(luaSongName);
            if (formattedLuaSong != 'none') {
                return formattedLuaSong;
            }
        }
        
        var formattedPauseMusic:String = Paths.formatToSongPath(ClientPrefs.data.pauseMusic);
        
        if(formattedPauseMusic == 'none') 
            return null;

        return formattedPauseMusic;
    }

    function getLuaPauseMusic():String
    {
        if (Type.resolveClass("substates.PauseSubState") != null) {
            try {
                var pauseClass = Type.resolveClass("substates.PauseSubState");
                if (Reflect.hasField(pauseClass, "songName")) {
                    var luaMusic:String = Reflect.field(pauseClass, "songName");
                    if (luaMusic != null && luaMusic.length > 0 && luaMusic != 'none') {
                        return luaMusic;
                    }
                }
            } catch (e:Dynamic) {}
        }
        
        if (Type.resolveClass("PauseSubState") != null) {
            try {
                var pauseClass = Type.resolveClass("PauseSubState");
                if (Reflect.hasField(pauseClass, "songName")) {
                    var luaMusic:String = Reflect.field(pauseClass, "songName");
                    if (luaMusic != null && luaMusic.length > 0 && luaMusic != 'none') {
                        return luaMusic;
                    }
                }
            } catch (e:Dynamic) {}
        }
        
        return null;
    }

    function loadHitData()
    {
        if (PlayState.frameRep != null && PlayState.frameRep.replay != null) {
            var rep = PlayState.frameRep.replay;
            var playbackRate = PlayState.instance != null ? PlayState.instance.playbackRate : 1.0;
            
            if (rep.frameData != null) {
                for (frame in rep.frameData) {
                    if (frame.noteJudgments != null) {
                        for (judgment in frame.noteJudgments) {
                            // 使用判定数据中的偏移和判定
                            var diff = judgment.hitDiff;
                            var time = judgment.strumTime;
                            var judge = judgment.rating;
                            
                            graph.addToHistory(diff / playbackRate, judge, time / playbackRate);
                        }
                    }
                }
            }
        }
        
        graph.update();
        if (graphSprite != null) {
            graphSprite.updateDisplay();
        }
    }

    function startAnimations()
    {
        if (animationsStarted) return;
        animationsStarted = true;
        
        new flixel.util.FlxTimer().start(0.05, function(tmr:flixel.util.FlxTimer) {
            
            FlxTween.tween(background, {alpha: 0.7}, 0.4, {ease: FlxEase.quartInOut});
            
            FlxTween.tween(anotherBackground, {alpha: 0.6}, 0.4, {ease: FlxEase.quartInOut});
            
            FlxTween.tween(text, {alpha: 1, y: 20}, 0.4, {
                ease: FlxEase.quartInOut,
                startDelay: 0.3
            });

            FlxTween.tween(comboText, {alpha: 1, y: 80}, 0.4, {
                ease: FlxEase.quartInOut,
                startDelay: 0.5
            });

            // 标签滑到自己的位置：左侧两个从屏外左，右侧 CONTINUE 从屏外右
            // （落位 x 取决于文字实际宽度，所以按 width 现算）
            FlxTween.tween(contText, {alpha: 1, x: actionTargetX(contText, true)}, 0.4, {
                ease: FlxEase.quartInOut,
                startDelay: 0.7
            });

            FlxTween.tween(replayLibText, {alpha: 1, x: actionTargetX(replayLibText, false)}, 0.4, {
                ease: FlxEase.quartInOut,
                startDelay: 0.7
            });

            FlxTween.tween(replayText, {alpha: 1, x: actionTargetX(replayText, false)}, 0.4, {
                ease: FlxEase.quartInOut,
                startDelay: 0.9
            });

            FlxTween.tween(hintText, {alpha: 1}, 0.4, {
                ease: FlxEase.quartInOut,
                startDelay: 1.0
            });

            FlxTween.tween(settingsText, {alpha: 1, y: FlxG.height - 30}, 0.4, {
                ease: FlxEase.quartInOut,
                startDelay: 1.1
            });

            FlxTween.tween(graph, {alpha: 1}, 0.4, {
                ease: FlxEase.quartInOut,
                startDelay: 0.5
            });

            FlxTween.tween(graphSprite, {alpha: 1}, 0.4, {
                ease: FlxEase.quartInOut,
                startDelay: 0.5
            });

            // 周目图表的标题与切换箭头跟图表一起淡入（visible 在 create 的 applyChart 里已定）
            if (chartTitle != null && chartTitle.visible)
                FlxTween.tween(chartTitle, {alpha: 1}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.5});
            if (chartArrowL != null && chartArrowL.visible)
                FlxTween.tween(chartArrowL, {alpha: 1}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.5});
            if (chartArrowR != null && chartArrowR.visible)
                FlxTween.tween(chartArrowR, {alpha: 1}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.5});
        });
    }

    override function update(elapsed:Float)
    {
        if (!animationsStarted) {
            startAnimations();
        }

        // 入场结束前不收操作：歌尾那一下连点 / 连续 Enter 不该把结算页直接点掉
        if (!actionsReady) {
            readyTime += elapsed;
            if (readyTime >= INPUT_READY_DELAY) actionsReady = true;
        }

        // 更新音乐音量
        if (pauseMusic != null && pauseMusic.volume < 0.5) {
            pauseMusic.volume += 0.01 * elapsed;
        }
        
        // 悬停高亮（与点击判定共用同一套命中区域：看到哪块高亮，就是哪块会响应）
        updateHover();

        // 根据模式处理输入
        switch(mode) {
            case NORMAL, REPLAY_END:
                handleResultsInput();
        }

        super.update(elapsed);
    }

    /**
     * 结算界面的输入分发。一次点击只做一件事，优先级：
     *   周目图表箭头 → VIEW REPLAY → RESTART SONG → CONTINUE → 空白处（退出）
     * 点标签不会再被「点任意处退出」抢先吃掉 —— 之前点不到回放 / 重玩就是这个原因。
     */
    function handleResultsInput():Void
    {
        if (actionsBusy) return;

        // 周目图表的左右切换：键盘不受入场锁限制（按早了最多多切一次）
        if (chartArrowsVisible()) {
            if (controls.UI_LEFT_P) { switchChart(-1); return; }
            if (controls.UI_RIGHT_P) { switchChart(1); return; }
        }

        if (!actionsReady) return;

        if (FlxG.mouse.justPressed) {
            if (chartArrowsVisible()) {
                if (OptionInput.overlaps(chartHitL)) { switchChart(-1); return; }
                if (OptionInput.overlaps(chartHitR)) { switchChart(1); return; }
            }
            if (OptionInput.overlaps(replayLibText)) { viewReplay(); return; }
            if (OptionInput.overlaps(replayText)) { restartSong(); return; }
            if (OptionInput.overlaps(contText)) { closeResults(); return; }

            // 压在「内容块」上不算点空白：统计文本 / 图表面板 / 提示 / 标题。
            // 否则点着统计数字看数据时界面会直接关掉，比老行为更烦人。
            if (pointerOnContent()) return;

            // 真正落在空白处：退出结算
            closeResults();
            return;
        }

        if (controls.BACK || controls.ACCEPT) {
            closeResults();
            return;
        }

        // F1 - 播放刚录制的回放
        if (FlxG.keys.justPressed.F1) {
            viewReplay();
            return;
        }

        // F2 - 重玩本曲
        if (FlxG.keys.justPressed.F2) {
            restartSong();
        }
    }

    /** 指针压在哪个可点区域上就高亮哪个（文字标签与周目箭头共用一套配色）。 */
    function updateHover():Void
    {
        var active:Bool = actionsReady && !actionsBusy;

        var hCont:Bool = active && OptionInput.overlaps(contText);
        var hReplay:Bool = active && OptionInput.overlaps(replayLibText);
        var hRestart:Bool = active && OptionInput.overlaps(replayText);

        contText.color = hCont ? COL_HOVER : COL_IDLE;
        replayLibText.color = hReplay ? COL_HOVER : COL_REPLAY;
        replayText.color = hRestart ? COL_HOVER : COL_IDLE;

        if (chartArrowsVisible()) {
            var hL:Bool = active && OptionInput.overlaps(chartHitL);
            var hR:Bool = active && OptionInput.overlaps(chartHitR);
            chartArrowL.color = hL ? COL_HOVER : FlxColor.WHITE;
            chartArrowR.color = hR ? COL_HOVER : FlxColor.WHITE;
        }
    }

    /**
     * 指针是否压在「内容块」而非空白上。
     *
     * 统计文本 / 图表面板 / 提示行都算内容：想凑近读数据时不该被一脚踹出去。
     * ⚠️ 不收录 `text`（大标题）与 `settingsText`（底部信息行）—— 它们的文本框都铺满整屏宽、
     * 又是居中排版，AABB 会把肉眼看着全是空的整条横幅判成「内容」，导致点哪里都退不出去。
     * 只对 AABB 与实际墨迹足够贴合的块做判定。
     */
    function pointerOnContent():Bool
    {
        if (OptionInput.overlaps(comboText)) return true;
        if (OptionInput.overlaps(graphSprite)) return true;
        if (OptionInput.overlaps(anotherBackground)) return true;
        if (hintText != null && OptionInput.overlaps(hintText)) return true;
        return false;
    }

    function closeResults()
    {
        if (actionsBusy) return;
        actionsBusy = true;

        // 音乐渐出
        if (pauseMusic != null && pauseMusic.playing && !ClientPrefs.data.skipResultExitAnim)
        {
            FlxTween.tween(pauseMusic, {volume: 0}, 0.5, {
                onComplete: function(twn:FlxTween) {
                    finishClose();
                }
            });
        }
        else
        {
            finishClose();
        }

        if (ClientPrefs.data.skipResultExitAnim) return;
        FlxTween.tween(background, {alpha: 0}, 0.3);
        FlxTween.tween(text, {alpha: 0}, 0.3);
        FlxTween.tween(comboText, {alpha: 0}, 0.3);
        FlxTween.tween(contText, {alpha: 0}, 0.3);
        FlxTween.tween(replayLibText, {alpha: 0}, 0.3);
        FlxTween.tween(replayText, {alpha: 0}, 0.3);
        FlxTween.tween(hintText, {alpha: 0}, 0.3);
        FlxTween.tween(settingsText, {alpha: 0}, 0.3);
        FlxTween.tween(anotherBackground, {alpha: 0}, 0.3);
        FlxTween.tween(graph, {alpha: 0}, 0.3);
        FlxTween.tween(graphSprite, {alpha: 0}, 0.3);
        if (chartTitle != null && chartTitle.visible) FlxTween.tween(chartTitle, {alpha: 0}, 0.3);
        if (chartArrowL != null && chartArrowL.visible) FlxTween.tween(chartArrowL, {alpha: 0}, 0.3);
        if (chartArrowR != null && chartArrowR.visible) FlxTween.tween(chartArrowR, {alpha: 0}, 0.3);
    }

    // ========== 周目逐曲打击图表切换 ==========

    /** 把第 curChart 首的判定历史灌进图表并刷新标题/箭头可见性。 */
    function applyChart():Void
    {
        if (chartSources == null || chartSources.length == 0) return;
        if (curChart < 0) curChart = chartSources.length - 1;
        if (curChart >= chartSources.length) curChart = 0;

        var entry = chartSources[curChart];
        graph.history = (entry.judgments != null) ? entry.judgments.copy() : [];
        graph.update();
        if (graphSprite != null) graphSprite.updateDisplay();
        updateChartUIVisibility();
    }

    /** 只有周目结算（NORMAL + isStoryMode）才显示标题；多于一首才显示切换箭头。 */
    function updateChartUIVisibility():Void
    {
        var isWeek:Bool = (mode == NORMAL && PlayState.isStoryMode && chartSources != null && chartSources.length > 0);
        var multi:Bool = isWeek && chartSources.length > 1;
        if (chartTitle != null)
        {
            chartTitle.visible = isWeek;
            chartTitle.text = isWeek ? chartSources[curChart].song : '';
        }
        if (chartArrowL != null) chartArrowL.visible = multi;
        if (chartArrowR != null) chartArrowR.visible = multi;
        // 提示里「点箭头 / 左右键切换图表」那句跟着箭头可见性变
        updateHintText();
    }

    /** 周目多曲时才显示切换箭头（单曲结算 / 回放结算都没有）。 */
    function chartArrowsVisible():Bool
    {
        return chartArrowL != null && chartArrowL.visible;
    }

    function switchChart(dir:Int):Void
    {
        curChart += dir;
        applyChart();
        FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

        // 快速落定脉冲（win8 entrance：先快后慢）
        graph.alpha = 0.35;
        graphSprite.alpha = 0.35;
        FlxTween.tween(graph, {alpha: 1}, 0.18, {ease: MetroEase.ENTRANCE});
        FlxTween.tween(graphSprite, {alpha: 1}, 0.18, {ease: MetroEase.ENTRANCE});
    }

    function finishClose()
    {        
        if (pauseMusic != null) {
            pauseMusic.stop();
        }
        FlxG.cameras.remove(camResults);
        
        switch(mode) {
            case NORMAL, REPLAY_END:
                var playState = PlayState.instance;
                if (playState != null) {
                    playState.proceedToNextState();
                } else {
                    close();
                }
        }
    }

    /**
     * 播放刚录制的回放 - 读盘并进入回放模式
     */
    function viewReplay()
    {
        if (actionsBusy) return;
        actionsBusy = true;

        trace('Viewing replay from ResultsScreen');
        
        var playState = PlayState.instance;
        if (playState == null) {
            trace('ERROR: PlayState.instance is null, cannot view replay');
            FlxG.sound.play(Paths.sound('cancelMenu'));
            actionsBusy = false;
            return;
        }
        
        var filePath:String = (PlayState.frameRep != null) ? PlayState.frameRep.fullPath : null;
        #if sys
        if (filePath == null || filePath.length == 0 || !FileSystem.exists(filePath)) {
            trace('ERROR: replay file not found: $filePath');
            FlxG.sound.play(Paths.sound('cancelMenu'));
            showError("No replay file to play!");
            actionsBusy = false;
            return;
        }
        #end
        
        var rep:FrameReplay = FrameReplay.LoadReplay(filePath);
        if (rep == null || !rep.isValid()) {
            trace('ERROR: invalid replay file');
            FlxG.sound.play(Paths.sound('cancelMenu'));
            showError("Invalid replay file!");
            actionsBusy = false;
            return;
        }
        
        #if MODS_ALLOWED
        if (rep.replay.modDirectory != null && rep.replay.modDirectory.length > 0)
            Mods.currentModDirectory = rep.replay.modDirectory;
        #end
        
        if (pauseMusic != null) pauseMusic.stop();
        FlxG.cameras.remove(camResults);
        
        // 无条件同步：PlayState.chartCategory 为 null 就代表普通歌，此时必须把 Paths 一并清空，
        // 否则上一首自定义谱面的来源会残留、被 Freeplay / PlayState 当成本曲的谱面上下文。
        Paths.currentChartCategory = PlayState.chartCategory;
        Paths.currentChartDirectory = PlayState.chartDirectory;
        Paths.currentChartHasVSliceMetadata = PlayState.chartHasVSliceMetadata;
        Paths.currentChartAudioSuffix = PlayState.chartAudioSuffix;
        
        // frameRep 会在旧 PlayState 的 destroy 里被清空，所以走 pendingReplay 中转
        PlayState.pendingReplay = rep;
        PlayState.frameRep = rep;
        PlayState.loadRep = true;
        PlayState.inReplay = true;
        PlayState.replayFileName = filePath;
        
        // 回放按单曲进行，不继续周目
        PlayState.isStoryMode = false;
        
        if (FlxG.sound.music != null) {
            FlxG.sound.music.stop();
        }
        
        trace('Starting replay playback for: ${PlayState.SONG.song}');
        LoadingState.loadAndSwitchState(new PlayState());
    }

    function restartSong()
    {
        if (actionsBusy) return;
        actionsBusy = true;

        trace('Restarting song from ResultsScreen');
        
        if (pauseMusic != null && pauseMusic.playing)
        {
            FlxTween.tween(pauseMusic, {volume: 0}, 0.5, {
                onComplete: function(twn:FlxTween) {
                    finishRestart();
                }
            });
        }
        else
        {
            finishRestart();
        }

        FlxTween.tween(background, {alpha: 0}, 0.3);
        FlxTween.tween(text, {alpha: 0}, 0.3);
        FlxTween.tween(comboText, {alpha: 0}, 0.3);
        FlxTween.tween(contText, {alpha: 0}, 0.3);
        FlxTween.tween(replayLibText, {alpha: 0}, 0.3);
        FlxTween.tween(replayText, {alpha: 0}, 0.3);
        FlxTween.tween(hintText, {alpha: 0}, 0.3);
        FlxTween.tween(settingsText, {alpha: 0}, 0.3);
        FlxTween.tween(anotherBackground, {alpha: 0}, 0.3);
        FlxTween.tween(graph, {alpha: 0}, 0.3);
        FlxTween.tween(graphSprite, {alpha: 0}, 0.3);
        if (chartTitle != null && chartTitle.visible) FlxTween.tween(chartTitle, {alpha: 0}, 0.3);
        if (chartArrowL != null && chartArrowL.visible) FlxTween.tween(chartArrowL, {alpha: 0}, 0.3);
        if (chartArrowR != null && chartArrowR.visible) FlxTween.tween(chartArrowR, {alpha: 0}, 0.3);
    }

    function finishRestart()
    {
        if (pauseMusic != null) {
            pauseMusic.stop();
        }
        FlxG.cameras.remove(camResults);
        
        // 重新开始游戏
        PlayState.isStoryMode = false;
        // 无条件同步：PlayState.chartCategory 为 null 就代表普通歌，此时必须把 Paths 一并清空，
        // 否则上一首自定义谱面的来源会残留、被 Freeplay / PlayState 当成本曲的谱面上下文。
        Paths.currentChartCategory = PlayState.chartCategory;
        Paths.currentChartDirectory = PlayState.chartDirectory;
        Paths.currentChartHasVSliceMetadata = PlayState.chartHasVSliceMetadata;
        Paths.currentChartAudioSuffix = PlayState.chartAudioSuffix;
        LoadingState.loadAndSwitchState(new PlayState());
    }

    override function destroy()
    {
        // 先撤掉命中判定的相机声明，别让它指向已销毁的界面
        OptionInput.unbind(this);

        if (pauseMusic != null) {
            pauseMusic.destroy();
        }
        
        if (camResults != null && FlxG.cameras.list.contains(camResults))
        {
            FlxG.cameras.remove(camResults);
        }
        super.destroy();
        
        // 只有在正常游戏模式下才切换回菜单音乐
        if (mode == NORMAL) {
            FlxG.sound.playMusic(Paths.music('freakyMenu'), 0.7);
        }
    }

    // ========== 工具函数 ==========
    
    function formatDate(timestamp:Dynamic):String
    {
        try
        {
            if (timestamp == null) return "Unknown";
            var dateStr = Std.string(timestamp);
            var datePattern = ~/(\d{4})-(\d{2})-(\d{2})/;
            if (datePattern.match(dateStr))
            {
                return datePattern.matched(3) + "/" + datePattern.matched(2) + "/" + datePattern.matched(1);
            }
            if (Std.isOfType(timestamp, Date))
            {
                var date:Date = cast timestamp;
                return '${date.getMonth()+1}/${date.getDate()}/${date.getFullYear()}';
            }
            return dateStr.length > 10 ? dateStr.substr(0, 10) : dateStr;
        }
        catch(e:Dynamic)
        {
            return "Unknown";
        }
    }
    
    function truncateFloat(number:Float, precision:Int):Float
    {
        if (Math.isNaN(number)) return 0.0;
        var num = number;
        num = num * Math.pow(10, precision);
        num = Math.round(num) / Math.pow(10, precision);
        return num;
    }

    function generateLetterRank(accuracy:Float):String
    {
        if (accuracy >= 99) return "S+";
        else if (accuracy >= 95) return "S";
        else if (accuracy >= 90) return "A";
        else if (accuracy >= 80) return "B";
        else if (accuracy >= 70) return "C";
        else if (accuracy >= 60) return "D";
        else return "F";
    }

    function calculateMean():Float
    {
        if (graph.history.length == 0) return 0.0;
        
        var sum:Float = 0;
        var validCount:Int = 0;
        
        for (hit in graph.history)
        {
            var diff = hit[0];
            if (Math.abs(diff) < 200) {
                sum += diff;
                validCount++;
            }
        }
        
        if (validCount == 0) return 0.0;
        return truncateFloat(sum / validCount, 2);
    }

    function calculateRatios(sicks:Int, goods:Int, bads:Int):String
    {
        var sickRatio = goods > 0 ? truncateFloat(sicks / goods, 1) : 0;
        var goodRatio = bads > 0 ? truncateFloat(goods / bads, 1) : 0;
        
        if (sickRatio == Math.POSITIVE_INFINITY || Math.isNaN(sickRatio)) sickRatio = 0;
        if (goodRatio == Math.POSITIVE_INFINITY || Math.isNaN(goodRatio)) goodRatio = 0;
        
        return 'Ratio (S/G): ${Math.round(sickRatio)}:1 ${Math.round(goodRatio)}:1';
    }
    
    function showError(message:String):Void
    {
        var errorText = new FlxText(0, FlxG.height / 2 - 20, FlxG.width, message, 24);
        errorText.antialiasing = ClientPrefs.data.antialiasing;
        errorText.setFormat(GameFont.resolve("vcr.ttf"), 24, FlxColor.RED, CENTER, OUTLINE, FlxColor.BLACK);
        errorText.borderSize = 2;
        errorText.screenCenter(X);
        errorText.cameras = [camResults];
        add(errorText);
        
        new FlxTimer().start(3, function(tmr:FlxTimer) {
            remove(errorText);
            errorText.destroy();
        });
    }
}
