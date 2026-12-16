import 'package:piliplusplus/http/api.dart';
import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/http/response_wrap.dart';
import 'package:piliplusplus/utils/accounts.dart';
import 'package:dio/dio.dart';

abstract final class ValidateHttp {
  static Future<LoadingState<Map?>> gaiaVgateRegister(String vVoucher) async {
    final res = await Request().post(
      Api.gaiaVgateRegister,
      queryParameters: {if (Accounts.main.isLogin) 'csrf': Accounts.main.csrf},
      data: {'v_voucher': vVoucher},
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    return wrapResponse<Map?>(res, (body) => body['data']);
  }

  static Future<LoadingState<Map?>> gaiaVgateValidate({
    required dynamic challenge,
    required dynamic seccode,
    required dynamic token,
    required dynamic validate,
  }) async {
    final res = await Request().post(
      Api.gaiaVgateValidate,
      queryParameters: {if (Accounts.main.isLogin) 'csrf': Accounts.main.csrf},
      data: {
        'challenge': challenge,
        'seccode': seccode,
        'token': token,
        'validate': validate,
      },
    );
    return wrapResponse<Map?>(res, (body) => body['data']);
  }
}
