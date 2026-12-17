import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piliplusplus/models/common/enum_with_label.dart';
import 'package:piliplusplus/pages/setting/models/model.dart';
import 'package:piliplusplus/pages/setting/widgets/quick_play_settings.dart';
import 'package:piliplusplus/pages/setting/widgets/switch_item.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';

import '../../utils/fake_box.dart';

enum _DemoEnum implements EnumWithLabel {
  a('甲'),
  b('乙');

  const _DemoEnum(this.label);

  @override
  final String label;
}

/// 纯内存构造的模型样本，不触碰 Hive / GStorage。
List<SettingsModel> _sample() => [
  const SwitchModel(
    title: '播放器设置仅对当前生效',
    setKey: SettingBoxKey.tempPlayerConf,
  ),
  const SwitchModel(
    title: '全屏显示锁定按钮',
    setKey: SettingBoxKey.showFsLockBtn,
  ),
  const SwitchModel(
    title: '全屏显示电池电量',
    setKey: SettingBoxKey.showBatteryLevel,
  ),
  const SwitchModel(
    title: '显示视频警告/争议信息',
    setKey: SettingBoxKey.showArgueMsg,
  ),
  const SwitchModel(
    title: '不在快捷分组里的开关',
    setKey: SettingBoxKey.autoPlayEnable,
  ),
  PopupModel<_DemoEnum>(
    title: '底部进度条展示',
    value: () => _DemoEnum.a,
    items: _DemoEnum.values,
    onSelected: (_, _) {},
  ),
  PopupModel<_DemoEnum>(
    title: '播放顺序',
    value: () => _DemoEnum.b,
    items: _DemoEnum.values,
    onSelected: (_, _) {},
  ),
  PopupModel<_DemoEnum>(
    title: '不在快捷分组里的弹窗',
    value: () => _DemoEnum.a,
    items: _DemoEnum.values,
    onSelected: (_, _) {},
  ),
  NormalModel(
    title: '倍速设置',
    onTap: (_, _) {},
  ),
];

List<String> _titles(List<SettingsModel> models) =>
    models.map((e) => e.effectiveTitle).toList();

void main() {
  test('默认键全部命中：8 个开关 + 1 个弹窗项，按 source 顺序保留', () {
    final picked = selectQuickPlaySettings(
      _sample(),
      switchKeys: quickPlaySwitchKeys,
      popupTitles: quickPlayPopupTitles,
    );

    expect(quickPlaySwitchKeys, hasLength(8));
    expect(quickPlayPopupTitles, {'底部进度条展示'});
    expect(_titles(picked), [
      '播放器设置仅对当前生效',
      '全屏显示锁定按钮',
      '全屏显示电池电量',
      '显示视频警告/争议信息',
      '底部进度条展示',
    ]);
    expect(picked.whereType<SwitchModel>().map((e) => e.setKey), [
      SettingBoxKey.tempPlayerConf,
      SettingBoxKey.showFsLockBtn,
      SettingBoxKey.showBatteryLevel,
      SettingBoxKey.showArgueMsg,
    ]);
  });

  test('未选中的键与类型被丢弃', () {
    final picked = selectQuickPlaySettings(
      _sample(),
      switchKeys: quickPlaySwitchKeys,
      popupTitles: quickPlayPopupTitles,
    );

    final keys = picked.whereType<SwitchModel>().map((e) => e.setKey).toSet();
    expect(keys, isNot(contains(SettingBoxKey.autoPlayEnable)));
    expect(picked.whereType<NormalModel>(), isEmpty);
    expect(_titles(picked), isNot(contains('倍速设置')));
    expect(_titles(picked), isNot(contains('不在快捷分组里的弹窗')));
  });

  test('默认不再命中「播放顺序」；传自定义 popupTitles 可命中', () {
    expect(quickPlayPopupTitles, isNot(contains('播放顺序')));
    final defaultPicked = selectQuickPlaySettings(
      _sample(),
      switchKeys: const {},
      popupTitles: quickPlayPopupTitles,
    );
    expect(_titles(defaultPicked), isNot(contains('播放顺序')));

    final customPicked = selectQuickPlaySettings(
      _sample(),
      switchKeys: const {},
      popupTitles: const {'播放顺序'},
    );
    expect(_titles(customPicked), ['播放顺序']);
  });

  test('阴性对照：空 keys 与空 popupTitles ⇒ 空结果', () {
    final picked = selectQuickPlaySettings(
      _sample(),
      switchKeys: const {},
      popupTitles: const {},
    );

    expect(picked, isEmpty);
  });

  test('阴性对照：只给 switchKeys 时不带出任何 PopupModel', () {
    final picked = selectQuickPlaySettings(
      _sample(),
      switchKeys: {SettingBoxKey.showFsLockBtn},
    );

    expect(picked.whereType<PopupModel>().isEmpty, isTrue);
    expect(_titles(picked), ['全屏显示锁定按钮']);
  });

  test('阴性对照：popupTitles 不匹配任何 title ⇒ 不误留 popup', () {
    final picked = selectQuickPlaySettings(
      _sample(),
      switchKeys: const {},
      popupTitles: const {'不存在的项'},
    );

    expect(picked, isEmpty);
  });

  testWidgets('分组直接渲染 playSettings 的 widget（8 开关 + 1 弹窗项）', (
    tester,
  ) async {
    GStorage.setting = FakeBox<dynamic>('setting');
    GStorage.video = FakeBox<dynamic>('video');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: const [QuickPlaySettingsSection()],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(SetSwitchItem), findsNWidgets(8));
    expect(find.text('播放器设置仅对当前生效'), findsOneWidget);
    expect(find.text('竖屏扩大展示'), findsOneWidget);
    expect(find.text('显示视频警告/争议信息'), findsOneWidget);
    expect(find.text('底部进度条展示'), findsOneWidget);
    // 「播放顺序」在面板里另有专用入口（保留 tempPlayerConf 语义），不重复出。
    expect(find.text('播放顺序'), findsNothing);
    // 未在默认覆盖范围内的项不应出现。
    expect(find.text('自动播放'), findsNothing);
    expect(find.text('倍速设置'), findsNothing);
  });
}
