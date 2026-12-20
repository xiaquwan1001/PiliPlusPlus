import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/pages/setting/widgets/quick_play_settings.dart';
import 'package:piliplusplus/utils/storage_key.dart';

/// 视频/播放器页回归门禁（f171822c3 完整回退后保留 35b05a389/96cfd35ff/R-08
/// 等后续提交的独立改进）。
///
/// 覆盖：
/// - `quickPlaySwitchKeys` 保持 8 键且含 `showArgueMsg`（35b05a389），不含被回退
///   的 `enableOnlineTotal`/`showVideoReply`/`showBangumiReply`；
/// - 播放器「更多设置」面板恢复 R-08 上游横向滚动 ActionRowLineItem，且不再渲染
///   f171822c3 的第二组「评论与观看人数」开关；
/// - 字幕字体粗细行保留 35b05a389 的 `maxLines: 1`/`overflow: ellipsis`，并保留
///   f171822c3 的 `Flexible` 溢出保护；
/// - `livePrefsSettingKeys` 保留 96cfd35ff 新增 `mergeDanmaku`/`enableTapDm`，
///   不含被回退三键；
/// - `CommonIntroController.isShowOnlineTotal` 恢复启动快照且无残留 watch 订阅；
/// - ugc 简介订阅 `showArgueMsg` 箱变更并在 dispose 取消（35b05a389 保留）；
/// - 视频页评论 controller 恢复 `late final` 启动注册（懒注册已随回退移除）；
/// - 评论区头部保留 96cfd35ff 关键词搜索 `IconButton`，不再有 `defaultShowComment`
///   就地开关；排序行保留 `Expanded(Text)` + ellipsis 溢出保护；
/// - 专栏/动态详情「更多」菜单里的 `showDynActionBar` 入口已随回退移除。
void main() {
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

  group('快捷播放设置键集合', () {
    test('默认播放键保持 8 个：含 showArgueMsg，不含被回退三键', () {
      expect(quickPlaySwitchKeys, hasLength(8));
      expect(quickPlaySwitchKeys, contains(SettingBoxKey.showArgueMsg));
      expect(
        quickPlaySwitchKeys,
        isNot(contains(SettingBoxKey.enableOnlineTotal)),
      );
      expect(
        quickPlaySwitchKeys,
        isNot(contains(SettingBoxKey.showVideoReply)),
      );
      expect(
        quickPlaySwitchKeys,
        isNot(contains(SettingBoxKey.showBangumiReply)),
      );
    });
  });

  group('源码级：播放器「更多设置」入口', () {
    const quickPlayFile = 'lib/pages/setting/widgets/quick_play_settings.dart';
    const sheetsFile = 'lib/pages/video/widgets/header_control_sheets.dart';
    final quickPlaySrc = read(quickPlayFile);
    final sheetsSrc = read(sheetsFile);

    test('更多设置面板保留默认 const 分组，不再渲染「评论与观看人数」第二组', () {
      expect(sheetsSrc, contains('const QuickPlaySettingsSection()'));
      expect(sheetsSrc, isNot(contains('评论与观看人数')));
      expect(sheetsSrc, isNot(contains('quickPlayExtraSources')));
      expect(sheetsSrc, isNot(contains('quickPlayExtraSwitchKeys')));
      expect(quickPlaySrc, isNot(contains('quickPlayExtraSwitchKeys')));
      expect(quickPlaySrc, isNot(contains('selectQuickPlaySettingsFrom')));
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

    test('字幕字体粗细行保留 Flexible + maxLines/overflow 溢出保护', () {
      final window = windowAround(sheetsSrc, '字体粗细', before: 6, after: 6);
      expect(
        RegExp(
          r'Flexible\s*\(\s*child:\s*Text\(',
          dotAll: true,
        ).hasMatch(window),
        isTrue,
        reason: '字体粗细行缺 Flexible，大字号/窄屏会溢出',
      );
      expect(window, contains('maxLines: 1'));
      expect(window, contains('overflow: TextOverflow.ellipsis'));
      expect(window, contains('resetBtn'));
    });
  });

  group('源码级：livePrefs 监听与启动快照', () {
    const playerFile = 'lib/plugin/pl_player/controller.dart';
    const introFile = 'lib/pages/common/common_intro_controller.dart';
    final playerSrc = read(playerFile);
    final introSrc = read(introFile);

    test('livePrefsSettingKeys 保留 mergeDanmaku/enableTapDm，不含被回退三键', () {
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
      for (final key in const [
        'enableOnlineTotal',
        'showVideoReply',
        'showBangumiReply',
      ]) {
        expect(
          block,
          isNot(contains('SettingBoxKey.$key')),
          reason: '$key 属已回退的 f171822c3 快捷开关',
        );
      }
    });

    test('CommonIntroController 恢复启动快照且无残留 watch 订阅', () {
      expect(
        introSrc,
        contains('final bool isShowOnlineTotal = Pref.enableOnlineTotal;'),
      );
      expect(
        introSrc,
        isNot(
          contains('bool get isShowOnlineTotal => Pref.enableOnlineTotal;'),
        ),
      );
      expect(
        introSrc,
        isNot(contains('.watch(key: SettingBoxKey.enableOnlineTotal)')),
      );
      expect(introSrc, isNot(contains('_onlineTotalSub')));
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

    test('视频页评论 controller 恢复 late final 注册，无懒注册残留', () {
      const viewFile = 'lib/pages/video/view.dart';
      final viewSrc = read(viewFile);
      expect(
        RegExp(r'late final VideoReplyController _videoReplyController;')
            .hasMatch(viewSrc),
        isTrue,
        reason: 'f171822c3 的懒注册已随回退移除',
      );
      expect(viewSrc, isNot(contains('_ensureReplyController')));
      expect(viewSrc, isNot(contains('_videoReplyControllerCache')));
      expect(viewSrc, contains('VideoReplyController(heroTag: heroTag)'));
    });
  });

  group('源码级：评论区头部', () {
    const replyViewFile = 'lib/pages/video/reply/view.dart';
    final replySrc = read(replyViewFile);

    test('保留 96cfd35ff 关键词搜索 IconButton，无 defaultShowComment 就地开关', () {
      expect(replySrc, contains('评论区搜索关键词'));
      expect(
        replySrc,
        contains("import 'package:piliplusplus/utils/storage_key.dart';"),
      );
      expect(
        replySrc,
        contains("import 'package:piliplusplus/utils/storage_pref.dart';"),
      );
      expect(replySrc, isNot(contains('defaultShowComment')));
      expect(replySrc, isNot(contains('默认展示评论区')));
    });

    test('排序行恢复 Expanded(Text) + ellipsis 溢出保护，不含 Spacer', () {
      final window = windowAround(
        replySrc,
        'sortType.desc',
        before: 8,
        after: 10,
      );
      expect(
        RegExp(
          r'Expanded\s*\(\s*child:\s*Text\(\s*sortType\.desc,',
          dotAll: true,
        ).hasMatch(window),
        isTrue,
        reason: '排序名仍是裸 Text，长排序名/大字号会溢出',
      );
      expect(window, contains('maxLines: 1'));
      expect(window, contains('overflow: .ellipsis'));
      expect(window, isNot(contains('Spacer')));
    });
  });

  group('阴性对照：已回退的 B 类入口不得回流', () {
    const articleView = 'lib/pages/article/view.dart';
    const detailView = 'lib/pages/dynamics_detail/view.dart';
    final articleSrc = read(articleView);
    final detailSrc = read(detailView);
    final quickPlaySrc = read(
      'lib/pages/setting/widgets/quick_play_settings.dart',
    );

    test('专栏/动态详情不再有底部操作栏「更多」菜单入口', () {
      for (final (name, src) in [
        ('article', articleSrc),
        ('dynamics_detail', detailSrc),
      ]) {
        expect(src, isNot(contains('_toggleDynActionBar')), reason: name);
        expect(src, isNot(contains('展示底部操作栏')), reason: name);
      }
      expect(articleSrc, isNot(contains('SettingBoxKey.showDynActionBar')));
      expect(detailSrc, isNot(contains('SettingBoxKey.showDynActionBar')));
    });

    test('动态详情竖屏 AppBar 无额外 ⋮ 菜单', () {
      final appBarWindow = windowAround(
        detailSrc,
        'actions: isPortrait',
        before: 2,
        after: 8,
      );
      expect(appBarWindow, isNot(contains('PopupMenuButton')));
      expect(detailSrc, isNot(contains('Icons.more_vert')));
    });

    test(
      'quick_play_settings 不含 quickPlayExtra/selectQuickPlaySettingsFrom',
      () {
        expect(quickPlaySrc, isNot(contains('quickPlayExtra')));
        expect(quickPlaySrc, isNot(contains('selectQuickPlaySettingsFrom')));
      },
    );
  });
}
