package objects;

import flixel.group.FlxGroup.FlxTypedGroup;

/**
 * 可过滤绘制的 Note 层（参考 NF 的 sustainLayer / tapLayer 分层做法）。
 *
 * 用途：把 sustain（长条）单独放到 strums 之下绘制时，`notes` 逻辑层仍然持有全部 Note，
 * 只靠本层在 draw 阶段挑出 sustain 的那一份引用画一遍，避免改动 PlayState 里大量
 * `notes.members` / `notes.length` 遍历逻辑。
 *
 * 约定：
 * - `notes` = 逻辑层（driveUpdate / ownsMembers 都为 true）；
 * - `sustainLayer` = 绘制镜像层（只画 sustain，不 update、不销毁成员，否则同一个 Note 会被处理两次）。
 * - 不处理 cameras：两层都是 noteGroup 的成员，cameras 由 noteGroup 统一设置。
 */
class NoteRenderLayer extends FlxTypedGroup<Note>
{
	/** 是否绘制普通 note */
	public var drawTaps:Bool = true;
	/** 是否绘制 sustain */
	public var drawSustains:Bool = true;
	/** 是否向下驱动成员的 update（绘制镜像层必须为 false） */
	public var driveUpdate:Bool = true;
	/** destroy 时是否连带销毁成员（绘制镜像层必须为 false） */
	public var ownsMembers:Bool = true;

	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		if (driveUpdate)
			super.update(elapsed);
	}

	override public function draw():Void
	{
		for (basic in members)
		{
			if (basic == null || !basic.exists || !basic.visible)
				continue;

			if (basic.isSustainNote ? !drawSustains : !drawTaps)
				continue;

			basic.draw();
		}
	}

	override public function destroy():Void
	{
		if (!ownsMembers)
		{
			// 成员生命周期归逻辑层 notes 管，这里只丢引用
			members = null;
			length = 0;
		}
		super.destroy();
	}
}
