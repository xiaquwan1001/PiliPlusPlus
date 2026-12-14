import 'dart:io';

import 'package:piliplusplus/plugin/pl_player/utils/pop_return_policy.dart';
import 'package:flutter_test/flutter_test.dart';

/// 视频页「返回」动作判定（2026-12-14 真机缺陷回归）。
///
/// 缺陷：视频页 push 打开另一条视频 → 返回，旧页整屏全黑（连进度条/返回键都
/// 没了）且声音是刚打开那条视频的；只能退出重进。根因是播放器进程单例被第二个
/// 视频页改写了媒体源，而旧页 `didPopNext` 只看「控制器在 + 地址不过期 + 刚才
/// 在播」就 `play()`，既没重开本页媒体，也没把 `videoState` 挂回去。
///
/// 阴性对照：把 [decidePopReturn] 里 `if (!sameMedia) return reopen;` 删掉
/// （= 修复前的行为），第 1、2 组用例立刻变红。
void main() {
  group('① 共享播放器被别的视频页改写 ⇒ 必须重开本页媒体', () {
    test('同页面内(同媒体)：只恢复挂载，不重开流', () {
      expect(
        decidePopReturn(
          autoPlay: true,
          sameMedia: true,
          hasVideoController: true,
          playUrlStale: false,
          preInitPlayer: false,
        ),
        PopReturnAction.reattach,
        reason: '同媒体走 play()/pause() 才是原意（避免每次返回都重开流）',
      );
    });

    test('push 过另一条视频（媒体已被改写）：必须 reopen，不许 play', () {
      expect(
        decidePopReturn(
          autoPlay: true,
          sameMedia: false,
          hasVideoController: true,
          playUrlStale: false,
          preInitPlayer: false,
        ),
        PopReturnAction.reopen,
        reason: '这是黑屏+放别人音频的现场：控制器在、地址也新，但媒体不是本页的',
      );
    });

    test('控制器已不在（被释放）：reopen', () {
      expect(
        decidePopReturn(
          autoPlay: true,
          sameMedia: true,
          hasVideoController: false,
          playUrlStale: false,
          preInitPlayer: false,
        ),
        PopReturnAction.reopen,
      );
    });

    test('播放地址超龄：reopen（调用方走 updatePlayer 重取）', () {
      expect(
        decidePopReturn(
          autoPlay: true,
          sameMedia: true,
          hasVideoController: true,
          playUrlStale: true,
          preInitPlayer: false,
        ),
        PopReturnAction.reopen,
      );
    });
  });

  group('② 用户关了自动播放', () {
    test('没开预建播放器 ⇒ 什么都不做（封面页不许偷偷起播器）', () {
      expect(
        decidePopReturn(
          autoPlay: false,
          sameMedia: false,
          hasVideoController: false,
          playUrlStale: false,
          preInitPlayer: false,
        ),
        PopReturnAction.idle,
      );
    });

    test('开了预建播放器且媒体被改写 ⇒ 把本页播放器准备好（但不自动起播）', () {
      expect(
        decidePopReturn(
          autoPlay: false,
          sameMedia: false,
          hasVideoController: true,
          playUrlStale: false,
          preInitPlayer: true,
        ),
        PopReturnAction.reopen,
      );
    });

    test('预建播放器 + 同媒体 ⇒ idle（已经就绪，不用动）', () {
      expect(
        decidePopReturn(
          autoPlay: false,
          sameMedia: true,
          hasVideoController: true,
          playUrlStale: false,
          preInitPlayer: true,
        ),
        PopReturnAction.idle,
      );
    });
  });

  group('③ 接线（源码层）：didPopNext 必须走这套判定', () {
    final view = File('lib/pages/video/view.dart').readAsStringSync();

    test('didPopNext 调用 decidePopReturn 并喂 sameMedia', () {
      expect(view.contains('decidePopReturn('), isTrue);
      expect(
        view.contains('isSameMedia('),
        isTrue,
        reason: '必须向共享播放器问「还是本页的媒体吗」',
      );
    });

    test('不许再出现「控制器在就直接 play()」的老捷径', () {
      expect(
        RegExp(
          r'if \(plPlayerController\?\.videoController == null\) \{\s*'
          r'videoDetailController\.playerInit\(autoplay: wasPlaying\);',
        ).hasMatch(view),
        isFalse,
        reason: '这条分支正是「媒体被改写却直接 play()」的来源',
      );
      expect(
        view.contains('videoState.value = true'),
        isTrue,
        reason: '返回时必须把播放器 UI 挂回来（didPushNext 置了 false）',
      );
    });
  });

  group('④ 共享播放器的媒体比对（源码层）', () {
    final controller =
        File('lib/plugin/pl_player/controller.dart').readAsStringSync();
    final view = File('lib/pages/video/view.dart').readAsStringSync();

    test('PlPlayerController 提供 isSameMedia 且按 cid→bvid→aid 降级', () {
      expect(controller.contains('bool isSameMedia({int? aid, String? bvid, int? cid})'), isTrue);
      final body = controller.substring(
        controller.indexOf('bool isSameMedia('),
      );
      final cidAt = body.indexOf('this.cid == cid');
      final bvidAt = body.indexOf('_bvid == bvid');
      final aidAt = body.indexOf('_aid == aid');
      expect(cidAt, greaterThan(-1));
      expect(bvidAt, greaterThan(cidAt), reason: 'cid 优先于 bvid');
      expect(aidAt, greaterThan(bvidAt), reason: 'bvid 优先于 aid');
      // 三样都比不了时必须判「不是同一媒体」（安全方向：宁可重开）。
      expect(
        body.substring(aidAt).contains('return false;'),
        isTrue,
        reason: '取不到任何标识时不能默认「是同一媒体」',
      );
    });

    test('didPopNext 带上 aid/bvid/cid 三个标识去问', () {
      expect(view.contains('aid: videoDetailController.aid'), isTrue);
      expect(view.contains('bvid: videoDetailController.bvid'), isTrue);
      expect(view.contains('cid: videoDetailController.cid.value'), isTrue);
    });
  });
}
