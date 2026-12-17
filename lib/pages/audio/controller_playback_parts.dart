part of 'controller.dart';

extension _AudioControllerPlaybackParts on AudioController {
  void _updateCurrItem(DetailItem item) {
    audioItem.value = item;
    hasLike.value = item.stat.hasLike_7;
    coinNum.value = item.stat.hasCoin_8 ? 2 : 0;
    hasFav.value = item.stat.hasFav;
    videoPlayerServiceHandler?.onVideoDetailChange(
      item,
      (subId.firstOrNull ?? oid).toInt(),
      hashCode.toString(),
    );
  }

  Future<void> _queryPlayList({
    bool isInit = false,
    bool isLoadPrev = false,
    bool isLoadNext = false,
  }) async {
    final res = await AudioGrpc.audioPlayList(
      id: id,
      oid: isInit ? oid : null,
      subId: isInit ? subId : null,
      itemType: isInit ? itemType : null,
      from: isInit ? from : null,
      next: isLoadPrev
          ? _prev
          : isLoadNext
          ? _next
          : null,
      extraId: extraId,
      order: order,
    );
    if (res case Success(:final response)) {
      if (isInit) {
        late final paginationReply = response.paginationReply;
        _prev = response.reachStart ? null : paginationReply.prev;
        _next = response.reachEnd ? null : paginationReply.next;
        final index = response.list.indexWhere((e) => e.item.oid == oid);
        if (index != -1) {
          this.index = index;
          _updateCurrItem(response.list[index]);
          playlist = response.list;
        }
      } else if (isLoadPrev) {
        _prev = response.reachStart ? null : response.paginationReply.prev;
        if (response.list.isNotEmpty) {
          index += response.list.length;
          playlist?.insertAll(0, response.list);
        }
      } else if (isLoadNext) {
        _next = response.reachEnd ? null : response.paginationReply.next;
        if (response.list.isNotEmpty) {
          playlist?.addAll(response.list);
        }
      }
    } else {
      res.toast();
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  void _querySponsorBlock() {
    if (isUgc && enableSponsorBlock) {
      try {
        final bvid = IdUtils.av2bv(oid.toInt());
        final cid = subId.first.toInt();
        querySponsorBlock(bvid: bvid, cid: cid);
      } catch (_) {}
    }
  }

  /// 统一的重试入口：流错误、playurl 异常、打开 media 失败共用
  /// [_playUrlAttempts] 预算与同一个可取消 Timer。
  void _schedulePlayUrlRetry(PlayerErrorKind kind) {
    if (_playUrlExhausted || _playUrlRetryTimer != null) return;
    final decision = PlayerErrorPolicy.decideRetry(kind, _playUrlAttempts);
    if (!decision.shouldRetry) {
      _playUrlExhausted = true;
      SmartDialog.showToast('音频加载失败，已停止自动重试');
      return;
    }
    _playUrlAttempts += 1;
    _playUrlRetryTimer = Timer(decision.delay!, () {
      _playUrlRetryTimer = null;
      if (isClosed) return;
      SmartDialog.showToast(
        kind == PlayerErrorKind.urlInvalid ? '播放地址已失效，正在重新获取' : '音频加载失败，重试中',
      );
      _reloadPlayUrl();
    });
  }

  /// playurl 重取（调用方不 await）：`_queryPlayUrl` 内部已 `try/catch` 全包并
  /// 返回 bool，重试用尽也只返回 false，因此这里没有会冒泡的异常——下面的
  /// catch 仅是防御性兜底（不是「异常在这里落地成统一预算重试」的那层）。
  Future<void> _reloadPlayUrl({VoidCallback? onSuccess}) async {
    try {
      final ok = await _queryPlayUrl();
      if (!ok || isClosed) return;
      onSuccess?.call();
    } catch (err, stackTrace) {
      // 防御性：_queryPlayUrl 目前不抛，新增抛异常路径时别让 Future 静默失败。
      if (kDebugMode) debugPrint('audio playurl error: $err\n$stackTrace');
      if (!isClosed) _schedulePlayUrlRetry(PlayerErrorKind.transient);
    }
  }

  /// 打开 media。失败（Player.create / open 抛异常）时进入统一重试预算，
  /// 而不是让一个没人 await 的 Future 抛未捕获异步异常
  /// （表现为「点了没声音也没提示」）。
  Future<void> _onOpenMedia(
    String url, {
    String ua = Constants.userAgentApp,
    String? referer,
    http_model.Volume? volume,
  }) async {
    final generation = _playGen;
    _warnProxyChanged();
    try {
      await _initPlayerIfNeeded();
      // 建播放器期间又切了歌：旧音源不得盖掉新一代（F1-11）。
      if (player == null || isClosed || isStaleResponse(generation, _playGen)) {
        return;
      }
      player!.setMediaHeader(
        userAgent: ua,
        // mpv cannot clear referer option
        headers: {'Referer': ?referer},
      );
      await player!.open(
        Media(url, start: _start, extras: audioFilterExtras(volume)),
        play: false,
      );
      await onPlay();
      _start = null;
    } catch (err, stackTrace) {
      if (isClosed) return;
      if (kDebugMode) debugPrint('audio open media failed: $err\n$stackTrace');
      _schedulePlayUrlRetry(PlayerErrorKind.transient);
    }
  }

  Future<void> _initPlayerIfNeeded() async {
    if (_hasInit || _initializing) return;
    _initializing = true;
    assert(player == null);
    final proxyOptions = VideoUtils.mpvProxyOptions();
    final Player created;
    try {
      created = await Player.create(
        configuration: PlayerConfiguration(
          options: {
            if (Platform.isAndroid) 'ao': Pref.audioOutput,
            ...Pref.initBuffer(),
            ...proxyOptions,
          },
        ),
      );
    } finally {
      _initializing = false;
    }
    _appliedProxy = proxyOptions['http-proxy'] ?? '';
    // 新 Player 才重新比对一次：旧的一次性提示标记随之复位。
    _proxyWarned = false;
    player = created;
    // create 成功后才置位：失败时允许下次重新初始化
    _hasInit = true;
    if (isClosed) {
      player!.dispose();
      player = null;
      return;
    }
    // >100% 的音量走 af 增益+限幅，避免直接放大 mpv volume 导致削波
    await setVolumeCapped(
      player,
      PlatformUtils.isDesktop ? desktopVolume.value : Pref.playerVolume / 100,
    );
    final stream = player!.stream;
    _subscriptions = [
      stream.position.listen((position) {
        if (isDragging) return;
        final seconds = position.inSeconds;
        if (seconds != this.position.value) {
          if (seconds == 0 && _playerStatus.isPlaying) {
            _updatePlaybackState(position: position);
          }
          this.position.value = seconds;
          _videoDetailController?.playedTime = position;
          // retry 后确实播起来了（跑过 10s）→ 恢复预算，避免长会话耗尽
          if (_playUrlAttempts > 0 &&
              _playUrlRetryTimer == null &&
              seconds >= 10) {
            _resetPlayUrlBudget();
          }
        }
      }),
      stream.duration.listen((duration) {
        this.duration.value = duration.inSeconds;
      }),
      stream.playing.listen((playing) {
        if (playing) {
          animController.forward();
          _playerStatus = .playing;
          _stopStatusTimer();
          _updatePlaybackState();
        } else {
          animController.reverse();
          _playerStatus = .paused;
          _startStatusTimer();
        }
      }),
      stream.buffering.listen((bool buffering) {
        if (!_playerStatus.isCompleted) {
          _stopStatusTimer();
          _updatePlaybackState();
        }
      }),
      stream.error.listen(_onPlayerError),
      stream.completed.listen((completed) {
        _videoDetailController?.playedTime = player!.state.duration;
        if (completed) {
          _playerStatus = .completed;
          _startStatusTimer();
          if (shutdownTimerService.isWaiting) {
            shutdownTimerService.handleWaiting();
          } else {
            switch (playMode.value) {
              case PlayRepeat.pause:
                break;
              case PlayRepeat.listOrder:
                playNext(nextPart: true);
                break;
              case PlayRepeat.singleCycle:
                onPlay();
                break;
              case PlayRepeat.listCycle:
                if (!playNext(nextPart: true)) {
                  if (index != null && index != 0 && playlist != null) {
                    playIndex(0);
                  } else {
                    onPlay();
                  }
                }
                break;
              case PlayRepeat.autoPlayRelated:
                break;
            }
          }
        }
      }),
    ];
  }
}
