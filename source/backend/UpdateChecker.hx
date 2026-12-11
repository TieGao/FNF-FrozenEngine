package backend;

import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.events.SecurityErrorEvent;
import openfl.net.URLLoader;
import openfl.net.URLLoaderDataFormat;
import openfl.net.URLRequest;

import backend.update.PackFile;
import backend.update.PackTypes.RemotePack;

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
	/** 内容包在 content/ 下的相对路径；引擎更新为 null。 */
	var packPath:String;
	/** 可在线安装的内容包信息；清单里没给下载地址时为 null（只能跳浏览器）。 */
	var pack:RemotePack;
}

/** 一次检查的结果：引擎更新 + 若干内容包更新，任一可为空。 */
typedef UpdateCheckResult = {
	var engine:UpdateAnnouncement;
	var packs:Array<UpdateAnnouncement>;
}

/** 版本号拆解结果；`kind` 决定通道过滤，`stage` / `index` 决定同 base 内的排序。 */
private typedef ParsedVersion = {
	var base:Array<Int>;
	var stage:Int;
	var index:Int;
	/** `release` / `hotfix` / `coldfix` / `pre` / `other` */
	var kind:String;
}

/**
 * 更新检查：引擎版本号 + `update.json` 里的公告正文 + 内容包版本表。
 *
 * 两个文件各管一段，互不依赖：
 *  - `gitVersion.txt`（预览通道是 `gitBeta.txt`）—— 线上引擎版本号，**主**判据；
 *  - `update.json` —— 公告正文、内容包最新版本表，外加 `engine.versionCode` 这个**可选**的比较值。
 *
 * `engine.versionCode` 是给 `gitVersion.txt` 打补丁用的：展示版可以写 `0.6.16h`，比较版写
 * `0.6.16.1`，两者互补。**只允许往上修**（取较大值），所以清单写歪了最多是少提示一次，
 * 绝不会把 gitVersion.txt 已经判定的更新压回去。清单 404 / 解析失败时退回单看 gitVersion.txt。
 *
 * 版本后缀只认三种（其余一律当未知后缀，排序压到最低）：
 *  - `hotfix-x` / `h-x`     热修，排在正式版之后
 *  - `coldfix-x` / `c-x`    冷修，权重高于热修
 *  - `pre-release-x` / `pre-x` / `rc-x`  预览版，排在正式版之前
 * 同 base 内的排序：coldfix > hotfix > 正式版 > pre-release > 未知后缀。
 *
 * 通道（`ClientPrefs.updateChannel`）只筛**引擎**更新：
 *  - `major`   跨 0.x.0，收一切正式版 / 热修
 *  - `minor`   同一 0.x 内，不跨大版本
 *  - `patch`   只收当前 0.x.x 下的 hotfix / coldfix
 *  - `preview` 大版本 + pre-release（同时读 beta 通道的版本文件）
 * 内容包与 Base Pack 的版本各自独立比较，不受通道限制。
 *
 * `notes` 支持两种写法：直接一个字符串（不分语言），或 `{ "zh-CN": "...", "en": "..." }`。
 */
class UpdateChecker
{
	public static inline var RELEASES_URL:String = 'https://github.com/TieGao/FNF-FrozenEngine/releases';

	static inline var VERSION_URL:String = 'https://raw.githubusercontent.com/TieGao/FNF-FrozenEngine/main/gitVersion.txt';
	static inline var VERSION_URL_BETA:String = 'https://raw.githubusercontent.com/TieGao/FNF-FrozenEngine/main/gitBeta.txt';
	public static inline var MANIFEST_URL:String = 'https://raw.githubusercontent.com/TieGao/FNF-FrozenEngine/main/update.json';
	public static inline var MANIFEST_URL_BETA:String = 'https://raw.githubusercontent.com/TieGao/FNF-FrozenEngine/main/update-beta.json';

	/** 通道名，与 `ClientPrefs.updateChannel` 的取值一一对应。 */
	public static inline var CHANNEL_MAJOR:String = 'major';
	public static inline var CHANNEL_MINOR:String = 'minor';
	public static inline var CHANNEL_PATCH:String = 'patch';
	public static inline var CHANNEL_PREVIEW:String = 'preview';

	/** 后缀权重：coldfix 高于 hotfix，两者都排在正式版之后。 */
	static inline var STAGE_COLDFIX:Int = 140;
	static inline var STAGE_HOTFIX:Int = 120;
	static inline var STAGE_RELEASE:Int = 100;
	static inline var STAGE_PRE:Int = 80;
	static inline var STAGE_OTHER:Int = 10;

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
	 *
	 * @param force 手动「立即检查」用：忽略 `checkForUpdates` 开关（玩家都主动点了）。
	 */
	public static function check(?onResult:UpdateCheckResult->Void, ?force:Bool = false):Void
	{
		if (!force && !ClientPrefs.data.checkForUpdates) return;
		if (pending > 0) return; // 已有请求在跑，别叠

		callback = onResult;
		pending = 2;
		finished = false;
		onlineVersion = null;
		manifest = null;

		var preview:Bool = ClientPrefs.data.updateChannel == CHANNEL_PREVIEW;

		loadText(preview ? VERSION_URL_BETA : VERSION_URL, function(text) {
			onlineVersion = firstVersionLine(text);
			step();
		}, step);

		loadText(preview ? MANIFEST_URL_BETA : MANIFEST_URL, function(text) {
			manifest = parseManifest(text);
			step();
		}, function() {
			if (!preview)
			{
				step();
				return;
			}
			// 预览清单是可选的：没有就退回稳定清单，别因为通道不同把内容包公告一起丢掉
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
		var engineNode:Dynamic = manifest != null ? Reflect.field(manifest, 'engine') : null;

		// 比较用版本：默认就是 gitVersion.txt；`engine.versionCode` 双向互补 ——
		// gitVersion 拉不到时拿它兜底，能拉到且比它新时以 gitVersion 为准。
		// 所以展示版写 `0.6.16h`、比较版写 `0.6.16.1` 能对齐，而清单写错也吞不掉更新。
		var compareVersion:String = onlineVersion;
		var displayVersion:String = onlineVersion;
		if (engineNode != null)
		{
			var code:String = ContentPacks.manifestString(engineNode, 'versionCode');
			if (code != null)
			{
				if (compareVersion == null)
				{
					compareVersion = code;
					displayVersion = code;
				}
				else if (compareReleaseVersions(code, compareVersion) > 0)
					compareVersion = code;
			}
		}

		if (compareVersion != null && isNewerVersion(compareVersion, local)
			&& channelAccepts(local, compareVersion, ClientPrefs.data.updateChannel))
		{
			var key:String = 'engine:$displayVersion';
			if (!isSkipped(key))
			{
				var url:String = engineNode == null ? null : ContentPacks.manifestString(engineNode, 'url');
				if (url == null) url = RELEASES_URL;
				result.engine = {
					key: key,
					version: displayVersion,
					title: Language.getPhrase('announcement.engine_title', 'Engine Update'),
					subtitle: 'Frozen Engine v$local → v$displayVersion',
					body: engineNode == null ? '' : resolveNotes(Reflect.field(engineNode, 'notes')),
					url: url,
					packPath: null,
					pack: null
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

			// 没装 / 没声明版本 → 没得比；被玩家关掉的包也别再烦他（base_game 不可关）
			var info = ContentPacks.getInfo(path);
			if (info == null || info.version == null) continue;
			if (ContentPacks.isDisabled(path)) continue;

			var remote:String = ContentPacks.manifestString(pack, 'version');
			var needEngine:String = info.minEngineVersion;
			var engineOk:Bool = needEngine == null || ContentPacks.compareVersions(needEngine, local) <= 0;

			var hasUpdate:Bool = remote != null && compareReleaseVersions(remote, info.version) > 0;
			// 既没新版本、引擎又满足 → 这条包没什么可说的
			if (!hasUpdate && engineOk) continue;

			var display:String = ContentPacks.manifestString(pack, 'name');
			if (display == null) display = info.displayName != null ? info.displayName : info.name;

			var url:String = ContentPacks.manifestString(pack, 'url');
			if (url == null) url = RELEASES_URL;

			var body:String = resolveNotes(Reflect.field(pack, 'notes'));
			if (!engineOk)
			{
				var warn:String = Language.getPhrase('announcement.need_engine',
					'This pack requires engine v{1} (current v{2}). Update the engine first.', [needEngine, local]);
				body = body.length > 0 ? body + '\n\n' + warn : warn;
			}

			var key:String;
			var subtitle:String;
			if (hasUpdate)
			{
				// 同版本但引擎要求变了，要能重新提示一次，所以把 needEngine 也编进 key
				key = 'pack:$path:$remote' + (engineOk ? '' : ':need:$needEngine');
				subtitle = Language.getPhrase('announcement.pack_subtitle', 'Content pack v{1} → v{2}', [info.version, remote]);
			}
			else
			{
				key = 'pack:$path:need:$needEngine';
				subtitle = Language.getPhrase('announcement.need_engine_short',
					'Requires engine v{1} (current v{2})', [needEngine, local]);
			}

			if (isSkipped(key)) continue;

			result.packs.push({
				key: key,
				version: hasUpdate ? remote : info.version,
				title: display,
				subtitle: subtitle,
				body: body,
				url: url,
				packPath: path,
				pack: PackFile.parsePackNode(pack)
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

	/** 只有线上返回可解析的版本号且严格新于本地时才提示。 */
	static function isNewerVersion(online:String, local:String):Bool
	{
		if (online == null || local == null) return false;

		// 不再用白名单正则卡格式：`parseReleaseVersion` 本身只吃前导数字段、其余都当后缀，
		// 所以 `0.6.16 hotfix`、`v0.6.16`、`0.6.16-h-2` 都能落地。只要求 base 至少两段
		// （0.6 / 1.2），把 `hotfix`、`2026` 这类脏值挡在外面 —— 宁可少提示，不要乱提示。
		if (parseReleaseVersion(online).base.length < 2)
		{
			trace('UpdateChecker: 线上版本号无法解析，已忽略: "$online"');
			return false;
		}
		return compareReleaseVersions(online, local) > 0;
	}

	/**
	 * 通道是否接受这条线上版本。只作用于引擎更新；调用前需已确认 online 新于 local。
	 *
	 * 递进包含：patch ⊂ minor ⊂ major；hotfix / coldfix 任何通道都收，
	 * pre-release 只有 preview 通道收（其余通道当作更旧的版本处理）。
	 */
	public static function channelAccepts(local:String, online:String, channel:String):Bool
	{
		if (channel == null || channel == CHANNEL_PREVIEW) return true;

		var up:ParsedVersion = parseReleaseVersion(online);
		if (up.kind == 'pre') return false;

		var lo:ParsedVersion = parseReleaseVersion(local);
		if (channel == CHANNEL_PATCH) return sameBasePrefix(lo.base, up.base, 3);
		if (channel == CHANNEL_MINOR) return sameBasePrefix(lo.base, up.base, 2);
		return true; // major：跨 0.x.0
	}

	/** 前 count 段数字是否完全一致；短的一边缺位按 0 补。 */
	static function sameBasePrefix(a:Array<Int>, b:Array<Int>, count:Int):Bool
	{
		for (i in 0...count)
		{
			var na:Int = i < a.length ? a[i] : 0;
			var nb:Int = i < b.length ? b[i] : 0;
			if (na != nb) return false;
		}
		return true;
	}

	/**
	 * 更新检查专用的版本比较：数字段之外把 `-hotfix-1` / `-coldfix-1` / `-pre-release-1` 也算进去。
	 *
	 * 同一 base（0.6.15）内的排序：coldfix > hotfix > 正式版 > pre-release > 其它后缀。
	 * 阶段之间先比 stage 权重，再比序号，所以 `hotfix-10` 比 `hotfix-9` 新，而不是字符串比较。
	 * hotfix 压过正式版是刻意的：热修是正式版之后才发的补丁，已经装了 `0.6.16` 的用户必须能被
	 * `0.6.16-hotfix-1` 提示到，否则热修只能靠抬数字段（`0.6.16.1`）才发得出去。
	 *
	 * ⚠️ 刻意**不改** `ContentPacks.compareVersions` —— 那套是给 `pack.json` 的
	 * `minEngineVersion` 用的，口径必须保持"只看数字段"，否则包里写 `0.6.14` 会把
	 * 引擎 `0.6.14-rc-3` 判成不满足。两条口径分开走。
	 */
	public static function compareReleaseVersions(a:String, b:String):Int
	{
		if (a == null || b == null) return 0;

		var pa:ParsedVersion = parseReleaseVersion(a);
		var pb:ParsedVersion = parseReleaseVersion(b);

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
	 * `0.6.15` → `{base: [0,6,15], stage: 100, index: 0, kind: 'release'}`；
	 * `0.6.15-hotfix-2` / `0.6.15-h-2` / `0.6.15h2` → hotfix；
	 * `0.6.15-coldfix-1` / `c-1` → coldfix（权重高于 hotfix）；
	 * `0.6.15-pre-release-1` / `pre-1` / `rc-1` → pre-release（排在正式版之前）。
	 * 认不出的后缀（`beta`、`alpha`、`P` 之类）压到最低权重。
	 */
	static function parseReleaseVersion(version:String):ParsedVersion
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

		if (suffix.length < 1) return {base: base, stage: STAGE_RELEASE, index: 0, kind: 'release'};

		// 拆成「字母前缀 + 数字序号」：hotfix-2 / h_2 / coldfix.1 / pre-release-3
		// 前缀只收字母，序号前的分隔符（- _ . 空格）与中间单词（release）一律跳过，
		// 所以 `pre-release-3` 拿到 kind = 'pre'、index = 3。
		var kind:String = '';
		var j:Int = 0;
		while (j < suffix.length)
		{
			var ch:String = suffix.charAt(j);
			var isLetter:Bool = (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z');
			if (!isLetter) break;
			kind += ch;
			j++;
		}
		while (j < suffix.length)
		{
			var ch:String = suffix.charAt(j);
			if (ch >= '0' && ch <= '9') break;
			j++;
		}

		var num:Null<Int> = Std.parseInt(suffix.substr(j).trim());
		var index:Int = num == null ? 0 : num;

		var stage:Int = STAGE_OTHER;
		var name:String = 'other';
		switch (kind.toUpperCase())
		{
			case 'C', 'CF', 'COLDFIX':
				stage = STAGE_COLDFIX;
				name = 'coldfix';
			case 'H', 'HF', 'HOTFIX':
				stage = STAGE_HOTFIX;
				name = 'hotfix';
			case 'PRE', 'PRERELEASE', 'RC', 'R':
				stage = STAGE_PRE;
				name = 'pre';
		}

		return {base: base, stage: stage, index: index, kind: name};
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
