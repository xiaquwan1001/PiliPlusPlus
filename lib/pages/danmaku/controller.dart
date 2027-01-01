import 'dart:collection';
import 'dart:io' show File;
import 'dart:math' show max;

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/grpc/dm.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:path/path.dart' as path;

enum _SegmentState { loading, loaded, empty }

class PlDanmakuController {
  PlDanmakuController(
    this._cid,
    this._plPlayerController,
    this._isFileSource,
  ) : _mergeDanmaku = _plPlayerController.mergeDanmaku;

  final bool _mergeDanmaku;
  final bool _isFileSource;
  late final _isLogin = Accounts.main.isLogin;
  final PlPlayerController _plPlayerController;

  int _cid;
  int _generation = 0;
  final _segments = <int, _SegmentState>{};
  final Map<int, List<DanmakuElem>> _dmSegMap = HashMap();

  void dispose() => _clear();

  void reset(int cid) {
    _cid = cid;
    _clear();
  }

  void _clear() {
    _generation++;
    _dmSegMap.clear();
    _segments.clear();
    _lastBucket = null;
    _fileDmLoaded = false;
  }

  void onEnabledChanged(bool enabled) {
    if (!enabled) return;
    final progress = _plPlayerController.positionInMilliseconds;
    if (_lastBucket != progress ~/ 100) _lastBucket = null;
    _ensureLoaded(progress, retryEmpty: true);
  }

  // 空段正常播放时不重复请求，跳转或重新打开弹幕时允许重试。
  bool _ensureLoaded(int progress, {required bool retryEmpty}) {
    if (_isFileSource) {
      initFileDmIfNeeded();
      return _dmSegMap.isNotEmpty;
    }
    final index = DmUtils.calcSegment(progress);
    switch (_segments[index]) {
      case .loaded:
        return true;
      case .loading:
        return false;
      case .empty:
        if (!retryEmpty) return true;
      case null:
        break;
    }
    _queryDanmaku(index);
    return false;
  }

  Future<void> _queryDanmaku(int segmentIndex) async {
    final generation = _generation;
    _segments[segmentIndex] = .loading;
    try {
      final res = await DmGrpc.dmSegMobile(
        cid: _cid,
        segmentIndex: segmentIndex + 1,
      ).timeout(const Duration(seconds: 30));
      if (generation != _generation) return;
      if (res case Success(:final response)) {
        if (response.state == 1) {
          _plPlayerController.dmState.add(_cid);
        }
        handleDanmaku(response.elems);
        _segments[segmentIndex] = response.elems.isEmpty && response.state != 1
            ? .empty
            : .loaded;
      }
    } catch (e, s) {
      if (generation == _generation) Utils.reportError(e, s);
    } finally {
      if (generation == _generation && _segments[segmentIndex] == .loading) {
        _segments.remove(segmentIndex);
      }
    }
  }

  void handleDanmaku(List<DanmakuElem> elems) {
    if (elems.isEmpty) return;
    final uniques = HashMap<String, DanmakuElem>();

    final filters = _plPlayerController.filters;
    final shouldFilter = filters.count != 0;
    for (final element in elems) {
      if (_isLogin) {
        element.isSelf = element.midHash == _plPlayerController.midHash;
      }

      if (!element.isSelf) {
        if (_mergeDanmaku) {
          final elem = uniques[element.content];
          if (elem == null) {
            uniques[element.content] = element..count = 1;
          } else {
            elem.count++;
            continue;
          }
        }

        if (shouldFilter && filters.remove(element)) {
          continue;
        }
      }

      final int pos = element.progress ~/ 100; //每0.1秒存储一次
      (_dmSegMap[pos] ??= []).add(element);
    }
  }

  // 进度按 100 ms 分桶。请求未完成时只更新播放位置，不消费弹幕。
  static const _maxGap = 10; // 最多补发最近 1 秒，跳转时从落点开始。
  int? _lastBucket;
  int _nextBucket = 0;

  List<DanmakuElem>? getCurrentDanmaku(int progress) {
    final bucket = progress ~/ 100;
    final last = _lastBucket;
    if (last == bucket) {
      if (_nextBucket > bucket) return null;
      if (!_isFileSource &&
          _segments[DmUtils.calcSegment(progress)] != .loaded) {
        return null;
      }
    }
    _lastBucket = bucket;
    final jump = last == null || bucket < last || bucket - last > _maxGap;
    if (jump) _nextBucket = bucket;

    if (!_ensureLoaded(progress, retryEmpty: jump && last != null)) return null;

    final start = max(_nextBucket, bucket - _maxGap);
    _nextBucket = bucket + 1;
    if (start == bucket) return _dmSegMap[bucket];
    return [
      for (var i = start; i <= bucket; i++) ...?_dmSegMap[i],
    ];
  }

  bool _fileDmLoaded = false;

  void initFileDmIfNeeded() {
    if (_fileDmLoaded) return;
    _fileDmLoaded = true;
    _initFileDm();
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> _initFileDm() async {
    try {
      final file = File(
        path.join(
          (_plPlayerController.dataSource as FileSource).dir,
          PathUtils.danmakuName,
        ),
      );
      if (!file.existsSync()) return;
      final generation = _generation;
      final bytes = await file.readAsBytes();
      if (generation != _generation || bytes.isEmpty) return;
      final elem = DmSegMobileReply.fromBuffer(bytes).elems;
      handleDanmaku(elem);
    } catch (e, s) {
      Utils.reportError(e, s);
    }
  }
}
