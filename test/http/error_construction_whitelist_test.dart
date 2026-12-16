// A1-F3 白名单门禁：`lib/http` 里非 `apiError` 的 `Error(...)` 构造只能是已登记的
// 「本地守卫 / 异常透传 / 特例」模式，新增裸 `Error(res.data['message'])` 必红。
//
// 复算口径：扫描 `lib/http/*.dart`（排除 loading_state.dart / error_msg.dart），
// 去行注释后匹配不跟在标识符后的 `Error(` 调用。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 已登记的白名单模式（对 `Error(` 起、折叠空白后的片段做子串匹配）。
final List<({String label, bool Function(String snippet) match})> _whitelist = [
  (
    label: 'try/catch 异常文本透传',
    match: (s) =>
        s.contains("Error('\$e\\n\\n\$s')") ||
        s.contains('Error(e.toString())') ||
        s.contains('Error(result.toString())'),
  ),
  (label: '非服务端码字符串 body 原样展示', match: (s) => s.startsWith('Error(res.data)')),
  (label: '本地登录前置校验', match: (s) => s.contains("Error('请退出账号后重新登录')")),
  (label: '本地守卫：空结果/无数据', match: (s) => s.contains('Error(null')),
  (label: '本地静态空体', match: (s) => s.contains("Error('动态详情为空')")),
  (label: '本地交互校验', match: (s) => s.contains("Error('无效的投票id')")),
  (label: '本地前置失败文案', match: (s) => s.contains("Error('创建分组失败')")),
  (label: '本地风控/服务器兜底文案', match: (s) => s.contains("Error('触发风控')") || s.contains("Error('服务器错误')")),
  (label: '视频错误码解析', match: (s) => s.contains('Error(_parseVideoErr(')),
  (label: '特例 4101132 没有数据（带 code）', match: (s) => s.contains("Error('没有数据', code:")),
  (label: 'sponsor_block HTTP 状态码', match: (s) => s.contains('Error(statusMessage, code: res.statusCode)')),
  (
    label: 'shadow ban isCheck（reply_utils 依赖 code+message 前缀）',
    match: (s) => s.contains("\${res.data['code']}\${res.data['message']}"),
  ),
  (
    label: 'ackSessionMsg 聚合诊断文案',
    match: (s) => s.contains("message: \${res.data['message']},"),
  ),
];

bool _isAccepted(String snippet) =>
    _whitelist.any((w) => w.match(snippet));

String _collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

List<({String file, int line, String snippet})> _scan() {
  final out = <({String file, int line, String snippet})>[];
  final dir = Directory('lib/http');
  final files = dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final name = f.path.split('/').last;
    if (name == 'loading_state.dart' || name == 'error_msg.dart') continue;
    final lines = f.readAsLinesSync();
    final text = lines
        .map((l) => l.split('//').first)
        .join('\n');
    final re = RegExp(r'(?<![A-Za-z0-9_])Error\s*\(');
    for (final m in re.allMatches(text)) {
      final line = '\n'.allMatches(text.substring(0, m.start)).length + 1;
      final snippet = _collapse(text.substring(m.start, (m.start + 120).clamp(0, text.length)));
      out.add((file: f.path, line: line, snippet: snippet));
    }
  }
  return out;
}

void main() {
  test('判别力自检：白名单外裸 Error(message) 必须判红', () {
    expect(_isAccepted("Error(res.data['message'])"), isFalse);
    expect(_isAccepted("Error(res.data['message'], code: res.data['code'])"), isFalse);
    expect(_isAccepted("Error('x')"), isFalse);
    expect(_isAccepted("Error(e.toString())"), isTrue);
    expect(_isAccepted("Error('\$e\\n\\n\$s')"), isTrue);
  });

  test('lib/http 内所有 Error(...) 都在白名单内', () {
    final offenders = _scan().where((e) => !_isAccepted(e.snippet)).toList();
    expect(
      offenders,
      isEmpty,
      reason: offenders
          .map((e) => '${e.file}:${e.line} -> ${e.snippet}')
          .join('\n'),
    );
  });

  test('扫描面非空（防止解析失效导致假绿）', () {
    expect(_scan().length, greaterThan(10));
  });
}
