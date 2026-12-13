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
