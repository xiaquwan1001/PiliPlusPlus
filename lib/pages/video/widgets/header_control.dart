import 'dart:convert' show utf8;
import 'dart:io' show Platform;
import 'dart:typed_data' show Uint8List;

import 'package:piliplusplus/common/widgets/button/icon_button.dart';
import 'package:piliplusplus/common/widgets/custom_icon.dart';
import 'package:piliplusplus/common/widgets/dialog/report.dart';
import 'package:piliplusplus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:piliplusplus/common/widgets/marquee.dart';
import 'package:piliplusplus/common/widgets/player_bar.dart';
import 'package:piliplusplus/http/danmaku.dart';
import 'package:piliplusplus/http/danmaku_block.dart';
import 'package:piliplusplus/http/live.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/http/video.dart';
import 'package:piliplusplus/models/common/super_resolution_type.dart';
import 'package:piliplusplus/models/common/video/base_quality.dart';
import 'package:piliplusplus/models/common/video/cdn_type.dart';
import 'package:piliplusplus/models/common/video/video_decode_type.dart';
import 'package:piliplusplus/models/video/play/url.dart';
import 'package:piliplusplus/models_new/video/video_play_info/subtitle.dart';
import 'package:piliplusplus/pages/common/common_intro_controller.dart';
import 'package:piliplusplus/pages/danmaku/danmaku_model.dart';
import 'package:piliplusplus/pages/setting/models/play_settings.dart'
    show showPlayerVolumeDialog;
import 'package:piliplusplus/pages/setting/widgets/popup_item.dart';
import 'package:piliplusplus/pages/setting/widgets/quick_play_settings.dart';
import 'package:piliplusplus/pages/setting/widgets/select_dialog.dart';
import 'package:piliplusplus/pages/video/controller.dart';
import 'package:piliplusplus/pages/video/introduction/local/controller.dart';
import 'package:piliplusplus/pages/video/introduction/pgc/controller.dart';
import 'package:piliplusplus/pages/video/introduction/ugc/controller.dart';
import 'package:piliplusplus/pages/video/introduction/ugc/widgets/action_item.dart';
import 'package:piliplusplus/pages/video/introduction/ugc/widgets/menu_row.dart';
import 'package:piliplusplus/pages/video/widgets/header_mixin.dart';
import 'package:piliplusplus/plugin/pl_player/controller.dart';
import 'package:piliplusplus/plugin/pl_player/models/data_source.dart';
import 'package:piliplusplus/plugin/pl_player/models/play_repeat.dart';
import 'package:piliplusplus/services/shutdown_timer_service.dart'
    show shutdownTimerService, ShutdownPanel;
import 'package:piliplusplus/utils/accounts.dart';
import 'package:piliplusplus/utils/android/android_helper.dart';
import 'package:piliplusplus/utils/connectivity_utils.dart';
import 'package:piliplusplus/utils/extension/num_ext.dart';
import 'package:piliplusplus/utils/image_utils.dart';
import 'package:piliplusplus/utils/ios/pip_helper.dart';
import 'package:piliplusplus/utils/page_utils.dart';
import 'package:piliplusplus/utils/platform_utils.dart';
import 'package:piliplusplus/utils/pref_writes.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:piliplusplus/utils/storage_utils.dart';
import 'package:piliplusplus/utils/subtitle_utils.dart';
import 'package:piliplusplus/utils/utils.dart';
import 'package:piliplusplus/utils/video_utils.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:collection/collection.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide showBottomSheet;
import 'package:media_kit/media_kit.dart' show NativePlayer;
import 'package:piliplusplus/pages/video/widgets/header_time_battery_mixin.dart';

export 'package:piliplusplus/pages/video/widgets/header_time_battery_mixin.dart';

part 'header_control_sheets.dart';

class HeaderControl extends StatefulWidget {
  const HeaderControl({
    required this.isPortrait,
    required this.controller,
    required this.videoDetailCtr,
    required this.heroTag,
    super.key,
  });

  final bool isPortrait;
  final PlPlayerController controller;
  final VideoDetailController videoDetailCtr;
  final String heroTag;

  @override
  State<HeaderControl> createState() => HeaderControlState();

  static Future<bool> likeDanmaku(VideoDanmaku extra, int cid) async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录');
      return false;
    }
    final isLike = !extra.isLike;
    final res = await DanmakuHttp.danmakuLike(
      isLike: isLike,
      cid: cid,
      id: extra.id,
    );
    if (res.isSuccess) {
      extra.isLike = isLike;
      if (isLike) {
        extra.like++;
      } else {
        extra.like--;
      }
      SmartDialog.showToast('${isLike ? '' : '取消'}点赞成功');
      return true;
    } else {
      res.toast();
      if (res case Error(:final code)) {
        if (code == 65006) {
          extra.isLike = true;
          return true;
        }
        if (code == 65004) {
          extra.isLike = false;
          return true;
        }
      }
      return false;
    }
  }

  static Future<bool> deleteDanmaku(int id, int cid) async {
    final res = await DanmakuHttp.danmakuRecall(
      cid: cid,
      id: id,
    );
    if (res.isSuccess) {
      SmartDialog.showToast('删除成功');
      return true;
    } else {
      res.toast();
      return false;
    }
  }

  static Future<void> reportDanmaku(
    BuildContext context, {
    required VideoDanmaku extra,
    required PlPlayerController ctr,
  }) {
    if (Accounts.main.isLogin) {
      return autoWrapReportDialog(
        context,
        mid: () => int.parse(extra.mid),
        ReportOptions.danmakuReport,
        withContent: ReportOptions.danmakuReportCheck,
        contentRequired: ReportOptions.danmakuReportCheck,
        (reasonType, reasonDesc, banUid) {
          if (banUid) {
            ctr.filters = DanmakuRuleStore.addUid(
              GStorage.localCache,
              extra.mid,
            );
            DanmakuFilterHttp.danmakuFilterAdd(filter: extra.mid, type: 2);
          }
          return DanmakuHttp.danmakuReport(
            reason: reasonType,
            cid: ctr.cid!,
            id: extra.id,
            content: reasonDesc,
          );
        },
      );
    } else {
      return SmartDialog.showToast('请先登录');
    }
  }

  static Future<void> reportLiveDanmaku(
    BuildContext context, {
    required int roomId,
    required String msg,
    required LiveDanmaku extra,
  }) {
    if (Accounts.main.isLogin) {
      return autoWrapReportDialog(
        context,
        ReportOptions.liveDanmakuReport,
        withContent: ReportOptions.liveDanmakuReportCheck,
        contentRequired: ReportOptions.liveDanmakuReportCheck,
        (reasonType, reasonDesc, banUid) {
          // if (banUid) {
          //   final filter = ctr.filters;
          //   if (filter.dmUid.add(extra.mid)) {
          //     filter.count++;
          //     GStorage.localCache.put(
          //       LocalCacheKey.danmakuFilterRules,
          //       filter,
          //     );
          //   }
          //   DanmakuFilterHttp.danmakuFilterAdd(
          //     filter: extra.mid,
          //     type: 2,
          //   );
          // }
          return LiveHttp.liveDmReport(
            roomId: roomId,
            mid: extra.mid,
            msg: msg,
            reason: ReportOptions.liveDanmakuReport['']![reasonType]!,
            reasonId: reasonType,
            dmType: extra.dmType,
            idStr: extra.id,
            ts: extra.ts,
            sign: extra.ct,
          );
        },
      );
    } else {
      return SmartDialog.showToast('请先登录');
    }
  }
}

class HeaderControlState extends State<HeaderControl>
    with HeaderMixin, TimeBatteryMixin {
  @override
  late final PlPlayerController plPlayerController = widget.controller;
  late final VideoDetailController videoDetailCtr = widget.videoDetailCtr;
  late final PlayUrlModel videoInfo = videoDetailCtr.data;
  static const TextStyle subTitleStyle = TextStyle(fontSize: 12);
  static const TextStyle titleStyle = TextStyle(fontSize: 14);

  String get heroTag => widget.heroTag;
  late final UgcIntroController ugcIntroController;
  late final PgcIntroController pgcIntroController;
  late final LocalIntroController localIntroController;
  late CommonIntroController introController = isFileSource
      ? localIntroController
      : videoDetailCtr.isUgc
      ? ugcIntroController
      : pgcIntroController;

  @override
  bool get isPortrait => widget.isPortrait;
  @override
  late final horizontalScreen = videoDetailCtr.horizontalScreen;

  Box setting = GStorage.setting;

  @override
  void initState() {
    super.initState();
    if (isFileSource) {
      introController = Get.find<LocalIntroController>(tag: heroTag);
    } else if (videoDetailCtr.isUgc) {
      introController = Get.find<UgcIntroController>(tag: heroTag);
    } else {
      introController = Get.find<PgcIntroController>(tag: heroTag);
    }
  }

  static void showPlayerInfo(
    BuildContext context, {
    required NativePlayer player,
  }) => _showPlayerInfoDialog(context, player: player);

  Widget? _buildDanmakuList(List<DanmakuItem<DanmakuExtra>> list) {
    if (list.isEmpty) return null;

    return SliverList.builder(
      itemCount: list.length,
      itemBuilder: (context, index) {
        final item = list[index];
        final extra = item.content.extra! as VideoDanmaku;
        return ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
          onLongPress: () => Utils.copyText(item.content.text),
          title: Text(
            item.content.text,
            style: const TextStyle(fontSize: 14),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Builder(
                builder: (context) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    iconButton(
                      onPressed: () async {
                        if (await HeaderControl.likeDanmaku(
                              extra,
                              plPlayerController.cid!,
                            ) &&
                            context.mounted) {
                          (context as Element).markNeedsBuild();
                        }
                      },
                      icon: extra.isLike
                          ? const Icon(CustomIcons.player_dm_tip_like_solid)
                          : const Icon(CustomIcons.player_dm_tip_like),
                    ),
                    if (extra.like > 0)
                      Positioned(
                        left: 24.5,
                        top: 1.5,
                        child: Text(
                          extra.like.toString(),
                          style: const TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 0,
                            // fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (item.content.selfSend)
                iconButton(
                  onPressed: () => HeaderControl.deleteDanmaku(
                    extra.id,
                    plPlayerController.cid!,
                  ).then((_) => item.expired = true),
                  icon: const Icon(CustomIcons.player_dm_tip_recall),
                )
              else
                iconButton(
                  onPressed: () => HeaderControl.reportDanmaku(
                    context,
                    extra: extra,
                    ctr: plPlayerController,
                  ),
                  icon: const Icon(CustomIcons.player_dm_tip_back),
                ),
            ],
          ),
        );
      },
    );
  }

  late final isFileSource = videoDetailCtr.isFileSource;

  static const btnWidth = 42.0;
  static const btnHeight = 34.0;
  static const btnStyle = ButtonStyle(padding: WidgetStatePropertyAll(.zero));

  @override
  Widget build(BuildContext context) {
    final isFullScreen = this.isFullScreen;
    final isFSOrPip = isFullScreen || plPlayerController.isDesktopPip;
    final showFSActionItem =
        !isFileSource && plPlayerController.showFSActionItem && isFSOrPip;
    showCurrTimeIfNeeded(isFullScreen);

    Widget? title;
    if (introController.videoDetail.value.title != null &&
        (isFullScreen ||
            ((!horizontalScreen || plPlayerController.isDesktopPip) &&
                !isPortrait))) {
      title = Padding(
        key: titleKey,
        padding: isPortrait
            ? EdgeInsets.zero
            : const EdgeInsets.only(right: 10),
        child: Obx(
          () {
            final videoDetail = introController.videoDetail.value;
            final String title;
            if (isFileSource || videoDetail.videos == 1) {
              title = videoDetail.title!;
            } else {
              title =
                  videoDetail.pages
                      ?.firstWhereOrNull(
                        (e) => e.cid == videoDetailCtr.cid.value,
                      )
                      ?.part ??
                  videoDetail.title!;
            }
            return MarqueeText(
              title,
              spacing: 30,
              velocity: 30,
              strutStyle: const StrutStyle(fontSize: 16, leading: 0),
              style: const TextStyle(color: Colors.white, fontSize: 16),
              provider: effectiveProvider,
            );
          },
        ),
      );
      if (introController.isShowOnlineTotal) {
        title = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            Obx(
              () => Text(
                '${introController.total.value}人正在看',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        );
      }
    }

    return Padding(
      padding: const .symmetric(vertical: 12),
      child: Column(
        mainAxisSize: .min,
        children: [
          PlayerBar(
            left: Row(
              mainAxisSize: .min,
              children: [
                SizedBox(
                  width: btnWidth,
                  height: btnHeight,
                  child: IconButton(
                    tooltip: '返回',
                    style: btnStyle,
                    icon: const Icon(
                      FontAwesomeIcons.arrowLeft,
                      size: 15,
                      color: Colors.white,
                    ),
                    onPressed: () =>
                        plPlayerController.onPopInvokedWithResult(false, null),
                  ),
                ),
                if (!plPlayerController.isDesktopPip &&
                    (!isFullScreen || !isPortrait))
                  SizedBox(
                    width: btnWidth,
                    height: btnHeight,
                    child: IconButton(
                      tooltip: '返回主页',
                      style: btnStyle,
                      icon: const Icon(
                        FontAwesomeIcons.house,
                        size: 15,
                        color: Colors.white,
                      ),
                      onPressed: plPlayerController.onCloseAll,
                    ),
                  ),
              ],
            ),
            right: Row(
              mainAxisSize: .min,
              children: [
                // show current datetime
                ...?timeBatteryWidgets,
                if (PlatformUtils.isDesktop && !plPlayerController.isDesktopPip)
                  Obx(() {
                    final isAlwaysOnTop =
                        plPlayerController.isAlwaysOnTop.value;
                    return SizedBox(
                      width: btnWidth,
                      height: btnHeight,
                      child: IconButton(
                        style: btnStyle,
                        tooltip: '${isAlwaysOnTop ? '取消' : ''}置顶',
                        onPressed: () =>
                            plPlayerController.setAlwaysOnTop(!isAlwaysOnTop),
                        icon: isAlwaysOnTop
                            ? const Icon(
                                size: 19,
                                Icons.push_pin,
                                color: Colors.white,
                              )
                            : const Icon(
                                size: 19,
                                Icons.push_pin_outlined,
                                color: Colors.white,
                              ),
                      ),
                    );
                  }),
                if (!isFileSource) ...[
                  if (!isFSOrPip) ...[
                    if (videoDetailCtr.isUgc)
                      SizedBox(
                        width: btnWidth,
                        height: btnHeight,
                        child: IconButton(
                          tooltip: '听音频',
                          style: btnStyle,
                          onPressed: videoDetailCtr.toAudioPage,
                          icon: const Icon(
                            Icons.headphones_outlined,
                            size: 19,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    SizedBox(
                      width: btnWidth,
                      height: btnHeight,
                      child: IconButton(
                        tooltip: '投屏',
                        style: btnStyle,
                        onPressed: videoDetailCtr.onCast,
                        icon: const Icon(
                          Icons.cast,
                          size: 19,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                  if (kDebugMode || plPlayerController.enableSponsorBlock)
                    SizedBox(
                      width: btnWidth,
                      height: btnHeight,
                      child: IconButton(
                        tooltip: '提交片段',
                        style: btnStyle,
                        onPressed: () => videoDetailCtr.onBlock(context),
                        icon: const Icon(
                          CustomIcons.shield_play_arrow,
                          size: 20,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
                if (plPlayerController.enableBlock)
                  Obx(
                    () => videoDetailCtr.segmentProgressList.isNotEmpty
                        ? SizedBox(
                            width: btnWidth,
                            height: btnHeight,
                            child: IconButton(
                              tooltip: '片段信息',
                              style: btnStyle,
                              onPressed: videoDetailCtr.showSBDetail,
                              icon: const Icon(
                                MdiIcons.advertisements,
                                size: 19,
                                color: Colors.white,
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                if (!isPortrait || isFullScreen || PlatformUtils.isDesktop) ...[
                  SizedBox(
                    width: btnWidth,
                    height: btnHeight,
                    child: IconButton(
                      tooltip: '发弹幕',
                      style: btnStyle,
                      onPressed: videoDetailCtr.showShootDanmakuSheet,
                      icon: const Icon(
                        Icons.comment_outlined,
                        size: 19,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: btnWidth,
                    height: btnHeight,
                    child: Obx(
                      () {
                        final enableShowDanmaku =
                            plPlayerController.enableShowDanmaku.value;
                        return IconButton(
                          tooltip: "${enableShowDanmaku ? '关闭' : '开启'}弹幕",
                          style: btnStyle,
                          onPressed: () {
                            final newVal = !enableShowDanmaku;
                            plPlayerController.enableShowDanmaku.value = newVal;
                            if (!plPlayerController.tempPlayerConf) {
                              PrefWrites.danmakuEnabled(newVal, live: false);
                            }
                          },
                          icon: enableShowDanmaku
                              ? const Icon(
                                  size: 20,
                                  CustomIcons.dm_on,
                                  color: Colors.white,
                                )
                              : const Icon(
                                  size: 20,
                                  CustomIcons.dm_off,
                                  color: Colors.white,
                                ),
                        );
                      },
                    ),
                  ),
                ],
                SizedBox(
                  width: btnWidth,
                  height: btnHeight,
                  child: IconButton(
                    tooltip: '弹幕设置',
                    style: btnStyle,
                    onPressed: showSetDanmaku,
                    icon: const Icon(
                      size: 20,
                      CustomIcons.dm_settings,
                      color: Colors.white,
                    ),
                  ),
                ),
                if ((Platform.isAndroid && PiliAndroidHelper.isPipAvailable) ||
                    (Platform.isIOS && IOSPipHelper.isAvailable) ||
                    (PlatformUtils.isDesktop && !isFullScreen))
                  SizedBox(
                    width: btnWidth,
                    height: btnHeight,
                    child: IconButton(
                      tooltip: '画中画',
                      style: btnStyle,
                      onPressed: () {
                        if (PlatformUtils.isDesktop) {
                          plPlayerController.toggleDesktopPip();
                        } else {
                          plPlayerController.enterPip();
                        }
                      },
                      icon: const Icon(
                        Icons.picture_in_picture_outlined,
                        size: 19,
                        color: Colors.white,
                      ),
                    ),
                  ),
                SizedBox(
                  width: btnWidth,
                  height: btnHeight,
                  child: IconButton(
                    tooltip: "更多设置",
                    style: btnStyle,
                    onPressed: showSettingSheet,
                    icon: const Icon(
                      Icons.more_vert_outlined,
                      size: 19,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            title: title,
          ),
          if (showFSActionItem)
            Row(
              mainAxisAlignment: .end,
              crossAxisAlignment: .start,
              children: [
                SizedBox(
                  width: btnWidth,
                  height: btnHeight,
                  child: Obx(
                    () => ActionItem(
                      expand: false,
                      icon: const Icon(
                        FontAwesomeIcons.thumbsUp,
                        color: Colors.white,
                      ),
                      selectIcon: const Icon(FontAwesomeIcons.solidThumbsUp),
                      selectStatus: introController.hasLike.value,
                      semanticsLabel: '点赞',
                      animation: introController.tripleAnimation,
                      onStartTriple: () {
                        plPlayerController.tripling = true;
                        introController.onStartTriple();
                      },
                      onCancelTriple: ([bool isTapUp = false]) {
                        plPlayerController
                          ..tripling = false
                          ..hideTaskControls();
                        introController.onCancelTriple(isTapUp);
                      },
                    ),
                  ),
                ),
                SizedBox(
                  width: btnWidth,
                  height: btnHeight,
                  child: Obx(
                    () => ActionItem(
                      expand: false,
                      animation: introController.tripleAnimation,
                      icon: const Icon(
                        FontAwesomeIcons.b,
                        color: Colors.white,
                      ),
                      selectIcon: const Icon(FontAwesomeIcons.b),
                      onTap: introController.actionCoinVideo,
                      selectStatus: introController.hasCoin,
                      semanticsLabel: '投币',
                    ),
                  ),
                ),
                SizedBox(
                  width: btnWidth,
                  height: btnHeight,
                  child: Obx(
                    () => ActionItem(
                      expand: false,
                      animation: introController.tripleAnimation,
                      icon: const Icon(
                        FontAwesomeIcons.star,
                        color: Colors.white,
                      ),
                      selectIcon: const Icon(FontAwesomeIcons.solidStar),
                      onTap: () => introController.showFavBottomSheet(context),
                      onLongPress: () => introController.showFavBottomSheet(
                        context,
                        isLongPress: true,
                      ),
                      selectStatus: introController.hasFav.value,
                      semanticsLabel: '收藏',
                    ),
                  ),
                ),
                SizedBox(
                  width: btnWidth,
                  height: btnHeight,
                  child: ActionItem(
                    expand: false,
                    icon: const Icon(CustomIcons.download, color: Colors.white),
                    onTap: () => videoDetailCtr.onDownload(context),
                    text: '缓存',
                    semanticsLabel: '缓存',
                  ),
                ),
                SizedBox(
                  width: btnWidth,
                  height: btnHeight,
                  child: ActionItem(
                    expand: false,
                    icon: const Icon(
                      FontAwesomeIcons.shareFromSquare,
                      color: Colors.white,
                    ),
                    onTap: () => introController.actionShareVideo(context),
                    semanticsLabel: '分享',
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
