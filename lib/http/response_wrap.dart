import 'package:dio/dio.dart';
import 'package:piliplusplus/http/error_msg.dart';
import 'package:piliplusplus/http/loading_state.dart';

/// 把 `lib/http` 里「业务码 `code == 0` → `Success(...)`、否则
/// `apiError(res.data)`」的样板收口成一行的统一包装（A1-F2）。
///
/// - `res.data` 是 Map 且 `code == 0` ⇒ `Success(parse(body))`；
/// - 其余一律走 [apiError]（保留码表文案与 `Error.code`，与既有错误口径一致）。
///   非 Map 的异常 body 由 [apiError] 降级成空错误，不抛 TypeError。
///
/// [parse] 拿到的是**完整响应体**而不是固定 `['data']` 字段：现有接口有
/// `data` / `result` / 整个 body 三种取数形态（如 `pgcTimeline` 解析整 body、
/// `seasonStatus` 取 `result`），这样无需为字段差异再造 helper。
///
/// 不适用于 `code == 0` 之外还有特殊码分支的接口（如 `isCheck` 判定、部分
/// 写操作弹 toast）；那些保留原样手写，不做机械替换。
LoadingState<T> wrapResponse<T>(
  Response res,
  T Function(dynamic body) parse,
) {
  final body = res.data;
  if (body is Map && body['code'] == 0) {
    return Success(parse(body));
  }
  return apiError(body);
}
