# 快速上手

玩过 Psych Engine 的话，这一页不会有任何意外。它只讲最短路径：把游戏跑起来、认路、装 mod 不出事。

## 安装

### 下载发行包（推荐）

1. 打开 [Releases](https://github.com/TieGao/FNF-FrozenEngine/releases/latest)。
2. 下对应系统的压缩包：

   | 平台 | 文件 |
   | --- | --- |
   | Windows | `FrozenEngine-Windows.zip` |
   | Linux | `FrozenEngine-Linux.zip` |
   | Linux ARM64 | `FrozenEngine-Linux-arm64.zip` |
   | macOS Intel | `FrozenEngine-macOS-x86_64.zip` |
   | macOS Apple Silicon | `FrozenEngine-macOS-arm64.zip` |

3. 解压到一个**有写权限**的目录。**别放 `C:\Program Files`**——游戏要在自己旁边写存档、日志和列表文件。
4. 运行：

   ```text
   Windows: FrozenEngine.exe
   Linux:   ./FrozenEngine
   macOS:   FrozenEngine.app
   ```

没有安装程序，不写注册表。卸载就是删文件夹。存档在系统的应用数据目录，不在游戏目录里。

> [!NOTE]
> macOS 构建没有签名。首次启动请右键 → **打开**，而不是双击；或者到「系统设置 → 隐私与安全性」里放行。

### 从源码编译

见 [docs/BUILDING.md](../BUILDING.md)。需要 Haxe 4.3.4+，Windows 上还要装带 C++ 工作负载的 Visual Studio 2022。首次编译留出 15–30 分钟。

### 安卓

安卓版是独立仓库：[FNF-FrozenEngine-Mobile](https://github.com/TieGao/FNF-FrozenEngine-Mobile)。首次启动多一步数据导入，见[移动版数据包](mobile-data-ZH.md)。

## 第一次启动会生成什么

首次运行会在可执行文件旁边建出这些东西：

```text
FrozenEngine.exe
assets/              # 引擎资源（别改）
content/             # 内容包与自定义谱面
mods/                # 你的 mod
contentList.txt      # 分类与曲包开关
modsList.txt         # mod 加载顺序与开关
logs/                # 运行日志
```

`contentList.txt` 和 `modsList.txt` 一般不用手改——游戏内菜单会替你写。

## 菜单

主菜单四个入口，加一个 Options：

![主菜单](../img/MainMenu.png)

| 入口 | 作用 |
| --- | --- |
| **Story Mode** | 按顺序打周目。整周成绩按难度记录，打完的周可以整周回放。 |
| **Freeplay** | 任选歌曲。左侧来源筛选：*Vanilla*（原版周 + 内容包）、*Mods*、*CustomCharts*。 |
| **Mods** | 两个页签：**MODS** 管 `mods/`，**CONTENT** 管 `content/`。开关、排序、进各自设置。 |
| **Credits** | 致谢与链接。 |
| **Options** | 其他全部：玩法、画面、语言、键位、音符颜色、HUD。 |

### 按键

默认键位，全部可在 Options → Controls 里改：

| 操作 | 键盘 |
| --- | --- |
| 菜单移动 | 方向键或 W A S D |
| 确认 | Enter |
| 返回 | Esc 或 Backspace |
| 暂停（打歌中） | Enter 或 Esc |
| 音符（4K） | W A S D 或 ↑ ← ↓ → |

音符键和菜单键是两套独立绑定，只是默认值重合，改一个不会影响另一个。5K–9K 谱面在 Options → Controls 里有各自独立的键位行。

### 值得动几下的设置

- **Language** —— 支持 English、Português (BR)、简体中文、繁體中文，切换不用重启。
- **下隐 / Middlescroll** —— 在 Gameplay 分组。
- **Note offset / Combo offset** —— 对时对不准就在这里调，别靠感觉硬背。
- **GPU caching** —— 在 Graphics。除非在排查贴图丢失，否则保持开启。
- **Unlimited FPS** —— 实验性功能，解除帧率上限并关掉 vsync；显示器扛得住撕裂再开。旁边的 **Idle FPS Saver** 会在你停止操作后自动降帧，笔记本上通常更划算。
- **键盘指示器配色** —— Customize → Keyboard，四轨各自取色。

![Options 设置](../img/Options.png)

设置项改完立即保存，没有「应用」按钮。

## 装 mod

1. 把 mod 文件夹放进 `mods/`：

   ```text
   mods/
   └─ MyMod/
      ├─ data/
      ├─ images/
      ├─ songs/
      └─ scripts/
   ```

   文件夹名就是 mod 的身份，启用之后别再改名。

2. 启动游戏，进 **Mods**，停在 **MODS** 页签。
3. 用开关启用它。会提示需要重启——**mod 是在启动时挂载的，必须重启**。
4. 重启后，mod 的歌出现在 Freeplay 的 *Mods* 来源下；如果它注册了设置，Options 里会多出对应页面。

![Mods 菜单](../img/ModsMenu.png)

加载顺序有意义：`modsList.txt` 里靠前的 mod 会覆盖靠后的。用 Mods 菜单里的移动按钮调顺序，然后重启。

### mod 和内容的区别

- **mod** 放在 `mods/`，会覆盖引擎资源，能挂到歌曲、角色、舞台上——**要重启**。
- **内容** 放在 `content/`：自己的谱面在 `CustomCharts/`，官方额外包在 `VanillaSongs/`，NMV mod 在 `NMVMODS/`。**不用重启**，也不会覆盖自身之外的东西。

判断方法：下载的包如果是 mod 的布局（`scripts/`、`data/`、替换引擎图片），那是 mod；如果是一个装着谱面和音频的歌曲文件夹，那是自定义谱面。完整规则见[自定义谱面与内容](content-packs-ZH.md)。

## 存档

存档、分数、回放和设置都在系统的应用数据目录：

```text
Windows: %APPDATA%\ShadowMario\FrozenEngine\
Linux:   ~/.local/share/ShadowMario/FrozenEngine/
macOS:   ~/Library/Application Support/ShadowMario/FrozenEngine/
```

删掉这个目录等于全部重置：分数、周目进度、设置、回放、解锁内容。在乎成绩的话，换构建之前先备份。

回放单独存放，移动版刻意放在游戏目录之外，避免被随意改动。

## 出问题时

1. 先看可执行文件旁的 `logs/`——最后几行通常会指名缺失的文件或报错的脚本。
2. 加了某个 mod 后启动即崩，就把那个 mod 文件夹移走再试。坏 mod 在挂载阶段就会失败，早于主菜单。
3. 谱面能加载但没声音，对照[命名速查](content-packs-ZH.md#命名速查)检查文件名。
4. 有声音但黑屏，到 Options → Graphics 关掉 GPU caching 再重启。

报 bug 请走 [Issues](https://github.com/TieGao/FNF-FrozenEngine/issues)，附上日志和系统版本。
