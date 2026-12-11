package options.groupData;

import backend.UpdateChecker;
import backend.UpdateNotifier;

import options.objects.OptionCategory;
import options.Option;
import options.Option.OptionType;

/**
 * 更新设置分类：检查开关、通道、点击行为、立即检查。
 *
 * 从 Advanced 里独立出来 —— 通道决定玩家能收到哪一档版本，属于需要一眼看到的设置，
 * 不该埋进调试/杂项里。
 */
class UpdatesData
{
    public static function build():OptionCategory
    {
        var cat = new OptionCategory('Updates', 'Updates', 'update');

        var sub = cat.section('Updates', 'Update Settings');
        sub.add(new Option('Check Updates', 'Check for game updates when the game starts', 'checkForUpdates', BOOL));

        var channel = new Option('Update Channel',
            'major: accept any newer 0.x.0; minor: only the current 0.x; patch: only hotfix and coldfix for the current 0.x.x; preview: major plus pre-release',
            'updateChannel', STRING, ['major', 'minor', 'patch', 'preview']);
        sub.add(channel);

        var click = new Option('Update Click Action',
            'What clicking the update notification does: open the notes panel, or jump straight to the releases page',
            'updateClickAction', STRING, ['announcement', 'browser']);
        sub.add(click);

        var checkNow = new Option('Check Now', 'Run an update check immediately', '', ACTION);
        checkNow.actionLabel = Language.getPhrase('options.action.check', 'Check');
        checkNow.action = function() UpdateChecker.check(function(result) UpdateNotifier.present(result, true), true);
        sub.add(checkNow);

        return cat;
    }
}
