import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piliplusplus/main.dart';
import 'package:piliplusplus/pages/dynamics_create/view.dart';
import 'package:piliplusplus/utils/date_utils.dart';
import 'package:piliplusplus/utils/storage.dart';

import '../utils/fake_box.dart';

/// Batch12 L-ui4：发布页定时行（A3）的溢出回归（B10/B11/B12 已随回退移除）。
///
/// 用户真机（adb 实测 `wm size` 1440x3168 / Override density 768 ⇒ dpr 4.8
/// ⇒ 硬件逻辑宽 300 dp）。上游按 360 dp 设计的固定宽 Row 在 300 dp 档溢出。
/// 矩阵取 `uiScale ∈ {1.0, 1.15}` × 硬件宽 {300,360}。
///
/// R-04/R-05/R-06/R-07 回退后，MineHeaderActions / EpisodeToolbar /
/// WhisperTopItemsWrap 已删除，对应分组随之移除；本文件保留 A3 定时发布行
/// 的溢出保护（`PublishTimeRow` 的 `Flexible` + 日期 ellipsis）。
///
/// 阴性对照：把 `PublishTimeRow` 的 `Flexible` 去掉 → (300,1.0)/(300,1.15)
/// 档本文件以 RenderFlex overflow 变红。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 生产组件可能读 `Pref`（Hive 静态箱），先注入假箱避免 LateInitializationError。
  late FakeBox<dynamic> settingBox;
  setUpAll(() {
    settingBox = FakeBox<dynamic>('setting');
    GStorage.setting = settingBox;
  });
  setUp(() {
    settingBox.data.clear();
  });

  /// 在「硬件宽 × 界面缩放」档下泵 [child]。
  ///
  /// 全局缩放口径：物理表面按 dpr=1 口径记成硬件宽、`dpr = uiScale` ⇒ 逻辑约束
  /// = **有效宽 = 硬件宽 ÷ uiScale**；MediaQuery 用生产同一个
  /// `MyApp.contentMediaQuery`（与 binding 的 ViewConfiguration 同一算式）。
  Future<void> pumpAtScale(
    WidgetTester tester,
    Widget child, {
    required double hardwareWidth,
    required double uiScale,
    double height = 640,
    TextScaler? textScaler,
  }) async {
    final effectiveWidth = hardwareWidth / uiScale;
    tester.view.physicalSize = Size(hardwareWidth, height);
    tester.view.devicePixelRatio = uiScale;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MyApp.contentMediaQuery(
            MediaQueryData(
              size: Size(effectiveWidth, height / uiScale),
              devicePixelRatio: uiScale,
            ),
            textScaler: textScaler,
          ),
          child: Scaffold(
            body: Align(alignment: Alignment.topLeft, child: child),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  // ---------------------------------------------------------------------------
  // A3 · 发布页「定时发布 + 回复选项/私密」行
  // ---------------------------------------------------------------------------
  group('A3 定时发布行', () {
    final publishTime = DateTime(2026, 12, 12, 18, 30);
    final publishTimeText = DateFormatUtils.longFormatD.format(publishTime);

    /// 右列开关的同宽替身（生产侧是 `PopupMenuButton` + 图标 + 文案，宽度
    /// 由内容决定，实测 ≈=76~108 dp）。
    Widget optionRow(String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(height: 1)),
        const Icon(Icons.keyboard_arrow_right, size: 20),
      ],
    );

    Widget publishRow({DateTime? time}) => PublishTimeRow(
      pubTime: PublishTimeButton(
        publishTime: time,
        enabled: true,
        onPick: () {},
        onClear: () {},
      ),
      replyOption: optionRow('回复选项'),
      privateOption: optionRow('仅自己可见'),
    );

    Future<void> expectFits(
      WidgetTester tester, {
      required double hardwareWidth,
      required double uiScale,
    }) async {
      await pumpAtScale(
        tester,
        publishRow(time: publishTime),
        hardwareWidth: hardwareWidth,
        uiScale: uiScale,
      );
      final effectiveWidth = hardwareWidth / uiScale;
      final scene =
          'A3 (硬件 ${hardwareWidth}dp / uiScale $uiScale，布局宽 '
          '${effectiveWidth.toStringAsFixed(1)}dp)';

      expect(
        tester.takeException(),
        isNull,
        reason: '$scene：不应有 RenderFlex overflow',
      );

      final rowRect = tester.getRect(find.byType(PublishTimeRow));
      expect(
        rowRect.right,
        lessThanOrEqualTo(effectiveWidth + 0.5),
        reason: '$scene：行右边界 ${rowRect.right} 越过有效宽',
      );

      // 日期文本必须兜住：单行 + ellipsis（不是把整颗按钮顶出屏）。
      final label = tester.widget<Text>(find.text(publishTimeText));
      expect(label.maxLines, 1, reason: '$scene：日期应单行');
      expect(
        label.overflow,
        TextOverflow.ellipsis,
        reason: '$scene：日期应 ellipsis',
      );

      // 右列两个开关是功能入口，不能被压没。
      expect(find.text('回复选项'), findsOneWidget, reason: '$scene：回复选项入口必须在');
      expect(find.text('仅自己可见'), findsOneWidget, reason: '$scene：私密开关必须在');
    }

    testWidgets('(300, 1.0) 主要档：不溢出、日期 ellipsis、右列开关在', (tester) async {
      await expectFits(tester, hardwareWidth: 300, uiScale: 1.0);
    });

    testWidgets('(300, 1.15) 主要档（用户真机态）：不溢出、日期 ellipsis', (tester) async {
      await expectFits(tester, hardwareWidth: 300, uiScale: 1.15);
    });

    testWidgets('(360, 1.0) 正对照：不溢出', (tester) async {
      await expectFits(tester, hardwareWidth: 360, uiScale: 1.0);
    });

    testWidgets('(300, 1.15) 未设定时：不溢出、「定时发布」在', (tester) async {
      await pumpAtScale(
        tester,
        publishRow(),
        hardwareWidth: 300,
        uiScale: 1.15,
      );
      expect(tester.takeException(), isNull, reason: '未设定时态不应溢出');
      expect(find.text('定时发布'), findsOneWidget);
    });
  });
}
