import 'dart:io';

import 'package:piliplusplus/common/skeleton/msg_feed_top.dart';
import 'package:piliplusplus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/models/common/live/live_search_type.dart';
import 'package:piliplusplus/models/common/member/contribute_type.dart';
import 'package:piliplusplus/models_new/fav/fav_topic/topic_item.dart';
import 'package:piliplusplus/models_new/follow/data.dart';
import 'package:piliplusplus/models_new/follow/list.dart';
import 'package:piliplusplus/models_new/live/live_search/room_item.dart';
import 'package:piliplusplus/models_new/live/live_search/user_item.dart';
import 'package:piliplusplus/models_new/space/space/data.dart';
import 'package:piliplusplus/models_new/space/space_archive/item.dart';
import 'package:piliplusplus/pages/common/paged_grid_page.dart';
import 'package:piliplusplus/pages/fav/topic/controller.dart';
import 'package:piliplusplus/pages/fav/topic/view.dart';
import 'package:piliplusplus/pages/follow_type/controller.dart';
import 'package:piliplusplus/pages/follow_type/view.dart';
import 'package:piliplusplus/pages/live_search/child/controller.dart';
import 'package:piliplusplus/pages/live_search/child/view.dart';
import 'package:piliplusplus/pages/live_search/controller.dart';
import 'package:piliplusplus/pages/member/controller.dart';
import 'package:piliplusplus/pages/member_video/controller.dart';
import 'package:piliplusplus/pages/member_video/view.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

/// A5-B4 收尾：第三批迁移到 `PagedGridPage` 的 4 页离线 widget 测试。
///
/// 覆盖 `member_video` / `follow_type` / `fav/topic` / `live_search/child`：
/// 三态（Loading 骨架 / 空 Success / Error + 重试）、末项 `onLoadMore` 精确
/// 触发一次、页面保留的接线（padding / header / gridDelegate / keepAlive /
/// 自定义 `onRefresh`）。探针 controller 避免触网；item 用空封面/空头像模型
/// 走占位图，不依赖网络图片。
class _ProbeFollowController extends FollowTypeController {
  int loadMoreCalls = 0;
  int reloadCalls = 0;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<LoadingState<FollowData>> customGetData() async =>
      const Error('unused');

  @override
  Future<void> onLoadMore() async {
    loadMoreCalls++;
  }

  @override
  Future<void> onReload() async {
    reloadCalls++;
  }
}

class _TestFollowPage extends StatefulWidget {
  const _TestFollowPage({required this.controller});

  final _ProbeFollowController controller;

  @override
  State<_TestFollowPage> createState() => _TestFollowPageState();
}

class _TestFollowPageState extends FollowTypePageState<_TestFollowPage> {
  @override
  _ProbeFollowController get controller => widget.controller;

  @override
  PreferredSizeWidget? get appBar => null;
}

class _ProbeFavTopicController extends FavTopicController {
  int loadMoreCalls = 0;
  int reloadCalls = 0;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> onLoadMore() async {
    loadMoreCalls++;
  }

  @override
  Future<void> onReload() async {
    reloadCalls++;
  }
}

class _ProbeLiveSearchChildController extends LiveSearchChildController {
  _ProbeLiveSearchChildController(super.controller, super.searchType);

  int loadMoreCalls = 0;
  int reloadCalls = 0;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> onLoadMore() async {
    loadMoreCalls++;
  }

  @override
  Future<void> onReload() async {
    reloadCalls++;
  }
}

class _ProbeMemberController extends MemberController {
  _ProbeMemberController() : super(mid: 1);

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<LoadingState<SpaceData>> customGetData() async =>
      const Error('unused');
}

class _ProbeMemberVideoCtr extends MemberVideoCtr {
  _ProbeMemberVideoCtr({
    required super.heroTag,
    required super.type,
    required super.mid,
    required super.seasonId,
    required super.seriesId,
    super.username,
  });

  int loadMoreCalls = 0;
  int reloadCalls = 0;
  int refreshCalls = 0;
  int queryDataCalls = 0;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    queryDataCalls++;
  }

  @override
  Future<void> onRefresh() async {
    refreshCalls++;
  }

  @override
  Future<void> onLoadMore() async {
    loadMoreCalls++;
  }

  @override
  Future<void> onReload() async {
    reloadCalls++;
  }
}

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

SpaceArchiveItem _archive(String title) => SpaceArchiveItem.fromJson({
  'title': title,
  'cover': '',
  'bvid': 'BV1',
  'first_cid': 1,
  'duration': 0,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-paged-grid-wt-');
    Hive.init(tempDir.path);
    GStorage.setting = await Hive.openBox<dynamic>('setting');
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  setUp(() => Get.testMode = true);

  tearDown(Get.reset);

  group('FollowTypePageState（followed / follow_same / fan 共用基类）', () {
    testWidgets('三态委托 PagedGridPage 并保留 padding/骨架/keepAlive', (tester) async {
      final controller = _ProbeFollowController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(home: _TestFollowPage(controller: controller)),
      );
      await tester.pump();

      final pagedFinder = find.byType(PagedGridPage<FollowItemModel>);
      expect(pagedFinder, findsOneWidget);
      final paged = tester.widget<PagedGridPage<FollowItemModel>>(pagedFinder);
      expect(
        paged.padding,
        const EdgeInsets.only(left: 0, right: 0, bottom: 100),
      );
      expect(paged.wantKeepAlive, isFalse);
      expect(paged.gridDelegate, isNotNull);
      expect(find.byType(MsgFeedTopSkeleton), findsWidgets);

      controller.loadingState.value = const Success(<FollowItemModel>[]);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      controller.loadingState.value = const Error('关注列表失败');
      await tester.pump();
      expect(find.text('关注列表失败'), findsOneWidget);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(controller.reloadCalls, 1);
    });

    testWidgets('Success 渲染条目且仅末项触发一次 onLoadMore', (tester) async {
      final controller = _ProbeFollowController();
      addTearDown(controller.dispose);
      controller.loadingState.value = Success([
        FollowItemModel(mid: 1, uname: '关注用户A'),
        FollowItemModel(mid: 2, uname: '关注用户B'),
      ]);

      await tester.pumpWidget(
        MaterialApp(home: _TestFollowPage(controller: controller)),
      );
      await tester.pump();

      expect(find.text('关注用户A'), findsOneWidget);
      expect(find.text('关注用户B'), findsOneWidget);
      expect(controller.loadMoreCalls, 1);
    });
  });

  group('FavTopicPage', () {
    testWidgets('迁到 PagedGridPage 后三态等价', (tester) async {
      final probe = _ProbeFavTopicController();
      Get.put<FavTopicController>(probe);
      addTearDown(() => Get.delete<FavTopicController>(force: true));

      await tester.pumpWidget(_host(const FavTopicPage()));
      await tester.pump();

      final pagedFinder = find.byType(PagedGridPage<FavTopicItem>);
      expect(pagedFinder, findsOneWidget);
      final paged = tester.widget<PagedGridPage<FavTopicItem>>(pagedFinder);
      expect(paged.wantKeepAlive, isFalse);
      expect(paged.scrollController, probe.scrollController);
      expect(paged.gridDelegate, isNotNull);
      expect(find.byType(SizedBox), findsWidgets);

      probe.loadingState.value = const Success(<FavTopicItem>[]);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      probe.loadingState.value = const Error('话题加载失败');
      await tester.pump();
      expect(find.text('话题加载失败'), findsOneWidget);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(probe.reloadCalls, 1);
    });

    testWidgets('Success 渲染话题项且仅末项触发一次 onLoadMore', (tester) async {
      final probe = _ProbeFavTopicController();
      Get.put<FavTopicController>(probe);
      addTearDown(() => Get.delete<FavTopicController>(force: true));
      probe.loadingState.value = Success([
        FavTopicItem(id: 1, name: '话题A'),
        FavTopicItem(id: 2, name: '话题B'),
      ]);

      await tester.pumpWidget(_host(const FavTopicPage()));
      await tester.pump();

      expect(find.text('# 话题A'), findsOneWidget);
      expect(find.text('# 话题B'), findsOneWidget);
      expect(probe.loadMoreCalls, 1);
    });
  });

  group('LiveSearchChildPage', () {
    _ProbeLiveSearchChildController probe(
      LiveSearchController ctr,
      LiveSearchType type,
    ) {
      final child = _ProbeLiveSearchChildController(ctr, type);
      addTearDown(child.dispose);
      return child;
    }

    testWidgets('user 类型：三态等价且保留 padding=0/wantKeepAlive=false', (
      tester,
    ) async {
      final searchCtr = LiveSearchController();
      addTearDown(() {
        searchCtr.editingController.dispose();
        searchCtr.focusNode.dispose();
      });
      final child = probe(searchCtr, LiveSearchType.user);

      await tester.pumpWidget(
        _host(
          LiveSearchChildPage(
            controller: child,
            searchType: LiveSearchType.user,
          ),
        ),
      );
      await tester.pump();

      final pagedFinder = find.byType(PagedGridPage<dynamic>);
      expect(pagedFinder, findsOneWidget);
      final paged = tester.widget<PagedGridPage<dynamic>>(pagedFinder);
      expect(paged.padding, const EdgeInsets.only(bottom: 100));
      expect(paged.wantKeepAlive, isFalse);
      expect(paged.scrollController, child.scrollController);
      expect(find.byType(MsgFeedTopSkeleton), findsWidgets);

      child.loadingState.value = const Success<List<dynamic>?>(<dynamic>[]);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      child.loadingState.value = const Error('主播搜索失败');
      await tester.pump();
      expect(find.text('主播搜索失败'), findsOneWidget);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(child.reloadCalls, 1);
    });

    testWidgets('user 类型 Success 渲染用户项且仅末项触发一次 onLoadMore', (tester) async {
      final searchCtr = LiveSearchController();
      addTearDown(() {
        searchCtr.editingController.dispose();
        searchCtr.focusNode.dispose();
      });
      final child = probe(searchCtr, LiveSearchType.user);
      child.loadingState.value = Success<List<dynamic>?>([
        LiveSearchUserItemModel(
          roomid: 1,
          name: '主播A',
          liveStatus: 0,
          areaName: '分区',
          fansNum: 0,
        ),
        LiveSearchUserItemModel(
          roomid: 2,
          name: '主播B',
          liveStatus: 0,
          areaName: '分区',
          fansNum: 0,
        ),
      ]);

      await tester.pumpWidget(
        _host(
          LiveSearchChildPage(
            controller: child,
            searchType: LiveSearchType.user,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('主播A'), findsOneWidget);
      expect(find.text('主播B'), findsOneWidget);
      expect(child.loadMoreCalls, 1);
    });

    testWidgets('room 类型：保留 padding=12 且 Success 走房间卡片', (tester) async {
      final searchCtr = LiveSearchController();
      addTearDown(() {
        searchCtr.editingController.dispose();
        searchCtr.focusNode.dispose();
      });
      final child = probe(searchCtr, LiveSearchType.room);
      child.loadingState.value = Success<List<dynamic>?>([
        LiveSearchRoomItemModel(
          roomid: 1,
          cover: '',
          title: '房间A',
          name: '主播A',
        ),
      ]);

      await tester.pumpWidget(
        _host(
          LiveSearchChildPage(
            controller: child,
            searchType: LiveSearchType.room,
          ),
        ),
      );
      await tester.pump();

      final paged = tester.widget<PagedGridPage<dynamic>>(
        find.byType(PagedGridPage<dynamic>),
      );
      expect(
        paged.padding,
        const EdgeInsets.only(top: 12, left: 12, right: 12, bottom: 100),
      );
      expect(find.text('房间A'), findsOneWidget);
      expect(child.loadMoreCalls, 1);
    });
  });

  group('MemberVideo', () {
    const heroTag = 'paged-grid-wt-member';
    const videoTag = '${heroTag}videonullnull';
    const seasonTag = '${heroTag}seasonnullnull';

    _ProbeMemberVideoCtr putProbe(ContributeType type) {
      final probe = _ProbeMemberVideoCtr(
        heroTag: heroTag,
        type: type,
        mid: 1,
        seasonId: null,
        seriesId: null,
        username: 'UP',
      );
      Get.put<MemberVideoCtr>(
        probe,
        tag: type == ContributeType.season ? seasonTag : videoTag,
      );
      addTearDown(() {
        Get.delete<MemberVideoCtr>(
          tag: type == ContributeType.season ? seasonTag : videoTag,
          force: true,
        );
      });
      return probe;
    }

    void putMember() {
      final member = _ProbeMemberController()..username = 'UP';
      Get.put<MemberController>(member, tag: heroTag);
      addTearDown(
        () => Get.delete<MemberController>(tag: heroTag, force: true),
      );
    }

    testWidgets('迁到 PagedGridPage 并保留 header/骨架/physics/refreshKey/onRefresh', (
      tester,
    ) async {
      putMember();
      final probe = putProbe(ContributeType.video);

      await tester.pumpWidget(
        _host(
          const MemberVideo(
            type: ContributeType.video,
            heroTag: heroTag,
            mid: 1,
          ),
        ),
      );
      await tester.pump();

      final pagedFinder = find.byType(PagedGridPage<SpaceArchiveItem>);
      expect(pagedFinder, findsOneWidget);
      final paged = tester.widget<PagedGridPage<SpaceArchiveItem>>(pagedFinder);
      expect(paged.padding, const EdgeInsets.only(bottom: 100));
      expect(paged.gridDelegate, isNotNull);
      expect(paged.header, isNotNull);
      expect(paged.loadMoreOnLastItem, isTrue);
      expect(paged.isClampingScrollPhysics, isTrue);
      expect(paged.wantKeepAlive, isFalse);
      expect(paged.physics, isNotNull);
      expect(paged.refreshKey, probe.refreshKey);
      expect(paged.onRefresh, isNotNull);

      // Loading 态只渲染骨架（不带 header）。
      expect(find.byType(SliverGrid), findsOneWidget);
      expect(find.text('pubdate'), findsNothing);

      // 覆盖的 onRefresh 走页面的 _onRefresh 分支，而不是默认 controller.onRefresh。
      await paged.onRefresh!.call();
      expect(probe.refreshCalls, 1);

      probe.loadingState.value = const Success(<SpaceArchiveItem>[]);
      await tester.pump();
      expect(find.text('没有数据'), findsOneWidget);

      probe.loadingState.value = const Error('投稿加载失败');
      await tester.pump();
      expect(find.text('投稿加载失败'), findsOneWidget);

      await tester.tap(find.text('点击重试'));
      await tester.pump();
      expect(probe.reloadCalls, 1);

      // 定位模式（REVIEW-B5 P2-2）：下拉走 _loadPrevAndKeepPos 的 queryData，
      // 而不是 controller.onRefresh()。
      probe.refreshCalls = 0;
      probe.loadingState.value = const Success(<SpaceArchiveItem>[]);
      probe
        ..isLoadPrevious = true
        ..hasPrev = true;
      await paged.onRefresh!.call();
      expect(probe.queryDataCalls, 1);
      expect(probe.refreshCalls, 0, reason: '保留上一页分支不得再调 onRefresh');
    });

    testWidgets('Success 渲染条目 + header 且仅末项触发一次 onLoadMore', (tester) async {
      putMember();
      final probe = putProbe(ContributeType.video);
      probe.loadingState.value = Success([
        _archive('视频A'),
        _archive('视频B'),
      ]);

      await tester.pumpWidget(
        _host(
          const MemberVideo(
            type: ContributeType.video,
            heroTag: heroTag,
            mid: 1,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('视频A'), findsOneWidget);
      expect(find.text('视频B'), findsOneWidget);
      expect(find.byType(SliverFloatingHeaderWidget), findsOneWidget);
      expect(probe.loadMoreCalls, 1);
    });

    testWidgets('season 类型不触发末项 onLoadMore（保留旧条件）', (tester) async {
      putMember();
      final probe = putProbe(ContributeType.season);
      probe.loadingState.value = Success([
        _archive('合集A'),
        _archive('合集B'),
      ]);

      await tester.pumpWidget(
        _host(
          const MemberVideo(
            type: ContributeType.season,
            heroTag: heroTag,
            mid: 1,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('合集A'), findsOneWidget);
      expect(find.text('合集B'), findsOneWidget);
      expect(probe.loadMoreCalls, 0);
    });
  });
}
