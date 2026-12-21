import 'dart:async';

import 'package:piliplusplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show CursorReply, DetailListReply, ReplyInfo;
import 'package:piliplusplus/grpc/bilibili/pagination.pb.dart'
    show FeedPaginationReply;
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/pages/video/reply_reply/controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// 探针控制器：只记录「这次翻页请求带出去的 offset」，不发网络请求。
class _OffsetProbeController extends VideoReplyReplyController {
  _OffsetProbeController()
    : super(
        hasRoot: false,
        id: null,
        oid: 1001,
        rpid: 2002,
        dialog: null,
        replyType: 1,
      );

  /// 每次 `customGetData` 时实际拿到的分页游标（`null` = 第 1 页）。
  final sentOffsets = <String?>[];
  final toasts = <String?>[];
  final requests = <Completer<LoadingState>>[];

  @override
  Future<LoadingState> customGetData() {
    sentOffsets.add(nextOffset);
    // 默认挂起由测试控制响应时机，不触网。
    final completer = Completer<LoadingState>();
    requests.add(completer);
    return completer.future;
  }

  @override
  void onRefreshErrorToast(String? errMsg, {bool keptData = true}) =>
      toasts.add(errMsg);
}

DetailListReply _detailPage(String nextOffset) => DetailListReply(
  cursor: CursorReply(isEnd: false),
  root: ReplyInfo(count: Int64(100), replies: [ReplyInfo()]),
  paginationReply: FeedPaginationReply(nextOffset: nextOffset),
);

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

  test('刷新失败保留旧列表 → nextOffset 回滚，继续 loadMore 不重拉第 1 页', () async {
    final controller = _OffsetProbeController();

    final first = controller.queryData();
    controller.requests[0].complete(Success(_detailPage('CAEiAggC')));
    await first;
    expect(controller.nextOffset, 'CAEiAggC');
    expect(controller.page, 2);

    final refresh = controller.onRefresh();
    expect(controller.sentOffsets.last, isNull, reason: '刷新请求本身仍从第 1 页发');
    controller.requests[1].complete(const Error('网络错误'));
    await refresh;

    expect(
      controller.nextOffset,
      'CAEiAggC',
      reason: '刷新失败保留旧列表时，旧游标必须回滚，否则下一页会用错游标',
    );
    expect(controller.page, 2);

    final more = controller.onLoadMore();
    expect(
      controller.sentOffsets.last,
      'CAEiAggC',
      reason: '继续翻页必须沿用旧列表的下一页游标，不得重拉第 1 页',
    );
    controller.requests[2].complete(Success(_detailPage('CAEiAggD')));
    await more;
    expect(controller.nextOffset, 'CAEiAggD');
  });

  test('刷新失败后重试刷新成功 → 新游标接管', () async {
    final controller = _OffsetProbeController();

    final first = controller.queryData();
    controller.requests[0].complete(Success(_detailPage('old-offset')));
    await first;

    final failedRefresh = controller.onRefresh();
    controller.requests[1].complete(const Error('网络错误'));
    await failedRefresh;
    expect(controller.nextOffset, 'old-offset');

    final retryRefresh = controller.onRefresh();
    expect(controller.sentOffsets.last, isNull);
    controller.requests[2].complete(Success(_detailPage('new-offset')));
    await retryRefresh;
    expect(controller.nextOffset, 'new-offset');
    expect(controller.page, 2);

    final more = controller.onLoadMore();
    expect(controller.sentOffsets.last, 'new-offset');
  });
}
