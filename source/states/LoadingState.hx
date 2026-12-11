package states;

import lime.app.Future;
#if sys
import sys.thread.FixedThreadPool;
#end
import haxe.Json;
import lime.utils.Assets;
import openfl.display.BitmapData;
import openfl.utils.AssetType;
import openfl.utils.Assets as OpenFlAssets;
import flixel.graphics.FlxGraphic;
import flixel.system.FlxAssets;
import flixel.FlxState;

import flash.media.Sound;

import backend.MemoryStats;
import backend.UITheme;
import backend.LoadingCover;
import backend.Song;
import backend.StageData;
import backend.LuaScriptPreload;
import objects.Character;

#if sys
import sys.thread.Thread;
import sys.thread.Mutex;
#end

import objects.Note;
import objects.NoteSplash;

#if HSCRIPT_ALLOWED
import psychlua.HScript;
import crowplexus.iris.Iris;
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Printer;
#end

#if cpp
@:headerCode('
#include <iostream>
#include <thread>
')
#end
class LoadingState extends MusicBeatState
{
	public static var loaded:Int = 0;
	public static var loadMax:Int = 0;

	static var originalBitmapKeys:Map<String, String> = [];
	static var requestedBitmaps:Map<String, BitmapData> = [];
	#if sys
	static var mutex:Mutex;
	static var threadPool:FixedThreadPool = null;
	#end

	function new(target:FlxState, stopMusic:Bool)
	{
		this.target = target;
		this.stopMusic = stopMusic;
		
		super();
	}

	inline static public function loadAndSwitchState(target:FlxState, stopMusic = false, intrusive:Bool = true)
		MusicBeatState.switchState(getNextState(target, stopMusic, intrusive));
	
	var target:FlxState = null;
	var stopMusic:Bool = false;
	var dontUpdate:Bool = false;

	var barGroup:FlxSpriteGroup;
	var bar:FlxSprite;
	var barWidth:Int = 0;
	var intendedPercent:Float = 0;
	var curPercent:Float = 0;
	var stateChangeDelay:Float = 0;

	// 渐变透明相关变量
	var fadeOutAlpha:Float = 0;
	var isFadingOut:Bool = false;
	var fadeOutDuration:Float = 0.5; // 渐变持续时间（秒）
	var fadeOutTimer:Float = 0;

	// 渐变进入相关变量
	var fadeInAlpha:Float = 0;
	var isFadingIn:Bool = true;
	var fadeInDuration:Float = 0.5; // 渐变进入持续时间（秒）
	var fadeInTimer:Float = 0;

	// loading 盖板模式的收尾计时（不做 alpha 淡出，只留一点时间让进度条补满）
	var isFinishing:Bool = false;
	var finishTimer:Float = 0;
	var finishDelay:Float = 0.1;

	#if PSYCH_WATERMARKS
	var logo:FlxSprite;
	var pessy:FlxSprite;
	var loadingText:FlxText;

	var timePassed:Float;
	var shakeFl:Float;
	var shakeMult:Float = 0;
	
	var isSpinning:Bool = false;
	var spawnedPessy:Bool = false;
	var pressedTimes:Int = 0;
	#end

	#if HSCRIPT_ALLOWED
	var hscript:HScript;
	#end
	
	override function create()
	{
		backend.Bread.crumb('Loading.create');
		persistentUpdate = true;
		barGroup = new FlxSpriteGroup();
		add(barGroup);

		var barBack:FlxSprite = new FlxSprite(0, 660).makeGraphic(1, 1, FlxColor.BLACK);
		barBack.scale.set(FlxG.width - 300, 25);
		barBack.updateHitbox();
		barBack.screenCenter(X);
		barGroup.add(barBack);

		bar = new FlxSprite(barBack.x + 5, barBack.y + 5).makeGraphic(1, 1, FlxColor.WHITE);
		bar.scale.set(0, 15);
		bar.updateHitbox();
		barGroup.add(bar);
		barWidth = Std.int(barBack.width - 10);

		#if HSCRIPT_ALLOWED
		if(Mods.currentModDirectory != null && Mods.currentModDirectory.trim().length > 0)
		{
			var scriptPath:String = 'mods/${Mods.currentModDirectory}/data/LoadingScreen.hx'; //mods/My-Mod/data/LoadingScreen.hx
			if(FileSystem.exists(scriptPath))
			{
				try
				{
					hscript = new HScript(null, scriptPath);
					hscript.set('getLoaded', function() return loaded);
					hscript.set('getLoadMax', function() return loadMax);
					hscript.set('barBack', barBack);
					hscript.set('bar', bar);
	
					if(hscript.exists('onCreate'))
					{
						hscript.call('onCreate');
						trace('initialized hscript interp successfully: $scriptPath');
						return super.create();
					}
					else
					{
						trace('"$scriptPath" contains no \"onCreate" function, stopping script.');
					}
				}
				catch(e:IrisError)
				{
					var pos:HScriptInfos = cast {fileName: scriptPath, showLine: false};
					Iris.error(Printer.errorToString(e, false), pos);
					var hscript:HScript = cast (Iris.instances.get(scriptPath), HScript);
				}
				if(hscript != null) hscript.destroy();
				hscript = null;
			}
		}
		#end

		#if PSYCH_WATERMARKS // PSYCH LOADING SCREEN
		var bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.setGraphicSize(Std.int(FlxG.width));
		bg.color = 0xFFD16FFF;
		bg.updateHitbox();
		addBehindBar(bg);
	
		loadingText = new FlxText(520, 600, 400, Language.getPhrase('now_loading', 'Now Loading', ['...']), 32);
		loadingText.antialiasing = ClientPrefs.data.antialiasing;
		loadingText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, LEFT, OUTLINE_FAST, FlxColor.BLACK);
		loadingText.borderSize = 2;
		addBehindBar(loadingText);
	
		logo = new FlxSprite(0, 0).loadGraphic(Paths.image('loading_screen/icon'));
		logo.antialiasing = ClientPrefs.data.antialiasing;
		logo.scale.set(0.75, 0.75);
		logo.updateHitbox();
		logo.screenCenter();
		logo.x -= 50;
		logo.y -= 40;
		addBehindBar(logo);

		#else // BASE GAME LOADING SCREEN
		// 选项开启：整屏城市插画，不叠 funkay；关闭：沿用 funkay 盖板。
		// 过渡幕布（CustomFadeTransition）始终是 funkay，不随这个开关变化。
		var cityBg:FlxSprite = ClientPrefs.data.loadingCityBg ? createCityBackdrop() : null;
		if (cityBg != null)
		{
			addBehindBar(cityBg);
		}
		else
		{
			// 和 CustomFadeTransition 共用同一张合成盖板，交接瞬间不会跳色或跳位
			var bg = new FlxSprite().loadGraphic(LoadingCover.build(FlxG.width, FlxG.height));
			bg.scrollFactor.set();
			bg.screenCenter();
			addBehindBar(bg);
		}
		#end
		
		// loading 过渡用不透明的纯色盖板接管画面：进场时上一段过渡刚把同一张盖板铺满到 1.0，
		// 这里再淡入一遍只会二次重影，而且会空转 fadeInDuration 秒（进度条这期间还是 alpha 0），
		// 所以盖板模式下直接满不透明接手
		if (usesCoverTransition())
		{
			isFadingIn = false;
			barGroup.alpha = 1;
		}
		else
		{
			// 设置所有元素初始透明度为0（完全透明），然后开始渐变进入
			setAllAlpha(0.0);
			isFadingIn = true;
			fadeInTimer = 0;
			fadeInAlpha = 0;

			// 进度条在渐变进入期间不可见
			barGroup.alpha = 0;
		}
		
		super.create();

		if (stateChangeDelay <= 0 && checkLoaded())
		{
			dontUpdate = true;
			onLoad();
		}
	}

	function addBehindBar(obj:flixel.FlxBasic)
	{
		insert(members.indexOf(barGroup), obj);
	}

	// loading 屏专用的城市背景；缺图返回 null，调用方退回 funkay 盖板
	function createCityBackdrop():FlxSprite
	{
		if (!Paths.fileExists('images/loading_screen/city.png', IMAGE)) return null;

		var spr:FlxSprite = new FlxSprite().loadGraphic(Paths.image('loading_screen/city'));
		spr.antialiasing = ClientPrefs.data.antialiasing;
		spr.scrollFactor.set();

		// 铺满屏幕（cover），不拉伸变形
		var fit:Float = Math.max(FlxG.width / spr.width, FlxG.height / spr.height) * 1.01;
		spr.setGraphicSize(Std.int(spr.width * fit), Std.int(spr.height * fit));
		spr.updateHitbox();
		spr.screenCenter();
		return spr;
	}

	// loading 过渡是全程不透明的纯色盖板，没有 alpha 淡入淡出可言
	public static inline function usesCoverTransition():Bool
	{
		return ClientPrefs.data.transitionType == "loading";
	}

	// 设置所有加载界面元素的透明度
	function setAllAlpha(alpha:Float)
	{
		if (usesCoverTransition()) return;

		#if PSYCH_WATERMARKS
		for (member in members)
		{
			if (Std.isOfType(member, FlxSprite))
			{
				var sprite:FlxSprite = cast member;
				sprite.alpha = alpha;
			}
			else if (Std.isOfType(member, FlxText))
			{
				var text:FlxText = cast member;
				text.alpha = alpha;
			}
			else if (Std.isOfType(member, FlxSpriteGroup))
			{
				var group:FlxSpriteGroup = cast member;
				group.alpha = alpha;
			}
		}
		#else
		for (member in members)
		{
			if (Std.isOfType(member, FlxSprite))
			{
				var sprite:FlxSprite = cast member;
				sprite.alpha = alpha;
			}
			else if (Std.isOfType(member, FlxText))
			{
				var text:FlxText = cast member;
				text.alpha = alpha;
			}
			else if (Std.isOfType(member, FlxSpriteGroup))
			{
				var group:FlxSpriteGroup = cast member;
				group.alpha = alpha;
			}
		}
		#end
	}

	var transitioning:Bool = false;
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (dontUpdate) return;

		// 处理渐变进入效果
		if (isFadingIn)
		{
			fadeInTimer += elapsed;
			fadeInAlpha = fadeInTimer / fadeInDuration;
			
			if (fadeInAlpha >= 1)
			{
				// 渐变进入完成
				fadeInAlpha = 1;
				isFadingIn = false;
				setAllAlpha(1.0);
				// 显示进度条
				barGroup.alpha = 1;
			}
			else
			{
				setAllAlpha(fadeInAlpha);
			}
			return; // 在渐变进入期间不处理其他逻辑
		}

		if (!transitioning)
		{
			if (!finishedLoading && checkLoaded())
			{
				if(stateChangeDelay <= 0)
				{
					transitioning = true;
					// 开始渐变透明效果
					startFadeOut();
					return;
				}
				else stateChangeDelay = Math.max(0, stateChangeDelay - elapsed);
			}
			intendedPercent = loaded / loadMax;
		}

		if (curPercent != intendedPercent)
		{
			if (Math.abs(curPercent - intendedPercent) < 0.001) curPercent = intendedPercent;
			else curPercent = FlxMath.lerp(intendedPercent, curPercent, Math.exp(-elapsed * 15));

			bar.scale.x = barWidth * curPercent;
			bar.updateHitbox();
		}
		
		// 处理渐变透明效果
		if (isFadingOut)
		{
			fadeOutTimer += elapsed;
			fadeOutAlpha = 1 - (fadeOutTimer / fadeOutDuration);
			
			if (fadeOutAlpha <= 0)
			{
				// 渐变完成，切换到目标状态
				fadeOutAlpha = 0;
				isFadingOut = false;
				onLoad();
			}
			else
			{
				setAllAlpha(fadeOutAlpha);
			}
		}
		else if (isFinishing)
		{
			// 盖板模式收尾：不做淡出，等进度条补满就交棒
			finishTimer -= elapsed;
			if (finishTimer <= 0)
			{
				isFinishing = false;
				onLoad();
			}
		}
		
		#if HSCRIPT_ALLOWED
		if(hscript != null)
		{
			if(hscript.exists('onUpdate')) hscript.call('onUpdate', [elapsed]);
			return;
		}
		#end

		#if PSYCH_WATERMARKS // PSYCH LOADING SCREEN
		timePassed += elapsed;
		shakeFl += elapsed * 3000;
		var dots:String = '';
		switch(Math.floor(timePassed % 1 * 3))
		{
			case 0:
				dots = '.';
			case 1:
				dots = '..';
			case 2:
				dots = '...';
		}
		loadingText.text = Language.getPhrase('now_loading', 'Now Loading{1}', [dots]);

		if(!spawnedPessy)
		{
			if(!transitioning && controls.ACCEPT)
			{
				shakeMult = 1;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				pressedTimes++;
			}
			shakeMult = Math.max(0, shakeMult - elapsed * 5);
			logo.offset.x = Math.sin(shakeFl * Math.PI / 180) * shakeMult * 100;

			if(pressedTimes >= 5)
			{
				FlxG.camera.fade(0xAAFFFFFF, 0.5, true);
				logo.visible = false;
				spawnedPessy = true;
				stateChangeDelay = 5;
				FlxG.sound.play(Paths.sound('secret'));

				pessy = new FlxSprite(700, 140);
				pessy.frames = Paths.getSparrowAtlas('loading_screen/pessy');
				pessy.animation.addByPrefix('run', 'run', 24, true);
				pessy.animation.addByPrefix('spin', 'spin', 24, true);
				pessy.antialiasing = ClientPrefs.data.antialiasing;
				pessy.flipX = (logo.offset.x > 0);
				pessy.visible = false;

				new FlxTimer().start(0.01, function(tmr:FlxTimer) {
					pessy.x = FlxG.width + 200;
					pessy.velocity.x = -1100;
					if(pessy.flipX)
					{
						pessy.x = -pessy.width - 200;
						pessy.velocity.x *= -1;
					}
		
					pessy.visible = true;
					pessy.animation.play('run', true);
					#if ACHIEVEMENTS_ALLOWED Achievements.unlock('pessy_easter_egg'); #end
					
					insert(members.indexOf(loadingText), pessy);
				});
			}
		}
		else if(!isSpinning && (pessy.flipX && pessy.x > FlxG.width) || (!pessy.flipX && pessy.x < -pessy.width))
		{
			isSpinning = true;
			pessy.animation.play('spin', true);
			pessy.flipX = false;
			pessy.x = 500;
			pessy.y = FlxG.height + 500;
			pessy.velocity.x = 0;
			FlxTween.tween(pessy, {y: 10}, 0.65, {ease: FlxEase.quadOut});
		}
		#end
	}
	
	// 开始渐变透明效果
	function startFadeOut()
	{
		// 盖板模式：淡出等于把下面的黑底露出来，正是"中间黑屏一下"的来源。
		// 这里只留极短时间让进度条补到 100%，画面始终不透明地交给目标状态自己的淡出
		if (usesCoverTransition())
		{
			isFinishing = true;
			finishTimer = finishDelay;
			return;
		}

		isFadingOut = true;
		fadeOutTimer = 0;
		fadeOutAlpha = 1;
	}

	#if HSCRIPT_ALLOWED
	override function destroy()
	{
		if(hscript != null)
		{
			if(hscript.exists('onDestroy')) hscript.call('onDestroy');
			hscript.destroy();
		}
		hscript = null;
		super.destroy();
	}
	#end
	
	var finishedLoading:Bool = false;
	function onLoad()
	{
		final cover:Bool = usesCoverTransition();
		_loaded();

		if (stopMusic && FlxG.sound.music != null)
			FlxG.sound.music.stop();

		// ★ 盖板模式不能把相机藏掉：藏掉整帧就是纯黑，而这里到目标界面接过画面还有一帧以上，
		// 那几帧黑屏就是切换时"闪黑一下"的直接来源。盖板留着，交给目标界面的 trans-in 淡出
		if (!cover) FlxG.camera.visible = false;
		MusicBeatState.switchState(target);
		transitioning = true;
		finishedLoading = true;
	}

	static function _loaded()
	{
		loaded = 0;
		loadMax = 0;
		initialThreadCompleted = true;
		isIntrusive = false;

		// 'fade' / 'loading' 都靠目标界面自己的 trans-in 接手淡出，这里跳过 LoadingState 的 trans-out。
		// loading 模式下的 trans-out 只会把同一张盖板再淡入一遍（画面上什么都没变），
		// 白白多等 0.5 秒；更早之前那 0.5 秒还被 camera.visible=false 变成了纯黑
		final transType:String = ClientPrefs.data.transitionType;
		if (transType == 'fade' || transType == 'loading') FlxTransitionableState.skipNextTransIn = true;
		#if sys
		if (threadPool != null) threadPool.shutdown(); // kill all workers safely
		threadPool = null;
		mutex = null;
		#end
	}

	public static function checkLoaded():Bool
	{
		for (key => bitmap in requestedBitmaps)
		{
			// pin：预载出来的图此刻还没有任何 sprite 引用（useCount 还是 0），
			// 不额外加一道引用的话，进 PlayState 时那次 clearStoredMemory 会把它当垃圾收掉。
			//
			// 预载是否上传显存按显卡分档（MemoryStats.shouldPreloadToVRAM）：
			//   auto → 显存 >= 10GB 才传（12GB 卡进歌不用现传，峰值也放得下）；
			//   off  → 一律不上传，运行期第一次索取时再传（6GB 卡必须这样，否则预载就溢出）。
			var preloadGPU:Bool = MemoryStats.shouldPreloadToVRAM();
			var graphic:FlxGraphic = (bitmap != null) ? Paths.cacheBitmap(originalBitmapKeys.get(key), null, bitmap, preloadGPU) : null;
			if (graphic != null) Paths.pinGraphic(graphic);
			else trace('failed to cache image $key');
		}
		requestedBitmaps.clear();
		originalBitmapKeys.clear();
		// trace('we checked if loaded');
		return (loaded >= loadMax && initialThreadCompleted);
	}

	public static function loadNextDirectory()
	{
		var directory:String = 'shared';
		var weekDir:String = StageData.forceNextDirectory;
		StageData.forceNextDirectory = null;

		if (weekDir != null && weekDir.length > 0 && weekDir != '') directory = weekDir;

		Paths.setCurrentLevel(directory);
		trace('Setting asset folder to ' + directory);
	}

	static var isIntrusive:Bool = false;
	static function getNextState(target:FlxState, stopMusic = false, intrusive:Bool = true):FlxState
	{
		#if !SHOW_LOADING_SCREEN
		intrusive = false;
		#end

		LoadingState.isIntrusive = intrusive;
		_startPool();
		loadNextDirectory();

		if(intrusive)
		{
			// 盖板模式：上一步的过渡已经把同一张纯色盖板铺满到 1.0，LoadingState 自己再叠一层
			// trans-in 只是重复绘制（还会把进度条压在下面淡入），这里直接跳过
			if (usesCoverTransition()) FlxTransitionableState.skipNextTransOut = true;
			return new LoadingState(target, stopMusic);
		}
		
		if (stopMusic && FlxG.sound.music != null)
			FlxG.sound.music.stop();

		while(true)
		{
			if(checkLoaded())
			{
				_loaded();
				break;
			}
			else
			{
				#if sys
				Sys.sleep(0.001);
				#else
				break;
				#end
			}
		}
		return target;
	}

	static var imagesToPrepare:Array<String> = [];
	static var soundsToPrepare:Array<String> = [];
	static var musicToPrepare:Array<String> = [];
	static var songsToPrepare:Array<String> = [];
	public static function prepare(images:Array<String> = null, sounds:Array<String> = null, music:Array<String> = null)
	{
		if (images != null) imagesToPrepare = imagesToPrepare.concat(images);
		if (sounds != null) soundsToPrepare = soundsToPrepare.concat(sounds);
		if (music != null) musicToPrepare = musicToPrepare.concat(music);
	}

	static var initialThreadCompleted:Bool = true;
	static var dontPreloadDefaultVoices:Bool = false;
	static function _startPool()
	{
		#if sys
		#if MULTITHREADED_LOADING
		// Due to the Main thread and Discord thread, we decrease it by 2.
		var threadCount:Int = Std.int(Math.max(1, getCPUThreadsCount() - #if DISCORD_ALLOWED 2 #else 1 #end));
		#else
		var threadCount:Int = 1;
		#end
		threadPool = new FixedThreadPool(threadCount);
		#end
	}

	public static function prepareToSong()
	{
		if(PlayState.SONG == null)
		{
			imagesToPrepare = [];
			soundsToPrepare = [];
			musicToPrepare = [];
			songsToPrepare = [];
			loaded = 0;
			loadMax = 0;
			initialThreadCompleted = true;
			isIntrusive = false;
			return;
		}

		_startPool();
		imagesToPrepare = [];
		soundsToPrepare = [];
		musicToPrepare = [];
		songsToPrepare = [];

		initialThreadCompleted = false;
		var threadsCompleted:Int = 0;
		var threadsMax:Int = 0;
		function completedThread()
		{
			threadsCompleted++;
			if(threadsCompleted == threadsMax)
			{
				clearInvalids();
				startThreads();
				initialThreadCompleted = true;
			}
		}

		var song:SwagSong = PlayState.SONG;
		var folder:String = Paths.formatToSongPath(Song.loadedSongName);
		new Future<Bool>(() -> {
			// LOAD NOTE IMAGE
			var noteSkin:String = Note.defaultNoteSkin;
			if(PlayState.SONG.arrowSkin != null && PlayState.SONG.arrowSkin.length > 1) noteSkin = PlayState.SONG.arrowSkin;
	
			var customSkin:String = noteSkin + Note.getNoteSkinPostfix();
			if(Paths.fileExists('images/$customSkin.png', IMAGE)) noteSkin = customSkin;
			imagesToPrepare.push(noteSkin);
			//

			// LOAD NOTE SPLASH IMAGE
			var noteSplash:String = NoteSplash.defaultNoteSplash;
			if(PlayState.SONG.splashSkin != null && PlayState.SONG.splashSkin.length > 0) noteSplash = PlayState.SONG.splashSkin;
			else noteSplash += NoteSplash.getSplashSkinPostfix();
			imagesToPrepare.push(noteSplash);

			try
			{
				var path:String = Paths.json('$folder/preload');
				var json:Dynamic = null;

				var rawPreload:String = Paths.assetText(path);
				if (rawPreload != null) json = Json.parse(rawPreload);

				if(json != null)
				{
					var imgs:Array<String> = [];
					var snds:Array<String> = [];
					var mscs:Array<String> = [];
					for (asset in Reflect.fields(json))
					{
						var filters:Int = Reflect.field(json, asset);
						var asset:String = asset.trim();

						if(filters < 0 || StageData.validateVisibility(filters))
						{
							if(asset.startsWith('images/'))
								imgs.push(asset.substr('images/'.length));
							else if(asset.startsWith('sounds/'))
								snds.push(asset.substr('sounds/'.length));
							else if(asset.startsWith('music/'))
								mscs.push(asset.substr('music/'.length));
						}
					}
					prepare(imgs, snds, mscs);
				}
			}
			catch(e:Dynamic) {}

			// lua 脚本静态解析（ClientPrefs.data.luaScriptParser 决定是否启用）。
			// 放在这一段是因为此处 PlayState.SONG 已就绪，且早于 clearInvalids()，
			// 抽出来的资源才能被正常校验并入队。
			LuaScriptPreload.scanSong();
			return true;
		}, isIntrusive)
		.then((_) -> new Future<Bool>(() -> {
			if (song.stage == null || song.stage.length < 1)
				song.stage = StageData.vanillaSongStage(folder);

			var stageData:StageFile = StageData.getStageFile(song.stage);
			if (stageData != null)
			{
				var imgs:Array<String> = [];
				var snds:Array<String> = [];
				var mscs:Array<String> = [];
				if(stageData.preload != null)
				{
					for (asset in Reflect.fields(stageData.preload))
					{
						var filters:Int = Reflect.field(stageData.preload, asset);
						var asset:String = asset.trim();

						if(filters < 0 || StageData.validateVisibility(filters))
						{
							if(asset.startsWith('images/'))
								imgs.push(asset.substr('images/'.length));
							else if(asset.startsWith('sounds/'))
								snds.push(asset.substr('sounds/'.length));
							else if(asset.startsWith('music/'))
								mscs.push(asset.substr('music/'.length));
						}
					}
				}
				
				if (stageData.objects != null)
				{
					for (sprite in stageData.objects)
					{
						if(sprite.type == 'sprite' || sprite.type == 'animatedSprite')
							if((sprite.filters < 0 || StageData.validateVisibility(sprite.filters)) && !imgs.contains(sprite.image))
								imgs.push(sprite.image);
					}
				}
				prepare(imgs, snds, mscs);
			}

			songsToPrepare.push('$folder/Inst');

			var player1:String = song.player1;
			var player2:String = song.player2;
			var gfVersion:String = song.gfVersion;
			var prefixVocals:String = song.needsVoices ? '$folder/Voices' : null;
			if (gfVersion == null) gfVersion = 'gf';

			dontPreloadDefaultVoices = false;
			preloadCharacter(player1, prefixVocals);
			if (!dontPreloadDefaultVoices && prefixVocals != null)
			{
				if(Paths.fileExists('$prefixVocals-Player.${Paths.SOUND_EXT}', SOUND, false, 'songs') && Paths.fileExists('$prefixVocals-Opponent.${Paths.SOUND_EXT}', SOUND, false, 'songs'))
				{
					songsToPrepare.push('$prefixVocals-Player');
					songsToPrepare.push('$prefixVocals-Opponent');
				}
				else if(Paths.fileExists('$prefixVocals.${Paths.SOUND_EXT}', SOUND, false, 'songs'))
					songsToPrepare.push(prefixVocals);
			}

			if (player2 != player1)
			{
				threadsMax++;
				runPreload(() -> {
					try { preloadCharacter(player2, prefixVocals); } catch (e:Dynamic) {}
					completedThread();
				});
			}
			if (!stageData.hide_girlfriend && gfVersion != player2 && gfVersion != player1)
			{
				threadsMax++;
				runPreload(() -> {
					try { preloadCharacter(gfVersion); } catch (e:Dynamic) {}
					completedThread();
				});
			}

			if(threadsCompleted == threadsMax)
			{
				clearInvalids();
				startThreads();
				initialThreadCompleted = true;
			}
			return true;
		}, isIntrusive))
		.onError((err:Dynamic) -> {
			trace('ERROR! while preparing song: $err');
		});
	}

	public static function clearInvalids()
	{
		clearInvalidFrom(imagesToPrepare, 'images', '.png', IMAGE);
		clearInvalidFrom(soundsToPrepare, 'sounds', '.${Paths.SOUND_EXT}', SOUND);
		clearInvalidFrom(musicToPrepare, 'music',' .${Paths.SOUND_EXT}', SOUND);
		clearInvalidFrom(songsToPrepare, 'songs', '.${Paths.SOUND_EXT}', SOUND, 'songs');

		for (arr in [imagesToPrepare, soundsToPrepare, musicToPrepare, songsToPrepare])
			while (arr.contains(null))
				arr.remove(null);
	}

	static function clearInvalidFrom(arr:Array<String>, prefix:String, ext:String, type:AssetType, ?parentFolder:String = null)
	{
		for (folder in arr.copy())
		{
			var nam:String = folder.trim();
			#if sys
			if(nam.endsWith('/'))
			{
				for (subfolder in Mods.directoriesWithFile(Paths.getSharedPath(), '$prefix/$nam'))
				{
					for (file in FileSystem.readDirectory(subfolder))
					{
						if(file.endsWith(ext))
						{
							var toAdd:String = nam + haxe.io.Path.withoutExtension(file);
							if(!arr.contains(toAdd)) arr.push(toAdd);
						}
					}
				}

				//trace('Folder detected! ' + folder);
			}
			#end
		}

		var i:Int = 0;
		while(i < arr.length)
		{

			var member:String = arr[i];
			var myKey = '$prefix/$member$ext';
			if(parentFolder == 'songs') myKey = '$member$ext';

			//trace('attempting on $prefix: $myKey');
			var doTrace:Bool = false;
			if(member.endsWith('/') || (!Paths.fileExists(myKey, type, false, parentFolder) && (doTrace = true)))
			{
				arr.remove(member);
				if(doTrace) trace('Removed invalid $prefix: $member');
			}
			else i++;
		}
	}

	public static function startThreads()
	{
		#if sys
		mutex = new Mutex();
		#end
		loadMax = imagesToPrepare.length + soundsToPrepare.length + musicToPrepare.length + songsToPrepare.length;
		loaded = 0;

		//then start threads
		_threadFunc();
	}

	static function _threadFunc()
	{
		_startPool();
		for (sound in soundsToPrepare) initThread(() -> preloadSound('sounds/$sound'), 'sound $sound');
		for (music in musicToPrepare) initThread(() -> preloadSound('music/$music'), 'music $music');
		for (song in songsToPrepare) initThread(() -> preloadSound(song, 'songs', true, false), 'song $song');

		// for images, they get to have their own thread
		for (image in imagesToPrepare) initThread(() -> preloadGraphic(image), 'image $image');
	}

	#if sys
	inline static function runPreload(func:Void->Void) { threadPool.run(func); }
	inline static function lockAssets() { if (mutex != null) mutex.acquire(); }
	inline static function unlockAssets() { if (mutex != null) mutex.release(); }
	#else
	// HTML5 无 sys.thread：预载同步执行，锁退化为空操作。
	inline static function runPreload(func:Void->Void) { func(); }
	inline static function lockAssets() {}
	inline static function unlockAssets() {}
	#end

	static function initThread(func:Void->Dynamic, traceData:String)
	{
		// trace('scheduled $func in threadPool');
		#if debug
		#if sys
		var threadSchedule = Sys.time();
		#end
		#end
		runPreload(() -> {
			#if debug
			#if sys
			var threadStart = Sys.time();
			trace('$traceData took ${threadStart - threadSchedule}s to start preloading');
			#end
			#end

			try {
				if (func() != null) {
					#if debug
					#if sys
					var diff = Sys.time() - threadStart;
					trace('finished preloading $traceData in ${diff}s');
					#else
					trace('finished preloading $traceData');
					#end
					#end
				} else trace('ERROR! fail on preloading $traceData ');
			}
			catch(e:Dynamic) {
				trace('ERROR! fail on preloading $traceData: $e');
			}
			// mutex.acquire();
			loaded++;
			// mutex.release();
		});
	}

	inline private static function preloadCharacter(char:String, ?prefixVocals:String)
	{
		try
		{
			var path:String = Paths.getPath('characters/$char.json', TEXT);
			var character:Dynamic = Json.parse(Paths.assetText(path));

			var isAnimateAtlas:Bool = false;
			var img:String = character.image;
			img = img.trim();
			#if flxanimate
			// 与 Character.loadCharacterFile 同口径：按资源根优先级判定，别用 getPath 全链探测
			isAnimateAtlas = Paths.isAnimateAtlasImage(img, path);
			#end

			if(!isAnimateAtlas)
			{
				var split:Array<String> = img.split(',');
				for (file in split)
				{
					imagesToPrepare.push(file.trim());
				}
			}
			#if flxanimate
			else
			{
				// 图集角色只会有一个 image（多图集是 sparrow 的机制），取首键避免逗号串拼出无效路径
				var atlasKey:String = img.split(',')[0].trim();
				for (i in 0...10)
				{
					var st:String = '$i';
					if(i == 0) st = '';
	
					if(Paths.fileExists('images/$atlasKey/spritemap$st.png', IMAGE))
					{
						//trace('found Sprite PNG');
						imagesToPrepare.push('$atlasKey/spritemap$st');
						break;
					}
				}
			}
			#end
	
			if (prefixVocals != null && character.vocals_file != null && character.vocals_file.length > 0)
			{
				songsToPrepare.push(prefixVocals + "-" + character.vocals_file);
				if(char == PlayState.SONG.player1) dontPreloadDefaultVoices = true;
			}
		}
		catch(e:haxe.Exception)
		{
			trace(e.details());
		}
	}

	// thread safe sound loader
	static function preloadSound(key:String, ?path:String, ?modsAllowed:Bool = true, ?beepOnNull:Bool = true):Null<Sound>
	{
		var file:String = Paths.getPath(Language.getFileTranslation(key) + '.${Paths.SOUND_EXT}', SOUND, path, modsAllowed);

		//trace('precaching sound: $file');
		if(!Paths.currentTrackedSounds.exists(file))
		{
			if (Paths.assetExists(file, SOUND))
			{
				var sound:Sound = #if sys Sound.fromFile(file) #else OpenFlAssets.getSound(file, false) #end;
				lockAssets();
				Paths.currentTrackedSounds.set(file, sound);
				unlockAssets();
			}
			else if (beepOnNull)
			{
				trace('SOUND NOT FOUND: $key, PATH: $path');
				FlxG.log.error('SOUND NOT FOUND: $key, PATH: $path');
				return FlxAssets.getSoundAddExtension('flixel/sounds/beep');
			}
		}
		lockAssets();
		Paths.markAssetUsed(file);
		Paths.pinSound(file);
		unlockAssets();

		return Paths.currentTrackedSounds.get(file);
	}

	// thread safe sound loader
	static function preloadGraphic(key:String):Null<BitmapData>
	{
		try {
			var requestKey:String = 'images/$key';
			#if TRANSLATIONS_ALLOWED requestKey = Language.getFileTranslation(requestKey); #end
			if(requestKey.lastIndexOf('.') < 0) requestKey += '.png';

			// 与 Paths.image() 共用同一套解析：缓存键 = 实际文件路径。
			// 这样预加载写进去的东西，运行期 Paths.image() 才真的能命中（旧键带 mod/content 后缀，永远 miss）。
			var resolved = Paths.resolveImage(requestKey);
			var cacheKey:String = resolved.key;

			if (!Paths.currentTrackedAssets.exists(cacheKey))
			{
				var file:String = resolved.file;
				if (Paths.assetExists(file, IMAGE))
				{
					#if sys
					var bitmap:BitmapData = BitmapData.fromFile(file);
					#else
					var bitmap:BitmapData = OpenFlAssets.getBitmapData(file, false);
					#end

					lockAssets();
					requestedBitmaps.set(file, bitmap);
					originalBitmapKeys.set(file, cacheKey);
					unlockAssets();
					return bitmap;
				}
				else trace('no such image $key exists');
			}

			var cached = Paths.currentTrackedAssets.get(cacheKey);
			return cached == null ? null : cached.bitmap;
		}
		catch(e:haxe.Exception)
		{
			trace('ERROR! fail on preloading image $key');
		}

		return null;
	}
	
	#if cpp
	@:functionCode('
		return std::thread::hardware_concurrency();
    	')
	@:noCompletion
    	public static function getCPUThreadsCount():Int
    	{
        	return -1;
    	}
    	#end
}