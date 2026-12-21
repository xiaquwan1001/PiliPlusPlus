# 本仓改动总览（Pili++，独立分支 `xiaquwan1001/PiliPlusPlus`）

> 本仓原名 `xiaquwan1001/PiliPlus`（PiliPlus 的 fork），2026-12-12 改名为 **Pili++**（GitHub 仓库名不允许 `+`，slug 用 `PiliPlusPlus`）。
> 上游（PiliNara）评估后决定主线不提供 Linux arm64 官方支持（作者无 arm64 Linux 设备，无法发版前验证），并已同意在其 README 中以「鸿蒙版」同样形式加上指向本仓的一行说明作为引流（[#498](https://github.com/Starfallan/PiliNara/issues/498)、[#499](https://github.com/Starfallan/PiliNara/pull/499)）。因此本仓自 2026-12 起不再向上游提改动，独立维护自己的 `main`。

> 基线：上游 `bggRGjQaUbCoE/PiliPlus` `main` @ `217fb54f5`（Release 2.2.1，2026-11-14）。
> 本文件描述**相对该基线**的全部下游改动；数字可用 `git diff --shortstat 217fb54f5..HEAD` 复算。
> 最后核实：2026-12-14（`main` = `533d19ca0`，四项修复：评论换排序游标 / 动态条目灰带 / 设置项归组 / 视频页返回黑屏）。
> 仓根同日从 `~/Pili++/PiliPlus` 上提到 `~/Pili++`（只影响本机路径，see `.pi/plans/2026-12-14-fix3/L2-gitpath.md`）。

## 0. 一页数字

| 项 | 值 |
|---|---|
| 下游提交 | **317**（`git rev-list --count 217fb54f5..HEAD`） |
| 改动规模 | **1166 文件，+44463 / −10673** |
| 其中 lib | 976 文件改，+19571 / −10584 |
| 测试 | `test/` 现有 **163** 个 `*_test.dart`，**1140 用例全绿**（本机 `flutter test --no-pub` 实测） |
| 静态门 | `flutter analyze` = 40 info / **0 warning / 0 error** |
| 构建门 | arm64 Linux CI（`linux_arm64.yml`）在每次合 main 后跑；Android APK 走 `build.yml`（已配固定签名 secret） |
| 上游同步 | 上游 `main` 是本仓 HEAD 的祖先（`git merge-base --is-ancestor 217fb54f5 HEAD` = 0），无分叉 |

范围说明：本项目下游改动分两条线——**① 上游逻辑缺陷修复**（审计 Batch1–6，纯代码正确性，任何平台都受益）；
**② Linux/arm64 桌面适配与主题语义修正**（本 fork 的平台目标）。两者都在 `main` 上，按批次 merge commit 可单独 revert。

## 1. 上游逻辑缺陷修复（审计 Batch 1–6）

审计方式：只读静态审计 → 独立复核定级 → 分 lane 修复 → 集成门 + 独立复核。问题清单与定级见
`.pi/audit/2026-12-10/AUDIT.md` 与 `.pi/plans/2026-12-1*-audit-batch*/FINDINGS-*.md`（本地工作区，不入库）。

### 1.1 列表 / 刷新状态机（Batch1 lane A + Batch2 R + Batch4 U）

| 缺陷 | 修复 | 提交 |
|---|---|---|
| `queryData` 无 `try/finally`，一次解析异常 ⇒ `isLoading` 永久 true，刷新/加载更多/重试按钮全死（78 个控制器） | 异常必复位、刷新失败保留旧数据、`forceRetry()` 重发 | `b1670ee9a` `16f02c173` |
| 刷新先改 `page=1` 再撞 `isLoading` 守卫被丢弃；在飞 loadMore 回来 `page++` ⇒ 页码错位/重复页 | 引入 `_reqGen` 代际，旧响应丢弃 | `b1670ee9a` |
| 楼中楼 300ms 无限重试、rcmd/member 失败"假成功"、搜索面板重复请求与订阅泄漏 | 退避重试 + 失败态真实上报 + 订阅释放 | `20dcde83d` |
| `onReload` 不重置分页游标、登录四入口可重复提交 | `forceRetry` 走代际、四入口加在途守卫 | `07d3dd6fe` |

### 1.2 HTTP / wbi / 鉴权（Batch1 lane B、Batch2 N/A、Batch4 N、Batch5 W/A、Batch6 W）

| 缺陷 | 修复 | 提交 |
|---|---|---|
| `DioException` 被伪造成 `Response`：风控 body/headers 丢失、cancel 与错误不可分 | 统一响应归一化，保留 statusCode/headers/`dioErrorType` | `4ad82a9cb` `80e397061` |
| 重试拦截器对非幂等 POST 生效（默认 2 次、可设 8 次）⇒ 重复弹幕/评论/投币 | 只重试幂等 method / `extra['retryable']`，指数退避 + jitter | `afe49887d` |
| wbi 取 key 失败缓存空值 ⇒ 全进程 -352 直到重启；新鲜度只比 `day` | 失败不缓存、日期用 `yyyy-MM-dd`、`-352` 出口 invalidate 后重放一次 | `4ad82a9cb` `bcc86cac2` `878477d16` |
| 429 熔断闸门在"不会重试"的请求上也打开 ⇒ 全 App 请求 3–30s 全失败 | 只在真排重试时开闸 + `Retry-After` | `3da819a8f` `1373528b5` |
| 307/308 重定向对不可重放 body 重发 | 仅重发可重放 body | `1373528b5` |
| 代理模式无条件信任证书（可 MITM 拿 `SESSDATA`/`access_key`） | 证书信任统一受 `Pref` 控制 | `afe49887d` |
| 弹幕 WS 握手无超时、token 失效不作废 `dmInfo`、liveTraceE 空 List 进 wbi 签名 | per-host 超时 + token 失效作废 + 签名键集合过滤 | `ba7f6a21e` |
| gRPC 请求不参与账号路由 | 33 条 gRPC URL 登记 `apiTypeSet`，`GrpcReq` 支持 `account` | `ffcd8d24f` |
| 登录 headers 用旧 buvid、匿名 `delete()` 与全局重置不分离 | 按请求读 buvid、窄化 `delete()` + `resetGlobalState()` | `1b9fdf05e` |

### 1.3 播放链路（Batch1 lane C、Batch3 F、Batch4 P/L）

| 缺陷 | 修复 | 提交 |
|---|---|---|
| `refreshPlayer()` 只重开同一 URL；403/410 静默 `reportError`；无"重新解析 playurl"路径 | 新增 `refetchDataSource` + 错误分类策略（`urlInvalid`→refetch，`transient`→reopen，`codec`→提示） | `b37f73650` `84aa39dcd` |
| 卡死只看不动 | 独立看门狗（2s tick）：≥10s 提示、≥30s 自动 refetch（上限）、≥90s 错误态 | `84aa39dcd` `b1670ee9a` |
| `dataStatus.error` 全仓无 UI 分支 | 错误占位 + 重试按钮 + 恢复后撤销占位（2 拍滞回） | `ac58f8886` `13f7a08fa` |
| 播放地址无 TTL，长时间挂起后 403 | 20min 超龄先重取；切清晰度/音轨不复用旧 URL，失败回滚 `currentVideoQa` | `823422001` `5c92513ee` |
| `queryVideoUrl` 在 `isQuerying` 时静默丢弃"重载/切 CDN/切 P/切音轨" | 代际 + pending 参数，最新请求获胜 | `823422001` |
| 缓冲期暂停被 `isPlaying` 吞、中断恢复不看用户意图、通知/线控暂停归错来源 | `PauseSource` 语义：只有 UI 入口置 `userPaused`，人不在场不自动恢复 | `97b323937` `cd72b0048` |
| 直播无重取流回调、旧响应劫持单例播放器、无备用 CDN | 取流代际守卫 + 重取回调 + `backup_url` 轮换 | `281eb3a9e` `cecb7d593` |
| 报错通道刷屏 | 同错误 10s 一次、解码器提示每媒体一次 | `6d51a8f03` |

### 1.4 下载 / 缓存 / 日志（Batch1 lane D/E、Batch3 C、Batch5 D/J、Batch6 D/J）

| 缺陷 | 修复 | 提交 |
|---|---|---|
| 续传不校验 206/416：服务端忽略 Range 时把完整文件 append 到半截文件后仍标"已完成" | `decideResume` 纯函数：200+已有数据→截断重写、416 用 `Content-Range` 判定 | `25253087c` `8e43cc944` |
| 删单页递归删整个 avid 目录 | 只删该页目录 | `b3cd81a41` |
| 下载失败不推进队列、删组后不推进、写盘失败条目从两个列表一起消失 | 失败预算 + 队尾重排 + `_failAndAdvance` | `b3cd81a41` `3e89de701` |
| `entry.json` 非原子写，坏文件静默丢条 | 写锁 + `tmp→flush→rename`，坏文件改名 `entry.json.broken` 并计数 | `70fc94b73` |
| 图片磁盘缓存只在启动清理（会话无上限）、全屏看图原图解码 OOM | 会话期字节阈值清理 + 解码尺寸限制 + 内存压力响应 | `f02ce8309` `b411a70d0` |
| 弹幕 `.pb` 非原子写 ⇒ 该视频永久无弹幕 | 原子写 | `25253087c` |
| 日志句柄失败后不再自愈、轮转失败静默、`_future` 毒化 | 重开前关旧句柄、轮转失败可观测、1 MiB/跨天轮转留 5 份 | `336f2a9a8` `c11e4fd71` |

### 1.5 账号隔离 / 隐私（Batch2 A、Batch3 S/A2、Batch4 A、Batch6 ST）

| 缺陷 | 修复 | 提交 |
|---|---|---|
| `watchProgress` / 历史暂停 / 我的评论缓存无 mid 维度 ⇒ 换号串数据 | 全部加 mid 维度 + 旧键 adopt 迁移；下载续播不再归零 | `dda1e0230` `aad8cbd07` |
| 归档导出/导入绕过 mid 隔离 | 归档条目带 mid，旧裸键不再被错认领 | `ae5e801b0` |
| 凭据写入无 csrf 校验、URL 含凭据直接进日志 | 空 csrf 写请求拒发、URL 脱敏、归档 CRC 校验 | `0bc22f106` |

### 1.6 启动 / 设置 / 外部输入健壮性（Batch4 S/ST、Batch5 S、Batch6 ST）

| 缺陷 | 修复 | 提交 |
|---|---|---|
| 设置枚举下标越界 ⇒ 启动崩 | 解码时清洗 + 导航栏 index 兜底（双保险） | `70d300ed8` `ba2e65daf` |
| 托盘不可用时窗口不可达 | 启动链降级 + 托盘失败不隐藏窗口 | `70d300ed8` |
| 设置导入非原子，失败留半套配置 | 快照 → putAll → 失败回滚 + rethrow | `962c37425` |
| 深链参数 `int.parse` 直接崩、`uriLinkStream` 无 `onError` | 全部 `int.tryParse` + 段数校验 + `onError` | `962c37425` |
| like_me 分页在途请求无守卫、cursor 未推进时重复请求、直播取流失败无占位 | 在途守卫 + cursor 去重 + 错误占位与重试 | `51cb8992b` |

### 1.7 Batch10 补充

| 缺陷 | 修复 | 提交 |
|---|---|---|
| 楼中楼操作行：服务端 cardLabels（「UP主觉得很赞」等）不收缩，把右端点赞/点踩顶出屏幕（上游缺陷 #17，见 `docs/UPSTREAM-BUGS.md`） | 操作行抽公开 `ReplyActionBar`，cardLabels/翻译包 `Flexible` + 单行 ellipsis，右端按钮恒在可视区内 | `7e1673f3c` |
| 界面缩放上限收口 + 紧凑布局判据（L-scale lane） | `Pref.uiScale` 读取时经 `DeviceUtils.clampUiScale(值, 硬件宽)` clamp 到 `[0.5, min(硬件宽/260, 1.5)]`（唯一判据「保证有效宽 ≥260 dp」，算法单一来源，设置页同步）；新增 `lib/utils/compact_layout.dart`（`isCompactLayout`，阈值 320 dp 有效宽） | 本 lane commit（`audit/b10-scale`） |

## 2. Linux / arm64 桌面适配

| 改动 | 说明 | 提交 |
|---|---|---|
| arm64 构建流水线 | 新增 `.github/workflows/linux_arm64.yml`（`ubuntu-24.04-arm`，按 `pubspec.yaml` 的 `environment.flutter` clone SDK 并缓存），deb `Architecture` 改写 arm64 | `d7af49638` `0e9c81522` `1cd8927b3` `57189cf52` `d19a8803a` |
| CJK 字体 | 3.47.9 引擎不链 fontconfig ⇒ 随包 WQY MicroHei；升 3.50.2 后引擎自带 fontconfig，改为不随包（`01c15c373`） | `704c7f823` `01c15c373` |
| 窗口/顶栏避让 | 还原窗口位置与尺寸夹到 display workArea；退出时清掉误存的全屏态、近整屏恢复改 maximize；默认隐藏 GTK 标题栏（phosh 下重复且占高度） | `f1d1a2f23` `224699538` `fcb5b7a93` `f24185515` `8a110b039` |
| 软键盘 | `desktopMinSize` 按屏高夹取（否则 phosh 缩窗口后输入框被盖）；大尺寸触摸屏按"有软键盘"处理 | `a91212bb3` `e03da2e51` |
| 平板布局 | 横屏视频卡片最小宽度防文字溢出；`useBottomNav` 每次重算，`sideBar` 模式下搜索框可见；侧栏首项避开 phosh 状态栏 | `13a8c9698` `e004bb1a3` `75e0405fd` |
| 窗口尺寸/RTL | 忽略跨方向的过期 `windowSize` | `16697206d` |
| 更新资产匹配 | release 资产按 OS + arch 匹配，arm64 Linux 不再拿到 amd64 包 | `03cf228ee` |
| 触摸平板默认布局 | Linux 大触摸屏给平板形态默认值（含测试） | `8c86bef5d` |
| 硬解 | 暴露 `v4l2m2m`，arm64 默认 `v4l2m2m-copy` | `6c07ea4b4` |
| Flutter 3.50.2 | pin 升级 + `editable_text` 补丁退役 + nativeapi/desktop 插件链升级；vendor media-kit PR #1466 修复 3.50 下 H/W 渲染；避开 `_Unwind_*` 符号抢注崩溃 | `1e1c9665f` `405c0ff05` `bdc8c5d82` `95c8b5e05` `34efd5bc5` `4eb30042d` |
| mpv 代理 | 抓流走"设置代理"的 host:port（`--http-proxy`），代理变更提示重进页面 | `d396f4d70` `5e43adb00` |

## 3. UI / 主题语义

| 改动 | 说明 | 提交 |
|---|---|---|
| 纯黑主题全局派生 | 纯黑从硬编码改为当前 seed 派生（surface 系 → `#000`，容器/outline 等按 seed 派生并补齐），任何外观下开关都重建主题，亮色下提示"仅深色外观生效" | `90091fe9a` `59e6f8186` `cc5ba371d` |
| 删除 `darkVideoPage` 开关 | 上游这个开关是页面级临时补丁：视频页/评论区/弹窗改为跟随 `Theme.of(context)`，直播间等媒体页保留自有固定深色；`lib/` 下零引用（含静态契约测试） | `4ee3e585e` `267891e11` |
| 播放器 UI | 加载浮层显示实时加载速率，卡死 30s 给出等待估计 | `bfd2f204d` |
| 窄屏溢出 | 直播底栏 36dp / app bar 6.4dp 溢出 | `b86f18d14` |
| 动态卡家族 token 化（Batch12 L-token2） | 动态卡操作按钮图标、封面数字区与下载详情项的间距/图标改读 `AppMetrics`：紧凑档自动收紧（图标 16→14、间距 12→8、下载项行距 10→8），交互层尺寸不再随界面缩放变化 | 本 lane commit（`audit/b12-token2`） |

#### 界面缩放上限与紧凑布局判据（Batch10 L-scale）

全局「界面缩放」`Pref.uiScale` 使有效宽 = 硬件逻辑宽 ÷ uiScale。
> **2026-12-13 起上限口径改为固定 1.75**（见下文「缩放回到全局」）：相对上限
> `min(硬件宽/260, 1.5)` 已退役——它会把 300 dp 机卡在 1.15，正是用户报的「上限被前置
> 在 1.15」。下限 `minSupportedUiScale = 0.5` 不变；超 1.5 只在设置页给警告，不拦截。

真机 300 dp × 1.15 ≈ 261 dp 时全站按 360 dp 设计的硬编码布局溢出，
原可调上限 2.0 会把 300 dp 屏压到 150 dp，任何布局都装不下。因此：

- **上限按硬件宽相对收口**：`DeviceUtils.maxUiScaleFor(硬件宽) = min(硬件宽/260, 1.5)`，
  唯一判据 = **保证有效宽 ≥ 260 dp**（有效宽 = 硬件逻辑宽 ÷ uiScale）；固定上限 1.5 =
  Batch10 布局回归矩阵覆盖到的最高档（`uiScale ∈ {1.0,1.15,1.3,1.5}` × 硬件宽 {300,360}）。
  下限 `minSupportedUiScale = 0.5`；`Pref.uiScale` 读取时经 `DeviceUtils.clampUiScale(值, 硬件宽)`
  clamp（存量 2.0 读出即该屏上限，不改写 Hive），设置页滑块/hintText/校验引用同一算法，
  副标题展示「本机硬件宽与对应上限」。**抬高固定上限必须先扩布局回归矩阵。**
- **紧凑布局判据**：`lib/utils/compact_layout.dart`，`isCompactLayout(context) =
  MediaQuery.sizeOf(context).width < 320.0`（有效宽阈值 320 dp：261 dp 必须紧凑，360 dp 正常，320 本身算正常档）。
  页面应用该判据在 Batch12 UI-4 已落地（见下）；新页面照 `AppMetrics` token + `isCompactLayout` 写。

#### 「界面缩放」改义「内容缩放」+ 紧凑模式三态开关（Batch11 M2）

- **语义重定义（key 不变，无迁移）**：`Pref.uiScale` 的设置项标题由「界面缩放」改为
  「内容缩放」，副标题明确「只改内容（封面/正文/卡片）的观感缩放，不改变交互控件尺寸；
  上限保证有效宽 ≥260 dp」。key 仍为 `uiScale`，存量用户无感知、无需迁移。
  **注（2026-12-13 已回退）**：该改义随「方案 A」一起撤回——设置项重新叫「界面缩放」，
  副标题写明「整站等比放大（布局/字号/触控靶一起变），改完立刻生效」，上限 1.75。
  卡片尺寸仍只由「列表宽度」控制（不给卡片单独接缩放，避免双重缩放）。
- **紧凑模式三态开关**：新增 `SettingBoxKey.compactMode`（`bool?`：null=自动 /
  true=强制紧凑 / false=强制常规）。`isCompactLayout` 先读强制档再走自动档
  （阈值 320 dp 不变）；设置页三选一，选「自动」时**删 key**（箱内无值 = null，
  不得写成 false）。
- **设置合并**：「推荐卡片宽度」（`recommendCardWidth`，仅 `rcmd/view.dart` 一处使用）
  并入「列表宽度限制」（`smallCardWidth`）。读路径：新 key 优先 → 旧 key 只读回退
  （不回写，保老用户不回默认 240）→ 默认 240；写路径只写新 key，旧 key 不再写入。
  `rcmd/view.dart` 与 `Grid.smallCardWidth` 同源。
- 本条目实现 commit：`befaf019e`…`e591e6c04`（分支 `audit/b10-scale`，正向 CI 绿 run `48924675494`，959 tests passed）。

#### 缩放回到全局 + 上限 1.75 + 即时生效（2026-12-13，用户裁定）

Batch13「方案 A」（缩放退出 binding、只作用于内容层）**已撤回**：它让「界面缩放」对
绝大多数页面失去作用，用户实测「重启也看不出明显效果」；上游原版是全局缩放且改完立刻
生效。现在的口径：

- **一个数、两处落地、同源**：`lib/utils/ui_scale.dart` 的 `uiScaleNotifier` 是唯一来源，
  `applyUiScale()` 同时写
  ① `ScaledWidgetsFlutterBinding.scaleFactor`（`lib/common/widgets/scale_app.dart` 恢复，
  改 ViewConfiguration：逻辑约束 = 物理 / (dpr × scale)，整棵树的布局/字号/触控靶一起变），
  ② `MyApp.contentMediaQuery`（`MediaQueryData.fromView` 读的是原始 dpr，不会跟随
  ViewConfiguration，所以 size/padding/viewInsets/viewPadding/dpr 要按同一份 scale 折算）。
- **立刻生效、无需重启**：`scaleFactor` setter 走 `handleMetricsChanged()` 重排 +
  通知值触发 `MyApp.buildContent` 重建 MediaQuery。设置页**确定后立刻生效、无需重启**
  （刻意不做拖动即预览：缩放会改 ViewConfiguration 重排整棵树，对话框自身会被压变形）。
- **上限固定 1.75**：`DeviceUtils.fixedMaxUiScale = 1.75`、下限 0.5；
  `maxUiScaleFor(硬件宽)` / `minEffectiveWidth` 相对上限**删除**（300 dp 机不再被卡 1.15）。
  超过 `warnUiScaleAbove = 1.5` 只弹警告文案（不做兼容性适配，用户裁定）。
- **内容层缩放删除**：`lib/common/widgets/content_scaler.dart`（`ContentScaleScope` /
  `ContentScaler` / `ScaledContent`）整体退役，两个接线点（正文单图、番剧简介封面）
  回归普通布局——否则会与全局缩放叠成 s²。
- **补偿点恢复**：`video/view.dart`、`live_room/view.dart` 的 `maxWidth × uiScale`
  （`MaxScreenSize.isWindowMode` 要真实物理 dp）、`pl_player/controller.dart` 的
  `uiScale` 快照、`common_publish_page.dart` 的 `uiScale:` 实参（键盘面板高换算）。
  `test/metrics/global_scale_test.dart` 有源码层断言：乘回 uiScale 的位置只允许这两处播放面。
- **测试坐标系改成「有效宽 = 硬件 ÷ 缩放」**：`test/metrics/global_scale_test.dart` 是新的
  门禁（MediaQuery 折算、通知值即时重排、clamp、接线断言）；矩阵类夹具
  （`ui_fit_ui2/3`、`ui_compact_rows`、`ui_composer_toolbar`、`reply_action_bar_overflow`、
  `token_dynamic_card`、`interaction_scale_test`、`compact_layout_test`）改为
  「物理表面 = 硬件宽 / dpr = uiScale ⇒ 逻辑宽 = 硬件 ÷ 缩放」；`content_scaler_test.dart`
  与 `ui_scale_clamp_test.dart` 按新口径重写。

#### Batch12 审计残余（B1-10 / B3-14 / F3-12 / 动态瀑布流）

四条都是「坏输入不进主链」的加固，用户可见行为只在越界值上变化：

- **楼中楼整页被过滤时不再无限递归**：关键词过滤把一整页全滤掉且无 UP 置顶时，旧实现尾递归
  拉下一页（页数无上限）。改为迭代拉页，最多追加 `ReplyGrpc.maxFilteredMainListPages = 5` 页，
  达上限返回当前页（`paginationReply.nextOffset` 保留，加载更多可续）。
- **推荐流单项坏 JSON 不再打断整片流**：`RcmdVideoItemModel.fromJson` 的 `owner`/`stat` 缺失、
  为 null 或类型错时回落空对象（字段为 null），不再抛 `TypeError`。
- **字号缩放读出口 clamp**：`Pref.defaultTextScale` 经 `MyApp.clampTextScale` 收口到 `[0.8, 2.0]`；
  负数/NaN/Infinity 回落 1.0。只读路径 clamp，**不写回 Hive**。
  **Batch14 起单一来源**：设置页字号滑块也引用 `MyApp.minTextScale/maxTextScale`（0.8–2.0），
  初值/保存统一过 `clampTextScale`（此前滑块是 0.85–1.6，与读出口双源；存量 >1.6 的字号
  现在滑块可达、不再触发 `Slider.value ∈ [min,max]` 断言崩溃）。
- **「动态页瀑布流」改设置即时生效**：`GlobalData().dynamicsWaterfallFlow` 从构造期快照改为
  惰性 getter（直接读 `Pref`），不再需要重启；`reloadFromPref()` 保留（仍回填 `imgQuality`/`showMedal`）。
- 本条目实现 commit：本 lane commit（分支 `audit/b12-audit-left`）。

#### 窄屏排版收尾（Batch12 UI-4）

硬件逻辑宽 300 dp（缩放 1.15 ⇒ 有效宽 ≈261 dp）下的四处溢出，全部改「收敛型」
（压缩间距/图标 + 多余入口进「更多」菜单或折行，**不横向滚动藏入口**）：

| ID | 页面 | 修法 |
|---|---|---|
| A3 | 动态发布页「定时发布」行 | 左按钮包 `Flexible`（日期单行 + ellipsis），右侧两个开关保留最小宽；padding/间距读 `AppMetrics` |
| B10 | 我的页 AppBar | 入口读 `AppMetrics.iconButton`、相邻中心距 ≥44 dp；按有效宽算直出个数，放不下的收进「更多」菜单（未读角标入口常驻） |
| B11 | 选集面板工具栏 | 图标/间距读 token、标题 `Expanded` + ellipsis；侧栏等极窄档把跳转/数据倒序入口收进「更多」菜单（工具栏高 45→48，竖向触控靶达标） |
| B12 | 私信首页顶部 4 入口 | `Row(spaceEvenly)` → `Wrap`：textScale 2.0 时折两行，不缩字号 |

已收敛行（评论输入器工具条）同步改用 `AppMetrics` token：窄档图标占位 32、间距取
`spaceS`、竖向触控靶保持 48；窄档阈值表述为 `compactWidthThreshold + 20`。
回归：`test/pages/ui_compact_rows_test.dart`（`uiScale ∈ {1.0,1.15}` × 硬件宽 {300,360}，
另加 textScale 2.0）；实现分支 `audit/b12-ui4`（本批 `fix(ui):` 提交）。

#### 排版 token 收尾 + B10 360 dp 全直出（Batch13 L-ui5）

- **判据单一来源**：`AppMetrics.isCompactLayout` 只转发 `lib/utils/compact_layout.dart`
  （不再保留 `<320` 判据副本与过时注释），「紧凑模式」三态 override 行为逐位不变。
- **新派生 token**：`AppMetrics.gapForCenterDistance(context) = minCenterDistance - iconButton`
  （常规 8 / 紧凑 12），相邻可点中心距恒 ≥44 dp；B10/B11 的行宽预算统一读它，
  不再各自手写算式。
- **用户可见**：未登录「我的页」AppBar 在 **360 dp 常规档**下 7 个入口全部直出，
  不再出「更多」菜单（360 = 左侧 BackButton 预算 56 + 7×44 − 8 + 远端留白 4）；
  300 dp 紧凑档（真机 300 dp × 缩放 1.15 ⇒ 有效宽 ≈261 dp）仍按预算收编。
  选集面板侧栏 216 dp 档余量 ≥2 dp（原来精确贴合）。
- 回归：`test/pages/ui_compact_rows_test.dart` 的 (360,1.0) 用例改为「7 入口全直出 +
  相邻中心距 ≥44 dp」、216 dp 用例加余量断言；新增 `test/metrics/app_metrics_gap_test.dart`。
  实现分支 `audit/b13-ui5`。

## 4. 验证与门禁

| 门 | 入口 | 当前结果 |
|---|---|---|
| 静态 | `~/flutter/sdks/3.50.2/bin/flutter analyze --no-pub --no-fatal-infos lib` | 40 info / 0 warning / 0 error |
| 单测 | CI `flutter test --no-pub <150 个文件>` | 1014 用例全绿（run `48940500607`，6m47s） |
| 集成回归 | `.pi/plans/2026-12-11-theme-fix/gate.sh int`（最终版） | PASS +616 |
| Linux arm64 构建 | Actions `Build for Linux arm64` | 每次合 main 后 success |
| Android APK | Actions `Build`（`workflow_dispatch`，`build_android=true`） | 见 Releases |
| 真机 | P40 Pro（Android）与 arm64 Linux 平板（phosh）实测记录在各 `CLOSEOUT.md` | — |

## 5. 发布与回退

- 发布标签：Linux arm64 用 `arm64-<version>+<code>`，Android 用 `android-<version>+<code>`；Release 正文引用本文件的章节。
- 每个批次是独立 merge commit（`git log --merges`），可单批 `git revert -m 1`：
   Batch1–3 = `0552b532b`、Batch4 = `d9b563a32`、Batch5 = `8e679d036`、Batch6 = `f634ce81e`、
   主题 = `cd92dbe85`、删深色开关 = `c278ad531`。
- 合并前打 `pre-merge-*` tag 作为回退锚点（`git tag --list 'pre-merge-*'`）。

## 6. 与上游同步

```bash
git fetch origin main
git log --oneline HEAD..origin/main        # 上游是否有新提交
git diff --stat origin/main...HEAD         # 本仓相对上游的净改动
```

上游 `bggRGjQaUbCoE/PiliPlus` 把 issue/PR 评论限制为协作者，外部账号无法在其仓库开 issue/PR；
本仓 issue 是唯一可公开讨论的通道（见 `docs/UPSTREAM-BUGS.md`）。

## 7. 应用层改名：Pili++（2026-12-12，`1632051cd`）

仓库名 2026-12-12 改为 `xiaquwan1001/PiliPlusPlus`（GitHub 不允许 `+`）后，应用内名字也统一到 **Pili++**：

- `Constants.appName = 'Pili++'`：窗口标题、托盘菜单、相册目录（`Pictures/Pili++`）、缓存目录、投递 UA/`origin`；
- Android `app_name`（main/debug/dev 三份）、两个 `intent-filter` 的 `android:label`；
- iOS `CFBundleDisplayName`/`CFBundleName`、macOS 新增 `CFBundleDisplayName`、Linux `my_application.cc` 窗口标题 + `assets/linux/*.desktop` 的 `Name`、Windows 窗口标题 + `make_config.yaml`；
- Dart 包名 `pubspec name: PiliPlus` → `piliplusplus`（`+` 不是合法标识符），全仓 `package:PiliPlus/` → `package:piliplusplus/`（7 098 处 / 1 090 文件，含 `lib/scripts/*.patch` 里的 import 上下文行）。

**故意保留旧名的安装身份**：Android `applicationId`/`namespace`（`com.example.piliplus`）、Linux `APPLICATION_ID`/`BINARY_NAME`（`piliplus`）、
`assets/linux/DEBIAN/control` 的 `Package: PiliPlus` 与 `opt/PiliPlus/`、发布资产名 `PiliPlus_android_*` / `PiliPlus_linux_*`。
理由：改了会让已装机的包变成「另一个应用」（无法覆盖升级），而发布资产名被 `lib/utils/update.dart` 的自更新匹配与 `test/utils/p3_utils_safety_test.dart` 锁定。

**兼容**：`Constants.legacyAppName = 'PiliPlus'` —— 配置归档导入时接受旧包（否则旧备份会提示「来自别的应用」，有回归测试）；
WebDAV 远端备份目录沿用旧名（否则同一账号下的历史备份会「看不见」）。
应用内缓存（tmp）与 `Pictures/PiliPlus` 相册不自动迁移：前者可再生，后者可手搬。

## 8. 2026-12-14 四项用户报障修复（`7c051ac85` … `533d19ca0`）

四项都是用户真机报障，先取读数再改，判定逻辑抽成纯函数并配回归测试（全部离网可跑）。

| 报障 | 根因（实证） | 修复 | 提交 |
|---|---|---|---|
| 评论区切「最新」后整块报 `min_score(1.000000) must be <= max_score(0.000000)` | gRPC `pagination.offset` **按 mode 编码**（HOT 首屏 `CAEiAggC`、TIME 另一套结构）；把 HOT 的 offset 发给 TIME，服务端 `grpc-status: 2` + 该文案（curl 直连复现）。客户端把旧模式游标带出去：`queryBySort → onReload → forceRetry → queryData` 不经过 `onRefresh`，而清游标只写在 `onRefresh` | `_resetPagination()`，`onRefresh` 与 `onReload` 共用 | `7c051ac85` |
| 动态页每个视频卡下方一条灰白横带 | `dynamic_panel.dart` 收尾 `BorderSide(width: 8, color: dividerColor@5%)`；M3 下 `dividerColor = outline`（亮灰），当**背景**叠在页面上就是第二种灰（与 12-13 嵌套块同源，当时只换了嵌套块） | 中间曾改成 `dynamicItemGapColor = surface` 消灰带，**当日回退**：分割也一起没了，用户要求「每条动态之间有颜色不同的分隔线」（见本节末尾）。现口径 `dynamicItemGapColor = dividerColor@5%`，几何不变（border 画在盒内，8 dp 带盖住 `Padding(bottom: 8)` ⇒ 条目间距 8 dp） | `abbf43f5c` `a094f51db`（已回退） |
| UI 设置项语义重叠 | 「动态页显示」5 项在样式组；「顶/底栏收起类型」+ 两个开关把同一件事拆成三层；`Pref` 里 `dynamicBadgeType`/`dynamicBadgeMode`、`defaultPicQa`/`picQuality` 同 key 两读口 | 5 项迁入「动态设置」组；三项合成一个「顶/底栏收起」弹窗入口；删重复 getter；三组源码级不变量测试 | `cf0c329d7` |
| 视频页 push 另一条视频后返回：全黑无 UI + 放另一条视频的音频 | 回归 `823422001`：`didPushNext` 置 `videoState=false`（整块播放器 UI 被 `SizedBox.shrink()` 顶掉），`didPopNext` 只看「控制器在 + 地址不过期 + 刚才在播」就 `play()`——既没重开本页媒体，也不经过 `playerInit`（唯一置 `videoState=true` 的地方）；播放器是进程单例，`_playerCount > 1` 时 pop 不 dispose | `PlPlayerController.isSameMedia()`（cid→bvid→aid 降级）+ 纯函数 `decidePopReturn()`（reattach/reopen/idle）+ `didPopNext` 重写；顺带 `kDebugMode` 的 `[didPopNext]` 一行取证日志 | `533d19ca0` |

读数：`flutter analyze --no-pub lib` = 40 info / 0 warn / 0 error；`flutter test --no-pub` = 1140 用例全绿。
回归测试：`test/pages/common/reply/reply_sort_pagination_reset_test.dart`、`test/pages/dynamics/dynamic_item_gap_color_test.dart`、
`test/utils/settings_control_boundaries_test.dart`、`test/plugin/pl_player/pop_return_policy_test.dart`。

### 8.1 动态分隔带回退：要看得见的分隔线（当日）

`dynamicItemGapColor` 取 `colorScheme.surface` 与页面底逐位相同 ⇒ 用户反馈「动态之间没有颜色分割」。回退为
`dividerColor.withValues(alpha: 0.05)`（M3 = `outline` 5% 叠页面底），8 dp 满宽带几何与条间距（8 dp）不变。

读数（`ColorScheme.fromSeed(#FB7299)`，`flutter test` 探针取的，`alphaBlend` 后的观感值）：

| 派生 | 页面底 | 分隔带 | 差（最大单通道） | 嵌套块 |
|---|---|---|---|---|
| 深色 | `#191113` | `#201719` | 7 | `#22191b` |
| 浅色 | `#fff8f7` | `#f9f1f1` | 6 | `#fff0f2` |
| 纯黑 | `#000000` | `#030202` | 3 | — |

门禁 `test/pages/dynamics/dynamic_item_gap_color_test.dart` 改为反向不变量：分隔带**必须**与页面底不同、
合成后最大单通道差 ≥ 4（可辨阈值），并保留 `RepaintBoundary.toImage` 真实像素取样；阴性对照（getter 改回 `surface`）
实测 5 例变红。

## 9. 2026-12-21 P40 Pro 真机裁定与踩坑

实机裁定/证据见 `docs/p40pro-decisions-2026-12-21.md`：紧凑模式无效已回退上游；
纯黑派生/导入不清箱/路由去重/缓存清理保留并标 `DIVERGE`；`msgSysUpdateCursor` POST 405、fav JSON、
liveLikeReport query 均无实证或退化，已回退上游并在代码标 `PITFALL`。
