// A4-F5：`_supplementVideoQualities` 的旧响应不得把过期 cid/URL 合入当前列表。
//
// 合并前必须同时校验：playurl 请求代际、页面关闭状态、cid 未切换；且只合并进
// 本次请求捕获的 response 对象（不是可变的 `data` 字段）。

import 'package:piliplusplus/models/common/video/base_quality.dart';
import 'package:piliplusplus/models/video/play/url.dart';
import 'package:piliplusplus/pages/video/controller.dart';
import 'package:flutter_test/flutter_test.dart';

PlayUrlModel _playUrl(List<int> qualities, {List<int>? formats}) {
  final supportFormats = [
    for (final q in formats ?? qualities)
      FormatItem(quality: q, codecs: ['avc1.640028']),
  ];
  final videos = [
    for (final q in qualities)
      VideoItem(
        id: q,
        baseUrl: 'https://example.invalid/$q.m4s',
        codecs: 'avc1.640028',
        quality: VideoQuality.fromCode(q),
      ),
  ];
  return PlayUrlModel(
    supportFormats: supportFormats,
    dash: Dash(video: videos),
  );
}

void main() {
  group('mergeSupplementQualities', () {
    test('代际/cid 一致且未关页 ⇒ 合并进本次捕获的 response', () {
      final target = _playUrl([80], formats: [80, 64]);
      final supplement = _playUrl([64], formats: [80, 64]);
      // 80 是最高画质，supportFormats 里有 64 但未提供 ⇒ 触发补画质。
      expect(target.missingVideoQualityBelowHighest, 64);

      final merged = VideoDetailController.mergeSupplementQualities(
        target: target,
        supplement: supplement,
        gen: 3,
        currentGen: 3,
        isClosed: false,
        capturedCid: 1001,
        currentCid: 1001,
      );

      expect(merged, isTrue);
      expect(target.dash!.video!.map((e) => e.id), [80, 64]);
    });

    test('await 期间又发起新请求（gen 变化）⇒ 丢弃，不合并', () {
      final target = _playUrl([80], formats: [80, 64]);
      final supplement = _playUrl([64], formats: [80, 64]);

      final merged = VideoDetailController.mergeSupplementQualities(
        target: target,
        supplement: supplement,
        gen: 3,
        currentGen: 4,
        isClosed: false,
        capturedCid: 1001,
        currentCid: 1001,
      );

      expect(merged, isFalse);
      expect(target.dash!.video!.map((e) => e.id), [80]);
    });

    test('cid 已切（切 P / 换源）⇒ 旧 cid 的 URL 不混入', () {
      final target = _playUrl([80], formats: [80, 64]);
      final supplement = _playUrl([64], formats: [80, 64]);

      final merged = VideoDetailController.mergeSupplementQualities(
        target: target,
        supplement: supplement,
        gen: 3,
        currentGen: 3,
        isClosed: false,
        capturedCid: 1001,
        currentCid: 1002,
      );

      expect(merged, isFalse);
      expect(target.dash!.video!.map((e) => e.id), [80]);
    });

    test('页面已关闭 ⇒ 丢弃，不合并', () {
      final target = _playUrl([80], formats: [80, 64]);
      final supplement = _playUrl([64], formats: [80, 64]);

      final merged = VideoDetailController.mergeSupplementQualities(
        target: target,
        supplement: supplement,
        gen: 3,
        currentGen: 3,
        isClosed: true,
        capturedCid: 1001,
        currentCid: 1001,
      );

      expect(merged, isFalse);
      expect(target.dash!.video!.map((e) => e.id), [80]);
    });

    test('补充响应无 dash/video ⇒ 返回 false 且不抛错', () {
      final target = _playUrl([80], formats: [80, 64]);

      for (final supplement in [null, PlayUrlModel(dash: Dash())]) {
        expect(
          VideoDetailController.mergeSupplementQualities(
            target: target,
            supplement: supplement,
            gen: 3,
            currentGen: 3,
            isClosed: false,
            capturedCid: 1001,
            currentCid: 1001,
          ),
          isFalse,
        );
      }
      expect(target.dash!.video!.map((e) => e.id), [80]);
    });
  });
}
