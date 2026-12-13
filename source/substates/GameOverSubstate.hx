package substates;

import objects.Character;
import flixel.FlxObject;
import flixel.math.FlxPoint;

import backend.WeekReplay;
import states.StoryMenuState;
import states.OldFreeplayState;
import states.FreeplayState;

class GameOverSubstate extends MusicBeatSubstate
{
	public var boyfriend:Character;
	var camFollow:FlxObject;

	var stagePostfix:String = "";

	public static var characterName:String = 'bf-dead';
	public static var deathSoundName:String = 'fnf_loss_sfx';
	public static var loopSoundName:String = 'gameOver';
	public static var endSoundName:String = 'gameOverEnd';
	public static var deathDelay:Float = 0;

	/**
	 * 死亡镜头微调（像素）：正数 = 镜头往右 / 往下移。
	 * 角色的 camera_position 已经按 PlayState.moveCamera 的约定算进去了，这里只做最后的目测微调。
	 */
	public static var deathCamOffsetX:Float = 0;
	public static var deathCamOffsetY:Float = 0;

	/**
	 * nene 扔刀相对「她自己的可视包围盒」的微调（像素）：正数 = 往右 / 往下。
	 * 底边默认贴 nene 的脚、左边缘贴她的内容中心（与 weekend1 那套构图一致）；实机要挪就改这里。
	 */
	public static var neneKnifeOffset:Array<Float> = [0, 0];

	public static var instance:GameOverSubstate;
	public function new(?playStateBoyfriend:Character = null)
	{
		if(playStateBoyfriend != null && playStateBoyfriend.curCharacter == characterName) //Avoids spawning a second boyfriend cuz animate atlas is laggy
		{
			this.boyfriend = playStateBoyfriend;
		}
		super();
	}

	public static function resetVariables() {
		characterName = 'bf-dead';
		deathSoundName = 'fnf_loss_sfx';
		loopSoundName = 'gameOver';
		endSoundName = 'gameOverEnd';
		deathDelay = 0;

		var _song = PlayState.SONG;
		if(_song != null)
		{
			if(_song.gameOverChar != null && _song.gameOverChar.trim().length > 0) characterName = _song.gameOverChar;
			if(_song.gameOverSound != null && _song.gameOverSound.trim().length > 0) deathSoundName = _song.gameOverSound;
			if(_song.gameOverLoop != null && _song.gameOverLoop.trim().length > 0) loopSoundName = _song.gameOverLoop;
			if(_song.gameOverEnd != null && _song.gameOverEnd.trim().length > 0) endSoundName = _song.gameOverEnd;
		}
	}

	var charX:Float = 0;
	var charY:Float = 0;

	/** nene 的世界包围盒 `[x, y, w, h]`：在重置镜头 scroll 之前取好（见 create） */
	var neneBounds:Array<Float> = null;

	var overlay:FlxSprite;
	var overlayConfirmOffsets:FlxPoint = FlxPoint.get();
	override function create()
	{
		instance = this;

		Conductor.songPosition = 0;

		if(boyfriend == null)
		{
			boyfriend = new Character(PlayState.instance.boyfriend.getViewPosition().x, PlayState.instance.boyfriend.getViewPosition().y, characterName, true);
			boyfriend.x += boyfriend.positionArray[0] - PlayState.instance.boyfriend.positionArray[0];
			boyfriend.y += boyfriend.positionArray[1] - PlayState.instance.boyfriend.positionArray[1];
		}
		boyfriend.skipDance = true;
		add(boyfriend);

		// nene 的可视包围盒必须在这里取：`getVisualBounds()` 靠 FlxAnimate 上一次 draw 写下的
		// relativeX/Y（相机空间）+ 当前 scroll 反推世界坐标；下面 `scroll.set()` 一重置，
		// 反推出来的位置就整体差一个镜头位移（PicoMix 扔刀会飞到屏幕外）。
		if(PlayState.instance.gf != null) neneBounds = PlayState.instance.gf.getVisualBounds();

		FlxG.sound.play(Paths.sound(deathSoundName));
		FlxG.camera.scroll.set();
		FlxG.camera.target = null;

		boyfriend.playAnim('firstDeath');

		camFollow = new FlxObject(0, 0, 1, 1);
		// 与 PlayState.moveCamera 保持同一套符号：camera_position.x 是**减**。
		// （Psych 原版这里写成加；pico 的 camera_position 是负值，加完镜头整体偏左，PicoMix 死亡时特别明显）
		var camOff:Array<Float> = boyfriend.cameraPosition != null ? boyfriend.cameraPosition : [0, 0];
		camFollow.setPosition(boyfriend.getGraphicMidpoint().x - camOff[0] + deathCamOffsetX,
			boyfriend.getGraphicMidpoint().y + camOff[1] + deathCamOffsetY);
		FlxG.camera.focusOn(new FlxPoint(FlxG.camera.scroll.x + (FlxG.camera.width / 2), FlxG.camera.scroll.y + (FlxG.camera.height / 2)));
		FlxG.camera.follow(camFollow, LOCKON, 0.01);
		add(camFollow);
		
		PlayState.instance.setOnScripts('inGameOver', true);
		PlayState.instance.callOnScripts('onGameOverStart', []);
		FlxG.sound.music.load(Paths.music(loopSoundName));
		FlxG.sound.music.looped = true;

		if(characterName == 'pico-dead')
		{
			overlay = new FlxSprite(boyfriend.x + 205, boyfriend.y - 80);
			overlay.frames = Paths.getSparrowAtlas('Pico_Death_Retry');
			overlay.animation.addByPrefix('deathLoop', 'Retry Text Loop', 24, true);
			overlay.animation.addByPrefix('deathConfirm', 'Retry Text Confirm', 24, false);
			overlay.antialiasing = ClientPrefs.data.antialiasing;
			overlayConfirmOffsets.set(250, 200);
			overlay.visible = false;
			add(overlay);

			// 一次性监听：条件满足后自清（旧 callback = null 置空的信号等价写法）
			boyfriend.animation.onFrameChange.add(function(name:String, frameNumber:Int, frameIndex:Int)
			{
				switch(name)
				{
					case 'firstDeath':
						if(frameNumber >= 36 - 1)
						{
							overlay.visible = true;
							overlay.animation.play('deathLoop');
							boyfriend.animation.onFrameChange.removeAll();
						}
					default:
						boyfriend.animation.onFrameChange.removeAll();
				}
			});

			if(PlayState.instance.gf != null && PlayState.instance.gf.curCharacter == 'nene')
				spawnNeneKnife(boyfriend.x - 450, boyfriend.y - 250);
		}
		// PicoMix：官方 pico-playable.hxc（PicoPlayerBaseCharacter）在 firstDeath 时无条件生成 NeneKnifeToss，
		// 所以 pico-playable / pico-christmas / pico-dark 的死亡都该有 nene 扔刀。
		// pico-pixel 和 pico-holding-nene 是另一套基类，官方没有这段，这里跟着不放。
		else if(isPicoPlayerDeath(characterName) && PlayState.instance.gf != null)
		{
			spawnNeneKnifeOn(PlayState.instance.gf);
		}

		super.create();
	}

	/** 官方 PicoPlayerBaseCharacter 派生的死亡角色（这几个才有 nene 扔刀） */
	inline static function isPicoPlayerDeath(char:String):Bool
		return char == 'pico-playable' || char == 'pico-christmas' || char == 'pico-dark';

	/**
	 * 在 nene 身上生成扔刀演出。
	 *
	 * `NeneKnifeToss` 素材**是一整个 nene 的投掷动作**（344x410 的一只 nene，不是单独的刀），
	 * 所以不能拿 `gf.x / gf.y` 当左上角摆 —— 图集角色的 (x, y) 在脚下/腰上，
	 * 直接摆会让她整个人沉到地板里、还整体偏右一大截（PicoMix 里「刀飞哪里去了」就是这个）。
	 * weekend1 那套 `boyfriend.x - 450 / boyfriend.y - 250` 的构图正好等价于
	 * 「左上角贴 nene 的内容中心、底边贴她的脚」，这里照同样的构图，用可视包围盒算。
	 */
	function spawnNeneKnifeOn(nene:Character):Void
	{
		// neneBounds 是重置 scroll 前取好的世界坐标；拿不到才回退到实时读取
		var bounds:Array<Float> = neneBounds;
		if (bounds == null || bounds[2] <= 0) bounds = nene.getVisualBounds();
		var x:Float = bounds[0] + bounds[2] * 0.5 + neneKnifeOffset[0];
		var y:Float = bounds[1] + bounds[3] - KNIFE_HEIGHT + neneKnifeOffset[1];
		spawnNeneKnife(x, y, nene);
	}

	/** `NeneKnifeToss` 单帧的画布高度（xml 里 frameHeight 410）。 */
	static inline var KNIFE_HEIGHT:Float = 410;

	/** nene 扔刀（官方 NeneKnifeToss，播完自己移除） */
	function spawnNeneKnife(x:Float, y:Float, ?anchor:Character):Void
	{
		var neneKnife:FlxSprite = new FlxSprite(x, y);
		neneKnife.frames = Paths.getSparrowAtlas('NeneKnifeToss');
		neneKnife.animation.addByPrefix('anim', 'knife toss', 24, false);
		neneKnife.antialiasing = ClientPrefs.data.antialiasing;
		if (anchor != null) // nene 在 gfGroup 里是 0.95 滚动系数，演出跟着她一起动
			neneKnife.scrollFactor.set(anchor.scrollFactor.x, anchor.scrollFactor.y);
		neneKnife.animation.onFinish.add(function(_)
		{
			remove(neneKnife);
		});
		insert(0, neneKnife);
		neneKnife.animation.play('anim', true);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		PlayState.instance.callOnScripts('onUpdate', [elapsed]);

		var justPlayedLoop:Bool = false;
		if (!boyfriend.isAnimationNull() && boyfriend.getAnimationName() == 'firstDeath' && boyfriend.isAnimationFinished())
		{
			boyfriend.playAnim('deathLoop');
			if(overlay != null && overlay.animation.exists('deathLoop'))
			{
				overlay.visible = true;
				overlay.animation.play('deathLoop');
			}
			justPlayedLoop = true;
		}

		if(!isEnding)
		{
			if (controls.ACCEPT)
			{
			endBullshit();
			}
			else if (controls.BACK || FlxG.mouse.justPressedRight)
			{
				#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end
				FlxG.camera.visible = false;
				FlxG.sound.music.stop();
				PlayState.deathCounter = 0;
				PlayState.seenCutscene = false;
				PlayState.chartingMode = false;
	
				// 周回放中途死亡退出：不清队列的话 active 会泄漏，之后任何一局的 endSong 都会被它劫持
				var wasWeekReplay:Bool = WeekReplay.isActive();
				WeekReplay.abort();

				Mods.loadTopMod();
				if (PlayState.isStoryMode || wasWeekReplay)
					MusicBeatState.switchState(new StoryMenuState());
				else if (!ClientPrefs.data.oldFreeplay)
					MusicBeatState.switchState(new FreeplayState());
				else
					MusicBeatState.switchState(new OldFreeplayState());

				FlxG.sound.playMusic(Paths.music('freakyMenu'));
				PlayState.instance.callOnScripts('onGameOverConfirm', [false]);
			}
			else if (justPlayedLoop)
			{
				switch(PlayState.SONG.stage)
				{
					case 'tank' | 'tank-erect':
						coolStartDeath(0.2);

						var exclude:Array<Int> = [];
						//if(!ClientPrefs.cursing) exclude = [1, 3, 8, 13, 17, 21];

						// Pico Mix 变体用 pico 版台词组（官方 jeffGameover-pico，10 条）
						if (Paths.currentContentVariant == 'pico')
						{
							FlxG.sound.play(Paths.sound('jeffGameover-pico/jeffGameover-' + FlxG.random.int(1, 10, exclude)), 1, false, null, true, function() {
								if(!isEnding)
								{
									FlxG.sound.music.fadeIn(0.2, 1, 4);
								}
							});
						}
						else
						{
							FlxG.sound.play(Paths.sound('jeffGameover/jeffGameover-' + FlxG.random.int(1, 25, exclude)), 1, false, null, true, function() {
								if(!isEnding)
								{
									FlxG.sound.music.fadeIn(0.2, 1, 4);
								}
							});
						}

					default:
						coolStartDeath();
				}
			}
			
			if (FlxG.sound.music.playing)
			{
				Conductor.songPosition = FlxG.sound.music.time;
			}
		}
		PlayState.instance.callOnScripts('onUpdatePost', [elapsed]);
	}

	var isEnding:Bool = false;
	function coolStartDeath(?volume:Float = 1):Void
	{
		FlxG.sound.music.play(true);
		FlxG.sound.music.volume = volume;
	}

	function endBullshit():Void
	{
		if (!isEnding)
		{
			isEnding = true;
			if(boyfriend.hasAnimation('deathConfirm'))
				boyfriend.playAnim('deathConfirm', true);
			else if(boyfriend.hasAnimation('deathLoop'))
				boyfriend.playAnim('deathLoop', true);

			if(overlay != null && overlay.animation.exists('deathConfirm'))
			{
				overlay.visible = true;
				overlay.animation.play('deathConfirm');
				overlay.offset.set(overlayConfirmOffsets.x, overlayConfirmOffsets.y);
			}
			FlxG.sound.music.stop();
			FlxG.sound.play(Paths.music(endSoundName));
			new FlxTimer().start(0.7, function(tmr:FlxTimer)
			{
			FlxG.camera.fade(FlxColor.BLACK, 2, false, function()
			{
				// 回放中死亡重试：旧 PlayState destroy 会清掉 static frameRep，不重挂
				// pendingReplay 的话重试会退化成手动游玩（周回放还会整条链错位）。
				if (PlayState.inReplay && PlayState.replayFileName != null && PlayState.replayFileName.length > 0)
					PlayState.pendingReplay = backend.Replay.LoadReplay(PlayState.replayFileName);
				MusicBeatState.resetState();
			});
			});
			PlayState.instance.callOnScripts('onGameOverConfirm', [true]);
		}
	}

	override function destroy()
	{
		instance = null;
		super.destroy();
	}
}
