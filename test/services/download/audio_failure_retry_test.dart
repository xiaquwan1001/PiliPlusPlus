// A4-F1①：音频失败不再 `_failAndAdvance` 跳到下一条，改为对同一条目
// 有界地重新发起下载请求（最多 1 次自动重请求）；仍失败则停在
// `failDownloadAudio` 并停住队列，等用户手动重试。

import 'dart:convert';
import 'dart:io';

import 'package:piliplusplus/models_new/download/bili_download_entry_info.dart';
import 'package:piliplusplus/services/download/download_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// 只接管「重新请求」：真实实现会去取弹幕 / 播放地址（要联网）。
class _RetrySpy extends DownloadService {
  final started = <int>[];

  @override
  Future<void> queueDownload(BiliDownloadEntryInfo entry) async {
    started.add(entry.cid);
    // 真实 `queueDownload` 会重置手动重试预算；这里只接管发请求，预算重置走
    // 专用测试钩子，避免「spy 不重置 ⇒ 断言在未重置时也通过」的假断言。
    resetAudioAutoRetryBudgetForTest(entry);
  }
}

BiliDownloadEntryInfo entry(int cid, {required String dir}) =>
    BiliDownloadEntryInfo(
        isCompleted: false,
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
    tmp = Directory.systemTemp.createTempSync('audio_failure_retry_');
  });

  tearDown(() {
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  _RetrySpy serviceWithQueue() {
    final service = _RetrySpy();
    final downloading = entry(1, dir: '${tmp.path}/100');
    final queued = entry(2, dir: '${tmp.path}/200');
    Directory(downloading.entryDirPath).createSync(recursive: true);
    Directory(queued.entryDirPath).createSync(recursive: true);
    service
      ..downloadList.add(downloading)
      ..waitDownloadQueue.addAll([downloading, queued])
      ..curDownload.value = downloading
      ..curDownload.value!.status = DownloadStatus.downloading;
    return service;
  }

  Map<String, dynamic> onDisk(BiliDownloadEntryInfo e) =>
      jsonDecode(File('${e.entryDirPath}/entry.json').readAsStringSync())
          as Map<String, dynamic>;

  group('音频先失败后视频下完', () {
    test('首次失败：对同一条目重新发起请求，不跳到下一条', () async {
      final service = serviceWithQueue();
      final current = service.curDownload.value!;

      await service.videoDoneForTest(
        audioManagerStatus: DownloadStatus.failDownload,
      );

      expect(
        service.started,
        [current.cid],
        reason: '音频失败应重新请求同一条目，而不是 nextDownload 取下一条',
      );
      expect(
        service.waitDownloadQueue.map((e) => e.cid),
        [1, 2],
        reason: '失败条目不得被挪到队尾（队列顺序保持）',
      );
    });

    test('音频先失败时视频尚未完成：等视频结束再统一重请求', () async {
      final service = serviceWithQueue();
      final current = service.curDownload.value!;
      Directory(current.entryDirPath).createSync(recursive: true);

      // 音频先报错、视频仍在下载：此刻不能动队列。
      await service.audioDoneForTest(
        error: 'audio failed',
        videoManagerStatus: DownloadStatus.downloading,
        audioManagerStatus: DownloadStatus.failDownload,
      );
      expect(service.started, isEmpty);
      expect(service.curDownload.value, same(current));

      // 视频随后完成：按音频失败收尾，重新请求同一条目。
      await service.videoDoneForTest(
        audioManagerStatus: DownloadStatus.failDownload,
      );
      expect(service.started, [1]);
      expect(service.waitDownloadQueue.map((e) => e.cid), [1, 2]);
    });
  });

  group('音频后失败（视频已完成）', () {
    test('_onAudioDone 错误分支：同样重请求同一条目，不再 _failAndAdvance', () async {
      final service = serviceWithQueue();
      final current = service.curDownload.value!;
      Directory(current.entryDirPath).createSync(recursive: true);

      await service.audioDoneForTest(
        error: 'audio failed',
        videoManagerStatus: DownloadStatus.completed,
        audioManagerStatus: DownloadStatus.failDownload,
      );

      expect(service.started, [1]);
      expect(service.waitDownloadQueue.map((e) => e.cid), [1, 2]);
      expect(service.curDownload.value, same(current));
    });
  });

  group('视频先失败', () {
    test('视频失败仍走失败推进；随后到达的音频失败不得再重请求/重复推进', () async {
      final service = serviceWithQueue();
      final current = service.curDownload.value!;
      Directory(current.entryDirPath).createSync(recursive: true);

      await service.videoDoneForTest(
        error: 'video failed',
        videoManagerStatus: DownloadStatus.failDownload,
      );
      expect(
        service.started,
        [2],
        reason: '视频失败沿用原有失败推进语义（下一条）',
      );
      expect(service.curDownload.value, isNull);
      expect(current.status, DownloadStatus.failDownload);

      // 视频失败后音频的结束回调迟到：不得把这条再拉回来重请求或再推进一次。
      await service.audioDoneForTest(
        error: 'audio failed',
        videoManagerStatus: DownloadStatus.failDownload,
        audioManagerStatus: DownloadStatus.failDownload,
      );
      expect(service.started, [2]);
    });
  });

  group('自动重请求有界', () {
    test('重试仍失败：停在 failDownloadAudio，不跳下一条、不释放当前条目', () async {
      final service = serviceWithQueue();
      final current = service.curDownload.value!;
      Directory(current.entryDirPath).createSync(recursive: true);

      await service.videoDoneForTest(
        audioManagerStatus: DownloadStatus.failDownload,
      );
      expect(service.started, [1], reason: '第一次失败自动重请求');

      await service.videoDoneForTest(
        audioManagerStatus: DownloadStatus.failDownload,
      );

      expect(service.started, [1], reason: '最多 1 次自动重请求，不得无限循环');
      expect(current.status, DownloadStatus.failDownloadAudio);
      expect(
        service.curDownload.value,
        same(current),
        reason: '失败条目留在当前位，等用户手动重试',
      );
      expect(
        service.waitDownloadQueue.map((e) => e.cid),
        [1, 2],
        reason: '停队列：不跳下一条，也不挪动失败条目',
      );
      expect(
        onDisk(current)['downloaded_bytes'],
        0,
        reason: '失败时落盘的进度不是满值',
      );
    });

    test('用户手动重试（queueDownload）会重置自动重请求预算', () async {
      final service = serviceWithQueue();
      final current = service.curDownload.value!;
      Directory(current.entryDirPath).createSync(recursive: true);

      await service.videoDoneForTest(
        audioManagerStatus: DownloadStatus.failDownload,
      );
      await service.videoDoneForTest(
        audioManagerStatus: DownloadStatus.failDownload,
      );
      expect(service.started, [1]);

      // 用户点了失败条目（item.dart 走 queueDownload）：预算重置。
      await service.queueDownload(current);
      expect(service.started, [1, 1], reason: '手动重试本身发起一次请求');
      await service.videoDoneForTest(
        audioManagerStatus: DownloadStatus.failDownload,
      );

      expect(
        service.started,
        [1, 1, 1],
        reason: '手动重试后预算被重置，能再自动重请求一次（[1,1] 是未重置的假结果）',
      );
    });
  });
}
