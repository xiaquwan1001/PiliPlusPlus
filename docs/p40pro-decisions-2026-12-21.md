# P40 Pro 真机裁定（2026-12-21）

设备：P40 Pro `MDX5T20730009849`（1200×2640，arm64-v8a）。
被测包：本地 `flutter build apk --release --split-per-abi --android-project-arg dev=1`（`com.example.piliplus.dev`，SNAPSHOT+1）。
方式：adb 安装/启动/截图/UIAutomator dump + 服务端 curl 直连探针（匿名，无登录凭据）。登录相关项已单列。

| 项 | 真机/探针证据 | 裁定 |
|---|---|---|
| 紧凑模式三态开关 | 外观设置切「强制紧凑」后无布局变化；`rg isCompactLayout lib` 仅定义无生产消费者（消费方随 AppMetrics 回退删除） | **无效 → 回退上游原版**：删 key/Pref/设置项/弹窗/`compact_layout.dart`；`ComposerToolbarRow.narrowBreakpoint` 恢复字面量 `340.0` |
| 纯黑主题跟随主题色 | 开关前/后同页截图 diff：文字/图标色如 `(193,201,191)`→`(174,181,172)`，容器/描边层级变化；无崩溃 | **有效 → 保留（DIVERGE upstream，默认关）** |
| 导入设置不清箱 | 先开 `pureBlackSeedDerived`，经 关于→导入/导出设置→本地文件 导入 `{"setting":{}}`，重启后该开关仍为 ON（旧语义会清箱回落 OFF） | **有效 → 保留（DIVERGE upstream：归档缺失键保留本机值，换取原子回滚）** |
| 路由默认去重 | 首页双击同一视频卡只进一层；返回一次即回首页 | **有效 → 保留（DIVERGE upstream；`off:true` 可强制重复打开）** |
| 图片缓存上限/清理 | 上限设 1MB 后约 1 分钟内 关于页缓存 `5.29M`→`357.48K`（超限整库 `emptyCache`，非按量裁剪） | **有效 → 保留（DIVERGE upstream：默认 512MiB + 2 分钟采样整库清）；无崩溃/功能退化，按需注意重下图片** |
| `msgSysUpdateCursor` GET→POST | 匿名 curl：GET `-101 账号未登录`；POST **HTTP 405 Method Not Allowed** | **退化 → 回退上游 GET**（PITFALL：该接口只接受 GET，不能套用「写操作不进 GET query」） |
| `FavHttp.communityAction` 表单→JSON | 匿名 curl：JSON 与 form 均止步 `-101`，无登录无法区分；服务端未抓包定性 | **无实证 → 回退上游默认 form**（PITFALL：勿再仅凭「嵌套 Map 应 JSON」推断改 contentType，待登录抓包） |
| `LiveHttp.liveLikeReport` body→query | 匿名 curl 带有效 WBI 签名 + buvid3/4：body/form 与 query 均通过 WBI 校验到达账号校验 `-101`（无签名时 `-352`） | **无实证需搬 query → 回退上游 body/form**；保留 `wbiNoReplayExtra` 不重放保护 |

## 补充真机验证（2026-12-21 收尾轮）

同一 P40 Pro `MDX5T20730009849` / 最终 dev 包（SNAPSHOT+1），通过外部存储目录注入数据 + UI 操作验证：

| 项 | 真机证据 | 结果 |
|---|---|---|
| 代理非法存量配置 | 经「关于→导入/导出设置→本地文件导入」注入 `enableSystemProxy=true` + `systemProxyHost=socks5://10.0.0.2` / `10.0.0.2:7890`（port 7890）两组存量值，force-stop 重启；首页推荐流均正常加载，代理弹窗仍原样显示存量值，无崩溃 | **通过**：非法存量配置不阻断启动/联网，按 `resolveProxyConfig` 返回 null 静默直连（`mpv_proxy_options_test` 覆盖同口径） |
| 损坏 `entry.json` 隔离与残留 | 在 `Android/data/com.example.piliplus.dev/files/download/100/c_999/entry.json` 写入截断 JSON，启动后进入「离线缓存」：文件被改名 `entry.json.broken`，日志页显示「下载元数据损坏：1 条（已改名 .broken）」及路径/异常 | **通过**：坏条目不出现在列表、不阻断其它条目；目录与 `.broken` 文件留在磁盘（设计留证，无自动清理，等用户手动重下/清理） |
| 删除暂停当前条目自动续下一条 | 预置两条待下条目 A（真实 cid，开始下载到 `12.55M/66.53M` 后点暂停显示「暂停中」）与 B（等待中）；长按 A→删除→确认：A 的 `c_<cid>` 及 avid 父目录被删除，B 从「等待中」变为「获取播放地址失败」（已被发起） | **通过**：删除暂停当前条目会删除其目录并自动接手队列下一条；同轮也观察到失败条目自动推进到队列下一条 |

测试注入数据已在验证后从设备 `files/download/` 清除，测试注入的代理开关已关闭。

## 未闭合 / 需登录凭据（人工门）

- 已登录态下 `communityAction` 收藏/取消收藏成功与否、系统消息已读游标推进、直播点赞上报返回 `code=0`（P40 当前未登录且无凭据，需用户提供登录态/扫码）。
