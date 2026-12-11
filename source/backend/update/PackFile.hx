package backend.update;

import backend.update.PackTypes.RemotePack;

import haxe.io.Bytes;
import sys.FileSystem;
import sys.io.File;

/** 清单里的一个文件：路径相对包根，size / sha256 用于下载校验与本地比对。 */
typedef PackFileEntry = {
	var path:String;
	var size:Int;
	var sha256:String;
}

/** 本地安装记录：只存远端给过的哈希，更新时拿它比对，不必重算整包。 */
typedef PackRecord = {
	var version:String;
	var files:Map<String, String>;
}

/**
 * 逐文件清单与本地安装记录的读写。
 *
 * 清单由发版工具生成（tools/gen_pack_manifest.py），形如：
 * `{ "version": "1.1.0", "files": [ { "path": "songs/x/Inst.ogg", "size": 123, "sha256": "..." } ] }`
 *
 * 本地记录落在包根的 `.frozenpack.json`，记录「装进去的是哪一版、每个文件当时是什么哈希」。
 * 更新时只比哈希字符串，不对磁盘重算 —— 340 个文件重算 sha256 会让进菜单卡十几秒。
 */
class PackFile
{
	public static final RECORD_NAME:String = '.frozenpack.json';

	/** 解析远端清单；字段缺失或类型不对的条目直接丢弃（坏清单不该拖垮整次更新）。 */
	public static function parse(jsonText:String):Array<PackFileEntry>
	{
		var result:Array<PackFileEntry> = [];
		if (jsonText == null || jsonText.length < 2) return result;

		var root:Dynamic = null;
		try
		{
			root = haxe.Json.parse(jsonText);
		}
		catch (e:Dynamic)
		{
			return result;
		}
		if (root == null) return result;

		var list:Dynamic = Reflect.field(root, 'files');
		if (list == null || !Std.isOfType(list, Array)) return result;

		for (item in (cast list:Array<Dynamic>))
		{
			if (item == null) continue;
			var path:String = manifestString(item, 'path');
			if (path == null || path.length < 1) continue;
			path = normalize(path);
			if (!isSafeRelative(path)) continue;

			var size:Int = 0;
			var rawSize:Dynamic = Reflect.field(item, 'size');
			if (rawSize != null) size = Std.parseInt(Std.string(rawSize));

			result.push({
				path: path,
				size: size < 0 ? 0 : size,
				sha256: manifestString(item, 'sha256')
			});
		}
		return result;
	}

	/** 读本地记录；没有或损坏时返回 null（调用方按「全部要下」处理）。 */
	public static function readRecord(packDir:String):PackRecord
	{
		var path:String = '$packDir/${RECORD_NAME}';
		if (!FileSystem.exists(path)) return null;

		try
		{
			var root:Dynamic = haxe.Json.parse(File.getContent(path));
			if (root == null) return null;

			var record:PackRecord = {
				version: manifestString(root, 'version'),
				files: new Map<String, String>()
			};
			var files:Dynamic = Reflect.field(root, 'files');
			if (files != null)
			{
				for (key in Reflect.fields(files))
					record.files.set(normalize(key), Std.string(Reflect.field(files, key)));
			}
			return record;
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}

	public static function writeRecord(packDir:String, version:String, entries:Array<PackFileEntry>):Void
	{
		var files:Dynamic = {};
		for (entry in entries)
			Reflect.setField(files, entry.path, entry.sha256);

		var json:String = haxe.Json.stringify({version: version, files: files}, null, '\t');
		File.saveContent('$packDir/${RECORD_NAME}', json);
	}

	/**
	 * 解析 update.json 里的一个 packs 条目。
	 * `file` 是整包 zip，`files` 是逐文件清单，两套都给时由玩家在界面上选。
	 */
	public static function parsePackNode(node:Dynamic):RemotePack
	{
		if (node == null) return null;

		var path:String = manifestString(node, 'path');
		if (path == null || path.length < 1) return null;

		var zipUrl:String = null;
		var zipSize:Int = 0;
		var fileNode:Dynamic = Reflect.field(node, 'file');
		if (fileNode != null)
		{
			zipUrl = manifestString(fileNode, 'url');
			zipSize = parseInt(Reflect.field(fileNode, 'size'));
		}

		var filesUrl:String = null;
		var filesSize:Int = 0;
		var filesNode:Dynamic = Reflect.field(node, 'files');
		if (filesNode != null)
		{
			filesUrl = manifestString(filesNode, 'url');
			filesSize = parseInt(Reflect.field(filesNode, 'size'));
		}

		// 两个来源都没有的包只能跳浏览器，不进下载列表
		if ((zipUrl == null || zipUrl.length < 1) && (filesUrl == null || filesUrl.length < 1)) return null;

		var name:String = manifestString(node, 'name');
		if (name == null) name = path;

		return {
			path: path,
			name: name,
			version: manifestString(node, 'version'),
			zipUrl: zipUrl,
			zipSize: zipSize,
			filesUrl: filesUrl,
			filesSize: filesSize,
			notes: manifestString(node, 'notes')
		};
	}

	/** 统一成 `/` 分隔、去掉 `./` 前缀；Windows 的 zip 条目常带反斜杠。 */
	public static function normalize(path:String):String
	{
		var value:String = path.split('\\').join('/');
		while (value.startsWith('./'))
			value = value.substr(2);
		return value;
	}

	/** 拒绝绝对路径、盘符与 `..` 段（zip-slip）。 */
	public static function isSafeRelative(path:String):Bool
	{
		if (path == null || path.length < 1) return false;
		if (path.startsWith('/') || path.startsWith('\\')) return false;
		if (path.indexOf(':') >= 0) return false;
		for (part in path.split('/'))
			if (part == '..') return false;
		return true;
	}

	static function manifestString(node:Dynamic, field:String):String
	{
		var value:Dynamic = Reflect.field(node, field);
		if (value == null) return null;
		if (!Std.isOfType(value, String)) return Std.string(value);
		return cast value;
	}

	static function parseInt(value:Dynamic):Int
	{
		if (value == null) return 0;
		var parsed:Null<Int> = Std.parseInt(Std.string(value));
		return parsed == null ? 0 : parsed;
	}
}
