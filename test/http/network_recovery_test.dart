import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:hive_ce/hive.dart';
import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/utils/connectivity_utils.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';

/// 只记录 `findProxy` 赋值，验证连接池真的把代理串装进 HttpClient（纯 Dart，不出网）。
class _RecordingHttpClient implements HttpClient {
  String Function(Uri)? findProxyFn;

  @override
  set findProxy(String Function(Uri)? f) => findProxyFn = f;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// 取当前 Dio 连接池实际生效的代理串（未配代理时 `findProxy` 为 null ⇒ DIRECT）。
String _proxyOf(Dio dio) {
  final adapter = dio.httpClientAdapter;
  expect(adapter, isA<IOHttpClientAdapter>());
  final recording = _RecordingHttpClient();
  final client = HttpOverrides.runZoned(
    () => (adapter as IOHttpClientAdapter).createHttpClient!(),
    createHttpClient: (_) => recording,
  );
  expect(identical(client, recording), isTrue);
  final findProxy = recording.findProxyFn;
  if (findProxy == null) return 'DIRECT';
  return findProxy(Uri.parse('https://api.bilibili.com'));
}

void main() {
  group('ConnectivityUtils 连通性状态机', () {
    setUp(ConnectivityUtils.resetForTest);
    tearDown(ConnectivityUtils.resetForTest);

    test('断网 → 恢复才算「刚恢复」', () {
      expect(
        ConnectivityUtils.onConnectivityEvent(const [ConnectivityResult.none]),
        isFalse,
      );
      expect(
        ConnectivityUtils.onConnectivityEvent(const [ConnectivityResult.wifi]),
        isTrue,
      );
      // 已经在线后的普通事件不是恢复。
      expect(
        ConnectivityUtils.onConnectivityEvent(const [ConnectivityResult.wifi]),
        isFalse,
      );
    });

    test('WiFi ↔ 蜂窝 不算恢复（但要重建连接池，由接线方保证）', () {
      expect(
        ConnectivityUtils.onConnectivityEvent(const [ConnectivityResult.wifi]),
        isFalse,
      );
      expect(
        ConnectivityUtils.onConnectivityEvent(const [
          ConnectivityResult.mobile,
        ]),
        isFalse,
      );
    });

    test('空列表按断网处理（老版本插件语义）', () {
      expect(ConnectivityUtils.onConnectivityEvent(const []), isFalse);
      expect(
        ConnectivityUtils.onConnectivityEvent(const [ConnectivityResult.wifi]),
        isTrue,
      );
      expect(ConnectivityUtils.isOffline(const []), isTrue);
      expect(
        ConnectivityUtils.isOffline(const [ConnectivityResult.none]),
        isTrue,
      );
      expect(
        ConnectivityUtils.isOffline(const [ConnectivityResult.mobile]),
        isFalse,
      );
    });

    test('多次「none + 非 none」交替时每次都报恢复', () {
      for (var round = 0; round < 3; round++) {
        expect(
          ConnectivityUtils.onConnectivityEvent(const [
            ConnectivityResult.none,
          ]),
          isFalse,
          reason: 'round $round',
        );
        expect(
          ConnectivityUtils.onConnectivityEvent(const [
            ConnectivityResult.mobile,
          ]),
          isTrue,
          reason: 'round $round',
        );
      }
    });
  });

  group('NetworkRecoverySignal', () {
    test('每次恢复推进代次并记录时刻', () {
      final clock = DateTime(2026, 1, 1, 8);
      final signal = NetworkRecoverySignal(clock: () => clock);

      expect(signal.generation, 0);
      expect(signal.lastRecoveredAt, isNull);
      expect(signal.isNewerThan(0), isFalse);

      var notified = 0;
      signal.addListener(() => notified++);

      signal.notifyRecovered();
      expect(signal.generation, 1);
      expect(signal.lastRecoveredAt, clock);
      expect(signal.isNewerThan(0), isTrue);
      expect(signal.isNewerThan(1), isFalse);
      expect(notified, 1);

      signal.notifyRecovered();
      expect(signal.generation, 2);
      expect(notified, 2);
    });

    test('没有订阅者时广播不会抛错', () {
      final signal = NetworkRecoverySignal();
      expect(signal.notifyRecovered, returnsNormally);
      expect(signal.generation, 1);
    });
  });

  group('Request 代理连接池热重建（A4-F6）', () {
    late Directory hiveDir;

    setUpAll(() async {
      hiveDir = await Directory.systemTemp.createTemp('network_recovery_hive_');
      Hive.init(hiveDir.path);
      final setting = await Hive.openBox<dynamic>('setting');
      // `Pref` 的静态箱在首次访问时绑定 GStorage.setting，注入后 Request() 才能在纯 Dart 里构造。
      GStorage.setting = setting;
      await setting.put(SettingBoxKey.retryCount, 0);
      await setting.put(SettingBoxKey.enableHttp2, false);
      Request();
    });

    tearDownAll(() async {
      await Hive.close();
      await hiveDir.delete(recursive: true);
    });

    Future<void> configure({
      required bool enabled,
      required String host,
      required String port,
    }) async {
      await GStorage.setting.putAll({
        SettingBoxKey.enableSystemProxy: enabled,
        SettingBoxKey.systemProxyHost: host,
        SettingBoxKey.systemProxyPort: port,
      });
    }

    tearDown(() async {
      await configure(enabled: false, host: '', port: '');
      Request.resetAdaptersForNetworkChange();
    });

    test('改代理后 resetAdaptersForNetworkChange 立即生效（含 http11Dio）', () async {
      await configure(enabled: true, host: 'http://10.0.0.2/', port: '7890');
      Request.resetAdaptersForNetworkChange();
      expect(_proxyOf(Request.dio), 'PROXY 10.0.0.2:7890');
      expect(_proxyOf(Request.http11Dio), 'PROXY 10.0.0.2:7890');

      // 未 reset 前池子里的闭包仍持旧值；reset 后才切新值。
      await configure(enabled: true, host: '10.0.0.3', port: '1080');
      expect(_proxyOf(Request.dio), 'PROXY 10.0.0.2:7890');
      Request.resetAdaptersForNetworkChange();
      expect(_proxyOf(Request.dio), 'PROXY 10.0.0.3:1080');

      await configure(enabled: false, host: '10.0.0.3', port: '1080');
      Request.resetAdaptersForNetworkChange();
      expect(_proxyOf(Request.dio), 'DIRECT');
    });

    test('非法 host / 越界端口 ⇒ 回退直连，不拼出坏代理串', () async {
      for (final (host, port) in [
        ('', '7890'),
        ('http://10.0.0.2:7890', '7890'),
        ('socks5://10.0.0.2', '7890'),
        ('10.0.0.2', '0'),
        ('10.0.0.2', '65536'),
      ]) {
        await configure(enabled: true, host: host, port: port);
        Request.resetAdaptersForNetworkChange();
        expect(
          _proxyOf(Request.dio),
          'DIRECT',
          reason: 'host="$host" port="$port" 不得拼进 findProxy',
        );
      }
    });
  });
}
