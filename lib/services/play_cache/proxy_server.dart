import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:piliplusplus/http/browser_ua.dart';
import 'package:piliplusplus/http/constants.dart';
import 'package:piliplusplus/services/play_cache/block_cache.dart';
import 'package:piliplusplus/services/play_cache/cache_session.dart';

typedef PlayCacheBind = Future<HttpServer> Function(
  InternetAddress address,
  int port,
);
typedef PlayCachePidAlive = bool Function(int pid);
typedef PlayCacheNow = DateTime Function();

/// 进程单例的 loopback 播放缓存代理。
///
/// 只缓存 mpv 实际请求到的字节：命中区间从稀疏文件读，缺失区间按顺序回源；
/// 不做预取、不做定时 GC、不新增重试。bind 失败时 [register] 降级返回原始 URL。
class PlayCacheProxyServer {
  PlayCacheProxyServer({
    PlayCacheBind? bind,
    String Function()? rootPathProvider,
    PlayCachePidAlive? isPidAlive,
    PlayCacheNow? now,
    this.staleTtl = const Duration(hours: 24),
    this.blockSize = BlockCache.defaultBlockSize,
  }) : _bind = bind ?? HttpServer.bind,
       _rootPathProvider = rootPathProvider ?? playCacheRootPath,
       _isPidAlive = isPidAlive ?? defaultIsPidAlive,
       _now = now ?? DateTime.now;

  static final PlayCacheProxyServer instance = PlayCacheProxyServer();

  final PlayCacheBind _bind;
  final String Function() _rootPathProvider;
  final PlayCachePidAlive _isPidAlive;
  final PlayCacheNow _now;
  final Duration staleTtl;
  final int blockSize;

  HttpServer? _server;
  Future<HttpServer?>? _binding;
  HttpClient? _client;
  bool _cleanupDone = false;
  final Random _random = Random();

  final Map<String, _TokenEntry> _tokens = <String, _TokenEntry>{};
  final Map<String, Set<String>> _sessionTokens = <String, Set<String>>{};
  final Map<String, _SessionState> _sessions = <String, _SessionState>{};

  /// 注册一条流，返回短 token URL；失败、非 http(s) 上游或 session 已销毁时
  /// 返回 [upstreamUrl]。
  Future<String> register(
    PlayCacheSession session,
    String streamKey,
    String upstreamUrl,
  ) async {
    if (session.isDisposed ||
        upstreamUrl.isEmpty ||
        !isProxyableUpstreamUrl(upstreamUrl)) {
      return upstreamUrl;
    }
    try {
      await _ensureCleanup();
      if (session.isDisposed) return upstreamUrl;
      final server = await _ensureServer();
      if (server == null || session.isDisposed) return upstreamUrl;
      final state = _sessions.putIfAbsent(
        session.id,
        () => _SessionState(id: session.id, dirPath: session.dirPath),
      );
      if (state.disposed) return upstreamUrl;
      final token = _newToken();
      _tokens[token] = _TokenEntry(
        sessionId: state.id,
        streamKey: streamKey,
        upstreamUrl: upstreamUrl,
      );
      (_sessionTokens[state.id] ??= <String>{}).add(token);
      return 'http://127.0.0.1:${server.port}/c/$token';
    } catch (_) {
      return upstreamUrl;
    }
  }

  /// 注销 session：移除 token、拒绝新请求、关闭在途响应并释放块缓存。
  Future<void> unregister(String sessionId) async {
    final tokens = _sessionTokens.remove(sessionId);
    if (tokens != null) {
      for (final token in tokens) {
        _tokens.remove(token);
      }
    }
    final state = _sessions.remove(sessionId);
    if (state == null) return;
    state.disposed = true;
    final active = state.active.toList();
    for (final transfer in active) {
      transfer.cancel();
    }
    for (final stream in state.streams.values) {
      try {
        await stream.cache.dispose();
      } catch (_) {}
    }
    state.streams.clear();
    if (active.isNotEmpty) {
      try {
        await Future.wait(active.map((t) => t.done)).timeout(
          const Duration(seconds: 1),
        );
      } catch (_) {}
    }
  }

  /// 删除本进程所有会话/缓存目录并关闭监听 socket。
  Future<void> shutdown() async {
    final sessions = _sessions.values.toList();
    final dirs = sessions.map((s) => s.dirPath).toList();
    for (final state in sessions) {
      await unregister(state.id);
    }
    for (final dir in dirs) {
      try {
        final directory = Directory(dir);
        if (directory.existsSync()) {
          await directory.delete(recursive: true);
        }
      } catch (_) {}
    }
    _tokens.clear();
    _sessionTokens.clear();
    final server = _server;
    _server = null;
    _binding = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {}
    }
    final client = _client;
    _client = null;
    client?.close(force: true);
  }

  Future<void> _ensureCleanup() async {
    if (_cleanupDone) return;
    _cleanupDone = true;
    try {
      await _cleanupStaleSessions();
    } catch (_) {}
  }

  Future<void> _cleanupStaleSessions() async {
    final root = Directory(_rootPathProvider());
    if (!root.existsSync()) return;
    final now = _now();
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final name = p.basename(entity.path);
      final dash = name.indexOf('-');
      if (dash <= 0) continue;
      final pid = int.tryParse(name.substring(0, dash));
      if (pid == null) continue;
      final sessionId = name.substring(dash + 1);
      if (_sessions.containsKey(sessionId)) continue;
      final alive = _isPidAlive(pid);
      var remove = !alive;
      if (!remove) {
        final modified = await _latestModified(entity);
        remove = now.difference(modified) > staleTtl;
      }
      if (remove) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  Future<DateTime> _latestModified(Directory directory) async {
    var latest = directory.statSync().modified;
    try {
      await for (final entity in directory.list(
        recursive: true,
        followLinks: false,
      )) {
        try {
          final modified = entity.statSync().modified;
          if (modified.isAfter(latest)) latest = modified;
        } catch (_) {}
      }
    } catch (_) {}
    return latest;
  }

  Future<HttpServer?> _ensureServer() {
    final existing = _server;
    if (existing != null) return Future<HttpServer?>.value(existing);
    return _binding ??= _bindServer().whenComplete(() => _binding = null);
  }

  Future<HttpServer?> _bindServer() async {
    try {
      final server = await _bind(InternetAddress.loopbackIPv4, 0);
      server.listen(
        _handleRequest,
        onError: (Object _, StackTrace _) {},
      );
      _server = server;
      return server;
    } catch (_) {
      return null;
    }
  }

  HttpClient get _httpClient =>
      _client ??= (HttpClient()..autoUncompress = false);

  String _newToken() {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    while (true) {
      final buffer = StringBuffer();
      for (var i = 0; i < 12; i++) {
        buffer.write(chars[_random.nextInt(chars.length)]);
      }
      final token = buffer.toString();
      if (!_tokens.containsKey(token)) return token;
    }
  }

  _StreamState _streamFor(_SessionState state, String streamKey) {
    return state.streams.putIfAbsent(streamKey, () {
      final fileName = '${_safeFileName(streamKey)}.cache';
      return _StreamState(
        cache: BlockCache(
          filePath: p.join(state.dirPath, fileName),
          blockSize: blockSize,
        ),
      );
    });
  }

  String _safeFileName(String key) {
    final cleaned = key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final prefix = cleaned.length > 48 ? cleaned.substring(0, 48) : cleaned;
    var hash = 0xcbf29ce484222325;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    final hex = hash.toRadixString(16).padLeft(16, '0');
    return '${prefix}_$hex';
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    try {
      final path = request.uri.path;
      if (!path.startsWith('/c/') || path.length <= 3) {
        await _respondStatus(response, HttpStatus.notFound);
        return;
      }
      final token = path.substring(3);
      if (token.contains('/')) {
        await _respondStatus(response, HttpStatus.notFound);
        return;
      }
      final entry = _tokens[token];
      if (entry == null) {
        await _respondStatus(response, HttpStatus.notFound);
        return;
      }
      final state = _sessions[entry.sessionId];
      if (state == null || state.disposed) {
        await _respondStatus(response, HttpStatus.notFound);
        return;
      }
      if (!isProxyableUpstreamUrl(entry.upstreamUrl)) {
        await _respondStatus(response, HttpStatus.badGateway);
        return;
      }
      final method = request.method.toUpperCase();
      if (method != 'GET' && method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        response.headers.set(HttpHeaders.allowHeader, 'GET, HEAD');
        await response.close();
        return;
      }
      final transfer = _ActiveTransfer(response);
      state.active.add(transfer);
      try {
        if (method == 'HEAD') {
          await _handleHead(request, response, transfer, state, entry);
        } else {
          await _handleGet(request, response, transfer, state, entry);
        }
      } finally {
        state.active.remove(transfer);
        transfer.complete();
      }
    } catch (_) {
      try {
        await response.close();
      } catch (_) {}
    }
  }

  Future<void> _handleGet(
    HttpRequest request,
    HttpResponse response,
    _ActiveTransfer transfer,
    _SessionState state,
    _TokenEntry entry,
  ) async {
    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
    final spec = _parseRange(rangeHeader);
    if (spec.kind == _RangeKind.invalid) {
      final existingTotal = state.streams[entry.streamKey]?.cache.totalLength;
      await _sendRangeNotSatisfiable(response, existingTotal);
      return;
    }
    if (spec.kind == _RangeKind.multi) {
      await _forwardRaw(request, response, transfer, entry);
      return;
    }
    if (state.disposed || transfer.cancelled) return;
    final stream = _streamFor(state, entry.streamKey);
    final cache = stream.cache;
    if (cache.totalLength == null) {
      await _serveWithoutTotal(
        request: request,
        response: response,
        transfer: transfer,
        state: state,
        entry: entry,
        stream: stream,
        spec: spec,
      );
      return;
    }
    final total = cache.totalLength!;
    final resolved = _resolveRange(spec, total);
    if (resolved == null) {
      await _sendRangeNotSatisfiable(response, total);
      return;
    }
    final start = resolved.start;
    final end = resolved.end;
    final isPartial = spec.kind == _RangeKind.single;
    response.statusCode = isPartial ? HttpStatus.partialContent : HttpStatus.ok;
    if (isPartial) {
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-${end - 1}/$total',
      );
    }
    response.contentLength = end - start;
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    if (stream.contentType != null) {
      response.headers.set(HttpHeaders.contentTypeHeader, stream.contentType!);
    }
    response.bufferOutput = false;

    final missing = cache.missingRanges(start, end);
    var cursor = start;
    try {
      for (final gap in missing) {
        if (transfer.cancelled || state.disposed) return;
        if (gap.start > cursor) {
          await _writeCachedRange(
            response,
            transfer,
            state,
            cache,
            cursor,
            gap.start,
          );
        }
        if (transfer.cancelled || state.disposed) return;
        await _fetchMissingRange(
          response: response,
          transfer: transfer,
          state: state,
          stream: stream,
          entry: entry,
          start: gap.start,
          end: gap.end,
        );
        cursor = gap.end;
      }
      if (transfer.cancelled || state.disposed) return;
      if (cursor < end) {
        await _writeCachedRange(response, transfer, state, cache, cursor, end);
      }
      if (!transfer.cancelled && !state.disposed) {
        await response.close();
      }
    } catch (_) {
      try {
        transfer.upstreamRequest?.abort();
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _writeCachedRange(
    HttpResponse response,
    _ActiveTransfer transfer,
    _SessionState state,
    BlockCache cache,
    int start,
    int end,
  ) async {
    var pos = start;
    while (pos < end) {
      if (transfer.cancelled || state.disposed) return;
      final blockEnd = ((pos ~/ cache.blockSize) + 1) * cache.blockSize;
      final chunkEnd = min(end, blockEnd);
      final data = await cache.readRange(pos, chunkEnd);
      if (data == null) {
        throw StateError('play cache block missing during read');
      }
      response.add(data);
      await response.flush();
      pos = chunkEnd;
    }
  }

  Future<void> _fetchMissingRange({
    required HttpResponse response,
    required _ActiveTransfer transfer,
    required _SessionState state,
    required _StreamState stream,
    required _TokenEntry entry,
    required int start,
    required int end,
  }) async {
    final cache = stream.cache;
    final total = cache.totalLength;
    if (total == null) {
      throw StateError('totalLength unknown before range fetch');
    }
    final expected = end - start;
    if (expected <= 0) return;
    final uri = Uri.tryParse(entry.upstreamUrl);
    if (uri == null) throw const HttpException('invalid upstream url');
    final req = await _httpClient.getUrl(uri);
    req.followRedirects = true;
    _setUpstreamHeaders(req);
    req.headers.set(
      HttpHeaders.rangeHeader,
      'bytes=$start-${end - 1}',
    );
    transfer.upstreamRequest = req;
    if (transfer.cancelled || state.disposed) {
      req.abort();
      return;
    }
    final res = await req.close();
    if (transfer.cancelled || state.disposed) {
      try {
        req.abort();
      } catch (_) {}
      return;
    }
    if (res.statusCode != HttpStatus.partialContent) {
      req.abort();
      throw HttpException(
        'upstream returned ${res.statusCode} for range $start-${end - 1}',
      );
    }
    final contentRange = _parseContentRange(
      res.headers.value(HttpHeaders.contentRangeHeader),
    );
    if (contentRange == null ||
        contentRange.total != total ||
        contentRange.start != start ||
        contentRange.end != end - 1) {
      req.abort();
      throw const HttpException('upstream content-range mismatch');
    }
    if (res.contentLength >= 0 && res.contentLength != expected) {
      req.abort();
      throw const HttpException('upstream content-length mismatch');
    }
    final contentType = res.headers.value(HttpHeaders.contentTypeHeader);
    if (stream.contentType == null && contentType != null) {
      stream.contentType = contentType;
    }
    await _streamUpstreamBody(
      response: response,
      transfer: transfer,
      state: state,
      stream: stream,
      upstream: res,
      offset: start,
      expected: expected,
    );
  }

  Future<void> _serveWithoutTotal({
    required HttpRequest request,
    required HttpResponse response,
    required _ActiveTransfer transfer,
    required _SessionState state,
    required _TokenEntry entry,
    required _StreamState stream,
    required _RangeSpec spec,
  }) async {
    final cache = stream.cache;
    final uri = Uri.tryParse(entry.upstreamUrl);
    if (uri == null) {
      await _respondStatus(response, HttpStatus.badGateway);
      return;
    }
    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
    final upstreamRange = spec.kind == _RangeKind.none
        ? 'bytes=0-'
        : rangeHeader;
    final req = await _httpClient.getUrl(uri);
    req.followRedirects = true;
    _setUpstreamHeaders(req);
    if (upstreamRange != null) {
      req.headers.set(HttpHeaders.rangeHeader, upstreamRange);
    }
    transfer.upstreamRequest = req;
    if (transfer.cancelled || state.disposed) {
      req.abort();
      return;
    }
    final res = await req.close();
    if (transfer.cancelled || state.disposed) {
      try {
        req.abort();
      } catch (_) {}
      return;
    }
    try {
      if (res.statusCode == HttpStatus.partialContent) {
        final contentRange = _parseContentRange(
          res.headers.value(HttpHeaders.contentRangeHeader),
        );
        if (contentRange == null || contentRange.total == null) {
          req.abort();
          await _respondStatus(response, HttpStatus.badGateway);
          return;
        }
        final total = contentRange.total!;
        if (!_matchesRequestedRange(spec, contentRange, total) ||
            (spec.kind == _RangeKind.none &&
                (contentRange.start != 0 || contentRange.end != total - 1))) {
          req.abort();
          await _respondStatus(response, HttpStatus.badGateway);
          return;
        }
        final expected = contentRange.end - contentRange.start + 1;
        if (res.contentLength >= 0 && res.contentLength != expected) {
          req.abort();
          throw const HttpException('upstream content-length mismatch');
        }
        cache.setTotalLength(total);
        final contentType = res.headers.value(HttpHeaders.contentTypeHeader);
        if (contentType != null) {
          stream.contentType = contentType;
        }
        final isPartial = spec.kind == _RangeKind.single;
        response
          ..statusCode = isPartial ? HttpStatus.partialContent : HttpStatus.ok
          ..contentLength = expected
          ..headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        if (isPartial) {
          response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes ${contentRange.start}-${contentRange.end}/$total',
          );
        }
        if (contentType != null) {
          response.headers.set(HttpHeaders.contentTypeHeader, contentType);
        }
        response.bufferOutput = false;
        await _streamUpstreamBody(
          response: response,
          transfer: transfer,
          state: state,
          stream: stream,
          upstream: res,
          offset: contentRange.start,
          expected: expected,
        );
        if (!transfer.cancelled && !state.disposed) {
          await response.close();
        }
      } else if (res.statusCode == HttpStatus.ok) {
        final length = res.contentLength >= 0 ? res.contentLength : null;
        if (length != null) {
          cache.setTotalLength(length);
        }
        final contentType = res.headers.value(HttpHeaders.contentTypeHeader);
        if (contentType != null) {
          stream.contentType = contentType;
        }
        response.statusCode = HttpStatus.ok;
        response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        if (length != null) {
          response.contentLength = length;
        }
        if (contentType != null) {
          response.headers.set(HttpHeaders.contentTypeHeader, contentType);
        }
        response.bufferOutput = false;
        await _streamUpstreamBody(
          response: response,
          transfer: transfer,
          state: state,
          stream: stream,
          upstream: res,
          offset: 0,
          expected: length,
        );
        if (!transfer.cancelled && !state.disposed) {
          await response.close();
        }
      } else {
        await _relayResponse(
          request: request,
          response: response,
          transfer: transfer,
          upstream: res,
        );
      }
    } catch (_) {
      try {
        req.abort();
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _streamUpstreamBody({
    required HttpResponse response,
    required _ActiveTransfer transfer,
    required _SessionState state,
    required _StreamState stream,
    required HttpClientResponse upstream,
    required int offset,
    required int? expected,
  }) async {
    final cache = stream.cache;
    var received = 0;
    try {
      await for (final chunk in upstream) {
        if (transfer.cancelled || state.disposed) {
          transfer.upstreamRequest?.abort();
          return;
        }
        if (chunk.isEmpty) continue;
        if (expected != null && received + chunk.length > expected) {
          throw const HttpException('upstream sent more bytes than expected');
        }
        await cache.writeChunk(offset + received, chunk);
        response.add(chunk);
        await response.flush();
        received += chunk.length;
      }
    } catch (_) {
      transfer.upstreamRequest?.abort();
      rethrow;
    }
    if (transfer.cancelled || state.disposed) return;
    if (expected != null) {
      if (received != expected) {
        throw HttpException('upstream truncated: got $received of $expected');
      }
    } else if (offset == 0) {
      cache.setTotalLength(received);
    }
  }

  Future<void> _handleHead(
    HttpRequest request,
    HttpResponse response,
    _ActiveTransfer transfer,
    _SessionState state,
    _TokenEntry entry,
  ) async {
    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
    final spec = _parseRange(rangeHeader);
    if (spec.kind == _RangeKind.invalid) {
      final existingTotal = state.streams[entry.streamKey]?.cache.totalLength;
      await _sendRangeNotSatisfiable(response, existingTotal);
      return;
    }
    if (spec.kind == _RangeKind.multi) {
      await _forwardRaw(request, response, transfer, entry);
      return;
    }
    if (state.disposed || transfer.cancelled) return;
    final stream = _streamFor(state, entry.streamKey);
    final cache = stream.cache;
    final total = cache.totalLength;
    if (total != null) {
      final resolved = _resolveRange(spec, total);
      if (resolved == null) {
        await _sendRangeNotSatisfiable(response, total);
        return;
      }
      final isPartial = spec.kind == _RangeKind.single;
      response
        ..statusCode = isPartial ? HttpStatus.partialContent : HttpStatus.ok
        ..contentLength = resolved.end - resolved.start
        ..headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      if (isPartial) {
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes ${resolved.start}-${resolved.end - 1}/$total',
        );
      }
      if (stream.contentType != null) {
        response.headers.set(
          HttpHeaders.contentTypeHeader,
          stream.contentType!,
        );
      }
      await response.close();
      return;
    }
    final uri = Uri.tryParse(entry.upstreamUrl);
    if (uri == null) {
      await _respondStatus(response, HttpStatus.badGateway);
      return;
    }
    final req = await _httpClient.openUrl('HEAD', uri);
    req.followRedirects = true;
    _setUpstreamHeaders(req);
    if (rangeHeader != null) {
      req.headers.set(HttpHeaders.rangeHeader, rangeHeader);
    }
    transfer.upstreamRequest = req;
    if (transfer.cancelled || state.disposed) {
      req.abort();
      return;
    }
    final res = await req.close();
    if (transfer.cancelled || state.disposed) {
      try {
        req.abort();
      } catch (_) {}
      return;
    }
    response.statusCode = res.statusCode;
    final contentRange = _parseContentRange(
      res.headers.value(HttpHeaders.contentRangeHeader),
    );
    if (contentRange?.total != null) {
      cache.setTotalLength(contentRange!.total!);
    } else if (res.statusCode == HttpStatus.ok && res.contentLength >= 0) {
      cache.setTotalLength(res.contentLength);
    }
    final contentType = res.headers.value(HttpHeaders.contentTypeHeader);
    if (contentType != null && stream.contentType == null) {
      stream.contentType = contentType;
    }
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    final contentRangeValue = res.headers.value(
      HttpHeaders.contentRangeHeader,
    );
    if (contentRangeValue != null) {
      response.headers.set(HttpHeaders.contentRangeHeader, contentRangeValue);
    }
    if (res.contentLength >= 0) {
      response.contentLength = res.contentLength;
    }
    if (contentType != null) {
      response.headers.set(HttpHeaders.contentTypeHeader, contentType);
    }
    try {
      await res.drain<void>();
    } catch (_) {}
    await response.close();
  }

  Future<void> _forwardRaw(
    HttpRequest request,
    HttpResponse response,
    _ActiveTransfer transfer,
    _TokenEntry entry,
  ) async {
    final uri = Uri.tryParse(entry.upstreamUrl);
    if (uri == null) {
      await _respondStatus(response, HttpStatus.badGateway);
      return;
    }
    final req = await _httpClient.openUrl(request.method, uri);
    req.followRedirects = true;
    _setUpstreamHeaders(req);
    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
    if (rangeHeader != null) {
      req.headers.set(HttpHeaders.rangeHeader, rangeHeader);
    }
    transfer.upstreamRequest = req;
    if (transfer.cancelled) {
      req.abort();
      return;
    }
    final res = await req.close();
    if (transfer.cancelled) {
      try {
        req.abort();
      } catch (_) {}
      return;
    }
    await _relayResponse(
      request: request,
      response: response,
      transfer: transfer,
      upstream: res,
    );
  }

  Future<void> _relayResponse({
    required HttpRequest request,
    required HttpResponse response,
    required _ActiveTransfer transfer,
    required HttpClientResponse upstream,
  }) async {
    response.statusCode = upstream.statusCode;
    final contentType = upstream.headers.value(HttpHeaders.contentTypeHeader);
    if (contentType != null) {
      response.headers.set(HttpHeaders.contentTypeHeader, contentType);
    }
    final contentRange = upstream.headers.value(HttpHeaders.contentRangeHeader);
    if (contentRange != null) {
      response.headers.set(HttpHeaders.contentRangeHeader, contentRange);
    }
    final acceptRanges = upstream.headers.value(HttpHeaders.acceptRangesHeader);
    if (acceptRanges != null) {
      response.headers.set(HttpHeaders.acceptRangesHeader, acceptRanges);
    }
    final contentEncoding = upstream.headers.value(
      HttpHeaders.contentEncodingHeader,
    );
    if (contentEncoding != null) {
      response.headers.set(HttpHeaders.contentEncodingHeader, contentEncoding);
    }
    if (upstream.contentLength >= 0) {
      response.contentLength = upstream.contentLength;
    }
    response.bufferOutput = false;
    if (request.method.toUpperCase() == 'HEAD') {
      try {
        await upstream.drain<void>();
      } catch (_) {}
      await response.close();
      return;
    }
    try {
      await for (final chunk in upstream) {
        if (transfer.cancelled) break;
        response.add(chunk);
        await response.flush();
      }
      if (!transfer.cancelled) {
        await response.close();
      }
    } catch (_) {
      transfer.upstreamRequest?.abort();
      rethrow;
    }
  }

  void _setUpstreamHeaders(HttpClientRequest request) {
    request.headers
      ..set(HttpHeaders.userAgentHeader, BrowserUa.pc)
      ..set(HttpHeaders.refererHeader, HttpString.baseUrl)
      ..set(HttpHeaders.acceptEncodingHeader, 'identity');
  }

  Future<void> _respondStatus(HttpResponse response, int status) async {
    response
      ..statusCode = status
      ..contentLength = 0;
    await response.close();
  }

  Future<void> _sendRangeNotSatisfiable(
    HttpResponse response,
    int? total,
  ) async {
    response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    response.headers.set(
      HttpHeaders.contentRangeHeader,
      total == null ? 'bytes */*' : 'bytes */$total',
    );
    response.contentLength = 0;
    await response.close();
  }
}

class _TokenEntry {
  const _TokenEntry({
    required this.sessionId,
    required this.streamKey,
    required this.upstreamUrl,
  });

  final String sessionId;
  final String streamKey;
  final String upstreamUrl;
}

class _SessionState {
  _SessionState({required this.id, required this.dirPath});

  final String id;
  final String dirPath;
  bool disposed = false;
  final Map<String, _StreamState> streams = <String, _StreamState>{};
  final Set<_ActiveTransfer> active = <_ActiveTransfer>{};
}

class _StreamState {
  _StreamState({required this.cache});

  final BlockCache cache;
  String? contentType;
}

class _ActiveTransfer {
  _ActiveTransfer(this.response) {
    unawaited(
      response.done.then<void>(
        (_) {},
        onError: (Object _, StackTrace _) {
          cancelled = true;
          try {
            upstreamRequest?.abort();
          } catch (_) {}
        },
      ),
    );
  }

  final HttpResponse response;
  final Completer<void> _done = Completer<void>();
  HttpClientRequest? upstreamRequest;
  bool cancelled = false;

  Future<void> get done => _done.future;

  void complete() {
    if (!_done.isCompleted) _done.complete();
  }

  void cancel() {
    if (cancelled) return;
    cancelled = true;
    try {
      upstreamRequest?.abort();
    } catch (_) {}
    try {
      unawaited(
        response.close().then<void>(
          (_) {},
          onError: (Object _, StackTrace _) {},
        ),
      );
    } catch (_) {}
  }
}

/// 只有 http/https 上游适合经本地代理回源；`edl://` 多段 durl 等非 http(s)
/// scheme 原样返回给播放器（包进代理只会拿到空响应）。
bool isProxyableUpstreamUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return false;
  final scheme = uri.scheme.toLowerCase();
  return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
}

bool defaultIsPidAlive(int pid) {
  if (pid <= 0) return false;
  if (Platform.isLinux || Platform.isAndroid) {
    try {
      return Directory('/proc/$pid').existsSync();
    } catch (_) {
      return true;
    }
  }
  if (Platform.isWindows) {
    try {
      final result = Process.runSync('tasklist', [
        '/FI',
        'PID eq $pid',
        '/NH',
      ]);
      return result.exitCode == 0 && result.stdout.toString().contains('$pid');
    } catch (_) {
      return true;
    }
  }
  try {
    final result = Process.runSync('kill', ['-0', '$pid']);
    return result.exitCode == 0;
  } catch (_) {
    return true;
  }
}

enum _RangeKind { none, single, invalid, multi }

class _RangeSpec {
  const _RangeSpec._(this.kind, {this.start, this.end, this.suffixLength});

  final _RangeKind kind;
  final int? start;
  final int? end;
  final int? suffixLength;

  static const none = _RangeSpec._(_RangeKind.none);
  static const invalid = _RangeSpec._(_RangeKind.invalid);
  static const multi = _RangeSpec._(_RangeKind.multi);
}

_RangeSpec _parseRange(String? header) {
  if (header == null || header.trim().isEmpty) return _RangeSpec.none;
  final trimmed = header.trim();
  if (!trimmed.toLowerCase().startsWith('bytes=')) {
    return _RangeSpec.invalid;
  }
  final body = trimmed.substring(6).trim();
  if (body.isEmpty) return _RangeSpec.invalid;
  if (body.contains(',')) return _RangeSpec.multi;
  final dash = body.indexOf('-');
  if (dash < 0 || body.indexOf('-', dash + 1) != -1) {
    return _RangeSpec.invalid;
  }
  final startStr = body.substring(0, dash).trim();
  final endStr = body.substring(dash + 1).trim();
  if (startStr.isEmpty && endStr.isEmpty) return _RangeSpec.invalid;
  if (startStr.isEmpty) {
    final suffix = int.tryParse(endStr);
    if (suffix == null || suffix <= 0) return _RangeSpec.invalid;
    return _RangeSpec._(_RangeKind.single, suffixLength: suffix);
  }
  final start = int.tryParse(startStr);
  if (start == null || start < 0) return _RangeSpec.invalid;
  if (endStr.isEmpty) {
    return _RangeSpec._(_RangeKind.single, start: start);
  }
  final end = int.tryParse(endStr);
  if (end == null || end < start) return _RangeSpec.invalid;
  return _RangeSpec._(_RangeKind.single, start: start, end: end);
}

({int start, int end})? _resolveRange(_RangeSpec spec, int total) {
  switch (spec.kind) {
    case _RangeKind.none:
      return (start: 0, end: total);
    case _RangeKind.single:
      final suffix = spec.suffixLength;
      if (suffix != null) {
        if (total <= 0) return null;
        final start = total - suffix < 0 ? 0 : total - suffix;
        return (start: start, end: total);
      }
      final start = spec.start!;
      if (start < 0 || start >= total) return null;
      final end = spec.end == null ? total : min(spec.end! + 1, total);
      if (end <= start) return null;
      return (start: start, end: end);
    case _RangeKind.invalid:
    case _RangeKind.multi:
      return null;
  }
}

class _ContentRange {
  const _ContentRange(this.start, this.end, this.total);

  final int start;
  final int end;
  final int? total;
}

_ContentRange? _parseContentRange(String? value) {
  if (value == null) return null;
  final match = RegExp(
    r'^bytes\s+(\d+)-(\d+)/(\d+|\*)$',
  ).firstMatch(value.trim());
  if (match == null) return null;
  final start = int.tryParse(match.group(1)!);
  final end = int.tryParse(match.group(2)!);
  final totalText = match.group(3)!;
  final total = totalText == '*' ? null : int.tryParse(totalText);
  if (start == null || end == null) return null;
  if (totalText != '*' && total == null) return null;
  if (end < start) return null;
  if (total != null && end >= total) return null;
  return _ContentRange(start, end, total);
}

bool _matchesRequestedRange(_RangeSpec spec, _ContentRange range, int total) {
  if (spec.kind != _RangeKind.single) return true;
  if (spec.suffixLength != null) {
    final expectedStart = total - spec.suffixLength! < 0
        ? 0
        : total - spec.suffixLength!;
    return range.start == expectedStart && range.end == total - 1;
  }
  if (spec.start != null && range.start != spec.start) return false;
  if (spec.end != null) {
    final expectedEnd = min(spec.end!, total - 1);
    return range.end == expectedEnd;
  }
  return range.end == total - 1;
}
