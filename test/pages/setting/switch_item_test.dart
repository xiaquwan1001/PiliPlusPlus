import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piliplusplus/pages/setting/widgets/switch_item.dart';
import 'package:piliplusplus/utils/storage.dart';

import '../../utils/fake_box.dart';

/// Batch19 W11 —— `SetSwitchItem` 接入 `Pref` 薄写出口（C7 方案 B）。
///
/// 行为等价：`_setVal` 经 `Pref.readBool`，落盘经 `Pref.write`；其余分支
/// （badCertificateCallback 确认弹窗、onChanged、toast、setState）不动。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBox<dynamic> setting;

  setUpAll(() {
    setting = FakeBox<dynamic>('setting');
    // Pref 的静态箱在首次访问时从 GStorage 取值，必须先注入。
    GStorage.setting = setting;
  });

  setUp(() {
    setting.data.clear();
  });

  testWidgets('点击开关后 box 值翻转', (tester) async {
    setting.data['testSwitch'] = false;

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SetSwitchItem(
            title: '测试开关',
            setKey: 'testSwitch',
            defaultVal: false,
          ),
        ),
      ),
    );
    await tester.pump();

    final sw = tester.widget<Switch>(find.byType(Switch));
    expect(sw.value, isFalse, reason: '夹具自检：初始值应来自 box');

    await tester.tap(find.byType(Switch));
    await tester.pump();

    expect(setting.data['testSwitch'], isTrue);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  testWidgets('缺省键按 defaultVal 初始化，点击后写回取反值', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SetSwitchItem(
            title: '默认开的开关',
            setKey: 'absentKey',
            defaultVal: true,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(setting.data.containsKey('absentKey'), isFalse);

    await tester.tap(find.byType(Switch));
    await tester.pump();

    expect(setting.data['absentKey'], isFalse);
  });

  test('源码自检：switch_item.dart 已走 Pref 出口，无 GStorage.setting 直读直写', () {
    final src = File('lib/pages/setting/widgets/switch_item.dart')
        .readAsStringSync();
    expect(src.trim().length, greaterThan(500), reason: '非空自检');
    expect(src.contains('GStorage.setting.put'), isFalse);
    expect(src.contains('GStorage.setting.get'), isFalse);
    expect(src.contains('Pref.write('), isTrue);
    expect(src.contains('Pref.readBool('), isTrue);
    // 确认分支仍原样保留。
    expect(src.contains('badCertificateCallback'), isTrue);
  });
}
