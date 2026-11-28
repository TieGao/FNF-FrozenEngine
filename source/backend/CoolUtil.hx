package backend;

import openfl.utils.Assets;
import lime.utils.Assets as LimeAssets;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.events.SecurityErrorEvent;
import openfl.net.URLLoader;
import openfl.net.URLLoaderDataFormat;
import openfl.net.URLRequest;
import flixel.FlxBasic;
import flixel.FlxObject;

class CoolUtil
{
	static inline var UPDATE_URL:String = "https://raw.githubusercontent.com/TieGao/FNF-FrozenEngine/main/gitVersion.txt";
	static inline var UPDATE_URL_BETA:String = "https://raw.githubusercontent.com/TieGao/FNF-FrozenEngine/main/gitBeta.txt";

	/** 正在进行的更新请求。持住引用，避免加载途中被 GC 回收 */
	static var updateLoader:URLLoader = null;

	/**
	 * 检查更新，返回本地版本号；线上版本严格新于本地时才通过 `onResult` 异步回调。
	 *
	 * 走 lime 的 URLLoader 而不是 `haxe.Http`：后者在 cpp 上是同步阻塞的，
	 * 会卡住调用帧（进主菜单时明显顿一下）；URLLoader 在原生平台由线程池里的
	 * curl 完成，事件回到主线程，主循环不受影响。
	 */
	public static function checkForUpdates(url:String = null, ?onResult:String->Void):String
	{
		var version:String = states.MainMenuState.frozenEngineVersion.trim();
		if (!ClientPrefs.data.checkForUpdates) return version;
		if (updateLoader != null) return version; // 已有请求在跑，不重复发

		if (url == null || url.length == 0)
			url = ClientPrefs.data.betaUpdates ? UPDATE_URL_BETA : UPDATE_URL;

		trace('checking for updates...');

		var loader = new URLLoader();
		loader.dataFormat = URLLoaderDataFormat.TEXT;
		updateLoader = loader;

		loader.addEventListener(Event.COMPLETE, function(_) {
			updateLoader = null;
			var data:String = Std.string(loader.data);
			var newVersion:String = data.split('\n')[0].trim();
			// gitVersion.txt 若带 UTF-8 BOM，trim 不掉 BOM 字符
			if (newVersion.length > 0 && newVersion.charCodeAt(0) == 0xFEFF)
				newVersion = newVersion.substr(1).trim();
			trace('version online: $newVersion, your version: $version');
			if (isNewerVersion(newVersion, version))
			{
				trace('online version is newer, please update');
				if (onResult != null) onResult(newVersion);
			}
			else
				trace('local version is same or ahead, skip update prompt');
		});
		loader.addEventListener(IOErrorEvent.IO_ERROR, function(e) {
			updateLoader = null;
			trace('update check error: ${e.text}');
		});
		loader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, function(e) {
			updateLoader = null;
			trace('update check security error: ${e.text}');
		});

		loader.load(new URLRequest(url));
		return version;
	}

	/**
	 * 只有线上返回合法版本号且严格新于本地时才提示更新。
	 * 数字段比较交给 `ContentPacks.compareVersions`，'0.6.12P' / 'v0.6.13-beta'
	 * 这类带后缀的号按数字段比；404 页面等非版本文本直接忽略。
	 */
	static function isNewerVersion(online:String, local:String):Bool
	{
		if (online == null || local == null) return false;
		if (!~/^[vV]?\d+\.\d+(\.\d+)*[0-9A-Za-z._+-]*$/.match(online)) return false;
		return ContentPacks.compareVersions(online, local) > 0;
	}
	inline public static function quantize(f:Float, snap:Float){
		// changed so this actually works lol
		var m:Float = Math.fround(f * snap);
		//trace(snap);
		return (m / snap);
	}

	inline public static function capitalize(text:String)
		return text.charAt(0).toUpperCase() + text.substr(1).toLowerCase();

	inline public static function coolTextFile(path:String):Array<String>
	{
		var daList:String = Paths.assetText(path);
		return daList != null ? listFromString(daList) : [];
	}

	inline public static function colorFromString(color:String):FlxColor
	{
		if(color == null) return FlxColor.WHITE; // StageData objects 缺 color 字段时为 null，release 下 EReg.split(null) 是原生段错误
		var hideChars = ~/[\t\n\r]/;
		var color:String = hideChars.split(color).join('').trim();
		if(color.startsWith('0x')) color = color.substring(color.length - 6);

		var colorNum:Null<FlxColor> = FlxColor.fromString(color);
		if(colorNum == null) colorNum = FlxColor.fromString('#$color');
		return colorNum != null ? colorNum : FlxColor.WHITE;
	}

	inline public static function listFromString(string:String):Array<String>
	{
		var daList:Array<String> = [];
		daList = string.trim().split('\n');

		for (i in 0...daList.length)
			daList[i] = daList[i].trim();

		return daList;
	}

	public static function floorDecimal(value:Float, decimals:Int):Float
	{
		if(decimals < 1)
			return Math.floor(value);

		return Math.floor(value * Math.pow(10, decimals)) / Math.pow(10, decimals);
	}

	inline public static function dominantColor(sprite:flixel.FlxSprite):Int
	{
		var countByColor:Map<Int, Int> = [];
		for(col in 0...sprite.frameWidth)
		{
			for(row in 0...sprite.frameHeight)
			{
				var colorOfThisPixel:FlxColor = sprite.pixels.getPixel32(col, row);
				if(colorOfThisPixel.alphaFloat > 0.05)
				{
					colorOfThisPixel = FlxColor.fromRGB(colorOfThisPixel.red, colorOfThisPixel.green, colorOfThisPixel.blue, 255);
					var count:Int = countByColor.exists(colorOfThisPixel) ? countByColor[colorOfThisPixel] : 0;
					countByColor[colorOfThisPixel] = count + 1;
				}
			}
		}

		var maxCount = 0;
		var maxKey:Int = 0; //after the loop this will store the max color
		countByColor[FlxColor.BLACK] = 0;
		for(key => count in countByColor)
		{
			if(count >= maxCount)
			{
				maxCount = count;
				maxKey = key;
			}
		}
		countByColor = [];
		return maxKey;
	}

	inline public static function numberArray(max:Int, ?min = 0):Array<Int>
	{
		var dumbArray:Array<Int> = [];
		for (i in min...max) dumbArray.push(i);

		return dumbArray;
	}

	inline public static function browserLoad(site:String) {
		#if linux
		Sys.command('/usr/bin/xdg-open', [site]);
		#else
		FlxG.openURL(site);
		#end
	}

	inline public static function openFolder(folder:String, absolute:Bool = false) {
		#if sys
			if (!absolute && !isAbsolutePath(folder))
			{
				var cwd = Sys.getCwd();
				if (!cwd.endsWith('/') && !cwd.endsWith('\\')) cwd += '/';
				folder = cwd + folder;
			}

			#if windows
			folder = folder.replace('/', '\\');
			while (folder.length > 3 && folder.endsWith('\\')) folder = folder.substr(0, folder.length - 1);
			#else
			while (folder.length > 1 && folder.endsWith('/')) folder = folder.substr(0, folder.length - 1);
			#end

			#if linux
			var command:String = '/usr/bin/xdg-open';
			#else
			var command:String = 'explorer.exe';
			#end
			Sys.command(command, [folder]);
			trace('$command $folder');
		#else
			FlxG.error("Platform is not supported for CoolUtil.openFolder");
		#end
	}

	/** 路径已带盘符或根目录时不能再拼 cwd，否则 explorer 会打开错误位置。 */
	static function isAbsolutePath(path:String):Bool
	{
		if (path == null || path.length == 0) return false;
		if (path.startsWith('/') || path.startsWith('\\')) return true;
		if (path.length < 3 || path.charAt(1) != ':') return false;
		var letter = path.charAt(0);
		if ('ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'.indexOf(letter) < 0) return false;
		return path.charAt(2) == '/' || path.charAt(2) == '\\';
	}

		@:access(flixel.group.FlxTypedGroup.resolveGroup)
	inline public static function mouseOverlaps(objectOrGroup:FlxBasic, ?camera:FlxCamera):Bool
	{
		var result:Bool = false;

		final group = FlxTypedGroup.resolveGroup(objectOrGroup);
		if (group != null)
		{
			group.forEachExists(function(basic:FlxBasic)
			{
				if (mouseOverlaps(basic, camera))
				{
					result = true;
					return;
				}
			});
		}
		else
		{
			final point = FlxG.mouse.getWorldPosition(camera, FlxPoint.weak());
			final object:FlxObject = cast objectOrGroup;
			result = object.overlapsPoint(point, true, camera);
		}

		return result;
	}

	/**
		Helper Function to Fix Save Files for Flixel 5

		-- EDIT: [November 29, 2023] --

		this function is used to get the save path, period.
		since newer flixel versions are being enforced anyways.
		@crowplexus
	**/
	@:access(flixel.util.FlxSave.validate)
	inline public static function getSavePath():String {
		final company:String = FlxG.stage.application.meta.get('company');
		// #if (flixel < "5.0.0") return company; #else
		return '${company}/${flixel.util.FlxSave.validate(FlxG.stage.application.meta.get('file'))}';
		// #end
	}

	public static function setTextBorderFromString(text:FlxText, border:String)
	{
		switch(border.toLowerCase().trim())
		{
			case 'shadow':
				text.borderStyle = SHADOW;
			case 'outline':
				text.borderStyle = OUTLINE;
			case 'outline_fast', 'outlinefast':
				text.borderStyle = OUTLINE_FAST;
			default:
				text.borderStyle = NONE;
		}
	}
	public static function boundTo(value:Float, min:Float, max:Float):Float {
    return Math.max(min, Math.min(max, value));
	}

	public static function getTweenEaseByString(?ease:String = '')
	{
		switch (ease.toLowerCase().trim())
		{
			case 'backin':
				return FlxEase.backIn;
			case 'backinout':
				return FlxEase.backInOut;
			case 'backout':
				return FlxEase.backOut;
			case 'bouncein':
				return FlxEase.bounceIn;
			case 'bounceinout':
				return FlxEase.bounceInOut;
			case 'bounceout':
				return FlxEase.bounceOut;
			case 'circin':
				return FlxEase.circIn;
			case 'circinout':
				return FlxEase.circInOut;
			case 'circout':
				return FlxEase.circOut;
			case 'cubein':
				return FlxEase.cubeIn;
			case 'cubeinout':
				return FlxEase.cubeInOut;
			case 'cubeout':
				return FlxEase.cubeOut;
			case 'elasticin':
				return FlxEase.elasticIn;
			case 'elasticinout':
				return FlxEase.elasticInOut;
			case 'elasticout':
				return FlxEase.elasticOut;
			case 'expoin':
				return FlxEase.expoIn;
			case 'expoinout':
				return FlxEase.expoInOut;
			case 'expoout':
				return FlxEase.expoOut;
			case 'quadin':
				return FlxEase.quadIn;
			case 'quadinout':
				return FlxEase.quadInOut;
			case 'quadout':
				return FlxEase.quadOut;
			case 'quartin':
				return FlxEase.quartIn;
			case 'quartinout':
				return FlxEase.quartInOut;
			case 'quartout':
				return FlxEase.quartOut;
			case 'quintin':
				return FlxEase.quintIn;
			case 'quintinout':
				return FlxEase.quintInOut;
			case 'quintout':
				return FlxEase.quintOut;
			case 'sinein':
				return FlxEase.sineIn;
			case 'sineinout':
				return FlxEase.sineInOut;
			case 'sineout':
				return FlxEase.sineOut;
			case 'smoothstepin':
				return FlxEase.smoothStepIn;
			case 'smoothstepinout':
				return FlxEase.smoothStepInOut;
			case 'smoothstepout':
				return FlxEase.smoothStepInOut;
			case 'smootherstepin':
				return FlxEase.smootherStepIn;
			case 'smootherstepinout':
				return FlxEase.smootherStepInOut;
			case 'smootherstepout':
				return FlxEase.smootherStepOut;
		}
		return FlxEase.linear;
	}



}
