import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/design_tokens.dart';
import '../core/desktop_tokens.dart';
import '../core/i18n.dart';
import '../core/web_target.dart';
import '../desktop_web/desktop_embedded_scope.dart';
import '../providers/preferences_provider.dart';
import '../widgets/brand_background.dart';
import '../widgets/surface_components.dart';
import 'calendar_screen.dart';
import 'habit_screen.dart';
import 'today_screen.dart';
import 'todo_screen.dart';
import 'widget_screen.dart';

const double _kMoreAppCardPaddingHorizontal = DesignTokens.spaceMd;
const double _kMoreAppCardPaddingVertical = DesignTokens.spaceSm;
const double _kMoreAppIconBoxSize = 32.0;
const double _kMoreAppIconTrailingSpacing = 10.0;
const double _kMoreAppArrowLeadingSpacing = DesignTokens.spaceXs;
const double _kMoreAppArrowIconSize = 16.0;
const double _kMoreAppBorderWidth = 0.5;

const double _kMoreAppCardFixedHorizontalWidth =
    _kMoreAppCardPaddingHorizontal * 2 +
    _kMoreAppIconBoxSize +
    _kMoreAppIconTrailingSpacing +
    _kMoreAppArrowLeadingSpacing +
    _kMoreAppArrowIconSize +
    _kMoreAppBorderWidth * 2;

const double _kMoreAppMeasurementRoundingMargin = 1.0;
const double _kMoreAppGridCrossAxisSpacing = DesignTokens.spaceSm;
const double _kMoreAppGridMainAxisSpacing = DesignTokens.spaceMd;
const double _kMoreAppMinTouchTarget = 44.0;

Color _moreAppsHairlineColor(ColorScheme cs, {required bool isDark}) {
  return isDark
      ? cs.outlineVariant.withValues(alpha: 0.26)
      : const Color(0xFFD6DDE8);
}

Color _moreAppsReadableOn(
  Color opaqueBackground,
  Color preferred, {
  double minContrast = 4.85,
}) {
  final effectivePreferred = Color.alphaBlend(preferred, opaqueBackground);
  if (appContrastRatio(opaqueBackground, effectivePreferred) >= minContrast) {
    return appReadableForeground(opaqueBackground, effectivePreferred);
  }
  final bgLum = opaqueBackground.computeLuminance();
  var hsl = HSLColor.fromColor(effectivePreferred.withValues(alpha: 1.0));
  for (var i = 0; i < 32; i++) {
    final nextL = bgLum >= 0.45
        ? (hsl.lightness - 0.03).clamp(0.0, 1.0)
        : (hsl.lightness + 0.03).clamp(0.0, 1.0);
    if ((nextL - hsl.lightness).abs() < 0.001) break;
    hsl = hsl.withLightness(nextL);
    final candidate = hsl.toColor();
    if (appContrastRatio(opaqueBackground, candidate) >= minContrast) {
      return appReadableForeground(opaqueBackground, candidate);
    }
  }
  final fallback = bgLum >= 0.45 ? const Color(0xFF111827) : Colors.white;
  return appReadableForeground(opaqueBackground, fallback);
}

TextStyle _moreAppButtonTextStyle(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return appSecondaryMenuItemTextStyle(context).copyWith(
    fontSize: 14.5,
    color: cs.onSurface,
    fontWeight: FontWeight.normal,
    height: 1.25,
  );
}

bool _canFitColumns({
  required int columns,
  required double availableWidth,
  required double maxLabelWidth,
}) {
  if (columns <= 0) return false;
  final totalSpacing = (columns - 1) * _kMoreAppGridCrossAxisSpacing;
  final cardWidth = (availableWidth - totalSpacing) / columns;
  final availableLabelWidth = cardWidth - _kMoreAppCardFixedHorizontalWidth;
  return availableLabelWidth >=
      (maxLabelWidth + _kMoreAppMeasurementRoundingMargin);
}

int _determineColumnCount({
  required double availableWidth,
  required double maxLabelWidth,
}) {
  if (availableWidth < 280) {
    return 1;
  }
  if (availableWidth >= 520 &&
      _canFitColumns(
        columns: 3,
        availableWidth: availableWidth,
        maxLabelWidth: maxLabelWidth,
      )) {
    return 3;
  }
  if (_canFitColumns(
    columns: 2,
    availableWidth: availableWidth,
    maxLabelWidth: maxLabelWidth,
  )) {
    return 2;
  }
  return 1;
}

double _calculateCardHeight({
  required List<MoreAppItem> apps,
  required TextStyle style,
  required TextScaler textScaler,
  required TextDirection textDirection,
  required double availableLabelWidth,
  required bool canFitSingleLine,
}) {
  final labelScale = (textScaler.scale(14.5) / 14.5).clamp(0.0, 4.0);
  final baseCardHeight = 56.0 + (labelScale - 1.0).clamp(0.0, 2.0) * 20.0;

  double maxItemHeight = 0.0;
  for (final app in apps) {
    final painter =
        TextPainter(
          text: TextSpan(text: app.label, style: style),
          textDirection: textDirection,
          textScaler: textScaler,
          maxLines: canFitSingleLine ? 1 : null,
        )..layout(
          maxWidth: canFitSingleLine
              ? double.infinity
              : (availableLabelWidth > 0
                    ? availableLabelWidth
                    : double.infinity),
        );

    final contentHeight = math.max(_kMoreAppIconBoxSize, painter.height);
    final itemHeight =
        contentHeight +
        _kMoreAppCardPaddingVertical * 2 +
        _kMoreAppBorderWidth * 2;
    if (itemHeight > maxItemHeight) {
      maxItemHeight = itemHeight;
    }
    painter.dispose();
  }

  return math.max(
    _kMoreAppMinTouchTarget,
    math.max(baseCardHeight, maxItemHeight),
  );
}

class MoreApplicationsScreen extends StatelessWidget
    implements LocaleStatePreservingRoute {
  final List<int>? visibleBottomNavTabs;

  const MoreApplicationsScreen({super.key, this.visibleBottomNavTabs});

  static List<MoreAppItem> hiddenBottomNavApps(
    PreferencesProvider prefs, {
    List<int>? visibleBottomNavTabs,
  }) {
    final visible = (visibleBottomNavTabs ?? prefs.visibleBottomNavTabs)
        .toSet();
    final apps = <MoreAppItem>[
      MoreAppItem(
        tab: 0,
        icon: Icons.today_outlined,
        label: I18n.tr('nav.today'),
        color: DesignTokens.defaultPrimary,
        builder: (_) => const TodayScreen(),
      ),
      MoreAppItem(
        tab: 1,
        icon: Icons.check_circle_outline,
        label: I18n.tr('nav.todo'),
        color: DesignTokens.defaultPrimary,
        builder: (_) => const TodoScreen(),
      ),
      MoreAppItem(
        tab: 2,
        icon: Icons.repeat,
        label: I18n.tr('nav.habit'),
        color: DesignTokens.defaultTextMuted,
        builder: (_) => const HabitScreen(),
      ),
      MoreAppItem(
        tab: 3,
        icon: Icons.calendar_month_outlined,
        label: I18n.tr('nav.calendar'),
        color: DesignTokens.defaultTextMuted,
        builder: (_) => const CalendarScreen(),
      ),
      MoreAppItem(
        tab: 5,
        icon: Icons.widgets_outlined,
        label: I18n.tr('nav.widget'),
        color: DesignTokens.defaultTextMuted,
        builder: (_) => const WidgetScreen(),
      ),
    ];
    return apps
        .where((app) => !visible.contains(app.tab))
        .where((app) => !(WebTarget.isDesktopWebBuild && app.tab == 5))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    if (context.read<PreferencesProvider?>() == null) {
      return _MoreApplicationsProviderFallback(
        visibleBottomNavTabs: visibleBottomNavTabs,
      );
    }
    return _MoreApplicationsBody(visibleBottomNavTabs: visibleBottomNavTabs);
  }
}

class _MoreApplicationsProviderFallback extends StatefulWidget {
  final List<int>? visibleBottomNavTabs;

  const _MoreApplicationsProviderFallback({this.visibleBottomNavTabs});

  @override
  State<_MoreApplicationsProviderFallback> createState() =>
      _MoreApplicationsProviderFallbackState();
}

class _MoreApplicationsProviderFallbackState
    extends State<_MoreApplicationsProviderFallback> {
  late final PreferencesProvider _preferences = PreferencesProvider();

  @override
  void initState() {
    super.initState();
    unawaited(_preferences.loadFromStorage());
  }

  @override
  void dispose() {
    _preferences.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<PreferencesProvider>.value(
      value: _preferences,
      child: _MoreApplicationsBody(
        visibleBottomNavTabs: widget.visibleBottomNavTabs,
      ),
    );
  }
}

class _MoreApplicationsBody extends StatelessWidget {
  final List<int>? visibleBottomNavTabs;

  const _MoreApplicationsBody({this.visibleBottomNavTabs});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) => _buildLocalized(context),
    );
  }

  Widget _buildLocalized(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final apps = MoreApplicationsScreen.hiddenBottomNavApps(
      context.watch<PreferencesProvider>(),
      visibleBottomNavTabs: visibleBottomNavTabs,
    );
    final routeBackground = isDark ? cs.surface : cs.surfaceContainerLowest;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final hairlineColor = _moreAppsHairlineColor(cs, isDark: isDark);

    // Opaque flat hairline pill surface so rasterized pixel contrast is >= 4.85:1
    // across all light, dark, and liquidGlass backdrop regions.
    final pillBaseSurface = isLiquidGlass
        ? Color.alphaBlend(
            Colors.white.withValues(alpha: 0.84),
            routeBackground,
          )
        : cs.surface;
    final countFill = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.16 : 0.09),
      pillBaseSurface,
    );
    final countForeground = _moreAppsReadableOn(countFill, cs.primary);
    final emptyCardBase = isLiquidGlass
        ? Color.alphaBlend(
            Colors.white.withValues(alpha: 0.78),
            routeBackground,
          )
        : cs.surface;
    final emptySquircleBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.36 : 0.55),
      emptyCardBase,
    );

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : routeBackground,
      appBar: AppBar(
        title: Text(I18n.tr('mine.tile.more_apps')),
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        backgroundColor: routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        shape: Border(
          bottom: BorderSide(color: hairlineColor, width: _kMoreAppBorderWidth),
        ),
      ),
      body: ColoredBox(
        color: isLiquidGlass
            ? Colors.transparent
            : routeBackground.withValues(alpha: 0.92),
        child: SafeArea(
          top: false,
          child: AppSecondaryControlTheme(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: DesktopTokens.reportMaxContentWidth,
                ),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    DesignTokens.spaceMd,
                    DesignTokens.spaceLg,
                    DesignTokens.spaceMd,
                    DesignTokens.space3xl,
                  ),
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final availableWidth =
                            constraints.maxWidth.isFinite &&
                                constraints.maxWidth > 0
                            ? constraints.maxWidth
                            : math.max(
                                0.0,
                                MediaQuery.sizeOf(context).width -
                                    DesignTokens.spaceMd * 2,
                              );
                        final textScaler = MediaQuery.textScalerOf(context);
                        final textDirection =
                            Directionality.maybeOf(context) ??
                            TextDirection.ltr;

                        final headingText = _moreAppsText('功能入口', 'Features');
                        final headingStyle =
                            appSecondaryMenuItemTextStyle(context).copyWith(
                              fontSize: 14,
                              color: cs.onSurface,
                              fontWeight: FontWeight.normal,
                              letterSpacing: 0.1,
                            );

                        final headingPainter = TextPainter(
                          text: TextSpan(
                            text: headingText,
                            style: headingStyle,
                          ),
                          textDirection: textDirection,
                          textScaler: textScaler,
                          maxLines: 1,
                        )..layout();
                        final headingWidth = headingPainter.width;
                        headingPainter.dispose();

                        final showHeaderIcon = availableWidth >= 260;
                        final headerIconExtra = showHeaderIcon ? 21.0 : 0.0;

                        double countPillWidth = 0.0;
                        if (apps.isNotEmpty) {
                          final countText = I18n.current == AppLocale.en
                              ? '${apps.length} ${apps.length == 1 ? 'feature' : 'features'}'
                              : '${apps.length} 个';
                          final countStyle =
                              theme.textTheme.labelMedium?.copyWith(
                                fontSize: 12.5,
                                color: countForeground,
                                fontWeight: FontWeight.normal,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ) ??
                              const TextStyle(fontSize: 12.5);
                          final countPainter = TextPainter(
                            text: TextSpan(text: countText, style: countStyle),
                            textDirection: textDirection,
                            textScaler: textScaler,
                            maxLines: 1,
                          )..layout();
                          countPillWidth =
                              countPainter.width + DesignTokens.spaceSm * 2 + 2;
                          countPainter.dispose();
                        }

                        final canFitHeaderRow =
                            apps.isEmpty ||
                            (availableWidth -
                                    headerIconExtra -
                                    countPillWidth -
                                    DesignTokens.spaceSm) >=
                                (headingWidth + 10.0);

                        final headingLabel = Semantics(
                          header: true,
                          child: Text(headingText, style: headingStyle),
                        );

                        final headingBlock = showHeaderIcon
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.apps_outlined,
                                    size: 15,
                                    color: appReadableForeground(
                                      routeBackground,
                                      cs.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(child: headingLabel),
                                ],
                              )
                            : headingLabel;

                        final countWidget = apps.isNotEmpty
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: DesignTokens.spaceSm,
                                  vertical: DesignTokens.spaceXs,
                                ),
                                decoration: BoxDecoration(
                                  color: countFill,
                                  borderRadius: const BorderRadius.all(
                                    Radius.circular(DesignTokens.radiusPill),
                                  ),
                                  border: Border.all(
                                    color: cs.primary.withValues(
                                      alpha: isDark ? 0.30 : 0.20,
                                    ),
                                    width: _kMoreAppBorderWidth,
                                  ),
                                ),
                                child: Text(
                                  I18n.current == AppLocale.en
                                      ? '${apps.length} ${apps.length == 1 ? 'feature' : 'features'}'
                                      : '${apps.length} 个',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontSize: 12.5,
                                    color: countForeground,
                                    fontWeight: FontWeight.normal,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              )
                            : null;

                        if (canFitHeaderRow) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(child: headingBlock),
                                ?countWidget,
                              ],
                            ),
                          );
                        }

                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              headingBlock,
                              if (countWidget != null) ...[
                                const SizedBox(height: DesignTokens.spaceSm),
                                countWidget,
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: DesignTokens.spaceMd),
                    if (apps.isEmpty)
                      AppSurfaceCard(
                        elevation: 0,
                        boxShadow: const [],
                        padding: const EdgeInsets.symmetric(
                          horizontal: DesignTokens.spaceLg,
                          vertical: DesignTokens.spaceLg,
                        ),
                        borderRadius: DesignTokens.borderRadiusLg,
                        border: _moreAppsCardBorder(context),
                        child: Row(
                          children: [
                            SizedBox.square(
                              dimension: _kMoreAppIconBoxSize,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: emptySquircleBg,
                                  borderRadius: BorderRadius.circular(
                                    DesignTokens.radiusControl,
                                  ),
                                  border: Border.all(
                                    color: hairlineColor,
                                    width: _kMoreAppBorderWidth,
                                  ),
                                ),
                                child: Icon(
                                  Icons.check_circle_outline,
                                  color: appReadableForeground(
                                    emptySquircleBg,
                                    cs.primary,
                                  ),
                                  size: 17,
                                ),
                              ),
                            ),
                            const SizedBox(width: DesignTokens.spaceMd),
                            Expanded(
                              child: Text(
                                _moreAppsText(
                                  '当前没有被隐藏的底部导航功能',
                                  'No hidden navigation features',
                                ),
                                style: appSecondaryMenuItemTextStyle(context)
                                    .copyWith(
                                      fontSize: 14,
                                      color: _moreAppsReadableOn(
                                        emptyCardBase,
                                        cs.onSurface.withValues(alpha: 0.72),
                                      ),
                                    ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final availableWidth =
                              constraints.maxWidth.isFinite &&
                                  constraints.maxWidth > 0
                              ? constraints.maxWidth
                              : math.max(
                                  0.0,
                                  MediaQuery.sizeOf(context).width -
                                      DesignTokens.spaceMd * 2,
                                );
                          final textScaler = MediaQuery.textScalerOf(context);
                          final textDirection =
                              Directionality.maybeOf(context) ??
                              TextDirection.ltr;
                          final labelStyle = _moreAppButtonTextStyle(context);

                          double maxLabelWidth = 0.0;
                          for (final app in apps) {
                            final painter = TextPainter(
                              text: TextSpan(
                                text: app.label,
                                style: labelStyle,
                              ),
                              textDirection: textDirection,
                              textScaler: textScaler,
                              maxLines: 1,
                            )..layout();
                            if (painter.width > maxLabelWidth) {
                              maxLabelWidth = painter.width;
                            }
                            painter.dispose();
                          }

                          final crossAxisCount = _determineColumnCount(
                            availableWidth: availableWidth,
                            maxLabelWidth: maxLabelWidth,
                          );

                          final cardWidth =
                              (availableWidth -
                                  (crossAxisCount - 1) *
                                      _kMoreAppGridCrossAxisSpacing) /
                              crossAxisCount;
                          final availableLabelWidth = math.max(
                            0.0,
                            cardWidth - _kMoreAppCardFixedHorizontalWidth,
                          );
                          final canFitSingleLine =
                              availableLabelWidth >=
                              (maxLabelWidth +
                                  _kMoreAppMeasurementRoundingMargin);
                          final allowWrap =
                              !canFitSingleLine && crossAxisCount == 1;

                          final cardHeight = _calculateCardHeight(
                            apps: apps,
                            style: labelStyle,
                            textScaler: textScaler,
                            textDirection: textDirection,
                            availableLabelWidth: availableLabelWidth,
                            canFitSingleLine: canFitSingleLine,
                          );

                          return GridView.count(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount: crossAxisCount,
                            mainAxisExtent: cardHeight,
                            crossAxisSpacing: _kMoreAppGridCrossAxisSpacing,
                            mainAxisSpacing: _kMoreAppGridMainAxisSpacing,
                            children: [
                              for (final app in apps)
                                MoreApplicationButton(
                                  app: app,
                                  allowWrap: allowWrap,
                                ),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (!isLiquidGlass) {
      return scaffold;
    }

    final hasBrandSurface =
        DesktopEmbeddedHostScope.isHosted(context) ||
        context.findAncestorWidgetOfExactType<BrandBackground>() != null ||
        context.findAncestorWidgetOfExactType<BrandRouteSurface>() != null;
    if (hasBrandSurface) {
      return scaffold;
    }
    return Material(
      color: routeBackground,
      child: BrandBackground(child: scaffold),
    );
  }
}

Border _moreAppsCardBorder(BuildContext context) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final cs = theme.colorScheme;
  return Border.all(
    color: _moreAppsHairlineColor(cs, isDark: isDark),
    width: _kMoreAppBorderWidth,
  );
}

class MoreAppItem {
  final int tab;
  final IconData icon;
  final String label;
  final Color color;
  final WidgetBuilder builder;

  const MoreAppItem({
    required this.tab,
    required this.icon,
    required this.label,
    required this.color,
    required this.builder,
  });
}

class MoreApplicationButton extends StatelessWidget {
  final MoreAppItem app;
  final bool allowWrap;

  const MoreApplicationButton({
    super.key,
    required this.app,
    this.allowWrap = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final cardRadius = BorderRadius.circular(
      surfaceStyle?.smallTileRadius ?? DesignTokens.radiusCard,
    );
    final squircleRadius = BorderRadius.circular(DesignTokens.radiusControl);
    final hairlineColor = _moreAppsHairlineColor(cs, isDark: isDark);

    final cardFill = isDark
        ? Color.alphaBlend(Colors.white.withValues(alpha: 0.045), cs.surface)
        : (isLiquidGlass
              ? (surfaceStyle?.cardFillColor ??
                    Colors.white.withValues(alpha: 0.78))
              : cs.surface);
    final cardBorder = Border.all(
      color: hairlineColor,
      width: _kMoreAppBorderWidth,
    );

    // Unified calm neutral/primary 32x32 icon squircle matching MineScreen._Tile.
    final squircleTint = cs.surfaceContainerHighest.withValues(
      alpha: isDark ? 0.36 : 0.55,
    );
    final compositedCardBg = Color.alphaBlend(cardFill, cs.surface);
    final compositedSquircleBg = Color.alphaBlend(
      squircleTint,
      compositedCardBg,
    );
    final preferredIconTone = (app.tab == 0 || app.tab == 1)
        ? cs.primary
        : cs.onSurface.withValues(alpha: 0.78);
    final iconColor = appReadableForeground(
      compositedSquircleBg,
      preferredIconTone,
    );

    return Semantics(
      button: true,
      label: I18n.current == AppLocale.en
          ? 'Open ${app.label}'
          : '打开${app.label}',
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            color: cardFill,
            borderRadius: cardRadius,
            border: cardBorder,
            boxShadow: const [],
          ),
          child: InkWell(
            key: const ValueKey('more_application_button_tap_region'),
            borderRadius: cardRadius,
            overlayColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.pressed)) {
                return cs.primary.withValues(alpha: isDark ? 0.14 : 0.08);
              }
              if (states.contains(WidgetState.selected)) {
                return cs.primary.withValues(alpha: isDark ? 0.10 : 0.06);
              }
              if (states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused)) {
                return cs.primary.withValues(alpha: isDark ? 0.08 : 0.045);
              }
              return null;
            }),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (routeContext) =>
                      BrandRouteSurface(child: app.builder(routeContext)),
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: _kMoreAppCardPaddingHorizontal,
                vertical: _kMoreAppCardPaddingVertical,
              ),
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: _kMoreAppIconBoxSize,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: squircleTint,
                        borderRadius: squircleRadius,
                        border: Border.all(
                          color: hairlineColor,
                          width: _kMoreAppBorderWidth,
                        ),
                      ),
                      child: Icon(app.icon, color: iconColor, size: 17),
                    ),
                  ),
                  const SizedBox(width: _kMoreAppIconTrailingSpacing),
                  Expanded(
                    child: Text(
                      app.label,
                      maxLines: allowWrap ? null : 1,
                      overflow: allowWrap ? null : TextOverflow.ellipsis,
                      style: appSecondaryMenuItemTextStyle(context).copyWith(
                        fontSize: 14.5,
                        color: cs.onSurface,
                        fontWeight: FontWeight.normal,
                        height: 1.25,
                      ),
                    ),
                  ),
                  const SizedBox(width: _kMoreAppArrowLeadingSpacing),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: _kMoreAppArrowIconSize,
                    color: cs.onSurface.withValues(alpha: 0.36),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _moreAppsText(String zh, String en) =>
    I18n.current == AppLocale.en ? en : zh;
