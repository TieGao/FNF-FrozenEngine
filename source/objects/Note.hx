package objects;

import backend.animation.PsychAnimationController;
import backend.NoteTypesConfig;

import shaders.RGBPalette;
import shaders.RGBPalette.RGBShaderReference;
import shaders.NoteHSV;

import backend.NoteSkinStyle;
import objects.StrumNote;

import flixel.math.FlxRect;
import states.PlayState;

using StringTools;

typedef EventNote = {
	strumTime:Float,
	event:String,
	value1:String,
	value2:String
}

typedef NoteSplashData = {
	disabled:Bool,
	texture:String,
	useGlobalShader:Bool, //breaks r/g/b but makes it copy default colors for your custom note
	useRGBShader:Bool,
	antialiasing:Bool,
	r:FlxColor,
	g:FlxColor,
	b:FlxColor,
	a:Float
}

/**
 * The note object used as a data structure to spawn and manage notes during gameplay.
 * 
 * If you want to make a custom note type, you should search for: "function set_noteType"
**/
class Note extends FlxSprite
{
	//This is needed for the hardcoded note types to appear on the Chart Editor,
	//It's also used for backwards compatibility with 0.1 - 0.3.2 charts.
	public static final defaultNoteTypes:Array<String> = [
		'', //Always leave this one empty pls
		'Alt Animation',
		'Hey!',
		'Hurt Note',
		'GF Sing',
		'No Animation',
		'Censor'
	];

	public var extraData:Map<String, Dynamic> = new Map<String, Dynamic>();

	public var strumTime:Float = 0;
	public var noteData:Int = 0;

	public var mustPress:Bool = false;
	public var canBeHit:Bool = false;
	public var tooLate:Bool = false;

	public var wasGoodHit:Bool = false;
	public var missed:Bool = false;

	public var ignoreNote:Bool = false;
	public var hitByOpponent:Bool = false;
	public var noteWasHit:Bool = false;
	public var prevNote:Note;
	public var nextNote:Note;

	public var spawned:Bool = false;

	public var tail:Array<Note> = []; // for sustains
	public var parent:Note;
	
	public var blockHit:Bool = false; // only works for player

	public var sustainLength:Float = 0;
	public var isSustainNote:Bool = false;
	public var noteType(default, set):String = null;

	public var eventName:String = '';
	public var eventLength:Int = 0;
	public var eventVal1:String = '';
	public var eventVal2:String = '';

	public var rgbShader:RGBShaderReference;
	public static var globalRgbShaders:Array<RGBPalette> = [];
	// 本音符的着色体系与当前贴图：noteStyle 决定走 RGBPalette 还是 HSV(ColorSwap)，见 updateNoteShader()
	public var noteStyle:String = NoteSkinStyle.RGB;
	public var skinPath:String = '';
	public var useRGBShader:Bool = true;
	// 特殊音符：自带贴图的音符（custom_notetypes / 脚本里 setProperty(...,'texture',...)）。
	// 这类贴图的颜色是画死的，Psych 1.0.4 在 reloadNote 里直接 rgbShader.enabled = false；
	// 本引擎同样默认不着色，ClientPrefs.specialNoteShading 打开才强制套当前体系。
	public var isSpecialNote:Bool = false;
	// shader 槽位默认只拍板一次（构造时的 reloadNote）；set_noteType 会带 force 再拍一次，见 updateNoteShader()
	var shaderDecided:Bool = false;
	public var inEditor:Bool = false;

	public var animSuffix:String = '';
	public var gfNote:Bool = false;
	public var earlyHitMult:Float = 1;
	public var lateHitMult:Float = 1;
	public var lowPriority:Bool = false;

	public static var SUSTAIN_SIZE:Int = 44;
	public static var swagWidth:Float = 160 * 0.7;
	public static var colArray:Array<String> = ['purple', 'blue', 'green', 'red'];

	// 每个键数的缩放因子只构建一次（static final），避免每次生成 note 都 new 一个 Map → 触发 GC
	public static final NOTE_SCALES:Map<Int, Float> = [
		4  => 0.7,
		5  => 0.61,
		6  => 0.52,
		7  => 0.43,
		8  => 0.38,
		9  => 0.34,
		10 => 0.3,
		11 => 0.28,
		12 => 0.26,
		13 => 0.23,
		14 => 0.2,
		15 => 0.18,
		16 => 0.16
	];
	public static final NOTE_PIXEL_SCALES:Map<Int, Float> = [
		4  => 1,
		5  => 0.9,
		6  => 0.8,
		7  => 0.71,
		8  => 0.66,
		9  => 0.59,
		10 => 0.52,
		11 => 0.47,
		12 => 0.42,
		13 => 0.39,
		14 => 0.37,
		15 => 0.35,
		16 => 0.32
	];

	// 多键颜色套系：index = keyCount - 1，每项数组长度 = 该键数 lane 数，元素 = ClientPrefs.arrowRGB 的色槽索引。
	// 1–9K 直接沿用 Psych EK 的 keys[mania].notes 排列（mania = keyCount-1）；10–16K 用 (lane*7)%16 截断到 K 项，
	// gcd(7,16)=1 使相邻 lane 色槽差恒为 7/9，最大对比且铺满 0–15。改这套排列即可调整多键配色顺序。
	public static final NOTE_COLOR_SCHEME:Array<Array<Int>> = [
		[0],                                                    // 1K
		[0,3],                                                  // 2K
		[0,1,3],                                                // 3K
		[0,1,2,3],                                              // 4K
		[0,1,2,5,3],                                            // 5K
		[0,1,2,6,5,3],                                          // 6K
		[0,1,2,5,6,1,3],                                        // 7K
		[0,1,2,3,4,5,6,7],                                      // 8K
		[0,1,2,3,10,4,5,6,7],                                   // 9K
		[0,1,2,3,10,10,4,5,6,7],                                // 10K
		[0,1,2,3,10,9,10,4,5,6,7],                              // 11K
		[0,1,2,3,4,5,6,7,8,9,10,11],                            // 12K
		[0,1,2,3,4,5,14,6,7,8,9,10,11],                         // 13K  引入第4色阶“上=14”
		[0,1,2,3,4,5,13,14,6,7,8,9,10,11],                      // 14K
		[0,1,2,3,4,5,14,13,14,6,7,8,9,10,11],                   // 15K  引入第4色阶“下=13”
		[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15]                 // 16K  全色阶
	];

	/**
	 * 解析某键数下某 lane 应使用的色槽索引（arrowRGB / arrowRGBPixel 下标）。
	 * 套系不存在时回退到原固定序列 `lane % 色槽数`，保证 4K 及以下行为不变。
	 */
	public static function getNoteColorIndex(keyCount:Int, lane:Int):Int
	{
		var idx:Int = Std.int(Math.max(0, keyCount - 1));
		if (idx < NOTE_COLOR_SCHEME.length)
		{
			var arr:Array<Int> = NOTE_COLOR_SCHEME[idx];
			if (arr != null && lane >= 0 && lane < arr.length)
				return arr[lane];
		}
		var colorSets:Array<Array<FlxColor>> = (!PlayState.isPixelStage) ? ClientPrefs.data.arrowRGB : ClientPrefs.data.arrowRGBPixel;
		return Std.int(Math.abs(lane) % colorSets.length);
	}

	/**
	 * 多 k 音符的箭头指向索引（0=左 1=下 2=上 3=右），跟随套系而非固定的 lane%4。
	 * 原版 PE 没有 ROMBUS 四边形，只用现有四向；方向由色彩集下标推导，与颜色同源。
	 */
	public static function getNoteDirectionIndex(keyCount:Int, noteData:Int):Int
	{
		return getNoteColorIndex(keyCount, noteData) % colArray.length;
	}

	public static var defaultNoteSkin(default, never):String = 'noteSkins/NOTE_assets';
	public static var BASE_SWAG_WIDTH:Float = 160 * 0.7;

	public static function getNoteSpacing(keys:Int):Float {
		// 只根据键数调整间距，不额外乘以缩放系数
		// 4K 保持原样，更多键数自动缩小
		keys = getScaleKeys(keys);
		return BASE_SWAG_WIDTH * (4 / keys);
	}

	/**
	 * 多K(>4键)居中不缩放：用户关闭 centerMultiKeyScale 且 middlescroll 真正生效时，
	 * 音符图形与轨道间距一律回退 4K 基准（整条音轨等比加宽，居中重排由 PlayState 处理）。
	 * coop 两侧都由人类操作、middlescroll 恒不生效 → 维持按K缩放。
	 * 非游戏内场景（编辑器试玩等，PlayState.instance 为 null）回退原始偏好值，
	 * 与 initializeNote 里 middleActive 的判定口径一致。
	 */
	public static function getScaleKeys(?keys:Int):Int
	{
		if(keys == null) keys = getColumnsPerPlayer();
		if(keys > 4 && !ClientPrefs.data.centerMultiKeyScale)
		{
			var middleActive:Bool = ClientPrefs.data.middleScroll;
			if(PlayState.instance != null) middleActive = PlayState.instance.middleScrollActive();
			if(middleActive) return 4;
		}
		return keys;
	}

	public static function getColumnsPerPlayer(?song:Dynamic):Int
	{
		var columns:Int = 4;
		
		// 如果传入了 song，优先使用
		var targetSong = (song != null) ? song : PlayState.SONG;
		
		if(targetSong != null)
		{
			var value:Dynamic = Reflect.field(targetSong, 'mania');
			// trace('[Note] mania field: $value');
			if(Std.isOfType(value, Int))
				columns = Std.int(value) + 1;
			else
			{
				value = Reflect.field(targetSong, 'keyCount');
				// trace('[Note] keyCount field: $value');
				if(Std.isOfType(value, Int))
					columns = Std.int(value);
				else
				{
					value = Reflect.field(targetSong, 'keycount');
					// trace('[Note] keycount field: $value');
					if(Std.isOfType(value, Int))
						columns = Std.int(value);
				}
			}
		}
		else
		{
			// trace('[Note] SONG is null! Using default columns=4');
		}

		var result:Int = Std.int(Math.max(4, columns));
//		trace('[Note] Final columns = $result');
		return result;
	}

	public var noteSplashData:NoteSplashData = {
		disabled: false,
		texture: null,
		antialiasing: !PlayState.isPixelStage,
		useGlobalShader: false,
		useRGBShader: true, // 默认不作覆盖：走 RGB 还是 HSV 由音符贴图体系（noteStyle）决定，note type 想强制旧版再置 false
		r: -1,
		g: -1,
		b: -1,
		a: ClientPrefs.data.splashAlpha
	};

	public var offsetX:Float = 0;
	public var offsetY:Float = 0;
	public var offsetAngle:Float = 0;
	public var multAlpha:Float = 1;
	public var multSpeed(default, set):Float = 1;

	public var copyX:Bool = true;
	public var copyY:Bool = true;
	public var copyAngle:Bool = true;
	public var copyAlpha:Bool = true;

	public var hitHealth:Float = 0.02;
	public var missHealth:Float = 0.075;
	public var rating:String = 'unknown';
	public var ratingMod:Float = 0; //9 = unknown, 0.25 = shit, 0.5 = bad, 0.75 = good, 1 = sick
	public var ratingDisabled:Bool = false;

	public var texture(default, set):String = null;

	public var noAnimation:Bool = false;
	public var noMissAnimation:Bool = false;
	public var hitCausesMiss:Bool = false;
	public var distance:Float = 2000; //plan on doing scroll directions soon -bb

	public var hitsoundDisabled:Bool = false;
	public var hitsoundChartEditor:Bool = true;
	/**
	 * Forces the hitsound to be played even if the user's hitsound volume is set to 0
	**/
	public var hitsoundForce:Bool = false;
	public var hitsoundVolume(get, default):Float = 1.0;
	function get_hitsoundVolume():Float {
		if(ClientPrefs.data.hitsoundVolume > 0)
			return ClientPrefs.data.hitsoundVolume;
		return hitsoundForce ? hitsoundVolume : 0.0;
	}
	public var hitsound:String = 'hitsound';

	private function set_multSpeed(value:Float):Float {
		resizeByRatio(value / multSpeed);
		multSpeed = value;
		//trace('fuck cock');
		return value;
	}

	public function resizeByRatio(ratio:Float) //haha funny twitter shit
	{
		if(isSustainNote && animation.curAnim != null && !animation.curAnim.name.endsWith('end'))
		{
			scale.y *= ratio;
			updateHitbox();
		}
	}

	private function set_texture(value:String):String {
		if(texture != value) reloadNote(value);

		texture = value;
		return value;
	}

	public function defaultRGB()
	{
		var arr:Array<FlxColor> = null;
		var colorSets:Array<Array<FlxColor>> = (!PlayState.isPixelStage) ? ClientPrefs.data.arrowRGB : ClientPrefs.data.arrowRGBPixel;
		if(colorSets != null && colorSets.length > 0 && noteData > -1)
		{
			var colorIndex:Int = getNoteColorIndex(getColumnsPerPlayer(), noteData);
			arr = colorSets[colorIndex];
		}

		if (arr != null && arr.length >= 3)
		{
			rgbShader.r = arr[0];
			rgbShader.g = arr[1];
			rgbShader.b = arr[2];
		}
		else
		{
			rgbShader.r = 0xFFFF0000;
			rgbShader.g = 0xFF00FF00;
			rgbShader.b = 0xFF0000FF;
		}
	}

	private function set_noteType(value:String):String {
		// 溅射体系设成 new（强制新版）时忽略谱面的 splashSkin（null = 让 NoteSplash 走玩家选的皮肤）。
		// 自定义 note type 在 NoteTypesConfig 里自己写 noteSplashData.texture 的仍然生效。
		var splashNew:Bool = (NoteSkinStyle.splashMode() == NoteSkinStyle.NEW);
		noteSplashData.texture = (PlayState.SONG != null && !splashNew) ? PlayState.SONG.splashSkin : null;
		defaultRGB();

		if(noteData > -1 && noteType != value) {
			switch(value) {
				case 'Hurt Note':
					ignoreNote = mustPress;
					//reloadNote('HURTNOTE_assets');
					//this used to change the note texture to HURTNOTE_assets.png,
					//but i've changed it to something more optimized with the implementation of RGBPalette:

					// note colors
					rgbShader.r = 0xFF101010;
					rgbShader.g = 0xFFFF0000;
					rgbShader.b = 0xFF990022;

					// splash data and colors
					noteSplashData.r = 0xFFFF0000;
					noteSplashData.g = 0xFF101010;
					noteSplashData.texture = 'noteSplashes/noteSplashes-electric';

					// gameplay data
					lowPriority = true;
					missHealth = isSustainNote ? 0.25 : 0.1;
					hitCausesMiss = true;
					hitsound = 'cancelMenu';
					hitsoundChartEditor = false;
				case 'Alt Animation':
					animSuffix = '-alt';
				case 'No Animation':
					noAnimation = true;
					noMissAnimation = true;
				case 'Censor': // V-Slice pico mix 的 censor kind：唱但不张嘴（singX-censor）
					animSuffix = '-censor';
				case 'GF Sing':
					gfNote = true;
			}
			if (value != null && value.length > 1) NoteTypesConfig.applyNoteTypeData(this, value);
			if (hitsound != 'hitsound' && hitsoundVolume > 0) Paths.sound(hitsound); //precache new sound for being idiot-proof
			noteType = value;
			// noteType 是构造之后才赋的；这里让着色按当前状态再拍一次（自带贴图的音符、
			// specialNoteShading 开关都靠它收口）。
			updateNoteShader(true);
		}
		return value;
	}

	public function new(strumTime:Float, noteData:Int, ?prevNote:Note, ?sustainNote:Bool = false, ?inEditor:Bool = false, ?createdFrom:Dynamic = null)
	{
		super();
		animation = new PsychAnimationController(this);
		initializeNote(strumTime, noteData, prevNote, sustainNote, inEditor, createdFrom);
	}

	private function initializeNote(strumTime:Float, noteData:Int, ?prevNote:Note, ?sustainNote:Bool = false, ?inEditor:Bool = false, ?createdFrom:Dynamic = null)
	{
		antialiasing = ClientPrefs.data.antialiasing;
		hitsound = ClientPrefs.data.hitsound;
		if(createdFrom == null) createdFrom = PlayState.instance;

		if (prevNote == null)
			prevNote = this;

		this.prevNote = prevNote;
		isSustainNote = sustainNote;
		this.inEditor = inEditor;
		this.moves = false;

		x = 0;
		y = 0;
		// createdFrom 可能为 null（谱面编辑器/预览），也可能不是 PlayState（EditorPlayState 会传 this）
		// → 只有确认是 PlayState 时才问它 middlescroll 是否真的生效，否则回退到原始偏好值
		var middleActive:Bool = ClientPrefs.data.middleScroll;
		if (Std.isOfType(createdFrom, PlayState))
			middleActive = (cast createdFrom : PlayState).middleScrollActive();
		x += (middleActive ? PlayState.STRUM_X_MIDDLESCROLL : PlayState.STRUM_X) + 50;
		y -= 2000;
		this.strumTime = strumTime;
		if(!inEditor) this.strumTime += ClientPrefs.data.noteOffset;

		this.noteData = noteData;

		if(noteData > -1)
		{
			rgbShader = new RGBShaderReference(this, initializeGlobalRGBShader(noteData));
			// 强制重载：第一次 texture='' 时 rgbShader 还没建、updateNoteShader 只能早退；
			// 这里直接调（不走 set_texture，值未变会跳过）让着色体系在 rgbShader 就位后拍板。
			reloadNote('');
			@:bypassAccessor
			{
				texture = '';
			}

			var keys = getColumnsPerPlayer();
			var spacing = getNoteSpacing(keys);
			x += spacing * noteData;
			if(!isSustainNote) {
				var animToPlay:String = colArray[getNoteDirectionIndex(getColumnsPerPlayer(), noteData)];
				animation.play(animToPlay + 'Scroll');
			}
		}

		if(prevNote != null)
			prevNote.nextNote = this;

		if (isSustainNote && prevNote != null)
		{
			alpha = 0.6;
			multAlpha = 0.6;
			hitsoundDisabled = true;
			if(ClientPrefs.data.downScroll) flipY = true;

			offsetX += width / 2;
			copyAngle = false;

			animation.play(colArray[getNoteDirectionIndex(getColumnsPerPlayer(), noteData)] + 'holdend');

			updateHitbox();

			offsetX -= width / 2;

			if (PlayState.isPixelStage)
				offsetX += 30;

			if (prevNote.isSustainNote)
			{
				prevNote.animation.play(colArray[getNoteDirectionIndex(getColumnsPerPlayer(), prevNote.noteData)] + 'hold');

				prevNote.scale.y *= Conductor.stepCrochet / 100 * 1.05;
				if(createdFrom != null && createdFrom.songSpeed != null) prevNote.scale.y *= createdFrom.songSpeed;

				if(PlayState.isPixelStage) {
					prevNote.scale.y *= 1.19;
					prevNote.scale.y *= (6 / height); //Auto adjust note size
				}
				prevNote.updateHitbox();
				// prevNote.setGraphicSize();
			}

			if(PlayState.isPixelStage)
			{
				scale.y *= PlayState.daPixelZoom;
				updateHitbox();
			}
			earlyHitMult = ClientPrefs.data.noteSustainsOffset;
		}
		else if(!isSustainNote)
		{
			centerOffsets();
			centerOrigin();
		}
		x += offsetX;
	}

	public static function initializeGlobalRGBShader(noteData:Int)
	{
		if(globalRgbShaders[noteData] == null)
		{
			var newRGB:RGBPalette = new RGBPalette();
			var arr:Array<FlxColor> = null;
			var colorSets:Array<Array<FlxColor>> = (!PlayState.isPixelStage) ? ClientPrefs.data.arrowRGB : ClientPrefs.data.arrowRGBPixel;
			if(colorSets != null && colorSets.length > 0 && noteData > -1)
			{
				var colorIndex:Int = getNoteColorIndex(getColumnsPerPlayer(), noteData);
				arr = colorSets[colorIndex];
			}
			
			if (arr != null && arr.length >= 3)
			{
				newRGB.r = arr[0];
				newRGB.g = arr[1];
				newRGB.b = arr[2];
			}
			else
			{
				newRGB.r = 0xFFFF0000;
				newRGB.g = 0xFF00FF00;
				newRGB.b = 0xFF0000FF;
			}
			
			globalRgbShaders[noteData] = newRGB;
		}
		return globalRgbShaders[noteData];
	}

	var _lastNoteOffX:Float = 0;
	static var _lastValidChecked:String; //optimization
	public var originalHeight:Float = 6;
	public var correctionOffset:Float = 0; //dont mess with this
	public function reloadNote(texture:String = '', postfix:String = '') {
		if(texture == null) texture = '';
		if(postfix == null) postfix = '';
		// 显式指定贴图（custom_notetypes / 脚本设的 texture）= 自带颜色的特殊音符。
		// 对齐 Psych 1.0.4 的 `else rgbShader.enabled = false`：这类图的颜色是画死的，
		// 不管当前体系是 RGB 还是 HSV 都不该再着色；specialNoteShading 打开才强制套用。
		// 注意必须在这里**立即**关，不能只打标记 —— 脚本是构造之后才设 texture 的，
		// 而 shader 槽位在构造时就拍板了，updateNoteShader() 不会重算。
		if (texture.length > 0)
		{
			isSpecialNote = true;
			if (!ClientPrefs.data.specialNoteShading && rgbShader != null)
			{
				useRGBShader = false;
				rgbShader.enabled = false;
			}
		}

		var skin:String = (texture.length < 1) ? getNoteSkinPath(postfix) : texture + postfix;
		// 玩家皮肤后缀叠加前的基础贴图：体系判定 / 三级回退的层级都按它认，别用叠过后缀的路径去比对
		var styleBase:String = skin;

		var animName:String = null;
		if(animation.curAnim != null) {
			animName = animation.curAnim.name;
		}

		var skinPixel:String = skin;
		var lastScaleY:Float = scale.y;
		var skinPostfix:String = getNoteSkinPostfix();
		var customSkin:String = skin + skinPostfix;
		var path:String = PlayState.isPixelStage ? 'pixelUI/' : '';
		if(customSkin == _lastValidChecked || Paths.fileExists('images/' + path + customSkin + '.png', IMAGE))
		{
			skin = customSkin;
			_lastValidChecked = customSkin;
		}
		else skinPostfix = '';

		// 贴图定下来了：记下实际用的皮肤、判定着色体系（RGB 掩码贴图 / 烤色 legacy 贴图）
		skinPath = skin;
		noteStyle = getNoteStyle(styleBase);

		if(PlayState.isPixelStage) {
			if(isSustainNote) {
				var graphic = Paths.image('pixelUI/' + skinPixel + 'ENDS' + skinPostfix);
				loadGraphic(graphic, true, Math.floor(graphic.width / 4), Math.floor(graphic.height / 2));
				originalHeight = graphic.height / 2;
			} else {
				var graphic = Paths.image('pixelUI/' + skinPixel + skinPostfix);
				loadGraphic(graphic, true, Math.floor(graphic.width / 4), Math.floor(graphic.height / 5));
			}
			var keys = getColumnsPerPlayer();
			var scale = getPixelNoteScaleForKeys(keys);
			//trace('[Note] Keys=$keys, Scale=$scale, Width=${width * scale}');
			setGraphicSize(Std.int(width * PlayState.daPixelZoom * scale));
			loadPixelNoteAnims();
			antialiasing = false;

			if(isSustainNote) {
				offsetX += _lastNoteOffX;
				_lastNoteOffX = (width - 7) * (PlayState.daPixelZoom / 2);
				offsetX -= _lastNoteOffX;
			}
		} else {
			frames = Paths.getSparrowAtlas(skin);
			loadNoteAnims();
			if(!isSustainNote)
			{
				centerOffsets();
				centerOrigin();
			}
		}

		if(isSustainNote) {
			scale.y = lastScaleY;
		}
		updateHitbox();

		if(animName != null)
			animation.play(animName, true);

		updateNoteShader();
	}

	/**
	 * 拍板这张音符挂什么 shader —— 构造时拍板一次；之后只有 set_noteType 会带 force 重拍
	 * （noteType 是构造之后才赋的，特殊音符要靠这一次把已经挂上的着色摘掉）。
	 * 一个 sprite 只有一个 shader 槽位，0.6.x / 0.7+ 的共同点是「生成时挂好，之后引擎不再动」，
	 * 所以这里拍板后就收手：模组中途换 shader（Lua/HScript 直接赋 sprite.shader）引擎不抢回来，
	 * 换贴图触发的后续 reloadNote 也只换贴图换动画。
	 *
	 *   RGB 体系   → RGBPalette 一直挂着（0.7+ 行为）；
	 *   legacy 体系 → HSV 只挂这一次（0.6.x 行为），全 0 不挂；
	 *   auto + 谱面 disableNoteRGB → RGB、HSV 都不挂，贴图原样（谱面说啥就是啥）。
	 */
	public function updateNoteShader(?force:Bool = false):Void
	{
		if (noteData < 0 || rgbShader == null) return;
		if (shaderDecided && !force) return;
		shaderDecided = true;

		// 特殊音符（自带贴图）：颜色是画进贴图的，默认不套任何着色。
		// enabled = false 会把 sprite.shader 一并置 null（RGBShaderReference.set_enabled），
		// 所以上一轮 legacy 挂上的 HSV 也一起摘掉。
		if (isSpecialNote && !ClientPrefs.data.specialNoteShading)
		{
			useRGBShader = false;
			rgbShader.enabled = false;
			return;
		}

		if (NoteSkinStyle.noteMode() == NoteSkinStyle.AUTO && PlayState.SONG != null && PlayState.SONG.disableNoteRGB)
		{
			useRGBShader = false;
			rgbShader.enabled = false;
			return;
		}

		useRGBShader = (noteStyle != NoteSkinStyle.LEGACY);
		if (useRGBShader)
		{
			rgbShader.enabled = true;
			return;
		}

		rgbShader.enabled = false;
		NoteHSV.apply(this, noteData);
	}

	/**
	 * 这张贴图该用哪种着色体系。贴图是通道掩码还是烤色图，只有贴图自己知道，所以皮肤优先；
	 * 谱面的 disableNoteRGB 作为皮肤未声明 / 甄别不出时的兜底（只影响体系判定，
	 * shader 槽位挂什么由 updateNoteShader 按三态开关拍板）。
	 */
	public static function getNoteStyle(skin:String):String
	{
		var mode:String = NoteSkinStyle.noteMode();
		if (mode == NoteSkinStyle.NEW) return NoteSkinStyle.RGB;
		if (mode == NoteSkinStyle.LEGACY)
		{
			// 三级回退落到第 3 级（默认 RGB 皮肤）时不能再套 HSV —— 那等于拿通道掩码当烤色图偏移。
			return (skin != null && skin.indexOf(defaultNoteSkin) == 0) ? NoteSkinStyle.RGB : NoteSkinStyle.LEGACY;
		}
		if (skin == null) skin = '';

		// 像素皮肤在磁盘上是 images/pixelUI/noteSkins/...，json 声明 / 自动甄别都要按这个前缀去找
		var key:String = (PlayState.isPixelStage ? 'pixelUI/' : '') + skin;

		var style:String = NoteSkinStyle.declared(key);
		if (style != null) return style;

		if (PlayState.SONG != null && PlayState.SONG.disableNoteRGB) return NoteSkinStyle.LEGACY;

		style = NoteSkinStyle.resolve(key);
		return style != null ? style : NoteSkinStyle.RGB;
	}

	/**
	 * 当前生效的音符贴图路径（不含 images/ 与 pixelUI/ 前缀）。
	 * postfix 只在走默认皮肤时追加（HURT 之类的变体）；谱面指定了 arrowSkin 时不追加。
	 *
	 * 三级回退（legacy 体系；new / auto 只走第 1、3 级）：
	 *   1. 谱面指定的 arrowSkin（文件存在才算数）；
	 *   2. 引擎自带的旧版贴图 images/NOTE_assets.png（不在 noteSkins/ 里）；
	 *   3. 都没有才退回默认（RGB）皮肤 + 玩家后缀。
	 * new 体系跳过第 1 级 —— 它存在的意义就是把谱面自带的旧贴图换成玩家皮肤。
	 */
	public static function getNoteSkinPath(?postfix:String = ''):String
	{
		if (postfix == null) postfix = '';

		var mode:String = NoteSkinStyle.noteMode();
		if (mode == NoteSkinStyle.NEW) return defaultNoteSkin + postfix;

		var chartSkin:String = (PlayState.SONG != null) ? PlayState.SONG.arrowSkin : null;
		if (NoteSkinStyle.exists(chartSkin)) return chartSkin;

		if (mode == NoteSkinStyle.LEGACY && NoteSkinStyle.exists(NoteSkinStyle.LEGACY_NOTE_SKIN))
			return NoteSkinStyle.LEGACY_NOTE_SKIN;

		return defaultNoteSkin + postfix;
	}

	public static function getNoteSkinPostfix()
	{
		var skin:String = '';
		if(ClientPrefs.data.noteSkin != ClientPrefs.defaultData.noteSkin)
			skin = '-' + ClientPrefs.data.noteSkin.trim().toLowerCase().replace(' ', '_');
		return skin;
	}

	function loadNoteAnims() {
		var idx:Int = getNoteDirectionIndex(getColumnsPerPlayer(), noteData);
		if (colArray[idx] == null) return;

		if (isSustainNote) {
			attemptToAddAnimationByPrefix('purpleholdend', 'pruple end hold', 24, true); // this fixes some retarded typo from the original note .FLA
			animation.addByPrefix(colArray[idx] + 'holdend', colArray[idx] + ' hold end', 24, true);
			animation.addByPrefix(colArray[idx] + 'hold', colArray[idx] + ' hold piece', 24, true);
		} else {
			animation.addByPrefix(colArray[idx] + 'Scroll', colArray[idx] + '0');
		}
		var keys = getColumnsPerPlayer();
		var scale = getNoteScaleForKeys(keys);
		//trace('[Note] Keys=$keys, Scale=$scale, Width=${width * scale}');
		//trace('加载 note 动画: noteData=$noteData, idx=$idx, color=${colArray[idx]}');
		setGraphicSize(Std.int(width * scale));
		updateHitbox();
	}

	function loadPixelNoteAnims() {
		var idx:Int = getNoteDirectionIndex(getColumnsPerPlayer(), noteData);
		if (colArray[idx] == null) return;

		if (isSustainNote) {
			animation.add(colArray[idx] + 'holdend', [idx + 4], 24, true);
			animation.add(colArray[idx] + 'hold', [idx], 24, true);
		} else {
			animation.add(colArray[idx] + 'Scroll', [idx + 4], 24, true);
		}
	}

	function attemptToAddAnimationByPrefix(name:String, prefix:String, framerate:Float = 24, doLoop:Bool = true)
	{
		var animFrames = [];
		@:privateAccess
		animation.findByPrefix(animFrames, prefix); // adds valid frames to animFrames
		if(animFrames.length < 1) return;

		animation.addByPrefix(name, prefix, framerate, doLoop);
	}

		
	override function update(elapsed:Float)
	{
		super.update(elapsed);

		// 这条 note 是否由玩家操作（模式判断统一走 PlayState，不要在这里另抄一份）
		var allowHumanHit:Bool = PlayState.instance == null ? mustPress : PlayState.instance.noteIsHuman(this);

		if (allowHumanHit)
		{
			canBeHit = (strumTime > Conductor.songPosition - (Conductor.safeZoneOffset * lateHitMult) &&
					strumTime < Conductor.songPosition + (Conductor.safeZoneOffset * earlyHitMult));

			if (strumTime < Conductor.songPosition - Conductor.safeZoneOffset && !wasGoodHit)
				tooLate = true;
		}
		else
		{
			canBeHit = false;

			if (!wasGoodHit && strumTime <= Conductor.songPosition)
			{
				if(!isSustainNote || (prevNote.wasGoodHit && !ignoreNote))
					wasGoodHit = true;
			}
		}

		if (tooLate && !inEditor)
		{
			if (alpha > 0.3)
				alpha = 0.3;
		}
	}

	public static function getNoteScaleForKeys(keys:Int):Float {
		// 缩放表见 NOTE_SCALES（static final，只构建一次）→ 消除 per-spawn 的 Map 分配
		keys = getScaleKeys(keys);
		return NOTE_SCALES.exists(keys) ? NOTE_SCALES[keys] : 0.7;
	}

		public static function getPixelNoteScaleForKeys(keys:Int):Float {
		keys = getScaleKeys(keys);
		return NOTE_PIXEL_SCALES.exists(keys) ? NOTE_PIXEL_SCALES[keys] : 0.7;
	}


	override public function destroy()
	{
		super.destroy();
		_lastValidChecked = '';
	}

	public function followStrumNote(myStrum:StrumNote, fakeCrochet:Float, songSpeed:Float = 1)
	{
		var strumX:Float = myStrum.x;
		var strumY:Float = myStrum.y;
		var strumAngle:Float = myStrum.angle;
		var strumAlpha:Float = myStrum.alpha;
		var strumDirection:Float = myStrum.direction;

		distance = (0.45 * (Conductor.songPosition - strumTime) * songSpeed * multSpeed);
		if (!myStrum.downScroll) distance *= -1;

		var angleDir = strumDirection * Math.PI / 180;
		if (copyAngle)
			angle = strumDirection - 90 + strumAngle + offsetAngle;

		if(copyAlpha)
			alpha = strumAlpha * multAlpha;

		if(copyX)
			x = strumX + offsetX + Math.cos(angleDir) * distance;

		if(copyY)
		{
			y = strumY + offsetY + correctionOffset + Math.sin(angleDir) * distance;
			if(myStrum.downScroll && isSustainNote)
			{
				if(PlayState.isPixelStage)
				{
					y -= PlayState.daPixelZoom * 9.5;
				}
				y -= (frameHeight * scale.y) - (Note.swagWidth / 2);
			}
		}
	}

	public function clipToStrumNote(myStrum:StrumNote)
{
    if (ClientPrefs.data.keLike && isSustainNote)
    {
        if ((mustPress || !ignoreNote) && (wasGoodHit || (prevNote.wasGoodHit && !canBeHit)))
        {
            // 1. 获取判定线的核心位置（使用长条的中心偏移）
            var strumCenter:Float = myStrum.y + Note.swagWidth / 2;
            
            // 2. 创建裁剪矩形
            var swagRect:FlxRect = clipRect;

            if (swagRect == null) swagRect = new FlxRect(0, 0, frameWidth, frameHeight); // 复用同一份裁剪矩形：仅首次分配，之后每帧只改字段

            swagRect.x = 0;

            swagRect.width = frameWidth;
            
            // 计算长条的实际Y位置（考虑偏移）
            var actualY:Float = y + offset.y * scale.y;
            var actualHeight:Float = height;

            // ----- 下滚 (DownScroll) 模式 -----
            if (myStrum.downScroll)
            {
                // 计算从判定线到长条顶部的距离
                var distanceToCenter:Float = actualY + actualHeight - strumCenter;
                
                // 判断长条是否已经跨越判定线
                if (distanceToCenter > 0)
                {
                    // 计算可见部分的高度（从底部到判定线）
                    var visibleHeight:Float = distanceToCenter / scale.y;
                    
                    // 限制可见高度不超过纹理高度
                    if (visibleHeight > frameHeight) visibleHeight = frameHeight;
                    if (visibleHeight < 0) visibleHeight = 0;
                    
                    // 裁剪：从纹理底部开始保留 visibleHeight 高度
                    swagRect.y = frameHeight - visibleHeight;
                    swagRect.height = visibleHeight;
                    swagRect.width = frameWidth;
                    
                    // 锁定长条底部位置到判定线（+1像素防止闪烁）
                    y = strumCenter - actualHeight;
					alpha = 0;
                }
                else
                {
                    // 长条还未到达判定线，不裁剪
                    swagRect.height = 0;
                }
            }
            // ----- 上滚 (UpScroll) 模式 -----
            else
            {
                // 计算从判定线到长条底部的距离
                var distanceToCenter:Float = strumCenter - actualY;
                
                // 判断长条是否已经跨越判定线
                if (distanceToCenter > 0)
                {
                    // 计算可见部分的高度（从顶部到判定线）
                    var visibleHeight:Float = distanceToCenter / scale.y;
                    
                    // 限制可见高度不超过纹理高度
                    if (visibleHeight > frameHeight) visibleHeight = frameHeight;
                    if (visibleHeight < 0) visibleHeight = 0;
                    
                    // 裁剪：从纹理顶部开始保留 visibleHeight 高度
                    swagRect.y = 0;
                    swagRect.height = visibleHeight;
                    swagRect.width = frameWidth;
                    
                    // 锁定长条顶部位置到判定线（-1像素防止闪烁）
                    y = strumCenter;
					alpha = 0;
                }
                else
                {
                    // 长条还未到达判定线，不裁剪
                    swagRect.height = 0;
                }
            }
            
            // 应用裁剪（swagRect 即 clipRect 本身，字段已就地更新，无需重新分配）

            clipRect = swagRect;
        }
        return;
    }
    
    // ===== PSYCH ENGINE STYLE CLIPPING (原有代码保持不变) =====
    var center:Float = myStrum.y + offsetY + Note.swagWidth / 2;
    if((mustPress || !ignoreNote) && (wasGoodHit || (prevNote.wasGoodHit && !canBeHit)))
    {
        var swagRect:FlxRect = clipRect;
        if(swagRect == null) swagRect = new FlxRect(0, 0, frameWidth, frameHeight);

        if (myStrum.downScroll)
        {
            if(y - offset.y * scale.y + height >= center)
            {
                swagRect.width = frameWidth;
                swagRect.height = (center - y) / scale.y;
                swagRect.y = frameHeight - swagRect.height;
            }
        }
        else if (y + offset.y * scale.y <= center)
        {
            swagRect.y = (center - y) / scale.y;
            swagRect.width = width / scale.x;
            swagRect.height = (height / scale.y) - swagRect.y;
        }
        clipRect = swagRect;
    }
}

	@:noCompletion
	override function set_clipRect(rect:FlxRect):FlxRect
	{
		clipRect = rect;

		if (frames != null)
			frame = frames.frames[animation.frameIndex];

		return rect;
	}
}
