// A4-F7：`updatePlayInfo` 下载字幕必须 await 落盘后再写 `entry.json`。
//
// 旧实现 `Future.wait(subtitles.map(_downloadSubtitle))` 不 await，字幕还在
// 下载就先把 `entry.subtitles` 写进 entry.json：重启后「entry 声明有字幕但
// 字幕文件不存在」。

import 'dart:convert';
import 'dart:io';

import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/models_new/download/bili_download_entry_info.dart';
import 'package:piliplusplus/services/download/download_service.dart';
import 'package:piliplusplus/utils/path_utils.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/wbi_sign.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import '../../http/scripted_adapter.dart';

class _MemoryWbiStore implements WbiKeyStore {
  @override
  int? timestamp = DateTime.now().millisecondsSinceEpoch;

  @override
  String? mixinKey = 'a' * 32;

  @override
  Future<void> write(String mixinKey, int timestamp) async {
    this.mixinKey = mixinKey;
    this.timestamp = timestamp;
  }

  @override
  Future<void> clear() async {
    mixinKey = null;
    timestamp = null;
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
  late Directory hiveDir;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('subtitle_await_hive_');
    Hive.init(hiveDir.path);
    final setting = await Hive.openBox<dynamic>('setting');
    GStorage.setting = setting;
    await setting.put(SettingBoxKey.retryCount, 0);
    await setting.put(SettingBoxKey.enableHttp2, false);
    WbiSign.store = _MemoryWbiStore();
    Request();
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('subtitle_await_');
  });

  tearDown(() {
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  test('字幕还没下载完时不得先写 entry.json；完成后字幕文件与 entry 都在', () async {
    final adapter = ScriptedAdapter((options, call) {
      final uri = options.uri.toString();
      if (options.uri.path.contains('/x/player/wbi/v2')) {
        return jsonBody({
          'code': 0,
          'data': {
            'subtitle': {
              'subtitles': [
                {
                  'id': 1,
                  'lan': 'zh',
                  'lan_doc': '中文',
                  'subtitle_url': 'https://sub.example.invalid/1.json',
                },
              ],
            },
          },
        }, 200);
      }
      if (uri.contains('1.json')) {
        return Future<ResponseBody>.delayed(
          const Duration(milliseconds: 200),
          () => ResponseBody.fromBytes(
            utf8.encode('{"body":[]}'),
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );
      }
      throw StateError('unexpected request: $uri');
    });
    Request.dio.httpClientAdapter = adapter;

    final e = entry(1, dir: tmp.path);
    Directory(e.entryDirPath).createSync(recursive: true);
    final service = DownloadService();
    final update = service.updatePlayInfo(e);

    // 等字幕请求真正发出（adapter 第 2 次调用）。
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (adapter.calls < 2 && DateTime.now().isBefore(deadline)) {
      await Future.delayed(const Duration(milliseconds: 5));
    }
    expect(adapter.calls, greaterThanOrEqualTo(2), reason: '字幕请求应已发出');

    await Future.delayed(const Duration(milliseconds: 60));
    expect(
      File('${e.entryDirPath}/entry.json').existsSync(),
      isFalse,
      reason: '字幕响应还没回来就写 entry.json ⇒ 重启后指向不存在的字幕文件',
    );

    await update;

    final subtitleFile = File(
      '${e.entryDirPath}/${PathUtils.subtitleDir}/1${PathUtils.subtitleExt}',
    );
    expect(subtitleFile.existsSync(), isTrue);
    final decoded =
        jsonDecode(File('${e.entryDirPath}/entry.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(decoded['subtitles'], isNotEmpty);
  });
}
