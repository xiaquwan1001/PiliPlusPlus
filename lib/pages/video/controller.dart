import 'dart:async';
import 'dart:convert' show utf8, jsonDecode;
import 'dart:io' show Platform, File;
import 'dart:math' show min;
import 'dart:ui';

import 'package:piliplusplus/common/style.dart';
import 'package:piliplusplus/common/widgets/pair.dart';
import 'package:piliplusplus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:piliplusplus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:piliplusplus/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:piliplusplus/grpc/dm.dart';
import 'package:piliplusplus/http/browser_ua.dart';
import 'package:piliplusplus/http/fav.dart';
import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/http/loading_state.dart';
import 'package:piliplusplus/http/user.dart';
import 'package:piliplusplus/http/video.dart';
import 'package:piliplusplus/models/common/account_type.dart';
import 'package:piliplusplus/models/common/sponsor_block/action_type.dart';
import 'package:piliplusplus/models/common/sponsor_block/post_segment_model.dart';
import 'package:piliplusplus/models/common/sponsor_block/segment_model.dart';
import 'package:piliplusplus/models/common/sponsor_block/segment_type.dart';
import 'package:piliplusplus/models/common/video/base_quality.dart';
import 'package:piliplusplus/models/common/video/source_type.dart';
import 'package:piliplusplus/models/common/video/video_decode_type.dart';
import 'package:piliplusplus/models/common/video/video_type.dart';
import 'package:piliplusplus/models/video/play/url.dart';
import 'package:piliplusplus/models_new/download/bili_download_entry_info.dart';
import 'package:piliplusplus/models_new/media_list/media_list.dart';
import 'package:piliplusplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:piliplusplus/models_new/video/video_detail/data.dart';
import 'package:piliplusplus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:piliplusplus/models_new/video/video_pbp/data.dart';
import 'package:piliplusplus/models_new/video/video_play_info/subtitle.dart';
import 'package:piliplusplus/models_new/video/video_stein_edgeinfo/data.dart';
import 'package:piliplusplus/pages/audio/view.dart';
import 'package:piliplusplus/pages/common/publish/publish_route.dart';
import 'package:piliplusplus/pages/search/widgets/search_text.dart';
import 'package:piliplusplus/pages/sponsor_block/block_mixin.dart';
import 'package:piliplusplus/pages/video/download_panel/view.dart';
import 'package:piliplusplus/pages/video/introduction/pgc/controller.dart';
import 'package:piliplusplus/pages/video/introduction/ugc/controller.dart';
import 'package:piliplusplus/pages/video/medialist/view.dart';
import 'package:piliplusplus/pages/video/note/view.dart';
import 'package:piliplusplus/pages/video/post_panel/view.dart';
import 'package:piliplusplus/pages/video/send_danmaku/view.dart';
import 'package:piliplusplus/pages/video/widgets/header_control.dart';
import 'package:piliplusplus/plugin/pl_player/controller.dart';
import 'package:piliplusplus/plugin/pl_player/models/data_source.dart';
import 'package:piliplusplus/plugin/pl_player/models/heart_beat_type.dart';
import 'package:piliplusplus/plugin/pl_player/models/data_status.dart';
import 'package:piliplusplus/plugin/pl_player/models/play_status.dart';
import 'package:piliplusplus/plugin/pl_player/utils/play_url_age.dart';
import 'package:piliplusplus/services/download/download_service.dart';
import 'package:piliplusplus/services/play_cache/cache_session.dart';
import 'package:piliplusplus/services/shutdown_timer_service.dart';
import 'package:piliplusplus/utils/accounts.dart';
import 'package:piliplusplus/utils/connectivity_utils.dart';
import 'package:piliplusplus/utils/extension/nested_scroll_ext.dart';
import 'package:piliplusplus/utils/extension/num_ext.dart';
import 'package:piliplusplus/utils/page_utils.dart';
import 'package:piliplusplus/utils/path_utils.dart';
import 'package:piliplusplus/utils/platform_utils.dart';
import 'package:piliplusplus/utils/reply_scheme_helper.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';
import 'package:piliplusplus/utils/subtitle_utils.dart';
import 'package:piliplusplus/utils/theme_utils.dart';
import 'package:piliplusplus/utils/utils.dart';
import 'package:piliplusplus/utils/video_utils.dart';
import 'package:collection/collection.dart';
import 'package:dio/dio.dart' show Options;
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart'
    show ExtendedNestedScrollViewState;
import 'package:flutter/foundation.dart'
    show kDebugMode, compute, visibleForTesting;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' hide Subtitle;

part 'controller_playurl_parts.dart';
part 'controller_player_parts.dart';
part 'controller_action_parts.dart';

typedef SubtitleData = ({bool isData, String id});

class VideoDetailController extends GetxController
    with GetTickerProviderStateMixin, BlockMixin {
  /// 路由传参
  late final Map args;
  late String bvid;
  late int aid;
  late final RxInt cid;
  int? epId;
  int? seasonId;
  int? pgcType;
  late final String heroTag;
  late final RxString cover;

  // 视频类型 默认投稿视频
  late final VideoType videoType;
  @override
  late final isUgc = videoType == VideoType.ugc;
  VideoType? _actualVideoType;
  late final ugcIntroCtr = Get.find<UgcIntroController>(tag: heroTag);
  late final pgcIntroCtr = Get.find<PgcIntroController>(tag: heroTag);

  // 页面来源 稍后再看 收藏夹
  late bool isPlayAll;
  late SourceType sourceType;
  late BiliDownloadEntryInfo entry;
  @override
  late bool isFileSource;
  late bool _mediaDesc = false;
  late final RxList<MediaListItemModel> mediaList = <MediaListItemModel>[].obs;
  late String watchLaterTitle;

  /// tabs相关配置
  late TabController tabCtr;

  // 请求返回的视频信息
  late PlayUrlModel data;
  final RxBool videoState = false.obs;

  /// 播放器配置 画质 音质 解码格式
  final Rxn<VideoQuality> currentVideoQa = Rxn<VideoQuality>();
  AudioQuality? currentAudioQa;
  late VideoDecodeFormatType currentDecodeFormats;

  /// 本页会话级播放缓存；仅非 FileSource 时在 [onInit] 创建。
  late final PlayCacheSession playCacheSession;

  String get _playCacheMediaIdentity =>
      'bvid=$bvid;cid=${cid.value};ep=${epId ?? ''};'
      'season=${seasonId ?? ''};pgc=${pgcType ?? ''}';

  /// 稳定 streamKey：媒体身份 + 当前画质/解码格式；不同画质/解码/分P隔离。
  String get playCacheVideoStreamKey =>
      '$_playCacheMediaIdentity;v;'
      'qa=${currentVideoQa.value?.code ?? ''};'
      'dec=${currentDecodeFormats.name}';

  /// 稳定 streamKey：媒体身份 + 当前音质；不同音质/分P隔离。
  String get playCacheAudioStreamKey =>
      '$_playCacheMediaIdentity;a;qa=${currentAudioQa?.code ?? ''}';

  /// 用本页缓存代理包装视频/音频及 backup 地址。
  ///
  /// backup 与主视频共享同一 video streamKey，各自注册 token；同一 streamKey
  /// 下换 token/上游 URL（refetch、backup 轮换）仍命中已有块。
  Future<NetworkSource> wrapPlayCacheSource({
    required String videoUrl,
    required String? audioUrl,
    required List<String> backups,
  }) async {
    final session = playCacheSession;
    final videoKey = playCacheVideoStreamKey;
    final audioKey = playCacheAudioStreamKey;
    final proxiedVideo = await session.proxyUrl(
      streamKey: videoKey,
      upstreamUrl: videoUrl,
    );
    final proxiedAudio = (audioUrl != null && audioUrl.isNotEmpty)
        ? await session.proxyUrl(streamKey: audioKey, upstreamUrl: audioUrl)
        : audioUrl;
    final proxiedBackups = <String>[];
    for (final backup in backups) {
      proxiedBackups.add(
        backup.isEmpty
            ? backup
            : await session.proxyUrl(streamKey: videoKey, upstreamUrl: backup),
      );
    }
    return NetworkSource(
      videoSource: proxiedVideo,
      audioSource: proxiedAudio,
      backups: proxiedBackups,
    );
  }

  // 是否开始自动播放 存在多p的情况下，第二p需要为true
  final RxBool _autoPlay = Pref.autoPlayEnable.obs;

  final videoPlayerKey = GlobalKey();
  final childKey = GlobalKey<MiniScaffoldState>();

  final plPlayerController = PlPlayerController.getInstance()
    ..brightness.value = -1;

  /// 本页注入共享播放器前的 `refetchDataSource`（通常是 null 或别的页面）。
  /// 只用于 [onClose] 时按值复原：共享播放器是进程单例，不能剥掉后来者装的回调。
  Future<DataSource> Function()? _prevRefetchDataSource;

  /// 本页实际装给共享播放器的回调对象。
  ///
  /// `_refetchDataSource` 是 extension 成员，Dart 对 extension 方法 tear-off
  /// 不保证 `==` 相等；保存同一份闭包再比对，才能准确判断「当前回调仍是本页的」。
  Future<DataSource> Function()? _injectedRefetchDataSource;
  bool get setSystemBrightness => plPlayerController.setSystemBrightness;
  bool get removeSafeArea => plPlayerController.removeSafeArea;
  double get uiScale => plPlayerController.uiScale;

  late VideoItem firstVideo;
  String? videoUrl;
  String? audioUrl;
  Duration? defaultST;
  Duration? playedTime;
  String playedTimePos(bool hasParams) {
    final pos = playedTime?.inMilliseconds;
    if (pos != null && pos > 0) {
      return '${hasParams ? '&' : '?'}t=${pos / 1000}';
    }
    return '';
  }

  // 亮度
  double? brightness;

  int? _rotate = PlatformUtils.isDesktop ? 0 : null;
  int calcRotate(int value) => (_rotate! + value) % 360;
  set rotate(int value) {
    if (_rotate == value) return;
    final player = plPlayerController.videoPlayerController;
    if (player == null) return;
    _rotate = value;
    player.setProperty('video-rotate', _rotate.toString());
  }

  late final headerCtrKey = GlobalKey<TimeBatteryMixin>();

  Box setting = GStorage.setting;

  // 预设的解码格式
  late List<VideoDecodeFormatType> preferCodecs = Pref.preferCodecs;

  bool get showReply => isFileSource
      ? false
      : isUgc
      ? plPlayerController.showVideoReply
      : plPlayerController.showBangumiReply;

  bool get showRelatedVideo =>
      isFileSource ? false : plPlayerController.showRelatedVideo;

  ScrollController? introScrollCtr;
  ScrollController get effectiveIntroScrollCtr =>
      introScrollCtr ??= ScrollController();

  PlayerStatus? playerStatus;

  late final scrollKey = GlobalKey<ExtendedNestedScrollViewState>();
  late final RxBool isVertical;
  late final RxDouble scrollRatio = 0.0.obs;

  ScrollController? _scrollCtr;
  ScrollController get scrollCtr => _scrollCtr ??= ScrollController();

  late bool isExpanding = false;
  late bool isCollapsing = false;

  late double minVideoHeight;
  late double maxVideoHeight;
  late double videoHeight;
  late double animHeight;

  AnimationController? animController;
  AnimationController get animationController =>
      animController ??= (AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 200),
      )..addListener(_animListener));

  void refreshPage() {
    scrollKey.currentState?.refresh();
  }

  void _animListener() {
    if (animationController.isForwardOrCompleted) {
      _calcAnimHeight();
      refreshPage();
    }
  }

  void _calcAnimHeight() {
    if (isExpanding) {
      animHeight = clampDouble(
        videoHeight * animationController.value,
        kToolbarHeight,
        videoHeight,
      );
    } else if (isCollapsing) {
      animHeight = clampDouble(
        maxVideoHeight -
            (maxVideoHeight - minVideoHeight) * animationController.value,
        minVideoHeight,
        maxVideoHeight,
      );
    }
  }

  void animToTop() {
    scrollKey.currentState?.animToTop();
  }

  bool _needAnimOnDimensionChanged(bool isVertical) {
    if (isFullScreen) {
      if (PlatformUtils.isMobile) {
        plPlayerController.changeOrientation(isVertical: isVertical);
      }
      return false;
    }
    return true;
  }

  @pragma('vm:notify-debugger-on-exception')
  void _setVideoHeight() {
    try {
      var width = firstVideo.width;
      var height = firstVideo.height;
      if (width == null || height == null) {
        if (isUgc && !isFileSource) {
          final cid = this.cid.value;
          final part = ugcIntroCtr.videoDetail.value.pages?.firstWhereOrNull(
            (e) => e.cid == cid,
          );
          if (part != null) {
            final dimension = part.dimension!;
            width = dimension.width!;
            height = dimension.height!;
          } else {
            return;
          }
        } else {
          return;
        }
      }
      final isVertical = height > width;
      if (_scrollCtr?.hasClients != true) {
        videoHeight = isVertical ? maxVideoHeight : minVideoHeight;
        if (this.isVertical.value != isVertical) {
          this.isVertical.value = isVertical;
          _needAnimOnDimensionChanged(isVertical);
        }
        return;
      }
      if (this.isVertical.value != isVertical) {
        this.isVertical.value = isVertical;
        double videoHeight = isVertical ? maxVideoHeight : minVideoHeight;
        if (this.videoHeight != videoHeight) {
          if (videoHeight > this.videoHeight) {
            // current minVideoHeight
            if (_needAnimOnDimensionChanged(isVertical)) {
              isExpanding = true;
              animationController.forward(
                from: (minVideoHeight - scrollCtr.offset) / maxVideoHeight,
              );
            }
            this.videoHeight = maxVideoHeight;
          } else {
            // current maxVideoHeight
            final currentHeight = (maxVideoHeight - scrollCtr.offset)
                .toPrecision(2);
            double minVideoHeightPrecise = minVideoHeight.toPrecision(2);
            if (currentHeight == minVideoHeightPrecise) {
              this.videoHeight = minVideoHeight;
              if (_needAnimOnDimensionChanged(isVertical)) {
                isExpanding = true;
                animationController.forward(from: 1);
              }
            } else if (currentHeight < minVideoHeightPrecise) {
              // expand
              if (_needAnimOnDimensionChanged(isVertical)) {
                isExpanding = true;
                animationController.forward(
                  from: currentHeight / minVideoHeight,
                );
              }
              this.videoHeight = minVideoHeight;
            } else {
              // collapse
              if (_needAnimOnDimensionChanged(isVertical)) {
                isCollapsing = true;
                animationController.forward(
                  from: scrollCtr.offset / (maxVideoHeight - minVideoHeight),
                );
              }
              this.videoHeight = minVideoHeight;
            }
          }
        }
      } else {
        if (scrollCtr.offset != 0) {
          isExpanding = true;
          animationController.forward(from: 1 - scrollCtr.offset / videoHeight);
        }
      }
    } catch (_) {}
  }

  final isLoginVideo = Accounts.get(AccountType.video).isLogin;

  late final watchProgress = GStorage.watchProgress;

  /// 播放进度按账号隔离（AUDIT §1.3 P2）；匿名时 mid = 0，沿用旧键。
  final progressMid = Accounts.get(AccountType.video).mid;

  void initFileSource(BiliDownloadEntryInfo entry) {
    this.entry = entry;
    // block
    _initLocalSkipIfNeeded();
    // viewPoint
    if (plPlayerController.showViewPoints) {
      final viewPoints = entry.viewPoints;
      if (viewPoints != null && viewPoints.isNotEmpty) {
        try {
          final duration = (entry.totalTimeMilli / 1000);
          viewPointList.value = viewPoints
              .map((e) => e.toSegment(duration))
              .toList();
        } catch (_) {
          if (kDebugMode) rethrow;
        }
      }
    }
    // subtitle
    final subtitles = entry.subtitles;
    if (subtitles != null && subtitles.isNotEmpty) {
      this.subtitles.assignAll(subtitles);
      vttSubtitlesIndex.value = 0;
    }
    // volume
    volume = entry.volume;
    firstVideo = VideoItem(
      id: entry.preferedVideoQuality,
      quality: VideoQuality.fromCode(entry.preferedVideoQuality),
      width: entry.ep?.width ?? entry.pageData?.width ?? 1,
      height: entry.ep?.height ?? entry.pageData?.height ?? 1,
    );
    if (WatchProgressStore.read(
          watchProgress,
          mid: progressMid,
          cid: cid.value,
        )
        case final int progress?) {
      if (progress >= entry.totalTimeMilli - 400) {
        defaultST = Duration.zero;
      } else {
        defaultST = Duration(milliseconds: progress);
      }
    } else {
      defaultST = Duration.zero;
    }
    data = PlayUrlModel(timeLength: entry.totalTimeMilli);
    _setVideoHeight();
  }

  @override
  void onInit() {
    super.onInit();
    // 新视频页接管媒体：上一个媒体留下的「等播完」等待态不能跟着复活。
    shutdownTimerService.onMediaDetached();
    args = Get.arguments;
    videoType = args['videoType'];
    if (videoType == VideoType.pgc) {
      if (!isLoginVideo) {
        _actualVideoType = VideoType.ugc;
      }
    }

    bvid = args['bvid'];
    aid = args['aid'];
    cid = RxInt(args['cid']);
    epId = args['epId'];
    seasonId = args['seasonId'];
    pgcType = args['pgcType'];
    heroTag = args['heroTag'];
    cover = RxString(args['cover'] ?? '');
    isVertical = RxBool(args['isVertical'] ?? false);

    sourceType = args['sourceType'] ?? SourceType.normal;
    isFileSource = sourceType == SourceType.file;
    isPlayAll = sourceType != SourceType.normal && !isFileSource;
    if (isFileSource) {
      initFileSource(args['entry']);
    } else {
      playCacheSession = PlayCacheSession.create();
      if (isPlayAll) {
        watchLaterTitle = args['favTitle'];
        _mediaDesc = args['desc'];
        getMediaList();
      }
    }
    if (!isFileSource) {
      _prevRefetchDataSource = plPlayerController.refetchDataSource;
      _injectedRefetchDataSource = _refetchDataSource;
      plPlayerController.refetchDataSource = _injectedRefetchDataSource;
    }

    tabCtr = TabController(
      length: 2,
      vsync: this,
      initialIndex: Pref.defaultShowComment || args.containsKey(rootRpIdKey)
          ? 1
          : 0,
    );
  }

  Future<void> getMediaList({
    bool isReverse = false,
    bool isLoadPrevious = false,
  }) async {
    final count = args['count'];
    if (!isReverse && count != null && mediaList.length >= count) {
      return;
    }
    final res = await UserHttp.getMediaList(
      type: args['mediaType'] ?? sourceType.mediaType,
      bizId: args['mediaId'] ?? -1,
      ps: 20,
      direction: isLoadPrevious ? true : false,
      oid: isReverse
          ? null
          : mediaList.isEmpty
          ? args['isContinuePlaying'] == true
                ? args['oid']
                : null
          : isLoadPrevious
          ? mediaList.first.aid
          : mediaList.last.aid,
      otype: isReverse
          ? null
          : mediaList.isEmpty
          ? null
          : isLoadPrevious
          ? mediaList.first.type
          : mediaList.last.type,
      desc: _mediaDesc,
      sortField: args['sortField'] ?? 1,
      withCurrent: mediaList.isEmpty && args['isContinuePlaying'] == true
          ? true
          : false,
    );
    if (res case Success(:final response)) {
      if (response.mediaList.isNotEmpty) {
        if (isReverse) {
          mediaList.value = response.mediaList;
          for (final item in mediaList) {
            if (item.cid != null) {
              try {
                ugcIntroCtr.onChangeEpisode(item);
              } catch (_) {}
              break;
            }
          }
        } else if (isLoadPrevious) {
          mediaList.insertAll(0, response.mediaList);
        } else {
          mediaList.addAll(response.mediaList);
        }
      }
    } else {
      res.toast();
    }
  }

  bool isPortrait = true;

  bool get horizontalScreen => plPlayerController.horizontalScreen;

  bool get showVideoSheet =>
      (!horizontalScreen && !isPortrait) || plPlayerController.isDesktopPip;

  @override
  late final RxString videoLabel = ''.obs;
  @override
  int? get timeLength => data.timeLength;
  @override
  BlockConfigMixin get blockConfig => plPlayerController;
  @override
  Player? get player => plPlayerController.videoPlayerController;
  @override
  bool get isFullScreen => plPlayerController.isFullScreen.value;
  @override
  bool get autoPlay => _autoPlay.value;
  set autoPlay(bool value) => _autoPlay.value = value;
  @override
  bool get preInitPlayer => plPlayerController.preInitPlayer;
  @override
  int get currPosInMilliseconds =>
      defaultST?.inMilliseconds ?? plPlayerController.positionInMilliseconds;
  @override
  Future<void> seekTo(Duration duration) => plPlayerController.seekTo(duration);

  @override
  Widget buildItem(Object item, Animation<double> animation) {
    final theme = ThemeUtils.theme;
    return Align(
      alignment: Alignment.centerLeft,
      child: SlideTransition(
        position: animation.drive(
          Tween<Offset>(
            begin: const Offset(-1.0, 0.0),
            end: Offset.zero,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: GestureDetector(
            onHorizontalDragUpdate: (DragUpdateDetails details) {
              if (details.delta.dx < 0) {
                onRemoveItem(listData.indexOf(item), item);
              }
            },
            child: SearchText(
              bgColor: theme.colorScheme.secondaryContainer.withValues(
                alpha: 0.8,
              ),
              textColor: theme.colorScheme.onSecondaryContainer,
              padding: const .symmetric(horizontal: 8, vertical: 4),
              fontSize: 14,
              text: item is SegmentModel
                  ? '跳过: ${item.segmentType.shortTitle}'
                  : '上次看到第${(item as int) + 1}P，点击跳转',
              onTap: (_) {
                if (item is int) {
                  try {
                    final part = ugcIntroCtr.videoDetail.value.pages![item];
                    ugcIntroCtr.onChangeEpisode(part);
                    SmartDialog.showToast('已跳至第${item + 1}P');
                  } catch (e) {
                    if (kDebugMode) debugPrint('$e');
                    SmartDialog.showToast('跳转失败');
                  }
                  onRemoveItem(listData.indexOf(item), item);
                } else if (item is SegmentModel) {
                  onSkip(item);
                  onRemoveItem(listData.indexOf(item), item);
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  ({int mode, int fontSize, Color color})? dmConfig;
  String? savedDanmaku;

  Future<void>? initPlayerIfNeeded(bool autoFullScreenFlag) {
    if (_autoPlay.value ||
        (plPlayerController.preInitPlayer && !plPlayerController.processing) &&
            (isFileSource
                ? true
                : videoPlayerKey.currentState?.mounted == true)) {
      return playerInit(
        autoFullScreenFlag: autoFullScreenFlag && _autoPlay.value,
      );
    }
    return null;
  }

  bool isQuerying = false;

  /// playurl 请求代际：最新请求获胜，旧响应直接丢弃（不排队）。
  int _queryGen = 0;

  /// 当前播放地址的取到时间，用于判断地址是否超龄。
  DateTime? _urlFetchedAt;

  bool get isPlayUrlStale => PlayUrlAge.isStale(_urlFetchedAt, DateTime.now());

  final languages = Rxn<List<LanguageItem>>();
  final currLang = Rxn<String>();

  /// 把补充画质的响应（[supplement]）合入本次请求捕获的 [target]。
  ///
  /// 只改 [target] 而不碰当前 `data` 字段，且 await 回来先校验代际/页面状态/
  /// cid：切 P、换源或关页后旧响应一律丢弃，防止上一 cid 的 URL 混入新列表。
  /// 返回是否真的合并。
  @visibleForTesting
  static bool mergeSupplementQualities({
    required PlayUrlModel target,
    required PlayUrlModel? supplement,
    required int gen,
    required int currentGen,
    required bool isClosed,
    required int capturedCid,
    required int currentCid,
  }) {
    if (gen != currentGen || isClosed || capturedCid != currentCid) {
      return false;
    }
    final videos = supplement?.dash?.video;
    if (videos == null || videos.isEmpty) return false;
    target.dash?.video?.merge(videos);
    return true;
  }

  Volume? volume;

  // 视频链接
  /// TODO: merge [DownloadHttp.getVideoUrl].
  /// 重新获取播放地址（[initPlayer] 为 false 时只更新 data/url，
  /// 由 [PlPlayerController.refetchAndPlay] 负责重开播放器）。
  ///
  /// 返回 true 表示拿到了可用地址。
  ///
  /// [keepPlayerOnError] 为 true 时失败只置错误态（保留播放器与错误占位），
  /// 不回落到封面 poster；自动 refetch 走这个模式，首屏仍用默认 false。
  Future<bool> queryVideoUrl({
    bool fromReset = false,
    bool autoFullScreenFlag = false,
    bool initPlayer = true,
    bool keepPlayerOnError = false,
  }) async {
    if (isFileSource) {
      await initPlayerIfNeeded(autoFullScreenFlag);
      return true;
    }
    final gen = ++_queryGen;
    isQuerying = true;
    try {
      return await _queryVideoUrl(
        fromReset,
        autoFullScreenFlag,
        gen,
        initPlayer: initPlayer,
        keepPlayerOnError: keepPlayerOnError,
      );
    } finally {
      if (gen == _queryGen) {
        isQuerying = false;
      }
    }
  }

  late final List<PostSegmentModel> postList = <PostSegmentModel>[];

  late final showVP = true.obs;
  late final viewPointList = <ViewPointSegment>[].obs;

  final RxList<Subtitle> subtitles = RxList<Subtitle>();
  final Map<int, SubtitleData> vttSubtitles = {};
  late final vttSubtitlesIndex = (-1).obs;

  // interactive video
  int? graphVersion;
  EdgeInfoData? steinEdgeInfo;
  late final RxBool showSteinEdgeInfo = false.obs;

  late bool continuePlayingPart = Pref.continuePlayingPart;

  void updateMediaListHistory(int aid) {
    if (args['sortField'] != null) {
      VideoHttp.medialistHistory(
        desc: _mediaDesc ? 1 : 0,
        oid: aid,
        upperMid: args['mediaId'],
      );
    }
  }

  void makeHeartBeat() {
    if (plPlayerController.enableHeart &&
        !plPlayerController.playerStatus.isCompleted &&
        playedTime != null) {
      try {
        plPlayerController.makeHeartBeat(
          data.timeLength != null
              ? (data.timeLength! - playedTime!.inMilliseconds).abs() <= 1000
                    ? -1
                    : playedTime!.inSeconds
              : playedTime!.inSeconds,
          type: HeartBeatType.completed,
          isManual: true,
          aid: aid,
          bvid: bvid,
          cid: cid.value,
          epid: isUgc ? null : epId,
          seasonId: isUgc ? null : seasonId,
          pgcType: isUgc ? null : pgcType,
          videoType: videoType,
        );
      } catch (_) {}
    }
  }

  @override
  void onClose() {
    // 只归还自己装的回调：播放器是进程单例，页面关闭后不能让它继续调用
    // 已关闭控制器的 `_refetchDataSource`（会去取已失效页面的 playurl）。
    if (plPlayerController.refetchDataSource == _injectedRefetchDataSource) {
      plPlayerController.refetchDataSource = _prevRefetchDataSource;
    }
    _injectedRefetchDataSource = null;
    cid.close();
    if (isFileSource) {
      cacheLocalProgress();
    } else {
      unawaited(playCacheSession.dispose());
    }
    introScrollCtr?.dispose();
    introScrollCtr = null;
    tabCtr.dispose();
    _scrollCtr?.dispose();
    animController
      ?..removeListener(_animListener)
      ..dispose();
    subtitles.clear();
    vttSubtitles.clear();
    super.onClose();
  }

  void onReset({bool isStein = false}) {
    // 切 P / 换集 / 换本地文件都是换媒体：旧的等待态随旧媒体作废。
    shutdownTimerService.onMediaDetached();
    if (isFileSource) {
      cacheLocalProgress();
    }

    playedTime = null;
    defaultST = null;
    videoUrl = null;
    audioUrl = null;

    // danmaku
    savedDanmaku = null;

    // subtitle
    subtitles.clear();
    vttSubtitlesIndex.value = -1;
    vttSubtitles.clear();

    // sponsor block
    if (blockConfig.enableBlock) {
      resetBlock();
    }

    // view point
    if (plPlayerController.showViewPoints) {
      viewPointList.clear();
    }

    // volume
    volume = null;

    if (!isFileSource) {
      // language
      languages.value = null;
      currLang.value = null;

      // dm trend
      if (plPlayerController.showDmChart) {
        dmTrend.value = null;
      }

      // interactive video
      if (!isStein) {
        graphVersion = null;
      }
      steinEdgeInfo = null;
      showSteinEdgeInfo.value = false;
    }
  }

  late final Rx<LoadingState<List<double>>?> dmTrend =
      Rx<LoadingState<List<double>>?>(null);
  late final RxBool showDmTrendChart = true.obs;
}
