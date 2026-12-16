import 'dart:io';

import 'package:piliplusplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ArticleSearchItem, SearchItem, SearchItemReply;
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/models/common/reply/reply_search_type.dart';
import 'package:piliplusplus/models_new/bubble/data.dart';
import 'package:piliplusplus/models_new/bubble/dyn_list.dart';
import 'package:piliplusplus/pages/bubble/controller.dart';
import 'package:piliplusplus/pages/bubble/view.dart';
import 'package:piliplusplus/pages/common/common_list_controller.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/video/reply_search_item/child/controller.dart';
import 'package:piliplusplus/pages/video/reply_search_item/child/view.dart';
import 'package:piliplusplus/pages/video/reply_search_item/controller.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

/// A5-B4 后续：`bubble` 与 `video/reply_search_item/child` 迁移到
/// `PagedGridPage` 后的离线接线测试。
///
/// 覆盖：Loading 骨架 / 空 Success / Error + 重试，以及真实页面下末项
/// `onLoadMore` 精确触发一次；探针 controller 避免触网，item 不依赖网络图片
/// （bubble 为纯文本列表项；reply search 用无封面专栏项走占位图）。
mixin _LoadMoreProbe<R, T> on CommonListController<R, T> {
  int loadMoreCalls = 0;
  int reloadCalls = 0;

  @override
  Future<void> onLoadMore() async {
    loadMoreCalls++;
  }

  @override
  Future<void> onReload() async {
    reloadCalls++;
  }
}

class _ProbeBubbleController extends BubbleController
    with _LoadMoreProbe<BubbleData, DynList> {
  _ProbeBubbleController(super.categoryId);

  @override
  // ignore: must_call_super
  void onInit() {}
}

class _ProbeReplySearchChildController extends ReplySearchChildController
    with _LoadMoreProbe<SearchItemReply, SearchItem> {
  _ProbeReplySearchChildController(ReplySearchController controller)
    : super(controller, ReplySearchType.article);

  @override
  // ignore: must_call_super
  void onInit() {}
}

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: child),
);

Finder get _pagedFinder => find.byWidgetPredicate((w) => w is PagedGridPage);

PagedGridPage<dynamic> _paged(WidgetTester tester) =>
    tester.widget<PagedGridPage<dynamic>>(_pagedFinder);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-paged-grid-b4c-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  setUp(() {
    Get.testMode = true;
  });

  tearDown(Get.reset);

  testWidgets('BubblePage 走 PagedGridPage 三态并保留骨架/scrollController', (
    tester,
  ) async {
    final controller = _ProbeBubbleController('c1');
    Get.put<BubbleController>(controller, tag: 'c1');

    await tester.pumpWidget(_host(const BubblePage(categoryId: 'c1')));
    await tester.pump();
    expect(_pagedFinder, findsOneWidget);
    expect(_paged(tester).gridDelegate, isNotNull);
    expect(_paged(tester).skeleton, isA<SliverFillRemaining>());
    expect(_paged(tester).scrollController, controller.scrollController);
    expect(_paged(tester).wantKeepAlive, isFalse);
    expect(find.byType(SliverFillRemaining), findsOneWidget);

    controller.loadingState.value = const Success(<DynList>[]);
    await tester.pump();
    expect(find.text('没有数据'), findsOneWidget);

    controller.loadingState.value = const Error('小站加载失败');
    await tester.pump();
    expect(find.text('小站加载失败'), findsOneWidget);

    await tester.tap(find.text('点击重试'));
    await tester.pump();
    expect(controller.reloadCalls, 1);
  });

  testWidgets('BubblePage Success 渲染条目且仅末项触发一次 onLoadMore', (tester) async {
    final controller = _ProbeBubbleController('c2');
    Get.put<BubbleController>(controller, tag: 'c2');
    controller.loadingState.value = Success([
      DynList(dynId: '1', title: '动态A'),
      DynList(dynId: '2', title: '动态B'),
    ]);

    await tester.pumpWidget(_host(const BubblePage(categoryId: 'c2')));
    await tester.pump();
    expect(find.text('动态A'), findsOneWidget);
    expect(find.text('动态B'), findsOneWidget);
    expect(controller.loadMoreCalls, 1);
  });

  testWidgets('ReplySearchChildPage 走 PagedGridPage 三态并保留顶部留白', (tester) async {
    final probe = _ProbeReplySearchChildController(ReplySearchController(1, 1));
    addTearDown(probe.dispose);

    await tester.pumpWidget(
      _host(
        ReplySearchChildPage(
          controller: probe,
          searchType: ReplySearchType.article,
        ),
      ),
    );
    await tester.pump();
    expect(_pagedFinder, findsOneWidget);
    expect(_paged(tester).padding, const EdgeInsets.only(top: 7, bottom: 100));
    expect(_paged(tester).wantKeepAlive, isFalse);
    expect(find.byType(SliverGrid), findsOneWidget, reason: 'Loading 走默认网格骨架');

    probe.loadingState.value = const Success(<SearchItem>[]);
    await tester.pump();
    expect(find.text('没有数据'), findsOneWidget);

    probe.loadingState.value = const Error('评论搜索失败');
    await tester.pump();
    expect(find.text('评论搜索失败'), findsOneWidget);

    await tester.tap(find.text('点击重试'));
    await tester.pump();
    expect(probe.reloadCalls, 1);
  });

  testWidgets('ReplySearchChildPage Success 渲染条目且仅末项触发一次 onLoadMore', (
    tester,
  ) async {
    final probe = _ProbeReplySearchChildController(ReplySearchController(1, 1));
    addTearDown(probe.dispose);
    probe.loadingState.value = Success([
      SearchItem(
        article: ArticleSearchItem(title: '专栏一', upNickname: 'UP'),
      ),
      SearchItem(
        article: ArticleSearchItem(title: '专栏二', upNickname: 'UP'),
      ),
    ]);

    await tester.pumpWidget(
      _host(
        ReplySearchChildPage(
          controller: probe,
          searchType: ReplySearchType.article,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('专栏一'), findsOneWidget);
    expect(find.text('专栏二'), findsOneWidget);
    expect(probe.loadMoreCalls, 1);
  });
}
