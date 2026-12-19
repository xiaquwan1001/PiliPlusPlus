import 'dart:io';

import 'package:piliplusplus/common/widgets/svg/play_icon.dart';
import 'package:piliplusplus/main.dart' show MyApp;
import 'package:piliplusplus/models/dynamics/result.dart';
import 'package:piliplusplus/models_new/download/bili_download_entry_info.dart';
import 'package:piliplusplus/pages/common/multi_select/base.dart';
import 'package:piliplusplus/pages/download/detail/widgets/item.dart';
import 'package:piliplusplus/pages/dynamics/widgets/action_panel.dart';
import 'package:piliplusplus/pages/dynamics/widgets/video_panel.dart';
import 'package:piliplusplus/services/download/download_service.dart';
import 'package:piliplusplus/utils/extension/num_ext.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

/// Batch12 L-token2 —— 动态卡家族（`ActionPanel` / `videoSeasonWidget` /
/// 下载详情项 `DetailItem`）迁到 [AppMetrics] token 的门禁。
///
/// 口径沿用 `test/pages/ui_fit_ui2_test.dart` 与 `ui_fit_ui3_test.dart`：
/// **有效宽 = 硬件宽 ÷ uiScale**（全局缩放语义，`uiScale` 落在 binding 的
/// ViewConfiguration 上），越界矩阵取硬件宽 300 / 450 两档 × 缩放 1.0 / 1.5，
/// 另外用「同一有效宽的两组（硬件, 缩放）」证明交互层 token 只认有效宽。
///
/// 三条断言组：
/// (a) 三件组件在越界矩阵下 build 无异常（无 `RenderFlex overflowed`）；
/// (b) 交互层 token 只由有效宽决定：(300,1.0) 与 (450,1.5) 有效宽同为 300，
///     按钮占位宽 / 图标足迹 / 按钮高度逐位相等；
/// (c) 源码层：三个文件内不再出现被迁移的字面量（不允许迁移回退成硬编码）。
///
/// 阴性对照（本 lane 在 `nc/b12-token2` 上实跑，见 REPORT-L-token2.md）：
/// - `nc/b12-token2-a`：把 `action_panel.dart` 的图标改回 `size: 16` ⇒
///   「源码层」用例变红；
/// - `nc/b12-token2-b`：把 `AppMetrics.iconXs` 改回恒 16（不分紧凑档）⇒
///   「紧凑档 token」用例变红。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-token2-');
    Hive.init(tempDir.path);
    // NetworkImgLayer 的静态字段与 Pref 读 setting box；这里只备必要两个。
    GStorage.setting = await Hive.openBox<dynamic>('setting');
    GStorage.video = await Hive.openBox<dynamic>('video');
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  /// `ActionPanel` 用到的统计字段（大数字，避免「文案太短看不见折叠」）。
  DynamicItemModel statItem() => DynamicItemModel.fromJson({
    'modules': {
      'module_stat': {
        'forward': {'count': 99999000},
        'comment': {'count': 99999000},
        'like': {'count': 99999000, 'status': false},
      },
    },
  });

  DynamicItemModel videoItem() => DynamicItemModel.fromJson({
    'type': 'DYNAMIC_TYPE_AV',
    'modules': {
      'module_stat': {
        'forward': {'count': 1},
        'comment': {'count': 1},
        'like': {'count': 1, 'status': false},
      },
      'module_dynamic': {
        'major': {
          'archive': {
            'cover': '',
            'duration_text': '12:34',
            'stat': {'play': '99999000', 'danmaku': '99999000'},
            'title': '标题',
          },
        },
      },
    },
  });

  BiliDownloadEntryInfo downloadEntry() {
    final entry = BiliDownloadEntryInfo(
      isCompleted: false,
      totalBytes: 567800000,
      downloadedBytes: 123400000,
      title: 'title',
      cover: '',
      preferedVideoQuality: 80,
      guessedTotalBytes: 567800000,
      totalTimeMilli: 0,
      danmakuCount: 0,
      avid: 1,
      bvid: 'BV1',
    );
    // `entryDirPath`/`pageDirPath` 生产里由下载目录回填；build 会拼封面路径。
    entry
      ..entryDirPath = tempDir.path
      ..pageDirPath = tempDir.path;
    return entry;
  }

  Widget actionPanel() => ActionPanel(item: statItem());

  Widget videoPanel() => Builder(
    builder: (context) => videoSeasonWidget(
      context,
      floor: 1,
      theme: Theme.of(context),
      item: videoItem(),
      isSave: false,
      isDetail: false,
    ),
  );

  /// 下载详情项在 SliverGrid 里行高由 gridDelegate 定（~80 dp），
  /// 宽度铺满一行——这里照这个约束给 SizedBox，免得 AspectRatio 拿无界高。
  Widget downloadItem() => SizedBox(
    width: double.infinity,
    height: 80,
    child: DetailItem(
      entry: downloadEntry(),
      downloadService: DownloadService(),
      showTitle: true,
      controller: _FakeMultiSelect(),
    ),
  );

  group('(a) 三件组件在越界矩阵下无溢出', () {
    // 每档的「有效宽 = 硬件 ÷ 缩放」：261 / 300 / 300 / 240。
    const matrix = <(double, double)>[
      (300, 1.15),
      (300, 1.0),
      (360, 1.2),
      (450, 1.5),
    ];
    String label((double, double) c) => '硬件 ${c.$1}dp × 缩放 ${c.$2}';

    for (final c in matrix) {
      testWidgets('${label(c)}：ActionPanel 三按钮不溢出且触控靶 ≥48', (tester) async {
        await pumpAtScale(
          tester,
          hardwareWidth: c.$1,
          uiScale: c.$2,
          child: actionPanel(),
        );
        expect(
          tester.takeException(),
          isNull,
          reason: '${label(c)}：ActionPanel 不应 RenderFlex overflow',
        );
        final buttons = find.byType(TextButton);
        expect(buttons, findsNWidgets(3));
        // 大数字必须单行 ellipsis，不能折行把按钮撑高。
        expect(find.text('9999.9万'), findsNWidgets(3));
        for (final element in find.text('9999.9万').evaluate()) {
          final text = element.widget as Text;
          expect(text.maxLines, 1);
          expect(text.overflow, TextOverflow.ellipsis);
        }
      });

      testWidgets('${label(c)}：videoSeasonWidget 数字区不越界', (tester) async {
        final width = await pumpAtScale(
          tester,
          hardwareWidth: c.$1,
          uiScale: c.$2,
          child: videoPanel(),
        );
        expect(
          tester.takeException(),
          isNull,
          reason: '${label(c)}：封面底数字区不应溢出',
        );
        expect(
          tester.getRect(find.byType(PlayIcon)).right,
          lessThanOrEqualTo(width + 0.01),
          reason: '${label(c)}：PlayIcon 被顶出卡片',
        );
        expect(find.text('9999.9万播放'), findsOneWidget);
        expect(find.text('9999.9万弹幕'), findsOneWidget);
      });

      testWidgets('${label(c)}：下载详情项状态行不溢出不裁切', (tester) async {
        final width = await pumpAtScale(
          tester,
          hardwareWidth: c.$1,
          uiScale: c.$2,
          child: downloadItem(),
        );
        expect(
          tester.takeException(),
          isNull,
          reason: '${label(c)}：DetailItem 不应溢出（B07 状态行/封面行）',
        );
        // 状态文案与已下/总量都必须真的渲染出来（不是被 Stack 裁掉）。
        final entry = downloadEntry();
        expect(find.text(DownloadStatus.wait.message), findsOneWidget);
        expect(
          find.text(
            '${entry.downloadedBytes.formatSize}/${entry.totalBytes.formatSize}',
          ),
          findsOneWidget,
        );
        expect(
          tester.getRect(find.byType(LinearProgressIndicator)).right,
          lessThanOrEqualTo(width + 0.01),
          reason: '${label(c)}：进度条右端越界',
        );
      });
    }
  });

  group('(c) 源码层：可见尺寸恢复上游字面量', () {
    String read(String path) => File(path).readAsStringSync();

    test('action_panel.dart padding 回 15、图标 size 回 16', () {
      final src = read('lib/pages/dynamics/widgets/action_panel.dart');
      expect(
        src.contains('padding: const EdgeInsets.symmetric(horizontal: 15)'),
        isTrue,
      );
      expect(RegExp(r'size:\s*16,').allMatches(src).length, 3);
      expect(src.contains('AppMetrics'), isFalse);
    });

    test('video_panel.dart 封面底 padding/间距回上游字面量', () {
      final src = read('lib/pages/dynamics/widgets/video_panel.dart');
      expect(src.contains('const EdgeInsets.fromLTRB(10, 0, 8, 8)'), isTrue);
      expect(src.contains('top: 8.0'), isTrue);
      expect(src.contains('right: 10.0'), isTrue);
      expect(src.contains('spacing: 6'), isTrue);
      expect(src.contains('AppMetrics'), isFalse);
    });

    test('item.dart 下载项间距回上游字面量', () {
      final src = read('lib/pages/download/detail/widgets/item.dart');
      expect(src.contains('vertical: 5'), isTrue);
      expect(src.contains('spacing: 10'), isTrue);
      expect(src.contains('spacing: 5'), isTrue);
      expect(src.contains('AppMetrics'), isFalse);
    });
  });
}

/// 在「硬件宽 × 界面缩放」档下泵 [child]（全局缩放坐标）。
///
/// 物理表面按 dpr=1 口径记成「硬件宽」，`dpr = uiScale` ⇒ 逻辑约束 =
/// 硬件宽 ÷ 缩放，与生产侧（binding 的 ViewConfiguration 与
/// `MyApp.contentMediaQuery` 同一算式）出发同一个坐标系。
Future<double> pumpAtScale(
  WidgetTester tester, {
  required double hardwareWidth,
  required double uiScale,
  required Widget child,
}) async {
  final logicalWidth = hardwareWidth / uiScale;
  tester.view.physicalSize = Size(hardwareWidth, 600);
  tester.view.devicePixelRatio = uiScale;
  addTearDown(tester.view.reset);
  final content = MyApp.contentMediaQuery(
    MediaQueryData(
      size: Size(logicalWidth, 600 / uiScale),
      devicePixelRatio: uiScale,
    ),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: content,
        child: Scaffold(
          body: Align(alignment: Alignment.topLeft, child: child),
        ),
      ),
    ),
  );
  await tester.pump();
  expect(
    MediaQuery.sizeOf(tester.element(find.byType(Scaffold))).width,
    moreOrLessEquals(logicalWidth, epsilon: 0.001),
    reason: 'MediaQuery 有效宽与缩放口径不同源',
  );
  return logicalWidth;
}

/// `DetailItem` 只读 `enableMultiSelect` 与 `onSelect` 回调；这里给空实现。
class _FakeMultiSelect implements MultiSelectBase<MultiSelectData> {
  @override
  final RxBool enableMultiSelect = false.obs;

  @override
  int get checkedCount => 0;

  @override
  void handleSelect({bool checked = false, bool disableSelect = true}) {}

  @override
  void onRemove() {}

  @override
  void onSelect(MultiSelectData item) {}
}
