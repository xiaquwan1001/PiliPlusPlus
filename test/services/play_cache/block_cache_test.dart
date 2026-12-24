import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/services/play_cache/block_cache.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late String filePath;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('pili_block_cache_test');
    filePath = p.join(root.path, 'stream.cache');
  });

  tearDown(() async {
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  test('默认块大小为 1 MiB', () {
    expect(BlockCache.defaultBlockSize, 1024 * 1024);
    expect(BlockCache(filePath: filePath).blockSize, 1024 * 1024);
  });

  test('完整块写入后命中并可读回，重复写幂等', () async {
    final cache = BlockCache(filePath: filePath, blockSize: 4)
      ..setTotalLength(6);

    await cache.writeChunk(0, [1, 2, 3, 4]);
    expect(cache.isBlockCached(0), isTrue);
    expect(cache.isBlockCached(1), isFalse);
    expect(await cache.readRange(0, 4), [1, 2, 3, 4]);
    expect(await cache.readRange(0, 6), isNull);

    // 重复写同一块：覆盖同样字节，不重复计块。
    await cache.writeChunk(0, [1, 2, 3, 4]);
    expect(cache.cachedBlocks, {0});
    expect(await cache.readRange(0, 4), [1, 2, 3, 4]);

    // 尾块只有 2 字节，完整覆盖后也标记。
    await cache.writeChunk(4, [5, 6]);
    expect(cache.isBlockCached(1), isTrue);
    expect(await cache.readRange(0, 6), [1, 2, 3, 4, 5, 6]);
    await cache.dispose();
  });

  test('半块/断流不标记，补齐全块后才命中', () async {
    final cache = BlockCache(filePath: filePath, blockSize: 4)
      ..setTotalLength(8);

    await cache.writeChunk(0, [1, 2]);
    expect(cache.isBlockCached(0), isFalse);
    expect(cache.isRangeCached(0, 2), isFalse);
    expect(await cache.readRange(0, 2), isNull);

    await cache.writeChunk(2, [3, 4]);
    expect(cache.isBlockCached(0), isTrue);
    expect(await cache.readRange(0, 4), [1, 2, 3, 4]);
    expect(cache.isBlockCached(1), isFalse);
    await cache.dispose();
  });

  test('totalLength 未知时只标记完整 1 块；得知总长后补齐尾块', () async {
    final cache = BlockCache(filePath: filePath, blockSize: 4);
    await cache.writeChunk(0, [1, 2, 3, 4]);
    expect(cache.isBlockCached(0), isTrue);

    await cache.writeChunk(4, [5, 6]);
    expect(cache.isBlockCached(1), isFalse);

    cache.setTotalLength(6);
    expect(cache.isBlockCached(1), isTrue);
    expect(await cache.readRange(0, 6), [1, 2, 3, 4, 5, 6]);
    await cache.dispose();
  });

  test('缺失区间按已缓存块切分并合并相邻缺口', () async {
    final cache = BlockCache(filePath: filePath, blockSize: 4)
      ..setTotalLength(12);
    await cache.writeChunk(0, [1, 2, 3, 4]);
    await cache.writeChunk(8, [9, 10, 11, 12]);

    expect(cache.isRangeCached(0, 4), isTrue);
    expect(cache.isRangeCached(0, 8), isFalse);
    final missing = cache.missingRanges(0, 12);
    expect(missing.length, 1);
    expect(missing.single.start, 4);
    expect(missing.single.end, 8);

    final missingWhole = cache.missingRanges(2, 10);
    expect(missingWhole.length, 1);
    expect(missingWhole.single.start, 4);
    expect(missingWhole.single.end, 8);
    await cache.dispose();
  });

  test('并发读共享 RAF 串行化，各区间字节正确', () async {
    final cache = BlockCache(filePath: filePath, blockSize: 4)
      ..setTotalLength(8);
    await cache.writeChunk(0, [1, 2, 3, 4]);
    await cache.writeChunk(4, [5, 6, 7, 8]);

    final results = await Future.wait([
      cache.readRange(0, 4),
      cache.readRange(2, 6),
      cache.readRange(4, 8),
      cache.readRange(0, 8),
    ]);
    expect(results[0], [1, 2, 3, 4]);
    expect(results[1], [3, 4, 5, 6]);
    expect(results[2], [5, 6, 7, 8]);
    expect(results[3], [1, 2, 3, 4, 5, 6, 7, 8]);
    await cache.dispose();
  });

  test('并发重复写串行化且数据一致', () async {
    final cache = BlockCache(filePath: filePath, blockSize: 4)
      ..setTotalLength(8);

    await Future.wait([
      cache.writeChunk(0, [1, 2]),
      cache.writeChunk(0, [1, 2]),
      cache.writeChunk(2, [3, 4]),
      cache.writeChunk(4, [5, 6, 7, 8]),
    ]);
    expect(cache.cachedBlocks, {0, 1});
    expect(await cache.readRange(0, 8), [1, 2, 3, 4, 5, 6, 7, 8]);
    await cache.dispose();
  });
}
