import 'dart:io' show File;
import 'dart:ui' show Color;

import 'package:piliplusplus/common/widgets/custom_toast.dart';
import 'package:piliplusplus/common/widgets/image/network_img_layer.dart';
import 'package:piliplusplus/common/widgets/image_grid/image_grid_view.dart';
import 'package:piliplusplus/common/widgets/pendant_avatar.dart';
import 'package:piliplusplus/grpc/reply.dart';
import 'package:piliplusplus/http/constants.dart';
import 'package:piliplusplus/models/common/member/tab_type.dart';
import 'package:piliplusplus/models/common/video/cdn_type.dart';
import 'package:piliplusplus/models/dynamics/result.dart'
    show DynamicsDataModel, ItemModulesModel;
import 'package:piliplusplus/pages/common/slide/common_slide_page.dart';
import 'package:piliplusplus/pages/setting/models/extra_settings.dart';
import 'package:piliplusplus/pages/setting/models/model.dart' show SwitchModel;
import 'package:piliplusplus/pages/video/reply/widgets/reply_item_grpc.dart'
    show ReplyItemGrpc;
import 'package:piliplusplus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:piliplusplus/utils/accounts/account_manager/account_mgr.dart';
import 'package:piliplusplus/utils/image_utils.dart';
import 'package:piliplusplus/utils/recommend_filter.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/video_utils.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_box.dart';

/// A2-01 —— `Pref` → `static` 快照字段改为惰性 getter。
///
/// 不变量：每个原快照字段都直接读 `Pref`，改设置箱后**立刻**返回新值，
/// 不需要重启/重进页面（旧实现只在类首次加载时读一次 Pref）。
///
/// 阴性对照：把任一 getter 改回 `static ... = Pref.xxx` 字段，对应
/// 「改箱后立刻跟随」断言变红（字段保留类加载期旧值）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBox<dynamic> setting;

  setUpAll(() {
    setting = FakeBox<dynamic>('setting');
    // Pref 的静态箱在首次访问时从 GStorage 取值，必须先注入。
    GStorage.setting = setting;
  });

  setUp(() {
    setting.data.clear();
  });

  group('动态/用户页开关', () {
    test('DynamicsDataModel.antiGoodsDyn 跟随设置箱', () {
      expect(DynamicsDataModel.antiGoodsDyn, isFalse);
      setting.data[SettingBoxKey.antiGoodsDyn] = true;
      expect(DynamicsDataModel.antiGoodsDyn, isTrue);
      setting.data[SettingBoxKey.antiGoodsDyn] = false;
      expect(DynamicsDataModel.antiGoodsDyn, isFalse);
    });

    test('ItemModulesModel.showDynDispute / showDynInteraction 跟随设置箱', () {
      expect(ItemModulesModel.showDynDispute, isFalse);
      expect(ItemModulesModel.showDynInteraction, isTrue);

      setting.data[SettingBoxKey.showDynDispute] = true;
      setting.data[SettingBoxKey.showDynInteraction] = false;
      expect(ItemModulesModel.showDynDispute, isTrue);
      expect(ItemModulesModel.showDynInteraction, isFalse);
    });

    test('MemberTabType.showMemberShop 与 contains 跟随设置箱', () {
      expect(MemberTabType.showMemberShop, isFalse);
      expect(MemberTabType.contains('shop'), isFalse);

      setting.data[SettingBoxKey.showMemberShop] = true;
      expect(MemberTabType.showMemberShop, isTrue);
      expect(MemberTabType.contains('shop'), isTrue);

      setting.data[SettingBoxKey.showMemberShop] = false;
      expect(MemberTabType.contains('shop'), isFalse);
      expect(MemberTabType.contains('home'), isTrue);
    });
  });

  group('外观/Toast/网络开关', () {
    test('CustomToast.toastOpacity 跟随设置箱', () {
      expect(CustomToast.toastOpacity, 1.0);
      setting.data[SettingBoxKey.defaultToastOp] = 0.4;
      expect(CustomToast.toastOpacity, 0.4);
      setting.data[SettingBoxKey.defaultToastOp] = 0.9;
      expect(CustomToast.toastOpacity, 0.9);
    });

    test('NetworkImgLayer.reduceLuxColor 跟随设置箱', () {
      expect(NetworkImgLayer.reduceLuxColor, isNull);
      const argb = 0xFF112233;
      setting.data[SettingBoxKey.reduceLuxColor] = argb;
      expect(NetworkImgLayer.reduceLuxColor, const Color(argb));
      setting.data[SettingBoxKey.reduceLuxColor] = 0xFFFFFFFF;
      expect(NetworkImgLayer.reduceLuxColor, isNull);
      setting.data.remove(SettingBoxKey.reduceLuxColor);
      expect(NetworkImgLayer.reduceLuxColor, isNull);
    });

    test('AccountManager.blockServer 跟随设置箱', () {
      expect(AccountManager.blockServer, HttpString.sponsorBlockBaseUrl);
      setting.data[SettingBoxKey.blockServer] = 'https://sb.example';
      expect(AccountManager.blockServer, 'https://sb.example');
      setting.data.remove(SettingBoxKey.blockServer);
      expect(AccountManager.blockServer, HttpString.sponsorBlockBaseUrl);
    });
  });

  group('启动期配置（非 getter）', () {
    test('enableHttp2 属启动期配置：Request 保留 static final 快照', () {
      final src = File('lib/http/init.dart').readAsStringSync();
      expect(src, contains('static final _enableHttp2 = Pref.enableHttp2;'));
    });

    test('设置页「启用HTTP/2」标记 needReboot（重启生效）', () {
      final model = extraSettings
          .whereType<SwitchModel>()
          .firstWhere((m) => m.setKey == SettingBoxKey.enableHttp2);
      expect(model.needReboot, isTrue);
    });
  });

  group('图片相关开关', () {
    test('ImageModel.enableLivePhoto 跟随设置箱并影响 isLivePhoto', () {
      expect(ImageModel.enableLivePhoto, isTrue);
      ImageModel model({String? liveUrl}) =>
          ImageModel(width: 16, height: 9, url: 'u', liveUrl: liveUrl);

      expect(model(liveUrl: 'l').isLivePhoto, isTrue);

      setting.data[SettingBoxKey.enableLivePhoto] = false;
      expect(ImageModel.enableLivePhoto, isFalse);
      expect(model(liveUrl: 'l').isLivePhoto, isFalse);
    });

    test('ImageGridView.horizontalPreview / enableImgMenu 跟随设置箱', () {
      expect(ImageGridView.horizontalPreview, isFalse);
      expect(ImageGridView.enableImgMenu, isFalse);

      setting.data[SettingBoxKey.horizontalPreview] = true;
      setting.data[SettingBoxKey.enableImgMenu] = true;
      expect(ImageGridView.horizontalPreview, isTrue);
      expect(ImageGridView.enableImgMenu, isTrue);
    });

    test('ImageUtils.silentDownImg 跟随设置箱', () {
      expect(ImageUtils.silentDownImg, isFalse);
      setting.data[SettingBoxKey.silentDownImg] = true;
      expect(ImageUtils.silentDownImg, isTrue);
    });
  });

  group('评论相关开关', () {
    test('ReplyItemGrpc.enableWordRe / replyLengthLimit 跟随设置箱', () {
      expect(ReplyItemGrpc.enableWordRe, isFalse);
      expect(ReplyItemGrpc.replyLengthLimit, 6);

      setting.data[SettingBoxKey.enableWordRe] = true;
      expect(ReplyItemGrpc.enableWordRe, isTrue);

      setting.data[SettingBoxKey.replyLengthLimit] = 0;
      expect(ReplyItemGrpc.replyLengthLimit, isNull);

      setting.data[SettingBoxKey.replyLengthLimit] = 3;
      expect(ReplyItemGrpc.replyLengthLimit, 3);
    });

    test('ReplyGrpc.antiGoodsReply / blockAtOnlyReply / blockReplyAtCount', () {
      expect(ReplyGrpc.antiGoodsReply, isFalse);
      expect(ReplyGrpc.blockAtOnlyReply, isFalse);
      expect(ReplyGrpc.blockReplyAtCount, isNull);

      setting.data[SettingBoxKey.antiGoodsReply] = true;
      setting.data[SettingBoxKey.blockAtOnlyReply] = true;
      setting.data[SettingBoxKey.blockReplyAtCount] = 4;
      expect(ReplyGrpc.antiGoodsReply, isTrue);
      expect(ReplyGrpc.blockAtOnlyReply, isTrue);
      expect(ReplyGrpc.blockReplyAtCount, 4);

      setting.data.remove(SettingBoxKey.blockReplyAtCount);
      expect(ReplyGrpc.blockReplyAtCount, isNull);
    });
  });

  group('推荐过滤', () {
    test('5 个阈值开关跟随设置箱并立即影响过滤判定', () {
      expect(RecommendFilter.minDurationForRcmd, 0);
      expect(RecommendFilter.minPlayForRcmd, 0);
      expect(RecommendFilter.minLikeRatioForRecommend, 0);
      expect(RecommendFilter.exemptFilterForFollowed, isTrue);
      expect(RecommendFilter.applyFilterToRelatedVideos, isTrue);
      expect(RecommendFilter.filterDuration(30), isFalse);

      setting.data[SettingBoxKey.minDurationForRcmd] = 60;
      setting.data[SettingBoxKey.minPlayForRcmd] = 100;
      setting.data[SettingBoxKey.minLikeRatioForRecommend] = 5;
      setting.data[SettingBoxKey.exemptFilterForFollowed] = false;
      setting.data[SettingBoxKey.applyFilterToRelatedVideos] = false;

      expect(RecommendFilter.minDurationForRcmd, 60);
      expect(RecommendFilter.minPlayForRcmd, 100);
      expect(RecommendFilter.minLikeRatioForRecommend, 5);
      expect(RecommendFilter.exemptFilterForFollowed, isFalse);
      expect(RecommendFilter.applyFilterToRelatedVideos, isFalse);
      expect(RecommendFilter.filterDuration(30), isTrue);
      expect(RecommendFilter.filterDuration(60), isFalse);
      expect(RecommendFilter.filterLikeRatio(2, 100), isTrue);
      expect(RecommendFilter.filterLikeRatio(5, 100), isFalse);
    });
  });

  group('播放相关', () {
    test('VideoUtils.cdnService / liveCdnUrl / disableAudioCDN 跟随设置箱', () {
      expect(VideoUtils.cdnService, CDNService.backupUrl);
      expect(VideoUtils.liveCdnUrl, isNull);
      expect(VideoUtils.disableAudioCDN, isFalse);

      setting.data[SettingBoxKey.CDNService] = CDNService.akamai.name;
      setting.data[SettingBoxKey.liveCdnUrl] = 'https://live.example';
      setting.data[SettingBoxKey.disableAudioCDN] = true;
      expect(VideoUtils.cdnService, CDNService.akamai);
      expect(VideoUtils.liveCdnUrl, 'https://live.example');
      expect(VideoUtils.disableAudioCDN, isTrue);

      setting.data.remove(SettingBoxKey.liveCdnUrl);
      expect(VideoUtils.liveCdnUrl, isNull);
    });

    test('PendantAvatar.showDecorate 跟随设置箱', () {
      expect(PendantAvatar.showDecorate, isTrue);
      setting.data[SettingBoxKey.showDecorate] = false;
      expect(PendantAvatar.showDecorate, isFalse);
    });

    test('CommonSlideMixin.slideDismissReplyPage 跟随设置箱', () {
      final before = CommonSlideMixin.slideDismissReplyPage;
      setting.data[SettingBoxKey.slideDismissReplyPage] = !before;
      expect(CommonSlideMixin.slideDismissReplyPage, !before);
      setting.data[SettingBoxKey.slideDismissReplyPage] = before;
      expect(CommonSlideMixin.slideDismissReplyPage, before);
    });

    test('DanmakuOptions 全部字段跟随设置箱并反映到 DanmakuOption', () {
      expect(DanmakuOptions.danmakuDuration, 7.0);
      expect(DanmakuOptions.blockTypes, isEmpty);
      expect(DanmakuOptions.blockColorful, isFalse);

      setting.data[SettingBoxKey.danmakuDuration] = 12.0;
      setting.data[SettingBoxKey.danmakuStaticDuration] = 5.0;
      setting.data[SettingBoxKey.danmakuWeight] = 3;
      setting.data[SettingBoxKey.danmakuShowArea] = 0.8;
      setting.data[SettingBoxKey.danmakuStrokeWidth] = 2.0;
      setting.data[SettingBoxKey.danmakuFontWeight] = 4;
      setting.data[SettingBoxKey.danmakuFontScale] = 1.5;
      setting.data[SettingBoxKey.danmakuFontScaleFS] = 2.0;
      setting.data[SettingBoxKey.danmakuLineHeight] = 2.2;
      setting.data[SettingBoxKey.danmakuFixedV] = true;
      setting.data[SettingBoxKey.danmakuStatic2Scroll] = true;
      setting.data[SettingBoxKey.danmakuMassiveMode] = true;
      setting.data[SettingBoxKey.danmakuBlockType] = <int>[2, 6];

      expect(DanmakuOptions.danmakuDuration, 12.0);
      expect(DanmakuOptions.danmakuStaticDuration, 5.0);
      expect(DanmakuOptions.danmakuWeight, 3);
      expect(DanmakuOptions.danmakuShowArea, 0.8);
      expect(DanmakuOptions.danmakuStrokeWidth, 2.0);
      expect(DanmakuOptions.danmakuFontWeight, 4);
      expect(DanmakuOptions.danmakuFontScale, 1.5);
      expect(DanmakuOptions.danmakuFontScaleFS, 2.0);
      expect(DanmakuOptions.danmakuLineHeight, 2.2);
      expect(DanmakuOptions.danmakuFixedV, isTrue);
      expect(DanmakuOptions.danmakuStatic2Scroll, isTrue);
      expect(DanmakuOptions.danmakuMassiveMode, isTrue);
      expect(DanmakuOptions.blockTypes, {2, 6});
      expect(DanmakuOptions.blockColorful, isTrue);
      expect(DanmakuOptions.sameFontScale, isFalse);

      final option = DanmakuOptions.get(notFullscreen: false);
      expect(option.duration, 12.0);
      expect(option.staticDuration, 5.0);
      expect(option.hideScroll, isTrue);
      expect(option.hideTop, isFalse);

      setting.data[SettingBoxKey.danmakuBlockType] = <int>[5];
      expect(DanmakuOptions.blockColorful, isFalse);
      expect(DanmakuOptions.get(notFullscreen: false).hideTop, isTrue);
      expect(DanmakuOptions.get(notFullscreen: false).hideScroll, isFalse);
    });
  });
}
