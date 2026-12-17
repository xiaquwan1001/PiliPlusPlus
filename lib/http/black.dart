import 'package:piliplusplus/http/api.dart';
import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/http/response_wrap.dart';
import 'package:piliplusplus/models_new/blacklist/data.dart';

abstract final class BlackHttp {
  static Future<LoadingState<BlackListData>> blackList({
    required int pn,
    int ps = 50,
  }) async {
    final res = await Request().get(
      Api.blackList,
      queryParameters: {
        'pn': pn,
        'ps': ps,
        're_version': 0,
        'jsonp': 'jsonp',
        // `csrf` 曾写在这里：这是个只读 GET，csrf 进 URL 等于把凭据写进访问
        // 日志 / 代理日志，而该接口也不需要它（B4-15）。
      },
    );
    return wrapResponse(res, (body) => BlackListData.fromJson(body['data']));
  }
}
