package backend;

#if funkin.vis
import flixel.sound.FlxSound;
import funkin.vis.dsp.SpectralAnalyzer;
import lime.media.AudioBuffer;
import lime.media.AudioSource;
import openfl.media.Sound;

/**
	funkin.vis 的频谱分析要读整轨 PCM（`AudioBuffer.data`），而流式音轨的 data 是 null。

	这里统一收口分析器的创建：
	- 普通（整解码）音轨：照旧用播放中的 AudioSource；
	- 流式音轨：单独 `fromFile` 解一份**只给分析用**的 buffer，挂在一个“不 init、不占 OpenAL”的
	  AudioSource 容器上，分析器照常读 PCM，不会 null 崩溃。
	  代价是这个场景会多一份整轨 PCM —— 所以优先在 StageData/PlayState 侧直接不流式
	  （`Paths.audioVisNeeded`），这里只是兜底，防止脚本 / mod 临时挂 ABot 时崩掉。
**/
class AudioVisSupport
{
	public static function makeAnalyzer(snd:FlxSound, barCount:Int, maxDelta:Float = 0.01, peakHold:Int = 30, fftN:Int = 4096):SpectralAnalyzer
	{
		if (snd == null) return null;

		var buffer:AudioBuffer = sourceBuffer(snd);
		if (buffer == null) return null;

		var analyzer:SpectralAnalyzer = null;

		#if funkin_vis_stream_audio
		// 补丁版 funkin.vis 自带 StreamPcmWindow：流式 buffer 也能直接分析播放中的源
		var live:AudioSource = analysisSource(snd);
		if (live == null) return null;
		analyzer = new SpectralAnalyzer(live, barCount, maxDelta, peakHold);
		#else
		if (isDecoded(buffer))
		{
			var source:AudioSource = analysisSource(snd);
			if (source == null) return null;
			analyzer = new SpectralAnalyzer(source, barCount, maxDelta, peakHold);
		}
		else
		{
			#if lime_stream_audio
			// 流式音轨：整解码一份纯分析用的，播放中的那条流不动
			var path:String = streamPath(buffer);
			if (path == null) return null;

			var decoded:AudioBuffer = AudioBuffer.fromFile(path);
			if (decoded == null) return null;

			var shim = new AudioSource(null); // 只当 buffer 容器：不 init，不建 OpenAL source
			shim.buffer = decoded;
			analyzer = new SpectralAnalyzer(shim, barCount, maxDelta, peakHold);
			#else
			// 没有流式能力时不会出现 data 为空的 buffer
			return null;
			#end
		}
		#end

		analyzer.fftN = fftN;
		return analyzer;
	}

	public static function isDecoded(buffer:AudioBuffer):Bool
	{
		return buffer != null && buffer.data != null && buffer.data.length > 0;
	}

	/** 这条 FlxSound 是不是跑在流式音轨上（没有整轨 PCM）。 */
	public static function isStreamed(snd:FlxSound):Bool
	{
		if (snd == null) return false;
		var buffer:AudioBuffer = sourceBuffer(snd);
		return buffer != null && !isDecoded(buffer);
	}

	/**
		当前通道上真正在播的源。

		暂停 / 停播时 `FlxSound` 会把整条 `SoundChannel` 丢掉（连同它的 `AudioSource` 一起 dispose），
		恢复时 `play()` 再新建一个 —— 分析器手里的那个就此变成死源。
	**/
	public static function liveSource(snd:FlxSound):AudioSource
	{
		if (snd == null) return null;
		return analysisSource(snd);
	}

	static function sourceBuffer(snd:FlxSound):AudioBuffer
	{
		var sound:Sound = @:privateAccess snd._sound;
		if (sound == null) return null;
		return @:privateAccess sound.__buffer;
	}

	static function analysisSource(snd:FlxSound):AudioSource
	{
		var channel = @:privateAccess snd._channel;
		if (channel == null) return null;
		return @:privateAccess channel.__audioSource;
	}

	#if lime_stream_audio
	static function streamPath(buffer:AudioBuffer):String
	{
		var path:String = @:privateAccess buffer.__srcVorbisPath;
		if (path == null || path.length < 1) path = @:privateAccess buffer.__srcSDLSoundPath;
		return (path != null && path.length > 0) ? path : null;
	}
	#end
}
#end
