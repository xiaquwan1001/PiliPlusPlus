import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

/// Failure surfaced by [LoadingState.data].
///
/// [LoadingState.data] used to `throw this`, i.e. the state object itself, which
/// is not an [Exception]: callers could not `catch` it by type, [toString] was
/// the only way to tell cases apart, and nothing dismissed the loading mask, so
/// a failed request left a modal spinner on screen. [code] keeps the server code
/// (e.g. `-352`) available for pages that need to branch on it.
@immutable
class ApiException implements Exception {
  const ApiException(this.message, {this.code});

  final String? message;
  final int? code;

  /// Same fallback chain as the old `Error.toString()`, so callers that only
  /// had [toString] (e.g. `SmartDialog.showToast(res.toString())`) see the code
  /// when the server sent no message.
  @override
  String toString() => message ?? code?.toString() ?? '';
}

sealed class LoadingState<T> {
  const LoadingState();

  factory LoadingState.loading() => const Loading._internal();

  /// Dismisses the app-wide loading mask right before [data] throws.
  ///
  /// Swappable so a test can observe the dismissal without a widget tree; the
  /// default forwards to [SmartDialog.dismiss], which is a no-op when no mask is
  /// showing.
  @visibleForTesting
  static void Function() dismissLoadingMask = _dismissLoadingMask;

  static void _dismissLoadingMask() {
    SmartDialog.dismiss();
  }

  bool get isSuccess => this is Success<T>;

  T get data => switch (this) {
    Success(:final response) => response,
    Loading() => _failure(const ApiException('ApiException: loading')),
    // message 必须保持可空：`Error(null, code: 7)` 是可达形态，兜底到 code 不能是死代码。
    Error(:final errMsg, :final code) => _failure(
      ApiException(errMsg, code: code),
    ),
  };

  /// Payload of [Success], or `null` for every other state. Unlike [data] it
  /// never throws, which makes it usable on paths where losing the item is
  /// preferable to aborting the caller.
  T? get dataOrNull => switch (this) {
    Success(:final response) => response,
    _ => null,
  };

  /// 页面侧失败提示的唯一入口。
  ///
  /// 传输层已经由全局拦截器 / 请求出口弹过（[Error.alreadyToasted]），或这次失败
  /// 本质是调用方主动取消（[Error.cancelled]）时不再重复弹（A4-F3/A4-F4）；
  /// 其余 Error（业务码失败、本地校验、拦截器未弹的传输失败）照原样提示。
  Future<void> toast() async {
    if (this case Error(:final alreadyToasted, :final cancelled)
        when alreadyToasted || cancelled) {
      return;
    }
    await SmartDialog.showToast(toString());
  }

  /// Dismisses the mask, then throws [e]. Returns [Never] so the switch arms in
  /// [data] stay single expressions.
  Never _failure(ApiException e) {
    dismissLoadingMask();
    throw e;
  }
}

class Loading extends LoadingState<Never> {
  const Loading._internal();

  @override
  String toString() {
    return 'ApiException: loading';
  }
}

@immutable
class Success<T> extends LoadingState<T> {
  final T response;
  const Success(this.response);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is Success<T>) {
      return response == other.response;
    }
    return false;
  }

  @override
  int get hashCode => response.hashCode;
}

@immutable
class Error extends LoadingState<Never> {
  final int? code;
  final String? errMsg;

  /// 全局拦截器 / HTTP 出口已经为这条失败弹过 toast（A4-F3），页面侧
  /// [toast] 看到时跳过，避免同一次失败出现两条相似提示。
  final bool alreadyToasted;

  /// 请求被 `CancelToken` 取消（A4-F4）：取消是调用方主动行为，不算失败，
  /// 页面侧 [toast] 同样跳过。
  final bool cancelled;

  const Error(
    this.errMsg, {
    this.code,
    this.alreadyToasted = false,
    this.cancelled = false,
  });

  /// 返回「已提示过」的同内容错误；HTTP 层自己弹了 toast 时用它标记返回。
  Error markedToasted() => alreadyToasted
      ? this
      : Error(errMsg, code: code, alreadyToasted: true, cancelled: cancelled);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is Error) {
      return errMsg == other.errMsg &&
          code == other.code &&
          alreadyToasted == other.alreadyToasted &&
          cancelled == other.cancelled;
    }
    return false;
  }

  @override
  int get hashCode => Object.hash(errMsg, code, alreadyToasted, cancelled);

  @override
  String toString() {
    return errMsg ?? code?.toString() ?? '';
  }
}
