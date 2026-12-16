import 'package:piliplusplus/http/api.dart';
import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/http/response_wrap.dart';
import 'package:piliplusplus/models_new/music/bgm_detail.dart';
import 'package:piliplusplus/models_new/music/bgm_recommend_list.dart';
import 'package:piliplusplus/utils/accounts.dart';
import 'package:piliplusplus/utils/wbi_sign.dart';
import 'package:dio/dio.dart';

abstract final class MusicHttp {
  static Future<LoadingState<MusicDetail>> bgmDetail(String musicId) async {
    final res = await Request().get(
      Api.bgmDetail,
      queryParameters: await WbiSign.makSign({
        'music_id': musicId,
        'relation_from': 'bgm_page',
      }),
    );
    return wrapResponse(res, (body) => MusicDetail.fromJson(body['data']));
  }

  static Future<LoadingState<void>> wishUpdate(
    String musicId,
    bool hasLike,
  ) async {
    final res = await Request().post(
      Api.wishUpdate,
      data: {
        'music_id': musicId,
        'state': hasLike ? 2 : 1,
        'csrf': Accounts.main.csrf,
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    return wrapResponse<void>(res, (_) {});
  }

  static Future<LoadingState<List<BgmRecommend>?>> bgmRecommend(
    String musicId,
  ) async {
    final res = await Request().get(
      Api.bgmRecommend,
      queryParameters: {'music_id': musicId},
    );
    return wrapResponse(
      res,
      (body) => (body['data']?['list'] as List?)
          ?.map((i) => BgmRecommend.fromJson(i))
          .toList(),
    );
  }
}
