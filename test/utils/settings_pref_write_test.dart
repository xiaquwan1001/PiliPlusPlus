import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_pref.dart';

import 'fake_box.dart';

/// Batch19 W11 —— `Pref.write/remove/readBool` 薄写出口（C7 方案 A）。
///
/// 红线：纯委托 `_setting.put/delete/get`，行为零变化；方法体不得出现任何
/// `SettingBoxKey.` 字面量（`settings_control_boundaries_test.dart` 组③会把文件
/// 末尾非 getter 体归到上一个 getter 段，出现 key 字面量会假红）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBox<dynamic> setting;

  setUpAll(() {
    setting = FakeBox<dynamic>('setting');
    // Pref 的静态箱在首次访问时从 GStorage 取值，必须先注入。
    GStorage.setting = setting;
  });

  setUp(() {
    setting.data.clear();
  });

  group('Pref.write / remove / readBool 行为', () {
    test('write 往返：bool / int / String / List', () async {
      await Pref.write('kBool', true);
      await Pref.write('kInt', 42);
      await Pref.write('kStr', 'hello');
      await Pref.write('kList', [1, 2, 3]);

      expect(Pref.readBool('kBool'), isTrue);
      expect(setting.get('kInt'), 42);
      expect(setting.get('kStr'), 'hello');
      expect(setting.get('kList'), [1, 2, 3]);
    });

    test('write 写入的就是 GStorage.setting 同一个箱', () async {
      await Pref.write('sameBox', 'v');
      expect(setting.data['sameBox'], 'v');
      expect(GStorage.setting.get('sameBox'), 'v');
    });

    test('remove 删键且缺键/重复删除不抛', () async {
      await Pref.write('toRemove', 1);
      await Pref.remove('toRemove');
      expect(setting.containsKey('toRemove'), isFalse);

      await expectLater(Pref.remove('toRemove'), completes);
      await expectLater(Pref.remove('neverExisted'), completes);
    });

    test('readBool：缺省返 defaultValue，已存值原样返回', () {
      expect(Pref.readBool('missing'), isFalse);
      expect(Pref.readBool('missing', defaultValue: true), isTrue);

      setting.data['storedTrue'] = true;
      setting.data['storedFalse'] = false;
      expect(Pref.readBool('storedTrue'), isTrue);
      expect(Pref.readBool('storedFalse'), isFalse);
      expect(Pref.readBool('storedFalse', defaultValue: true), isFalse);
    });

    test('write 后 readBool 立即读到新值（翻转）', () async {
      expect(Pref.readBool('toggle', defaultValue: true), isTrue);
      await Pref.write('toggle', false);
      expect(Pref.readBool('toggle', defaultValue: true), isFalse);
      await Pref.write('toggle', true);
      expect(Pref.readBool('toggle'), isTrue);
    });
  });

  group('源码自检（非空防假绿）', () {
    final src = File('lib/utils/storage_pref.dart').readAsStringSync();

    String methodBody(String signature) {
      final start = src.indexOf(signature);
      expect(start, greaterThanOrEqualTo(0), reason: '缺少签名 `$signature`');
      final semi = src.indexOf(';', start);
      final brace = src.indexOf('{', start);
      final end = brace == -1 || (semi != -1 && semi < brace)
          ? semi
          : src.indexOf('\n}', brace) + 2;
      return src.substring(start, end);
    }

    test('storage_pref.dart 非空且含 3 个方法签名', () {
      expect(src.trim().length, greaterThan(500));
      for (final sig in const [
        'static Future<void> write(String key, Object? value)',
        'static Future<void> remove(String key)',
        'static bool readBool(String key, {bool defaultValue = false})',
      ]) {
        expect(src.contains(sig), isTrue, reason: 'storage_pref.dart 缺少 `$sig`');
      }
    });

    test('write/remove/readBool 方法体无 SettingBoxKey. 字面量', () {
      for (final sig in const [
        'static Future<void> write(',
        'static Future<void> remove(',
        'static bool readBool(',
      ]) {
        final body = methodBody(sig);
        expect(
          body.contains('SettingBoxKey.'),
          isFalse,
          reason: '`$sig` 方法体不得出现 SettingBoxKey. 字面量：$body',
        );
      }
    });
  });
}
