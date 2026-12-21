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

## 未闭合 / 需登录凭据（人工门）

- 已登录态下 `communityAction` 收藏/取消收藏成功与否、系统消息已读游标推进、直播点赞上报返回 `code=0`。
- 代理非法存量配置（socks5:// / host 带端口）升级后的静默直连：本机无存量配置，未测；新填校验 toast 可读代码路径。
- 下载损坏 `entry.json.broken` 目录删除残留、删除暂停/失败当前条目自动续下一条：未测（需下载数据与私有目录）。
