package backend;

#if sys
import sys.io.File;
import sys.FileSystem;
#end
import flixel.FlxG;
import flixel.input.keyboard.FlxKey;
import flixel.input.FlxInput;

import haxe.Json;
import states.PlayState;
import objects.Note;

// ========== 数据结构 ==========

/**
 * 单帧数据 - 记录某一时刻的所有按键变化
 */
typedef FrameSave = {
    var time:Float;
    var pressKey:Array<String>;
    var releaseKey:Array<String>;
    @:optional var noteJudgments:Array<NoteJudgment>; // 高保真模式：预录制判定
}

/**
 * 单条判定记录
 */
typedef NoteJudgment = {
    var strumTime:Float;
    var noteData:Int;
    var hitDiff:Float;
    var rating:String;
    var isSustain:Bool;
}

/**
 * 回放文件完整数据结构
 */
typedef ReplayData = {
    // 元数据
    var replayGameVer:String;
    var timestamp:Date;
    var songName:String;
    var songDiff:Int;
    var difficultyName:String;
    var modDirectory:String;
    var opponentMode:String;
    var isDownscroll:Bool;
    var noteSpeed:Float;
    var sf:Float;
    
    // 核心数据 - 帧序列 (包含判定)
    var frameData:Array<FrameSave>;
    
    // 结果统计 (仅用于显示，不作为判定依据)
    var finalScore:Int;
    var finalMisses:Int;
    var finalAccuracy:Float;
    var finalRating:String;
    var finalRatingFC:String;
    
    // 元数据
    var chartPath:String;
    var chartCategory:String;
    var chartDirectory:String;
    var chartHasVSliceMetadata:Bool;
    var chartAudioSuffix:String;
    /** 内容包资源根（如 content/VanillaSongs/Erect）；非内容包为空。旧档没有这个键。 */
    @:optional var chartContentRoot:String;
    var sm:Bool;

    // 扩展元数据（旧档没有这些键，读时判 null）
    @:optional var isCustomChart:Bool;      // 是否自定义谱面（决定归档目录）
    @:optional var sustainOffset:Float;     // ClientPrefs.data.noteSustainsOffset
    @:optional var keyCount:Int;            // 谱面键数
    @:optional var laneKeys:Array<Array<String>>; // lane -> 物理键名数组（录制时键位）
    @:optional var mirrorNotes:Bool;        // 录制时 mirror 开关
}

/**
 * 高保真回放系统 - 结合帧记录与按键模拟
 */
class Replay
{
    // ========== 版本信息 ==========
    public static var version:String = "2.0";

    /** 自定义谱面 replay 的独立归档目录名 */
    public static inline var CUSTOM_REPLAY_BUCKET:String = 'custom';
    /** 内容包（content/<大类>/<包>）回放的归档前缀：assets/replays/content/<包相对路径>/。 */
    public static inline var CONTENT_REPLAY_BUCKET:String = 'content';
    
    // ========== 实例变量 ==========
    
    public var path:String = "";
    public var fullPath:String = "";
    public var replay:ReplayData;
    public var currentFrameIndex:Int = 0;
    
    /** 当前按住的键 (用于回放时维持状态) */
    private var keysHeld:Map<String, Bool> = new Map<String, Bool>();
    
    /** 上一次回放的时间 (用于速度同步) */
    private var lastReplayTime:Float = Math.NaN;

        /** 高保真判定映射 */
    public var hasJudgments(default, null):Bool = false;
    private var judgmentMap:Map<String, NoteJudgment> = new Map<String, NoteJudgment>();

    /** 录制时键位映射：物理键名 -> lane / bind（回放时优先按它还原轨道） */
    private var recordedLaneMap:Map<String, {keyIndex:Int, bindIndex:Int}> = new Map<String, {keyIndex:Int, bindIndex:Int}>();
    public var replayVersion(default, null):Int = 1;
    
    /** 录制相关 */
    private var isRecording:Bool = false;
    private var frameData:Array<FrameSave> = [];
    private var recordTick:Int = 0;
    private var pendingPressKeys:Array<String> = [];
    private var pendingReleaseKeys:Array<String> = [];
    private var pendingJudgments:Array<NoteJudgment> = [];
    private var frameBuffer:Array<FrameSave> = [];
    
    /** 键名到lane的映射 (用于回放) */
    private var keyToLane:Map<FlxKey, Int> = null;
    private var laneCount:Int = 0;
    
    /** 缓存的键名列表 (用于快速遍历) */
    private static var cachedKeyNames:Array<String> = null;

    private static function roundToTwo(value:Float):Float
    {
        return Math.round(value * 100) / 100;
    }
    
    // ========== 构造函数 ==========
    
    public function new(path:String = "")
    {
        this.path = path;
        this.fullPath = path;
        
        replay = {
            replayGameVer: version,
            timestamp: Date.now(),
            songName: "Unknown",
            songDiff: 1,
            difficultyName: "Normal",
            modDirectory: "",
            opponentMode: "player",
            isDownscroll: false,
            noteSpeed: 1.5,
            sf: 10.0,
            frameData: [],
            finalScore: 0,
            finalMisses: 0,
            finalAccuracy: 0,
            finalRating: "N/A",
            finalRatingFC: "N/A",
            chartPath: "",
            chartCategory: "",
            chartDirectory: "",
            chartHasVSliceMetadata: false,
            chartAudioSuffix: "",
            chartContentRoot: "",
            sm: false,
            isCustomChart: false,
            sustainOffset: 0,
            keyCount: 4,
            laneKeys: [],
            mirrorNotes: false
        };
        
        if (cachedKeyNames == null) {
            cachedKeyNames = [for (k in FlxKey.toStringMap.keys()) k];
        }
    }
    
    // ========== 录制方法 ==========
    
    public function startRecording():Void
    {
        isRecording = true;
        frameData = [];
        frameBuffer = [];
        recordTick = 0;
        pendingPressKeys = [];
        pendingReleaseKeys = [];
        pendingJudgments = [];
        judgmentMap = new Map<String, NoteJudgment>();
        trace('Started recording replay v${version}');
    }
    
    public function stopRecording():Void
    {
        isRecording = false;
        flushFrameBuffer();
        trace('Stopped recording replay, ${frameData.length} frames recorded, ${getTotalJudgments()} judgments');
    }
    
    /**
     * 刷新帧缓冲区 - 将缓冲的输入写入帧数据
     */
    private function flushFrameBuffer():Void
    {
        if (frameBuffer.length > 0) {
            mergeFrames(frameBuffer);
            frameData = frameData.concat(frameBuffer);
            frameBuffer = [];
        }
    }
    
    /**
     * 合并连续的帧 (减少冗余数据)
     */
    private function mergeFrames(frames:Array<FrameSave>):Void
    {
        if (frames.length <= 1) return;
        
        var merged:Array<FrameSave> = [];
        var current:FrameSave = frames[0];
        
        for (i in 1...frames.length) {
            var next = frames[i];
            if (Math.abs(next.time - current.time) < 5) {
                for (key in next.pressKey) {
                    if (!current.pressKey.contains(key)) current.pressKey.push(key);
                }
                for (key in next.releaseKey) {
                    if (!current.releaseKey.contains(key)) current.releaseKey.push(key);
                }
                if (next.noteJudgments != null) {
                    if (current.noteJudgments == null) current.noteJudgments = [];
                    current.noteJudgments = current.noteJudgments.concat(next.noteJudgments);
                }
            } else {
                merged.push(current);
                current = next;
            }
        }
        merged.push(current);
        
        frames.resize(0);
        for (f in merged) frames.push(f);
    }
    
    public function recordFrame(currentTime:Float, keysArray:Array<String>):Void
    {
        if (!isRecording) return;

        recordTick++;
        
        var pressKey:Array<String> = pendingPressKeys;
        var releaseKey:Array<String> = pendingReleaseKeys;
        pendingPressKeys = [];
        pendingReleaseKeys = [];
        
        for (keyName in cachedKeyNames)
        {
            var key:FlxKey = FlxKey.toStringMap.get(keyName);
            if (key == FlxKey.ANY || key == FlxKey.NONE) continue;
            
            if (!isGameKey(keyName, keysArray)) continue;
            
            if (FlxG.keys.checkStatus(key, JUST_PRESSED)) {
                var replayKeyName:String = InputFormatter.getKeyName(key);
                if (!pressKey.contains(replayKeyName)) pressKey.push(replayKeyName);
            }
            if (FlxG.keys.checkStatus(key, JUST_RELEASED)) {
                var replayKeyName:String = InputFormatter.getKeyName(key);
                if (!releaseKey.contains(replayKeyName)) releaseKey.push(replayKeyName);
            }
        }
        
        if (pressKey.length == 0 && releaseKey.length == 0) {
            if (recordTick % 30 != 0) return;
        }
        
        var frame:FrameSave = {
            time: roundToTwo(currentTime),
            pressKey: pressKey,
            releaseKey: releaseKey
        };
        
        // 高保真模式：携带判定数据
        if (pendingJudgments.length > 0 && ClientPrefs.data.replayQuality) {
            frame.noteJudgments = pendingJudgments.copy();
            pendingJudgments = [];
        }
        
        frameBuffer.push(frame);
        
        if (frameBuffer.length >= 60) {
            flushFrameBuffer();
        }
    }

    public function recordInput(key:FlxKey, pressed:Bool):Void
    {
        if (!isRecording || key == FlxKey.NONE || key == FlxKey.ANY) return;

        var keyName:String = InputFormatter.getKeyName(key);
        var target:Array<String> = pressed ? pendingPressKeys : pendingReleaseKeys;
        if (!target.contains(keyName)) target.push(keyName);
    }

    /**
     * 记录Note判定 (高保真)
     */
    public function recordJudgment(strumTime:Float, noteData:Int, hitDiff:Float, rating:String, isSustain:Bool):Void
    {
        if (!isRecording || !ClientPrefs.data.replayQuality) return;
        
        pendingJudgments.push({
            strumTime: roundToTwo(strumTime),
            noteData: noteData,
            hitDiff: roundToTwo(hitDiff),
            rating: rating,
            isSustain: isSustain
        });
    }

    private function isGameKey(keyName:String, keysArray:Array<String>):Bool
    {
        var targetKey:FlxKey = FlxKey.toStringMap.get(keyName);
        if (targetKey == FlxKey.NONE || targetKey == FlxKey.ANY) return false;
        
        var bindNames:Array<String> = getInputBindNames(keysArray);
        for (k in bindNames) {
            var keys = Controls.instance.keyboardBinds.get(k);
            if (keys != null) {
                for (key in keys) {
                    if (key == targetKey) {
                        return true;
                    }
                }
            }
        }
        return false;
    }

    private function getInputBindNames(keysArray:Array<String>):Array<String>
        {
            if (keysArray.length == 4) {
                return ['note_left', 'note_down', 'note_up', 'note_right'];
            }
            return keysArray;
        }
    
    
    /**
     * 录制时的键位映射：逐 lane 取该 lane 的物理键名。
     * 4 键走 note_left/down/up/right（与 recordFrameInput / getInputBindNames 同一套回退），
     * 其余直接用 keysArray（note_<n>k_<i>）。
     */
    private function buildLaneKeys(keysArray:Array<String>):Array<Array<String>>
    {
        var result:Array<Array<String>> = [];
        if (keysArray == null || keysArray.length == 0) return result;

        for (name in getInputBindNames(keysArray))
        {
            var lane:Array<String> = [];
            var binds = Controls.instance.keyboardBinds.get(name);
            if (binds != null)
            {
                for (key in binds) lane.push(InputFormatter.getKeyName(key));
            }
            result.push(lane);
        }
        return result;
    }

    public function finishRecording(playState:PlayState):Void
    {
        isRecording = false;
        flushFrameBuffer();
        
        if (playState != null && PlayState.SONG != null) {
            replay.songName = PlayState.SONG.song;
            replay.songDiff = PlayState.storyDifficulty;
            // 存**原始**难度名（不翻译）：replay 是跨语言 / 跨客户端共用的存档，
            // 存译文会让 zh-CN 录的档在 en-US 下找不到谱面（'简单' → song-简单.json）。
            // 显示时再由 Language.getPhrase('difficulty_<名>') 本地化。
            replay.difficultyName = Difficulty.getString(null, false);
            replay.noteSpeed = roundToTwo(PlayState.SONG.speed);
            replay.isDownscroll = ClientPrefs.data.downScroll;
            replay.opponentMode = Std.string(playState.opponentMode);
            replay.sf = ClientPrefs.data.safeFrames;
            
            replay.finalScore = playState.songScore;
            replay.finalMisses = playState.songMisses;
            replay.finalAccuracy = roundToTwo(playState.ratingPercent * 100);
            replay.finalRating = playState.ratingName;
            replay.finalRatingFC = playState.ratingFC;
            
            #if MODS_ALLOWED
            replay.modDirectory = Mods.currentModDirectory;
            #else
            replay.modDirectory = "";
            #end
            
            replay.chartPath = Paths.currentChartDirectory != null ? Paths.currentChartDirectory : "";
            replay.chartCategory = Paths.currentChartCategory != null ? Paths.currentChartCategory : "";
            replay.chartDirectory = replay.chartPath;
            replay.chartHasVSliceMetadata = Paths.currentChartHasVSliceMetadata;
            replay.chartAudioSuffix = Paths.currentChartAudioSuffix != null ? Paths.currentChartAudioSuffix : "";
            replay.chartContentRoot = Paths.currentContentRoot != null ? Paths.currentContentRoot : "";

            replay.isCustomChart = Paths.isCustomChartCategory();
            replay.sustainOffset = ClientPrefs.data.noteSustainsOffset;
            replay.mirrorNotes = ClientPrefs.getGameplaySetting('mirrornotes');
            replay.keyCount = Note.getColumnsPerPlayer(PlayState.SONG);
            replay.laneKeys = buildLaneKeys(playState != null ? playState.keysArray : null);
        }
        
        replay.frameData = frameData;
        replay.timestamp = Date.now();
        replay.replayGameVer = version;
        
        trace('Finished recording replay: ${frameData.length} frames, ${getTotalJudgments()} judgments');
    }
    
    private function getTotalJudgments():Int
    {
        var count:Int = 0;
        for (frame in frameData) {
            if (frame.noteJudgments != null) count += frame.noteJudgments.length;
        }
        return count;
    }
    
    // ========== 保存方法 ==========
    
    public function SaveReplay():Void
    {
        #if sys
        try {
            // 自定义谱面的 replay 一律独立归档到 assets/replays/custom/。
            // content 模式下 Mods.currentModDirectory = customChartModFolder，若跟着它走，
            // 自定义谱面 replay 会混进某个 mod 的目录，而列表侧按 base 找 -> 存了看不到。
            var currentMod:String = "";
            if (replay.isCustomChart == true) {
                currentMod = CUSTOM_REPLAY_BUCKET;
            }
            else if (replay.chartContentRoot != null && replay.chartContentRoot.length > 0) {
                // 内容包（content/VanillaSongs/*）不是 mod，但也不能丢进 base/：
                // 每个包一个独立子目录（content/VanillaSongs/PicoMix），同名歌的回放不会串。
                currentMod = getContentReplayBucket(replay.chartContentRoot);
                if (currentMod == null) currentMod = "";
            }
            #if MODS_ALLOWED
            else if (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0) {
                currentMod = Mods.currentModDirectory;
            }
            #end
            
            var jsonString:String = Json.stringify(replay, null, "\t");
            
            var replayDir:String = ensureReplayDirExists(currentMod);
            
            var songNameForFile:String = sanitizeForFileName(replay.songName);
            var diffName:String = sanitizeForFileName(replay.difficultyName).toLowerCase();
            var time:Float = Date.now().getTime();
            var fileName:String = 'Replay_${songNameForFile}_${diffName}_${time}.replay';
            var fullFilePath:String = replayDir + fileName;
            
            File.saveContent(fullFilePath, jsonString);
            
            this.fullPath = fullFilePath;
            if (currentMod != null && currentMod.length > 0) {
                this.path = currentMod + "/" + fileName;
            } else {
                this.path = fileName;
            }
            
            trace('=== REPLAY SAVED ===');
            trace('File: $fileName');
            trace('Full Path: $fullFilePath');
            trace('Frames: ${replay.frameData.length}');
            trace('Judgments: ${getTotalJudgments()}');
            trace('Mod: ${replay.modDirectory}');
            trace('====================');
            
        } catch(e:Dynamic) {
            trace('Error saving replay: $e');
        }
        #end
    }
    
    // ========== 加载方法 ==========
    
    public function LoadFromJSON():Void
    {
        #if sys
        try {
            var filePath:String = findReplayFile(path);
            
            if (filePath == null) {
                trace('Replay file not found: $path');
                return;
            }
            
            trace('Loading replay from: $filePath');
            
            var fileContent:String = File.getContent(filePath);
            var data:ReplayData = cast Json.parse(fileContent);
            replay = data;
            this.fullPath = filePath;
            
            // 构建判定映射
            buildJudgmentMap();
            buildRecordedLaneMap();
            
            if (data.replayGameVer != version) {
                trace('Warning: Replay version mismatch. Replay: ${data.replayGameVer}, Current: $version');
            }
            
            currentFrameIndex = 0;
            keysHeld = new Map<String, Bool>();
            lastReplayTime = Math.NaN;
            trace('Successfully loaded replay:');
            trace('  Song: ${data.songName}');
            trace('  Difficulty: ${data.difficultyName}');
            trace('  Mod: ${data.modDirectory}');
            trace('  Frames: ${data.frameData.length}');
            trace('  Judgments: ${getTotalJudgments()}');
            trace('  Accuracy: ${data.finalAccuracy}%');
            trace('  File: $filePath');
            
        } catch(e:Dynamic) {
            trace('Failed to load replay: ' + e);
        }
        #end
    }
    
    /**
     * 构建判定映射 (用于快速查找)
     */
    private function buildJudgmentMap():Void
    {
        judgmentMap.clear();
        hasJudgments = false;
        
        for (frame in replay.frameData) {
            if (frame.noteJudgments != null) {
                for (j in frame.noteJudgments) {
                    var key:String = '${j.strumTime}_${j.noteData}';
                    if (!judgmentMap.exists(key)) {
                        judgmentMap.set(key, j);
                    }
                }
                hasJudgments = true;
            }
        }
    }
    
    /**
     * 获取录制的判定 (用于回放时覆盖)
     */
    public function getRecordedJudgment(strumTime:Float, noteData:Int):NoteJudgment
    {
        return judgmentMap.get('${roundToTwo(strumTime)}_${noteData}');
    }

    /**
     * 由 replay.laneKeys 反查「物理键名 -> lane/bind」。
     * 回放时优先用它还原轨道，玩家改了键位也能打对。
     */
    private function buildRecordedLaneMap():Void
    {
        recordedLaneMap = new Map<String, {keyIndex:Int, bindIndex:Int}>();
        if (replay == null || replay.laneKeys == null) return;
        for (laneIndex in 0...replay.laneKeys.length)
        {
            var lane:Array<String> = replay.laneKeys[laneIndex];
            if (lane == null) continue;
            for (bindIndex in 0...lane.length)
            {
                var name:String = lane[bindIndex];
                if (name != null && !recordedLaneMap.exists(name))
                    recordedLaneMap.set(name, {keyIndex: laneIndex, bindIndex: bindIndex});
            }
        }
    }

    private function getRecordedKeyBinding(keyName:String):{keyIndex:Int, bindIndex:Int}
    {
        if (recordedLaneMap != null && recordedLaneMap.exists(keyName))
            return recordedLaneMap.get(keyName);
        return {keyIndex: -1, bindIndex: 0};
    }
    
    private function findReplayFile(path:String):String
    {
        #if sys
        var rootDir:String = getReplayRootDir();
        var possiblePaths:Array<String> = [];
        
        if (path != null && path.length > 0) {
            if (FileSystem.exists(path)) return path;
            possiblePaths.push(path.indexOf(rootDir) == 0 ? path : rootDir + path);
        }
        
        if (path != null && path.length > 0 && path.indexOf("/") == -1) {
            if (FileSystem.exists(rootDir)) {
                for (entry in FileSystem.readDirectory(rootDir)) {
                    var fullPath:String = rootDir + entry;
                    if (FileSystem.isDirectory(fullPath)) {
                        var filePath:String = fullPath + "/" + path;
                        if (FileSystem.exists(filePath)) {
                            possiblePaths.push(filePath);
                        }
                    }
                }
            }
                    

        }

        
        if (path != null && path.length > 0 && path.indexOf("/") > 0) {
            var parts:Array<String> = path.split("/");
            if (parts.length == 2) {
                var modName:String = parts[0];
                var fileName:String = parts[1];
                var modPath:String = rootDir + modName + "/" + fileName;
                if (!possiblePaths.contains(modPath)) {
                    possiblePaths.push(modPath);
                }
            }
        }
        
        for (p in possiblePaths) {
            if (FileSystem.exists(p)) {
                return p;
            }
        }
        
        var testPath:String = path != null && path.indexOf(rootDir) == 0 ? path : rootDir + path;
        if (FileSystem.exists(testPath)) {
            return testPath;
        }
        #end
        
        return null;
    }
    
    // ========== 回放方法 ==========
    
    public function startPlayback():Void
    {
        trace('Starting replay playback for: ' + replay.songName);
        if (replay.frameData == null) replay.frameData = [];
        trace('Total frames: ' + replay.frameData.length);
        currentFrameIndex = 0;
        keysHeld = new Map<String, Bool>();
        lastReplayTime = Math.NaN;
    }
    
    public function processReplayFrames(currentTime:Float, playState:PlayState):Bool
    {
        if (currentFrameIndex >= replay.frameData.length) {
            return false;
        }
        
        var processedCount:Int = 0;
        var maxProcessPerFrame:Int = 10;
        
        while (currentFrameIndex < replay.frameData.length && processedCount < maxProcessPerFrame)
        {
            var frame:FrameSave = replay.frameData[currentFrameIndex];
            
            if (frame.time > currentTime) {
                break;
            }
            
            processSingleFrame(frame, playState);
            
            currentFrameIndex++;
            processedCount++;
        }
        
        return currentFrameIndex < replay.frameData.length;
    }
    
    private function processSingleFrame(frame:FrameSave, playState:PlayState):Void
    {
        for (keyName in frame.pressKey) {
            simulateKeyPress(keyName, playState);
        }
        
        for (keyName in frame.releaseKey) {
            simulateKeyRelease(keyName, playState);
        }
    }
    
    /**
     * 模拟按键按下 - 使用 @:privateAccess 访问 FlxKeyManager._keyListMap
     */
    private function simulateKeyPress(keyName:String, playState:PlayState):Void
    {
        var key:FlxKey = InputFormatter.getKeyFromName(keyName);
        if (key == FlxKey.NONE || key == FlxKey.ANY) return;
        
        // 使用 @:privateAccess 访问 FlxKeyManager 的 _keyListMap
        @:privateAccess
        var keyObj:FlxInput<FlxKey> = FlxG.keys._keyListMap.get(key);
        if (keyObj != null) {
            keyObj.press();
        }
        
        keysHeld.set(keyName, true);
        
        // 优先按录制时的键位还原轨道，避免玩家改键后回放打错 lane
        var binding = getRecordedKeyBinding(keyName);
        if (binding.keyIndex < 0) binding = getKeyBinding(key, playState);
        if (binding.keyIndex >= 0 && binding.keyIndex < playState.keysArray.length) {
            playState.keyPressed(binding.keyIndex, binding.bindIndex);
        }
    }
    
    /**
     * 模拟按键释放 - 使用 @:privateAccess 访问 FlxKeyManager._keyListMap
     */
    private function simulateKeyRelease(keyName:String, playState:PlayState):Void
    {
        var key:FlxKey = InputFormatter.getKeyFromName(keyName);
        if (key == FlxKey.NONE || key == FlxKey.ANY) return;
        
        // 使用 @:privateAccess 访问 FlxKeyManager 的 _keyListMap
        @:privateAccess
        var keyObj:FlxInput<FlxKey> = FlxG.keys._keyListMap.get(key);
        if (keyObj != null) {
            keyObj.release();
        }
        
        keysHeld.remove(keyName);
        
        // 优先按录制时的键位还原轨道
        var binding = getRecordedKeyBinding(keyName);
        if (binding.keyIndex < 0) binding = getKeyBinding(key, playState);
        if (binding.keyIndex >= 0 && binding.keyIndex < playState.keysArray.length) {
            playState.keyReleased(binding.keyIndex, binding.bindIndex);
        }
    }
    
    /**
     * 获取键名对应的按键索引
     */
    private function getKeyBinding(targetKey:FlxKey, playState:PlayState):{keyIndex:Int, bindIndex:Int}
    {
        if (targetKey == FlxKey.NONE || targetKey == FlxKey.ANY) return {keyIndex: -1, bindIndex: 0};
        
        var keysArray:Array<String> = playState.keysArray;
        var binding = findKeyBinding(targetKey, keysArray);
        if (binding.keyIndex >= 0) return binding;

        if (keysArray.length == 4)
            return findKeyBinding(targetKey, ['note_left', 'note_down', 'note_up', 'note_right']);

        return {keyIndex: -1, bindIndex: 0};
    }

    private function findKeyBinding(targetKey:FlxKey, keysArray:Array<String>):{keyIndex:Int, bindIndex:Int}
    {
        for (i in 0...keysArray.length) {
            var binds = Controls.instance.keyboardBinds.get(keysArray[i]);
            if (binds != null) {
                for (bindIndex in 0...binds.length) {
                    if (binds[bindIndex] == targetKey)
                        return {keyIndex: i, bindIndex: bindIndex};
                }
            }
        }
        return {keyIndex: -1, bindIndex: 0};
    }
    
    /**
     * 每帧更新按键状态 - 需要调用来让 JUST_PRESSED 转为 PRESSED
     * 使用 @:privateAccess 访问 FlxKeyManager 的 update()
     */
    public function updateKeyStates():Void
    {
        @:privateAccess
        FlxG.keys.update();
    }

    public function shouldUseRecordedJudgment(note:Note):Bool
    {
        if (!hasJudgments || !ClientPrefs.data.replayQuality) return false;
        return getRecordedJudgment(note.strumTime, note.noteData) != null;
    }
    
    /**
     * 获取强制判定并应用到 note
     * 返回 true 表示使用了录制判定
     */
    public function applyRecordedJudgment(note:Note, ratingsData:Array<Rating>):Bool
    {
        var recorded:NoteJudgment = getRecordedJudgment(note.strumTime, note.noteData);
        if (recorded == null) return false;
        
        // 查找对应的 Rating 对象
        for (rating in ratingsData) {
            if (rating.name == recorded.rating) {
                note.rating = recorded.rating;
                note.ratingMod = rating.ratingMod;
                note.ratingDisabled = true; // 防止被重新计算
                return true;
            }
        }
        return false;
    }
    
    // ========== 文件管理 ==========
    
    public static function getReplayRootDir():String
    {
        return "assets/replays/";
    }

    /**
     * 内容包回放的归档子目录（相对 assets/replays/），如 content/VanillaSongs/PicoMix。
     *
     * 内容包不是 mod，过去一律丢进 base/ —— 但 Bopeebo 这类同名歌在 base / Erect / PicoMix
     * 各有一份，回放全靠 songName 匹配，混在一个目录里就会互相污染（列表串档、删错文件）。
     * 现在每个内容包一个子目录，与 CustomCharts 的 custom/ 同级同思路。
     */
    public static function getContentReplayBucket(?contentRoot:String):String
    {
        if (contentRoot == null) return null;

        var root:String = StringTools.trim(contentRoot);
        root = root.split('\\').join('/');
        while (root.length > 0 && root.charAt(root.length - 1) == '/')
            root = root.substring(0, root.length - 1);
        if (root.length == 0) return null;

        // 存进来的是 content/VanillaSongs/PicoMix 这种仓库相对根，剥掉 content/ 前缀，
        // 否则会拼出 assets/replays/content/content/...
        var prefix:String = Paths.CONTENT_ROOT + '/';
        if (root.indexOf(prefix) == 0)
            root = root.substring(prefix.length);
        else if (root == Paths.CONTENT_ROOT)
            return null;
        if (root.length == 0) return null;

        return CONTENT_REPLAY_BUCKET + '/' + root;
    }

    /** 逐级建目录（FileSystem.createDirectory 不递归）。 */
    public static function createReplayDirs(path:String):Void
    {
        #if sys
        var normalized:String = path.split('\\').join('/');
        var parts:Array<String> = normalized.split('/');
        var current:String = '';
        for (i in 0...parts.length)
        {
            var part:String = parts[i];
            if (part.length == 0 && i > 0) continue;
            current += (i == 0) ? part : '/' + part;
            if (current.length == 0) continue;
            if (!FileSystem.exists(current))
                FileSystem.createDirectory(current);
        }
        #end
    }
    
    public static function getReplayModDir(?modName:String = null):String
    {
        var rootDir:String = getReplayRootDir();
        
        #if MODS_ALLOWED
        if (modName == null) {
            modName = Mods.currentModDirectory;
        }
        
        if (modName != null && modName.length > 0 && modName != "base") {
            return rootDir + modName + "/";
        }
        #end
        
        return rootDir + "base/";
    }
    
    // 把歌名/难度名变成合法的 Windows 文件名片段。
    // 保留字母数字和下划线，其余字符（\ / : * ? " < > | 以及所有标点）统一换成下划线：
    // 歌名可以带 ' , . # & ( ) ? 之类，其中 ? 等在 Windows 上非法，写文件会直接抛异常，
    // 结果就是 replay 存不下来、列表里也找不到这首。
    public static function sanitizeForFileName(input:String):String
    {
        if (input == null || input.length == 0) return "unknown";
        var out = new StringBuf();
        for (i in 0...input.length) {
            var c = input.charAt(i);
            if ((c >= "a" && c <= "z") || (c >= "A" && c <= "Z") || (c >= "0" && c <= "9") || c == "_")
                out.add(c);
            else
                out.add("_");
        }
        return out.toString();
    }
    
    public static function ensureReplayDirExists(?modName:String = null):String
    {
        #if sys
        var dir:String = getReplayModDir(modName);
        if (!FileSystem.exists(dir)) {
            // 内容包的 bucket 是 content/VanillaSongs/PicoMix 这种多级路径，
            // FileSystem.createDirectory 不递归，必须逐级建。
            createReplayDirs(dir);
            trace('Created replay directory: $dir');
        }
        return dir;
        #else
        return getReplayModDir(modName);
        #end
    }
    
    public static function getAllReplayFiles():Array<String>
    {
        #if sys
        var allFiles:Array<String> = [];
        scanReplayDir(getReplayRootDir(), "", allFiles);
        return allFiles;
        #else
        return [];
        #end
    }

    /** 递归扫回放目录（bucket 可能多级：content/VanillaSongs/PicoMix）。 */
    #if sys
    static function scanReplayDir(dir:String, prefix:String, out:Array<String>):Void
    {
        if (!FileSystem.exists(dir)) return;
        for (entry in FileSystem.readDirectory(dir))
        {
            var fullPath:String = dir + (dir.endsWith('/') ? '' : '/') + entry;
            if (FileSystem.isDirectory(fullPath))
            {
                scanReplayDir(fullPath, prefix + entry + '/', out);
            }
            else if (entry.endsWith(".replay"))
            {
                out.push(prefix + entry);
            }
        }
    }
    #end
    
    public static function getReplayFilesForMod(?modName:String = null):Array<String>
    {
        #if sys
        var files:Array<String> = [];
        var dir:String = getReplayModDir(modName);
        
        if (!FileSystem.exists(dir)) {
            return files;
        }
        
        for (file in FileSystem.readDirectory(dir)) {
            if (file.endsWith(".replay")) {
                var modDirName:String = (modName != null && modName.length > 0) ? modName : "";
                if (modDirName.length > 0) {
                    files.push(modDirName + "/" + file);
                } else {
                    files.push(file);
                }
            }
        }
        
        return files;
        #else
        return [];
        #end
    }
    
    // ========== 辅助方法 ==========
    
    public function isValid():Bool
    {
        return replay != null &&
               replay.songName != null &&
               replay.songName != "Unknown" &&
               replay.frameData != null &&
               replay.frameData.length > 0;
    }
    
    public function getReplayInfo():String
    {
        if (!isValid()) return "Invalid Replay";
        
        var info:String = 'Song: ${replay.songName}\n';
        info += 'Difficulty: ${replay.difficultyName}\n';
        if (replay.modDirectory != null && replay.modDirectory.length > 0) {
            info += 'Mod: ${replay.modDirectory}\n';
        }
        info += 'Accuracy: ${Math.round(replay.finalAccuracy * 100) / 100}%\n';
        info += 'Score: ${replay.finalScore}\n';
        info += 'Misses: ${replay.finalMisses}\n';
        info += 'Rating: ${replay.finalRating} (${replay.finalRatingFC})\n';
        info += 'Frames: ${replay.frameData.length}\n';
        info += 'Date: ${replay.timestamp}';
        
        return info;
    }
    
    public function getReplayData():ReplayData
    {
        return replay;
    }
    
    public function getPlaybackProgress():Float
    {
        if (replay.frameData.length == 0) return 0;
        return currentFrameIndex / replay.frameData.length;
    }
    
    public function isPlaying():Bool
    {
        return currentFrameIndex < replay.frameData.length;
    }
    
    // ========== 静态工厂方法 ==========
    
    public static function LoadReplay(path:String):Replay
    {
        var rep:Replay = new Replay(path);
        rep.LoadFromJSON();
        return rep;
    }
    
    public static function CreateRecorder():Replay
    {
        return new Replay("");
    }
}