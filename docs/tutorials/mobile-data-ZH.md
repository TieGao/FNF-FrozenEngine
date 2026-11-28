# 移动版：数据包与 BootData
Psych Engine Mobile原做法是将资源都丢入APK中 但为了可修改性 开局会有复制界面将APK/ipa的文件再次复制一份 导致双倍占用
现在 我们将原版歌曲资源腾出来 仅保留基础必备运行资源 您可以选择忽略原版资源只玩mod
但是想玩原版歌曲甚至是Erect/PicoMix/BfMix/联动 那就接着往下看

桌面版只有想要玩额外包时才需要手动安装剩下的，基础歌曲已经内置好了。

## 为什么多这一步

| 内容 | 放在哪 | 谁负责放 |
| --- | --- | --- |
| 引擎资源（UI、字体、shader、触屏控件） | 数据根 | APK 首次启动自动铺好 |
| 原版游戏数据（`assets/week2` 等） | 数据根 | **你自己**，通过数据包 |
| 内容包（`content/VanillaSongs/*`） | 数据根 | 可选，通过数据包 |
| Mod（`mods/*`） | 数据根 | 可选，通过 zip 或文件管理器 |

游戏检查的标记是 `assets/week2`。这个目录缺失时，主菜单会弹通知，部分歌曲会拒绝启动。

![缺基础数据的通知](img/bootdata-notice.png)

## 该下哪个文件

在 APK 同一个 release 页：

| 文件 | 内容 | 大小 | 必装？ |
| --- | --- | --- | --- |
| `FrozenEngine-mobile-base.zip` | 原版游戏数据，解到 `assets/` | 约 450 MB | **是**，至少装一次 |
| `FrozenEngine-Erect-extra.zip` | `content/VanillaSongs/Erect` | 约 250 MB | 可选 |
| `FrozenEngine-PicoMix-extra.zip` | `content/VanillaSongs/PicoMix`（依赖 Erect） | 约 120 MB | 可选 |
| `FrozenEngine-BFMix-extra.zip` | `content/VanillaSongs/BFMix` | 约 20 MB | 可选 |
| `FrozenEngine-Collab-extra.zip` | `content/VanillaSongs/Collab` | 约 25 MB | 可选 |
| `FrozenEngine-mobile-customcharts.zip` | `content/CustomCharts` | 约 20 MB | 可选 |

部分构建还会提供 `FrozenEngine-mobile-content-<包>.zip` 和把全部内容打在一起的 `FrozenEngine-mobile-data-full.zip`，目录结构等价——按你下的那个 release 实际提供的文件来。

`-extra.zip` 和桌面版手动安装的是同一批文件，格式完全一样，两个平台都能导。

把 zip 留在手机上就行（下载目录即可），不需要自己解压，只要通过游戏内简单的几个步骤 游戏就会自动帮你部署 并安装好。

## 导入

1. 启动游戏。缺基础数据时主菜单会显示通知——点它。
2. 也可以随时从 **Mods 菜单 → IMPORT DATA** 进入。（是的没错，它还能识别大部分 mod，甚至支持 7z、rar 压缩格式）
3. 界面会显示当前数据根和已经装了哪些东西。
4. 点 **Import more data / mod packs**。

![BootData 导入界面](img/bootdata-import.png)

5. 用系统文件选择器挑一个 zip（或 rar/7z，见下文）。
6. 游戏先预扫压缩包结构，再解压并显示进度。大包在慢速存储上要几分钟。

![导入进度](img/bootdata-progress.png)

结束时会给出其中一种提示：

| 提示 | 含义 |
| --- | --- |
| Import finished | 该写的都写完了 |
| Content pack imported. Base game data is still missing | 你只导了曲包，没导 `mobile-base`，补导基础包 |
| Data pack incomplete (base game data missing) | 包里没有 `assets/week2`，选错文件或下载不完整 |

导完基础数据后重启游戏。内容包和 mod 在进 Freeplay 时就会重新扫描，可以不重启。

## 导入器认什么结构

解压之前会先校验结构：

- **官方包**顶层必须是 `assets/`、`content/` 或 `mods/`，其他顶层条目会被拒绝，报 "unexpected file in data pack"。
- **玩家 mod 包**会被识别并重映射到 `mods/<zip 文件名>/`，所以根目录直接是 `data/`、`images/`、`scripts/` 的 zip 也能用。
- 外面多套一层文件夹的，会自动剥掉。
- 垃圾文件（`__MACOSX`、`.DS_Store`、`Thumbs.db`、`desktop.ini`）静默跳过。

所以最稳的做法：下官方包，别重新打包，别改内层文件夹名。

### rar 和 7z

安卓版通过原生解码层读 `.rar` 和 `.7z`，不限于 zip。设备不支持某种格式时游戏会直接说明，不会静默失败。但是首先推荐您使用zip以避免潜在的兼容问题。

## 数据落在哪里

```text
/sdcard/.FrozenEngine/          # 数据根
├─ assets/                      # 引擎 + 原版游戏数据
├─ content/
│  ├─ VanillaSongs/
│  └─ CustomCharts/
├─ mods/
├─ contentList.txt
└─ modsList.txt
```

两个例外：

- **回放**放在了应用私有目录中，这是为了防止作弊的刻意的设计。
- 老版本把数据放在私有目录的，首次启动会自动迁移：整树拷贝，并跳过新包已有的文件，旧资源不会覆盖新版。

别把 `assets` 挪进 `content`，也别把 `mods` 塞进 `assets`。规则和桌面版一样。

## 首次导入之后怎么管

- **开关**内容包和桌面版一致：Mods 菜单 → **CONTENT** 页签，不用重启。
- **删除**某个包，就是用文件管理器把数据根里对应文件夹删掉；下次启动 `contentList.txt` 里那条会自动消失。
- **更新**包时直接重导，会覆盖同路径文件、保留其他内容，覆盖旧版本是安全的。

## 常见问题

**一直提示 "Base game data not installed"**

- 你只导了内容包。补导 `FrozenEngine-mobile-base.zip`。
- 导入被中断。重新导一次；写入失败时游戏会停下来并列出前几个失败文件。

**提示无法识别压缩包**

- zip 外面多包了一层，且内层没有可识别的根目录。在电脑上解一次、把里面内容重新打成 zip，或者干脆用官方包。
- 你改过包里的文件夹名（`assets` 改成 `Assets` 之类）。大小写敏感。

**用 zip 导进来的 mod 在游戏里找不到**

- 它们被重映射到了 `mods/<zip 文件名>/`。去 Mods 菜单看，启用后重启。

**导入到一半空间不足**

- 光基础包压缩后就有约 450 MB，解压后更大。导入前留出至少 2 GB。

**文件管理器里找不到数据根**

- `.FrozenEngine` 以点开头，是隐藏目录。先在文件管理器里开启「显示隐藏文件」。
- Android 11+ 还受分区存储限制。用游戏内的导入流程（它有自己的访问权限），或者给文件管理器授予 MANAGE_EXTERNAL_STORAGE。
