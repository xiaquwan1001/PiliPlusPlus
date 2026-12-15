import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/models/common/super_resolution_type.dart';
import 'package:piliplusplus/models/common/video/cdn_type.dart';
import 'package:piliplusplus/utils/pref_writes.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';

import 'fake_box.dart';

/// Batch20 W12 —— `PrefWrites` 域写出口（12 个多写点 key 收口）。
///
/// 验证两件事：每个 helper 把值写到正确的 key（含精度/网络分支/enum 转换），
/// 且每个 key 在 `pref_writes.dart` 只出现一次写点。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBox<dynamic> setting;

  setUpAll(() {
    setting = FakeBox<dynamic>('setting');
    // Pref 的静态箱在首次访问时从 GStorage 取值，必须先注入。
    GStorage.setting = setting;
  });

  setUp(() {
    setting.data.clear();
  });

  group('逐 helper 写入 key/值', () {
    test('desktopVolume：2 位与 3 位输入均按 3 位落盘', () async {
      await PrefWrites.desktopVolume(0.12);
      expect(setting.data[SettingBoxKey.desktopVolume], closeTo(0.12, 1e-12));

      await PrefWrites.desktopVolume(0.1234);
      expect(setting.data[SettingBoxKey.desktopVolume], closeTo(0.123, 1e-12));

      await PrefWrites.desktopVolume(2.5);
      expect(setting.data[SettingBoxKey.desktopVolume], closeTo(2.5, 1e-12));
      expect(setting.data.keys, [SettingBoxKey.desktopVolume]);
    });

    test('videoQuality 只写 defaultVideoQa', () async {
      await PrefWrites.videoQuality(80);
      expect(setting.data, {SettingBoxKey.defaultVideoQa: 80});
    });

    test('videoQualityByNetwork：wifi 写 defaultVideoQa，蜂窝写 cellular', () async {
      await PrefWrites.videoQualityByNetwork(80, isWifi: true);
      expect(setting.data, {SettingBoxKey.defaultVideoQa: 80});

      setting.data.clear();
      await PrefWrites.videoQualityByNetwork(64, isWifi: false);
      expect(setting.data, {SettingBoxKey.defaultVideoQaCellular: 64});
    });

    test('audioQuality / audioQualityByNetwork 选键一致', () async {
      await PrefWrites.audioQuality(30280);
      expect(setting.data, {SettingBoxKey.defaultAudioQa: 30280});

      setting.data.clear();
      await PrefWrites.audioQualityByNetwork(30216, isWifi: true);
      expect(setting.data, {SettingBoxKey.defaultAudioQa: 30216});

      setting.data.clear();
      await PrefWrites.audioQualityByNetwork(30232, isWifi: false);
      expect(setting.data, {SettingBoxKey.defaultAudioQaCellular: 30232});
    });

    test('cdnService 写枚举 name', () async {
      await PrefWrites.cdnService(CDNService.ali);
      expect(setting.data, {SettingBoxKey.CDNService: 'ali'});

      setting.data.clear();
      await PrefWrites.cdnService(CDNService.hw_08c);
      expect(setting.data, {SettingBoxKey.CDNService: 'hw_08c'});
    });

    test('danmakuEnabled 区分普通/直播 key', () async {
      await PrefWrites.danmakuEnabled(true, live: false);
      expect(setting.data, {SettingBoxKey.enableShowDanmaku: true});

      setting.data.clear();
      await PrefWrites.danmakuEnabled(false, live: true);
      expect(setting.data, {SettingBoxKey.enableShowLiveDanmaku: false});
    });

    test('superResolution 写枚举 index', () async {
      await PrefWrites.superResolution(SuperResolutionType.quality);
      expect(setting.data, {
        SettingBoxKey.superResolutionType: SuperResolutionType.quality.index,
      });
    });

    test('dynamicColor 与 playAll 写对应 bool key', () async {
      await PrefWrites.dynamicColor(true);
      expect(setting.data, {SettingBoxKey.dynamicColor: true});

      setting.data.clear();
      await PrefWrites.playAll(false);
      expect(setting.data, {SettingBoxKey.enablePlayAll: false});
    });

    test('所有非 themeMode helper 返回 Future<void>', () async {
      final futures = <Future<void>>[
        PrefWrites.desktopVolume(0.5),
        PrefWrites.videoQuality(1),
        PrefWrites.videoQualityByNetwork(1, isWifi: true),
        PrefWrites.audioQuality(1),
        PrefWrites.audioQualityByNetwork(1, isWifi: false),
        PrefWrites.cdnService(CDNService.ali),
        PrefWrites.danmakuEnabled(true, live: false),
        PrefWrites.superResolution(SuperResolutionType.disable),
        PrefWrites.dynamicColor(false),
        PrefWrites.playAll(true),
      ];
      for (final future in futures) {
        expect(future, isA<Future<void>>());
      }
      await Future.wait(futures);
    });
  });

  group('源码断言（命令式门禁，非空防假绿）', () {
    final src = File('lib/utils/pref_writes.dart').readAsStringSync();

    test('文件非空且含全部 helper 签名', () {
      expect(src.trim().length, greaterThan(500));
      for (final sig in const [
        'static void themeMode(ThemeType value)',
        'static Future<void> desktopVolume(double value)',
        'static Future<void> videoQuality(int quality)',
        'static Future<void> videoQualityByNetwork(',
        'static Future<void> audioQuality(int quality)',
        'static Future<void> audioQualityByNetwork(',
        'static Future<void> cdnService(CDNService service)',
        'static Future<void> danmakuEnabled(bool value, {required bool live})',
        'static Future<void> superResolution(SuperResolutionType type)',
        'static Future<void> dynamicColor(bool value)',
        'static Future<void> playAll(bool value)',
      ]) {
        expect(src.contains(sig), isTrue, reason: 'pref_writes.dart 缺少 `$sig`');
      }
    });

    test('12 个 key 每个只出现 1 次 SettingBoxKey 字面量与 1 次 Pref.write', () {
      const keys = [
        'themeMode',
        'desktopVolume',
        'defaultVideoQa',
        'defaultVideoQaCellular',
        'defaultAudioQa',
        'defaultAudioQaCellular',
        'CDNService',
        'enableShowDanmaku',
        'enableShowLiveDanmaku',
        'superResolutionType',
        'dynamicColor',
        'enablePlayAll',
      ];
      for (final key in keys) {
        final refs = RegExp('SettingBoxKey\\.$key\\b').allMatches(src).length;
        expect(refs, 1, reason: 'SettingBoxKey.$key 应只在 PrefWrites 出现 1 次');
        final writes = RegExp('Pref\\.write\\(SettingBoxKey\\.$key\\b')
            .allMatches(src)
            .length;
        expect(writes, 1, reason: 'SettingBoxKey.$key 应只有 1 个 Pref.write 写点');
      }
      expect('Pref.write('.allMatches(src).length, keys.length);
    });

    test('themeMode 保持同步 void 且先写 Pref 再同步 Get 主题', () {
      expect(src.contains('Future<void> themeMode'), isFalse);
      expect(
        src.contains('Get.changeThemeMode(ThemeUtils.themeMode = value.toThemeMode);'),
        isTrue,
      );
      final writeIdx = src.indexOf('Pref.write(SettingBoxKey.themeMode');
      final changeIdx = src.indexOf('Get.changeThemeMode(');
      expect(writeIdx, greaterThanOrEqualTo(0));
      expect(changeIdx, greaterThan(writeIdx));
    });
  });
}
