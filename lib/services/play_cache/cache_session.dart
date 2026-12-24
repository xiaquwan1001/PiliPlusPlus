import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:piliplusplus/services/play_cache/proxy_server.dart';
import 'package:piliplusplus/utils/path_utils.dart';

/// 播放缓存根目录：`<tmpDirPath>/play_cache`。
///
/// [tmpDirPath] 在 `main()` 的 `tmpPath` 启动步骤里才赋值；启动前/测试环境
/// 读取它会抛 `LateInitializationError`，调用方需自行兜底（[PlayCacheSession.create]
/// 已把解析与建目录都包进 try/catch）。
String playCacheRootPath() => p.join(tmpDirPath, 'play_cache');

/// 单个视频页（`VideoDetailController`）的播放缓存会话。
///
/// 目录为 `<tmpDirPath>/play_cache/<pid>-<sessionId>/`；页面关闭时 dispose
/// 会注销 proxy token 并删掉整个目录。异常退出残留由 proxy 首次初始化扫描清理。
class PlayCacheSession {
  PlayCacheSession._({
    required this.id,
    required this.dirPath,
    required this._server,
    required this._available,
  });

  final String id;
  final String dirPath;
  final PlayCacheProxyServer _server;
  final bool _available;
  bool _disposed = false;

  bool get isDisposed => _disposed;

  /// 创建会话目录；[rootDir]/[server] 仅用于测试注入。
  ///
  /// 根目录解析（[playCacheRootPath] 可能因 `tmpDirPath` 未初始化抛
  /// `LateInitializationError`）与建目录失败都不向外抛：会话标记为不可用，
  /// [proxyUrl] 直接返回原始 URL，[dispose] 跳过目录清理。
  static PlayCacheSession create({
    String? rootDir,
    PlayCacheProxyServer? server,
  }) {
    final sessionId = _generateSessionId();
    var dirPath = '';
    var available = true;
    try {
      final base = rootDir ?? playCacheRootPath();
      dirPath = p.join(base, '$pid-$sessionId');
      Directory(dirPath).createSync(recursive: true);
    } catch (_) {
      available = false;
    }
    return PlayCacheSession._(
      id: sessionId,
      dirPath: dirPath,
      server: server ?? PlayCacheProxyServer.instance,
      available: available,
    );
  }

  /// 把上游 URL 包装成代理短 token URL；会话已销毁/代理不可用/非 http(s)
  /// 上游（如 `edl://` 多段 durl）时返回原始 URL。
  Future<String> proxyUrl({
    required String streamKey,
    required String upstreamUrl,
  }) {
    if (_disposed ||
        !_available ||
        upstreamUrl.isEmpty ||
        !isProxyableUpstreamUrl(upstreamUrl)) {
      return Future<String>.value(upstreamUrl);
    }
    return _server.register(this, streamKey, upstreamUrl);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _server.unregister(id);
    } catch (_) {}
    if (dirPath.isEmpty) return;
    try {
      final directory = Directory(dirPath);
      if (directory.existsSync()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {}
  }
}

String _generateSessionId() {
  final random = Random();
  final time = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final suffix = List.generate(
    8,
    (_) => random.nextInt(36).toRadixString(36),
  ).join();
  return '$time$suffix';
}
