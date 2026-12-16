// A4-F1②：删当前条目（含暂停 / 失败态）后统一补 `nextDownload`。
//
// 页面单删不再传 `isCurr && status.isDownloading`；多选删按
// `hadCurrent && curDownload == null` 统一接手队列下一条。

import 'dart:io';

import 'package:piliplusplus/models_new/download/bili_download_entry_info.dart';
import 'package:piliplusplus/services/download/download_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _QueueSpy extends DownloadService {
  final started = <int>[];

  @override
  Future<void> queueDownload(BiliDownloadEntryInfo entry) async {
    started.add(entry.cid);
  }
}

BiliDownloadEntryInfo entry(
  int cid, {
  required String dir,
  bool isCompleted = false,
}) =>
    BiliDownloadEntryInfo(
        isCompleted: isCompleted,
        totalBytes: 10,
        downloadedBytes: 0,
        title: 'p$cid',
        typeTag: '80',
        cover: '',
        preferedVideoQuality: 80,
        guessedTotalBytes: 10,
        totalTimeMilli: 1000,
        danmakuCount: 0,
        avid: cid,
        bvid: 'BV1',
        pageData: PageInfo(cid: cid, page: cid, hasAlias: false, tid: 0),
      )
      ..pageDirPath = dir
      ..entryDirPath = '$dir/c_$cid';

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('delete_current_advance_');
  });

  tearDown(() {
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  File seedFile(BiliDownloadEntryInfo e) =>
      File('${e.entryDirPath}/video.m4s')..createSync(recursive: true);

  _QueueSpy serviceWith({
    required DownloadStatus currentStatus,
  }) {
    final service = _QueueSpy();
    final current = entry(1, dir: '${tmp.path}/100');
    final next = entry(2, dir: '${tmp.path}/200');
    seedFile(current);
    seedFile(next);
    service
      ..waitDownloadQueue.addAll([current, next])
      ..curDownload.value = current
      ..curDownload.value!.status = currentStatus;
    return service;
  }

  group('deleteDownload 删当前条目', () {
    for (final status in [
      DownloadStatus.pause,
      DownloadStatus.failDownload,
      DownloadStatus.failDownloadAudio,
      DownloadStatus.downloading,
    ]) {
      test('当前条目为 ${status.name}：删除后队列接手下一条', () async {
        final service = serviceWith(currentStatus: status);
        final current = service.curDownload.value!;

        await service.deleteDownload(entry: current, removeQueue: true);

        expect(service.started, [2], reason: '删当前条目后必须补 nextDownload');
        expect(service.curDownload.value, isNull);
        expect(service.waitDownloadQueue.map((e) => e.cid), [2]);
        expect(Directory(current.entryDirPath).existsSync(), isFalse);
      });
    }

    test('删的是排队的非当前条目：不得抢当前条目的队列', () async {
      final service = serviceWith(currentStatus: DownloadStatus.downloading);
      final current = service.curDownload.value!;
      final next = service.waitDownloadQueue.last;

      await service.deleteDownload(entry: next, removeQueue: true);

      expect(service.started, isEmpty);
      expect(service.curDownload.value, same(current));
      expect(service.waitDownloadQueue.map((e) => e.cid), [1]);
    });
  });

  group('deleteDownloads 批量删除', () {
    test('多选删掉暂停的当前条目：按 hadCurrent && curDownload==null 接手剩余下一条', () async {
      final service = _QueueSpy();
      final paused = entry(1, dir: '${tmp.path}/100');
      final checked = entry(2, dir: '${tmp.path}/200');
      final remaining = entry(3, dir: '${tmp.path}/300');
      for (final e in [paused, checked, remaining]) {
        seedFile(e);
      }
      service
        ..waitDownloadQueue.addAll([paused, checked, remaining])
        ..curDownload.value = paused
        ..curDownload.value!.status = DownloadStatus.pause;

      await service.deleteDownloads(
        [paused, checked],
        removeQueue: true,
      );

      expect(service.curDownload.value, isNull);
      expect(service.waitDownloadQueue.map((e) => e.cid), [3]);
      expect(service.started, [3], reason: '多选删掉当前条目后也要接手队列');
    });

    test('多选删的全是排队条目（当前条目未选中）：不许抢当前条目', () async {
      final service = _QueueSpy();
      final current = entry(1, dir: '${tmp.path}/100');
      final checked = entry(2, dir: '${tmp.path}/200');
      final remaining = entry(3, dir: '${tmp.path}/300');
      for (final e in [current, checked, remaining]) {
        seedFile(e);
      }
      service
        ..waitDownloadQueue.addAll([current, checked, remaining])
        ..curDownload.value = current
        ..curDownload.value!.status = DownloadStatus.downloading;

      await service.deleteDownloads([checked], removeQueue: true);

      expect(service.started, isEmpty);
      expect(service.curDownload.value, same(current));
      expect(service.waitDownloadQueue.map((e) => e.cid), [1, 3]);
    });

    test('删掉唯一（暂停的）当前条目且队列为空：安全空转', () async {
      final service = _QueueSpy();
      final paused = entry(1, dir: '${tmp.path}/100');
      seedFile(paused);
      service
        ..waitDownloadQueue.add(paused)
        ..curDownload.value = paused
        ..curDownload.value!.status = DownloadStatus.pause;

      await service.deleteDownloads([paused], removeQueue: true);

      expect(service.started, isEmpty);
      expect(service.curDownload.value, isNull);
      expect(service.waitDownloadQueue, isEmpty);
    });
  });
}
