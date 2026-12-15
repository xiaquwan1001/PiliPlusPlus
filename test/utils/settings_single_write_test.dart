import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Batch20 W13 —— 12 个多写点设置 key 的单写点源码门禁。
///
/// 不变量：每个已合并 key 的唯一写点是 `lib/utils/pref_writes.dart` 里的一次
/// `Pref.write(SettingBoxKey.<key>, ...)`；`lib/` 其它位置不得再出现直接
/// `GStorage.setting.put*(SettingBoxKey.<key>, ...)` 或别名 `setting.put*` /
/// `_setting.put*`。
///
/// 扫描口径：`lib/**/*.dart` 全量源码，逐个 `put*` 调用检查**字面量 key**首参。
/// `lib/utils/storage_pref.dart` 的读侧惰性迁移/初始化走 `_setting.put(key, value)`
/// 变量 key（泛型写出口 `Pref.write` 委托），不是某个合并 key 的第二写点，正则不会
/// 命中它；若改成字面量直写合并 key 会被本测试抓到。命中白名单为空且应为空。
///
/// 阴性对照（同文件内 `阴性对照` 测试）：把旧式直写粘进取样字符串，扫描器必须命中；
/// 另对 `smallCardWidth` 等未合并 key 断言仍有直写命中，证明扫描器非空、非假绿。
/// 回流任一旧直写（如 `GStorage.setting.put(SettingBoxKey.themeMode, ...)`）⇒
/// 「12 个 key 零直写」变红；删掉 `pref_writes.dart` 任一写点 ⇒「恰 1 次」变红。
void main() {
  const mergedKeys = <String>[
    'themeMode',
    'desktopVolume',
    'defaultVideoQa',
    'defaultVideoQaCellular',
    'defaultAudioQa',
    'defaultAudioQaCellular',
    'CDNService',
    'enableShowDanmaku',
    'enableShowLiveDanmaku',
    'superResolutionType',
    'dynamicColor',
    'enablePlayAll',
  ];

  // 字面量 key 作为首参的直接写点：GStorage.setting.put* / setting.put* /
  // _setting.put*（不含 `putAll` 变量 Map 场景，当前无合并 key 走 putAll）。
  final directPutRe = RegExp(
    r'(?:\bGStorage\s*\.\s*)?\b(?:setting|_setting)\s*\.\s*put\w*\s*\(\s*'
    r'SettingBoxKey\.(\w+)',
  );

  final libFiles = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  group('① 12 个合并 key 无直接 put 写点', () {
    test('lib/**/*.dart 中零直写（白名单为空）', () {
      expect(
        libFiles.length,
        greaterThan(500),
        reason: '扫描面过小会让门禁假绿：${libFiles.length} 个 dart 文件',
      );

      final allHits = <String>[];
      final mergedHits = <String>[];
      for (final file in libFiles) {
        final src = file.readAsStringSync();
        for (final m in directPutRe.allMatches(src)) {
          final key = m.group(1)!;
          allHits.add(key);
          if (mergedKeys.contains(key)) {
            mergedHits.add('${file.path}: SettingBoxKey.$key');
          }
        }
      }

      // 非空自检：扫描器在现有代码上必须扫到大量其它 key 的合法写点，
      // 否则说明正则/遍历失效，零命中不可信。
      expect(
        allHits.length,
        greaterThan(50),
        reason: 'directPutRe 未命中任何现有写点，扫描器失效',
      );
      expect(
        allHits.any((k) => k == 'smallCardWidth'),
        isTrue,
        reason: '未合并 key 的直写应可见（阴性对照：扫描器非空）',
      );

      const putWhitelist = <String>[];
      expect(
        mergedHits.where((h) => !putWhitelist.any(h.contains)).toList(),
        isEmpty,
        reason: '合并 key 只能经 PrefWrites 写，不得回流直接 put：$mergedHits',
      );
    });
  });

  group('② pref_writes.dart 每个 key 恰 1 次唯一写点', () {
    final prefWritesFile = File('lib/utils/pref_writes.dart');

    test('文件存在、非空且总写点数等于 key 数', () {
      expect(
        prefWritesFile.existsSync(),
        isTrue,
        reason: '缺少唯一写出口 lib/utils/pref_writes.dart',
      );
      final src = prefWritesFile.readAsStringSync();
      expect(src.trim().length, greaterThan(500), reason: 'pref_writes.dart 内容异常短');
      final totalWrites = RegExp(r'\bPref\.write\(').allMatches(src).length;
      expect(
        totalWrites,
        greaterThanOrEqualTo(mergedKeys.length),
        reason: '非空自检：总 Pref.write 写点数应 >= ${mergedKeys.length}',
      );
      expect(
        RegExp(r'SettingBoxKey\.').allMatches(src).length,
        mergedKeys.length,
        reason: 'pref_writes.dart 中每个 key 只应出现一次 SettingBoxKey 字面量',
      );
    });

    test('每个 key 的 Pref.write(SettingBoxKey.<key>) 命中恰 1 次', () {
      final src = prefWritesFile.readAsStringSync();
      for (final key in mergedKeys) {
        final writeCount = RegExp(
          'Pref\\.write\\(SettingBoxKey\\.$key\\b',
        ).allMatches(src).length;
        expect(writeCount, 1, reason: 'SettingBoxKey.$key 在 PrefWrites 应有且仅有 1 个写点');
        final literalCount = RegExp(
          'SettingBoxKey\\.$key\\b',
        ).allMatches(src).length;
        expect(literalCount, 1, reason: 'SettingBoxKey.$key 字面量应只出现 1 次');
      }
      expect(
        RegExp(r'\bPref\.write\(').allMatches(src).length,
        mergedKeys.length,
        reason: 'Pref.write 总数应与 12 个合并 key 一一对应',
      );
    });
  });

  group('③ W13 调用点落在预期文件', () {
    const expectedCalls = <String, List<String>>{
      'lib/pages/setting/pages/style_dialogs.dart': ['PrefWrites.themeMode('],
      'lib/pages/setting/pages/color_select.dart': [
        'PrefWrites.themeMode(',
        'PrefWrites.dynamicColor(',
      ],
      'lib/pages/mine/controller.dart': ['PrefWrites.themeMode('],
      'lib/pages/audio/controller.dart': ['PrefWrites.desktopVolume('],
      'lib/main.dart': ['PrefWrites.dynamicColor('],
      'lib/pages/fav_detail/controller.dart': ['PrefWrites.playAll('],
      'lib/pages/later/base_controller.dart': ['PrefWrites.playAll('],
    };

    test('每个预期文件恰好调用对应 helper 一次', () {
      for (final entry in expectedCalls.entries) {
        final file = File(entry.key);
        expect(file.existsSync(), isTrue, reason: '预期调用文件不存在：${entry.key}');
        final src = file.readAsStringSync();
        for (final call in entry.value) {
          expect(
            call.allMatches(src).length,
            1,
            reason: '${entry.key} 应恰有 1 处 `$call`（旧直写须已迁到 PrefWrites）',
          );
        }
      }
    });

    test('阴性对照：旧式直接 put 会被扫描器命中', () {
      const sample = '''
GStorage.setting.put(SettingBoxKey.themeMode, value.index);
setting.put(SettingBoxKey.enablePlayAll, isPlayAll);
_setting.put(SettingBoxKey.desktopVolume, volume);
_setting.put(key, value);
GStorage.setting.put(SettingBoxKey.smallCardWidth, 200.0);
''';
      final matched = directPutRe
          .allMatches(sample)
          .map((m) => m.group(1)!)
          .toList();
      expect(
        matched,
        ['themeMode', 'enablePlayAll', 'desktopVolume', 'smallCardWidth'],
        reason: '扫描器必须抓住所有直接写点形态，且跳过变量 key 的泛型 put',
      );
    });
  });
}
