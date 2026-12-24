import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/http/browser_ua.dart';
import 'package:piliplusplus/http/constants.dart';
import 'package:piliplusplus/services/play_cache/cache_session.dart';
import 'package:piliplusplus/services/play_cache/proxy_server.dart';
import 'package:path/path.dart' as p;

class _UpstreamRecord {
  _UpstreamRecord({
    required this.range,
    required this.userAgent,
    required this.referer,
  });

  final String? range;
  final String? userAgent;
  final String? referer;
}

class _TestUpstream {
  _TestUpstream(this.bytes);

  final List<int> bytes;
  late HttpServer _server;
  final List<_UpstreamRecord> requests = <_UpstreamRecord>[];
  bool truncateNext = false;
  Completer<void>? _gate;
  int _gatedArrivals = 0;
  int _gateTarget = 0;

  String get url => 'http://127.0.0.1:${_server.port}/media.m4s';

  /// 收起响应，等收到 [count] 个请求后再统一放行，用来稳定制造并发窗口。
  void holdUntilRequests(int count) {
    _gate = Completer<void>();
    _gateTarget = count;
    _gatedArrivals = 0;
  }

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_handle);
  }

  Future<void> close() async {
    await _server.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
    requests.add(
      _UpstreamRecord(
        range: rangeHeader,
        userAgent: request.headers.value(HttpHeaders.userAgentHeader),
        referer: request.headers.value(HttpHeaders.refererHeader),
      ),
    );
    final response = request.response;
    final gate = _gate;
    if (gate != null) {
      _gatedArrivals++;
      if (_gatedArrivals >= _gateTarget && !gate.isCompleted) {
        gate.complete();
      }
      try {
        await gate.future.timeout(const Duration(seconds: 5));
      } on TimeoutException {
        response.statusCode = HttpStatus.internalServerError;
        await response.close();
        return;
      }
    }
    final isHead = request.method.toUpperCase() == 'HEAD';
    if (rangeHeader != null && rangeHeader.contains(',')) {
      response.statusCode = HttpStatus.partialContent;
      response.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/byteranges',
      );
      response.write('MULTI');
      await response.close();
      return;
    }
    if (rangeHeader == null) {
      response
        ..statusCode = HttpStatus.ok
        ..contentLength = bytes.length;
      if (!isHead) response.add(bytes);
      await response.close();
      return;
    }
    var start = 0;
    var end = bytes.length - 1;
    if (rangeHeader.startsWith('bytes=')) {
      final body = rangeHeader.substring(6);
      final dash = body.indexOf('-');
      final startText = body.substring(0, dash);
      final endText = body.substring(dash + 1);
      if (startText.isEmpty) {
        final suffix = int.parse(endText);
        start = suffix >= bytes.length ? 0 : bytes.length - suffix;
      } else {
        start = int.parse(startText);
        if (start >= bytes.length) {
          response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
          response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes */${bytes.length}',
          );
          await response.close();
          return;
        }
        if (endText.isNotEmpty) {
          end = int.parse(endText);
          if (end >= bytes.length) end = bytes.length - 1;
        }
      }
    }
    response.statusCode = HttpStatus.partialContent;
    response.headers.set(
      HttpHeaders.contentRangeHeader,
      'bytes $start-$end/${bytes.length}',
    );
    if (truncateNext) {
      truncateNext = false;
      final partialEnd = start + 3 > bytes.length ? bytes.length : start + 3;
      response.add(bytes.sublist(start, partialEnd));
      await response.close();
      return;
    }
    response.contentLength = end - start + 1;
    if (!isHead) response.add(bytes.sublist(start, end + 1));
    await response.close();
  }
}

Future<
  ({int status, String? contentRange, Uint8List body, HttpHeaders headers})
>
_httpGet(String url, {String? rangeHeader}) async {
  final client = HttpClient()..autoUncompress = false;
  try {
    final request = await client.getUrl(Uri.parse(url));
    if (rangeHeader != null) {
      request.headers.set(HttpHeaders.rangeHeader, rangeHeader);
    }
    final response = await request.close();
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
    }
    return (
      status: response.statusCode,
      contentRange: response.headers.value(HttpHeaders.contentRangeHeader),
      body: builder.takeBytes(),
      headers: response.headers,
    );
  } finally {
    client.close(force: true);
  }
}

Future<({int status, String? contentRange, int? contentLength})> _httpHead(
  String url, {
  String? rangeHeader,
}) async {
  final client = HttpClient()..autoUncompress = false;
  try {
    final request = await client.openUrl('HEAD', Uri.parse(url));
    if (rangeHeader != null) {
      request.headers.set(HttpHeaders.rangeHeader, rangeHeader);
    }
    final response = await request.close();
    await response.drain<void>();
    final lengthHeader = response.headers.value(
      HttpHeaders.contentLengthHeader,
    );
    return (
      status: response.statusCode,
      contentRange: response.headers.value(HttpHeaders.contentRangeHeader),
      contentLength: int.tryParse(lengthHeader ?? ''),
    );
  } finally {
    client.close(force: true);
  }
}

void main() {
  late Directory root;
  late _TestUpstream upstream;
  late PlayCacheProxyServer proxy;
  late PlayCacheSession session;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('pili_play_cache_proxy');
    upstream = _TestUpstream(List<int>.generate(8, (i) => i + 1));
    await upstream.start();
    proxy = PlayCacheProxyServer(
      rootPathProvider: () => root.path,
      blockSize: 4,
    );
    session = PlayCacheSession.create(rootDir: root.path, server: proxy);
  });

  tearDown(() async {
    await session.dispose();
    await proxy.shutdown();
    await upstream.close();
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  test('无 Range / bytes=0- / bytes=a-b / 非法 Range', () async {
    final source = await session.proxyUrl(
      streamKey: 'video',
      upstreamUrl: upstream.url,
    );
    expect(source, startsWith('http://127.0.0.1:'));
    expect(source, isNot(upstream.url));

    // 无 Range 全量 -> 200 完整内容；首次经上游 bytes=0- 得知总长。
    final full = await _httpGet(source);
    expect(full.status, HttpStatus.ok);
    expect(full.body, [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(upstream.requests.length, 1);
    expect(upstream.requests.single.range, 'bytes=0-');
    expect(upstream.requests.single.userAgent, BrowserUa.pc);
    expect(upstream.requests.single.referer, HttpString.baseUrl);

    // bytes=0- 已全量缓存 -> 零上游请求。
    final fromZero = await _httpGet(source, rangeHeader: 'bytes=0-');
    expect(fromZero.status, HttpStatus.partialContent);
    expect(fromZero.contentRange, 'bytes 0-7/8');
    expect(fromZero.body, [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(upstream.requests.length, 1);

    final middle = await _httpGet(source, rangeHeader: 'bytes=2-5');
    expect(middle.status, HttpStatus.partialContent);
    expect(middle.contentRange, 'bytes 2-5/8');
    expect(middle.body, [3, 4, 5, 6]);
    expect(upstream.requests.length, 1);

    for (final badRange in ['bytes=abc', 'bytes=5-2', 'bytes=100-']) {
      final invalid = await _httpGet(source, rangeHeader: badRange);
      expect(
        invalid.status,
        HttpStatus.requestedRangeNotSatisfiable,
        reason: badRange,
      );
      expect(invalid.contentRange, 'bytes */8');
      expect(invalid.body, isEmpty);
    }
  });

  test('HEAD 返回长度/范围头，不写缓存', () async {
    final source = await session.proxyUrl(
      streamKey: 'video',
      upstreamUrl: upstream.url,
    );
    final head = await _httpHead(source);
    expect(head.status, HttpStatus.ok);
    expect(head.contentLength, 8);
    expect(upstream.requests.length, 1);

    final rangedHead = await _httpHead(source, rangeHeader: 'bytes=2-5');
    expect(rangedHead.status, HttpStatus.partialContent);
    expect(rangedHead.contentRange, 'bytes 2-5/8');
    expect(rangedHead.contentLength, 4);
    expect(upstream.requests.length, 1);

    final get = await _httpGet(source, rangeHeader: 'bytes=0-3');
    expect(get.body, [1, 2, 3, 4]);
    expect(upstream.requests.length, 2);
  });

  test('suffix range bytes=-N：总长未知/已知都返回末尾字节', () async {
    final source = await session.proxyUrl(
      streamKey: 'video',
      upstreamUrl: upstream.url,
    );
    final first = await _httpGet(source, rangeHeader: 'bytes=-2');
    expect(first.status, HttpStatus.partialContent);
    expect(first.contentRange, 'bytes 6-7/8');
    expect(first.body, [7, 8]);
    expect(upstream.requests.single.range, 'bytes=-2');

    final second = await _httpGet(source, rangeHeader: 'bytes=-3');
    expect(second.status, HttpStatus.partialContent);
    expect(second.contentRange, 'bytes 5-7/8');
    expect(second.body, [6, 7, 8]);
    expect(upstream.requests.length, 2);
    expect(upstream.requests.last.range, 'bytes=5-7');

    final longSuffix = await _httpGet(source, rangeHeader: 'bytes=-100');
    expect(longSuffix.status, HttpStatus.partialContent);
    expect(longSuffix.contentRange, 'bytes 0-7/8');
    expect(longSuffix.body, [1, 2, 3, 4, 5, 6, 7, 8]);
  });

  test('并发同 token GET：均 206 且字节正确', () async {
    final source = await session.proxyUrl(
      streamKey: 'video',
      upstreamUrl: upstream.url,
    );
    final warm = await _httpGet(source, rangeHeader: 'bytes=0-7');
    expect(warm.body, [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(upstream.requests.length, 1);

    final results = await Future.wait([
      _httpGet(source, rangeHeader: 'bytes=0-3'),
      _httpGet(source, rangeHeader: 'bytes=2-5'),
      _httpGet(source, rangeHeader: 'bytes=4-7'),
    ]);
    for (final result in results) {
      expect(result.status, HttpStatus.partialContent);
    }
    expect(results[0].contentRange, 'bytes 0-3/8');
    expect(results[0].body, [1, 2, 3, 4]);
    expect(results[1].contentRange, 'bytes 2-5/8');
    expect(results[1].body, [3, 4, 5, 6]);
    expect(results[2].contentRange, 'bytes 4-7/8');
    expect(results[2].body, [5, 6, 7, 8]);
    expect(upstream.requests.length, 1);
  });

  test('并发 cache-miss：同 token 相邻区间各自回源并写同块', () async {
    final source = await session.proxyUrl(
      streamKey: 'video',
      upstreamUrl: upstream.url,
    );
    // 不预热：两个请求都在 totalLength 未知时进入回源；上游等到两个请求
    // 都到达才放行，确保并发窗口真的发生，不依赖 sleep/随机时序。
    upstream.holdUntilRequests(2);
    final results = await Future.wait([
      _httpGet(source, rangeHeader: 'bytes=0-1'),
      _httpGet(source, rangeHeader: 'bytes=2-3'),
    ]);

    for (final result in results) {
      expect(result.status, HttpStatus.partialContent);
    }
    expect(results[0].contentRange, 'bytes 0-1/8');
    expect(results[0].body, [1, 2]);
    expect(results[1].contentRange, 'bytes 2-3/8');
    expect(results[1].body, [3, 4]);
    expect(upstream.requests.length, 2);
    expect(
      upstream.requests.map((r) => r.range).toSet(),
      {'bytes=0-1', 'bytes=2-3'},
    );

    // 两次回源写的是同一块（block 0），合并覆盖后整块命中且不再回源。
    final merged = await _httpGet(source, rangeHeader: 'bytes=0-3');
    expect(merged.status, HttpStatus.partialContent);
    expect(merged.contentRange, 'bytes 0-3/8');
    expect(merged.body, [1, 2, 3, 4]);
    expect(upstream.requests.length, 2);
  });

  test('部分命中只回源缺失区间', () async {
    final source = await session.proxyUrl(
      streamKey: 'video',
      upstreamUrl: upstream.url,
    );
    final first = await _httpGet(source, rangeHeader: 'bytes=0-3');
    expect(first.body, [1, 2, 3, 4]);
    expect(upstream.requests.length, 1);
    expect(upstream.requests.first.range, 'bytes=0-3');

    final partial = await _httpGet(source, rangeHeader: 'bytes=0-7');
    expect(partial.status, HttpStatus.partialContent);
    expect(partial.body, [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(upstream.requests.length, 2);
    expect(upstream.requests.last.range, 'bytes=4-7');

    final again = await _httpGet(source, rangeHeader: 'bytes=0-7');
    expect(again.body, [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(upstream.requests.length, 2);
  });

  test('多段 Range 透传不走缓存', () async {
    final source = await session.proxyUrl(
      streamKey: 'video',
      upstreamUrl: upstream.url,
    );
    final multi = await _httpGet(source, rangeHeader: 'bytes=0-1, 4-5');
    expect(multi.status, HttpStatus.partialContent);
    expect(multi.body, 'MULTI'.codeUnits);
    expect(upstream.requests.single.range, 'bytes=0-1, 4-5');

    // 透传没有写缓存：随后单段请求仍需回源。
    final single = await _httpGet(source, rangeHeader: 'bytes=0-3');
    expect(single.body, [1, 2, 3, 4]);
    expect(upstream.requests.length, 2);
  });

  test('同 streamKey 换 token/上游 URL 仍命中旧块；不同 streamKey 隔离', () async {
    final second = _TestUpstream(List<int>.generate(8, (i) => i + 11));
    await second.start();
    try {
      final token1 = await session.proxyUrl(
        streamKey: 'v1',
        upstreamUrl: upstream.url,
      );
      final first = await _httpGet(token1, rangeHeader: 'bytes=0-3');
      expect(first.body, [1, 2, 3, 4]);
      expect(upstream.requests.length, 1);

      final token2 = await session.proxyUrl(
        streamKey: 'v1',
        upstreamUrl: second.url,
      );
      expect(token2, isNot(token1));
      final cached = await _httpGet(token2, rangeHeader: 'bytes=0-3');
      expect(cached.body, [1, 2, 3, 4]);
      expect(second.requests, isEmpty);

      final isolated = await session.proxyUrl(
        streamKey: 'v2',
        upstreamUrl: second.url,
      );
      final other = await _httpGet(isolated, rangeHeader: 'bytes=0-3');
      expect(other.body, [11, 12, 13, 14]);
      expect(second.requests.length, 1);
      expect(second.requests.single.range, 'bytes=0-3');
    } finally {
      await second.close();
    }
  });

  test('断流/半块不污染索引，后续请求重新回源补齐', () async {
    final source = await session.proxyUrl(
      streamKey: 'video',
      upstreamUrl: upstream.url,
    );
    upstream.truncateNext = true;
    Object? truncateError;
    try {
      final truncated = await _httpGet(source, rangeHeader: 'bytes=0-7');
      expect(
        truncated.body.length,
        lessThan(8),
        reason: '断流时客户端最多只能读到半截数据',
      );
    } on IOException catch (error) {
      // 代理已声明 Content-Length 8，上游只发 3 字节就断开：客户端读 body 时
      // 收到 IOException（HttpException/SocketException）是预期结果。
      truncateError = error;
    }
    expect(
      truncateError,
      anyOf(isNull, isA<IOException>()),
      reason: '只允许预期内的网络读取异常，其它错误必须让用例失败',
    );
    expect(upstream.requests.length, 1);

    final retry = await _httpGet(source, rangeHeader: 'bytes=0-7');
    expect(retry.status, HttpStatus.partialContent);
    expect(retry.body, [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(upstream.requests.length, 2);
    expect(upstream.requests.last.range, 'bytes=0-7');
  });

  test('session dispose 后目录删除、旧 token 404', () async {
    final source = await session.proxyUrl(
      streamKey: 'video',
      upstreamUrl: upstream.url,
    );
    await _httpGet(source, rangeHeader: 'bytes=0-3');
    expect(Directory(session.dirPath).existsSync(), isTrue);

    await session.dispose();
    expect(Directory(session.dirPath).existsSync(), isFalse);
    final afterDispose = await _httpGet(source);
    expect(afterDispose.status, HttpStatus.notFound);
  });

  test('启动一次性清理 TTL 或死 pid 残留目录', () async {
    final cleanupRoot = await Directory.systemTemp.createTemp('pili_cleanup');
    final fixedNow = DateTime.now().add(const Duration(days: 3));
    final cleanupProxy = PlayCacheProxyServer(
      rootPathProvider: () => cleanupRoot.path,
      now: () => fixedNow,
      isPidAlive: (processId) => processId == 222 || processId == pid,
      bind: (address, port) async => throw const SocketException('offline'),
      blockSize: 4,
    );
    final cleanupSession = PlayCacheSession.create(
      rootDir: cleanupRoot.path,
      server: cleanupProxy,
    );
    try {
      Directory deadDir = Directory(p.join(cleanupRoot.path, '111-dead'));
      Directory oldDir = Directory(p.join(cleanupRoot.path, '222-old'));
      Directory freshDir = Directory(p.join(cleanupRoot.path, '222-fresh'));
      for (final dir in [deadDir, oldDir, freshDir]) {
        dir.createSync(recursive: true);
      }
      File(p.join(deadDir.path, 'a.cache')).writeAsBytesSync([1]);
      File(p.join(oldDir.path, 'a.cache'))
        ..writeAsBytesSync([1])
        ..setLastModifiedSync(fixedNow.subtract(const Duration(days: 2)));
      File(p.join(freshDir.path, 'a.cache'))
        ..writeAsBytesSync([1])
        ..setLastModifiedSync(fixedNow.subtract(const Duration(hours: 1)));

      // bind 失败降级返回原始 URL，但首次注册前已完成残留清理。
      const original = 'https://example.invalid/video.m4s';
      final degraded = await cleanupSession.proxyUrl(
        streamKey: 'video',
        upstreamUrl: original,
      );
      expect(degraded, original);
      expect(deadDir.existsSync(), isFalse);
      expect(oldDir.existsSync(), isFalse);
      expect(freshDir.existsSync(), isTrue);

      // 清理只做一次：之后再出现的残留目录不会在本次进程被扫描删除。
      final laterDir = Directory(p.join(cleanupRoot.path, '333-later'))
        ..createSync(recursive: true);
      await cleanupSession.proxyUrl(
        streamKey: 'video',
        upstreamUrl: original,
      );
      expect(laterDir.existsSync(), isTrue);
    } finally {
      await cleanupSession.dispose();
      await cleanupProxy.shutdown();
      if (cleanupRoot.existsSync()) {
        await cleanupRoot.delete(recursive: true);
      }
    }
  });

  test('非 http(s) 上游（edl:// 等）原样返回，不包进代理', () async {
    expect(isProxyableUpstreamUrl('http://127.0.0.1/a.m4s'), isTrue);
    expect(isProxyableUpstreamUrl('https://example.com/a.m4s'), isTrue);
    const edl =
        'edl://abc|https://example.invalid/a.m4s|https://example.invalid/b.m4s';
    expect(isProxyableUpstreamUrl(edl), isFalse);
    expect(
      await session.proxyUrl(streamKey: 'video', upstreamUrl: edl),
      edl,
    );
    const ftp = 'ftp://example.invalid/a.m4s';
    expect(await session.proxyUrl(streamKey: 'video', upstreamUrl: ftp), ftp);
    expect(
      await proxy.register(session, 'video', edl),
      edl,
      reason: 'register 自身也只接受 http/https',
    );
    expect(upstream.requests, isEmpty);
  });

  test('根目录不可用时 create 降级不抛异常，proxyUrl 返回原 URL，dispose 安全', () async {
    // 单测进程未初始化 tmpDirPath，playCacheRootPath() 会抛
    // LateInitializationError；create 必须捕获并降级。
    final degraded = PlayCacheSession.create();
    const original = 'https://example.invalid/a.m4s';
    expect(
      await degraded.proxyUrl(streamKey: 'video', upstreamUrl: original),
      original,
    );
    await degraded.dispose();
  });

  test('bind 失败降级返回原始 URL', () async {
    final failingRoot = await Directory.systemTemp.createTemp('pili_bindfail');
    final failingProxy = PlayCacheProxyServer(
      rootPathProvider: () => failingRoot.path,
      bind: (address, port) async => throw const SocketException('denied'),
    );
    final failingSession = PlayCacheSession.create(
      rootDir: failingRoot.path,
      server: failingProxy,
    );
    try {
      const original = 'https://example.invalid/a.m4s';
      final result = await failingSession.proxyUrl(
        streamKey: 'video',
        upstreamUrl: original,
      );
      expect(result, original);
    } finally {
      await failingSession.dispose();
      await failingProxy.shutdown();
      if (failingRoot.existsSync()) {
        await failingRoot.delete(recursive: true);
      }
    }
  });
}
