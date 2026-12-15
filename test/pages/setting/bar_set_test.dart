import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piliplusplus/models/common/home_tab_type.dart';
import 'package:piliplusplus/pages/setting/pages/bar_set.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import '../../utils/fake_box.dart';

/// P2-1：`bar_set.dart` 的 `initState` 与读侧 `Pref.tabBarSort`/`navBarSort` 同口径。
///
/// 旧实现只把「空 List」当缺省，非空脏列表（如 `[999]`）会让所有项都不勾选
/// ⇒ 用户一打开编辑页看到全不选，保存后把首页标签页清空。
/// 现在统一经 `PrefDecode.indexList` 清洗：null / 非 List / `[]` / 全非法项 ⇒
/// 全选 + 默认顺序；合法非空 List ⇒ 勾选/排序与基线等价。
///
/// 阴性对照：把 `initState` 改回旧实现（仅 `cache == null || cache.isEmpty`
/// 判空 + `cache.contains`），`[999]` 用例会读到全 false 而变红。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBox<dynamic> setting;
  // 取 `HomeTabType` 前 4 项（下标 0..3 连续），与 `indexList(length)` 同域。
  final bars = HomeTabType.values.sublist(0, 4);

  setUpAll(() {
    setting = FakeBox<dynamic>('setting');
    GStorage.setting = setting;
  });

  setUp(() {
    setting.data.clear();
  });

  /// 打开编辑页，返回按界面顺序读到的 4 个勾选项。
  Future<List<({String label, bool value})>> openBarSet(
    WidgetTester tester, {
    required bool present,
    Object? cache,
  }) async {
    if (present) setting.data[SettingBoxKey.tabBarSort] = cache;
    await tester.pumpWidget(
      GetMaterialApp(
        initialRoute: '/',
        getPages: [
          GetPage(name: '/', page: () => const Text('home')),
          GetPage(name: '/barSetting', page: () => const BarSetPage()),
        ],
      ),
    );
    await tester.pump();
    Get.toNamed(
      '/barSetting',
      arguments: {
        'key': SettingBoxKey.tabBarSort,
        'title': '首页标签页',
        'defaultBars': bars,
      },
    );
    // 不空等动画：泵若干帧直到路由与列表完成布局。
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final tiles = tester
        .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
        .toList();
    expect(
      tiles.length,
      4,
      reason: '夹具自检：必须真读到 4 个 CheckboxListTile，避免空集假绿',
    );
    return [
      for (final tile in tiles)
        (
          label: (tile.title! as Text).data!,
          value: tile.value!,
        ),
    ];
  }

  const defaultOrder = ['直播', '推荐', '热门', '分区'];

  testWidgets('cache 缺省（null）⇒ 全选 + 默认顺序', (tester) async {
    final tiles = await openBarSet(tester, present: false);
    expect(tiles.map((e) => e.label), defaultOrder);
    expect(tiles.map((e) => e.value), everyElement(isTrue));
  });

  testWidgets('cache = [] ⇒ 全选 + 默认顺序', (tester) async {
    final tiles = await openBarSet(tester, present: true, cache: []);
    expect(tiles.map((e) => e.label), defaultOrder);
    expect(tiles.map((e) => e.value), everyElement(isTrue));
  });

  testWidgets('cache = [999]（全非法）⇒ 全选 + 默认顺序（P2-1 修复点）', (tester) async {
    final tiles = await openBarSet(tester, present: true, cache: [999]);
    expect(tiles.map((e) => e.label), defaultOrder);
    expect(tiles.map((e) => e.value), everyElement(isTrue));
  });

  testWidgets('cache = [1]（合法单项）⇒ 仅该项勾选且排首', (tester) async {
    final tiles = await openBarSet(tester, present: true, cache: [1]);
    expect(tiles.map((e) => e.label), ['推荐', '直播', '热门', '分区']);
    expect(tiles.map((e) => e.value), [true, false, false, false]);
  });

  testWidgets('cache = [2,0]（乱序）⇒ 按缓存顺序勾选，未勾选项排尾', (tester) async {
    final tiles = await openBarSet(tester, present: true, cache: [2, 0]);
    expect(tiles.map((e) => e.label), ['热门', '直播', '推荐', '分区']);
    expect(tiles.map((e) => e.value), [true, true, false, false]);
  });
}
