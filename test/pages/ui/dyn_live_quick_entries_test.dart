import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';

import '../../utils/fake_box.dart';

/// 直播间勋章 `autoWearMedal` 回归门禁（保留自 35b05a389 的即时生效改进）。
///
/// 背景：f171822c3 曾在粉丝勋章展示设置对话框里新增 `autoWearMedal`
/// `SwitchListTile`，该就地开关已随 2026-12-17 完整回退移除（该设置仍由
/// 播放设置页 `play_settings.dart` 的 `SwitchModel` 提供入口）。
///
/// 本文件保留：
/// 1. 35b05a389 的 `_LiveMedalMixin` 监听 `autoWearMedal` 并在 `onClose` 取消；
/// 2. 勋章展示设置既有两项开关不被回退误伤；
/// 3. 阴性对照：被回退的 `autoWearMedal` 就地开关不得回流。
void main() {
  String read(String path) => File(path).readAsStringSync();

  final medalMixin = read('lib/pages/fans_medal/medal_setting_mixin.dart');
  final liveMedal = read('lib/pages/live_room/controller_mixin/medal.dart');

  final autoWearWriteRe = RegExp(
    r'Pref\.write\(\s*SettingBoxKey\.autoWearMedal\s*,',
  );

  group('① autoWearMedal 勋章设置（就地开关已回退）', () {
    test('展示设置对话框不再含 autoWearMedal 就地开关', () {
      expect(medalMixin.contains('自动佩戴直播间粉丝牌'), isFalse);
      expect(medalMixin.contains('Pref.autoWearMedal'), isFalse);
      expect(autoWearWriteRe.hasMatch(medalMixin), isFalse);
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

  group('② 阴性对照', () {
    test('只有读没有写的合成片段被写点断言判红', () {
      const readOnly =
          'SwitchListTile(value: Pref.autoWearMedal, onChanged: (_) {}),';
      expect(autoWearWriteRe.hasMatch(readOnly), isFalse);
    });
  });

  group('③ Pref 读写回路（FakeBox）', () {
    setUpAll(() {
      GStorage.setting = FakeBox<dynamic>('setting');
    });

    test('autoWearMedal 默认 false，写 true 后立即读到 true', () async {
      expect(Pref.autoWearMedal, isFalse);
      await Pref.write(SettingBoxKey.autoWearMedal, true);
      expect(Pref.autoWearMedal, isTrue);
    });
  });
}
