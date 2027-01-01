// dart format width=110

import 'dart:io';

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart' show DanmakuElem, DmSegMobileReply;
import 'package:PiliPlus/grpc/grpc_req.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/danmaku/view.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

class _Player extends Fake implements PlPlayerController {
  @override
  final enableShowDanmaku = true.obs;
  @override
  bool showDanmaku = true;
  @override
  PlayerStatus playerStatus = .playing;
  @override
  double get playbackSpeed => 1;
  @override
  int positionInMilliseconds = 0;
  @override
  bool get mergeDanmaku => false;
  @override
  bool get showVipDanmaku => false;
  @override
  RuleFilter filters = RuleFilter.empty();
  @override
  Set<int> dmState = {};
  @override
  DanmakuController<DanmakuExtra>? danmakuController;

  late ValueChanged<Duration> positionListener;
  late ValueChanged<PlayerStatus> statusListener;
  @override
  void addPositionListener(ValueChanged<Duration> listener) => positionListener = listener;
  @override
  void addStatusLister(ValueChanged<PlayerStatus> listener) => statusListener = listener;
  @override
  void removePositionListener(ValueChanged<Duration> listener) {}
  @override
  void removeStatusLister(ValueChanged<PlayerStatus> listener) {}

  void tick(int ms) {
    positionInMilliseconds = ms;
    positionListener(Duration(milliseconds: ms));
  }

  void seek(int ms) {
    danmakuController!.clear();
    tick(ms);
  }

  Iterable<String> get shown =>
      danmakuController!.scrollDanmaku.expand((track) => track).map((item) => item.content.text);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Player player;
  final requests = <RequestInterceptorHandler>[];
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('pili-danmaku-test-');
    Hive.init(dir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    Request();
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path.endsWith('/DmSegMobile')) {
              requests.add(handler);
            } else {
              handler.resolve(Response(requestOptions: options, data: {'code': -1}));
            }
          },
        ),
      );
  });
  tearDownAll(() async {
    Request.dio.close(force: true);
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() {
    requests.clear();
    player = _Player();
  });

  Future<void> start(WidgetTester tester, {int cid = 1}) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: PlDanmaku(
          cid: cid,
          playerController: player,
          isFullScreen: false,
          isFileSource: false,
          isPipMode: false,
        ),
      ),
    );
    await tester.pump(Duration.zero);
  }

  Future<void> reply(
    WidgetTester tester,
    List<int> times, {
    int state = 0,
    List<String> status = const ['0'],
  }) async {
    final data = DmSegMobileReply(
      state: state,
      elems: [for (final ms in times) DanmakuElem(progress: ms, content: '$ms', mode: 1)],
    );
    final response = Response(
      requestOptions: RequestOptions(),
      data: GrpcReq.compressProtobuf(data.writeToBuffer()),
      headers: Headers.fromMap({'grpc-status': status}),
    );
    requests.removeAt(0).resolve(response);
    await tester.pump(Duration.zero);
  }

  testWidgets('replays cached danmaku after seeking back with sparse ticks', (tester) async {
    await start(tester);
    await reply(tester, [10100, 10300, 15000, 20000]);
    player.tick(10100);
    expect(player.shown, ['10100']);
    for (var i = 0; i < 3; i++) {
      player.seek(20000);
      expect(player.shown, ['20000']);
      player.seek(10000);
      expect(player.shown, isEmpty);
      player
        ..tick(10240)
        ..tick(10330)
        ..tick(10390);
      expect(player.shown, ['10100', '10300']);
    }
    expect(requests, isEmpty);
  });

  testWidgets('a late segment supplies the seek target once, not skipped minutes', (tester) async {
    await start(tester);
    await reply(tester, [10100, 15000]);
    player.seek(370000);
    await tester.pump(Duration.zero);
    player
      ..seek(10000)
      ..seek(380000)
      ..tick(380100);
    await tester.pump(Duration.zero);
    expect(requests, hasLength(1));
    await reply(tester, [370000, 380000, 380100, 380200]);
    player
      ..tick(380200)
      ..tick(380240);
    expect(player.shown, ['380000', '380100', '380200']);
  });

  testWidgets('a delayed response never floods the canvas with old or hidden comments', (tester) async {
    await start(tester);
    for (int ms = 10000; ms <= 13000; ms += 100) {
      player.tick(ms);
    }
    await reply(tester, [10000, 11900, 12500, 13000, 13200, 13400]);
    player.tick(13050);
    expect(player.shown, ['12500', '13000']);
    player
      ..enableShowDanmaku.value = false
      ..tick(13200)
      ..enableShowDanmaku.value = true
      ..tick(13400);
    expect(player.shown, ['12500', '13000', '13400']);
    expect(requests, isEmpty);
  });

  testWidgets('returning to an empty segment can recover without reopening the video', (tester) async {
    await start(tester);
    await reply(tester, []);
    player
      ..tick(10000)
      ..tick(10100);
    await tester.pump(Duration.zero);
    expect(requests, isEmpty);
    player.seek(370000);
    await tester.pump(Duration.zero);
    await reply(tester, [370100]);
    player.tick(370100);
    expect(player.shown, ['370100']);
    player.seek(10000);
    await tester.pump(Duration.zero);
    expect(requests, hasLength(1));
    await reply(tester, [10100]);
    player.tick(10100);
    expect(player.shown, ['10100']);
  });

  testWidgets('toggling retries an empty reply, but not a closed or cached segment', (tester) async {
    await start(tester);
    await reply(tester, []);
    player
      ..tick(10000)
      ..enableShowDanmaku.value = false
      ..tick(10100);
    await tester.pump(Duration.zero);
    expect(requests, isEmpty);
    player
      ..enableShowDanmaku.value = true
      ..tick(10200);
    await tester.pump(Duration.zero);
    expect(requests, hasLength(1));
    await reply(tester, [10200]);
    player.tick(10300);
    expect(player.shown, ['10200']);
    player.seek(370000);
    await tester.pump(Duration.zero);
    await reply(tester, [], state: 1);
    expect(player.dmState, {1});
    player
      ..enableShowDanmaku.value = false
      ..enableShowDanmaku.value = true
      ..tick(370100)
      ..seek(10200);
    await tester.pump(Duration.zero);
    expect(player.shown, ['10200']);
    expect(requests, isEmpty);
  });

  testWidgets('a thrown gRPC error cannot leave a segment permanently pending', (tester) async {
    await start(tester);
    // Dio throws when reading a non-unique Grpc-Status header.
    await reply(tester, [], status: ['0', '0']);
    player
      ..seek(20000)
      ..seek(10000);
    await tester.pump(Duration.zero);
    expect(requests, hasLength(1));
    await reply(tester, [10100]);
    player.tick(10100);
    expect(player.shown, ['10100']);
  });

  testWidgets('a stalled segment times out and its late reply is ignored', (tester) async {
    await start(tester);
    player.tick(10000);
    await tester.pump(const Duration(seconds: 31));
    player.seek(5000);
    await tester.pump(Duration.zero);
    expect(requests, hasLength(2));
    await reply(tester, [5100]);
    await reply(tester, [5200]);
    player.tick(5200);
    expect(player.shown, ['5200']);
  });

  testWidgets('a previous video cannot complete the new segment request', (tester) async {
    await start(tester);
    player.tick(10000);
    await start(tester, cid: 2);
    player.tick(10000);
    await tester.pump(Duration.zero);
    expect(requests, hasLength(2));
    await reply(tester, [10100], state: 1);
    await reply(tester, [10200]);
    player
      ..tick(10100)
      ..tick(10200);
    expect(player.dmState, isEmpty);
    expect(player.shown, ['10200']);
  });

  testWidgets('the canvas follows resumed playback after a seek', (tester) async {
    await start(tester);
    await reply(tester, [10100, 20000]);
    player.tick(20000);
    player.statusListener(player.playerStatus = .paused);
    player.seek(10000);
    expect(player.danmakuController!.running, isFalse);
    player
      ..playerStatus = .playing
      ..tick(10100);
    await tester.pump(Duration.zero);
    await tester.pump(const Duration(milliseconds: 120));
    expect(player.danmakuController!.running, isTrue);
    expect(player.shown, ['10100']);
    expect(player.danmakuController!.scrollDanmaku.first.single.drawTick, isNotNull);
  });
}
