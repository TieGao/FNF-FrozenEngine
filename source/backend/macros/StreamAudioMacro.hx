package backend.macros;

#if macro
import haxe.macro.Compiler;
import haxe.macro.Context;

/**
	探测当前 classpath 上的 lime 有没有原生流式音频（`AudioBuffer.fromFileStream`，靠自编 ndll 提供）。

	有 → 定义 `lime_stream_audio`，`Paths.loadSoundStreamed()` 与高级设置里的开关才会真正启用；
	没有（官方 lime / CI 缓存里那份）→ 不定义，相关代码整体退回整轨解码，编译照过。
	这样同一份 source 既能配带流式补丁的 lime，也能配官方 lime。
**/
class StreamAudioMacro
{
	public static function define():Void
	{
		try
		{
			switch (Context.getType("lime.media.AudioBuffer"))
			{
				case TInst(cl, _):
					var ct = cl.get();
					var found:Bool = false;
					for (f in ct.fields.get())
						if (f.name == "fromFileStream") found = true;
					if (!found)
						for (f in ct.statics.get())
							if (f.name == "fromFileStream") found = true;
					if (found) Compiler.define("lime_stream_audio");
				default:
			}
		}
		catch (e:Dynamic)
		{
			// 探测失败就当不支持：宁可少一个特性，不要编不过
		}
	}

	/**
		探测 funkin.vis 是不是「能分析流式 buffer」的那一版（带 `StreamPcmWindow` 的补丁版，
		见 `SpectralAnalyzer.streamAudioSupported`）。

		有 → 定义 `funkin_vis_stream_audio`：频谱分析直接吃流式 buffer，vis 舞台 / 试听不用再退回整轨；
		没有（原版 funkin.vis）→ 不定义，保持 `Paths.audioVisNeeded` 的退回策略，也不会崩。
	**/
	public static function defineVis():Void
	{
		try
		{
			switch (Context.getType("funkin.vis.dsp.SpectralAnalyzer"))
			{
				case TInst(cl, _):
					for (f in cl.get().statics.get())
						if (f.name == "streamAudioSupported")
						{
							Compiler.define("funkin_vis_stream_audio");
							break;
						}
				default:
			}
		}
		catch (e:Dynamic)
		{
			// 没装 funkin.vis 的构建（BASE_GAME_FILES 关）会走到这里，当不支持即可
		}

		// 新版 funkin.vis（IceTheAxe/funkVis）把 Bar 从 SpectralAnalyzer 模块里拆成了
		// funkin.vis.dsp.Bar；旧版仍是 SpectralAnalyzer.Bar。这里探测一次，让 FE 两边都能编。
		try
		{
			Context.getType("funkin.vis.dsp.Bar");
			Compiler.define("funkin_vis_v2_bar");
		}
		catch (e:Dynamic)
		{
		}
	}
}
#end
