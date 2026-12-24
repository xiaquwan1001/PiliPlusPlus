part of 'controller.dart';

extension VideoDetailControllerPlayUrlParts on VideoDetailController {
  VideoItem findVideoByQa(int qa, {bool setCodecs = false}) {
    /// 根据currentVideoQa和currentDecodeFormats 重新设置videoUrl
    final videoList = data.dash!.video!.where((i) => i.id == qa).toList();

    final currentCodes = currentDecodeFormats.codes;
    VideoItem? bestVideo;
    int bestIndex = preferCodecs.length;
    for (final video in videoList) {
      final codecs = video.codecs!;
      if (currentCodes.any(codecs.startsWith)) {
        return video;
      }
      for (int i = 0; i < bestIndex; i++) {
        if (preferCodecs[i].codes.any(codecs.startsWith)) {
          bestIndex = i;
          bestVideo = video;
          break;
        }
      }
    }

    if (setCodecs) {
      if (bestIndex < preferCodecs.length) {
        currentDecodeFormats = preferCodecs[bestIndex];
      } else {
        currentDecodeFormats = VideoDecodeFormatType.fromString(
          videoList.first.codecs!,
        );
      }
    }

    return bestVideo ?? videoList.first;
  }

  /// 更新画质、音质。
  ///
  /// playurl 超龄（>20min）时先重取再切换；切换失败（播放器进入
  /// error）时回滚到 [previousVideoQa]。
  Future<void> updatePlayer({VideoQuality? previousVideoQa}) async {
    final currentVideoQa = this.currentVideoQa.value;
    if (currentVideoQa == null) return;
    if (!isFileSource && isPlayUrlStale) {
      // 只重取地址，随即由下面的 playerInit 完成一次重开（避免双开）
      await queryVideoUrl(fromReset: true, initPlayer: false);
      if (isClosed) return;
    }
    _autoPlay.value = true;
    playedTime = plPlayerController.videoPlayerController?.state.position;
    plPlayerController
      ..isBuffering.value = false
      ..buffered.value = 0;

    firstVideo = findVideoByQa(currentVideoQa.code, setCodecs: true);
    videoUrl = VideoUtils.getCdnUrl(firstVideo.playUrls);

    /// 根据currentAudioQa 重新设置audioUrl
    if (currentAudioQa != null) {
      final firstAudio = data.dash!.audio!.firstWhere(
        (i) => i.id == currentAudioQa!.code,
        orElse: () => data.dash!.audio!.first,
      );
      audioUrl = VideoUtils.getCdnUrl(firstAudio.playUrls, isAudio: true);
    }

    await playerInit();

    if (!isClosed &&
        plPlayerController.dataStatus.error &&
        previousVideoQa != null) {
      // 切换失败：回滚画质（含缓存画质），避免下次进页面默认值也是错的
      this.currentVideoQa.value = previousVideoQa;
      plPlayerController.cacheVideoQa = previousVideoQa.code;
    }
  }

  void setLanguage(String language) {
    if (currLang.value == language) return;
    if (!isLoginVideo) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    currLang.value = language;
    queryVideoUrl(fromReset: true);
  }

  Future<LoadingState<PlayUrlModel>> _getVideoUrl(int quality) {
    return VideoHttp.videoUrl(
      cid: cid.value,
      bvid: bvid,
      qn: quality,
      epid: epId,
      seasonId: seasonId,
      tryLook: plPlayerController.tryLook,
      videoType: _actualVideoType ?? videoType,
      language: currLang.value,
      voiceBalance: plPlayerController.enableAudioNormalization,
    );
  }

  Future<void> _supplementVideoQualities(
    PlayUrlModel target, {
    required int gen,
    required int requestCid,
  }) async {
    final quality = target.missingVideoQualityBelowHighest;
    if (quality == -1) return;
    final result = await _getVideoUrl(quality);
    if (result case Success(:final response)) {
      VideoDetailController.mergeSupplementQualities(
        target: target,
        supplement: response,
        gen: gen,
        currentGen: _queryGen,
        isClosed: isClosed,
        capturedCid: requestCid,
        currentCid: cid.value,
      );
    }
  }

  Future<DataSource> _refetchDataSource() async {
    if (isClosed) {
      // 共享播放器上可能因页面叠层/直播复原还留着已关闭页面的回调，
      // 关闭后绝不能再拿旧页面的 cid/状态去取 playurl。
      throw StateError('视频页已关闭');
    }
    final ok = await queryVideoUrl(
      fromReset: true,
      initPlayer: false,
      keepPlayerOnError: true,
    );
    final video = videoUrl;
    if (!ok || video == null) {
      throw StateError('重新获取播放地址失败');
    }
    return wrapPlayCacheSource(
      videoUrl: video,
      audioUrl: audioUrl,
      backups: firstVideo.backupUrl ?? const [],
    );
  }

  /// refetch 失败：保留播放器，让 `dataStatus.error` 错误占位（含重试）
  /// 可见，而不是被 view 的 `!videoState || !autoPlay` gating 换成封面。
  bool _failRefetch(String message) {
    plPlayerController
      ..lastPlayerError.value = message
      ..dataStatus.value = DataStatus.error;
    return false;
  }

  @pragma('vm:prefer-inline')
  Future<bool> _queryVideoUrl(
    bool fromReset,
    bool autoFullScreenFlag,
    int gen, {
    bool initPlayer = true,
    bool keepPlayerOnError = false,
  }) async {
    if (plPlayerController.enableSponsorBlock && isBlock && !fromReset) {
      querySponsorBlock(bvid: bvid, cid: cid.value);
    }
    if (PlatformUtils.isMobile || Platform.isLinux) {
      final isWiFi = await ConnectivityUtils.isWiFi;
      if (plPlayerController.cacheVideoQa == null) {
        plPlayerController
          ..cacheVideoQa = isWiFi
              ? Pref.defaultVideoQa
              : Pref.defaultVideoQaCellular
          ..cacheAudioQa = isWiFi
              ? Pref.defaultAudioQa
              : Pref.defaultAudioQaCellular;
      }
      preferCodecs = isWiFi ? Pref.preferCodecs : Pref.preferCodecsCellular;
    }
    if (gen != _queryGen || isClosed) return false;

    final result = await _getVideoUrl(VideoQuality.hdrVivid.code);
    // 旧请求（参数已被新请求覆盖）直接丢弃，避免 cid/画质错配
    if (gen != _queryGen || isClosed) return false;

    if (result case Success(:final response)) {
      data = response;
      if (data.dash != null) {
        await _supplementVideoQualities(
          response,
          gen: gen,
          requestCid: cid.value,
        );
      }
      if (gen != _queryGen || isClosed) return false;

      languages.value = data.language?.items;
      currLang.value = data.curLanguage;

      volume = data.volume;

      if (!fromReset) {
        final progress = args.remove('progress');
        if (progress != null) {
          defaultST = Duration(milliseconds: progress);
        } else {
          defaultST = Duration(milliseconds: data.lastPlayTime);
        }
      }

      if (!isUgc && !fromReset && plPlayerController.enablePgcSkip) {
        if (data.clipInfoList case final clipInfoList?) {
          resetBlock();
          handleSBData(clipInfoList);
        }
      }

      if (data.acceptDesc?.contains('试看') == true) {
        SmartDialog.showToast(
          '该视频为专属视频，仅提供试看',
          displayTime: const Duration(seconds: 3),
        );
      }
      final dash = data.dash;
      if (dash == null) {
        if (data.durl case final durl?) {
          // it will cause all files to be opened simultaneously
          if (durl.length > 1) {
            // TODO: refa
            final sb = StringBuffer('edl://!no_chapters;');
            for (var i in durl) {
              final video = VideoUtils.getCdnUrl(i.playUrls);
              sb.write('%${video.length}%$video,length=${i.length! / 1000};');
            }
            videoUrl = sb.toString();
          } else {
            videoUrl = VideoUtils.getCdnUrl(durl.single.playUrls);
          }

          audioUrl = '';

          // 实际为FLV/MP4格式，但已被淘汰，这里仅做兜底处理
          final videoQuality = VideoQuality.fromFormat(
            data.quality!,
            data.supportFormats,
          );
          firstVideo = VideoItem(
            id: data.quality!,
            baseUrl: videoUrl,
            codecs: 'avc1',
            quality: videoQuality,
          );
          _setVideoHeight();
          currentDecodeFormats = VideoDecodeFormatType.AVC;
          currentVideoQa.value = videoQuality;
          _urlFetchedAt = DateTime.now();
          if (initPlayer) await initPlayerIfNeeded(autoFullScreenFlag);
          return true;
        } else if (keepPlayerOnError) {
          return _failRefetch('视频资源不存在');
        } else {
          SmartDialog.showToast('视频资源不存在');
          _autoPlay.value = false;
          videoState.value = false;
          if (plPlayerController.isFullScreen.value) {
            plPlayerController.triggerFullScreen(status: false);
          }
          return false;
        }
      }

      final video = dash.video;
      if (video == null || video.isEmpty) {
        Utils.reportError(
          'null or empty dash video:\n'
          'bvid: $bvid, cid: $cid, seasonId: $seasonId, epId: $epId, '
          'videoType: $_actualVideoType',
        );
        if (keepPlayerOnError) {
          return _failRefetch('视频资源不完整');
        }
        return false;
      }
      final cacheVideoQa = plPlayerController.cacheVideoQa!;
      final (
        int targetQuality,
        FormatItem targetFormat,
        VideoDecodeFormatType targetDecode,
        VideoItem targetVideo,
      ) = VideoUtils.findTargetVideo(
        video,
        cacheVideoQa,
        response.acceptQuality,
        response.supportFormats!,
        preferCodecs,
      );
      firstVideo = targetVideo;
      currentDecodeFormats = targetDecode;
      currentVideoQa.value = VideoQuality.fromCode(targetQuality);
      _setVideoHeight();
      videoUrl = VideoUtils.getCdnUrl(firstVideo.playUrls);

      AudioItem? firstAudio;
      final audioList = dash.audio;
      if (audioList != null && audioList.isNotEmpty) {
        firstAudio = VideoUtils.findTargetAudio(
          audioList,
          plPlayerController.cacheAudioQa,
        );
        audioUrl = VideoUtils.getCdnUrl(firstAudio.playUrls, isAudio: true);
        currentAudioQa = AudioQuality.fromCode(firstAudio.id);
      } else {
        audioUrl = '';
      }
      _urlFetchedAt = DateTime.now();
      if (initPlayer) await initPlayerIfNeeded(autoFullScreenFlag);
      return true;
    } else if (keepPlayerOnError) {
      return _failRefetch('重新获取播放地址失败');
    } else {
      _autoPlay.value = false;
      videoState.value = false;
      if (plPlayerController.isFullScreen.value) {
        plPlayerController.triggerFullScreen(status: false);
      }
      result.toast();
      return false;
    }
  }
}
