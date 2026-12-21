import 'dart:async';

import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/pages/common/common_list_controller.dart';
import 'package:piliplusplus/pages/common/page_order/page_order_mixin.dart';
import 'package:flutter_test/flutter_test.dart';

/// 探针控制器：请求由 Completer 控制，`requestedPages` 记录 customGetData
/// 真正看到的页号，全程无网络、无 UI。
class _ProbeListController extends CommonListController<String, String> {
  final List<int> requestedPages = [];
  final List<Completer<LoadingState<String>>> requests = [];

  @override
  Future<LoadingState<String>> customGetData() {
    requestedPages.add(page);
    final completer = Completer<LoadingState<String>>();
    requests.add(completer);
    return completer.future;
  }

  @override
  List<String>? getDataList(String response) => [response];

  @override
  void onRefreshErrorToast(String? errMsg, {bool keptData = true}) {}
}

/// 带正/倒序翻转的形态（fav_detail / subscription_detail 等页面共用）。
class _ProbeOrderedController extends _ProbeListController
    with PageOrderMixin<String, String> {
  @override
  int ps = 20;

  @override
  int count = 0;
}

/// 分页游标写在 onRefresh 子类钩子里的形态（dynamics_tab / member_dynamics 等）：
/// 游标不在 CommonListController 字段里，只有经过子类 onRefresh 才能清掉。
class _CursorListController extends _ProbeListController {
  String? cursor = 'stale-cursor';
  final List<String?> sentCursors = [];

  @override
  Future<LoadingState<String>> customGetData() {
    sentCursors.add(cursor);
    return super.customGetData();
  }

  @override
  Future<void> onRefresh() {
    cursor = null;
    return super.onRefresh();
  }
}

void main() {
  group('CommonListController.onReload 复位分页游标（F2-01）', () {
    test('已翻到第 3 页后 onReload → 请求 page==1 且 isEnd=false', () async {
      final controller = _ProbeListController();

      final first = controller.queryData();
      controller.requests[0].complete(const Success('p1'));
      await first;
      expect(controller.page, 2);

      final second = controller.onLoadMore();
      controller.requests[1].complete(const Success('p2'));
      await second;
      expect(controller.page, 3);

      final third = controller.onLoadMore();
      controller.requests[2].complete(const Success('p3'));
      await third;
      expect(controller.requestedPages, [1, 2, 3]);
      expect(controller.page, 4, reason: '第 3 页取完后游标指向第 4 页');

      // 已到末页的列表：换排序/换关键词时若只重取不复位，之后 loadMore 会被永久挡住。
      controller.isEnd = true;

      final reload = controller.onReload();
      expect(
        controller.requestedPages.last,
        1,
        reason: 'onReload 是整表重取，必须从第 1 页取（否则前 N-1 页永远取不回来）',
      );
      expect(
        controller.isEnd,
        isFalse,
        reason: 'onReload 必须清掉末页标记，否则此后 onLoadMore 直接被 isEnd 挡掉',
      );

      controller.requests.last.complete(const Success('r1'));
      await reload;
      expect(controller.page, 2, reason: '重取成功后仍按原语义 page++');
    });
  });

  group('PageOrderMixin 倒序翻转（F2-01）', () {
    test('翻成倒序后 onReload → 倒序第 1 页 = ceil(count/ps)，继续 loadMore 递减', () async {
      // updatePageOrder 内部 onReload 不返回 Future，用 pumpEventQueue 等它落地。
      final controller = _ProbeOrderedController()
        ..count = 100
        ..updatePageOrder(true);
      await pumpEventQueue();

      expect(controller.pageDesc, isTrue);
      expect(
        controller.requestedPages,
        [5],
        reason: '倒序第 1 页是 ceil(100/20)=5；若翻转后不正序复位会沿用旧页号反向拼接',
      );
      expect(controller.isEnd, isFalse);

      controller.requests.single.complete(const Success('desc-1'));
      await pumpEventQueue();
      expect(controller.page, 4, reason: '倒序下 page++ 等价于 page--');

      final more = controller.onLoadMore();
      expect(
        controller.requestedPages.last,
        4,
        reason: '倒序翻页按 5,4,3… 递减，不得回到正向页号',
      );
      controller.requests.last.complete(const Success('desc-2'));
      await more;
    });

    test('倒序下刷新失败 → 回滚到旧实际页号，不被 setter 二次递减', () async {
      final controller = _ProbeOrderedController()
        ..count = 100
        ..updatePageOrder(true);
      await pumpEventQueue();
      controller.requests.single.complete(const Success('desc-1'));
      await pumpEventQueue();
      expect(controller.page, 4);

      final refresh = controller.onRefresh();
      expect(controller.requestedPages.last, 5);
      controller.requests.last.complete(const Error('网络错误'));
      await refresh;

      expect(
        controller.page,
        4,
        reason: '回滚快照是映射后的实际页号，不得经倒序 setter 再减一次',
      );
    });

    test('正序（默认）onReload 仍从第 1 页开始', () async {
      final controller = _ProbeOrderedController()
        ..count = 100
        // 正序下直接给 page 赋值不经过映射，确认 onReload 会把它拉回 1。
        ..page = 3;
      final reload = controller.onReload();
      expect(controller.requestedPages, [1]);
      controller.requests.single.complete(const Success('p1'));
      await reload;
    });
  });

  group('onReload 必须经过子类 onRefresh 复位游标（动态切 up 旧缓存回归）', () {
    test('onReload 清掉子类 onRefresh 里维护的游标', () async {
      final controller = _CursorListController();
      final reload = controller.onReload();
      expect(controller.sentCursors, [null], reason: 'onReload 不得带着上一模式的游标发请求');
      controller.requests.single.complete(const Success('fresh'));
      await reload;
    });
  });
}
