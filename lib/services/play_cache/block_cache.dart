import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// 一块已缓存/缺失区间，`start` 含、`end` 不含。
class BlockCacheRange {
  const BlockCacheRange(this.start, this.end);

  final int start;
  final int end;

  @override
  String toString() => 'BlockCacheRange($start, $end)';
}

/// 单条流的块缓存：稀疏临时文件 + 内存固定块位图。
///
/// 只把「完整收到」的块标记为已缓存：半块或断流留下的部分区间只留在内存
/// 覆盖表里，不会进入已缓存位图；等后续补齐该块全部字节才会被标记。
class BlockCache {
  BlockCache({
    required this.filePath,
    this.blockSize = defaultBlockSize,
  }) {
    if (blockSize <= 0) {
      throw ArgumentError.value(blockSize, 'blockSize', 'must be positive');
    }
  }

  static const int defaultBlockSize = 1024 * 1024;

  final String filePath;
  final int blockSize;

  int? _totalLength;
  final Set<int> _cachedBlocks = <int>{};
  final Map<int, List<BlockCacheRange>> _partialBlocks =
      <int, List<BlockCacheRange>>{};
  RandomAccessFile? _raf;
  Future<RandomAccessFile>? _opening;
  bool _disposed = false;
  Future<void> _ioChain = Future<void>.value();

  /// 所有 RAF 操作（setPosition/read/write）共用一条串行队列。
  ///
  /// 共用一个 `RandomAccessFile` 时，同 streamKey 的并发读/写如果交错调用
  /// `setPosition` 会打乱文件指针，甚至抛
  /// `An async operation is currently pending`；读写一律在此排队。
  Future<T> _serialize<T>(Future<T> Function() action) {
    final result = Completer<T>();
    _ioChain = _ioChain.then((_) async {
      try {
        result.complete(await action());
      } catch (error, stackTrace) {
        result.completeError(error, stackTrace);
      }
    });
    return result.future;
  }

  int? get totalLength => _totalLength;

  bool get isDisposed => _disposed;

  Set<int> get cachedBlocks => Set<int>.unmodifiable(_cachedBlocks);

  /// 由上游 Content-Range 得到的完整媒体长度。
  void setTotalLength(int length) {
    if (length < 0) {
      throw ArgumentError.value(length, 'length', 'must not be negative');
    }
    _totalLength = length;
    final lastBlockBoundary = (length + blockSize - 1) ~/ blockSize;
    _cachedBlocks.removeWhere((block) => block >= lastBlockBoundary);
    _partialBlocks.removeWhere((block, _) => block >= lastBlockBoundary);
    for (final block in _partialBlocks.keys.toList()) {
      final blockLength = _blockLength(block);
      if (blockLength <= 0) {
        _partialBlocks.remove(block);
        continue;
      }
      final ranges = _partialBlocks[block]!;
      if (_covers(ranges, blockLength)) {
        _cachedBlocks.add(block);
        _partialBlocks.remove(block);
      }
    }
  }

  bool isBlockCached(int block) => _cachedBlocks.contains(block);

  /// [start, end) 区间是否完全落在已缓存块内。
  bool isRangeCached(int start, int end) {
    if (start < 0 || end < start) return false;
    if (end == start) return true;
    final total = _totalLength;
    if (total != null && end > total) return false;
    for (
      var block = start ~/ blockSize;
      block <= (end - 1) ~/ blockSize;
      block++
    ) {
      if (!_cachedBlocks.contains(block)) return false;
    }
    return true;
  }

  /// 返回 [start, end) 中尚未完整缓存的连续区间（按块边界合并相邻缺口）。
  List<BlockCacheRange> missingRanges(int start, int end) {
    if (end <= start) return const <BlockCacheRange>[];
    final missing = <BlockCacheRange>[];
    int? runStart;
    final firstBlock = start ~/ blockSize;
    final lastBlock = (end - 1) ~/ blockSize;
    for (var block = firstBlock; block <= lastBlock; block++) {
      final blockStart = block * blockSize;
      final segStart = math.max(start, blockStart);
      final segEnd = math.min(end, blockStart + blockSize);
      if (segEnd <= segStart) continue;
      if (_cachedBlocks.contains(block)) {
        if (runStart != null) {
          missing.add(BlockCacheRange(runStart, segStart));
          runStart = null;
        }
      } else {
        runStart ??= segStart;
      }
    }
    if (runStart != null) {
      missing.add(BlockCacheRange(runStart, end));
    }
    return missing;
  }

  /// 读取完整命中的 [start, end) 字节；任一涉及块未完整缓存时返回 null。
  Future<Uint8List?> readRange(int start, int end) async {
    if (start < 0 || end < start) {
      throw ArgumentError('invalid range: $start..$end');
    }
    if (_disposed) {
      throw StateError('BlockCache disposed');
    }
    if (end == start) return Uint8List(0);
    return _serialize<Uint8List?>(() async {
      if (_disposed) throw StateError('BlockCache disposed');
      if (!isRangeCached(start, end)) return null;
      final raf = await _openFile();
      await raf.setPosition(start);
      final data = await raf.read(end - start);
      if (data.length != end - start) return null;
      return data;
    });
  }

  /// 写入 [offset, offset + bytes.length) 字节。
  ///
  /// 每流读写串行化；重复写同一区间幂等（覆盖同样字节，位图只置位一次）。
  Future<void> writeChunk(int offset, List<int> bytes) {
    if (offset < 0) {
      return Future<void>.error(
        ArgumentError.value(offset, 'offset', 'must not be negative'),
      );
    }
    if (bytes.isEmpty) return Future<void>.value();
    final snapshot = Uint8List.fromList(bytes);
    return _serialize(() => _writeChunkImpl(offset, snapshot));
  }

  /// 等待已排队的读写全部完成。
  Future<void> flush() => _ioChain;

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _ioChain;
    } catch (_) {}
    final raf = _raf;
    _raf = null;
    if (raf != null) {
      try {
        await raf.close();
      } catch (_) {}
    }
  }

  Future<void> _writeChunkImpl(int offset, Uint8List bytes) async {
    if (_disposed) throw StateError('BlockCache disposed');
    final raf = await _openFile();
    await raf.setPosition(offset);
    await raf.writeFrom(bytes);

    final end = offset + bytes.length;
    var pos = offset;
    while (pos < end) {
      final block = pos ~/ blockSize;
      final blockStart = block * blockSize;
      final segmentEnd = math.min(end, blockStart + blockSize);
      _addCoverage(block, pos - blockStart, segmentEnd - blockStart);
      pos = segmentEnd;
    }
  }

  Future<RandomAccessFile> _openFile() {
    final existing = _raf;
    if (existing != null) return Future<RandomAccessFile>.value(existing);
    return _opening ??= _doOpen().whenComplete(() => _opening = null);
  }

  Future<RandomAccessFile> _doOpen() async {
    if (_disposed) throw StateError('BlockCache disposed');
    final file = File(filePath);
    final parent = file.parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
    final raf = await file.open(mode: FileMode.append);
    if (_disposed) {
      try {
        await raf.close();
      } catch (_) {}
      throw StateError('BlockCache disposed');
    }
    _raf = raf;
    return raf;
  }

  int _blockLength(int block) {
    final total = _totalLength;
    final blockStart = block * blockSize;
    if (total == null) return blockSize;
    final remaining = total - blockStart;
    if (remaining <= 0) return 0;
    return math.min(blockSize, remaining);
  }

  void _addCoverage(int block, int startInBlock, int endInBlock) {
    if (_cachedBlocks.contains(block) || endInBlock <= startInBlock) return;
    final existing = _partialBlocks[block];
    final merged = <BlockCacheRange>[];
    if (existing != null) {
      var newRange = BlockCacheRange(startInBlock, endInBlock);
      var inserted = false;
      for (final range in existing) {
        if (range.end < newRange.start) {
          merged.add(range);
        } else if (newRange.end < range.start) {
          if (!inserted) {
            merged.add(newRange);
            inserted = true;
          }
          merged.add(range);
        } else {
          newRange = BlockCacheRange(
            math.min(range.start, newRange.start),
            math.max(range.end, newRange.end),
          );
        }
      }
      if (!inserted) merged.add(newRange);
    } else {
      merged.add(BlockCacheRange(startInBlock, endInBlock));
    }
    _partialBlocks[block] = merged;
    final blockLength = _blockLength(block);
    if (blockLength > 0 && _covers(merged, blockLength)) {
      _cachedBlocks.add(block);
      _partialBlocks.remove(block);
    }
  }

  static bool _covers(List<BlockCacheRange> ranges, int blockLength) {
    if (ranges.isEmpty) return false;
    if (ranges.first.start > 0) return false;
    var coveredUntil = 0;
    for (final range in ranges) {
      if (range.start > coveredUntil) return false;
      if (range.end > coveredUntil) coveredUntil = range.end;
      if (coveredUntil >= blockLength) return true;
    }
    return coveredUntil >= blockLength;
  }
}
