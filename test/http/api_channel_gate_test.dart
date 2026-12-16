import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A1-F1 双通道归口表门禁 + A1-F5 `Api` 常量去重门禁（2026-12-16 R5）。
///
/// 背景：评论/动态/空间/弹幕/私信/音频六类业务同时存在 HTTP 与 gRPC 实现，
/// 没有运行期开关；本文件把「通道归口表」钉成机器可读的源码断言（文档副本见
/// `.pi/plans/2026-12-15-refactor-audit/A1-CHANNEL-TABLE.md`）：
/// 1. `lib/grpc/*.dart`（除 `grpc_req.dart`/`url.dart`）里的每个 public
///    `static Future` 方法都必须在归口表登记（新增 RPC 不登记 ⇒ 变红）；
/// 2. 归口表里列出的 HTTP/gRPC 符号都必须真实存在（删/改名不留陈旧条目）；
/// 3. 表中「双通道」行两列都非空；「单通道」行另一列为空；
/// 4. `lib/http/api.dart` 不允许再出现两个常量同一值（`unfavFolder/unfavFavFolder`
///    已完成去重；F5 其它同 endpoint 多封装已登记在文档，不动）；
/// 5. 解析器自身可红：合成未登记 RPC / 合成重复常量必被报出。
void main() {
  const grpcDir = 'lib/grpc';
  const httpDir = 'lib/http';

  /// 业务 → (http 入口符号, grpc 入口符号)。符号格式 `Class.method`。
  final channelTable = <String, ({List<String> http, List<String> grpc})>{
    '评论主列表': (
      http: ['ReplyHttp.replyList'],
      grpc: ['ReplyGrpc.mainList', 'ReplyGrpc.loadMainListFilteredPages'],
    ),
    '评论楼中楼/二级': (
      http: ['ReplyHttp.replyReplyList'],
      grpc: ['ReplyGrpc.detailList', 'ReplyGrpc.dialogList'],
    ),
    '评论折叠/搜索/翻译': (
      http: [],
      grpc: [
        'ReplyGrpc.foldList',
        'ReplyGrpc.searchItem',
        'ReplyGrpc.translateReply',
      ],
    ),
    '评论互动/写操作': (
      http: [
        'ReplyHttp.hateReply',
        'ReplyHttp.likeReply',
        'ReplyHttp.getEmoteList',
        'ReplyHttp.replyTop',
        'ReplyHttp.report',
        'ReplyHttp.replyInteraction',
        'ReplyHttp.replySubjectModify',
        'VideoHttp.replyAdd',
        'VideoHttp.replyDel',
      ],
      grpc: [],
    ),
    '动态详情/列表/发布': (
      http: [
        'DynamicsHttp.dynamicDetail',
        'DynamicsHttp.followDynamic',
        'DynamicsHttp.followUp',
        'DynamicsHttp.dynUpList',
        'DynamicsHttp.thumbDynamic',
        'DynamicsHttp.createDynamic',
        'DynamicsHttp.setTop',
        'DynamicsHttp.rmTop',
        'DynamicsHttp.voteInfo',
        'DynamicsHttp.doVote',
      ],
      grpc: [],
    ),
    '动态 opus 详情': (
      http: ['DynamicsHttp.opusDetail'],
      // DynGrpc.opusDetail 死 wrapper 已删；GrpcUrl.opusDetail 仅保留路径登记。
      grpc: [],
    ),
    '动态点赞/转发列表': (
      http: [],
      grpc: ['DynGrpc.likeList', 'DynGrpc.repostList'],
    ),
    '动态红点': (
      http: [],
      grpc: ['DynGrpc.dynRed'],
    ),
    '空间投稿搜索': (
      http: ['MemberHttp.searchArchive'],
      grpc: ['SpaceGrpc.searchArchive'],
    ),
    '空间 opus 列表': (
      // MemberHttp.spaceOpus 死 wrapper 已删（0 调用）；gRPC 为主路。
      http: [],
      grpc: ['SpaceGrpc.opusSpaceFlow'],
    ),
    '空间页其它投稿/合集/关注标签': (
      http: [
        'MemberHttp.space',
        'MemberHttp.spaceArchive',
        'MemberHttp.spaceAudio',
        'MemberHttp.spaceCheese',
        'MemberHttp.seasonSeriesList',
        'MemberHttp.seasonSeriesWeb',
        'MemberHttp.spaceShop',
        'MemberHttp.coinArc',
        'MemberHttp.likeArc',
        'MemberHttp.memberGuard',
      ],
      grpc: [],
    ),
    '视频详情/播放地址/字幕': (
      // ViewGrpc.view 死 wrapper 已删；GrpcUrl.view 仅保留路径登记。
      http: [
        'VideoHttp.videoIntro',
        'VideoHttp.videoUrl',
        'VideoHttp.relatedVideoList',
        'VideoHttp.playInfo',
        'VideoHttp.getSubtitles',
        'VideoHttp.videoshot',
      ],
      grpc: [],
    ),
    '弹幕拉取/弹幕视图': (
      http: [],
      grpc: ['DmGrpc.dmSegMobile', 'DmGrpc.dmView'],
    ),
    '音频（听视频）': (
      // HTTP music.dart 是 BGM 详情，不是听视频业务。
      http: [],
      grpc: [
        'AudioGrpc.audioPlayUrl',
        'AudioGrpc.audioPlayList',
        'AudioGrpc.audioThumbUp',
        'AudioGrpc.audioTripleLike',
        'AudioGrpc.audioCoinAdd',
      ],
    ),
    '私信/会话': (
      http: [
        'MsgHttp.imUserInfos',
        'MsgHttp.getSessionSs',
        'MsgHttp.ackSessionMsg',
        'MsgHttp.msgUnread',
        'MsgHttp.msgFeedUnread',
      ],
      grpc: [
        'ImGrpc.sendMsg',
        'ImGrpc.shareList',
        'ImGrpc.syncFetchSessionMsgs',
        'ImGrpc.sessionMain',
        'ImGrpc.sessionSecondary',
        'ImGrpc.clearUnread',
        'ImGrpc.sessionUpdate',
        'ImGrpc.pinSession',
        'ImGrpc.unpinSession',
        'ImGrpc.deleteSessionList',
        'ImGrpc.getImSettings',
        'ImGrpc.setImSettings',
        'ImGrpc.keywordBlockingList',
        'ImGrpc.keywordBlockingAdd',
        'ImGrpc.keywordBlockingDelete',
        'ImGrpc.getTotalUnread',
        'ImGrpc.sessionDetail',
      ],
    ),
  };

  Map<String, List<String>> scanPublicStaticFuture(String dir) {
    final result = <String, List<String>>{};
    for (final entity in Directory(dir).listSync()) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final name = entity.uri.pathSegments.last;
      if (name == 'grpc_req.dart' || name == 'url.dart') continue;
      final lines = entity.readAsStringSync().split('\n');
      String? currentClass;
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        final classMatch = RegExp(
          r'^\s*abstract final class (\w+)',
        ).firstMatch(line);
        if (classMatch != null) {
          currentClass = classMatch.group(1);
          continue;
        }
        if (!line.contains('static Future') || currentClass == null) continue;
        final signature = StringBuffer(line);
        var j = i;
        while (!signature.toString().contains('(') && j + 1 < lines.length) {
          j++;
          signature.write(' ${lines[j].trim()}');
        }
        final methodMatch = RegExp(
          r'static Future[\s\S]*?\b(\w+)\s*\(',
        ).firstMatch(signature.toString());
        if (methodMatch != null) {
          result.putIfAbsent(currentClass, () => []).add(methodMatch.group(1)!);
        }
        i = j;
      }
    }
    return result;
  }

  Set<String> flatten(Map<String, List<String>> byClass) => {
    for (final entry in byClass.entries)
      for (final method in entry.value) '${entry.key}.$method',
  };

  final grpcDeclared = flatten(scanPublicStaticFuture(grpcDir));
  final httpDeclared = flatten(scanPublicStaticFuture(httpDir));
  final registeredGrpc = {
    for (final row in channelTable.values) ...row.grpc,
  };
  final registeredHttp = {
    for (final row in channelTable.values) ...row.http,
  };

  List<String> unregisteredGrpc(
    Set<String> declared,
    Set<String> registered,
  ) => [
    for (final symbol in declared)
      if (!registered.contains(symbol)) symbol,
  ]..sort();

  List<String> staleSymbols(Iterable<String> listed, Set<String> declared) => [
    for (final symbol in listed)
      if (!declared.contains(symbol)) symbol,
  ]..sort();

  group('A1-F1 双通道归口表', () {
    test('新增 gRPC public 方法必须在归口表登记', () {
      expect(grpcDeclared, hasLength(greaterThanOrEqualTo(30)));
      expect(
        unregisteredGrpc(grpcDeclared, registeredGrpc),
        isEmpty,
        reason:
            'lib/grpc 新增 public static Future 方法须登记到 channelTable '
            '（并同步 A1-CHANNEL-TABLE.md）；新业务默认单通道，双通道必须登记',
      );
    });

    test('归口表里的 HTTP/gRPC 符号都真实存在', () {
      expect(
        staleSymbols(registeredGrpc, grpcDeclared),
        isEmpty,
        reason: 'channelTable 存在已删除/改名的 gRPC 符号',
      );
      expect(
        staleSymbols(registeredHttp, httpDeclared),
        isEmpty,
        reason: 'channelTable 存在已删除/改名的 HTTP 符号',
      );
    });

    test('双通道业务同时保留两条入口（防单边误删）', () {
      final dualRows = channelTable.entries.where(
        (e) => e.value.http.isNotEmpty && e.value.grpc.isNotEmpty,
      );
      expect(
        dualRows.map((e) => e.key),
        containsAll(<String>[
          '评论主列表',
          '评论楼中楼/二级',
          '空间投稿搜索',
          '私信/会话',
        ]),
      );
      // 评论/动态/空间/弹幕/私信/音频六类双活业务中，当前同时 HTTP+gRPC 的为 4 行。
      expect(dualRows.length, 4);
    });

    test('门禁可红：合成未登记 gRPC 方法必被报出', () {
      expect(
        unregisteredGrpc({'NewGrpc.brandNewRpc'}, registeredGrpc),
        ['NewGrpc.brandNewRpc'],
      );
      expect(unregisteredGrpc(grpcDeclared, registeredGrpc), isEmpty);
    });
  });

  group('A1-F5 Api 常量同值去重', () {
    List<String> duplicateValues(String source) {
      final cleaned = source
          .split('\n')
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      final values = <String, List<String>>{};
      final re = RegExp(
        r'static const (?:String )?(\w+)\s*=\s*([\s\S]*?);',
      );
      for (final m in re.allMatches(cleaned)) {
        final name = m.group(1)!;
        final value = m.group(2)!.replaceAll(RegExp(r'\s+'), ' ').trim();
        values.putIfAbsent(value, () => []).add(name);
      }
      return [
        for (final entry in values.entries)
          if (entry.value.length > 1)
            '${entry.value.join('/')} => ${entry.key}',
      ];
    }

    test('lib/http/api.dart 不存在同值常量', () {
      final source = File('$httpDir/api.dart').readAsStringSync();
      expect(
        duplicateValues(source),
        isEmpty,
        reason: '同一 endpoint 只保留一个 Api 常量（F5 已合并 unfavFolder/unfavFavFolder）',
      );
      expect(
        source,
        contains("static const String unfavFolder = '/x/v3/fav/folder/unfav';"),
      );
      expect(source, isNot(contains('unfavFavFolder')));
    });

    test('门禁可红：合成同值常量必被报出', () {
      expect(
        duplicateValues('''
abstract final class X {
  // static const String old = '/x';
  static const String a = '/x/y';
  static const String b = '/x/y';
}
'''),
        ['a/b => \'/x/y\''],
      );
    });
  });
}
