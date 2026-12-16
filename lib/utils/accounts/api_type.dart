import 'package:piliplusplus/grpc/url.dart';
import 'package:piliplusplus/http/api.dart';
import 'package:piliplusplus/models/common/account_type.dart';

abstract final class ApiType {
  // gRPC 的 path 是完整 URL（`GrpcUrl.full(GrpcUrl.*)`，`GrpcReq.request` 按同一 base
  // 拼接），因此这里按完整 URL 登记；未登记的 gRPC 路径回落 main（显式名单见
  // [grpcMainFallback]，`test/http/api_type_gate_test.dart` 门禁校验登记完整）。
  // `GrpcUrl.full(...)` 不是常量表达式，因此本表是 `final` 而非 `const`。
  static final Map<AccountType, Set<String>> apiTypeSet = {
    AccountType.heartbeat: {
      Api.videoIntro,
      Api.replyList,
      Api.replyReplyList,

      // history
      Api.heartBeat,
      Api.historyReport,
      Api.roomEntryAction,
      Api.liveLikeReport,
      Api.mediaListHistory,

      // live trace
      Api.liveTraceE,
      Api.liveTraceX,

      // Api.historyList,
      // Api.pauseHistory,
      // Api.clearHistory,
      // Api.delHistory,
      // Api.searchHistory,
      // Api.historyStatus,

      // progress
      Api.pgcInfo,
      Api.pugvInfo,

      Api.ab2c,
      Api.liveRoomInfo,
      Api.liveRoomInfoH5,
      Api.onlineTotal,
      Api.dynamicDetail,
      Api.aiConclusion,
      Api.seasonArchives,
      Api.seriesArchives,
      Api.liveRoomDmToken,
      Api.liveRoomDmPrefetch,
      Api.superChatMsg,
      Api.getLiveInfoByUser,

      // gRPC：评论 / 动态 / 私信 / 空间
      GrpcUrl.full(GrpcUrl.mainList),
      GrpcUrl.full(GrpcUrl.detailList),
      GrpcUrl.full(GrpcUrl.foldList),
      GrpcUrl.full(GrpcUrl.dialogList),
      GrpcUrl.full(GrpcUrl.searchItem),
      GrpcUrl.full(GrpcUrl.translateReply),
      GrpcUrl.full(GrpcUrl.dynRed),
      GrpcUrl.full(GrpcUrl.opusDetail),
      GrpcUrl.full(GrpcUrl.opusSpaceFlow),
      GrpcUrl.full(GrpcUrl.likeList),
      GrpcUrl.full(GrpcUrl.repostList),
      GrpcUrl.full(GrpcUrl.sendMsg),
      GrpcUrl.full(GrpcUrl.shareList),
      GrpcUrl.full(GrpcUrl.sessionMain),
      GrpcUrl.full(GrpcUrl.sessionSecondary),
      GrpcUrl.full(GrpcUrl.clearUnread),
      GrpcUrl.full(GrpcUrl.sessionUpdate),
      GrpcUrl.full(GrpcUrl.pinSession),
      GrpcUrl.full(GrpcUrl.unpinSession),
      GrpcUrl.full(GrpcUrl.deleteSessionList),
      GrpcUrl.full(GrpcUrl.getImSettings),
      GrpcUrl.full(GrpcUrl.setImSettings),
      GrpcUrl.full(GrpcUrl.keywordBlockingList),
      GrpcUrl.full(GrpcUrl.keywordBlockingAdd),
      GrpcUrl.full(GrpcUrl.keywordBlockingDelete),
      GrpcUrl.full(GrpcUrl.syncFetchSessionMsgs),
      GrpcUrl.full(GrpcUrl.getTotalUnread),
      GrpcUrl.full(GrpcUrl.sessionDetail),
      GrpcUrl.full(GrpcUrl.searchArchive),

      // Api.memberInfo,
      // Api.bgmDetail,
      // Api.space,
      // Api.spaceAudio,
      // Api.spaceComic,
      // Api.spaceArchive,
      // Api.spaceChargingArchive,
      // Api.spaceSeason,
      // Api.spaceSeries,
      // Api.spaceBangumi,
      // Api.spaceOpus,
      // Api.spaceFav,
      // Api.seasonSeries,
      // Api.matchInfo,
      // Api.articleList,
      // Api.opusDetail,
      // Api.articleView,
      // Api.articleInfo,
    },
    AccountType.recommend: {
      Api.recommendListWeb,
      Api.recommendListApp,
      Api.feedDislike,
      Api.feedDislikeCancel,
      Api.hotList,
      Api.relatedList,
      Api.liveList,
      Api.searchTrending,
      Api.searchRecommend,
      Api.getRankApi,
      Api.pgcRank,
      Api.pgcSeasonRank,
      Api.pgcIndexResult,
      Api.popularSeriesOne,
      Api.popularSeriesList,
      Api.popularPrecious,
      Api.liveAreaList,
      Api.liveFeedIndex,
      Api.liveSecondList,
      Api.liveRoomAreaList,
      Api.bgmRecommend,
      Api.dynTopicRcmd,
      Api.topicFeed,
      Api.topicTop,
      Api.liveFeedback,
      // 不同账号搜索结果可能不一样
      Api.hotSearchList,
      Api.searchDefault,
      Api.searchSuggest,
      Api.searchByType,
      Api.searchAll,
      Api.dynSearch,
      Api.searchArchive,
      Api.liveSearch,
    },
    // progress
    AccountType.video: {
      Api.ugcUrl,
      Api.pgcUrl,
      Api.pugvUrl,
      Api.ogvUrl,
      Api.tvPlayUrl,
      Api.videoshot,

      // gRPC：弹幕段 / 播放
      GrpcUrl.full(GrpcUrl.dmSegMobile),
      GrpcUrl.full(GrpcUrl.dmView),
      GrpcUrl.full(GrpcUrl.view),
      GrpcUrl.full(GrpcUrl.audioPlayUrl),
    },
  };

  /// 不随账号分组、显式回落 `main` 的 gRPC RPC（未列入 [apiTypeSet]）。
  /// 每条都必须对应 `GrpcUrl` 的一个 RPC 常量；新增 RPC 要么进 [apiTypeSet]，
  /// 要么在此显式登记（见 `test/http/api_type_gate_test.dart`）。
  static const Set<String> grpcMainFallback = {
    GrpcUrl.audioPlayList,
    GrpcUrl.audioThumbUp,
    GrpcUrl.audioTripleLike,
    GrpcUrl.audioCoinAdd,
  };

  static const loginApi = {
    Api.getTVCode,
    Api.qrcodePoll,
    Api.getCaptcha,
    Api.getWebKey,
    Api.appSmsCode,
    Api.loginByPwdApi,
    Api.logInByAppSms,
    Api.safeCenterGetInfo,
    Api.preCapture,
    Api.safeCenterSmsCode,
    Api.safeCenterSmsVerify,
    Api.oauth2AccessToken,
  };
}
