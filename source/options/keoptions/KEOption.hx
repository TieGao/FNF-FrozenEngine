package options.keoptions;

import backend.Language;
import options.groupData.GraphicsData;

import flixel.FlxG;
import flixel.util.FlxColor;

class KEOption implements options.objects.backend.IStringValueSource
{
	public function new()
	{
		display = updateDisplay();
	}

	private var description:String = "";
	private var display:String;
	private var acceptValues:Bool = false;

	public static var valuechanged:Bool = false;
	public var acceptType:Bool = false;
	public var waitingType:Bool = false;

	// 改进的长按支持
	public var holdTime:Float = 0;
	public var holdValue:Float = 0;
	public var isHolding:Bool = false;
	
	// 直接KEOption属性
	public var name:String = "";
	/** 显式翻译键；留空时用 name。与 options.Option 的 _translationKey 同义 */
	public var translationKey:String = "";
	public var variable:String = "";
	public var type:String = "bool";
	public var value:Dynamic = null;
	public var defaultValue:Dynamic = null;
	public var minValue:Float = 0;
	public var maxValue:Float = 100;
	public var changeValue:Float = 1;
	public var scrollSpeed:Float = 50; // 长按滚动速度
	
	// 新增：字符串选项支持
	public var options:Array<String> = []; // 字符串选项列表
	public var curOption:Int = 0; // 当前选择的选项索引

	// 新增：颜色类型支持（简单调色板与十六进制显示）
	public static var COLOR_PALETTE:Array<Int> = [
		FlxColor.WHITE,
		FlxColor.GRAY,
		FlxColor.BLACK,
		FlxColor.GREEN,
		FlxColor.LIME,
		FlxColor.YELLOW,
		FlxColor.ORANGE,
		FlxColor.RED,
		FlxColor.PURPLE,
		FlxColor.BLUE,
		FlxColor.BROWN,
		FlxColor.PINK,
		FlxColor.MAGENTA,
		FlxColor.CYAN
	];

	// 与上面调色板对应的简短名称，用于在菜单中显示
	public static var COLOR_NAMES:Array<String> = [
		"WHITE",
		"GRAY",
		"BLACK",
		"GREEN",
		"LIME",
		"YELLOW",
		"ORANGE",
		"RED",
		"PURPLE",
		"BLUE",
		"BROWN",
		"PINK",
		"MAGENTA",
		"CYAN"
	];

	private static var HEX_CHARS:Array<String> = ["0","1","2","3","4","5","6","7","8","9","A","B","C","D","E","F"];

	private static function byteToHex(b:Int):String {
		var hi = (b >> 4) & 0xF;
		var lo = b & 0xF;
		return HEX_CHARS[hi] + HEX_CHARS[lo];
	}

	private static function intToHex(c:Int):String {
		var rgb = c & 0xFFFFFF;
		var r = (rgb >> 16) & 0xFF;
		var g = (rgb >> 8) & 0xFF;
		var b = rgb & 0xFF;
		return "#" + byteToHex(r) + byteToHex(g) + byteToHex(b);
	}

	private static function colorName(c:Int):String {
		for (i in 0...COLOR_PALETTE.length) {
			if (COLOR_PALETTE[i] == c) return COLOR_NAMES[i];
		}
		// fallback: try FlxColor lookup by converting to web string and uppercase
		return FlxColor.fromInt(c).toWebString().toUpperCase();
	}

	// 警告功能相关
	public var hasWarning:Bool = false;
	public var warningMessage:String = "";
	public var warningCallback:Void->Void = null;
	public var confirmCallback:Void->Void = null;

	// 长按保护相关变量
	public var lastPressTime:Float = 0; // 上次按下时间
	public var pressCooldown:Float = 0.3; // 按键冷却时间（秒）
	
	// 长按相关变量 - 改进版
	private var initialDelay:Float = 0.5; // 初始延迟时间（秒）
	private var repeatDelay:Float = 0.05;  // 重复间隔时间（秒） - 更快的响应
	private var lastActionTime:Float = 0; // 上次执行操作的时间
	private var wasLeftPressed:Bool = false;
	private var wasRightPressed:Bool = false;
	
	// 防二次点击保护
	public var clickProtected:Bool = false;
	public var clickProtectionTime:Float = 0.2; // 点击保护时间
	
	// 二级分组属性：点击后由 KEOptionsMenu 在主界面内展开子列表（首行 BACK | 子标题），
	// 不再打开独立 substate（KESubMenu 已删）。
	public var hasSubMenu:Bool = false;
	public var subMenuOptions:Array<KEOption> = [];
	public var subMenuTitle:String = "";
	public var subMenuDescription:String = "";

	/** type == "action" 时的自定义动作：非空则 press() 直接调它，跳过按 name 的 switch */
	public var onAction:Void->Void = null;

	public final function getDisplay():String
	{
		return display;
	}

	// 清洗用于翻译查找的键：移除符号，合并空格并小写化
	inline static private function cleanForLookup(s:String):String
	{
		if (s == null) return "";
		#if TRANSLATIONS_ALLOWED
		var strip = ~/[^a-zA-Z0-9\s]/g;
		var out = strip.replace(s, '');
		var spaces = ~/\s+/g;
		out = spaces.replace(out, ' ');
		return out.toLowerCase().trim();
		#else
		return s.toLowerCase().trim();
		#end
	}

	// 统一键查找：先查 setting_<key>（和 options.Option 同款），再退回裸键
	// （分类标题、子菜单标题这类非选项字符串只存在于裸名家族）
	static private function resolveTranslation(key:String, defaultVal:String):String {
		var unified:String = Language.getPhrase('setting_$key', '');
		if (unified != '') {
			return unified;
		}
		var t:String = Language.getPhrase(key, defaultVal);
		if (t != defaultVal) {
			return t;
		}
		var cleaned:String = cleanForLookup(key);
		if (cleaned != key) {
			var t2:String = Language.getPhrase(cleaned, defaultVal);
			if (t2 != defaultVal) {
				return t2;
			}
		}
		return defaultVal;
	}

	public final function getAccept():Bool
	{
		return acceptValues;
	}

	public final function getDescription():String
	{
		// 统一键：description_<key>（和 options.Option 同款）
		var unified:String = Language.getPhrase('description_${getTranslationKey()}', '');
		if (unified != '') return unified;

		if(description != "") return resolveTranslation(description, description);
		
		// 如果是二级菜单项，返回子菜单描述
		if (hasSubMenu && subMenuDescription != "") {
			return resolveTranslation(subMenuDescription, subMenuDescription);
		}
		
		// Try to fetch a translation keyed by the option name + " desc" (try original then cleaned)
		var nameDescKey:String = name + " desc";
		var maybeDesc:String = resolveTranslation(nameDescKey, nameDescKey);
		if(maybeDesc != nameDescKey) return maybeDesc;

		// Fallback to a generic localized string
		return resolveTranslation("no description available", "No description available.");
	}

	/** IStringValueSource 契约：返回**裸值**（bool → "on"/"off"，string → 当前字符串，color → FlxColor Int）。展示文本走 getOptionText / updateDisplay */
	public function getValue():Dynamic
	{
		if (type == "bool") return value ? "on" : "off";
		return value;
	}

	/** IStringValueSource 契约：裸值 → 展示文本（含 setting_<key>-<值> 翻译与 hitsound 前缀剥离） */
	public function getOptionText(raw:Dynamic):String
	{
		var s:String = (raw == null) ? "" : Std.string(raw);
		if (variable == "hitsound" && s.startsWith("hitsounds/"))
			s = s.substring("hitsounds/".length);
		return resolveOptionValue(s);
	}

	/** IStringValueSource 契约：写裸值 + 同步 curOption，不落盘（落盘由 saveCurrentValue 负责） */
	public function setValue(raw:Dynamic):Void
	{
		if (type == "bool")
		{
			// 下拉栏传回 "on"/"off"（也可能直接传 Bool）
			value = (raw == true || raw == "on" || raw == 1);
			curOption = value ? 0 : 1;
		}
		else if (type == "string" && options.length > 0)
		{
			var s:String = Std.string(raw);
			curOption = options.indexOf(s);
			if (curOption < 0) curOption = 0;
			value = options[curOption];
		}
		else if (type == "color")
		{
			if (Std.isOfType(raw, String))
			{
				var idx:Int = COLOR_NAMES.indexOf(Std.string(raw));
				if (idx < 0) idx = 0;
				curOption = idx;
				value = COLOR_PALETTE[idx];
			}
			else
			{
				value = raw;
				curOption = 0;
				for (i in 0...COLOR_PALETTE.length)
					if (COLOR_PALETTE[i] == value) { curOption = i; break; }
			}
		}
		else
		{
			value = raw;
		}
		display = updateDisplay();
	}

	/** IStringValueSource 契约：改值后的即时生效副作用 */
	public function change():Void
	{
		applyImmediateChanges();
	}

	/** 行左侧的选项名（含翻译），KEOptionsMenu 行组件用 */
	public function getDisplayName():String
	{
		return resolveTranslation(getTranslationKey(), name);
	}

	/** description 是私有字段；主界面内确认子视图的 YES 行用这个注入警告文案 */
	public function setDescription(d:String):Void
	{
		description = (d == null) ? "" : d;
	}

	public function onType(text:String)
	{
		// 用于键位绑定输入
	}

	// 检查是否可以执行操作（防二次点击）
	private function canPress():Bool
	{
		var currentTime = Date.now().getTime();
		var timeSinceLastPress = (currentTime - lastPressTime) / 1000;
		
		if (timeSinceLastPress < pressCooldown && clickProtected) {
			return false;
		}
		
		lastPressTime = currentTime;
		return true;
	}

	public function press():Bool
	{
		if (!canPress()) return false;

		if(type == "bool") {
			value = !value;
			curOption = value ? 0 : 1; // options = ["on","off"]，与下拉栏同步
			saveValue();
			return true;
		}
		else if(type == "action") {
			// 自定义动作（主界面内确认子视图的 YES 行走这里）
			if (onAction != null) {
				onAction();
				return true;
			}
			// 处理特殊动作
			switch(name) {
				case "Open Note Colors":
					KEOptionsMenu.instance.openSubState(new options.psychoptions.NotesColorSubState());
					return false;
				case "Open Note HSV Colors":
					KEOptionsMenu.instance.openSubState(new options.psychoptions.NotesHSVSubState());
					return false;
				case "Open Controls":
					KEOptionsMenu.instance.openSubState(new options.psychoptions.ControlsSubState());
					return false;
				case "Open EZ KeyBinds":
					KEOptionsMenu.instance.openSubState(new KEKeyBindMenu());
					return false;
				case "Open EK Controls":
					KEOptionsMenu.instance.openSubState(new options.psychoptions.ExtraKeybindSubState());
					return false;
				case "Open Extra Settings":
					KEOptionsMenu.instance.openSubState(new KEExtraSettingsSubState());
					return false;
				case "Adjust Delay and Combo":
					MusicBeatState.switchState(new options.NoteOffsetState());
					return false;
				case "About":
					KEOptionsMenu.instance.openSubState(new substates.AboutSubState());
					return false;
				case "Crash Test":
					backend.BlueScreenCrashHandler.simulateNullCrash();
					return false;
				case "Check Now":
					backend.UpdateChecker.check(function(result) backend.UpdateNotifier.present(result, true), true);
					return false;
			}
			return true;
		}
		else if(type == "keybind") {
			waitingType = true;
			return true;
		}
		// string/color：交互移交右侧 StringSelect（弹层/点击），press 不再开子界面
		// confirm：由 KEOptionsMenu 进入主界面内的确认子视图（BACK + YES）
		return false;
	}

	// 执行警告确认后的操作
	public function executeWarningAction():Void
	{
		if (!canPress()) return;

		FlxG.sound.play(Paths.sound('confirmMenu'));

		if (warningCallback != null) {
			warningCallback();
			return;
		}

		switch(name) {
			case "Reset KeyBinds":
				ClientPrefs.resetKeys();
				ClientPrefs.saveSettings();
				return;
			case "Reset Settings":
				ClientPrefs.data = ClientPrefs.defaultData;
				ClientPrefs.saveSettings();
				ClientPrefs.loadPrefs();
				return;
			case "Reset Scores":
				#if desktop
				// 重置分数逻辑
				#end
				return;
		}
	}

	// 设置警告
	public function setWarning(message:String, ?callback:Void->Void):KEOption
	{
		this.hasWarning = true;
		this.warningMessage = message;
		if (callback != null) {
			this.warningCallback = callback;
		}
		return this;
	}

	// 获取警告信息
	public function getWarning():String
	{
		return warningMessage;
	}

	// 检查是否有警告
	public function hasWarningCheck():Bool
	{
		return hasWarning;
	}

	// 长按更新逻辑 - 只处理左右键
	public function updateHold(elapsed:Float, leftPressed:Bool, rightPressed:Bool):Bool
	{
		var currentTime = Date.now().getTime();
		
		// 检查是否是新的按键按下
		var leftJustPressed = leftPressed && !wasLeftPressed;
		var rightJustPressed = rightPressed && !wasRightPressed;
		
		// 如果刚刚按下按键，重置计时器并立即执行一次操作
		if ((leftJustPressed || rightJustPressed) && (type == "int" || type == "float" || type == "string")) 
		{
			holdTime = 0;
			lastActionTime = currentTime;
			
			// 立即执行一次操作
			if (leftJustPressed) {
				left();
			} else if (rightJustPressed) {
				right();
			}
			
			// 播放音效（音量较低）
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
			
			wasLeftPressed = leftPressed;
			wasRightPressed = rightPressed;
			return true;
		}
		
		// 持续按住时的处理
		if ((leftPressed || rightPressed) && (type == "int" || type == "float" || type == "string")) 
		{
			holdTime += elapsed;
			
			// 检查是否应该执行操作
			var shouldAct = false;
			var delay = (holdTime > initialDelay) ? repeatDelay : initialDelay;
			
			if (holdTime > initialDelay && (currentTime - lastActionTime) > (delay * 1000)) 
			{
				shouldAct = true;
				lastActionTime = currentTime;
			}
			
			if (shouldAct && canPress()) 
			{
				if (leftPressed) {
					left();
				} else if (rightPressed) {
					right();
				}
				// 连续滚动时使用更低的音量
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.3);
				
				wasLeftPressed = leftPressed;
				wasRightPressed = rightPressed;
				return true;
			}
		}
		else 
		{
			// 释放按键时重置状态
			if (holdTime > 0) {
				holdTime = 0;
				lastActionTime = 0;
			}
		}
		
		wasLeftPressed = leftPressed;
		wasRightPressed = rightPressed;
		return false;
	}

	public function startHold()
	{
		if (type == "int" || type == "float") {
			holdValue = Std.parseFloat(Std.string(value));
			isHolding = true;
			holdTime = 0;
			lastActionTime = Date.now().getTime();
		}
	}

	public function stopHold()
	{
		holdTime = 0;
		isHolding = false;
		lastActionTime = 0;
		clickProtected = true;
		
		// 设置短暂的点击保护时间
		new flixel.util.FlxTimer().start(clickProtectionTime, function(tmr:flixel.util.FlxTimer) {
			clickProtected = false;
		});
	}

	/** 统一翻译键：未显式指定时用 name */
	inline public function getTranslationKey():String
	{
		return (translationKey != null && translationKey != "") ? translationKey : name;
	}

	/** STRING 选项的显示值：先查 setting_<key>-<值>（和 options.Option 同款），再退回裸键 */
	inline private function resolveOptionValue(raw:String):String
	{
		var unified:String = Language.getPhrase('setting_${getTranslationKey()}-$raw', '');
		if (unified != '') return unified;
		return resolveTranslation(raw, raw);
	}

	public function updateDisplay():String
	{
		var displayName = resolveTranslation(getTranslationKey(), name);
		
		// 如果是二级菜单项，添加箭头标识
		if (hasSubMenu) {
			if (hasWarning) {
				return "> " + displayName + " → [!]";
			}
			return "> " + displayName + " →";
		}
		
		switch(type) {
		case "color":
			var ci:Int = (value == null) ? 0 : (cast value);
			return displayName + ": < " + colorName(ci) + " >";
			
			case "bool":
				return displayName + ": < " + (value ? Language.getPhrase("on", "on") : Language.getPhrase("off", "off")) + " >";
			case "int", "float":
				return displayName + ": < " + value + " >";
			case "string":
				// 如果有选项列表，显示当前选项（需要本地化选项文本）
				if (options.length > 0) {
					var optName = options[curOption];
					if (variable == "hitsound" && optName.startsWith("hitsounds/"))
						optName = optName.substring("hitsounds/".length);
					optName = resolveOptionValue(optName);
					return displayName + ": < " + optName + " >";
				}
				return displayName + ": < " + resolveOptionValue(Std.string(value)) + " >";
			case "action":
				// 对于有警告的操作，添加警告标识
				if (hasWarning) {
					return "> " + displayName + " [!] <";
				}
				return "> " + displayName + " <";
			case "confirm":
                return "> " + displayName + " <";
			default:
				return displayName + ": < " + value + " >";
		}
	}

	public function left():Bool
	{
		if (!canPress()) return false;
		
		switch(type) {
			case "color":
				var pal = COLOR_PALETTE;
				var cur:Int = -1;
				for (i in 0...pal.length) if (pal[i] == value) { cur = i; break; }
				if (cur == -1) cur = 0;
				cur--;
				if (cur < 0) cur = pal.length - 1;
				value = pal[cur];
				saveValue();
				return true;
			case "bool":
				value = !value;
				curOption = value ? 0 : 1;
				saveValue();
				return true;
			case "int", "float":
				var newValue:Float = Std.parseFloat(Std.string(value)) - changeValue;
				if(newValue < minValue) newValue = minValue;
				value = (type == "int") ? Math.round(newValue) : newValue;
				saveValue();
				return true;
			case "string":
				// 参考Psych Engine的逻辑：左右键切换字符串选项
				if (options.length > 0) {
					curOption--;
					if (curOption < 0) curOption = options.length - 1;
					value = options[curOption];
					saveValue();
					return true;
				}
				return false;
		}
		return false;
	}

	public function right():Bool
	{
		if (!canPress()) return false;
		
		switch(type) {
			case "color":
				var pal = COLOR_PALETTE;
				var cur:Int = -1;
				for (i in 0...pal.length) if (pal[i] == value) { cur = i; break; }
				if (cur == -1) cur = 0;
				cur++;
				if (cur >= pal.length) cur = 0;
				value = pal[cur];
				saveValue();
				return true;
			case "bool":
				value = !value;
				curOption = value ? 0 : 1;
				saveValue();
				return true;
			case "int", "float":
				var newValue:Float = Std.parseFloat(Std.string(value)) + changeValue;
				if(newValue > maxValue) newValue = maxValue;
				value = (type == "int") ? Math.round(newValue) : newValue;
				saveValue();
				return true;
			case "string":
				// 参考Psych Engine的逻辑：左右键切换字符串选项
				if (options.length > 0) {
					curOption++;
					if (curOption >= options.length) curOption = 0;
					value = options[curOption];
					saveValue();
					return true;
				}
				return false;
		}
		return false;
	}

	private function saveValue()
	{
		if(variable != "") {
			Reflect.setProperty(ClientPrefs.data, variable, value);
			
			// 只在值实际改变时保存
			static var lastSaveTime:Float = 0;
			var currentTime = Date.now().getTime();
			if (currentTime - lastSaveTime > 200) { // 每200ms最多保存一次
				ClientPrefs.saveSettings();
				lastSaveTime = currentTime;
			}
			
			applyImmediateChanges();
		}
	}

	public function saveCurrentValue():Void
	{
		saveValue();
	}

	private function applyImmediateChanges()
	{
		switch(variable) {
		case "framerate", "updaterate", "unlimitedFPS", "fpsRework", "devideDrawAndUpdate", "vsync":
			// 所有帧率相关开关统一走 lime 帧调度入口（unlimitedFPS = FrameProfile.UNCAPPED）
			ClientPrefs.applyFrameTiming();
		case "showFPS":
				if(Main.fpsVar != null)
					Main.fpsVar.visible = ClientPrefs.data.showFPS;
			case "autoPause":
				FlxG.autoPause = ClientPrefs.data.autoPause;
			case "language":
				// 当语言选项更改时，保存并触发语言重载以便立即生效
				ClientPrefs.saveSettings();
				backend.Language.reloadPhrases();
			case "sessionLogMax":
				// 保留上限改动立即清理旧日志档案
				debug.LogFile.trimArchives();
			case "renderResolution":
				// string 标签走 Main 的 Dynamic 入口（兼容旧 Int 存档）；DPI 模式不重调物理窗口
				#if (cpp || hl)
				Main.applyRenderResolution(ClientPrefs.data.renderResolution, ClientPrefs.data.wideScreen, !ClientPrefs.data.useDpiSettings);
				#end
			case "wideScreen":
				// 宽屏切换：分辨率标签列表换血，掉列表的标签回落到第一档，再整体重应用
				updateStringOptions(GraphicsData.getResolutionLabels());
				#if (cpp || hl)
				Main.applyRenderResolution(ClientPrefs.data.renderResolution, ClientPrefs.data.wideScreen, !ClientPrefs.data.useDpiSettings);
				#end
			case "keyboardBGColor", "keyboardEdgeColor", "keyboardRainColor", "keyboardTextColor":
				// 颜色按目标拆开（主体 / 边缘 / 键雨 / 文字），统一交给 KeyboardViewer 自己刷，
				// 别再对 members 无脑 color = col —— 会把按压高亮层和按键文字一起染掉。
				objects.KeyboardViewer.refreshAll();
			// 移除了对noteSkin和splashSkin的即时预览代码
		}
	}

	// 静态构造函数 - 支持警告参数
	public static function create(name:String, description:String, variable:String, type:String = "bool", defaultValue:Dynamic = null, minValue:Float = 0, maxValue:Float = 100, changeValue:Float = 1, scrollSpeed:Float = 50, hasWarning:Bool = false, warningMessage:String = "", ?translation:String = null):KEOption
	{
		var option = new KEOption();
		option.name = name;
		if (translation != null) option.translationKey = translation;
		option.description = description;
		option.variable = variable;
		option.type = type;
		option.minValue = minValue;
		option.maxValue = maxValue;
		option.changeValue = changeValue;
		option.scrollSpeed = scrollSpeed;
		option.hasWarning = hasWarning;
		option.warningMessage = warningMessage;
		
		// 从ClientPrefs获取当前值
		if(variable != "") {
			option.value = Reflect.getProperty(ClientPrefs.data, variable);
			#if debug
			if (type == "string") trace('[$name] ClientPrefs value: "${option.value}"');
			#end
			
			// 如果值为空，使用默认值
			if (option.value == null || option.value == "") {
				#if debug
				trace('[$name] Value is empty, using default');
				#end
				if (defaultValue != null && !Std.isOfType(defaultValue, Array)) {
					// 对于非数组的默认值
					option.value = defaultValue;
				}
			}
		}
		
		// 设置字符串选项的当前索引
		if (type == "string" && Std.isOfType(defaultValue, Array)) {
			option.options = cast defaultValue;
			
			#if debug
			trace('[$name] String array option with ${option.options.length} items');
			for (i in 0...option.options.length) {
				trace('  [$i] ${option.options[i]}');
			}
			#end
			
			// 确保选项列表不为空
			if (option.options.length == 0) {
				#if debug
				trace('[$name] WARNING: Options array is empty!');
				#end
				option.value = "";
				option.curOption = -1;
			} else {
				// 查找当前值在选项列表中的位置
				var found = false;
				if (option.value != null && option.value != "") {
					for (i in 0...option.options.length) {
						if (option.options[i] == option.value) {
							option.curOption = i;
							found = true;
							#if debug
							trace('[$name] Found value "${option.value}" at index $i');
							#end
							break;
						}
					}
				}
				
				// 如果没找到，使用第一个选项
				if (!found) {
					option.curOption = 0;
					option.value = option.options[0];
					#if debug
					trace('[$name] Value not found, using first option: "${option.value}"');
					#end
					
					// 保存到ClientPrefs（如果是新选项）
					if (variable != "" && (option.value != null && option.value != "")) {
						var currentValue = Reflect.getProperty(ClientPrefs.data, variable);
						if (currentValue != option.value) {
							Reflect.setProperty(ClientPrefs.data, variable, option.value);
							#if debug
							trace('[$name] Saving new value to ClientPrefs: "${option.value}"');
							#end
						}
					}
				}
			}
		} else if (type == "string") {
			// 对于没有选项列表的字符串类型（简单字符串）
			#if debug
			trace('[$name] Simple string option (no options array)');
			#end
			option.acceptValues = false; // 简单字符串不能左右切换
		}
		
		// 对于非字符串的数值类型
		if (type == "int" || type == "float") {
			// 确保值在范围内
			if (option.value == null) {
				option.value = defaultValue != null ? defaultValue : minValue;
			}
			var val:Float = Std.parseFloat(Std.string(option.value));
			if (val < minValue) val = minValue;
			if (val > maxValue) val = maxValue;
			option.value = (type == "int") ? Math.round(val) : val;
		}
			// bool 也走下拉栏（BIOS 式统一）：options 固定 ["on","off"]，curOption 与当前值同步
			if (type == "bool") {
				option.options = ["on", "off"];
				option.curOption = (option.value == true) ? 0 : 1;
			}

			// 颜色类型初始化与接受值
			if (type == "color") {
				if (option.value == null) option.value = (defaultValue != null ? defaultValue : FlxColor.WHITE);
				option.acceptValues = true;
				// 调色板名作为下拉项：右侧 StringSelect 弹层按名字列出色板
				option.options = COLOR_NAMES;
				option.curOption = 0;
				for (i in 0...COLOR_PALETTE.length) {
					if (COLOR_PALETTE[i] == option.value) {
						option.curOption = i;
						break;
					}
				}
				if (option.curOption < 0) option.curOption = 0;
				option.value = COLOR_PALETTE[option.curOption];
			} else {
				option.acceptValues = (type == "int" || type == "float" || type == "string" && option.options.length > 0);
			}
		return option;
	}

	// 创建带选项列表的字符串选项的便捷方法
	public static function createStringOption(name:String, description:String, variable:String, options:Array<String>, defaultValue:String = ""):KEOption
	{
		var option = new KEOption();
		option.name = name;
		option.description = description;
		option.variable = variable;
		option.type = "string";
		option.options = options;
		
		// 从ClientPrefs获取当前值
		if(variable != "") {
			option.value = Reflect.getProperty(ClientPrefs.data, variable);
		}
		
		// 设置当前选项索引
		var found = false;
		for (i in 0...options.length) {
			if (options[i] == option.value) {
				option.curOption = i;
				found = true;
				break;
			}
		}
		
		// 如果没找到，使用默认值或第一个选项
		if (!found) {
			if (defaultValue != "" && options.contains(defaultValue)) {
				option.value = defaultValue;
				for (i in 0...options.length) {
					if (options[i] == defaultValue) {
						option.curOption = i;
						break;
					}
				}
			} else if (options.length > 0) {
				option.value = options[0];
				option.curOption = 0;
			}
		}
		
		option.acceptValues = true;
		return option;
	}

	// 创建带警告的重置选项的便捷方法
	public static function createResetOption(name:String, resetType:String):KEOption
	{
		var option:KEOption = null;
		
		switch(resetType) {
			case "keybinds":
				option = create("Reset KeyBinds", "Reset all key bindings to default", "", "confirm");
				option.setWarning("Are you sure you want to reset ALL key bindings to default?\nThis action cannot be undone!");
				
			case "settings":
				option = create("Reset Settings", "Reset all settings to default", "", "confirm");
				option.setWarning("Are you sure you want to reset ALL settings to default?\nThis will reset graphics, gameplay, and other preferences!\nThis action cannot be undone!");
				
			case "scores":
				option = create("Reset Scores", "Clear all high scores and ratings", "", "confirm");
				option.setWarning("Are you sure you want to reset ALL high scores?\nThis will delete all your progress and ratings!\nThis action cannot be undone!");
				
			default:
				option = create(name, "Reset option", "", "confirm");
		}
		
		return option;
	}
	
	// 创建二级分组项：点击后由 KEOptionsMenu 在主界面内展开子列表
	public static function createSubMenu(name:String, description:String, subMenuOptions:Array<KEOption>, title:String = ""):KEOption
	{
		var option = new KEOption();
		option.name = name;
		option.description = description;
		option.type = "action";
		option.hasSubMenu = true;
		option.subMenuOptions = subMenuOptions;
		option.subMenuTitle = title != "" ? title : name;
		option.subMenuDescription = description;

		return option;
	}
	// 更新字符串选项的列表
	public function updateStringOptions(newOptions:Array<String>):Void
	{
		if (type != "string") return;
		
		this.options = newOptions;
		
		// 如果当前值不在新列表中，重置到第一个或默认值
		if (options.length > 0) {
			var found = false;
			for (i in 0...options.length) {
				if (options[i] == value) {
					curOption = i;
					found = true;
					break;
				}
			}
			if (!found) {
				curOption = 0;
				value = options[0];
				// 保存到 ClientPrefs
				if (variable != "") {
					Reflect.setProperty(ClientPrefs.data, variable, value);
				}
			}
		} else {
			curOption = -1;
			value = "";
		}
		
		// 更新显示
		display = updateDisplay();
	}

	// 获取当前选项列表
	public function getOptions():Array<String>
	{
		return options;
	}

}