import 'dart:io';

import 'package:piliplusplus/models/user/danmaku_rule.dart';
import 'package:piliplusplus/utils/cache_keys.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_box.dart';

/// A3-04 弹幕屏蔽规则单一写出口（`DanmakuRuleStore` 合并写）。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - `mergeSynced` 直接返回 `incoming`（旧的两处整对象覆盖写）：第一组
///   「UID 并集」红，第三组「页内删除 UID 不复活」也失去意义；
/// - `mergeSynced` 对关键词/正则取并集（不是以屏蔽页为准）：第二组删除红；
/// - `mergeSynced` 不应用 `removedUids`：第三组「删除后不复活」红；
/// - `addUid` 用 `RuleFilter.empty()` 重建而不是读箱：第四组「保留箱内其它
///   规则」红；
/// - 非 `cache_keys.dart` 再直接 `GStorage.localCache.put(danmakuFilterRules, …)`：
///   最后一组源码门禁红。
void main() {
  RuleFilter rules({
    List<String> keywords = const [],
    List<String> patterns = const [],
    Set<String> uids = const {},
  }) => RuleFilter(
    [...keywords],
    [for (final p in patterns) RegExp(p, caseSensitive: false)],
    {...uids},
  );

  group('mergeSynced 纯函数', () {
    test('关键词 / 正则以屏蔽页为准，UID 取并集，count 重算', () {
      final stored = rules(
        keywords: ['old', 'kept'],
        patterns: ['old.*'],
        uids: {'h1'},
      );
      final incoming = rules(
        keywords: ['new'],
        patterns: ['new.*'],
        uids: {'h2'},
      );

      final merged = DanmakuRuleStore.mergeSynced(
        stored: stored,
        incoming: incoming,
      );

      expect(merged.dmFilterString, ['new'], reason: '屏蔽页关键词/正则增删以 incoming 为准');
      expect(merged.dmRegExp.map((e) => e.pattern), ['new.*']);
      expect(merged.dmUid, {'h1', 'h2'}, reason: '播放页拉黑的 UID 不能被屏蔽页旧快照覆盖');
      expect(merged.count, 1 + 1 + 2);
    });

    test('页内删除的关键词/正则不会从箱内复活', () {
      final stored = rules(keywords: ['deleted'], patterns: ['gone']);
      final incoming = rules(keywords: ['remaining'], patterns: ['kept']);

      final merged = DanmakuRuleStore.mergeSynced(
        stored: stored,
        incoming: incoming,
      );

      expect(merged.dmFilterString, ['remaining']);
      expect(merged.dmRegExp.map((e) => e.pattern), ['kept']);
    });

    test('页内删除的 UID 不复活；incoming 显式带回来的仍生效', () {
      final stored = rules(uids: {'h1', 'h2'});
      final incoming = rules(uids: {'h2'});

      final deleted = DanmakuRuleStore.mergeSynced(
        stored: stored,
        incoming: incoming,
        removedUids: {'h1'},
      );
      expect(
        deleted.dmUid,
        {'h2'},
        reason: '显式删除的 UID 规则不能因为并集被复活',
      );

      final reAdded = DanmakuRuleStore.mergeSynced(
        stored: stored,
        incoming: rules(uids: {'h1'}),
        removedUids: {'h1'},
      );
      expect(reAdded.dmUid, {'h1', 'h2'}, reason: 'incoming 明确带回的规则仍应生效');
    });
  });

  group('DanmakuRuleStore 读写出口', () {
    late FakeBox<dynamic> box;

    setUp(() => box = FakeBox<dynamic>('localCache'));

    test('addUid 读箱合并：新增 UID 并保留箱内其它规则，重复添加幂等', () {
      box.data[LocalCacheKey.danmakuFilterRules] = rules(
        keywords: ['kw'],
        patterns: ['re'],
        uids: {'h1'},
      );

      final merged = DanmakuRuleStore.addUid(box, 'h2');
      expect(merged.dmUid, {'h1', 'h2'});
      expect(merged.dmFilterString, ['kw'], reason: '不能拿播放器旧快照覆盖箱内规则');
      expect(merged.dmRegExp.map((e) => e.pattern), ['re']);
      expect(merged.count, 4);

      final again = DanmakuRuleStore.addUid(box, 'h2');
      expect(again.dmUid, {'h1', 'h2'});
      expect(again.count, 4, reason: '重复添加不能虚增 count');
      final stored = box.get(LocalCacheKey.danmakuFilterRules) as RuleFilter;
      expect(stored.dmUid, {'h1', 'h2'});
    });

    test('saveSynced 合并后写回箱并返回合并结果', () {
      box.data[LocalCacheKey.danmakuFilterRules] = rules(
        keywords: ['stale'],
        uids: {'player-added'},
      );

      final merged = DanmakuRuleStore.saveSynced(
        box,
        incoming: rules(keywords: ['page'], uids: {'page-added'}),
        removedUids: {'player-added'},
      );

      expect(merged.dmFilterString, ['page']);
      expect(merged.dmUid, {'page-added'});
      final stored = box.get(LocalCacheKey.danmakuFilterRules) as RuleFilter;
      expect(stored.dmFilterString, ['page']);
      expect(stored.dmUid, {'page-added'});
    });

    test('空箱读出空规则，不抛', () {
      final empty = DanmakuRuleStore.read(box);
      expect(empty.dmFilterString, isEmpty);
      expect(empty.dmUid, isEmpty);
      expect(empty.count, 0);
    });
  });

  group('单一写出口门禁', () {
    test('lib 下写 danmakuFilterRules 只出现在 cache_keys.dart', () {
      final hits = <String>[];
      for (final file in Directory('lib').listSync(recursive: true)) {
        if (file is! File || !file.path.endsWith('.dart')) continue;
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (line.trimLeft().startsWith('//')) continue;
          if (line.contains('put(') &&
              line.contains('LocalCacheKey.danmakuFilterRules')) {
            hits.add('${file.path}:${i + 1}');
          }
        }
      }
      expect(
        hits,
        isNotEmpty,
        reason: '夹具自检：必须扫到 DanmakuRuleStore._write 的写点',
      );
      expect(
        hits.where((h) => !h.startsWith('lib/utils/cache_keys.dart:')),
        isEmpty,
        reason: '屏蔽规则写点必须收敛到 DanmakuRuleStore：$hits',
      );
    });
  });
}
