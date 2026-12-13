# PicoMix「Pico」开场替身过场 —— 交接文档

- 写于 2026-12-13 12:55，13:20 更新（见下面「最新状态」）
- **状态：已完成。13:01 站位实机确认贴合；13:45 用户实机确认 shader 与跳过按钮全部正常，本轮收工。**
- 本文档保留作为演进记录（含各轮错误数值与踩坑），下次改这段过场前先读第 3、4 节「已确证的事实」。

> 收工清理：临时诊断（`dopLog()` / `dopDiagFrames` / `.dop_debug.txt` 写入）已全部删除，
> 逻辑未动。`tools/atlas_content_bbox.py` 保留在仓库里备用。

---

## 0.1 最新状态（13:20，站位之后的两项）

1. **过场替身没吃到舞台调色** — 根因是创建顺序：`PlayState.create()` 里 `startCallback()` 在
   **1150 行**、`stagesFunc(createPost)` 在 **1168 行**，过场跑的时候 `boyfriend.shader` 还是 null，
   原来那句 `if (... && boyfriend.shader != null)` 直接被跳过。
   改：`PhillyErect.create()` 里建 `stageColorShader`（hue -26 / sat -16 / bright -5 / contrast 0），
   `createPost()` 与过场共用同一实例。
2. **跳过按钮** — 提示/黑幕原来挂 `camOther`/`camHUD`：过场期间 `camHUD.visible = false`，
   对它 fade 看不见；改为过场专用 `camCutscene`（独立 FlxCamera，zoom 1），收尾
   `dopDestroyCutCamera()`，`destroy()` 里兜底（`FlxG.cameras` 跨 state）。
   `dopSkip()` 补上漏掉的 `dopCutActive = false` 与 `camHUD.visible = true`（跳过后 HUD 之前会永久消失）。
   跳过语义改成「提示常显 + 按一次即跳 + 0.4s 保护期」，取代官方「两段式」。

---

## 0. 最新状态（13:01 构建，取代第 2 节的旧数值）

12:53 版实机后用户反馈：**已经很接近本体，只整体偏右约 100px**。日志反解后找到真正的漏项：

> **对手是镜像绘制的。** `flxanimate/FlxAnimate.draw()` 里
> `if (flipX) { _matrix.a *= -1; /* _matrix.tx += width; ← 注释掉了 */ }`
> —— 绕**本地原点**镜像，内容中心相对注册点直接反号。
> `pico.json` 的 `flip_x = true` 且它是 player2 → `Character` 里 `flipX = (json.flip_x != isPlayer) = true`；
> `pico-playable.json` 也 `flip_x = true` 但 isPlayer → `flipX = false`。
> 所以对手那只的可见身体在 `dad.x − 223 = 336`，不是 `dad.x + 223 = 782`。

于是 12:53 的 `pairCenterX = (782+559)/2 + 223 = 893.5` 比正确值 **偏右 223px**（用户目测 ~100，方向对）。

改法（13:01 版）：每只替身压在自己那只正戏角色的内容中心上，`DOP_GAP_X` 随之删除：

```haxe
var bfCenterX  = boyfriend.x + (boyfriend.flipX ? -PICO_CENTER_X : PICO_CENTER_X);  // 1005
var dadCenterX = dad.x      + (dad.flipX      ? -PICO_CENTER_X : PICO_CENTER_X);     // 336
var groundY    = boyfriend.y + PICO_FEET_Y;                                          // 874

dopPlayer.setPosition(bfCenterX  - DOP_PLAYER_CENTER_X,   groundY - DOP_FEET_Y);  // (817, 799)
dopOpponent.setPosition(dadCenterX - DOP_OPPONENT_CENTER_X, groundY - DOP_FEET_Y); // (204, 799)
```

同时把 `DOP_CENTER_X = 187` 拆成两个（日志实测：`*Player` 家族 +188、`*Opponent` 家族 +132，
两套画法不同，共用一个数会让其中一只偏 55px）。

**13:01 版的目标值（PicoMix week3，bf=782/399 未翻转、dad=559/399 翻转）**

| 量 | 值 |
|---|---|
| bf / dad 内容中心 | 1005 / 336 |
| groundY | 874 |
| 玩家侧替身 | **(817, 799)** |
| 对手侧替身 | **(204, 799)** |
| 两只内容中心间距 | 670 ≈ 正戏间距（不再用官方 700） |
| 镜头：玩家开枪 | shooter (905, 537)、cigarette (486, 537)、mid (695.5, 537) |

若实机仍偏，先看日志里的 `flip=` 两个值：**`dad flip` 必须是 true**；若为 false 说明翻转假设不成立，
那么 `dadCenterX` 会退回 782，需要回头重新核对（这种情况两只替身的间距会明显缩小）。

第 2 节以下的旧数值（pairCenterX / 700 gap / 全屏坐标推导）保留作为演进记录，**以本节为准**。

---

## 1. 涉及的文件与资产

| 用途 | 路径 |
|---|---|
| 主要代码 | `source/states/stages/PhillyErect.hx`（过场相关在 315–705 行，`#if ... #end` 包着） |
| 替身图集 | `content/VanillaSongs/Erect/week3/images/philly/erect/pico_doppleganger/`（Animation.json + spritemap1.json/png） |
| 血泊 / 香烟 | 同目录 `bloodPool/`、`cigarette.png+xml` |
| 正戏 pico 图集 | `assets/base_game/shared/images/characters/pico/`（PicoMix 包没有自己的 pico，走 base） |
| 官方参考（唯一权威） | `D:/funkin-sources/funkin.assets/preload/scripts/stages/phillyTrainErect.hxc` |
| 官方参考 | `D:/funkin-sources/funkin.assets/preload/scripts/stages/props/PicoDopplegangerSprite.hxc` |
| 新加的标定工具 | `tools/atlas_content_bbox.py`（本次新增，未提交） |

> `D:/funkin-sources/Funkin-Psych-Online` 里**只有 `pico_doppleganger` 图集，没有过场脚本**（全目录 grep 无命中），别再去那里找。

触发链路：`createPost` 里 `dopCutArmed = (Date.now() - dopLastPlayedAt > 120000)` → `setStartCallback(dopGangerCutscene)`。
**同一首歌 2 分钟内重试不会重播过场**，想再看一次要么重启游戏，要么换首歌再切回来。这条已经坑过一次（"没看到你调的演出"）。

---

## 2. 现在的实现（12:53 构建，未实机）

### 2.1 常量（`PhillyErect.hx` 359–364）

```haxe
static inline var PICO_CENTER_X:Float = 223;   // pico 图集：内容中心相对注册点
static inline var PICO_FEET_Y:Float   = 475;   // pico 图集：内容底边（鞋底）相对注册点
static inline var DOP_CENTER_X:Float  = 187;   // 替身图集：内容中心相对原点（实测）
static inline var DOP_FEET_Y:Float    = 75;    // 替身图集：内容底边相对原点（实测）
static inline var DOP_GAP_X:Float     = 700;   // 两只替身的横向间距（官方构图）
```

### 2.2 站位（`createDopplegangerAssets` 438–465）

```haxe
// char.x/y **已经含组位移**（FlxSpriteGroup.add() 会把 group.x/y 加进成员）
var pairCenterX:Float = (boyfriend.x + dad.x) * 0.5 + PICO_CENTER_X;
var groundY:Float     = boyfriend.y + PICO_FEET_Y;

dopPlayer.setPosition(pairCenterX + DOP_GAP_X * 0.5 - DOP_CENTER_X, groundY - DOP_FEET_Y);
dopOpponent.setPosition(pairCenterX - DOP_GAP_X * 0.5 - DOP_CENTER_X, groundY - DOP_FEET_Y);
```

血泊 = 倒地那只的脚下（`dopDead.x + 187 - 60, dopDead.y + 75 - 40`）；香烟同理；镜头焦点 = 各自角色内容中心 ±(对手 +150 / 玩家 −100)，y = 脚底 − 337。

### 2.3 这段代码在 PicoMix week3 会算出的数值

舞台实测 `boyfriend.x/y = (782, 399)`、`dad.x/y = (559, 399)`（PicoMix 里 player1 = `pico-playable`，player2 = `pico`）：

| 量 | 值 |
|---|---|
| pairCenterX | (782+559)/2 + 223 = **893.5** |
| groundY | 399 + 475 = **874** |
| 玩家侧替身 | **（1056.5, 799）** |
| 对手侧替身 | **（356.5, 799）** |
| 两只内容中心 | 1244.25 / 544.25（间距 700，中点 894.25 ≈ pairCenterX ✓） |
| 两只脚底 | 874 = 正戏角色脚底 ✓ |
| 镜头：玩家开枪时 | shooter = (782+223−100, 537) = **(905, 537)**；cigarette = (559+223+150, 537) = **(932, 537)** |

**这就是下一轮要验的目标值。** `.dop_debug.txt` 里 `player->` 应当打印 `(1056.5,799)`。

---

## 3. 已经确证的事实（来自 12:50 那次实机 + 静态计算，别再推翻）

12:50 构建留下的 `.dop_debug.txt` 原文：

```
--- cutscene #0  playerShoots=false explode=false
  bf  local=(782,399) group=(770,100) world=(1552,499)
  dad local=(559,399) group=(100,100) world=(659,499)
  bf visualBounds=[782,649,1223,425]  -> pCenterX=611.5 pFeetY=675
  player->(1761.5,1030)  opponent->(937.5,1029.5)
  focus shooter=[1420.5,861.5] cigarette=[2063.5,861.5]
  [0.5s] player spr=(1761.5,1030) rel=(-1106.7479,-908.7651) frame=385x482
  [0.5s] opponent spr=(937.5,1029.5) rel=(-1163.6607,-912.5927) frame=388x486
  [0.5s] cam scroll=(1102,501.5) zoom=1.1 follow=(1742,861.5)
```

四条结论：

1. **`char.x/y` 已经是绝对坐标**（782 = BF_X 770 + position 12）。`FlxSpriteGroup.add()` 会把 group 偏移加进成员，**不能再 `+ group.x`** —— 上一版多加了 770/100，就是"替身飞出场景"的直接原因。
2. **`Character.getVisualBounds()` 对 pico 图集不可用**：返回 `[782, 649, 1223, 425]`（1223×425 是整张画布的尺寸，不是内容边界）。这条线索彻底放弃。
3. **替身图集的真实几何能反解**，公式（已用两个不同帧交叉验证）：
   ```
   内容左 = spr.x + relativeX + cam.scroll.x
   内容上 = spr.y + relativeY + cam.scroll.y
   尺寸   = frameWidth × frameHeight
   ```
   代入 → 玩家侧中心 **+187.75**、底边 **+74.73**；对手侧中心 **+132.34**、底边 **+74.91**。
   底边两次都是 ~75（所以 `DOP_FEET_Y = 75` 可信）；中心逐帧不同（132~188），代码里用 187 是近似，最坏 ±27px。
4. **pico 图集的静态几何是可信的**：`python tools/atlas_content_bbox.py assets/base_game/shared/images/characters/pico`
   → `content center X = +223.2，feet Y = +475.4，内容 471×467`。常量 223 / 475 由此而来。

---

## 4. `tools/atlas_content_bbox.py`（本次新增）

```bash
python tools/atlas_content_bbox.py <图集目录> [--labels] [--json]
```

输出内容包围盒的「中心 X / 底边 Y / 尺寸」，`--labels` 再逐个帧标签列一遍。

写这个脚本时踩了三个坑，已修好，改动时别再犯：

- **子符号表 `SD` 在 Animation.json 的文件根，不在 `AN` 里面**；
- **遍历帧必须遍历所有图层**：空层 `Layer_2` 常常排在前面，命中第一层就 break 会什么都收不到；
- **主时间轴第 0 帧经常是空帧**，要往后扫到第一个有内容的帧。

适用范围（重要）：它只对**用 `MX` 矩阵**导出的图集可靠（官方 0.8.x 角色图集都是）。
像 `pico_doppleganger` 这种用 `M3D` + `TRP` 的，脚本会算成整张画布（`331×286`），**完全不能用**，只能用第 3 节的运行时反解。

---

## 5. 下一会话的接手步骤

### Step 1 — 先跑一次 12:53 的构建（还没验过！）

```bash
cd J:/FNF-FrozenEngine
bash art/buildScripts/build_local.sh          # 若 lime.ndll 被占用，先让用户关游戏
```

进游戏 → PicoMix → week3「Pico」→ 过场播完 → 读
`export/release/windows/bin/.dop_debug.txt`（新一段会追加在文件末尾）。

对照三处：

- `player->(1056.5,799)` / `opponent->(356.5,799)` 是否与第 2.3 节一致（一致说明公式没被打回原形）；
- 画面上两只替身的**鞋底是否压在正戏 pico 的脚线上**（874）；
- 4s / 6.3s 两次镜头切换有没有真的动。

### Step 2 — 判读决策树

| 现象 | 处理 |
|---|---|
| 位置对、脚贴地 | 站位的数学到此为止。转 Step 4 调构图 |
| 整体等量偏移（两只一起偏） | 差一个常数 → 用日志里 `rel / frame / cam` 反解真实内容框（第 3.3 节公式），改 `DOP_CENTER_X / DOP_FEET_Y`，**别改 `PICO_*`** |
| 两只间距不对 | 只改 `DOP_GAP_X`（见 Step 4） |
| 一只偏一只对 | 逐帧中心不同导致（132~188），改 Step 3 的差值法 |
| 完全不见 / 在很远处 | 检查 `addBehindDad()` 是否生效、`inCutscene` 时舞台是否又整体平移；先看日志里 `player->` 的值有没有被后续覆盖 |
| 镜头不动 | `isCameraOnForcedPos = true` 之后 `PlayState` 不再自动改镜头（1499 / 5576 行），但 `camFollow` 走的是 flixel 的 follow 平滑；如果实机仍然不动，改成直接 `FlxG.camera.scroll.set(...)` + `snapToTarget()`，或者临时把 `camFollow.velocity` 归零排查 |

### Step 3 — 若还差一点点：差值法（不引入新常量）

两只替身的中心偏移逐帧不同，想更准就别用常量，改成"生成后 0.1s 按实测对齐"：

```haxe
// 在 createDopplegangerAssets 末尾记下目标，dopTimer(0.1, gen, ...) 里再摆一次
function contentBox(spr:FlxAnimate):Array<Float>  // [left, top, w, h]，世界坐标
{
    var cam = spr.getDefaultCamera();
    var sx = (cam != null) ? cam.scroll.x * spr.scrollFactor.x : 0;
    var sy = (cam != null) ? cam.scroll.y * spr.scrollFactor.y : 0;
    return [spr.x + spr.relativeX + sx, spr.y + spr.relativeY + sy, spr.frameWidth, spr.frameHeight];
}
// 对齐到目标「内容中心 x / 内容底边 y」
spr.x += targetCenterX - (b[0] + b[2] * 0.5);
spr.y += targetFeetY   - (b[1] + b[3]);
```

前提：**必须在真正渲染过一两帧之后调用**（0.1s 定时器里最稳）。上次失败是因为在 `create` 里刚 `play` 就调用，`relativeX/frameWidth` 还是上一帧或 0。
注意 `dopGangerCutscene` 里已经**故意删掉了重复的 `anim.play`**（否则会回到主时间轴首帧、落点白算），加对齐逻辑时别把 play 加回来。

### Step 4 — 构图（可选，纯观感）

`DOP_GAP_X = 700` 是官方构图；但 FE 里两只正戏只差 **223px**（dad 559 / bf 782），过场用 700 会让两只散得很开、收尾切回正戏时"啪"地收拢。
若实机看着别扭：`DOP_GAP_X = 0` 即"每只替身站在自己对应的角色位置上"，切换完全无缝；中间值 200~400 也可以试。这条纯观感，**和脚底高度算法无关**。

### Step 5 — 收尾清理

确认站位 OK 后，删掉这些临时诊断：

- `PhillyErect.hx` 的 `dopLog()`（390 行）、`dopDiagFrames`（347 行）、`createDopplegangerAssets` 末尾的 5 行 `dopLog`（467–472）、`update` 里 `dopDiagFrames < 60` 那段（166 行附近）；
- `export/release/windows/bin/.dop_debug.txt`。

---

## 6. 顺手修了但同样没实机验的两个 bug

| 现象 | 修法 | 验法 |
|---|---|---|
| 跳过动画后音效还继续播 | 所有过场音效统一走 `dopSound()` 收集进 `dopSounds`，`dopSkip()` / `dopFinish()` 调 `dopStopSounds()` 掐断（官方 `cancelSounds`）。注意 `Paths.sound()` 返回的是 **Sound 对象**不是路径串，参数类型得写 `Dynamic` | 过场中途按 Enter 两次，喘气/开枪声应立刻停 |
| Skip 提示不显示 | 原来挂在舞台 group 走**世界相机**，镜头一 zoom 就飞出屏幕。改成 `dopSkipText.cameras = [camOther]` + `camOther.zoom = 1` | 过场里按一次 Enter 出提示、第二次才跳过；跳过时文本显式隐藏 |

---

## 7. 踩过的坑（不要再试）

1. **不要自己造包围盒来摆位**（`draw()` 后读 `relativeX/frameWidth`）——在"刚 play 还没渲染"的时机读到的是上一帧或 0，越算越偏。要用就必须延后到渲染过一两帧之后。
2. **不要给 `char.x/y` 再加 `group.x`**（第 3.1 节）。
3. **不要用 `Character.getVisualBounds()`**（第 3.2 节，对 pico 返回整张画布）。
4. **不要拿静态 bbox 脚本去算 `M3D/TRP` 图集**（会得到画布尺寸）。
5. **不要照抄官方 `boy.y - 144` 直接减**：官方 `boy.x/y` 是内容中心/脚底，FE 是注册点，两层差要各自补。
6. **不要在 `dopGangerCutscene` 里再 `play` 一次动画**（会回到主时间轴首帧）。
7. **`BGSprite('philly/erect/cigarette', ...)` 必须把动画名传进构造**（`['cigarette spit']`），否则走 `loadGraphic`，整张图集当一帧画出来。

---

## 8. 环境与仓库状态

- 构建：`bash art/buildScripts/build_local.sh`（已内置 MSVC/SDK 注入；`lime.ndll` 被运行中的游戏占用时会失败 → 让用户关游戏，**不要 taskkill**）。
- 产物：`export/release/windows/bin/FrozenEngine.exe`（12:53 版，44.8 MB）。
- 诊断日志：`export/release/windows/bin/.dop_debug.txt`（12:50 那份是旧构建的，可参照但别当结论）。
- 工作区有 **28 个未提交改动**，其中与本议题无关的有：`AudioVisSupport.hx`、`AudioDisplay.hx`、`ClientPrefs.hx`、`FreeplayState.hx`、`ModFolderSubstate.hx`、`ToolBar.hx`、`PlayState.hx`、`StageErect.hx`、`StageWeek1.hx`、`ABotSpeaker.hx`、`pico.json`、`bf-dark.json`、`tankman.json` 等。**别整批回滚**。
- 本议题新增未提交：`tools/atlas_content_bbox.py`。
- CHANGELOG「未发布 / 修复」里已有对应条目（中英各一条），若最终方案变了要同步改写，别叠加多条。

## 9. 相关记忆

- `J:/FNF-FrozenEngine/.workbuddy/memory/2026-12-13.md` —— 本文档的原始日志版，含每轮失败的取舍过程，需要细节时读它。
- skill `fnf-frozenengine-dev`（改 `source/` 前先加载）、`fnf-vslice-atlas-porting`（图集/坐标标定方法论 §3）。
