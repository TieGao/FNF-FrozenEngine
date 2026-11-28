<div align="center">
  <img src="docs/img/FrozenEngineLogo.png" width="620" alt="Frozen Engine logo">
  <h1>Friday Night Funkin': Frozen Engine</h1>
  <p>基于 Psych Engine 1.0.4 的分支，主打<b>自定义谱面</b>、重做的 <b>Freeplay</b>，以及一堆日常手感优化。</p>

  <p>
    <a href="https://github.com/TieGao/FNF-FrozenEngine/releases/latest"><b>下载</b></a>
    &nbsp;·&nbsp;
    <a href="docs/tutorials/README-ZH.md"><b>教程</b></a>
    &nbsp;·&nbsp;
    <a href="docs/BUILDING.md"><b>从源码编译</b></a>
    &nbsp;·&nbsp;
    <a href="README.md">English</a>
  </p>

  <p>
    <img src="https://img.shields.io/github/v/release/TieGao/FNF-FrozenEngine?label=version" alt="version">
    <img src="https://img.shields.io/badge/base-Psych%201.0.4-8a2be2" alt="Psych 1.0.4">
    <img src="https://img.shields.io/badge/platform-Windows%20%7C%20Linux%20%7C%20macOS%20%7C%20Android-lightgrey" alt="platforms">
  </p>
</div>

---

我是 TieGao（Ice_Axe），Frozen Engine（FE）的作者。这个项目最早只是我自己玩 Psych、写 Psych mod 时想修的东西和想加的功能，慢慢长成了一个完整引擎。部分功能参考了我喜欢的引擎和 Lua mod，功劳归他们。

**会用 Psych 就会用 FE。** `mods/` 布局、Lua/HScript API、谱面编辑器、菜单逻辑全部沿用，FE 在 Psych 之上加入了许多优化或界面改进，希望你能喜欢。

> [!NOTE]
> 安卓版在独立仓库：**[FNF-FrozenEngine-Mobile](https://github.com/TieGao/FNF-FrozenEngine-Mobile)**。首次启动需要额外导入数据包，见[移动版数据包](docs/tutorials/mobile-data-ZH.md)。

## 快速开始

1. 到 [Releases](https://github.com/TieGao/FNF-FrozenEngine/releases/latest) 下载对应系统的包。
2. 随便解压到一个你能找到他的文件夹
3. 运行 `FrozenEngine.exe`（或其他平台的对应可执行文件）。

发行包带原版本体。四个额外包（Erect、PicoMix、BFMix、Collab）单独下载，如何安装? -->[自定义谱面与内容](docs/tutorials/content-packs-ZH.md)。

想自己编译：见 [docs/BUILDING.md](docs/BUILDING.md)。

## FE 相比 Psych 多了什么

| 方面 | 内容 |
| --- | --- |
| **自定义谱面** | 往 `content/CustomCharts/` 丢一个文件夹，歌就出现在 Freeplay——不用做成 mod、不用包、不用重启。 |
| **内容包** | 官方额外曲目（Erect / PicoMix / BFMix / Collab）解压一个 zip 即装好，游戏内开关，不用重启。 |
| **Freeplay** | 完全重做：来源筛选（Vanilla / Mods / CustomCharts）、搜索、专辑与角色立绘、难度星级、游玩评级、内置音乐播放器。 |
| **Story Mode** | 周目菜单重做，支持按难度记整周成绩，以及整周回放。 |
| **回放** | 录制与回放单局，可从 Freeplay 里浏览。 |
| **性能** | 贴图/内存管理重写、GPU caching、实验性的 **Unlimited FPS** 模式，以及闲置降帧省电。 |
| **手感细节** | 键盘指示器与调色盘、Win10 风格设置、每 mod 独立设置页、长按保护、ms 文本、combo stacking。 |
| **编辑器** | 支持主流音游格式谱面导入、多K Note、更强大的波形显示、谱面来源选择。 |

当前版本截图：

<p align="center">
  <img src="docs/img/MainMenu.png" width="48%" alt="主菜单">
  <img src="docs/img/greatFreeplay.png" width="48%" alt="Freeplay">
</p>
<p align="center">
  <img src="docs/img/replay.png" width="48%" alt="回放">
  <img src="docs/img/source-filter.png" width="48%" alt="Freeplay 来源筛选">
</p>
<p align="center">
  <img src="docs/img/chart.png" width="48%" alt="谱面编辑器">
  <img src="docs/img/Skins.png" width="48%" alt="HUD 选项">
</p>

## 歌曲与内容

`content/` 用来放歌，一个分类一个文件夹：

| 文件夹 | 放什么 |
| --- | --- |
| `CustomCharts/` | **你自己的谱面。** 一个分类一个文件夹、一首歌一个文件夹，进 Freeplay 的 *CustomCharts* 就能看到。 |
| `VanillaSongs/` | 我们做的官方额外包：Erect、PicoMix、BFMix、Collab。像装Mod一样简单 |
| `NMVMODS/` | NightmareVision 的 mod，仅 NMV 构建版可用，一个 mod 一个文件夹。 |

一首自定义谱面就是三个文件：

```text
content/CustomCharts/<分类>/<歌名>/
├─ <歌名>.json      # 谱面
├─ Inst.ogg         # 伴奏
└─ Voices.ogg       # 人声
```

完整规则、音频别名与 NMV 包结构：**[自定义谱面与内容](docs/tutorials/content-packs-ZH.md)**。

## 文档

| 文档 | 面向 |
| --- | --- |
| [教程索引](docs/tutorials/README-ZH.md) | 从这里开始 |
| [快速上手](docs/tutorials/getting-started-ZH.md) | 安装、首次启动、菜单、装 mod |
| [自定义谱面与内容](docs/tutorials/content-packs-ZH.md) | 放自己的谱面、装额外包、NMV mod |
| [移动版数据包](docs/tutorials/mobile-data-ZH.md) | 安卓首启数据导入（BootData） |
| [编译说明](docs/BUILDING.md) | 从源码构建 |
| [引擎 API 指南](docs/DevelopDocs/engine-api-guide.md) | 内部结构与扩展点 |

每篇中文教程都与英文版同目录并列，文件名为 `*-ZH.md`。

## Mod

- Lua 与 HScript（Iris）脚本，入口与 Psych 一致。
- mod 放在 `mods/`，加载顺序由 `modsList.txt` 决定——游戏内 Mods 菜单两样都能管。
- mod 注册设置后，Options 里会出现它自己的设置页。

## 致谢

Frozen Engine 是 Shadow Mario 的 [Psych Engine](https://github.com/ShadowMario/FNF-PsychEngine) 分支。Friday Night Funkin' 版权归 [FunkinCrew](https://github.com/FunkinCrew/Funkin)。

**Psych Engine**
* Shadow Mario — 主程序与 Psych Engine 负责人
* Riveren — 主美术/动画

**Psych 特别致谢**
* bbpanzu — 前团队成员（程序）
* crowplexus — HScript Iris、Input System v3 及其他 PR
* Kamizeta — Psych 吉祥物 Pessy 的创作者
* MaxNeton — 加载界面彩蛋美术/动画
* Keoiki — Note splash 动画与拉丁字母
* SqirraRNG — 崩溃处理与谱面编辑器波形基础代码
* EliteMasterEric — 运行时 shader 支持及其他 PR
* MAJigsaw77 — .MP4 视频加载库（hxvlc）
* iFlicky — Psync、Tea Time 及部分音效作曲
* KadeDev — 谱面编辑器修复及其他 PR
* superpowers04 — Lua JIT fork
* CheemsAndFriends — FlxAnimate 作者
* Ezhalt — Pessy 彩蛋音效
* MaliciousBunny — Final Update 视频

**Frozen Engine**
* TieGao（Ice_Axe）— 作者与维护者
* 所有报 bug、画谱、以及忍受实验性构建的人

---

*JUST ENJOY THE ENGINE LOL <3*
