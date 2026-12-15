import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:piliplusplus/models/common/mine_tab_type.dart';
import 'package:piliplusplus/models/common/nav_bar_config.dart';
import 'package:piliplusplus/models/common/reply/reply_sort_type.dart';
import 'package:piliplusplus/models/common/sponsor_block/skip_type.dart';
import 'package:piliplusplus/utils/pref_decode.dart';
import 'package:piliplusplus/utils/storage.dart';
// 故意只 import storage_key.dart：下面用到 AccountScopedKey / WatchProgressStore /
// HistoryPauseStore / ReplyCache 全部靠它的 `export 'cache_keys.dart'` 兼容导出。
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';

/// Batch17 W8：`storage_pref.dart` 的解码/清洗 helpers 拆到 `PrefDecode`、
/// `storage_key.dart` 的账号维度类拆到 `cache_keys.dart`，两者都必须行为等价。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - `Pref.sanitizeEnumIndexPrefs` 不再委托 `PrefDecode`（或清洗逻辑漏改）：
///   第一组「落盘清洗仍生效」红；
/// - `PrefDecode.atIndex/atIndexSet/indexList/byName*` 改用裸 `values[raw]`：
///   第二组直接调用断言红；
/// - `storage_key.dart` 去掉 `export 'cache_keys.dart'`：本文件编译失败（第一组
///   的 `AccountScopedKey` 等未定义）；
/// - 把 helper 实现复制回 `storage_pref.dart`（双份实现）：第三组源码断言红。
void main() {
  late Directory tempDir;
  late Box<dynamic> setting;
  late Box<dynamic> video;
  late Box<dynamic> localCache;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('piliplus-w8-pref-decode-');
    Hive.init(tempDir.path);
    setting = await Hive.openBox<dynamic>('setting');
    video = await Hive.openBox<dynamic>('video');
    localCache = await Hive.openBox<dynamic>('localCache');
    // `Pref` 的静态箱只读 GStorage 的字段，测试注入后即可纯 Dart 驱动生产 getter。
    GStorage.setting = setting;
    GStorage.video = video;
    GStorage.localCache = localCache;
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await setting.clear();
    await video.clear();
    await localCache.clear();
  });

  group('PrefDecode 的直接行为（等价搬迁）', () {
    test('atIndex：非 int / 越界 / 负数回落 def，合法下标取对应值', () {
      expect(
        PrefDecode.atIndex(1, ReplySortType.values, ReplySortType.time),
        ReplySortType.hot,
      );
      expect(
        PrefDecode.atIndex(0, ReplySortType.values, ReplySortType.hot),
        ReplySortType.time,
      );
      expect(
        PrefDecode.atIndex(999, ReplySortType.values, ReplySortType.hot),
        ReplySortType.hot,
      );
      expect(
        PrefDecode.atIndex(-1, ReplySortType.values, ReplySortType.hot),
        ReplySortType.hot,
      );
      expect(
        PrefDecode.atIndex('1', ReplySortType.values, ReplySortType.hot),
        ReplySortType.hot,
      );
      expect(
        PrefDecode.atIndex(null, ReplySortType.values, ReplySortType.hot),
        ReplySortType.hot,
      );
    });

    test('byName / byNameOrNull：未知名字回落 def / null', () {
      expect(
        PrefDecode.byName('time', ReplySortType.values, ReplySortType.hot),
        ReplySortType.time,
      );
      expect(
        PrefDecode.byName('nope', ReplySortType.values, ReplySortType.hot),
        ReplySortType.hot,
      );
      expect(PrefDecode.byNameOrNull('nope', ReplySortType.values), isNull);
      expect(
        PrefDecode.byNameOrNull('time', ReplySortType.values),
        ReplySortType.time,
      );
    });

    test('atIndexSet：逐元素过滤、全坏回落 def、空列表保持空', () {
      expect(
        PrefDecode.atIndexSet(
          [0, 999, 'x'],
          MineTabType.values,
          MineTabType.kDefault,
        ),
        {MineTabType.favorite},
      );
      expect(
        PrefDecode.atIndexSet([999], MineTabType.values, MineTabType.kDefault),
        MineTabType.kDefault,
      );
      expect(
        PrefDecode.atIndexSet(
          <dynamic>[],
          MineTabType.values,
          MineTabType.kDefault,
        ),
        isEmpty,
      );
      expect(
        PrefDecode.atIndexSet(
          'not-a-list',
          MineTabType.values,
          MineTabType.kDefault,
        ),
        MineTabType.kDefault,
      );
    });

    test('indexList：非 List / 全坏回落全量默认下标，否则逐元素过滤', () {
      final length = NavigationBarType.values.length;
      expect(
        PrefDecode.indexList(null, length),
        List<int>.generate(length, (i) => i),
      );
      expect(
        PrefDecode.indexList([999, -1], length),
        List<int>.generate(length, (i) => i),
      );
      expect(PrefDecode.indexList([999, 2], length), [2]);
      expect(PrefDecode.indexList([0, 1], length), [0, 1]);
    });
  });

  group('Pref.sanitizeEnumIndexPrefs 委托仍清洗坏值', () {
    test('setting 箱标量越界删键、List 坏元素过滤', () {
      setting
        ..put(SettingBoxKey.memberTab, 999)
        ..put(SettingBoxKey.navBarSort, [999, 2])
        ..put(SettingBoxKey.mineTabs, [999]);
      video.put(VideoBoxKey.playRepeat, 999);

      Pref.sanitizeEnumIndexPrefs();

      expect(setting.containsKey(SettingBoxKey.memberTab), isFalse);
      expect(setting.get(SettingBoxKey.navBarSort), [2]);
      expect(setting.containsKey(SettingBoxKey.mineTabs), isFalse);
      expect(video.containsKey(VideoBoxKey.playRepeat), isFalse);
      // 清洗后 getter 回落默认值而不是抛。
      expect(Pref.memberTab.name, 'def');
      expect(Pref.navBarSort, [2]);
      expect(Pref.mineTabs, MineTabType.kDefault);
      expect(Pref.playRepeat.name, 'pause');
    });

    test('合法值不被改写（行为逐位不变）', () {
      setting
        ..put(SettingBoxKey.navBarSort, [0, 1])
        ..put(SettingBoxKey.memberTab, 1)
        ..put(SettingBoxKey.blockSettings, [0, 3, 1]);
      video.put(VideoBoxKey.playRepeat, 0);

      Pref.sanitizeEnumIndexPrefs();

      expect(setting.get(SettingBoxKey.navBarSort), [0, 1]);
      expect(setting.get(SettingBoxKey.memberTab), 1);
      expect(setting.get(SettingBoxKey.blockSettings), [0, 3, 1]);
      expect(video.get(VideoBoxKey.playRepeat), 0);
    });

    test('blockSettings 位置编码：坏值就地回默认，合法项不前移', () {
      setting.put(SettingBoxKey.blockSettings, [0, 999, 2, 4]);

      Pref.sanitizeEnumIndexPrefs();

      expect(setting.get(SettingBoxKey.blockSettings), [
        0,
        SkipType.skipOnce.index,
        2,
        4,
      ]);
    });

    test('Pref getter 的解码仍走 PrefDecode（越界回默认不抛）', () {
      setting
        ..put(SettingBoxKey.pageTransition, 999)
        ..put(SettingBoxKey.replySortType, 'hot');

      expect(() => Pref.pageTransition, returnsNormally);
      expect(Pref.pageTransition.name, 'native');
      expect(Pref.replySortType, ReplySortType.hot);
    });
  });

  group('storage_key.dart 兼容导出（cache_keys.dart 搬迁）', () {
    test('AccountScopedKey / ReplyCache 常量与纯函数可用', () {
      expect(AccountScopedKey.watchProgress(mid: 7, cid: 3), '7_3');
      expect(AccountScopedKey.watchProgress(mid: 0, cid: 3), '3');
      expect(AccountScopedKey.historyPause(7), 'historyPause_7');
      expect(AccountScopedKey.historyPause(0), 'historyPause');
      expect(AccountScopedKey.reply(mid: 7, id: '117'), '7_117');
      expect(AccountScopedKey.isLegacy('117'), isTrue);
      expect(AccountScopedKey.isLegacy('7_117'), isFalse);
      expect(AccountScopedKey.ownedBy('7_117', 7), isTrue);
      expect(AccountScopedKey.ownedBy('7_117', 8), isFalse);
      expect(ReplyCache.defaultCapacity, 200);
      expect(ReplyCache.capacityOf(0), 200);
      expect(ReplyCache.capacityOf(5), 5);
    });

    test('LocalCacheKey 同样经 storage_key.dart 的 export 可见', () {
      expect(LocalCacheKey.historyPause, 'historyPause');
      expect(LocalCacheKey.blackMids, 'blackMids');
      expect(LocalCacheKey.danmakuFilterRules, 'danmakuFilterRules');
      expect(LocalCacheKey.mixinKey, 'mixinKey');
      expect(LocalCacheKey.timeStamp, 'timeStamp');
    });

    test('HistoryPauseStore / WatchProgressStore 读写语义不变', () async {
      expect(HistoryPauseStore.read(localCache, mid: 9), isFalse);
      await HistoryPauseStore.save(localCache, mid: 9, paused: true);
      expect(HistoryPauseStore.read(localCache, mid: 9), isTrue);

      final progress = await Hive.openBox<int>('watchProgressW8');
      addTearDown(progress.close);
      await WatchProgressStore.save(progress, mid: 7, cid: 3, progress: 42);
      expect(WatchProgressStore.read(progress, mid: 7, cid: 3), 42);
      expect(WatchProgressStore.read(progress, mid: 7, cid: 99), isNull);
    });
  });

  group('源码边界：helper 已迁出、新文件非空', () {
    test('新文件存在且非空（非空自检）', () {
      for (final path in const [
        'lib/utils/pref_decode.dart',
        'lib/utils/cache_keys.dart',
      ]) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: '$path 应存在');
        final src = file.readAsStringSync();
        expect(src.trim().length, greaterThan(500), reason: '$path 不能是空壳');
      }
    });

    test('storage_pref.dart 不再内联解码/清洗 helper 定义', () {
      final src = File('lib/utils/storage_pref.dart').readAsStringSync();
      for (final def in const [
        'static T _atIndex',
        'static T _byName',
        'static T? _byNameOrNull',
        'static Set<T> _atIndexSet',
        'static List<int> _indexList',
        'static void _sanitizeBox',
        'static final Map<String, int> _indexBounds',
        'static final Map<String, int> _videoIndexBounds',
        'static final Map<String, int> _indexListBounds',
      ]) {
        expect(
          src.contains(def),
          isFalse,
          reason: 'storage_pref.dart 不应再内联 `$def`（实现在 pref_decode.dart）',
        );
      }
      // 仍委托 PrefDecode，且 getter 调用点已改调 PrefDecode（非空自检防假绿）。
      expect(
        RegExp(r'PrefDecode\.sanitizeEnumIndexPrefs\(_setting,\s*_video\)')
            .hasMatch(src),
        isTrue,
        reason: 'sanitizeEnumIndexPrefs 应委托 PrefDecode 并传入私有箱',
      );
      expect(
        RegExp(
          r'PrefDecode\.(atIndex|atIndexSet|indexList|byName|byNameOrNull)\(',
        ).allMatches(src).length,
        greaterThan(20),
        reason: 'getter 的解码调用应已全部改走 PrefDecode',
      );
      expect(
        RegExp(r'static [^\n]*? get \w+').allMatches(src).length,
        greaterThan(200),
        reason: 'Pref 公开 getter 数量未缩水',
      );
    });

    test('pref_decode.dart 承载 PrefDecode 与 bounds/清洗实现', () {
      final src = File('lib/utils/pref_decode.dart').readAsStringSync();
      for (final needle in const [
        'abstract final class PrefDecode',
        'static T atIndex<T>(',
        'static T byName<T extends Enum>(',
        'static T? byNameOrNull<T extends Enum>(',
        'static Set<T> atIndexSet<T>(',
        'static List<int> indexList(',
        'static void sanitizeEnumIndexPrefs(Box setting, Box video)',
        'static final Map<String, int> _indexBounds',
        'static final Map<String, int> _videoIndexBounds',
        'static final Map<String, int> _indexListBounds',
        'static void _sanitizeBox(Box box, Map<String, int> bounds)',
      ]) {
        expect(
          src.contains(needle),
          isTrue,
          reason: 'pref_decode.dart 缺少 `$needle`',
        );
      }
    });

    test('cache_keys.dart 承载四个账号维度类，storage_key.dart 只留兼容导出', () {
      final cache = File('lib/utils/cache_keys.dart').readAsStringSync();
      final key = File('lib/utils/storage_key.dart').readAsStringSync();
      expect(cache, isNotEmpty, reason: 'cache_keys.dart 不能为空');
      expect(key, isNotEmpty, reason: 'storage_key.dart 不能为空');
      for (final cls in const [
        'abstract final class AccountScopedKey',
        'abstract final class WatchProgressStore',
        'abstract final class HistoryPauseStore',
        'class ReplyCache',
      ]) {
        expect(
          cache.contains(cls),
          isTrue,
          reason: 'cache_keys.dart 缺少 `$cls`',
        );
      }
      // LocalCacheKey 与四个账号维度类一起迁入 cache_keys.dart。
      expect(
        cache.contains('abstract final class LocalCacheKey'),
        isTrue,
        reason: 'cache_keys.dart 应承载 LocalCacheKey',
      );
      expect(
        cache.contains('storage_key.dart'),
        isFalse,
        reason: 'cache_keys.dart 不应再 import storage_key.dart（断库环）',
      );
      expect(
        key.contains("export 'package:piliplusplus/utils/cache_keys.dart';"),
        isTrue,
        reason: 'storage_key.dart 应保留 cache_keys.dart 的兼容导出',
      );
      for (final cls in const [
        'class AccountScopedKey',
        'class WatchProgressStore',
        'class HistoryPauseStore',
        'class ReplyCache',
        'class LocalCacheKey',
      ]) {
        expect(
          key.contains(cls),
          isFalse,
          reason: 'storage_key.dart 不应再定义 `$cls`（已搬到 cache_keys.dart）',
        );
      }
      // storage_key.dart 仍保留 key 常量类（非空自检）。
      expect(key.contains('abstract final class SettingBoxKey'), isTrue);
      expect(key.contains('abstract final class VideoBoxKey'), isTrue);
    });
  });
}
