// A4-F10：续传进度 totalBytes 不再停在 0 / 旧值。
//
// - 首次收到 progress（无论 progress 是否为 0）就同步 totalBytes；
// - 完成时若 totalBytes 仍缺失 / 过期，按本地媒体文件长度回填。

import 'dart:convert';
import 'dart:io';

import 'package:piliplusplus/models_new/download/bili_download_entry_info.dart';
import 'package:piliplusplus/services/download/download_service.dart';
import 'package:flutter_test/flutter_test.dart';

BiliDownloadEntryInfo entry(
  int cid, {
  required String dir,
  int totalBytes = 0,
  int downloadedBytes = 0,
}) =>
    BiliDownloadEntryInfo(
        isCompleted: false,
        totalBytes: totalBytes,
        downloadedBytes: downloadedBytes,
        title: 'p$cid',
        typeTag: '80',
        cover: '',
        preferedVideoQuality: 80,
        guessedTotalBytes: 0,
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
    tmp = Directory.systemTemp.createTempSync('resume_progress_');
  });

  tearDown(() {
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  Map<String, dynamic> onDisk(BiliDownloadEntryInfo e) =>
      jsonDecode(File('${e.entryDirPath}/entry.json').readAsStringSync())
          as Map<String, dynamic>;

  DownloadService serviceFor(BiliDownloadEntryInfo e) {
    Directory(e.entryDirPath).createSync(recursive: true);
    return DownloadService()
      ..waitDownloadQueue.add(e)
      ..curDownload.value = e
      ..curDownload.value!.status = DownloadStatus.downloading;
  }

  group('首次进度同步 totalBytes', () {
    test('续传首个 progress > 0（progress != 0）也要同步 totalBytes', () async {
      final e = entry(1, dir: tmp.path);
      final service = serviceFor(e);

      // 本地已有 1024 字节续传：首个回调 progress 是 1024，不是 0。
      await service.onReceiveForTest(1024, 4096);

      expect(e.totalBytes, 4096, reason: '旧条件 progress == 0 永远不成立');
      expect(e.downloadedBytes, 1024);
      expect(onDisk(e)['total_bytes'], 4096);
    });

    test('首次 progress == 0 时保持原语义更新 totalBytes', () async {
      final e = entry(1, dir: tmp.path);
      final service = serviceFor(e);

      await service.onReceiveForTest(0, 4096);

      expect(e.totalBytes, 4096);
      expect(e.downloadedBytes, 0);
      expect(onDisk(e)['total_bytes'], 4096);
    });

    test('旧 totalBytes 过期（旧总量）：首个进度按服务端总量修正', () async {
      final e = entry(1, dir: tmp.path, totalBytes: 999, downloadedBytes: 999);
      final service = serviceFor(e);

      await service.onReceiveForTest(1024, 4096);

      expect(e.totalBytes, 4096);
      expect(e.downloadedBytes, 1024);
    });

    test('后续进度回调不再重复改写 totalBytes', () async {
      final e = entry(1, dir: tmp.path);
      final service = serviceFor(e);

      await service.onReceiveForTest(1024, 4096);
      await service.onReceiveForTest(2048, 2048);

      expect(
        e.totalBytes,
        4096,
        reason: '只信首次同步到的总长，后续 total 抖动不改写',
      );
      expect(e.downloadedBytes, 2048);
    });
  });

  group('完成时回填 totalBytes', () {
    test('续传 416 完成后无进度回调：按本地视频文件长度回填', () async {
      final e = entry(1, dir: tmp.path);
      final service = serviceFor(e);
      final mediaDir = Directory('${e.entryDirPath}/80')
        ..createSync(recursive: true);
      File('${mediaDir.path}/video.m4s').writeAsBytesSync(List.filled(2048, 1));

      await service.completeDownloadForTest();

      expect(e.totalBytes, 2048, reason: '完成时不得仍显示 0B/旧总量');
      expect(e.downloadedBytes, 2048);
      expect(e.isCompleted, isTrue);
      expect(onDisk(e)['total_bytes'], 2048);
      expect(onDisk(e)['downloaded_bytes'], 2048);
    });

    test('DASH 音视频双流：回填本地视频 + 音频文件总长度', () async {
      final e = entry(1, dir: tmp.path);
      final service = serviceFor(e);
      final mediaDir = Directory('${e.entryDirPath}/80')
        ..createSync(recursive: true);
      File('${mediaDir.path}/video.m4s').writeAsBytesSync(List.filled(1024, 1));
      File('${mediaDir.path}/audio.m4s').writeAsBytesSync(
        List.filled(512, 1),
      );

      await service.completeDownloadForTest();

      expect(e.totalBytes, 1536);
      expect(e.downloadedBytes, 1536);
    });

    test('阳性对照：本地没有媒体文件时沿用已有 totalBytes', () async {
      final e = entry(1, dir: tmp.path, totalBytes: 100, downloadedBytes: 40);
      final service = serviceFor(e);

      await service.completeDownloadForTest();

      expect(e.totalBytes, 100);
      expect(e.downloadedBytes, 100);
    });
  });
}
