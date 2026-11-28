# 自定义谱面与内容

玩家不写 mod 就能加的东西，全都在 `content/` 下。这篇讲三个大分类分别干什么、谱面怎么装、官方额外包丢哪里，以及 NMV 构建版里 NMV mod 怎么用。

## 三个分类，三种用途

`content/` 在运行时扫盘。它的**直接子目录是大分类**，不是曲包：

| 分类 | 用途 | 谁用 |
| --- | --- | --- |
| `CustomCharts/` | 玩家自己的谱面。一个分类一个文件夹，一首歌一个文件夹。 | 你 |
| `VanillaSongs/` | 官方额外曲目，我们制作发行。 | 我们 |
| `NMVMODS/` | NightmareVision 的 mod，仅 NMV 构建版。 | NMV 玩家 |

这些分类会出现在 Mods 菜单的 **CONTENT** 页签里，逐项可开关。谱面和曲包都**不是** mod：不覆盖引擎资源，开关也不需要重启。

![CONTENT 页签](img/content-tab.png)

## 自定义谱面

这是给玩家的部分：丢一个文件夹进去，就多一首歌。

```text
content/CustomCharts/<分类>/<歌名>/
├─ <歌名>.json      # 谱面，必须和文件夹同名
├─ Inst.ogg         # 伴奏
└─ Voices.ogg       # 人声
```

这是最小配置。细节：

- **分类**随便起名，它会成为 Freeplay 里 *CustomCharts* 来源下的一项。按曲包分、按作者分、按难度分都行。
- **`<歌名>.json` 必须和歌曲文件夹同名**，加载器靠这个配对谱面和音频。`MySong/` 配 `mysong.json` 是加载不出来的。
- **音频别名**：伴奏认 `Inst.ogg` 或 `audio.ogg`（osu 默认）；人声认 `Voices.ogg`、`vocals.ogg` 或 `vocal.ogg`。
- **多难度**：`<歌名>-<难度>.json`，全小写，和基础谱面放一起，例如 `MySong-hard.json`。只有 `MySong.json` 时按默认难度处理。
- **一首歌一个文件夹**。别把两首歌塞一起，也别把谱面直接扔在分类目录下。

在哪找：Freeplay → 来源筛选 → **CustomCharts** → 你的分类。难度页签来自你提供的谱面文件。

想整体隐藏一个分类又不删文件，去 Mods → **CONTENT** 里关掉它。

## 官方额外包

四个额外包和引擎**分开发行**，因为体积大：

```text
FrozenEngine-Erect-extra.zip
FrozenEngine-PicoMix-extra.zip
FrozenEngine-BFMix-extra.zip
FrozenEngine-Collab-extra.zip
```

解压到**可执行文件所在目录**。压缩包里自带 `content/VanillaSongs/<包名>/` 这一层，解完就是：

```text
FrozenEngine.exe
content/
└─ VanillaSongs/
   ├─ Erect/
   ├─ PicoMix/
   └─ ...
```

到此为止，包内部的东西你一律不用管。两件需要知道的事：

- **PicoMix 依赖 Erect**：两个都要装、都要启用，否则 PicoMix 的舞台和角色会缺。
- **在 Freeplay 的位置**：来源筛选 → **Vanilla** → 选具体的包，或 **ALL VANILLA** 看全部。开关在 Mods → **CONTENT**，不用重启。

解压完却没出现，基本可以断定变成了 `content/VanillaSongs/Erect/content/VanillaSongs/Erect/`，见下面的常见错误。

### 版本号

每个包根目录带一份 `pack.json`，写明它自己的版本和最低引擎要求：

```json
{
  "name": "Erect",
  "version": "1.0.0",
  "minEngineVersion": "0.6.12"
}
```

`version` 是包版本，`minEngineVersion` 是能正常跑这个包的最低引擎版本（可以省略，省略即不检查）。

在哪看：Mods → **CONTENT**，卡片名字下面有一行 `v1.0.0`；选中后在右侧详情面板的右上角也能看到，格式是 `v1.0.0   (engine >= v0.6.12)`。**当前引擎版本低于包要求时这行会标红**，说明包更新了、引擎该跟上，或者反之。

更新包时整包覆盖即可（`pack.json` 会跟着一起换，版本号自然更新）。对照发布页写的最新版本号，就知道自己装的是不是旧版。旧的包如果没有 `pack.json`，就不显示版本行，也不做引擎检查——不影响使用。

## NMV mod（NMV 构建版）

NMV 构建版里，`content/NMVMODS/` 用来装 NightmareVision 的 mod，一个 mod 一个文件夹：

```text
content/NMVMODS/<mod>/
├─ meta.json              # { "name": "...", "description": "..." }
├─ data/weeks/*.json      # 周定义，NMV 格式
├─ songs/<歌>/            # Inst.ogg / Voices.ogg / data/normal.json / <歌>.hx
├─ scripts/               # 全局脚本，随 PlayState 加载
├─ stages/                # 舞台 json / hx
└─ images|music|sounds|shaders|fonts|data/
```

最小只需要 `meta.json`、`songs/`、`data/weeks/` 三样，其余是该包可以引用的可选资源。

**装法**：把 NMV 发行包里 mod 的 `content/<mod>/` 整棵拷进 `content/NMVMODS/<mod>/`。结构一样，只是深一层。安卓上也可以把这棵目录打成 zip（顶层是 `content/NMVMODS/<mod>/`），用 BootData 当普通数据包导入。

**玩法**：Freeplay → 来源筛选 → **NMVMODS** → 选包。这一项只在至少装了一个包时出现，列表里显示的名字取自 `meta.json`，不是文件夹名。选中某个包时，Freeplay 只列这个包自己的歌。

**难度页签**从包内谱面自动收集，不靠周文件声明：`songs/<歌>/data/<难度>.json`（或 `songs/<歌>/<难度>.json`）里有几个，就有几个页签，默认难度排最前。加一个谱面文件就多一个页签。

两个限制要知道：

- 包是整体解锁的。NMV 的 Cosmicube / 豆子解锁系统没有移植。
- 周 JSON 加载时会做字段转换（NMV 的歌元组多一个立绘位）。别照着 FE 里显示的结果去手改周文件，要改就按 NMV 的格式改。

NMV 功能以移动版仓库的 **`NMV-Features`** 分支为准，桌面另有一条 NMV 分支。常规发行版没有接这套，那边的 `content/NMVMODS/` 只是占位目录。

## 常见错误

**谱面完全不出现**

- 层级少了：`content/CustomCharts/MySong/`（缺分类这一层）。
- 谱面直接放在分类目录下，没有套歌曲文件夹。

**歌列出来了但进不去，或者没声音**

- 谱面名和歌曲文件夹名不一致（`MySong/` 配 `mysong.json`）。
- 音频文件名不是 `Inst` / `Voices`——`inst`、`Instrumental`、`Inst (1)` 都会被当成别的文件。
- 多难度：文件必须是 `<歌名>-<难度>.json`，全小写。

**额外包不显示**

- 解压了两层：`content/VanillaSongs/Erect/content/VanillaSongs/Erect/`。
- 只拖了包里层的文件夹，丢了 `content/VanillaSongs/` 这段路径。
- 包被禁用了，去 Mods → **CONTENT** 看。

**PicoMix 的歌坏了**

- Erect 没装，或者装了但被禁用。

**NMV 包不出现**

- 你用的是常规构建版。NMVMODS 只在 NMV 构建版生效。
- 少了一层：`content/NMVMODS/songs/...` 而不是 `content/NMVMODS/<mod>/songs/...`。
- `meta.json` 缺失或格式不对——读不到名字的包会被跳过。

**开关没反应**

- 你在 **MODS** 页签，不是 **CONTENT**。mod 要重启，内容不用。
- `contentList.txt` 只读，或者游戏装在 Program Files 下。挪到可写目录。

## 排错

- 游戏会在可执行文件同级写日志，扫盘问题在菜单出现之前就已经记进去了。
- Freeplay 每次进入都重扫 `content/`，所以加完/删完谱面，回主菜单再进 Freeplay 就行，不用重启。
- 整个包正常、只有某一首歌坏了，用谱面编辑器直接打开那首——缺音频、段数据异常这类问题在编辑器里报得比游戏内清楚。
- 删掉 `contentList.txt` 会在下次启动时把所有开关重置为启用，不会删任何文件。
