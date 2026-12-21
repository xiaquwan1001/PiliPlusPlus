// 视频页关闭后必须归还共享播放器上的 `refetchDataSource`。
//
// 视频页在 `onInit` 把本页的 `_refetchDataSource` 装到进程单例
// `PlPlayerController` 上，以前 `onClose` 从不复原：关掉视频页后播放器
// 重取地址仍会调用已关闭的控制器（拿已失效的 cid / 页面状态去取 playurl）。
// 直播间有保存/按值复原逻辑，视频页必须同样只还原自己装的那个回调。

import 'dart:io';

import 'package:piliplusplus/models/common/video/source_type.dart';
import 'package:piliplusplus/models/common/video/video_type.dart';
import 'package:piliplusplus/pages/video/controller.dart';
import 'package:piliplusplus/plugin/pl_player/controller.dart';
import 'package:piliplusplus/plugin/pl_player/models/data_source.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

void main() {
  final source = File(
    'lib/pages/video/controller.dart',
  ).readAsStringSync();

  String slice(String from, {String? to}) {
    final start = source.indexOf(from);
    expect(start, isNonNegative, reason: 'video/controller.dart 里找不到 `$from`');
    if (to == null) return source.substring(start);
    final end = source.indexOf(to, start + from.length);
    expect(end, greaterThan(start), reason: '`$from` 之后找不到 `$to`');
    return source.substring(start, end);
  }

  late Directory tempDir;
  late PlPlayerController player;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-video-refetch-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    Get.testMode = true;
  });

  tearDownAll(() async {
    await Hive.close();
    await Directory(tempDir.path).delete(recursive: true);
  });

  setUp(() {
    Get.routing.update((routing) {
      routing.args = <String, dynamic>{
        'videoType': VideoType.ugc,
        'sourceType': SourceType.normal,
        'bvid': 'BV1test',
        'aid': 1001,
        'cid': 2001,
        'heroTag': 'refetch-close',
        'cover': '',
        'isVertical': false,
      };
    });
    player = PlPlayerController.getInstance()
      ..resetToVodSource()
      ..refetchDataSource = null;
  });

  test('接线：onInit 先存原回调再注入，onClose 按 == 只归还自己装的回调', () {
    final init = slice(
      '@override\n  void onInit()',
      to: '  Future<void> getMediaList(',
    );
    expect(
      init,
      contains(
        '_prevRefetchDataSource = plPlayerController.refetchDataSource;',
      ),
      reason: '注入前必须先记下原回调',
    );
    expect(
      init.indexOf(
        '_prevRefetchDataSource = plPlayerController.refetchDataSource;',
      ),
      lessThan(
        init.indexOf(
          'plPlayerController.refetchDataSource = _injectedRefetchDataSource;',
        ),
      ),
      reason: '先存后装',
    );

    final close = slice('@override\n  void onClose()', to: '  void onReset(');
    expect(
      close,
      contains(
        'if (plPlayerController.refetchDataSource == _injectedRefetchDataSource)',
      ),
      reason: '只清本页装的回调，不能剥掉后来者的注入',
    );
    expect(
      close,
      contains(
        'plPlayerController.refetchDataSource = _prevRefetchDataSource;',
      ),
    );
  });

  test('真实生命周期：视频页 onClose 复原注入前回调，共享播放器不再指向已关闭控制器', () async {
    Future<DataSource> Function() prev() =>
        () async => throw StateError('prev callback');

    final previous = prev();
    player.refetchDataSource = previous;

    final controller = VideoDetailController();
    Get.put<VideoDetailController>(controller, tag: 'refetch-close');
    await pumpEventQueue();

    final injected = player.refetchDataSource;
    expect(injected, isNotNull);
    expect(injected, isNot(previous), reason: '视频页应注入自己的重取回调');

    Get.delete<VideoDetailController>(tag: 'refetch-close');

    expect(
      player.refetchDataSource,
      previous,
      reason: '关闭视频页后共享播放器必须回到注入前的回调，不再调用已关闭控制器',
    );
    expect(player.refetchDataSource, isNot(injected));

    // 即便有叠层/旧闭包还拿着已关闭页的回调，也不能再拿旧页面状态取 playurl。
    await expectLater(injected!(), throwsStateError);
  });

  test('注入前没有回调时，关闭视频页清回 null', () async {
    final controller = VideoDetailController();
    Get.put<VideoDetailController>(controller, tag: 'refetch-close');
    await pumpEventQueue();
    expect(player.refetchDataSource, isNotNull);

    Get.delete<VideoDetailController>(tag: 'refetch-close');
    expect(player.refetchDataSource, isNull);
  });

  test('关闭视频页不剥掉后来者（直播页等）装的回调', () async {
    final controller = VideoDetailController();
    Get.put<VideoDetailController>(controller, tag: 'refetch-close');
    await pumpEventQueue();

    Future<DataSource> Function() later() =>
        () async => throw StateError('later callback');
    final other = later();
    player.refetchDataSource = other;

    Get.delete<VideoDetailController>(tag: 'refetch-close');
    expect(player.refetchDataSource, other);
  });
}
