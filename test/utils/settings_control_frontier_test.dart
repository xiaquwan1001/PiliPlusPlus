import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 设置简化批次（2026-12-15，S1–S8）的前沿门禁：
/// 已删除的死文件/死 API/死 key 不得回流，搬迁后的文件边界与条目数、
/// 搜索清单派生方式、以及既有「动态页 key 不在样式组」不变量保持成立。
///
/// 防假绿：
/// - 每个读文件断言都带非空/数量自检（确保夹具真读到源码）；
/// - 「阴性对照」组用临时文件/坏字符串验证判定函数对坏输入必红。

const _dualSliderDialogPath =
    'lib/pages/setting/widgets/dual_slider_dialog.dart';
const _dualSliderTypeName = 'DualSliderDialog';
const _styleSettingsPath = 'lib/pages/setting/models/style_settings.dart';
const _styleDialogsPath = 'lib/pages/setting/pages/style_dialogs.dart';
const _extraDialogsPath = 'lib/pages/setting/pages/extra_dialogs.dart';
const _extraSettingsPath = 'lib/pages/setting/models/extra_settings.dart';
const _playSettingsPath = 'lib/pages/setting/models/play_settings.dart';
const _modelPath = 'lib/pages/setting/models/model.dart';
const _normalItemPath = 'lib/pages/setting/widgets/normal_item.dart';
const _orderedCheckboxPath = 'lib/pages/setting/widgets/checkbox_num.dart';
const _searchViewPath = 'lib/pages/settings_search/view.dart';
const _storageKeyPath = 'lib/utils/storage_key.dart';
const _storagePrefPath = 'lib/utils/storage_pref.dart';

// 分片拼接：避免门禁自身在 test/ 下留下已删 key 的连续字面量（扫描 test/ 会自命中）。
const _removedImageSaveKey =
    'imageSave'
    'Path';

final _modelCtorPattern = RegExp(
  r'^\s*(?:const\s+)?[A-Z]\w*Model\(',
  multiLine: true,
);
final _getTitlePattern = RegExp(r'\bgetTitle\b');
final _orderedCheckboxWithOnChanged = RegExp(
  r'OrderedCheckbox\s*\([^)]*onChanged',
);
final _manualSettingsSpread = RegExp(r'\.\.\.\w+Settings\b');
final _settingKeyRefPattern = RegExp(r'SettingBoxKey\.\w+');

int countModelConstructors(String src) =>
    _modelCtorPattern.allMatches(src).length;

/// 按 `wc -l` 口径计行：末尾换行不额外算一行。
int countSourceLines(String src) {
  if (src.isEmpty) return 0;
  final lines = src.split('\n');
  return lines.last.isEmpty ? lines.length - 1 : lines.length;
}

bool searchViewDerivedFromSettingType(String src) =>
    src.contains('SettingType.values') &&
    src.contains('type.settings') &&
    src.contains('webdavSetting') &&
    src.contains('about') &&
    !_manualSettingsSpread.hasMatch(src);

bool containsSettingKeyRef(String src, String key) =>
    RegExp('SettingBoxKey\\.${RegExp.escape(key)}\\b').hasMatch(src);

List<File> dartFilesUnder(String dirPath) {
  final dir = Directory(dirPath);
  if (!dir.existsSync()) return const [];
  return dir
      .listSync(recursive: true, followLinks: false)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();
}

List<String> filesContainingToken(String dirPath, String token) => [
  for (final file in dartFilesUnder(dirPath))
    if (file.readAsStringSync().contains(token)) file.path,
];

List<String> filesMatchingPattern(String dirPath, RegExp pattern) => [
  for (final file in dartFilesUnder(dirPath))
    if (pattern.hasMatch(file.readAsStringSync())) file.path,
];

void main() {
  group('S1 死文件/死类型：DualSliderDialog 不得回流', () {
    test('dual_slider_dialog.dart 不存在', () {
      expect(
        File(_dualSliderDialogPath).existsSync(),
        isFalse,
        reason: 'S1 已删除零消费者的双滑块弹窗文件，不得回流',
      );
    });

    test('lib 下无 DualSliderDialog 类/引用', () {
      final libFiles = dartFilesUnder('lib');
      expect(
        libFiles.length,
        greaterThan(1000),
        reason: '夹具自检：必须真扫到 lib 源码，空目录会导致假绿',
      );
      final hits = filesContainingToken('lib', _dualSliderTypeName);
      expect(
        hits,
        isEmpty,
        reason: 'DualSliderDialog 已删除，仍被引用: $hits',
      );
    });
  });

  group('S2 死 API：NormalModel / NormalItem 不含 getTitle', () {
    test('model.dart 与 normal_item.dart 均无 getTitle', () {
      final modelSrc = File(_modelPath).readAsStringSync();
      final itemSrc = File(_normalItemPath).readAsStringSync();
      expect(modelSrc, isNotEmpty);
      expect(itemSrc, isNotEmpty);
      expect(modelSrc, contains('class NormalModel'));
      expect(itemSrc, contains('class NormalItem'));
      expect(
        _getTitlePattern.hasMatch(modelSrc),
        isFalse,
        reason: 'NormalModel.getTitle 死分支已删，不得回流',
      );
      expect(
        _getTitlePattern.hasMatch(itemSrc),
        isFalse,
        reason: 'NormalItem.getTitle 死分支已删，不得回流',
      );

      final settingFiles = dartFilesUnder('lib/pages/setting');
      expect(
        settingFiles.length,
        greaterThan(10),
        reason: '夹具自检：设置页源码目录非空',
      );
      // getTitleFromConfig 不满足词边界，不会误伤。
      final hits = filesMatchingPattern('lib/pages/setting', _getTitlePattern);
      expect(hits, isEmpty, reason: '设置页仍残留裸 getTitle: $hits');
    });
  });

  group('S3 死参数：OrderedCheckbox 构造不再接收 onChanged', () {
    test('OrderedCheckbox 定义与调用点均无 onChanged', () {
      final src = File(_orderedCheckboxPath).readAsStringSync();
      expect(src, isNotEmpty);
      expect(src, contains('class OrderedCheckbox'));
      expect(
        src.contains('onChanged'),
        isFalse,
        reason: 'OrderedCheckbox.onChanged 唯一调用传 null，死分支已删',
      );
      final hits = filesMatchingPattern(
        'lib',
        _orderedCheckboxWithOnChanged,
      );
      expect(
        hits,
        isEmpty,
        reason: 'OrderedCheckbox 构造不得再传 onChanged: $hits',
      );
    });
  });

  group('S4 外观页搬迁边界', () {
    test(
      'style_settings.dart 存在、≤420 行、职责归组并回退无效紧凑模式后 25 个模型构造 + _useSSDModel()',
      () {
        final file = File(_styleSettingsPath);
        expect(file.existsSync(), isTrue);
        final src = file.readAsStringSync();
        final lineCount = countSourceLines(src);
        expect(
          lineCount,
          greaterThan(200),
          reason: '夹具自检：必须读到真实非空条目表',
        );
        expect(
          lineCount,
          lessThanOrEqualTo(420),
          reason: 'S4 目标 ≤420 行，当前 $lineCount 行',
        );
        expect(
          countModelConstructors(src),
          25,
          reason: '外观组条目经 M1-M4 合并 + 10 项职责归组 + 恢复 darkVideoPage/纯黑派生开关，移除无效紧凑模式后为 25 个模型构造',
        );
        expect(
          RegExp(r'_useSSDModel\(\)').allMatches(src).length,
          greaterThanOrEqualTo(2),
          reason: '_useSSDModel 定义与 Platform.isLinux 调用点均保留',
        );
      },
    );

    test('style_dialogs.dart 存在且提供 showBarHideDialog', () {
      final file = File(_styleDialogsPath);
      expect(file.existsSync(), isTrue);
      final src = file.readAsStringSync();
      expect(src, isNotEmpty);
      expect(
        src,
        contains('Future<void> showBarHideDialog('),
        reason: '顶/底栏/收起类型弹窗入口已迁至 pages/style_dialogs.dart',
      );
    });

    test('M1-M4 合并条目：不再并列，弹窗同时管理各自两个 key', () {
      final settingsSrc = File(_styleSettingsPath).readAsStringSync();
      final extraSrc = File(_extraSettingsPath).readAsStringSync();
      final dialogsSrc = File(_styleDialogsPath).readAsStringSync();
      final extraDialogsSrc = File(_extraDialogsPath).readAsStringSync();
      expect(settingsSrc, isNotEmpty);
      expect(extraSrc, isNotEmpty);
      expect(dialogsSrc, isNotEmpty);
      expect(extraDialogsSrc, isNotEmpty);
      // 合并后的顶层入口标题都在各自职责组（图片质量/侧边栏留外观，消息未读/导航栏编辑归其它）。
      for (final title in ['图片质量', '侧边栏']) {
        expect(
          settingsSrc.contains("title: '$title'"),
          isTrue,
          reason: '合并后的「$title」入口必须留在 style_settings.dart',
        );
      }
      for (final title in ['消息未读', '导航栏编辑']) {
        expect(
          extraSrc.contains("title: '$title'"),
          isTrue,
          reason: '合并后的「$title」入口必须迁到 extra_settings.dart',
        );
      }
      // 旧并列条目不得再以顶层 title 字符串出现在 style_settings.dart。
      for (final title in [
        '查看大图质量',
        '消息未读标记',
        '消息未读类型',
        '改用侧边栏',
        '隐藏侧边栏文字',
        '首页标签页',
        'Navbar编辑',
      ]) {
        expect(
          settingsSrc.contains("title: '$title'"),
          isFalse,
          reason: '「$title」已并入合并弹窗，不再作为并列条目出现',
        );
      }
      // 外观组弹窗留在 style_dialogs.dart。
      expect(dialogsSrc, contains('Future<void> showImageQualityDialog('));
      expect(dialogsSrc, contains('Future<void> showSideBarDialog('));
      for (final key in [
        'defaultPicQa',
        'previewQuality',
        'useSideBar',
        'hideSideBarLabel',
      ]) {
        expect(
          containsSettingKeyRef(dialogsSrc, key),
          isTrue,
          reason: '外观组弹窗应继续管理 $key（key 不变）',
        );
      }
      // 页面行为弹窗迁到 extra_dialogs.dart。
      expect(extraDialogsSrc, contains('Future<void> showMsgUnreadDialog('));
      expect(extraDialogsSrc, contains('Future<void> showNavBarEditDialog('));
      for (final key in [
        'msgBadgeMode',
        'msgUnReadTypeV2',
        'tabBarSort',
        'navBarSort',
      ]) {
        expect(
          containsSettingKeyRef(extraDialogsSrc, key),
          isTrue,
          reason: '其它组弹窗应继续管理 $key（key 不变）',
        );
      }
      expect(
        containsSettingKeyRef(dialogsSrc, 'msgBadgeMode'),
        isFalse,
        reason: '消息未读弹窗已迁出 style_dialogs.dart',
      );
      // 副标题保留搜索关键词。
      expect(settingsSrc, contains('列表图片'));
      expect(settingsSrc, contains('查看大图'));
      expect(settingsSrc, contains('改用侧边栏'));
      expect(settingsSrc, contains('隐藏侧边栏文字'));
      expect(extraSrc, contains('标记样式'));
      expect(extraSrc, contains('未读类型'));
      expect(extraSrc, contains('首页标签页 · Navbar'));
    });

    test('职责归组：10 项迁出 style_settings.dart，落在 play/extra 模型或 extra_dialogs', () {
      final styleSrc = File(_styleSettingsPath).readAsStringSync();
      final playSrc = File(_playSettingsPath).readAsStringSync();
      final extraSrc = File(_extraSettingsPath).readAsStringSync();
      final extraDialogsSrc = File(_extraDialogsPath).readAsStringSync();
      expect(styleSrc, isNotEmpty);
      expect(playSrc, isNotEmpty);
      expect(extraSrc, isNotEmpty);
      expect(extraDialogsSrc, isNotEmpty);

      const movedTitles = [
        '播放页移除安全边距',
        '消息未读',
        '用户页默认展示TAB',
        '显示UP主页小店TAB',
        '我的页卡片',
        '首页显示刷新按钮',
        '首页切换页面动画',
        '默认启动页',
        '导航栏编辑',
        '返回时直接退出',
      ];
      for (final title in movedTitles) {
        expect(
          styleSrc.contains("title: '$title'"),
          isFalse,
          reason: '「$title」已迁出 style_settings.dart',
        );
      }
      expect(playSrc, contains("title: '播放页移除安全边距'"));
      for (final title in movedTitles.skip(1)) {
        expect(
          extraSrc.contains("title: '$title'"),
          isTrue,
          reason: '「$title」应落在 extra_settings.dart',
        );
      }

      // key 归位：play 模型 / extra 模型 / extra_dialogs。
      expect(containsSettingKeyRef(playSrc, 'removeSafeArea'), isTrue);
      expect(containsSettingKeyRef(styleSrc, 'removeSafeArea'), isFalse);
      for (final key in [
        'showMemberShop',
        'showRefreshFAB',
        'mainTabBarView',
      ]) {
        expect(
          containsSettingKeyRef(extraSrc, key),
          isTrue,
          reason: '$key 应随条目落在 extra_settings.dart',
        );
        expect(
          containsSettingKeyRef(styleSrc, key),
          isFalse,
          reason: '$key 不得留在 style_settings.dart',
        );
      }
      for (final key in ['defaultHomePage', 'directExitOnBack']) {
        expect(
          containsSettingKeyRef(extraSrc, key),
          isTrue,
          reason: '$key 应随条目落在 extra_settings.dart',
        );
        expect(
          containsSettingKeyRef(styleSrc, key),
          isFalse,
          reason: '$key 不得留在 style_settings.dart',
        );
      }
      for (final key in [
        'memberTab',
        'mineTabs',
        'msgBadgeMode',
        'msgUnReadTypeV2',
      ]) {
        expect(
          containsSettingKeyRef(extraDialogsSrc, key),
          isTrue,
          reason: '$key 应随弹窗落在 extra_dialogs.dart',
        );
        expect(
          containsSettingKeyRef(styleSrc, key),
          isFalse,
          reason: '$key 不得留在 style_settings.dart',
        );
      }
    });
  });

  group('S7 搜索清单从 SettingType.values 派生', () {
    test('settings_search/view.dart 不再手抄 9 个 ...Settings 展开', () {
      final src = File(_searchViewPath).readAsStringSync();
      expect(src, isNotEmpty);
      expect(
        _manualSettingsSpread.hasMatch(src),
        isFalse,
        reason: '不得手抄 ...xxxSettings 列表',
      );
      expect(
        searchViewDerivedFromSettingType(src),
        isTrue,
        reason: '必须从 SettingType.values 派生（排除 webdav/about）',
      );
    });
  });

  group('S8 死 key 清理与迁移键保留', () {
    test('lib 与 test 下无已删除的死 key 名', () {
      final libFiles = dartFilesUnder('lib');
      final testFiles = dartFilesUnder('test');
      expect(
        libFiles.length,
        greaterThan(1000),
        reason: '夹具自检：lib 源码扫描非空',
      );
      expect(
        testFiles.length,
        greaterThan(100),
        reason: '夹具自检：test 源码扫描非空',
      );
      final libHits = filesContainingToken('lib', _removedImageSaveKey);
      final testHits = filesContainingToken('test', _removedImageSaveKey);
      expect(libHits, isEmpty, reason: '已删 key/getter 不得回流: $libHits');
      expect(testHits, isEmpty, reason: '测试也不得引用已删 key: $testHits');
    });

    test('recommendCardWidth 仍保留在 storage_key / storage_pref（归档迁移键）', () {
      final keySrc = File(_storageKeyPath).readAsStringSync();
      final prefSrc = File(_storagePrefPath).readAsStringSync();
      expect(keySrc, isNotEmpty);
      expect(prefSrc, isNotEmpty);
      expect(
        keySrc,
        contains('recommendCardWidth'),
        reason: '旧归档迁移键不得被删（S8 只删零引用 key）',
      );
      expect(
        prefSrc,
        contains('SettingBoxKey.recommendCardWidth'),
        reason: '迁移逻辑仍读旧键',
      );
      expect(
        prefSrc,
        contains('migrateLegacyCardWidth'),
        reason: '一次性迁移入口仍在',
      );
    });
  });

  group('既有不变量：5 个动态页 key 仍不在 style_settings.dart', () {
    const dynKeys = [
      'dynamicsWaterfallFlow',
      'upPanelPosition',
      'dynamicsShowAllFollowedUp',
      'expandDynLivePanel',
      'dynamicBadgeMode',
    ];

    test('style_settings.dart 不含 5 个 dyn key', () {
      final src = File(_styleSettingsPath).readAsStringSync();
      expect(src, isNotEmpty);
      expect(
        _settingKeyRefPattern.allMatches(src).length,
        greaterThanOrEqualTo(8),
        reason: '夹具自检：真读到 key 引用，避免空集假绿（25 项中直接带 setKey）',
      );
      for (final key in dynKeys) {
        expect(
          containsSettingKeyRef(src, key),
          isFalse,
          reason: '$key 属动态设置组，不得回流到样式组',
        );
      }
    });

    test('dyn_settings.dart 仍覆盖这 5 个 key（防止改名后上面假绿）', () {
      final src = File('lib/pages/setting/models/dyn_settings.dart')
          .readAsStringSync();
      expect(src, isNotEmpty);
      for (final key in dynKeys) {
        expect(
          containsSettingKeyRef(src, key),
          isTrue,
          reason: 'dyn_settings.dart 应包含 $key',
        );
      }
    });
  });

  group('阴性对照：判定函数对坏输入必红', () {
    late Directory temp;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('settings-frontier-nc-');
    });

    tearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });

    test('文件扫描：坏文件含死类型/死 key 必命中，干净目录不误报', () {
      File('${temp.path}/bad.dart').writeAsStringSync(
        'class $_dualSliderTypeName {}\n'
        'const dead = "$_removedImageSaveKey";\n',
      );
      expect(
        filesContainingToken(temp.path, _dualSliderTypeName),
        isNotEmpty,
      );
      expect(
        filesContainingToken(temp.path, _removedImageSaveKey),
        isNotEmpty,
      );

      final clean = Directory('${temp.path}/clean')..createSync();
      File('${clean.path}/ok.dart').writeAsStringSync('void main() {}\n');
      expect(filesContainingToken(clean.path, _dualSliderTypeName), isEmpty);
      expect(filesContainingToken(clean.path, _removedImageSaveKey), isEmpty);
    });

    test('条目数：25 个构造通过，24/26/空夹具必红', () {
      String fixture(int n) => List.generate(
        n,
        (i) => '  SwitchModel(title: "$i"),',
      ).join('\n');
      expect(countModelConstructors(fixture(25)), 25);
      expect(countModelConstructors(fixture(24)), isNot(25));
      expect(countModelConstructors(fixture(26)), isNot(25));
      expect(countModelConstructors(''), 0);
    });

    test('行数：420 行通过，421 行必红（含末尾换行口径）', () {
      String lines(int n) => List.generate(n, (i) => 'line $i').join('\n');
      expect(countSourceLines(lines(420)), 420);
      expect(countSourceLines('${lines(420)}\n'), 420);
      expect(countSourceLines(lines(421)), greaterThan(420));
      expect(countSourceLines(''), 0);
    });

    test('死 API 判定：getTitle / OrderedCheckbox(onChanged) 坏夹具必红', () {
      expect(_getTitlePattern.hasMatch('String? getTitle() => null;'), isTrue);
      expect(_getTitlePattern.hasMatch('class NormalItem {}'), isFalse);
      expect(
        _getTitlePattern.hasMatch('AudioNormalization.getTitleFromConfig()'),
        isFalse,
        reason: '词边界不得误伤 getTitleFromConfig',
      );
      expect(
        _orderedCheckboxWithOnChanged.hasMatch(
          'const OrderedCheckbox({required this.value, this.onChanged});',
        ),
        isTrue,
      );
      expect(
        _orderedCheckboxWithOnChanged.hasMatch(
          'OrderedCheckbox(value: value);',
        ),
        isFalse,
      );
    });

    test('搜索清单判定：旧手抄 9 展开夹具必红', () {
      expect(
        searchViewDerivedFromSettingType(
          'final _settings = [for (final type in SettingType.values) '
          'if (type != .webdavSetting && type != .about) ...type.settings];',
        ),
        isTrue,
      );
      expect(
        searchViewDerivedFromSettingType(
          'final _settings = [...styleSettings, ...playSettings];',
        ),
        isFalse,
      );
      expect(searchViewDerivedFromSettingType(''), isFalse);
    });

    test('dyn key 判定：坏夹具含 dynamicBadgeMode 必红', () {
      expect(
        containsSettingKeyRef(
          'setKey: SettingBoxKey.hideTopBar,',
          'dynamicBadgeMode',
        ),
        isFalse,
      );
      expect(
        containsSettingKeyRef(
          'setKey: SettingBoxKey.dynamicBadgeMode,',
          'dynamicBadgeMode',
        ),
        isTrue,
      );
      expect(
        containsSettingKeyRef(
          'SettingBoxKey.dynamicBadgeModeExtra',
          'dynamicBadgeMode',
        ),
        isFalse,
        reason: '词边界不得把动态标记的派生 key 误判为同一 key',
      );
    });
  });
}
