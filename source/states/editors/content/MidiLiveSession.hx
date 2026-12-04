package states.editors.content;

import states.editors.content.MidiTrackReader.MidiPart;

/**
 * 一次 MIDI 导入后的实时会话：源文件解析结果 + 当前声部 / 映射 / 键数选择。
 * 只在导入 MIDI 后创建，关掉面板即丢弃；正式 Write 与 ghost 预览共用同一份换算。
 */
class MidiLiveSession
{
	public var path:String;
	public var reader:MidiTrackReader;
	public var parts:Array<MidiPart> = [];
	public var selectedIds:Array<Int> = [];
	public var laneMode:String = ChartConvertCore.MIDI_LANE_RANGE;
	public var keys:Int = 4;
	public var funkinKeys:Bool = false;

	public function new(path:String, ?ids:Array<Int>, laneMode:String = ChartConvertCore.MIDI_LANE_RANGE,
			keys:Int = 4, funkinKeys:Bool = false)
	{
		this.path = path;
		reader = MidiTrackReader.fromFile(path);
		parts = reader.sortedParts();
		if(ids != null)
			for(id in ids)
				if(!selectedIds.contains(id)) selectedIds.push(id);
		if(selectedIds.length == 0 && parts.length > 0) selectedIds.push(parts[0].id);

		this.laneMode = (laneMode == ChartConvertCore.MIDI_LANE_MOD)
			? ChartConvertCore.MIDI_LANE_MOD : ChartConvertCore.MIDI_LANE_RANGE;
		this.keys = Std.int(Math.max(1, Math.min(16, keys)));
		this.funkinKeys = funkinKeys;
	}

	/** 当前选项对应的谱面音符（songData 三元组：[time, lane, length]），已按时间排序 */
	public function buildSongData():Array<Array<Dynamic>>
	{
		var basic = ChartConvertCore.midiNotes(parts, reader, keys, selectedIds, laneMode);
		if(funkinKeys && keys != 8) ChartConvertCore.scaleLanes(basic, keys, 8);

		var out:Array<Array<Dynamic>> = [];
		for(note in basic)
			out.push([note.time, note.lane, note.length]);
		return out;
	}

	public function togglePart(id:Int):Void
	{
		if(selectedIds.contains(id)) selectedIds.remove(id);
		else selectedIds.push(id);
	}

	public function cycleKeys(delta:Int):Void
	{
		keys = Std.int(Math.max(1, Math.min(16, keys + delta)));
	}
}
