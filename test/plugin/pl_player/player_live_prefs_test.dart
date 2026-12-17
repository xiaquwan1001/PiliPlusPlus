import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:piliplusplus/plugin/pl_player/controller.dart';
import 'package:piliplusplus/plugin/pl_player/models/play_repeat.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';

/// `2026-12-17-play-quick-settings` Lane B —— 播放器快捷设置现改现测。
///
/// 旧实现把 `showFsLockBtn` / `showDmChart` / `tempPlayerConf` 等写成
/// `late final X = Pref.X`，构造时缓存；播放中改设置要重进视频才生效。
/// 现在 controller 用 getter 现读 Pref + `livePrefsRevision` 版本号，读侧
/// （`view.dart` / `header_time_battery_mixin.dart`）订阅后重建。
///
/// 阴性对照（把实现改回启动缓存 → 本文件变红）：
/// - 任一批内键恢复 `late final ... = Pref.xxx`：源码断言失败；
/// - `setPlayRepeat` 改回写实例字段：`tempPlayerConf` 用例里实例不跟随箱子；
/// - 去掉箱监听：`livePrefsRevision` 不再自增。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('源码级：无启动期缓存，字段仍在', () {
    final controllerSource = File(
      'lib/plugin/pl_player/controller.dart',
    ).readAsStringSync();
    final mixinSource = File(
      'lib/pages/video/widgets/header_time_battery_mixin.dart',
    ).readAsStringSync();
    final viewSource = File(
      'lib/plugin/pl_player/view/view.dart',
    ).readAsStringSync();

    const keys = [
      'showFsLockBtn',
      'showFsScreenshotBtn',
      'showFSActionItem',
      'showDmChart',
      'enableVerticalExpand',
      'tempPlayerConf',
      'fullScreenGestureReverse',
      'enableQuickDouble',
      'progressType',
      'playRepeat',
      'showBatteryLevel',
    ];

    test('controller 不再有这些键的 late final/late 启动缓存', () {
      for (final key in keys) {
        final cached = RegExp(
          '(late final|late)\\s+(bool\\s+)?$key\\s*=\\s*Pref\\.',
        );
        expect(
          cached.hasMatch(controllerSource),
          isFalse,
          reason: 'controller 仍在构造时缓存 $key',
        );
      }
    });

    test('controller 字段名与语义仍在（getter 现读 Pref）', () {
      for (final key in const [
        'showFsLockBtn',
        'showFsScreenshotBtn',
        'showFSActionItem',
        'showDmChart',
        'enableVerticalExpand',
        'tempPlayerConf',
        'fullScreenGestureReverse',
        'enableQuickDouble',
      ]) {
        expect(
          controllerSource,
          contains('bool get $key => Pref.$key;'),
          reason: '$key 的 getter 不见了',
        );
      }
      expect(
        controllerSource,
        contains(
          'BtmProgressBehavior get progressType => Pref.btmProgressBehavior;',
        ),
      );
      expect(
        controllerSource,
        contains('PlayRepeat get playRepeat =>'),
        reason: 'playRepeat 应现读 Pref（tempPlayerConf 走本实例覆盖）',
      );
    });

    test('箱监听在 dispose 释放', () {
      expect(controllerSource, contains('_livePrefsSettingSub?.cancel()'));
      expect(controllerSource, contains('_livePrefsVideoSub?.cancel()'));
      expect(controllerSource, contains('void _watchLivePrefs()'));
    });

    test('电池开关不再缓存，头部控制条与播放视图会重建', () {
      expect(
        RegExp(r'late final .*_showBatteryLevel\s*=\s*Pref\.')
            .hasMatch(mixinSource),
        isFalse,
        reason: 'mixin 仍缓存 _showBatteryLevel',
      );
      expect(
        mixinSource,
        contains('bool get _showBatteryLevel => Pref.showBatteryLevel;'),
      );
      expect(mixinSource, contains('livePrefsRevision.listen'));
      expect(mixinSource, contains('_livePrefsSub?.cancel()'));
      expect(viewSource, contains('livePrefsRevision.listen'));
      expect(viewSource, contains('_livePrefsListener?.cancel()'));
    });

    test('pages/video/view.dart：initState 订阅 livePrefsRevision，dispose 取消', () {
      final liveViewSource = File(
        'lib/pages/video/view.dart',
      ).readAsStringSync();
      final initState = RegExp(
        r'void initState\(\)\s*\{(.*?)\n  \}',
        dotAll: true,
      ).firstMatch(liveViewSource)?.group(1);
      final dispose = RegExp(
        r'void dispose\(\)\s*\{(.*?)\n  \}',
        dotAll: true,
      ).firstMatch(liveViewSource)?.group(1);
      expect(initState, isNotNull, reason: '未找到 initState');
      expect(dispose, isNotNull, reason: '未找到 dispose');
      expect(initState, contains('livePrefsRevision'));
      expect(initState, contains('.listen('));
      expect(dispose, contains('_livePrefsSub?.cancel()'));
    });
  });

  group('行为：改箱即生效', () {
    late Directory tempDir;
    late PlPlayerController player;

    setUpAll(() async {
      // 真实 Hive 箱（临时目录）：controller 构造与 watch 都走生产实现。
      tempDir = await Directory.systemTemp.createTemp('piliplus-live-prefs-');
      Hive.init(tempDir.path);
      GStorage.setting = await Hive.openBox('setting');
      GStorage.video = await Hive.openBox('video');
      GStorage.localCache = await Hive.openBox('localCache');
      player = PlPlayerController.getInstance();
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    test('设置页/面板写箱后 controller 字段立即读到新值', () async {
      await GStorage.setting.put(SettingBoxKey.showFsLockBtn, false);
      expect(player.showFsLockBtn, isFalse);
      await GStorage.setting.put(SettingBoxKey.showFsLockBtn, true);
      expect(player.showFsLockBtn, isTrue);

      await GStorage.setting.put(SettingBoxKey.tempPlayerConf, true);
      expect(player.tempPlayerConf, isTrue);
      await GStorage.setting.put(SettingBoxKey.tempPlayerConf, false);
      expect(player.tempPlayerConf, isFalse);
    });

    test('本批键写入后 livePrefsRevision 自增；无关键不动', () async {
      final before = player.livePrefsRevision.value;

      await GStorage.setting.put(SettingBoxKey.showDmChart, true);
      await pumpEventQueue();
      expect(
        player.livePrefsRevision.value,
        greaterThan(before),
        reason: 'showDmChart 改了应触发读侧重建',
      );

      final afterDmChart = player.livePrefsRevision.value;
      await GStorage.setting.put(SettingBoxKey.displayMode, 'DisplayMode.dark');
      await pumpEventQueue();
      expect(
        player.livePrefsRevision.value,
        afterDmChart,
        reason: '无关键不该引起播放器重建',
      );
    });

    test('playRepeat：tempPlayerConf 关时跟 video 箱，开时只在本实例生效', () async {
      await GStorage.setting.put(SettingBoxKey.tempPlayerConf, false);
      player.setPlayRepeat(PlayRepeat.listCycle);
      await pumpEventQueue();
      expect(
        GStorage.video.get(VideoBoxKey.playRepeat),
        PlayRepeat.listCycle.index,
      );
      expect(player.playRepeat, PlayRepeat.listCycle);

      // 设置页改播放顺序（直接写箱）对当前实例立即生效
      await GStorage.video.put(
        VideoBoxKey.playRepeat,
        PlayRepeat.singleCycle.index,
      );
      await pumpEventQueue();
      expect(player.playRepeat, PlayRepeat.singleCycle);

      // 仅对当前生效：不落盘，但本实例立刻变
      await GStorage.setting.put(SettingBoxKey.tempPlayerConf, true);
      player.setPlayRepeat(PlayRepeat.autoPlayRelated);
      await pumpEventQueue();
      expect(player.playRepeat, PlayRepeat.autoPlayRelated);
      expect(
        GStorage.video.get(VideoBoxKey.playRepeat),
        PlayRepeat.singleCycle.index,
        reason: 'tempPlayerConf 为真时不得写 video 箱',
      );
    });
  });
}
