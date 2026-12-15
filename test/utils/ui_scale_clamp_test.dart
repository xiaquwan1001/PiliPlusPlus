import 'dart:io';
import 'dart:ui' show Size;

import 'package:piliplusplus/utils/device_utils.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// `Pref.uiScale` 读取 clamp 与 `DeviceUtils` 缩放上下限（全局缩放口径）。
///
/// 用户裁定（2026-12-12）：界面缩放回到**全局**（binding 的 ViewConfiguration +
/// MediaQuery 同源折算），上限固定 **1.75**、下限 0.5；高倍率只弹警告、不做
/// 兼容性适配，不再按「有效宽 ≥260 dp」把窄屏卡在 1.15。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - 恢复 `maxUiScaleFor(width)` 相对上限（300 dp ⇒ 1.15）：clamp 组红；
/// - `fixedMaxUiScale` 改回 1.5：上限组红；
/// - `Pref.uiScale` 去掉 clamp：存量越界组红；
/// - 设置页滑块/提示脱钩：上限单一来源组的源码断言红。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Box<dynamic> setting;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-ui-scale-clamp-');
    Hive.init(tempDir.path);
    setting = await Hive.openBox<dynamic>('setting');
    GStorage.setting = setting;
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    // 每个用例前清箱，避免前序用例的存量值污染「未存」用例。
    await setting.clear();
  });

  group('缩放上下限（固定口径，与硬件宽无关）', () {
    test('上限 1.75、下限 0.5', () {
      expect(DeviceUtils.fixedMaxUiScale, 1.75);
      expect(DeviceUtils.minSupportedUiScale, 0.5);
    });

    test('clampUiScale：越界收口、界内透传', () {
      expect(DeviceUtils.clampUiScale(3.0), 1.75);
      expect(DeviceUtils.clampUiScale(1.75), 1.75);
      expect(DeviceUtils.clampUiScale(0.4), 0.5);
      expect(DeviceUtils.clampUiScale(1.15), 1.15);
    });

    test('警告线在可调上限之下（只警告不拦截）', () {
      expect(
        DeviceUtils.warnUiScaleAbove,
        lessThan(DeviceUtils.fixedMaxUiScale),
        reason: '超过警告线的倍率必须仍然可选',
      );
    });
  });

  group('Pref.uiScale 读取 clamp（任意屏宽同一上限）', () {
    void usePhone(WidgetTester tester, {double width = 300}) {
      tester.view.physicalSize = Size(width * 3, 1950);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
    }

    testWidgets('300 dp 屏存 2.0 ⇒ 读 1.75（不再被 260 dp 相对上限卡成 1.15）', (
      tester,
    ) async {
      usePhone(tester);
      await tester.runAsync(() => setting.put(SettingBoxKey.uiScale, 2.0));
      expect(Pref.uiScale, 1.75);
    });

    testWidgets('300 dp 屏存 1.5 ⇒ 读 1.5（窄屏不再收紧）', (tester) async {
      usePhone(tester);
      await tester.runAsync(() => setting.put(SettingBoxKey.uiScale, 1.5));
      expect(Pref.uiScale, 1.5);
    });

    testWidgets('存 0.4 ⇒ 读 0.5（下限收口）', (tester) async {
      usePhone(tester);
      await tester.runAsync(() => setting.put(SettingBoxKey.uiScale, 0.4));
      expect(Pref.uiScale, DeviceUtils.minSupportedUiScale);
    });

    testWidgets('360 dp 屏存 1.6 ⇒ 读 1.6（与屏宽无关）', (tester) async {
      usePhone(tester, width: 360);
      await tester.runAsync(() => setting.put(SettingBoxKey.uiScale, 1.6));
      expect(Pref.uiScale, 1.6);
    });

    testWidgets('未存 ⇒ 读默认值', (tester) async {
      usePhone(tester);
      expect(Pref.uiScale, DeviceUtils.defaultUiScale);
    });
  });

  group('上限单一来源', () {
    test('设置页滑块/副标题引用同一常量', () {
      final src = File('lib/pages/setting/models/style_settings.dart')
          .readAsStringSync();
      expect(
        src.contains('DeviceUtils.fixedMaxUiScale'),
        isTrue,
        reason: '滑块 max 与副标题必须引用 DeviceUtils.fixedMaxUiScale',
      );
      expect(
        src.contains('DeviceUtils.minSupportedUiScale'),
        isTrue,
        reason: '滑块 min 必须引用 DeviceUtils.minSupportedUiScale',
      );
      expect(
        src.contains('DeviceUtils.warnUiScaleAbove'),
        isTrue,
        reason: '高倍率警告必须引用 DeviceUtils.warnUiScaleAbove',
      );
      expect(
        src.contains('maxUiScaleFor'),
        isFalse,
        reason: '按屏宽收紧的相对上限已退役',
      );
      // 缩放必须走「一个数」的出口，不能在设置页直接写 Pref/binding。
      // 2026-12-15：界面缩放弹窗搬到 pages/style_dialogs.dart（S4 纯搬迁）。
      final dialogs = File('lib/pages/setting/pages/style_dialogs.dart')
          .readAsStringSync();
      expect(
        dialogs.contains('applyUiScale'),
        isTrue,
        reason: '设置页必须经 lib/utils/ui_scale.dart 的 applyUiScale 生效',
      );
    });
  });
}
