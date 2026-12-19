import 'dart:async' show StreamSubscription;
import 'dart:io' show Platform;
import 'dart:math';

import 'package:piliplusplus/common/assets.dart';
import 'package:piliplusplus/common/style.dart';
import 'package:piliplusplus/common/widgets/custom_icon.dart';
import 'package:piliplusplus/common/widgets/flutter/pop_scope.dart';
import 'package:piliplusplus/common/widgets/image/network_img_layer.dart';
import 'package:piliplusplus/common/widgets/keep_alive_wrapper.dart';
import 'package:piliplusplus/common/widgets/route_aware_mixin.dart';
import 'package:piliplusplus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:piliplusplus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:piliplusplus/common/widgets/scroll_behavior.dart'
    show NoOverscrollIndicator;
import 'package:piliplusplus/common/widgets/scroll_physics.dart'
    show tabBarView, platformAlwaysClampingPhysics, platformClampingPhysics;
import 'package:piliplusplus/common/widgets/simple_app_bar.dart';
import 'package:piliplusplus/common/widgets/sliver/video_header.dart';
import 'package:piliplusplus/common/widgets/svg/play_icon.dart';
import 'package:piliplusplus/models/common/episode_panel_type.dart';
import 'package:piliplusplus/models/common/pgc_episode_type.dart';
import 'package:piliplusplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:piliplusplus/models_new/video/video_tag/data.dart';
import 'package:piliplusplus/pages/common/common_intro_controller.dart';
import 'package:piliplusplus/pages/danmaku/view.dart';
import 'package:piliplusplus/pages/episode_panel/view.dart';
import 'package:piliplusplus/pages/video/ai_conclusion/view.dart';
import 'package:piliplusplus/pages/video/controller.dart';
import 'package:piliplusplus/pages/video/introduction/local/controller.dart';
import 'package:piliplusplus/pages/video/introduction/local/view.dart';
import 'package:piliplusplus/pages/video/introduction/pgc/controller.dart';
import 'package:piliplusplus/pages/video/introduction/pgc/view.dart';
import 'package:piliplusplus/pages/video/introduction/pgc/widgets/intro_detail.dart';
import 'package:piliplusplus/pages/video/introduction/pgc/widgets/season.dart'
    as pgc;
import 'package:piliplusplus/pages/video/introduction/ugc/controller.dart';
import 'package:piliplusplus/pages/video/introduction/ugc/view.dart';
import 'package:piliplusplus/pages/video/introduction/ugc/widgets/page.dart';
import 'package:piliplusplus/pages/video/introduction/ugc/widgets/season.dart'
    as ugc;
import 'package:piliplusplus/pages/video/member/controller.dart';
import 'package:piliplusplus/pages/video/member/view.dart';
import 'package:piliplusplus/pages/video/related/view.dart';
import 'package:piliplusplus/pages/video/reply/controller.dart';
import 'package:piliplusplus/pages/video/reply/view.dart';
import 'package:piliplusplus/pages/video/view_point/view.dart';
import 'package:piliplusplus/pages/video/widgets/header_control.dart';
import 'package:piliplusplus/pages/video/widgets/intro_layout.dart';
import 'package:piliplusplus/pages/video/widgets/player_focus.dart';
import 'package:piliplusplus/plugin/pl_player/controller.dart';
import 'package:piliplusplus/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:piliplusplus/plugin/pl_player/models/play_repeat.dart';
import 'package:piliplusplus/plugin/pl_player/models/play_status.dart';
import 'package:piliplusplus/plugin/pl_player/utils/fullscreen.dart';
import 'package:piliplusplus/plugin/pl_player/utils/pop_return_policy.dart';
import 'package:piliplusplus/plugin/pl_player/view/view.dart';
import 'package:piliplusplus/services/service_locator.dart';
import 'package:piliplusplus/services/shutdown_timer_service.dart'
    show shutdownTimerService;
import 'package:piliplusplus/utils/accounts.dart';
import 'package:piliplusplus/utils/android/bindings.g.dart';
import 'package:piliplusplus/utils/extension/scroll_controller_ext.dart';
import 'package:piliplusplus/utils/extension/theme_ext.dart';
import 'package:piliplusplus/utils/image_utils.dart';
import 'package:piliplusplus/utils/max_screen_size.dart';
import 'package:piliplusplus/utils/theme_utils.dart';
import 'package:piliplusplus/utils/mobile_observer.dart';
import 'package:piliplusplus/utils/num_utils.dart';
import 'package:piliplusplus/utils/page_utils.dart';
import 'package:piliplusplus/utils/platform_utils.dart';
import 'package:piliplusplus/utils/pref_writes.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:flutter/foundation.dart' show kDebugMode, clampDouble;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';

part 'view_player_parts.dart';
part 'view_layout_parts.dart';
part 'view_panel_parts.dart';

class VideoDetailPageV extends StatefulWidget {
  const VideoDetailPageV({super.key});

  @override
  State<VideoDetailPageV> createState() => _VideoDetailPageVState();
}

class _VideoDetailPageVState extends State<VideoDetailPageV>
    with RouteAware, RouteAwareMixin, WidgetsBindingObserver {
  final heroTag = Get.arguments['heroTag'];

  late final VideoDetailController videoDetailController;

  // 评论显示开关可在播放器「更多设置」里随时改：首次需要时才注册评论 controller。
  VideoReplyController? _videoReplyControllerCache;
  VideoReplyController get _videoReplyController => _ensureReplyController();
  VideoReplyController _ensureReplyController() {
    if (_videoReplyControllerCache case final controller?) {
      return controller;
    }
    final controller = Get.put(
      VideoReplyController(heroTag: heroTag),
      tag: heroTag,
    );
    _videoReplyControllerCache = controller;
    return controller;
  }

  PlPlayerController? plPlayerController;

  StreamSubscription<dynamic>? _livePrefsSub;

  // intro ctr
  late final CommonIntroController introController;
  late final UgcIntroController ugcIntroController;
  late final PgcIntroController pgcIntroController;
  late final LocalIntroController localIntroController;

  // dart format off
  CommonIntroController _initIntroCtr() {
    if (videoDetailController.isFileSource) {
      return localIntroController = Get.put(LocalIntroController(), tag: heroTag);
    } else if (videoDetailController.isUgc) {
      return ugcIntroController = Get.put(UgcIntroController(), tag: heroTag);
    } else {
      return pgcIntroController = Get.put(PgcIntroController(), tag: heroTag);
    }
  }
  // dart format on

  bool get autoExitFullscreen =>
      videoDetailController.plPlayerController.autoExitFullscreen;

  bool get autoPlayEnable =>
      videoDetailController.plPlayerController.autoPlayEnable;

  bool get enableVerticalExpand =>
      videoDetailController.plPlayerController.enableVerticalExpand;

  bool get pipNoDanmaku =>
      videoDetailController.plPlayerController.pipNoDanmaku;

  bool isShowing = true;

  bool get isFullScreen =>
      videoDetailController.plPlayerController.isFullScreen.value;

  bool get _shouldShowSeasonPanel {
    if (videoDetailController.isFileSource ||
        isPortrait ||
        !videoDetailController.plPlayerController.horizontalSeasonPanel) {
      return false;
    }
    if (videoDetailController.isUgc) {
      return ugcIntroController.videoDetail.value.hasSeasonOrParts;
    }
    return pgcIntroController.pgcItem.hasEpisodesOrSeasons;
  }

  final videoReplyPanelKey = GlobalKey();
  final videoRelatedKey = GlobalKey();
  final videoIntroKey = GlobalKey();

  @override
  void initState() {
    super.initState();

    videoDetailController = Get.put(VideoDetailController(), tag: heroTag);

    // 隐藏式快捷设置（如「竖屏扩大展示」）改了即时重建本页，无需重进视频。
    _livePrefsSub = videoDetailController.plPlayerController.livePrefsRevision
        .listen((_) {
          if (!mounted) return;
          if (videoDetailController.showReply) {
            _ensureReplyController();
          }
          setState(() {});
        });

    introController = _initIntroCtr();

    _setPlayCallBack();

    if (videoDetailController.removeSafeArea) {
      hideSystemBar();
    }

    if (videoDetailController.showReply) {
      _ensureReplyController();
    }

    videoSourceInit();

    addObserverMobile(this);
  }

  // 获取视频资源，初始化播放器
  void videoSourceInit() {
    videoDetailController.queryVideoUrl(autoFullScreenFlag: true);
    if (videoDetailController.autoPlay) {
      plPlayerController = videoDetailController.plPlayerController;
      plPlayerController!
        ..addStatusLister(playerListener)
        ..addPositionListener(positionListener);
    }
  }

  void positionListener(Duration position) {
    videoDetailController.playedTime = position;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isResume = state == .resumed;
    final ctr = videoDetailController.plPlayerController..visible = isResume;
    if (isResume) {
      if (!ctr.showDanmaku) {
        introController.startTimer();
        ctr.showDanmaku = true;
      }
    } else if (state == .paused) {
      introController.cancelTimer();
      ctr.showDanmaku = false;
    }
  }

  void _setPlayCallBack() {
    PlPlayerController.setPlayCallBack(
      playCallBack,
      playOwner: (tag: heroTag, type: introController.runtimeType),
    );
  }

  Future<void>? playCallBack() {
    if (!isShowing) {
      plPlayerController
        ?..addStatusLister(playerListener)
        ..addPositionListener(positionListener);
    }
    return plPlayerController?.play();
  }

  // 播放器状态监听
  Future<void> playerListener(PlayerStatus status) async {
    final isPlaying = status.isPlaying;
    try {
      if (videoDetailController.scrollCtr.hasClients) {
        if (isPlaying) {
          if (!videoDetailController.isExpanding &&
              videoDetailController.scrollCtr.offset != 0 &&
              !videoDetailController.animationController.isAnimating) {
            videoDetailController.isExpanding = true;
            videoDetailController.animationController.forward(
              from:
                  1 -
                  videoDetailController.scrollCtr.offset /
                      videoDetailController.videoHeight,
            );
          } else {
            videoDetailController.refreshPage();
          }
        } else {
          videoDetailController.refreshPage();
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('handle player status: $e');
    }

    if (status.isCompleted) {
      try {
        if (videoDetailController
                .steinEdgeInfo
                ?.edges
                ?.questions
                ?.firstOrNull
                ?.choices
                ?.isNotEmpty ==
            true) {
          videoDetailController.showSteinEdgeInfo.value = true;
          return;
        }
      } catch (_) {}

      bool exitFlag = true;

      /// 顺序播放 列表循环
      if (shutdownTimerService.isWaiting) {
        shutdownTimerService.handleWaiting();
      } else {
        switch (plPlayerController!.playRepeat) {
          case PlayRepeat.singleCycle:
            exitFlag = false;
            plPlayerController!.play(repeat: true);
          case PlayRepeat.listOrder:
          case PlayRepeat.listCycle:
          case PlayRepeat.autoPlayRelated:
            exitFlag = !introController.nextPlay();
          case PlayRepeat.pause:
        }
      }

      if (exitFlag) {
        if (autoExitFullscreen) {
          plPlayerController!.triggerFullScreen(status: false);
          if (plPlayerController!.controlsLock.value) {
            plPlayerController!.onLockControl(false);
          }
        } else {
          if (plPlayerController!.controlsLock.value &&
              (!Platform.isAndroid || !AndroidHelper.isPipMode)) {
            plPlayerController!.onLockControl(false);
          }
        }
      }
    }
  }

  // 继续播放或重新播放
  void continuePlay() {
    plPlayerController!.play();
  }

  /// 未开启自动播放时触发播放
  Future<void>? handlePlay() {
    if (!videoDetailController.isFileSource) {
      if (videoDetailController.isQuerying) {
        if (kDebugMode) debugPrint('handlePlay: querying');
        return null;
      }
      if (videoDetailController.videoUrl == null ||
          videoDetailController.audioUrl == null) {
        if (kDebugMode) {
          debugPrint('handlePlay: videoUrl/audioUrl not initialized');
        }
        videoDetailController.queryVideoUrl();
        return null;
      }
    }
    final plPlayerController = this.plPlayerController =
        videoDetailController.plPlayerController;
    videoDetailController.autoPlay = true;
    plPlayerController
      ..addStatusLister(playerListener)
      ..addPositionListener(positionListener);
    if (plPlayerController.preInitPlayer) {
      if (plPlayerController.autoEnterFullScreen) {
        plPlayerController.triggerFullScreen();
      }
      return plPlayerController.play();
    } else {
      return videoDetailController.playerInit(
        autoplay: true,
        autoFullScreenFlag: true,
      );
    }
  }

  @override
  void dispose() {
    _livePrefsSub?.cancel();
    plPlayerController
      ?..removeStatusLister(playerListener)
      ..removePositionListener(positionListener);

    Get.delete<HorizontalMemberPageController>(
      tag: videoDetailController.heroTag,
    );

    if (!videoDetailController.isFileSource) {
      if (videoDetailController.isUgc) {
        ugcIntroController
          ..cancelTimer()
          ..videoDetail.close();
      } else {
        pgcIntroController.cancelTimer();
      }
    }

    if (!videoDetailController.removeSafeArea) {
      showSystemBar();
    }

    if (!videoDetailController.plPlayerController.isCloseAll) {
      videoPlayerServiceHandler?.onVideoDetailDispose(heroTag);
      if (plPlayerController != null) {
        videoDetailController.makeHeartBeat();
        plPlayerController!.dispose();
      } else {
        PlPlayerController.updatePlayCount();
      }
    }
    removeObserverMobile(this);

    super.dispose();
  }

  @override
  // 离开当前页面时
  void didPushNext() {
    super.didPushNext();
    isShowing = false;

    removeObserverMobile(this);

    if (Platform.isAndroid && !videoDetailController.setSystemBrightness) {
      ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
    }

    introController.cancelTimer();

    videoDetailController
      ..videoState.value = false
      ..cancelBlockListener()
      ..playerStatus = plPlayerController?.playerStatus
      ..brightness = plPlayerController?.brightness.value;
    if (plPlayerController != null) {
      videoDetailController.makeHeartBeat();
      plPlayerController!
        ..removeStatusLister(playerListener)
        ..removePositionListener(positionListener)
        ..pause();
    }
  }

  @override
  // 返回当前页面时
  void didPopNext() {
    super.didPopNext();

    if (videoDetailController.plPlayerController.isCloseAll) {
      return;
    }

    isShowing = true;

    addObserverMobile(this);

    plPlayerController?.isLive = false;
    if (videoDetailController.plPlayerController.playerStatus.isPlaying &&
        videoDetailController.playerStatus != PlayerStatus.playing) {
      videoDetailController.plPlayerController.pause();
    }

    _setPlayCallBack();

    introController.startTimer();

    if (mounted &&
        Platform.isAndroid &&
        !videoDetailController.setSystemBrightness) {
      if (videoDetailController.brightness != null) {
        plPlayerController?.brightness.value =
            videoDetailController.brightness!;
        if (videoDetailController.brightness != -1.0) {
          ScreenBrightnessPlatform.instance.setApplicationScreenBrightness(
            videoDetailController.brightness!,
          );
        } else {
          ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
        }
      } else {
        ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
      }
    }

    plPlayerController
      ?..addStatusLister(playerListener)
      ..addPositionListener(positionListener);
    // 返回时先问一句「共享播放器里还是本页的媒体吗」：播放器是进程单例，
    // push 出去的第二个视频页会把它换成自己的源，旧页若直接 play() 会放出
    // 别人的声音，而本页 `videoState` 还停在 false（didPushNext 置的）
    // ⇒ 整屏全黑、连控制 UI 都没了（2026-12-14 真机缺陷，判据见
    // `lib/plugin/pl_player/utils/pop_return_policy.dart`）。
    final wasPlaying = videoDetailController.playerStatus?.isPlaying ?? false;
    final sameMedia =
        plPlayerController?.isSameMedia(
          aid: videoDetailController.aid,
          bvid: videoDetailController.bvid,
          cid: videoDetailController.cid.value,
        ) ??
        false;
    if (kDebugMode) {
      // 真机一次复现就能同时看到「三个判据值 + 归属比对 + 朝向/全屏」，
      // 不用再猜黑屏是 videoState 没挂回还是媒体没重开（2026-12-14 缺陷）。
      debugPrint(
        '[didPopNext] autoPlay=${videoDetailController.autoPlay} '
        'hasVC=${plPlayerController?.videoController != null} '
        'stale=${videoDetailController.isPlayUrlStale} wasPlaying=$wasPlaying '
        'sameMedia=$sameMedia playerCid=${plPlayerController?.cid} '
        'pageCid=${videoDetailController.cid.value} '
        'videoState=${videoDetailController.videoState.value} '
        'isFullScreen=$isFullScreen isPortrait=$isPortrait',
      );
    }
    switch (decidePopReturn(
      autoPlay: videoDetailController.autoPlay,
      sameMedia: sameMedia,
      hasVideoController: plPlayerController?.videoController != null,
      playUrlStale: videoDetailController.isPlayUrlStale,
      preInitPlayer: videoDetailController.plPlayerController.preInitPlayer,
    )) {
      case .reattach:
        // 同一媒体：把播放器 UI 挂回来（didPushNext 里被置成 false），
        // 再按离开前的播放意图续上，不重开流。
        videoDetailController.videoState.value = true;
        if (wasPlaying) {
          plPlayerController!.play();
        } else {
          plPlayerController!.pause();
        }
      case .reopen:
        if (videoDetailController.isQuerying) break;
        if (videoDetailController.isPlayUrlStale) {
          videoDetailController.updatePlayer();
        } else {
          // onInit 回调把 `videoState` 置回 true（= 播放器 UI 挂回来）。
          videoDetailController.playerInit(autoplay: wasPlaying);
        }
      case .idle:
        break;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (videoDetailController.removeSafeArea) {
      padding = .zero;
    } else {
      padding = MediaQuery.viewPaddingOf(context);
    }

    final size = MediaQuery.sizeOf(context);
    maxWidth = size.width;
    maxHeight = size.height;
    isWindowMode = MaxScreenSize.isWindowMode(
      width: maxWidth * videoDetailController.uiScale,
      height: maxHeight * videoDetailController.uiScale,
    );
    videoDetailController.plPlayerController.screenRatio = maxHeight / maxWidth;

    final shortestSide = size.shortestSide;
    final minVideoHeight = shortestSide / Style.aspectRatio16x9;
    final maxVideoHeight = max(size.longestSide * 0.65, shortestSide);
    videoDetailController
      ..isPortrait = isPortrait = maxHeight >= maxWidth
      ..minVideoHeight = minVideoHeight
      ..maxVideoHeight = maxVideoHeight
      ..videoHeight = videoDetailController.isVertical.value
          ? maxVideoHeight
          : minVideoHeight;

    theme = videoDetailController.plPlayerController.darkVideoPage
        ? ThemeUtils.darkTheme
        : Theme.of(context);
  }

  bool removeAppBar(bool isFullScreen) =>
      PlatformUtils.isDesktop ||
      videoDetailController.removeSafeArea ||
      (isWindowMode && isFullScreen && !isPortrait);

  Widget get childWhenDisabled {
    return Obx(
      () {
        final isFullScreen = this.isFullScreen;
        return SimpleScaffold(
          appBar: removeAppBar(isFullScreen)
              ? null
              : Obx(
                  () {
                    final scrollRatio = videoDetailController.scrollRatio.value;
                    final brightness = colorScheme.brightness;
                    final Brightness statusBarBrightness;
                    final Brightness statusBarIconBrightness;
                    final backgroundColor = isPortrait && scrollRatio > 0
                        ? Color.lerp(
                            Colors.black,
                            colorScheme.surface,
                            scrollRatio,
                          )!
                        : Colors.black;
                    if (isPortrait && scrollRatio >= 0.5) {
                      statusBarBrightness = brightness;
                      statusBarIconBrightness = brightness.reverse;
                    } else {
                      statusBarBrightness = .dark;
                      statusBarIconBrightness = .light;
                    }
                    return SimpleAppBar(
                      height: padding.top,
                      backgroundColor: backgroundColor,
                      brightness: brightness,
                      statusBarBrightness: statusBarBrightness,
                      statusBarIconBrightness: statusBarIconBrightness,
                    );
                  },
                ),
          body: ExtendedNestedScrollView(
            onlyOneScrollInBody: true,
            physics: platformClampingPhysics,
            key: videoDetailController.scrollKey,
            controller: videoDetailController.scrollCtr,
            scrollBehavior: const NoOverscrollIndicator(),
            pinnedHeaderSliverHeightBuilder: () {
              double pinnedHeight = this.isFullScreen || !isPortrait
                  ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
                  : videoDetailController.isExpanding ||
                        videoDetailController.isCollapsing
                  ? videoDetailController.animHeight
                  : videoDetailController.isCollapsing ||
                        (plPlayerController?.playerStatus.isPlaying ?? false)
                  ? videoDetailController.minVideoHeight
                  : kToolbarHeight;
              if (videoDetailController.isExpanding &&
                  videoDetailController.animationController.value == 1) {
                videoDetailController.isExpanding = false;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  videoDetailController.scrollRatio.value = 0;
                  videoDetailController.refreshPage();
                });
              } else if (videoDetailController.isCollapsing &&
                  videoDetailController.animationController.value == 1) {
                videoDetailController.isCollapsing = false;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  videoDetailController.refreshPage();
                });
              }
              return pinnedHeight;
            },
            headerSliverBuilder: (context, innerBoxIsScrolled) {
              final height = isFullScreen || !isPortrait
                  ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
                  : videoDetailController.isExpanding ||
                        videoDetailController.isCollapsing
                  ? videoDetailController.animHeight
                  : videoDetailController.videoHeight;
              return [
                VideoHeader(
                  minExtent: kToolbarHeight,
                  maxExtent: height,
                  minVideoHeight: videoDetailController.minVideoHeight,
                  onScrollRatioChanged: videoDetailController.scrollRatio.call,
                  child: Stack(
                    clipBehavior: .none,
                    children: [
                      SizedBox(
                        width: maxWidth,
                        height: height,
                        child: videoPlayer(width: maxWidth, height: height),
                      ),
                      _buildHeaderOverlay(),
                    ],
                  ),
                ),
              ];
            },
            body: MiniScaffold(
              key: videoDetailController.childKey,
              body: Column(
                children: [
                  buildTabBar(onTap: videoDetailController.animToTop),
                  Expanded(
                    child: tabBarView(
                      hitTestBehavior: .translucent,
                      controller: videoDetailController.tabCtr,
                      children: [
                        videoIntro(isHorizontal: false, needCtr: false),
                        if (videoDetailController.showReply)
                          videoReplyPanel(isNested: true),
                        if (_shouldShowSeasonPanel) seasonPanel,
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  late ThemeData theme;
  ColorScheme get colorScheme => theme.colorScheme;
  late bool isPortrait;
  late double maxWidth;
  late double maxHeight;
  bool isWindowMode = false;
  late EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (videoDetailController.plPlayerController.isPipMode) {
      child = plPlayer(width: maxWidth, height: maxHeight, isPipMode: true);
    } else if (!videoDetailController.horizontalScreen) {
      child = childWhenDisabled;
    } else if (maxWidth / maxHeight >= kScreenRatio) {
      child = childWhenDisabledLandscape;
    } else if (maxWidth / Style.aspectRatio16x9 < 0.4 * maxHeight) {
      child = childWhenDisabled;
    } else {
      child = childWhenDisabledAlmostSquare;
    }
    if (videoDetailController.plPlayerController.keyboardControl) {
      child = PlayerFocus(
        plPlayerController: videoDetailController.plPlayerController,
        introController: introController,
        onSendDanmaku: videoDetailController.showShootDanmakuSheet,
        canPlay: () {
          if (videoDetailController.autoPlay) {
            return true;
          }
          handlePlay();
          return false;
        },
        onSkipSegment: videoDetailController.onSkipSegment,
        child: child,
      );
    }
    return videoDetailController.plPlayerController.darkVideoPage
        ? Theme(data: theme, child: child)
        : child;
  }

  Widget get seasonPanel {
    if (videoDetailController.isUgc) return ugcSeasonPanel;
    return pgcSeasonPanel;
  }

  Widget get pgcSeasonPanel {
    Widget child = EpisodePanel(
      type: .pgc,
      isSidePanel: true,
      enableSlide: false,
      introController: introController,
    );
    if (pgcIntroController.pgcItem.hasSeasons) {
      child = Column(
        children: [
          Padding(
            padding: const .only(left: 12, top: 8, right: 12),
            child: Builder(
              builder: (context) {
                return pgc.SeasonPanel(
                  pgcController: pgcIntroController,
                  onSeasonChanged: () {
                    if (context.mounted) (context as Element).markNeedsBuild();
                    final introState = videoIntroKey.currentState;
                    if (introState != null && introState.mounted) {
                      introState.setState(() {});
                    }
                  },
                );
              },
            ),
          ),
          Expanded(child: child),
        ],
      );
    }
    return KeepAliveWrapper(child: child);
  }

  Widget get ugcSeasonPanel {
    final videoDetail = ugcIntroController.videoDetail.rawValue;
    return KeepAliveWrapper(
      child: Column(
        children: [
          if (videoDetail.hasParts)
            if (videoDetail.ugcSeason != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: PagePanel(
                  showList: false,
                  showEpisodes: showEpisodes,
                  ugcIntroController: ugcIntroController,
                ),
              )
            else
              Expanded(
                child: EpisodePanel(
                  type: .part,
                  isSidePanel: true,
                  enableSlide: false,
                  onReverse: () => onReversePlay(isSeason: false),
                  introController: introController,
                ),
              ),
          if (videoDetail.ugcSeason != null) ...[
            if (videoDetail.hasParts) ...[
              const SizedBox(height: 8),
              Divider(
                height: 1,
                color: colorScheme.outline.withValues(alpha: 0.1),
              ),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ugc.SeasonPanel(
                canTap: false,
                showEpisodes: showEpisodes,
                ugcIntroController: ugcIntroController,
              ),
            ),
            Expanded(
              child: EpisodePanel(
                type: .season,
                isSidePanel: true,
                enableSlide: false,
                onReverse: () => onReversePlay(isSeason: true),
                introController: introController,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
