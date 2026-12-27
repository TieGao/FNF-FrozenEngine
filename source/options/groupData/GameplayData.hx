package options.groupData;

import options.objects.OptionCategory;
import options.Option;
import options.Option.OptionType;

class GameplayData
{
    public static function build():OptionCategory
    {
        var cat = new OptionCategory('Gameplay', 'Gameplay', 'specIcon');
        var sub = cat.section('Gameplay', 'Gameplay Settings');
        sub.add(new Option('Downscroll', 'Notes scroll downwards instead of upwards', 'downScroll', BOOL));
        sub.add(new Option('Middlescroll', 'Put your lane in the center', 'middleScroll', BOOL));
        sub.add(new Option('Centered Multi-Key Scaling', 'When centered, multi-key notes shrink by key count; turn off to keep the 4K note size', 'centerMultiKeyScale', BOOL));
        sub.add(new Option('Opponent Notes', 'Show opponent\'s strumline', 'opponentStrums', BOOL));
        sub.add(new Option('Swap Hit Callbacks', 'Opponent mode only: dispatch opponentNoteHit for the notes you play (dad side) and goodNoteHit for the CPU side, instead of by who hit it',
            'swapNoteHitCallbacks', BOOL));
        sub.add(new Option('Ghost Tapping', 'Allow pressing keys without missing', 'ghostTapping', BOOL));
        sub.add(new Option('Auto Pause', 'Pause when window loses focus', 'autoPause', BOOL));
        sub.add(new Option('Disable Reset', 'Disable the reset button', 'noReset', BOOL));
        sub.add(new Option('Guitar Hero Sustains', 'Sustains count as one note', 'guitarHeroSustains', BOOL));
        sub.add(new Option('Fast Restart', 'Fast Restart When Dead or Press \'R\'', 'skipDeath', BOOL));

        var hitsoundVolume = new Option('Hitsound Volume', 'Volume of hit sounds', 'hitsoundVolume', FLOAT);
        hitsoundVolume.minValue = 0;
        hitsoundVolume.maxValue = 1;
        hitsoundVolume.changeValue = 0.1;
        hitsoundVolume.decimals = 2;
        sub.add(hitsoundVolume);

        var hitsoundList:Array<String> = Mods.mergeAllTextsNamed('sounds/hitsounds/HitSound.txt');
        if (hitsoundList.length == 0) hitsoundList = ['hitsound'];
        for (i in 0...hitsoundList.length)
        {
            if (!hitsoundList[i].contains('/'))
                hitsoundList[i] = 'hitsounds/' + hitsoundList[i];
        }
        sub.add(new Option('Hitsound', 'Choose the note hit sound', 'hitsound', STRING, hitsoundList));

        var ratingOffset = new Option('Rating Offset', 'Adjust note hit timing', 'ratingOffset', INT);
        ratingOffset.minValue = -100;
        ratingOffset.maxValue = 100;
        ratingOffset.changeValue = 1;
        sub.add(ratingOffset);

        var noteSustainsOffset = new Option('Note Sustains Offset', 'How much of the sustain trail is swallowed when hit; higher = caught earlier, more length eaten', 'noteSustainsOffset', FLOAT);
        noteSustainsOffset.minValue = 0;
        noteSustainsOffset.maxValue = 1;
        noteSustainsOffset.changeValue = 0.05;
        noteSustainsOffset.decimals = 2;
        sub.add(noteSustainsOffset);

        var sub1 = cat.section('Window', 'Window Settings');

        sub1.add(new Option('Enable Marvelous', 'Toggle the Marvelous judgement; when off those hits count as Sick', 'marvelousEnabled', BOOL));

        var marvelousWindow = new Option('Marvelous Window', 'Timing window for SICK', 'marvelousWindow', FLOAT);
        marvelousWindow.minValue = 0;
        marvelousWindow.maxValue = 22.5;
        marvelousWindow.changeValue = 0.5;
        marvelousWindow.decimals = 2;
        sub1.add(marvelousWindow);

        var sickWindow = new Option('Sick Window', 'Timing window for SICK', 'sickWindow', FLOAT);
        sickWindow.minValue = 10;
        sickWindow.maxValue = 45;
        sickWindow.changeValue = 0.5;
        sickWindow.decimals = 2;
        sub1.add(sickWindow);

        var goodWindow = new Option('Good Window', 'Timing window for GOOD', 'goodWindow', FLOAT);
        goodWindow.minValue = 10;
        goodWindow.maxValue = 90;
        goodWindow.changeValue = 0.5;
        goodWindow.decimals = 2;
        sub1.add(goodWindow);

        var badWindow = new Option('Bad Window', 'Timing window for BAD', 'badWindow', FLOAT);
        badWindow.minValue = 10;
        badWindow.maxValue = 135;
        badWindow.changeValue = 0.5;
        badWindow.decimals = 2;
        sub1.add(badWindow);

        var safeFrames = new Option('Safe Frames', 'Frames for early/late hits', 'safeFrames', FLOAT);
        safeFrames.minValue = 2;
        safeFrames.maxValue = 10;
        safeFrames.changeValue = 1;
        safeFrames.decimals = 2;
        sub1.add(safeFrames);

         sub.add(new Option('Judgement Timing', 'How hit timing is judged: Vanilla = note time vs interpolated song position, Y-Axis = note sprite offset from the strum receptor, Hybrid = both, preferring Vanilla when they disagree', 'judgementMode', STRING, ['Vanilla', 'YAxis', 'Hybrid']));
         
        return cat;
    }
}