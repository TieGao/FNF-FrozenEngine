package backend;

import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.events.SecurityErrorEvent;
import openfl.net.URLLoader;
import openfl.net.URLLoaderDataFormat;
import openfl.net.URLRequest;

using StringTools;

/** 一条更新公告（引擎或某个内容包）—— 公告面板只认这几个字段。 */
typedef UpdateAnnouncement = {
	/** 去重 / 「跳过」记档用的键：同一版本不变，换版本就变。 */
	var key:String;
	/** 线上版本号。 */
	var version:String;
	/** 标题行（已按当前语言解析）。 */
	var title:String;
	/** 副标题：版本变化。 */
	var subtitle:String;
	/** 正文，可能为空串。 */
	var body:String;
	/** 「前往下载」打开的地址。 */
	var url:String;
}

/** 一次检查的结果：引擎更新 + 若干内容包更新，任一可为空。 */
typedef UpdateCheckResult = {
	var engine:UpdateAnnouncement;
	var packs:Array<UpdateAnnouncement>;
}

/**
 * 更新检查：引擎版本号 + `update.json` 里的公告正文 + 内容包版本表。
 *
 * 两个文件各管一段，互不依赖：
 *  - `gitVersion.txt`（beta 通道是 `gitBeta.txt`）—— 线上引擎版本号，**唯一**的"有没有新版本"判据；
 *  - `update.json` —— 公告正文与内容包最新版本表，纯增量信息，缺了只是没有正文、没有包检查。
 * 所以清单过期 / 404 / 解析失败时，引擎照样按旧行为提示，不会连"有新版本"都吞掉。
 *
 * `notes` 支持两种写法：直接一个字符串（不分语言），或 `{ "zh-CN": "...", "en": "..." }`。
 */
class UpdateChecker
{
	public static inline var RELEASES_URL:String = 'https://github.com/TieGao/FNF-FrozenEngine/releases';

	static inline var VERSION_URL:String = 'https://raw.githubusercontent.com/TieGao/FNF-FrozenEngine/main/gitVersion.txt';
	static inline var VERSION_URL_BETA:String = 'https://raw.githubusercontent.com/TieGao/FNF-FrozenEngine/main/gitBeta.txt';
	static inline var MANIFEST_URL:String = 'https://raw.githubusercontent.com/TieGao/FNF-FrozenEngine/main/update.json';
	static inline var MANIFEST_URL_BETA:String = 'https://raw.githubusercontent.com/TieGao/FNF-FrozenEngine/main/update-beta.json';

	/** 网络卡住时不能把回调永远吊着：到点按"已拿到的部分"收尾。 */
	static inline var TIMEOUT:Float = 10;

	/** 正在跑的 loader 必须留引用，否则加载途中可能被 GC 掉。 */
	static var loaders:Array<URLLoader> = [];
	static var timer:FlxTimer = null;

	static var pending:Int = 0;
	static var finished:Bool = false;
	static var onlineVersion:String = null;
	static var manifest:Dynamic = null;
	static var callback:UpdateCheckResult->Void = null;

	/**
	 * 发起一次检查。`onResult` 一定会被调一次（成功、失败、超时都算），
	 * 内容为空时 result 里两项都是空的，调用方自行判断要不要弹提示。
	 */
	public static function check(?onResult:UpdateCheckResult->Void):Void
	{
		if (!ClientPrefs.data.checkForUpdates) return;
		if (pending > 0) return; // 已有请求在跑，别叠

		callback = onResult;
		pending = 2;
		finished = false;
		onlineVersion = null;
		manifest = null;

		var beta:Bool = ClientPrefs.data.betaUpdates;

		loadText(beta ? VERSION_URL_BETA : VERSION_URL, function(text) {
			onlineVersion = firstVersionLine(text);
			step();
		}, step);

		loadText(beta ? MANIFEST_URL_BETA : MANIFEST_URL, function(text) {
			manifest = parseManifest(text);
			step();
		}, function() {
			if (!beta)
			{
				step();
				return;
			}
			// beta 清单是可选的：没有就退回稳定清单，别因为通道不同把内容包公告一起丢掉
			loadText(MANIFEST_URL, function(text) {
				manifest = parseManifest(text);
				step();
			}, step);
		});

		timer = new FlxTimer();
		timer.start(TIMEOUT, function(_) finish());
	}

	/** 记下"这个版本已经点过跳过"，之后同类公告不再弹。 */
	public static function markSkipped(key:String):Void
	{
		if (key == null || key.length < 1) return;

		var list:Array<String> = ClientPrefs.data.skippedUpdateAnnouncements;
		if (list == null)
		{
			list = [];
			ClientPrefs.data.skippedUpdateAnnouncements = list;
		}
		if (list.indexOf(key) >= 0) return;

		list.push(key);
		while (list.length > 40) list.shift(); // 只留最近若干条，存档别无限长
		ClientPrefs.saveSettings();
	}

	// ============================================================
	//  结果拼装
	// ============================================================

	static function step():Void
	{
		if (finished) return;
		pending--;
		if (pending <= 0) finish();
	}

	static function finish():Void
	{
		if (finished) return;
		finished = true;
		pending = 0;
		if (timer != null)
		{
			timer.cancel();
			timer = null;
		}

		var result:UpdateCheckResult = {engine: null, packs: []};
		build(result);

		var cb = callback;
		callback = null;
		if (cb != null) cb(result);
	}

	static function build(result:UpdateCheckResult):Void
	{
		var local:String = states.MainMenuState.frozenEngineVersion.trim();

		if (onlineVersion != null && isNewerVersion(onlineVersion, local))
		{
			var engineNode:Dynamic = manifest != null ? Reflect.field(manifest, 'engine') : null;
			var key:String = 'engine:$onlineVersion';
			if (!isSkipped(key))
			{
				var url:String = engineNode == null ? null : ContentPacks.manifestString(engineNode, 'url');
				if (url == null) url = RELEASES_URL;
				result.engine = {
					key: key,
					version: onlineVersion,
					title: Language.getPhrase('announcement.engine_title', 'Engine Update'),
					subtitle: 'Frozen Engine v$local → v$onlineVersion',
					body: engineNode == null ? '' : resolveNotes(Reflect.field(engineNode, 'notes')),
					url: url
				};
			}
		}

		if (manifest == null) return;
		var node:Dynamic = Reflect.field(manifest, 'packs');
		if (node == null || !Std.isOfType(node, Array)) return;

		var packsJson:Array<Dynamic> = cast node;
		for (pack in packsJson)
		{
			if (pack == null) continue;

			var path:String = ContentPacks.manifestString(pack, 'path');
			if (path == null) continue;

			// 没装 / 没声明版本 → 没得比；被玩家关掉的包也别再烦他
			var info = ContentPacks.getInfo(path);
			if (info == null || info.version == null) continue;
			if (ContentPacks.isDisabled(path)) continue;

			var remote:String = ContentPacks.manifestString(pack, 'version');
			if (remote == null) continue;
			if (compareReleaseVersions(remote, info.version) <= 0) continue;

			var key:String = 'pack:$path:$remote';
			if (isSkipped(key)) continue;

			var display:String = ContentPacks.manifestString(pack, 'name');
			if (display == null) display = info.displayName != null ? info.displayName : info.name;

			var url:String = ContentPacks.manifestString(pack, 'url');
			if (url == null) url = RELEASES_URL;

			result.packs.push({
				key: key,
				version: remote,
				title: display,
				subtitle: Language.getPhrase('announcement.pack_subtitle', 'Content pack v{1} → v{2}', [info.version, remote]),
				body: resolveNotes(Reflect.field(pack, 'notes')),
				url: url
			});
		}
	}

	/**
	 * 按当前语言取正文。`notes` 可以是一整个字符串，也可以是 `{ "zh-CN": "...", "en": "..." }`。
	 * 匹配顺序：完整语言码 → 主语言码（`en-US` → `en`）→ 中文兜底 → 英文 → 第一个字符串字段。
	 */
	static function resolveNotes(notes:Dynamic):String
	{
		if (notes == null) return '';
		if (Std.isOfType(notes, String)) return (cast notes:String);

		var lang:String = ClientPrefs.data.language;
		if (lang == null || lang.length < 1) lang = 'en-US';

		var short:String = lang.split('-')[0];
		var candidates:Array<String> = [lang, short];
		if (short == 'zh') candidates.push('zh-CN');
		candidates.push('en');

		for (c in candidates)
		{
			var value:Dynamic = Reflect.field(notes, c);
			if (value != null && Std.isOfType(value, String))
			{
				var str:String = (cast value:String);
				if (str.trim().length > 0) return str;
			}
		}

		for (field in Reflect.fields(notes))
		{
			var value:Dynamic = Reflect.field(notes, field);
			if (value != null && Std.isOfType(value, String)) return (cast value:String);
		}
		return '';
	}

	static function isSkipped(key:String):Bool
	{
		var list:Array<String> = ClientPrefs.data.skippedUpdateAnnouncements;
		return list != null && list.indexOf(key) >= 0;
	}

	/** 只有线上返回合法版本号且严格新于本地时才提示。 */
	static function isNewerVersion(online:String, local:String):Bool
	{
		if (online == null || local == null) return false;
		if (!~/^[vV]?\d+\.\d+(\.\d+)*[0-9A-Za-z._+-]*$/.match(online)) return false;
		return compareReleaseVersions(online, local) > 0;
	}

	/**
	 * 更新检查专用的版本比较：数字段之外把 `-RCn` 也算进去。
	 *
	 * 同一 base（0.6.14）内的排序：正式版 > RCn（n 大者新）> beta > alpha > 其它后缀。
	 * 阶段之间先比 stage 权重，再比序号，所以 `RC10` 比 `RC9` 新，而不是字符串比较。
	 *
	 * ⚠️ 刻意**不改** `ContentPacks.compareVersions` —— 那套是给 `pack.json` 的
	 * `minEngineVersion` 用的，口径必须保持"只看数字段"，否则包里写 `0.6.14` 会把
	 * 引擎 `0.6.14-RC3` 判成不满足。两条口径分开走。
	 */
	public static function compareReleaseVersions(a:String, b:String):Int
	{
		if (a == null || b == null) return 0;

		var pa = parseReleaseVersion(a);
		var pb = parseReleaseVersion(b);

		var len:Int = Std.int(Math.max(pa.base.length, pb.base.length));
		for (i in 0...len)
		{
			var na:Int = i < pa.base.length ? pa.base[i] : 0;
			var nb:Int = i < pb.base.length ? pb.base[i] : 0;
			if (na != nb) return na < nb ? -1 : 1;
		}

		if (pa.stage != pb.stage) return pa.stage < pb.stage ? -1 : 1;
		if (pa.index != pb.index) return pa.index < pb.index ? -1 : 1;
		return 0;
	}

	/**
	 * `0.6.14-RC3` → `{base: [0,6,14], stage: 80, index: 3}`；
	 * `0.6.14` → `{base: [0,6,14], stage: 100, index: 0}`（无后缀 = 正式版，最高）。
	 * 认不出的后缀一律压到 stage 10，行为跟以前的"只看数字段"最接近。
	 */
	static function parseReleaseVersion(version:String):{base:Array<Int>, stage:Int, index:Int}
	{
		var str:String = version.trim();
		if (str.startsWith('v') || str.startsWith('V')) str = str.substr(1);

		// 数字段：吃到第一个非数字非点的字符为止
		var digits:StringBuf = new StringBuf();
		var i:Int = 0;
		while (i < str.length)
		{
			var ch:String = str.charAt(i);
			if ((ch >= '0' && ch <= '9') || ch == '.') digits.add(ch);
			else break;
			i++;
		}

		var base:Array<Int> = [];
		for (part in digits.toString().split('.'))
		{
			var num:Null<Int> = Std.parseInt(part);
			base.push(num == null ? 0 : num);
		}
		if (base.length < 1) base.push(0);

		var suffix:String = str.substr(i).trim();
		while (suffix.length > 0 && '-._ '.indexOf(suffix.charAt(0)) >= 0)
			suffix = suffix.substr(1).trim();

		if (suffix.length < 1) return {base: base, stage: 100, index: 0}; // 正式版

		// 拆成「字母前缀 + 数字序号」：RC3 / beta2 / P
		var kind:String = '';
		var j:Int = 0;
		while (j < suffix.length)
		{
			var ch:String = suffix.charAt(j);
			if (ch >= '0' && ch <= '9') break;
			kind += ch;
			j++;
		}

		var num:Null<Int> = Std.parseInt(suffix.substr(j).trim());
		var index:Int = num == null ? 0 : num;

		var stage:Int = 10; // 认不出的后缀（0.6.12P 这类）
		switch (kind.toUpperCase())
		{
			case 'RC', 'R':
				stage = 80;
			case 'BETA', 'B':
				stage = 60;
			case 'ALPHA', 'A':
				stage = 40;
			case 'PRE', 'PREVIEW':
				stage = 20;
		}

		return {base: base, stage: stage, index: index};
	}

	// ============================================================
	//  网络 / 解析
	// ============================================================

	static function loadText(url:String, onOk:String->Void, onFail:Void->Void):Void
	{
		var loader:URLLoader = new URLLoader();
		loader.dataFormat = URLLoaderDataFormat.TEXT;
		loaders.push(loader);

		loader.addEventListener(Event.COMPLETE, function(_) {
			loaders.remove(loader);
			var data:String = loader.data == null ? '' : Std.string(loader.data);
			onOk(data);
		});
		loader.addEventListener(IOErrorEvent.IO_ERROR, function(_) {
			loaders.remove(loader);
			onFail();
		});
		loader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, function(_) {
			loaders.remove(loader);
			onFail();
		});

		try
		{
			loader.load(new URLRequest(url));
		}
		catch (e:Dynamic)
		{
			loaders.remove(loader);
			onFail();
		}
	}

	/** `gitVersion.txt` 只取第一行；带 BOM 的版本 `trim()` 不掉 BOM 字符。 */
	static function firstVersionLine(text:String):String
	{
		if (text == null) return null;
		var value:String = text.split('\n')[0];
		if (value == null) return null;
		value = value.trim();
		if (value.length > 0 && value.charCodeAt(0) == 0xFEFF) value = value.substr(1).trim();
		return value.length > 0 ? value : null;
	}

	static function parseManifest(text:String):Dynamic
	{
		if (text == null || text.trim().length < 2) return null;
		try
		{
			return haxe.Json.parse(text);
		}
		catch (e:Dynamic)
		{
			trace('update.json parse failed: $e');
			return null;
		}
	}
}
