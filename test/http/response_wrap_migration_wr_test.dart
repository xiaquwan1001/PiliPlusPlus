// A1-F2 后续批次（W-R）的端到端契约：`lib/http/{fan,black,match,follow}.dart`
// 中从 `if (res.data['code'] == 0) ... else apiError(res.data)` 迁到
// [wrapResponse] 的接口，`code == 0` 才进 parse，`code != 0` 仍走 [apiError]
// 语义（码表文案 + `Error.code`）。
//
// 每接口抽真实 wrapper 走 `Request()` 拦截链（adapter 脚本化，不联网）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:piliplusplus/http/black.dart';
import 'package:piliplusplus/http/error_msg.dart';
import 'package:piliplusplus/http/fan.dart';
import 'package:piliplusplus/http/follow.dart';
import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/http/match.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';

import 'scripted_adapter.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-f2-wrap-wr-');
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

  group('fan.dart（fans）', () {
    test('code == 0 解析 data', () async {
      install({
        'code': 0,
        'data': {'list': [], 'total': 0},
      });
      final state = await FanHttp.fans(vmid: 1);
      expect(state, isA<Success>());
      final data = state.dataOrNull!;
      expect(data.list, isEmpty);
      expect(data.total, 0);
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await FanHttp.fans(vmid: 1);
      expectApiError(state);
    });
  });

  group('black.dart（blackList）', () {
    test('code == 0 解析 data', () async {
      install({
        'code': 0,
        'data': {'list': [], 'total': 0},
      });
      final state = await BlackHttp.blackList(pn: 1);
      expect(state, isA<Success>());
      final data = state.dataOrNull!;
      expect(data.list, isEmpty);
      expect(data.total, 0);
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await BlackHttp.blackList(pn: 1);
      expectApiError(state);
    });
  });

  group('match.dart（matchInfo）', () {
    test('code == 0 解析 data.contest', () async {
      install({
        'code': 0,
        'data': {
          'contest': {'game_stage': 'x'},
        },
      });
      final state = await MatchHttp.matchInfo(1);
      expect(state, isA<Success>());
      expect(state.dataOrNull?.gameStage, 'x');
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await MatchHttp.matchInfo(1);
      expectApiError(state);
    });
  });

  group('follow.dart（followings）', () {
    test('code == 0 解析 data', () async {
      install({
        'code': 0,
        'data': {'list': [], 'total': 0},
      });
      final state = await FollowHttp.followings(vmid: 1);
      expect(state, isA<Success>());
      final data = state.dataOrNull!;
      expect(data.list, isEmpty);
      expect(data.total, 0);
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await FollowHttp.followings(vmid: 1);
      expectApiError(state);
    });
  });

  group('follow.dart（sortFollowTag）', () {
    test('code == 0 返回 Success(null)', () async {
      install({'code': 0});
      final state = await FollowHttp.sortFollowTag(tagids: '1,2');
      expect(state, isA<Success>());
      expect((state as Success).response, isNull);
    });

    test('code != 0 走 apiError（code + 码表文案）', () async {
      install(failureBody);
      final state = await FollowHttp.sortFollowTag(tagids: '1,2');
      expectApiError(state);
    });
  });
}
