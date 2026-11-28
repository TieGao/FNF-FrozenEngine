// stress-pico 的 Otis 演出（官方 otis-speaker.hxc 移植）
// 数据源：content/VanillaSongs/PicoMix/shared/data/stress/picospeaker.json
//         （官方 picospeaker 难度，584 条，音符 [时间, 方向] 决定何时朝哪边开枪）
// 四件事：按谱面播 shoot1-4、在枪口位置放闪光、把 ABot 音箱挂到 gf 身上、
//         放其他 tankman 跑进来被扫射打死（官方 TankmanSpriteGroup，erect 版）。
//
// gf 每拍都会 dance() 回 idle，会把 shoot 动画掐断 —— 开枪后用 skipDance 开一个
// 时间窗挡住，窗口过了再放开（用时间窗而不是等动画结束，重进/暂停也不会卡死）。

// ---- 可调项（坐标都是相对 gf 锚点的像素） ----
// 枪口闪光位置，下标 = 谱面方向 0..3。用 otis 各开枪帧的最外沿（枪口）与闪光帧的
// 内容中心离线对齐出来的（otis 的 anim offsets 全为 0，所以直接叠在 gf 锚点上）。
// 实机发现偏，就调这张表。
var MUZZLE_OFFSETS = [[333, -365], [395, -439], [-835, -408], [-906, -472]];
var ENABLE_MUZZLE = true;
// ABot 音箱位置（相对 gf 精灵**左上角**，x 右正 / y 下正）
//
// 官方 otis-speaker.hxc 写的是 `this.x + 170` / `this.y + 455`，但那两个数还要减去
// `-(-globalOffsets * scale)` 的补偿：otis-speaker.json 的 offsets 是 [-13, -132]，
// 所以对「精灵左上角」而言官方实际是 (+157, +323)。
// 再叠一层引擎差异：官方 abot 是 ABotAtlasSprite（原点 = 图集内容左上角），
// FE 的 ABotSpeaker 是 FlxSpriteGroup，内部 speaker 画在 (-65, -10)、眼睛/频谱各自再偏，
// 组原点比图集内容原点偏左上约 (65, 10) —— 即同一个视觉位置要多加 (65, 10)。
// 合计 = (157 + 65, 323 + 10)。实机发现偏低偏左就调这两个数。
var ABOT_OFFSET = [-290, -30];
var ENABLE_ABOT = true;
// 开枪后禁舞时长（ms）：shoot 动画 12 帧 @24fps ≈ 500ms
var SHOOT_HOLD = 520;

var shootTimes:Array<Float> = [];
var shootDirs:Array<Int> = [];
var armed:Bool = false;
var shootUntil:Float = 0;

var muzzle:FlxSprite = null;
var abot:ABotSpeaker = null;

// ---------------------------------------------------------------------------
// 被 Otis 扫射打死的其他 tankman（官方 TankmanSpriteGroup + TankmanSprite，erect 版）
//   官方在 stress-pico.hxc 里 new TankmanSpriteGroup(true) 挂到舞台上，
//   从 picospeaker 谱面里随机抽 1/16 的音符当「兵」的出场时间；兵从屏幕一侧跑进来，
//   跑到边缘正好是那个音符的时间 → 播 shot 动画（= Otis 开同一枪的瞬间）→ 消失。
//   FE 的 erect 舞台（TankErect）没有这段（只有非 erect 的 Tank.hx 有，且不认 Otis），
//   所以在脚本里补：直接复用引擎的 TankmenBG（同一套 tankmanKilled1 图集与跑动逻辑）。
// ---------------------------------------------------------------------------
var ENABLE_TANKMEN = true;
var TANKMAN_CHANCE = 6.25;   // 官方 FlxG.random.bool(1 / 16 * 100)
var TANKMAN_Y = 200;         // 官方 erect 值（base 是 200 + rand(50, 100)）
// 引擎的 TankmenBG 自带 0.8（= 原版 Stress 的观感，Tank.hx 用的就是这个），这里保持同口径；
// 官方 TankmanSpriteGroup 里 scale.set(1.10) 会盖掉构造时的 setGraphicSize(0.4)，
// 所以原版实际上是 1.0 / 1.10。想更贴原版就调成 1.1。
var TANKMAN_SCALE = 1.1;
var tankmanCount:Int = 0;

function onCreatePost(?e)
{
	var p = PlayState.instance;
	if (p == null || p.chartingMode) return;

	var gf = p.gf;
	if (gf == null || gf.curCharacter != 'otis-speaker') return;

	armed = true;
	loadChart();
	buildMuzzle(p);
	buildAbot(p);
	buildTankmen(p);
	prewarm(gf);
}

// ---------------------------------------------------------------------------
// 预热：FlxAnimate 的每一帧都要现场构建符号实例树，首次播放会掉帧。
// 这里把 idle + shoot1-4 的每一帧都先渲染一遍（5 个动画正好覆盖 otis all 的 65 帧），
// 正式开枪时实例已缓存。atlas.update(0) 里 FlxAnim.update 第一行就无条件走 updateRender，
// 所以 elapsed 传 0 也能把该帧实例化。
// ---------------------------------------------------------------------------
function prewarm(gf)
{
	if (gf == null) return;
	var names = ['idle', 'shoot1', 'shoot2', 'shoot3', 'shoot4'];
	for (n in names) prewarmAnim(gf, n);
	try { gf.playAnim('idle', true); } catch (e:Dynamic) {}
}

function prewarmAnim(ch, name)
{
	if (ch == null || !ch.hasAnimation(name)) return;
	try
	{
		ch.playAnim(name, true);
		var atlas = ch.atlas;
		if (atlas == null || atlas.anim == null) return;
		var len:Int = atlas.anim.length;
		for (i in 0...len)
		{
			atlas.anim.curFrame = i;
			atlas.update(0);
		}
	}
	catch (e:Dynamic) {}
}

// ---------------------------------------------------------------------------
// picospeaker 谱面：每首只有一份（不带难度/变体后缀），直接读文件
// ---------------------------------------------------------------------------
function loadChart()
{
	shootTimes = [];
	shootDirs = [];

	var path = Paths.json('stress/picospeaker');
	if (path == null || !FileSystem.exists(path))
	{
		debugPrint('otis: picospeaker chart not found');
		return;
	}

	try
	{
		var data = parseJson(File.getContent(path));
		if (data == null) return;
		// 兼容扁平与 {"song": {...}} 两种写法（本包是扁平）
		var songData = data;
		if (songData.notes == null && data.song != null) songData = data.song;
		if (songData.notes == null) return;

		for (sec in songData.notes)
		{
			var notes = sec.sectionNotes;
			if (notes == null) continue;
			for (n in notes)
			{
				shootTimes.push(n[0]);
				shootDirs.push(Std.int(n[1]) % 4);
			}
		}
		debugPrint('otis: loaded ' + shootTimes.length + ' shots');
	}
	catch (e:Dynamic)
	{
		debugPrint('otis: picospeaker parse failed: ' + e);
	}
}

// ---------------------------------------------------------------------------
// 枪口闪光：官方 characters/otis/muzzle-flashes/otis_flashes，四组帧按方向各播一组
// ---------------------------------------------------------------------------
function buildMuzzle(p)
{
	if (!ENABLE_MUZZLE) return;
	try
	{
		muzzle = new FlxSprite(0, 0);
		muzzle.frames = Paths.getSparrowAtlas('characters/otis-speaker/muzzle-flashes/otis_flashes');
		muzzle.animation.addByPrefix('shoot1', 'shoot back0', 24, false);
		muzzle.animation.addByPrefix('shoot2', 'shoot back low0', 24, false);
		muzzle.animation.addByPrefix('shoot3', 'shoot forward0', 24, false);
		muzzle.animation.addByPrefix('shoot4', 'shoot forward low0', 24, false);
		muzzle.antialiasing = ClientPrefs.data.antialiasing;
		muzzle.visible = false;
		// 层级压在 gf 之上（gfGroup 的下一层）
		var idx = p.members.indexOf(p.gfGroup);
		if (idx >= 0) p.insert(idx + 1, muzzle) else p.add(muzzle);
	}
	catch (e:Dynamic)
	{
		debugPrint('otis: muzzle build failed: ' + e);
		muzzle = null;
	}
}

// ---------------------------------------------------------------------------
// ABot 音箱（官方挂在 otis-speaker 角色脚本上；引擎角色是数据驱动的，这里补挂）
// ---------------------------------------------------------------------------
function buildAbot(p)
{
	if (!ENABLE_ABOT) return;
	try
	{
		addHaxeLibrary('ABotSpeaker', 'states.stages.objects');
		var gf = p.gf;
		abot = new ABotSpeaker(gf.x + ABOT_OFFSET[0], gf.y + ABOT_OFFSET[1]);
		var idx = p.members.indexOf(p.gfGroup);
		if (idx >= 0) p.insert(idx, abot) else p.add(abot);
		abot.updateABotEye(1, true);
		debugPrint('otis: abot gf(' + gf.x + ',' + gf.y + ') + ' + ABOT_OFFSET[0] + ',' + ABOT_OFFSET[1]);
	}
	catch (e:Dynamic)
	{
		debugPrint('otis: abot build failed: ' + e);
		abot = null;
	}
}

function onSongStart()
{
	if (abot != null)
	{
		try { abot.snd = FlxG.sound.music; }
		catch (e:Dynamic) {}
	}
}

// ---------------------------------------------------------------------------
// 跑进来被打死的其他 tankman
//
// 兵在开场一次性全部建好（同 Tank.hx 的写法），靠 TankmenBG.update 按 songPosition
// 自己算 x：离 strumTime 还远时 x 在屏幕外，时间逼近才跑进画面，到点播 shot 然后 kill。
// 方向按官方取样规则：音符 data 0/1（Otis 枪口朝右 shoot1/2）→ 从右侧跑来，
// 2/3（朝左 shoot3/4）→ 从左侧跑来；TankmenBG 的第 3 参语义是「从左侧跑来」。
// ---------------------------------------------------------------------------
function buildTankmen(p)
{
	if (!ENABLE_TANKMEN) return;
	if (shootTimes.length == 0) return;

	try
	{
		addHaxeLibrary('TankmenBG', 'states.stages.objects');
		// 层级：逐个塞在 gfGroup 之前 → 压在角色下面（官方 zIndex 30，角色 100+）
		var idx = p.members.indexOf(p.gfGroup);
		var count:Int = 0;
		var total:Int = shootTimes.length;
		for (i in 0...total)
		{
			if (!FlxG.random.bool(TANKMAN_CHANCE)) continue;

			var fromLeft:Bool = shootDirs[i] >= 2;
			var tm = new TankmenBG(9999, TANKMAN_Y, fromLeft);
			tm.strumTime = shootTimes[i];
			tm.resetShit(9999, TANKMAN_Y, fromLeft);
			tm.scale.set(TANKMAN_SCALE, TANKMAN_SCALE);
			tm.updateHitbox();
			if (idx >= 0) p.insert(idx, tm) else p.add(tm);
			count = count + 1;
		}
		tankmanCount = count;
		debugPrint('otis: spawned ' + count + ' tankmen');
	}
	catch (e:Dynamic)
	{
		debugPrint('otis: tankmen build failed: ' + e);
	}
}

// ---------------------------------------------------------------------------
// 逐帧：按时间点触发开枪
// ---------------------------------------------------------------------------
function onUpdate(elapsed)
{
	if (!armed) return;
	var p = PlayState.instance;
	if (p == null) return;

	if (shootUntil > 0 && Conductor.songPosition > shootUntil)
	{
		shootUntil = 0;
		if (p.gf != null) p.gf.skipDance = false;
	}

	if (muzzle != null && muzzle.visible && muzzle.animation.curAnim != null && muzzle.animation.finished)
		muzzle.visible = false;

	// 队列用 shift 消耗（脚本顶层变量的 ++ 在 Iris hscript 里不生效，不能拿它当游标，
	// 否则 while 条件恒成立 → 单帧内无限开枪 → 主线程卡死）。
	// for 的计数由解释器自己维护，天然有上限，避免再出同类事故。
	for (i in 0...8)
	{
		if (shootTimes.length == 0 || shootTimes[0] > Conductor.songPosition) break;

		var dir:Int = shootDirs.shift();
		shootTimes.shift();
		if (dir == null) dir = 0;
		try { fire(dir); } catch (e:Dynamic) {}
	}
}

function fire(dir:Int)
{
	var p = PlayState.instance;
	var gf = p.gf;
	if (gf == null) return;

	var anim = 'shoot' + (dir + 1);
	if (gf.hasAnimation(anim))
	{
		gf.playAnim(anim, true);
		gf.skipDance = true;
		shootUntil = Conductor.songPosition + SHOOT_HOLD;
	}

	if (muzzle != null)
	{
		var off = MUZZLE_OFFSETS[dir];
		if (off == null) off = [0, 0];
		muzzle.setPosition(gf.x + off[0], gf.y + off[1]);
		muzzle.visible = true;
		muzzle.animation.play(anim, true);
	}
}

// 官方 otis-speaker.hxc 按 FocusCamera 的 char 挪瞳孔；FE 的 ABotSpeaker 用眼动近似
function onEvent(name, value1, value2, strumTime)
{
	if (name != 'Set Camera Target' || abot == null) return;

	var v = (value1 == null) ? '' : value1.toLowerCase();
	if (v.indexOf('bf') == 0 || v == 'boyfriend') abot.updateABotEye(1);
	else if (v.indexOf('dad') == 0) abot.updateABotEye(0);
}

function onDestroy(?e)
{
	armed = false;
	shootTimes = [];
	shootDirs = [];
	tankmanCount = 0;
	abot = null;
	muzzle = null;
}
