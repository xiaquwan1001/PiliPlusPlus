# 通道归口表（A1 / R5，2026-12-16 落档）

> 口径（用户拍板 + `SYNTHESIS.md` §3）：**不合并** HTTP/gRPC 双通道实现，本表只做
> 「业务 → 主路/备路 → 入口文件 → 调用方 → Error.code 域注记」归口；新业务默认**单通道**，
> 必须同时存在 HTTP 与 gRPC 的，要在本表 + `test/http/api_channel_gate_test.dart` 的
> `channelTable` 登记。机器可读副本在 `channelTable`（测试会扫源码核对，不是空文档）。
>
> 本文件由审计交付物 `.pi/plans/2026-12-15-refactor-audit/A1-CHANNEL-TABLE.md`（`.pi` 目录被
> `.git/info/exclude` 排除，不随 git 追踪）搬入 `docs/` 以便仓库内可查；门禁测试注释与报错
> 文案已同步指向本文件。CI 守门靠 `test/http/api_channel_gate_test.dart` /
> `test/http/api_type_gate_test.dart` / `test/utils/models_boundary_test.dart`。

## 1. 主表（业务 → 主路/备路 → 入口文件 → 调用方 → Error.code 域）

| 业务 | 主路 | 备路 | 入口文件 | 调用方 | Error.code 域注记 |
|---|---|---|---|---|---|
| 评论主列表 | gRPC `ReplyGrpc.mainList` | HTTP `ReplyHttp.replyList`（仅评论体检工具） | `lib/grpc/reply.dart`、`lib/http/reply.dart` | `lib/pages/video/reply/controller.dart:82`、`lib/pages/main_reply/controller.dart:30`、`lib/pages/common/dyn/common_dyn_controller.dart:41`；HTTP：`lib/utils/reply_utils.dart:176` | gRPC：`GrpcReq.parseStatus` 从 `grpc-status-details-bin` 取 `Status.code`（如 `-400`）；HTTP：`apiError` 取 `res.data['code']`（B 站业务码如 `-101/-352/-509`）。两域不可互换，页面勿用 `err.code` 做跨通道分支（A1-F11）。`ReplyGrpc.loadMainListFilteredPages` 是主列表的本地过滤分页 helper（非 RPC），登记在同一行。 |
| 评论楼中楼/二级 | gRPC `ReplyGrpc.detailList` / `ReplyGrpc.dialogList` | HTTP `ReplyHttp.replyReplyList`（体检工具） | `lib/grpc/reply.dart`、`lib/http/reply.dart` | `lib/pages/video/reply_reply/controller.dart:183,190`；HTTP：`lib/utils/reply_utils.dart:198,213,248,275` | 同上（gRPC 状态码域 vs HTTP 业务码域）。 |
| 评论折叠/搜索/翻译 | gRPC `ReplyGrpc.foldList` / `searchItem` / `translateReply` | 无 | `lib/grpc/reply.dart` | `lib/pages/common/reply/fold/reply_fold_mixin.dart`、`lib/pages/video/reply/widgets/reply_search_item.dart`、`lib/pages/video/reply/widgets/reply_item_grpc.dart` | 仅 gRPC 码域（`parseStatus`）。 |
| 评论互动/写操作 | HTTP `ReplyHttp.hateReply` / `likeReply` / `replyTop` / `report` / `replyInteraction` / `replySubjectModify` / `getEmoteList`、`VideoHttp.replyAdd` / `replyDel` | 无 | `lib/http/reply.dart`、`lib/http/video.dart` | 评论操作条/举报/置顶/删除/发送/表情面板 | 仅 HTTP 业务码域（`apiError`）。 |
| 动态详情/列表/发布 | HTTP `DynamicsHttp.dynamicDetail` / `followDynamic` / `followUp` / `dynUpList` / `thumbDynamic` / `createDynamic` / `setTop` / `rmTop` / `voteInfo` / `doVote` 等 | 无 | `lib/http/dynamics.dart` | `lib/utils/request_utils.dart`、`lib/utils/page_utils.dart`、`lib/pages/dynamics_detail/**`、`lib/pages/dynamics/**` | 仅 HTTP 业务码域（`apiError`）。 |
| 动态 opus 详情 | HTTP `DynamicsHttp.opusDetail` | 无（`DynGrpc.opusDetail` 死 wrapper 已删，`GrpcUrl.opusDetail` 仅保留路径登记） | `lib/http/dynamics.dart` | `lib/pages/article/controller.dart:102` | 仅 HTTP 业务码域（`apiError`）。 |
| 动态点赞/转发列表 | gRPC `DynGrpc.likeList` / `repostList` | 无 | `lib/grpc/dyn.dart` | 动态点赞/转发列表页 | 仅 gRPC 码域（`parseStatus`）。 |
| 动态红点 | gRPC `DynGrpc.dynRed` | 无 | `lib/grpc/dyn.dart` | 动态入口红点 | 仅 gRPC 码域；`dynRed` 返回 `int?`（未读数），不是 `LoadingState`。 |
| 空间投稿搜索 | HTTP `MemberHttp.searchArchive`（web 归档页） | gRPC `SpaceGrpc.searchArchive`（搜索子页） | `lib/http/member.dart`、`lib/grpc/space.dart` | `lib/pages/member_video_web/archive/controller.dart:55`；`lib/pages/member_search/child/controller.dart:60` | **双活不同页面**：HTTP 走业务码域，gRPC 走状态码域；两页分别只按自己的域分支。 |
| 空间 opus 列表 | gRPC `SpaceGrpc.opusSpaceFlow` | 无（`MemberHttp.spaceOpus` 死 wrapper 已删） | `lib/grpc/space.dart` | `lib/pages/member_opus/controller.dart:73` | 仅 gRPC 码域（`parseStatus`）。 |
| 空间页其它投稿/合集/关注标签 | HTTP `MemberHttp.space` / `spaceArchive` / `spaceAudio` / `spaceCheese` / `seasonSeriesList` / `seasonSeriesWeb` / `spaceShop` / `coinArc` / `likeArc` / `memberGuard` 等 | 无 | `lib/http/member.dart` | 空间主页各 Tab | 仅 HTTP 业务码域（`apiError`）。 |
| 视频详情/播放地址/字幕 | HTTP `VideoHttp.videoIntro` / `videoUrl` / `relatedVideoList` / `playInfo` / `getSubtitles` / `videoshot` | 无（`ViewGrpc.view` 死 wrapper 已删，`GrpcUrl.view` 仅保留路径登记） | `lib/http/video.dart` | 视频详情页/播放器/字幕设置 | 仅 HTTP 业务码域（`apiError`）；播放地址失败由 `sponsor_block` 等分支使用 HTTP 状态码。 |
| 弹幕拉取/弹幕视图 | gRPC `DmGrpc.dmSegMobile` / `dmView` | 无（HTTP 无对应拉取） | `lib/grpc/dm.dart` | `lib/pages/danmaku/controller.dart:47`、`lib/services/download/download_service.dart` | 仅 gRPC 码域（`parseStatus`）。 |
| 音频（听视频） | gRPC `AudioGrpc.audioPlayUrl` / `audioPlayList` / `audioThumbUp` / `audioTripleLike` / `audioCoinAdd` | 无（`lib/http/music.dart` 是 BGM 详情，非同一业务） | `lib/grpc/audio.dart` | `lib/pages/audio/controller.dart` | 仅 gRPC 码域（`parseStatus`）。 |
| 私信/会话 | gRPC `ImGrpc.*` 17 个 RPC（`sendMsg`/`sessionMain`/`sessionSecondary`/`clearUnread`/`sessionUpdate`/`pinSession`/`unpinSession`/`deleteSessionList`/`getImSettings`/`setImSettings`/`keywordBlocking*`/`syncFetchSessionMsgs`/`getTotalUnread`/`sessionDetail`/`shareList`） | HTTP `MsgHttp.imUserInfos` / `getSessionSs` / `ackSessionMsg` / `msgUnread` / `msgFeedUnread` 等（收口设置/未读/辅助） | `lib/grpc/im.dart`、`lib/http/msg.dart` | 私信列表/会话页/未读角标/消息设置 | **双活互补**：gRPC 主聊走状态码域，HTTP 设置/未读走业务码域。`GrpcReq.request` 的 `account/accountType` 旁路形参保留但调用方不传，路由由 `api_type.dart` 路径登记承担（A1-F7 注释）。 |

## 2. `Error.code` 域差异（A1-F11 归口说明）

- **HTTP 侧**：`lib/http/error_msg.dart` 的 `apiError(res.data)` 把 `res.data['code']` 放进
  `Error.code`（B 站业务码，如 `-101` 未登录、`-352` 风控、`-509` 频率限制、`1` 等），
  文案经码表映射；少数路径（`sponsor_block.dart`、`GrpcReq` 的 `DioException`）放 HTTP 状态码。
- **gRPC 侧**：`lib/grpc/grpc_req.dart` 的 `parseStatus` 从 `grpc-status-details-bin` 的
  `Status.code` 取 `Error.code`（如 `-400`），或 `DioException.response?.statusCode`；
  服务端没给 message 时 `errMsg` 以 `missingMsgPrefix`（`grpc: 状态未知`）开头。
- **结论**：同一个 `LoadingState.Error.code` 在两通道含义不同。页面按 `err.code == 1/-352`
  等业务码分支只对 HTTP 行成立；不要写跨通道 `switch(code)`。本轮不加 `errorKind` 字段
  （会动 `loading_state.dart` 全仓 271 处消费），先靠本表 + 门禁登记。

## 3. F12：GrpcUrl 路径表与 ApiType 路由登记

- `GrpcUrl.full(String url) => HttpString.appBaseUrl + url` 统一拼接（`lib/grpc/url.dart`）；
  `lib/utils/accounts/api_type.dart` 的 34 处 `HttpString.appBaseUrl + GrpcUrl.*` 全部改为
  `GrpcUrl.full(GrpcUrl.*)`。
- 因 `full()` 不是常量表达式，`ApiType.apiTypeSet` 由 `const` 改为 `final`（仍只读使用：
  `account_mgr.dart`、`privacy_settings.dart`）。
- `GrpcUrl` 每条 RPC（解析后路径含 2 个 `/`）必须落在以下之一：
  1. `ApiType.apiTypeSet` 的某个账号分组（完整 URL，`GrpcUrl.full` 同口径）；
  2. `ApiType.grpcMainFallback` 显式回落 `main`：
     `audioPlayList` / `audioThumbUp` / `audioTripleLike` / `audioCoinAdd`（audio 4 条未分组）。
- 门禁：`test/http/api_type_gate_test.dart` 扫描 `lib/grpc/url.dart` 源码 + 断言
  `grpcMainFallback` 项都是真实 RPC 且不与 `apiTypeSet` 重复；合成未登记 RPC 必红。

## 4. F5：同 endpoint 多封装登记（只登记不动）

### 4.1 已去重（不改语义）

- `Api.unfavFolder`（`/x/v3/fav/folder/unfav`）与 `Api.unfavFavFolder` 同值：保留
  `Api.unfavFolder`、删除 `Api.unfavFavFolder`；2 个常量调用点均已改用 `Api.unfavFolder`
  （`FavHttp.unfavFavFolder` 与 `FavHttp.cancelSub` 的 `type == 11` 分支，均在 `lib/http/fav.dart`）。
- 门禁：`test/http/api_channel_gate_test.dart` 断言 `lib/http/api.dart` 不存在任何两个
  同值 `static const` 常量。

### 4.2 同 endpoint 多封装（本轮仅登记，不动代码）

| 组 | 封装 1 | 封装 2 | 共用 endpoint | 备注 |
|---|---|---|---|---|
| `followings` 双 wrapper 双模型 | `FollowHttp.followings` → `FollowData`（`lib/http/follow.dart`） | `DynamicsHttp.followings` → `FollowUpModel`（`lib/http/dynamics.dart`） | `Api.followings` | 两处都是活路：`lib/pages/follow/child/child_controller.dart:73` / `lib/pages/dynamics/controller.dart:159`；`FollowData` 只有 `list/total`，`FollowUpModel` 字段更多，合并前需逐页核字段消费（A1 §5.4）。 |
| `favFolder` 双 wrapper | `FavHttp.allFavFolders`（`lib/http/fav.dart:640`） | `FavHttp.videoInFolder`（`lib/http/fav.dart:653`） | 同 endpoint、query 不同 | 可保留，建议后续合并入参（未动）。 |
| `pgcIndexResult` 双 wrapper | `PgcHttp.pgcIndexResult`（`lib/http/pgc.dart:16`） | `PgcHttp.pgcIndex`（`lib/http/pgc.dart:61`，固定参数老包装） | `Api.pgcIndexResult` | 未动。 |
| `unfavSeason` 双 wrapper | `FavHttp.cancelSub`（`lib/http/fav.dart:80`，`type != 11` 分支） | `FavHttp.seasonFav`（`lib/http/fav.dart:485`） | `Api.unfavSeason` | 未动。 |
| `danmakuRecall` 双 wrapper（疑似错配） | `DanmakuHttp.danmakuRecall`（`lib/http/danmaku.dart:138`，用 `Api.danmakuRecall`） | `DanmakuHttp.danmakuEditState` 已由 W-B 按 0 调用删除 | `Api.danmakuEditState`（`/x/v2/dm/edit/state`）定义保留未用 | **默认不动**：疑似历史错配，需抓包确认服务端协议后再决定是否改回 `Api.danmakuEditState`（A1-F5-6）。 |

## 5. 约定 / 门禁清单（避免假绿）

1. `test/http/api_channel_gate_test.dart`：`channelTable` 必须覆盖 `lib/grpc/*.dart`
   （除 `grpc_req.dart`/`url.dart`）的全部 public `static Future` 方法；表中列出的 HTTP/gRPC
   符号必须存在；双通道行集合当前为 4 行（评论主列表、评论楼中楼/二级、空间投稿搜索、私信/会话）。
   新增 gRPC 方法不登记 ⇒ 红；删/改名方法不更新表 ⇒ 红。
2. `test/http/api_type_gate_test.dart`：`GrpcUrl` 每条 RPC 必须被 `apiTypeSet` 或
   `grpcMainFallback` 覆盖；未登记合成 RPC 必红。
3. `test/utils/models_boundary_test.dart`：F8 边界门禁（legacy `lib/models/` 除 `common/`
   不新增文件；`models_new` 不新增 legacy import；跨目录同名顶层类白名单冻结）。
4. 新增同 endpoint 包装：先在本文件 §4.2 登记；若引入新 `Api` 常量与既有值相同，第 4.1
   门禁直接红。新增双通道业务：先登记本表 + `channelTable`，再写实现。
