import 'dart:io';

import 'package:piliplusplus/models/common/home_tab_type.dart';
import 'package:piliplusplus/models/common/nav_bar_config.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_box.dart';

/// Batch16 W6 —— `Pref` 读出口补全（A3 C6）。
///
/// 背景：`displayMode` / `appFont` / `tabBarSort` / `navBarSort` 没有 Pref getter，
/// 消费方直接读箱；`home/controller.dart` 的 `tabBarSort` 还没有任何边界检查。
/// 本文件钉死四个 getter 的默认值、类型/越界清洗，以及与旧直读点的对齐。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - `Pref.displayMode`/`appFont` 直接 `as String`：坏类型用例抛 TypeError；
/// - `Pref.tabBarSort` 不做下标过滤：越界用例抛 RangeError 或保留非法下标；
/// - 消费方改回 `GStorage.setting.get(SettingBoxKey.tabBarSort)`：源码断言变红。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBox<dynamic> setting;
  late FakeBox<dynamic> video;

  setUpAll(() {
    setting = FakeBox<dynamic>('setting');
    video = FakeBox<dynamic>('video');
    GStorage.setting = setting;
    // sanitizeEnumIndexPrefs 会同时扫 setting / video 两箱。
    GStorage.video = video;
  });

  setUp(() {
    setting.data.clear();
  });

  group('Pref.displayMode', () {
    test('缺省回落 null', () {
      expect(Pref.displayMode, isNull);
    });

    test('字符串原样返回', () {
      setting.data[SettingBoxKey.displayMode] = 'DisplayMode.auto';
      expect(Pref.displayMode, 'DisplayMode.auto');
    });

    test('坏类型回落 null', () {
      for (final bad in <dynamic>[
        60,
        ['DisplayMode.auto'],
        {'mode': 'auto'},
      ]) {
        setting.data[SettingBoxKey.displayMode] = bad;
        expect(Pref.displayMode, isNull, reason: '坏类型 $bad 应回落 null');
      }
    });
  });

  group('Pref.appFont', () {
    test('缺省回落 null', () {
      expect(Pref.appFont, isNull);
    });

    test('系统字族与自定义字体路径原样返回', () {
      setting.data[SettingBoxKey.appFont] = 'MiSans';
      expect(Pref.appFont, 'MiSans');

      setting.data[SettingBoxKey.appFont] = '/data/fonts/customFont.otf';
      expect(Pref.appFont, '/data/fonts/customFont.otf');
    });

    test('坏类型回落 null', () {
      for (final bad in <dynamic>[
        123,
        ['MiSans'],
        {'family': 'MiSans'},
      ]) {
        setting.data[SettingBoxKey.appFont] = bad;
        expect(Pref.appFont, isNull, reason: '坏类型 $bad 应回落 null');
      }
    });
  });

  group('Pref.tabBarSort', () {
    final allTabs = [for (final t in HomeTabType.values) t.index];

    test('缺省/空列表回落全量默认（对齐旧消费方 null 分支）', () {
      expect(Pref.tabBarSort, allTabs);

      setting.data[SettingBoxKey.tabBarSort] = <int>[];
      expect(
        Pref.tabBarSort,
        allTabs,
        reason: '空列表不能产出 length=0 的 TabController',
      );
    });

    test('合法下标原样保留顺序', () {
      setting.data[SettingBoxKey.tabBarSort] = [3, 1, 5];
      expect(Pref.tabBarSort, [3, 1, 5]);
    });

    test('越界/非 int 逐元素过滤', () {
      setting.data[SettingBoxKey.tabBarSort] = [1, 99, -1, 'x', 3, true];
      expect(Pref.tabBarSort, [1, 3]);
    });

    test('坏类型与全越界回落默认', () {
      for (final bad in <dynamic>[
        'not-a-list',
        {'0': 1},
        [HomeTabType.values.length],
        [99, -2],
      ]) {
        setting.data[SettingBoxKey.tabBarSort] = bad;
        expect(Pref.tabBarSort, allTabs, reason: '坏值 $bad 应回落全量默认');
      }
    });

    test('消费方按 getter 映射枚举不再抛（旧直读对越界会 RangeError）', () {
      setting.data[SettingBoxKey.tabBarSort] = [99, 2, 1];
      expect(
        Pref.tabBarSort.map((i) => HomeTabType.values[i]).toList(),
        [HomeTabType.hot, HomeTabType.rcmd],
      );
    });

    test('sanitizeEnumIndexPrefs 已纳入 tabBarSort 清洗', () {
      setting.data[SettingBoxKey.tabBarSort] = [99, 2];
      Pref.sanitizeEnumIndexPrefs();
      expect(setting.data[SettingBoxKey.tabBarSort], [2]);

      setting.data[SettingBoxKey.tabBarSort] = [99];
      Pref.sanitizeEnumIndexPrefs();
      expect(setting.data.containsKey(SettingBoxKey.tabBarSort), isFalse);
      expect(Pref.tabBarSort, allTabs);
    });
  });

  group('Pref.navBarSort', () {
    final allBars = [for (final n in NavigationBarType.values) n.index];

    test('缺省/空列表/坏类型/全越界回落全量默认', () {
      expect(Pref.navBarSort, allBars);

      for (final bad in <dynamic>[
        <int>[],
        'not-a-list',
        {'0': 1},
        [NavigationBarType.values.length],
        [99, -2],
      ]) {
        setting.data[SettingBoxKey.navBarSort] = bad;
        expect(Pref.navBarSort, allBars, reason: '坏值 $bad 应回落全量默认');
      }
    });

    test('合法下标保留顺序，越界/非 int 过滤（对齐旧本地兜底）', () {
      setting.data[SettingBoxKey.navBarSort] = [2, 0];
      expect(Pref.navBarSort, [2, 0]);

      setting.data[SettingBoxKey.navBarSort] = [99, 1, 'x', 2, -1];
      expect(Pref.navBarSort, [1, 2]);
      expect(
        Pref.navBarSort.map((i) => NavigationBarType.values[i]).toList(),
        [NavigationBarType.dynamics, NavigationBarType.mine],
      );
    });
  });

  group('直读点已收敛到 Pref（源码断言）', () {
    String read(String path) => File(path).readAsStringSync();

    test('displayMode 读点全走 Pref，写点保留', () {
      final mainSrc = read('lib/main.dart');
      final pageSrc = read('lib/pages/setting/pages/display_mode.dart');
      expect(mainSrc.contains('Pref.displayMode'), isTrue);
      expect(mainSrc.contains('SettingBoxKey.displayMode'), isFalse);
      expect(pageSrc.contains('Pref.displayMode'), isTrue);
      expect(
        pageSrc.contains('setting.put(SettingBoxKey.displayMode'),
        isTrue,
        reason: '写点不变',
      );
      expect(
        pageSrc.contains('setting.get(SettingBoxKey.displayMode)'),
        isFalse,
      );
    });

    test('appFont 读点全走 Pref，font_utils 删除逻辑保留', () {
      final fontSrc = read('lib/utils/font_utils.dart');
      final archiveSrc = read('lib/utils/config_archive.dart');
      expect(fontSrc.contains('Pref.appFont'), isTrue);
      expect(
        fontSrc.contains('GStorage.setting.delete(SettingBoxKey.appFont)'),
        isTrue,
      );
      expect(
        fontSrc.contains('GStorage.setting.get(SettingBoxKey.appFont)'),
        isFalse,
      );
      expect(archiveSrc.contains('Pref.appFont'), isTrue);
      expect(archiveSrc.contains('SettingBoxKey.appFont'), isFalse);
    });

    test('tabBarSort / navBarSort 消费方不再直读箱', () {
      final homeSrc = read('lib/pages/home/controller.dart');
      final mainSrc = read('lib/pages/main/controller.dart');
      expect(homeSrc.contains('Pref.tabBarSort'), isTrue);
      expect(homeSrc.contains('SettingBoxKey.tabBarSort'), isFalse);
      expect(mainSrc.contains('Pref.navBarSort'), isTrue);
      expect(mainSrc.contains('SettingBoxKey.navBarSort'), isFalse);
    });
  });
}
