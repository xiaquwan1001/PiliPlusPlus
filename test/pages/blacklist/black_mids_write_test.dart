import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/pages/blacklist/controller.dart';
import 'package:piliplusplus/utils/global_data.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';

import '../../utils/fake_box.dart';

/// A3-03 黑名单增删立即写箱 + `Pref.blackMids` setter 同步 `GlobalData`。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - 屏蔽页增删只改内存 Set（不走 `Pref.setBlackMid/removeBlackMid` 写箱）：
///   第一/二组「动作后箱内立即含/移除该 mid」红；
/// - `Pref.blackMids` setter 只 put 箱、不赋值 `GlobalData().blackMids`：
///   最后一组「setter 同步内存引用」红。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBox<dynamic> setting;
  late FakeBox<dynamic> video;
  late FakeBox<dynamic> localCache;
  late BlackListController controller;

  Set<int> boxedMids() =>
      Set<int>.from(localCache.get(LocalCacheKey.blackMids) ?? const <int>{});

  setUpAll(() {
    setting = FakeBox<dynamic>('setting');
    video = FakeBox<dynamic>('video');
    localCache = FakeBox<dynamic>('localCache');
    GStorage.setting = setting;
    GStorage.video = video;
    GStorage.localCache = localCache;
  });

  setUp(() {
    setting.data.clear();
    video.data.clear();
    localCache.data.clear();
    GlobalData().blackMids = <int>{};
    controller = BlackListController();
  });

  test('屏蔽用户：立即写箱并同步 GlobalData().blackMids', () {
    controller.blockMid(42);

    expect(boxedMids(), contains(42), reason: '不等 onClose 才落盘，进程被杀也不丢');
    expect(GlobalData().blackMids, contains(42));
    expect(controller.blackMids, contains(42));
  });

  test('移除用户：立即从箱与内存移除，不存在返回 false', () {
    controller.blockMid(42);

    expect(controller.unblockMid(42), isTrue);
    expect(boxedMids(), isNot(contains(42)));
    expect(GlobalData().blackMids, isNot(contains(42)));

    expect(controller.unblockMid(42), isFalse, reason: '不存在时不应误报移除成功');
    expect(boxedMids(), isEmpty);
  });

  test('批量导入立即写箱且去重', () {
    controller
      ..blockMid(1)
      ..blockMids(<int>[1, 2, 3]);

    expect(boxedMids(), {1, 2, 3});
    expect(GlobalData().blackMids, {1, 2, 3});
  });

  test('Pref.blackMids setter 同步 GlobalData().blackMids', () {
    final gd = GlobalData()..blackMids = <int>{8};

    Pref.blackMids = <int>{9, 10};

    expect(gd.blackMids, {9, 10}, reason: 'setter 必须把新集合写回 GlobalData 引用');
    expect(boxedMids(), {9, 10});
    expect(Pref.blackMids, {9, 10});
  });
}
