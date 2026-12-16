// A4-F11：绕过统一层的直连出口收口到 `Request` 薄包装；封面 URL 统一 https。
//
// - `Request.getBytes` 保持二进制响应不被 `normalizeResponse` 改写，失败折成
//   伪 Response 而非抛出；
// - `Request.head` 保留重定向响应 headers；
// - `Request.downloadTo` 正常落盘，失败折成伪 Response；
// - `SubtitleUtils.getSubtitle` / `UrlUtils.parseRedirectUrl` 走上述包装；
// - `DownloadService` 的番剧封面与封面下载都使用 https 地址。

import 'dart:io';
import 'dart:typed_data';

import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/models/common/video/base_quality.dart';
import 'package:piliplusplus/models_new/download/bili_download_entry_info.dart';
import 'package:piliplusplus/models_new/pgc/pgc_info_model/episode.dart'
    as pgc;
import 'package:piliplusplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:piliplusplus/services/download/download_service.dart';
import 'package:piliplusplus/utils/accounts/account.dart';
import 'package:piliplusplus/utils/path_utils.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/subtitle_utils.dart';
import 'package:piliplusplus/utils/url_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import '../../http/scripted_adapter.dart';

class _QueueSpy extends DownloadService {
  @override
  Future<void> queueDownload(BiliDownloadEntryInfo entry) async {}
}

BiliDownloadEntryInfo coverEntry(String dir, String cover) =>
    BiliDownloadEntryInfo(
        isCompleted: false,
        totalBytes: 10,
        downloadedBytes: 0,
        title: 'p1',
        typeTag: '80',
        cover: cover,
        preferedVideoQuality: 80,
        guessedTotalBytes: 10,
        totalTimeMilli: 1000,
        danmakuCount: 0,
        avid: 1,
        bvid: 'BV1',
        pageData: PageInfo(cid: 1, page: 1, hasAlias: false, tid: 0),
      )
      ..pageDirPath = dir
      ..entryDirPath = '$dir/c_1';

void main() {
  late Directory hiveDir;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('media_http_wrappers_');
    Hive.init(hiveDir.path);
    final setting = await Hive.openBox<dynamic>('setting');
    GStorage.setting = setting;
    await setting.put(SettingBoxKey.retryCount, 0);
    await setting.put(SettingBoxKey.enableHttp2, false);
    // `UrlUtils` 会构造匿名账号：别在单测里真打 buvid 接口。
    AnonymousAccount.fetchBuvid = (account) async {};
    Request(); // 初始化 dio 单例
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('media_http_wrappers_');
    downloadPath = tmp.path;
  });

  tearDown(() {
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  group('Request 薄包装', () {
    test('getBytes 保留二进制 body，不落成「响应格式异常」Map', () async {
      final adapter = ScriptedAdapter(
        (options, call) => ResponseBody.fromBytes(
          [0, 1, 2, 255],
          200,
          headers: {
            Headers.contentTypeHeader: ['application/octet-stream'],
          },
        ),
      );
      Request.dio.httpClientAdapter = adapter;

      final res = await Request.getBytes('https://example.invalid/bin');

      expect(res.statusCode, 200);
      expect(res.data, isA<Uint8List>());
      expect((res.data as Uint8List).toList(), [0, 1, 2, 255]);
      expect(adapter.calls, 1);
    });

    test('getBytes 失败折成伪 Response（不抛 DioException）', () async {
      Request.dio.httpClientAdapter = ScriptedAdapter(
        (options, call) => ResponseBody.fromString('', 500),
      );

      final res = await Request.getBytes('https://example.invalid/bin');

      expect(res.statusCode, 500);
      expect(res.data, isA<Map>());
      expect((res.data as Map)['message'], isNotEmpty);
    });

    test('head 返回 3xx 与 location 头', () async {
      RequestOptions? seen;
      Request.dio.httpClientAdapter = ScriptedAdapter((options, call) {
        seen = options;
        return ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': ['/next'],
          },
        );
      });

      final res = await Request.head(
        'https://example.invalid/old',
        options: Options(followRedirects: false),
      );

      expect(seen?.method, 'HEAD');
      expect(res.statusCode, 302);
      expect(res.headers.value('location'), '/next');
    });

    test('getStream 保留原始 ResponseBody 流（不改写二进制）', () async {
      Request.http11Dio.httpClientAdapter = ScriptedAdapter(
        (options, call) => ResponseBody.fromBytes([1, 2, 3], 200),
      );

      final res = await Request.getStream(
        'https://example.invalid/stream',
        options: Options(responseType: ResponseType.stream),
      );

      expect(res.statusCode, 200);
      expect(res.data, isA<ResponseBody>());
    });

    test('downloadTo 把字节落到文件，非 2xx 折成伪 Response', () async {
      final file = File('${tmp.path}/cover.jpg');
      Request.dio.httpClientAdapter = ScriptedAdapter(
        (options, call) => ResponseBody.fromBytes([9, 8, 7], 200),
      );

      final ok = await Request.downloadTo(
        'https://example.invalid/cover.jpg',
        file.path,
      );
      expect(ok.statusCode, 200);
      expect(file.existsSync(), isTrue);
      expect(file.readAsBytesSync(), [9, 8, 7]);

      Request.dio.httpClientAdapter = ScriptedAdapter(
        (options, call) => ResponseBody.fromString('', 404),
      );
      final fail = await Request.downloadTo(
        'https://example.invalid/missing.jpg',
        '${tmp.path}/missing.jpg',
      );
      expect(fail.statusCode, 404);
    });
  });

  group('直连调用方走 Request 包装', () {
    test('SubtitleUtils.getSubtitle 请求 https 并返回原始字节', () async {
      String? requestedUrl;
      final adapter = ScriptedAdapter((options, call) {
        requestedUrl = options.uri.toString();
        return ResponseBody.fromBytes(
          [123, 34, 97, 34, 58, 49, 125],
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      });
      Request.dio.httpClientAdapter = adapter;

      final bytes = await SubtitleUtils.getSubtitle(
        'http://i0.hdslb.com/sub.json',
      );

      expect(requestedUrl, 'https://i0.hdslb.com/sub.json');
      expect(bytes, isNotNull);
      expect(bytes!.toList(), [123, 34, 97, 34, 58, 49, 125]);
      expect(adapter.calls, 1);
    });

    test('UrlUtils.parseRedirectUrl 走 Request.head 并解析相对 location', () async {
      RequestOptions? seen;
      Request.dio.httpClientAdapter = ScriptedAdapter((options, call) {
        seen = options;
        return ResponseBody.fromString(
          '',
          302,
          headers: {
            'location': ['/video/BV1'],
          },
        );
      });

      final redirect = await UrlUtils.parseRedirectUrl('http://b23.tv/abc');

      expect(seen?.method, 'HEAD');
      expect(seen?.followRedirects, isFalse);
      expect(redirect, 'http://b23.tv/video/BV1');
    });
  });

  group('下载封面 URL 统一 https', () {
    test('downloadBangumi 的 entry.cover 与 ep.cover 都是 https', () async {
      final service = _QueueSpy();
      final pgcItem = PgcInfoModel(
        seasonId: 42,
        type: 1,
        seasonTitle: 'season',
      );
      final episode = pgc.EpisodeItem(
        id: 1,
        cid: 2,
        aid: 3,
        bvid: 'BV1',
        cover: 'http://i0.hdslb.com/ep.jpg',
        title: 'ep1',
        duration: 1000,
        from: 'bangumi',
      );

      service.downloadBangumi(
        index: 1,
        pgcItem: pgcItem,
        episode: episode,
        quality: VideoQuality.clear480,
      );

      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (service.waitDownloadQueue.isEmpty &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(service.waitDownloadQueue, hasLength(1));
      final saved = service.waitDownloadQueue.single;
      expect(saved.cover, 'https://i0.hdslb.com/ep.jpg');
      expect(saved.ep!.cover, 'https://i0.hdslb.com/ep.jpg');
    });

    test('封面下载对旧条目（http）也走 https 并落盘', () async {
      String? requestedUrl;
      final adapter = ScriptedAdapter((options, call) {
        requestedUrl = options.uri.toString();
        return ResponseBody.fromBytes([4, 5, 6], 200);
      });
      Request.dio.httpClientAdapter = adapter;
      final service = DownloadService();
      final e = coverEntry('${tmp.path}/c_1', 'http://i0.hdslb.com/cover.jpg');
      Directory(e.entryDirPath).createSync(recursive: true);

      final ok = await service.downloadCoverForTest(e);

      expect(ok, isTrue);
      expect(requestedUrl, 'https://i0.hdslb.com/cover.jpg');
      final file = File('${e.entryDirPath}/cover.jpg');
      expect(file.existsSync(), isTrue);
      expect(file.readAsBytesSync(), [4, 5, 6]);
      expect(adapter.calls, 1);
    });
  });
}
