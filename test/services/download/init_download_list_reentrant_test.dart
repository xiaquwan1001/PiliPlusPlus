// A4-F9：`initDownloadList()` 重入保护。
//
// 旧扫描（代际 1）还在飞时又调了一次 `initDownloadList()`（代际 2，切/重置
// 下载目录）：旧扫描完成后的结果必须丢弃，不能把旧目录的条目再 add 进新队列
// （否则同一 cid 在队列/列表里重复）。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:piliplusplus/models_new/download/bili_download_entry_info.dart';
import 'package:piliplusplus/services/download/download_service.dart';
import 'package:piliplusplus/utils/path_utils.dart';
import 'package:flutter_test/flutter_test.dart';

class _QueueService extends DownloadService {
  final started = <int>[];

  @override
  Future<void> queueDownload(BiliDownloadEntryInfo entry) async {
    started.add(entry.cid);
  }
}

BiliDownloadEntryInfo entry(int cid, {required String dir}) =>
    BiliDownloadEntryInfo(
        isCompleted: false,
        totalBytes: 100,
        downloadedBytes: 40,
        title: 'p$cid',
        cover: '',
        preferedVideoQuality: 80,
        guessedTotalBytes: 100,
        totalTimeMilli: 1000,
        danmakuCount: 0,
        avid: cid,
        bvid: 'BV1',
        pageData: PageInfo(cid: cid, page: cid, hasAlias: false, tid: 0),
      )
      ..pageDirPath = dir
      ..entryDirPath = '$dir/c_$cid';

void writeEntryJson(BiliDownloadEntryInfo e) =>
    File('${e.entryDirPath}/entry.json')
      ..createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(e.toJson()));

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('init_list_reentrant_');
  });

  tearDown(() {
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  test('旧扫描结果在代际变化后被丢弃，不写回新队列', () async {
    final dirA = '${tmp.path}/A';
    final dirB = '${tmp.path}/B';
    writeEntryJson(entry(1, dir: '$dirA/100'));
    writeEntryJson(entry(2, dir: '$dirB/200'));

    downloadPath = dirA;
    final service = _QueueService();
    final gate = Completer<void>();
    var hookCalls = 0;
    service
      ..beforeCommitDownloadListForTest = (() async {
        hookCalls++;
        if (hookCalls == 1) await gate.future;
      })
      ..initDownloadList();
    final firstScan = service.waitForInitialization;
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (hookCalls < 1 && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(hookCalls, 1, reason: '旧扫描应已扫完目录并停在写回之前');

    // 扫描在飞时切换下载目录并重新初始化（代际 +1）。
    downloadPath = dirB;
    service.initDownloadList();
    await service.waitForInitialization;
    expect(service.waitDownloadQueue.map((e) => e.cid), [2]);

    // 放行旧扫描：它属于旧代际，结果必须被丢弃。
    gate.complete();
    await firstScan;

    expect(
      service.waitDownloadQueue.map((e) => e.cid).toList(),
      [2],
      reason: '旧扫描不得把 dirA 的 cid=1 再写进新队列',
    );
    expect(service.downloadList, isEmpty);
    expect(service.waitDownloadQueue, hasLength(1));
  });
}
