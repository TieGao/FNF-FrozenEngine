package states.stages;

import openfl.filters.ShaderFilter;
import shaders.RainShader;

import flixel.addons.display.FlxTiledSprite;
import flixel.graphics.frames.FlxAtlasFrames;

import substates.GameOverSubstate;
import states.stages.objects.*;

import objects.Note;

import cutscenes.CutsceneHandler;

enum NeneState
{
	STATE_DEFAULT;
	STATE_PRE_RAISE;
	STATE_RAISE;
	STATE_READY;
	STATE_LOWER;
}

class PhillyStreets extends BaseStage
{
	final MIN_BLINK_DELAY:Int = 3;
	final MAX_BLINK_DELAY:Int = 7;
	final VULTURE_THRESHOLD:Float = 0.5;
	var blinkCountdown:Int = 3;

	var rainShader:RainShader;
	var rainShaderStartIntensity:Float = 0;
	var rainShaderEndIntensity:Float = 0;
	
	var scrollingSky:FlxTiledSprite;
	var phillyTraffic:BGSprite;

	var phillyCars:BGSprite;
	var phillyCars2:BGSprite;

	var picoFade:FlxSprite;
	var spraycan:SpraycanAtlasSprite;
	var spraycanPile:BGSprite;

	var darkenable:Array<FlxSprite> = [];
	var abot:ABotSpeaker;

	/**
	 * ABot 音箱相对舞台落点 `gfGroup` 的**横向**偏移（原版 0）。纵向不在这里配：
	 * 音箱是 nene 的凳子，纵向永远跟着 nene 本体走（见 `ABotSpeaker.SEAT_DELTA_Y` / `placeABot()`），
	 * 这样角色 json、舞台补偿、子类微调怎么改上下位置，人和音箱都不会拆开。
	 */
	public static var ABOT_X_OFFSET:Float = 0;

	/**
	 * nene 在座位上的**横向**微调（只对 nene 系角色生效，只动本人、不动音箱）。
	 *
	 * 换分尸图后图集内容中心在注册点左侧约 77px（`tools/atlas_content_bbox.py`：
	 * Idle 内容盒 -269~115），和散图时代「内容居中」的口径不一样，实机就偏右；
	 * 2026-12-13 实机核过：weekend1（darnell/lit-up/2hot）与 Darnell Erect 都往左 50px 才坐正。
	 * 再需要挪就只改这一个数（负=左）。
	 */
	public static var NENE_SEAT_X:Float = -50;

	/** 按「横跟舞台落点、纵跟 nene 本体」的规则摆正音箱（nene 位置定下来之后再调）。 */
	function placeABot():Void
	{
		ABotSpeaker.placeUnderNene(abot, gfGroup, gf, ABOT_X_OFFSET);
	}

	/**
	 * 舞台道具。erect 变体（`PhillyStreetsErect`）整体替换这一段 —— art 路径和坐标都不一样。
	 */
	function createStageProps():Void
	{
		if(!ClientPrefs.data.lowQuality)
		{
			var skyImage = Paths.image('phillyStreets/phillySkybox');
			scrollingSky = new FlxTiledSprite(skyImage, skyImage.width + 400, skyImage.height, true, false);
			scrollingSky.antialiasing = ClientPrefs.data.antialiasing;
			scrollingSky.setPosition(-650, -375);
			scrollingSky.scrollFactor.set(0.1, 0.1);
			scrollingSky.scale.set(0.65, 0.65);
			add(scrollingSky);
			darkenable.push(scrollingSky);
		
			var phillySkyline:BGSprite = new BGSprite('phillyStreets/phillySkyline', -545, -273, 0.2, 0.2);
			add(phillySkyline);
			darkenable.push(phillySkyline);

			var phillyForegroundCity:BGSprite = new BGSprite('phillyStreets/phillyForegroundCity', 625, 94, 0.3, 0.3);
			add(phillyForegroundCity);
			darkenable.push(phillyForegroundCity);
		}

		var phillyConstruction:BGSprite = new BGSprite('phillyStreets/phillyConstruction', 1800, 364, 0.7, 1);
		add(phillyConstruction);
		darkenable.push(phillyConstruction);

		var phillyHighwayLights:BGSprite = new BGSprite('phillyStreets/phillyHighwayLights', 284, 305, 1, 1);
		add(phillyHighwayLights);
		darkenable.push(phillyHighwayLights);

		if(!ClientPrefs.data.lowQuality)
		{
			var phillyHighwayLightsLightmap:BGSprite = new BGSprite('phillyStreets/phillyHighwayLights_lightmap', 284, 305, 1, 1);
			phillyHighwayLightsLightmap.blend = ADD;
			phillyHighwayLightsLightmap.alpha = 0.6;
			add(phillyHighwayLightsLightmap);
			darkenable.push(phillyHighwayLightsLightmap);
		}

		var phillyHighway:BGSprite = new BGSprite('phillyStreets/phillyHighway', 139, 209, 1, 1);
		add(phillyHighway);
		darkenable.push(phillyHighway);

		if(!ClientPrefs.data.lowQuality)
		{
			var phillySmog:BGSprite = new BGSprite('phillyStreets/phillySmog', -6, 245, 0.8, 1);
			add(phillySmog);
			darkenable.push(phillySmog);

			for (i in 0...2)
			{
				var car:BGSprite = new BGSprite('phillyStreets/phillyCars', 1200, 818, 0.9, 1, ['car1', 'car2', 'car3', 'car4'], false);
				add(car);
				switch(i)
				{
					case 0: phillyCars = car;
					case 1: phillyCars2 = car;
				}
				darkenable.push(car);
			}
			phillyCars2.flipX = true;

			phillyTraffic = new BGSprite('phillyStreets/phillyTraffic', 1840, 608, 0.9, 1, ['redtogreen', 'greentored'], false);
			add(phillyTraffic);
			darkenable.push(phillyTraffic);

			var phillyTrafficLightmap:BGSprite = new BGSprite('phillyStreets/phillyTraffic_lightmap', 1840, 608, 0.9, 1);
			phillyTrafficLightmap.blend = ADD;
			phillyTrafficLightmap.alpha = 0.6;
			add(phillyTrafficLightmap);
			darkenable.push(phillyTrafficLightmap);
		}

		var phillyForeground:BGSprite = new BGSprite('phillyStreets/phillyForeground', 88, 317, 1, 1);
		add(phillyForeground);
		darkenable.push(phillyForeground);
	}

	override function create()
	{
		createStageProps();

		if(!ClientPrefs.data.lowQuality)
		{
			picoFade = new FlxSprite();
			picoFade.antialiasing = ClientPrefs.data.antialiasing;
			picoFade.alpha = 0;
			add(picoFade);
			darkenable.push(picoFade);
		}

		// 原版 ABot 是 Nene 的专属道具（nene.hxc 的 setupAbot，zIndex = nene - 1，坐在音箱上）；
		// girlfriend 不是 nene 的谱面（如 BF Mix 的 darnell / lit-up）官方没有音箱。
		var gfChar:String = PlayState.SONG.gfVersion;
		if (gfChar == null || gfChar.length < 1) gfChar = 'gf';
		if (gfChar.toLowerCase().startsWith('nene'))
		{
			// 位置留到 createPost 再摆：create() 在 PlayState 建角色之前就跑，那时 gf 还是 null
			abot = new ABotSpeaker();
			updateABotEye(true);
			add(abot);
		}
		
		if(ClientPrefs.data.shaders)
			setupRainShader();

		var _song = PlayState.SONG;
		if(_song.gameOverSound == null || _song.gameOverSound.trim().length < 1) GameOverSubstate.deathSoundName = 'fnf_loss_sfx-pico';
		if(_song.gameOverLoop == null || _song.gameOverLoop.trim().length < 1) GameOverSubstate.loopSoundName = 'gameOver-pico';
		if(_song.gameOverEnd == null || _song.gameOverEnd.trim().length < 1) GameOverSubstate.endSoundName = 'gameOverEnd-pico';
		if(_song.gameOverChar == null || _song.gameOverChar.trim().length < 1) GameOverSubstate.characterName = 'pico-dead';
		setDefaultGF('nene');
		
		if (isStoryMode)
		{
			switch (songName)
			{
				case 'darnell':
					if(!seenCutscene) setStartCallback(videoCutscene.bind('darnellCutscene'));
				case '2hot':
					setEndCallback(function()
					{
						game.endingSong = true;
						inCutscene = true;
						canPause = false;
						FlxTransitionableState.skipNextTransIn = true;
						FlxG.camera.visible = false;
						camHUD.visible = false;
						game.startVideo('2hotCutscene');
					});
			}
		}
	}

	var noteTypes:Array<String> = [];
	override function createPost()
	{
		// nene 的 200px 座位补偿已经进 stage json（`phillyStreets.json` 的 girlfriend y = 400），
		// 不再在这里动角色 —— 以前只抬角色、音箱留在原地，「人坐在音箱上」就散了。
		// 横向偏右（图集内容中心口径不同）在这里一次性挪正，音箱不吃这个值。
		var gfChar:String = PlayState.SONG.gfVersion;
		if (gf != null && gfChar != null && gfChar.toLowerCase().startsWith('nene'))
			gf.x += NENE_SEAT_X;

		// 角色此时已经建好，音箱按「跟 nene 本体」摆正（子类改完 nene 位置后会再摆一次）。
		placeABot();

		var unspawnNotes:Array<Note> = cast game.unspawnNotes;
		for (note in unspawnNotes)
		{
			if(note == null) continue;

			//override animations for note types
			switch(note.noteType)
			{
				case 'weekend-1-firegun':
					note.blockHit = true;
			}
			if(!noteTypes.contains(note.noteType)) noteTypes.push(note.noteType);
		}

		spraycanPile = new BGSprite('SpraycanPile', 920, 1045, 1, 1);
		precache();
		add(spraycanPile);
		darkenable.push(spraycanPile);

		if(gf != null)
		{
			gf.animation.onFrameChange.add(function(name:String, frameNumber:Int, frameIndex:Int)
			{
				switch(currentNeneState)
				{
					case STATE_PRE_RAISE:
						if (name == 'danceLeft' && frameNumber >= 14)
						{
							animationFinished = true;
							transitionState();
						}
					default:
						// Ignore.
				}
			});
		}
	}

	var videoEnded:Bool = false;
	function videoCutscene(?videoName:String = null)
	{
		game.inCutscene = true;
		if(!videoEnded && videoName != null)
		{
			#if VIDEOS_ALLOWED
			game.startVideo(videoName);
			game.videoCutscene.finishCallback = game.videoCutscene.onSkip = function()
			{
				videoEnded = true;
				game.videoCutscene = null;
				videoCutscene();
			};

			#else //Make a timer to prevent it from crashing due to sprites not being ready yet.
			new FlxTimer().start(0.0, function(tmr:FlxTimer)
			{
				videoEnded = true;
				videoCutscene(videoName);
			});
			#end
			return;
		}
		
		if (isStoryMode)
		{
			switch (songName)
			{
				case 'darnell':
					darnellCutscene();
			}
		}
	}

	var cutsceneHandler:CutsceneHandler;
	function darnellCutscene()
	{
		moveCamera(false);
		camFollow.x += 250;
		FlxG.camera.snapToTarget();
		FlxG.camera.zoom = 1.3;
		spraycan.cutscene = true;

		cutsceneHandler = new CutsceneHandler();
		cutsceneHandler.endTime = 10;

		var cutsceneMusic:FlxSound = new FlxSound().load(Paths.music('darnellCanCutscene'));
		cutsceneMusic.looped = true;
		FlxG.sound.list.add(cutsceneMusic);

		var darnellLaugh:FlxSound = new FlxSound().load(Paths.sound('cutscene/darnell_laugh'));
		darnellLaugh.volume = 0.6;
		FlxG.sound.list.add(darnellLaugh);

		var neneLaugh:FlxSound = new FlxSound().load(Paths.sound('cutscene/nene_laugh'));
		neneLaugh.volume = 0.6;
		FlxG.sound.list.add(neneLaugh);

		camHUD.alpha = 0;
		gf.animation.onFinish.add(function(name:String)
		{
			switch(name)
			{
				case 'danceLeft', 'danceRight':
					gf.dance();
			}
		});
		gf.dance();

		dad.animation.onFinish.add(function(name:String)
		{
			switch(name)
			{
				case 'idle':
					dad.dance();
			}
		});
		dad.dance();

		final cutsceneDelay = 2.0;
		boyfriend.playAnim('intro1', true);
		cutsceneHandler.timer(0.7, function() //play music
		{
			cutsceneMusic.play();
		});
		cutsceneHandler.timer(cutsceneDelay, function() //zoom out to show off everything
		{
			moveCamera(true);
			camFollow.x += 100;
			FlxTween.tween(FlxG.camera.scroll, {x: camFollow.x + 100 - FlxG.width/2, y: camFollow.y - FlxG.height/2}, 2.5, {ease: FlxEase.quadInOut});
			FlxTween.tween(FlxG.camera, {zoom: 0.66}, 2.5, {ease: FlxEase.quadInOut});
		});
		cutsceneHandler.timer(cutsceneDelay + 3, function() //darnell lights can
		{
			dad.playAnim('lightCan', true);
			lightCanSnd.play(true);
		});
		cutsceneHandler.timer(cutsceneDelay + 4, function() //pico reloads
		{
			boyfriend.playAnim('cock', true);
			FlxTween.tween(FlxG.camera.scroll, {x: camFollow.x + 180 - FlxG.width/2}, 0.4, {ease: FlxEase.backOut});
			gunPrepSnd.play(true);
		});
		cutsceneHandler.timer(cutsceneDelay + 4.166, function() createCasing());
		cutsceneHandler.timer(cutsceneDelay + 4.4, function() //darnell kicks can
		{
			dad.playAnim('kickCan', true);
			spraycan.playCanStart();
			kickCanSnd.play(true);
		});
		cutsceneHandler.timer(cutsceneDelay + 4.8, function() //darnell knees can
		{
			dad.playAnim('kneeCan', true);
			kneeCanSnd.play(true);
		});
		cutsceneHandler.timer(cutsceneDelay + 5.1, function() //pico fires at can
		{
			boyfriend.playAnim('intro2', true);
			boyfriend.specialAnim = true;

			FlxG.sound.play(Paths.soundRandom('shots/shot', 1, 4));

			FlxTween.tween(FlxG.camera.scroll, {x: camFollow.x + 100 - FlxG.width/2}, 2.5, {ease: FlxEase.quadInOut});

			spraycan.playCanShot();
			new FlxTimer().start(1/24, function(_)
			{
				darkenStageProps();
			});
		});
		// darnell laughs
		cutsceneHandler.timer(cutsceneDelay + 5.9, function()
		{
			dad.animation.onFinish.removeAll();
			dad.playAnim('laughCutscene', true);
			darnellLaugh.play(true);
		});

		// nene spits and laughs
		cutsceneHandler.timer(cutsceneDelay + 6.2, function()
		{
			gf.animation.onFinish.removeAll();
			gf.playAnim('laughCutscene', true);
			neneLaugh.play(true);
		});

		// cutscene ended, camera returns to normal, cutscene flags set and countdown starts.
		cutsceneHandler.finishCallback = function()
		{
			cutsceneMusic.stop(); // stop the music!!!!!!

			game.cameraSpeed = 0;
			FlxTween.tween(FlxG.camera, {zoom: 0.77}, 2, {ease: FlxEase.sineInOut});
			FlxTween.tween(FlxG.camera.scroll, {x: camFollow.x + 180 - FlxG.width/2}, 2, {ease: FlxEase.sineInOut, onComplete: function(_) game.cameraSpeed = 1});
			game.inCutscene = false;

			spraycan.visible = spraycan.active = spraycan.cutscene = false;
			camHUD.alpha = 1;
			startCountdown();
		};
		cutsceneHandler.skipCallback = function()
		{
			cutsceneHandler.finishCallback();

			dad.dance();
			gf.dance();
			boyfriend.dance();
			dad.animation.onFinish.removeAll();
			gf.animation.onFinish.removeAll();
			
			game.moveCameraSection();
			game.cameraSpeed = 1;
			FlxTween.cancelTweensOf(FlxG.camera);
			FlxTween.cancelTweensOf(FlxG.camera.scroll);
			FlxG.camera.scroll.set(camFollow.x - FlxG.width/2, camFollow.y - FlxG.height/2);
			FlxG.camera.zoom = defaultCamZoom;
		};
		FlxG.camera.fade(FlxColor.BLACK, 2, true, null, true);
	}

	function updateABotEye(finishInstantly:Bool = false)
	{
		if (abot == null) return; // gf 非 nene 时不创建音箱
		if(PlayState.SONG.notes[Std.int(FlxMath.bound(curSection, 0, PlayState.SONG.notes.length - 1))].mustHitSection == true)
			abot.lookRight();
		else
			abot.lookLeft();

		if(finishInstantly) abot.eyes.anim.curFrame = abot.eyes.anim.length - 1;
	}

	override function startSong()
	{
		if (abot != null) abot.snd = FlxG.sound.music;
		gf.animation.onFinish.removeAll(); // 覆盖语义等价迁移：清残留再挂
		gf.animation.onFinish.add(onNeneAnimationFinished);
	}
	
	function onNeneAnimationFinished(name:String)
	{
		if(!game.startedCountdown) return;

		switch(currentNeneState)
		{
			case STATE_RAISE, STATE_LOWER:
				if (name == 'raiseKnife' || name == 'lowerKnife')
				{
					animationFinished = true;
					transitionState();
				}

			default:
				// Ignore.
		}
	}
	
	var casingGroup:FlxSpriteGroup;
	var casingFrames:FlxAtlasFrames;
	var gunPrepSnd:FlxSound;
	var bonkSnd:FlxSound;
	var lightCanSnd:FlxSound;
	var kickCanSnd:FlxSound;
	var kneeCanSnd:FlxSound;
	function precache()
	{
		var didCreateCan = false;
		function createCan()
		{
			if(didCreateCan) return;
			spraycan = new SpraycanAtlasSprite(spraycanPile.x + 530, spraycanPile.y - 240);
			add(spraycan);

			lightCanSnd = new FlxSound();
			FlxG.sound.list.add(lightCanSnd);
			lightCanSnd.load(Paths.sound('Darnell_Lighter'));
			
			kickCanSnd = new FlxSound();
			FlxG.sound.list.add(kickCanSnd);
			kickCanSnd.load(Paths.sound('Kick_Can_UP'));

			kneeCanSnd = new FlxSound();
			FlxG.sound.list.add(kneeCanSnd);
			kneeCanSnd.load(Paths.sound('Kick_Can_FORWARD'));
			didCreateCan = true;
		}

		var didCreateCasing = false;
		function precacheCasing()
		{
			if(didCreateCasing) return;
			if(!ClientPrefs.data.lowQuality)
			{
				casingFrames = Paths.getSparrowAtlas('PicoBullet'); //precache
				casingGroup = new FlxSpriteGroup();
				add(casingGroup);
			}
			
			gunPrepSnd = new FlxSound();
			FlxG.sound.list.add(gunPrepSnd);
			gunPrepSnd.load(Paths.sound('Gun_Prep'));
			didCreateCasing = true;
		}

		for (noteType in noteTypes)
		{
			switch(noteType)
			{
				case 'weekend-1-kickcan':
					createCan();
				case 'weekend-1-cockgun':
					precacheCasing();
				case 'weekend-1-firegun':
					bonkSnd = new FlxSound();
					FlxG.sound.list.add(bonkSnd);
					bonkSnd.load(Paths.sound('Pico_Bonk'));
			}
		}
		
		if(isStoryMode && !seenCutscene)
		{
			switch(songName)
			{
				case 'darnell':
					createCan();
					precacheCasing();
			}
		}

		for (i in 1...5)
			Paths.sound('shots/shot$i');
	}

	function setupRainShader()
	{
		rainShader = new RainShader();
		rainShader.scale = FlxG.height / 200;
		switch (songName)
		{
			case 'darnell':
				rainShaderStartIntensity = 0;
				rainShaderEndIntensity = 0.1;
			case 'lit-up':
				rainShaderStartIntensity = 0.1;
				rainShaderEndIntensity = 0.2;
			case '2hot':
				rainShaderStartIntensity = 0.2;
				rainShaderEndIntensity = 0.4;
		}
		rainShader.intensity = rainShaderStartIntensity;
		FlxG.camera.filters = [new ShaderFilter(rainShader)];
	}
	
	var currentNeneState:NeneState = STATE_DEFAULT;
	var animationFinished:Bool = false;
	override function update(elapsed:Float)
	{
		if(scrollingSky != null) scrollingSky.scrollX -= elapsed * 22;

		if(rainShader != null)
		{
			var remappedIntensityValue:Float = FlxMath.remapToRange(Conductor.songPosition, 0, (FlxG.sound.music != null ? FlxG.sound.music.length : 0), rainShaderStartIntensity, rainShaderEndIntensity);
			rainShader.intensity = remappedIntensityValue;
			rainShader.updateViewInfo(FlxG.width, FlxG.height, FlxG.camera);
			rainShader.update(elapsed);
		}
		
		if(gf == null || !game.startedCountdown) return;

		animationFinished = gf.isAnimationFinished();
		transitionState();
	}

	function transitionState()
	{
		switch (currentNeneState)
		{
			case STATE_DEFAULT:
				if (game.health <= VULTURE_THRESHOLD)
				{
					currentNeneState = STATE_PRE_RAISE;
					gf.skipDance = true;
				}

			case STATE_PRE_RAISE:
				if (game.health > VULTURE_THRESHOLD)
				{
					currentNeneState = STATE_DEFAULT;
					gf.skipDance = false;
				}
				else if (animationFinished)
				{
					currentNeneState = STATE_RAISE;
					gf.playAnim('raiseKnife');
					gf.skipDance = true;
					gf.danced = true;
					animationFinished = false;
				}

			case STATE_RAISE:
				if (animationFinished)
				{
					currentNeneState = STATE_READY;
					animationFinished = false;
				}

			case STATE_READY:
				if (game.health > VULTURE_THRESHOLD)
				{
					currentNeneState = STATE_LOWER;
					gf.playAnim('lowerKnife');
				}

			case STATE_LOWER:
				if (animationFinished)
				{
					currentNeneState = STATE_DEFAULT;
					animationFinished = false;
					gf.skipDance = false;
				}
		}
	}

	override function sectionHit()
	{
		updateABotEye();
	}

	var lightsStop:Bool = false;
	var lastChange:Int = 0;
	var changeInterval:Int = 8;

	var carWaiting:Bool = false;
	var carInterruptable:Bool = true;
	var car2Interruptable:Bool = true;

	override function beatHit()
	{
		//if(curBeat % 2 == 0) abot.beatHit();
		switch(currentNeneState) {
			case STATE_READY:
				if (blinkCountdown == 0)
				{
					gf.playAnim('idleKnife', false);
					blinkCountdown = FlxG.random.int(MIN_BLINK_DELAY, MAX_BLINK_DELAY);
				}
				else blinkCountdown--;

			default:
				// In other states, don't interrupt the existing animation.
		}

		if(ClientPrefs.data.lowQuality) return;

		if (FlxG.random.bool(10) && curBeat != (lastChange + changeInterval) && carInterruptable == true)
		{
			if(lightsStop == false)
				driveCar(phillyCars);
			else
				driveCarLights(phillyCars);
		}

		if(FlxG.random.bool(10) && curBeat != (lastChange + changeInterval) && car2Interruptable == true && lightsStop == false)
			driveCarBack(phillyCars2);

		if (curBeat == (lastChange + changeInterval)) changeLights(curBeat);
	}
	
	function changeLights(beat:Int):Void
	{
		lastChange = beat;
		lightsStop = !lightsStop;

		if(lightsStop)
		{
			phillyTraffic.animation.play('greentored');
			changeInterval = 20;
		}
		else
		{
			phillyTraffic.animation.play('redtogreen');
			changeInterval = 30;

			if(carWaiting == true) finishCarLights(phillyCars);
		}
	}

	function finishCarLights(sprite:BGSprite):Void
	{
		carWaiting = false;
		var duration:Float = FlxG.random.float(1.8, 3);
		var rotations:Array<Int> = [-5, 18];
		var offset:Array<Float> = [306.6, 168.3];
		var startdelay:Float = FlxG.random.float(0.2, 1.2);

		var path:Array<FlxPoint> = [
			FlxPoint.get(1950 - offset[0] - 80, 980 - offset[1] + 15),
			FlxPoint.get(2400 - offset[0], 980 - offset[1] - 50),
			FlxPoint.get(3102 - offset[0], 1127 - offset[1] + 40)
		];

		FlxTween.angle(sprite, rotations[0], rotations[1], duration, {ease: FlxEase.sineIn, startDelay: startdelay});
		FlxTween.quadPath(sprite, path, duration, true, {ease: FlxEase.sineIn, startDelay: startdelay, onComplete: function(_) carInterruptable = true});
	}

	function driveCarLights(sprite:BGSprite):Void
	{
		carInterruptable = false;
		FlxTween.cancelTweensOf(sprite);
		var variant:Int = FlxG.random.int(1,4);
		sprite.animation.play('car' + variant);
		var extraOffset = [0, 0];
		var duration:Float = 2;

		switch(variant)
		{
			case 1:
				duration = FlxG.random.float(1, 1.7);
			case 2:
				extraOffset = [20, -15];
				duration = FlxG.random.float(0.9, 1.5);
			case 3:
				extraOffset = [30, 50];
				duration = FlxG.random.float(1.5, 2.5);
			case 4:
				extraOffset = [10, 60];
				duration = FlxG.random.float(1.5, 2.5);
		}
		var rotations:Array<Int> = [-7, -5];
		var offset:Array<Float> = [306.6, 168.3];
		sprite.offset.set(extraOffset[0], extraOffset[1]);

		var path:Array<FlxPoint> = [
			FlxPoint.get(1500 - offset[0] - 20, 1049 - offset[1] - 20),
			FlxPoint.get(1770 - offset[0] - 80, 994 - offset[1] + 10),
			FlxPoint.get(1950 - offset[0] - 80, 980 - offset[1] + 15)
		];

		FlxTween.angle(sprite, rotations[0], rotations[1], duration, {ease: FlxEase.cubeOut} );
		FlxTween.quadPath(sprite, path, duration, true, {ease: FlxEase.cubeOut, onComplete: function(_)
		{
			carWaiting = true;
			if(lightsStop == false) finishCarLights(phillyCars);
		}});
	}
	
	function driveCar(sprite:BGSprite):Void
	{
		carInterruptable = false;
		FlxTween.cancelTweensOf(sprite);
		var variant:Int = FlxG.random.int(1,4);
		sprite.animation.play('car' + variant);

		var extraOffset = [0, 0];
		var duration:Float = 2;
		switch(variant)
		{
			case 1:
				duration = FlxG.random.float(1, 1.7);
			case 2:
				extraOffset = [20, -15];
				duration = FlxG.random.float(0.6, 1.2);
			case 3:
				extraOffset = [30, 50];
				duration = FlxG.random.float(1.5, 2.5);
			case 4:
				extraOffset = [10, 60];
				duration = FlxG.random.float(1.5, 2.5);
		}

		var offset:Array<Float> = [306.6, 168.3];
		sprite.offset.set(extraOffset[0], extraOffset[1]);

		var rotations:Array<Int> = [-8, 18];
		var path:Array<FlxPoint> = [
				FlxPoint.get(1570 - offset[0], 1049 - offset[1] - 30),
				FlxPoint.get(2400 - offset[0], 980 - offset[1] - 50),
				FlxPoint.get(3102 - offset[0], 1127 - offset[1] + 40)
		];

		FlxTween.angle(sprite, rotations[0], rotations[1], duration);
		FlxTween.quadPath(sprite, path, duration, true, {onComplete: function(_) carInterruptable = true});
	}

	function driveCarBack(sprite:FlxSprite):Void
	{
		car2Interruptable = false;
		FlxTween.cancelTweensOf(sprite);
		var variant:Int = FlxG.random.int(1,4);
		sprite.animation.play('car' + variant);

		var extraOffset = [0, 0];
		var duration:Float = 2;
		switch(variant)
		{
			case 1:
				duration = FlxG.random.float(1, 1.7);
			case 2:
				extraOffset = [20, -15];
				duration = FlxG.random.float(0.6, 1.2);
			case 3:
				extraOffset = [30, 50];
				duration = FlxG.random.float(1.5, 2.5);
			case 4:
				extraOffset = [10, 60];
				duration = FlxG.random.float(1.5, 2.5);
		}

		var offset:Array<Float> = [306.6, 168.3];
		sprite.offset.set(extraOffset[0], extraOffset[1]);

		var rotations:Array<Int> = [18, -8];
		var path:Array<FlxPoint> = [
				FlxPoint.get(3102 - offset[0], 1127 - offset[1] + 60),
				FlxPoint.get(2400 - offset[0], 980 - offset[1] - 30),
				FlxPoint.get(1570 - offset[0], 1049 - offset[1] - 10)
		];

		FlxTween.angle(sprite, rotations[0], rotations[1], duration);
		FlxTween.quadPath(sprite, path, duration, true, {onComplete: function(_) car2Interruptable = true});
	}

	override function goodNoteHit(note:Note)
	{
		// 10% chance of playing combo50/combo100 animations for Nene
		if(FlxG.random.bool(10))
		{
			switch(game.combo)
			{
				case 50, 100:
					var animToPlay:String = 'combo${game.combo}';
					if(gf.animation.exists(animToPlay))
					{
						gf.playAnim(animToPlay);
						gf.specialAnim = true;
					}
			}
		}

		switch(note.noteType)
		{
			case 'weekend-1-cockgun': // HE'S PULLING HIS COCK OUT
				boyfriend.holdTimer = 0;
				boyfriend.playAnim('cock', true);
				boyfriend.specialAnim = true;
				gunPrepSnd.play();

				// 一次性监听：条件满足后自清（旧 callback = null 置空的信号等价写法）
				boyfriend.animation.onFrameChange.add(function(name:String, frameNumber:Int, frameIndex:Int)
				{
					switch(name)
					{
						case 'cock':
							if(frameNumber == 3)
							{
								boyfriend.animation.onFrameChange.removeAll();
								createCasing();
							}
						default: boyfriend.animation.onFrameChange.removeAll();
					}
				});

				game.notes.forEachAlive(function(note:Note)
				{
					if(note.noteType == 'weekend-1-firegun')
						note.blockHit = false;
				});
				showPicoFade();

			case 'weekend-1-firegun':
				boyfriend.holdTimer = 0;
				boyfriend.playAnim('shoot', true);
				boyfriend.specialAnim = true;
				FlxG.sound.play(Paths.soundRandom('shots/shot', 1, 4));
				spraycan.playCanShot();

				new FlxTimer().start(1/24, function(tmr)
				{
					darkenStageProps();
				});
		}
	}

	function createCasing()
    {
        if(ClientPrefs.data.lowQuality) return;
        if(casingGroup == null || casingFrames == null) return;
        if(boyfriend == null) return;

        var casing:FlxSprite = new FlxSprite(boyfriend.x + 250, boyfriend.y + 100);
        casing.frames = casingFrames;
        casing.animation.addByPrefix('pop', 'Pop0', 24, false);
        casing.animation.addByPrefix('idle', 'Bullet0', 24, true);
        casing.animation.play('pop', true);
        
        casing.animation.onFrameChange.add(function(name:String, frameNumber:Int, frameIndex:Int)
        {
            if (name == 'pop' && frameNumber == 40)
            {
                // Get the end position of the bullet dynamically.
                casing.x = casing.x + casing.frame.offset.x - 1;
                casing.y = casing.y + casing.frame.offset.y + 1;
        
                casing.angle = 125.1; // Copied from FLA
        
                var randomFactorA:Float = FlxG.random.float(3, 10);
                var randomFactorB:Float = FlxG.random.float(1.0, 2.0);
                casing.velocity.x = 20 * randomFactorB;
                casing.drag.x = randomFactorA * randomFactorB;
        
                casing.angularVelocity = 100;
                casing.angularDrag = (casing.drag.x / casing.velocity.x) * 100;
        
                casing.animation.play('idle');
                casing.animation.onFrameChange.removeAll();
            }
        });
        casingGroup.add(casing);
    }

	override function opponentNoteHit(note:Note)
	{
		var sndTime:Float = note.strumTime - Conductor.songPosition;
		switch(note.noteType)
		{
			case 'weekend-1-lightcan':
				dad.holdTimer = 0;
				dad.playAnim('lightCan', true);
				dad.specialAnim = true;
				lightCanSnd.play(true, sndTime - 65);
				
				game.isCameraOnForcedPos = true;
				game.defaultCamZoom += 0.1;
				game.moveCamera(true);
				game.cameraSpeed = 2;
				camFollow.x -= 100;
			case 'weekend-1-kickcan':
				dad.holdTimer = 0;
				dad.playAnim('kickCan', true);
				dad.specialAnim = true;
				kickCanSnd.play(true, sndTime - 50);
				spraycan.playCanStart();
				camFollow.x += 250;
				game.cameraSpeed = 1.5;
				game.defaultCamZoom -= 0.1;
				
				new FlxTimer().start(1.1, function(_) {
					game.isCameraOnForcedPos = false;
					game.moveCameraSection();
					game.cameraSpeed = 1;
				});
			case 'weekend-1-kneecan':
				dad.holdTimer = 0;
				dad.playAnim('kneeCan', true);
				dad.specialAnim = true;
				kneeCanSnd.play(true, sndTime - 22);
		}
	}
	
	var picoFlicker:FlxTimer = null;
	override function noteMiss(note:Note)
	{
		switch(note.noteType)
		{
			case 'weekend-1-firegun':
				boyfriend.playAnim('shootMISS', true);
				boyfriend.specialAnim = true;
				bonkSnd.play();
				
				if(picoFlicker != null)
				{
					picoFlicker.cancel();
					picoFlicker.destroy();
				}
				picoFlicker = null;

				// 一次性监听：播完自清（旧 finishCallback = null 置空的信号等价写法）
				boyfriend.animation.onFinish.add(function(name:String)
				{
					if (name == 'shootMISS' && game.health > 0.0 && !game.practiceMode && game.gameOverTimer == null)
					{
						//FlxFlicker was crashing so fuck it, FlxTimer all the way
						picoFlicker = new FlxTimer().start(1 / 30, function(tmr:FlxTimer)
						{
							boyfriend.visible = !boyfriend.visible;
							if(tmr.loopsLeft == 0)
							{
								boyfriend.visible = true;
								picoFlicker = new FlxTimer().start(1 / 60, function(tmr2:FlxTimer)
								{
									boyfriend.visible = !boyfriend.visible;
									if(tmr2.loopsLeft == 0)
									{
										boyfriend.visible = true;
										//trace('test 2');
									}
								}, 30);
							}
						}, 30);
						//trace('test');
					}
					boyfriend.animation.onFinish.removeAll();
				});
				
				game.health -= 0.4;
				if(game.health <= 0.0 && !game.practiceMode)
				{
					GameOverSubstate.deathSoundName = 'fnf_loss_sfx-pico-explode';
					GameOverSubstate.loopSoundName = 'gameOverStart-pico-explode';
					GameOverSubstate.characterName = 'pico-explosion-dead';
				}
		}
	}

	function showPicoFade()
	{
		if(ClientPrefs.data.lowQuality) return;
		// 分尸图角色（V-Slice 版 bf / pico-playable）没有 frames —— 帧在 FlxAnimate 内部，
		// 照抄下面那句 `picoFade.frames = boyfriend.frames` 会拿到 null，alpha 抬起来时
		// FlxCamera.queue() 直接抛（2HOT 崩过）。残影是纯装饰，跳过即可。
		if(boyfriend.isAnimateAtlas || boyfriend.frames == null) return;

		picoFade.setPosition(boyfriend.x, boyfriend.y);
		picoFade.frames = boyfriend.frames;
		picoFade.frame = boyfriend.frame;
		picoFade.alpha = 0.3;
		picoFade.scale.set(1, 1);
		picoFade.updateHitbox();
		picoFade.visible = true;

		FlxTween.cancelTweensOf(picoFade.scale);
		FlxTween.cancelTweensOf(picoFade);
		FlxTween.tween(picoFade.scale, {x: 1.3, y: 1.3}, 0.4);
		FlxTween.tween(picoFade, {alpha: 0}, 0.4, {onComplete: (_) -> (picoFade.visible = false)});
	}
	
	function darkenStageProps()
	{
		// Darken the background, then fade it back.
		for (sprite in darkenable)
		{
			// If not excluded, darken.
			sprite.color = 0xFF111111;
			new FlxTimer().start(1/24, (tmr) ->
			{
				sprite.color = 0xFF222222;
				FlxTween.color(sprite, 1.4, 0xFF222222, 0xFFFFFFFF);
			});
		}
	}
}