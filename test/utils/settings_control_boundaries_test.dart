import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 设置项「一个概念一条路径」门禁（2026-12-14 简化批次）。
///
/// 背景：UI 设置组越加越多以后，同一件事被拆成两三个控件、或一个页面行为被塞进
/// 「样式」组，用户看不出哪个才是职责所在。本文件把三条不变量钉成源码断言：
/// 1. 分组归属：动态页行为类设置必须在「动态设置」组，不得留在「样式设置」组；
/// 2. 不重叠：同一个 `SettingBoxKey` 在设置页模型里最多只被一个控件引用；
/// 3. 一个概念一个名字：`Pref` 里同一个 key 只能有一个 getter 读出口。
///
/// 阴性对照：
/// - 把 `dyn_settings.dart` 里那 5 项搬回 `style_settings.dart` ⇒ 第 1 组变红；
/// - 在 `style_settings.dart` 再挂一个 `SwitchModel(setKey: hideTopBar)` ⇒ 第 2 组变红；
/// - 重新加回 `static ... get dynamicBadgeType` ⇒ 第 3 组变红。
void main() {
  const modelDir = 'lib/pages/setting/models';

  final modelFiles = Directory(modelDir)
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  String read(String name) => File('$modelDir/$name').readAsStringSync();

  Iterable<Match> keyRefs(String src) =>
      RegExp(r'SettingBoxKey\.(\w+)').allMatches(src);

  group('① 分组归属：动态页设置只在「动态设置」组', () {
    const dynKeys = [
      'dynamicsWaterfallFlow',
      'upPanelPosition',
      'dynamicsShowAllFollowedUp',
      'expandDynLivePanel',
      'dynamicBadgeMode',
    ];

    test('dyn_settings.dart 覆盖全部动态页设置', () {
      final src = read('dyn_settings.dart');
      for (final key in dynKeys) {
        expect(
          keyRefs(src).any((m) => m.group(1) == key),
          isTrue,
          reason: '动态设置组应包含 $key（显示类归本组）',
        );
      }
    });

    test('style_settings.dart 不再接管动态页行为', () {
      final src = read('style_settings.dart');
      for (final key in dynKeys) {
        expect(
          keyRefs(src).any((m) => m.group(1) == key),
          isFalse,
          reason: '$key 属动态页行为，样式组只管全局外观',
        );
      }
      // 用户可见文案也要跟着走，避免「样式」组里出现「动态页…」字样。
      expect(
        RegExp(r"title: '动态页(启用瀑布流|UP主显示位置|显示所有已关注UP主|展开正在直播UP列表)'")
            .hasMatch(src),
        isFalse,
        reason: '动态页标题的控件已迁到动态设置组',
      );
    });
  });

  group('② 不重叠：同一 key 只有一个控件', () {
    test('设置页模型里同一 key 不会被两个组的控件控制', () {
      final owners = <String, Set<String>>{};
      for (final file in modelFiles) {
        final name = file.path.split('/').last;
        for (final m in keyRefs(file.readAsStringSync())) {
          owners.putIfAbsent(m.group(1)!, () => {}).add(name);
        }
      }
      // 2026-12-15：弹窗实现搬到 pages/style_dialogs.dart，仍属设置页控制面，纳入重叠扫描。
      // W7 职责归组后，页面行为弹窗另拆 pages/extra_dialogs.dart，同样纳入。
      for (final dialogPath in [
        'lib/pages/setting/pages/style_dialogs.dart',
        'lib/pages/setting/pages/extra_dialogs.dart',
      ]) {
        final dialogsFile = File(dialogPath);
        expect(
          dialogsFile.existsSync(),
          isTrue,
          reason: '弹窗文件不存在会让本组重叠扫描漏一面: $dialogPath',
        );
        final dialogName = dialogPath.split('/').last;
        for (final m in keyRefs(dialogsFile.readAsStringSync())) {
          owners.putIfAbsent(m.group(1)!, () => {}).add(dialogName);
        }
      }
      final dup = owners.entries.where((e) => e.value.length > 1).toList();
      expect(
        dup,
        isEmpty,
        reason: '同一设置被多个组的控件控制 ⇒ 职责重叠：'
            '${dup.map((e) => '${e.key} → ${e.value.toList()}').join('; ')}',
      );
      // 反假绿：夹具真读到了文件（否则上面是空集误判通过）。
      expect(owners.length, greaterThan(150));
    });

    test('顶/底栏三个 key 由同一个弹窗入口管理', () {
      // 2026-12-15：弹窗实现搬到 pages/style_dialogs.dart（S4 纯搬迁），
      // 条目表仍在 models/style_settings.dart；源码断言需同时覆盖两处。
      final src = read('style_settings.dart');
      final dialogs = File('lib/pages/setting/pages/style_dialogs.dart')
          .readAsStringSync();
      for (final key in ['hideTopBar', 'hideBottomBar', 'barHideType']) {
        expect(
          dialogs.contains('SettingBoxKey.$key'),
          isTrue,
          reason: '$key 必须仍在设置页可控（只是换成一个入口）',
        );
      }
      expect(
        dialogs.contains('Future<void> showBarHideDialog('),
        isTrue,
        reason: '三项必须共用一个入口函数',
      );
      // 并列条目形式（PopupModel / SwitchModel 的裸字符串 title）不得回流；
      // 弹窗里的 SwitchListTile 用的是 `title: const Text(...)`，不在本例判定范围内。
      for (final title in ['顶/底栏收起类型', '首页顶栏收起', '首页底栏收起']) {
        for (final file in [src, dialogs]) {
          expect(
            file.contains("title: '$title'"),
            isFalse,
            reason: '$title 已并入「顶/底栏收起」弹窗，不再作为并列条目出现',
          );
        }
      }
    });
  });

  group('③ 一个概念一个名字：Pref 单读出口', () {
    test('每个 SettingBoxKey 在 storage_pref.dart 里只有一个 getter', () {
      final src = File('lib/utils/storage_pref.dart').readAsStringSync();
      // 按 `static <type> get <name>` 切段，统计每段读了哪些 key。
      final re = RegExp(r'static [^\n]*? get (\w+)');
      final matches = re.allMatches(src).toList();
      final owners = <String, Set<String>>{};
      for (var i = 0; i < matches.length; i++) {
        final start = matches[i].end;
        final end = i + 1 < matches.length ? matches[i + 1].start : src.length;
        final body = src.substring(start, end);
        for (final k in {
          for (final m in RegExp(r'SettingBoxKey\.(\w+)').allMatches(body))
            m.group(1)!,
        }) {
          owners.putIfAbsent(k, () => {}).add(matches[i].group(1)!);
        }
      }
      final dup = owners.entries.where((e) => e.value.length > 1).toList();
      expect(
        dup,
        isEmpty,
        reason: '同一 key 被多个 getter 读 ⇒ 名词漂移：'
            '${dup.map((e) => '${e.key} → ${e.value.toList()}').join('; ')}',
      );
      expect(matches.length, greaterThan(200), reason: '切段失败会让上面这条假绿');
    });

    test('已合并的旧 getter 不得回流', () {
      final src = File('lib/utils/storage_pref.dart').readAsStringSync();
      expect(src.contains('get dynamicBadgeType'), isFalse,
          reason: '动态未读标记只留 dynamicBadgeMode 一个读出口');
      expect(src.contains('get defaultPicQa'), isFalse,
          reason: '图片质量只留 picQuality 一个读出口（defaultPicQa 是同一个 key 的死副本）');
    });
  });
}
