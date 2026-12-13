import 'package:piliplusplus/main.dart' show MyApp;
import 'package:piliplusplus/utils/compact_layout.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fake_box.dart';

/// Batch11 M2：`isCompactLayout` 现在先读 `Pref.compactMode`（三态强制档），
/// 所以测试进程必须先注入假箱，再走自动档判定（箱内无 key ⇒ null ⇒ 自动）。

/// 紧凑布局判据（Batch10 L-scale）：**有效宽** < 320 dp 走紧凑档。
///
/// 全局缩放语义下「有效宽」= 硬件逻辑宽 ÷ uiScale（`MyApp.contentMediaQuery`
/// 与 binding 的 ViewConfiguration 同一算式），所以缩放越大、档位越紧：
/// 300 dp × 1.15 ⇒ 261 dp（紧凑）、300 dp × 1.0 ⇒ 300 dp（紧凑）、
/// 360 dp × 1.0 ⇒ 360 dp（正常）；边界 320 取 `<`（320 本身算正常档）。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - `isCompactLayout` 改成 `width < 0`（永不紧凑）：前两组「300 ⇒ true」红。
void main() {
  setUpAll(() {
    // Pref 静态箱首次访问时从 GStorage 取值；不注入会在读 compactMode 时炸。
    GStorage.setting = FakeBox<dynamic>('setting');
    GStorage.video = FakeBox<dynamic>('video');
    GStorage.localCache = FakeBox<dynamic>('localCache');
  });

  // 在 widget 树里读一次 isCompactLayout，覆盖真实 MediaQuery 读取路径。
  Future<bool> readIsCompact(WidgetTester tester, MediaQueryData scaled) async {
    late bool result;
    await tester.pumpWidget(
      MediaQuery(
        data: scaled,
        child: Builder(
          builder: (context) {
            result = isCompactLayout(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    return result;
  }

  group('compact 边界（有效宽 = 硬件宽 ÷ uiScale）', () {
    testWidgets('硬件 300 dp × 1.15 ⇒ 有效宽 261 dp ⇒ 紧凑', (tester) async {
      const base = MediaQueryData(size: Size(300, 700));
      final content = MyApp.contentMediaQuery(base, scale: 1.15);
      expect(content.size.width, moreOrLessEquals(300 / 1.15, epsilon: 0.001));
      expect(await readIsCompact(tester, content), isTrue);
    });

    testWidgets('硬件 300 dp × 1.0 ⇒ 有效宽 300 dp ⇒ 紧凑', (tester) async {
      const base = MediaQueryData(size: Size(300, 700));
      final content = MyApp.contentMediaQuery(base);
      expect(content.size.width, 300);
      expect(await readIsCompact(tester, content), isTrue);
    });

    testWidgets('硬件 450 dp × 1.5 ⇒ 有效宽 300 dp ⇒ 紧凑（只认有效宽）', (tester) async {
      const base = MediaQueryData(size: Size(450, 700));
      final content = MyApp.contentMediaQuery(base, scale: 1.5);
      expect(content.size.width, 300);
      expect(await readIsCompact(tester, content), isTrue);
    });

    testWidgets('有效宽 320 dp ⇒ 正常档（边界取 <）', (tester) async {
      const base = MediaQueryData(size: Size(320, 700));
      final content = MyApp.contentMediaQuery(base);
      expect(content.size.width, compactWidthThreshold);
      expect(await readIsCompact(tester, content), isFalse);
    });

    testWidgets('硬件 360 dp × 1.0 ⇒ 有效宽 360 dp ⇒ 正常档', (tester) async {
      const base = MediaQueryData(size: Size(360, 800));
      final content = MyApp.contentMediaQuery(base);
      expect(content.size.width, 360);
      expect(await readIsCompact(tester, content), isFalse);
    });

    testWidgets('硬件 360 dp × 1.75 ⇒ 有效宽 ≈205.7 dp ⇒ 紧凑（上限档也必须紧凑）', (
      tester,
    ) async {
      const base = MediaQueryData(size: Size(360, 800));
      final content = MyApp.contentMediaQuery(base, scale: 1.75);
      expect(content.size.width, moreOrLessEquals(360 / 1.75, epsilon: 0.001));
      expect(await readIsCompact(tester, content), isTrue);
    });

    test('compactWidthThreshold 常量即矩阵口径值', () {
      expect(compactWidthThreshold, 320.0);
    });
  });
}
