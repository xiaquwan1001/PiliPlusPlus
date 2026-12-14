import 'dart:async';

import 'package:piliplusplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/pages/video/reply_reply/controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// 探针控制器：只记录「这次翻页请求带出去的 offset」，不发网络请求。
class _OffsetProbeController extends VideoReplyReplyController {
  _OffsetProbeController()
    : super(hasRoot: false, id: null, oid: 1001, rpid: 2002, dialog: null, replyType: 1);

  /// 每次 `customGetData` 时实际拿到的分页游标（`null` = 第 1 页）。
  final sentOffsets = <String?>[];

  @override
  Future<LoadingState> customGetData() {
    sentOffsets.add(nextOffset);
    // 请求挂着不返回：本用例只关心「请求带出去的游标」，不等响应。
    return Completer<LoadingState>().future;
  }
}

/// B1 回归：评论「换排序」必须回到第 1 页，不能复用上一排序的分页游标。
///
/// `pagination.offset` 是按 mode 编码的：`MAIN_LIST_HOT` 第 1 页是 `CAEiAggC`，
/// `MAIN_LIST_TIME` 是另一套结构（`CAEaCAoG…`）。把 HOT 的 offset 发给 TIME 模式，
/// B 站 gRPC 直接 -400 `min_score(1.000000) must be <= max_score(0.000000)`，
/// 评论区整页变「无法加载评论」（2026-12-14 真机复现 + curl 实证）。
///
/// 阴性对照：把 `ReplyController.onReload` 里新加的 `_resetPagination()` 删掉
/// （只留 `super.onReload()`，即修复前的行为），第二条断言立刻变红。
void main() {
  test('换排序/重取必须丢掉上一模式的分页游标', () async {
    final controller = _OffsetProbeController();
    controller.loadingState.value = Success(<ReplyInfo>[ReplyInfo()]);
    // 模拟「热门第 1 页已经回来、游标已落地」
    controller.nextOffset = 'CAEiAggC';

    unawaited(controller.onReload());
    await Future<void>.delayed(Duration.zero);

    expect(controller.nextOffset, isNull, reason: '重取后游标必须清空（否则跨模式复用）');
    expect(
      controller.sentOffsets,
      [null],
      reason: '重取向服务端发出的必须是「第 1 页」（不带 pagination.offset）',
    );
  });

  test('下拉刷新同样清游标（原有语义，防回归）', () async {
    final controller = _OffsetProbeController();
    controller.loadingState.value = Success(<ReplyInfo>[ReplyInfo()]);
    controller.nextOffset = 'CAEaCAoG4dOTiLMJMgQIp-kJ';

    unawaited(controller.onRefresh());
    await Future<void>.delayed(Duration.zero);

    expect(controller.sentOffsets, [null]);
  });
}
