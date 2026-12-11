# Frozen Engine — HTML5 平台可行性评估

日期：2026-12-10  
结论：**已可用（精简版）**。`lime build html5` 通过，headless 浏览器实跑通过：标题 → 主菜单 →
Freeplay → 载入 Bopeepo → 游玩 → 死亡结算，全程无异常。  
功能边界：只带 `assets/` 里内嵌的原版内容；编辑器 / mods / 自定义谱面 / 内容包 / 回放 / 崩溃落盘
在浏览器目标上整块不参与编译。

---

## 0. 第二轮进展（2026-12-10 下午，按"允许砍功能"执行）

### 0.1 策略：在可达性根部切断，而不是逐行加 `#if sys`

Haxe 只编译从 `-main` 可达的类型。所以"砍功能"的正确做法是**守住入口**，让整棵子树自然掉出编译：

| 功能 | 守住的入口 | 结果 |
|---|---|---|
| 谱面 / 角色 / 舞台 / 周目编辑器 | `PlayState.openChartEditor`/`openCharacterEditor`、`FreeplayState.openChartEditor`、`ToolBar` 的 EDITOR 块、`StoryMenuState`/`OldFreeplayState` 的 Week Editor 回调 | `states/editors/**` 全部不可达（39+16+3+2+1+1 个报错一次性消失） |
| mods 菜单 | `FreeplayState.openModsMenu`、`ModFolderSubstate` 的 MODS MENU 按钮 | `ModsMenuState` 不可达 |
| 自定义谱面 | `FreeplayState.loadCustomChart`、`CustomChartData` 的转换器 import | `CodenameConverter` / `OsuConverter` / `VSlice` / `OsuArchiveExtractor` / `MalodyChart` 不可达 |
| 崩溃落盘 | `BlueScreenCrashHandler.saveReport` 的 `#if sys` | 蓝屏界面保留，只去掉写文件 / 原生弹窗 / `Sys.exit` |

判断宏只用了两个：`#if sys`（"这个平台有没有本地文件系统"，与语言层语义一致，不会漂移）和既有的
`#if MODS_ALLOWED`。**没有新增 `DISK_FS_ALLOWED` / `EDITOR_ALLOWED` 这类功能宏** —— 它们现在只会
是 `sys` 的同义词，多一层别名反而要维护两份真相。

### 0.2 本轮改到的文件

- 入口守卫：`PlayState`、`FreeplayState`、`OldFreeplayState`、`StoryMenuState`、`MainMenuState`、
  `freeplay/ToolBar`、`freeplay/ModFolderSubstate`、`backend/IdleFPSManager`、`objects/Character`
- 能力守卫：`ClientPrefs`（分辨率分支）、`KEOption`、`KEOptionsMenu`、`CoolUtil`、`debug/FPSCounter`、
  `freeplay/SearchSubState`、`shaders/ErrorHandledShader`、`backend/BlueScreenCrashHandler`、
  `backend/SongArtConfig`、`backend/SongMetaConfig`、`backend/CreditsData`、
  `options/psychoptions/LanguageSubState`、`backend/CustomChartData`、`backend/Mods`
- 外部库：`E:/HaxeToolkit/haxe/lib/funkin,vis/git` 的 `SpectralAnalyzer.isPlaying()` 从
  `#if (lime_cffi && ...)` 里挪出来（html5 分支也要用）。**仍未提交到 `IceTheAxe/funkVis`。**

### 0.3 三个只有 js 才会踩的坑

1. **`Reflect.fields(this)` 在 js 上只返回已赋值的自有属性。** `WeekData.new()` 原来用
   `Reflect.fields(this).contains(field)` 做交集拷贝，js 上没初始化的字段（`songs` / `weekBefore` …）
   根本不在结果里 → 整份 week 数据丢失，`weekIsLocked` 崩在 `weekBefore.length`。
   改成逐字段显式赋值。
2. **`FlxG.onMobile` 在静态初始化阶段不可用。** `SaveVariables.controlsAlpha` 的默认值直接读
   `FlxG.onMobile`，而 js 上 `FlxG.html5` 在 `ClientPrefs` 静态初始化时还没建好 → 启动即
   `Cannot read properties of undefined (reading 'onMobile')`。改成延迟安全的 `defaultControlsAlpha()`。
3. **顶层 `import` 和 `@:allow(...)` 都会强制编译目标类型。** `MainMenuState` 的
   `import states.editors.MasterEditorMenu;`（用在 `#if desktop` 里，但 import 在外面）和
   `Character` 的 `@:allow(states.editors.CharacterEditorState)` 各自把整棵编辑器树拉了回来。
   守卫入口时必须连 import / `@:allow` 一起守卫。

另外 `ClientPrefs` 里 `#if (cpp || hl)` 的 `#else` 分支引用 `data.resolution` —— `SaveVariables`
根本没有这个字段，这段从来没编译过，html5 一编译就暴露。已删除。

### 0.4 验证

```
haxe export/release/html5/haxe/release.hxml --no-output   → 0 error
haxe export/release/windows/haxe/release.hxml --no-output → 0 error（桌面未回归）
haxelib run lime build html5 -release                     → bin/FrozenEngine.js 9.0 MB
```

浏览器（Edge headless + CDP，`python -m http.server` 起静态服务）：

| 阶段 | 结果 |
|---|---|
| 加载 → 闪光警告 | 正常 |
| 标题画面 | 正常 |
| 主菜单 | 正常（STORY MODE / FREEPLAY / CREDITS） |
| Freeplay → 载入 Bopeebo | 正常，`PlayState` 建出 stage / gf / dad / bf |
| 游玩 | 正常，音符 / HUD / 血条 / 计时器都在走 |
| 无输入致死 | 正常进 game over 画面，无异常 |

渲染后端与帧率实测：

- 拿到的是 **WebGL 2.0** 上下文，`UNMASKED_RENDERER` = `ANGLE (NVIDIA, NVIDIA GeForce RTX 2060, Direct3D11 vs_5_0 ps_5_0)`，
  即硬件加速，不是 canvas 2D 回退，也不是 SwiftShader 软渲染。
- 默认参数下 headless 里读到的 31 fps **是 headless 自身的帧率上限**：同一浏览器开一张空白页，
  rAF 也只有 32 fps。加 `--disable-frame-rate-limit --disable-gpu-vsync` 后，标题 / Freeplay 的 rAF
  到 113–115 fps，游戏按 `<window fps="60">` 稳在 **60 fps**（游玩画面 FPS 计数也是 60）。
- 所以 html5 的帧率基线是 **60**（Project.xml 的 `window fps`），不是桌面端的 180。

本地起服务：双击 `tools/serve-html5.bat`（或 `node tools/serve-html5.js`），自动开浏览器。
零依赖，自带三件 `python -m http.server` 缺的东西：`.js` 的 MIME 覆盖（Windows 注册表常把它映射成
text/plain）、Range（流式音频拖进度）、`no-store`（重建后不吃旧 JS）。
注意空文件必须单独返回 0 长度 —— `createReadStream({start:0, end:-1})` 会抛 `ERR_OUT_OF_RANGE`
把整个服务带走（`assets/fonts/fonts-go-here.txt` 就是 0 字节）。



### 0.5 浏览器目标上明确不可用的东西

- 编辑器（谱面 / 角色 / 舞台 / 周目 / NoteSplash）、mods、CustomCharts、内容包（`content/` 是运行时磁盘资源）
- 回放读写、崩溃日志落盘、Session 日志、自定义谱面 / 模组目录扫描
- 语言列表只认内嵌的 `zh-CN` / `zh-TW` / `pt-BR`（没有目录枚举，改成按清单探测资源）

### 0.6 下一步

1. 音频延迟校准（`NoteOffsetState`）+ 触屏 / 手柄 / 全屏，这是"能玩"和"能好好玩"的差别。
2. 把 `funkin.vis` 的改动推到 `IceTheAxe/funkVis` 并更新 `setup/windows.bat` 的 commit 号。
3. 若要带内容包，需要给 html5 单独打包 `content/VanillaSongs/*`（体积换功能）。
4. 真实窗口浏览器上复测帧率（headless 有 30fps 合成器上限，测不出真值）；180 fps 基线不适用于 web。

---

## 1. 可行性判断（首轮评估，保留）

| 维度 | 评估 |
|---|---|
| 工具链 | 可用。`haxelib run lime build html5` 能生成 hxml 并进入 Haxe→JS 阶段 |
| 核心引擎（渲染/输入/音频/UI） | 基本可用。`Paths` 早已做 sys/Assets 双分支，大部分资源走编译期清单 |
| 磁盘依赖功能（mods / CustomCharts / Replay / 日志 / 编辑器导入） | **不可用**，HTML5 无 `sys.*`，需要逐个功能决定禁用或改 IndexedDB |
| 第三方原生库 | Discord RPC（仅 cpp）、hxvlc（仅原生）在 HTML5 下必须关掉；funkin.vis 有 1 处 API 不兼容（已修） |
| 总体 | 做一个「精简版 HTML5」（原版内容 + 基础玩法）可行；做「全功能 HTML5」需要给每个磁盘子系统设计浏览器替代方案，工作量大 |

---

## 2. 本轮已完成的改动

### 2.1 `Project.xml` — define 加平台条件
- `DISCORD_ALLOWED` → `if="desktop"`（hxdiscord_rpc 库仅支持 cpp，库源码里有 `#if !cpp #error`）
- `IRIS_DEBUG` → `if="desktop"`（hscript 脚本后端只在 desktop 启用）
- `MULTITHREADED_LOADING` → `if="desktop || mobile"`（HTML5 无 `sys.thread`）

desktop / mobile 的 define 集合完全不变，行为零影响；已用 windows hxml 类型检查确认。

### 2.2 `source/states/LoadingState.hx` — 线程加载降级
原本无条件 `import sys.thread.FixedThreadPool/Thread/Mutex`，HTML5 直接编译失败。
- import 与字段声明加 `#if sys` 守卫
- 新增 `runPreload()` / `lockAssets()` / `unlockAssets()` 内联封装：`#if sys` 走线程池+互斥锁，`#else` 同步执行+空锁
- `_startPool()`、`Sys.sleep`、`Sys.time` 相关调试块全部加 sys 守卫
- `clearInvalidFrom()` 的目录扫描（FileSystem.readDirectory）加 sys 守卫
- 语义：`#if sys` 分支与改动前逐字一致；HTML5 走同步预载

### 2.3 `source/import.hx` — 移除遮蔽源
删除 `#elseif js import js.html.*;`。
根因：这条通配导入把 `js.html.Option/Cache/File/FileSystem` 引进来，遮蔽了引擎同名的
`options.Option`、`backend.Cache`、`sys.io.File`、`sys.FileSystem`，造成一串
「should be js.html.Option」「has no field currentTrackedFrames」这类假错误。
全仓只有 `FPSCounter.hx` 一处用到 DOM 类，且是显式全限定名 `js.html.CanvasElement`，不受影响。

### 2.4 各文件 sys import 加守卫
对无条件 `import sys.*` 的文件统一加 `#if sys`，共约 20 个文件
（AlbumConfig / SongArtConfig / SongMetaConfig / WeekBGConfig / CreditsData / LoadingCover /
LuaScriptPreload / MemoryStats / Mods / Paths / ReplayLauncher / FreeplayState /
LoadReplaySubState / 6 个编辑器 converter/dialog / BlueScreenCrashHandler / Discord / Bread）。
注意：`Paths.hx` 额外显式 `import backend.Cache;` 以对抗同包遮蔽。

### 2.5 少量调用点改写
- `flxanimate/PsychFlxAnimate.hx`、`Paths.hx`：`File.getContent()` → `Paths.assetText()`（跨平台）
- `MemoryStats.dumpReport()`：非 sys 返回 null（报告导出是桌面工具）
- `Bread.crumb()`：非 sys 退化为 trace
- `Mods.directoriesWithFile()`、`ReplayLauncher` 自定义谱面分支：非 sys 短路
- `ReplayLauncher` 路径：`loadChart` 整体在 `#if sys` 内，分支同步守卫

### 2.6 自有 fork 的修复
- `funkin.vis`（IceTheAxe/funkVis, git）：`SpectralAnalyzer.hx` 两处 `audioSource.playing`
  → `isPlaying()`（库里已有该 helper，用 `__backend.playing`，但 3 处直接访问没改）

### 2.7 HTML5 hxml 重新生成
旧的 `export/release/html5/haxe/*.hxml` 是历史遗留（C 盘路径、flixel 6.2.0、硬编码
DISCORD/MULTITHREADED 等 define），`lime display` 会把旧 hxml 合并进输出，导致改了
Project.xml 也不生效。已删除旧 hxml，由 `lime build html5` 重新生成（E 盘路径、flixel 6.2.1、
lime 8.4.0、StreamAudioMacro 两条宏齐全、无 DISCORD/IRIS/MULTITHREADED）。

---

## 3. 验证结果

| 检查 | 结果 |
|---|---|
| `haxe export/release/windows/haxe/release.hxml --no-output` | 通过（零输出）—— desktop 未被破坏 |
| `haxe <新 html5 hxml> --no-output`（无 `-main`） | 假通过：无入口，死代码消除把源码剔了 |
| `lime build html5 -release -D no-compilation` | 进入 Haxe 编译阶段，仍有一批报错（见第 4 节） |

「无 `-main` 导致假通过」是关键教训：验证 HTML5 必须走 `lime build html5` 或带
`-main ApplicationMain` 的完整 hxml，否则类型检查形同虚设。

---

## 4. 剩余报错（本轮不处理）

按用户约定：编译宏不足以区分这些功能，留待以后。分类如下：

1. **磁盘持久化功能（主体）**：mods 扫描（`Paths.mods` / `FileSystem.readDirectory`）、
   CustomChart 目录扫描、SongArt/SongMeta/WeekBG/Album 配置读盘、Replay 存档、
   `ClientPrefs.data.resolution`（原生 display 查询）、`Main.applyRenderResolution`（`cpp||hl` 守卫内）。
   这些功能 HTML5 上本就没有意义，正确方向是给整块功能加宏开关而非逐行加 `#if sys`。
2. **编辑器文件导入**：`Sys.getCwd`、`File.getContent`、`FileReference`、`Sys.getEnv("TEMP")` 等。
3. **崩溃处理**：`BlueScreenCrashHandler` 的 `Sys.exit/Sys.println/File.saveContent`，
   `ErrorHandledShader` 的 `FileSystem`。HTML5 下应整体换成浏览器侧日志。
4. **`CoolUtil.openFolder`**：非桌面分支调用了 flixel 不存在的 `FlxG.error`。
5. **`FPSCounter`**：`cpp.vm.Gc.memInfo64` 无 js 守卫。

---

## 5. 建议的后续路线

1. **先明确目标形态**：是「精简 HTML5」（只带原版内容、禁用 mods/自定义谱面/回放/编辑器），
   还是「全功能 HTML5」。前者工作量小得多，后者需要给每个磁盘子系统设计 IndexedDB / File System Access API 替代。
2. **引入统一的功能宏**：例如 `DISK_FS_ALLOWED`、`REPLAY_ALLOWED`、`CUSTOM_CHART_ALLOWED`、
   `EDITOR_ALLOWED`、`CRASH_HANDLER`，在 Project.xml 里按平台集中定义，源码用这些宏而不是散落的 `#if sys`。
3. **补 `-main` 的验证脚本**：把「带入口的 HTML5 类型检查」固化下来，避免再次出现假通过。
4. **确认 funkin.vis 修改**：本次直接改了本地 fork 的 haxelib 源码（`E:/HaxeToolkit/haxe/lib/funkin,vis/git`），
   未提交。若要长期保留，需推到 `IceTheAxe/funkVis` 并更新 setup 脚本的 commit 号；
   若不保留，回退方式是重新 `haxelib git funkin.vis ...`（见 setup/windows.bat）。

---

## 6. 改动文件备份

- 源码与原 hxml 备份：`.workbuddy-ai/backup/2026-12-10-html5/`
- 本轮用过的补丁脚本也在该目录（`patch_*.py` / `guard_*.py`），仅作记录，不参与构建。
- 用户原有的未提交改动（`CHANGELOG.md`、`update.json`、`source/backend/UpdateChecker.hx`）未被触碰。
