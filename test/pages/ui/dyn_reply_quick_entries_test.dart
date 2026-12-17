import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:piliplusplus/utils/global_data.dart';
import 'package:piliplusplus/utils/storage.dart';
import 'package:piliplusplus/utils/storage_key.dart';
import 'package:piliplusplus/utils/storage_pref.dart';

import '../../utils/fake_box.dart';

/// 2026-12-17-ui-entry-batch3 Lane J —— 评论/动态/警告 就地入口门禁。
///
/// 覆盖：
/// - 简介警告卡「不再显示」写 `SettingBoxKey.showArgueMsg`，ugc controller 去
///   `late final` 启动缓存；
/// - 评论区头部 `enableWordRe` 开关写 `SettingBoxKey.enableWordRe` 并 `setState`；
/// - 动态 tab / 话题页 / 用户动态页共用 `DynLayoutToggleButton`，写
///   `SettingBoxKey.dynamicsWaterfallFlow` 并 `setState` 重建列表；
/// - 三个键写盘后立即从 `Pref` / `GlobalData()` 读到新值。
///
/// 阴性对照：
/// - 旧的 `late final showArgueMsg = Pref.showArgueMsg;` 缓存写法必须消失；
/// - 只有读没有写的合成片段不得命中写点正则；
/// - 话题页/用户动态页不自带 `dynamicsWaterfallFlow` 字面量（复用共用控件）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBox<dynamic> setting;

  setUpAll(() {
    setting = FakeBox<dynamic>('setting');
    // Pref 的静态箱在首次访问时从 GStorage 取值，必须先注入；
    // GlobalData() 构造还会读 blackMids（localCache）。
    GStorage.setting = setting;
    GStorage.video = FakeBox<dynamic>('video');
    GStorage.localCache = FakeBox<dynamic>('localCache');
  });

  setUp(() {
    setting.data
      ..clear()
      ..[SettingBoxKey.horizontalScreen] = false;
  });

  String read(String path) => File(path).readAsStringSync();

  final showArgueWriteRe = RegExp(
    r'Pref\.write\(\s*SettingBoxKey\.showArgueMsg\s*,',
  );
  final enableWordReWriteRe = RegExp(
    r'Pref\.write\(\s*SettingBoxKey\.enableWordRe\s*,',
  );
  final dynLayoutWriteRe = RegExp(
    r'Pref\.write\(\s*SettingBoxKey\.dynamicsWaterfallFlow\s*,',
  );
  final dynToggleCallbackRe = RegExp(
    r'DynLayoutToggleButton\(\s*onChanged: \(\) => setState\(\(\) \{\}\)\s*,?\s*\)',
  );

  group('写盘即生效（FakeBox + 惰性 getter）', () {
    test(
      'showArgueMsg 默认 true，写 false 后 Pref.showArgueMsg 立即为 false',
      () async {
        expect(Pref.showArgueMsg, isTrue);

        await Pref.write(SettingBoxKey.showArgueMsg, false);
        expect(Pref.showArgueMsg, isFalse);

        // 设置页开关可切回。
        await Pref.write(SettingBoxKey.showArgueMsg, true);
        expect(Pref.showArgueMsg, isTrue);
      },
    );

    test('阴性对照：写无关 key 不改变 showArgueMsg', () async {
      await Pref.write('someOtherKey', false);
      expect(Pref.showArgueMsg, isTrue);
      expect(setting.get(SettingBoxKey.showArgueMsg), isNull);
    });

    test('enableWordRe 默认 false，写 true 后 Pref.enableWordRe 立即为 true', () async {
      expect(Pref.enableWordRe, isFalse);

      await Pref.write(SettingBoxKey.enableWordRe, true);
      expect(Pref.enableWordRe, isTrue);

      await Pref.write(SettingBoxKey.enableWordRe, false);
      expect(Pref.enableWordRe, isFalse);
    });

    test('dynamicsWaterfallFlow：GlobalData 惰性 getter 跟随 Pref 翻转', () async {
      // 种子 horizontalScreen=false ⇒ 默认非瀑布流。
      expect(Pref.dynamicsWaterfallFlow, isFalse);
      expect(GlobalData().dynamicsWaterfallFlow, isFalse);

      await Pref.write(SettingBoxKey.dynamicsWaterfallFlow, true);
      expect(Pref.dynamicsWaterfallFlow, isTrue);
      expect(
        GlobalData().dynamicsWaterfallFlow,
        isTrue,
        reason: 'GlobalData 仍读启动快照而不是 Pref',
      );

      await Pref.write(SettingBoxKey.dynamicsWaterfallFlow, false);
      expect(GlobalData().dynamicsWaterfallFlow, isFalse);

      // 阴性对照：无关 key 不影响布局开关。
      await Pref.write('someOtherKey', true);
      expect(GlobalData().dynamicsWaterfallFlow, isFalse);
    });
  });

  group('① showArgueMsg 简介警告卡入口', () {
    final ugcView = read('lib/pages/video/introduction/ugc/view.dart');
    final ugcCtrl = read('lib/pages/video/introduction/ugc/controller.dart');

    test('警告卡有「不再显示」写点，写后 setState 重建当前页', () {
      expect(
        ugcView,
        contains("import 'package:piliplusplus/utils/storage_key.dart';"),
      );
      expect(
        ugcView,
        contains("import 'package:piliplusplus/utils/storage_pref.dart';"),
      );
      expect(showArgueWriteRe.hasMatch(ugcView), isTrue);
      expect(ugcView, contains('SettingBoxKey.showArgueMsg'));
      expect(ugcView, contains('不再显示'));
      expect(ugcView, contains('if (mounted) setState(() {});'));
      // 写 false 而不是写死 true/false 之外的奇怪值。
      expect(
        RegExp(
          r'Pref\.write\(\s*SettingBoxKey\.showArgueMsg\s*,\s*false\s*,?\s*\)',
        ).hasMatch(ugcView),
        isTrue,
      );
    });

    test('ugc controller 去 late final 缓存，改 getter 现读 Pref', () {
      expect(
        RegExp(
          r'late final .*showArgueMsg\s*=\s*Pref\.',
        ).hasMatch(ugcCtrl),
        isFalse,
        reason: 'controller 仍在启动期缓存 showArgueMsg',
      );
      expect(
        ugcCtrl,
        contains('bool get showArgueMsg => Pref.showArgueMsg;'),
      );
    });

    test('阴性对照：只有读没有写的合成片段不命中写点正则', () {
      const synthetic =
          'final x = SettingBoxKey.showArgueMsg;\n'
          'if (Pref.showArgueMsg) show();';
      expect(showArgueWriteRe.hasMatch(synthetic), isFalse);
    });
  });

  group('② enableWordRe 评论区关键词搜索开关', () {
    final replyView = read('lib/pages/video/reply/view.dart');

    test('评论区头部有 enableWordRe 开关，写盘后 setState 刷新列表', () {
      expect(
        replyView,
        contains("import 'package:piliplusplus/utils/storage_key.dart';"),
      );
      expect(enableWordReWriteRe.hasMatch(replyView), isTrue);
      expect(replyView, contains('!Pref.enableWordRe'));
      expect(replyView, contains('SettingBoxKey.enableWordRe'));
      expect(replyView, contains('if (mounted) setState(() {});'));
      expect(replyView, contains('评论区搜索关键词'));
      // 阴性对照：开关不能退化成不可点的纯文本。
      expect(
        RegExp(r"Text\(\s*'评论区搜索关键词'\s*\)").hasMatch(replyView),
        isFalse,
      );
    });

    test('阴性对照：只有读没有写的合成片段不命中写点正则', () {
      const synthetic = 'bool enabled() => Pref.enableWordRe;';
      expect(enableWordReWriteRe.hasMatch(synthetic), isFalse);
    });
  });

  group('③ dynamicsWaterfallFlow 动态列表布局切换入口', () {
    final dynTabView = read('lib/pages/dynamics_tab/view.dart');
    final dynView = read('lib/pages/dynamics/view.dart');
    final topicView = read('lib/pages/dynamics_topic/view.dart');
    final memberView = read('lib/pages/member_dynamics/view.dart');

    test('共用控件 DynLayoutToggleButton 定义在 dynamics_tab 且写盘', () {
      expect(
        dynTabView,
        contains('class DynLayoutToggleButton extends StatelessWidget'),
      );
      expect(dynLayoutWriteRe.hasMatch(dynTabView), isTrue);
      expect(dynTabView, contains('SettingBoxKey.dynamicsWaterfallFlow'));
      expect(dynTabView, contains('GlobalData().dynamicsWaterfallFlow'));
      expect(dynTabView, contains('切换为列视图'));
      expect(dynTabView, contains('切换为瀑布流'));
    });

    test('三处页面都挂共用控件并以 setState 重建', () {
      for (final (name, src) in [
        ('dynamics_page', dynView),
        ('dynamics_topic', topicView),
        ('member_dynamics', memberView),
      ]) {
        expect(
          dynToggleCallbackRe.hasMatch(src),
          isTrue,
          reason: '$name 未挂 DynLayoutToggleButton(onChanged: setState)',
        );
        expect(
          src,
          contains(
            "import 'package:piliplusplus/pages/dynamics_tab/view.dart'",
          ),
          reason: '$name 未复用 dynamics_tab 的共用控件',
        );
      }
    });

    test('用户动态页：自带 AppBar 分支与嵌入分支都有入口', () {
      final count = RegExp(r'DynLayoutToggleButton\(')
          .allMatches(memberView)
          .length;
      expect(
        count,
        greaterThanOrEqualTo(2),
        reason: '「我的动态」(AppBar) 与用户主页 Tab(嵌入) 分支都要有切换入口',
      );
      // 嵌入分支上方补一个 sliver 入口。
      expect(memberView, contains('if (widget.mid != null)'));
    });

    test('阴性对照：话题页/用户动态页不自带 key 字面量（避免三处手抄）', () {
      expect(
        topicView.contains('SettingBoxKey.dynamicsWaterfallFlow'),
        isFalse,
      );
      expect(
        memberView.contains('SettingBoxKey.dynamicsWaterfallFlow'),
        isFalse,
      );
      // 布局切换的唯一写点在共用控件里。
      expect(dynLayoutWriteRe.allMatches(dynTabView).length, 1);
      expect(dynLayoutWriteRe.hasMatch(dynView), isFalse);
      expect(dynLayoutWriteRe.hasMatch(topicView), isFalse);
      expect(dynLayoutWriteRe.hasMatch(memberView), isFalse);
    });

    test('阴性对照：只有读没有写的合成片段不命中写点正则', () {
      const synthetic = 'final flow = GlobalData().dynamicsWaterfallFlow;';
      expect(dynLayoutWriteRe.hasMatch(synthetic), isFalse);
    });
  });
}
