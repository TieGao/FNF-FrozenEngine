package objects;

import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxMath;
import flixel.util.FlxColor;
import flixel.graphics.FlxGraphic;
import openfl.display.BitmapData;
import openfl.display.JointStyle;
import flixel.util.FlxSpriteUtil;
import flixel.tweens.FlxTween;

import flixel.FlxG;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import backend.Paths;
import backend.Language;

class HitErrorBar extends FlxSpriteGroup
{
    public var timingBar:FlxSprite;
    public var pointer:FlxSprite;
    public var middleLine:FlxSprite;
    public var hitBars:FlxTypedSpriteGroup<FlxSprite>;
    
    // 打击note竖线相关
    public var hitNotes:FlxTypedSpriteGroup<FlxSprite>;
    var hitNoteTimers:Array<Float> = [];
    var maxHitNotes:Int = ClientPrefs.data.hitBarLines;
    var hitNoteDuration:Float = ClientPrefs.data.hitBarLineTime;
    
    // ms显示文本
    var currentMsText:FlxText = null;
    
    var currentMS:Float = 0;
    var targetMS:Float = 0;
    var maxTiming:Float = 0;
    
    var returnTimer:Float = 0;
    var shouldReturn:Bool = false;
    var returning:Bool = false;
    
    var barWidth:Float;
    var barHeight:Float = 5;
    
    // ===== 迷你指针尺寸 =====
    // 两枚迷你等边三角：底 12、高 10（12×√3/2≈10.4），比老指针（16×20）小一圈。
    static inline var MINI_TRI_W:Int = 12;
    static inline var MINI_TRI_H:Int = 10;
    // 线条角版本（/\ 折线）：画布要留出描边外扩 + 尖角斜接的余量，否则描边会被画布裁掉。
    static inline var MINI_ANGLE_W:Int = 16;
    static inline var MINI_ANGLE_H:Int = 14;
    static inline var MINI_ANGLE_THICK:Int = 2;
    static inline var MINI_ANGLE_PAD:Float = 2.5;
    
    // 组本身的原点就在中心，所有子对象相对于中心定位
    var centerX:Float = 0;
    var centerY:Float = 0;
    
    // ===== 宿主注入（与 PlayState 解耦）=====
    // 以前这里直接读 states.PlayState.instance.playbackRate / Conductor.crochet，
    // 导致任何不在 PlayState 里使用判定条的场景（校准页、编辑器、预览）都会空引用。
    /** 播放速率，由宿主场景写入；默认 1。 */
    public var playbackRate:Float = 1;
    /** 拍长（ms），>0 时优先使用；<=0 回落到 Conductor.crochet。 */
    public var beatCrochet:Float = 0;
    
    inline function getRate():Float return playbackRate > 0 ? playbackRate : 1.0;
    inline function getBeatCrochet():Float return beatCrochet > 0 ? beatCrochet : Conductor.crochet;
    
    /** 指针是否挂在条下方（迷你三角 / 折线角的那两种），这类样式会占掉条正下方的空间。 */
    function pointerIsBelowBar():Bool
    {
        return pointer != null && pointer.y >= timingBar.y + barHeight - 1;
    }
    
    /** ms 文本的 y：默认贴在条正下方；条下方有指针时按指针高度定值下让（不跟 pointer.y 走，改间距不会把它带飘）。 */
    inline function msTextY():Float
    {
        return pointerIsBelowBar() ? 25 + pointer.height + 2 : 25;
    }
    
    var ratingColors:Map<String, FlxColor> = [
        'marvelous' => FlxColor.fromRGB(255, 215, 0),
        'sick'      => FlxColor.fromRGB(135, 206, 235),
        'good'      => FlxColor.fromRGB(0, 255, 0),
        'bad'       => FlxColor.fromRGB(255, 0, 0),
        'shit'      => FlxColor.fromRGB(139, 0, 0)
    ];

    // 每个评级色块下的命中数：rating => [左侧(打早了), 右侧(打晚了)]
    var blockHitCounts:Map<String, Array<Int>> = [];
    var blockHitTexts:Map<String, Array<FlxText>> = [];
    
    public function new()
    {
        super();
        
        barWidth = FlxG.width * 0.25;
        maxTiming = 166;
        
        createTimingBar();
        createPointer();
        createMiddleLine();
        createHitBars();
        createHitNotes();
        createBlockCounters();
        
        // 设置组的宽高
        this.width = timingBar.width;
        this.height = 50;
        
        // 修正组的原点到左上角
        this.x = 0;
        this.y = 0;
        
        this.alpha = 0.7;
    }
    
    public function setHitNoteConfig(maxNotes:Int = 5, duration:Float = 2.0)
    {
        maxHitNotes = maxNotes;
        hitNoteDuration = duration;
        
        if (hitNotes != null && hitNotes.length > maxHitNotes)
        {
            for (i in maxHitNotes...hitNotes.members.length)
            {
                var note = hitNotes.members[i];
                if (note != null)
                {
                    note.kill();
                    note.destroy();
                }
            }
            while (hitNotes.members.length > maxHitNotes)
                hitNotes.members.pop();
            while (hitNoteTimers.length > maxHitNotes)
                hitNoteTimers.pop();
        }
    }
    
    function createTimingBar()
    {
        var marvWindow = ClientPrefs.data.marvelousEnabled ? ClientPrefs.data.marvelousWindow : 0;
        var sickWindow = ClientPrefs.data.sickWindow;
        var goodWindow = ClientPrefs.data.goodWindow;
        var badWindow = ClientPrefs.data.badWindow;
        
        var totalWidth = barWidth;
        var bitmapData = new BitmapData(Std.int(totalWidth), Std.int(barHeight), true);
        var centerX = totalWidth / 2;
        var pixelsPerMs = centerX / maxTiming;
        
        var currentX = 0.0;
        var shitWidth = (166 - badWindow) * pixelsPerMs;
        bitmapData.fillRect(new openfl.geom.Rectangle(currentX, 0, shitWidth, barHeight), ratingColors['shit']);
        currentX += shitWidth;
        
        var badWidth = (badWindow - goodWindow) * pixelsPerMs;
        bitmapData.fillRect(new openfl.geom.Rectangle(currentX, 0, badWidth, barHeight), ratingColors['bad']);
        currentX += badWidth;
        
        var goodWidth = (goodWindow - sickWindow) * pixelsPerMs;
        bitmapData.fillRect(new openfl.geom.Rectangle(currentX, 0, goodWidth, barHeight), ratingColors['good']);
        currentX += goodWidth;
        
        var sickWidth = (sickWindow - marvWindow) * pixelsPerMs;
        bitmapData.fillRect(new openfl.geom.Rectangle(currentX, 0, sickWidth, barHeight), ratingColors['sick']);
        currentX += sickWidth;
        
        var marvWidth = marvWindow * pixelsPerMs;
        bitmapData.fillRect(new openfl.geom.Rectangle(currentX, 0, marvWidth, barHeight), ratingColors['marvelous']);
        
        currentX = centerX;
        bitmapData.fillRect(new openfl.geom.Rectangle(currentX, 0, marvWidth, barHeight), ratingColors['marvelous']);
        currentX += marvWidth;
        bitmapData.fillRect(new openfl.geom.Rectangle(currentX, 0, sickWidth, barHeight), ratingColors['sick']);
        currentX += sickWidth;
        bitmapData.fillRect(new openfl.geom.Rectangle(currentX, 0, goodWidth, barHeight), ratingColors['good']);
        currentX += goodWidth;
        bitmapData.fillRect(new openfl.geom.Rectangle(currentX, 0, badWidth, barHeight), ratingColors['bad']);
        currentX += badWidth;
        bitmapData.fillRect(new openfl.geom.Rectangle(currentX, 0, shitWidth, barHeight), ratingColors['shit']);
        
        timingBar = new FlxSprite().loadGraphic(FlxGraphic.fromBitmapData(bitmapData));
        timingBar.updateHitbox();
        timingBar.x = 0;
        timingBar.y = 20; // 在组内向下偏移一点
        add(timingBar);
    }
    
    function createPointer()
    {
        var style = ClientPrefs.data.pointerType;
        var pointerColor = FlxColor.WHITE;
        
        // unique：自绘像素不能落进 FlxG.bitmap 的同尺寸共享位图，否则会串到别的精灵上
        pointer = new FlxSprite().makeGraphic(16, 20, FlxColor.TRANSPARENT, true);
        
        switch(style)
        {
        case 'inverted': // 倒三角
            FlxSpriteUtil.drawPolygon(pointer, [
                FlxPoint.get(0, 0),
                FlxPoint.get(8, 20),
                FlxPoint.get(16, 0)
            ], pointerColor);
            // 倒三角向下移动更多
            pointer.y = timingBar.y - pointer.height + 6; // 原来是 +2，改为 +6
            
        case 'thick_line': // 粗竖线 I形
            var lineWidth = 6;
            var lineHeight = 20;
            var centerX = Std.int((pointer.width - lineWidth) / 2);
            
            FlxSpriteUtil.drawRect(pointer, centerX, 0, lineWidth, lineHeight, pointerColor);
            FlxSpriteUtil.drawRect(pointer, 0, 0, pointer.width, 3, pointerColor);
            FlxSpriteUtil.drawRect(pointer, 0, lineHeight - 3, pointer.width, 3, pointerColor);
            // 粗竖线向下移动
            pointer.y = timingBar.y - pointer.height + 10; // 原来是 +2，改为 +5

        case 'mini_triangle_below': // 迷你等边正三角，贴在条下方，尖朝上顶住条
            pointer.makeGraphic(MINI_TRI_W, MINI_TRI_H, FlxColor.TRANSPARENT, true);
            FlxSpriteUtil.drawPolygon(pointer, [
                FlxPoint.get(MINI_TRI_W / 2, 0),
                FlxPoint.get(MINI_TRI_W, MINI_TRI_H),
                FlxPoint.get(0, MINI_TRI_H)
            ], pointerColor);
            pointer.y = timingBar.y + barHeight + 6; // 离条留出空隙，+1 时视觉上跟条糊在一起

        case 'mini_triangle_above': // 迷你等边倒三角，贴在条上方，尖朝下顶住条
            pointer.makeGraphic(MINI_TRI_W, MINI_TRI_H, FlxColor.TRANSPARENT, true);
            FlxSpriteUtil.drawPolygon(pointer, [
                FlxPoint.get(0, 0),
                FlxPoint.get(MINI_TRI_W, 0),
                FlxPoint.get(MINI_TRI_W / 2, MINI_TRI_H)
            ], pointerColor);
            pointer.y = timingBar.y - MINI_TRI_H - 1;

        case 'mini_angle_below': // 上面两枚的线条角版本：条下方 /\
            drawMiniAngle(true);
            pointer.y = timingBar.y + barHeight + 5.5; // 比三角少 0.5：画布顶部那 0.7px 是描边余量，补掉后视觉间距一致

        case 'mini_angle_above': // 线条角版本：条上方 \/
            drawMiniAngle(false);
            pointer.y = timingBar.y - MINI_ANGLE_H - 0.5;

        default: // 原三角 (default)
                FlxSpriteUtil.drawPolygon(pointer, [
                    FlxPoint.get(0, 20),
                    FlxPoint.get(8, 0),
                    FlxPoint.get(16, 20)
                ], pointerColor);
                pointer.y = timingBar.y - pointer.height + 2;
        }
        
        pointer.updateHitbox();
        pointer.x = (timingBar.width / 2) - (pointer.width / 2);
        add(pointer);
    }
    
    /**
     * 画"线条角"版迷你指针：一条只描边、不填充的折线。
     * drawPolygon 不闭合路径，正好得到开口的角 —— apexUp=true 是 /\（条下方），false 是 \/（条上方）。
     * 尖角用 MITER 才和填充三角的尖一致；画布已按"描边外扩 + 斜接余量"留白（MINI_ANGLE_PAD）。
     */
    function drawMiniAngle(apexUp:Bool)
    {
        pointer.makeGraphic(MINI_ANGLE_W, MINI_ANGLE_H, FlxColor.TRANSPARENT, true);
        
        var apexY:Float = MINI_ANGLE_PAD;
        var endY:Float = MINI_ANGLE_H - 2;
        if (!apexUp)
        {
            apexY = MINI_ANGLE_H - MINI_ANGLE_PAD;
            endY = 2;
        }
        
        FlxSpriteUtil.drawPolygon(pointer, [
            FlxPoint.get(MINI_ANGLE_PAD, endY),
            FlxPoint.get(MINI_ANGLE_W / 2, apexY),
            FlxPoint.get(MINI_ANGLE_W - MINI_ANGLE_PAD, endY)
        ], FlxColor.TRANSPARENT, {
            thickness: MINI_ANGLE_THICK,
            color: FlxColor.WHITE, // 白色打底，靠 pointer.color 乘出评级色
            jointStyle: JointStyle.MITER
        });
    }
    
    function createMiddleLine()
    {
        middleLine = new FlxSprite().makeGraphic(2, 20, FlxColor.WHITE);
        middleLine.x = (timingBar.width / 2) - 1;
        middleLine.y = timingBar.y - 8;
        add(middleLine);
    }
    
    function createHitBars()
    {
        hitBars = new FlxTypedSpriteGroup<FlxSprite>();
        for (i in 0...20)
        {
            var bar = new FlxSprite().makeGraphic(2, 14, FlxColor.WHITE);
            bar.visible = false;
            hitBars.add(bar);
        }
        add(hitBars);
    }
    
    function createHitNotes()
    {
        hitNotes = new FlxTypedSpriteGroup<FlxSprite>();
        hitNoteTimers = [];
        for (i in 0...maxHitNotes)
        {
            var noteLine = new FlxSprite().makeGraphic(2, 24, FlxColor.WHITE);
            noteLine.updateHitbox(); // <-- 添加这行确保宽高正确
            noteLine.visible = false;
            noteLine.active = false;
            noteLine.alpha = 0;
            hitNotes.add(noteLine);
            hitNoteTimers.push(0);
        }
        add(hitNotes);
    }
    
    /**
     * 在每个评级色块正下方放一个命中计数（左右各一份，同评级左右分开算）。
     * 未开启 hitBarBlockCounter 时什么都不建。
     */
    function createBlockCounters()
    {
        if (!ClientPrefs.data.hitBarBlockCounter) return;
        
        var marvWindow:Float = ClientPrefs.data.marvelousEnabled ? ClientPrefs.data.marvelousWindow : 0;
        var sickWindow:Float = ClientPrefs.data.sickWindow;
        var goodWindow:Float = ClientPrefs.data.goodWindow;
        var badWindow:Float = ClientPrefs.data.badWindow;
        
        var barCenterX:Float = barWidth / 2;
        var pixelsPerMs:Float = barCenterX / maxTiming;
        // 开着 ms 文本时它占着 bar 正下方（约 20px 字高），计数再往下让开
        var textY:Float = ClientPrefs.data.msInErrorBar ? msTextY() + 20 : msTextY() + 1;
        
        // [评级名, 外边界ms, 内边界ms]，外 = 远离中心，内 = 靠近中心
        var zones:Array<Dynamic> = [
            ['shit', 166.0, badWindow],
            ['bad', badWindow, goodWindow],
            ['good', goodWindow, sickWindow],
            ['sick', sickWindow, marvWindow]
        ];
        if (marvWindow > 0) zones.push(['marvelous', marvWindow, 0.0]);
        
        for (zone in zones)
        {
            var name:String = zone[0];
            var outerMs:Float = zone[1];
            var innerMs:Float = zone[2];
            blockHitCounts[name] = [0, 0];
            blockHitTexts[name] = [];
            for (side in 0...2) // 0 = 左半边（早），1 = 右半边（晚）
            {
                var dir:Float = (side == 0) ? -1 : 1;
                var outerX:Float = barCenterX + dir * outerMs * pixelsPerMs;
                var innerX:Float = barCenterX + dir * innerMs * pixelsPerMs;
                var txt:FlxText = new FlxText(Math.min(outerX, innerX), textY, Math.abs(innerX - outerX), '0', 8);
                txt.setFormat(GameFont.resolve('pixel-latin.ttf'), 8, ratingColors[name], CENTER, OUTLINE, FlxColor.BLACK);
                txt.antialiasing = false;
                txt.borderSize = 1;
                txt.wordWrap = false;
                add(txt);
                blockHitTexts[name].push(txt);
            }
        }
    }
    
    function countBlockHit(ms:Float, ratingName:String)
    {
        if (!blockHitCounts.exists(ratingName)) return;
        var sideIdx:Int = ms < 0 ? 0 : 1;
        blockHitCounts[ratingName][sideIdx]++;
        var txt:FlxText = blockHitTexts[ratingName][sideIdx];
        if (txt != null) txt.text = Std.string(blockHitCounts[ratingName][sideIdx]);
    }
    
    function showMsText(ms:Float, xPos:Float, ratingName:String)
    {
        if (ClientPrefs.data.hideHud || !ClientPrefs.data.msInErrorBar) return;
        
        if (currentMsText != null)
        {
            FlxTween.cancelTweensOf(currentMsText);
            if (this.members.contains(currentMsText))
            {
                this.remove(currentMsText);
            }
            currentMsText.destroy();
            currentMsText = null;
        }
        
        currentMsText = new FlxText(0, 0, 0, "", 16);
        currentMsText.antialiasing = ClientPrefs.data.antialiasing;
        currentMsText.setFormat(GameFont.resolve('pixel-latin.ttf'), 16, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
        
        var msTiming:Float = Math.round(Math.abs(ms) * 100) / 100;
        var sign:String = ms >= 0 ? "-" : "+";
        currentMsText.text = sign + msTiming + Language.getPhrase('ms', 'ms');
        currentMsText.updateHitbox();
        
        if (ClientPrefs.data.customColor)
        {
            switch(ratingName.toLowerCase())
            {
                case 'sick': currentMsText.color = ratingColors['sick'];
                case 'good': currentMsText.color = ratingColors['good'];
                case 'bad': currentMsText.color = ratingColors['bad'];
                case 'shit': currentMsText.color = ratingColors['shit'];
                default: currentMsText.color = FlxColor.WHITE;
            }
        }
        currentMsText.x = (timingBar.width / 2) - (currentMsText.width / 2);
        currentMsText.y = msTextY();

        var rate:Float = getRate();
        
        add(currentMsText);
        
        FlxTween.tween(currentMsText, {alpha: 0}, 0.2 / rate, {
            ease: FlxEase.quadOut,
            onComplete: function(tween:FlxTween) {
                if (currentMsText != null && this.members.contains(currentMsText))
                {
                    this.remove(currentMsText);
                    currentMsText.destroy();
                    currentMsText = null;
                }
            },
            startDelay: getBeatCrochet() * 0.004 / rate
        });
    }
    
    function getRatingName(ms:Float):String
    {
        var absMs = Math.abs(ms);
        if (ClientPrefs.data.marvelousEnabled && absMs <= ClientPrefs.data.marvelousWindow)
            return 'marvelous';
        else if (absMs <= ClientPrefs.data.sickWindow)
            return 'sick';
        else if (absMs <= ClientPrefs.data.goodWindow)
            return 'good';
        else if (absMs <= ClientPrefs.data.badWindow)
            return 'bad';
        else
            return 'shit';
    }
    
    public function addHitNote(ms:Float, noteDirection:Int = 0)
    {
        var centerX = timingBar.x + timingBar.width / 2;
        var halfBar = timingBar.width / 2;
        var percent = ms / maxTiming;
        percent = FlxMath.bound(percent, -1, 1);
        var xPos = centerX + percent * halfBar;
        
        var absMs = Math.abs(ms);
        var color:FlxColor;
        var ratingName = getRatingName(ms);
        
        if (ClientPrefs.data.marvelousEnabled && absMs <= ClientPrefs.data.marvelousWindow)
            color = ratingColors['marvelous'];
        else if (absMs <= ClientPrefs.data.sickWindow)
            color = ratingColors['sick'];
        else if (absMs <= ClientPrefs.data.goodWindow)
            color = ratingColors['good'];
        else if (absMs <= ClientPrefs.data.badWindow)
            color = ratingColors['bad'];
        else
            color = ratingColors['shit'];
        
        if (noteDirection != 0)
        {
            if (noteDirection < 0)
                color = color.getLightened(0.2);
            else if (noteDirection > 0)
            {
                var rgb = color.rgb;
                var r = (rgb >> 16) & 0xFF;
                var g = (rgb >> 8) & 0xFF;
                var b = rgb & 0xFF;
                r = Std.int(Math.min(255, r * 1.2));
                color = FlxColor.fromRGB(r, g, b);
            }
        }
        
        var foundSlot = false;
        for (i in 0...maxHitNotes)
        {
            if (hitNoteTimers[i] <= 0)
            {
                var noteLine = hitNotes.members[i];
                if (noteLine != null)
                {
                    // 修正：xPos 已经是相对于 timingBar 左边缘的位置，直接使用
                    // 但要确保竖线居中于 xPos
                    noteLine.x = xPos - (noteLine.width / 2);
                    noteLine.y = timingBar.y - 15;
                    noteLine.color = color;
                    noteLine.alpha = 0.9;
                    noteLine.visible = true;
                    noteLine.active = true;
                    hitNoteTimers[i] = hitNoteDuration;
                    foundSlot = true;
                    break;
                }
            }
        }
        
        if (!foundSlot)
        {
            var oldestIndex = 0;
            var oldestTime = hitNoteTimers[0];
            for (i in 1...maxHitNotes)
            {
                if (hitNoteTimers[i] < oldestTime)
                {
                    oldestTime = hitNoteTimers[i];
                    oldestIndex = i;
                }
            }
            var noteLine = hitNotes.members[oldestIndex];
            if (noteLine != null)
            {
                noteLine.x = xPos - (noteLine.width / 2);
                noteLine.y = timingBar.y - 15;
                noteLine.color = color;
                noteLine.alpha = 0.9;
                noteLine.visible = true;
                noteLine.active = true;
                hitNoteTimers[oldestIndex] = hitNoteDuration;
            }
        }
        
        showMsText(ms, xPos, ratingName);
        this.alpha = 0.9;
    }
    
    public function clearHitNotes()
    {
        for (i in 0...maxHitNotes)
        {
            var noteLine = hitNotes.members[i];
            if (noteLine != null)
            {
                noteLine.visible = false;
                noteLine.active = false;
                noteLine.alpha = 0;
            }
            hitNoteTimers[i] = 0;
        }
        
        if (currentMsText != null)
        {
            FlxTween.cancelTweensOf(currentMsText);
            if (this.members.contains(currentMsText))
            {
                this.remove(currentMsText);
            }
            currentMsText.destroy();
            currentMsText = null;
        }
    }
    
    public function registerHit(ms:Float, noteDirection:Int = 0)
    {
        currentMS = ms;
        targetMS = ms;
        returnTimer = 2.0;
        shouldReturn = false;
        returning = false;
        addHitMarker(ms);
        addHitNote(ms, noteDirection);
        countBlockHit(ms, getRatingName(ms));
        updatePointerColor();
        this.alpha = 0.9;
    }
    
    function calculatePointerX(ms:Float):Float
    {
        var centerX = timingBar.x + timingBar.width / 2;   // 基于 timingBar 的实际左边缘
        var halfBar = timingBar.width / 2;
        if (ms == 0) return centerX - pointer.width / 2;
        var percent = ms / maxTiming;
        percent = FlxMath.bound(percent, -1, 1);
        return centerX + percent * halfBar - pointer.width / 2;
    }
    
    function updatePointerColor()
    {
        var absMs = Math.abs(currentMS);
        if (ClientPrefs.data.marvelousEnabled && absMs <= ClientPrefs.data.marvelousWindow)
            pointer.color = ratingColors['marvelous'];
        else if (absMs <= ClientPrefs.data.sickWindow)
            pointer.color = ratingColors['sick'];
        else if (absMs <= ClientPrefs.data.goodWindow)
            pointer.color = ratingColors['good'];
        else if (absMs <= ClientPrefs.data.badWindow)
            pointer.color = ratingColors['bad'];
        else
            pointer.color = ratingColors['shit'];
    }
    
    function addHitMarker(ms:Float)
    {
        var bar = hitBars.recycle();
        if (bar == null) return;
        var centerX = timingBar.x + timingBar.width / 2;
        var halfBar = timingBar.width / 2;
        var percent = ms / maxTiming;
        percent = FlxMath.bound(percent, -1, 1);
        var xPos = centerX + percent * halfBar - bar.width / 2;
        bar.setPosition(xPos, timingBar.y - 12);
        var absMs = Math.abs(ms);
        var color:FlxColor;
        if (ClientPrefs.data.marvelousEnabled && absMs <= ClientPrefs.data.marvelousWindow)
            color = ratingColors['marvelous'];
        else if (absMs <= ClientPrefs.data.sickWindow)
            color = ratingColors['sick'];
        else if (absMs <= ClientPrefs.data.goodWindow)
            color = ratingColors['good'];
        else if (absMs <= ClientPrefs.data.badWindow)
            color = ratingColors['bad'];
        else
            color = ratingColors['shit'];
        bar.color = color;
        bar.alpha = 0.8;
        bar.visible = true;
        FlxTween.tween(bar, {alpha: 0}, 1, {
            onComplete: function(twn:FlxTween) {
                bar.visible = false;
                bar.kill();
            }
        });
    }
    
    public function registerMiss(noteDirection:Int = 0)
    {
        var bar = hitBars.recycle();
        if (bar == null) return;
        var centerX = timingBar.width / 2;
        var halfBar = timingBar.width / 2;
        var xPos = centerX + halfBar - (bar.width / 2);
        bar.setPosition(xPos, timingBar.y - 12);
        bar.color = FlxColor.GRAY;
        bar.alpha = 0.8;
        bar.visible = true;
        FlxTween.tween(bar, {alpha: 0}, 1, {
            onComplete: function(twn:FlxTween) {
                bar.visible = false;
                bar.kill();
            }
        });
        addHitNote(maxTiming, noteDirection);
        this.alpha = 0.9;
    }
    
    override function update(elapsed:Float)
    {
        super.update(elapsed);
        
        if (targetMS != 0 && !returning)
        {
            returnTimer -= elapsed;
            if (returnTimer <= 0)
            {
                shouldReturn = true;
                returning = true;
            }
        }
        
        if (shouldReturn && returning)
        {
            targetMS = FlxMath.lerp(targetMS, 0, 0.1);
            currentMS = targetMS;
            if (Math.abs(targetMS) < 0.5)
            {
                targetMS = 0;
                currentMS = 0;
                shouldReturn = false;
                returning = false;
            }
            updatePointerColor();
        }
        
        var targetX = calculatePointerX(targetMS);
        pointer.x = FlxMath.lerp(pointer.x, targetX, 0.3);
        
        for (i in 0...maxHitNotes)
        {
            if (hitNoteTimers[i] > 0)
            {
                hitNoteTimers[i] -= elapsed;
                var noteLine = hitNotes.members[i];
                if (noteLine != null && noteLine.visible)
                {
                    if (hitNoteTimers[i] < 0.5)
                        noteLine.alpha = FlxMath.lerp(0, 0.9, hitNoteTimers[i] / 0.5);
                    if (hitNoteTimers[i] <= 0)
                    {
                        noteLine.visible = false;
                        noteLine.active = false;
                        noteLine.alpha = 0;
                        hitNoteTimers[i] = 0;
                    }
                }
            }
        }
        
        if (alpha > 0.5)
            alpha -= 0.3 * elapsed;
    }
    
    public function resetAll()
    {
        currentMS = 0;
        targetMS = 0;
        returnTimer = 0;
        shouldReturn = false;
        returning = false;
        pointer.x = (timingBar.width / 2) - (pointer.width / 2);
        pointer.color = FlxColor.WHITE;
        for (bar in hitBars)
        {
            bar.visible = false;
            bar.kill();
        }
        clearHitNotes();
        for (name in blockHitCounts.keys())
        {
            blockHitCounts[name][0] = 0;
            blockHitCounts[name][1] = 0;
            var texts:Array<FlxText> = blockHitTexts[name];
            if (texts != null)
            {
                for (txt in texts)
                    if (txt != null) txt.text = '0';
            }
        }
        this.alpha = 0.7;
    }
}