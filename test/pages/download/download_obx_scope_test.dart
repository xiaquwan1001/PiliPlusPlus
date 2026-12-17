import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piliplusplus/common/widgets/flutter/pop_scope.dart' as ps;
import 'package:piliplusplus/models_new/download/bili_download_entry_info.dart';
import 'package:piliplusplus/models_new/download/download_info.dart';
import 'package:piliplusplus/pages/download/detail/view.dart';
import 'package:piliplusplus/pages/download/detail/widgets/item.dart';
import 'package:piliplusplus/pages/download/download/controller.dart';
import 'package:piliplusplus/pages/download/download/view.dart';
import 'package:piliplusplus/pages/download/download/widgets/page.dart';
import 'package:piliplusplus/pages/download/downloading/view.dart';
import 'package:piliplusplus/pages/download/page/view.dart';
import 'package:piliplusplus/services/download/download_service.dart';
import 'package:piliplusplus/utils/accounts/account.dart';
import 'package:piliplusplus/utils/storage.dart';

import '../../utils/fake_box.dart';

/// A2-02：4 个下载页的整页 Obx 收窄为「外层只包 popScope/AppBar，列表网格
/// 单独随 enableMultiSelect 重建」后的回归 + 重建域探针。
///
/// 断言两件事：
/// 1. 行为等价：切到多选后 AppBar 切为多选栏、PopScope.canPop 变 false、
///    列表项点击进入多选选中（DetailItem 闭包拿到新的 enableMultiSelect）；
/// 2. 重建域收窄：切多选时 body 的 CustomScrollView 为同一实例（未重建），
///    而网格/列表项仍按需重建。

/// 不扫描真实下载目录的 DownloadService。
class _ProbeDownloadService extends DownloadService {
  _ProbeDownloadService() {
    waitForInitialization = Future.value();
  }

  @override
  // ignore: must_call_super
  void onInit() {
    waitForInitialization = Future.value();
  }
}

/// 不自动 _loadList 的 DownloadController，由测试直接塞 seasons。
class _ProbeDownloadController extends DownloadController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

BiliDownloadEntryInfo _entry(
  int cid, {
  bool isCompleted = false,
  int avid = 100,
  int page = 1,
}) =>
    BiliDownloadEntryInfo(
        isCompleted: isCompleted,
        totalBytes: 1000,
        downloadedBytes: 300,
        title: '视频$cid',
        cover: '',
        preferedVideoQuality: 80,
        guessedTotalBytes: 1000,
        totalTimeMilli: 60000,
        danmakuCount: 0,
        avid: avid,
        bvid: 'BV1test',
        pageData: PageInfo(cid: cid, page: page, hasAlias: false, tid: 0),
      )
      ..pageDirPath = '/tmp/piliplus-fake/$avid'
      ..entryDirPath = '/tmp/piliplus-fake/$avid/c_$cid';

bool _canPop(WidgetTester tester) => tester
    .widget<ps.PopScope>(
      find.byWidgetPredicate((widget) => widget is ps.PopScope),
    )
    .canPop;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    // DetailItem 在 progress != null 时读 Accounts.video.mid；必须先在匿名
    // 单例首次构造前替换 fetchBuvid，避免测试期真的发 buvid 请求/留 Timer。
    AnonymousAccount.fetchBuvid = (account) async {};
    GStorage.setting = FakeBox<dynamic>('setting');
    GStorage.watchProgress = FakeBox<int>('watchProgress');
  });

  setUp(() {
    Get.testMode = true;
    final setting = GStorage.setting as FakeBox<dynamic>;
    setting.data.clear();
    (GStorage.watchProgress as FakeBox<int>).data.clear();
  });

  tearDown(() {
    Get.reset();
    Get.routing.args = null;
    Get.parameters = {};
  });

  Future<void> pumpInGetApp(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(GetMaterialApp(home: home));
    await tester.pump();
  }

  group('DownloadingPage', () {
    testWidgets('切多选：popScope/AppBar 更新、body 未重建、点击条目进入多选', (
      tester,
    ) async {
      final service = _ProbeDownloadService();
      Get.put<DownloadService>(service);
      final entry = _entry(1, isCompleted: true);
      service.waitDownloadQueue.add(entry);

      await pumpInGetApp(tester, const DownloadingPage());

      expect(find.text('正在缓存'), findsOneWidget);
      expect(find.byType(DetailItem), findsOneWidget);
      expect(_canPop(tester), isTrue);
      final scrollBefore = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );

      await tester.tap(find.byIcon(Icons.edit_note));
      await tester.pump();

      expect(_canPop(tester), isFalse);
      expect(find.text('已选: 0'), findsOneWidget);
      expect(
        identical(
          tester.widget<CustomScrollView>(find.byType(CustomScrollView)),
          scrollBefore,
        ),
        isTrue,
        reason: 'body 子树在重建域外（同一 CustomScrollView 实例）',
      );

      // DetailItem 闭包必须拿到新的 enableMultiSelect=true：点条目应选中而非跳转。
      await tester.tap(find.text('视频1'));
      await tester.pump();

      expect(entry.checked, isTrue);
      expect(find.text('已选: 1'), findsOneWidget);
    });
  });

  group('DownloadDetailPage', () {
    testWidgets('切多选：body 未重建、点击条目进入多选', (tester) async {
      final service = _ProbeDownloadService();
      Get.put<DownloadService>(service);
      final controller = _ProbeDownloadController();
      Get.put<DownloadController>(controller);
      final entry = _entry(11, isCompleted: true);
      final page = DownloadPageInfo(
        pageId: 'p1',
        dirPath: '/tmp/piliplus-fake/100/p1',
        title: 'P1',
        cover: '',
        sortKey: 1,
        entries: [entry],
      );
      controller.seasons.value = [
        DownloadSeasonInfo(seasonInfo: null, pageId: 'p1', pages: [page]),
      ];
      final progress = ChangeNotifier();
      addTearDown(progress.dispose);

      await pumpInGetApp(
        tester,
        DownloadDetailPage(pageId: 'p1', title: '详情页', progress: progress),
      );

      expect(find.text('详情页'), findsOneWidget);
      expect(find.byType(DetailItem), findsOneWidget);
      final scrollBefore = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );

      await tester.tap(find.byIcon(Icons.edit_note));
      await tester.pump();

      expect(_canPop(tester), isFalse);
      expect(find.text('已选: 0'), findsOneWidget);
      expect(
        identical(
          tester.widget<CustomScrollView>(find.byType(CustomScrollView)),
          scrollBefore,
        ),
        isTrue,
        reason: 'body 子树在重建域外（同一 CustomScrollView 实例）',
      );

      await tester.tap(find.text('视频11'));
      await tester.pump();

      expect(entry.checked, isTrue);
      expect(find.text('已选: 1'), findsOneWidget);
    });
  });

  group('DownloadPagePage', () {
    testWidgets('切多选：单条目 DetailItem 点击进入多选，body 未重建', (tester) async {
      final service = _ProbeDownloadService();
      Get.put<DownloadService>(service);
      final controller = _ProbeDownloadController();
      Get.put<DownloadController>(controller);
      final seasonInfo = SeasonInfo(
        index: 0,
        id: 7,
        title: '合集A',
        cover: '',
        mid: 1,
        uname: 'UP',
      );
      final entry = _entry(21, isCompleted: true);
      final page = DownloadPageInfo(
        pageId: 'p21',
        dirPath: '/tmp/piliplus-fake/100/p21',
        title: 'P21',
        cover: '',
        sortKey: 1,
        entries: [entry],
      );
      controller.seasons.value = [
        DownloadSeasonInfo(
          seasonInfo: seasonInfo,
          pageId: 'p21',
          pages: [page],
        ),
      ];
      final progress = ChangeNotifier();
      addTearDown(progress.dispose);

      await pumpInGetApp(
        tester,
        DownloadPagePage(seasonInfo: seasonInfo, progress: progress),
      );

      expect(find.text('合集A'), findsOneWidget);
      expect(find.byType(DetailItem), findsOneWidget);
      final scrollBefore = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );

      await tester.tap(find.byIcon(Icons.edit_note));
      await tester.pump();

      expect(_canPop(tester), isFalse);
      expect(find.text('已选: 0'), findsOneWidget);
      expect(
        identical(
          tester.widget<CustomScrollView>(find.byType(CustomScrollView)),
          scrollBefore,
        ),
        isTrue,
        reason: 'body 子树在重建域外（同一 CustomScrollView 实例）',
      );

      await tester.tap(find.text('视频21'));
      await tester.pump();

      expect(page.checked, isTrue);
      expect(find.text('已选: 1'), findsOneWidget);
    });

    testWidgets('切多选：PageInfoItem.enableMultiSelect 随网格重建更新', (tester) async {
      final service = _ProbeDownloadService();
      Get.put<DownloadService>(service);
      final controller = _ProbeDownloadController();
      Get.put<DownloadController>(controller);
      final seasonInfo = SeasonInfo(
        index: 0,
        id: 8,
        title: '合集B',
        cover: '',
        mid: 1,
        uname: 'UP',
      );
      final page = DownloadPageInfo(
        pageId: 'p22',
        dirPath: '/tmp/piliplus-fake/100/p22',
        title: 'P22',
        cover: '',
        sortKey: 1,
        entries: [
          _entry(22, page: 1),
          _entry(23, page: 2),
        ],
      );
      controller.seasons.value = [
        DownloadSeasonInfo(
          seasonInfo: seasonInfo,
          pageId: 'p22',
          pages: [page],
        ),
      ];
      final progress = ChangeNotifier();
      addTearDown(progress.dispose);

      await pumpInGetApp(
        tester,
        DownloadPagePage(seasonInfo: seasonInfo, progress: progress),
      );

      PageInfoItem pageItem() => tester.widget<PageInfoItem>(
        find.byWidgetPredicate((widget) => widget is PageInfoItem),
      );
      expect(pageItem().enableMultiSelect, isFalse);

      await tester.tap(find.byIcon(Icons.edit_note));
      await tester.pump();

      expect(
        pageItem().enableMultiSelect,
        isTrue,
        reason: '网格内 PageInfoItem 必须拿到新的 enableMultiSelect 入参',
      );
    });
  });

  group('DownloadPage', () {
    testWidgets('切多选：body 未重建、点击条目进入多选', (tester) async {
      final service = _ProbeDownloadService();
      Get.put<DownloadService>(service);
      final entry = _entry(31, isCompleted: true);
      service.downloadList.add(entry);

      await pumpInGetApp(tester, const DownloadPage());
      await tester.pump();
      await tester.pump();

      expect(find.text('离线缓存'), findsOneWidget);
      expect(find.byType(DetailItem), findsOneWidget);
      final scrollBefore = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );

      await tester.tap(find.byIcon(Icons.edit_note));
      await tester.pump();

      expect(_canPop(tester), isFalse);
      expect(find.text('已选: 0'), findsOneWidget);
      expect(
        identical(
          tester.widget<CustomScrollView>(find.byType(CustomScrollView)),
          scrollBefore,
        ),
        isTrue,
        reason: 'body 子树在重建域外（同一 CustomScrollView 实例）',
      );

      await tester.tap(find.text('视频31'));
      await tester.pump();

      expect(find.text('已选: 1'), findsOneWidget);
    });
  });
}
