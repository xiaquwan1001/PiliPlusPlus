import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:piliplusplus/pages/later/base_controller.dart';
import 'package:piliplusplus/utils/extension/get_ext.dart';

/// A2-04：`later` 页 view / 标签控制器共享同一个无 tag `LaterBaseController`。
///
/// 修复前 `view.dart` 与 `controller.dart` 各自 `Get.put(LaterBaseController())`，
/// 后注册的实例覆盖前者，view 持有的 `_baseCtr` 与 `LaterController.baseCtr`
/// 不是同一对象（Tab 计数等更新丢失）。阴性对照：
/// - 把任一处改回 `Get.put(LaterBaseController())`：源码断言红；
/// - 用 `Get.put` 两个新实例：运行期 `identical` 断言红。
void main() {
  tearDown(Get.reset);

  test('view 与 controller 都经 putOrFind 复用同一实例', () {
    for (final path in const [
      'lib/pages/later/view.dart',
      'lib/pages/later/controller.dart',
    ]) {
      final source = File(path).readAsStringSync();
      expect(
        RegExp(r'Get\.put\(LaterBaseController').hasMatch(source),
        isFalse,
        reason: '$path 不允许再直接 Get.put(LaterBaseController())',
      );
      expect(
        source,
        contains('Get.putOrFind(LaterBaseController.new)'),
        reason: '$path 应使用 putOrFind 共享无 tag 实例',
      );
    }
  });

  test('putOrFind 返回已注册的同一个 LaterBaseController', () {
    final first = Get.putOrFind(LaterBaseController.new);
    final second = Get.putOrFind(LaterBaseController.new);

    expect(identical(first, second), isTrue);
    expect(second.counts, same(first.counts));
  });
}
