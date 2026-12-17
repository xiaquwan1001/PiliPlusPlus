import 'package:piliplusplus/http/api.dart';
import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/http/response_wrap.dart';
import 'package:piliplusplus/models_new/match/match_info/contest.dart';
import 'package:piliplusplus/models_new/match/match_info/data.dart';

abstract final class MatchHttp {
  static Future<LoadingState<MatchContest?>> matchInfo(Object cid) async {
    final res = await Request().get(
      Api.matchInfo,
      queryParameters: {'cid': cid, 'platform': 2},
    );
    return wrapResponse(
      res,
      (body) => MatchInfoData.fromJson(body['data']).contest,
    );
  }
}
