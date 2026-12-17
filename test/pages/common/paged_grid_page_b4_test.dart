import 'dart:io';

import 'package:piliplusplus/common/widgets/flutter/refresh_indicator.dart'
    as vendored_refresh;
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/models/common/later_view_type.dart';
import 'package:piliplusplus/models/model_hot_video_item.dart';
import 'package:piliplusplus/models_new/history/data.dart';
import 'package:piliplusplus/models_new/history/list.dart';
import 'package:piliplusplus/models_new/later/data.dart';
import 'package:piliplusplus/models_new/later/list.dart';
import 'package:piliplusplus/models_new/popular/popular_precious/data.dart';
import 'package:piliplusplus/models_new/popular/popular_series_one/data.dart';
import 'package:piliplusplus/models_new/sub/sub/data.dart';
import 'package:piliplusplus/models_new/sub/sub/list.dart';
import 'package:piliplusplus/pages/common/common_list_controller.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/history/controller.dart';
import 'package:piliplusplus/pages/history/view.dart';
import 'package:piliplusplus/pages/later/controller.dart';
import 'package:piliplusplus/pages/later/child_view.dart';
import 'package:piliplusplus/pages/popular_precious/controller.dart';
import 'package:piliplusplus/pages/popular_precious/view.dart';
import 'package:piliplusplus/pages/popular_series/controller.dart';
import 'package:piliplusplus/pages/popular_series/view.dart';
import 'package:piliplusplus/pages/rank/zone/controller.dart';
import 'package:piliplusplus/pages/rank/zone/view.dart';
import 'package:piliplusplus/pages/subscription/controller.dart';
import 'package:piliplusplus/pages/subscription/view.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

/// A5-B4：`PagedGridPage` 扩展参数与迁移页面的离线 widget 测试。
///
/// 覆盖：
/// - 榜单/必刷页用到的 `leading`（订阅详情 SliverAppBar）、`refreshKey`
///   （分区榜单）、`physics`、`loadMoreOnLastItem: false`、`emptyAsError: false`；
/// - 每周必看页的 `headerOnEmpty`（有 header 时空态也保留 header）；
/// - 迁移页面（history/later child/popular_series/popular_precious/zone/subscription）
///   的三态接线：Loading → 骨架，空 Success/Error → HttpError 或空网格；
///   用探针 controller 避免触网，且不渲染依赖图片加载的 item。
class _ProbeListController extends CommonListController<String, String> {
  int loadMoreCalls = 0;
  int reloadCalls = 0;

  @override
  Future<LoadingState<String>> customGetData() async => const Error('unused');

  @override
  Future<void> onLoadMore() async {
    loadMoreCalls++;
  }

  @override
  Future<void> onReload() async {
    reloadCalls++;
  }
}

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

class _ProbeLaterController extends LaterController
    with _LoadMoreProbe<LaterData, LaterItemModel> {
  _ProbeLaterController() : super(LaterViewType.all);

  @override
  // ignore: must_call_super
  void onInit() {}
}

class _ProbePopularSeriesController extends PopularSeriesController
    with _LoadMoreProbe<PopularSeriesOneData, HotVideoItemModel> {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _ProbePopularPreciousController extends PopularPreciousController
    with _LoadMoreProbe<PopularPreciousData, HotVideoItemModel> {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _ProbeZoneController extends ZoneController
    with _LoadMoreProbe<dynamic, dynamic> {
  _ProbeZoneController() : super(rid: 12);

  @override
  // ignore: must_call_super
  void onInit() {}
}

class _ProbeSubController extends SubController
    with _LoadMoreProbe<SubData, SubItemModel> {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _ProbeHistoryController extends HistoryController
    with _LoadMoreProbe<HistoryData, HistoryItemModel> {
  _ProbeHistoryController() : super('archive');

  @override
  // ignore: must_call_super
  void onInit() {}
}

const _gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: 1,
  mainAxisExtent: 40,
);

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: child),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-paged-grid-b4-');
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

  Future<_ProbeListController> pumpPagedGrid(
    WidgetTester tester, {
    LoadingState<List<String>?>? state,
    Widget? leading,
    Widget Function()? header,
    GlobalKey<vendored_refresh.RefreshIndicatorState>? refreshKey,
    ScrollPhysics? physics,
    bool loadMoreOnLastItem = true,
    bool emptyAsError = true,
    bool headerOnEmpty = false,
    PagedGridTailBuilder? tail,
  }) async {
    final controller = _ProbeListController();
    if (state != null) {
      controller.loadingState.value = state;
    }
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _host(
        PagedGridPage<String>(
          controller: controller,
          padding: const EdgeInsets.all(8),
          gridDelegate: _gridDelegate,
          leading: leading,
          header: header,
          refreshKey: refreshKey,
          physics: physics,
          loadMoreOnLastItem: loadMoreOnLastItem,
          emptyAsError: emptyAsError,
          headerOnEmpty: headerOnEmpty,
          tail: tail,
          itemBuilder: (context, item, index) => SizedBox(
            key: ValueKey('item-$index'),
            height: 40,
            child: Text(item),
          ),
        ),
      ),
    );
    await tester.pump();
    return controller;
  }

  group('PagedGridPage 扩展参数', () {
    testWidgets('leading → SliverPadding 之前渲染常驻 sliver', (tester) async {
      await pumpPagedGrid(
        tester,
        state: const Success(['a']),
        leading: const SliverToBoxAdapter(child: Text('leading')),
      );

      expect(find.text('leading'), findsOneWidget);
      expect(find.text('a'), findsOneWidget);
    });

    testWidgets('refreshKey → 挂到 RefreshIndicator 上', (tester) async {
      final key = GlobalKey<vendored_refresh.RefreshIndicatorState>();
      await pumpPagedGrid(
        tester,
        state: const Success(['a']),
        refreshKey: key,
      );

      expect(find.byKey(key), findsOneWidget);
    });

    testWidgets('physics → 透传给 CustomScrollView', (tester) async {
      await pumpPagedGrid(
        tester,
        state: const Success(['a']),
        physics: const NeverScrollableScrollPhysics(),
      );

      final scrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      expect(scrollView.physics, isA<NeverScrollableScrollPhysics>());
    });

    testWidgets('loadMoreOnLastItem: false → 末项不再触发 onLoadMore', (
      tester,
    ) async {
      final controller = await pumpPagedGrid(
        tester,
        state: const Success(['a', 'b']),
        loadMoreOnLastItem: false,
      );

      expect(find.text('a'), findsOneWidget);
      expect(find.text('b'), findsOneWidget);
      expect(controller.loadMoreCalls, 0);
    });

    testWidgets('emptyAsError: false → 空 Success 渲染空网格而非 HttpError', (
      tester,
    ) async {
      final controller = await pumpPagedGrid(
        tester,
        state: const Success(<String>[]),
        emptyAsError: false,
      );

      expect(find.text('没有数据'), findsNothing);
      expect(find.byType(SliverGrid), findsOneWidget);
      expect(controller.loadMoreCalls, 0);
    });

    testWidgets(
      'headerOnEmpty: true → 空 Success 保留 header + HttpError；Error 不带 header',
      (
        tester,
      ) async {
        final controller = await pumpPagedGrid(
          tester,
          state: const Success(<String>[]),
          header: () => const SliverToBoxAdapter(child: Text('header')),
          headerOnEmpty: true,
        );

        expect(find.text('header'), findsOneWidget);
        expect(find.text('没有数据'), findsOneWidget);

        controller.loadingState.value = const Error('加载失败');
        await tester.pump();
        expect(find.text('header'), findsNothing);
        expect(find.text('加载失败'), findsOneWidget);
      },
    );

    testWidgets('tail → 数据项之后渲染尾项，且在主线程触发 onLoadMore 一次', (tester) async {
      final controller = await pumpPagedGrid(
        tester,
        state: const Success(['a', 'b']),
        tail: (context) => const SizedBox(height: 40, child: Text('tail')),
      );

      expect(find.text('a'), findsOneWidget);
      expect(find.text('b'), findsOneWidget);
      expect(find.text('tail'), findsOneWidget);
      expect(controller.loadMoreCalls, 1);
    });

    testWidgets('tail + loadMoreOnLastItem:false → 尾项仍渲染但不触发 onLoadMore', (
      tester,
    ) async {
      final controller = await pumpPagedGrid(
        tester,
        state: const Success(['a']),
        loadMoreOnLastItem: false,
        tail: (context) => const SizedBox(height: 40, child: Text('tail-off')),
      );

      expect(find.text('tail-off'), findsOneWidget);
      expect(controller.loadMoreCalls, 0);
    });
  });

  group('迁移页面接线（探针 controller，无网络、不渲染图片 item）', () {
    testWidgets('HistoryPage（子标签，type != null）走 PagedGridPage 三态', (
      tester,
    ) async {
      final controller = _ProbeHistoryController();
      Get.put<HistoryController>(controller, tag: 'archive');

      await tester.pumpWidget(_host(const HistoryPage(type: 'archive')));
      await tester.pump();
      // 泛型实参在运行时擦除，按类型族查找。
      expect(find.byWidgetPredicate((w) => w is PagedGridPage), findsOneWidget);
      expect(find.byType(SliverGrid), findsOneWidget, reason: 'Loading 走网格骨架');

      controller.loadingState.value = const Success(null);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('历史加载失败');
      await tester.pump();
      expect(find.text('历史加载失败'), findsOneWidget);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(controller.reloadCalls, 1);
    });

    testWidgets('LaterViewChildPage 走 PagedGridPage 三态', (tester) async {
      final controller = _ProbeLaterController();
      Get.put<LaterController>(
        controller,
        tag: LaterViewType.all.type.toString(),
      );

      await tester.pumpWidget(
        _host(const LaterViewChildPage(laterViewType: LaterViewType.all)),
      );
      await tester.pump();
      expect(find.byWidgetPredicate((w) => w is PagedGridPage), findsOneWidget);
      expect(find.byType(SliverGrid), findsOneWidget);

      controller.loadingState.value = const Success(null);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('稍后再看加载失败');
      await tester.pump();
      expect(find.text('稍后再看加载失败'), findsOneWidget);
    });

    testWidgets('PopularSeriesPage：Loading/空 Success（保留 header）/Error', (
      tester,
    ) async {
      final controller = _ProbePopularSeriesController();
      Get.put<PopularSeriesController>(controller);

      await tester.pumpWidget(_host(const PopularSeriesPage()));
      await tester.pump();
      expect(find.byWidgetPredicate((w) => w is PagedGridPage), findsOneWidget);
      expect(find.byType(SliverGrid), findsOneWidget);

      controller.loadingState.value = const Success(null);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('每周必看加载失败');
      await tester.pump();
      expect(find.text('每周必看加载失败'), findsOneWidget);
    });

    testWidgets('PopularPreciousPage：空 Success 渲染空网格，不报空态', (tester) async {
      final controller = _ProbePopularPreciousController();
      Get.put<PopularPreciousController>(controller);

      await tester.pumpWidget(_host(const PopularPreciousPage()));
      await tester.pump();
      expect(find.byWidgetPredicate((w) => w is PagedGridPage), findsOneWidget);
      expect(find.byType(SliverGrid), findsOneWidget);

      controller.loadingState.value = const Success(null);
      await tester.pump();
      expect(find.text('没有数据'), findsNothing);
      expect(find.byType(SliverGrid), findsOneWidget);

      controller.loadingState.value = const Error('入站必刷加载失败');
      await tester.pump();
      expect(find.text('入站必刷加载失败'), findsOneWidget);
    });

    testWidgets('ZonePage 保留 refreshKey 到 RefreshIndicator 且走 PagedGridPage', (
      tester,
    ) async {
      final controller = _ProbeZoneController();
      Get.put<ZoneController>(controller, tag: '12null');

      await tester.pumpWidget(_host(const ZonePage(rid: 12)));
      await tester.pump();
      expect(find.byWidgetPredicate((w) => w is PagedGridPage), findsOneWidget);
      expect(find.byKey(controller.refreshKey), findsOneWidget);
      expect(find.byType(SliverGrid), findsOneWidget);

      controller.loadingState.value = const Success(null);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('榜单加载失败');
      await tester.pump();
      expect(find.text('榜单加载失败'), findsOneWidget);
    });

    testWidgets('SubPage 走 PagedGridPage 三态', (tester) async {
      final controller = _ProbeSubController();
      Get.put<SubController>(controller);

      await tester.pumpWidget(_host(const SubPage()));
      await tester.pump();
      expect(find.byWidgetPredicate((w) => w is PagedGridPage), findsOneWidget);
      expect(find.byType(SliverGrid), findsOneWidget);

      controller.loadingState.value = const Success(null);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('订阅加载失败');
      await tester.pump();
      expect(find.text('订阅加载失败'), findsOneWidget);
    });

    test('FavDetailPage 接线：走 PagedGridPage + tail（随即机 heroTag 无法注入探针）', () {
      final src = File('lib/pages/fav_detail/view.dart').readAsStringSync();
      expect(src, contains('PagedGridPage<FavDetailItemModel>'));
      expect(src, contains('tail: (context)'));
      expect(src, contains("controller.isEnd ? '没有更多了' : '加载中...'"));
      expect(src.contains('refreshIndicator('), isFalse);
    });
  });
}
