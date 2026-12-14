import 'package:piliplusplus/utils/extension/theme_ext.dart';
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
  String hex(Color c) =>
      '#${(c.a * 255).round().toRadixString(16).padLeft(2, '0')}'
      '${(c.r * 255).round().toRadixString(16).padLeft(2, '0')}'
      '${(c.g * 255).round().toRadixString(16).padLeft(2, '0')}'
      '${(c.b * 255).round().toRadixString(16).padLeft(2, '0')}';

  for (final brightness in [Brightness.dark, Brightness.light]) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFFB7299),
      brightness: brightness,
    );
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
}
