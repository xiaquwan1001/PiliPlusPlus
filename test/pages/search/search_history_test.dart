import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/common/constants.dart';
import 'package:piliplusplus/pages/search/controller.dart';
import 'package:piliplusplus/utils/cache_keys.dart';
import 'package:piliplusplus/utils/config_archive.dart';
import 'package:piliplusplus/utils/storage.dart';

import '../../utils/fake_box.dart';

/// A3-06 搜索历史唯一写入口：`saveSearchHistory` 统一截断到 100 条后落盘。
///
/// 阴性对照（改回旧实现 → 本文件变红）：
/// - 去掉截断：第一组「超限只保留前 100 条」红、第三组 config_archive 导入红；
/// - 写点绕过 `saveSearchHistory` 直接 `GStorage.historyWord.put`：
///   第四组「全仓仅 saveSearchHistory 内有 historyWord.put」红。
Uint8List _buildZip(Map<String, String> entries) {
  final archive = Archive();
  entries.forEach((name, content) {
    archive.add(ArchiveFile.string(name, content));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBox<dynamic> setting;
  late FakeBox<dynamic> video;
  late FakeBox<dynamic> localCache;
  late FakeBox<dynamic> historyWord;

  setUpAll(() {
    setting = FakeBox<dynamic>('setting');
    video = FakeBox<dynamic>('video');
    localCache = FakeBox<dynamic>('localCache');
    historyWord = FakeBox<dynamic>('historyWord');
    GStorage.setting = setting;
    GStorage.video = video;
    GStorage.localCache = localCache;
    GStorage.historyWord = historyWord;
  });

  setUp(() {
    setting.data.clear();
    video.data.clear();
    localCache.data.clear();
    historyWord.data.clear();
  });

  test('超限截断到 100 条并返回实际写入列表', () {
    final input = List.generate(150, (i) => 'kw$i');

    final saved = saveSearchHistory(input);

    expect(saved, hasLength(maxSearchHistoryLength));
    expect(saved, input.sublist(0, maxSearchHistoryLength));
    expect(historyWord.get(BoxKey.searchHistory), saved);
    expect(input, hasLength(150), reason: '不应修改调用方传入的列表');
  });

  test('未超限原样落盘，返回独立列表副本', () {
    final input = <String>['dart', 'flutter'];

    final saved = saveSearchHistory(input);

    expect(saved, ['dart', 'flutter']);
    expect(identical(saved, input), isFalse);
    expect(historyWord.get(BoxKey.searchHistory), ['dart', 'flutter']);
  });

  test('config_archive 导入搜索历史走同一截断', () async {
    final zip = _buildZip({
      ConfigArchive.metaFileName: jsonEncode({
        'type': 'data_archive',
        'formatVersion': 1,
        'appName': Constants.appName,
      }),
      ConfigArchive.searchFileName: jsonEncode(
        List.generate(150, (i) => 'import$i'),
      ),
    });

    final message = await ConfigArchive.import(
      zip,
      onWarning: (_) async => true,
    );

    expect(message, isEmpty);
    expect(
      historyWord.get(BoxKey.searchHistory),
      List.generate(maxSearchHistoryLength, (i) => 'import$i'),
      reason: '归档导入也必须截断到上限，不能绕过 saveSearchHistory',
    );
  });

  test('全仓写点一致：historyWord.put 只允许出现在 saveSearchHistory 中', () {
    final putFiles = <String, int>{};
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      final count = RegExp(
        r'GStorage\.historyWord\.put\(',
      ).allMatches(source).length;
      if (count > 0) putFiles[entity.path.replaceAll('\\', '/')] = count;
    }
    expect(putFiles, {'lib/pages/search/controller.dart': 1});

    // 其余写入口（搜索页导入、归档导入）也都经 saveSearchHistory 落盘。
    expect(
      File('lib/pages/search/view.dart').readAsStringSync(),
      contains('saveSearchHistory('),
    );
    expect(
      File('lib/utils/config_archive.dart').readAsStringSync(),
      contains('saveSearchHistory('),
    );
  });
}
