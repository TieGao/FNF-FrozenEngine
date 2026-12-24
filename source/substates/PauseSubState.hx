package substates;

import backend.WeekData;
import backend.WeekReplay;
import backend.Highscore;
import backend.Song;
import backend.SongCredits;

import flixel.util.FlxStringUtil;
import flixel.addons.display.FlxBackdrop;
import flixel.addons.display.FlxGridOverlay;

import states.StoryMenuState;
import states.FreeplayState;
import states.OldFreeplayState;
import options.psychoptions.PsychOptionsState;
import options.keoptions.KEOptionsMenu;

class PauseSubState extends MusicBeatSubstate
{
	var grpMenuShit:FlxTypedGroup<Alphabet>;

	var menuItems:Array<String> = [];
	var menuItemsOG:Array<String> = ['Resume', 'Restart Song','Change Difficulty', 'Options', 'Exit to menu'];
	var difficultyChoices = [];
	var curSelected:Int = 0;

	public var pauseMusic:FlxSound;
	var practiceText:FlxText;
	var skipTimeText:FlxText;
	var skipTimeTracker:Alphabet;
	var curTime:Float = Math.max(0, Conductor.songPosition);

	var missingTextBG:FlxSprite;
	var missingText:FlxText;

	public static var songName:String = null;
	
	// 鼠标控制变量
	private var mouseOverItem:Int = -1;
	private var lastMousePos:FlxPoint;
	private var allowMouse:Bool = true;
	
	// 点击判定区域偏移量（可调试）
	// 正数向下/向右偏移，负数向上/向左偏移
	private var clickHitboxOffsetX:Float = 0;   // 水平偏移（如果需要）
	private var clickHitboxOffsetY:Float = 0;  // 垂直偏移

	override function create()
	{
		if(Difficulty.list.length < 2) menuItemsOG.remove('Change Difficulty');
		if(PlayState.chartingMode)
		{
			menuItemsOG.insert(2, 'Leave Charting Mode');
			var num:Int = 0;
			if(!PlayState.instance.startingSong)
			{
				num = 1;
				menuItemsOG.insert(3, 'Skip Time');
			}
			menuItemsOG.insert(3 + num, 'End Song');
			menuItemsOG.insert(4 + num, 'Toggle Practice Mode');
			menuItemsOG.insert(5 + num, 'Toggle Botplay');
		} else if(PlayState.instance.practiceMode && !PlayState.instance.startingSong)
			menuItemsOG.insert(3, 'Skip Time');
		menuItems = menuItemsOG;

		for (i in 0...Difficulty.list.length) {
			var diff:String = Difficulty.getString(i);
			difficultyChoices.push(diff);
		}
		difficultyChoices.push('BACK');

		var pauseSong:String = getPauseSong();
		if(pauseSong != null) {
			pauseMusic = FlxG.sound.create(Paths.music(pauseSong)).setup(0, true);  // volume=0, looped=true
			pauseMusic.play(false, FlxG.random.int(0, Std.int(pauseMusic.length / 2)));
		} else {
			pauseMusic = null;  // 无暂停曲占位；原 load(null) 本就返回 null，后续使用处均有 null 守卫
		}

		if(ClientPrefs.data.coolBackdrop)
		{
			var grid:FlxBackdrop = new FlxBackdrop(FlxGridOverlay.createGrid(80, 80, 160, 160, true, 0x33FFFFFF, 0x0));
			grid.velocity.set(40, 40);
			grid.alpha = 0;
			FlxTween.tween(grid, {alpha: 1}, 0.5, {ease: FlxEase.quadOut});
			add(grid);
		}

		var bg:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		bg.scale.set(FlxG.width, FlxG.height);
		bg.updateHitbox();
		bg.alpha = 0;
		bg.scrollFactor.set();
		add(bg);

		var levelInfo:FlxText = new FlxText(20, 15, 0, PlayState.SONG.song, 32);
		levelInfo.antialiasing = ClientPrefs.data.antialiasing;
		levelInfo.scrollFactor.set();
		levelInfo.setFormat(Paths.font("vcr.ttf"), 32);
		levelInfo.updateHitbox();
		add(levelInfo);

		var levelDifficulty:FlxText = new FlxText(20, 15 + 32, 0, Difficulty.getString().toUpperCase(), 32);
		levelDifficulty.antialiasing = ClientPrefs.data.antialiasing;
		levelDifficulty.scrollFactor.set();
		levelDifficulty.setFormat(Paths.font('vcr.ttf'), 32);
		levelDifficulty.updateHitbox();
		add(levelDifficulty);

		var blueballedTxt:FlxText = new FlxText(20, 15 + 64, 0, Language.getPhrase("blueballed", "Blueballed: {1}", [PlayState.deathCounter]), 32);
		blueballedTxt.antialiasing = ClientPrefs.data.antialiasing;
		blueballedTxt.scrollFactor.set();
		blueballedTxt.setFormat(Paths.font('vcr.ttf'), 32);
		blueballedTxt.updateHitbox();
		add(blueballedTxt);

		// 曲师 / 谱师：走 SongCredits 统一优先级链（metadata > songMeta.json > 谱面内嵌 > week 元组）。
		var credits = SongCredits.forPlayState();
		var creditArtist:String = SongCredits.getArtist(credits);
		var creditCharter:String = SongCredits.getCharter(credits);

		var artistText:FlxText = new FlxText(20, 15 + 92, 0,
			(creditArtist != null && creditArtist.length > 0) ? Language.getPhrase('pause_artist', 'Artist: {1}', [creditArtist]) : '', 24);
		artistText.antialiasing = ClientPrefs.data.antialiasing;
		artistText.scrollFactor.set();
		artistText.setFormat(Paths.font('vcr.ttf'), 24);
		artistText.updateHitbox();
		add(artistText);

		var charterText:FlxText = new FlxText(20, 15 + 120, 0,
			(creditCharter != null && creditCharter.length > 0) ? Language.getPhrase('pause_charter', 'Charter: {1}', [creditCharter]) : '', 24);
		charterText.antialiasing = ClientPrefs.data.antialiasing;
		charterText.scrollFactor.set();
		charterText.setFormat(Paths.font('vcr.ttf'), 24);
		charterText.updateHitbox();
		add(charterText);

		practiceText = new FlxText(20, 15 + 152, 0, Language.getPhrase("Practice Mode").toUpperCase(), 32);
		practiceText.antialiasing = ClientPrefs.data.antialiasing;
		practiceText.scrollFactor.set();
		practiceText.setFormat(Paths.font('vcr.ttf'), 32);
		practiceText.x = FlxG.width - (practiceText.width + 20);
		practiceText.updateHitbox();
		practiceText.visible = PlayState.instance.practiceMode;
		add(practiceText);

		var chartingText:FlxText = new FlxText(20, 15 + 101, 0, Language.getPhrase("Charting Mode").toUpperCase(), 32);
		chartingText.antialiasing = ClientPrefs.data.antialiasing;
		chartingText.scrollFactor.set();
		chartingText.setFormat(Paths.font('vcr.ttf'), 32);
		chartingText.x = FlxG.width - (chartingText.width + 20);
		chartingText.y = FlxG.height - (chartingText.height + 20);
		chartingText.updateHitbox();
		chartingText.visible = PlayState.chartingMode;
		add(chartingText);

		blueballedTxt.alpha = 0;
		levelDifficulty.alpha = 0;
		levelInfo.alpha = 0;
		artistText.alpha = 0;
		charterText.alpha = 0;

		levelInfo.x = FlxG.width - (levelInfo.width + 20);
		levelDifficulty.x = FlxG.width - (levelDifficulty.width + 20);
		blueballedTxt.x = FlxG.width - (blueballedTxt.width + 20);
		artistText.x = FlxG.width - (artistText.width + 20);
		charterText.x = FlxG.width - (charterText.width + 20);

		FlxTween.tween(bg, {alpha: 0.6}, 0.4, {ease: FlxEase.quartInOut});
		FlxTween.tween(levelInfo, {alpha: 1, y: 20}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.3});
		FlxTween.tween(levelDifficulty, {alpha: 1, y: levelDifficulty.y + 5}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.5});
		FlxTween.tween(blueballedTxt, {alpha: 1, y: blueballedTxt.y + 5}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.7});
		FlxTween.tween(artistText, {alpha: 1, y: artistText.y + 5}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.8});
		FlxTween.tween(charterText, {alpha: 1, y: charterText.y + 5}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.9});

		grpMenuShit = new FlxTypedGroup<Alphabet>();
		add(grpMenuShit);

		missingTextBG = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		missingTextBG.scale.set(FlxG.width, FlxG.height);
		missingTextBG.updateHitbox();
		missingTextBG.alpha = 0.6;
		missingTextBG.visible = false;
		add(missingTextBG);
		
		missingText = new FlxText(50, 0, FlxG.width - 100, '', 24);
		missingText.antialiasing = ClientPrefs.data.antialiasing;
		missingText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		missingText.scrollFactor.set();
		missingText.visible = false;
		add(missingText);

		regenMenu();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
		
		// 初始化鼠标
		FlxG.mouse.visible = true;
		lastMousePos = FlxPoint.get();

		super.create();
	}
	
	function getPauseSong()
	{
		var formattedSongName:String = (songName != null ? Paths.formatToSongPath(songName) : '');
		var formattedPauseMusic:String = Paths.formatToSongPath(ClientPrefs.data.pauseMusic);
		if(formattedSongName == 'none' || (formattedSongName != 'none' && formattedPauseMusic == 'none')) return null;

		return (formattedSongName != '') ? formattedSongName : formattedPauseMusic;
	}

	var holdTime:Float = 0;
	var cantUnpause:Float = 0.1;
	
	override function update(elapsed:Float)
	{
		cantUnpause -= elapsed;
		if (pauseMusic != null && pauseMusic.volume < 0.5)
			pauseMusic.volume += 0.01 * elapsed;

		// ===== 鼠标控制开始 =====
		
		// 检测鼠标移动，启用鼠标模式并更新悬停
		if (FlxG.mouse.deltaViewX != 0 || FlxG.mouse.deltaViewY != 0)
		{
			allowMouse = true;
			updateMouseOver();
		}
		
		// 右键直接返回游戏
		if (FlxG.mouse.justPressedRight)
		{
			close();
			return;
		}
		
		// 滚轮选择（鼠标模式下）
		if (allowMouse && FlxG.mouse.wheel != 0)
		{
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.2);
			changeSelection(-Std.int(FlxG.mouse.wheel));
		}
		
		// 左键点击处理
		if (allowMouse && FlxG.mouse.justPressed)
		{
			handleMouseClick();
		}
		
		// Skip Time的特殊鼠标控制（拖拽调节）
		if (allowMouse && menuItems[curSelected] == 'Skip Time' && skipTimeTracker != null)
		{
			// 检查是否悬停在Skip Time文字上（应用偏移量）
			var originalX:Float = skipTimeTracker.x;
			var originalY:Float = skipTimeTracker.y;
			skipTimeTracker.x += clickHitboxOffsetX;
			skipTimeTracker.y += clickHitboxOffsetY;
			var overlaps:Bool = FlxG.mouse.overlaps(skipTimeTracker, cameras[0]);
			skipTimeTracker.x = originalX;
			skipTimeTracker.y = originalY;
			
			if (overlaps)
			{
				// 鼠标拖动
				if (FlxG.mouse.pressed)
				{
					var dragSpeed:Float = (FlxG.mouse.deltaViewX + FlxG.mouse.deltaViewY) * 10;
					if (Math.abs(dragSpeed) > 0.5)
					{
						curTime += dragSpeed * 100;
						if(curTime >= FlxG.sound.music.length) curTime = 0;
						else if(curTime < 0) curTime = FlxG.sound.music.length - 1000;
						updateSkipTimeText();
					}
				}
				
				// 滚轮微调（如果已经悬停在Skip Time上）
				if (FlxG.mouse.wheel != 0)
				{
					curTime += FlxG.mouse.wheel * 1000;
					if(curTime >= FlxG.sound.music.length) curTime = 0;
					else if(curTime < 0) curTime = FlxG.sound.music.length - 1000;
					updateSkipTimeText();
				}
			}
		}
		
		// ===== 鼠标控制结束 =====

		super.update(elapsed);

		if(controls.BACK)
		{
			close();
			return;
		}

		if(FlxG.keys.justPressed.F5)
		{
			FlxTransitionableState.skipNextTransIn = true;
			FlxTransitionableState.skipNextTransOut = true;
			PlayState.nextReloadAll = true;
			MusicBeatState.resetState();
		}

		// 内存快照：把 GC 四口径 / RSS / 贴图记账写到 logs/memory-*.txt（只读，不动任何缓存）
		if(FlxG.keys.justPressed.F9)
			backend.MemoryStats.dumpReport();

		updateSkipTextStuff();
		
		// 键盘控制（会禁用鼠标模式）
		if (controls.UI_UP_P)
		{
			changeSelection(-1);
			updateItemAlpha();
		}
		if (controls.UI_DOWN_P)
		{
			changeSelection(1);
			updateItemAlpha();
		}

		var daSelected:String = menuItems[curSelected];
		switch (daSelected)
		{
			case 'Skip Time':
				if (controls.UI_LEFT_P)
				{
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
					curTime -= 1000;
					holdTime = 0;
				}
				if (controls.UI_RIGHT_P)
				{
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
					curTime += 1000;
					holdTime = 0;
				}

				if(controls.UI_LEFT || controls.UI_RIGHT)
				{
					holdTime += elapsed;
					if(holdTime > 0.5)
					{
						curTime += 45000 * elapsed * (controls.UI_LEFT ? -1 : 1);
					}

					if(curTime >= FlxG.sound.music.length) curTime -= FlxG.sound.music.length;
					else if(curTime < 0) curTime += FlxG.sound.music.length;
					updateSkipTimeText();
				}
		}

		if (controls.ACCEPT && (cantUnpause <= 0 || !controls.controllerMode))
		{
			selectCurrentOption();
		}
	}
	
	// 更新鼠标悬停检测（应用偏移量）
	function updateMouseOver()
	{	
		var newMouseOver:Int = -1;
		for (i in 0...grpMenuShit.members.length)
		{
			var item = grpMenuShit.members[i];
			if (item != null && item.visible)
			{
				// 应用偏移量检测悬停
				var originalX:Float = item.x;
				var originalY:Float = item.y;
				item.x += clickHitboxOffsetX;
				item.y += clickHitboxOffsetY;
				var overlaps:Bool = FlxG.mouse.overlaps(item, cameras[0]);
				item.x = originalX;
				item.y = originalY;
				
				if (overlaps)
				{
					newMouseOver = i;
					break;
				}
			}
		}
		
		// 如果悬停项改变，更新透明度显示
		if (newMouseOver != mouseOverItem)
		{
			mouseOverItem = newMouseOver;
			updateItemAlpha();
		}
	}
	
	// 处理鼠标点击
	function handleMouseClick()
	{
		if (mouseOverItem == -1) return; // 没点到任何选项
		
		if (mouseOverItem != curSelected)
		{
			// 点击其他选项：切换到该选项
			changeSelection(mouseOverItem - curSelected);
		}
		else
		{
			// 点击当前选中的选项：执行操作
			selectCurrentOption();
		}
	}
	
	// 更新所有选项的透明度
	function updateItemAlpha()
	{
		for (num => item in grpMenuShit.members)
		{
			if (item == null) continue;
			
			// 默认透明度
			item.alpha = 0.6;
			item.color = FlxColor.WHITE; // 恢复默认颜色
			
			// 选中的选项完全不透明
			if (num == curSelected)
			{
				item.alpha = 1.0;
			}
			// 悬停的选项半高亮（如果不是选中的话）并变黄色
			else if (allowMouse && num == mouseOverItem)
			{
				item.alpha = 0.9;
				item.color = 0xFFFFFF00; // 黄色
			}
		}
	}

	// 执行当前选中的选项
	function selectCurrentOption()
	{
		var daSelected:String = menuItems[curSelected];
		
		if (menuItems == difficultyChoices)
		{
			var songLowercase:String = Paths.formatToSongPath(PlayState.SONG.song);
			var poop:String = Highscore.formatSong(songLowercase, curSelected);
			try
			{
				if(menuItems.length - 1 != curSelected && difficultyChoices.contains(daSelected))
				{
					Song.loadFromJson(poop, songLowercase);
					PlayState.storyDifficulty = curSelected;
					MusicBeatState.resetState();
					FlxG.sound.music.volume = 0;
					PlayState.changedDifficulty = true;
					PlayState.chartingMode = false;
					return;
				}
			}
			catch(e:haxe.Exception)
			{
				trace('ERROR! ${e.message}');

				var errorStr:String = e.message;
				if(errorStr.startsWith('[lime.utils.Assets] ERROR:')) errorStr = 'Missing file: ' + errorStr.substring(errorStr.indexOf(songLowercase), errorStr.length-1);
				else errorStr += '\n\n' + e.stack;

				missingText.text = 'ERROR WHILE LOADING CHART:\n$errorStr';
				missingText.screenCenter(Y);
				missingText.visible = true;
				missingTextBG.visible = true;
				FlxG.sound.play(Paths.sound('cancelMenu'));

				return;
			}

			menuItems = menuItemsOG;
			regenMenu();
			return;
		}

		switch (daSelected)
		{
			case "Resume":
				close();
			case 'Change Difficulty':
				menuItems = difficultyChoices;
				deleteSkipTimeText();
				regenMenu();
			case 'Toggle Practice Mode':
				PlayState.instance.practiceMode = !PlayState.instance.practiceMode;
				PlayState.changedDifficulty = true;
				practiceText.visible = PlayState.instance.practiceMode;
			case "Restart Song":
				restartSong();
			case "Leave Charting Mode":
				restartSong();
				PlayState.chartingMode = false;
			case 'Skip Time':
				if(curTime < Conductor.songPosition)
				{
					PlayState.startOnTime = curTime;
					restartSong(true);
				}
				else
				{
					if (curTime != Conductor.songPosition)
					{
						PlayState.instance.clearNotesBefore(curTime);
						PlayState.instance.setSongTime(curTime);
					}
					close();
				}
			case 'End Song':
				close();
				PlayState.instance.notes.clear();
				if (PlayState.instance.sustainLayer != null) PlayState.instance.sustainLayer.clear();
				PlayState.instance.unspawnNotes = [];
				PlayState.instance.finishSong(true);
			case 'Toggle Botplay':
				PlayState.instance.cpuControlled = !PlayState.instance.cpuControlled;
				PlayState.changedDifficulty = true;
				PlayState.instance.botplayTxt.visible = PlayState.instance.cpuControlled;
				PlayState.instance.botplayTxt.alpha = 1;
				PlayState.instance.botplaySine = 0;
			case 'Options':
				PlayState.instance.paused = true;
				PlayState.instance.vocals.volume = 0;
				PlayState.instance.canResync = false;
				var optionType:String = ClientPrefs.getOptionType();
				if (optionType == 'new')
				{ 
					MusicBeatState.switchState(new options.OptionsState());
					options.OptionsState.stateType = 2;
				}
				else if (optionType == 'ke') MusicBeatState.switchState(new KEOptionsMenu());
				else MusicBeatState.switchState(new PsychOptionsState());
				if(ClientPrefs.data.pauseMusic != 'None')
				{
					if (songName != null && Paths.formatToSongPath(songName) != 'none')
						FlxG.sound.playMusic(Paths.music(Paths.formatToSongPath(songName)), pauseMusic.volume);
					else
					FlxG.sound.playMusic(Paths.music(Paths.formatToSongPath(ClientPrefs.data.pauseMusic)), pauseMusic.volume);
					FlxTween.tween(FlxG.sound.music, {volume: 1}, 0.8);
					FlxG.sound.music.time = pauseMusic.time;
					pauseMusic.looped = true;  
				}
				PsychOptionsState.onPlayState = true;
				KEOptionsMenu.onPlayState = true;
			case "Exit to menu":
				#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end
				PlayState.deathCounter = 0;
				PlayState.seenCutscene = false;

				PlayState.instance.canResync = false;
				PlayState.inReplay = false;
				PlayState.loadRep = false;
				var wasWeekReplay:Bool = WeekReplay.isActive();
				WeekReplay.abort();
				Mods.loadTopMod();
				if(PlayState.isStoryMode || wasWeekReplay)
					MusicBeatState.switchState(new StoryMenuState());
				else if(!ClientPrefs.data.oldFreeplay) MusicBeatState.switchState(new FreeplayState());
				else MusicBeatState.switchState(new OldFreeplayState());

				FlxG.sound.playMusic(Paths.music('freakyMenu'));
				PlayState.changedDifficulty = false;
				PlayState.chartingMode = false;
				FlxG.camera.followLerp = 0;
		}
	}

	function deleteSkipTimeText()
	{
		if(skipTimeText != null)
		{
			skipTimeText.kill();
			remove(skipTimeText);
			skipTimeText.destroy();
		}
		skipTimeText = null;
		skipTimeTracker = null;
	}

	public static function restartSong(noTrans:Bool = false)
	{
		// 回放中重开：把当前回放重新挂回 pendingReplay。
		// 否则 resetState() 之后会变成手动游玩，播完还会写真实分数。
		if (PlayState.inReplay && PlayState.replayFileName != null && PlayState.replayFileName.length > 0)
			PlayState.pendingReplay = backend.Replay.LoadReplay(PlayState.replayFileName);

		PlayState.instance.paused = true;
		FlxG.sound.music.volume = 0;
		PlayState.instance.vocals.volume = 0;

		if(noTrans)
		{
			FlxTransitionableState.skipNextTransIn = true;
			FlxTransitionableState.skipNextTransOut = true;
		}
		MusicBeatState.resetState();
	}

	override function destroy()
	{
		if (pauseMusic != null) pauseMusic.destroy();
		if (lastMousePos != null) lastMousePos.put();
		FlxG.mouse.visible = false;
		super.destroy();
	}

	function changeSelection(change:Int = 0):Void
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, menuItems.length - 1);
		
		// 更新targetY
		for (num => item in grpMenuShit.members)
		{
			item.targetY = num - curSelected;
		}
		
		// 更新透明度
		updateItemAlpha();
		
		// 如果选中了Skip Time，更新curTime
		if (grpMenuShit.members[curSelected] == skipTimeTracker)
		{
			curTime = Math.max(0, Conductor.songPosition);
			updateSkipTimeText();
		}
		
		missingText.visible = false;
		missingTextBG.visible = false;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
	}

	function regenMenu():Void {
		for (i in 0...grpMenuShit.members.length)
		{
			var obj:Alphabet = grpMenuShit.members[0];
			obj.kill();
			grpMenuShit.remove(obj, true);
			obj.destroy();
		}

		for (num => str in menuItems) {
			var item = new Alphabet(90, 320, Language.getPhrase('pause_$str', str), true);
			item.isMenuItem = true;
			item.targetY = num;
			grpMenuShit.add(item);

			if(str == 'Skip Time')
			{
				skipTimeText = new FlxText(0, 0, 0, '', 64);
				skipTimeText.antialiasing = ClientPrefs.data.antialiasing;
				skipTimeText.setFormat(Paths.font("vcr.ttf"), 64, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
				skipTimeText.scrollFactor.set();
				skipTimeText.borderSize = 2;
				skipTimeTracker = item;
				add(skipTimeText);

				updateSkipTextStuff();
				updateSkipTimeText();
			}
		}
		curSelected = 0;
		changeSelection();
	}
	
	function updateSkipTextStuff()
	{
		if(skipTimeText == null || skipTimeTracker == null) return;

		skipTimeText.x = skipTimeTracker.x + skipTimeTracker.width + 60;
		skipTimeText.y = skipTimeTracker.y;
		skipTimeText.visible = (skipTimeTracker.alpha >= 1);
	}

	function updateSkipTimeText()
	{
		if(skipTimeText != null)
			skipTimeText.text = FlxStringUtil.formatTime(Math.max(0, Math.floor(curTime / 1000)), false) + ' / ' + FlxStringUtil.formatTime(Math.max(0, Math.floor(FlxG.sound.music.length / 1000)), false);
	}
}