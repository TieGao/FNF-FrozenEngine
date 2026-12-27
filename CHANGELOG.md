# Changelog

改动一律记在「未发布」下面，分「新功能 / 改动 / 修复」三档，中英各一条，别写成小作文。
发版时把这一批挪到对应的版本号下面，然后清空「未发布」。

## 未发布 / Unreleased

### 中文

#### 新功能

#### 改动

#### 修复

### English

#### Added

#### Changed

#### Fixed

## 0.6.17 — 2026-12-25

### 中文

#### 新功能

- 判定新增「判定方式」设置：可选原版（Note 时间与逐帧插值的歌曲位置比较，默认）、Y 轴（按 Note 与判定线的纵向偏差换算）或混合（两套都算，结果不一致时以原版为准）。
- 结算界面改为分区点击：点「回放 / 重玩 / 继续」这几处文字或周目图表的左右箭头就执行对应功能，点空白处才退出，界面里加了一行提示写明这套操作；文字标签会随指针悬停高亮。

#### 改动

- 自由模式右下角的「游玩次数」改为显示该曲目的回放（Replay）数量。
- 统筹角色与舞台资源：所有角色/图集/舞台定义统一收进主版基础资源，Erect 与 Pico Mix 包只保留曲目音频、谱面与周定义，靠资源回退读取主版，避免同一角色在多包各存一份导致的内容不一致。
- 去掉内容包的跨包依赖机制（`dependencies.json`）：角色与舞台已统一收进基础资源，Erect / Pico Mix 不用再互相挂靠，资源查找只走「当前包 → 基础资源」两级。
- 自由模式把原版与模组彻底分开，不再混排成一个长列表；首次进入时先让你选原版还是模组，之后记住你的选择。
- 自由模式左上角的模组文件夹入口加上平行四边形按钮框，宽度随文字长度变化，悬停 / 按下高亮与底部工具条按钮一致。
- 结算界面的字体改用游戏内字体体系（`backend.GameFont`），不再走语言字体替换表；中文字体不适合这套 VCR 风格排版。每周目标题、难度名与操作提示在开启「游戏内字体跟随语言」时才跟随语言显示译文，避免出现方块。
- 「判定方式」设置移到「游戏设置」菜单。

#### 修复

- 修复暂停再恢复后 Nene 的 ABot 音响音频频谱不再跳动的问题（恢复时音轨换了新的播放源，旧的分析器读不到数据）。
- 修复自由模式音频频谱在试听重建后盖到卡片上方的问题，现在固定在卡片之下。
- 修复 Dad Battle 的舞台聚光灯打不到分尸图角色（erect / Pico Mix）的问题：现在按角色的实际绘制范围定位，灯锥压在脚下、左右居中。
- 修复对手 Pico 按左右键时动作方向相反的问题，与官方一致（可玩版 Pico 不受影响）。
- 修复 Pico Mix「Pico」开场替身过场里两只 Pico 站位偏右、脚陷进地面的问题：现在按各自正戏角色的实际内容中心（含对手的镜像偏移）与脚底对齐，过场前后站位连续；同时给两只替身和血泊补上抗锯齿。
- 修复跳过该过场时音效不会停止、跳过提示不显示、跳过后整条 HUD 消失的问题：提示文字和黑幕改挂过场专用相机（不再随镜头缩放飞出屏幕、也不会被隐藏的 HUD 相机吞掉），按一次即可跳过，跳过后正常恢复界面并开始倒计时。
- 修复该过场的两只替身与血泊没有吃到舞台调色（比正戏角色更亮更艳）的问题：过场在角色拿到 shader 之前就开跑，改为使用舞台自己的染色 shader。
- 修复 Erect 万圣节周闪电时 BF / GF 的亮色和暗色两套贴图错开两百多像素的问题（分尸图化后旧的对齐补偿失效）。
- 修正 Pico Mix 的 Tankman 待机动画被设成循环的问题，与官方的单次播放一致。
- 清理内容包里已无引用的旧散图（Erect 的 `bf_dark` / `gf_dark`，基础资源里 Pico 旧三图集残留），减少约 5 MB。
- 修复判定弹窗位置为默认「UI」时仍会强制改写弹窗组相机与绘制层级的问题：默认模式恢复 Psych 1.0.4 的原始逻辑，弹窗组保持在 camHUD，评级 / combo / 数字 / 毫秒 / early·late 提示都用 screenCenter() 定位。

### English

#### Added

- Added a Judgement Timing option: Vanilla (note time vs the interpolated song position, default), Y-Axis (derived from the note sprite's vertical offset from the strum receptor), or Hybrid (both, preferring Vanilla when they disagree).
- The results screen now uses click regions: clicking the VIEW REPLAY / RESTART SONG / CONTINUE labels or the week chart's left-right arrows does that action, and only empty space exits; a hint line inside the screen spells the controls out, and labels highlight on hover.

#### Changed

- Freeplay's bottom-right play count now shows the number of saved replays for the selected song instead.
- Centralized character and stage assets into the base game: all characters, atlases and stage definitions now live in one place, while Erect / Pico Mix packs keep only song audio, charts and week data and fall back to the base assets, avoiding the same character drifting apart across packs.
- Dropped the cross-pack dependency mechanism (`dependencies.json`): with characters and stages centralized in the base assets, Erect / Pico Mix no longer lean on each other, so asset lookup is simply "current pack, then base assets".
- Freeplay keeps vanilla and mod songs in separate views instead of one long mixed list; the first visit asks which one you want and remembers the choice.
- The mod folder entry in Freeplay's top-left corner now has a parallelogram button frame that sizes to its text, with hover and press highlights matching the bottom toolbar buttons.
- The results screen now uses the in-game font stack (`backend.GameFont`) instead of the language font substitution table, since Chinese fonts do not suit this VCR-style layout. The week title, difficulty name and control hints only follow the language (and show translations) when "In-Game Font Follows Language" is enabled, so no more missing-glyph boxes.
- Moved the Judgement Timing option to the Gameplay settings.

#### Fixed

- Fixed Nene's ABot speaker spectrum freezing after pausing and resuming (resuming swaps in a new playback source that the old analyzer can no longer read).
- Fixed the Freeplay audio visualizer covering the song cards after being rebuilt during playback; it now stays behind the cards.
- Fixed the Dad Battle stage spotlight missing atlas-based characters (erect / Pico Mix); it now uses the character's actual drawn bounds, so the cone lands on their feet and stays centered.
- Fixed opponent Pico's left/right pose animations being swapped; now matches official behavior (playable Pico is unaffected).
- Fixed the Pico Mix "Pico" intro cutscene standing too far right and sinking into the street: each stand-in now lines up with its own character's real drawn center (mirror included for the opponent) and feet, so the framing stays continuous before and after; both stand-ins and the blood pool are anti-aliased.
- Fixed cutscene sounds continuing to play when the intro is skipped, the skip hint never showing, and the whole HUD staying gone after skipping: the hint and the fade now live on a dedicated cutscene camera (so they neither zoom off screen nor get swallowed by the hidden HUD camera), one press skips, and the HUD and countdown come back properly afterwards.
- Fixed the cutscene's stand-ins and blood pool missing the stage colour grade (looking brighter and more saturated than the real characters): the cutscene starts before the characters receive their shader, so it now uses the stage's own shader instance.
- Fixed BF / GF's light and dark sprites misaligning by hundreds of pixels during Erect Week 2 lightning (the old alignment compensation stopped applying once they moved to atlas art).
- Fixed Pico Mix Tankman's idle animation being set to loop; it plays once again like vanilla.
- Removed unused legacy spritesheets (Erect's `bf_dark` / `gf_dark` and the old Pico three-atlas leftovers in base assets), about 5 MB saved.
- Fixed the judgement popup forcing its camera group and draw layer even with the default "UI" position: the default now follows Psych 1.0.4's original logic, keeping the popup group on camHUD and positioning rating / combo / numbers / ms / early-late with `screenCenter()`.

## 0.6.16 — 2026-12-12

### 中文

#### 新功能

- 原版角色换成 V-Slice 分尸图（16 个角色），动画表现更细；图形设置新增「旧版 BF 立绘」开关，老 mod 可一键退回旧画风。
- 图形设置新增「垂直同步」开关，切换后即时生效。
- 误差条新增 4 种指针样式：条下方 / 上方的迷你三角，以及对应的只描边折线角。
- 设置新增「更新」分类：更新通道、更新提示点击行为与「立即检查」；公告面板新增「下次提醒我」。
- [移动] 游戏内可直接下载原版数据与内容包，显示已装 / 线上版本，支持断点续传与自动解压。
- [移动] 手机端启用游戏内更新检查（此前仅桌面可用）。

#### 改动

- 判定弹窗的 combo 上限提高到 99999。

#### 修复

- 修复删除资源文件后进自由模式崩溃的问题。
- 修复更新公告正文拖拽方向与滚轮 / 键盘相反的问题。

### English

#### Added

- Swapped the vanilla cast (16 characters) to V-Slice animate atlases for smoother animation; a new "Legacy BF Sprites" graphics option restores the original Boyfriend art for mods that need it.
- Added a VSync toggle to the graphics settings; it applies immediately.
- Added four hit error bar pointer styles: mini triangles above and below the bar, plus stroke-only chevron variants of both.
- Added an Updates settings category: update channels, update-notification click behaviour and a manual check; the announcement panel now has "Remind Me Later".
- [Mobile] Added in-game downloads for base game data and content packs, with installed/online versions, resume support and automatic unpacking.
- [Mobile] Enabled in-game update checks on phones (previously desktop only).

#### Changed

- Raised the judgement popup combo cap to 99999.

#### Fixed

- Fixed a crash when entering Freeplay after an asset file was deleted from the install.
- Fixed the update announcement body scrolling the opposite way when dragged compared with the mouse wheel and keyboard.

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
