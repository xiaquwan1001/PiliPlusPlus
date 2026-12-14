import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:piliplusplus/utils/extension/theme_ext.dart';
import 'package:piliplusplus/utils/theme_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 动态条目之间的 8 dp 满宽分隔带**必须与页面底色可区分**。
///
/// 口径（用户 2026-12-14 裁定）：「关注的 UP 主」动态列表里，每条动态之间要有
/// 一条颜色不同的分隔线。同日早些时候曾把这条带子改成页面底色（`surface`）来
/// 消掉灰白横条，结果分割也一起消失了，故回退：带子取
/// `dynamicItemGapColor`（= `dividerColor.withValues(alpha: 0.05)`，M3 下
/// `dividerColor = outline`），比页面底淡一档但仍可辨。
///
/// 阴性对照：把 getter 改回 `colorScheme.surface`（或任何与底色逐位相同的值），
/// 本文件每一条断言都会变红——这正是这次要防的「没有分割」。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String hex(Color c) =>
      '#${(c.a * 255).round().toRadixString(16).padLeft(2, '0')}'
      '${(c.r * 255).round().toRadixString(16).padLeft(2, '0')}'
      '${(c.g * 255).round().toRadixString(16).padLeft(2, '0')}'
      '${(c.b * 255).round().toRadixString(16).padLeft(2, '0')}';

  /// 两色在渲染上是否可辨：最大单通道差 >= 4（1/255 以内属于「看不出」）。
  bool distinguishable(Color a, Color b) {
    final da = (a.r * 255).round(), db = (b.r * 255).round();
    final ga = (a.g * 255).round(), gb = (b.g * 255).round();
    final ba = (a.b * 255).round(), bb = (b.b * 255).round();
    final d = [
      (da - db).abs(),
      (ga - gb).abs(),
      (ba - bb).abs(),
    ].reduce((x, y) => x > y ? x : y);
    return d >= 4;
  }

  ColorScheme schemeFor(Brightness brightness) => ColorScheme.fromSeed(
    seedColor: const Color(0xFFFB7299),
    brightness: brightness,
  );

  for (final brightness in [Brightness.dark, Brightness.light]) {
    final scheme = schemeFor(brightness);
    final theme = ThemeData(colorScheme: scheme);

    test('${brightness.name}：分隔带与页面底色不同（分割看得见）', () {
      final gap = theme.dynamicItemGapColor;
      // 带子是半透明叠色，真正的观感 = 它叠在页面底上的合成结果。
      final rendered = Color.alphaBlend(gap, scheme.surface);
      expect(
        rendered,
        isNot(scheme.surface),
        reason: '分隔带不得等于页面底 ${hex(scheme.surface)}——否则条目之间没有分割',
      );
      expect(
        distinguishable(rendered, scheme.surface),
        isTrue,
        reason: '页面底 ${hex(scheme.surface)} / 分隔带 ${hex(rendered)} 差值 < 4，'
            '渲染上等于没有分隔线',
      );
      // 口径就是「dividerColor 5% 叠在页面底」，几何/淡度不另开口径。
      expect(
        rendered,
        Color.alphaBlend(scheme.outline.withValues(alpha: 0.05), scheme.surface),
        reason: '分隔带口径 = dividerColor(outline) 5% 叠页面底',
      );
    });

    test('${brightness.name}：嵌套块仍高页面一层（未被这次改动波及）', () {
      expect(theme.nestedBlockColor, scheme.surfaceContainerLow);
    });
  }

  test('纯黑派生：分隔带与 #000000 仍可辨', () {
    final pureBlack = ThemeUtils.pureBlackFrom(
      ThemeData(colorScheme: schemeFor(Brightness.dark)),
    );
    final gap = pureBlack.dynamicItemGapColor;
    expect(pureBlack.colorScheme.surface, Colors.black);
    expect(
      distinguishable(gap, Colors.black),
      isTrue,
      reason: '纯黑主题下分隔带 ${hex(gap)} 与底 #000000 差值 < 4，分割丢失',
    );
  });

  for (final brightness in [Brightness.dark, Brightness.light]) {
    testWidgets('${brightness.name}：8 dp 带真实渲染取样 != 页面底', (tester) async {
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

      final bandPixel = await sampleBand(theme.dynamicItemGapColor);
      expect(
        bandPixel.toARGB32(),
        isNot(surface.toARGB32()),
        reason: '渲染出的带子 ${hex(bandPixel)} 跟页面底 ${hex(surface)} 一模一样，'
            '等于没有分隔线',
      );
      expect(
        distinguishable(bandPixel, surface),
        isTrue,
        reason: '带子 ${hex(bandPixel)} vs 底色 ${hex(surface)} 差值 < 4',
      );
      // 判别力自证：夹具本身取到了带子（不是取错行读到底色）。
      expect(
        bandPixel.toARGB32(),
        isNot(Colors.transparent.toARGB32()),
        reason: '取样点读成透明，说明夹具坐标错了',
      );
    });
  }

  test('源码层：DynamicPanel 分隔带读 dynamicItemGapColor', () {
    final src = File(
      'lib/pages/dynamics/widgets/dynamic_panel.dart',
    ).readAsStringSync();
    expect(src, contains('theme.dynamicItemGapColor'));
    expect(
      RegExp(r'color:\s*theme\.colorScheme\.surface').hasMatch(src),
      isFalse,
      reason: '条目分隔带不得直接取页面底色（会把分割抹掉）',
    );
  });
}
