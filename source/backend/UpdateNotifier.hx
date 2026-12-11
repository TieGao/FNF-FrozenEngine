package backend;

import backend.UpdateChecker.UpdateAnnouncement;
import backend.UpdateChecker.UpdateCheckResult;

import objects.MessageBox;

import substates.AnnouncementSubState;

/**
 * 更新结果的表现层：把一次检查结果变成右上角 toast，点开是公告面板或直接跳下载页。
 *
 * 主菜单的启动检查和设置里的「立即检查」共用这条链路，文案只在这里维护一份。
 * 点击行为由 `ClientPrefs.updateClickAction` 决定：
 *  - `announcement`（默认）：打开 AnnouncementSubState 逐条看
 *  - `browser`：直接打开下载页，URL 去重后只开一次
 */
class UpdateNotifier
{
	/**
	 * @param notifyUpToDate 没有可更新的内容时是否也弹一条「已是最新」。
	 *        启动时的自动检查传 false（没更新就安静），手动「立即检查」传 true。
	 */
	public static function present(result:UpdateCheckResult, ?notifyUpToDate:Bool = false):Void
	{
		if (result == null) return;

		var entries:Array<UpdateAnnouncement> = [];
		if (result.engine != null) entries.push(result.engine);
		for (pack in result.packs) entries.push(pack);

		if (entries.length < 1)
		{
			if (notifyUpToDate)
			{
				MessageBox.show(
					Language.getPhrase('update.none.title', 'Up to Date'),
					Language.getPhrase('update.none.body', 'No new version was found.'),
					MESSAGE, null, 6.0);
			}
			return;
		}

		var hasEngine:Bool = result.engine != null;
		var packCount:Int = result.packs.length;

		var title:String;
		var body:String;
		if (hasEngine && packCount > 0)
		{
			title = Language.getPhrase('update.available.title', 'Update Available');
			body = Language.getPhrase('update.toast.both',
				'Found v{1}, plus {2} content pack update(s). Click to read the notes.',
				[result.engine.version, Std.string(packCount)]);
		}
		else if (hasEngine)
		{
			title = Language.getPhrase('update.available.title', 'Update Available');
			body = Language.getPhrase('update.toast.engine',
				'Found v{1}. Click to read the notes.',
				[result.engine.version]);
		}
		else
		{
			title = Language.getPhrase('update.toast.pack_title', 'Content Pack Updates');
			body = Language.getPhrase('update.toast.pack',
				'{1} content pack(s) have a new version. Click to read the notes.',
				[Std.string(packCount)]);
		}

		var browser:Bool = ClientPrefs.data.updateClickAction == 'browser';
		MessageBox.show(title, body, ACTION, function() {
			if (browser) openDownloads(entries);
			else AnnouncementSubState.show(entries);
		}, 12.0);
	}

	/** 直接跳转：同一个 URL 只开一次（引擎和多个包通常都指向同一个 releases 页）。 */
	static function openDownloads(entries:Array<UpdateAnnouncement>):Void
	{
		var opened:Array<String> = [];
		for (entry in entries)
		{
			if (entry.url != null && entry.url.length > 0 && opened.indexOf(entry.url) < 0)
			{
				opened.push(entry.url);
				CoolUtil.browserLoad(entry.url);
			}
			// 直接跳转也算「看过了」，否则每次启动都会再弹
			UpdateChecker.markSkipped(entry.key);
		}
	}
}
