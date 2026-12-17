import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';

import '../../utils/fake_box.dart';

/// Lane G —— 动态/专栏详情页 `showDynActionBar` 快捷入口 + 直播间勋章
/// `autoWearMedal` 就地开关。
///
/// 源码级不变量：
/// 1. 动态详情页与专栏页的「更多」菜单都有切换 `showDynActionBar` 的入口，
///    写点走 `Pref.write(SettingBoxKey.showDynActionBar, ...)`；
/// 2. 两页 `_buildBottom()` 直接读 `Pref.showDynActionBar`（不读 controller 的
///    `late final` 启动快照），切换后当前页即时可见；
/// 3. `fans_medal/medal_setting_mixin.dart` 的「展示设置」对话框含
///    `autoWearMedal` 的 `SwitchListTile` 且有写点。
///
/// 阴性对照：
/// - 旧的 `!controller.showDynActionBar` 片段不得再出现在两页源码；
/// - 只有读（`Pref.autoWearMedal`）没有写的合成片段必须被写点断言判红；
/// - 把旧式 controller 快照片段替换回动态页源码，即时可见断言必须判红。
void main() {
  String read(String path) => File(path).readAsStringSync();

  final dynView = read('lib/pages/dynamics_detail/view.dart');
  final articleView = read('lib/pages/article/view.dart');
  final medalMixin = read('lib/pages/fans_medal/medal_setting_mixin.dart');
  final liveMedal = read('lib/pages/live_room/controller_mixin/medal.dart');

  final showDynWriteRe = RegExp(
    r'Pref\.write\(\s*SettingBoxKey\.showDynActionBar\s*,',
  );
  final autoWearWriteRe = RegExp(
    r'Pref\.write\(\s*SettingBoxKey\.autoWearMedal\s*,',
  );
  const prefGuard = 'if (!Pref.showDynActionBar)';
  const controllerGuard = 'if (!controller.showDynActionBar)';

  group('① showDynActionBar 更多菜单入口', () {
    test('动态详情页：更多菜单含切换项，并保留横屏比例调节入口', () {
      expect(dynView.contains('PopupMenuButton'), isTrue);
      expect(dynView.contains('_toggleDynActionBar'), isTrue);
      expect(dynView.contains("Text('展示底部操作栏')"), isTrue);
      expect(showDynWriteRe.hasMatch(dynView), isTrue);
      expect(dynView.contains('ratioWidget(maxWidth)'), isTrue);
    });

    test('专栏页：更多菜单保留原三项并新增切换项', () {
      for (final label in ['分享', '复制链接', '分享至消息', '展示底部操作栏']) {
        expect(
          articleView.contains("Text('$label')"),
          isTrue,
          reason: '专栏页更多菜单缺「$label」',
        );
      }
      expect(articleView.contains('_toggleDynActionBar'), isTrue);
      expect(showDynWriteRe.hasMatch(articleView), isTrue);
    });

    test('两页底部操作栏改读 Pref（当前页即时可见，不读启动快照）', () {
      for (final (name, src) in [
        ('dynamics_detail', dynView),
        ('article', articleView),
      ]) {
        expect(src.contains(prefGuard), isTrue, reason: '$name 未改读 Pref');
        expect(
          src.contains(controllerGuard),
          isFalse,
          reason: '$name 仍读 controller 的 late final 启动快照',
        );
      }
    });
  });

  group('② autoWearMedal 勋章设置就地开关', () {
    test('展示设置对话框新增 autoWearMedal SwitchListTile + 写点', () {
      expect(medalMixin.contains('SwitchListTile'), isTrue);
      expect(medalMixin.contains('value: Pref.autoWearMedal'), isTrue);
      expect(autoWearWriteRe.hasMatch(medalMixin), isTrue);
    });

    test('保留既有两项展示设置开关', () {
      for (final title in [
        '个人空间公开显示佩戴的粉丝勋章',
        '勋章墙公开显示所有的粉丝勋章',
      ]) {
        expect(
          medalMixin.contains(title),
          isTrue,
          reason: '勋章展示设置缺「$title」',
        );
      }
    });

    test('直播间内即时生效：副标题不再要求重进直播间', () {
      expect(medalMixin.contains('当前直播间即时生效'), isTrue);
      expect(medalMixin.contains('重新进入直播间后生效'), isFalse);
    });

    test('_LiveMedalMixin 监听 autoWearMedal 并在 onClose 取消', () {
      expect(
        liveMedal.contains('.watch(key: SettingBoxKey.autoWearMedal)'),
        isTrue,
        reason: '直播间内开 autoWearMedal 未监听设置箱',
      );
      expect(liveMedal.contains('getUserMedal(isInit: true)'), isTrue);
      expect(
        liveMedal.contains('if (isClosed || mid == 0 || ruid == null)'),
        isTrue,
      );
      expect(liveMedal.contains('_autoWearMedalSub?.cancel()'), isTrue);
      // 阴性对照：只在开启时触发，关掉不再自动佩戴。
      expect(liveMedal.contains('if (event.value == true)'), isTrue);
      const noGuard =
          '.watch(key: SettingBoxKey.autoWearMedal).listen((_) {});';
      expect(noGuard.contains('_autoWearMedalSub?.cancel()'), isFalse);
    });
  });

  group('③ 阴性对照', () {
    test('只有读没有写的合成片段被写点断言判红', () {
      const readOnly =
          'SwitchListTile(value: Pref.autoWearMedal, onChanged: (_) {}),';
      expect(autoWearWriteRe.hasMatch(readOnly), isFalse);
      expect(readOnly.contains('加写点占位'), isFalse);
    });

    test('把旧式 controller 快照片段换回源码后，即时可见断言变红', () {
      final legacySrc = dynView.replaceAll(prefGuard, controllerGuard);
      expect(legacySrc.contains(prefGuard), isFalse);
      expect(legacySrc.contains(controllerGuard), isTrue);
    });

    test('未写入口的旧菜单片段不会命中 showDynActionBar 写点断言', () {
      const noEntry = "PopupMenuItem(child: Text('分享')),";
      expect(showDynWriteRe.hasMatch(noEntry), isFalse);
    });
  });

  group('④ Pref 读写回路（FakeBox）', () {
    setUpAll(() {
      GStorage.setting = FakeBox<dynamic>('setting');
    });

    test('showDynActionBar 默认 true，写 false 后立即读到 false', () async {
      expect(Pref.showDynActionBar, isTrue);
      await Pref.write(SettingBoxKey.showDynActionBar, false);
      expect(Pref.showDynActionBar, isFalse);
    });

    test('autoWearMedal 默认 false，写 true 后立即读到 true', () async {
      expect(Pref.autoWearMedal, isFalse);
      await Pref.write(SettingBoxKey.autoWearMedal, true);
      expect(Pref.autoWearMedal, isTrue);
    });
  });
}
