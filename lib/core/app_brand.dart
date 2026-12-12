import 'dart:ui' show PlatformDispatcher;

// ignore: unnecessary_import
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'brand_strings.dart';
import 'design_tokens.dart';
import 'i18n.dart';

// Web 保留通用字体入口，原生端由 Flutter 按平台选择系统字体。
const String _cnFontFamily = 'sans-serif';
const String? _platformFontFamily = kIsWeb ? _cnFontFamily : null;
const List<String> _cnFontFallback = [
  'PingFang SC',
  'HarmonyOS Sans SC',
  'MiSans',
  'Hiragino Sans GB',
  'Noto Sans SC',
  'Noto Sans CJK SC',
  'Source Han Sans SC',
  'Microsoft YaHei',
  'WenQuanYi Micro Hei',
  'DejaVu Sans',
  'DroidSansFallbackFull',
];

enum BrandStyle {
  defaultBrand,
  re0,
  genshin,
  starRail,
  wuthering,
  zzz,
  yanyun,
  botw,
  liquidGlass,
}

class AppBrand {
  final BrandStyle style;
  final String name;
  final ThemeData _baseTheme;
  final ThemeData? darkTheme;
  final String? backgroundAsset;
  final Color? _backgroundOverlay;
  final double backgroundOverlayOpacity;

  const AppBrand({
    required this.style,
    required this.name,
    required ThemeData theme,
    this.darkTheme,
    this.backgroundAsset,
    Color? backgroundOverlay,
    this.backgroundOverlayOpacity = 0.7,
  }) : _baseTheme = theme,
       _backgroundOverlay = backgroundOverlay;

  // 仅提供深色变体的品牌跟随系统，其余品牌保留各自的固定明暗。
  ThemeData get theme {
    final dark = darkTheme;
    if (dark != null &&
        PlatformDispatcher.instance.platformBrightness == Brightness.dark) {
      return dark;
    }
    return _baseTheme;
  }

  Color get backgroundOverlay {
    final active = theme;
    if (identical(active, darkTheme)) return active.scaffoldBackgroundColor;
    return _backgroundOverlay ?? active.scaffoldBackgroundColor;
  }

  String get id => style.name;

  /// 主题文案按当前 locale 分发：zh 走中文常量，en 走英文变体骨架
  /// （brand_strings_en/）。getter 签名不变，消费端（brand.strings）零改动。
  BrandStrings get strings => BrandStrings.forLocale(style, I18n.current);

  /// Localized display name for settings, profile and other user-facing UI.
  /// Keep the stable [name] field for storage and diagnostics; never render it
  /// directly when the interface language may be English.
  String get localizedName => switch (style) {
    BrandStyle.defaultBrand => I18n.tr('theme.style.default.name'),
    BrandStyle.re0 => I18n.tr('theme.style.re0.name'),
    BrandStyle.genshin => I18n.tr('theme.style.genshin.name'),
    BrandStyle.starRail => I18n.tr('theme.style.star_rail.name'),
    BrandStyle.wuthering => I18n.tr('theme.style.wuthering.name'),
    BrandStyle.zzz => I18n.tr('theme.style.zzz.name'),
    BrandStyle.yanyun => I18n.tr('theme.style.yanyun.name'),
    BrandStyle.botw => I18n.tr('theme.style.botw.name'),
    BrandStyle.liquidGlass => I18n.tr('theme.style.liquid_glass.name'),
  };
}

TextTheme _textTheme({
  required Color bodyColor,
  required Color mutedColor,
  required Color headingColor,
}) {
  TextStyle style(
    double size,
    Color color, {
    double height = 1.3,
    double letterSpacing = 0,
    FontWeight weight = DesignTokens.fontWeightRegular,
  }) {
    return TextStyle(
      fontFamily: _platformFontFamily,
      fontFamilyFallback: _cnFontFallback,
      fontSize: size,
      height: height,
      fontWeight: weight,
      letterSpacing: letterSpacing,
      color: color,
    );
  }

  TextStyle heading(double size, double height, double spacing) => style(
    size,
    headingColor,
    height: height,
    letterSpacing: spacing,
    weight: DesignTokens.fontWeightSemibold,
  );

  return TextTheme(
    displayLarge: heading(38, 1.22, -0.3),
    displayMedium: heading(32, 1.22, -0.3),
    displaySmall: heading(30, 1.22, -0.4),
    headlineLarge: heading(27, 1.22, -0.3),
    headlineMedium: heading(24, 1.25, -0.4),
    headlineSmall: heading(20, 1.3, -0.3),
    titleLarge: heading(19, 1.3, -0.2),
    titleMedium: style(
      15.5,
      headingColor,
      height: 1.35,
      letterSpacing: -0.1,
      weight: DesignTokens.fontWeightMedium,
    ),
    titleSmall: style(
      14,
      headingColor,
      height: 1.35,
      weight: DesignTokens.fontWeightMedium,
    ),
    bodyLarge: style(15.5, bodyColor, height: 1.5),
    bodyMedium: style(14.5, bodyColor, height: 1.46),
    bodySmall: style(12.5, mutedColor, height: 1.4, letterSpacing: 0.15),
    labelLarge: style(
      14,
      bodyColor,
      letterSpacing: 0.1,
      weight: DesignTokens.fontWeightMedium,
    ),
    labelMedium: style(12.5, bodyColor),
    labelSmall: style(11.5, mutedColor, letterSpacing: 0.15),
  );
}

double _contrastRatio(Color a, Color b) {
  final aLum = a.computeLuminance();
  final bLum = b.computeLuminance();
  final lighter = aLum > bLum ? aLum : bLum;
  final darker = aLum > bLum ? bLum : aLum;
  return (lighter + 0.05) / (darker + 0.05);
}

Color _highContrastForeground(Color background, Color preferred) {
  if (_contrastRatio(background, preferred) >= 4.5) return preferred;
  final blackContrast = _contrastRatio(background, const Color(0xFF111827));
  final whiteContrast = _contrastRatio(background, Colors.white);
  if (blackContrast < 4.5 && whiteContrast < 4.5) return Colors.black;
  return blackContrast >= whiteContrast
      ? const Color(0xFF111827)
      : Colors.white;
}

Color _buttonActionBackground(Color primary, {required bool isDark}) {
  final preferredForeground = isDark ? const Color(0xFF111827) : Colors.white;
  if (_contrastRatio(primary, preferredForeground) >= 4.5) return primary;

  final target = isDark ? Colors.white : const Color(0xFF111827);
  for (final amount in const <double>[0.08, 0.14, 0.20, 0.26, 0.32, 0.38]) {
    final candidate = Color.lerp(primary, target, amount)!;
    if (_contrastRatio(candidate, preferredForeground) >= 4.5) {
      return candidate;
    }
  }
  return Color.lerp(primary, target, isDark ? 0.42 : 0.44)!;
}

/// 默认主题与液态玻璃主题共用较宽松的触控尺寸和半透明底导航。
class _SharedFeel {
  final double controlRadius;
  final double buttonMinHeight;
  final double inputVerticalPadding;
  final double navBarAlphaLight;
  final double dividerAlphaLight;
  final double dividerAlphaDark;

  const _SharedFeel({
    this.controlRadius = DesignTokens.radiusControl,
    this.buttonMinHeight = 38,
    this.inputVerticalPadding = 9,
    this.navBarAlphaLight = 0.96,
    this.dividerAlphaLight = 0.64,
    this.dividerAlphaDark = 0.52,
  });

  /// iOS 档：更大圆角、更宽松控件内边距、更柔和分隔、
  /// 半透明底导航（毛玻璃模糊由 [AppSurfaceStyle.ios.navBarBlurSigma] 驱动）。
  static const _SharedFeel ios = _SharedFeel(
    controlRadius: DesignTokens.radiusControlIos,
    buttonMinHeight: DesignTokens.buttonIosMinHeight,
    inputVerticalPadding: DesignTokens.inputIosVerticalPadding,
    navBarAlphaLight: DesignTokens.navBarIosBackgroundAlpha,
    dividerAlphaLight: DesignTokens.dividerIosAlpha,
    dividerAlphaDark: DesignTokens.dividerIosDarkAlpha,
  );
}

ThemeData _withSharedControls(
  ThemeData theme, {
  _SharedFeel feel = const _SharedFeel(),
}) {
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  final surface = cs.surface;
  final primaryForeground = _highContrastForeground(cs.primary, cs.onPrimary);
  final actionBackground = _buttonActionBackground(cs.primary, isDark: isDark);
  final actionForeground = _highContrastForeground(
    actionBackground,
    isDark ? const Color(0xFF111827) : Colors.white,
  );
  const surfaceTint = Colors.transparent;
  final surfaceStyle = theme.extension<AppSurfaceStyle>();
  final isLiquidGlass = !isDark && surfaceStyle == AppSurfaceStyle.liquidGlass;
  final hasSurfaceStyle = surfaceStyle != null;
  final isDefault =
      surfaceStyle == AppSurfaceStyle.ios ||
      surfaceStyle == AppSurfaceStyle.obsidian;
  final outlineVariant = surfaceStyle == AppSurfaceStyle.ios
      ? DesignTokens.paperHairline
      : cs.outlineVariant;
  final outline = isDefault
      ? outlineVariant
      : outlineVariant.withValues(alpha: isDark ? 0.12 : 0.14);
  final hairline = BorderSide(color: outline, width: 0.6);
  final fill = cs.surfaceContainerLow;
  final fillForeground = _highContrastForeground(fill, cs.onSurfaceVariant);
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
  );
  final sheetShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(
      top: Radius.circular(
        surfaceStyle?.sheetTopRadius ?? DesignTokens.sheetIosTopRadius,
      ),
    ),
    side: hairline,
  );
  final snackBarBackground = isDark
      ? const Color(0xFF2C2C30)
      : const Color(0xFF2C2825);
  final dialogShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(DesignTokens.dialogIosRadius),
    side: isDark && !isDefault
        ? BorderSide(
            color: cs.outlineVariant.withValues(alpha: 0.34),
            width: 0.5,
          )
        : hairline,
  );
  final appBarForeground = theme.appBarTheme.foregroundColor ?? cs.onSurface;
  final appBarTitleText = (theme.textTheme.titleMedium ?? const TextStyle())
      .copyWith(
        color: appBarForeground,
        fontSize: DesignTokens.fontSizeMd,
        fontWeight: DesignTokens.fontWeightSemibold,
        height: 1.25,
        letterSpacing: -0.2,
      );
  final appBarToolbarText = (theme.textTheme.bodyMedium ?? const TextStyle())
      .copyWith(
        color: appBarForeground,
        fontWeight: DesignTokens.fontWeightRegular,
        letterSpacing: 0,
      );

  final body = theme.textTheme.bodyMedium?.copyWith(color: cs.onSurface);
  final bodyMuted = theme.textTheme.bodySmall?.copyWith(
    color: surfaceStyle == AppSurfaceStyle.ios
        ? DesignTokens.paperTextMuted
        : cs.onSurfaceVariant,
  );
  final label = theme.textTheme.labelLarge;
  final secondaryControlText = theme.textTheme.bodySmall?.copyWith(
    fontSize: 14,
    height: 1.2,
    fontWeight: DesignTokens.fontWeightRegular,
    color: cs.onSurface,
  );
  final secondaryLabelText = theme.textTheme.labelSmall?.copyWith(
    fontSize: 12.5,
    height: 1.16,
    fontWeight: DesignTokens.fontWeightRegular,
  );
  final selectedControlBackground = Color.alphaBlend(
    cs.primary.withValues(alpha: isDark ? 0.18 : 0.10),
    surface,
  );
  final selectedControlForeground = _highContrastForeground(
    selectedControlBackground,
    cs.onSurface,
  );
  final selectedTabBackground = Color.alphaBlend(
    cs.primary.withValues(alpha: isDark ? 0.16 : 0.09),
    surface,
  );
  final selectedTabForeground = _highContrastForeground(
    selectedTabBackground,
    cs.primary,
  );
  final selectedNavigationBackground = Color.alphaBlend(
    cs.primary.withValues(alpha: isDark ? 0.18 : 0.10),
    surface,
  );
  final selectedNavigationForeground = _highContrastForeground(
    selectedNavigationBackground,
    cs.primary,
  );
  OutlineInputBorder fieldBorder(Color color, {double width = 0.6}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  final isBotw =
      isDark &&
      theme.cardTheme.shape is RoundedRectangleBorder &&
      (theme.cardTheme.shape! as RoundedRectangleBorder).borderRadius ==
          BorderRadius.circular(4);
  final menuRadius = isBotw ? 8.0 : feel.controlRadius;
  final menuSurface = isDark
      ? Color.alphaBlend(Colors.white.withValues(alpha: 0.06), surface)
      : surface;
  final menuBorderColor = isDark
      ? (isBotw
            ? cs.primary.withValues(alpha: 0.32)
            : const Color(0xFFFFFFFF).withValues(alpha: 0.14))
      : (isLiquidGlass ? const Color(0xFFDCE2EC) : outline);
  final menuShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(menuRadius),
    side: BorderSide(color: menuBorderColor, width: 0.55),
  );
  final menuShadowColor = Colors.black.withValues(alpha: isDark ? 0.32 : 0.10);
  final isPriorityTheme = isDefault || isLiquidGlass;
  final floatingLabelColor = isPriorityTheme
      ? _highContrastForeground(
          surfaceStyle?.cardFillColor != null
              ? Color.alphaBlend(
                  surfaceStyle!.cardFillColor!,
                  theme.scaffoldBackgroundColor,
                )
              : surface,
          cs.primary,
        )
      : cs.primary;

  final inputTheme = InputDecorationThemeData(
    filled: true,
    fillColor: isLiquidGlass ? Colors.white.withValues(alpha: 0.72) : fill,
    isDense: true,
    contentPadding: EdgeInsets.symmetric(
      horizontal: 12,
      vertical: feel.inputVerticalPadding,
    ),
    border: fieldBorder(outline),
    enabledBorder: fieldBorder(outline),
    disabledBorder: fieldBorder(
      outlineVariant.withValues(alpha: isDark ? 0.08 : 0.10),
    ),
    focusedBorder: fieldBorder(cs.primary, width: 1.2),
    errorBorder: fieldBorder(cs.error),
    focusedErrorBorder: fieldBorder(cs.error, width: 1.2),
    hintStyle: secondaryControlText?.copyWith(color: fillForeground),
    labelStyle: secondaryLabelText?.copyWith(color: fillForeground),
    floatingLabelStyle: secondaryLabelText?.copyWith(
      // InputDecorator applies 0.75x visual scale on floating labels; keep
      // nominal size under 12 so 2x text scaling retains >=4.5:1 AA check.
      fontSize: 11.5,
      color: floatingLabelColor,
      fontWeight: FontWeight.normal,
    ),
    prefixIconColor: WidgetStateColor.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return cs.onSurface.withValues(alpha: 0.38);
      }
      return cs.onSurfaceVariant;
    }),
    suffixIconColor: WidgetStateColor.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) {
        return cs.onSurface.withValues(alpha: 0.38);
      }
      return cs.onSurfaceVariant;
    }),
    errorStyle: secondaryLabelText?.copyWith(color: cs.error),
  );

  return theme.copyWith(
    materialTapTargetSize: MaterialTapTargetSize.padded,
    cardTheme: theme.cardTheme.copyWith(
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
    ),
    appBarTheme: theme.appBarTheme.copyWith(
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      foregroundColor: appBarForeground,
      titleTextStyle: appBarTitleText,
      toolbarTextStyle: appBarToolbarText,
      iconTheme:
          theme.appBarTheme.iconTheme?.copyWith(color: appBarForeground) ??
          IconThemeData(color: appBarForeground),
      actionsIconTheme:
          theme.appBarTheme.actionsIconTheme?.copyWith(
            color: appBarForeground,
          ) ??
          IconThemeData(color: appBarForeground),
    ),
    inputDecorationTheme: inputTheme,
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: surfaceTint,
      elevation: isDark ? 0 : 8,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.34 : 0.12),
      shape: dialogShape,
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      barrierColor: Colors.black.withValues(alpha: isDark ? 0.56 : 0.36),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      titleTextStyle: theme.textTheme.titleLarge?.copyWith(
        color: cs.onSurface,
        fontSize: 18,
        fontWeight: DesignTokens.fontWeightSemibold,
      ),
      contentTextStyle: body,
      iconColor: cs.primary,
      clipBehavior: Clip.antiAlias,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      modalBackgroundColor: surface,
      surfaceTintColor: surfaceTint,
      modalBarrierColor: Colors.black.withValues(alpha: isDark ? 0.48 : 0.32),
      elevation: 0,
      modalElevation: 4,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.22 : 0.08),
      shape: sheetShape,
      showDragHandle: true,
      dragHandleColor: outlineVariant,
      dragHandleSize: const Size(36, 4),
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 720),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: snackBarBackground,
      actionTextColor: _highContrastForeground(
        snackBarBackground,
        isDefault ? _darkPrimary : cs.primary,
      ),
      closeIconColor: Colors.white,
      contentTextStyle: theme.textTheme.bodyMedium?.copyWith(
        color: Colors.white,
      ),
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: outlineVariant.withValues(alpha: isDark ? 0.32 : 0.45),
          width: 0.45,
        ),
      ),
      behavior: SnackBarBehavior.floating,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: menuSurface,
      shape: menuShape,
      elevation: isDark ? 6 : 5,
      shadowColor: menuShadowColor,
      surfaceTintColor: surfaceTint,
      menuPadding: const EdgeInsets.symmetric(vertical: 6),
      textStyle: (secondaryControlText ?? const TextStyle()).copyWith(
        fontFamily: _platformFontFamily,
        fontFamilyFallback: _cnFontFallback,
        color: cs.onSurface,
        fontWeight: FontWeight.normal,
      ),
      labelTextStyle: WidgetStatePropertyAll(
        (secondaryControlText ?? const TextStyle()).copyWith(
          fontFamily: _platformFontFamily,
          fontFamilyFallback: _cnFontFallback,
          color: cs.onSurface,
          fontWeight: FontWeight.normal,
        ),
      ),
      iconColor: cs.onSurfaceVariant,
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      textStyle: (secondaryControlText ?? const TextStyle()).copyWith(
        fontFamily: _platformFontFamily,
        fontFamilyFallback: _cnFontFallback,
        color: cs.onSurface,
        fontWeight: FontWeight.normal,
      ),
      inputDecorationTheme: inputTheme,
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(menuSurface),
        shadowColor: WidgetStatePropertyAll(menuShadowColor),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: WidgetStatePropertyAll(isDark ? 6 : 5),
        shape: WidgetStatePropertyAll(menuShape),
        side: WidgetStatePropertyAll(
          BorderSide(color: menuBorderColor, width: 0.55),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 6),
        ),
      ),
      disabledColor: cs.onSurface.withValues(alpha: 0.38),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(menuSurface),
        shadowColor: WidgetStatePropertyAll(menuShadowColor),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: WidgetStatePropertyAll(isDark ? 6 : 5),
        shape: WidgetStatePropertyAll(menuShape),
        side: WidgetStatePropertyAll(
          BorderSide(color: menuBorderColor, width: 0.55),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 6),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: actionBackground,
        foregroundColor: actionForeground,
        disabledBackgroundColor: cs.onSurface.withValues(alpha: 0.08),
        disabledForegroundColor: cs.onSurface.withValues(alpha: 0.38),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        minimumSize: Size(0, feel.buttonMinHeight),
        overlayColor: actionForeground.withValues(alpha: 0.10),
        shape: buttonShape,
        textStyle: label,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: actionBackground,
        foregroundColor: actionForeground,
        disabledBackgroundColor: cs.onSurface.withValues(alpha: 0.08),
        disabledForegroundColor: cs.onSurface.withValues(alpha: 0.38),
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        minimumSize: Size(0, feel.buttonMinHeight),
        overlayColor: actionForeground.withValues(alpha: 0.10),
        shape: buttonShape,
        textStyle: label,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: cs.onSurface,
        elevation: 0,
        side: hairline,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        minimumSize: const Size(0, 36),
        overlayColor: cs.primary.withValues(alpha: 0.07),
        shape: buttonShape,
        textStyle: label,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: actionBackground,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        minimumSize: const Size(0, 34),
        overlayColor: actionBackground.withValues(alpha: 0.07),
        shape: buttonShape,
        textStyle: label,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) {
            return selectedControlBackground;
          }
          return fill;
        }),
        foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) {
            return cs.onSurface.withValues(alpha: 0.38);
          }
          if (states.contains(WidgetState.selected)) {
            return selectedControlForeground;
          }
          return fillForeground;
        }),
        side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
          if (states.contains(WidgetState.selected)) {
            return BorderSide(
              color: Color.alphaBlend(
                cs.primary.withValues(alpha: isDark ? 0.44 : 0.38),
                surface,
              ),
              width: 0.6,
            );
          }
          return hairline;
        }),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(feel.controlRadius),
          ),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        textStyle: WidgetStatePropertyAll(label),
        iconColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) {
            return selectedControlForeground;
          }
          return fillForeground;
        }),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(36, 36),
        padding: const EdgeInsets.all(8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(feel.controlRadius),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: fill,
      selectedColor: selectedControlBackground,
      secondarySelectedColor: selectedControlBackground,
      disabledColor: cs.onSurface.withValues(alpha: 0.08),
      deleteIconColor: cs.onSurface.withValues(alpha: 0.72),
      checkmarkColor: selectedControlForeground,
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        fontSize: 12.5,
        color: cs.onSurface,
        fontWeight: FontWeight.normal,
      ),
      secondaryLabelStyle: theme.textTheme.labelMedium?.copyWith(
        fontSize: 12.5,
        color: selectedControlForeground,
        fontWeight: DesignTokens.fontWeightMedium,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      side: hairline,
      shape: const StadiumBorder(),
      showCheckmark: false,
      iconTheme: IconThemeData(size: 18, color: cs.onSurfaceVariant),
      surfaceTintColor: surfaceTint,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.16 : 0.06),
      elevation: 0,
      pressElevation: 0,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) {
          return cs.onSurface.withValues(alpha: 0.38);
        }
        if (states.contains(WidgetState.selected)) {
          return cs.primary;
        }
        return cs.onSurfaceVariant.withValues(alpha: isDark ? 0.82 : 0.68);
      }),
      trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) {
          return cs.onSurface.withValues(alpha: 0.12);
        }
        if (states.contains(WidgetState.selected)) {
          return Color.alphaBlend(
            cs.primary.withValues(alpha: isDark ? 0.28 : 0.18),
            surface,
          );
        }
        return Color.alphaBlend(
          cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.56 : 0.72),
          surface,
        );
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) {
          return cs.primary.withValues(alpha: isDark ? 0.20 : 0.16);
        }
        return outline.withValues(alpha: isDark ? 0.70 : 0.62);
      }),
      trackOutlineWidth: const WidgetStatePropertyAll<double>(0.45),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) {
          return Colors.transparent;
        }
        return cs.primary.withValues(alpha: 0.12);
      }),
      splashRadius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 2),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) {
          return cs.onSurface.withValues(alpha: 0.12);
        }
        if (states.contains(WidgetState.selected)) {
          return cs.primary;
        }
        return Colors.transparent;
      }),
      checkColor: WidgetStatePropertyAll<Color>(primaryForeground),
      overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) {
          return Colors.transparent;
        }
        return cs.primary.withValues(alpha: 0.12);
      }),
      splashRadius: 20,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: BorderSide(color: cs.outline, width: 0.6),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) {
          return cs.onSurface.withValues(alpha: 0.12);
        }
        return cs.primary;
      }),
      overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) {
          return Colors.transparent;
        }
        return cs.primary.withValues(alpha: 0.12);
      }),
      backgroundColor: const WidgetStatePropertyAll<Color?>(Colors.transparent),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      side: BorderSide(color: cs.outline, width: 0.6),
      splashRadius: 20,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: cs.primary,
      inactiveTrackColor: cs.onSurface.withValues(alpha: 0.14),
      thumbColor: cs.primary,
      overlayColor: cs.primary.withValues(alpha: 0.12),
      valueIndicatorColor: cs.primary,
      valueIndicatorTextStyle: theme.textTheme.bodySmall?.copyWith(
        color: primaryForeground,
        fontWeight: FontWeight.normal,
      ),
      trackHeight: 4,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: cs.primary,
      linearTrackColor: cs.primary.withValues(alpha: 0.16),
      circularTrackColor: cs.primary.withValues(alpha: 0.16),
    ),
    dividerTheme: DividerThemeData(
      color: outlineVariant.withValues(
        alpha: isDark ? feel.dividerAlphaDark : feel.dividerAlphaLight,
      ),
      thickness: 0.5,
      space: 1,
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      iconColor: cs.primary,
      textColor: cs.onSurface,
      titleTextStyle: theme.textTheme.bodyLarge,
      subtitleTextStyle: bodyMuted,
      tileColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicator: BoxDecoration(
        color: selectedTabBackground,
        borderRadius: BorderRadius.circular(999),
      ),
      labelColor: selectedTabForeground,
      unselectedLabelColor: cs.onSurfaceVariant,
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        fontSize: 14.5,
        fontWeight: DesignTokens.fontWeightSemibold,
      ),
      unselectedLabelStyle: theme.textTheme.labelMedium?.copyWith(
        fontSize: 14.5,
        fontWeight: DesignTokens.fontWeightRegular,
      ),
      overlayColor: WidgetStatePropertyAll(cs.primary.withValues(alpha: 0.08)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 62,
      elevation: 0,
      // 暗色主题保持既有 0.92；亮色走档位（默认主题 iOS 档 0.72）。
      backgroundColor: surface.withValues(
        alpha: isDark ? 0.92 : feel.navBarAlphaLight,
      ),
      indicatorColor: selectedNavigationBackground,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>((states) {
        final selected = states.contains(WidgetState.selected);
        return theme.textTheme.labelSmall?.copyWith(
          fontSize: DesignTokens.fontSizeBottomNavLabel,
          color: selected ? selectedNavigationForeground : cs.onSurfaceVariant,
          fontWeight: DesignTokens.fontWeightRegular,
          letterSpacing: 0,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? selectedNavigationForeground : cs.onSurfaceVariant,
          size: 24,
        );
      }),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      elevation: 0,
      useIndicator: true,
      indicatorColor: selectedNavigationBackground,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      selectedIconTheme: IconThemeData(
        color: selectedNavigationForeground,
        size: 22,
      ),
      unselectedIconTheme: IconThemeData(color: cs.onSurfaceVariant, size: 22),
      selectedLabelTextStyle: theme.textTheme.labelMedium?.copyWith(
        color: selectedNavigationForeground,
        fontWeight: DesignTokens.fontWeightRegular,
        letterSpacing: 0,
      ),
      unselectedLabelTextStyle: theme.textTheme.labelMedium?.copyWith(
        color: cs.onSurfaceVariant,
        fontWeight: DesignTokens.fontWeightRegular,
        letterSpacing: 0,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: actionBackground,
      foregroundColor: actionForeground,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      extendedTextStyle: label,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: surface,
      surfaceTintColor: surfaceTint,
      elevation: 0,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.32 : 0.12),
      shape: dialogShape,
      headerBackgroundColor: actionBackground,
      headerForegroundColor: actionForeground,
      headerHeadlineStyle: theme.textTheme.headlineSmall?.copyWith(
        color: actionForeground,
      ),
      headerHelpStyle: bodyMuted?.copyWith(color: actionForeground),
      weekdayStyle: theme.textTheme.bodySmall?.copyWith(
        color: cs.onSurfaceVariant,
        fontWeight: FontWeight.normal,
      ),
      dayStyle: theme.textTheme.bodySmall?.copyWith(color: cs.onSurface),
      dayForegroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) {
          return cs.onSurface.withValues(alpha: 0.24);
        }
        if (states.contains(WidgetState.selected)) {
          return actionForeground;
        }
        return cs.onSurface;
      }),
      dayBackgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) {
          return actionBackground;
        }
        return Colors.transparent;
      }),
      dayOverlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) {
          return cs.primary.withValues(alpha: 0.15);
        }
        return cs.primary.withValues(alpha: 0.08);
      }),
      dayShape: const WidgetStatePropertyAll<OutlinedBorder?>(CircleBorder()),
      todayForegroundColor: WidgetStatePropertyAll<Color?>(
        _highContrastForeground(
          Color.alphaBlend(cs.primary.withValues(alpha: 0.12), surface),
          cs.primary,
        ),
      ),
      todayBackgroundColor: WidgetStatePropertyAll<Color?>(
        cs.primary.withValues(alpha: 0.12),
      ),
      todayBorder: BorderSide(color: cs.primary, width: 0.45),
      yearStyle: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurface),
      yearForegroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) {
          return actionForeground;
        }
        return cs.onSurface;
      }),
      yearBackgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) {
          return actionBackground;
        }
        return Colors.transparent;
      }),
      yearOverlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
        return cs.primary.withValues(alpha: 0.08);
      }),
      yearShape: const WidgetStatePropertyAll<OutlinedBorder?>(CircleBorder()),
      rangePickerBackgroundColor: surface,
      rangePickerSurfaceTintColor: surfaceTint,
      rangePickerShape: dialogShape,
      dividerColor: outlineVariant.withValues(alpha: 0.52),
      cancelButtonStyle: TextButton.styleFrom(
        foregroundColor: cs.onSurfaceVariant,
        textStyle: label,
      ),
      confirmButtonStyle: FilledButton.styleFrom(
        backgroundColor: actionBackground,
        foregroundColor: actionForeground,
        minimumSize: const Size(0, 38),
        shape: buttonShape,
        textStyle: label,
      ),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: surface,
      shape: dialogShape,
      elevation: 0,
      dayPeriodBorderSide: BorderSide(
        color: outline.withValues(alpha: isDark ? 0.44 : 0.36),
        width: 0.5,
      ),
      dayPeriodColor: WidgetStateColor.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return selectedControlBackground;
        }
        return fill;
      }),
      dayPeriodShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      dayPeriodTextColor: WidgetStateColor.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return selectedControlForeground;
        }
        return fillForeground;
      }),
      dialBackgroundColor: cs.surfaceContainerHighest.withValues(
        alpha: isDark ? 0.36 : 0.56,
      ),
      dialHandColor: cs.primary,
      dialTextColor: WidgetStateColor.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return primaryForeground;
        }
        return cs.onSurface;
      }),
      hourMinuteColor: WidgetStateColor.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return selectedControlBackground;
        }
        return fill;
      }),
      hourMinuteShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      hourMinuteTextColor: WidgetStateColor.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return selectedControlForeground;
        }
        return cs.onSurface;
      }),
      helpTextStyle: theme.textTheme.bodyMedium?.copyWith(
        color: cs.onSurfaceVariant,
        fontWeight: FontWeight.normal,
      ),
      confirmButtonStyle: FilledButton.styleFrom(
        backgroundColor: actionBackground,
        foregroundColor: actionForeground,
        minimumSize: const Size(0, 38),
        shape: buttonShape,
        textStyle: label,
      ),
      cancelButtonStyle: TextButton.styleFrom(
        foregroundColor: cs.onSurfaceVariant,
        textStyle: label,
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStatePropertyAll<double>(isDark ? 6 : 5),
      radius: const Radius.circular(999),
      thumbVisibility: const WidgetStatePropertyAll<bool>(false),
      thumbColor: WidgetStatePropertyAll<Color?>(
        cs.onSurface.withValues(alpha: isDark ? 0.36 : 0.24),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: cs.primary,
      selectionColor: cs.primary.withValues(alpha: 0.22),
      selectionHandleColor: cs.primary,
    ),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        TargetPlatform.iOS: const CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: const CupertinoPageTransitionsBuilder(),
        TargetPlatform.android: hasSurfaceStyle
            ? const CupertinoPageTransitionsBuilder()
            : const FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.fuchsia: hasSurfaceStyle
            ? const CupertinoPageTransitionsBuilder()
            : const FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: hasSurfaceStyle
            ? const CupertinoPageTransitionsBuilder()
            : const FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: hasSurfaceStyle
            ? const CupertinoPageTransitionsBuilder()
            : const FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}

ThemeData _lightTheme({
  required Color primary,
  required Color secondary,
  required Color surface,
  required Color background,
}) {
  return _surfaceTheme(
    scheme: ColorScheme.light(
      primary: primary,
      secondary: secondary,
      surface: surface,
      error: const Color(0xFFA23535),
      onSurface: DesignTokens.defaultText,
    ),
    background: background,
    muted: DesignTokens.defaultTextMuted,
    appBarForeground: const Color(0xFF1E2532),
  );
}

ThemeData _surfaceTheme({
  required ColorScheme scheme,
  required Color background,
  Color? muted,
  Color? appBarForeground,
  AppSurfaceStyle? surfaceStyle,
}) {
  final theme = ThemeData(
    useMaterial3: true,
    fontFamily: _platformFontFamily,
    fontFamilyFallback: _cnFontFallback,
    textTheme: _textTheme(
      bodyColor: scheme.onSurface,
      mutedColor: muted ?? scheme.onSurfaceVariant,
      headingColor: scheme.onSurface,
    ),
    colorScheme: scheme,
    extensions: <ThemeExtension<dynamic>>[?surfaceStyle],
    scaffoldBackgroundColor: background,
    canvasColor: surfaceStyle == null ? null : background,
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          surfaceStyle?.cardRadius ?? DesignTokens.radiusCard,
        ),
        side:
            surfaceStyle?.cardBorder?.top ??
            BorderSide(
              color: DesignTokens.defaultBorder.withValues(alpha: 0.72),
              width: 0.55,
            ),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      foregroundColor: appBarForeground ?? scheme.onSurface,
    ),
  );
  return _withSharedControls(
    theme,
    feel: surfaceStyle == null ? const _SharedFeel() : _SharedFeel.ios,
  );
}

ThemeData _darkTheme({
  required Color primary,
  required Color secondary,
  required Color surface,
  required Color background,
  Color error = const Color(0xFFFF6961),
}) {
  final surfaceContainerLowest = Color.alphaBlend(
    Colors.black.withValues(alpha: 0.24),
    surface,
  );
  final surfaceContainerLow = Color.alphaBlend(
    Colors.white.withValues(alpha: 0.03),
    surface,
  );
  final surfaceContainer = Color.alphaBlend(
    Colors.white.withValues(alpha: 0.05),
    surface,
  );
  final surfaceContainerHigh = Color.alphaBlend(
    Colors.white.withValues(alpha: 0.08),
    surface,
  );
  final surfaceContainerHighest = Color.alphaBlend(
    Colors.white.withValues(alpha: 0.12),
    surface,
  );
  const outline = Color(0xFF3E485B);
  final primaryContainer = Color.alphaBlend(
    primary.withValues(alpha: 0.22),
    surface,
  );
  final onPrimaryContainer = _highContrastForeground(
    primaryContainer,
    const Color(0xFFF3F6FA),
  );

  final theme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: _platformFontFamily,
    fontFamilyFallback: _cnFontFallback,
    textTheme: _textTheme(
      bodyColor: const Color(0xFFF3F6FA),
      mutedColor: const Color(0xFF9CA8BC),
      headingColor: const Color(0xFFFFFFFF),
    ),
    colorScheme: ColorScheme.dark(
      primary: primary,
      primaryContainer: primaryContainer,
      onPrimaryContainer: onPrimaryContainer,
      secondary: secondary,
      surface: surface,
      surfaceContainerLowest: surfaceContainerLowest,
      surfaceContainerLow: surfaceContainerLow,
      surfaceContainer: surfaceContainer,
      surfaceContainerHigh: surfaceContainerHigh,
      surfaceContainerHighest: surfaceContainerHighest,
      outline: outline,
      error: error,
    ),
    scaffoldBackgroundColor: background,
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusCard),
        side: BorderSide(
          color: Colors.white.withValues(alpha: 0.12),
          width: 0.5,
        ),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      foregroundColor: Colors.white,
    ),
  );
  return _withSharedControls(theme);
}

final _re0Theme = _withSharedControls(
  ThemeData(
    useMaterial3: true,
    fontFamily: _platformFontFamily,
    fontFamilyFallback: _cnFontFallback,
    textTheme: _textTheme(
      bodyColor: const Color(0xFF243244),
      mutedColor: const Color(0xFF6F7C8F),
      headingColor: const Color(0xFF1C2D46),
    ),
    colorScheme: const ColorScheme.light(
      primary: Color(0xFF4682B4),
      secondary: Color(0xFFE6E6FA),
      surface: Color(0xFFFDFDFD),
      error: Color(0xFFA23535),
    ),
    scaffoldBackgroundColor: const Color(0xFFFDFDFD),
    cardTheme: CardThemeData(
      color: Colors.white.withValues(alpha: 0.9),
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusCard),
        side: BorderSide(
          color: const Color(0xFF4682B4).withValues(alpha: 0.14),
          width: 0.55,
        ),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
    ),
  ),
);

final _genshinTheme = _lightTheme(
  primary: const Color(0xFF2E8B57),
  secondary: const Color(0xFFC5892F),
  surface: const Color(0xFFFFFFFF),
  background: const Color(0xFFF8F9F0),
);

final _starRailTheme = _darkTheme(
  primary: const Color(0xFF7EA2FF),
  secondary: const Color(0xFFD0A43A),
  surface: const Color(0xFF161C30),
  background: const Color(0xFF080B16),
);

final _wutheringTheme = _lightTheme(
  primary: const Color(0xFF1B8C8F),
  secondary: const Color(0xFFE6A73A),
  surface: const Color(0xFFFFFFFF),
  background: const Color(0xFFF0F7F6),
);

final _zzzTheme = _darkTheme(
  primary: const Color(0xFFE6C229),
  secondary: const Color(0xFFFF6B35),
  surface: const Color(0xFF181818),
  background: const Color(0xFF0D0D0D),
);

final _yanyunTheme = _lightTheme(
  primary: const Color(0xFF7D4E2D),
  secondary: const Color(0xFFB86F32),
  surface: const Color(0xFFFFFCF6),
  background: const Color(0xFFF5F0E8),
);

final _botwTheme = _withSharedControls(
  ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: _platformFontFamily,
    fontFamilyFallback: _cnFontFallback,
    scaffoldBackgroundColor: const Color(0xFF121212),
    colorScheme: const ColorScheme.dark(
      primary: Color(0xFF00D2FF),
      secondary: Color(0xFFFF9600),
      surface: Color(0xFF2A2A2A),
      surfaceContainerLowest: Color(0xFF1F1F1F),
      surfaceContainerLow: Color(0xFF2E2E2E),
      surfaceContainer: Color(0xFF323232),
      surfaceContainerHigh: Color(0xFF3B3B3B),
      surfaceContainerHighest: Color(0xFF444444),
      outline: Color(0xFF474E57),
      error: Color(0xFFFF6961),
    ),
    textTheme: _textTheme(
      bodyColor: Colors.white70,
      mutedColor: Colors.white54,
      headingColor: const Color(0xFF7DEBFF),
    ),
    cardTheme: CardThemeData(
      color: const Color(0xFF2A2A2A).withValues(alpha: 0.8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: const BorderSide(color: Color(0xFF00D2FF), width: 0.5),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      foregroundColor: Colors.white,
    ),
  ),
);

// 默认品牌保留多仪蓝。深色下提亮蓝色，保证文字在黑曜卡面上可读。
const _darkPrimary = Color(0xFF69AFFF);

ThemeData _defaultTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final canvas = dark ? const Color(0xFF151517) : const Color(0xFFF7F6F3);
  final surfaceStyle = dark ? AppSurfaceStyle.obsidian : AppSurfaceStyle.ios;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: dark ? _darkPrimary : DesignTokens.defaultPrimary,
    onPrimary: dark ? const Color(0xFF111827) : Colors.white,
    primaryContainer: dark
        ? const Color(0xFF153A65)
        : DesignTokens.defaultPrimarySoft,
    onPrimaryContainer: dark
        ? const Color(0xFFD6E8FF)
        : DesignTokens.defaultPrimaryPressed,
    secondary: dark ? const Color(0xFF79D6C8) : DesignTokens.defaultAccent,
    onSecondary: const Color(0xFF111827),
    surface: surfaceStyle.cardFillColor!,
    surfaceContainerLowest: dark ? const Color(0xFF0F0F11) : canvas,
    surfaceContainerLow: dark
        ? const Color(0xFF1C1C1F)
        : const Color(0xFFF3F1EC),
    surfaceContainer: dark ? const Color(0xFF242428) : const Color(0xFFF1EFEA),
    surfaceContainerHigh: dark
        ? const Color(0xFF2C2C32)
        : const Color(0xFFEFEDE8),
    // 未登录标签在白卡上以 50% 叠加此色，文字为 65% 的正文色。
    surfaceContainerHighest: dark
        ? const Color(0xFF34343A)
        : const Color(0xFFECE9E3),
    // 时轴与单位提示按 72% 不透明度叠色，必须从完整墨色开始。
    // 原生卡片皮肤也以这两个文字色和不透明黑色计算发布色板。
    onSurface: dark ? const Color(0xFFF5F1EB) : DesignTokens.defaultText,
    onSurfaceVariant: dark ? const Color(0xFFA7A39E) : DesignTokens.defaultText,
    outline: dark ? const Color(0xFF7A7670) : const Color(0xFF9E9A92),
    outlineVariant: dark ? const Color(0xFF333336) : Colors.black,
    error: dark ? const Color(0xFFFF6961) : const Color(0xFFB33939),
    onError: dark ? const Color(0xFF111827) : Colors.white,
  );
  return _surfaceTheme(
    scheme: scheme,
    background: canvas,
    muted: dark ? null : DesignTokens.paperTextMuted,
    surfaceStyle: surfaceStyle,
  );
}

/// 液态玻璃主题：浅色 iOS 基底（iOS 蓝），玻璃质感卡片。
///
/// 卡片走"半透明白填充 + 白高光描边"伪玻璃（由 AppSurfaceStyle.liquidGlass
/// 驱动，列表内不做逐卡 BackdropFilter）；底部导航启用真模糊。无背景图，
/// overlay 为浅色近白纯色。控件层复用 iOS 档（_SharedFeel.ios）。
final _liquidGlassTheme = _withSharedControls(
  ThemeData(
    useMaterial3: true,
    fontFamily: _platformFontFamily,
    fontFamilyFallback: _cnFontFallback,
    textTheme: _textTheme(
      bodyColor: const Color(0xFF17233B),
      mutedColor: const Color(0xFF5B6B82),
      headingColor: const Color(0xFF101B2D),
    ),
    colorScheme: const ColorScheme.light(
      // iOS 蓝系（#0A84FF 同色相深阶）：保证按钮前景对 surface 对比 ≥4.5。
      primary: Color(0xFF0A6CDB),
      secondary: Color(0xFF5AC8FA),
      surface: Color(0xFFF7F9FC),
      error: Color(0xFFC64747),
      onSurface: Color(0xFF17233B),
    ),
    extensions: <ThemeExtension<dynamic>>[AppSurfaceStyle.liquidGlass],
    scaffoldBackgroundColor: const Color(0xFFE9EEF6),
    cardTheme: CardThemeData(
      // 白玻璃填充：与 AppSurfaceCard / AppMetricCard 共用同一档
      // （DesignTokens.glassFillLightAlpha），保证三类卡面质感一致。
      color: Colors.white.withValues(alpha: DesignTokens.glassFillLightAlpha),
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      shadowColor: Colors.transparent,
      // 白高光描边与 AppSurfaceStyle.liquidGlass.cardBorder 同源
      // （Colors.white@glassHighlightAlpha、0.55），三类卡面同屏同质感。
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(
          Radius.circular(DesignTokens.radiusCardIos),
        ),
        side: BorderSide(
          color: Colors.white.withValues(
            alpha: DesignTokens.glassHighlightAlpha,
          ),
          width: 0.55,
        ),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      foregroundColor: Color(0xFF101B2D),
    ),
  ),
  feel: _SharedFeel.ios,
);

class AppBrands {
  static final defaultBrand = AppBrand(
    style: BrandStyle.defaultBrand,
    name: '多仪',
    theme: _defaultTheme(Brightness.light),
    darkTheme: _defaultTheme(Brightness.dark),
    // 浅色卡片皮肤以原生小组件发布时的背景色为混色基底。
    backgroundOverlay: DesignTokens.defaultPageBackground,
    backgroundOverlayOpacity: 1.0,
  );
  static final re0 = AppBrand(
    style: BrandStyle.re0,
    name: '从零开始',
    theme: _re0Theme,
    backgroundAsset: 'assets/backgrounds/re0.png',
    backgroundOverlay: const Color(0xFFF8FBFF),
    backgroundOverlayOpacity: 0.72,
  );
  static final genshin = AppBrand(
    style: BrandStyle.genshin,
    name: '原神',
    theme: _genshinTheme,
    backgroundAsset: 'assets/backgrounds/genshin.png',
    backgroundOverlay: const Color(0xFFFFFEF6),
    backgroundOverlayOpacity: 0.70,
  );
  static final starRail = AppBrand(
    style: BrandStyle.starRail,
    name: '星穹铁道',
    theme: _starRailTheme,
    backgroundAsset: 'assets/backgrounds/star_rail.png',
    backgroundOverlay: const Color(0xFF060A18),
    backgroundOverlayOpacity: 0.70,
  );
  static final wuthering = AppBrand(
    style: BrandStyle.wuthering,
    name: '鸣潮',
    theme: _wutheringTheme,
    backgroundAsset: 'assets/backgrounds/wuthering.png',
    backgroundOverlay: const Color(0xFFF7FCFB),
    backgroundOverlayOpacity: 0.68,
  );
  static final zzz = AppBrand(
    style: BrandStyle.zzz,
    name: '绝区零',
    theme: _zzzTheme,
    backgroundAsset: 'assets/backgrounds/zzz.png',
    backgroundOverlay: const Color(0xFF090909),
    backgroundOverlayOpacity: 0.70,
  );
  static final yanyun = AppBrand(
    style: BrandStyle.yanyun,
    name: '燕云十六声',
    theme: _yanyunTheme,
    backgroundAsset: 'assets/backgrounds/yanyun.png',
    backgroundOverlay: const Color(0xFFFFFBF4),
    backgroundOverlayOpacity: 0.72,
  );
  static final botw = AppBrand(
    style: BrandStyle.botw,
    name: '希卡之石',
    theme: _botwTheme,
    backgroundAsset: 'assets/backgrounds/botw.png',
    backgroundOverlay: const Color(0xFF061417),
    backgroundOverlayOpacity: 0.68,
  );
  static final liquidGlass = AppBrand(
    style: BrandStyle.liquidGlass,
    name: '液态玻璃',
    theme: _liquidGlassTheme,
    // 无背景图主题：浅色近白 overlay 全幅铺底，衬托半透明玻璃卡片。
    backgroundOverlay: const Color(0xFFE9EEF6),
    backgroundOverlayOpacity: 1.0,
  );

  static List<AppBrand> get all => [
    defaultBrand,
    re0,
    genshin,
    starRail,
    wuthering,
    zzz,
    yanyun,
    botw,
    liquidGlass,
  ];

  static AppBrand byId(String? id) {
    return all.firstWhere((b) => b.id == id, orElse: () => defaultBrand);
  }
}
