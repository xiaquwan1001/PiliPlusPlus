// A3-05：`WatchProgressStore` 每账号容量上限 + recency 淘汰。
//
// 仿 `ReplyCache`：淘汰顺序记在 `localCache`（`watchProgressRecency`），上限
// 默认 500（可被 `watchProgressCapacity` 覆盖）；只淘汰本账号自己的最旧条目，
// 不连带别的账号；旧裸键（匿名）保留且迁移语义不变。

import 'dart:io';

import 'package:piliplusplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory tempDir;
  late Box<int> box;
  late Box<dynamic> meta;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('watch_progress_eviction_');
    Hive.init(tempDir.path);
    box = await Hive.openBox<int>('watchProgress');
    // 生产里元数据落在 `GStorage.localCache`（箱名 localCache），不传 meta 时
    // WatchProgressStore 会自动使用已打开的该箱。
    meta = await Hive.openBox<dynamic>('localCache');
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await box.clear();
    await meta.clear();
  });

  Future<void> setCapacity(int capacity) =>
      meta.put(LocalCacheKey.watchProgressCapacity, capacity);

  test('超过每账号上限：淘汰最旧写入，重写过的条目不算最旧', () async {
    await setCapacity(3);
    await WatchProgressStore.save(box, mid: 111, cid: 1, progress: 10);
    await WatchProgressStore.save(box, mid: 111, cid: 2, progress: 20);
    await WatchProgressStore.save(box, mid: 111, cid: 3, progress: 30);
    // 刷新 cid=1 的最近写入时间（值也更新）。
    await WatchProgressStore.save(box, mid: 111, cid: 1, progress: 11);
    await WatchProgressStore.save(box, mid: 111, cid: 4, progress: 40);

    expect(WatchProgressStore.read(box, mid: 111, cid: 1), 11);
    expect(WatchProgressStore.read(box, mid: 111, cid: 2), isNull, reason: '最旧的 cid=2 应被淘汰');
    expect(WatchProgressStore.read(box, mid: 111, cid: 3), 30);
    expect(WatchProgressStore.read(box, mid: 111, cid: 4), 40);
    expect(box.length, 3);
    expect(
      meta.get(LocalCacheKey.watchProgressRecency),
      isNot(contains('111_2')),
    );
  });

  test('每账号独立：一个账号写超限不淘汰别的账号条目', () async {
    await setCapacity(2);
    for (final cid in [1, 2, 3]) {
      await WatchProgressStore.save(box, mid: 111, cid: cid, progress: cid);
    }
    for (final cid in [1, 2, 3]) {
      await WatchProgressStore.save(box, mid: 333, cid: cid, progress: cid * 10);
    }

    expect(box.get('111_1'), isNull);
    expect(box.get('111_2'), 2);
    expect(box.get('111_3'), 3);
    expect(box.get('333_1'), isNull);
    expect(box.get('333_2'), 20);
    expect(box.get('333_3'), 30);
    expect(box.length, 4);
  });

  test('旧裸键在容量淘汰下仍可读，迁移后照旧保留旧键', () async {
    await setCapacity(2);
    await box.put('222', 5000); // 升级前的匿名旧键
    await WatchProgressStore.save(box, mid: 111, cid: 1, progress: 10);
    await WatchProgressStore.save(box, mid: 111, cid: 2, progress: 20);

    // 登录态读旧键 → 搬到 111_222，并触发该账号的容量淘汰（只动 111 名下）。
    expect(WatchProgressStore.read(box, mid: 111, cid: 222), 5000);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(box.get('111_222'), 5000);
    expect(box.get('222'), 5000, reason: '不删旧键：匿名态仍读得到');
    expect(WatchProgressStore.read(box, mid: 0, cid: 222), 5000);
    // 111 名下 3 条超上限 2：最旧的 111_1 被淘汰，迁移来的新条目保留。
    expect(box.get('111_1'), isNull);
    expect(box.get('111_2'), 20);
    expect(box.get('111_222'), 5000);
  });

  test('匿名（mid=0）写入同样按上限淘汰旧键，但不碰登录态数据', () async {
    await setCapacity(2);
    await WatchProgressStore.save(box, mid: 111, cid: 1, progress: 111);
    for (final cid in [1, 2, 3]) {
      await WatchProgressStore.save(box, mid: 0, cid: cid, progress: cid);
    }

    expect(box.get('1'), isNull);
    expect(box.get('2'), 2);
    expect(box.get('3'), 3);
    expect(box.get('111_1'), 111, reason: '匿名淘汰不得动登录态条目');
  });

  test('升级存量键不在顺序表：本次写入不能被当成最旧删掉', () async {
    await setCapacity(2);
    // 升级前写入的 3 条同账号键，顺序表为空（unseen）。
    await box.put('111_1', 1);
    await box.put('111_2', 2);
    await box.put('111_3', 3);

    await WatchProgressStore.save(box, mid: 111, cid: 4, progress: 4);

    expect(box.get('111_4'), 4, reason: '本次刚写的进度不能被当成最旧删掉');
    expect(box.get('111_1'), isNull, reason: '存量旧键里最早/首个被淘汰');
    expect(
      box.length,
      2,
      reason: '总条目回到容量 2',
    );
    final recency = meta.get(LocalCacheKey.watchProgressRecency) as List?;
    expect(recency, isNotNull);
    expect(recency!.last, '111_4', reason: '本次写入应排在顺序表最末（最新）');
  });

  test('delete 同步清理淘汰顺序表，不留幽灵条目挤掉新数据', () async {
    await setCapacity(2);
    await WatchProgressStore.save(box, mid: 111, cid: 1, progress: 1);
    await WatchProgressStore.save(box, mid: 111, cid: 2, progress: 2);

    await WatchProgressStore.delete(box, mid: 111, cids: [1]);
    expect(
      meta.get(LocalCacheKey.watchProgressRecency),
      isNot(contains('111_1')),
      reason: 'delete 后顺序表里不得残留已删键',
    );
    await WatchProgressStore.save(box, mid: 111, cid: 3, progress: 3);
    await WatchProgressStore.save(box, mid: 111, cid: 4, progress: 4);

    expect(box.get('111_2'), isNull, reason: '超上限淘汰 2，不能留下幽灵 1');
    expect(box.get('111_3'), 3);
    expect(box.get('111_4'), 4);
  });
}
