import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/http/error_msg.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/http/response_wrap.dart';

/// A1-F2 试点：`lib/http` 的 `if (res.data['code'] == 0) Success(...) else
/// apiError(res.data)` 样板统一走 [wrapResponse]。
///
/// 判别力要求：
/// 1. `code == 0` 才进 parse，且 parse 拿到的是完整响应体（`data` / `result`
///    / 整 body 三种既有形态都能表达）；
/// 2. 非 0 不得调用 parse，必须走 [apiError] 保留 `code` 与码表文案；
/// 3. 异常 body 降级成 [Error]，不抛 TypeError。
void main() {
  Response<dynamic> resOf(dynamic data) =>
      Response<dynamic>(requestOptions: RequestOptions(path: '/x'), data: data);

  group('wrapResponse 业务码收口', () {
    test('code == 0：调用 parse 并传入完整响应体，返回 Success', () {
      final res = resOf({
        'code': 0,
        'data': {'x': 1},
      });
      dynamic seen;
      final state = wrapResponse<int>(res, (body) {
        seen = body;
        return body['data']['x'] as int;
      });
      expect(state, isA<Success<int>>());
      expect(state.dataOrNull, 1);
      expect(seen, same(res.data), reason: 'parse 拿到完整 body，不二次拷贝');
      expect((seen as Map)['data'], {'x': 1});
    });

    test('code != 0：不调用 parse，走 apiError（code 与码表文案都带出）', () {
      final res = resOf({'code': -352, 'message': '服务端那句模糊的话'});
      var parseCalled = false;
      final state = wrapResponse<String>(res, (_) {
        parseCalled = true;
        return 'should not happen';
      });
      expect(parseCalled, isFalse, reason: '失败分支进入 parse 等于吞错');
      expect(state, isA<Error>());
      final err = state as Error;
      expect(err.code, -352);
      expect(err.errMsg, errorMsg[-352]);
      expect(err.errMsg, isNot('服务端那句模糊的话'));
    });

    test('异常形态（非 Map / null / 空 Map）：降级成 Error，不抛 TypeError', () {
      for (final body in <dynamic>[
        'oops',
        null,
        12,
        <dynamic>[1, 2],
        const <String, dynamic>{},
      ]) {
        final state = wrapResponse<int>(resOf(body), (_) => 1);
        expect(state, isA<Error>(), reason: '$body');
        expect(() => state.toString(), returnsNormally, reason: '$body');
      }
    });

    test('字符串码 "0" 不当作成功（保持旧 `code == 0` 口径）', () {
      final state = wrapResponse<int>(
        resOf({'code': '0', 'data': 1}),
        (_) => 1,
      );
      expect(state, isA<Error>());
    });

    test('result 字段 / 整 body 形态同样可表达', () {
      final resultState = wrapResponse<Map>(
        resOf({'code': 0, 'result': {'ok': true}}),
        (body) => body['result'] as Map,
      );
      expect(resultState.dataOrNull, {'ok': true});

      final wholeBodyState = wrapResponse<int>(
        resOf({'code': 0, 'result': [1, 2, 3]}),
        (body) => (body['result'] as List).length,
      );
      expect(wholeBodyState.dataOrNull, 3);

      final voidState = wrapResponse<void>(
        resOf({'code': 0, 'data': null}),
        (_) => null,
      );
      expect(voidState, isA<Success<void>>());
      expect((voidState as LoadingState<dynamic>).dataOrNull, isNull);
    });
  });
}
