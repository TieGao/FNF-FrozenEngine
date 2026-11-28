# libhxcpp 6.0.1 vs hxcpp（FE fork）全量比对

> 取样时间：2026-11-27 09:40。对象：`openfl/libhxcpp` @ `844f0188`（v6.0.1）与
> `TieGao/hxcpp` @ `4d47b13a`（= HaxeFoundation `8f1b9ffa` 2026-11-23 + 2 个本地提交，4.3.184）。
> 工作区未改动；只对 `E:/HaxeToolkit/haxe/lib/libhxcpp/git` 做了 fast-forward（75237a2 → 844f0188）。

## 0. 结论先行

- **桌面 x64：净收益，以"修 bug"为主，不是换架构。** 可以切，但必须先在 CI 并行跑一轮 + 实机 soak。
- **Windows ARM64：现在不要切。** 唯一硬伤在 arm64 的 MSVC setup 脚本：libhxcpp 仍走 `VsDevCmd -arch=arm64`，而这正是 fork 在 2026-11-08 实测会"静默不产 cl.exe"、改用 `vcvarsall amd64_arm64` 的那条路；且 libhxcpp 的 CI 矩阵不覆盖 Windows ARM64（只有 Win 32/64、macOS x86_64/arm64、Linux 32/64）。
- **唯一"吃不到"的是增量 GC 这个新模式**：它与 FE 的 `-D HXCPP_GC_GENERATIONAL` 互斥（宏里直接 `fatalError`）。**分代 GC 本身的修复与优化全部吃得到**（见 §4.3.1），而且这是 GC 侧的主收益。cppia JIT 与 FE 的 Lua/HScript mod 体系无关（676 条变更里 146 条是 cppia/script）。
- **代价不是"功能倒退"，而是 6 件接入/回归工作**：arm64 setup 补丁、GC/内存回归、预编译 ndll 实机验证、CI 脚本改造、首轮全量重编、上游同步依赖 OpenFL。

## 1. 快照

| 项 | libhxcpp | hxcpp（FE fork） |
|---|---|---|
| 仓库 | `openfl/libhxcpp` | `TieGao/hxcpp`（上游 `HaxeFoundation/hxcpp` + 2 提交） |
| 版本 | **6.0.1** | 4.3.184 |
| tip | `844f0188`（2026-11-26 15:47 -0500） | `4d47b13a`（2026-11-25 00:37 +0800） |
| 共同祖先 | **无**（`git merge-base` 为空，历史被重建过） | — |
| `binaryversion` | 48 | 48 |
| 安装方式 | haxelib 名 `libhxcpp`，`haxelib run libhxcpp setup` 把 `hxcpp` 重定向过来；`off` 可一键还原 | `haxelib git hxcpp <fork>` |
| haxelib.org | 只到 **6.0.0**（6.0.1 仅在 GitHub Release） | 4.3.184 在册 |
| CI | **687 次运行**；最新 release `45893582758` success（2026-11-26 21:34Z），产物 win/mac/linux | **0 次**（fork 删了 `.github`，靠上游 4.3.184 的 CI 背书） |
| 解压体积 | 82 MB | 62 MB（多出的主要是 MacArm64 Cppia + 1427 个 test 文件） |
| 本地状态 | `haxelib dev hxcpp` 已指向这里；本次快进到 6.0.1 | 仅作比对基线，未被 FE 构建使用 |

本次实际"拉取"的东西：

- `libhxcpp-6.0.1.zip`（GitHub Release，21.79 MB）→ 解压到临时目录做全量文件比对；
- `git fetch` 并快进本地 checkout 到 `844f0188`；
- 用 libhxcpp 6.0.1 对 FE 做类型检查：`EXIT=0`（通过）；
- FE 远端 `origin/main` 与本地一致（`560b51fe`），无需 pull。

## 2. 两个东西是什么关系

libhxcpp 是 OpenFL 团队（Dimensionscape / singmajesty）接手的 hxcpp 延续分支，不是 HaxeFoundation 仓库的 fork：

- 独立 haxelib 名 `libhxcpp`，靠 `haxelib dev hxcpp <libhxcpp>` 让所有 `-lib hxcpp` 的库（lime/openfl/flixel/hxvlc…）无感切换；
- 保持 `binaryversion: 48`，即 ndll 的 C API 级别不变；
- 但 **git 历史与 hxcpp 无共同祖先**，不能 `git merge upstream/master`。上游修复只能等 OpenFL 移植（或自己 patch）。
- 版本宏有坑：仓库里的 `extraParams.hxml` 还写着 `6.0.0`，`6.0.1` 只在发布打包时由 `release.yml` 重写。所以 dev/git 安装时 `haxelib path hxcpp` 会打印 `libhxcpp 6.0.0`（本次实测），代码里若判断版本号会踩到。

## 3. 体量与差异地图

- 文件：libhxcpp 2481 个 vs fork 985 个（其中 test 1427 vs 18）。
- 两边同名文件 602 个，**内容不同 238 个**（已归一化 CRLF/LF；直接比字节会虚高到 274）。
- 只看运行时 + 构建工具 + 工具链（`src/ include/ hxcpp/ tools/ toolchain/`）：**174 个文件、29,404 行增删**。
- `Changes.md` 的 6.0.0 段有 **676 条**：其中 cppia/script 相关 146 条、Windows 相关 84 条、GC 相关 155 条。

改动量前 12（归一化后）：

| 文件 | 增删 | FE 是否走这条路径 |
|---|---:|---|
| `src/hx/gc/Immix.cpp` | 4859 | **是**（一切分配） |
| `src/String.cpp` | 1829 | **是** |
| `src/hx/libs/std/Socket.cpp` | 1763 | 否 |
| `src/hx/cppia/Cppia.cpp` | 1312 | 否 |
| `src/hx/cppia/CppiaModule.cpp` | 1134 | 否 |
| `src/hx/libs/std/Process.cpp` | 1117 | 少量（开链接/外部程序） |
| `src/hx/libs/mysql/*` | 1733 | 否 |
| `src/hx/libs/ssl/SSL.cpp` | 714 | 否 |
| `src/hx/StdLibs.cpp` | 602 | **是**（trace/print/random） |
| `src/Array.cpp` | 566 | **是** |
| `src/hx/libs/std/File.cpp` | 542 | **是**（mod 扫描/存档） |
| `src/hx/Hash.h` | 510 | **是**（Map/ObjectMap） |

第三方库：

| | libhxcpp | fork |
|---|---|---|
| mbedTLS | **3.6.7**（TLS 1.3、会话恢复） | 2.28.2 |
| sljit（仅 cppia JIT） | 0.95（上游原版） | 0.93 + 本地补丁 |
| pcre2 | 10.42（有补丁） | 10.42 |
| zlib | 新增 `ZLibChecksum.cpp` / `ZLibMemory.hpp` | — |

工具链/构建：

- `build-tool`：`BuildTool.hx` +465、`Builder.hx` +698；新增 PGO / Progress / Release / Redirect 工具；`run.n` 40KB → 62KB；支持 API level 500 与 Haxe 版本映射。
- MSVC：新增 clang-cl（`HXCPP_MSVC_LLVM`）、PGO（`HXCPP_PGO_*`）、ASan/fuzzer、`-bigobj` 常开、`mt.exe` 可换；arm64 对象目录从 `msvc*-armarm64` 修正为 `msvc*arm64`。
- 移除：`haxelib.xml`、`src/hx/atomic/*.cpp`（改成 header-only `AtomicInt.hpp`）、`toolchain/haxe-target-atomic.xml`、`project/compile-cppia-arm64.hxml`。
- 新增：`toolchain/msvc-winrt-arm64-setup.bat`、`hxcpp/IncrementalGcConfig.hx`、`hxcpp/gc/Incremental.hx`。

## 4. 对 FE 的收益（按 FE 真正会走的路径挑）

### 4.1 崩溃 / 稳定性（净增，已核对）

| 项 | 说明 | fork 是否也有 |
|---|---|---|
| `Date.now()` 2038 溢出 | fork 仍是 `(double)((long)(...))`，Windows 上 `long` 是 32 位，2038 后回 1902；libhxcpp 改 `__int64` 并重写 civil-date 换算 | **没有** |
| trace/print 阻塞拖死全进程 | 输出在 GC-free 区内写；控制台选中文本/管道无人读时，不再让所有线程等 GC | **没有**（`OutputZone` 只在 libhxcpp） |
| 线程内未捕获异常 | 打印异常并结束该线程，而不是整进程静默消失 | 未核对 |
| 退出期竞态 | `cpp.Lib.load` 失败的线程在 exit 时崩（约 1/100 次）；改用 Win32 读 haxelib 文件 | 未核对 |
| 栈溢出/异常栈 | 未捕获 `throw null`、finalizer 抛异常、`CallStack.exceptionStack()` | 未核对 |
| Windows 8.1/10<1607 | 不再静态导入 `GetThreadDescription`（缺失入口点导致起不来） | 未核对 |

### 4.2 Windows 路径 / 编码（FE 的 mod 场景高发）

- `FileSystem.readDirectory`：`\\?\` 扩展长度路径、`MAX_PATH` 边界、读到一半失败不再当成功返回；`Sys.programPath` 不再截断 259 字符；`FileSystem.fullPath` 不再返回未初始化内存。
- 非 ASCII Windows 家目录不再破坏 haxelib / ndll 查找（中文用户名 + 中文安装路径，玩家环境很常见）。
- `cpp.Lib.load` 在 Windows ARM64 上找 `WindowsArm64` 而不是 `Windows64`（这条**两边都有**，fork 已含上游修复）。

### 4.3 内存 / GC

- **Immix 重写 4859 行**：移动 GC 的堆损坏、GC 期间线程启停、`HXCPP_GC_BIG_BLOCKS`、把 block 内的一段当大对象释放（`StringTools.urlEncode` 3998 字符可触发）等。
- 字符串数据不再强制 8 字节对齐、短字符串省 4 字节、字符串尾带 hash 记忆槽；`Map<Int>` 每项省 8 字节。
- `Gc.compact()` 的语义被**明确保留**：只有显式 compact 才把空组还给系统（`Gc.run(true)` 不会）——FE `Paths.hx` 里"释放贴图后 compact 才真正还显存"的假设继续成立。
- `Changes.md` 给出的基准（vs hxcpp 4.3.53，不是 4.3.184；且 `gc_pauses` 是**默认非分代**跑法，FE 的分代模式见 §4.3.1）：string 分配 2.08x、`Map` 对象键 7.18x、字符串键 1.31x、StringBuf 1.56x、GC 最慢 0.1% 的停顿 2.56x；小对象分配 0.97x、Int 键 Map 0.97x、排序 0.95x（在噪声内）；峰值内存中位 1.03x、最差 0.77x。

### 4.3.1 分代 GC 的专属收益（FE 正在用的模式）

FE 的 `project.xml:229` 定义了 `HXCPP_GC_GENERATIONAL`，所以下面这些**全部吃得到**，而且是切 libhxcpp 最硬的理由之一。fork 侧完全没有这套机制：`YoungStore` / `mYoungLogged` / `sYoungObjectIds` / `sYoungZombieCandidates` 在 4.3.184 里都不存在（已 grep 确认）。

**机制**：老数组/老 Map 写入 young 值时，不再"整只记为 remembered"（下次 minor 全扫），而是把 young 值记进 per-array/per-map 的 `mYoungLogged`（≥1024 元素才启用；超过长度 1/32 才退回整只记录）；minor 时只扫"上次集合以来"新注册的 finalizer / weak ref / obj_id / doNotKill。

**正确性（FE 现在就可能踩）**

| 项 | 数字 / 后果 |
|---|---|
| 写屏障数据竞争（两线程写同一老数组） | TSan 报的；屏障读 mark 字节与 young 计数都是非原子 |
| 释放后的老大 buffer 被保留 | 256MB 的 1MB buffer churn：91MB → 17MB |
| ≥4000 字节大对象的成员漏标 | 对象被提前释放；分代下标记它还会破坏 block 元数据 |
| `_hx_gc_freeze` 在 nursery 下 | 4000 字节以上字符串复制 0 字节，读越界 |
| 线程槽 / scratch 数组被回收 | 线程对象构造期间被晋升，数组没走屏障 → 悬空 |
| 新 attach 线程没有 remembered set | 下一次分代收集直接崩 |
| 写屏障缺口 | String、enum 参数、动态迭代器、File 错误、socket select 结果等 |

**性能（minor collection，before → after，均来自 Changes.md）**

| 场景 | before | after |
|---|---:|---:|
| 空闲 minor | 0.02 ms | 0.005 ms |
| 25 万个 `Gc.doNotKill` | 9–15 ms | <0.1 ms |
| 50 万个 `__hxcpp_obj_id` | 37–59 ms | 0.03 ms |
| 100 万项 `WeakMap<K,Int>` | 57 ms | 19 ms |
| 老 100 万项 IntMap 写入 1 个 young 值 | 1.5 ms | 0.057 ms |
| 老 419 万元素数组写入 1 个 young | 3.0 ms | 0.11 ms |
| 65,536 个 3.9KB 常驻 buffer | 0.66 ms | 0.23 ms |
| 131,072 个 4KB 常驻 buffer | 0.33 ms（栈扫描 2.5 ms） | 0.065 ms |
| 50 万个 finalizer | 25.6 ms | 0.085 ms |
| 100 万条 weak ref | 2.16 ms | 0.29 ms |

**对 FE 的落点**

- 老的 `FlxGroup.members` / `notes` 数组 + 运行时 spawn 的 young sprite → minor 不再扫全表
- mod 的大 Map（万级键）+ young 值 → 只记 young 项
- 贴图/音频 `Bytes`（4KB+ 大分配）反复加载释放 → 老 buffer 不再拖住回收，minor 跳过已存在的大分配
- 多线程加载/音频/视频 → 屏障竞争与线程 attach 修复

**口径提醒**：README 头牌的 `gc_pauses` 2.56x 是默认（非分代）跑法（`bench/ci.sh` 默认不传 `-D HXCPP_GC_GENERATIONAL`，该 define 只是 `Run.hx` 的可选项）；FE 的绝对值要看上面这组分代条目，并自己实测。这些 before/after 是对旧实现的，不是 vs 4.3.184 的同机 A/B —— 方向可信，倍数别直接搬。

### 4.4 性能（FE 会感知的）

- `Std.random` 从 libc `rand()` 换成 per-thread xoshiro256++：约 10x、无线程锁竞争、53 位 double（fork 没有）。
- `ObjectMap` / 对象 id 表在 Windows 上从 `std::mutex` 换 `SRWLOCK`，修掉相对 4.3 的 ~15% 回退。
- `Array.sort` 对 POD 走分块稳定排序，不再为每个元素长期持 box（20 万元素峰值 29.6MB vs 32.4MB，快 1.19x）；**稳定性与旧版一致**：Dynamic/装箱路径仍是 `StableSort`，typed `qsort` 仍是 `std::sort`，`DiffRating.hx` 依赖的那条路径不变。
- `String.split/indexOf/lastIndexOf`、`Std.parseInt`、`Bytes.ofString`、`Map` 等一批线性化/跳扫优化。

### 4.5 构建 / CI（对 FE 的 `cache-build.yml` 直接相关）

- 头文件依赖全量登记：改 `hxcpp.h` / `hx/Functions.h` 等会真正触发重编，编译缓存也会校验（修 stale obj）。
- 编译缓存 key 纳入所有影响编译的 define（`-D CPPIA_NO_JIT`、`ABI`、`OBJC_ARC`、`STDLIBCPP` 等），FE CI 里"改 define 但缓存命中"的坑被堵上。
- clang 的 PCH 改为按内容校验 → FE CI 里"restore 后先 `rm -rf .hxcpp_cache/haxe`"那步在 mac/linux 上可以去掉（MSVC 仍需）。
- MSVC 长路径（260 字符）会给出明确警告，对象名超 48 字符自动 hash 截断。

### 4.6 工程可信度

- 1427 个测试文件、CI 覆盖 Win 32/64、macOS x86_64/arm64、Linux 32/64，含 GC big-blocks 与 32 组 GC 配置编译；每天还跑 Haxe nightly。
- 发版是"CI 绿了才切"（`release.yml` 由 CI 触发，本次 6.0.1 就是 success 后才发布）。

## 5. 代价与风险

### 5.1 Windows ARM64：最大的一块（P0）

- FE 的 arm64 CI 依赖 fork 的 `msvc-arm64-setup.bat` 补丁（`f54b15af`：`vcvarsall amd64_arm64`，因为 `VsDevCmd -arch=arm64` 在 CI 镜像上会静默不产 `cl.exe`）。
- libhxcpp 的实现仍是：只有设了 `HXCPP_MSVC` 才走 `vcvars<host>_arm64.bat`，否则回落到 `VsDevCmd -arch=arm64`。而那段 `%HXCPP_MSVC%\..\..\VC\` 的存在性判断按 hxcpp 的 `HXCPP_MSVC` 约定（指向 `...\VC\Auxiliary\Build`）算路径也对不上，实际大概率还是落到 VsDevCmd。
- libhxcpp CI **不测 Windows ARM64**，`bin/` 里也没有 WindowsArm64 的 Cppia 宿主（非 cppia 构建不受影响）。
- 结论：arm64 要么继续用 fork，要么自己维护那份 10 行补丁 + 每轮 CI 验证。

### 5.2 FE 的 GC / 内存调优假设要重跑

- FE 的构建定义里有 `-D HXCPP_GC_GENERATIONAL`。**分代模式本身是受支持且被大幅优化的**（§4.3.1），不需要改；不可用的只是新增的增量模式：`IncrementalGcConfig.configure()` 见到 `HXCPP_GC_GENERATIONAL` 就 `fatalError`，而它自己又会 `define("HXCPP_GC_GENERATIONAL")` 来复用屏障——所以"分代 + 增量"这个组合不存在，要试增量就得整包去掉 GENERATIONAL 重编重测（它不用 nursery，是另一种取舍）。
- 分代模式新增的 `mYoungLogged` 字段只在 `HXCPP_GC_GENERATIONAL` 下存在：运行时与 FE 生成代码一致；预编译 ndll 用旧头里的 inline 屏障（保守但正确），只有 ndll 自己 `new Array_obj` 才有尺寸不匹配风险 → 必须实测 lime / hxvlc。
- GENERATIONAL 打开时 `ArrayBase` 会多一个 `mYoungLogged` 字段（仅该 define 下），预编译 ndll 若直接 new 数组会有布局风险；旧 hxcpp 也有同类问题，但换库后必须重新验证。
- Immix 改了 4859 行，暂停曲线/峰值内存会变。FE 的 `frequentGC` / `disablePlayStateGC` / `MemoryStats` 都建立在对旧 Immix 的观测上，需要按 `fatal-finale-memory-baseline.md` 那套极限用例重测。

### 5.3 ABI / 预编译 ndll

- `hx::Object` 布局没变（只有 comments + inline new + Native 转换 3 处）；`binaryversion` 仍 48。
- `hx::Class` 多了一个 `Array<String> mInstanceFieldsCache` → `sizeof(hx::Class)` 变了；`ArrayBase` 仅 GENERATIONAL 下变。
- 变更日志明确记录的破坏只有一处：32 位 x86 的 scriptable 宿主 `CPPIA_CALL` 从 `fastcall` 改 cdecl。FE 不做 32 位、不用 cppia → 可忽略。
- lime.ndll / hxvlc / linc_luajit 这些预编译件**理论上**兼容，但必须实机验证（尤其 hxvlc 频繁分配/回调）。

### 5.4 行为差异（玩家/编辑器可见）

- **6.0.1 改了 32 位 float 拼字符串**：`"" + bytes.getFloat(0)` 现在按 Float 的最短往返打印，`Matrix3.toString` 之类会显示更多/更少位数 → 编辑器里的数值文本可能变。
- `Std.random` 换了 PRNG → 随机序列变了；若有任何依赖随机数的回放/演示，需要确认（`WeekReplay` 只记输入的话不受影响）。
- `String.utf8_str()` 默认 `throwInvalid=false` → 坏编码 mod 文本更宽容（不再抛），属于行为变化。
- Map/ObjectMap 内部实现变化 → 迭代顺序若被 UI/序列化依赖，需要回归。

### 5.5 接入成本

1. `setup/windows.bat` / `setup/unix.sh` 里 `haxelib git hxcpp <fork>` 要改成 `haxelib install libhxcpp` + `haxelib run libhxcpp setup`；CI 的依赖哨兵、`.haxelib` 缓存、`dependencies_to_update` 语义都要跟着改。
2. **6.0.1 还没上 haxelib.org**（只有 6.0.0），CI 想钉 6.0.1 只能装 GitHub Release 的 zip，或 `haxelib git libhxcpp` + 首次编译 build tool。
3. 首轮所有编译缓存失效（一次全量重编）。
4. dev 模式版本宏滞后（仓库写 6.0.0、包才是 6.0.1）。
5. 包体 +20MB（主要是 MacArm64 Cppia 与测试）。
6. `haxelib run libhxcpp setup` 会写 `haxelib dev hxcpp`，是**仓库级**的：CI 用项目内 `.haxelib/` 时刚好隔离；本机全局仓库则会影响别的项目（`off` 可还原）。

### 5.6 治理

- 无共同 git 祖先 → 上游新修复不能直接 merge，只能等 OpenFL 同步（或自己 cherry-pick 到 libhxcpp）。
- 反过来，现在的 fork 是"上游 + 自己 2 个提交"，上游任何修复当天就能 merge；这是放弃 fork 后失去的能力。
- 许可一致（BSD），无法律差异。

## 6. 建议路线

**P0（本周可做）——并行验证，不动主线**

1. CI 加一条 `libhxcpp` 并行 job：只跑 Windows x64 `release`，安装 6.0.1（Release zip 或 git），构建、上传 artifact，与 fork 产物对比 exe 大小、启动时间、`docs` 里的内存基线。
2. 本机已可用（`hxcpp` 已 dev→libhxcpp 6.0.1，类型检查已过），直接 `haxelib run lime build windows` 出包，实机跑：
   - `fatal-finale` 极限内存用例（9GB 解码资源）
   - mod 扫描（中文路径 / 长路径 / 大量文件）
   - 回放、编辑器数值显示、hxvlc 播放
3. 记录三项硬指标：峰值内存、切场景 GC 停顿、退出是否干净。GC 侧再加一版 `-D HXCPP_GC_SUMMARY` 构建，退出时会打印 `Collecting time` / `Max Stall time` / 占比，直接对比分代模式的总停顿与最大停顿。

**P1（x64 验证通过后）**

- 切 x64 桌面构建到 libhxcpp；保留 fork 作为回退路径（`haxelib run libhxcpp off` 或 CI 变量切换）。
- 去掉 CI 里"restore 后删 PCH"那步（mac/linux）。

**P2（arm64）**

- 暂时保留 fork。等 libhxcpp 修掉 arm64 的 `VsDevCmd` 路径（或自己打回 `vcvarsall amd64_arm64` 补丁）并有 CI 覆盖后，再评估。
- 若一定要现在统一：把补丁放进 `setup/`，每次装完 libhxcpp 后覆盖 `toolchain/msvc-arm64-setup.bat`，并在 CI 里显式验证 `cl.exe` 存在。

**不建议做的事**

- 为了 incremental GC 去掉 `HXCPP_GC_GENERATIONAL`：FE 的所有内存调优都基于 generational，收益不明确、回归面巨大。
- 直接 `haxelib install libhxcpp`（6.0.0）当 6.0.1 用：6.0.1 才修了 float 打印与 cppia Map<bool>。

## 7. 附录：关键证据

**Date.now 2038（fork）**

```cpp
// E:/HaxeToolkit/haxe/lib/hxcpp/git/src/hx/Date.cpp:327
return (double)( (long) ((ularge.QuadPart - EPOCH) / 10000000L) ) + ...
// libhxcpp/src/hx/Date.cpp:598
return (double)( (__int64) ((ularge.QuadPart - EPOCH) / 10000000L) ) + ...
```

**Object.h（ABI 相关只有 3 处）**

- `CPPIA_CALL` 注释（32 位 x86 由 fastcall 改 cdecl）；
- `operator new` 去掉 `HX_USE_INLINE_IMMIX_OPERATOR_NEW` 分支，恒走 `ImmixAllocator::alloc`；
- `hx::Native<T>` 转换改走 `Native(*this)` 以登记接口偏移。

**Class.h**

```cpp
Array<String> mInstanceFieldsCache;   // 新增，无 #ifdef
```

**ArrayBase（仅 GENERATIONAL）**

```cpp
#ifdef HXCPP_GC_GENERATIONAL
unsigned int mYoungLogged;
#endif
```

**arm64 setup 差异**

- fork `f54b15af`：`vcvarsall.bat amd64_arm64`（注释写明 VsDevCmd 在 VS2019/部分 VS 实例上 "Invalid host architecture" 或静默无 cl.exe）。
- libhxcpp：`VsDevCmd.bat -host_arch=%msvc_host_arch% -arch=arm64`，仅当 `HXCPP_MSVC` 命中时改走 `vcvars<host>_arm64.bat`。

**复现命令**

```bash
# 解压发布包
unzip libhxcpp-6.0.1.zip
# 归一化换行后逐文件 sha1 比对（CRLF 会让所有文件都"不同"）
python treecmp2.py     # 见本次临时脚本；核心：raw.replace(b'\r\n', b'\n')
# 逐文件 churn
python linediff2.py
# 类型检查（libhxcpp 生效时）
HAXELIB_PATH="E:/HaxeToolkit/haxe/lib" haxe export/release/windows/haxe/release.hxml --no-output
```

**本次数据文件**（已归档到 `docs/DevelopDocs/libhxcpp-diff-2026-11-27/`）

- `only_libhxcpp2.txt`（1879 条：只在 libhxcpp 的文件）
- `only_hxcpp2.txt`（383 条：只在 fork 的文件）
- `changed2.txt`（238 条：两边都有但内容不同，已归一化 CRLF/LF）
- 原始包：`libhxcpp-6.0.1.zip`（21.79MB，未入库）
