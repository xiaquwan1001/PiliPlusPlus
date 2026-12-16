import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/grpc/url.dart';
import 'package:piliplusplus/http/constants.dart';
import 'package:piliplusplus/utils/accounts/api_type.dart';

/// A1-F12 `GrpcUrl` 路径表 ↔ `ApiType` 路由表登记门禁（2026-12-16 R5）。
///
/// 2026-12-16：`api_type.dart` 里的 `HttpString.appBaseUrl + GrpcUrl.*` 统一改走
/// [GrpcUrl.full]。本测试扫描 `lib/grpc/url.dart` 源码，把每条 **RPC 常量**
/// （解析后的 path 含 2 个 `/`）钉成不变量：
/// 1. 每条 RPC 必须在 `ApiType.apiTypeSet`（按完整 URL）或显式 main 回落名单
///    `ApiType.grpcMainFallback` 之一登记；
/// 2. `grpcMainFallback` 的每项都必须是 `GrpcUrl` 的真实 RPC，且不与 apiTypeSet
///    重复登记（避免表漂移）；
/// 3. 未登记的合成 RPC 必被门禁报出（解析器自身可红，非空转）。
///
/// 阴性对照：
/// - 在 `url.dart` 新增 `static const foo = '$audio/Foo';` 且不登记 ⇒ 第 1 组变红；
/// - 在 `grpcMainFallback` 写一个不存在的路径 ⇒ 第 2 组变红；
/// - 把 `api_type.dart` 的 `GrpcUrl.full(...)` 改回手拼而漏掉 `appBaseUrl` ⇒ 第 1 组变红。
void main() {
  final urlSource = File('lib/grpc/url.dart').readAsStringSync();
  final constReg = RegExp(
    r'^\s*static const (\w+) = (.+);\s*$',
    multiLine: true,
  );
  final raw = <String, String>{
    for (final m in constReg.allMatches(urlSource))
      m.group(1)!: m.group(2)!.trim(),
  };

  String resolve(String name, [Set<String>? visiting]) {
    visiting ??= <String>{};
    if (!visiting.add(name)) {
      fail('GrpcUrl 存在循环常量引用: $name');
    }
    final expr = raw[name];
    if (expr == null) fail('GrpcUrl 引用了未定义常量: $name');
    var value = expr;
    if (value.startsWith("'") && value.endsWith("'")) {
      value = value.substring(1, value.length - 1);
    }
    value = value.replaceAllMapped(
      RegExp(r'\$(\w+)'),
      (m) => resolve(m.group(1)!, visiting),
    );
    visiting.remove(name);
    return value;
  }

  /// 解析后的 path；服务根（如 `/bilibili.app.dynamic.v1.Dynamic`）只有 1 个 `/`，
  /// RPC（`<service>/<Method>`）有 2 个 `/`。
  final rpcPaths = <String, String>{
    for (final name in raw.keys)
      if ('/'.allMatches(resolve(name)).length > 1) name: resolve(name),
  };

  final registeredUrls = ApiType.apiTypeSet.values
      .expand((paths) => paths)
      .toSet();

  final rpcFullUrls = {
    for (final path in rpcPaths.values) GrpcUrl.full(path),
  };

  List<String> uncovered(
    Iterable<String> paths, {
    required Set<String> registered,
    required Set<String> mainFallback,
  }) => [
    for (final path in paths)
      if (!registered.contains(GrpcUrl.full(path)) &&
          !mainFallback.contains(path))
        path,
  ];

  group('GrpcUrl.full 拼接', () {
    test('统一拼 appBaseUrl，与 GrpcReq.request 同口径', () {
      expect(GrpcUrl.full('/x/y'), '${HttpString.appBaseUrl}/x/y');
      expect(
        GrpcUrl.full(GrpcUrl.searchArchive),
        '${HttpString.appBaseUrl}${GrpcUrl.space}/SearchArchive',
      );
    });
  });

  group('GrpcUrl 每条 RPC 都有路由登记', () {
    test('解析到 RPC 常量（解析器非空转）', () {
      expect(rpcPaths.length, greaterThanOrEqualTo(30));
      expect(rpcPaths, contains('mainList'));
      expect(rpcPaths, contains('dmSegMobile'));
      expect(rpcPaths, contains('dynRed'));
      // 服务根不应被当成 RPC。
      expect(rpcPaths, isNot(contains('audio')));
      expect(rpcPaths, isNot(contains('reply')));
    });

    test('未登记 RPC 为空（apiTypeSet ∪ grpcMainFallback 覆盖全部）', () {
      expect(
        uncovered(
          rpcPaths.values,
          registered: registeredUrls,
          mainFallback: ApiType.grpcMainFallback,
        ),
        isEmpty,
        reason:
            '新增 GrpcUrl RPC 必须在 ApiType.apiTypeSet 登记完整 URL，'
            '或加入 ApiType.grpcMainFallback 显式回落 main',
      );
    });

    test('grpcMainFallback 每项都是真实 RPC 且不与 apiTypeSet 重复', () {
      final realPaths = rpcPaths.values.toSet();
      for (final path in ApiType.grpcMainFallback) {
        expect(
          realPaths,
          contains(path),
          reason: 'grpcMainFallback 存在已失效的路径: $path',
        );
        expect(
          registeredUrls,
          isNot(contains(GrpcUrl.full(path))),
          reason: 'grpcMainFallback 路径不应同时出现在 apiTypeSet: $path',
        );
      }
    });

    test('门禁可红：合成未登记 RPC 必被报出', () {
      expect(
        uncovered(
          ['/bilibili.app.listener.v1.Listener/BrandNewRpc'],
          registered: registeredUrls,
          mainFallback: ApiType.grpcMainFallback,
        ),
        ['/bilibili.app.listener.v1.Listener/BrandNewRpc'],
      );
      expect(
        rpcFullUrls,
        contains(GrpcUrl.full(GrpcUrl.audioPlayUrl)),
        reason: 'audioPlayUrl 应被解析为 RPC 并生成完整 URL',
      );
    });
  });
}
