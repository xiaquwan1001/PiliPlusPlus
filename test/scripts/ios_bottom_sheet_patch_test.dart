import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// iOS chain 补丁的静态门禁：补丁内引用的 Flutter API 必须在 SDK 或同一补丁里
/// 有定义，避免再次出现「cupertino 引用 popGestureEnabled_/gesturePop，但
/// routes.dart hunk 丢失」这类 apply 成功、编译失败的回退。
///
/// 阴性对照（改回旧状态 → 本文件变红）：
/// - 从 `lib/scripts/bottom_sheet_ios_flutter.patch` 删掉 routes.dart hunk：
///   前两组「SDK 或补丁中有定义」变红（3.50.2 SDK 本身没有这些 API）。
const _topPatch = 'lib/scripts/bottom_sheet_ios_flutter.patch';
const _cupertinoPatch = 'lib/scripts/cupertino/bottom_sheet_ios_flutter.patch';
const _materialPatch =
    'lib/scripts/material/bottom_sheet_ios_flutter_material.patch';
const _piliPlusPatch = 'lib/scripts/bottom_sheet_ios_piliplus.patch';

String _addedLines(String patchPath) =>
    File(patchPath)
        .readAsLinesSync()
        .where((line) => line.startsWith('+') && !line.startsWith('+++'))
        .join('\n');

/// 从 `.dart_tool/package_config.json`、`FLUTTER_ROOT` 或当前 dart 可执行路径
/// 定位 Flutter SDK 的 routes.dart；找不到时返回 null（仍校验补丁自洽）。
File? _findFlutterRoutesFile() {
  final candidates = <String>[];
  final packageConfig = File('.dart_tool/package_config.json');
  if (packageConfig.existsSync()) {
    try {
      final decoded =
          jsonDecode(packageConfig.readAsStringSync()) as Map<String, dynamic>;
      for (final pkg in decoded['packages'] as List<dynamic>) {
        final map = pkg as Map<String, dynamic>;
        if (map['name'] != 'flutter') continue;
        final rootUri = map['rootUri'] as String;
        final parsed = Uri.parse(rootUri);
        final rootDir = parsed.isScheme('file')
            ? parsed.toFilePath()
            : packageConfig.parent.uri.resolve(rootUri).toFilePath();
        candidates.add('$rootDir/lib/src/widgets/routes.dart');
      }
    } catch (_) {
      // 包配置损坏时继续尝试环境变量/可执行路径候选。
    }
  }
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null && flutterRoot.isNotEmpty) {
    candidates.add('$flutterRoot/packages/flutter/lib/src/widgets/routes.dart');
  }
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 6; i++) {
    candidates.add('${dir.path}/packages/flutter/lib/src/widgets/routes.dart');
    dir = dir.parent;
  }
  for (final path in candidates) {
    final file = File(path);
    if (file.existsSync()) return file;
  }
  return null;
}

void main() {
  test('iOS chain 补丁文件都包含有效 diff，且顶层补丁覆盖三个 Flutter SDK 文件', () {
    for (final path in <String>[
      _topPatch,
      _cupertinoPatch,
      _materialPatch,
      _piliPlusPatch,
    ]) {
      final content = File(path).readAsStringSync();
      expect(content, contains('diff --git '), reason: '$path 不能是空补丁');
    }

    final top = File(_topPatch).readAsStringSync();
    expect(
      top,
      contains('diff --git a/packages/flutter/lib/src/cupertino/route.dart'),
    );
    expect(
      top,
      contains('diff --git a/packages/flutter/lib/src/material/scaffold.dart'),
    );
    expect(
      top,
      contains('diff --git a/packages/flutter/lib/src/widgets/routes.dart'),
      reason: 'routes.dart hunk 提供 popGestureEnabled_/gesturePop，不能丢',
    );
  });

  test('cupertino/material 补丁引用的关键符号在 SDK 或顶层补丁中有定义', () {
    final sdkSource = _findFlutterRoutesFile()?.readAsStringSync() ?? '';
    final patchAdded = _addedLines(_topPatch);

    final popGestureEnabledUnderscore = RegExp(
      r'bool\s+get\s+popGestureEnabled_',
    );
    expect(
      popGestureEnabledUnderscore.hasMatch(sdkSource) ||
          popGestureEnabledUnderscore.hasMatch(patchAdded),
      isTrue,
      reason: 'popGestureEnabled_ 既不在 SDK 也不在补丁定义中',
    );

    final gesturePopDecl = RegExp(r'const\s+Object\s+gesturePop\b');
    expect(
      gesturePopDecl.hasMatch(sdkSource) || gesturePopDecl.hasMatch(patchAdded),
      isTrue,
      reason: 'gesturePop 既不在 SDK 也不在补丁定义中',
    );

    final localHistoryOption = RegExp(
      r'LocalHistoryEntry\(\{[\s\S]{0,200}?popGestureEnabled',
    );
    expect(
      localHistoryOption.hasMatch(sdkSource) ||
          RegExp(r'this\.popGestureEnabled\s*=\s*false').hasMatch(patchAdded),
      isTrue,
      reason: 'LocalHistoryEntry 构造参数 popGestureEnabled 未定义',
    );

    expect(patchAdded, contains('required this.popGestureEnabled_'));
    expect(patchAdded, contains('final ValueGetter<bool> popGestureEnabled_;'));
  });

  test('引用补丁 API 的镜像补丁与 Pili++ 补丁都有对应实现来源', () {
    final topAdded = _addedLines(_topPatch);
    final cupertino = File(_cupertinoPatch).readAsStringSync();
    final material = File(_materialPatch).readAsStringSync();
    final piliPlus = File(_piliPlusPatch).readAsStringSync();

    // cupertino_ui 镜像补丁使用的 route.popGestureEnabled_ / gesturePop。
    expect(cupertino, contains('popGestureEnabled_'));
    expect(cupertino, contains('gesturePop'));
    expect(
      RegExp(r'bool\s+get\s+popGestureEnabled_').hasMatch(topAdded),
      isTrue,
    );
    expect(RegExp(r'const\s+Object\s+gesturePop\b').hasMatch(topAdded), isTrue);

    // material_ui 与 Pili++ 自己的 mini_scaffold 都从 LocalHistoryEntry 构造参数
    // 标记「下滑手势可 dismiss」。
    expect(material, contains('popGestureEnabled: true'));
    expect(piliPlus, contains('popGestureEnabled: true'));
    expect(
      RegExp(r'this\.popGestureEnabled\s*=\s*false').hasMatch(topAdded),
      isTrue,
    );
  });
}
