// A1-F2 后续批次（W-Q）的端到端契约：`lib/http/{video,dynamics,msg,login,
// reply,search,danmaku,music,danmaku_block,validate}.dart` 中从
// `if (res.data['code'] == 0) ... else apiError(res.data)` 迁到 [wrapResponse]
// 的接口，`code == 0` 才进 parse，`code != 0` 仍走 [apiError] 语义（码表文案 +
// `Error.code`），非 Map body 由传输层归一后降级成 Error，不得抛 TypeError。
//
// 每文件抽一个真实 wrapper 走 `Request()` 拦截链（adapter 脚本化，不联网）。
import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:piliplusplus/http/danmaku.dart';
import 'package:piliplusplus/http/danmaku_block.dart';
import 'package:piliplusplus/http/dynamics.dart';
import 'package:piliplusplus/http/error_msg.dart';
import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/http/login.dart';
import 'package:piliplusplus/http/msg.dart';
import 'package:piliplusplus/http/music.dart';
import 'package:piliplusplus/http/reply.dart';
import 'package:piliplusplus/http/search.dart';
import 'package:piliplusplus/http/validate.dart';
import 'package:piliplusplus/http/video.dart';
import 'package:piliplusplus/models/common/account_type.dart';
import 'package:piliplusplus/utils/accounts.dart';
import 'package:piliplusplus/utils/accounts/account.dart';
import 'package:piliplusplus/utils/global_data.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';

import 'scripted_adapter.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-f2-wrap-wq-');
    Hive.init(tempDir.path);
    final setting = await Hive.openBox<dynamic>('setting');
    GStorage.setting = setting;
    GStorage.localCache = await Hive.openBox<dynamic>('localCache');
    await setting.put(SettingBoxKey.retryCount, 0);
    await setting.put(SettingBoxKey.enableHttp2, false);
    Request(); // 触发 dio 单例构造
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  void install(dynamic body) {
    Request.dio.httpClientAdapter = ScriptedAdapter(
      (_, _) => jsonBody(body as Map<String, dynamic>, 200),
    );
  }

  void expectApiError(LoadingState<dynamic> state, {int? code}) {
    expect(state, isA<Error>());
    final err = state as Error;
    expect(err.code, code ?? -352);
    expect(err.errMsg, errorMsg[-352], reason: '码表文案优先于服务端 message');
    expect(err.errMsg, isNot('服务端那句模糊的话'));
    expect(err.alreadyToasted, isFalse);
    expect(err.cancelled, isFalse);
  }

  const failureBody = {'code': -352, 'message': '服务端那句模糊的话'};

  group('video.dart（onlineTotal）', () {
    test('code == 0 解析 data.total', () async {
      install({
        'code': 0,
        'data': {'total': 42},
      });
      final state = await VideoHttp.onlineTotal(cid: 1, bvid: 'BV1xx411c7mD');
      expect(state, isA<Success>());
      expect(state.dataOrNull, '42');
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await VideoHttp.onlineTotal(cid: 1, bvid: 'BV1xx411c7mD');
      expectApiError(state);
    });
  });

  group('video.dart（pgcAdd）', () {
    test('code == 0 取 result.toast（非 data）', () async {
      install({
        'code': 0,
        'result': {'toast': '已追番'},
      });
      final state = await VideoHttp.pgcAdd(seasonId: 7);
      expect(state, isA<Success>());
      expect(state.dataOrNull, '已追番');
    });
  });

  group('video.dart（relationMod）', () {
    test('code != 0 时不写 Pref 黑名单（副作用只在成功 parse 内）', () async {
      final original = Accounts.get(AccountType.main);
      final oldBlackMids = {...Pref.blackMids};
      Accounts.accountMode[AccountType.main.index] = LoginAccount(
        DefaultCookieJar(),
        null,
        null,
      );
      Pref.blackMids = <int>{};
      try {
        install(failureBody);
        final state = await VideoHttp.relationMod(
          mid: 12345,
          act: 5,
          reSrc: 1,
        );
        expectApiError(state);
        expect(Pref.blackMids, isNot(contains(12345)));
        expect(GlobalData().blackMids, isNot(contains(12345)));
      } finally {
        Accounts.accountMode[AccountType.main.index] = original;
        Pref.blackMids = oldBlackMids;
      }
    });
  });

  group('dynamics.dart（createDynamic）', () {
    test('code == 0 直接返回 data', () async {
      install({
        'code': 0,
        'data': {'dynamic_id': 'd1'},
      });
      final state = await DynamicsHttp.createDynamic(rawText: 'hi');
      expect(state, isA<Success>());
      expect(state.dataOrNull, {'dynamic_id': 'd1'});
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await DynamicsHttp.createDynamic(rawText: 'hi');
      expectApiError(state);
    });
  });

  group('msg.dart（msgSysUpdateCursor）', () {
    test('code == 0 返回 Success(null)', () async {
      install({'code': 0, 'data': null});
      final state = await MsgHttp.msgSysUpdateCursor(5);
      expect(state, isA<Success>());
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await MsgHttp.msgSysUpdateCursor(5);
      expectApiError(state);
    });
  });

  group('login.dart（logout）', () {
    final account = LoginAccount(DefaultCookieJar(), null, null);

    test('code == 0 返回 Success(null)', () async {
      install({'code': 0, 'data': null});
      final state = await LoginHttp.logout(account);
      expect(state, isA<Success>());
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await LoginHttp.logout(account);
      expectApiError(state);
    });
  });

  group('reply.dart（getEmoteList）', () {
    test('code == 0 解析 data.packages', () async {
      install({
        'code': 0,
        'data': {'packages': []},
      });
      final state = await ReplyHttp.getEmoteList();
      expect(state, isA<Success>());
      expect(state.dataOrNull, isEmpty);
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await ReplyHttp.getEmoteList();
      expectApiError(state);
    });
  });

  group('search.dart（pugvInfo）', () {
    test('code == 0 解析 data', () async {
      install({
        'code': 0,
        'data': {'season_id': 7},
      });
      final state = await SearchHttp.pugvInfo(seasonId: 7);
      expect(state, isA<Success>());
      expect(state.dataOrNull!.seasonId, 7);
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await SearchHttp.pugvInfo(seasonId: 7);
      expectApiError(state);
    });
  });

  group('danmaku.dart（danmakuLike）', () {
    test('code == 0 返回 Success(null)', () async {
      install({'code': 0, 'data': null});
      final state = await DanmakuHttp.danmakuLike(
        isLike: true,
        cid: 1,
        id: 1,
      );
      expect(state, isA<Success>());
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await DanmakuHttp.danmakuLike(
        isLike: true,
        cid: 1,
        id: 1,
      );
      expectApiError(state);
    });
  });

  group('danmaku.dart（danmakuRecall）', () {
    test('code == 0 取整 body 的 message（非 data）', () async {
      install({'code': 0, 'message': '已撤回'});
      final state = await DanmakuHttp.danmakuRecall(cid: 1, id: 1);
      expect(state, isA<Success>());
      expect(state.dataOrNull, '已撤回');
    });
  });

  group('music.dart（wishUpdate）', () {
    test('code == 0 返回 Success(null)', () async {
      install({'code': 0, 'data': null});
      final state = await MusicHttp.wishUpdate('1', true);
      expect(state, isA<Success>());
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await MusicHttp.wishUpdate('1', true);
      expectApiError(state);
    });
  });

  group('danmaku_block.dart（danmakuFilterDel）', () {
    test('code == 0 返回 Success(null)', () async {
      install({'code': 0, 'data': null});
      final state = await DanmakuFilterHttp.danmakuFilterDel(ids: 1);
      expect(state, isA<Success>());
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await DanmakuFilterHttp.danmakuFilterDel(ids: 1);
      expectApiError(state);
    });
  });

  group('validate.dart（gaiaVgateRegister）', () {
    test('code == 0 直接返回 data', () async {
      install({
        'code': 0,
        'data': {'v_voucher': 'v'},
      });
      final state = await ValidateHttp.gaiaVgateRegister('v');
      expect(state, isA<Success>());
      expect(state.dataOrNull, {'v_voucher': 'v'});
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await ValidateHttp.gaiaVgateRegister('v');
      expectApiError(state);
    });
  });

  test('非 Map body：经传输层归一后降级成 Error，不抛 TypeError', () async {
    Request.dio.httpClientAdapter = ScriptedAdapter(
      (_, _) => ResponseBody.fromString(
        '[]',
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );
    final state = await ValidateHttp.gaiaVgateRegister('v');
    expect(state, isA<Error>());
    final err = state as Error;
    expect(err.code, -1);
    expect(err.errMsg, '响应格式异常');
  });
}
