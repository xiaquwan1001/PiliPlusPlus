import 'dart:io';

import 'package:piliplusplus/main.dart';
import 'package:piliplusplus/utils/device_utils.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/ui_scale.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/fake_box.dart';

/// 全局界面缩放（`uiScale`）的门禁。
///
/// 用户裁定（2026-12-12）：缩放回到**全局**语义（上游原版行为）——布局、字号、
/// 触控靶一起等比缩放，改设置立刻生效、不需要重启，上限已恢复上游 2.0。
///
/// 缩放要落两处且必须同源（`lib/utils/ui_scale.dart`）：
/// 1. binding：`ScaledWidgetsFlutterBinding.scaleFactor` 改 ViewConfiguration
///    （逻辑约束 = 物理 / (dpr × scale)）；
/// 2. MediaQuery：`MediaQueryData.fromView` 读的是**原始** dpr，不会跟随
///    ViewConfiguration，所以 `MyApp.contentMediaQuery` 必须自己除一遍。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - `contentMediaQuery` 不再除 `size`（方案 A 的「只改内容」）：折算组红；
/// - `applyUiScale` 只写通知值、不下发 binding：接线断言组红；
/// - 上限回到 1.5 / 相对上限：clamp 组红。
void main() {
  test('contentMediaQuery：size/padding/viewInsets/viewPadding 除以缩放，dpr 乘回', () {
    const base = MediaQueryData(
      size: Size(300, 700),
      devicePixelRatio: 3.0,
      viewInsets: EdgeInsets.only(bottom: 120),
      padding: EdgeInsets.only(top: 24, bottom: 16),
      viewPadding: EdgeInsets.only(top: 24, bottom: 16),
      systemGestureInsets: EdgeInsets.only(left: 10, right: 10),
    );
    final out = MyApp.contentMediaQuery(
      base,
      scale: 1.5,
      textScaler: const TextScaler.linear(1.1),
    );
    expect(out.size, const Size(200, 700 / 1.5));
    expect(out.padding, const EdgeInsets.only(top: 16, bottom: 16 / 1.5));
    expect(out.viewPadding, out.padding);
    expect(out.viewInsets, const EdgeInsets.only(bottom: 80));
    expect(out.systemGestureInsets, const EdgeInsets.only(left: 20 / 3, right: 20 / 3));
    expect(out.devicePixelRatio, 4.5);
    // textScaler 与缩放正交：字号缩放仍单独生效。
    expect(out.textScaler.scale(10), moreOrLessEquals(11, epsilon: 0.001));
  });

  test('contentMediaQuery：barPadding 已是缩放后坐标，不再除第二次', () {
    const base = MediaQueryData(size: Size(300, 700), devicePixelRatio: 3.0);
    final out = MyApp.contentMediaQuery(
      base,
      scale: 2.0,
      barPadding: const EdgeInsets.only(top: 20),
    );
    expect(out.padding, const EdgeInsets.only(top: 20));
    expect(out.viewPadding, const EdgeInsets.only(top: 20));
    // size 仍按缩放折算（安全区是覆盖值，尺寸不是）。
    expect(out.size, const Size(150, 350));
  });

  test('applyUiScale：clamp 到 [0.5, 2.0] 并写进唯一通知值', () {
    addTearDown(() => uiScaleNotifier.value = 1.0);
    expect(applyUiScale(2.5), 2.0);
    expect(uiScaleNotifier.value, 2.0);
    expect(applyUiScale(0.2), 0.5);
    expect(uiScaleNotifier.value, 0.5);
    expect(applyUiScale(1.3), 1.3);
    expect(uiScaleNotifier.value, 1.3);
  });

  testWidgets('buildContent 监听通知值：改缩放即时重排 MediaQuery（不需重启）', (tester) async {
    // `buildContent` 读 `Pref.defaultTextScale` ⇒ 先注入 Hive 静态箱。
    GStorage.setting = FakeBox<dynamic>('setting');
    uiScaleNotifier.value = 1.0;
    addTearDown(() => uiScaleNotifier.value = 1.0);

    Size? captured;
    Widget host() => MaterialApp(
      home: Builder(
        builder: (outer) => MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 720),
            devicePixelRatio: 3.0,
          ),
          child: Builder(
            builder: (inner) => MyApp.buildContent(
              inner,
              Builder(
                builder: (ctx) {
                  captured = MediaQuery.sizeOf(ctx);
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(host());
    expect(captured, const Size(360, 720), reason: '1.0 倍必须恒等');

    uiScaleNotifier.value = 1.5;
    await tester.pump();
    expect(
      captured!.width,
      moreOrLessEquals(240, epsilon: 0.001),
      reason: '改通知值后 MediaQuery 逻辑宽应立刻变成 360/1.5',
    );
  });

  test('源码层断言：缩放两处接线都在（binding + MediaQuery）', () {
    final uiScaleSrc = File('lib/utils/ui_scale.dart').readAsStringSync();
    expect(
      uiScaleSrc.contains('ScaledWidgetsFlutterBinding'),
      isTrue,
      reason: 'binding 侧必须收到缩放值（否则整棵树不放大）',
    );
    expect(
      uiScaleSrc.contains('uiScaleNotifier.value = scale'),
      isTrue,
      reason: 'MediaQuery 侧的唯一来源是 uiScaleNotifier',
    );

    final mainSrc = File('lib/main.dart').readAsStringSync();
    expect(
      mainSrc.contains('ScaledWidgetsFlutterBinding.ensureInitialized()'),
      isTrue,
      reason: 'main() 必须用缩放 binding，而不是标准 WidgetsFlutterBinding',
    );
    expect(
      mainSrc.contains('initUiScale()'),
      isTrue,
      reason: '启动时必须把存量偏好播到 binding 与 MediaQuery',
    );
    expect(
      RegExp(r'size:\s*base\.size\s*/\s*scale').hasMatch(mainSrc) ||
          RegExp(r'size:\s*base\.size\s*/\s*s').hasMatch(mainSrc),
      isTrue,
      reason: 'contentMediaQuery 必须把 size 除以缩放（MediaQuery 不会自己跟随）',
    );
  });

  test('源码层断言：乘回 uiScale 的补偿点只允许出现在播放器窗口判据', () {
    // MediaQuery 侧已被缩放，但 `MaxScreenSize.isWindowMode` 要的是**真实物理
    // dp**（分屏/窗口模式按设备能力判定），所以这两处必须乘回 uiScale；
    // 其它页面不得再拿缩放做坐标补偿（那会把量纲算成 s²）。
    const allowed = {
      'lib/pages/video/view.dart',
      'lib/pages/live_room/view.dart',
    };
    final pattern = RegExp(r'\*\s*[A-Za-z_.]*uiScale');
    final offenders = <String>[];
    for (final entity in Directory('lib/pages').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (line.startsWith('//')) continue;
        if (pattern.hasMatch(line) && !allowed.contains(entity.path)) {
          offenders.add('${entity.path}:${i + 1}');
        }
      }
    }
    expect(offenders, isEmpty, reason: '缩放补偿点越界：$offenders');

    // 正对照：播放器窗口判据必须保留补偿（删了就退化成「逻辑宽当物理宽」）。
    for (final path in allowed) {
      final src = File(path).readAsStringSync();
      expect(
        pattern.hasMatch(src),
        isTrue,
        reason: '$path 的 MaxScreenSize.isWindowMode 需要真实物理 dp',
      );
    }
  });

  test('DeviceUtils 默认缩放与上下限自洽', () {
    expect(
      DeviceUtils.defaultUiScale,
      inInclusiveRange(
        DeviceUtils.minSupportedUiScale,
        DeviceUtils.fixedMaxUiScale,
      ),
    );
  });
}
