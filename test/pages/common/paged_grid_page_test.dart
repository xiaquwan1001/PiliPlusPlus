import 'dart:io';

import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/models_new/space/space_article/item.dart';
import 'package:piliplusplus/pages/common/common_list_controller.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/member_article/controller.dart';
import 'package:piliplusplus/pages/member_article/view.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

/// A5-B2/B3：`PagedGridPage` 三态骨架的离线 widget 测试。
///
/// 覆盖：Loading（自定义/默认骨架）、Success（item 数量 + 仅末项触发一次
/// onLoadMore + 可选 header）、空 Success 与 Error（HttpError 文案 + 重试），
/// 以及迁移后的 `MemberArticle` 真实页面接线（仅用空/错状态，不触网、不渲染
/// 依赖图片加载的 item）。
class _ProbeController extends CommonListController<String, String> {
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

class _ProbeArticleController extends MemberArticleCtr {
  _ProbeArticleController() : super(mid: 1);

  @override
  // 真实 controller 的 onInit 会发网络请求；探针只验证视图接线。
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> onLoadMore() async {
    loadMoreCalls++;
  }

  int loadMoreCalls = 0;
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
    tempDir = await Directory.systemTemp.createTemp('piliplus-paged-grid-');
    Hive.init(tempDir.path);
    // GridMixin.gridDelegate 读 Pref.smallCardWidth（Hive setting box）。
    GStorage.setting = await Hive.openBox<dynamic>('setting');
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  setUp(() => Get.testMode = true);

  Future<_ProbeController> pumpPagedGrid(
    WidgetTester tester, {
    LoadingState<List<String>?>? state,
    Widget? skeleton,
    Widget Function()? header,
    bool refreshable = true,
  }) async {
    final controller = _ProbeController();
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
          skeleton: skeleton,
          header: header,
          refreshable: refreshable,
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

  group('PagedGridPage 三态', () {
    testWidgets('Loading → 渲染传入的 skeleton sliver', (tester) async {
      await pumpPagedGrid(
        tester,
        skeleton: const SliverToBoxAdapter(child: Text('skeleton')),
      );
      expect(find.text('skeleton'), findsOneWidget);
      expect(find.byType(SliverGrid), findsNothing);
    });

    testWidgets('Loading → 未传 skeleton 时用默认网格骨架', (tester) async {
      await pumpPagedGrid(tester);
      expect(find.byType(SliverGrid), findsOneWidget);
      expect(find.byKey(const ValueKey('item-0')), findsNothing);
    });

    testWidgets('Success → 渲染全部条目，仅末项触发一次 onLoadMore', (tester) async {
      final controller = await pumpPagedGrid(
        tester,
        state: const Success(['a', 'b', 'c']),
        header: () => const SliverToBoxAdapter(child: Text('header')),
      );

      expect(find.text('header'), findsOneWidget);
      expect(find.text('a'), findsOneWidget);
      expect(find.text('b'), findsOneWidget);
      expect(find.text('c'), findsOneWidget);
      expect(
        controller.loadMoreCalls,
        1,
        reason: '只有 index == response.length - 1 才触发 onLoadMore',
      );
    });

    testWidgets('Success → 单条目同样触发一次 onLoadMore', (tester) async {
      final controller = await pumpPagedGrid(
        tester,
        state: const Success(['only']),
      );
      expect(find.text('only'), findsOneWidget);
      expect(controller.loadMoreCalls, 1);
    });

    testWidgets('空 Success → 渲染 HttpError 空态，点重试触发 onReload', (tester) async {
      final controller = await pumpPagedGrid(
        tester,
        state: const Success(<String>[]),
      );

      expect(find.text('没有数据'), findsOneWidget);
      expect(find.byType(SliverGrid), findsNothing);
      expect(controller.loadMoreCalls, 0);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(controller.reloadCalls, 1);
    });

    testWidgets('Error → 渲染 errMsg 与重试，点重试触发 onReload', (tester) async {
      final controller = await pumpPagedGrid(
        tester,
        state: const Error('网络错误'),
      );

      expect(find.text('网络错误'), findsOneWidget);
      expect(find.text('点击重试'), findsOneWidget);
      expect(controller.loadMoreCalls, 0);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(controller.reloadCalls, 1);
    });

    testWidgets('refreshable: false → 不包 RefreshIndicator', (tester) async {
      await pumpPagedGrid(
        tester,
        state: const Success(['a']),
        refreshable: false,
      );
      expect(find.byType(RefreshIndicator), findsNothing);
      expect(find.text('a'), findsOneWidget);
    });
  });

  group('MemberArticle 页面接线', () {
    testWidgets('真实页面把三态委托给 PagedGridPage（Loading/空/Error）', (tester) async {
      const heroTag = 'paged-grid-article';
      final controller = _ProbeArticleController();
      Get.put<MemberArticleCtr>(controller, tag: heroTag);
      addTearDown(() {
        Get.delete<MemberArticleCtr>(tag: heroTag, force: true);
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: MemberArticle(heroTag: heroTag, mid: 1),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(PagedGridPage<SpaceArticleItem>), findsOneWidget);
      expect(find.byType(SliverGrid), findsOneWidget, reason: 'Loading 走默认骨架');

      controller.loadingState.value = const Success(<SpaceArticleItem>[]);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('加载失败');
      await tester.pump();
      expect(find.text('加载失败'), findsOneWidget);
    });
  });
}
