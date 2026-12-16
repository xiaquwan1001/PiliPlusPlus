// A4-F8：`downloadDanmaku` 每批之后检查代际/取消/条目仍在队列，提前退出。
//
// - 下载路径（!isUpdate）：暂停（代际变化）/ 删除（条目离开队列或列表）后
//   不再拉后续分片；
// - 更新路径（isUpdate=true）：不经过 curDownload，以条目目录是否仍在作
//   独立取消判据；队列/当前条目为空时照常更新。

import 'dart:io';

import 'package:piliplusplus/grpc/bilibili/community/service/dm/v1.pb.dart'
    show DmSegMobileReply;
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/models_new/download/bili_download_entry_info.dart';
import 'package:piliplusplus/services/download/download_service.dart';
import 'package:piliplusplus/utils/danmaku_utils.dart';
import 'package:piliplusplus/utils/path_utils.dart';
import 'package:flutter_test/flutter_test.dart';

BiliDownloadEntryInfo entry(
  int cid, {
  required String dir,
  required int totalTimeMilli,
}) =>
    BiliDownloadEntryInfo(
        isCompleted: false,
        totalBytes: 10,
        downloadedBytes: 0,
        title: 'p$cid',
        typeTag: '80',
        cover: '',
        preferedVideoQuality: 80,
        guessedTotalBytes: 10,
        totalTimeMilli: totalTimeMilli,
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
    tmp = Directory.systemTemp.createTempSync('danmaku_cancel_');
  });

  tearDown(() {
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  File danmakuFile(BiliDownloadEntryInfo e) =>
      File('${e.entryDirPath}/${PathUtils.danmakuName}');

  DownloadService serviceWithCurrent(BiliDownloadEntryInfo e) {
    Directory(e.entryDirPath).createSync(recursive: true);
    return DownloadService()
      ..curDownload.value = e
      ..waitDownloadQueue.add(e);
  }

  group('下载路径（!isUpdate）', () {
    test('首片回来前已取消（暂停）：不再请求后续分片，不写弹幕文件', () async {
      final service = DownloadService();
      final e = entry(
        1,
        dir: tmp.path,
        totalTimeMilli: DmUtils.segLength * 4,
      );
      Directory(e.entryDirPath).createSync(recursive: true);
      service
        ..curDownload.value = e
        ..waitDownloadQueue.add(e);
      final calls = <int>[];
      service.dmSegMobileForTest =
          ({required int cid, required int segmentIndex}) async {
            calls.add(segmentIndex);
            if (segmentIndex == 1) {
              await service.cancelDownload(
                isDelete: false,
                downloadNext: false,
              );
            }
            return Success(DmSegMobileReply());
          };

      final ok = await service.downloadDanmaku(entry: e);

      expect(ok, isFalse);
      expect(calls, [1], reason: '暂停后不得继续拉后续分片');
      expect(danmakuFile(e).existsSync(), isFalse);
    });

    test('首片回来后条目已被移出队列：提前退出', () async {
      final e = entry(
        1,
        dir: tmp.path,
        totalTimeMilli: DmUtils.segLength * 4,
      );
      final service = serviceWithCurrent(e);
      final calls = <int>[];
      service.dmSegMobileForTest =
          ({required int cid, required int segmentIndex}) async {
            calls.add(segmentIndex);
            if (segmentIndex == 1) {
              service.waitDownloadQueue.clear();
            }
            return Success(DmSegMobileReply());
          };

      final ok = await service.downloadDanmaku(entry: e);

      expect(ok, isFalse);
      expect(calls, [1]);
      expect(danmakuFile(e).existsSync(), isFalse);
    });

    test('一批分片请求结束后才检查：后续批次不再发出', () async {
      final e = entry(
        1,
        dir: tmp.path,
        totalTimeMilli: DmUtils.segLength * 10,
      );
      final service = serviceWithCurrent(e);
      final calls = <int>[];
      service.dmSegMobileForTest =
          ({required int cid, required int segmentIndex}) async {
            calls.add(segmentIndex);
            if (segmentIndex == 2) {
              service.waitDownloadQueue.clear();
            }
            return Success(DmSegMobileReply());
          };

      final ok = await service.downloadDanmaku(entry: e);

      expect(ok, isFalse);
      expect(
        calls,
        [1, 2, 3, 4, 5],
        reason: '第 1 批（2..5）已在飞，批后检查必须挡住第 2 批（6..）',
      );
    });

    test('阳性对照：归属未变时取完全部分片并原子落盘', () async {
      final e = entry(
        1,
        dir: tmp.path,
        totalTimeMilli: DmUtils.segLength * 3,
      );
      final service = serviceWithCurrent(e);
      final calls = <int>[];
      service.dmSegMobileForTest =
          ({required int cid, required int segmentIndex}) async {
            calls.add(segmentIndex);
            return Success(DmSegMobileReply());
          };

      final ok = await service.downloadDanmaku(entry: e);

      expect(ok, isTrue);
      expect(calls, [1, 2, 3]);
      expect(danmakuFile(e).existsSync(), isTrue);
    });
  });

  group('更新路径（isUpdate=true，不经过 curDownload）', () {
    test('当前条目/队列为空但目录仍在：照常更新完', () async {
      final e = entry(
        1,
        dir: tmp.path,
        totalTimeMilli: DmUtils.segLength * 3,
      );
      Directory(e.entryDirPath).createSync(recursive: true);
      final service = DownloadService();
      final calls = <int>[];
      service.dmSegMobileForTest =
          ({required int cid, required int segmentIndex}) async {
            calls.add(segmentIndex);
            return Success(DmSegMobileReply());
          };

      final ok = await service.downloadDanmaku(entry: e, isUpdate: true);

      expect(ok, isTrue);
      expect(calls, [1, 2, 3]);
      expect(danmakuFile(e).existsSync(), isTrue);
    });

    test('条目目录在请求期间被删除：提前退出', () async {
      final e = entry(
        1,
        dir: tmp.path,
        totalTimeMilli: DmUtils.segLength * 4,
      );
      Directory(e.entryDirPath).createSync(recursive: true);
      final service = DownloadService();
      final calls = <int>[];
      service.dmSegMobileForTest =
          ({required int cid, required int segmentIndex}) async {
            calls.add(segmentIndex);
            if (segmentIndex == 1) {
              Directory(e.entryDirPath).deleteSync(recursive: true);
            }
            return Success(DmSegMobileReply());
          };

      final ok = await service.downloadDanmaku(entry: e, isUpdate: true);

      expect(ok, isFalse);
      expect(calls, [1]);
    });
  });
}
