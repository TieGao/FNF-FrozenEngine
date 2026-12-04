package objects;

import flixel.text.FlxText;
import flixel.FlxG;
import flixel.util.FlxColor;
import states.PlayState;
import states.MainMenuState;

class SongInfoText extends FlxText {
    public var state:PlayState;

    public function new(state:PlayState) {
        super(2, FlxG.height, 0, "", 15);
        this.state = state;
        this.setFormat(GameFont.resolve("vcr.ttf"), 15, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
        this.scrollFactor.set();
        this.borderSize = 1;
        this.visible = !ClientPrefs.data.hideHud && ClientPrefs.data.songText;
        state.uiGroup.add(this);
        refresh();
    }

        public function refresh():Void {
        var version:String = MainMenuState.frozenEngineVersion;
        var playtime:Float = ClientPrefs.data.totalPlaytime;
        
        // 构建显示文本
        var textParts:Array<String> = [];
        var songPart:String = PlayState.SONG.song;
        
        // 根据设置决定是否添加难度（使用 " - " 连接）
        if (ClientPrefs.data.showDifficulty) {
            // 本文本固定走 GameFont.resolve("vcr.ttf")：字体不跟随语言时这份 ttf 没有 CJK 字形，
            // 硬上译文难度名只会显示成方块 → 回退 Difficulty.list 里的英文原名。
            songPart += ' - ' + Difficulty.getString(null, GameFont.followsLanguage());
        }
        textParts.push(songPart);
        
        // 根据设置决定是否显示引擎版本（使用 "FE - " 前缀）
        if (ClientPrefs.data.showEngineVer) {
            textParts.push('FE $version');
        }
        
        // 用 ' | ' 连接所有部分
        this.text = textParts.join(' | ');
        
        this.y = FlxG.height - 18; // keep near bottom by default
        this.borderSize = 1;
        this.antialiasing = ClientPrefs.data.antialiasing;
        if (ClientPrefs.data.downScroll) this.y = - FlxG.height + 18;
        if (ClientPrefs.data.customColor) {
            this.color = FlxColor.fromRGB(state.dad.healthColorArray[0], state.dad.healthColorArray[1], state.dad.healthColorArray[2]);
        }
    }
}