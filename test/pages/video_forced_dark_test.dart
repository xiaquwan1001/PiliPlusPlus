import 'dart:io';

import 'package:piliplusplus/main.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:piliplusplus/utils/theme_utils.dart';
import 'package:flutter/foundation.dart' show Brightness;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart' show Colors, ThemeMode;

/// 强制深色页面（视频页 `darkVideoPage` / 直播间 / 定时关闭弹窗）的主题契约。
///
/// 开关语义（回退 4ee3e585e）：`Pref.darkVideoPage` 开启后视频播放页/评论区/
/// 弹层固定使用 `ThemeUtils.darkTheme`；纯黑开时它们随全局 `darkTheme` 一并纯黑，
/// 全库不存在 `plainDarkTheme` / `forcedDarkTheme` 特例。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late Box<dynamic> setting;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-forced-dark-');
    Hive.init(tempDir.path);
    setting = await Hive.openBox<dynamic>('setting');
    GStorage.setting = setting;
    GStorage.video = await Hive.openBox<dynamic>('video');
    GStorage.localCache = await Hive.openBox<dynamic>('localCache');
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await setting.clear();
  });

  void buildThemes({required bool pureBlack}) {
    setting
      ..put(SettingBoxKey.isPureBlackTheme, pureBlack)
      ..put(SettingBoxKey.darkVideoPage, true)
      ..put(SettingBoxKey.dynamicColor, false);
    MyApp.getAllTheme();
  }

  /// 视频域实际做 `darkVideoPage ? ThemeUtils.darkTheme : ...` 覆盖的文件。
  const videoThemeFiles = <String>[
    'lib/pages/video/view.dart',
    'lib/pages/video/reply_new/view.dart',
    'lib/pages/video/widgets/header_mixin.dart',
  ];

  /// 直播域默认深色 + 定时关闭弹窗（直播态）。
  const liveThemeFiles = <String>[
    'lib/pages/live_room/view.dart',
    'lib/pages/live_room/widgets/bottom_control.dart',
    'lib/pages/live_room/medal/medal_mixin.dart',
    'lib/services/shutdown_timer_service.dart',
  ];

  group('强制深色页面食用同一份 darkTheme（无特例 API）', () {
    for (final path in [...videoThemeFiles, ...liveThemeFiles]) {
      test('$path 引用 ThemeUtils.darkTheme', () {
        final source = File(path).readAsStringSync();
        expect(
          source.contains('ThemeUtils.darkTheme'),
          isTrue,
          reason: '$path 应继续使用全局 darkTheme（纯黑开时随之纯黑）',
        );
      });
    }

    test('全库不存在 plainDarkTheme / forcedDarkTheme 特例', () {
      final offenders = <String>[];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final source = entity.readAsStringSync();
        if (source.contains('plainDarkTheme') ||
            source.contains('forcedDarkTheme')) {
          offenders.add(entity.path);
        }
      }
      expect(offenders, isEmpty, reason: '不引入这两套特例 API');
    });
  });

  group('「视频播放页使用深色主题」开关恢复', () {
    test('storage key / getter / 设置项 / 播放器快照齐全', () {
      final keySrc = File('lib/utils/storage_key.dart').readAsStringSync();
      expect(
        keySrc.contains("darkVideoPage = 'darkVideoPage'"),
        isTrue,
        reason: '恢复 storage_key 的 darkVideoPage 键',
      );
      final prefSrc = File('lib/utils/storage_pref.dart').readAsStringSync();
      expect(
        RegExp(
          r'static bool get darkVideoPage\s*=>\s*_setting\.get\(SettingBoxKey\.darkVideoPage,\s*defaultValue:\s*false\)',
        ).hasMatch(prefSrc),
        isTrue,
        reason: '恢复 Pref.darkVideoPage getter（默认 false）',
      );
      final settings = File(
        'lib/pages/setting/models/style_settings.dart',
      ).readAsStringSync();
      expect(settings.contains('视频播放页使用深色主题'), isTrue);
      expect(
        RegExp(
          r"title:\s*'视频播放页使用深色主题'[\s\S]{0,300}?setKey:\s*SettingBoxKey\.darkVideoPage",
        ).hasMatch(settings),
        isTrue,
        reason: '外观设置页恢复该开关项',
      );
      final controller = File(
        'lib/plugin/pl_player/controller.dart',
      ).readAsStringSync();
      expect(
        controller.contains('late final darkVideoPage = Pref.darkVideoPage;'),
        isTrue,
        reason: '播放器控制器从 Pref.darkVideoPage 快照开关',
      );
    });

    test('开关默认 false，写入后 Pref.darkVideoPage 立即为 true', () async {
      expect(Pref.darkVideoPage, isFalse, reason: '上游默认 false');
      await GStorage.setting.put(SettingBoxKey.darkVideoPage, true);
      expect(Pref.darkVideoPage, isTrue);
    });
  });

  group('darkVideoPage 仅在开关开启时生效', () {
    for (final path in videoThemeFiles) {
      test('$path 每次取 darkTheme 都被 darkVideoPage 门控', () {
        final source = File(path).readAsStringSync();
        const needle = 'ThemeUtils.darkTheme';
        var index = source.indexOf(needle);
        var found = 0;
        while (index >= 0) {
          found++;
          final context = source.substring(
            index - 160 < 0 ? 0 : index - 160,
            index,
          );
          expect(
            context.contains('darkVideoPage'),
            isTrue,
            reason:
                '$path:${source.substring(0, index).split('\n').length} '
                '的 ThemeUtils.darkTheme 不在 darkVideoPage 分支内',
          );
          index = source.indexOf(needle, index + needle.length);
        }
        expect(found, greaterThan(0), reason: '$path 应至少一处覆盖主题');
      });
    }

    test('视频页/回复页包 Theme(data: theme) 的深色覆盖仍在', () {
      final view = File('lib/pages/video/view.dart').readAsStringSync();
      expect(
        RegExp(
          r'darkVideoPage\s*\?\s*Theme\(data:\s*theme,\s*child:\s*child\)\s*:\s*child',
        ).hasMatch(view),
        isTrue,
      );
      final reply = File(
        'lib/pages/video/reply_new/view.dart',
      ).readAsStringSync();
      expect(reply.contains('void initTheme('), isTrue);
      expect(
        RegExp(
          r'darkVideoPage\s*\?\s*Theme\(data:\s*theme,\s*child:\s*child\)\s*:\s*child',
        ).hasMatch(reply),
        isTrue,
      );
    });
  });

  group('直播间保留自有固定深色（媒体页设计）', () {
    test('live_room/view.dart 的 pageTheme 仍是 darkTheme', () {
      final live = File('lib/pages/live_room/view.dart').readAsStringSync();
      expect(
        RegExp(r'get\s+pageTheme\s*=>\s*ThemeUtils\.darkTheme').hasMatch(live),
        isTrue,
      );
      expect(RegExp(r'data:\s*pageTheme').hasMatch(live), isTrue);
    });

    test('bottom_control 的弹层主题仍是 darkTheme', () {
      final bottom = File(
        'lib/pages/live_room/widgets/bottom_control.dart',
      ).readAsStringSync();
      expect(RegExp(r'ThemeUtils\.darkTheme').hasMatch(bottom), isTrue);
    });
  });

  test('纯黑开时视频页/直播间拿到的 darkTheme 就是纯黑（语义预期）', () {
    buildThemes(pureBlack: true);
    ThemeUtils.themeMode = ThemeMode.dark;
    expect(ThemeUtils.darkTheme.colorScheme.surface, Colors.black);
    expect(ThemeUtils.darkTheme.brightness, Brightness.dark);

    buildThemes(pureBlack: false);
    expect(ThemeUtils.darkTheme.colorScheme.surface, isNot(Colors.black));
  });
}
