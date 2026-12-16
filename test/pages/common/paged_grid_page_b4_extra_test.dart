import 'dart:io';

import 'package:piliplusplus/common/skeleton/fav_pgc_item.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/models/model_hot_video_item.dart';
import 'package:piliplusplus/models_new/article/article_list/article.dart';
import 'package:piliplusplus/models_new/article/article_list/data.dart';
import 'package:piliplusplus/models_new/article/article_list/list.dart';
import 'package:piliplusplus/models_new/fav/fav_note/list.dart';
import 'package:piliplusplus/models_new/fav/fav_pgc/data.dart';
import 'package:piliplusplus/models_new/fav/fav_pgc/list.dart';
import 'package:piliplusplus/models_new/live/live_follow/data.dart';
import 'package:piliplusplus/models_new/live/live_follow/item.dart';
import 'package:piliplusplus/models_new/music/bgm_detail.dart';
import 'package:piliplusplus/models_new/music/bgm_recommend_list.dart';
import 'package:piliplusplus/pages/article_list/controller.dart';
import 'package:piliplusplus/pages/article_list/view.dart';
import 'package:piliplusplus/pages/common/common_list_controller.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/fav/note/child_view.dart';
import 'package:piliplusplus/pages/fav/note/controller.dart';
import 'package:piliplusplus/pages/fav/pgc/child_view.dart';
import 'package:piliplusplus/pages/fav/pgc/controller.dart';
import 'package:piliplusplus/pages/hot/controller.dart';
import 'package:piliplusplus/pages/hot/view.dart';
import 'package:piliplusplus/pages/live_follow/controller.dart';
import 'package:piliplusplus/pages/live_follow/view.dart';
import 'package:piliplusplus/pages/music/video/controller.dart';
import 'package:piliplusplus/pages/music/video/view.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

/// A5-B4 后续：`PagedGridPage` 的 `reverseItems` 与第二批迁移页（live_follow / hot /
/// music video / fav note child / fav pgc child / article_list）的离线接线测试。
///
/// 与 b4 测试同口径：探针 controller 避免触网；只渲染 Loading / 空 / Error
/// 三态，不渲染依赖网络图片的 item。
class _ProbeListController extends CommonListController<String, String> {
  @override
  Future<LoadingState<String>> customGetData() async => const Error('unused');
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

class _ProbeLiveFollowController extends LiveFollowController
    with _LoadMoreProbe<LiveFollowData, LiveFollowItem> {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _ProbeHotController extends HotController
    with _LoadMoreProbe<List<HotVideoItemModel>, HotVideoItemModel> {
  @override
  // ignore: must_call_super
  void onInit() {}
}

MusicDetail _musicDetail() => MusicDetail(
  musicTitle: '测试MV',
  originArtist: null,
  originArtistList: null,
  mvAid: 1,
  mvCid: 0,
  mvBvid: 'BV1',
  mvCover: null,
  wishListen: null,
  wishCount: null,
  musicSource: null,
  album: null,
  artistsList: null,
  listenPv: null,
  achievement: const [],
  hotSongHeat: null,
  musicComment: null,
  musicRelation: null,
  musicPublish: null,
);

class _ProbeMusicController extends MusicRecommendController
    with _LoadMoreProbe<List<BgmRecommend>?, BgmRecommend> {
  @override
  // ignore: must_call_super
  void onInit() {
    musicId = 'song';
    musicDetail = _musicDetail();
  }
}

class _ProbeFavNoteController extends FavNoteController
    with _LoadMoreProbe<List<FavNoteItemModel>?, FavNoteItemModel> {
  _ProbeFavNoteController() : super(false);

  @override
  // ignore: must_call_super
  void onInit() {}
}

class _ProbeFavPgcController extends FavPgcController
    with _LoadMoreProbe<FavPgcData, FavPgcItemModel> {
  _ProbeFavPgcController() : super(0, 1);

  @override
  // ignore: must_call_super
  void onInit() {}
}

class _ProbeArticleListController extends ArticleListController
    with _LoadMoreProbe<ArticleListData, ArticleListItemModel> {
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

Finder get _pagedFinder => find.byWidgetPredicate((w) => w is PagedGridPage);

PagedGridPage<dynamic> _paged(WidgetTester tester) =>
    tester.widget<PagedGridPage<dynamic>>(_pagedFinder);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-paged-grid-b4b-');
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

  tearDown(() {
    Get.reset();
    Get.routing.args = null;
    Get.parameters = {};
  });

  group('PagedGridPage reverseItems', () {
    testWidgets('reverseItems: true → 倒序渲染，itemBuilder index 仍为数据原下标', (tester) async {
      final controller = _ProbeListController();
      controller.loadingState.value = const Success(['a', 'b', 'c']);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          PagedGridPage<String>(
            controller: controller,
            padding: const EdgeInsets.all(8),
            gridDelegate: _gridDelegate,
            reverseItems: true,
            loadMoreOnLastItem: false,
            itemBuilder: (context, item, index) => SizedBox(
              height: 40,
              child: Text('$index:$item'),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('2:c'), findsOneWidget);
      expect(find.text('1:b'), findsOneWidget);
      expect(find.text('0:a'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('2:c')).dy,
        lessThan(tester.getTopLeft(find.text('0:a')).dy),
      );
    });
  });

  group('迁移页面接线（探针 controller，无网络、不渲染图片 item）', () {
    testWidgets('LiveFollowPage 走 PagedGridPage 三态并保留自定义骨架', (tester) async {
      final controller = _ProbeLiveFollowController();
      Get.put<LiveFollowController>(controller);

      await tester.pumpWidget(_host(const LiveFollowPage()));
      await tester.pump();
      expect(_pagedFinder, findsOneWidget);
      expect(_paged(tester).loadMoreOnLastItem, isTrue);
      expect(_paged(tester).wantKeepAlive, isFalse);
      expect(find.byType(SliverGrid), findsOneWidget, reason: 'Loading 走 LiveCardV 骨架');
      expect(find.text('关注直播'), findsOneWidget);

      controller.loadingState.value = const Success(null);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('关注直播加载失败');
      await tester.pump();
      expect(find.text('关注直播加载失败'), findsOneWidget);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(controller.reloadCalls, 1);
    });

    testWidgets('HotPage 走 PagedGridPage，保留 refreshKey 与 keep-alive', (tester) async {
      final controller = _ProbeHotController();
      Get.put<HotController>(controller);

      await tester.pumpWidget(_host(const HotPage()));
      await tester.pump();
      expect(_pagedFinder, findsOneWidget);
      expect(_paged(tester).loadMoreOnLastItem, isTrue);
      expect(_paged(tester).wantKeepAlive, isFalse);
      expect(find.byKey(controller.refreshKey), findsOneWidget);
      expect(find.byType(SliverGrid), findsOneWidget);

      controller.loadingState.value = const Success(null);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('热门加载失败');
      await tester.pump();
      expect(find.text('热门加载失败'), findsOneWidget);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(controller.reloadCalls, 1);
    });

    testWidgets('MusicRecommendPage 走 PagedGridPage，保留 SliverAppBar 且不翻页', (tester) async {
      Get.routing.args = (id: 'song', item: _musicDetail());
      final controller = _ProbeMusicController();
      Get.put<MusicRecommendController>(controller, tag: 'song');

      await tester.pumpWidget(_host(const MusicRecommendPage()));
      await tester.pump();
      expect(_pagedFinder, findsOneWidget);
      expect(_paged(tester).loadMoreOnLastItem, isFalse);
      expect(_paged(tester).wantKeepAlive, isFalse);
      expect(find.byType(SliverAppBar), findsOneWidget);
      expect(find.byType(SliverGrid), findsOneWidget);

      controller.loadingState.value = const Success(null);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('音乐视频加载失败');
      await tester.pump();
      expect(find.text('音乐视频加载失败'), findsOneWidget);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(controller.reloadCalls, 1);
    });

    testWidgets('FavNoteChildPage 走 PagedGridPage 三态（PgcLayout 保留）', (tester) async {
      final controller = _ProbeFavNoteController();
      Get.put<FavNoteController>(controller, tag: 'false');

      await tester.pumpWidget(_host(const FavNoteChildPage(isPublish: false)));
      await tester.pump();
      expect(_pagedFinder, findsOneWidget);
      expect(_paged(tester).loadMoreOnLastItem, isTrue);
      expect(_paged(tester).wantKeepAlive, isFalse);
      expect(find.byType(SliverGrid), findsOneWidget);

      controller.loadingState.value = const Success(null);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('笔记加载失败');
      await tester.pump();
      expect(find.text('笔记加载失败'), findsOneWidget);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(controller.reloadCalls, 1);
    });

    testWidgets('FavPgcChildPage 走 PagedGridPage 三态并保留 FavPgcItemSkeleton', (tester) async {
      final controller = _ProbeFavPgcController();
      Get.put<FavPgcController>(controller, tag: '01');

      await tester.pumpWidget(
        _host(const FavPgcChildPage(type: 0, followStatus: 1)),
      );
      await tester.pump();
      expect(_pagedFinder, findsOneWidget);
      expect(_paged(tester).loadMoreOnLastItem, isTrue);
      expect(_paged(tester).wantKeepAlive, isFalse);
      expect(find.byType(SliverGrid), findsOneWidget);
      expect(find.byType(FavPgcItemSkeleton), findsWidgets);

      controller.loadingState.value = const Success(null);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('追番加载失败');
      await tester.pump();
      expect(find.text('追番加载失败'), findsOneWidget);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(controller.reloadCalls, 1);
    });

    testWidgets('ArticleListPage 走 PagedGridPage，排序切换映射到 reverseItems', (tester) async {
      Get.parameters = {'id': '1'};
      final controller = _ProbeArticleListController();
      Get.put<ArticleListController>(controller, tag: '1');

      await tester.pumpWidget(_host(const ArticleListPage()));
      await tester.pump();
      expect(_pagedFinder, findsOneWidget);
      expect(_paged(tester).loadMoreOnLastItem, isFalse);
      expect(_paged(tester).wantKeepAlive, isFalse);
      expect(_paged(tester).reverseItems, isFalse);
      expect(find.byType(SliverGrid), findsOneWidget, reason: 'Loading 走加高偏移的骨架');

      controller.loadingState.value = const Success(null);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('专栏加载失败');
      await tester.pump();
      expect(find.text('专栏加载失败'), findsOneWidget);

      controller.list.value = ArticleListInfo(
        id: 1,
        name: '测试文集',
        words: 0,
        read: 0,
        articlesCount: 0,
      );
      await tester.pump();
      expect(find.text('测试文集'), findsWidgets);

      await tester.tap(find.byType(PopupMenuButton<bool>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('倒序'));
      await tester.pumpAndSettle();
      expect(_paged(tester).reverseItems, isTrue);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(controller.reloadCalls, 1);
    });
  });
}
