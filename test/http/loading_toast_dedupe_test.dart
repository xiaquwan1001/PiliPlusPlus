// A4-F3/A4-F4：页面侧 `LoadingState.Error.toast()` 对「已弹过」与「主动取消」
// 两种 Error 跳过重复提示；普通业务失败仍照常弹。

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piliplusplus/http/error_msg.dart';
import 'package:piliplusplus/http/loading_state.dart';

void main() {
  test('apiError 透传 alreadyToasted / cancelled 标记', () {
    final toasted = apiError({'code': -1, 'message': 'x', errorToastedKey: true});
    expect(toasted.alreadyToasted, isTrue);
    expect(toasted.cancelled, isFalse);

    final cancelled = apiError({'code': -1, errorCancelledKey: true});
    expect(cancelled.cancelled, isTrue);
    expect(cancelled.alreadyToasted, isFalse);

    final normal = apiError({'code': -352, 'message': 'x'});
    expect(normal.alreadyToasted, isFalse);
    expect(normal.cancelled, isFalse);
  });

  test('markedToasted 只翻已弹标记，保留 code/cancelled', () {
    const base = Error('boom', code: -509, cancelled: true);
    final marked = base.markedToasted();
    expect(marked.alreadyToasted, isTrue);
    expect(marked.cancelled, isTrue);
    expect(marked.code, -509);
    expect(marked.errMsg, 'boom');
    expect(marked, isNot(base));
  });

  testWidgets('toast()：普通 Error 弹，alreadyToasted/cancelled 不弹', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: FlutterSmartDialog.init(
          builder: (_, child) => child ?? const SizedBox.shrink(),
        ),
        home: const Scaffold(),
      ),
    );

    // 不 await：showToast 的 Future 在 toast 展示期间未完成。
    const Error('普通业务失败').toast();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('普通业务失败'), findsOneWidget);
    SmartDialog.dismiss(status: SmartStatus.allToast);
    await tester.pump(const Duration(seconds: 2));

    const Error('拦截器已弹').markedToasted().toast();
    const Error('请求已取消', cancelled: true).toast();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('拦截器已弹'), findsNothing);
    expect(find.text('请求已取消'), findsNothing);
  });
}
