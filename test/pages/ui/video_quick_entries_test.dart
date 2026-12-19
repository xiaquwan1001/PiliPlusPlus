import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/pages/setting/models/model.dart';
import 'package:piliplusplus/pages/setting/widgets/quick_play_settings.dart';
import 'package:piliplusplus/pages/setting/widgets/switch_item.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';

import '../../utils/fake_box.dart';

/// 2026-12-17-ui-entry-batch2 Lane F —— 视频/播放器页 P0 快捷入口门禁。
///
/// 覆盖：
/// - 播放器「更多设置」第二组开关（观看人数 / 显示视频评论 / 显示番剧评论）
///   复用 `playSettings`/`replySettings` 模型与 `SetSwitchItem`，不手抄；
/// - `PlPlayerController` 不再启动期缓存 `showVideoReply`/`showBangumiReply`，
///   相关键纳入 `livePrefsSettingKeys`；`CommonIntroController.isShowOnlineTotal`
///   现读 Pref 并监听箱子；
/// - 评论区头部给 `defaultShowComment` 就地开关；
/// - 字幕字体粗细行有 `Flexible` 且 sheet 不引入横向滚动。
///
/// 阴性对照：
/// - `selectQuickPlaySettingsFrom` 空 keys / 空 sources ⇒ 空结果，不误选；
/// - 恢复 `late final showVideoReply = Pref.showVideoReply` 或
///   `final bool isShowOnlineTotal = Pref.enableOnlineTotal` ⇒ 源码断言变红；
/// - 去掉字幕字体粗细行的 `Flexible` ⇒ 窗口断言变红。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String read(String path) => File(path).readAsStringSync();

  String windowAround(
    String src,
    String marker, {
    int before = 3,
    int after = 10,
  }) {
    final lines = src.split('\n');
    final idx = lines.indexWhere((line) => line.contains(marker));
    expect(idx, isNonNegative, reason: '未找到标记: $marker');
    final start = (idx - before).clamp(0, lines.length);
    final end = (idx + after + 1).clamp(0, lines.length);
    return lines.sublist(start, end).join('\n');
  }

  setUpAll(() {
    GStorage.setting = FakeBox<dynamic>('setting');
    GStorage.video = FakeBox<dynamic>('video');
    GStorage.localCache = FakeBox<dynamic>('localCache');
  });

  group('纯函数：多 source 快捷选择', () {
    test('第二组键覆盖观看人数 + 视频/番剧评论，默认播放键保持 8 个', () {
      expect(quickPlayExtraSwitchKeys, {
        SettingBoxKey.enableOnlineTotal,
        SettingBoxKey.showVideoReply,
        SettingBoxKey.showBangumiReply,
      });
      expect(quickPlaySwitchKeys, hasLength(8));
      expect(
        quickPlaySwitchKeys,
        contains(SettingBoxKey.showArgueMsg),
      );
      expect(
        quickPlaySwitchKeys,
        isNot(contains(SettingBoxKey.enableOnlineTotal)),
      );
      expect(
        quickPlaySwitchKeys,
        isNot(contains(SettingBoxKey.showVideoReply)),
      );
    });

    test(
      '从 playSettings + replySettings 选出 3 项，复用 SwitchModel/SetSwitchItem',
      () {
        final picked = selectQuickPlaySettingsFrom(
          quickPlayExtraSources,
          switchKeys: quickPlayExtraSwitchKeys,
          popupTitles: const {},
        );

        expect(picked.every((e) => e is SwitchModel), isTrue);
        expect(
          picked.whereType<SwitchModel>().map((e) => e.setKey),
          [
            SettingBoxKey.enableOnlineTotal,
            SettingBoxKey.showVideoReply,
            SettingBoxKey.showBangumiReply,
          ],
        );
        expect(picked.map((e) => e.effectiveTitle), [
          '观看人数',
          '显示视频评论',
          '显示番剧评论',
        ]);
        // 渲染复用既有 SetSwitchItem，不手抄开关控件。
        expect(
          picked.map((e) => e.widget).every((w) => w is SetSwitchItem),
          isTrue,
        );
      },
    );

    test('阴性对照：空 keys 或空 sources ⇒ 空结果', () {
      final noKeys = selectQuickPlaySettingsFrom(
        quickPlayExtraSources,
        switchKeys: const {},
        popupTitles: const {},
      );
      final noSources = selectQuickPlaySettingsFrom(
        const [],
        switchKeys: quickPlayExtraSwitchKeys,
      );
      expect(noKeys, isEmpty);
      expect(noSources, isEmpty);
    });

    test('阴性对照：只给子集 key 时不带出未选中的项', () {
      final picked = selectQuickPlaySettingsFrom(
        quickPlayExtraSources,
        switchKeys: {SettingBoxKey.showBangumiReply},
      );

      expect(picked.map((e) => e.effectiveTitle), ['显示番剧评论']);
      expect(
        picked.whereType<SwitchModel>().map((e) => e.setKey),
        isNot(contains(SettingBoxKey.enableOnlineTotal)),
      );
    });
  });

  group('源码级：播放器「更多设置」入口', () {
    const quickPlayFile = 'lib/pages/setting/widgets/quick_play_settings.dart';
    const sheetsFile = 'lib/pages/video/widgets/header_control_sheets.dart';
    final quickPlaySrc = read(quickPlayFile);
    final sheetsSrc = read(sheetsFile);

    test('QuickPlaySettingsSection 支持多 source 且默认 const 调用仍兼容', () {
      expect(quickPlaySrc, contains('this.sources'));
      expect(quickPlaySrc, contains('sources ?? [playSettings]'));
      expect(
        RegExp(
          r'const QuickPlaySettingsSection\(\s*\{\s*super\.key,\s*this\.sources,\s*this\.switchKeys = quickPlaySwitchKeys,\s*this\.popupTitles = quickPlayPopupTitles,',
          dotAll: true,
        ).hasMatch(quickPlaySrc),
        isTrue,
      );
      expect(quickPlaySrc, contains('selectQuickPlaySettingsFrom'));
      expect(
        quickPlaySrc,
        contains(
          'import \'package:piliplusplus/pages/setting/models/reply_settings.dart\';',
        ),
      );
      // 阴性对照：不在 quick_play_settings 里手抄开关标题或控件。
      expect(quickPlaySrc, isNot(contains('SetSwitchItem(')));
      expect(quickPlaySrc, isNot(contains("title: '显示视频评论'")));
    });

    test('更多设置面板渲染第二组开关，且保留默认 const 分组', () {
      expect(sheetsSrc, contains('const QuickPlaySettingsSection()'));
      expect(sheetsSrc, contains('sources: quickPlayExtraSources'));
      expect(sheetsSrc, contains('switchKeys: quickPlayExtraSwitchKeys'));
      // 三个键常量集中在 quick_play_settings，面板只引用键集合。
      expect(quickPlaySrc, contains('SettingBoxKey.enableOnlineTotal'));
      expect(quickPlaySrc, contains('SettingBoxKey.showVideoReply'));
      expect(quickPlaySrc, contains('SettingBoxKey.showBangumiReply'));
      // R-08 回退：翻转/听视频/后台播放恢复为上游横向滚动 ActionRowLineItem 行。
      final actionRowWindow = windowAround(
        sheetsSrc,
        'scrollDirection: Axis.horizontal',
        before: 2,
        after: 80,
      );
      expect(actionRowWindow, contains('ActionRowLineItem('));
      expect(actionRowWindow, contains('左右翻转'));
      expect(actionRowWindow, contains('后台播放'));
      expect(RegExp(r'SwitchListTile\(').hasMatch(sheetsSrc), isFalse);
    });

    test('A-1 字幕字体粗细行有 Flexible 保护', () {
      final window = windowAround(sheetsSrc, '字体粗细', before: 5, after: 5);
      expect(
        RegExp(
          r'Flexible\s*\(\s*child:\s*Text\(',
          dotAll: true,
        ).hasMatch(window),
        isTrue,
        reason: '字体粗细行仍是裸 Text，大字号/窄屏会溢出',
      );
      expect(window, contains('resetBtn'));
    });
  });

  group('源码级：去启动快照 + livePrefs 监听', () {
    const playerFile = 'lib/plugin/pl_player/controller.dart';
    const introFile = 'lib/pages/common/common_intro_controller.dart';
    final playerSrc = read(playerFile);
    final introSrc = read(introFile);

    test('PlPlayerController 评论开关改 getter，不再 late final 缓存', () {
      for (final key in const ['showVideoReply', 'showBangumiReply']) {
        expect(
          RegExp('late final (bool )?$key\\s*=\\s*Pref\\.').hasMatch(playerSrc),
          isFalse,
          reason: 'controller 仍在启动期缓存 $key',
        );
        expect(
          playerSrc,
          contains('bool get $key => Pref.$key;'),
          reason: '$key 的 getter 不见了',
        );
      }
    });

    test('livePrefsSettingKeys 纳入这三个键', () {
      final block = RegExp(
        r'static const livePrefsSettingKeys = <String>\{(.*?)\};',
        dotAll: true,
      ).firstMatch(playerSrc)?.group(1);
      expect(block, isNotNull, reason: '找不到 livePrefsSettingKeys');
      for (final key in const [
        'enableOnlineTotal',
        'showVideoReply',
        'showBangumiReply',
      ]) {
        expect(
          block,
          contains('SettingBoxKey.$key'),
          reason: '$key 未纳入 livePrefsRevision 监听',
        );
      }
    });

    test('CommonIntroController.isShowOnlineTotal 现读 Pref 并监听设置箱', () {
      expect(
        RegExp(
          r'final bool isShowOnlineTotal = Pref\.enableOnlineTotal;',
        ).hasMatch(introSrc),
        isFalse,
        reason: '仍是 final 启动快照，改开关重进视频才生效',
      );
      expect(
        introSrc,
        contains('bool get isShowOnlineTotal => Pref.enableOnlineTotal;'),
      );
      expect(
        introSrc,
        contains('.watch(key: SettingBoxKey.enableOnlineTotal)'),
        reason: '开关切到开启时须启动计时器/拉取人数',
      );
      expect(introSrc, contains('_onlineTotalSub?.cancel()'));
      expect(introSrc, contains('if (!isShowOnlineTotal)'));
    });

    test('ugc 简介订阅 showArgueMsg 箱变更并在 dispose 取消', () {
      const ugcViewFile = 'lib/pages/video/introduction/ugc/view.dart';
      final ugcViewSrc = read(ugcViewFile);
      expect(
        ugcViewSrc,
        contains('.watch(key: SettingBoxKey.showArgueMsg)'),
        reason: '播放器面板切 showArgueMsg 后当前简介卡不会重建',
      );
      expect(ugcViewSrc, contains('_argueMsgSub?.cancel()'));
      // 阴性对照：只 watch 不取消的合成片段不命中取消断言。
      const leaked = ".watch(key: SettingBoxKey.showArgueMsg).listen((_) {});";
      expect(leaked, isNot(contains('_argueMsgSub?.cancel()')));
    });

    test('视频页评论 controller 首次需要时注册（打开评论后不 LateInitializationError）', () {
      const viewFile = 'lib/pages/video/view.dart';
      final viewSrc = read(viewFile);
      expect(
        RegExp(r'late final VideoReplyController _videoReplyController;')
            .hasMatch(viewSrc),
        isFalse,
      );
      expect(viewSrc, contains('_ensureReplyController()'));
      expect(viewSrc, contains('_videoReplyControllerCache = controller;'));
      expect(viewSrc, contains('VideoReplyController(heroTag: heroTag)'));
    });
  });

  group('源码级：defaultShowComment 评论区就地开关', () {
    const replyViewFile = 'lib/pages/video/reply/view.dart';
    final src = read(replyViewFile);

    test('评论区头部有 Pref.write 开关控件', () {
      expect(
        src,
        contains("import 'package:piliplusplus/utils/storage_key.dart';"),
      );
      expect(
        src,
        contains("import 'package:piliplusplus/utils/storage_pref.dart';"),
      );
      expect(src, contains('SettingBoxKey.defaultShowComment'));
      expect(src, contains('Pref.write('));
      expect(src, contains('默认展示评论区'));
      expect(src, contains('!Pref.defaultShowComment'));
      // 阴性对照：不改回不可点的纯文本标签。
      expect(
        RegExp(r"Text\(\s*'默认展示评论区'\s*\)").hasMatch(src),
        isFalse,
      );
    });
  });
}
