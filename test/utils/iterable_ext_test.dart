import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/utils/extension/iterable_ext.dart';
import 'package:piliplusplus/utils/global_data.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_pref.dart';

import 'fake_box.dart';

/// A5-B1：`whereNotBlocked` 归位到 `utils/extension/iterable_ext.dart`，
/// 与 `IterableExt` 合并为单一扩展，不再有 `global_data.dart` 同名扩展冲突。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBox<dynamic> setting;
  late FakeBox<dynamic> video;
  late FakeBox<dynamic> localCache;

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
  });

  test('whereNotBlocked 按 GlobalData().blackMids 过滤', () {
    Pref.setBlackMid(2);
    final list = <Map<String, Object?>>[
      {'mid': 1},
      {'mid': 2},
      {'mid': 3},
    ];

    expect(
      list.whereNotBlocked((e) => e['mid']).map((e) => e['mid']).toList(),
      [1, 3],
    );
  });

  test('归位后 IterableExt 原有成员仍可用', () {
    expect(<int>[1, 2, 3].reduceOrNull((a, b) => a + b), 6);
    expect([1, 2, 3, 4, 5].mapChunked(2, (e) => e * 10).toList(), [
      [10, 20],
      [30, 40],
      [50],
    ]);
  });
}
