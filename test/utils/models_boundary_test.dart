import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/models_new/fav/fav_article/item.dart';
import 'package:piliplusplus/models_new/reply/control.dart'
    show ReplyInputControl;
import 'package:piliplusplus/models_new/reply/reply_control.dart'
    show ReplyControl;
import 'package:piliplusplus/models_new/space/space_opus/item.dart';
import 'package:piliplusplus/models_new/space/space_opus/stat.dart' show Stat;

/// A1-F8 模型双轨边界门禁（2026-12-16 R5）。
///
/// 用户口径：`lib/models` 与 `lib/models_new` **不合并目录**，只加边界门禁 +
/// 同名止血。本文件把三条边界钉成源码断言（扫描真实目录，非关键字占位）：
/// 1. `lib/models/` 除 `common/` 外不得新增文件（legacy 响应模型冻结，只减不增）；
/// 2. `lib/models_new/` 不得新增对 legacy `lib/models/` 的 import（冻结现有 39 个）；
/// 3. 不得新增跨目录同名顶层类：`models_new` 内部 21 组（`ReplyControl` 已改名止血）、
///    `models`↔`models_new` 9 组（`Stat` 已合并为 1 个文件）冻结白名单，只减不增。
///
/// 阴性对照（改回旧实现 / 新增违规 → 本文件变红）：
/// - 在 `lib/models/` 下新建任意非 `common/` 的 `.dart` ⇒ 第 1 组变红；
/// - 在任意 `models_new` 文件加 `import 'package:piliplusplus/models/...'` ⇒ 第 2 组变红；
/// - 在 `models_new` 新目录再放一个 `class Stat` / 把 `ReplyControl` 名加回
///   `reply/control.dart` ⇒ 第 3 组变红；
/// - 把 `Stat` 拆回两份或让 `ReplyInputControl` 换回 `ReplyControl` ⇒ 功能组变红。
void main() {
  const modelsDir = 'lib/models';
  const modelsNewDir = 'lib/models_new';

  final legacyNonCommonFiles = <String>{
    'lib/models/dynamics/article_content_model.dart',
    'lib/models/dynamics/eva3_comment.dart',
    'lib/models/dynamics/eva3_opus.dart',
    'lib/models/dynamics/eva3_toy.dart',
    'lib/models/dynamics/eva3_user.dart',
    'lib/models/dynamics/eva3_video.dart',
    'lib/models/dynamics/eva3_vote.dart',
    'lib/models/dynamics/result.dart',
    'lib/models/dynamics/up.dart',
    'lib/models/dynamics/vote_model.dart',
    'lib/models/home/rcmd/result.dart',
    'lib/models/horizontal_video_model.dart',
    'lib/models/login/captcha_config.dart',
    'lib/models/login/model.dart',
    'lib/models/member/info.dart',
    'lib/models/member/tags.dart',
    'lib/models/model_avatar.dart',
    'lib/models/model_hot_video_item.dart',
    'lib/models/model_owner.dart',
    'lib/models/model_owner.g.dart',
    'lib/models/model_rec_video_item.dart',
    'lib/models/model_video.dart',
    'lib/models/pgc_lcf.dart',
    'lib/models/search/result.dart',
    'lib/models/search/search_esports.dart',
    'lib/models/search/suggest.dart',
    'lib/models/user/danmaku_block.dart',
    'lib/models/user/danmaku_rule.dart',
    'lib/models/user/danmaku_rule_adapter.dart',
    'lib/models/user/info.dart',
    'lib/models/user/info.g.dart',
    'lib/models/user/stat.dart',
    'lib/models/user/stat.g.dart',
    'lib/models/video/play/url.dart',
  };

  final legacyImporters = <String>{
    'lib/models_new/article/article_list/data.dart',
    'lib/models_new/article/article_view/data.dart',
    'lib/models_new/article/article_view/opus.dart',
    'lib/models_new/download/bili_download_entry_info.dart',
    'lib/models_new/dynamic/dyn_topic_feed/item.dart',
    'lib/models_new/fav/fav_detail/media.dart',
    'lib/models_new/fav/fav_folder/list.dart',
    'lib/models_new/follow/list.dart',
    'lib/models_new/followee_votes/vote.dart',
    'lib/models_new/later/list.dart',
    'lib/models_new/live/live_danmaku/danmaku_msg.dart',
    'lib/models_new/live/live_room_play_info/codec.dart',
    'lib/models_new/live/live_room_play_info/format.dart',
    'lib/models_new/live/live_room_play_info/playurl.dart',
    'lib/models_new/live/live_room_play_info/stream.dart',
    'lib/models_new/media_list/media_list.dart',
    'lib/models_new/member/search_archive/vlist.dart',
    'lib/models_new/member/season_web/archive.dart',
    'lib/models_new/member_card_info/card.dart',
    'lib/models_new/msg/im_user_infos/datum.dart',
    'lib/models_new/music/bgm_detail.dart',
    'lib/models_new/pgc/pgc_review/author.dart',
    'lib/models_new/popular/popular_precious/data.dart',
    'lib/models_new/popular/popular_series_one/data.dart',
    'lib/models_new/reply/member.dart',
    'lib/models_new/space/space/card.dart',
    'lib/models_new/space/space/elec.dart',
    'lib/models_new/space/space/followings_followed_upper.dart',
    'lib/models_new/space/space/guard.dart',
    'lib/models_new/space/space/official_verify.dart',
    'lib/models_new/space/space_archive/item.dart',
    'lib/models_new/space/space_fav/list.dart',
    'lib/models_new/sponsor_block/segment_item.dart',
    'lib/models_new/sub/sub/list.dart',
    'lib/models_new/video/video_detail/arc.dart',
    'lib/models_new/video/video_detail/data.dart',
    'lib/models_new/video/video_detail/episode.dart',
    'lib/models_new/video/video_detail/staff.dart',
    'lib/models_new/video/video_note_list/author.dart',
  };

  final modelsNewSameNameWhitelist = <String, List<String>>{
    'AnchorInfo': [
      'lib/models_new/live/live_fans_medal/anchor_info.dart',
      'lib/models_new/live/live_room_info_h5/anchor_info.dart',
    ],
    'Author': [
      'lib/models_new/fav/fav_article/author.dart',
      'lib/models_new/pgc/pgc_review/author.dart',
      'lib/models_new/video/video_note_list/author.dart',
    ],
    'BaseInfo': [
      'lib/models_new/bubble/base_info.dart',
      'lib/models_new/live/live_room_info_h5/base_info.dart',
    ],
    'Cover': [
      'lib/models_new/fav/fav_article/cover.dart',
      'lib/models_new/space/space_opus/cover.dart',
      'lib/models_new/space/space_shop/cover.dart',
    ],
    'Cursor': [
      'lib/models_new/msg/msg_at/cursor.dart',
      'lib/models_new/msg/msg_like/cursor.dart',
      'lib/models_new/msg/msg_reply/cursor.dart',
    ],
    'EpisodeItem': [
      'lib/models_new/pgc/pgc_info_model/episode.dart',
      'lib/models_new/video/video_detail/episode.dart',
    ],
    'History': [
      'lib/models_new/history/history.dart',
      'lib/models_new/space/space_archive/history.dart',
    ],
    'LevelInfo': [
      'lib/models_new/reply/level_info.dart',
      'lib/models_new/space/space/level_info.dart',
      'lib/models_new/upower_rank/level_info.dart',
    ],
    'Medal': [
      'lib/models_new/live/live_fans_medal/medal.dart',
      'lib/models_new/live/live_info_by_user/medal.dart',
    ],
    'Meta': [
      'lib/models_new/bubble/meta.dart',
      'lib/models_new/emote/meta.dart',
    ],
    'NewEp': [
      'lib/models_new/fav/fav_pgc/new_ep.dart',
      'lib/models_new/pgc/pgc_info_model/new_ep.dart',
      'lib/models_new/pgc/pgc_rank/new_ep.dart',
    ],
    'Page': [
      'lib/models_new/media_list/page.dart',
      'lib/models_new/member/search_archive/page.dart',
      'lib/models_new/member/season_web/page.dart',
      'lib/models_new/video/video_note_list/page.dart',
    ],
    'PageInfo': [
      'lib/models_new/download/bili_download_entry_info.dart',
      'lib/models_new/dynamic/dyn_topic_pub_search/page_info.dart',
      'lib/models_new/fav/fav_topic/page_info.dart',
    ],
    'Rights': [
      'lib/models_new/later/rights.dart',
      'lib/models_new/video/video_detail/rights.dart',
    ],
    'Season': [
      'lib/models_new/later/season.dart',
      'lib/models_new/pgc/pgc_info_model/season.dart',
    ],
    'Stat': [
      'lib/models_new/later/stat.dart',
      'lib/models_new/pgc/pgc_rank/stat.dart',
      'lib/models_new/pgc/pgc_review/stat.dart',
      'lib/models_new/space/space_opus/stat.dart',
    ],
    'Stats': [
      'lib/models_new/article/article_info/stats.dart',
      'lib/models_new/article/article_list/stats.dart',
      'lib/models_new/space/space_article/stats.dart',
    ],
    'Top': [
      'lib/models_new/reply/top.dart',
      'lib/models_new/space/space/top.dart',
    ],
    'UgcSeason': [
      'lib/models_new/space/space/ugc_season.dart',
      'lib/models_new/video/video_detail/ugc_season.dart',
    ],
    'User': [
      'lib/models_new/live/live_search/user.dart',
      'lib/models_new/msg/msg_at/user.dart',
      'lib/models_new/msg/msg_like/user.dart',
      'lib/models_new/msg/msg_reply/user.dart',
    ],
    'UserInfo': [
      'lib/models_new/live/live_superchat/user_info.dart',
      'lib/models_new/sponsor_block/user_info.dart',
    ],
  };

  final crossDirectorySameNameWhitelist = <String, List<String>>{
    'Badge': [
      'lib/models/dynamics/result.dart',
      'lib/models_new/space/space_archive/badge.dart',
    ],
    'Card': [
      'lib/models/dynamics/article_content_model.dart',
      'lib/models_new/member_card_info/card.dart',
    ],
    'Format': [
      'lib/models/dynamics/article_content_model.dart',
      'lib/models_new/live/live_room_play_info/format.dart',
    ],
    'Item': [
      'lib/models/dynamics/article_content_model.dart',
      'lib/models_new/space/space/item.dart',
    ],
    'LevelInfo': [
      'lib/models/user/info.dart',
      'lib/models_new/reply/level_info.dart',
      'lib/models_new/space/space/level_info.dart',
      'lib/models_new/upower_rank/level_info.dart',
    ],
    'Live': [
      'lib/models/dynamics/article_content_model.dart',
      'lib/models_new/space/space/live.dart',
    ],
    'Reason': [
      'lib/models/home/rcmd/result.dart',
      'lib/models_new/live/live_feed_index/feedback.dart',
    ],
    'Stat': [
      'lib/models/dynamics/result.dart',
      'lib/models/model_video.dart',
      'lib/models_new/later/stat.dart',
      'lib/models_new/pgc/pgc_rank/stat.dart',
      'lib/models_new/pgc/pgc_review/stat.dart',
      'lib/models_new/space/space_opus/stat.dart',
    ],
    'Ugc': [
      'lib/models/dynamics/article_content_model.dart',
      'lib/models/dynamics/result.dart',
      'lib/models_new/fav/fav_detail/ugc.dart',
    ],
  };

  final topLevelClassReg = RegExp(
    r'^(?:abstract\s+final\s+|abstract\s+base\s+|abstract\s+interface\s+'
    r'|abstract\s+|sealed\s+|final\s+|base\s+|interface\s+)*'
    r'(?:class|enum|mixin|typedef)\s+(\w+)',
    multiLine: true,
  );

  Map<String, List<String>> scanClasses(String root) {
    final result = <String, List<String>>{};
    for (final entity in Directory(root).listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll('\\', '/');
      final source = entity.readAsStringSync();
      final names =
          topLevelClassReg
              .allMatches(source)
              .map((m) => m.group(1)!)
              .toSet()
              .toList()
            ..sort();
      if (names.isNotEmpty) result[path] = names;
    }
    return result;
  }

  Map<String, List<String>> duplicateNames(
    Map<String, List<String>> fileToClasses,
  ) {
    final byName = <String, List<String>>{};
    fileToClasses.forEach((file, names) {
      for (final name in names) {
        byName.putIfAbsent(name, () => []).add(file);
      }
    });
    return {
      for (final entry in byName.entries)
        if (entry.value.length > 1)
          entry.key: entry.value.toSet().toList()..sort(),
    };
  }

  List<String> duplicateViolations(
    Map<String, List<String>> actualDuplicates,
    Map<String, List<String>> whitelist,
  ) {
    final violations = <String>[];
    actualDuplicates.forEach((name, files) {
      final allowed = whitelist[name]?.toSet();
      if (allowed == null) {
        violations.add('新同名顶层类 $name: ${files.join(', ')}');
        return;
      }
      for (final file in files) {
        if (!allowed.contains(file)) {
          violations.add('同名顶层类 $name 新增文件: $file');
        }
      }
    });
    return violations;
  }

  group('① lib/models 除 common/ 外只减不增', () {
    test('未新增非 common 的 legacy 模型文件', () {
      final actual = Directory(modelsDir)
          .listSync(recursive: true)
          .whereType<File>()
          .map((f) => f.path.replaceAll('\\', '/'))
          .where((p) => p.endsWith('.dart'))
          .where((p) => !p.startsWith('$modelsDir/common/'))
          .toSet();
      final added = actual.difference(legacyNonCommonFiles).toList()..sort();
      expect(
        added,
        isEmpty,
        reason:
            'lib/models 除 common/ 外不再新增文件（新模型放 lib/models_new/；'
            '共享枚举/配置类型放 lib/models/common/）',
      );
    });
  });

  group('② models_new 不新增 legacy import', () {
    List<String> scanLegacyImporters() {
      final result = <String>[];
      for (final entity in Directory(modelsNewDir).listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        if (entity.readAsStringSync().contains(
          'package:piliplusplus/models/',
        )) {
          result.add(entity.path.replaceAll('\\', '/'));
        }
      }
      result.sort();
      return result;
    }

    test('冻结 39 个既有反向依赖，不新增', () {
      final actual = scanLegacyImporters();
      expect(
        actual.length,
        lessThanOrEqualTo(legacyImporters.length),
        reason: 'models_new 对 legacy models/ 的 import 只减不增',
      );
      final added = actual.where((p) => !legacyImporters.contains(p)).toList();
      expect(
        added,
        isEmpty,
        reason:
            'models_new 不得新增对 legacy lib/models/ 的 import；'
            '需要共享类型请先迁到 models_new 或抽公共类型',
      );
    });
  });

  group('③ 跨目录同名顶层类冻结白名单', () {
    test('models_new 内部同名类无新增', () {
      final actual = duplicateNames(scanClasses(modelsNewDir));
      expect(
        duplicateViolations(actual, modelsNewSameNameWhitelist),
        isEmpty,
        reason: 'models_new 内部新增同名顶层类需先改造成唯一名并更新白名单',
      );
    });

    test('models 与 models_new 之间同名类无新增', () {
      final legacy = scanClasses(modelsDir);
      final modern = scanClasses(modelsNewDir);
      final legacyNames = <String>{
        for (final names in legacy.values) ...names,
      };
      final modernNames = <String>{
        for (final names in modern.values) ...names,
      };
      final shared = legacyNames.intersection(modernNames);
      final actual = <String, List<String>>{
        for (final name in shared)
          name: [
            ...legacy.entries
                .where((e) => e.value.contains(name))
                .map((e) => e.key),
            ...modern.entries
                .where((e) => e.value.contains(name))
                .map((e) => e.key),
          ]..sort(),
      };
      expect(
        duplicateViolations(actual, crossDirectorySameNameWhitelist),
        isEmpty,
        reason: 'lib/models 与 lib/models_new 之间不得新增跨目录同名顶层类',
      );
    });

    test('门禁解析器自身可红（合成违规样例必报）', () {
      final synthetic = duplicateNames({
        'lib/models_new/a/stat.dart': ['Stat'],
        'lib/models_new/b/stat.dart': ['Stat'],
      });
      expect(
        duplicateViolations(synthetic, modelsNewSameNameWhitelist),
        isNotEmpty,
      );
      expect(
        topLevelClassReg.allMatches('class Foo {\n}\n').single.group(1),
        'Foo',
      );
      expect(
        topLevelClassReg.allMatches('  class Nested {}\n').isEmpty,
        isTrue,
        reason: '只统计顶层声明（列 0），嵌套类不进入白名单',
      );
    });
  });

  group('④ 同名止血后行为', () {
    test('ReplyInputControl 与 ReplyControl 语义不同、字段不串', () {
      final input = ReplyInputControl.fromJson({
        'input_disable': true,
        'root_input_text': '发一条友善的弹幕',
      });
      expect(input.inputDisable, isTrue);
      expect(input.rootInputText, '发一条友善的弹幕');

      final ui = ReplyControl.fromJson({
        'max_line': 6,
        'time_desc': '刚刚',
      });
      expect(ui.maxLine, 6);
      expect(ui.timeDesc, '刚刚');
      expect(input, isNot(isA<ReplyControl>()));
      expect(ui, isNot(isA<ReplyInputControl>()));
    });

    test('两个逐字段相同的 Stat 已合并为同一类型', () {
      final opus = SpaceOpusItemModel.fromJson({
        'opus_id': '1',
        'stat': {'like': '2.3万'},
      });
      final favArticle = FavArticleItemModel.fromJson({
        'opus_id': '2',
        'stat': {'like': '1.1万'},
      });
      expect(opus.stat, isA<Stat>());
      expect(favArticle.stat, isA<Stat>());
      expect(opus.stat!.like, '2.3万');
      expect(favArticle.stat!.like, '1.1万');
      expect(
        File('lib/models_new/fav/fav_article/stat.dart').existsSync(),
        isFalse,
        reason: '重复的 fav_article/stat.dart 已删除，统一用 space_opus/stat.dart',
      );
    });
  });
}
