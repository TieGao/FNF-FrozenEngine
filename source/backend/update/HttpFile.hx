package backend.update;

import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.events.SecurityErrorEvent;
import openfl.net.URLLoader;
import openfl.net.URLLoaderDataFormat;
import openfl.net.URLRequest;
import openfl.net.URLRequestHeader;

/**
 * 分块 HTTP 下载：Range 逐段拉取、断点续传、失败重试、镜像回退。
 *
 * 为什么不用一次 URLLoader 拉完：lime 的原生后端把整个响应体收进内存
 * （NativeHTTPRequest 的 WRITEFUNCTION 就是 buffer.addBytes），
 * 内容包动辄上百 MB，一次拉会直接把内存顶穿，也没法显示真实进度。
 *
 * 续传状态放在 `<目标>.part` 里：进程退出、断网、点取消都不丢已下部分。
 */
class HttpFile
{
	public static inline var CHUNK:Int = 4 * 1024 * 1024;
	static inline var RETRIES:Int = 3;
	static inline var CHUNK_TIMEOUT:Float = 90;

	public var totalSize:Int = 0;
	public var downloaded(default, null):Int = 0;

	var url:String;
	var destPath:String;
	var partPath:String;
	var candidates:Array<String> = [];
	var candidateIndex:Int = 0;

	var loader:URLLoader = null;
	var timer:FlxTimer = null;
	var attempt:Int = 0;
	var done:Bool = false;
	var cancelled:Bool = false;

	var onProgress:Float->Void;
	var onFinish:String->Void;
	var onCancel:Void->Void;

	/**
	 * @param totalSize 远端文件总大小。lime 的 URLLoader 拿不到 Content-Range，
	 *                  所以大小必须由清单给出，进度和完成判定都靠它。
	 * @param mirrors   镜像模板，含 `{url}` 占位符则替换，否则当作前缀拼接。
	 * @param onFinish  参数为 null 表示成功，否则是给玩家看的错误原因。
	 */
	public function new(url:String, destPath:String, totalSize:Int, ?mirrors:Array<String>, ?onProgress:Float->Void, ?onFinish:String->Void,
			?onCancel:Void->Void)
	{
		this.url = url;
		this.destPath = destPath;
		this.totalSize = totalSize;
		this.onProgress = onProgress;
		this.onFinish = onFinish;
		this.onCancel = onCancel;

		candidates.push(url);
		if (mirrors != null)
		{
			for (template in mirrors)
			{
				var built:String = applyMirror(template, url);
				if (built != null && candidates.indexOf(built) < 0) candidates.push(built);
			}
		}
	}

	public function start():Void
	{
		if (done) return;
		if (url == null || url.length < 1 || totalSize <= 0)
		{
			finish('清单缺少下载地址或文件大小');
			return;
		}

		partPath = destPath + '.part';
		ensureParent(destPath);

		// 已有 .part：从断点续传；比总大小还大说明清单换了版本，整份丢掉重来
		if (FileSystem.exists(partPath))
		{
			var size:Int = 0;
			try size = FileSystem.stat(partPath).size catch (e:Dynamic) size = 0;
			if (size > totalSize)
			{
				truncatePart();
				size = 0;
			}
			downloaded = size;
		}

		if (downloaded >= totalSize)
		{
			finish(null);
			return;
		}
		if (downloaded > 0 && onProgress != null) onProgress(downloaded / totalSize);

		requestChunk();
	}

	public function cancel():Void
	{
		if (done || cancelled) return;
		cancelled = true;
		stopTimer();
		closeLoader();
		done = true;
		if (onCancel != null) onCancel();
	}

	// ============================================================
	//  分块
	// ============================================================

	function requestChunk():Void
	{
		if (done || cancelled) return;

		var start:Int = downloaded;
		var end:Int = Std.int(Math.min(start + CHUNK, totalSize)) - 1;

		var request:URLRequest = new URLRequest(candidates[candidateIndex]);
		request.requestHeaders = [new URLRequestHeader('Range', 'bytes=$start-$end')];

		loader = new URLLoader();
		loader.dataFormat = URLLoaderDataFormat.BINARY;
		loader.addEventListener(Event.COMPLETE, function(_) onChunk(start));
		loader.addEventListener(IOErrorEvent.IO_ERROR, function(_) retry('网络错误'));
		loader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, function(_) retry('连接被拒绝'));

		try
		{
			loader.load(request);
		}
		catch (e:Dynamic)
		{
			retry('请求失败');
			return;
		}

		stopTimer();
		timer = new FlxTimer();
		timer.start(CHUNK_TIMEOUT, function(_) {
			closeLoader();
			retry('超时');
		});
	}

	function onChunk(start:Int):Void
	{
		stopTimer();
		if (done || cancelled) return;

		var bytes:haxe.io.Bytes = null;
		try bytes = cast loader.data catch (e:Dynamic) bytes = null;
		loader = null;

		if (bytes == null || bytes.length < 1)
		{
			retry('收到空数据');
			return;
		}

		var expected:Int = Std.int(Math.min(CHUNK, totalSize - start));
		if (bytes.length > expected)
		{
			// 服务器忽略了 Range，把整个文件塞回来了 —— 再写下去内存就炸了
			if (start > 0)
			{
				truncatePart();
				downloaded = 0;
				retry('服务器不支持分段下载');
			}
			else
				finish('服务器不支持分段下载');
			return;
		}
		if (bytes.length != expected)
		{
			retry('数据长度不符');
			return;
		}

		if (!append(bytes))
		{
			finish('写入本地文件失败');
			return;
		}

		downloaded = start + expected;
		attempt = 0;
		if (onProgress != null) onProgress(downloaded / totalSize);

		if (downloaded >= totalSize) finish(null);
		else requestChunk();
	}

	function append(bytes:haxe.io.Bytes):Bool
	{
		try
		{
			var out:FileOutput = File.append(partPath, true);
			out.writeBytes(bytes, 0, bytes.length);
			out.close();
			return true;
		}
		catch (e:Dynamic)
		{
			trace('[HttpFile] 追加写入失败: $e');
			return false;
		}
	}

	function truncatePart():Void
	{
		try
		{
			if (FileSystem.exists(partPath)) FileSystem.deleteFile(partPath);
		}
		catch (e:Dynamic) {}
	}

	// ============================================================
	//  失败处理
	// ============================================================

	function retry(reason:String):Void
	{
		if (done || cancelled) return;
		stopTimer();
		closeLoader();

		attempt++;
		if (attempt <= RETRIES)
		{
			var delay:Float = 1.2 * attempt;
			timer = new FlxTimer();
			timer.start(delay, function(_) requestChunk());
			return;
		}

		// 当前源连续失败：换下一个镜像，已下部分保留
		attempt = 0;
		candidateIndex++;
		if (candidateIndex >= candidates.length)
		{
			finish(reason);
			return;
		}

		trace('[HttpFile] 切换下载源: ${candidates[candidateIndex]}');
		requestChunk();
	}

	function finish(error:String):Void
	{
		if (done) return;
		done = true;
		stopTimer();
		closeLoader();

		if (error == null)
		{
			try
			{
				if (FileSystem.exists(destPath)) FileSystem.deleteFile(destPath);
				FileSystem.rename(partPath, destPath);
			}
			catch (e:Dynamic)
			{
				error = '重命名下载文件失败: $e';
			}
		}

		if (onFinish != null) onFinish(error);
	}

	function stopTimer():Void
	{
		if (timer != null)
		{
			timer.cancel();
			timer = null;
		}
	}

	function closeLoader():Void
	{
		if (loader == null) return;
		try loader.close() catch (e:Dynamic) {}
		loader = null;
	}

	// ============================================================
	//  工具
	// ============================================================

	static function applyMirror(template:String, url:String):String
	{
		if (template == null) return null;
		var value:String = template.trim();
		if (value.length < 1) return null;
		if (value.indexOf('{url}') >= 0) return value.split('{url}').join(url);
		return value + url;
	}

	static function ensureParent(path:String):Void
	{
		var dir:String = haxe.io.Path.directory(path);
		if (dir != null && dir.length > 0 && !FileSystem.exists(dir)) FileSystem.createDirectory(dir);
	}
}
