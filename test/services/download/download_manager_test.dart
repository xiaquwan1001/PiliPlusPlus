// A4-F2：`DownloadManager` 请求阶段的 `DioException` 不再无条件删掉本地分片。
//
// 只有服务端明确给出无法续传的响应（按 `decideResume` 判成 fail）才删；
// 超时 / 断网 / 取消都保留已下字节，下次重试还能接着下。
// 同时守住：416 长度不符 / 坏文件仍会被删，避免坏分片无限重试。

import 'dart:async';
import 'dart:io';

import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/models_new/download/bili_download_entry_info.dart';
import 'package:piliplusplus/services/download/download_manager.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import '../../http/scripted_adapter.dart';

void main() {
  late Directory hiveDir;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('download_manager_hive_');
    Hive.init(hiveDir.path);
    final setting = await Hive.openBox<dynamic>('setting');
    // `Pref` 的静态箱只读 GStorage 的字段，注入后 `Request()` 才能在纯 Dart 里构造。
    GStorage.setting = setting;
    await setting.put(SettingBoxKey.retryCount, 0);
    await setting.put(SettingBoxKey.enableHttp2, false);
    Request(); // 触发 dio 单例构造（否则 `Request.dio` 还是 `late` 未初始化）
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  late Directory tmp;
  late File target;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('download_manager_');
    target = File('${tmp.path}/video.m4s');
  });

  tearDown(() {
    if (tmp.existsSync()) {
      tmp.deleteSync(recursive: true);
    }
  });

  ScriptedAdapter install(
    FutureOr<ResponseBody> Function(RequestOptions options, int call) script,
  ) {
    final adapter = ScriptedAdapter(script);
    Request.http11Dio.httpClientAdapter = adapter;
    return adapter;
  }

  Future<(DownloadManager, Object?)> runManager({
    void Function(int, int)? onReceiveProgress,
  }) async {
    Object? error;
    final manager = DownloadManager(
      url: 'https://example.invalid/video.m4s',
      path: target.path,
      onReceiveProgress: onReceiveProgress,
      onDone: ([Object? e]) {
        error = e;
      },
    );
    await manager.task;
    return (manager, error);
  }

  group('请求阶段 DioException', () {
    test('本地已有 1KB + GET 超时 ⇒ 分片仍在', () async {
      target.writeAsBytesSync(List.filled(1024, 1));
      install(
        (options, call) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        ),
      );

      final (manager, error) = await runManager();

      expect(error, isNotNull, reason: '超时仍要按失败回调');
      expect(manager.status, DownloadStatus.failDownload);
      expect(
        target.existsSync(),
        isTrue,
        reason: '超时不是确定性失败，删掉分片等于下次从 0 重下',
      );
      expect(target.lengthSync(), 1024);
    });

    test('取消异常不删分片', () async {
      target.writeAsBytesSync(List.filled(1024, 1));
      install(
        (options, call) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
        ),
      );

      final (manager, error) = await runManager();

      expect(error, isNotNull);
      expect(manager.status, DownloadStatus.failDownload);
      expect(target.existsSync(), isTrue);
      expect(target.lengthSync(), 1024);
    });

    test('429 熔断拒绝（速率窗口）不删分片', () async {
      target.writeAsBytesSync(List.filled(1024, 1));
      install(
        (options, call) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.badResponse,
          response: Response<dynamic>(
            requestOptions: options,
            statusCode: 429,
            data: {'code': -429, 'message': 'rate limited'},
          ),
        ),
      );

      final (manager, error) = await runManager();

      expect(error, isNotNull);
      expect(manager.status, DownloadStatus.failDownload);
      expect(target.existsSync(), isTrue);
      expect(target.lengthSync(), 1024);
    });

    test('确定性失败（404 badResponse）仍删分片', () async {
      target.writeAsBytesSync(List.filled(1024, 1));
      install(
        (options, call) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.badResponse,
          response: Response<void>(
            requestOptions: options,
            statusCode: 404,
          ),
        ),
      );

      final (manager, error) = await runManager();

      expect(error, isNotNull);
      expect(manager.status, DownloadStatus.failDownload);
      expect(target.existsSync(), isFalse, reason: '404 是确定性失败，必须删掉坏分片');
    });

    test('416 长度不符（坏文件）仍删分片', () async {
      target.writeAsBytesSync(List.filled(1024, 1));
      install(
        (options, call) => ResponseBody.fromString(
          '',
          416,
          headers: {
            'content-range': ['bytes */999'],
          },
        ),
      );

      final (manager, error) = await runManager();

      expect(error, isNotNull);
      expect(target.existsSync(), isFalse);
    });

    test('416 长度一致 ⇒ 直接完成且保留文件', () async {
      target.writeAsBytesSync(List.filled(1024, 1));
      install(
        (options, call) => ResponseBody.fromString(
          '',
          416,
          headers: {
            'content-range': ['bytes */1024'],
          },
        ),
      );

      final (manager, error) = await runManager();

      expect(error, isNull);
      expect(manager.status, DownloadStatus.completed);
      expect(target.existsSync(), isTrue);
      expect(target.lengthSync(), 1024);
    });
  });

  group('续传进度回调', () {
    test('本地已有 1KB 且服务端返回 206：首个进度就带已有字节与总长', () async {
      target.writeAsBytesSync(List.filled(1024, 1));
      install(
        (options, call) => ResponseBody.fromBytes(
          List.filled(1024, 2),
          206,
          headers: {
            Headers.contentLengthHeader: ['1024'],
          },
        ),
      );
      final events = <(int, int)>[];

      final (manager, error) = await runManager(
        onReceiveProgress: (progress, total) => events.add((progress, total)),
      );

      expect(error, isNull);
      expect(manager.status, DownloadStatus.completed);
      expect(
        events.first,
        (1024, 2048),
        reason: '续传首个回调必须报已有字节 + 剩余长度，totalBytes 才能同步',
      );
      expect(target.lengthSync(), 2048);
    });
  });
}
