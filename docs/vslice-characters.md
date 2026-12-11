# 原版角色 → V-Slice 分尸图（AnimateAtlas）移植笔记

> 2026-12-10/11 实机两轮迭代的结论。下次继续（尤其是 pico 系列）先读这一份，别重走弯路。

## 一、当前状态

atlas（`image` 指向 `images/characters/<名>/` 图集目录）：
`bf`、`bf-car`、`dad`、`darnell`、`darnell-blazin`、`monster`、`monster-christmas`、`parents-christmas`、
`gf-car`、`gf-christmas`、`mom-car`、`nene`、`pico`、`pico-playable`、`pico-speaker`、`tankman`、`tankman-playable`、`gf`
（`pico-blazin`、`pico-explosion-dead` 本来就是 atlas）

`pico`（对手）只保留 `idle` + 四向 sing，用 `characters/pico` 基础图集；`pico-playable` 的
`intro1` / `cock` / `cockCutscene` / `intro2` / `shoot` / `shootMISS` 挂 PicoMix 的
`pico-playable_playable-animations` 分尸图副本；死亡 / 爆炸死亡 / censor 图集也一并在 base_game 内。

sparrow（**已定稿，别动**）：
`mom`、`bf-pixel*`、`bf-christmas`、`bf-holding-gf*`、`gf-pixel`、`gf-tankmen`、`senpai*`、`spirit`、`spooky`、`pico-dead`、`bf-dead`

BF 双选项：`assets/shared/characters/bf.json` 是 atlas，`bf-legacy.json` 是旧 sparrow；
设置项 `ClientPrefs.data.legacyBF`（图形设置「旧版 BF 立绘」），重映射在 `Character.changeCharacter`，
**mod 自带 `characters/bf.json` 时不覆盖**（靠 `!path.startsWith('mods/')` 判）。

## 二、坑（按踩过的顺序）

1. **逐动画 `offsets` 不能抄 V-Slice 的** —— VS 的 `offsets` 是它自己坐标系的注册点，
   抄进引擎会**叠加到 `position` 上**，pico-playable 的 miss 是 `[138,168]`、death 是 `[335,990]`。
   正确做法：用 PicoMix 那种量级（0 或 ±20），或者干脆 `[0,0]`。
2. **镜像要补偿**：`Character.flipX = (json.flip_x != isPlayer)`，`atlas.flipX` 绕原点镜像 → 脚底 x 变号。
   `pos.x = pos_old.x + F_s.x − (镜像 ? −F_atlas.x : F_atlas.x)`。
3. **`flip_x` 跟 V-Slice 的 `flipX`**，不跟旧 sparrow（tankman 就因此从 true 变 false）。
4. **姿势必须配对**：量 sparrow 脚底用的帧，要和 atlas 量的是**同一个姿势**。
   nene 就是拿 sparrow 的 `danceRight` 对了 atlas 的 `Idle`，差 **200px**（用户实测"往下调 200 刚好"）。
5. **绝对 `setPosition` 会抹掉 `positionArray`** —— `PlayState.create()` 里
   `if(dad.curCharacter.startsWith('gf')) dad.setPosition(GF_X, GF_Y);`
   在 `startCharacterPos` 之后执行，把偏移整个抹掉。sparrow `gf` 是 `[0,0]` 无感，atlas 是 `[149,307]`
   → 正好高 307px「飞到天上」。已改成 `setPosition(GF_X + positionArray[0], GF_Y + positionArray[1])`。
   **改任何一个角色的 position 后，都要 grep 一遍有没有对它直接 `setPosition(锚点)` 的地方。**
6. **相机 ≠ 人物**：`position` 是角色相对舞台锚点的偏移，`camera_position` 是镜头跟随点偏移，
   `camFollow` 用 `char + cameraPosition`（玩家侧 x 是减法、对手/gf 侧是加法）。
   改 `position` 不会自动带动镜头，两者要分开调。
7. **PicoMix 的 `position` 不能整搬**：那些值是按 PicoMix 曲目调的，搬到 base_game 会偏
   （nene / tankman 都验证过）。只能把 base_game 旧 `position` 当基准，用脚底对齐重算。
8. **PicoMix 的角色 json 可以整份抄**（`animations` + `offsets` + `camera_position`），
   因为它是「每个动作挂一个独立符号」（`ex_TANKMAN UGH` 这种）。而按「主符号 + 绝对帧号」自己算时，
   `ugh` 这类动作会不出画面（flxanimate 静默失败）。要抄就整体抄，图集也要用 PicoMix 那份。
9. **教程（tutorial）是唯一把 GF 放对手槽的曲子**（`player2 = "gf"`），改 GF 相关逻辑一定拿它回归。
10. **原始参考基准用 `D:/FNF-FrozenEngine-Moblie`**（用户指定），不是本地备份 `D:/_FE_backup/...`。

## 三、工具

`~/.workbuddy-ai/tmp/vslice_port/`（本机已装 pillow + numpy）：

| 文件 | 用途 |
|---|---|
| `probe_bbox.py` | 分尸图 bbox / 帧标签（含老版 `{ANIMATION,SYMBOL_DICTIONARY}` 适配） |
| `verify_pair.py` | sparrow 首帧 vs atlas 首帧并排画出（脚底线记得减 `miny`） |
| `port_v2.py` | 批量移植：offsets 清零 + flip 跟 VS + 镜像补偿 + 同名姿势配对 |
| `copy_picomix.py` | 把 PicoMix 已实机验证的角色定义整份搬进 base_game |
| `mirror_detect.py` | 剪影比对判断 atlas 美术是否被镜像 |

`port_v2.py` 的环境变量 `FE_REF` 指定原始基准仓库（默认 mobile）。

## 四、当前关键数值（weekend1 舞台实测过）

| 角色 | position | flip_x | camera_position |
|---|---|---|---|
| nene | `[390, 580]`（本体下移 200，音箱不动） | false | `[-150, 100]` |
| tankman | `[400, 210]` | false | `[-100, 220]` |
| tankman-playable | `[400, 210]` | true | `[-300, 220]` |
| pico | `[459, 299]` | true | `[-160, 170]`（用户实机调定） |
| pico-playable | `[12, 299]` | true | `[-14.5, -198.5]` |
| bf | `[203, 549]` | true | `[18, 36]` |
| gf | `[149, 307]` | false | `[0, 0]` |
| dad | `[226, 493]` | false | `[0, 0]` |
| monster / monster-christmas | `[-412, -104]` / `[-412, -40]` | false | `[0, 0]` |
| parents-christmas | `[-61, 388]` | false | `[0, 0]` |
| darnell | `[479, 568]` | false | `[-150, 100]` |
| pico-speaker | `[479, 380]` | false | `[-310, 100]` |
| mom-car / gf-car / gf-christmas | `[232, 405]` / `[149, 308]` / `[409, 343]` | false | `[0, 0]` |

## 五、pico 系列回归清单

- Pico 周（blammed / philly-nice / pico）开局互射：`intro1` → `cock` → `intro2` → `shoot` / `shootMISS`
  是否按原节奏出画面；`cockCutscene` 作为 `cock` 的同帧别名保留。
- PicoMix 全部曲目：base_game 改动不应影响 PicoMix 自带的 `pico-playable` 定义与图集。
- 站位微调入口：`assets/base_game/shared/characters/pico.json` / `pico-playable.json` 的 `position`
  （x 正=右、y 正=下），镜头另调 `camera_position`。
- atlas 角色的 `getMidpoint()` 落在 `x/y`（`frameWidth/Height` 为 0），与 sparrow 的半帧中心不同；
  pico 的 `camera_position` 按 idle 帧半尺寸 `[226.5, 237.5]` 与原 `position` 的差值换算。
- Erect 替身开场用 `Character.getVisualBounds()` 取渲染内容边界算脚底和中心，见 `PhillyErect.hx`。
  过场整体上下微调入口：`PhillyErect.dopplegangerOffsetY`（正数 = 往下，每 +100 下移 100，镜头跟着走）。

## 六、分工约定（用户 2026-12-11 明确）

- **tankman → 改角色**（`position` / `flip_x` / `camera_position` 都写在 `characters/tankman.json`）。
- **nene → 改角色本体**：`characters/nene.json` 的 `position` = `[390, 580]`（比 PicoMix 的 380 再下移 200）。
  实测 nene 会「自己人飞上去 200px 并且和音箱（ABot）分离」，所以要把**人**往下压，
  **音箱不能跟着动**（ABot 位置 = `gfGroup + ABOT_OFFSET`，舞台 `girlfriend` 落点保持 `[1175,200]`）。
- **PicoMix 内容包的 json / 图集不要动**；它和 base_game 共用 `stage` 与 `pico`/`pico-playable` 角色，
  所以改动要落在 base_game 这一侧、并且过一遍 PicoMix 曲目回归。

## 七、第二批坑（stress / week7 暴露）

11. **`loop` 标志必须对齐旧 json** —— V-Slice 的 `looped` 语义与 Psych 不同：
   `idle` 若写成 `loop: true`，角色会自己循环播放、**完全不理会拍子**，
   表现就是"tankman 的 idle 和真 beat 不同步"。Psych 的 `dance()` 每拍 `playAnim('idle')`，
   靠 `loop: false` 让它每拍重播。转换完必须逐条比对 `loop`（已修：tankman/tankman-playable 的 idle；
   bf/gf 的 scared、gf 的 hairBlow）。
12. **`-alt` 动画后缀**：引擎会给 `altAnim` 段落的音符自动加 `-alt`（`PlayState` 里 `animSuffix`），
   谱面事件也会直接 `Play Animation: singDOWN-alt`。PicoMix 的 tankman 用的是 V-Slice 命名
   （`ugh` / `hehPrettyGood`），所以必须补**别名**：
   `singUP-alt → ex_TANKMAN UGH`、`singDOWN-alt → ex_PRETTY GOOD tankman`。
13. **`pico-speaker` 的 atlas 崩溃**：`Character.update()` 的 `case 'pico-speaker'` 里有
   `animation.curAnim.frames.length - 3`，atlas 角色 `animation.curAnim` 恒为 null → stress 直接崩。
   已加 `!isAnimateAtlas && animation.curAnim != null` 守卫。**凡是 `animation.curAnim` / `animation.` 开头的
   访问，atlas 角色都要过一遍。**
14. **`pico-speaker` 的「转枪」靠末尾 3 帧循环**：`isAnimationFinished()` 后要
    `playAnim(name, false, false, 末帧-3)` 重播，枪才会继续转。atlas 版没有 `animation.curAnim`，
   帧数走 `atlas.anim.length`（`FlxAnim.length`）。**只加守卫跳过这段会让枪停住**（实测：打两枪后不转）。
15. **别用"同一符号再注册一条动画"来补 `-alt`**：flxanimate 会把两条动画搅在一起，
   原动画（tankman 的 `ugh` / `hehPrettyGood`）会跟着坏。正确做法是在 `Character.playAnim` 里做回退：
   名字以 `-alt` 结尾且没有该动画时，退回 `singX`。已实现。
16. **图集可以合并**：`monster` / `tankman` 这类角色和它们的变体（`monster-christmas`、
   `tankman-playable`）指向的是**同一份**图集，不要各存一份 —— 让变体的 `image` / `assetPath`
   指向主角色的目录即可（例：`tankman-playable` → `characters/tankman` + `characters/tankman_extra-animations`）。
   注意 lime 不会删除 bin 里已移除的旧目录，要手动清 `export/release/windows/bin/assets/...` 的残留。
17. **额外图集保持 PicoMix 原样，别合并**：`ugh` / `hehPrettyGood` / `laugh` / `beat it` / `augh`
   来自子图集 `characters/tankman_extra-animations`，走 `addExtraAtlas` 这条链是**正常**的
   （PicoMix 一直这么用）。之前判定"图集加载失败"是误判 —— 真正的问题是这些动画**没有触发点**（见第 18 条）。
   曾试过"把子图集合并进主图集"，虽然也能跑，但没必要、且会让资源与 PicoMix 不一致，已回退。

18. **V-Slice 命名缺触发点 → 用 `anim_aliases`（数据驱动，不是叠动画）**：
   原版 tankman 的触发点是 `singUP-alt`（= TANKMAN UGH）和 `singDOWN-alt`（= PRETTY GOOD tankman），
   V-Slice 把它们改名成 `ugh` / `hehPrettyGood`，于是引擎按 altAnim 段请求 `singX-alt` 时**永远没人接**。
   现在角色 json 可以写：
   ```json
   "anim_aliases": { "singUP-alt": "ugh", "singDOWN-alt": "hehPrettyGood" }
   ```
   `Character.playAnim` 先查别名，再退回"去掉 -alt 的普通 sing"。`Character.animAliases` 是通用机制，
   以后任何 V-Slice 角色缺 Psych 触发点都可以这么补，不用改代码。
19. **谱面里别用 `Alt Animation` note，改成 `No Animation` + `Play Animation` 事件**：
   `Alt Animation` 会请求 `singX-alt`，V-Slice 角色普遍没有这个变体（tankman 只有 `ugh` / `hehPrettyGood`）。
   `content/VanillaSongs/Erect/shared/data/ugh/ugh-erect.json` 里那个 t=73058.82 的 note 已改成
   `No Animation`，并补了事件 `["Play Animation", "ugh", "Dad"]`（原 time 保留）。
   以后移植 V-Slice 角色的谱面，遇到 alt note 一律这么处理，别指望 `-alt` 后缀。
