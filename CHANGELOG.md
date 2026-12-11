# Changelog

改动一律记在「未发布」下面，分「新功能 / 改动 / 修复」三档，中英各一条，别写成小作文。
发版时把这一批挪到对应的版本号下面，然后清空「未发布」。

## 未发布 / Unreleased

### 中文

#### 新功能

- 图形设置新增「垂直同步」开关（新版 / KE / 原版三套菜单），切换后即时生效。
- 原版角色换成 V-Slice 分尸图（bf / gf / dad / monster / parents / 小车 / darnell / pico / nene / tankman 等 16 个），动画表现更细；图形设置新增「旧版 BF 立绘」开关，部分 mod 按老 BF 画时可一键退回旧 sparrow 图集。

#### 修复

- 修复 Android CI 在 Intel runner 上因找不到 Java 17 路径而失败的问题。
- 修复 Linux ARM64 链接 x86_64 版 LuaJIT 静态库导致的编译失败，新增 Linux ARM64 专修构建。
- 修复热修版（`0.6.16h` / `h2` / `hotfix`）不会被识别为更新的问题。
- 更新检查不再因版本号里多一个空格就静默失效，并支持在 `update.json` 里用 `engine.versionCode` 补充比较值。

### English

#### Added

- Added a VSync toggle to the graphics settings in the new, KE and legacy option menus; it applies immediately.
- Swapped the vanilla cast (bf / gf / dad / monster / parents / cars / darnell / pico / nene / tankman and more, 16 characters) to V-Slice animate atlases for smoother animation. A new "Legacy BF Sprites" graphics option falls back to the old sparrow Boyfriend for mods that expect the original art.

#### Fixed

- Fixed Android CI failing on Intel runners when the Java 17 path was unavailable.
- Fixed Linux ARM64 builds linking an x86_64 LuaJIT static library; added a dedicated Linux ARM64 build workflow.
- Fixed hotfix versions (`0.6.16h` / `h2` / `hotfix`) not being detected as newer updates.
- Update checks no longer fail silently on loosely formatted version strings, and `update.json` can supply an optional `engine.versionCode` as a comparison fallback.

## 0.6.15 — 2026-12-08

### 中文

#### 新功能

- MIDI 导入后可在编辑器内实时调整声部、映射与键数，音符即时预览并一键应用到谱面。
- 歌曲音轨支持流式解码
- [移动] 制谱器支持手指编辑：拖动音符、调整长条、轻滑画出长条。

#### 改动

- 制谱器帮助面板改为自适应排版，小屏不再看不全。
- 制谱器 G 键循环切换大分类页签，不再兼任重置播放速度。
- 大幅优化了谱面编辑器在面对万级Note的表现

#### 修复

- 修复游戏内字体不跟随语言时难度名显示成方块的问题（回退英文难度名）。
- 修复 KE 风格长条在被判定命中前整段消失的问题。
- 修复制谱器按 F12 试玩后回到编辑器只剩伴奏、人声不响的问题。

### English

#### Added

- MIDI imports now open a live panel in the chart editor for track, mapping and key-count editing with instant preview.
- Song audio can now be streamed.
- [Mobile] Chart editor touch editing: drag notes, adjust sustains and draw sustains by swiping.

#### Changed

- The chart editor help panel now auto-fits small screens.
- Chart editor: G now cycles category tabs instead of resetting playback rate.
- Chart editor performance greatly improved for charts with tens of thousands of notes.

#### Fixed

- Fixed difficulty names rendering as tofu when the in-game font does not follow the language.
- Fixed KE-style sustains disappearing before being hit.
- Fixed the chart editor losing its vocals after a F12 playtest.

## 0.6.14 — 2026-12-02

### 中文

#### 新功能

- 全新的加载图与应用图标。
- 导入模组支持 7z / rar 并大幅提速。
- 制谱器加入 NPS / BPM / 小节 / Step 指示器。
- 判定弹窗可选放在 UI 上还是游戏场景内。
- 长条可选画在 strum 下面（Skin → Notes and Splashes，重载生效）。
- 新增 HUD 翻译开关。
- 数字滑块加入 - / + 精细调控。
- 资源包现在会检查更新；更新提示改为先看公告，底部「前往下载 / 跳过」，同一版本只烦一次。
- [iOS] ProMotion 机型自动 120 帧，应用可开启游戏模式。
- [安卓] 引入 ADPF 支持。

#### 改动

- 开发库升到 Lime 8.4.0 + OpenFL 9.6.0 正式版。
- 内嵌 event 与外置 event 恢复 psych 1.0.4 的共同读取。
- 判定计数器的 Total Notes Hit 改成显示「已命中 / 总数」，split coop 两边各算各的。
- Replay 改存原始难度名，跨语言打开不会认错，文件名也不会被吃成 `____`。
- 补齐三套语言缺的键（HUD 分数行、评级、难度名、ModFolder 标题、繁中按键页），按键页不再只剩英文。
- 更新检查把 `-RCn` 纳入比较，同一版号内 RC 数字大者更新。

#### 修复

- 修复移动版宽屏切换不是实时的问题。
- 修复内嵌与外置的相同事件（类型+时间点）会被触发两遍。
- 修复 darnell（erect）里 nene 和 ABot 音箱错位 200px —— 人和凳子现在一起挪。
- 修复 Nene 一进歌就抬刀、Fatal Finale 在 split coop 下误判死亡。
- 补了 60 多处漏掉的抗锯齿，顺手删掉三段永远不执行的空循环。
- 修复编辑器导入的一堆问题；`Save Events...` 不再把变体事件写进 base。
- 指定了材质的特殊 Note 不再叠加 Shader。

### English

#### New

- New loading art and a brand new app icon.
- Mod import supports 7z / rar and is much faster.
- Chart editor gained NPS / BPM / section / step indicators.
- Judgement popups can sit on the UI or inside the game scene.
- Sustains can be drawn behind the strums (Skin → Notes and Splashes, needs a reload).
- New HUD translation toggle.
- Number sliders gained - / + stepping.
- Content packs now check for updates; the toast opens an announcement first, with Download / Skip at the bottom, once per version.
- [iOS] ProMotion devices run at 120fps, and the app can enable Game Mode.
- [Android] Added ADPF support.

#### Changed

- Dev libraries moved to Lime 8.4.0 + OpenFL 9.6.0 stable.
- Embedded and external chart events are read together again (Psych 1.0.4 behavior).
- Judgement counter's Total Notes Hit now shows hit / total; split coop counts each side separately.
- Replays store the raw difficulty name, so cross-language loads no longer pick the wrong one and filenames stop collapsing into `____`.
- Filled in the missing keys for all three languages (score line, ratings, difficulty names, ModFolder titles, zh-TW keybind page).
- Update checks now take `-RCn` into account; a higher RC number wins within the same base version.

#### Fixed

- Fixed widescreen not applying in real time on mobile.
- Fixed identical events (type + time) firing twice when both embedded and external.
- Fixed nene and the ABot speaker being 200px apart in darnell (erect).
- Fixed Nene raising the knife on spawn and Fatal Finale false-killing in split coop.
- Added 60+ missing antialiasing setups and removed three loops that never ran.
- Fixed a pile of editor import issues; `Save Events...` no longer writes variant events into base.
- Notes with a custom material no longer get the shader applied.
