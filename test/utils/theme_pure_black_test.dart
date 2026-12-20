import 'dart:io';

import 'package:piliplusplus/main.dart';
import 'package:piliplusplus/utils/extension/theme_ext.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/theme_utils.dart';
import 'package:flutter/foundation.dart' show Brightness;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart'
    show
        AppLifecycleState,
        Builder,
        Color,
        Colors,
        MaterialApp,
        MaterialPageRoute,
        Navigator,
        Scaffold,
        Text,
        TextButton,
        Theme,
        ThemeMode;

/// 纯黑主题（OLED）契约：修复保留 + 派生增强作为可选开关。
///
/// 语义：纯黑 = 深色外观的子选项，全局生效；亮色外观永远不受它影响。
/// 断言：
/// 1. `darkTheme.colorScheme.surface` 只在「纯黑开」时是 `#000`；
/// 2. 纯黑开/关不改变 `lightTheme`；
/// 3. 默认（增强关）走上游 `darkenTheme` 口径；
/// 4. 可选开关 `Pref.pureBlackSeedDerived` 开启后走 `pureBlackFrom`：
///    容器/outline/divider 按当前 seed 派生并补齐 M3 token；
/// 5. 修复保留：`getThemeData` 亮暗由 `colorScheme.brightness` 决定，
///    纯黑开关任何外观下无条件重建主题；
/// 6. 动态 palette 刷新入口与回前台接线保持可用。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late Box<dynamic> setting;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-theme-pure-black-',
    );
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

  void buildThemes({
    required bool pureBlack,
    bool seedDerived = false,
    int customColor = 0,
  }) {
    setting
      ..put(SettingBoxKey.isPureBlackTheme, pureBlack)
      ..put(SettingBoxKey.pureBlackSeedDerived, seedDerived)
      ..put(SettingBoxKey.dynamicColor, false)
      ..put(SettingBoxKey.customColor, customColor);
    MyApp.getAllTheme();
  }

  group('themeMode × 纯黑 8 格', () {
    final combos =
        <({String name, ThemeMode mode, bool pureBlack, int customColor})>[
          (
            name: '亮色+纯黑关',
            mode: ThemeMode.light,
            pureBlack: false,
            customColor: 0,
          ),
          (
            name: '亮色+纯黑开',
            mode: ThemeMode.light,
            pureBlack: true,
            customColor: 0,
          ),
          (
            name: '暗色+纯黑关',
            mode: ThemeMode.dark,
            pureBlack: false,
            customColor: 0,
          ),
          (
            name: '暗色+纯黑开',
            mode: ThemeMode.dark,
            pureBlack: true,
            customColor: 0,
          ),
          (
            name: '自动+纯黑关',
            mode: ThemeMode.system,
            pureBlack: false,
            customColor: 0,
          ),
          (
            name: '自动+纯黑开',
            mode: ThemeMode.system,
            pureBlack: true,
            customColor: 0,
          ),
          (
            name: '暗色+纯黑开(蓝色 seed)',
            mode: ThemeMode.dark,
            pureBlack: true,
            customColor: 12,
          ),
          (
            name: '暗色+纯黑关(蓝色 seed)',
            mode: ThemeMode.dark,
            pureBlack: false,
            customColor: 12,
          ),
        ];

    for (final combo in combos) {
      test(combo.name, () {
        buildThemes(pureBlack: combo.pureBlack, customColor: combo.customColor);
        ThemeUtils.themeMode = combo.mode;

        expect(
          ThemeUtils.darkTheme.colorScheme.surface,
          combo.pureBlack ? Colors.black : isNot(Colors.black),
          reason: '暗色主题是否纯黑只由 Pref.isPureBlackTheme 决定',
        );
        expect(ThemeUtils.darkTheme.brightness, Brightness.dark);
        expect(ThemeUtils.lightTheme.brightness, Brightness.light);
      });
    }
  });

  group('纯黑不影响亮色外观', () {
    test('纯黑开关逐 token 不改变 lightTheme', () {
      buildThemes(pureBlack: false);
      final off = ThemeUtils.lightTheme;
      buildThemes(pureBlack: true);
      final on = ThemeUtils.lightTheme;

      expect(on.colorScheme.surface, isNot(Colors.black));
      expect(on.colorScheme, off.colorScheme);
      expect(on.scaffoldBackgroundColor, off.scaffoldBackgroundColor);
    });
  });

  group('纯黑派生走上游 darkenTheme 口径', () {
    test('surface/canvas/scaffold 压成纯黑，容器按上游比例压暗', () {
      buildThemes(pureBlack: false);
      final off = ThemeUtils.darkTheme;
      buildThemes(pureBlack: true);
      final pure = ThemeUtils.darkTheme;

      expect(pure.colorScheme.surface, Colors.black);
      expect(pure.canvasColor, Colors.black);
      expect(pure.scaffoldBackgroundColor, Colors.black);
      expect(
        pure.colorScheme.surfaceContainer,
        off.colorScheme.surfaceContainer.darken(),
      );
      expect(
        pure.colorScheme.surfaceContainerHigh,
        off.colorScheme.surfaceContainerHigh.darken(),
      );
      expect(
        pure.colorScheme.surfaceContainerHighest,
        off.colorScheme.surfaceContainerHighest.darken(0.4),
      );
      expect(
        pure.cardTheme.color,
        off.colorScheme.surfaceContainer.darken(0.75),
      );
      expect(
        pure.dialogTheme.backgroundColor,
        off.colorScheme.surfaceContainerHighest.darken(0.7),
      );
      // 上游不重算 outline / surfaceContainerLow（旧 darkenTheme 未覆盖）。
      expect(pure.colorScheme.outline, off.colorScheme.outline);
      expect(
        pure.colorScheme.surfaceContainerLow,
        off.colorScheme.surfaceContainerLow,
      );
    });

    test('不同 seed 产出不同的容器色（纯黑不是与主题色无关的灰）', () {
      buildThemes(pureBlack: true, customColor: 0);
      final green = ThemeUtils.darkTheme;
      buildThemes(pureBlack: true, customColor: 12);
      final blue = ThemeUtils.darkTheme;

      expect(green.colorScheme.surface, Colors.black);
      expect(blue.colorScheme.surface, Colors.black);
      expect(
        green.colorScheme.surfaceContainer,
        isNot(blue.colorScheme.surfaceContainer),
        reason: '容器色必须从当前 seed 派生',
      );
    });

    test('纯黑关时暗色主题保持 seed 派生的 surface', () {
      buildThemes(pureBlack: false);
      expect(ThemeUtils.darkTheme.colorScheme.surface, isNot(Colors.black));
      expect(ThemeUtils.darkTheme.scaffoldBackgroundColor, isNot(Colors.black));
    });
  });

  group('可选开关：纯黑主题跟随主题色（pureBlackFrom）', () {
    test('关闭时走上游 darkenTheme，开启后补齐 M3 token 且随 seed 变化', () {
      final base = ThemeUtils.getThemeData(
        colorScheme: const Color(0xFFFB7299)
            .asColorSchemeSeed(.material, .dark),
        isDynamic: false,
      );
      final upstream = ThemeUtils.darkenTheme(base);
      final enhanced = ThemeUtils.pureBlackFrom(base);
      expect(upstream.colorScheme.surface, Colors.black);
      expect(
        enhanced.colorScheme.surfaceContainerLow,
        isNot(upstream.colorScheme.surfaceContainerLow),
      );

      buildThemes(pureBlack: false);
      final plainLow = ThemeUtils.darkTheme.colorScheme.surfaceContainerLow;
      buildThemes(pureBlack: true);
      expect(ThemeUtils.darkTheme.colorScheme.surface, Colors.black);
      expect(
        ThemeUtils.darkTheme.colorScheme.surfaceContainerLow,
        plainLow,
      );

      buildThemes(pureBlack: true, seedDerived: true);
      final scheme = ThemeUtils.darkTheme.colorScheme;
      expect(scheme.surface, Colors.black);
      expect(scheme.surfaceContainerLow, isNot(plainLow));
      expect(scheme.surfaceDim, Colors.black);
      expect(
        scheme.surfaceContainerLow,
        isNot(scheme.surfaceContainerHighest),
        reason: '增强派生必须区分容器层级',
      );
      expect(scheme.surfaceContainerLowest, isNot(scheme.surfaceContainer));
      expect(scheme.surfaceBright, isNot(scheme.surfaceContainerHighest));
    });

    test('不同 seed 产出不同的容器色与分割线色', () {
      buildThemes(pureBlack: true, seedDerived: true, customColor: 0);
      final green = ThemeUtils.darkTheme;
      buildThemes(pureBlack: true, seedDerived: true, customColor: 12);
      final blue = ThemeUtils.darkTheme;

      expect(green.colorScheme.surface, Colors.black);
      expect(blue.colorScheme.surface, Colors.black);
      expect(
        green.colorScheme.surfaceContainer,
        isNot(blue.colorScheme.surfaceContainer),
        reason: '容器色必须从当前 seed 派生',
      );
      expect(
        green.colorScheme.outlineVariant,
        isNot(blue.colorScheme.outlineVariant),
      );
    });

    test('dividerColor 跟随派生 outlineVariant，且与 base 不同', () {
      buildThemes(pureBlack: false);
      final base = ThemeUtils.darkTheme;
      buildThemes(pureBlack: true, seedDerived: true);
      final pure = ThemeUtils.darkTheme;

      expect(
        pure.dividerColor,
        isNot(base.dividerColor),
        reason: 'dividerColor 必须真的重算，而不是沿用 copyWith 前的种子值',
      );
      expect(pure.dividerColor, pure.colorScheme.outlineVariant);
      expect(
        pure.dividerColor,
        isNot(Colors.black),
        reason: '分割线不能和 surface 一起压成不可见的 #000',
      );
    });

    test('增强开关关闭时保持上游 darkenTheme 的 surfaceContainerLow', () {
      buildThemes(pureBlack: false);
      final plainLow = ThemeUtils.darkTheme.colorScheme.surfaceContainerLow;
      buildThemes(pureBlack: true, seedDerived: false);
      expect(ThemeUtils.darkTheme.colorScheme.surfaceContainerLow, plainLow);
      buildThemes(pureBlack: true, seedDerived: true);
      expect(
        ThemeUtils.darkTheme.colorScheme.surfaceContainerLow,
        isNot(plainLow),
      );
    });

    test('pureBlackFrom 兼容入口保留且 surface 恒为黑', () {
      final base = ThemeUtils.getThemeData(
        colorScheme: const Color(0xFFFB7299)
            .asColorSchemeSeed(.material, .dark),
        isDynamic: false,
      );
      expect(ThemeUtils.pureBlackFrom(base).colorScheme.surface, Colors.black);
      expect(
        ThemeUtils.pureBlackFrom(base).dividerColor,
        ThemeUtils.pureBlackFrom(base).colorScheme.outlineVariant,
      );
    });
  });

  test('修复：getThemeData 的亮暗由 colorScheme.brightness 决定', () {
    buildThemes(pureBlack: true, seedDerived: true);
    final lightDerived = ThemeUtils.getThemeData(
      colorScheme: ThemeUtils.lightTheme.colorScheme,
      isDynamic: false,
    );
    expect(lightDerived.brightness, Brightness.light);
    expect(lightDerived.colorScheme.surface, isNot(Colors.black));

    final darkDerived = ThemeUtils.getThemeData(
      colorScheme: ThemeUtils.darkTheme.colorScheme,
      isDynamic: false,
    );
    expect(darkDerived.brightness, Brightness.dark);
    expect(darkDerived.colorScheme.brightness, Brightness.dark);
    expect(darkDerived.colorScheme.surface, Colors.black);
  });

  test('修复：纯黑开关在任何外观下都无条件重建主题（E3 回归）', () {
    final src = File(
      'lib/pages/setting/models/style_settings.dart',
    ).readAsStringSync();
    final start = src.indexOf("title: '纯黑主题'");
    expect(start, isNonNegative, reason: '找不到纯黑主题设置项');
    final end = src.indexOf('\n  ),', start);
    expect(end, greaterThan(start), reason: '找不到纯黑开关项的收尾，切片锚点失效');
    final block = src.substring(start, end);

    final onChangedAt = block.indexOf('onChanged: (value) {');
    final rebuildAt = block.indexOf('Get.updateMyAppTheme()');
    expect(onChangedAt, isNonNegative, reason: '纯黑开关缺少 onChanged');
    expect(rebuildAt, isNonNegative, reason: '纯黑开关必须重建主题');

    String stripComments(String s) => s.replaceAll(RegExp(r'\s*//[^\n]*'), '');
    final beforeRebuild = stripComments(
      block.substring(onChangedAt + 'onChanged: (value) {'.length, rebuildAt),
    ).trim();
    expect(
      beforeRebuild,
      isEmpty,
      reason: '重建必须是 onChanged 的第一句（不得加条件/三元，亮色下也要重建）',
    );
    expect(
      block.contains("SmartDialog.showToast('纯黑主题仅在深色外观下生效')"),
      isTrue,
      reason: '亮色下需要提示「仅在深色外观下生效」',
    );
  });

  group('回前台刷新动态 palette（可注入）', () {
    test('resumed 且动态取色开：重取成功才重建主题', () async {
      var refreshCalls = 0;
      var themeRebuilds = 0;
      await MyApp.onAppLifecycleState(
        AppLifecycleState.resumed,
        isDynamicColor: () => true,
        refreshPalette: () async {
          refreshCalls++;
          return true;
        },
        applyTheme: () => themeRebuilds++,
      );

      expect(refreshCalls, 1, reason: '回前台必须重取 palette（换壁纸后缓存是旧的）');
      expect(themeRebuilds, 1, reason: '取到 palette 后必须重建主题');
    });

    test('非 resumed / 动态取色关 / 重取失败：不重取或不重建', () async {
      var refreshCalls = 0;
      var themeRebuilds = 0;
      Future<void> drive(
        AppLifecycleState state, {
        bool dynamicColor = true,
        bool paletteOk = true,
      }) => MyApp.onAppLifecycleState(
        state,
        isDynamicColor: () => dynamicColor,
        refreshPalette: () async {
          refreshCalls++;
          return paletteOk;
        },
        applyTheme: () => themeRebuilds++,
      );

      await drive(AppLifecycleState.paused);
      expect(refreshCalls, 0, reason: '只有 resumed 才重取');

      await drive(AppLifecycleState.resumed, dynamicColor: false);
      expect(refreshCalls, 0, reason: '动态取色关时不该打平台通道');

      await drive(AppLifecycleState.resumed, paletteOk: false);
      expect(refreshCalls, 1);
      expect(
        themeRebuilds,
        0,
        reason: '取不到 palette（已被置为 dynamicColor=false）不重建主题',
      );
    });

    test('生产接线：resumed observer 走到注入对象', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(
        RegExp(
          r'addObserver\(\s*const _DynamicPaletteLifecycleObserver\(\),?\s*\)',
        ).hasMatch(src),
        isTrue,
        reason: '生命周期 observer 必须真的注册到 WidgetsBinding',
      );
      expect(
        RegExp(
          r'didChangeAppLifecycleState\(AppLifecycleState state\)[\s\S]*?MyApp\.onAppLifecycleState\(',
        ).hasMatch(src),
        isTrue,
        reason: 'observer 必须把状态转交给可单测的刷新入口',
      );
      expect(
        RegExp(
          r'onAppLifecycleState\([\s\S]*?refreshPalette: MyApp\.refreshDynamicPalette,[\s\S]*?applyTheme: Get\.updateMyAppTheme,',
        ).hasMatch(src),
        isTrue,
        reason: '生产路径必须与设置页同一刷新/重建入口',
      );
    });
  });

  testWidgets('纯黑 × 动态取色：二级页 Theme.of 拿到纯黑 surface', (tester) async {
    final dynamicDark = const Color(
      0xFF4285F4,
    ).asColorSchemeSeed(.material, .dark);

    await tester.runAsync(
      () => setting.put(SettingBoxKey.isPureBlackTheme, false),
    );
    final base = ThemeUtils.getThemeData(
      colorScheme: dynamicDark,
      isDynamic: true,
    );
    await tester.runAsync(
      () => setting.put(SettingBoxKey.isPureBlackTheme, true),
    );
    final pureBlack = ThemeUtils.getThemeData(
      colorScheme: dynamicDark,
      isDynamic: true,
    );

    expect(pureBlack.colorScheme.surface, Colors.black);
    expect(pureBlack.brightness, Brightness.dark);

    late Color secondPageSurface;
    await tester.pumpWidget(
      MaterialApp(
        theme: pureBlack,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) {
                  secondPageSurface = Theme.of(context).colorScheme.surface;
                  return const Scaffold();
                },
              ),
            ),
            child: const Text('二级页'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('二级页'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(secondPageSurface, Colors.black);
    expect(
      secondPageSurface,
      isNot(base.colorScheme.surface),
      reason: '二级页必须拿到纯黑派生后的 surface',
    );
  });
}
