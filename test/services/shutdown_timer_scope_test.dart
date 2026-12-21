// 定时关闭的作用域（B2-03 / B2-04）：
// - 「等当前视频播完」的等待态绑定具体视频：换视频后不再消费、.exit 不触发；
// - 音频页 onClose 只清本页的等待态，不清全局 deadline。

import 'dart:io';

import 'package:piliplusplus/services/shutdown_timer_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int exitCalls;
  late Object media;

  /// 模拟「到点 + 额外等待视频播放完毕」且当前正在播放。
  void fireDeadlineWaiting() {
    shutdownTimerService.debugSchedule(
      durationInMinutes: 30,
      exit: true,
      waitUntilCompleted: true,
      isPlaying: true,
      fireImmediately: true,
    );
  }

  setUp(() {
    exitCalls = 0;
    media = 'aid1-cid1';
    shutdownTimerService
      ..reset()
      ..onExit = (() => exitCalls++)
      ..mediaKey = (() => media);
  });

  tearDown(() {
    shutdownTimerService
      ..reset()
      ..onExit = null
      ..mediaKey = null
      ..onPause = null
      ..isPlaying = null;
  });

  group('等待态绑定具体视频（B2-03）', () {
    test('到点后进入等待态，deadline 一并清掉', () {
      fireDeadlineWaiting();
      expect(shutdownTimerService.isWaiting, isTrue);
      expect(shutdownTimerService.deadline, isNull);
    });

    test('同一视频播完：消费等待态并退出一次', () {
      fireDeadlineWaiting();
      expect(shutdownTimerService.handleWaiting(), isTrue);
      expect(exitCalls, 1);
      expect(shutdownTimerService.isWaiting, isFalse);
    });

    test('换到另一个视频后播完：不退出、不吃掉播放完成回调', () {
      fireDeadlineWaiting();
      media = 'aid2-cid2';
      expect(shutdownTimerService.isWaiting, isFalse);
      expect(shutdownTimerService.handleWaiting(), isFalse);
      expect(exitCalls, 0);
    });

    test('页面离开即清：回到同一个视频也不会复活等待态', () {
      fireDeadlineWaiting();
      shutdownTimerService.onMediaDetached();
      expect(shutdownTimerService.isWaiting, isFalse);
      expect(shutdownTimerService.handleWaiting(), isFalse);
      expect(exitCalls, 0);
    });

    test('A 到点等待→切 B→切回 A：等待态已清理，不误退出', () {
      fireDeadlineWaiting();
      expect(shutdownTimerService.isWaiting, isTrue);

      media = 'aid2-cid2';
      // 切到 B 后一读 `isWaiting` 就把不匹配的旧等待态清掉。
      expect(shutdownTimerService.isWaiting, isFalse);

      media = 'aid1-cid1';
      expect(
        shutdownTimerService.isWaiting,
        isFalse,
        reason: '切回旧 cid 不能让已失效的等待态复活',
      );
      expect(shutdownTimerService.handleWaiting(), isFalse);
      expect(exitCalls, 0);
    });

    test('A 到点等待→切 B（onMediaDetached 通知）→切回 A：不误退出', () {
      fireDeadlineWaiting();

      media = 'aid2-cid2';
      // 媒体切换点（换 P / 换集 / 切歌）通知服务离开旧媒体。
      shutdownTimerService.onMediaDetached();

      media = 'aid1-cid1';
      expect(shutdownTimerService.isWaiting, isFalse);
      expect(shutdownTimerService.handleWaiting(), isFalse);
      expect(exitCalls, 0);
    });

    test('A 到点等待→切 B→B 播完不退出也不吃完成事件，切回 A 仍不退出', () {
      fireDeadlineWaiting();

      media = 'aid2-cid2';
      expect(shutdownTimerService.handleWaiting(), isFalse);
      expect(exitCalls, 0, reason: 'B 播完不能替 A 退出');

      media = 'aid1-cid1';
      expect(shutdownTimerService.isWaiting, isFalse);
      expect(shutdownTimerService.handleWaiting(), isFalse);
      expect(exitCalls, 0);
    });

    test('同媒体等待语义不受影响（正对照）', () {
      fireDeadlineWaiting();
      expect(shutdownTimerService.isWaiting, isTrue);
      expect(shutdownTimerService.handleWaiting(), isTrue);
      expect(exitCalls, 1);
      expect(shutdownTimerService.isWaiting, isFalse);
    });
  });

  group('音频页 onClose 不清全局 deadline（B2-04）', () {
    test('清回调 + onMediaDetached 后定时器仍然有效', () {
      shutdownTimerService.debugSchedule(
        durationInMinutes: 30,
        exit: false,
      );
      expect(shutdownTimerService.isActive, isTrue);
      expect(shutdownTimerService.deadline, isNotNull);

      // 音频页 onClose：清回调与自己的等待态。
      shutdownTimerService
        ..onPause = null
        ..isPlaying = null
        ..onMediaDetached();

      expect(shutdownTimerService.isActive, isTrue);
      expect(shutdownTimerService.deadline, isNotNull);
    });

    test('等待态属于本页时被清掉，但 deadline 仍不受影响', () {
      shutdownTimerService.debugSchedule(
        durationInMinutes: 30,
        exit: true,
        waitUntilCompleted: true,
        isPlaying: true,
        fireImmediately: true,
      );
      expect(shutdownTimerService.isWaiting, isTrue);

      shutdownTimerService.onMediaDetached();
      expect(shutdownTimerService.isWaiting, isFalse);
      expect(shutdownTimerService.handleWaiting(), isFalse);
      expect(exitCalls, 0);
    });
  });

  group('媒体切换点接线：换媒体时通知服务清理旧等待态', () {
    test('视频页 onInit/onReset 与音频页 playIndex 都调 onMediaDetached', () {
      final video = File(
        'lib/pages/video/controller.dart',
      ).readAsStringSync();
      expect(
        RegExp(
          r'shutdownTimerService\.onMediaDetached\(\);',
        ).allMatches(video).length,
        greaterThanOrEqualTo(2),
        reason: '视频页 onInit（新页面接管）与 onReset（切 P/换集）都要作废旧媒体等待态',
      );

      final audio = File(
        'lib/pages/audio/controller.dart',
      ).readAsStringSync();
      final start = audio.indexOf('void playIndex(int index');
      expect(start, isNonNegative);
      final end = audio.indexOf('_reloadPlayUrl(', start);
      expect(end, greaterThan(start));
      expect(
        audio.substring(start, end),
        contains('shutdownTimerService.onMediaDetached();'),
        reason: '音频切歌也是换媒体',
      );
    });
  });
}
