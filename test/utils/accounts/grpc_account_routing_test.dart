import 'package:piliplusplus/grpc/url.dart';
import 'package:piliplusplus/http/api.dart';
import 'package:piliplusplus/http/constants.dart';
import 'package:piliplusplus/models/common/account_type.dart';
import 'package:piliplusplus/utils/accounts.dart';
import 'package:piliplusplus/utils/accounts/account.dart';
import 'package:piliplusplus/utils/accounts/account_manager/account_mgr.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

LoginAccount _loginAccount(int mid) => LoginAccount(
  BiliCookieJar.fromJson({'DedeUserID': '$mid'}),
  'access-key-$mid',
  'refresh-$mid',
);

/// 社交内容 gRPC（评论 / 动态 / opus / 私信 / 空间搜索）必须跟随主账号身份，
/// 不能因为「无痕」把 heartbeat 槽位切到 [AnonymousAccount] 就整批变匿名。
const _socialGrpcUrls = [
  GrpcUrl.mainList,
  GrpcUrl.detailList,
  GrpcUrl.foldList,
  GrpcUrl.dialogList,
  GrpcUrl.searchItem,
  GrpcUrl.translateReply,
  GrpcUrl.dynRed,
  GrpcUrl.opusDetail,
  GrpcUrl.opusSpaceFlow,
  GrpcUrl.likeList,
  GrpcUrl.repostList,
  GrpcUrl.sendMsg,
  GrpcUrl.shareList,
  GrpcUrl.sessionMain,
  GrpcUrl.sessionSecondary,
  GrpcUrl.clearUnread,
  GrpcUrl.sessionUpdate,
  GrpcUrl.pinSession,
  GrpcUrl.unpinSession,
  GrpcUrl.deleteSessionList,
  GrpcUrl.getImSettings,
  GrpcUrl.setImSettings,
  GrpcUrl.keywordBlockingList,
  GrpcUrl.keywordBlockingAdd,
  GrpcUrl.keywordBlockingDelete,
  GrpcUrl.syncFetchSessionMsgs,
  GrpcUrl.getTotalUnread,
  GrpcUrl.sessionDetail,
  GrpcUrl.searchArchive,
];

void main() {
  late LoginAccount mainAccount;
  late LoginAccount videoAccount;
  late LoginAccount heartbeatAccount;

  setUpAll(() {
    // 无痕场景要用 AnonymousAccount 单例，先替换它的 buvid 拉取避免真发网络请求。
    AnonymousAccount.fetchBuvid = (account) async {};
  });

  setUp(() {
    mainAccount = _loginAccount(100);
    videoAccount = _loginAccount(101);
    heartbeatAccount = _loginAccount(102);
    Accounts.accountMode
      ..[AccountType.main.index] = mainAccount
      ..[AccountType.video.index] = videoAccount
      ..[AccountType.heartbeat.index] = heartbeatAccount;
  });

  group('findAccount routes gRPC paths (path = appBaseUrl + GrpcUrl.*)', () {
    test('DmSegMobile (弹幕段) routes to video, not main', () {
      expect(
        AccountManager.findAccount(HttpString.appBaseUrl + GrpcUrl.dmSegMobile),
        same(videoAccount),
      );
    });

    test('Reply MainList (评论) routes to main', () {
      expect(
        AccountManager.findAccount(HttpString.appBaseUrl + GrpcUrl.mainList),
        same(mainAccount),
      );
    });

    test('unregistered gRPC path still falls back to main', () {
      expect(
        AccountManager.findAccount(
          '${HttpString.appBaseUrl}/bilibili.unregistered.v1.Nope/Nope',
        ),
        same(mainAccount),
      );
    });

    test('existing HTTP routing is unchanged', () {
      expect(AccountManager.findAccount(Api.replyList), same(heartbeatAccount));
      expect(AccountManager.findAccount(Api.ugcUrl), same(videoAccount));
    });
  });

  group('心跳槽位无痕（heartbeat = AnonymousAccount）', () {
    setUp(() {
      Accounts.accountMode[AccountType.heartbeat.index] = AnonymousAccount();
    });

    test('IM / 评论 / 动态 / opus / 空间 gRPC 仍路由到 main 登录账号', () {
      final mainAccount = Accounts.main;
      expect(mainAccount.isLogin, isTrue);
      expect(Accounts.heartbeat, isA<AnonymousAccount>());

      for (final url in _socialGrpcUrls) {
        expect(
          AccountManager.findAccount(HttpString.appBaseUrl + url),
          same(mainAccount),
          reason: '无痕模式下 $url 不应回落到匿名 heartbeat 槽位',
        );
      }
      // 代表性接口点名：IM 私信、评论、动态/opus、空间搜索
      expect(
        AccountManager.findAccount(HttpString.appBaseUrl + GrpcUrl.sendMsg),
        same(mainAccount),
      );
      expect(
        AccountManager.findAccount(HttpString.appBaseUrl + GrpcUrl.mainList),
        same(mainAccount),
      );
      expect(
        AccountManager.findAccount(HttpString.appBaseUrl + GrpcUrl.dynRed),
        same(mainAccount),
      );
      expect(
        AccountManager.findAccount(
          HttpString.appBaseUrl + GrpcUrl.opusDetail,
        ),
        same(mainAccount),
      );
      expect(
        AccountManager.findAccount(
          HttpString.appBaseUrl + GrpcUrl.searchArchive,
        ),
        same(mainAccount),
      );
    });

    test('观看历史/进度等 heartbeat 请求仍按心跳槽位隔离（保持无痕语义）', () {
      final anonymous = Accounts.heartbeat;
      for (final path in [
        Api.heartBeat,
        Api.historyReport,
        Api.roomEntryAction,
        Api.mediaListHistory,
        Api.pgcInfo,
      ]) {
        expect(AccountManager.findAccount(path), same(anonymous), reason: path);
      }
    });

    test('弹幕/播放 gRPC 仍路由到 video 槽位', () {
      expect(
        AccountManager.findAccount(HttpString.appBaseUrl + GrpcUrl.dmSegMobile),
        same(Accounts.video),
      );
      expect(
        AccountManager.findAccount(HttpString.appBaseUrl + GrpcUrl.view),
        same(Accounts.video),
      );
    });
  });

  test("Options.extra['account'] overrides the path-based routing", () {
    final options = RequestOptions(
      path: HttpString.appBaseUrl + GrpcUrl.dmSegMobile,
      method: 'POST',
      responseType: ResponseType.bytes,
      extra: {'account': const NoAccount()},
    );
    AccountManager().onRequest(options, RequestInterceptorHandler());
    expect(options.extra['account'], same(const NoAccount()));
  });
}
