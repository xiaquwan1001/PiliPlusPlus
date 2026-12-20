import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// R-09（9bed608ed）回归门禁：搜索视频页排序条保留上游
/// `SingleChildScrollView(horizontal)` 包裹 `Wrap` 布局。
///
/// 背景：f171822c3 曾把排序条去横滑改为纯 `Wrap`，R-09 已恢复上游横向滚动。
/// 该提交其余面板 Row 溢出修复（`Flexible`/`Expanded`）随 2026-12-17 完整
/// 回退一并撤销，本文件只保留排序条回归断言。
///
/// 阴性对照：去掉 `search_panel/video/view.dart` 的横向滚动 ⇒ 横向滚动断言变红。
void main() {
  String read(String path) => File(path).readAsStringSync();

  /// 取包含 [marker] 的行窗口，避免整文件匹配把别处的保护当成本处保护。
  String windowAround(
    String src,
    String marker, {
    int before = 4,
    int after = 14,
  }) {
    final lines = src.split('\n');
    final idx = lines.indexWhere((line) => line.contains(marker));
    expect(idx, isNonNegative, reason: '未找到标记: $marker');
    final start = (idx - before).clamp(0, lines.length);
    final end = (idx + after + 1).clamp(0, lines.length);
    return lines.sublist(start, end).join('\n');
  }

  group('A-7 搜索视频页排序条保留上游横向滚动 + Wrap', () {
    const file = 'lib/pages/search_panel/video/view.dart';
    final src = read(file);
    final horizontalScroll = RegExp(
      r'scrollDirection:\s*(Axis\.)?horizontal',
    );

    test('排序条为 SingleChildScrollView(horizontal) 包裹 Wrap', () {
      final window = windowAround(
        src,
        'ArchiveFilterType.values',
        before: 8,
        after: 30,
      );
      expect(window.contains('SingleChildScrollView('), isTrue);
      expect(horizontalScroll.hasMatch(window), isTrue);
      expect(window.contains('Wrap('), isTrue);
    });

    test('排序 chip 与筛选入口保留', () {
      expect(src.contains('SearchText('), isTrue);
      expect(src.contains('筛选'), isTrue);
      expect(src.contains('onShowFilterDialog'), isTrue);
    });
  });

  group('阴性对照：检测器能识别横向滚动排序条', () {
    test('横向滚动排序条会被横向滚动检测器命中', () {
      const legacySortHeader = '''
Expanded(
  child: SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Wrap(children: []),
  ),
)
''';
      expect(
        RegExp(
          r'scrollDirection:\s*(Axis\.)?horizontal',
        ).hasMatch(legacySortHeader),
        isTrue,
      );
    });
  });
}
