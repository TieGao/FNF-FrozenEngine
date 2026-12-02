package options;

import options.psychoptions.PsychOptionsState;

import objects.Character;
import objects.DraggableBar;
import objects.KeyboardViewer;
import objects.HitErrorBar;
import objects.JudgementCounter;
import objects.ChartHelper;
import flixel.addons.display.shapes.FlxShapeCircle;

import states.stages.StageWeek1 as BackgroundStage;

class NoteOffsetState extends MusicBeatState
{
	var stageDirectory:String = 'week1';
	var boyfriend:Character;
	var gf:Character;

	public var camHUD:FlxCamera;
	public var camGame:FlxCamera;
	public var camOther:FlxCamera;

	var coolText:FlxText;
	var rating:FlxSprite;
	var comboNums:FlxSpriteGroup;
	var dumbTexts:FlxTypedGroup<FlxText>;

	var barPercent:Float = 0;
	var delayMin:Int = -500;
	var delayMax:Int = 500;
	var timeBar:DraggableBar;
	var timeTxt:FlxText;
	var beatText:Alphabet;
	var beatTween:FlxTween;

	var changeModeText:FlxText;

	var controllerPointer:FlxSprite;
	var _lastControllerMode:Bool = false;

	// === 延迟测试：跟着节拍敲，误差直接投到判定条上 ===
	// 采样值沿用判定条的符号约定：负 = 打早（偏左），正 = 打晚（偏右）
	var testInfoText:FlxText;
	var testHintText:FlxText;
	var testSum:Float = 0;
	var testCount:Int = 0;
	var testAvg:Float = 0;
	var lastSampleBeat:Int = -999999;

	// === KeyboardViewer 和 HitErrorBar 预览 ===
	var keyboardViewer:KeyboardViewer;
	var hitErrorBar:HitErrorBar;

	override public function create()
	{
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Delay/Combo Offset Menu", null);
		#end

		// Cameras
		camGame = initPsychCamera();

		camHUD = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		FlxG.cameras.add(camHUD, false);

		camOther = new FlxCamera();
		camOther.bgColor.alpha = 0;
		FlxG.cameras.add(camOther, false);

		FlxG.camera.scroll.set(120, 130);

		persistentUpdate = true;
		FlxG.sound.pause();

		// Stage
		Paths.setCurrentLevel(stageDirectory);
		new BackgroundStage();

		// Characters
		gf = new Character(400, 130, 'gf');
		gf.x += gf.positionArray[0];
		gf.y += gf.positionArray[1];
		gf.scrollFactor.set(0.95, 0.95);
		boyfriend = new Character(770, 100, 'bf', true);
		boyfriend.x += boyfriend.positionArray[0];
		boyfriend.y += boyfriend.positionArray[1];
		add(gf);
		add(boyfriend);

		// Combo stuff
		coolText = new FlxText(0, 0, 0, '', 32);
		coolText.antialiasing = ClientPrefs.data.antialiasing;
		coolText.screenCenter();
		coolText.x = FlxG.width * 0.35;

		rating = new FlxSprite().loadGraphic(Paths.image('ratings/Default/sick'));
		rating.cameras = [camHUD];
		rating.antialiasing = ClientPrefs.data.antialiasing;
		rating.setGraphicSize(Std.int(rating.width * 0.7));
		rating.updateHitbox();
		
		add(rating);

		comboNums = new FlxSpriteGroup();
		comboNums.cameras = [camHUD];
		add(comboNums);

		// === 创建 KeyboardViewer 预览 ===
		var kbX:Float = FlxG.width/2 + ClientPrefs.data.kbOffsetX;
		var kbY:Float = FlxG.height - 150 + ClientPrefs.data.kbOffsetY;
		keyboardViewer = new KeyboardViewer(kbX, kbY, 4);
		keyboardViewer.antialiasing = ClientPrefs.data.antialiasing;
		keyboardViewer.cameras = [camHUD];
		add(keyboardViewer);

		// === 创建 HitErrorBar 预览 ===
		hitErrorBar = new HitErrorBar();
		hitErrorBar.screenCenter(X);
		hitErrorBar.x += ClientPrefs.data.hitErrorBarOffsetX - 5;
		hitErrorBar.y = FlxG.height * 0.3 + ClientPrefs.data.hitErrorBarOffsetY;
		hitErrorBar.cameras = [camHUD];
		add(hitErrorBar);

		var seperatedScore:Array<Int> = [];
		for (i in 0...3)
		{
			seperatedScore.push(FlxG.random.int(0, 9));
		}

		var daLoop:Int = 0;
		for (i in seperatedScore)
		{
			var numScore:FlxSprite = new FlxSprite(43 * daLoop).loadGraphic(Paths.image('ratings/Default/num' + i));
			numScore.cameras = [camHUD];
			numScore.antialiasing = ClientPrefs.data.antialiasing;
			numScore.setGraphicSize(Std.int(numScore.width * 0.5));
			numScore.updateHitbox();
			comboNums.add(numScore);
			daLoop++;
		}

		dumbTexts = new FlxTypedGroup<FlxText>();
		dumbTexts.cameras = [camHUD];
		add(dumbTexts);
		createTexts();  // 现在会创建 6 条文本

		repositionCombo();

		// Note delay stuff
		beatText = new Alphabet(0, 0, Language.getPhrase('delay_beat_hit', 'Beat Hit!'), true);
		beatText.setScale(0.6, 0.6);
		beatText.x += 260;
		beatText.alpha = 0;
		beatText.acceleration.y = 250;
		beatText.visible = false;
		beatText.scrollFactor.set(0,0);
		add(beatText);
		
		timeTxt = new FlxText(0, 600, FlxG.width, "", 32);
		timeTxt.antialiasing = ClientPrefs.data.antialiasing;
		timeTxt.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		timeTxt.scrollFactor.set();
		timeTxt.borderSize = 2;
		timeTxt.visible = false;
		timeTxt.cameras = [camHUD];

		barPercent = ClientPrefs.data.noteOffset;

		timeBar = new DraggableBar(0, timeTxt.y + (timeTxt.height / 3), 'healthBar', function() return barPercent, delayMin, delayMax);
		timeBar.scrollFactor.set();
		timeBar.screenCenter(X);
		timeBar.visible = false;
		timeBar.cameras = [camHUD];
		timeBar.leftBar.color = FlxColor.LIME;

		timeBar.onValueChanged = function(percentValue:Float) {
			var newOffset = Math.round(FlxMath.lerp(delayMin, delayMax, percentValue / 100));
			if (barPercent != newOffset) {
				barPercent = newOffset;
				updateNoteDelay();
			}
		};

		timeBar.valueText = new FlxText(0, timeTxt.y + timeTxt.height + 10, FlxG.width, "", 24);
		timeBar.valueText.antialiasing = ClientPrefs.data.antialiasing;
		timeBar.valueText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		timeBar.valueText.scrollFactor.set();
		timeBar.valueText.visible = false;
		timeBar.valueText.cameras = [camHUD];
		add(timeBar.valueText);

		add(timeBar);
		add(timeTxt);

		var initialPercent = (barPercent - delayMin) / (delayMax - delayMin) * 100;
		timeBar.setPercent(initialPercent, false);

		///////////////////////

		var blackBox:FlxFilteredSprite = new FlxFilteredSprite();
		blackBox.makeGraphic(FlxG.width + 200, 80, FlxColor.BLACK);
		blackBox.y -= 40;
		blackBox.filters = [new BlurFilter(40, 40, BitmapFilterQuality.HIGH)];
		blackBox.scrollFactor.set();
		blackBox.alpha = 0.6;
		blackBox.cameras = [camHUD];
		add(blackBox);

		changeModeText = new FlxText(0, 4, FlxG.width, "", 32);
		changeModeText.antialiasing = ClientPrefs.data.antialiasing;
		changeModeText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER);
		changeModeText.scrollFactor.set();
		changeModeText.cameras = [camHUD];
		add(changeModeText);
		
		controllerPointer = new FlxShapeCircle(0, 0, 20, {thickness: 0}, FlxColor.WHITE);
		controllerPointer.offset.set(20, 20);
		controllerPointer.screenCenter();
		controllerPointer.alpha = 0.6;
		controllerPointer.cameras = [camHUD];
		add(controllerPointer);

		// 最后创建，保证画在顶部黑条之上
		createCounterPreview();
		createChartHelperPreview();
		createTestTexts();
		
		updateMode();
		_lastControllerMode = true;

		Conductor.bpm = 128.0;
		FlxG.sound.playMusic(Paths.music('offsetSong'), 1, true);

		super.create();
	}

	var holdTime:Float = 0;
	var onComboMenu:Bool = true;
	var holdingObjectType:Null<Bool> = null;

	var startMousePos:FlxPoint = new FlxPoint();
	var startComboOffset:FlxPoint = new FlxPoint();
	
	// 用于拖动 KeyboardViewer 和 HitErrorBar
	var draggingTarget:String = "";
	var startDragPos:FlxPoint = new FlxPoint();
	var startKbOffset:FlxPoint = new FlxPoint();
	var startHitBarOffset:FlxPoint = new FlxPoint();

	// 判定计数器预览（按当前 counterPos 摆位，可拖动改偏移）
	var counterPreview:Array<CounterLayoutItem> = [];
	var startCounterOffset:FlxPoint = new FlxPoint();

	// Chart Helper 预览（NPS / BPM / Section / Step 整组）
	var chartHelperPreview:ChartHelper;
	var startChartHelperOffset:FlxPoint = new FlxPoint();

	override public function update(elapsed:Float)
	{
		var addNum:Int = 1;
		if(FlxG.keys.pressed.SHIFT || FlxG.gamepads.anyPressed(LEFT_SHOULDER))
		{
			if(onComboMenu)
				addNum = 10;
			else
				addNum = 3;
		}

		if(FlxG.gamepads.anyJustPressed(ANY)) controls.controllerMode = true;
		else if(FlxG.mouse.justPressed) controls.controllerMode = false;

		if(controls.controllerMode != _lastControllerMode)
		{
			FlxG.mouse.visible = !controls.controllerMode;
			controllerPointer.visible = controls.controllerMode;

			if(controls.controllerMode)
			{
				var mousePos = FlxG.mouse.getViewPosition(camHUD);
				controllerPointer.x = mousePos.x;
				controllerPointer.y = mousePos.y;
			}
			updateMode();
			_lastControllerMode = controls.controllerMode;
		}

		if(onComboMenu)
		{
			// 键盘/手柄控制 Combo Offset（Rating 和 Numbers）
			if(FlxG.keys.justPressed.ANY || FlxG.gamepads.anyJustPressed(ANY))
			{
				var controlArray:Array<Bool> = null;
				if(!controls.controllerMode)
				{
					controlArray = [
						FlxG.keys.justPressed.LEFT,
						FlxG.keys.justPressed.RIGHT,
						FlxG.keys.justPressed.UP,
						FlxG.keys.justPressed.DOWN,
					
						FlxG.keys.justPressed.A,
						FlxG.keys.justPressed.D,
						FlxG.keys.justPressed.W,
						FlxG.keys.justPressed.S
					];
				}
				else
				{
					controlArray = [
						FlxG.gamepads.anyJustPressed(DPAD_LEFT),
						FlxG.gamepads.anyJustPressed(DPAD_RIGHT),
						FlxG.gamepads.anyJustPressed(DPAD_UP),
						FlxG.gamepads.anyJustPressed(DPAD_DOWN),
					
						FlxG.gamepads.anyJustPressed(RIGHT_STICK_DIGITAL_LEFT),
						FlxG.gamepads.anyJustPressed(RIGHT_STICK_DIGITAL_RIGHT),
						FlxG.gamepads.anyJustPressed(RIGHT_STICK_DIGITAL_UP),
						FlxG.gamepads.anyJustPressed(RIGHT_STICK_DIGITAL_DOWN)
					];
				}

				if(controlArray.contains(true))
				{
					for (i in 0...controlArray.length)
					{
						if(controlArray[i])
						{
							switch(i)
							{
								case 0:
									ClientPrefs.data.comboOffset[0] -= addNum;
								case 1:
									ClientPrefs.data.comboOffset[0] += addNum;
								case 2:
									ClientPrefs.data.comboOffset[1] += addNum;
								case 3:
									ClientPrefs.data.comboOffset[1] -= addNum;
								case 4:
									ClientPrefs.data.comboOffset[2] -= addNum;
								case 5:
									ClientPrefs.data.comboOffset[2] += addNum;
								case 6:
									ClientPrefs.data.comboOffset[3] += addNum;
								case 7:
									ClientPrefs.data.comboOffset[3] -= addNum;
							}
						}
					}
					repositionCombo();
				}
			}
			
			// 控制器模拟鼠标
			var analogX:Float = 0;
			var analogY:Float = 0;
			var analogMoved:Bool = false;
			var gamepadPressed:Bool = false;
			var gamepadReleased:Bool = false;
			if(controls.controllerMode)
			{
				for (gamepad in FlxG.gamepads.getActiveGamepads())
				{
					analogX = gamepad.getXAxis(LEFT_ANALOG_STICK);
					analogY = gamepad.getYAxis(LEFT_ANALOG_STICK);
					analogMoved = (analogX != 0 || analogY != 0);
					if(analogMoved) break;
				}
				controllerPointer.x = Math.max(0, Math.min(FlxG.width, controllerPointer.x + analogX * 1000 * elapsed));
				controllerPointer.y = Math.max(0, Math.min(FlxG.height, controllerPointer.y + analogY * 1000 * elapsed));
				gamepadPressed = !FlxG.gamepads.anyJustPressed(START) && controls.ACCEPT;
				gamepadReleased = !FlxG.gamepads.anyJustReleased(START) && controls.justReleased('accept');
			}

			// 鼠标/手柄点击检测
			if (FlxG.mouse.justPressed || gamepadPressed)
			{
				holdingObjectType = null;
				draggingTarget = "";
				
				if(!controls.controllerMode)
					FlxG.mouse.getViewPosition(camHUD, startMousePos);
				else
					controllerPointer.getScreenPosition(startMousePos, camHUD);

				// 检测点击了哪个可拖动元素
				if (startMousePos.x - comboNums.x >= 0 && startMousePos.x - comboNums.x <= comboNums.width &&
					startMousePos.y - comboNums.y >= 0 && startMousePos.y - comboNums.y <= comboNums.height)
				{
					holdingObjectType = true;
					startComboOffset.x = ClientPrefs.data.comboOffset[2];
					startComboOffset.y = ClientPrefs.data.comboOffset[3];
				}
				else if (startMousePos.x - rating.x >= 0 && startMousePos.x - rating.x <= rating.width &&
						 startMousePos.y - rating.y >= 0 && startMousePos.y - rating.y <= rating.height)
				{
					holdingObjectType = false;
					startComboOffset.x = ClientPrefs.data.comboOffset[0];
					startComboOffset.y = ClientPrefs.data.comboOffset[1];
				}
				else if (keyboardViewer.getScreenBounds().containsPoint(startMousePos))
				{
					draggingTarget = "keyboard";
					startKbOffset.x = ClientPrefs.data.kbOffsetX;
					startKbOffset.y = ClientPrefs.data.kbOffsetY;
				}
				else if (hitErrorBar != null && hitErrorBar.visible &&
						 startMousePos.x >= hitErrorBar.x && startMousePos.x <= hitErrorBar.x + hitErrorBar.width &&
						 startMousePos.y >= hitErrorBar.y && startMousePos.y <= hitErrorBar.y + hitErrorBar.height)
				{
					draggingTarget = "hiterrorbar";
					startHitBarOffset.x = ClientPrefs.data.hitErrorBarOffsetX;
					startHitBarOffset.y = ClientPrefs.data.hitErrorBarOffsetY;
				}
				// 判定计数器在 Center 模式下会和 Chart Helper 完全重叠；
				// Chart Helper 后 add（画在上面），命中就按"看得见的优先"给它
				else if (inChartHelperBlock(startMousePos.x, startMousePos.y))
				{
					draggingTarget = "charthelper";
					startChartHelperOffset.x = ClientPrefs.data.chartHelperOffsetX;
					startChartHelperOffset.y = ClientPrefs.data.chartHelperOffsetY;
				}
				else if (inCounterBlock('', startMousePos.x, startMousePos.y))
				{
					// split 下顶部 / 底部各写各的偏移，其余三种布局共用一组
					if (ClientPrefs.data.counterPos == JudgementCounter.POS_SPLIT)
					{
						var top:Bool = inCounterBlock(JudgementCounter.BLOCK_STATS, startMousePos.x, startMousePos.y);
						draggingTarget = top ? "counterTop" : "counterBottom";
						startCounterOffset.x = top ? ClientPrefs.data.counterSplitTopX : ClientPrefs.data.counterSplitBottomX;
						startCounterOffset.y = top ? ClientPrefs.data.counterSplitTopY : ClientPrefs.data.counterSplitBottomY;
					}
					else
					{
						draggingTarget = "counter";
						startCounterOffset.x = ClientPrefs.data.counterOffsetX;
						startCounterOffset.y = ClientPrefs.data.counterOffsetY;
					}
				}
			}
			
			if(FlxG.mouse.justReleased || gamepadReleased) {
				holdingObjectType = null;
				draggingTarget = "";
			}

			// 拖拽 Combo 元素（Rating 和 Numbers）
			if(holdingObjectType != null)
			{
				if(FlxG.mouse.justMoved || analogMoved)
				{
					var mousePos:FlxPoint = null;
					if(!controls.controllerMode)
						mousePos = FlxG.mouse.getViewPosition(camHUD);
					else
						mousePos = controllerPointer.getScreenPosition(camHUD);

					var addNum:Int = holdingObjectType ? 2 : 0;
					ClientPrefs.data.comboOffset[addNum + 0] = Math.round((mousePos.x - startMousePos.x) + startComboOffset.x);
					ClientPrefs.data.comboOffset[addNum + 1] = -Math.round((mousePos.y - startMousePos.y) - startComboOffset.y);
					repositionCombo();
				}
			}

			// 拖拽 KeyboardViewer
			if (draggingTarget == "keyboard")
			{
				if(FlxG.mouse.justMoved || analogMoved)
				{
					var mousePos:FlxPoint = null;
					if(!controls.controllerMode)
						mousePos = FlxG.mouse.getViewPosition(camHUD);
					else
						mousePos = controllerPointer.getScreenPosition(camHUD);

					ClientPrefs.data.kbOffsetX = Math.round((mousePos.x - startMousePos.x) + startKbOffset.x);
					ClientPrefs.data.kbOffsetY = Math.round((mousePos.y - startMousePos.y) + startKbOffset.y);
					
					updateKeyboardViewerPosition();
					reloadTexts(); // 更新显示
				}
			}

			// 拖拽 HitErrorBar
			if (draggingTarget == "hiterrorbar")
			{
				if(FlxG.mouse.justMoved || analogMoved)
				{
					var mousePos:FlxPoint = null;
					if(!controls.controllerMode)
						mousePos = FlxG.mouse.getViewPosition(camHUD);
					else
						mousePos = controllerPointer.getScreenPosition(camHUD);

					ClientPrefs.data.hitErrorBarOffsetX = Math.round((mousePos.x - startMousePos.x) + startHitBarOffset.x);
					ClientPrefs.data.hitErrorBarOffsetY = Math.round((mousePos.y - startMousePos.y) + startHitBarOffset.y);
					
					updateHitErrorBarPosition();
					reloadTexts(); // 更新显示
				}
			}

			// 拖拽判定计数器
			if (draggingTarget == "counter" || draggingTarget == "counterTop" || draggingTarget == "counterBottom")
			{
				if(FlxG.mouse.justMoved || analogMoved)
				{
					var mousePos:FlxPoint = null;
					if(!controls.controllerMode)
						mousePos = FlxG.mouse.getViewPosition(camHUD);
					else
						mousePos = controllerPointer.getScreenPosition(camHUD);

					var dx:Int = Math.round((mousePos.x - startMousePos.x) + startCounterOffset.x);
					var dy:Int = Math.round((mousePos.y - startMousePos.y) + startCounterOffset.y);
					switch (draggingTarget)
					{
						case "counterTop":
							ClientPrefs.data.counterSplitTopX = dx;
							ClientPrefs.data.counterSplitTopY = dy;
						case "counterBottom":
							ClientPrefs.data.counterSplitBottomX = dx;
							ClientPrefs.data.counterSplitBottomY = dy;
						default:
							ClientPrefs.data.counterOffsetX = dx;
							ClientPrefs.data.counterOffsetY = dy;
					}
					updateCounterPreviewPosition();
					reloadTexts();
				}
			}

			// 拖拽 Chart Helper 整组（永远居中，这里只改相对中心的偏移）
			if (draggingTarget == "charthelper")
			{
				if(FlxG.mouse.justMoved || analogMoved)
				{
					var mousePos:FlxPoint = null;
					if(!controls.controllerMode)
						mousePos = FlxG.mouse.getViewPosition(camHUD);
					else
						mousePos = controllerPointer.getScreenPosition(camHUD);

					ClientPrefs.data.chartHelperOffsetX = Math.round((mousePos.x - startMousePos.x) + startChartHelperOffset.x);
					ClientPrefs.data.chartHelperOffsetY = Math.round((mousePos.y - startMousePos.y) + startChartHelperOffset.y);

					updateChartHelperPreviewPosition();
					reloadTexts();
				}
			}

			if(controls.RESET)
			{
				// 重置所有偏移量
				for (i in 0...ClientPrefs.data.comboOffset.length)
				{
					ClientPrefs.data.comboOffset[i] = 0;
				}
				ClientPrefs.data.kbOffsetX = 0;
				ClientPrefs.data.kbOffsetY = 0;
				ClientPrefs.data.hitErrorBarOffsetX = -5;
				ClientPrefs.data.hitErrorBarOffsetY = 0;
				ClientPrefs.data.counterOffsetX = 0;
				ClientPrefs.data.counterOffsetY = 0;
				ClientPrefs.data.counterSplitTopX = 0;
				ClientPrefs.data.counterSplitTopY = 0;
				ClientPrefs.data.counterSplitBottomX = 0;
				ClientPrefs.data.counterSplitBottomY = 0;
				ClientPrefs.data.chartHelperOffsetX = 0;
				ClientPrefs.data.chartHelperOffsetY = 0;
				
				repositionCombo();
				updateKeyboardViewerPosition();
				updateHitErrorBarPosition();
				updateCounterPreviewPosition();
				updateChartHelperPreviewPosition();
				reloadTexts();
			}
		}
		else
		{
			// Note Delay 控制
			if(controls.UI_LEFT_P)
			{
				barPercent = Math.max(delayMin, Math.min(ClientPrefs.data.noteOffset - 1, delayMax));
				updateNoteDelay();
				updateDraggableBarPosition();
			}
			else if(controls.UI_RIGHT_P)
			{
				barPercent = Math.max(delayMin, Math.min(ClientPrefs.data.noteOffset + 1, delayMax));
				updateNoteDelay();
				updateDraggableBarPosition();
			}

			var mult:Int = 1;
			if(controls.UI_LEFT || controls.UI_RIGHT)
			{
				holdTime += elapsed;
				if(controls.UI_LEFT) mult = -1;
			}

			if(controls.UI_LEFT_R || controls.UI_RIGHT_R) holdTime = 0;

			if(holdTime > 0.5)
			{
				barPercent += 100 * addNum * elapsed * mult;
				barPercent = Math.max(delayMin, Math.min(barPercent, delayMax));
				updateNoteDelay();
				updateDraggableBarPosition();
			}

			if(controls.RESET)
			{
				holdTime = 0;
				barPercent = 0;
				updateNoteDelay();
				updateDraggableBarPosition();
				clearTestSamples();
			}

			// 延迟测试：跟着节拍敲 SPACE 采样，SHIFT+SPACE 把建议值写进 noteOffset
			// （手柄用 A 采样；模式切换已经让给纯 ENTER，所以 SPACE 空出来了）
			if(FlxG.keys.justPressed.SPACE || FlxG.gamepads.anyJustPressed(A))
			{
				if(FlxG.keys.pressed.SHIFT) applySuggestedOffset();
				else sampleBeat();
			}

			hintMusicBeat();
		}

		// 切换模式 (Combo Offset <-> Note Delay)：键盘只用 ENTER（SPACE 留给延迟测试），手柄仍是 START
		if((!controls.controllerMode && FlxG.keys.justPressed.ENTER) ||
		(controls.controllerMode && FlxG.gamepads.anyJustPressed(START)))
		{
			onComboMenu = !onComboMenu;
			updateMode();
		}

		if(controls.BACK || FlxG.mouse.justPressedRight)
		{
			if(zoomTween != null) zoomTween.cancel();
			if(beatTween != null) beatTween.cancel();

			persistentUpdate = false;
			var optionType:String = ClientPrefs.getOptionType();
			if(optionType == 'new')
			{
				MusicBeatState.switchState(new options.OptionsState());
			}
			else if(optionType == 'ke')
			{
				MusicBeatState.switchState(new options.keoptions.KEOptionsMenu());
			}
			else
			{
				MusicBeatState.switchState(new options.psychoptions.PsychOptionsState());
			}
			if(PsychOptionsState.onPlayState)
			{
				if(ClientPrefs.data.pauseMusic != 'None')
					FlxG.sound.playMusic(Paths.music(Paths.formatToSongPath(ClientPrefs.data.pauseMusic)));
				else
					FlxG.sound.music.volume = 0;
			}
			else FlxG.sound.playMusic(Paths.music('freakyMenu'));
			FlxG.mouse.visible = true;
		}

		Conductor.songPosition = FlxG.sound.music.time;
		super.update(elapsed);
	}

	function updateDraggableBarPosition():Void
	{
		if (timeBar != null && !onComboMenu)
		{
			var percentValue = (barPercent - delayMin) / (delayMax - delayMin);
			timeBar.setPercent(percentValue * 100, true);
		}
	}

	// 更新 KeyboardViewer 位置（公式与 create() 创建处一致：锚点 + 偏移）
	function updateKeyboardViewerPosition():Void
	{
		if (keyboardViewer != null)
		{
			keyboardViewer.x = FlxG.width / 2 + ClientPrefs.data.kbOffsetX;
			keyboardViewer.y = FlxG.height - 150 + ClientPrefs.data.kbOffsetY;
		}
	}

	// 更新 HitErrorBar 位置
	function updateHitErrorBarPosition():Void
	{
		if (hitErrorBar != null)
		{
			hitErrorBar.screenCenter(X);
			hitErrorBar.x += ClientPrefs.data.hitErrorBarOffsetX - 5;
			hitErrorBar.y = FlxG.height * 0.3 + ClientPrefs.data.hitErrorBarOffsetY;
		}
		layoutTestTexts();
	}

	// ================= 延迟测试 =================
	// 判定条已与 PlayState 解耦（playbackRate 由宿主注入），这里把它当"校准示波器"用：
	// 跟着节拍敲一次就投一条竖线，比只给个数字更直观——能看出自己是稳定偏早还是偏晚。

	function createTestTexts():Void
	{
		testInfoText = new FlxText(0, 0, FlxG.width, '', 20);
		testInfoText.antialiasing = ClientPrefs.data.antialiasing;
		testInfoText.setFormat(Paths.font('vcr.ttf'), 20, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		testInfoText.borderSize = 2;
		testInfoText.scrollFactor.set();
		testInfoText.cameras = [camHUD];
		add(testInfoText);

		testHintText = new FlxText(0, 0, FlxG.width, '', 16);
		testHintText.antialiasing = ClientPrefs.data.antialiasing;
		testHintText.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.fromRGB(190, 190, 190), CENTER, OUTLINE, FlxColor.BLACK);
		testHintText.borderSize = 2;
		testHintText.scrollFactor.set();
		testHintText.cameras = [camHUD];
		add(testHintText);

		layoutTestTexts();
		updateTestText();
	}

	function layoutTestTexts():Void
	{
		if (testInfoText == null || testHintText == null) return;
		var barY:Float = (hitErrorBar != null) ? hitErrorBar.y : FlxG.height * 0.3;
		var barH:Float = (hitErrorBar != null) ? hitErrorBar.height : 50;
		testInfoText.y = barY + barH + 12;
		testHintText.y = testInfoText.y + 24;
	}

	function updateTestText():Void
	{
		if (testInfoText == null || testHintText == null) return;

		if (testCount <= 0)
		{
			testInfoText.text = Language.getPhrase('delay_test_empty', 'Tap along with the beat to measure your offset');
			testHintText.text = Language.getPhrase('delay_test_hint', 'Press [SPACE] on each beat - the error shows on the bar');
			return;
		}

		var avgStr:String = (testAvg >= 0 ? '+' : '') + Std.string(Math.round(testAvg));
		testInfoText.text = Language.getPhrase('delay_test_result', 'Samples {1}   Average {2} ms   Suggest {3} ms',
			[Std.string(testCount), avgStr, Std.string(getSuggestedOffset())]);
		testHintText.text = Language.getPhrase('delay_test_apply', 'Press [SHIFT+SPACE] to apply the suggested offset');
	}

	/** 以音乐拍点为准采一次样：早为负、晚为正，和判定条左右方向一致。 */
	function sampleBeat():Void
	{
		if (FlxG.sound.music == null || !FlxG.sound.music.playing) return;

		var crochet:Float = Conductor.crochet;
		if (crochet <= 0) return;

		// 直接读音频播放位置：Conductor.songPosition 要到本帧末尾才同步，会平白差一帧。
		// 基准用音乐本身的拍点，不掺 noteOffset——否则应用建议值后相位也会跟着移，越测越偏。
		var musicTime:Float = FlxG.sound.music.time;
		if (musicTime < 0) return;

		var beatIndex:Int = Math.round(musicTime / crochet);
		if (beatIndex == lastSampleBeat) return; // 同一拍只算一次，防连按刷样本

		var err:Float = musicTime - beatIndex * crochet;
		if (Math.abs(err) > crochet * 0.45) return; // 离拍点太远，当没对上，不污染样本

		lastSampleBeat = beatIndex;
		testCount++;
		testSum += err;
		testAvg = testSum / testCount;

		if (hitErrorBar != null) hitErrorBar.registerHit(err);
		updateTestText();
	}

	function getSuggestedOffset():Int
	{
		var suggest:Int = Math.round(testAvg);
		return Std.int(Math.max(delayMin, Math.min(delayMax, suggest)));
	}

	function applySuggestedOffset():Void
	{
		if (testCount <= 0) return;

		var applied:Int = getSuggestedOffset();
		barPercent = applied;
		updateNoteDelay();
		updateDraggableBarPosition();
		clearTestSamples(applied);
	}

	function clearTestSamples(?appliedTo:Null<Int>):Void
	{
		testSum = 0;
		testCount = 0;
		testAvg = 0;
		lastSampleBeat = -999999;
		if (hitErrorBar != null) hitErrorBar.resetAll();

		if (appliedTo != null && testInfoText != null && testHintText != null)
		{
			testInfoText.text = Language.getPhrase('delay_test_applied', 'Applied: {1} ms', [Std.string(appliedTo)]);
			testHintText.text = Language.getPhrase('delay_test_hint', 'Press [SPACE] on each beat - the error shows on the bar');
		}
		else updateTestText();
	}

	var zoomTween:FlxTween;
	var lastBeatHit:Int = -1;
	override public function beatHit()
	{
		super.beatHit();

		if(lastBeatHit == curBeat)
		{
			return;
		}

		if(curBeat % 2 == 0)
		{
			boyfriend.dance();
			gf.dance();
		}
		
		if(curBeat % 4 == 2)
		{
			FlxG.camera.zoom = 1.15;

			if(zoomTween != null) zoomTween.cancel();
			zoomTween = FlxTween.tween(FlxG.camera, {zoom: 1}, 1, {ease: FlxEase.circOut, onComplete: function(twn:FlxTween)
				{
					zoomTween = null;
				}
			});

			// "节拍！"提示已挪到 hintMusicBeat()：它必须和音乐本身的拍点对齐，
			// 否则 noteOffset 一改，提示相位就跟着移，测出来的值会自我误导。
		}

		lastBeatHit = curBeat;
	}

	var lastHintBeat:Int = -999999;

	/** 测试模式的视觉节拍提示：跟音乐本身的拍点走，不受 noteOffset 平移影响。 */
	function hintMusicBeat():Void
	{
		if (beatText == null || FlxG.sound.music == null || !FlxG.sound.music.playing) return;

		var crochet:Float = Conductor.crochet;
		if (crochet <= 0) return;

		var musicTime:Float = FlxG.sound.music.time;
		var beat:Int = Math.floor(musicTime / crochet + 0.01); // 0.01 拍容差，防浮点抖动
		if (beat == lastHintBeat) return;
		lastHintBeat = beat;

		if (beat % 4 != 2) return;

		beatText.alpha = 1;
		beatText.y = 320;
		beatText.velocity.y = -150;
		if (beatTween != null) beatTween.cancel();
		beatTween = FlxTween.tween(beatText, {alpha: 0}, 1, {ease: FlxEase.sineIn, onComplete: function(twn:FlxTween)
			{
				beatTween = null;
			}
		});
	}

	function repositionCombo()
	{
		rating.screenCenter();
		rating.x = coolText.x - 40 + ClientPrefs.data.comboOffset[0];
		rating.y -= 60 + ClientPrefs.data.comboOffset[1];

		comboNums.screenCenter();
		comboNums.x = coolText.x - 90 + ClientPrefs.data.comboOffset[2];
		comboNums.y += 80 - ClientPrefs.data.comboOffset[3];
		reloadTexts();
	}

	function createTexts()
	{
		// 6 行固定（rating / numbers / 键盘 / 判定条 / 计数器位置 / Counter 或 Split Top）+ 1 行 Chart Helper
		// （split 下多一行 Split Bottom，正好 8 行）
		for (i in 0...8)
		{
			var text:FlxText = new FlxText(10, 48 + (i * 26), 0, '', 24);
			text.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
			text.scrollFactor.set();
			text.borderSize = 2;
			dumbTexts.add(text);
			text.cameras = [camHUD];
		}
	}

	function reloadTexts()
	{
		var lines:Array<String> = [];
		lines.push(Language.getPhrase('combo_rating_offset', 'Rating Offset:') + ' [' + ClientPrefs.data.comboOffset[0] + ', ' + ClientPrefs.data.comboOffset[1] + ']');
		lines.push(Language.getPhrase('combo_numbers_offset', 'Numbers Offset:') + ' [' + ClientPrefs.data.comboOffset[2] + ', ' + ClientPrefs.data.comboOffset[3] + ']');
		lines.push(Language.getPhrase('keyboard_preview_offset', 'Keyboard Offset:') + ' [' + ClientPrefs.data.kbOffsetX + ', ' + ClientPrefs.data.kbOffsetY + ']');
		lines.push(Language.getPhrase('hiterrorbar_preview_offset', 'Hit Error Bar Offset:') + ' [' + ClientPrefs.data.hitErrorBarOffsetX + ', ' + ClientPrefs.data.hitErrorBarOffsetY + ']');
		lines.push(Language.getPhrase('counter_preview_position', 'Counter Position:') + ' ' + ClientPrefs.data.counterPos.toUpperCase());
		if (ClientPrefs.data.counterPos == JudgementCounter.POS_SPLIT)
		{
			lines.push(Language.getPhrase('counter_preview_split_top', 'Split Top:') + ' [' + ClientPrefs.data.counterSplitTopX + ', ' + ClientPrefs.data.counterSplitTopY + ']');
			lines.push(Language.getPhrase('counter_preview_split_bottom', 'Split Bottom:') + ' [' + ClientPrefs.data.counterSplitBottomX + ', ' + ClientPrefs.data.counterSplitBottomY + ']');
		}
		else
		{
			lines.push(Language.getPhrase('counter_preview_offset', 'Counter Offset:') + ' [' + ClientPrefs.data.counterOffsetX + ', ' + ClientPrefs.data.counterOffsetY + ']');
		}
		lines.push(Language.getPhrase('chart_helper_preview_offset', 'Chart Helper Offset:') + ' [' + ClientPrefs.data.chartHelperOffsetX + ', ' + ClientPrefs.data.chartHelperOffsetY + ']');

		for (i in 0...dumbTexts.length)
		{
			var text:FlxText = dumbTexts.members[i];
			var hasLine:Bool = i < lines.length;
			text.visible = hasLine;
			text.text = hasLine ? lines[i] : '';
		}
	}

	/** 按当前 counterPos 摆出计数器预览；标签与配色与游戏内完全同源。 */
	function createCounterPreview()
	{
		var mode:String = ClientPrefs.data.counterPos;
		var baseColor:FlxColor = FlxColor.fromRGB(boyfriend.healthColorArray[0], boyfriend.healthColorArray[1], boyfriend.healthColorArray[2]);

		for (spec in JudgementCounter.specs())
		{
			if (!JudgementCounter.isRowVisible(spec.key, mode)) continue;

			var text:FlxText = new FlxText(0, 0, JudgementCounter.TEXT_WIDTH, JudgementCounter.format(mode, spec.label, sampleValue(spec.key), sampleTotal(spec.key)), JudgementCounter.TEXT_SIZE);
			text.setFormat(Paths.font("vcr.ttf"), JudgementCounter.TEXT_SIZE,
				JudgementCounter.isBaseColored(spec.key) ? baseColor : spec.color, LEFT, OUTLINE, FlxColor.BLACK);
			text.antialiasing = ClientPrefs.data.antialiasing;
			text.scrollFactor.set();
			text.borderSize = 2;
			text.cameras = [camHUD];
			add(text);
			counterPreview.push({text: text, block: spec.block});
		}

		updateCounterPreviewPosition();
	}

	function sampleValue(key:String):Int
	{
		return switch (key)
		{
			case 'tnh': 1024;
			case 'hc': 256;
			case 'cb': 128;
			case 'marv': 42;
			case 'sick': 96;
			case 'good': 12;
			case 'bad': 3;
			case 'shit': 1;
			default: 4;
		}
	}

	function sampleTotal(key:String):Null<Int>
	{
		return key == 'tnh' ? 2048 : null;
	}

	function updateCounterPreviewPosition():Void
	{
		JudgementCounter.layout(ClientPrefs.data.counterPos, counterPreview, true);
	}

	/** 命中判定按整块文本框算（居中/右对齐时文字只占框内一部分）。 */
	function inCounterBlock(block:String, px:Float, py:Float):Bool
	{
		for (item in counterPreview)
		{
			if (block != '' && item.block != block) continue;
			var text:FlxText = item.text;
			// 用 width 而不是 fieldWidth：split 横向排版下是 autoSize，fieldWidth 恒为 0
			if (px >= text.x && px <= text.x + text.width && py >= text.y && py <= text.y + text.height) return true;
		}
		return false;
	}

	/** NPS / BPM / Section / Step 四行预览，布局与游戏内同源（ChartHelper.layout）。 */
	function createChartHelperPreview():Void
	{
		chartHelperPreview = new ChartHelper(null, true);
		for (row in chartHelperPreview.rows)
		{
			row.text.cameras = [camHUD];
			add(row.text);
		}
		updateChartHelperPreviewPosition();
	}

	function updateChartHelperPreviewPosition():Void
	{
		if (chartHelperPreview == null) return;
		ChartHelper.layout(chartHelperPreview.rows, true);
	}

	function inChartHelperBlock(px:Float, py:Float):Bool
	{
		if (chartHelperPreview == null) return false;
		for (row in chartHelperPreview.rows)
		{
			var text:FlxText = row.text;
			if (!text.visible) continue;
			if (px >= text.x && px <= text.x + text.width && py >= text.y && py <= text.y + text.height) return true;
		}
		return false;
	}

	function updateNoteDelay()
	{
		ClientPrefs.data.noteOffset = Math.round(barPercent);
		timeTxt.text = Language.getPhrase('delay_current_offset', 'Current offset: {1} ms', [Math.floor(barPercent)]);
	}

	function updateMode()
	{
		// Combo 元素
		rating.visible = onComboMenu;
		comboNums.visible = onComboMenu;
		dumbTexts.visible = onComboMenu;
		
		// Note Delay 元素
		timeBar.visible = !onComboMenu;
		timeBar.draggable = !onComboMenu; // 双保险，避免隐藏状态下被鼠标误拖
		timeTxt.visible = !onComboMenu;
		if (timeBar.valueText != null)
			timeBar.valueText.visible = !onComboMenu;
		beatText.visible = !onComboMenu;

		// KeyboardViewer 只在 Combo Offset 模式下可见；判定条两个模式都要用（Note 模式拿它做延迟测试）
		if (keyboardViewer != null)
			keyboardViewer.visible = onComboMenu;
		if (hitErrorBar != null)
			hitErrorBar.visible = true;
		if (testInfoText != null)
			testInfoText.visible = !onComboMenu;
		if (testHintText != null)
			testHintText.visible = !onComboMenu;
		for (item in counterPreview)
			item.text.visible = onComboMenu;
		if (chartHelperPreview != null)
		{
			if (onComboMenu) chartHelperPreview.refresh();
			else for (row in chartHelperPreview.rows) row.text.visible = false;
		}

		controllerPointer.visible = false;
		FlxG.mouse.visible = true;
		if(onComboMenu)
		{
			FlxG.mouse.visible = !controls.controllerMode;
			controllerPointer.visible = controls.controllerMode;
		}
		else
		{
			FlxG.mouse.visible = true;
		}

		var str:String;
		var str2:String;
		if(onComboMenu)
			str = Language.getPhrase('combo_offset', 'Combo Offset');
		else
			str = Language.getPhrase('note_delay', 'Note/Beat Delay');

		if(!controls.controllerMode)
			str2 = Language.getPhrase('switch_on_accept', '(Press ENTER to Switch)');
		else
			str2 = Language.getPhrase('switch_on_start', '(Press Start to Switch)');

		changeModeText.text = '< ' + str.toUpperCase() + ' ' + str2.toUpperCase() + ' >';
	}
}