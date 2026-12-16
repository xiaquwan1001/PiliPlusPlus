import 'dart:async';
import 'dart:io';

import 'package:piliplusplus/http/init.dart';
import 'package:piliplusplus/models_new/download/bili_download_entry_info.dart';
import 'package:piliplusplus/services/download/resume_policy.dart';
import 'package:piliplusplus/utils/extension/file_ext.dart';
import 'package:piliplusplus/utils/extension/string_ext.dart';
import 'package:dio/dio.dart';

class DownloadManager {
  final String url;
  final String path;
  final void Function(int, int)? onReceiveProgress;
  final void Function([Object? error]) onDone;

  DownloadStatus _status = DownloadStatus.downloading;

  DownloadStatus get status => _status;
  final _cancelToken = CancelToken();
  late Future<void> task;

  DownloadManager({
    required this.url,
    required this.path,
    required this.onReceiveProgress,
    required this.onDone,
  }) {
    task = _start();
  }

  Future<void> _start() async {
    int received;

    final file = File(path);
    if (file.existsSync()) {
      received = await file.length();
    } else {
      file.createSync(recursive: true);
      received = 0;
    }

    IOSink sink = file.openWrite(
      mode: received == 0 ? FileMode.writeOnly : FileMode.writeOnlyAppend,
    );

    Future<void> onError(Object e, {bool delete = false}) async {
      try {
        await sink.close();
      } catch (_) {}
      if (_status == DownloadStatus.downloading) {
        _status = DownloadStatus.failDownload;
        if (delete && file.existsSync()) {
          await file.tryDel();
        }
      }
      onDone(e);
    }

    Response<ResponseBody> response;
    try {
      response = await Request.http11Dio.get<ResponseBody>(
        url.http2https,
        options: Options(
          headers: {'range': 'bytes=$received-'},
          responseType: ResponseType.stream,
          validateStatus: (status) =>
              status != null &&
              (status == 416 || (status >= 200 && status < 300)),
        ),
        cancelToken: _cancelToken,
      );
    } on DioException catch (e) {
      await onError(e, delete: _shouldDeleteOnRequestError(e, received));
      return;
    }
    final data = response.data!;
    final decision = decideResume(
      statusCode: response.statusCode ?? 0,
      received: received,
      contentLength: data.contentLength < 0 ? null : data.contentLength,
      contentRange: response.headers.value('content-range'),
    );

    switch (decision) {
      case ResumeDecision.fail:
        await onError(
          StateError('unexpected resume response: ${response.statusCode}'),
          delete: true,
        );
        return;
      case ResumeDecision.complete:
        // 416 且本地长度已等于服务端总长：不写流，直接视为完成。
        try {
          await sink.close();
        } catch (_) {}
        _status = DownloadStatus.completed;
        onDone();
        return;
      case ResumeDecision.truncateAndWrite:
        // 服务端忽略了 Range（200）：先关掉追加 sink，再以 writeOnly 重开以截断旧数据。
        try {
          await sink.close();
        } catch (_) {}
        sink = file.openWrite(mode: FileMode.writeOnly);
        received = 0;
        break;
      case ResumeDecision.append:
        break;
    }

    final expectedLength = data.contentLength < 0
        ? null
        : received + data.contentLength;

    if (expectedLength != null) {
      // 续传时首个回调就报「已有字节 / 总长」，否则 totalBytes 会停在 0/旧值。
      onReceiveProgress?.call(received, expectedLength);
    }

    int? last;
    try {
      await for (final chunk in data.stream) {
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        if (last != now) {
          last = now;
          onReceiveProgress?.call(received, expectedLength ?? received);
        }
      }
      if (expectedLength != null && received != expectedLength) {
        await onError(
          StateError('incomplete download: $received/$expectedLength'),
          delete: true,
        );
        return;
      }
      await sink.close();
      _status = DownloadStatus.completed;
      onDone();
    } catch (e) {
      await onError(e);
      return;
    }
  }

  /// 请求阶段的异常是否要删掉本地分片。
  ///
  /// 超时 / 断网 / 取消都只是暂时失败，已下字节必须保留（下次 Range 续传）；
  /// 只有服务端明确给出无法续传的响应（按 [decideResume] 判成 fail）才删，
  /// 同时保住 416 长度不符 / 坏文件仍会被清掉，避免坏分片无限重试。
  bool _shouldDeleteOnRequestError(DioException e, int received) {
    if (e.type == DioExceptionType.cancel) return false;
    final response = e.response;
    if (response == null) return false;
    final statusCode = response.statusCode ?? 0;
    // 408 超时 / 429 限流（含全局熔断拒绝）/ 5xx 都是暂时失败：保留分片。
    if (statusCode == 408 || statusCode == 429) return false;
    if (statusCode < 400 || statusCode >= 500) return false;
    final data = response.data;
    final contentLength = data is ResponseBody && data.contentLength >= 0
        ? data.contentLength
        : null;
    return decideResume(
          statusCode: statusCode,
          received: received,
          contentLength: contentLength,
          contentRange: response.headers.value('content-range'),
        ) ==
        ResumeDecision.fail;
  }

  Future<void> cancel({required bool isDelete}) {
    if (!isDelete && _status == DownloadStatus.downloading) {
      _status = DownloadStatus.pause;
    }
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel();
    }
    return task;
  }
}
