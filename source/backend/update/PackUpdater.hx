package backend.update;

import backend.ContentPacks;
import backend.update.PackFile.PackFileEntry;
import backend.update.PackFile.PackRecord;
import backend.update.PackTypes.PackDownloadMode;
import backend.update.PackTypes.RemotePack;

import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.net.URLLoader;
import openfl.net.URLLoaderDataFormat;
import openfl.net.URLRequest;

/**
 * 内容包在线安装：清单拉取、逐文件增量下载、整包 zip 下载、解压与落盘。
 *
 * 两种方式二选一：
 *  - 逐文件：只下本地哈希对不上的文件，更新时流量最小；首次安装请求数多。
 *  - 整包：一次请求拿完整 zip，适合首次安装；体积是整包大小。
 *
 * 所有写入先落 `.part` / staging，校验通过才改名进 content/，中途失败不会留下半个包。
 */
class PackUpdater
{
	public static final DOWNLOAD_DIR:String = 'update/downloads';
	public static final STAGING_DIR:String = 'update/staging';
	public static final BACKUP_DIR:String = 'update/backup';

	/** 镜像模板（`{url}` 占位），来自 update.json 顶层 mirrors。 */
	public static var mirrors:Array<String> = [];

	static var busy:Bool = false;
	static var cancelRequested:Bool = false;
	static var activeFile:HttpFile = null;

	/** 请求取消当前任务：已下部分保留在 `.part`，下次接着下。 */
	public static function cancel():Void
	{
		if (!busy) return;
		cancelRequested = true;
		if (activeFile != null) activeFile.cancel();
	}

	// ============================================================
	//  清单
	// ============================================================

	/**
	 * 拉 update.json 并解析出可下载的内容包。
	 * 地址按 raw.githubusercontent → jsDelivr 顺序回退，前者在部分地区不可达。
	 */
	public static function loadRemote(onOk:Array<RemotePack>->Void, onFail:String->Void):Void
	{
		fetchText(manifestUrls(), function(text) {
			var root:Dynamic = null;
			try root = haxe.Json.parse(text) catch (e:Dynamic) root = null;
			if (root == null)
			{
				onFail('清单解析失败');
				return;
			}

			var parsedMirrors:Array<String> = [];
			var mirrorNode:Dynamic = Reflect.field(root, 'mirrors');
			if (mirrorNode != null && Std.isOfType(mirrorNode, Array))
			{
				for (m in (cast mirrorNode:Array<Dynamic>))
					if (m != null && Std.isOfType(m, String)) parsedMirrors.push(cast m);
			}
			mirrors = parsedMirrors;

			var packs:Array<RemotePack> = [];
			var list:Dynamic = Reflect.field(root, 'packs');
			if (list != null && Std.isOfType(list, Array))
			{
				for (node in (cast list:Array<Dynamic>))
				{
					var pack:RemotePack = PackFile.parsePackNode(node);
					if (pack != null) packs.push(pack);
				}
			}
			onOk(packs);
		}, onFail);
	}

	// ============================================================
	//  安装入口
	// ============================================================

	/**
	 * 安装一个远端包。`onProgress(0..1, 状态文本)`，`onDone(null)` 表示成功。
	 * 同一时间只允许一个任务，重复调用会直接返回。
	 */
	public static function install(pack:RemotePack, mode:PackDownloadMode, onProgress:Float->String->Void, onDone:String->Void):Void
	{
		if (busy)
		{
			onDone('已有下载任务在进行');
			return;
		}
		if (pack == null)
		{
			onDone('包信息为空');
			return;
		}

		busy = true;
		cancelRequested = false;
		var finish:String->Void = function(error:String) {
			busy = false;
			activeFile = null;
			onDone(error);
		};

		switch (mode)
		{
			case ZIP_ARCHIVE:
				if (pack.zipUrl == null || pack.zipUrl.length < 1)
				{
					finish('这个包没有提供整包地址');
					return;
				}
				installZip(pack, onProgress, finish);
			case PER_FILE:
				if (pack.filesUrl == null || pack.filesUrl.length < 1)
				{
					finish('这个包没有提供逐文件清单');
					return;
				}
				installPerFile(pack, onProgress, finish);
		}
	}

	/** 从本地 zip 导入：先探结构，再解压到 staging，最后整体换进 content/。 */
	public static function installLocalZip(zipPath:String, onProgress:Float->String->Void, onDone:String->Void):Void
	{
		if (busy)
		{
			onDone('已有下载任务在进行');
			return;
		}
		busy = true;
		cancelRequested = false;
		var finish:String->Void = function(error:String) {
			busy = false;
			onDone(error);
		};

		var stamp:String = Std.string(Std.int(Sys.time()));
		var staging:String = '$STAGING_DIR/local-$stamp';

		try
		{
			if (!PackZip.looksLikePack(zipPath))
			{
				finish('这个压缩包里没有 content/ 或 pack.json，无法识别为内容包');
				return;
			}

			onProgress(0, '解压中…');
			PackZip.extract(zipPath, staging, function(name) onProgress(0, '解压中… $name'));

			var installed:Array<String> = commitStaging(staging, null);
			deleteTree(staging);
			if (installed.length < 1)
			{
				finish('压缩包里没有找到内容包目录');
				return;
			}

			ContentPacks.invalidate();
			finish(null);
		}
		catch (e:Dynamic)
		{
			deleteTree(staging);
			finish(Std.string(e));
		}
	}

	// ============================================================
	//  逐文件
	// ============================================================

	static function installPerFile(pack:RemotePack, onProgress:Float->String->Void, onDone:String->Void):Void
	{
		fetchText(withMirrors(pack.filesUrl), function(text) {
			var manifest:Dynamic = null;
			try manifest = haxe.Json.parse(text) catch (e:Dynamic) manifest = null;
			if (manifest == null)
			{
				onDone('逐文件清单解析失败');
				return;
			}

			var bases:Array<String> = parseBases(manifest);
			if (bases.length < 1)
			{
				onDone('逐文件清单缺少下载根地址');
				return;
			}

			var entries:Array<PackFileEntry> = PackFile.parse(text);
			if (entries.length < 1)
			{
				onDone('逐文件清单是空的');
				return;
			}

			var packDir:String = 'content/${pack.path}';
			var record:PackRecord = PackFile.readRecord(packDir);

			var pending:Array<PackFileEntry> = [];
			var totalBytes:Int = 0;
			var remotePaths:Map<String, Bool> = new Map();
			for (entry in entries)
			{
				remotePaths.set(entry.path, true);
				var localHash:String = record == null ? null : record.files.get(entry.path);
				if (localHash == entry.sha256) continue;
				pending.push(entry);
				totalBytes += entry.size;
			}

			var removals:Array<String> = [];
			if (record != null)
			{
				for (path in record.files.keys())
					if (!remotePaths.exists(path)) removals.push(path);
			}

			if (pending.length < 1 && removals.length < 1)
			{
				writeRecordSafe(packDir, pack.version, entries);
				ContentPacks.invalidate();
				onDone(null);
				return;
			}

			var loaded:Int = 0;
			var failed:Array<String> = [];
			var queue:Array<PackFileEntry> = pending.copy();
			var active:Int = 0;
			var maxActive:Int = 3;
			var finished:Bool = false;

			var pump:Void->Void = null;
			var afterFiles:Void->Void = null;
			var taskDone:Void->Void = function() {
				active--;
				pump();
			};

			pump = function() {
				if (finished) return;
				if (cancelRequested)
				{
					finished = true;
					onDone('已取消');
					return;
				}
				if (queue.length < 1 && active < 1)
				{
					finished = true;
					afterFiles();
					return;
				}

				while (active < maxActive && queue.length > 0)
				{
					var entry:PackFileEntry = queue.shift();
					active++;
					downloadOne(bases, entry, '$packDir/${entry.path}', function(error:String) {
						if (error != null)
						{
							failed.push('${entry.path}: $error');
						}
						else
						{
							loaded += entry.size;
							if (onProgress != null)
							{
								var ratio:Float = totalBytes > 0 ? loaded / totalBytes : 1;
								onProgress(ratio, '${pack.name}  ${pending.length - queue.length - active + 1} / ${pending.length}');
							}
						}
						taskDone();
					});
				}
			};

			afterFiles = function() {
				if (failed.length > 0)
				{
					onDone('有 ${failed.length} 个文件下载失败：${failed[0]}');
					return;
				}

				for (path in removals)
				{
					try
					{
						var full:String = '$packDir/$path';
						if (FileSystem.exists(full)) FileSystem.deleteFile(full);
					}
					catch (e:Dynamic) {}
				}

				writeRecordSafe(packDir, pack.version, entries);
				ContentPacks.invalidate();
				onDone(null);
			};

			pump();
		}, onDone);
	}

	/** 单个文件：按 bases 顺序换源，下到 `.part`，校验大小与 sha256，通过才改名覆盖。 */
	static function downloadOne(bases:Array<String>, entry:PackFileEntry, dst:String, onDone:String->Void):Void
	{
		var attempt:Int = 0;
		var baseIndex:Int = 0;
		var part:String = dst + '.part';
		var encoded:String = encodeUrlPath(entry.path);

		var run:Void->Void = null;
		var retry:String->Void = function(reason:String) {
			attempt++;
			if (attempt <= 3)
			{
				var timer:FlxTimer = new FlxTimer();
				timer.start(0.8 * attempt, function(_) run());
				return;
			}

			// 当前源放弃，换下一个 base（raw → jsDelivr）
			attempt = 0;
			baseIndex++;
			if (baseIndex >= bases.length)
			{
				onDone(reason);
				return;
			}
			run();
		};

		run = function() {
			ensureParent(dst);
			try if (FileSystem.exists(part)) FileSystem.deleteFile(part) catch (e:Dynamic) {};

			var url:String = bases[baseIndex] + encoded;
			var loader:URLLoader = new URLLoader();
			loader.dataFormat = URLLoaderDataFormat.BINARY;
			loader.addEventListener(Event.COMPLETE, function(_) {
				var bytes:haxe.io.Bytes = null;
				try bytes = cast loader.data catch (e:Dynamic) bytes = null;
				if (bytes == null)
				{
					retry('空响应');
					return;
				}
				if (entry.size > 0 && bytes.length != entry.size)
				{
					retry('大小不符');
					return;
				}
				if (entry.sha256 != null && entry.sha256.length > 0)
				{
					var hash:String = haxe.crypto.Sha256.make(bytes).toHex().toLowerCase();
					if (hash != entry.sha256.toLowerCase())
					{
						retry('哈希不符');
						return;
					}
				}

				try
				{
					File.saveBytes(part, bytes);
					if (FileSystem.exists(dst)) FileSystem.deleteFile(dst);
					FileSystem.rename(part, dst);
					onDone(null);
				}
				catch (e:Dynamic)
				{
					onDone('写入失败');
				}
			});
			loader.addEventListener(IOErrorEvent.IO_ERROR, function(_) retry('网络错误'));
			try loader.load(new URLRequest(url)) catch (e:Dynamic) retry('请求失败');
		};

		run();
	}

	/** 清单里的下载根地址：优先 `bases`，退回单个 `base`。 */
	static function parseBases(manifest:Dynamic):Array<String>
	{
		var bases:Array<String> = [];
		var node:Dynamic = Reflect.field(manifest, 'bases');
		if (node != null && Std.isOfType(node, Array))
		{
			for (item in (cast node:Array<Dynamic>))
			{
				if (item == null) continue;
				var value:String = Std.string(item);
				if (value.length < 1) continue;
				if (!value.endsWith('/')) value += '/';
				bases.push(value);
			}
		}

		if (bases.length < 1)
		{
			var single:String = fieldString(manifest, 'base');
			if (single != null && single.length > 0)
			{
				if (!single.endsWith('/')) single += '/';
				bases.push(single);
			}
		}
		return bases;
	}

	/** 路径逐段 URL 编码：包里有 `shooting star.png` 这种带空格的文件名。 */
	static function encodeUrlPath(path:String):String
	{
		var parts:Array<String> = path.split('/');
		for (i in 0...parts.length)
		{
			// urlEncode 在各后端的空格表示不一致，统一成路径语义的 %20
			parts[i] = StringTools.urlEncode(parts[i]).split('+').join('%20');
		}
		return parts.join('/');
	}

	// ============================================================
	//  整包 zip
	// ============================================================

	static function installZip(pack:RemotePack, onProgress:Float->String->Void, onDone:String->Void):Void
	{
		var safe:String = pack.path.split('/').join('-');
		var zipPath:String = '$DOWNLOAD_DIR/$safe.zip';
		var stamp:String = Std.string(Std.int(Sys.time()));
		var staging:String = '$STAGING_DIR/$safe-$stamp';

		var file:HttpFile = new HttpFile(pack.zipUrl, zipPath, pack.zipSize, mirrors,
			function(ratio:Float) onProgress(ratio * 0.6, '${pack.name}  下载中…'),
			function(error:String) {
				if (error != null)
				{
					onDone(error);
					return;
				}

				try
				{
					onProgress(0.6, '${pack.name}  解压中…');
					PackZip.extract(zipPath, staging, function(name) onProgress(0.6, '${pack.name}  解压中… $name'));
					commitStaging(staging, pack.path);
					deleteTree(staging);
					try FileSystem.deleteFile(zipPath) catch (e:Dynamic) {};

					writeRecordFromManifest(pack);
					ContentPacks.invalidate();
					onDone(null);
				}
				catch (e:Dynamic)
				{
					deleteTree(staging);
					onDone(Std.string(e));
				}
			}, function() {
				activeFile = null;
				onDone('已取消');
			});
		activeFile = file;
		file.start();
	}

	// ============================================================
	//  落盘
	// ============================================================

	/**
	 * 把 staging 里的包换进 content/。
	 * 官方包是 `content/<path>/…`；本地裸包是根下直接 pack.json，归到 Imported/ 下。
	 *
	 * @param expectPath 指定期望的包路径（远端包）；null 表示自动探测
	 * @return 实际安装的包路径列表
	 */
	static function commitStaging(staging:String, expectPath:String):Array<String>
	{
		var installed:Array<String> = [];

		if (expectPath != null)
		{
			var src:String = '$staging/content/$expectPath';
			if (!FileSystem.exists(src)) throw '压缩包里没有 content/$expectPath';
			swapPack(expectPath, src);
			installed.push(expectPath);
			return installed;
		}

		// 自动探测：优先 content/<group>/<name>/pack.json
		var contentRoot:String = '$staging/content';
		if (FileSystem.exists(contentRoot) && FileSystem.isDirectory(contentRoot))
		{
			for (group in FileSystem.readDirectory(contentRoot))
			{
				var groupDir:String = '$contentRoot/$group';
				if (!FileSystem.isDirectory(groupDir)) continue;
				for (name in FileSystem.readDirectory(groupDir))
				{
					var packDir:String = '$groupDir/$name';
					if (!FileSystem.isDirectory(packDir)) continue;
					if (!FileSystem.exists('$packDir/pack.json')) continue;
					var target:String = '$group/$name';
					swapPack(target, packDir);
					installed.push(target);
				}
			}
			if (installed.length > 0) return installed;
		}

		// 裸包：staging 根下直接是 pack.json
		if (FileSystem.exists('$staging/pack.json'))
		{
			var target:String = 'Imported/' + haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(staging));
			swapPack(target, staging);
			installed.push(target);
		}

		return installed;
	}

	/** 旧目录先整体改名备份，再把新目录换进去；失败时把备份改回来。 */
	static function swapPack(relPath:String, newDir:String):Void
	{
		var target:String = 'content/$relPath';
		var backup:String = null;

		if (FileSystem.exists(target))
		{
			var safe:String = relPath.split('/').join('-');
			// 只留最近一次备份，否则每次更新都会在 update/backup 里多留一整包
			if (FileSystem.exists(BACKUP_DIR))
			{
				for (name in FileSystem.readDirectory(BACKUP_DIR))
					if (name.startsWith(safe + '-')) deleteTree('$BACKUP_DIR/$name');
			}

			backup = '$BACKUP_DIR/$safe-${Std.int(Sys.time())}';
			ensureParent(backup);
			deleteTree(backup);
			FileSystem.rename(target, backup);
		}

		try
		{
			ensureParent(target);
			FileSystem.rename(newDir, target);
		}
		catch (e:Dynamic)
		{
			if (backup != null && !FileSystem.exists(target))
			{
				try FileSystem.rename(backup, target) catch (e2:Dynamic) {};
			}
			throw '替换内容包失败：$e';
		}
	}

	static function writeRecordSafe(packDir:String, version:String, entries:Array<PackFileEntry>):Void
	{
		try
		{
			if (!FileSystem.exists(packDir)) FileSystem.createDirectory(packDir);
			PackFile.writeRecord(packDir, version, entries);
		}
		catch (e:Dynamic)
		{
			trace('[PackUpdater] 写安装记录失败: $e');
		}
	}

	/** 整包装完后补一份记录：下次逐文件更新才能只拉变更。失败不影响安装结果。 */
	static function writeRecordFromManifest(pack:RemotePack):Void
	{
		if (pack.filesUrl == null || pack.filesUrl.length < 1) return;

		fetchText(withMirrors(pack.filesUrl), function(text) {
			var entries:Array<PackFileEntry> = PackFile.parse(text);
			if (entries.length > 0) writeRecordSafe('content/${pack.path}', pack.version, entries);
		}, function(_) {});
	}

	// ============================================================
	//  网络 / 文件工具
	// ============================================================

	static function manifestUrls():Array<String>
	{
		var urls:Array<String> = [];
		urls.push(backend.UpdateChecker.MANIFEST_URL);
		urls.push('https://cdn.jsdelivr.net/gh/TieGao/FNF-FrozenEngine@main/update.json');
		return urls;
	}

	static function withMirrors(url:String):Array<String>
	{
		var urls:Array<String> = [url];
		for (template in mirrors)
		{
			if (template == null || template.length < 1) continue;
			var built:String = template.indexOf('{url}') >= 0 ? template.split('{url}').join(url) : template + url;
			if (urls.indexOf(built) < 0) urls.push(built);
		}
		return urls;
	}

	/** 依次尝试多个地址，第一个成功的回调；全失败给最后一个错误。 */
	static function fetchText(urls:Array<String>, onOk:String->Void, onFail:String->Void):Void
	{
		var index:Int = 0;
		var attempt:Int = 0;

		var run:Void->Void = null;
		var next:String->Void = function(reason:String) {
			attempt++;
			if (attempt <= 2)
			{
				var timer:FlxTimer = new FlxTimer();
				timer.start(1.0 * attempt, function(_) run());
				return;
			}
			attempt = 0;
			index++;
			if (index >= urls.length)
			{
				onFail(reason);
				return;
			}
			run();
		};

		run = function() {
			var loader:URLLoader = new URLLoader();
			loader.dataFormat = URLLoaderDataFormat.TEXT;
			loader.addEventListener(Event.COMPLETE, function(_) {
				var text:String = loader.data == null ? '' : Std.string(loader.data);
				if (text.length < 2)
				{
					next('空响应');
					return;
				}
				onOk(text);
			});
			loader.addEventListener(IOErrorEvent.IO_ERROR, function(_) next('网络错误'));
			try loader.load(new URLRequest(urls[index])) catch (e:Dynamic) next('请求失败');
		};

		run();
	}

	static function ensureParent(path:String):Void
	{
		var dir:String = haxe.io.Path.directory(path);
		if (dir != null && dir.length > 0 && !FileSystem.exists(dir)) FileSystem.createDirectory(dir);
	}

	public static function deleteTree(path:String):Void
	{
		if (!FileSystem.exists(path)) return;
		if (!FileSystem.isDirectory(path))
		{
			try FileSystem.deleteFile(path) catch (e:Dynamic) {};
			return;
		}
		for (name in FileSystem.readDirectory(path))
			deleteTree('$path/$name');
		try FileSystem.deleteDirectory(path) catch (e:Dynamic) {};
	}

	static function fieldString(node:Dynamic, field:String):String
	{
		var value:Dynamic = Reflect.field(node, field);
		if (value == null) return null;
		return Std.string(value);
	}
}
