import 'package:piliplusplus/utils/bili_colors.dart';
import 'package:flex_seed_scheme/flex_seed_scheme.dart';
import 'package:material_ui/material_ui.dart'
    show ThemeData, Color, ColorScheme, Brightness, Colors;

extension ThemeDataExt on ThemeData {
  bool get isLight => brightness.isLight;

  bool get isDark => brightness.isDark;

  /// 动态页「嵌套块」底色（转发原文、活动卡、音乐卡、附加内容）。
  ///
  /// 早先这些块写的是 `dividerColor.withValues(alpha: 0.08)`：`dividerColor` 是
  /// **分割线**颜色（M3 下 = `colorScheme.outline`，一个很亮的灰），拿它当背景色
  /// 叠在页面上，结果同一屏里出现三种互不相干的灰——页面底（surface）、嵌套块
  /// （outline 8%）、条目分隔带（outline 5%）——看起来像「灰色条状不一致」。
  /// 语义正确的 token 是 M3 的容器系：`surfaceContainerLow` 与 surface 同族、
  /// 只高一层，纯黑主题下也被 `pureBlackFrom` 一并派生，切换主题不会漂。
  Color get nestedBlockColor => colorScheme.surfaceContainerLow;

  /// 动态条目之间的满宽分隔带（`DynamicPanel` 收尾那条 8 dp 底边带）。
  ///
  /// **必须与页面底色可区分**：用户口径是「每条动态之间要有一条颜色不同的
  /// 分隔线」，取页面底色（`surface`）会让分隔带彻底消失，条目糊成一整片。
  /// 所以这里保留 `dividerColor` 的淡叠色（M3 下 `dividerColor = outline`），
  /// 只是降到 5% 免得成一条扎眼的亮灰条。纯黑派生下它也仍与底色可辨。
  ///
  /// 2026-12-14 曾把此值改成 `colorScheme.surface`（去掉灰带），当日回退：
  /// 视觉上没了分割，用户要求恢复。
  ///
  /// 几何：`BoxDecoration` 的 border 画在**盒子内部**，8 dp 带正好盖住下面那个
  /// `Padding(bottom: 8)`，所以条目内容到下一个条目是 8 dp（不是 16 dp）。
  Color get dynamicItemGapColor =>
      dividerColor.withValues(alpha: 0.05);
}

extension ColorSchemeExt on ColorScheme {
  Color get vipColor =>
      brightness.isLight ? BiliColors.pinkLight : BiliColors.pinkDark;

  Color get blue =>
      brightness.isLight ? BiliColors.blueLight : BiliColors.blueDark;

  Color get btnColor =>
      brightness.isLight ? BiliColors.pinkLight : const Color(0xFF8F0030);

  Color get freeColor =>
      brightness.isLight ? const Color(0xFFFF7F24) : const Color(0xFFD66011);

  bool get isLight => brightness.isLight;

  bool get isDark => brightness.isDark;
}

extension ColorExtension on Color {
  Color darken([double amount = .5]) {
    assert(amount >= 0 && amount <= 1, 'Amount must be between 0 and 1');
    return Color.lerp(this, Colors.black, amount)!;
  }

  ColorScheme asColorSchemeSeed([
    FlexSchemeVariant variant = .material,
    Brightness brightness = .light,
  ]) => SeedColorScheme.fromSeeds(
    primaryKey: this,
    variant: variant,
    brightness: brightness,
    useExpressiveOnContainerColors: false,
  );
}

extension BrightnessExt on Brightness {
  Brightness get reverse => isLight ? Brightness.dark : Brightness.light;

  bool get isLight => this == Brightness.light;

  bool get isDark => this == Brightness.dark;
}
