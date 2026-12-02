package substates;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;
import flixel.util.FlxColor;
import flixel.sound.FlxSound;
import flixel.util.FlxSpriteUtil;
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

class ResultsScreen extends MusicBeatSubstate
{
    public var background:FlxSprite;
    public var text:FlxText;
    public var comboText:FlxText;
    public var contText:FlxText;
    public var settingsText:FlxText;
    public var replayText:FlxText;
    public var replayLibText:FlxText;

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
        text.setFormat(Paths.font("vcr.ttf"), 34, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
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
                    text.text = "Week Cleared!";
                else
                    text.text = "Song Cleared!";
                collectGameStats();
                
            case REPLAY_END:
                text.text = "REPLAY FINISHED";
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
        var difficulty = Difficulty.getString();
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
        gameStats.difficultyName = Difficulty.getString();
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
        chartTitle.setFormat(Paths.font("vcr.ttf"), 18, FlxColor.GRAY, CENTER, OUTLINE, FlxColor.BLACK);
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
        
        // 创建通用的comboText，稍后根据模式填充内容
        comboText = new FlxText(20, FlxG.height + 100, 400, "");
        comboText.setFormat(Paths.font("vcr.ttf"), 28, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        comboText.borderSize = 4;
        comboText.scrollFactor.set();
        comboText.cameras = [camResults];
        comboText.alpha = 0;
        comboText.antialiasing = ClientPrefs.data.antialiasing;
        add(comboText);

        // 根据模式设置不同的提示文本
        switch(mode) {
            case NORMAL, REPLAY_END:
                contText = new FlxText(FlxG.width + 100, FlxG.height - 60, 400, 'Press ENTER to continue');
        }
        contText.setFormat(Paths.font("vcr.ttf"), 28, FlxColor.WHITE, RIGHT, OUTLINE, FlxColor.BLACK);
        contText.borderSize = 4;
        contText.scrollFactor.set();
        contText.cameras = [camResults];
        contText.alpha = 0;
        contText.antialiasing = ClientPrefs.data.antialiasing;
        add(contText);

        // F1 - 播放刚录制的回放
        replayLibText = new FlxText(-400, FlxG.height - 100, 400, 'F1 - View Replay');
        replayLibText.setFormat(Paths.font("vcr.ttf"), 28, FlxColor.CYAN, LEFT, OUTLINE, FlxColor.BLACK);
        replayLibText.borderSize = 4;
        replayLibText.scrollFactor.set();
        replayLibText.cameras = [camResults];
        replayLibText.alpha = 0;
        replayLibText.antialiasing = ClientPrefs.data.antialiasing;
        add(replayLibText);

        // F2 - 重玩本曲
        replayText = new FlxText(-400, FlxG.height - 60, 400, 'F2 - Restart Song');
        replayText.setFormat(Paths.font("vcr.ttf"), 28, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        replayText.borderSize = 4;
        replayText.scrollFactor.set();
        replayText.cameras = [camResults];
        replayText.alpha = 0;
        replayText.antialiasing = ClientPrefs.data.antialiasing;
        add(replayText);

        settingsText = new FlxText(0, FlxG.height + 50, FlxG.width, "");
        settingsText.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
        settingsText.borderSize = 2;
        settingsText.scrollFactor.set();
        settingsText.cameras = [camResults];
        settingsText.alpha = 0;
        settingsText.antialiasing = ClientPrefs.data.antialiasing;
        add(settingsText);
    }

    override function create()
    {
        super.create();
        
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
            text.text = 'REPLAY FINISHED: ${rep.songName}';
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

            FlxTween.tween(contText, {alpha: 1, x: FlxG.width - 475}, 0.4, {
                ease: FlxEase.quartInOut,
                startDelay: 0.7
            });

            FlxTween.tween(replayLibText, {alpha: 1, x: 20}, 0.4, {
                ease: FlxEase.quartInOut,
                startDelay: 0.7
            });

            FlxTween.tween(replayText, {alpha: 1, x: 20}, 0.4, {
                ease: FlxEase.quartInOut,
                startDelay: 0.9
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

        // 更新音乐音量
        if (pauseMusic != null && pauseMusic.volume < 0.5) {
            pauseMusic.volume += 0.01 * elapsed;
        }
        
        // 根据模式处理输入
        switch(mode) {
            case NORMAL, REPLAY_END:
                // 周目图表切换先行处理；点在箭头上的那一下不算"点击关闭"
                handleChartSwitch();
                if (controls.BACK || controls.ACCEPT || (FlxG.mouse.justPressed && !mouseOnChartArrows())) {
                    closeResults();
                }
        }
        
        // F1 - 播放刚录制的回放
        if (FlxG.keys.justPressed.F1) {
            viewReplay();
        }
        
        // F2 - 重玩本曲
        if (FlxG.keys.justPressed.F2) {
            restartSong();
        }

        super.update(elapsed);
    }

    function closeResults()
    {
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
    }

    function handleChartSwitch():Void
    {
        if (chartArrowL == null || !chartArrowL.visible) return;

        if (controls.UI_LEFT_P || (FlxG.mouse.overlaps(chartArrowL) && FlxG.mouse.justPressed))
            switchChart(-1);
        else if (controls.UI_RIGHT_P || (FlxG.mouse.overlaps(chartArrowR) && FlxG.mouse.justPressed))
            switchChart(1);

        var hl:Bool = FlxG.mouse.overlaps(chartArrowL);
        var hr:Bool = FlxG.mouse.overlaps(chartArrowR);
        chartArrowL.color = hl ? 0xFFF9CF51 : FlxColor.WHITE;
        chartArrowR.color = hr ? 0xFFF9CF51 : FlxColor.WHITE;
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

    /** 点在可见切换箭头上时，这次点击不触发"点击任意处关闭"。 */
    function mouseOnChartArrows():Bool
    {
        if (chartArrowL == null || !chartArrowL.visible) return false;
        return FlxG.mouse.overlaps(chartArrowL) || FlxG.mouse.overlaps(chartArrowR);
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
        trace('Viewing replay from ResultsScreen');
        
        var playState = PlayState.instance;
        if (playState == null) {
            trace('ERROR: PlayState.instance is null, cannot view replay');
            FlxG.sound.play(Paths.sound('cancelMenu'));
            return;
        }
        
        var filePath:String = (PlayState.frameRep != null) ? PlayState.frameRep.fullPath : null;
        #if sys
        if (filePath == null || filePath.length == 0 || !FileSystem.exists(filePath)) {
            trace('ERROR: replay file not found: $filePath');
            FlxG.sound.play(Paths.sound('cancelMenu'));
            showError("No replay file to play!");
            return;
        }
        #end
        
        var rep:FrameReplay = FrameReplay.LoadReplay(filePath);
        if (rep == null || !rep.isValid()) {
            trace('ERROR: invalid replay file');
            FlxG.sound.play(Paths.sound('cancelMenu'));
            showError("Invalid replay file!");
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
        errorText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.RED, CENTER, OUTLINE, FlxColor.BLACK);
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