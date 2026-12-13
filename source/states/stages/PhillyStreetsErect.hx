package states.stages;

#if STAGE_ERECT
/**
 * Weekend 1（phillyStreets）的 erect 变体舞台。
 *
 * 继承 `PhillyStreets`：车流 / 红绿灯 / 雨 shader / Nene 的刀 / 谱面 note type / darnell 过场全都复用，
 * 只换掉道具那一摊（`createStageProps()`）并补上 erect 独有的滚动天空、雾带和纸片。
 *
 * 道具 / 坐标照原版 `phillyStreetsErect` 舞台（引擎侧 erect 图片与原版逐字节相同，坐标能直接用）；
 * 原版没有的雾带与「三张平铺天空」照 Erect Mode 的 `streetsErect.lua`。
 */
class PhillyStreetsErect extends PhillyStreets
{
	/**
	 * 站位微调（单位像素，x 正=右、y 正=下；0 就是 stage json 原值）。
	 * 只影响本舞台，不改 `phillyStreets-erect.json`；改完重进歌生效。
	 * 偏移打在角色身上（不是 group），所以镜头跟随会一起跟。
	 */
	static var BF_OFFSET:Array<Float> = [-200, 0]; // 玩家（pico-playable）：偏右 → 往左拉
	static var GF_OFFSET:Array<Float> = [0, 0]; // girlfriend 通用微调（普通 gf 也吃）
	static var DAD_OFFSET:Array<Float> = [0, -100]; // 丹尼尔：偏下 → 往上提

	/**
	 * nene 专属微调（只有 girlfriend 名字以 nene 开头时才叠加，普通 gf 不吃）。
	 *
	 * nene 是**坐在 ABot 音箱上**的，所以音箱算是她的凳子：这里的位移会同步平移音箱
	 * （见 applyCharacterOffsets 里 abot 那一段），不会出现「人上去了、凳子留在原地」。
	 * 只想单独挪音箱，请改父类的 `PhillyStreets.ABOT_OFFSET`。
	 *
	 * 历史：2026-11-08 这里曾写死一句 `gf.y -= 200`，位置写在 abot 的位移之前、
	 * 而 abot 只抄 GF_OFFSET，结果只有 nene 上移 200、音箱原地不动 ——
	 * 两者相对距离从 Psych 原版的 350 被拉成 550，实机看着就是错位。
	 * 现在这段归 NENE_OFFSET 统一管、abot 一并吃下。
	 * 2026-12-13：nene.json 的 position 从 580 统一到 380（对齐 Pico Mix 的 V-Slice 舞台），
	 * 本值随之从 -200 改为 0，人／音箱一起少压 200，相对距离不变、画面与改前一致。
	 */
	static var NENE_OFFSET:Array<Float> = [0, 0]; // nene.json 的 position 已统一到 380，这里不再额外下压；相对音箱关系见 applyCharacterOffsets

	/** 雾带配置：6 组 × 3 张，同组互相追尾、出屏后绕回队尾。 */
	static var MIST_IMAGE:Array<String> = ['mistMid', 'mistMid', 'mistBack', 'mistMid', 'mistBack', 'mistMid'];
	static var MIST_SCROLL:Array<Float> = [1.2, 1.1, 1.2, 0.95, 0.8, 0.5];
	static var MIST_ALPHA:Array<Float> = [0.6, 0.6, 0.8, 0.5, 1, 1];
	static var MIST_VELOCITY:Array<Float> = [172, 150, -80, -50, 40, 20];
	static var MIST_SCALE:Array<Float> = [1, 1, 1, 0.8, 0.7, 1.1];
	static var MIST_BASE_Y:Array<Float> = [660, 500, 540, 230, 170, -80];
	static var MIST_SWAY:Array<Float> = [70, 80, 60, 70, 50, 100];
	static var MIST_SWAY_SPEED:Array<Float> = [0.35, 0.3, 0.4, 0.3, 0.35, 0.08];

	var skyTiles:Array<BGSprite> = [];
	var mists:Array<Array<BGSprite>> = [null, null, null, null, null, null];
	var paper:FlxSprite;
	var paperCoolingDown:Bool = false;
	var mistTime:Float = 0;

	override function createStageProps():Void
	{
		// 原版 erect 的天空是 3 张 phillySkybox 平铺滚动（lowQuality 时 2 张）
		var low:Bool = ClientPrefs.data.lowQuality;
		var skyCount:Int = low ? 2 : 3;
		var skyStartX:Float = low ? -450 : -650;
		for (i in 0...skyCount)
		{
			var sky:BGSprite = new BGSprite('phillyStreets/erect/phillySkybox', skyStartX, -375, 0.1, 0.1);
			sky.setGraphicSize(Std.int(sky.width * 0.65));
			sky.updateHitbox();
			sky.x += sky.width * i;
			add(sky);
			skyTiles.push(sky);
		}

		var skyline:BGSprite = new BGSprite('phillyStreets/erect/phillySkyline', -545, -273, 0.2, 0.2);
		add(skyline);
		darkenable.push(skyline);

		var city:BGSprite = new BGSprite('phillyStreets/erect/phillyForegroundCity', 600, 69, 0.3, 0.3);
		add(city);
		darkenable.push(city);

		addMist(5, city); // mist6 贴在城市后面

		var city2:BGSprite = new BGSprite('phillyStreets/erect/phillyForegroundCity', 1860, 185, 0.3, 0.3);
		city2.angle = 5;
		city2.flipX = true;
		add(city2);
		darkenable.push(city2);

		var construction:BGSprite = new BGSprite('phillyStreets/erect/phillyConstruction', 1795, 360, 0.7, 1);
		add(construction);
		darkenable.push(construction);

		var highwayLights:BGSprite = new BGSprite('phillyStreets/erect/phillyHighwayLights', 122, 201, 0.8, 0.8);
		add(highwayLights);
		darkenable.push(highwayLights);

		// 这张 lightmap 原版就用非 erect 的那份
		var highwayLightsLightmap:BGSprite = new BGSprite('phillyStreets/phillyHighwayLights_lightmap', 122, 201, 0.8, 0.8);
		highwayLightsLightmap.blend = ADD;
		highwayLightsLightmap.alpha = 0.6;
		add(highwayLightsLightmap);
		darkenable.push(highwayLightsLightmap);

		var highway:BGSprite = new BGSprite('phillyStreets/erect/phillyHighway', -23, 105, 0.8, 0.8);
		add(highway);
		darkenable.push(highway);

		// 原版 zIndex：cars2(78) 在 cars1(80) 后面，且 cars2 水平翻转
		phillyCars2 = new BGSprite('phillyStreets/erect/phillyCars', 1200, 818, 0.9, 1, ['car1', 'car2', 'car3', 'car4'], false);
		phillyCars2.flipX = true;
		add(phillyCars2);
		darkenable.push(phillyCars2);

		phillyCars = new BGSprite('phillyStreets/erect/phillyCars', 1200, 818, 0.9, 1, ['car1', 'car2', 'car3', 'car4'], false);
		add(phillyCars);
		darkenable.push(phillyCars);

		addMist(4, phillyCars); // mist5 贴在车后面

		phillyTraffic = new BGSprite('phillyStreets/erect/phillyTraffic', 1840, 608, 0.9, 1, ['redtogreen', 'greentored'], false);
		add(phillyTraffic);
		darkenable.push(phillyTraffic);

		var trafficLightmap:BGSprite = new BGSprite('phillyStreets/erect/phillyTraffic_lightmap', 1840, 608, 0.9, 1);
		trafficLightmap.blend = ADD;
		trafficLightmap.alpha = 0.6;
		add(trafficLightmap);
		darkenable.push(trafficLightmap);

		var grey1:BGSprite = new BGSprite('phillyStreets/erect/greyGradient', -388, 7, 1, 1);
		grey1.setGraphicSize(Std.int(grey1.width * 1.3));
		grey1.updateHitbox();
		grey1.blend = ADD;
		grey1.alpha = 0.3;
		add(grey1);
		darkenable.push(grey1);

		addMist(3, grey1); // mist4 贴在渐变后面

		var grey2:BGSprite = new BGSprite('phillyStreets/erect/greyGradient', -388, 7, 1, 1);
		grey2.setGraphicSize(Std.int(grey2.width * 1.3));
		grey2.updateHitbox();
		grey2.blend = MULTIPLY;
		grey2.alpha = 0.8;
		add(grey2);
		darkenable.push(grey2);

		var foreground:BGSprite = new BGSprite('phillyStreets/erect/phillyForeground', 88, 317, 1, 1);
		add(foreground);
		darkenable.push(foreground);

		// 最前面三组雾带（原版是 addLuaSprite(name, true)）
		addMist(0);
		addMist(1);
		addMist(2);

		paper = new FlxSprite(350, 608);
		paper.frames = Paths.getSparrowAtlas('phillyStreets/erect/paper');
		paper.animation.addByPrefix('blow', 'Paper Blowing instance 1', 24, false);
		paper.scrollFactor.set(1.1, 1.1);
		paper.antialiasing = ClientPrefs.data.antialiasing;
		paper.visible = false;
		add(paper);
	}
	override function createPost():Void
	{
		super.createPost(); // 音箱堆 / nene 工具等
		applyCharacterOffsets();
	}

	/**
	 * 把各套偏移套到对应对象上（角色已创建，createPost 里调用一次）。
	 * nene 本体吃 GF_OFFSET + NENE_OFFSET；ABot 音箱吃 ABOT_OFFSET + NENE_OFFSET（凳子跟着人走）。
	 * 想让音箱不跟 nene 走，就改 ABOT_OFFSET 把差值补回来。
	 */
	function applyCharacterOffsets():Void
	{
		if (boyfriend != null)
		{
			boyfriend.x += BF_OFFSET[0];
			boyfriend.y += BF_OFFSET[1];
		}
		if (dad != null)
		{
			dad.x += DAD_OFFSET[0];
			dad.y += DAD_OFFSET[1];
		}

		var gfChar:String = PlayState.SONG.gfVersion;
		if (gfChar == null || gfChar.length < 1) gfChar = 'gf';
		var isNene:Bool = gfChar.toLowerCase().startsWith('nene');

		if (gf != null)
		{
			gf.x += GF_OFFSET[0];
			gf.y += GF_OFFSET[1];
			if (isNene) // nene 专属补丁，只动本体
			{
				gf.x += NENE_OFFSET[0];
				gf.y += NENE_OFFSET[1];
			}
		}

		if (abot != null)
		{
			// 基准是舞台落点 gfGroup（= stage json 的 girlfriend），不跟 nene 角色 json 的 position 走；
			// 再叠 ABOT_OFFSET 做「音箱相对 nene 单独偏一点」的微调。
			abot.x = gfGroup.x + PhillyStreets.ABOT_OFFSET[0];
			abot.y = gfGroup.y + PhillyStreets.ABOT_OFFSET[1];
			if (isNene) // 音箱是 nene 的凳子：人挪，凳子跟着挪
			{
				abot.x += NENE_OFFSET[0];
				abot.y += NENE_OFFSET[1];
			}
		}
	}

	/** 建一组雾带（3 张同图互相追尾）。给了 `after` 就插在它后面，否则追加到最前。 */
	function addMist(index:Int, ?after:FlxSprite):Void
	{
		if (ClientPrefs.data.lowQuality) return;

		var group:Array<BGSprite> = [];
		for (i in 0...3)
		{
			var mist:BGSprite = new BGSprite('phillyStreets/erect/${MIST_IMAGE[index]}', -650, -100, MIST_SCROLL[index], MIST_SCROLL[index]);
			mist.setGraphicSize(Std.int(mist.width * MIST_SCALE[index]));
			mist.updateHitbox();
			mist.blend = ADD;
			mist.alpha = MIST_ALPHA[index];
			mist.color = 0x5C5C5C;
			mist.active = true; // BGSprite 传 null animArray 时会关掉 active，velocity 就不生效了
			mist.velocity.x = MIST_VELOCITY[index];
			mist.x += mist.width * i;

			if (after != null) insert(members.indexOf(after) + 1, mist);
			else add(mist);
			group.push(mist);
		}
		mists[index] = group;
	}

	override function update(elapsed:Float)
	{
		mistTime += elapsed;

		for (sky in skyTiles)
		{
			if (sky.x < -sky.width * 2) sky.x += sky.width * 3;
			sky.x -= elapsed * 22;
		}

		for (i in 0...mists.length)
		{
			var group:Array<BGSprite> = mists[i];
			if (group == null) continue;

			for (mist in group)
			{
				if (mist.velocity.x > 0)
				{
					if (mist.x > mist.width * 1.5) mist.x -= mist.width * 3;
				}
				else if (mist.x < -mist.width * 1.5) mist.x += mist.width * 3;

				mist.y = MIST_BASE_Y[i] + Math.sin(mistTime * MIST_SWAY_SPEED[i]) * MIST_SWAY[i];
			}
		}

		super.update(elapsed);
	}

	override function beatHit()
	{
		super.beatHit(); // 车流 / 红绿灯

		if (paper == null || paperCoolingDown) return;
		if (!FlxG.random.bool(0.6)) return;

		paperCoolingDown = true;
		paper.y = 608 + FlxG.random.float(-150, 150);
		paper.visible = true;
		paper.animation.play('blow', true);
		new FlxTimer().start(2, function(_)
		{
			paper.visible = false;
			paperCoolingDown = false;
		});
	}
}
#end
