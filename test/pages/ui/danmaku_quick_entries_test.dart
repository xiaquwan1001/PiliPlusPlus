import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:piliplusplus/plugin/pl_player/controller.dart';
import 'package:piliplusplus/utils/platform_utils.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';

/// 2026-12-17-ui-entry-batch3 Lane I —— 播放器弹幕设置面板就地开关。
///
/// 覆盖：
/// - `showSetDanmaku()` 竖向加入 `mergeDanmaku` / `enableTapDm` 两个开关，
///   复用 `SetSwitchItem` 与 `SettingBoxKey`，保持既有 theme；
/// - R-08 回退后，弹幕面板的「按类型屏蔽/其他」恢复上游横向滚动条目行；
/// - `PlPlayerController` 的去启动缓存（`bool get` 现读 Pref），`enableTapDm`
///   保留 `PlatformUtils.isMobile` 语义，两键纳入 `livePrefsSettingKeys`；
/// - `PlDanmakuController` 合并开关同样改 getter，不再构造期缓存。
///
/// 阴性对照（把实现改回旧写法 → 本文件变红）：
/// - 恢复 `late final mergeDanmaku = Pref.mergeDanmaku;`：源码缓存断言/行为用例变红；
/// - 面板缺 `SettingBoxKey.enableTapDm` 或出现 `scrollDirection: horizontal`：源码断言变红；
/// - 弹幕控制器恢复 `final bool _mergeDanmaku` 字段：源码断言变红。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String read(String path) => File(path).readAsStringSync();

  const headerFile = 'lib/pages/video/widgets/header_mixin.dart';
  const playerFile = 'lib/plugin/pl_player/controller.dart';
  const danmakuFile = 'lib/pages/danmaku/controller.dart';
  const viewFile = 'lib/plugin/pl_player/view/view.dart';

  final headerSrc = read(headerFile);
  final playerSrc = read(playerFile);
  final danmakuSrc = read(danmakuFile);
  final viewSrc = read(viewFile);

  final cachedFieldRe = RegExp(
    r'late final\s+[^;\n]*\b(enableTapDm|mergeDanmaku)\s*=',
  );
  final horizontalScrollRe = RegExp(
    r'scrollDirection:\s*(Axis\.|\.)?horizontal',
  );

  group('源码级：弹幕面板入口', () {
    test('showSetDanmaku 竖向加入 mergeDanmaku/enableTapDm，复用 SetSwitchItem', () {
      expect(headerSrc, contains('void showSetDanmaku('));
      expect(
        headerSrc,
        contains(
          "import 'package:piliplusplus/pages/setting/widgets/switch_item.dart';",
        ),
        reason: '应复用设置页的 SetSwitchItem 而非手抄开关',
      );
      for (final key in const ['mergeDanmaku', 'enableTapDm']) {
        expect(
          RegExp(
            'SetSwitchItem\\([^)]*setKey:\\s*SettingBoxKey\\.$key',
            dotAll: true,
          ).hasMatch(headerSrc),
          isTrue,
          reason: '面板缺少 $key 的 SetSwitchItem 写点',
        );
      }
      expect(
        RegExp(r'if \(PlatformUtils\.isMobile\)\s*\n\s*const SetSwitchItem')
            .hasMatch(headerSrc),
        isTrue,
        reason: 'enableTapDm 仅移动端可点，开关应同样受 isMobile 约束',
      );
    });

    test('面板恢复横滑条目行（「按类型屏蔽/其他」两段），整体仍是竖向 ListView', () {
      expect(
        horizontalScrollRe.allMatches(headerSrc).length,
        2,
        reason: 'R-08 回退：按类型屏蔽与其他两段恢复 SingleChildScrollView 横向滚动',
      );
      expect(
        RegExp(
          r"const Text\('按类型屏蔽'\)[\s\S]{0,200}?SingleChildScrollView\(\s*scrollDirection:\s*\.horizontal[\s\S]{0,200}?child: Row\(",
        ).hasMatch(headerSrc),
        isTrue,
      );
      expect(
        RegExp(
          r"const Text\('其他'\)[\s\S]{0,200}?SingleChildScrollView\(\s*scrollDirection:\s*\.horizontal[\s\S]{0,200}?child: Row\(",
        ).hasMatch(headerSrc),
        isTrue,
      );
      expect(headerSrc, contains('child: ListView('));
      expect(headerSrc, isNot(contains('runSpacing: 8')));
    });
  });

  group('源码级：controller 去启动缓存', () {
    test('enableTapDm/mergeDanmaku 改 getter，保留 isMobile 语义', () {
      expect(
        cachedFieldRe.hasMatch(playerSrc),
        isFalse,
        reason: 'controller 仍在构造期缓存 enableTapDm/mergeDanmaku',
      );
      expect(
        playerSrc,
        contains(
          'bool get enableTapDm => PlatformUtils.isMobile && Pref.enableTapDm;',
        ),
      );
      expect(
        playerSrc,
        contains('bool get mergeDanmaku => Pref.mergeDanmaku;'),
      );
    });

    test('livePrefsSettingKeys 纳入 mergeDanmaku 与 enableTapDm', () {
      final block = RegExp(
        r'static const livePrefsSettingKeys = <String>\{(.*?)\};',
        dotAll: true,
      ).firstMatch(playerSrc)?.group(1);
      expect(block, isNotNull, reason: '找不到 livePrefsSettingKeys');
      for (final key in const ['mergeDanmaku', 'enableTapDm']) {
        expect(
          block,
          contains('SettingBoxKey.$key'),
          reason: '$key 未纳入 livePrefsRevision 监听',
        );
      }
    });

    test('弹幕控制器不再构造期缓存合并开关', () {
      expect(
        RegExp(r'final bool _mergeDanmaku;').hasMatch(danmakuSrc),
        isFalse,
        reason: 'PlDanmakuController 仍缓存 _mergeDanmaku',
      );
      expect(
        danmakuSrc,
        isNot(
          contains(': _mergeDanmaku = _plPlayerController.mergeDanmaku'),
        ),
      );
      expect(
        danmakuSrc,
        contains(
          'bool get _mergeDanmaku => _plPlayerController.mergeDanmaku;',
        ),
      );
    });
  });

  group('源码级：运行中切换 enableTapDm 立即生效', () {
    test('手势识别器不再按 enableTapDm 一次性构造，且始终订阅自适应开关', () {
      expect(
        RegExp(
          r'if \(plPlayerController\.enableTapDm\)\s*\{\s*_tapGestureRecognizer',
        ).hasMatch(viewSrc),
        isFalse,
        reason: '手势识别器仍按 initState 的 enableTapDm 一次性构造',
      );
      expect(
        RegExp(
          r'_danmakuListener = plPlayerController\.enableShowDanmakuAdaptive\.listen',
        ).hasMatch(viewSrc),
        isTrue,
        reason: '_danmakuListener 应始终订阅，否则初始关闭后运行中开启不会响应',
      );
      expect(viewSrc, contains('_danmakuListener?.cancel()'));
    });

    test('心跳回调与自适应回调都走 _syncTapDmRecognizer', () {
      final syncBlock = RegExp(
        r'void _syncTapDmRecognizer\(\) \{(.*?)\n  \}',
        dotAll: true,
      ).firstMatch(viewSrc)?.group(1);
      expect(syncBlock, isNotNull, reason: '缺少 _syncTapDmRecognizer');
      expect(syncBlock, contains('plPlayerController.enableTapDm'));
      expect(
        syncBlock,
        contains('plPlayerController.enableShowDanmakuAdaptive.value'),
      );
      expect(
        RegExp(
          r'_livePrefsListener = plPlayerController\.livePrefsRevision\.listen\([\s\S]*?_syncTapDmRecognizer\(\);[\s\S]*?setState',
        ).hasMatch(viewSrc),
        isTrue,
        reason: 'livePrefsRevision 心跳应同步点击弹幕手势',
      );
      expect(
        RegExp(
          r'_danmakuListener = plPlayerController\.enableShowDanmakuAdaptive\.listen\(\s*\(_\) => _syncTapDmRecognizer\(\)',
        ).hasMatch(viewSrc),
        isTrue,
        reason: '自适应弹幕开关回调应同步手势',
      );
    });
  });

  group('阴性对照', () {
    test('旧式 late final 缓存片段命中缓存断言，当前源码不命中', () {
      for (final legacy in const [
        'late final mergeDanmaku = Pref.mergeDanmaku;',
        'late final enableTapDm = PlatformUtils.isMobile && Pref.enableTapDm;',
      ]) {
        expect(
          cachedFieldRe.hasMatch(legacy),
          isTrue,
          reason: '旧式缓存片段未被断言抓到：$legacy',
        );
      }
      expect(cachedFieldRe.hasMatch(playerSrc), isFalse);
    });

    test('横向滚动片段被否证断言抓到', () {
      const bad = 'ListView(scrollDirection: Axis.horizontal, children: []),';
      expect(horizontalScrollRe.hasMatch(bad), isTrue);
    });

    test('缺写点的面板片段不命中 SetSwitchItem 写点断言', () {
      const noWrite = "Text('合并弹幕'),";
      expect(
        RegExp(
          r'SetSwitchItem\([^)]*setKey:\s*SettingBoxKey\.mergeDanmaku',
          dotAll: true,
        ).hasMatch(noWrite),
        isFalse,
      );
    });

    test('旧式 initState 分支片段命中手势构造断言', () {
      const legacy =
          'if (plPlayerController.enableTapDm) {\n      _tapGestureRecognizer = ImmediateTapGestureRecognizer(';
      expect(
        RegExp(
          r'if \(plPlayerController\.enableTapDm\)\s*\{\s*_tapGestureRecognizer',
        ).hasMatch(legacy),
        isTrue,
      );
    });

    test('旧式字段缓存片段命中弹幕控制器断言', () {
      const legacy =
          'final bool _mergeDanmaku;\nPlDanmakuController() : _mergeDanmaku = _plPlayerController.mergeDanmaku;';
      expect(RegExp(r'final bool _mergeDanmaku;').hasMatch(legacy), isTrue);
      expect(
        legacy.contains(': _mergeDanmaku = _plPlayerController.mergeDanmaku'),
        isTrue,
      );
    });
  });

  group('行为：写箱后 controller 字段与版本号即时生效', () {
    late Directory tempDir;
    late PlPlayerController player;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('piliplus-dm-quick-');
      Hive.init(tempDir.path);
      GStorage.setting = await Hive.openBox('setting');
      GStorage.video = await Hive.openBox('video');
      GStorage.localCache = await Hive.openBox('localCache');
      player = PlPlayerController.getInstance();
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    test('mergeDanmaku 默认 false，写箱后现读并触发 livePrefsRevision', () async {
      expect(player.mergeDanmaku, isFalse);
      final before = player.livePrefsRevision.value;
      await GStorage.setting.put(SettingBoxKey.mergeDanmaku, true);
      await pumpEventQueue();
      expect(player.mergeDanmaku, isTrue);
      expect(player.livePrefsRevision.value, greaterThan(before));
      await GStorage.setting.put(SettingBoxKey.mergeDanmaku, false);
      expect(player.mergeDanmaku, isFalse);
    });

    test('enableTapDm 现读 Pref 且保留 PlatformUtils.isMobile 语义', () async {
      await GStorage.setting.put(SettingBoxKey.enableTapDm, false);
      expect(player.enableTapDm, isFalse);

      await GStorage.setting.put(SettingBoxKey.enableTapDm, true);
      expect(player.enableTapDm, PlatformUtils.isMobile);

      final before = player.livePrefsRevision.value;
      await GStorage.setting.put(SettingBoxKey.enableTapDm, false);
      await pumpEventQueue();
      expect(player.livePrefsRevision.value, greaterThan(before));
      expect(player.enableTapDm, isFalse);
    });
  });
}
