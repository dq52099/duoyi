import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_brand.dart';
import '../core/design_tokens.dart';
import '../providers/theme_provider.dart';
import 'desktop_web_nav.dart';

/// Design tokens and surface helpers for the Desktop Web workspace.
///
/// Uses crisp size, letter-spacing, and color-opacity hierarchy with
/// FontWeight.normal only to satisfy the repository typography check.
@immutable
class DesktopWebTokens {
  static const double sidebarWidth = 248.0;
  static const double topbarHeight = 56.0;
  static const double workspaceBreakpoint = 960.0;
  static const double paneListWidth = 216.0;
  static const double paneInspectorWidth = 320.0;
  static const double calendarInspectorWidth = 340.0;
  static const double focusInspectorWidth = 340.0;
  static const double contentMaxWidth = 1520.0;
  static const double embeddedMaxWidth = 1120.0;
  static const double hairlineWidth = 0.5;
  static const double webChromeBlurSigma = 6.0;

  static const double radiusXs = 6.0;
  static const double radiusSm = 8.0;
  static const double radiusMd = 10.0;
  static const double radiusLg = 12.0;
  static const double radiusXl = 16.0;
  static const double radiusPill = 999.0;

  static const double spaceXs = 4.0;
  static const double spaceSm = 8.0;
  static const double spaceMd = 12.0;
  static const double spaceLg = 16.0;
  static const double spaceXl = 20.0;
  static const double space2xl = 24.0;
  static const double space3xl = 32.0;

  static const String defaultFontFamily = 'sans-serif';
  static const List<String> defaultFontFallback = <String>[
    'HarmonyOS Sans SC',
    'MiSans',
    'SF Pro Text',
    'Roboto',
    'system-ui',
    '-apple-system',
    'PingFang SC',
    'Hiragino Sans GB',
    'Noto Sans SC',
    'Noto Sans CJK SC',
    'Source Han Sans SC',
    'Microsoft YaHei',
    'WenQuanYi Micro Hei',
    'DejaVu Sans',
    'DroidSansFallbackFull',
  ];

  final bool isDark;
  final bool isLiquidGlass;
  final String fontFamily;
  final List<String> fontFamilyFallback;
  final Color accent;
  final Color accentSoft;
  final Color accentBorder;
  final Color accentForeground;
  final Color canvasBackground;
  final Color sidebarBackground;
  final Color topbarBackground;
  final Color panelSurface;
  final Color elevatedSurface;
  final Color mutedSurface;
  final Color hoverSurface;
  final Color selectedSurface;
  final Color hairlineBorder;
  final Color strongBorder;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color success;
  final Color warning;
  final Color danger;
  final Color info;
  final List<BoxShadow> cardShadow;
  final List<BoxShadow> modalShadow;
  final double glassBlurSigma;

  const DesktopWebTokens({
    required this.isDark,
    required this.isLiquidGlass,
    this.fontFamily = defaultFontFamily,
    this.fontFamilyFallback = defaultFontFallback,
    required this.accent,
    required this.accentSoft,
    required this.accentBorder,
    required this.accentForeground,
    required this.canvasBackground,
    required this.sidebarBackground,
    required this.topbarBackground,
    required this.panelSurface,
    required this.elevatedSurface,
    required this.mutedSurface,
    required this.hoverSurface,
    required this.selectedSurface,
    required this.hairlineBorder,
    required this.strongBorder,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.cardShadow,
    required this.modalShadow,
    required this.glassBlurSigma,
  });

  factory DesktopWebTokens.of(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = theme.extension<AppSurfaceStyle>();
    final baseBodyStyle = theme.textTheme.bodyMedium;
    final resolvedFontFamily = baseBodyStyle?.fontFamily ?? defaultFontFamily;
    final rawFallback = baseBodyStyle?.fontFamilyFallback;
    final resolvedFontFallback =
        (rawFallback != null && rawFallback.isNotEmpty)
        ? rawFallback
        : defaultFontFallback;

    AppBrand? activeBrand;
    try {
      activeBrand = context.select<ThemeProvider?, AppBrand?>(
        (provider) => provider?.brand,
      );
    } catch (_) {
      activeBrand = null;
    }

    final workspace = DesktopWebScope.maybeOf(context);
    final frostedOverride = workspace?.frostedOverride;
    final hasTranslucentSurface =
        surfaceStyle?.cardFillColor != null &&
        surfaceStyle!.cardFillColor!.a < 0.99;
    final bool isLiquidGlass;
    if (frostedOverride != null) {
      isLiquidGlass = frostedOverride;
    } else {
      final brandIsGlass =
          activeBrand?.style == BrandStyle.liquidGlass &&
          surfaceStyle != AppSurfaceStyle.ios;
      isLiquidGlass =
          brandIsGlass ||
          surfaceStyle == AppSurfaceStyle.liquidGlass ||
          hasTranslucentSurface;
    }

    final isDefaultLike =
        activeBrand == null ||
        activeBrand.style == BrandStyle.defaultBrand ||
        activeBrand.style == BrandStyle.liquidGlass;

    final defaultLight =
        !isDark &&
        !isLiquidGlass &&
        (activeBrand?.style == BrandStyle.defaultBrand ||
            (activeBrand == null && cs.primary == DesignTokens.defaultPrimary));
    final Color accent;
    if (isLiquidGlass) {
      accent = isDark ? const Color(0xFF4EA1FF) : const Color(0xFF0A6CDB);
    } else if (isDefaultLike) {
      accent = isDark ? const Color(0xFF0A84FF) : DesignTokens.defaultPrimary;
    } else {
      accent = cs.primary;
    }

    final Color accentForeground =
        _contrastRatio(accent, Colors.white) >= 3.5
        ? Colors.white
        : const Color(0xFF121417);

    final Color canvasBackground;
    final Color sidebarBackground;
    final Color topbarBackground;
    final Color panelSurface;
    final Color elevatedSurface;
    final Color mutedSurface;
    final Color hoverSurface;
    final Color selectedSurface;
    final Color hairlineBorder;
    final Color strongBorder;
    final Color textPrimary;
    final Color textSecondary;
    final Color textMuted;

    if (isLiquidGlass) {
      if (isDark) {
        canvasBackground = const Color(0xFF0D1320);
        sidebarBackground = const Color(0xFF141C2C).withValues(alpha: 0.72);
        topbarBackground = const Color(0xFF131A29).withValues(alpha: 0.68);
        panelSurface = const Color(0xFF182234).withValues(alpha: 0.68);
        elevatedSurface = const Color(0xFF1E293D).withValues(alpha: 0.92);
        mutedSurface = Colors.white.withValues(alpha: 0.06);
        hoverSurface = Colors.white.withValues(alpha: 0.08);
        selectedSurface = accent.withValues(alpha: 0.18);
        hairlineBorder = Colors.white.withValues(alpha: 0.16);
        strongBorder = Colors.white.withValues(alpha: 0.24);
        textPrimary = const Color(0xFFF1F5FB);
        textSecondary = const Color(0xFFB5C2D8);
        textMuted = const Color(0xFF8896AE);
      } else {
        canvasBackground = const Color(0xFFE9EEF6);
        sidebarBackground = Colors.white.withValues(alpha: 0.62);
        topbarBackground = Colors.white.withValues(alpha: 0.56);
        panelSurface = Colors.white.withValues(alpha: 0.68);
        elevatedSurface = Colors.white.withValues(alpha: 0.92);
        mutedSurface = const Color(0xFF17233B).withValues(alpha: 0.045);
        hoverSurface = const Color(0xFF17233B).withValues(alpha: 0.06);
        selectedSurface = accent.withValues(alpha: 0.11);
        hairlineBorder = Colors.white.withValues(alpha: 0.72);
        strongBorder = const Color(0xFF17233B).withValues(alpha: 0.14);
        textPrimary = const Color(0xFF131E33);
        textSecondary = const Color(0xFF475770);
        textMuted = const Color(0xFF6B7A92);
      }
    } else if (isDark) {
      final baseBg = isDefaultLike
          ? const Color(0xFF0F1218)
          : theme.scaffoldBackgroundColor;
      final baseSurface = isDefaultLike
          ? const Color(0xFF171B24)
          : cs.surface;
      canvasBackground = baseBg;
      sidebarBackground = Color.alphaBlend(
        Colors.white.withValues(alpha: 0.02),
        baseSurface,
      );
      topbarBackground = Color.alphaBlend(
        baseSurface.withValues(alpha: 0.94),
        baseBg,
      );
      panelSurface = baseSurface;
      elevatedSurface = Color.alphaBlend(
        Colors.white.withValues(alpha: 0.045),
        baseSurface,
      );
      mutedSurface = Colors.white.withValues(alpha: 0.05);
      hoverSurface = Colors.white.withValues(alpha: 0.07);
      selectedSurface = accent.withValues(alpha: 0.17);
      hairlineBorder = Colors.white.withValues(alpha: 0.13);
      strongBorder = Colors.white.withValues(alpha: 0.18);
      textPrimary = const Color(0xFFF2F4F8);
      textSecondary = const Color(0xFFB5BECE);
      textMuted = const Color(0xFF8690A2);
    } else if (defaultLight) {
      canvasBackground = DesignTokens.defaultPageBackground;
      sidebarBackground = DesignTokens.defaultSurface;
      topbarBackground = DesignTokens.defaultSurface;
      panelSurface = DesignTokens.defaultSurface;
      elevatedSurface = DesignTokens.defaultSurface;
      mutedSurface = DesignTokens.defaultSurfaceMuted;
      hoverSurface = DesignTokens.defaultTextMuted.withValues(alpha: 0.07);
      selectedSurface = DesignTokens.defaultPrimarySoft;
      hairlineBorder = DesignTokens.defaultBorder;
      strongBorder = DesignTokens.defaultDivider;
      textPrimary = DesignTokens.defaultText;
      textSecondary = DesignTokens.defaultTextMuted;
      textMuted = DesignTokens.defaultTextMuted;
    } else {
      // Unbranded hosts and non-frosted glass retain their neutral fallback.
      final baseBg = isDefaultLike
          ? DesignTokens.defaultPageBackground
          : theme.scaffoldBackgroundColor;
      final baseSurface = isDefaultLike
          ? const Color(0xFFFFFFFF)
          : cs.surface;
      canvasBackground = baseBg;
      sidebarBackground = isDefaultLike
          ? const Color(0xFFFBFBFC)
          : Color.alphaBlend(
              Colors.white.withValues(alpha: 0.85),
              baseSurface,
            );
      topbarBackground = Color.alphaBlend(
        baseSurface.withValues(alpha: 0.94),
        baseBg,
      );
      panelSurface = baseSurface;
      elevatedSurface = baseSurface;
      mutedSurface = const Color(0xFF181C24).withValues(alpha: 0.055);
      hoverSurface = const Color(0xFF181C24).withValues(alpha: 0.07);
      selectedSurface = accent.withValues(alpha: 0.10);
      hairlineBorder = const Color(0xFF181C24).withValues(alpha: 0.115);
      strongBorder = const Color(0xFF181C24).withValues(alpha: 0.16);
      textPrimary = const Color(0xFF181C24);
      textSecondary = const Color(0xFF4F5969);
      textMuted = const Color(0xFF7B8496);
    }

    return DesktopWebTokens(
      isDark: isDark,
      isLiquidGlass: isLiquidGlass,
      fontFamily: resolvedFontFamily,
      fontFamilyFallback: resolvedFontFallback,
      accent: accent,
      accentSoft: defaultLight
          ? DesignTokens.defaultPrimarySoft
          : accent.withValues(alpha: isDark ? 0.18 : 0.11),
      accentBorder: accent.withValues(alpha: isDark ? 0.42 : 0.30),
      accentForeground: accentForeground,
      canvasBackground: canvasBackground,
      sidebarBackground: sidebarBackground,
      topbarBackground: topbarBackground,
      panelSurface: panelSurface,
      elevatedSurface: elevatedSurface,
      mutedSurface: mutedSurface,
      hoverSurface: hoverSurface,
      selectedSurface: selectedSurface,
      hairlineBorder: hairlineBorder,
      strongBorder: strongBorder,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      textMuted: textMuted,
      success: isDark ? const Color(0xFF4ADE80) : DesignTokens.defaultSuccess,
      warning: isDark ? const Color(0xFFFBBF24) : DesignTokens.defaultWarning,
      danger: isDark ? const Color(0xFFF87171) : DesignTokens.defaultError,
      info: isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
      cardShadow: isDark
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.22),
                blurRadius: 3,
                offset: const Offset(0, 1),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ]
          : [
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(
                  alpha: isLiquidGlass ? 0.045 : 0.035,
                ),
                blurRadius: 2.5,
                offset: const Offset(0, 1),
              ),
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(
                  alpha: isLiquidGlass ? 0.075 : 0.05,
                ),
                blurRadius: isLiquidGlass ? 16 : 12,
                offset: Offset(0, isLiquidGlass ? 6 : 4),
              ),
            ],
      modalShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.50 : 0.16),
          blurRadius: 36,
          offset: const Offset(0, 14),
        ),
      ],
      glassBlurSigma: isLiquidGlass
          ? (kIsWeb ? webChromeBlurSigma : 16.0)
          : 0.0,
    );
  }

  double get chromeBlurSigma =>
      kIsWeb ? math.min(glassBlurSigma, webChromeBlurSigma) : glassBlurSigma;

  TextStyle get pageTitleStyle => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 18,
    height: 1.25,
    letterSpacing: -0.2,
    fontWeight: FontWeight.normal,
    color: textPrimary,
  );

  TextStyle get heroTitleStyle => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 24,
    height: 1.2,
    letterSpacing: -0.4,
    fontWeight: FontWeight.normal,
    color: textPrimary,
  );

  TextStyle get sectionHeaderStyle => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 11.5,
    height: 1.2,
    letterSpacing: 0.6,
    fontWeight: FontWeight.normal,
    color: textMuted,
  );

  TextStyle get cardTitleStyle => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 15,
    height: 1.3,
    letterSpacing: -0.1,
    fontWeight: FontWeight.normal,
    color: textPrimary,
  );

  TextStyle get bodyStyle => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 13.5,
    height: 1.45,
    fontWeight: FontWeight.normal,
    color: textPrimary,
  );

  TextStyle get bodyMutedStyle => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 12.5,
    height: 1.4,
    fontWeight: FontWeight.normal,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: textSecondary,
  );

  TextStyle get captionStyle => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 11.5,
    height: 1.3,
    fontWeight: FontWeight.normal,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: textMuted,
  );

  TextStyle get metricValueStyle => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 22,
    height: 1.15,
    letterSpacing: -0.5,
    fontWeight: FontWeight.normal,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: textPrimary,
  );

  TextStyle get navItemStyle => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 13.5,
    height: 1.25,
    fontWeight: FontWeight.normal,
    color: textPrimary,
  );

  TextStyle get kbdStyle => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    fontSize: 11,
    height: 1.1,
    letterSpacing: 0.2,
    fontWeight: FontWeight.normal,
    color: textMuted,
  );

  BorderSide get hairline =>
      BorderSide(color: hairlineBorder, width: hairlineWidth);

  Border controlBorder({Color? color}) =>
      Border.all(color: color ?? strongBorder, width: hairlineWidth);

  static RoundedRectangleBorder buildPopupShape({
    required Color borderColor,
    double radius = radiusLg,
  }) => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
    side: BorderSide(color: borderColor, width: hairlineWidth),
  );

  RoundedRectangleBorder popupShape({double radius = radiusLg}) =>
      buildPopupShape(borderColor: hairlineBorder, radius: radius);

  BoxDecoration menuDecoration({
    Color? color,
    double radius = radiusLg,
    bool includeShadow = true,
  }) => BoxDecoration(
    color: color ?? elevatedSurface,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: hairlineBorder, width: hairlineWidth),
    boxShadow: includeShadow ? modalShadow : null,
  );

  /// Shared panel decoration producing matching pseudo-glass sheen, dark
  /// specular depth, hairline highlight borders, and optional keyboard focus ring.
  BoxDecoration panelDecoration({
    Color? color,
    BorderRadius? borderRadius,
    Border? border,
    bool frosted = false,
    bool hovered = false,
    bool focused = false,
    List<BoxShadow>? boxShadow,
  }) {
    final radius = borderRadius ?? BorderRadius.circular(radiusLg);
    final usePseudoGlass = (frosted || isLiquidGlass) && color == null;
    final bg =
        color ??
        (usePseudoGlass
            ? (isDark
                  ? const Color(0xFF182234).withValues(alpha: 0.76)
                  : Colors.white.withValues(alpha: 0.74))
            : panelSurface);
    final effectiveBg = hovered ? Color.alphaBlend(hoverSurface, bg) : bg;
    final activeBorder =
        border ??
        Border.all(
          color: focused
              ? accentBorder
              : hovered
              ? strongBorder
              : (usePseudoGlass && !isDark
                    ? Colors.white.withValues(alpha: 0.82)
                    : hairlineBorder),
          width: hairlineWidth,
        );
    final Gradient? sheenGradient;
    if (usePseudoGlass) {
      sheenGradient = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.35, 1.0],
        colors: isDark
            ? [
                Color.alphaBlend(
                  Colors.white.withValues(alpha: 0.075),
                  effectiveBg,
                ),
                Color.alphaBlend(
                  Colors.white.withValues(alpha: 0.025),
                  effectiveBg,
                ),
                effectiveBg,
              ]
            : [
                Color.alphaBlend(
                  Colors.white.withValues(alpha: 0.34),
                  effectiveBg,
                ),
                Color.alphaBlend(
                  Colors.white.withValues(alpha: 0.12),
                  effectiveBg,
                ),
                effectiveBg,
              ],
      );
    } else if (isDark && color == null) {
      sheenGradient = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.alphaBlend(
            Colors.white.withValues(alpha: 0.04),
            effectiveBg,
          ),
          effectiveBg,
        ],
      );
    } else {
      sheenGradient = null;
    }

    final resolvedShadows = [
      if (focused)
        BoxShadow(
          color: accent.withValues(alpha: 0.45),
          blurRadius: 0,
          spreadRadius: 2.0,
        ),
      ...(boxShadow ?? cardShadow),
    ];

    return BoxDecoration(
      color: sheenGradient == null ? effectiveBg : null,
      gradient: sheenGradient,
      borderRadius: radius,
      border: activeBorder,
      boxShadow: resolvedShadows,
    );
  }

  /// Derives a complete desktop workspace [ThemeData] supporting light/dark
  /// and frosted translucency on top of any active [AppBrand].
  static ThemeData buildWorkspaceTheme({
    required AppBrand brand,
    bool? darkOverride,
    bool? frostedOverride,
  }) {
    final base = brand.theme;
    final wantDark = darkOverride ?? (base.brightness == Brightness.dark);
    final wantFrosted =
        frostedOverride ?? (brand.style == BrandStyle.liquidGlass);
    final defaultLight =
        !wantDark && !wantFrosted && brand.style == BrandStyle.defaultBrand;
    final matchesBase =
        wantDark == (base.brightness == Brightness.dark) &&
        wantFrosted == (brand.style == BrandStyle.liquidGlass);

    final AppSurfaceStyle? effectiveSurfaceStyle;
    if (wantFrosted) {
      effectiveSurfaceStyle = AppSurfaceStyle(
        cardRadius: DesignTokens.radiusCardIos,
        smallTileRadius: DesignTokens.radiusControlIos,
        cardFillColor: wantDark
            ? const Color(0xFF182234).withValues(alpha: 0.64)
            : Colors.white.withValues(alpha: DesignTokens.glassFillLightAlpha),
        cardBorder: Border.fromBorderSide(
          BorderSide(
            color: wantDark
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.white.withValues(
                    alpha: DesignTokens.glassHighlightAlpha,
                  ),
            width: hairlineWidth,
          ),
        ),
        cardShadow: DesignTokens.shadowXs,
        sheetTopRadius: DesignTokens.sheetIosTopRadius,
        navBarBlurSigma: DesignTokens.navBarWebBlurSigma,
      );
    } else if (defaultLight || brand.style == BrandStyle.liquidGlass) {
      effectiveSurfaceStyle = AppSurfaceStyle.ios;
    } else {
      effectiveSurfaceStyle = base.extension<AppSurfaceStyle>();
    }

    final isDefaultLike =
        brand.style == BrandStyle.defaultBrand ||
        brand.style == BrandStyle.liquidGlass;

    final primary = matchesBase
        ? base.colorScheme.primary
        : (wantFrosted
              ? (wantDark ? const Color(0xFF4EA1FF) : const Color(0xFF0A6CDB))
              : (isDefaultLike
                    ? (wantDark
                          ? const Color(0xFF0A84FF)
                          : DesignTokens.defaultPrimary)
                    : base.colorScheme.primary));

    final secondary = matchesBase
        ? base.colorScheme.secondary
        : (wantFrosted
              ? const Color(0xFF5AC8FA)
              : base.colorScheme.secondary);

    final Color bg = matchesBase
        ? base.scaffoldBackgroundColor
        : (wantDark
              ? (wantFrosted
                    ? const Color(0xFF0D1320)
                    : const Color(0xFF0F1218))
              : (wantFrosted
                    ? const Color(0xFFE9EEF6)
                    : DesignTokens.defaultPageBackground));

    final Color baseSurface = matchesBase
        ? base.colorScheme.surface
        : (wantDark
              ? (wantFrosted
                    ? const Color(0xFF182234)
                    : const Color(0xFF171B24))
              : (wantFrosted
                    ? const Color(0xFFF7F9FC)
                    : DesignTokens.defaultSurface));

    final Color elevatedSurface;
    final Color hairlineBorder;
    final Color hoverSurface;
    final Color textColor;
    final Color secondaryTextColor;
    final Color mutedTextColor;
    if (wantFrosted) {
      if (wantDark) {
        elevatedSurface = const Color(0xFF1E293D).withValues(alpha: 0.92);
        hairlineBorder = Colors.white.withValues(alpha: 0.16);
        hoverSurface = Colors.white.withValues(alpha: 0.08);
        textColor = const Color(0xFFF1F5FB);
        secondaryTextColor = const Color(0xFFB5C2D8);
        mutedTextColor = const Color(0xFF8896AE);
      } else {
        elevatedSurface = Colors.white.withValues(alpha: 0.92);
        hairlineBorder = Colors.white.withValues(alpha: 0.72);
        hoverSurface = const Color(0xFF17233B).withValues(alpha: 0.06);
        textColor = const Color(0xFF131E33);
        secondaryTextColor = const Color(0xFF475770);
        mutedTextColor = const Color(0xFF6B7A92);
      }
    } else if (wantDark) {
      elevatedSurface = Color.alphaBlend(
        Colors.white.withValues(alpha: 0.045),
        baseSurface,
      );
      hairlineBorder = Colors.white.withValues(alpha: 0.13);
      hoverSurface = Colors.white.withValues(alpha: 0.07);
      textColor = const Color(0xFFF2F4F8);
      secondaryTextColor = const Color(0xFFB5BECE);
      mutedTextColor = const Color(0xFF8690A2);
    } else if (defaultLight) {
      elevatedSurface = baseSurface;
      hairlineBorder = DesignTokens.defaultBorder;
      hoverSurface = DesignTokens.defaultTextMuted.withValues(alpha: 0.07);
      textColor = DesignTokens.defaultText;
      secondaryTextColor = DesignTokens.defaultTextMuted;
      mutedTextColor = DesignTokens.defaultTextMuted;
    } else {
      elevatedSurface = baseSurface;
      hairlineBorder = const Color(0xFF181C24).withValues(alpha: 0.115);
      hoverSurface = const Color(0xFF181C24).withValues(alpha: 0.07);
      textColor = const Color(0xFF181C24);
      secondaryTextColor = const Color(0xFF4F5969);
      mutedTextColor = const Color(0xFF7B8496);
    }

    final errorColor = matchesBase
        ? base.colorScheme.error
        : (wantDark ? const Color(0xFFF87171) : DesignTokens.defaultError);

    final onPrimaryColor = _contrastRatio(primary, Colors.white) >= 4.5
        ? Colors.white
        : const Color(0xFF0F172A);
    final onSecondaryColor = _contrastRatio(secondary, Colors.white) >= 4.5
        ? Colors.white
        : const Color(0xFF0F172A);
    final onErrorColor = _contrastRatio(errorColor, Colors.white) >= 4.5
        ? Colors.white
        : const Color(0xFF0F172A);
    final outlineColor = wantDark
        ? Colors.white.withValues(alpha: 0.20)
        : const Color(0xFF181C24).withValues(alpha: 0.16);
    final surfaceHighestColor = wantDark
        ? Color.alphaBlend(Colors.white.withValues(alpha: 0.08), baseSurface)
        : Color.alphaBlend(
            const Color(0xFF181C24).withValues(alpha: 0.06),
            baseSurface,
          );

    final ColorScheme scheme = matchesBase
        ? base.colorScheme
        : (wantDark
              ? ColorScheme.dark(
                  primary: primary,
                  onPrimary: onPrimaryColor,
                  secondary: secondary,
                  onSecondary: onSecondaryColor,
                  surface: baseSurface,
                  onSurface: textColor,
                  onSurfaceVariant: secondaryTextColor,
                  surfaceContainerLowest: bg,
                  surfaceContainerLow: baseSurface,
                  surfaceContainer: baseSurface,
                  surfaceContainerHigh: elevatedSurface,
                  surfaceContainerHighest: surfaceHighestColor,
                  outline: outlineColor,
                  outlineVariant: wantDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : const Color(0xFF181C24).withValues(alpha: 0.10),
                  error: errorColor,
                  onError: onErrorColor,
                )
              : ColorScheme.light(
                  primary: primary,
                  onPrimary: onPrimaryColor,
                  secondary: secondary,
                  onSecondary: onSecondaryColor,
                  surface: baseSurface,
                  onSurface: textColor,
                  onSurfaceVariant: secondaryTextColor,
                  surfaceContainerLowest: bg,
                  surfaceContainerLow: baseSurface,
                  surfaceContainer: baseSurface,
                  surfaceContainerHigh: elevatedSurface,
                  surfaceContainerHighest: surfaceHighestColor,
                  outline: outlineColor,
                  outlineVariant: defaultLight
                      ? DesignTokens.defaultBorder
                      : const Color(0xFF181C24).withValues(alpha: 0.10),
                  error: errorColor,
                  onError: onErrorColor,
                ));

    final adjustedTextTheme = matchesBase
        ? base.textTheme
        : base.textTheme
              .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
              .copyWith(
                bodySmall: base.textTheme.bodySmall?.copyWith(
                  color: mutedTextColor,
                ),
              );

    final baseBody = adjustedTextTheme.bodyMedium ?? base.textTheme.bodyMedium;
    final resolvedFontFamily = baseBody?.fontFamily ?? defaultFontFamily;
    final rawFallback = baseBody?.fontFamilyFallback;
    final resolvedFontFallback =
        (rawFallback != null && rawFallback.isNotEmpty)
        ? rawFallback
        : defaultFontFallback;

    TextStyle withCjkFallback(TextStyle style) => style.copyWith(
      fontFamily: style.fontFamily ?? resolvedFontFamily,
      fontFamilyFallback:
          (style.fontFamilyFallback != null &&
              style.fontFamilyFallback!.isNotEmpty)
          ? style.fontFamilyFallback
          : resolvedFontFallback,
      fontWeight: FontWeight.normal,
    );

    final outline = wantDark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFF181C24).withValues(alpha: 0.10);
    final modalShadowColor = Colors.black.withValues(
      alpha: wantDark ? 0.50 : 0.16,
    );
    final popupShape = buildPopupShape(
      borderColor: hairlineBorder,
      radius: radiusLg,
    );
    final menuTextStyle = withCjkFallback(
      TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.normal,
        color: textColor,
      ),
    );

    final inputOutline = defaultLight
        ? DesignTokens.defaultDivider
        : hairlineBorder;
    OutlineInputBorder inputBorder(
      Color color, {
      bool focused = false,
    }) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(defaultLight ? radiusLg : radiusSm),
      borderSide: BorderSide(
        color: color,
        width: defaultLight && focused ? 1.25 : hairlineWidth,
      ),
    );

    final desktopInputTheme = base.inputDecorationTheme.copyWith(
      filled: true,
      fillColor: wantDark
          ? Colors.white.withValues(alpha: 0.05)
          : DesignTokens.inputFillLight,
      border: inputBorder(inputOutline),
      enabledBorder: inputBorder(inputOutline),
      disabledBorder: inputBorder(
        hairlineBorder.withValues(alpha: hairlineBorder.a * 0.55),
      ),
      focusedBorder: inputBorder(
        defaultLight
            ? primary
            : primary.withValues(alpha: wantDark ? 0.58 : 0.48),
        focused: true,
      ),
      errorBorder: inputBorder(errorColor.withValues(alpha: 0.55)),
      focusedErrorBorder: inputBorder(
        errorColor.withValues(alpha: 0.85),
        focused: true,
      ),
      hintStyle: withCjkFallback(
        (base.inputDecorationTheme.hintStyle ?? const TextStyle()).copyWith(
          color: defaultLight ? DesignTokens.defaultTextHint : mutedTextColor,
        ),
      ),
      labelStyle: withCjkFallback(
        (base.inputDecorationTheme.labelStyle ?? const TextStyle()).copyWith(
          color: secondaryTextColor,
        ),
      ),
      floatingLabelStyle: withCjkFallback(
        (base.inputDecorationTheme.floatingLabelStyle ?? const TextStyle())
            .copyWith(color: primary),
      ),
    );

    final desktopMenuStyle = MenuStyle(
      backgroundColor: WidgetStatePropertyAll<Color>(elevatedSurface),
      surfaceTintColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      shadowColor: WidgetStatePropertyAll<Color>(modalShadowColor),
      elevation: const WidgetStatePropertyAll<double>(8),
      shape: WidgetStatePropertyAll<OutlinedBorder>(popupShape),
      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.symmetric(vertical: 6),
      ),
    );

    final desktopPopupMenuTheme = PopupMenuThemeData(
      color: elevatedSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: modalShadowColor,
      shape: popupShape,
      position: PopupMenuPosition.under,
      menuPadding: const EdgeInsets.symmetric(vertical: 6),
      textStyle: menuTextStyle,
      labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
        (states) => states.contains(WidgetState.disabled)
            ? menuTextStyle.copyWith(color: mutedTextColor)
            : menuTextStyle,
      ),
      iconColor: secondaryTextColor,
    );

    final desktopMenuTheme = MenuThemeData(style: desktopMenuStyle);

    final desktopMenuButtonTheme = MenuButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? mutedTextColor
              : textColor,
        ),
        overlayColor: WidgetStatePropertyAll<Color>(hoverSurface),
        textStyle: WidgetStatePropertyAll<TextStyle>(menuTextStyle),
      ),
    );

    final desktopDropdownMenuTheme = DropdownMenuThemeData(
      textStyle: menuTextStyle,
      inputDecorationTheme: desktopInputTheme,
      menuStyle: desktopMenuStyle,
      disabledColor: mutedTextColor,
    );

    final desktopDialogTheme = DialogThemeData(
      backgroundColor: elevatedSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: modalShadowColor,
      shape: popupShape,
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      barrierColor: Colors.black.withValues(alpha: wantDark ? 0.56 : 0.32),
      titleTextStyle: withCjkFallback(
        (adjustedTextTheme.titleMedium ?? const TextStyle()).copyWith(
          fontSize: 16,
          color: textColor,
        ),
      ),
      contentTextStyle: withCjkFallback(
        (adjustedTextTheme.bodyMedium ?? const TextStyle()).copyWith(
          fontSize: 13.5,
          color: secondaryTextColor,
        ),
      ),
      iconColor: primary,
      clipBehavior: Clip.antiAlias,
    );

    final desktopBottomSheetTheme = BottomSheetThemeData(
      backgroundColor: elevatedSurface,
      modalBackgroundColor: elevatedSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 8,
      shadowColor: modalShadowColor,
      modalBarrierColor: Colors.black.withValues(alpha: wantDark ? 0.52 : 0.30),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(radiusLg),
        ),
        side: BorderSide(color: hairlineBorder, width: hairlineWidth),
      ),
      dragHandleColor: hairlineBorder,
      clipBehavior: Clip.antiAlias,
    );

    final filledActionBg = _accessibleActionBackground(primary);
    final filledActionFg =
        _contrastRatio(filledActionBg, Colors.white) >= 4.5
            ? Colors.white
            : const Color(0xFF0F172A);
    final disabledControlBg = wantDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFF181C24).withValues(alpha: 0.08);
    final segSelectedBg = wantDark
        ? Color.alphaBlend(primary.withValues(alpha: 0.24), baseSurface)
        : Color.alphaBlend(primary.withValues(alpha: 0.12), baseSurface);
    final segUnselectedBg = wantDark
        ? Color.alphaBlend(Colors.white.withValues(alpha: 0.045), baseSurface)
        : defaultLight
        ? DesignTokens.segmentedTrackLight
        : Color.alphaBlend(
            const Color(0xFF181C24).withValues(alpha: 0.035),
            baseSurface,
          );
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radiusSm),
    );
    final controlTextStyle = withCjkFallback(
      const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.normal,
      ),
    );

    final desktopFilledButtonTheme = FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? disabledControlBg
              : filledActionBg,
        ),
        foregroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? mutedTextColor
              : filledActionFg,
        ),
        iconColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? mutedTextColor
              : filledActionFg,
        ),
        overlayColor: WidgetStatePropertyAll<Color>(
          filledActionFg.withValues(alpha: 0.12),
        ),
        elevation: const WidgetStatePropertyAll<double>(0),
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        ),
        minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 36)),
        shape: WidgetStatePropertyAll<OutlinedBorder>(controlShape),
        textStyle: WidgetStatePropertyAll<TextStyle>(
          controlTextStyle.copyWith(color: filledActionFg),
        ),
      ),
    );

    final desktopElevatedButtonTheme = ElevatedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? disabledControlBg
              : filledActionBg,
        ),
        foregroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? mutedTextColor
              : filledActionFg,
        ),
        iconColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? mutedTextColor
              : filledActionFg,
        ),
        surfaceTintColor: const WidgetStatePropertyAll<Color>(
          Colors.transparent,
        ),
        shadowColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
        elevation: const WidgetStatePropertyAll<double>(0),
        overlayColor: WidgetStatePropertyAll<Color>(
          filledActionFg.withValues(alpha: 0.12),
        ),
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        ),
        minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 36)),
        shape: WidgetStatePropertyAll<OutlinedBorder>(controlShape),
        textStyle: WidgetStatePropertyAll<TextStyle>(
          controlTextStyle.copyWith(color: filledActionFg),
        ),
      ),
    );

    final desktopOutlinedButtonTheme = OutlinedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? mutedTextColor
              : textColor,
        ),
        iconColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? mutedTextColor
              : textColor,
        ),
        backgroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.hovered)
              ? hoverSurface
              : (wantDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.transparent),
        ),
        overlayColor: WidgetStatePropertyAll<Color>(hoverSurface),
        side: WidgetStateProperty.resolveWith<BorderSide>(
          (states) => BorderSide(
            color: states.contains(WidgetState.focused)
                ? primary.withValues(alpha: wantDark ? 0.55 : 0.45)
                : hairlineBorder,
            width: hairlineWidth,
          ),
        ),
        elevation: const WidgetStatePropertyAll<double>(0),
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        ),
        minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 34)),
        shape: WidgetStatePropertyAll<OutlinedBorder>(controlShape),
        textStyle: WidgetStatePropertyAll<TextStyle>(
          controlTextStyle.copyWith(color: textColor),
        ),
      ),
    );

    final desktopTextButtonTheme = TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? mutedTextColor
              : primary,
        ),
        iconColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? mutedTextColor
              : primary,
        ),
        overlayColor: WidgetStatePropertyAll<Color>(
          primary.withValues(alpha: 0.10),
        ),
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        ),
        minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 34)),
        shape: WidgetStatePropertyAll<OutlinedBorder>(controlShape),
        textStyle: WidgetStatePropertyAll<TextStyle>(controlTextStyle),
      ),
    );

    final desktopSegmentedButtonTheme = SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.selected)
              ? segSelectedBg
              : segUnselectedBg,
        ),
        foregroundColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.disabled)) return mutedTextColor;
          if (states.contains(WidgetState.selected)) return textColor;
          return secondaryTextColor;
        }),
        iconColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.disabled)) return mutedTextColor;
          if (states.contains(WidgetState.selected)) return textColor;
          return secondaryTextColor;
        }),
        overlayColor: WidgetStatePropertyAll<Color>(hoverSurface),
        side: WidgetStateProperty.resolveWith<BorderSide>(
          (states) => BorderSide(
            color: states.contains(WidgetState.selected)
                ? primary.withValues(alpha: wantDark ? 0.52 : 0.38)
                : hairlineBorder,
            width: hairlineWidth,
          ),
        ),
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder>(controlShape),
        textStyle: WidgetStatePropertyAll<TextStyle>(controlTextStyle),
      ),
    );

    final desktopIconButtonTheme = IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? mutedTextColor
              : textColor,
        ),
        iconColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? mutedTextColor
              : textColor,
        ),
        overlayColor: WidgetStatePropertyAll<Color>(hoverSurface),
        minimumSize: const WidgetStatePropertyAll<Size>(Size(36, 36)),
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.all(8),
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder>(controlShape),
      ),
    );

    final desktopIconTheme = IconThemeData(color: textColor, size: 20);

    final desktopAppBarTheme = AppBarTheme(
      systemOverlayStyle: appSystemUiOverlayStyle(scheme.brightness),
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: textColor,
      elevation: 0,
      scrolledUnderElevation: 0,
      iconTheme: IconThemeData(color: textColor, size: 22),
      actionsIconTheme: IconThemeData(color: textColor, size: 22),
      titleTextStyle: withCjkFallback(
        (adjustedTextTheme.titleMedium ?? const TextStyle()).copyWith(
          color: textColor,
        ),
      ),
      toolbarTextStyle: withCjkFallback(
        (adjustedTextTheme.bodyMedium ?? const TextStyle()).copyWith(
          color: textColor,
        ),
      ),
    );

    final desktopTabBarTheme = TabBarThemeData(
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicator: BoxDecoration(
        color: segSelectedBg,
        borderRadius: BorderRadius.circular(radiusPill),
        border: Border.all(
          color: primary.withValues(alpha: wantDark ? 0.44 : 0.28),
          width: hairlineWidth,
        ),
      ),
      labelColor: textColor,
      unselectedLabelColor: secondaryTextColor,
      labelStyle: withCjkFallback(
        const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.normal,
        ),
      ),
      unselectedLabelStyle: withCjkFallback(
        const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.normal,
        ),
      ),
      overlayColor: WidgetStatePropertyAll<Color>(hoverSurface),
    );

    final desktopChipTheme = ChipThemeData(
      backgroundColor: segUnselectedBg,
      selectedColor: segSelectedBg,
      secondarySelectedColor: segSelectedBg,
      disabledColor: wantDark
          ? Colors.white.withValues(alpha: 0.04)
          : const Color(0xFF181C24).withValues(alpha: 0.04),
      deleteIconColor: secondaryTextColor,
      checkmarkColor: textColor,
      labelStyle: withCjkFallback(
        TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.normal,
          color: textColor,
        ),
      ),
      secondaryLabelStyle: withCjkFallback(
        TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.normal,
          color: textColor,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      side: BorderSide(color: hairlineBorder, width: hairlineWidth),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusPill),
      ),
      showCheckmark: false,
      iconTheme: IconThemeData(size: 16, color: secondaryTextColor),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      pressElevation: 0,
    );

    final desktopSnackBarTheme = base.snackBarTheme.copyWith(
      backgroundColor: elevatedSurface,
      actionTextColor: primary,
      contentTextStyle: withCjkFallback(
        TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.normal,
          color: textColor,
        ),
      ),
      shape: popupShape,
    );

    final desktopDatePickerTheme = base.datePickerTheme.copyWith(
      backgroundColor: elevatedSurface,
      surfaceTintColor: Colors.transparent,
      shape: popupShape,
      headerBackgroundColor: filledActionBg,
      headerForegroundColor: filledActionFg,
      weekdayStyle: withCjkFallback(
        TextStyle(fontSize: 12, color: secondaryTextColor),
      ),
      dayStyle: withCjkFallback(TextStyle(fontSize: 13, color: textColor)),
      todayBorder: BorderSide(color: primary, width: hairlineWidth),
      dayForegroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) return mutedTextColor;
        if (states.contains(WidgetState.selected)) return filledActionFg;
        return textColor;
      }),
      dayBackgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) return filledActionBg;
        return Colors.transparent;
      }),
      yearStyle: withCjkFallback(
        TextStyle(fontSize: 13.5, color: textColor),
      ),
      yearForegroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) return filledActionFg;
        return textColor;
      }),
      yearBackgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) return filledActionBg;
        return Colors.transparent;
      }),
      cancelButtonStyle: desktopTextButtonTheme.style,
      confirmButtonStyle: desktopFilledButtonTheme.style,
    );

    final desktopTimePickerTheme = base.timePickerTheme.copyWith(
      backgroundColor: elevatedSurface,
      shape: popupShape,
      dayPeriodBorderSide: BorderSide(
        color: hairlineBorder,
        width: hairlineWidth,
      ),
      dialBackgroundColor: segUnselectedBg,
      dialHandColor: primary,
      dialTextColor: textColor,
      hourMinuteColor: segSelectedBg,
      hourMinuteTextColor: textColor,
      dayPeriodColor: segSelectedBg,
      dayPeriodTextColor: textColor,
      cancelButtonStyle: desktopTextButtonTheme.style,
      confirmButtonStyle: desktopFilledButtonTheme.style,
    );

    final desktopTextSelectionTheme = TextSelectionThemeData(
      cursorColor: primary,
      selectionColor: primary.withValues(alpha: 0.24),
      selectionHandleColor: primary,
    );

    final desktopScrollbarTheme = ScrollbarThemeData(
      thickness: WidgetStatePropertyAll<double>(wantDark ? 6 : 5),
      radius: const Radius.circular(999),
      thumbColor: WidgetStatePropertyAll<Color?>(
        scheme.onSurface.withValues(alpha: wantDark ? 0.30 : 0.22),
      ),
    );

    if (matchesBase) {
      return base.copyWith(
        colorScheme: scheme,
        dividerColor: defaultLight
            ? DesignTokens.defaultDivider
            : base.dividerColor,
        appBarTheme: isDefaultLike ? desktopAppBarTheme : base.appBarTheme,
        tabBarTheme: isDefaultLike ? desktopTabBarTheme : base.tabBarTheme,
        outlinedButtonTheme: desktopOutlinedButtonTheme,
        filledButtonTheme: desktopFilledButtonTheme,
        elevatedButtonTheme: desktopElevatedButtonTheme,
        textButtonTheme: desktopTextButtonTheme,
        segmentedButtonTheme: desktopSegmentedButtonTheme,
        iconButtonTheme: desktopIconButtonTheme,
        chipTheme: desktopChipTheme,
        snackBarTheme: desktopSnackBarTheme,
        datePickerTheme: desktopDatePickerTheme,
        timePickerTheme: desktopTimePickerTheme,
        textSelectionTheme: desktopTextSelectionTheme,
        inputDecorationTheme: desktopInputTheme,
        popupMenuTheme: desktopPopupMenuTheme,
        menuTheme: desktopMenuTheme,
        menuButtonTheme: desktopMenuButtonTheme,
        dropdownMenuTheme: desktopDropdownMenuTheme,
        dialogTheme: desktopDialogTheme,
        bottomSheetTheme: desktopBottomSheetTheme,
        scrollbarTheme: desktopScrollbarTheme,
      );
    }

    return base.copyWith(
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      textTheme: adjustedTextTheme,
      dividerColor: defaultLight ? DesignTokens.defaultDivider : outline,
      extensions: effectiveSurfaceStyle == null
          ? const <ThemeExtension<dynamic>>[]
          : <ThemeExtension<dynamic>>[effectiveSurfaceStyle],
      iconTheme: desktopIconTheme,
      primaryIconTheme: desktopIconTheme,
      appBarTheme: desktopAppBarTheme,
      cardTheme: base.cardTheme.copyWith(
        color: wantFrosted
            ? effectiveSurfaceStyle?.cardFillColor
            : baseSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          side: BorderSide(color: hairlineBorder, width: hairlineWidth),
        ),
      ),
      listTileTheme: base.listTileTheme.copyWith(
        iconColor: primary,
        textColor: textColor,
        tileColor: Colors.transparent,
      ),
      outlinedButtonTheme: desktopOutlinedButtonTheme,
      filledButtonTheme: desktopFilledButtonTheme,
      elevatedButtonTheme: desktopElevatedButtonTheme,
      textButtonTheme: desktopTextButtonTheme,
      segmentedButtonTheme: desktopSegmentedButtonTheme,
      iconButtonTheme: desktopIconButtonTheme,
      tabBarTheme: desktopTabBarTheme,
      chipTheme: desktopChipTheme,
      floatingActionButtonTheme: base.floatingActionButtonTheme.copyWith(
        backgroundColor: primary,
        foregroundColor: onPrimaryColor,
        elevation: 0,
      ),
      snackBarTheme: desktopSnackBarTheme,
      switchTheme: base.switchTheme.copyWith(
        thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) return mutedTextColor;
          if (states.contains(WidgetState.selected)) return primary;
          return secondaryTextColor;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) return disabledControlBg;
          if (states.contains(WidgetState.selected)) {
            return Color.alphaBlend(
              primary.withValues(alpha: wantDark ? 0.30 : 0.20),
              baseSurface,
            );
          }
          return segUnselectedBg;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color?>(
          (states) => states.contains(WidgetState.selected)
              ? primary.withValues(alpha: 0.32)
              : hairlineBorder,
        ),
      ),
      checkboxTheme: base.checkboxTheme.copyWith(
        fillColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) return disabledControlBg;
          if (states.contains(WidgetState.selected)) return primary;
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll<Color>(onPrimaryColor),
        side: BorderSide(color: hairlineBorder, width: hairlineWidth),
      ),
      radioTheme: base.radioTheme.copyWith(
        fillColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) return mutedTextColor;
          if (states.contains(WidgetState.selected)) return primary;
          return secondaryTextColor;
        }),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: primary.withValues(alpha: 0.16),
        circularTrackColor: primary.withValues(alpha: 0.16),
      ),
      dividerTheme: DividerThemeData(color: outline, thickness: 1, space: 1),
      datePickerTheme: desktopDatePickerTheme,
      timePickerTheme: desktopTimePickerTheme,
      textSelectionTheme: desktopTextSelectionTheme,
      inputDecorationTheme: desktopInputTheme,
      popupMenuTheme: desktopPopupMenuTheme,
      menuTheme: desktopMenuTheme,
      menuButtonTheme: desktopMenuButtonTheme,
      dropdownMenuTheme: desktopDropdownMenuTheme,
      dialogTheme: desktopDialogTheme,
      bottomSheetTheme: desktopBottomSheetTheme,
      scrollbarTheme: desktopScrollbarTheme,
    );
  }

  static Color _accessibleActionBackground(Color primary) {
    if (_contrastRatio(primary, Colors.white) >= 4.5) return primary;
    final target = primary.b >= primary.r
        ? const Color(0xFF0A4EB2)
        : Colors.black;
    for (final amount in const <double>[
      0.12,
      0.22,
      0.32,
      0.42,
      0.52,
      0.62,
    ]) {
      final candidate = Color.lerp(primary, target, amount)!;
      if (_contrastRatio(candidate, Colors.white) >= 4.5) {
        return candidate;
      }
    }
    return primary;
  }

  static double _contrastRatio(Color a, Color b) {
    final aLum = a.computeLuminance();
    final bLum = b.computeLuminance();
    final lighter = aLum > bLum ? aLum : bLum;
    final darker = aLum > bLum ? bLum : aLum;
    return (lighter + 0.05) / (darker + 0.05);
  }
}

/// Crisp hairline-bordered surface panel with hover state and pseudo-glass
/// translucent surface styling (no per-card BackdropFilter inside scrollables).
class DesktopPanelCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final BorderRadius? borderRadius;
  final bool frosted;
  final Border? border;

  const DesktopPanelCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.borderRadius,
    this.frosted = false,
    this.border,
  });

  @override
  State<DesktopPanelCard> createState() => _DesktopPanelCardState();
}

class _DesktopPanelCardState extends State<DesktopPanelCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = DesktopWebTokens.of(context);
    final radius =
        widget.borderRadius ?? BorderRadius.circular(DesktopWebTokens.radiusLg);
    final decoration = tokens.panelDecoration(
      color: widget.color,
      borderRadius: radius,
      border: widget.border,
      frosted: widget.frosted,
      hovered: _hovered && widget.onTap != null,
      focused: _focused && widget.onTap != null,
    );

    if (widget.onTap == null) {
      return Container(
        padding: widget.padding,
        decoration: decoration,
        child: widget.child,
      );
    }

    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      padding: widget.padding,
      decoration: decoration,
      child: widget.child,
    );

    return FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: (hovered) {
        if (mounted && _hovered != hovered) {
          setState(() => _hovered = hovered);
        }
      },
      onFocusChange: (focused) {
        if (mounted && _focused != focused) {
          setState(() => _focused = focused);
        }
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: content,
      ),
    );
  }
}

/// Balances summary metrics across rows on a shared surface.
class DesktopMetricStrip extends StatelessWidget {
  final List<DesktopMetricTile> children;

  const DesktopMetricStrip({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final tokens = DesktopWebTokens.of(context);
    return DesktopPanelCard(
      padding: const EdgeInsets.all(4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
          final minWidth = 176 * math.max(1.0, scale);
          final capacity = math.max(
            1,
            (constraints.maxWidth / minWidth).floor(),
          );
          final rows = (children.length / capacity).ceil();
          final columns = (children.length / rows).ceil();
          return Column(
            children: [
              for (var i = 0; i < children.length; i += columns) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: DesktopWebTokens.hairlineWidth,
                    color: tokens.hairlineBorder,
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final tile in children.skip(i).take(columns))
                      Expanded(child: tile),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class DesktopMetricTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? valueSuffix;
  final String subtitle;
  final double? progress;
  final VoidCallback? onTap;

  const DesktopMetricTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.valueSuffix,
    required this.subtitle,
    this.progress,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesktopWebTokens.of(context);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: tokens.textMuted),
              const SizedBox(width: 6),
              Flexible(child: Text(label, style: tokens.bodyMutedStyle)),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  style: tokens.metricValueStyle.copyWith(fontSize: 19),
                ),
              ),
              if (valueSuffix != null)
                Text(valueSuffix!, style: tokens.captionStyle),
            ],
          ),
          const SizedBox(height: 2),
          Text(subtitle, style: tokens.captionStyle),
          if (progress != null) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: progress,
              minHeight: 2,
              borderRadius: BorderRadius.circular(2),
              backgroundColor: tokens.mutedSurface,
              color: tokens.accent.withValues(alpha: 0.68),
            ),
          ],
        ],
      ),
    );
    if (onTap == null) return content;
    return DesktopHoverTile(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: content,
    );
  }
}

/// Hoverable list/navigation tile built with MouseRegion for desktop ergonomics.
class DesktopHoverTile extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool selected;
  final EdgeInsetsGeometry padding;
  final BorderRadius? borderRadius;

  const DesktopHoverTile({
    super.key,
    required this.child,
    this.onTap,
    this.selected = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    this.borderRadius,
  });

  @override
  State<DesktopHoverTile> createState() => _DesktopHoverTileState();
}

class _DesktopHoverTileState extends State<DesktopHoverTile> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = DesktopWebTokens.of(context);
    final radius =
        widget.borderRadius ?? BorderRadius.circular(DesktopWebTokens.radiusSm);
    final Color fill = widget.selected
        ? tokens.selectedSurface
        : (_hovered ? tokens.hoverSurface : Colors.transparent);
    final isInteractive = widget.onTap != null;

    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
        border: _focused && isInteractive
            ? Border.all(
                color: tokens.accentBorder,
                width: DesktopWebTokens.hairlineWidth,
              )
            : (widget.selected
                  ? Border.all(
                      color: tokens.accentBorder.withValues(alpha: 0.45),
                      width: DesktopWebTokens.hairlineWidth,
                    )
                  : null),
        boxShadow: _focused && isInteractive
            ? [
                BoxShadow(
                  color: tokens.accent.withValues(alpha: 0.45),
                  blurRadius: 0,
                  spreadRadius: 2.0,
                ),
              ]
            : null,
      ),
      child: widget.child,
    );

    if (!isInteractive) {
      return MouseRegion(
        cursor: MouseCursor.defer,
        onEnter: (_) {
          if (mounted && !_hovered) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (mounted && _hovered) setState(() => _hovered = false);
        },
        child: tile,
      );
    }

    return FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowHoverHighlight: (hovered) {
        if (mounted && _hovered != hovered) {
          setState(() => _hovered = hovered);
        }
      },
      onFocusChange: (focused) {
        if (mounted && _focused != focused) {
          setState(() => _focused = focused);
        }
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: tile,
      ),
    );
  }
}

/// Crisp keyboard shortcut keycap badge (for example ⌘K, Enter, Esc).
class DesktopKeycap extends StatelessWidget {
  final String label;

  const DesktopKeycap({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final tokens = DesktopWebTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: tokens.elevatedSurface,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: tokens.hairlineBorder,
          width: DesktopWebTokens.hairlineWidth,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: tokens.isDark ? 0.34 : 0.08,
            ),
            blurRadius: 0,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(label, style: tokens.kbdStyle),
    );
  }
}
