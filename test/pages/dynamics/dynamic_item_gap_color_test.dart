import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:piliplusplus/utils/extension/theme_ext.dart';
import 'package:piliplusplus/utils/theme_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 动态条目之间的 8 dp 满宽分隔带**不得**再出现「第二种灰」。
///
/// 现象（2026-12-14 用户截图）：动态页「关注的 UP 主」视频列表里，每个视频卡
/// 下方到下一个作者行之间有一条比页面底更亮的灰白横带。
/// 来源：`DynamicPanel` 末尾那条 `BorderSide(width: 8, color: ...)` 用的是
/// `theme.dividerColor.withValues(alpha: 0.05)`——`dividerColor` 在 M3 下等于
/// `colorScheme.outline`（亮灰），拿它当**背景**叠在页面上就成了一条灰带。
///
/// 现在的口径：分隔带取页面底色（`theme.dynamicItemGapColor` = `surface`），
/// 视觉上只剩留白，几何（满宽 8 dp 带 + 8 dp 内边距）不变。
///
/// 阴性对照：把 `dynamicItemGapColor` 改回 `dividerColor.withValues(alpha: 0.05)`
/// （或换成任何容器系 token），第一条断言立刻变红。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String hex(Color c) =>
      '#${(c.a * 255).round().toRadixString(16).padLeft(2, '0')}'
      '${(c.r * 255).round().toRadixString(16).padLeft(2, '0')}'
      '${(c.g * 255).round().toRadixString(16).padLeft(2, '0')}'
      '${(c.b * 255).round().toRadixString(16).padLeft(2, '0')}';

  ColorScheme schemeFor(Brightness brightness) => ColorScheme.fromSeed(
    seedColor: const Color(0xFFFB7299),
    brightness: brightness,
  );

  for (final brightness in [Brightness.dark, Brightness.light]) {
    final scheme = schemeFor(brightness);
    final theme = ThemeData(colorScheme: scheme);

    test('${brightness.name}：分隔带 == 页面底色（不再造第二种灰）', () {
      final gap = theme.dynamicItemGapColor;
      expect(
        gap,
        scheme.surface,
        reason: '分隔带语义就是页面底色本身：页面底 ${hex(scheme.surface)}，'
            '实取 ${hex(gap)}',
      );

      // 修复前的取值：outline(=dividerColor) 5% 叠在页面上。
      final legacyBand = Color.alphaBlend(
        scheme.outline.withValues(alpha: 0.05),
        scheme.surface,
      );
      // 判别力：旧写法与页面底确实不同（否则这条测试没有意义）。
      expect(
        legacyBand,
        isNot(scheme.surface),
        reason: '阴性对照失效：旧带子与页面底同色，说明夹具取错了 token',
      );
      // 亮暗两档都要求「新值 ≠ 旧值」，防止有人把旧表达式写回 getter 还自称等价。
      expect(
        gap,
        isNot(legacyBand),
        reason: '旧灰带 ${hex(legacyBand)} 必须与新口径 ${hex(gap)} 可区分',
      );
    });

    test('${brightness.name}：嵌套块仍高页面一层（未被这次改动波及）', () {
      expect(theme.nestedBlockColor, scheme.surfaceContainerLow);
      expect(theme.nestedBlockColor, isNot(theme.dynamicItemGapColor));
    });
  }

  test('纯黑派生：分隔带跟随 surface（= #000000，不漂成近黑）', () {
    final pureBlack = ThemeUtils.pureBlackFrom(ThemeData(
      colorScheme: schemeFor(Brightness.dark),
    ));
    expect(pureBlack.dynamicItemGapColor, pureBlack.colorScheme.surface);
    expect(pureBlack.dynamicItemGapColor, Colors.black);
  });

  for (final brightness in [Brightness.dark, Brightness.light]) {
    testWidgets('${brightness.name}：8 dp 带真实渲染取样 == 页面底色', (tester) async {
      final theme = ThemeData(colorScheme: schemeFor(brightness));
      final surface = theme.colorScheme.surface;

      /// 按 `DynamicPanel` 的几何画一条 8 dp 底边带（`BoxDecoration` 的 border
      /// 画在盒子内部，正好覆盖 `Padding(bottom: 8)` 的内边距），读带子中心像素。
      Future<Color> sampleBand(Color bandColor) async {
        final key = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                key: key,
                child: ColoredBox(
                  color: surface,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 20, left: 20),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(width: 8, color: bandColor),
                        ),
                      ),
                      child: const SizedBox(width: 80, height: 40),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final pixel = await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          final row = 20 + 40 - 4; // 带子中心
          final i = (row * image.width + 40) * 4;
          final d = bytes.buffer.asUint8List();
          return Color.fromARGB(d[i + 3], d[i], d[i + 1], d[i + 2]);
        });
        return pixel!;
      }

      final newPixel = await sampleBand(theme.dynamicItemGapColor);
      final oldPixel = await sampleBand(
        theme.dividerColor.withValues(alpha: 0.05),
      );
      expect(
        newPixel.toARGB32(),
        surface.toARGB32(),
        reason: '新带子应融进页面底：${hex(newPixel)} vs ${hex(surface)}',
      );
      expect(
        oldPixel.toARGB32(),
        isNot(surface.toARGB32()),
        reason: '旧带子确实更亮（灰白条带来源）：${hex(oldPixel)}',
      );
    });
  }

  test('源码层：DynamicPanel 分隔带读 dynamicItemGapColor', () {
    final src = File(
      'lib/pages/dynamics/widgets/dynamic_panel.dart',
    ).readAsStringSync();
    expect(src, contains('theme.dynamicItemGapColor'));
    expect(
      RegExp(r'dividerColor\.withValues\(alpha: 0\.05\)').hasMatch(src),
      isFalse,
      reason: '条目分隔带不得退回 dividerColor 半透明叠色',
    );
  });
}
