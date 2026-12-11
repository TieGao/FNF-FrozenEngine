package backend.update;

import haxe.crypto.Crc32;
import haxe.io.Bytes;
import haxe.io.Eof;
import haxe.io.Input;
import haxe.zip.Entry;
import haxe.zip.InflateImpl;
import haxe.zip.Reader;
import sys.io.File;
import sys.io.FileOutput;

/**
 * zip 流式解压：逐条读本地文件头，解一条写一条，内存只有一个缓冲区。
 *
 * 不用 `haxe.zip.Reader.read()`：它会把整包解压结果攒成 List 再返回，
 * 内容包解压后动辄数百 MB，桌面上也吃不消。
 *
 * 支持 store / deflate、带数据描述符（流式打包）的条目，并逐条校验 CRC32。
 */
class PackZip
{
	static inline var BUF:Int = 128 * 1024;

	/**
	 * @param destRoot 解压目标根目录（条目名按原样拼在它下面）
	 * @param onEntry  每写完一条回调一次，参数为相对路径
	 * @return 解出来的相对路径列表
	 */
	public static function extract(zipPath:String, destRoot:String, ?onEntry:String->Void):Array<String>
	{
		var result:Array<String> = [];
		var input:sys.io.FileInput = File.read(zipPath, true);
		var reader:Reader = new Reader(input);
		var stream:Input = @:privateAccess reader.i;
		var buf:Bytes = Bytes.alloc(BUF);

		try
		{
			while (true)
			{
				var entry:Entry = reader.readEntryHeader();
				if (entry == null) break;

				var name:String = PackFile.normalize(entry.fileName);
				if (name.length < 1 || name.endsWith('/'))
				{
					skipData(entry, stream, buf);
					continue;
				}
				if (!PackFile.isSafeRelative(name))
				{
					skipData(entry, stream, buf);
					continue;
				}

				var dst:String = '$destRoot/$name';
				ensureParent(dst);
				writeEntry(entry, stream, dst, buf);
				result.push(name);
				if (onEntry != null) onEntry(name);
			}
		}
		catch (e:Dynamic)
		{
			try input.close() catch (e2:Dynamic) {}
			throw '解压失败（${zipPath}）：$e';
		}

		try input.close() catch (e:Dynamic) {}
		return result;
	}

	/** 判断一个 zip 是不是「数据包」结构：根下要么有 content/、要么有 pack.json。 */
	public static function looksLikePack(zipPath:String):Bool
	{
		var input:sys.io.FileInput = File.read(zipPath, true);
		var reader:Reader = new Reader(input);
		var stream:Input = @:privateAccess reader.i;
		var buf:Bytes = Bytes.alloc(BUF);

		try
		{
			var checked:Int = 0;
			while (checked < 64)
			{
				var entry:Entry = reader.readEntryHeader();
				if (entry == null) break;
				checked++;

				var name:String = PackFile.normalize(entry.fileName);
				skipData(entry, stream, buf);

				if (name == 'content/' || name == 'pack.json' || name == 'content') return true;
				if (name.startsWith('content/')) return true;
			}
		}
		catch (e:Dynamic) {}

		try input.close() catch (e:Dynamic) {}
		return false;
	}

	// ============================================================

	static function writeEntry(entry:Entry, stream:Input, dst:String, buf:Bytes):Void
	{
		var out:FileOutput = File.write(dst, true);
		var crc:Crc32 = new Crc32();

		try
		{
			if (entry.crc32 == null)
			{
				// 数据描述符条目：local header 里没有尺寸，只能边解边写，读完再对齐描述符
				if (!entry.compressed) throw '不支持的 zip 条目（store + 数据描述符）';

				var inflate:InflateImpl = new InflateImpl(stream, false, false);
				while (true)
				{
					var n:Int = inflate.readBytes(buf, 0, buf.length);
					if (n > 0)
					{
						crc.update(buf, 0, n);
						out.writeBytes(buf, 0, n);
					}
					if (n < buf.length) break;
				}
				readDescriptor(stream);
			}
			else if (!entry.compressed)
			{
				var left:Int = entry.dataSize;
				while (left > 0)
				{
					var n:Int = stream.readBytes(buf, 0, Std.int(Math.min(left, buf.length)));
					if (n <= 0) throw '压缩包提前结束';
					crc.update(buf, 0, n);
					out.writeBytes(buf, 0, n);
					left -= n;
				}
			}
			else
			{
				// 已知压缩长度：用有界输入包一层，inflate 再怎么预读也不会越过本条目的边界
				var bounded:BoundedInput = new BoundedInput(stream, entry.dataSize);
				var inflate:InflateImpl = new InflateImpl(bounded, false, false);
				while (true)
				{
					var n:Int = inflate.readBytes(buf, 0, buf.length);
					if (n > 0)
					{
						crc.update(buf, 0, n);
						out.writeBytes(buf, 0, n);
					}
					if (n < buf.length) break;
				}
				if (bounded.remaining > 0) skipBytes(stream, bounded.remaining, buf);
			}
		}
		catch (e:Dynamic)
		{
			try out.close() catch (e2:Dynamic) {}
			try FileSystem.deleteFile(dst) catch (e2:Dynamic) {}
			throw e;
		}

		out.close();

		if (entry.crc32 != null && crc.get() != entry.crc32)
		{
			try FileSystem.deleteFile(dst) catch (e2:Dynamic) {}
			throw 'CRC 校验失败：${entry.fileName}';
		}
	}

	/** 把当前条目的数据从流里吃掉，保证下一条头对得上。 */
	static function skipData(entry:Entry, stream:Input, buf:Bytes):Void
	{
		if (entry.crc32 == null)
		{
			if (!entry.compressed) throw '不支持的 zip 条目（store + 数据描述符）';
			var inflate:InflateImpl = new InflateImpl(stream, false, false);
			while (true)
			{
				var n:Int = inflate.readBytes(buf, 0, buf.length);
				if (n < buf.length) break;
			}
			readDescriptor(stream);
			return;
		}

		if (!entry.compressed)
		{
			skipBytes(stream, entry.dataSize, buf);
			return;
		}

		var bounded:BoundedInput = new BoundedInput(stream, entry.dataSize);
		var inflate:InflateImpl = new InflateImpl(bounded, false, false);
		while (true)
		{
			var n:Int = inflate.readBytes(buf, 0, buf.length);
			if (n < buf.length) break;
		}
		if (bounded.remaining > 0) skipBytes(stream, bounded.remaining, buf);
	}

	/** 跳过 n 字节（Input 没有 skip，用缓冲读掉）。 */
	static function skipBytes(input:Input, count:Int, buf:Bytes):Void
	{
		var left:Int = count;
		while (left > 0)
		{
			var n:Int = input.readBytes(buf, 0, Std.int(Math.min(left, buf.length)));
			if (n <= 0) throw '压缩包提前结束';
			left -= n;
		}
	}

	/** 数据描述符：可选签名 + crc + csize + usize。 */
	static function readDescriptor(stream:Input):Void
	{
		var crc:Int = stream.readInt32();
		if (crc == 0x08074b50) stream.readInt32();
		stream.readInt32();
		stream.readInt32();
	}

	static function ensureParent(path:String):Void
	{
		var dir:String = haxe.io.Path.directory(path);
		if (dir != null && dir.length > 0 && !FileSystem.exists(dir)) FileSystem.createDirectory(dir);
	}
}

/** 只允许读 length 字节的输入包装；剩余字节由调用方在解压结束后跳过。 */
private class BoundedInput extends Input
{
	public var remaining:Int;

	public function new(inner:Input, length:Int)
	{
		this.inner = inner;
		this.remaining = length;
	}

	var inner:Input;

	override function readByte():Int
	{
		if (remaining <= 0) throw new Eof();
		remaining--;
		return inner.readByte();
	}

	override function readBytes(buf:Bytes, pos:Int, len:Int):Int
	{
		if (remaining <= 0) return 0;
		var n:Int = inner.readBytes(buf, pos, Std.int(Math.min(len, remaining)));
		remaining -= n;
		return n;
	}
}
