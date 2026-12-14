/// 视频页「返回」（`RouteAware.didPopNext`）时该对播放器做什么。
///
/// 真机缺陷（2026-12-14 用户报告，安卓）：在视频页里 push 打开另一条视频，
/// 按返回键回到旧视频页 —— 旧页**整屏全黑**（连进度条、返回/主页按钮都没了），
/// 声音却在放**刚打开那条视频**的音频，只有退出重进才恢复。
///
/// 为什么：播放器是**进程级单例**（`PlPlayerController.getInstance()` 用
/// `_playerCount` 计数，第二个视频页 pop 时 `_playerCount > 1` ⇒ 直接 return，
/// 不 dispose）。于是 push 的第二页把共享播放器的媒体源换成了它自己；
/// pop 回来时旧页的 `didPopNext` 只看到「`videoController != null` +
/// `isPlayUrlStale == false` + 刚才在播」，就走了 `play()` 分支——
/// - 播的是**别人**的媒体（声音是第二页那条视频的）；
/// - 而旧页在 `didPushNext` 里已经把 `videoState` 置 false（整块播放器 UI 被
///   `!videoState ⇒ SizedBox.shrink()` 换掉），这条分支不会重新打开媒体，
///   `playerInit` 的 `onInit` 也就不会把 `videoState` 置回 true ⇒ 全黑无 UI。
///
/// 所以「返回」必须回答两个独立的问题：
/// 1. 共享播放器里现在装的是**本页**的媒体吗？不是就必须重开本页媒体；
/// 2. 是的话还要不要碰它？只按原播放意图 play/pause，并把播放器 UI 挂回来。
enum PopReturnAction {
  /// 共享播放器已归位（同一媒体、控制器在、地址不过期）：只恢复挂载与播放意图。
  reattach,

  /// 必须重新打开本页媒体（共享播放器被别的视频页改写 / 控制器不在了 / 地址超龄）。
  reopen,

  /// 本页本来就不该起播（用户关掉了自动播放且没开启预载）：什么都不做。
  idle,
}

/// 判定返回时的动作。
///
/// [sameMedia] 由 `PlPlayerController.isSameMedia` 给出（按 cid 优先比对）；
/// [autoPlay] 是本页的用户意图；[preInitPlayer] 是「非自动播放也预建播放器」设置。
PopReturnAction decidePopReturn({
  required bool autoPlay,
  required bool sameMedia,
  required bool hasVideoController,
  required bool playUrlStale,
  required bool preInitPlayer,
}) {
  if (autoPlay) {
    // 共享播放器里不是本页的媒体 ⇒ 无论如何不能直接 play()（那会把别人的
    // 音频放出来、而本页的 videoState 还停在 false）。
    if (!sameMedia) return PopReturnAction.reopen;
    if (!hasVideoController || playUrlStale) return PopReturnAction.reopen;
    return PopReturnAction.reattach;
  }
  // 用户关了自动播放：只有「预建播放器」这条设置需要把播放器准备好（仍不自动起播）。
  if (preInitPlayer && (!sameMedia || !hasVideoController || playUrlStale)) {
    return PopReturnAction.reopen;
  }
  return PopReturnAction.idle;
}
