import 'dart:io';

import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/video_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

// mpv 侧代理：只有「设置代理」开着且 host/port 合法时才下发 --http-proxy，
// 否则保持直连（不能把没配代理的用户连坐）。
void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-mpv-proxy-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox('setting');
  });

  setUp(() => GStorage.setting.clear());

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  Future<void> configure({
    required bool enabled,
    String host = '',
    String port = '',
  }) async {
    await GStorage.setting.putAll({
      SettingBoxKey.enableSystemProxy: enabled,
      SettingBoxKey.systemProxyHost: host,
      SettingBoxKey.systemProxyPort: port,
    });
  }

  test('未开启代理 ⇒ 不下发 http-proxy', () async {
    await configure(enabled: false, host: '10.0.0.2', port: '7890');
    expect(VideoUtils.mpvProxyOptions(), isEmpty);
  });

  test('开启且 host:port 合法 ⇒ 下发 http://host:port', () async {
    await configure(enabled: true, host: ' 10.0.0.2 ', port: '7890');
    expect(VideoUtils.mpvProxyOptions(), {
      'http-proxy': 'http://10.0.0.2:7890',
    });
  });

  test('host 带 scheme / 结尾斜杠 ⇒ 剥离后再下发（不拼出 http://http://）', () async {
    for (final raw in [
      'http://10.0.0.2',
      'https://10.0.0.2',
      'HTTP://10.0.0.2',
      'http://10.0.0.2/',
      '10.0.0.2/',
      'http://10.0.0.2/path',
      '  https://10.0.0.2//  ',
    ]) {
      await configure(enabled: true, host: raw, port: '7890');
      expect(
        VideoUtils.mpvProxyOptions(),
        {'http-proxy': 'http://10.0.0.2:7890'},
        reason: 'host="$raw" 应归一到 http://10.0.0.2:7890',
      );
    }
  });

  test('normalizeProxyHost 只接受合法主机名', () {
    expect(VideoUtils.normalizeProxyHost('http://1.2.3.4/'), '1.2.3.4');
    // 误贴路径：只取主机部分（路径对 mpv 的 http-proxy 是非法值）
    expect(VideoUtils.normalizeProxyHost('http://1.2.3.4/my.pac'), '1.2.3.4');
    expect(VideoUtils.normalizeProxyHost(' proxy.lan '), 'proxy.lan');
    expect(VideoUtils.normalizeProxyHost('http://'), isNull);
    expect(VideoUtils.normalizeProxyHost('http:///path'), isNull);
  });

  test('host 里粘进了端口 / 路径外的垃圾 ⇒ 不下发（不留 http://h:p:p）', () async {
    for (final raw in [
      'http://10.0.0.2:7890',
      '10.0.0.2:7890',
      'socks5://10.0.0.2',
      '10.0.0.2 7890',
      '10.0.0.2?x=1',
    ]) {
      await configure(enabled: true, host: raw, port: '7890');
      expect(
        VideoUtils.mpvProxyOptions(),
        isEmpty,
        reason: 'host="$raw" 不能拼出非法 --http-proxy',
      );
    }
  });

  test('host 为空 / 端口非法 / 端口越界 ⇒ 不下发（保持直连）', () async {
    for (final (host, port) in [
      ('', '7890'),
      ('   ', '7890'),
      ('10.0.0.2', ''),
      ('10.0.0.2', 'abc'),
      ('10.0.0.2', '0'),
      ('10.0.0.2', '-1'),
      ('10.0.0.2', '65536'),
    ]) {
      await configure(enabled: true, host: host, port: port);
      expect(
        VideoUtils.mpvProxyOptions(),
        isEmpty,
        reason: 'host="$host" port="$port" 不应下发代理',
      );
    }
  });

  group('resolveProxyConfig（Dio 连接池与 mpv 共用口径）', () {
    test('开启 + 合法 host/port：归一化 host 并去除端口前后空白', () {
      expect(
        VideoUtils.resolveProxyConfig(
          enabled: true,
          rawHost: '  http://10.0.0.2/my.pac ',
          rawPort: ' 7890 ',
        ),
        (host: '10.0.0.2', port: 7890),
      );
      expect(
        VideoUtils.resolveProxyConfig(
          enabled: true,
          rawHost: 'proxy.lan',
          rawPort: '65535',
        ),
        (host: 'proxy.lan', port: 65535),
      );
    });

    test('未开启 / host 非法 / 端口越界 ⇒ null（调用方直连，不拼坏代理串）', () {
      expect(
        VideoUtils.resolveProxyConfig(
          enabled: false,
          rawHost: '10.0.0.2',
          rawPort: '7890',
        ),
        isNull,
      );
      for (final (host, port) in [
        ('', '7890'),
        ('   ', '7890'),
        ('http://10.0.0.2:7890', '7890'),
        ('10.0.0.2:7890', '7890'),
        ('socks5://10.0.0.2', '7890'),
        ('10.0.0.2 7890', '7890'),
        ('10.0.0.2', ''),
        ('10.0.0.2', 'abc'),
        ('10.0.0.2', '0'),
        ('10.0.0.2', '65536'),
      ]) {
        expect(
          VideoUtils.resolveProxyConfig(
            enabled: true,
            rawHost: host,
            rawPort: port,
          ),
          isNull,
          reason: 'host="$host" port="$port" 必须被判为非法',
        );
      }
    });
  });
}
