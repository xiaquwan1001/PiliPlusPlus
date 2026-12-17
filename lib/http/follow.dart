import 'package:piliplusplus/http/api.dart';
import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/http/response_wrap.dart';
import 'package:piliplusplus/models_new/follow/data.dart';
import 'package:piliplusplus/utils/accounts.dart';
import 'package:dio/dio.dart' show Options, Headers;

abstract final class FollowHttp {
  static Future<LoadingState<FollowData>> followings({
    int? vmid,
    int? pn,
    int ps = 20,
    String orderType = '', // ''=>最近关注，'attention'=>最常访问
  }) async {
    final res = await Request().get(
      Api.followings,
      queryParameters: {
        // 同 [FanHttp.fans]：可选参数走 null-aware 元素，不能编成裸键（B4-12）。
        'vmid': ?vmid,
        'pn': ?pn,
        'ps': ps,
        'order': 'desc',
        'order_type': orderType,
      },
    );
    return wrapResponse(res, (body) => FollowData.fromJson(body['data']));
  }

  static Future<LoadingState<void>> sortFollowTag({
    required String tagids,
  }) async {
    final res = await Request().post(
      Api.sortFollowTag,
      queryParameters: {
        'x-bili-device-req-json':
            '{"platform":"web","device":"pc","spmid":"333.1387"}',
      },
      data: {'tagids': tagids, 'csrf': Accounts.main.csrf},
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    return wrapResponse<void>(res, (_) {});
  }
}
