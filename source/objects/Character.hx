package objects;

import backend.animation.PsychAnimationController;

import flixel.util.FlxSort;
import flixel.util.FlxDestroyUtil;

import openfl.utils.Assets;
import haxe.Json;

import backend.Song;
import states.stages.objects.TankmenBG;

typedef CharacterFile = {
	var animations:Array<AnimArray>;
	var image:String;
	var scale:Float;
	var sing_duration:Float;
	var healthicon:String;

	var position:Array<Float>;
	var camera_position:Array<Float>;

	var flip_x:Bool;
	var no_antialiasing:Bool;
	var healthbar_colors:Array<Int>;
	var vocals_file:String;
	@:optional var _editor_isPlayer:Null<Bool>;
}

typedef AnimArray = {
	var anim:String;
	var name:String;
	var fps:Int;
	var loop:Bool;
	var indices:Array<Int>;
	var offsets:Array<Int>;
	@:optional var flip_x:Bool; // atlas 专用：逐动画翻转（美术朝向不一致的图集用）
}

class Character extends FlxSprite
{
	/**
	 * In case a character is missing, it will use this on its place
	**/
	public static final DEFAULT_CHARACTER:String = 'bf';

	public var animOffsets:Map<String, Array<Dynamic>>;
	public var debugMode:Bool = false;
	public var extraData:Map<String, Dynamic> = new Map<String, Dynamic>();

	public var isPlayer:Bool = false;
	public var curCharacter:String = DEFAULT_CHARACTER;

	public var holdTimer:Float = 0;
	public var heyTimer:Float = 0;
	public var specialAnim:Bool = false;
	public var animationNotes:Array<Dynamic> = [];
	public var stunned:Bool = false;
	public var singDuration:Float = 4; //Multiplier of how long a character holds the sing pose
	public var idleSuffix:String = '';
	public var danceIdle:Bool = false; //Character use "danceLeft" and "danceRight" instead of "idle"
	public var skipDance:Bool = false;

	public var healthIcon:String = 'face';
	public var animationsArray:Array<AnimArray> = [];

	public var positionArray:Array<Float> = [0, 0];
	public var cameraPosition:Array<Float> = [0, 0];
	public var healthColorArray:Array<Int> = [255, 0, 0];

	public var missingCharacter:Bool = false;
	public var missingText:FlxText;
	public var hasMissAnimations:Bool = false;
	public var vocalsFile:String = '';

	//Used on Character Editor
	public var imageFile:String = '';
	public var jsonScale:Float = 1;
	public var noAntialiasing:Bool = false;
	public var originalFlipX:Bool = false;
	/** atlas 专用：逐动画翻转（json 动画条目可选字段 `flip_x`），解决同一图集内美术朝向不一致 */
	public var animFlipXMap:Map<String, Bool> = new Map();
	/** 当前动画的逐动画翻转状态（copyAtlasValues 时与整体 flipX 异或） */
	public var animFlipX:Bool = false;
	/** 动画别名（json `anim_aliases`）：引擎请求的名字 → 本角色实际有的名字，例如 `singUP-alt → ugh` */
	public var animAliases:Map<String, String> = new Map();
	public var editorIsPlayer:Null<Bool> = null;

	public function new(x:Float, y:Float, ?character:String = 'bf', ?isPlayer:Bool = false)
	{
		super(x, y);

		animation = new PsychAnimationController(this);

		animOffsets = new Map<String, Array<Dynamic>>();
		this.isPlayer = isPlayer;
		changeCharacter(character);
		
		switch(curCharacter)
		{
			case 'pico-speaker':
				skipDance = true;
				loadMappedAnims();
				playAnim("shoot1");
			case 'pico-blazin', 'darnell-blazin':
				skipDance = true;
		}
	}

	public function changeCharacter(character:String)
	{
		animationsArray = [];
		animOffsets = [];
		curCharacter = character;
		var characterPath:String = 'characters/$character.json';

		var path:String = Paths.getPath(characterPath, TEXT);
		// BF 新旧美术：内置 bf 换成 V-Slice 分尸图后，老 sparrow 版留在 bf-legacy.json 兜底。
		// mod 自带的 characters/bf.json 不动（mods/ 里优先命中的那份原样加载）。
		if (character == 'bf' && ClientPrefs.data.legacyBF && !path.startsWith('mods/'))
		{
			var legacyPath:String = Paths.getPath('characters/bf-legacy.json', TEXT);
			if (Paths.assetExists(legacyPath)) path = legacyPath;
		}
		if (!Paths.assetExists(path))
		{
			path = Paths.getSharedPath('characters/' + DEFAULT_CHARACTER + '.json'); //If a character couldn't be found, change him to BF just to prevent a crash
			missingCharacter = true;
			missingText = new FlxText(0, 0, 300, 'ERROR:\n$character.json', 16);
			missingText.antialiasing = ClientPrefs.data.antialiasing;
			missingText.alignment = CENTER;
		}

		try
		{
			loadCharacterFile(Json.parse(Paths.assetText(path)), path);
		}
		catch(e:Dynamic)
		{
			trace('Error loading character file of "$character": $e');
		}

		skipDance = false;
		hasMissAnimations = hasAnimation('singLEFTmiss') || hasAnimation('singDOWNmiss') || hasAnimation('singUPmiss') || hasAnimation('singRIGHTmiss');
		//trace('hasMiss=$hasMissAnimations  keys=' + [for (k in animOffsets.keys()) k]);
		recalculateDanceIdle();
		dance();
	}

	public function loadCharacterFile(json:Dynamic, ?characterJsonPath:String)
	{
		isAnimateAtlas = false;

		#if flxanimate
		// 按资源根优先级判定图集 / sparrow：不能用 getPath 全链探测，
		// 否则 mod 的同名 sparrow 角色会被 content / assets 里的同名图集目录顶掉
		isAnimateAtlas = Paths.isAnimateAtlasImage(json.image, characterJsonPath);
		#end

		scale.set(1, 1);
		updateHitbox();

		if(!isAnimateAtlas)
		{
			frames = Paths.getMultiAtlas(json.image.split(','));
		}
		#if flxanimate
		else
		{
			atlas = new FlxAnimate();
			atlas.showPivot = false;
			try
			{
				backend.Bread.crumb('char[' + curCharacter + '] atlas begin ' + json.image);
				Paths.loadAnimateAtlas(atlas, json.image);
				backend.Bread.crumb('char[' + curCharacter + '] atlas parsed');

				// 逐动画的额外图集（原版 `multianimateatlas`：死亡 / 变体动画常放在另一张分尸图里）。
				// 引擎的角色 json 只有 `image` 一个字段，所以额外图集写在动画条目自己的 `assetPath` 上，
				// 这里收集去重后逐份并进来。
				var extraAtlasPaths:Array<String> = [];
				var rawAnims:Array<Dynamic> = cast json.animations;
				if (rawAnims != null)
				{
					for (anim in rawAnims)
					{
						var extra:String = anim.assetPath;
						if (extra == null || extra.length < 1 || extraAtlasPaths.contains(extra)) continue;
						extraAtlasPaths.push(extra);
					}
				}
				for (extra in extraAtlasPaths)
				{
					backend.Bread.crumb('char[' + curCharacter + '] extra atlas ' + extra);
					atlas.addExtraAtlas(extra);
					backend.Bread.crumb('char[' + curCharacter + '] extra atlas done');
				}
				backend.Bread.crumb('char[' + curCharacter + '] atlas ok');
			}
			catch(e:haxe.Exception)
			{
				FlxG.log.warn('Could not load atlas ${json.image}: $e');
				trace(e.stack);
			}
		}
		#end

		imageFile = json.image;
		jsonScale = json.scale;
		if(json.scale != 1) {
			scale.set(jsonScale, jsonScale);
			updateHitbox();
		}

		// positioning
		positionArray = json.position;
		cameraPosition = json.camera_position;

		// data
		healthIcon = json.healthicon;
		singDuration = json.sing_duration;
		flipX = (json.flip_x != isPlayer);
		healthColorArray = (json.healthbar_colors != null && json.healthbar_colors.length > 2) ? json.healthbar_colors : [161, 161, 161];
		vocalsFile = json.vocals_file != null ? json.vocals_file : '';
		originalFlipX = (json.flip_x == true);
		editorIsPlayer = json._editor_isPlayer;

		// antialiasing
		noAntialiasing = (json.no_antialiasing == true);
		antialiasing = ClientPrefs.data.antialiasing ? !noAntialiasing : false;

		// animations
		animationsArray = json.animations;
		// 动画别名：json 里 `"anim_aliases": {"singUP-alt": "ugh"}` ——
		// 用于 V-Slice 命名的角色补上 Psych 的触发点（引擎会按 altAnim 段自动请求 `singX-alt`）
		animAliases = new Map<String, String>();
		if(json.anim_aliases != null)
		{
			for(k in Reflect.fields(json.anim_aliases))
				animAliases.set(k, '' + Reflect.field(json.anim_aliases, k));
		}
		if(animationsArray != null && animationsArray.length > 0) {
			for (anim in animationsArray) {
				var animAnim:String = '' + anim.anim;
				var animName:String = '' + anim.name;
				var animFps:Int = anim.fps;
				var animLoop:Bool = !!anim.loop; //Bruh
				var animIndices:Array<Int> = anim.indices;

				if(!isAnimateAtlas)
				{
					if(animIndices != null && animIndices.length > 0)
						animation.addByIndices(animAnim, animName, animIndices, "", animFps, animLoop);
					else
						animation.addByPrefix(animAnim, animName, animFps, animLoop);
				}
				#if flxanimate
				else
				{
					// 防环版：图集里可能有与动画名同名的子符号（kazuha 的 idle），
					// 原版 addBySymbolIndices 会覆盖它造成渲染期无限递归 → 栈溢出闪退
					if(animIndices != null && animIndices.length > 0)
						atlas.safeAddBySymbolIndices(animAnim, animName, animIndices, animFps, animLoop);
					else
						atlas.anim.addBySymbol(animAnim, animName, animFps, animLoop);
					// 逐动画翻转（tankman 的 basic 包 idle/sing 与 extra 包美术朝向不一致）
					animFlipXMap.set(animAnim, (anim.flip_x == true));
				}
				#end

				if(anim.offsets != null && anim.offsets.length > 1) addOffset(anim.anim, anim.offsets[0], anim.offsets[1]);
				else addOffset(anim.anim, 0, 0);
			}
		}
		#if flxanimate
		if(isAnimateAtlas) copyAtlasValues();
		#end
		//trace('Loaded file to character ' + curCharacter);
	}

	override function update(elapsed:Float)
	{
		if(isAnimateAtlas) atlas.update(elapsed);

		if(debugMode || (!isAnimateAtlas && animation.curAnim == null) || (isAnimateAtlas && (atlas.anim.curInstance == null || atlas.anim.curSymbol == null)))
		{
			super.update(elapsed);
			return;
		}

		if(heyTimer > 0)
		{
			var rate:Float = (PlayState.instance != null ? PlayState.instance.playbackRate : 1.0);
			heyTimer -= elapsed * rate;
			if(heyTimer <= 0)
			{
				var anim:String = getAnimationName();
				if(specialAnim && (anim == 'hey' || anim == 'cheer'))
				{
					specialAnim = false;
					dance();
				}
				heyTimer = 0;
			}
		}
		else if(specialAnim && isAnimationFinished())
		{
			specialAnim = false;
			dance();
		}
		else if (getAnimationName().endsWith('miss') && isAnimationFinished())
		{
			dance();
			finishAnimation();
		}

		switch(curCharacter)
		{
			case 'pico-speaker':
				if(animationNotes.length > 0 && Conductor.songPosition > animationNotes[0][0])
				{
					var noteData:Int = 1;
					if(animationNotes[0][1] > 2) noteData = 3;

					noteData += FlxG.random.int(0, 1);
					playAnim('shoot' + noteData, true);
					animationNotes.shift();
				}
				// 播完回到末尾前 3 帧重播 —— pico-speaker 的「转枪」就在这几帧里，
				// 跳过这段枪就不转了。atlas 没有 animation.curAnim，帧数走 atlas.anim.length。
				if(isAnimationFinished())
				{
					var startAt:Int = 0;
					if(!isAnimateAtlas)
					{
						if(animation.curAnim != null) startAt = animation.curAnim.frames.length - 3;
					}
					#if flxanimate
					else startAt = atlas.anim.length - 3;
					#end
					if(startAt < 0) startAt = 0;
					playAnim(getAnimationName(), false, false, startAt);
				}
		}

		if (getAnimationName().startsWith('sing')) holdTimer += elapsed;
		else if(isPlayer) holdTimer = 0;

		if (!isPlayer && holdTimer >= Conductor.stepCrochet * (0.0011 #if FLX_PITCH / (FlxG.sound.music != null ? FlxG.sound.music.pitch : 1) #end) * singDuration)
		{
			dance();
			holdTimer = 0;
		}

		var name:String = getAnimationName();
		if(isAnimationFinished() && hasAnimation('$name-loop'))
			playAnim('$name-loop');

		super.update(elapsed);
	}

	inline public function isAnimationNull():Bool
	{
		return !isAnimateAtlas ? (animation.curAnim == null) : (atlas.anim.curInstance == null || atlas.anim.curSymbol == null);
	}

	var _lastPlayedAnimation:String;
	inline public function getAnimationName():String
	{
		return _lastPlayedAnimation;
	}

	public function isAnimationFinished():Bool
	{
		if(isAnimationNull()) return false;
		return !isAnimateAtlas ? animation.curAnim.finished : atlas.anim.finished;
	}

	public function finishAnimation():Void
	{
		if(isAnimationNull()) return;

		if(!isAnimateAtlas) animation.curAnim.finish();
		else atlas.anim.curFrame = atlas.anim.length - 1;
	}

	public function hasAnimation(anim:String):Bool
	{
		return animOffsets.exists(anim);
	}

	public var animPaused(get, set):Bool;
	private function get_animPaused():Bool
	{
		if(isAnimationNull()) return false;
		return !isAnimateAtlas ? animation.curAnim.paused : atlas.anim.isPlaying;
	}
	private function set_animPaused(value:Bool):Bool
	{
		if(isAnimationNull()) return value;
		if(!isAnimateAtlas) animation.curAnim.paused = value;
		else
		{
			if(value) atlas.pauseAnimation();
			else atlas.resumeAnimation();
		}

		return value;
	}

	public var danced:Bool = false;

	/**
	 * FOR GF DANCING SHIT
	 */
	public function dance()
	{
		if (!debugMode && !skipDance && !specialAnim)
		{
			if(danceIdle)
			{
				danced = !danced;

				if (danced)
					playAnim('danceRight' + idleSuffix);
				else
					playAnim('danceLeft' + idleSuffix);
			}
			else if(hasAnimation('idle' + idleSuffix))
				playAnim('idle' + idleSuffix);
		}
	}

	public function playAnim(AnimName:String, Force:Bool = false, Reversed:Bool = false, Frame:Int = 0):Void
	{
		// 没有这个动画时的回退，按优先级：
		//   1. json 里声明的别名（V-Slice 命名的角色，如 tankman 的 singUP-alt → ugh）
		//   2. 去掉 `-alt` 后缀，退回普通 sing（altAnim 段落自动加后缀，很多角色没有 -alt 变体）
		// 不能靠"同一符号再注册一条动画"来补 —— flxanimate 会把两条搅在一起（tankman 的 ugh 就是这么坏的）。
		if(!hasAnimation(AnimName))
		{
			var alias:String = animAliases.get(AnimName);
			if(alias != null && hasAnimation(alias))
				AnimName = alias;
			else if(AnimName.length > 4 && AnimName.endsWith('-alt'))
			{
				var baseAnim:String = AnimName.substr(0, AnimName.length - 4);
				if(hasAnimation(baseAnim)) AnimName = baseAnim;
			}
		}

		specialAnim = false;
		if(!isAnimateAtlas)
		{
			animation.play(AnimName, Force, Reversed, Frame);
		}
		else
		{
			atlas.anim.play(AnimName, Force, Reversed, Frame);
			atlas.update(0);
			animFlipX = (animFlipXMap.get(AnimName) == true);
		}
		_lastPlayedAnimation = AnimName;

		if (hasAnimation(AnimName))
		{
			var daOffset = animOffsets.get(AnimName);
			offset.set(daOffset[0], daOffset[1]);
		}
		//else offset.set(0, 0);

		if (curCharacter.startsWith('gf-') || curCharacter == 'gf')
		{
			if (AnimName == 'singLEFT')
				danced = true;

			else if (AnimName == 'singRIGHT')
				danced = false;

			if (AnimName == 'singUP' || AnimName == 'singDOWN')
				danced = !danced;
		}
	}

	function loadMappedAnims():Void
	{
		try
		{
			var songData:SwagSong = Song.getChart('picospeaker', Paths.formatToSongPath(Song.loadedSongName));
			if(songData != null)
				for (section in songData.notes)
					for (songNotes in section.sectionNotes)
						animationNotes.push(songNotes);

			TankmenBG.animationNotes = animationNotes;
			animationNotes.sort(sortAnims);
		}
		catch(e:Dynamic) {}
	}

	function sortAnims(Obj1:Array<Dynamic>, Obj2:Array<Dynamic>):Int
	{
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1[0], Obj2[0]);
	}

	public var danceEveryNumBeats:Int = 2;
	private var settingCharacterUp:Bool = true;
	public function recalculateDanceIdle() {
		var lastDanceIdle:Bool = danceIdle;
		danceIdle = (hasAnimation('danceLeft' + idleSuffix) && hasAnimation('danceRight' + idleSuffix));

		if(settingCharacterUp)
		{
			danceEveryNumBeats = (danceIdle ? 1 : 2);
		}
		else if(lastDanceIdle != danceIdle)
		{
			var calc:Float = danceEveryNumBeats;
			if(danceIdle)
				calc /= 2;
			else
				calc *= 2;

			danceEveryNumBeats = Math.round(Math.max(calc, 1));
		}
		settingCharacterUp = false;
	}

	public function addOffset(name:String, x:Float = 0, y:Float = 0)
	{
		animOffsets[name] = [x, y];
	}

	public function quickAnimAdd(name:String, anim:String)
	{
		animation.addByPrefix(name, anim, 24, false);
	}

	// Atlas support
	// special thanks ne_eo for the references, you're the goat!!
	#if sys
	@:allow(states.editors.CharacterEditorState)
	#end
	public var isAnimateAtlas(default, null):Bool = false;
	#if flxanimate
	public var atlas:FlxAnimate;
	public override function draw()
	{
		var lastAlpha:Float = alpha;
		var lastColor:FlxColor = color;
		if(missingCharacter)
		{
			alpha *= 0.6;
			color = FlxColor.BLACK;
		}

		if(isAnimateAtlas)
		{
			if(atlas.anim.curInstance != null)
			{
				copyAtlasValues();
				atlas.draw();
				alpha = lastAlpha;
				color = lastColor;
				if(missingCharacter && visible)
				{
					missingText.x = getMidpoint().x - 150;
					missingText.y = getMidpoint().y - 10;
					missingText.draw();
				}
			}
			return;
		}
		super.draw();
		if(missingCharacter && visible)
		{
			alpha = lastAlpha;
			color = lastColor;
			missingText.x = getMidpoint().x - 150;
			missingText.y = getMidpoint().y - 10;
			missingText.draw();
		}
	}

	public function copyAtlasValues()
	{
		@:privateAccess
		{
			atlas.cameras = cameras;
			atlas.scrollFactor = scrollFactor;
			atlas.scale = scale;
			atlas.offset = offset;
			atlas.origin = origin;
			atlas.x = x;
			atlas.y = y;
			atlas.angle = angle;
			atlas.alpha = alpha;
			atlas.visible = visible;
			atlas.flipX = (flipX != animFlipX);
			atlas.flipY = flipY;
			atlas.shader = shader;
			atlas.antialiasing = antialiasing;
			atlas.colorTransform = colorTransform;
			atlas.color = color;
		}
	}

	/**
	 * 当前帧渲染内容的 [左, 上, 宽, 高]（世界坐标）；atlas 角色的 width/height 恒为 0，不能用它算站位。
	 *
	 * ⚠️ `atlas.relativeX/relativeY` 是 flxanimate 在 `draw()` 里按 **「世界坐标 − 相机 scroll」** 量的
	 * （`drawLimb` 用的是 `getScreenPosition()`，矩阵交给 `camera.drawPixels` 后就是相机空间），
	 * 所以玩法中相机跟着角色跑时直接把它当世界坐标，包围盒会整体被推掉一个镜头位移。
	 * 这里加回 scroll —— 用法见 `StageErect` 的聚光灯、`PhillyErect` 的替身站位。
	 * 另外 `frameWidth/Height` 是 `draw()` 量出来的实际渲染尺寸，**已经含 scale / flip**，不要再乘。
	 */
	public function getVisualBounds():Array<Float>
	{
		if (!isAnimateAtlas)
			return [x, y, frameWidth * scale.x, frameHeight * scale.y];

		if (atlas == null || atlas.anim == null || atlas.anim.curInstance == null)
			return [x, y, 0, 0];

		// FlxAnimate.draw() 才会把当前帧的渲染边界写进 frameWidth/frameHeight/relativeX/Y。
		if (atlas.frameWidth <= 0 || atlas.frameHeight <= 0)
		{
			copyAtlasValues();
			var lastAlpha = atlas.alpha;
			atlas.alpha = 1;
			atlas.draw();
			atlas.alpha = lastAlpha;
		}
		var cam:FlxCamera = getDefaultCamera();
		var scrollX:Float = (cam != null) ? cam.scroll.x * scrollFactor.x : 0;
		var scrollY:Float = (cam != null) ? cam.scroll.y * scrollFactor.y : 0;
		return [x + atlas.relativeX + scrollX, y + atlas.relativeY + scrollY,
			atlas.frameWidth, atlas.frameHeight];
	}

	public override function destroy()
	{
		atlas = FlxDestroyUtil.destroy(atlas);
		super.destroy();
	}
	#end
}
