# Changelog

改动一律记在「未发布」下面，分「新功能 / 改动 / 修复」三档，中英各一条，别写成小作文。
发版时把这一批挪到对应的版本号下面，然后清空「未发布」。

## 未发布 / Unreleased

### 中文

#### 新功能

- MIDI 导入后可在编辑器内实时调整声部、映射与键数，ghost 音符即时预览并一键应用到谱面。
- 歌曲音轨支持流式解码：边播边解码，长曲不再整轨 PCM 进内存（Inst + 人声通常省 60~90MB/首），游玩、Freeplay 试听与编辑器试玩全部生效；配套的 funkin.vis 补丁让频谱分析按 1 秒窗口现解 PCM，ABot 音箱 / 底部波形不降级。高级设置新增「流式加载歌曲音轨」开关，谱面编辑器波形仍整轨解码。
- [移动] 制谱器支持手指编辑：长按音符拖动、长按已选音符 0.5 秒调整长条、空白处轻滑直接画出长条。

#### 改动

- 制谱器帮助面板改为自适应排版：字号随屏幕高度缩放，桌面行数多时自动分两列，小屏不再看不全。
- 制谱器右上角大分类页签支持用 G 键循环切换；G 不再兼任「重置播放速度」，速度需要回到 1.0 时拖播放速度滑条即可。
- 制谱器针对高音符密度 / 超长曲目优化：缩略图密度图合并成单张位图、note 预览条改为按需重建、换节渲染改用二分区间；Fatal Finale（11380 notes / 30 分钟）编辑器帧率从 30 提升到 166–200。按 F3 可开关分阶段耗时探针。

#### 修复

- 修复游戏内字体不跟随语言时，左下角歌曲信息的难度名显示成方块的问题（回退英文难度名）。
- 修复 KE 风格长条：裁剪条件收紧到该段被实际判定命中后才触发，消除长条在被判定前就整段消失、视觉与判定不符的问题。
- 修复制谱器按 F12 试玩后回到编辑器只剩伴奏、人声不响的问题：预览不再把人声音量压到 0，退出时也会把预览期间被标死的人声重新接回来。

### English

#### Added

- MIDI imports now open a live panel in the chart editor: switch tracks, mapping and key count with instant ghost-note preview, then apply to the chart.
- Song audio can now be streamed: tracks are decoded as they play instead of being loaded whole, saving 60-90MB per long song (instrumental + vocals). Applies to gameplay, Freeplay previews and the editor playtest; the bundled funkin.vis patch decodes the spectrum window on the fly, so ABot speakers and the Freeplay bars keep working. Toggle under Advanced settings; chart editor waveforms still decode the whole track.
- [Mobile] Chart editor touch editing: long-press a note to drag it, hold a selected note to adjust its sustain, and swipe after placing a note to draw the sustain.

#### Changed

- The chart editor help panel now auto-fits the display — font size scales with the screen height and long lists switch to two columns, so it no longer overflows on small screens.
- Chart editor: G now cycles the right-hand category tabs; it no longer doubles as a playback-rate reset (drag the rate slider back to 1.0 instead).
- Chart editor performance for dense / very long charts: the minimap density bar is now a single bitmap, the note preview strip rebuilds only when the chart changes, and section rendering uses binary-searched ranges. Fatal Finale (11,380 notes / 30 min) goes from 30 to 166-200 fps in the editor. F3 toggles a per-stage timing probe.

#### Fixed

- Fixed the difficulty name in the bottom-left song info rendering as tofu when the in-game font does not follow the language; it now falls back to the English name.
- Fixed KE-style sustains: clipping now only fires once a hold segment is actually registered as hit, so the trail no longer vanishes before the judgement catches up.
- Fixed the chart editor losing its vocals after a F12 playtest: the preview no longer leaves the vocal tracks muted, and the editor re-arms them on return.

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
