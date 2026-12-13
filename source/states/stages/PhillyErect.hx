package states.stages;

#if STAGE_ERECT
import states.stages.objects.*;
import objects.Character;
import shaders.AdjustColorShader;

/**
 * Week 3（philly）的 erect 变体舞台，参照 Erect Mode 的 `phillyErect.lua`。
 *
 * 天空 / 城市 / 列车 / 街道走 `philly/erect/*`，窗光用官方重绘的 `philly/win`；
 * 列车每拍推进、每 4 拍换一次窗光颜色，与正常 Philly 同逻辑。
 * 角色 / 列车染色用 `AdjustColorShader`（hue -26 / sat -16 / bright -5 / contrast 0）。
 *
 * `Philly Glow` 事件（blammed 的高潮段）照 base `Philly.hx` 搬：黑幕 + 事件窗光 + 渐变 +
 * 粒子 + 角色 / 街道染色 + 闪光与缩放。区别是 erect 的角色挂着 `AdjustColorShader`，
 * 而 shader 的输出会盖掉 `color` 染色，所以事件开启时要把 shader 摘掉、结束时再装回去。
 */
class PhillyErect extends BaseStage
{
	/** 每 4 拍随机换的窗光颜色（比 Philly Glow 的暗一档） */
	static var lightColors = [0xB66F43, 0x329A6D, 0x932C28, 0x2663AC, 0x502D64];
	/** Philly Glow 事件用的高饱和窗光颜色 */
	static var glowColors = [0xFF31A2FD, 0xFF31FD8C, 0xFFFB33F5, 0xFFFD4531, 0xFFFBA633];

	var curLight:Int = 0;

	var lights:BGSprite;
	var street:BGSprite;
	var phillyTrain:PhillyTrain;

	// Philly Glow 事件用的精灵（谱面里有该事件时才创建）
	var blammedLightsBlack:FlxSprite;
	var phillyWindowEvent:BGSprite;
	var phillyGlowGradient:PhillyGlowGradient;
	var phillyGlowParticles:FlxTypedGroup<PhillyGlowParticle>;
	var curLightEvent:Int = -1;

	/** 角色身上原有的染色 shader，事件期间摘掉、结束后装回 */
	var charShaders:Map<Character, AdjustColorShader> = new Map();

	override function create()
	{
		// 官方 VSlice phillyTrainErect.json 的属性坐标；窗光用官方重绘的 philly/win（旧 philly/window 铺不满 erect 城市）
		var sky:BGSprite = new BGSprite('philly/erect/sky', -100, 0, 0.1, 0.1);
		add(sky);

		var city:BGSprite = new BGSprite('philly/erect/city', -255, 45, 0.3, 0.3);
		city.setGraphicSize(Std.int(city.width * 0.9));
		city.updateHitbox();
		add(city);

		lights = new BGSprite('philly/win', -184, 155, 0.3, 0.3);
		lights.setGraphicSize(Std.int(lights.width * 0.9));
		lights.updateHitbox();
		lights.alpha = 0;
		add(lights);

		var behindTrain:BGSprite = new BGSprite('philly/erect/behindTrain', -299, 144, 1, 1);
		add(behindTrain);

		phillyTrain = new PhillyTrain(2000, 360);
		add(phillyTrain);

		street = new BGSprite('philly/erect/street', -299, 144, 1, 1);
		add(street);

		// 舞台调色 shader 必须在这里建：过场在 PlayState.create() 里就开跑了
		// （startCallback() 在 create() 第 1150 行，createPost() 在第 1168 行），
		// 那时 boyfriend.shader 还是 null，过场替身会整层漏掉调色。
		if (ClientPrefs.data.shaders)
		{
			stageColorShader = new AdjustColorShader();
			stageColorShader.apply(-26, -16, -5, 0);
		}

		// 官方 phillyTrainErect.hxc：玩家为 pico-playable（Pico Mix week3）时先播替身开场过场
		// 死亡重试会重建 stage，用时间戳避免 2 分钟内重播
		if (PlayState.SONG != null && PlayState.SONG.player1 == 'pico-playable' && !PlayState.chartingMode)
		{
			dopCutArmed = (Date.now().getTime() - dopLastPlayedAt > 120000);
			if (dopCutArmed) setStartCallback(dopGangerCutscene);
		}
	}

	override function createPost()
	{
		if (stageColorShader != null)
		{
			applyCharShader(boyfriend, stageColorShader);
			applyCharShader(dad, stageColorShader);
			applyCharShader(gf, stageColorShader);
		}
	}

	function applyCharShader(char:Character, shader:AdjustColorShader):Void
	{
		if (char == null) return;
		char.shader = shader;
		charShaders.set(char, shader);
	}

	// 谱面里有 Philly Glow 事件时才预建这些精灵，事件触发再显隐
	override function eventPushed(event:objects.Note.EventNote)
	{
		if (event.event != 'Philly Glow') return;

		blammedLightsBlack = new FlxSprite(FlxG.width * -0.5, FlxG.height * -0.5).makeGraphic(Std.int(FlxG.width * 2), Std.int(FlxG.height * 2), FlxColor.BLACK);
		blammedLightsBlack.visible = false;
		insert(members.indexOf(street), blammedLightsBlack);

		phillyWindowEvent = new BGSprite('philly/win', lights.x, lights.y, 0.3, 0.3);
		phillyWindowEvent.setGraphicSize(Std.int(phillyWindowEvent.width * 0.9));
		phillyWindowEvent.updateHitbox();
		phillyWindowEvent.visible = false;
		insert(members.indexOf(blammedLightsBlack) + 1, phillyWindowEvent);

		phillyGlowGradient = new PhillyGlowGradient(-400, 225);
		phillyGlowGradient.visible = false;
		insert(members.indexOf(blammedLightsBlack) + 1, phillyGlowGradient);
		if (!ClientPrefs.data.flashing) phillyGlowGradient.intendedAlpha = 0.7;

		Paths.image('philly/particle'); //precache philly glow particle image
		phillyGlowParticles = new FlxTypedGroup<PhillyGlowParticle>();
		phillyGlowParticles.visible = false;
		insert(members.indexOf(phillyGlowGradient) + 1, phillyGlowParticles);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (lights != null) lights.alpha -= (Conductor.crochet / 1000) * elapsed * 1.5;

		if (phillyGlowParticles != null)
		{
			phillyGlowParticles.forEachAlive(function(particle:PhillyGlowParticle)
			{
				if (particle.alpha <= 0) particle.kill();
			});
		}

		// ---- 替身过场的逐帧部分 ----
		if (dopBloodExtending && dopBloodPool != null)
		{
			// 官方 PicoBloodPool：播完后血泊缓慢扩大
			var f:Float = 0.02 * elapsed;
			dopBloodPool.scale.set(dopBloodPool.scale.x + f, dopBloodPool.scale.y + f);
		}
		if (dopCutActive && dopExplode && dopPlayer != null)
		{
			// 爆炸动画播完接 loop（官方 animation.onFinish.add(startLoop)）
			// 图集里没有 'loop'，只有 'loopPlayer' / 'loopOpponent'
			var sprs = [dopPlayer, dopOpponent];
			for (spr in sprs)
			{
				if (spr == null || spr.anim == null) continue;
				if (spr.anim.finished) spr.anim.play(spr == dopPlayer ? 'loopPlayer' : 'loopOpponent', true);
			}
		}
		// 跳过：提示文本常显，按一次即可跳过（官方是"第一下亮提示、第二下才跳"的两段式，
		// 实机上第一下看起来完全没反应，所以这里合并成一次按下 + 0.4s 保护期）。
		if (dopCutActive && !dopCutSkipped && dopPlayer != null)
		{
			dopCutElapsed += elapsed;
			if (dopCutElapsed >= 0.4 && dopSkipPressed()) dopSkip();
		}
	}

	override function beatHit()
	{
		phillyTrain.beatHit(curBeat);

		if (curBeat % 4 == 0)
		{
			curLight = FlxG.random.int(0, lightColors.length - 1, [curLight]);
			if (lights != null)
			{
				lights.color = lightColors[curLight];
				lights.alpha = 1;
			}
		}
	}

	override function eventCalled(eventName:String, value1:String, value2:String, flValue1:Null<Float>, flValue2:Null<Float>, strumTime:Float)
	{
		if (eventName != 'Philly Glow' || phillyGlowGradient == null) return;

		if (flValue1 == null || flValue1 <= 0) flValue1 = 0;
		var lightId:Int = Math.round(flValue1);

		var chars:Array<Character> = [boyfriend, gf, dad];
		switch (lightId)
		{
			case 0: // 关闭
				if (phillyGlowGradient.visible)
				{
					doFlash();
					if (ClientPrefs.data.camZooms)
					{
						FlxG.camera.zoom += 0.5;
						camHUD.zoom += 0.1;
					}

					blammedLightsBlack.visible = false;
					phillyWindowEvent.visible = false;
					phillyGlowGradient.visible = false;
					phillyGlowParticles.visible = false;
					curLightEvent = -1;

					for (who in chars)
					{
						if (who == null) continue;
						who.color = FlxColor.WHITE;
						if (charShaders.exists(who)) who.shader = charShaders.get(who); // 装回染色 shader
					}
					street.color = FlxColor.WHITE;
				}

			case 1: // 开启 / 换色
				curLightEvent = FlxG.random.int(0, glowColors.length - 1, [curLightEvent]);
				var color:FlxColor = glowColors[curLightEvent];

				if (!phillyGlowGradient.visible)
				{
					doFlash();
					if (ClientPrefs.data.camZooms)
					{
						FlxG.camera.zoom += 0.5;
						camHUD.zoom += 0.1;
					}

					blammedLightsBlack.visible = true;
					blammedLightsBlack.alpha = 1;
					phillyWindowEvent.visible = true;
					phillyGlowGradient.visible = true;
					phillyGlowParticles.visible = true;

					for (who in chars)
					{
						if (who == null) continue;
						// shader 会把 color 染色盖掉，事件期间先摘掉
						if (charShaders.exists(who)) who.shader = null;
					}
				}
				else if (ClientPrefs.data.flashing)
				{
					var colorButLower:FlxColor = color;
					colorButLower.alphaFloat = 0.25;
					FlxG.camera.flash(colorButLower, 0.5, null, true);
				}

				var charColor:FlxColor = color;
				if (!ClientPrefs.data.flashing) charColor.saturation *= 0.5;
				else charColor.saturation *= 0.75;

				for (who in chars)
				{
					if (who != null) who.color = charColor;
				}
				phillyGlowParticles.forEachAlive(function(particle:PhillyGlowParticle)
				{
					particle.color = color;
				});
				phillyGlowGradient.color = color;
				phillyWindowEvent.color = color;

				color.brightness *= 0.5;
				street.color = color;

			case 2: // 重置渐变并生成粒子
				if (!ClientPrefs.data.lowQuality)
				{
					var particlesNum:Int = FlxG.random.int(8, 12);
					var width:Float = (2000 / particlesNum);
					var color:FlxColor = glowColors[curLightEvent];
					for (j in 0...3)
					{
						for (i in 0...particlesNum)
						{
							var particle:PhillyGlowParticle = phillyGlowParticles.recycle(PhillyGlowParticle);
							particle.x = -400 + width * i + FlxG.random.float(-width / 5, width / 5);
							particle.y = phillyGlowGradient.originalY + 200 + (FlxG.random.float(0, 125) + j * 40);
							particle.color = color;
							particle.start();
							phillyGlowParticles.add(particle);
						}
					}
				}
				phillyGlowGradient.bop();
		}
	}

	function doFlash()
	{
		var color:FlxColor = FlxColor.WHITE;
		if (!ClientPrefs.data.flashing) color.alphaFloat = 0.5;

		FlxG.camera.flash(color, 0.15, null, true);
	}

	// ---------------------------------------------------------------------------
	// 官方 phillyTrainErect.hxc 的替身开场过场（Pico Mix week3：pico / philly-nice / blammed）
	// 触发：玩家为 pico-playable 且非编辑器试玩（官方判 bf.characterId == 'pico-playable'）
	// 50% 谁开枪、8% 爆炸分支；时序 0.3 喘气 → 4s 烟 → 6.3s 射手 → 8.75s 禁跳过(+爆炸 gf 吐血)
	// → 11.2s 血泊 / 11.5s 香烟 → 13s 收尾（爆炸+玩家开枪 = 对手已死，爆炸+对手开枪 = 直接结算）
	// ---------------------------------------------------------------------------
	var dopCutArmed:Bool = false;
	var dopCutActive:Bool = false;
	var dopCutSkipped:Bool = false;
	/** 过场已播时长：跳过给 0.4s 保护期，避免上一屏残留的 accept 把过场秒掉 */
	var dopCutElapsed:Float = 0;
	var dopCutGen:Int = 0;
	var dopTimers:Array<FlxTimer> = [];
	var dopPlayer:FlxAnimate;
	var dopOpponent:FlxAnimate;
	var dopBloodPool:FlxAnimate;
	var dopBloodExtending:Bool = false;
	var dopCigarette:BGSprite;
	var dopSkipText:FlxText;
	var dopMusic:FlxSound;
	var dopPlayerShoots:Bool = false;
	var dopExplode:Bool = false;
	var dopWasExplodeKill:Bool = false;
	static var dopLastPlayedAt:Float = 0;

	/** 舞台调色 shader（hue -26 / sat -16 / bright -5 / contrast 0），角色与过场替身共用同一份 */
	var stageColorShader:AdjustColorShader;
	/** 过场的独立屏幕相机（官方 camCutscene）：提示文本与黑幕都挂它，不受世界镜头缩放/平移影响 */
	var camCutscene:FlxCamera;

	/** 射手那只（活下来开枪的） */
	var dopShooter:FlxAnimate;
	/** 被打死那只（开场抽着烟、倒地的那只） */
	var dopDead:FlxAnimate;
	/** 过场镜头焦点（创建时由正戏角色的内容中点算出，官方对应 cameraFocusPoint） */
	var dopShooterFocus:Array<Float> = [0, 0];
	var dopCigaretteFocus:Array<Float> = [0, 0];
	/** 过场里播的一次性音效，跳过时要能掐掉（官方 PicoDopplegangerSprite.cancelSounds） */
	var dopSounds:Array<FlxSound> = [];

	// ---------------------------------------------------------------------------
	// 站位几何（全部来自实测，不是估算）
	//
	// `pico` / `pico-playable` 图集（base 与 PicoMix 是同一份）用 MX 矩阵，
	// 内容相对注册点：中心 +223、底边（鞋底）+475 —— 由 Animation.json 的 MX 逐帧合成算出。
	//
	// `pico_doppleganger` 用 M3D + TRP 结构，静态解算不可靠；这组数是从运行日志反推的：
	// 过场 0.5s 时 `spr.x + relativeX + cam.scroll` 与 `frameWidth/Height` 给出
	// 内容中心 +187.75、底边 +74.73（≈75，与旧版手抄常量一致，侧面证明这组数可信）。
	// ---------------------------------------------------------------------------
	static inline var PICO_CENTER_X:Float = 223;
	static inline var PICO_FEET_Y:Float = 475;
	/**
	 * 替身图集的内容中心，**按动作家族分开**：`*Player` 与 `*Opponent` 两套画法不同。
	 * 实测（日志反解，两个分支各一次）：Player 家族 +187.75 / +189.25，Opponent 家族 +132.34 / +132.35。
	 * 用同一个数会让站错侧的那只偏 55px。
	 */
	static inline var DOP_PLAYER_CENTER_X:Float = 188;
	static inline var DOP_OPPONENT_CENTER_X:Float = 132;
	static inline var DOP_FEET_Y:Float = 75;

	/**
	 * 把图集里的帧标签注册成动画。
	 * `pico_doppleganger` 的 8 段动作（shootPlayer / cigaretteOpponent …）只有帧标签，
	 * flxanimate 不会自动把标签变成 anim，直接 play 会失败并退回播主时间轴 ——
	 * 表现就是两只 pico 播同一套动作、完全没有互动。
	 */
	function registerDopplegangerAnims(spr:FlxAnimate, role:String):Void
	{
		for (base in ['shoot', 'explode', 'loop', 'cigarette'])
		{
			var name:String = base + role;
			if (spr.anim.existsByName(name)) continue;
			spr.anim.addByFrameLabel(name, name, 24, base == 'loop');
		}
	}

	/** 播一个过场音效并留引用，跳过时要能掐掉（`Paths.sound()` 返回的是 Sound 对象，不是路径串） */
	function dopSound(sound:Dynamic):Void
	{
		var s:FlxSound = FlxG.sound.play(sound, 1);
		if (s != null) dopSounds.push(s);
	}

	function dopStopSounds():Void
	{
		for (s in dopSounds)
			if (s != null) s.stop();
		dopSounds = [];
	}

	function createDopplegangerAssets():Void
	{
		dopPlayerShoots = FlxG.random.bool(50);
		dopExplode = FlxG.random.bool(8);

		dopBloodPool = new FlxAnimate(0, 0);
		Paths.loadAnimateAtlas(dopBloodPool, 'philly/erect/bloodPool');
		dopBloodPool.visible = false;

		dopPlayer = new FlxAnimate(0, 0);
		Paths.loadAnimateAtlas(dopPlayer, 'philly/erect/pico_doppleganger');
		dopOpponent = new FlxAnimate(0, 0);
		Paths.loadAnimateAtlas(dopOpponent, 'philly/erect/pico_doppleganger');

		registerDopplegangerAnims(dopPlayer, 'Player');
		registerDopplegangerAnims(dopOpponent, 'Opponent');

		// 抗锯齿：FlxAnimate 默认 antialiasing = false，分尸图按 .9 缩放后边缘全是硬锯齿。
		// 这里走 drawPixels 的 smoothing（纹理层过滤），跟全局「抗锯齿」开关一致。
		var aa:Bool = ClientPrefs.data.antialiasing;
		dopPlayer.antialiasing = aa;
		dopOpponent.antialiasing = aa;
		dopBloodPool.antialiasing = aa;

		// 先定两只各自的动作（官方 PicoDopplegangerSprite.doAnim 只决定播哪段）
		dopPlayer.anim.play((dopPlayerShoots ? 'shoot' : (dopExplode ? 'explode' : 'cigarette')) + 'Player', true);
		dopOpponent.anim.play((!dopPlayerShoots ? 'shoot' : (dopExplode ? 'explode' : 'cigarette')) + 'Opponent', true);

		// 站位：`char.x/y` **已经含组位移**（`FlxSpriteGroup.add()` 会把 group.x/y 加进成员），
		// 所以不能再加一次 `+ boyfriendGroup.x`。
		//
		// ⚠️ 关键一步：**对手是镜像绘制的**。`flxanimate/FlxAnimate.draw()` 里
		// `if (flipX) _matrix.a *= -1;`（`tx += width` 那行是注释掉的）→ 绕**本地原点**镜像，
		// 内容中心相对注册点直接反号。pico.json 的 `flip_x = true` 且它是 player2，
		// `Character` 里 `flipX = (json.flip_x != isPlayer)` → 对手那只的可见身体在
		// `dad.x - 223`（336），不是 `dad.x + 223`（782）。漏掉这一步整组会偏 223px。
		var bfCenterX:Float = boyfriend.x + (boyfriend.flipX ? -PICO_CENTER_X : PICO_CENTER_X);
		var dadCenterX:Float = dad.x + (dad.flipX ? -PICO_CENTER_X : PICO_CENTER_X);
		var groundY:Float = boyfriend.y + PICO_FEET_Y;

		// 每只替身压在自己那只正戏角色的内容中心上 → 过场前后站位连续，间距自然等于正戏的 ~670
		dopPlayer.setPosition(bfCenterX - DOP_PLAYER_CENTER_X, groundY - DOP_FEET_Y);
		dopOpponent.setPosition(dadCenterX - DOP_OPPONENT_CENTER_X, groundY - DOP_FEET_Y);

		dopShooter = dopPlayerShoots ? dopPlayer : dopOpponent;
		dopDead = dopPlayerShoots ? dopOpponent : dopPlayer;
		// 倒地那只自己的内容中心（Player / Opponent 两套画法数不同）
		var deadCenterX:Float = dopPlayerShoots ? DOP_OPPONENT_CENTER_X : DOP_PLAYER_CENTER_X;

		// 血泊铺在倒地那只脚下（替身自己的脚底 = 原点 + DOP_FEET_Y）
		dopBloodPool.setPosition(dopDead.x + deadCenterX - 60, dopDead.y + DOP_FEET_Y - 40);

		// 香烟：必须把动画名传进 BGSprite 构造 —— 不传 animArray 时 BGSprite 走 loadGraphic，
		// 整张 cigarette.png 会被当成一帧画出来（看到的"一整个图集"）。
		dopCigarette = new BGSprite('philly/erect/cigarette', 0, 0, 1, 1, ['cigarette spit'], false);
		dopCigarette.antialiasing = aa;
		dopCigarette.flipX = dopPlayerShoots;
		dopCigarette.setPosition(dopDead.x + deadCenterX - 120, dopDead.y + DOP_FEET_Y - 230);
		dopCigarette.visible = false;

		// 镜头焦点（官方 cameraFocusPoint）：角色内容中心 + 阵营偏移（对手 +150 / 玩家 -100），纵向取身体中段
		var bfFocus:Array<Float> = [bfCenterX - 100, groundY - 337];
		var dadFocus:Array<Float> = [dadCenterX + 150, groundY - 337];
		dopShooterFocus = dopPlayerShoots ? bfFocus : dadFocus;
		dopCigaretteFocus = dopPlayerShoots ? dadFocus : bfFocus;

		// 分层：血泊/香烟垫底，射手一侧的替身在上
		addBehindDad(dopBloodPool);
		addBehindDad(dopCigarette);
		if (dopPlayerShoots)
		{
			addBehindDad(dopOpponent);
			addBehindDad(dopPlayer);
		}
		else
		{
			addBehindDad(dopPlayer);
			addBehindDad(dopOpponent);
		}
	}

	function dopGangerCutscene()
	{
		if (!dopCutArmed) { startCountdown(); return; }   // 防重入
		dopCutArmed = false;
		dopLastPlayedAt = Date.now().getTime();
		dopCutActive = true;
		dopCutSkipped = false;
		dopCutElapsed = 0;

		inCutscene = true;
		canPause = false;
		camHUD.visible = false;

		createDopplegangerAssets();

		// 过场替身沿用舞台的调色（官方 buildStage：colorShader = AdjustColorShader，
		// hue -26 / sat -16 / contrast 0 / brightness -5，再挂到两只替身和血泊上）。
		// 不能拿 boyfriend.shader：过场跑在 create() 里，角色还没拿到 shader。
		if (stageColorShader != null)
		{
			dopPlayer.shader = stageColorShader;
			dopOpponent.shader = stageColorShader;
			dopBloodPool.shader = stageColorShader;
		}

		boyfriend.visible = false;
		dad.visible = false;

		dopMusic = FlxG.sound.play(Paths.music('cutscene/' + (dopExplode ? 'cutscene2' : 'cutscene')), 1, false);
		FlxG.sound.music.pause();   // 官方此时歌还没起，保险静音标题音乐残留

		// 动画 + 音效（官方 PicoDopplegangerSprite.doAnim）；两只的初始动作已在
		// createDopplegangerAssets 里按实际要播的帧摆好位，这里不要再 play 一次，
		// 否则会回到主时间轴首帧、刚量好的落点全白算。
		var gen = dopCutGen;

		dopTimer(0.3, gen, function() dopSound(Paths.sound('cutscene/picoGasp')));
		if (dopPlayerShoots)
		{
			dopTimer(6.29, gen, function() dopSound(Paths.sound('cutscene/picoShoot')));
			dopTimer(10.33, gen, function() dopSound(Paths.sound('cutscene/picoSpin')));
		}
		else if (dopExplode)
		{
			dopTimer(3.7, gen, function() dopSound(Paths.sound('cutscene/picoCigarette2')));
			dopTimer(8.75, gen, function() dopSound(Paths.sound('cutscene/picoExplode')));
		}
		else
		{
			dopTimer(3.7, gen, function() dopSound(Paths.sound('cutscene/picoCigarette')));
		}

		// 相机：两人中点 → 烟 → 射手 → （8.75s 禁跳过）回烟 → 血泊 → 香烟
		var shooter:Array<Float> = dopShooterFocus;
		var cigarettePos:Array<Float> = dopCigaretteFocus;
		var mid:Array<Float> = [(shooter[0] + cigarettePos[0]) / 2, (shooter[1] + cigarettePos[1]) / 2];

		game.isCameraOnForcedPos = true;
		camFollow.setPosition(mid[0], mid[1]);
		// FE 没有 Psych 的 camFollowPos（官方靠它把镜头瞬时搬到位），用 snapToTarget 等效硬切
		FlxG.camera.snapToTarget();

		dopTimer(4, gen, function() game.camFollow.setPosition(cigarettePos[0], cigarettePos[1]));
		dopTimer(6.3, gen, function() game.camFollow.setPosition(shooter[0], shooter[1]));
		dopTimer(8.75, gen, function() {
			dopCutSkipped = true;   // 官方在此关闭跳过
			if (dopSkipText != null)
			{
				FlxTween.tween(dopSkipText, {alpha: 0}, 0.5, {ease: FlxEase.quadIn,
					onComplete: function(_) { if (dopSkipText != null) dopSkipText.visible = false; }});
			}
			game.camFollow.setPosition(cigarettePos[0], cigarettePos[1]);
			// 爆炸时 gf 吐血（FE nene atlas 无 drop70 动画时静默跳过）
			if (dopExplode && gf != null && gf.hasAnimation('drop70')) gf.playAnim('drop70', true);
		});
		dopTimer(11.2, gen, function() {
			if (dopExplode)
			{
				dopBloodPool.visible = true;
				dopBloodPool.anim.play('', true);
				dopBloodExtending = true;
			}
		});
		dopTimer(11.5, gen, function() {
			if (!dopExplode)
			{
				dopCigarette.visible = true;
				dopCigarette.animation.play('cigarette spit', true);
			}
		});
		dopTimer(13, gen, function() dopFinish());

		// 跳过提示 + 黑幕都挂在过场自己的相机上（官方 camCutscene）。
		// 挂 camGame 会跟着世界镜头 zoom/平移飞出屏幕；挂 camHUD 又因为过场期间 camHUD.visible = false
		// 而根本不会被绘制 —— 这就是之前"跳过提示看不见"的两种成因。
		camCutscene = new FlxCamera();
		camCutscene.bgColor.alpha = 0;
		camCutscene.zoom = 1;   // 1:1，文本坐标就是屏幕坐标
		FlxG.cameras.add(camCutscene, false);

		dopSkipText = new FlxText(FlxG.width - 344, FlxG.height - 102, 320, 'Skip [Enter]', 24);
		dopSkipText.setFormat(Paths.font('vcr.ttf'), 24, FlxColor.WHITE);
		dopSkipText.alignment = 'right';
		dopSkipText.borderSize = 2;
		dopSkipText.borderColor = FlxColor.BLACK;
		dopSkipText.scrollFactor.set();
		dopSkipText.cameras = [camCutscene];
		insert(members.length, dopSkipText);
	}

	/** 跳过键：accept（Enter / Space）；移动端直接点屏幕 */
	function dopSkipPressed():Bool
	{
		if (Controls.instance.justPressed('accept')) return true;
		#if mobile
		if (FlxG.mouse.justPressed) return true;
		#end
		return false;
	}

	function dopDestroyCutCamera():Void
	{
		if (camCutscene == null) return;
		FlxG.cameras.remove(camCutscene, false);
		camCutscene = null;
	}

	function dopTimer(sec:Float, gen:Int, fn:Void->Void)
	{
		var tmr = new FlxTimer();
		dopTimers.push(tmr);
		tmr.start(sec, function(_) {
			if (gen != dopCutGen) return;
			fn();
		});
	}

	function dopCleanupSprites()
	{
		if (dopPlayer != null) { remove(dopPlayer, true); dopPlayer = null; }
		if (dopOpponent != null) { remove(dopOpponent, true); dopOpponent = null; }
		if (dopBloodPool != null) { remove(dopBloodPool, true); dopBloodPool = null; }
		if (dopCigarette != null) { remove(dopCigarette, true); dopCigarette = null; }
		if (dopSkipText != null) { remove(dopSkipText, true); dopSkipText = null; }
		dopShooter = null;
		dopDead = null;
		dopBloodExtending = false;
	}

	function dopFinish()
	{
		dopCutActive = false;
		dopCutGen++;
		for (t in dopTimers) { try t.cancel(); }
		dopTimers = [];
		if (dopMusic != null) { dopMusic.stop(); dopMusic = null; }
		dopStopSounds();   // 正常收尾也清一次，防止音频对象残留
		var wasExplodeKill = dopExplode && !dopPlayerShoots;
		dopWasExplodeKill = wasExplodeKill;
		dopCleanupSprites();
		dopDestroyCutCamera();

		if (wasExplodeKill)
		{
			// 官方：对手开枪 + 爆炸 = 玩家被爆头，歌直接结束
			if (dad != null) dad.visible = true;
			camHUD.fade(FlxColor.BLACK, 1, false, null, true);
			dopTimer(1, dopCutGen, function() {
				camHUD.fade(FlxColor.BLACK, 0.5, true, null, true);
				game.health = 2;
				dopCutActive = false;
				endSong();
			});
			dopCutActive = true; // 保持屏蔽输入直到结束
		}
		else
		{
			dopCutActive = false;
			if (boyfriend != null) boyfriend.visible = true;
			if (dad != null) dad.visible = true;
			inCutscene = false;
			canPause = true;
			// 对手已死：静掉对手人声（FE 的对手人声是独立音轨 opponentVocals）
			if (dopExplode && dopPlayerShoots && game.opponentVocals != null) game.opponentVocals.volume = 0;
			dopRestoreCamera();
			startCountdown();
		}

		inCutscene = false;
		canPause = true;
		camHUD.visible = true;

	}

	// 过场把镜头锁在舞台中间，收尾要还给常规 section 跟随
	function dopRestoreCamera():Void
	{
		game.isCameraOnForcedPos = false;
		moveCameraSection();
	}

	function dopSkip()
	{
		if (dopCutSkipped || !dopCutActive) return;
		dopCutSkipped = true;
		dopExplode = false;   // 官方：跳过强制走非爆炸收尾
		dopCutGen++;
		var gen:Int = dopCutGen;
		for (t in dopTimers) { try t.cancel(); }
		dopTimers = [];
		if (dopMusic != null) dopMusic.fadeOut(0.5, 0);
		// 官方 skipCutscene：清定时器 + cancelSounds。之前只淡出音乐，正在播的一次性音效
		// （喘气 / 开枪 / 爆炸）会继续播完 —— 这就是"跳过动画音效不停"。
		dopStopSounds();
		if (dopSkipText != null) dopSkipText.visible = false;
		// 黑幕必须画在过场相机上：过场期间 camHUD.visible = false，对它 fade 一点都看不见。
		if (camCutscene != null) camCutscene.fade(FlxColor.BLACK, 0.5, false, null, true);

		dopTimer(0.5, gen, function() {
			if (camCutscene != null) camCutscene.fade(FlxColor.BLACK, 0.5, true, null, true);
			if (dopMusic != null) { dopMusic.stop(); dopMusic = null; }
			dopStopSounds();
			dopCleanupSprites();
			if (boyfriend != null) boyfriend.visible = true;
			if (dad != null) dad.visible = true;
			inCutscene = false;
			canPause = true;
			dopCutActive = false;    // 之前漏了：跳过后状态一直卡在"过场中"
			camHUD.visible = true;   // 之前漏了：跳过后整条 HUD 再也不显示
			dopRestoreCamera();
			startCountdown();
			// 淡出播完再拆相机，提前拆会直接闪一下
			dopTimer(0.6, gen, function() dopDestroyCutCamera());
		});
	}

	override function destroy()
	{
		// 过场中途退出（结算 / 切歌）时也要拆掉过场相机：FlxG.cameras 是跨 state 的，
		// 留下一个空相机会一直排在渲染链末尾。
		dopDestroyCutCamera();
		super.destroy();
	}

	override function startSong()
	{
		super.startSong();
		// 爆炸 + 玩家开枪：对手已死，全程静音对手人声
		if (dopWasExplodeKill && game.opponentVocals != null) game.opponentVocals.volume = 0;
	}
}
#end
