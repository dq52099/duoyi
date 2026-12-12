import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:duoyi/desktop_web/desktop_embedded_scope.dart';

import '../core/design_tokens.dart' show AppSurfaceStyle, DesignTokens;
import '../core/i18n.dart';
import '../core/i18n_date_format.dart';
import '../providers/cloud_sync_provider.dart';
import '../widgets/surface_components.dart';
import '../widgets/brand_background.dart'
    show BrandBackground, BrandRouteSurface, LocaleStatePreservingRoute;

enum _ConflictFilter { all, remote, local }

Color _conflictCardFill(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  final surfaceStyle = appSurfaceStyleOf(context);
  if (surfaceStyle?.cardFillColor != null) {
    return surfaceStyle!.cardFillColor!;
  }
  if (isDark) {
    return Color.alphaBlend(
      Colors.white.withValues(alpha: 0.05),
      cs.surface,
    );
  }
  return cs.surface;
}

Color _conflictCompositedCardBg(BuildContext context, Color routeBackground) {
  return Color.alphaBlend(_conflictCardFill(context), routeBackground);
}

Color _conflictHairlineColor(BuildContext context, {Color? accent}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final cs = theme.colorScheme;
  final base = isDark
      ? cs.outlineVariant.withValues(alpha: 0.26)
      : const Color(0xFFD6DDE8);
  return accent == null ? base : Color.lerp(base, accent, 0.24)!;
}

Color _conflictReadableOn(
  Color background,
  Color preferred, {
  double minContrast = 4.85,
}) {
  final opaqueBg = background.a < 1.0
      ? Color.alphaBlend(
          background,
          preferred.computeLuminance() > 0.5
              ? const Color(0xFF111827)
              : Colors.white,
        )
      : background;
  final initial = appReadableForeground(opaqueBg, preferred);
  if (appContrastRatio(opaqueBg, Color.alphaBlend(initial, opaqueBg)) >=
      minContrast) {
    return initial;
  }
  final bgLum = opaqueBg.computeLuminance();
  var hsl = HSLColor.fromColor(preferred);
  for (var i = 0; i < 36; i++) {
    final nextL = bgLum < 0.5
        ? (hsl.lightness + 0.025).clamp(0.0, 1.0)
        : (hsl.lightness - 0.025).clamp(0.0, 1.0);
    if ((nextL - hsl.lightness).abs() < 0.001) break;
    hsl = hsl.withLightness(nextL);
    final candidate = hsl.toColor();
    if (appContrastRatio(opaqueBg, candidate) >= minContrast) {
      return appReadableForeground(opaqueBg, candidate);
    }
  }
  final extreme = bgLum < 0.5
      ? const Color(0xFFF8FAFC)
      : const Color(0xFF111827);
  return appReadableForeground(opaqueBg, extreme);
}

Color _conflictMutedInk(BuildContext context, Color background) {
  final cs = Theme.of(context).colorScheme;
  final preferred = Color.alphaBlend(
    cs.onSurface.withValues(alpha: 0.76),
    background,
  );
  return _conflictReadableOn(background, preferred, minContrast: 5.8);
}

class SyncConflictLogScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  const SyncConflictLogScreen({super.key});

  @override
  State<SyncConflictLogScreen> createState() => _SyncConflictLogScreenState();
}

class _SyncConflictLogScreenState extends State<SyncConflictLogScreen> {
  var _loading = true;
  var _items = const <SyncMergeDecision>[];
  var _filter = _ConflictFilter.all;

  @override
  void initState() {
    super.initState();
    I18n.localeListenable.addListener(_localeChanged);
    _load();
  }

  void _localeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_localeChanged);
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final rows = prefs.getStringList('sync_merge_decisions') ?? const [];
    final items = rows
        .map((raw) {
          try {
            return SyncMergeDecision.fromJson(
              Map<String, dynamic>.from(json.decode(raw) as Map),
            );
          } catch (_) {
            return null;
          }
        })
        .whereType<SyncMergeDecision>()
        .toList();
    items.sort((a, b) => b.decidedAt.compareTo(a.decidedAt));
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  List<SyncMergeDecision> get _filteredItems {
    return switch (_filter) {
      _ConflictFilter.all => _items,
      _ConflictFilter.remote =>
        _items.where((item) => item.winner == 'remote').toList(),
      _ConflictFilter.local =>
        _items.where((item) => item.winner != 'remote').toList(),
    };
  }

  double _effectiveToolbarHeight(BuildContext context, String titleText) {
    final titleStyle = appSecondaryRouteTitleTextStyle(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final appBarTheme = Theme.of(context).appBarTheme;
    final titleSpacing =
        appBarTheme.titleSpacing ?? NavigationToolbar.kMiddleSpacing;
    final hasLeading =
        ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final leadingWidth =
        hasLeading ? (appBarTheme.leadingWidth ?? kToolbarHeight) : 0.0;
    final availableTitleWidth = math.max(
      0.0,
      MediaQuery.sizeOf(context).width -
          leadingWidth -
          (titleSpacing * 2.0),
    );
    final titlePainter = TextPainter(
      text: TextSpan(text: titleText, style: titleStyle),
      textDirection: Directionality.of(context),
      textScaler: textScaler.clamp(maxScaleFactor: 1.34),
    )..layout(maxWidth: availableTitleWidth);
    final titleLineCount = titlePainter.computeLineMetrics().length;
    final titleHeight = titlePainter.height;
    titlePainter.dispose();

    final baseToolbarHeight = appBarTheme.toolbarHeight ?? kToolbarHeight;
    return titleLineCount > 1
        ? math.max(baseToolbarHeight, titleHeight + 16.0)
        : baseToolbarHeight;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final routeBackground = Theme.of(context).brightness == Brightness.dark
        ? cs.surface
        : cs.surfaceContainerLowest;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final titleText = I18n.tr('sync_conflict.title');
    final toolbarHeight = _effectiveToolbarHeight(context, titleText);
    final bottomPadding = 36.0 + MediaQuery.paddingOf(context).bottom;
    final visibleItems = _filteredItems;

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : routeBackground,
      appBar: AppBar(
        title: Text(
          titleText,
          softWrap: true,
          overflow: TextOverflow.visible,
        ),
        toolbarHeight: toolbarHeight,
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        backgroundColor: routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
      ),
      body: AppSecondaryControlTheme(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(12, 12, 12, bottomPadding),
                  physics: const AlwaysScrollableScrollPhysics(),
                  // Keep saved decisions mounted even below the status/filter
                  // cards so they remain revealable in short viewports.
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SyncStatusCard(routeBackground: routeBackground),
                      if (_items.isEmpty)
                        _buildZeroConflictsCard(context, routeBackground)
                      else ...[
                        _buildFilterSummaryCard(context, routeBackground),
                        if (visibleItems.isEmpty)
                          _buildFilteredEmptyCard(context, routeBackground)
                        else
                          for (final item in visibleItems)
                            _buildDecisionCard(context, item, routeBackground),
                      ],
                    ],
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

  Widget _buildZeroConflictsCard(BuildContext context, Color routeBackground) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardFill = _conflictCardFill(context);
    final cardBg = _conflictCompositedCardBg(context, routeBackground);
    final hairline = _conflictHairlineColor(context);
    final squircleBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.16 : 0.10),
      cardBg,
    );
    final iconFg = _conflictReadableOn(squircleBg, cs.primary);
    final titleFg = _conflictReadableOn(cardBg, cs.onSurface);
    final subtitleFg = _conflictMutedInk(context, cardBg);

    return AppSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      color: cardFill,
      elevation: 0,
      boxShadow: const [],
      border: Border.all(color: hairline, width: 0.5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: squircleBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: cs.primary.withValues(alpha: isDark ? 0.28 : 0.20),
                width: 0.5,
              ),
            ),
            child: Icon(
              Icons.sync_problem_outlined,
              size: 22,
              color: iconFg,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            I18n.tr('sync_conflict.empty'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.35,
              fontWeight: FontWeight.normal,
              color: titleFg,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _syncText(
              '多端数据自动合并良好，发生字段覆盖裁决时会在此记录时间线。',
              'Changes across devices merged cleanly. Any field resolution timeline will appear here.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.45,
              fontWeight: FontWeight.normal,
              color: subtitleFg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilteredEmptyCard(BuildContext context, Color routeBackground) {
    final cs = Theme.of(context).colorScheme;
    final cardFill = _conflictCardFill(context);
    final cardBg = _conflictCompositedCardBg(context, routeBackground);
    final hairline = _conflictHairlineColor(context);
    final mutedFg = _conflictMutedInk(context, cardBg);
    return AppSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      color: cardFill,
      elevation: 0,
      boxShadow: const [],
      border: Border.all(color: hairline, width: 0.5),
      child: Row(
        children: [
          Icon(
            Icons.filter_list_off_rounded,
            size: 18,
            color: _conflictReadableOn(cardBg, cs.onSurfaceVariant),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _syncText(
                '当前筛选条件下暂无冲突记录',
                'No conflict records match this filter',
              ),
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.normal,
                color: mutedFg,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterSummaryCard(BuildContext context, Color routeBackground) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardFill = _conflictCardFill(context);
    final cardBg = _conflictCompositedCardBg(context, routeBackground);
    final hairline = _conflictHairlineColor(context);
    final remoteCount = _items.where((e) => e.winner == 'remote').length;
    final localCount = _items.length - remoteCount;

    final squircleBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.36 : 0.55),
      cardBg,
    );
    final squircleFg = _conflictReadableOn(squircleBg, cs.primary);
    final titleFg = _conflictReadableOn(cardBg, cs.onSurface);

    final unselectedChipBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.28 : 0.44),
      cardBg,
    );
    final selectedChipBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.22 : 0.12),
      cardBg,
    );
    final unselectedChipFg = _conflictReadableOn(
      unselectedChipBg,
      cs.onSurfaceVariant,
    );
    final selectedChipFg = _conflictReadableOn(selectedChipBg, cs.primary);

    final filters = <(_ConflictFilter, String, int)>[
      (_ConflictFilter.all, _syncText('全部', 'All'), _items.length),
      (_ConflictFilter.remote, _syncText('云端采用', 'Cloud won'), remoteCount),
      (_ConflictFilter.local, _syncText('本地采用', 'Local won'), localCount),
    ];

    return AppSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      color: cardFill,
      elevation: 0,
      boxShadow: const [],
      border: Border.all(color: hairline, width: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: squircleBg,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: hairline, width: 0.5),
                ),
                child: Icon(
                  Icons.history_rounded,
                  size: 17,
                  color: squircleFg,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _syncText('冲突裁决时间线', 'Resolution timeline'),
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.25,
                    fontWeight: FontWeight.normal,
                    color: titleFg,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: unselectedChipBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: hairline, width: 0.5),
                ),
                child: Text(
                  '${_items.length}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.normal,
                    color: unselectedChipFg,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(height: 0.5, color: hairline),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in filters)
                ChoiceChip(
                  key: ValueKey('sync_conflict_filter_${entry.$1.name}'),
                  selected: _filter == entry.$1,
                  showCheckmark: false,
                  onSelected: (_) {
                    if (_filter == entry.$1) return;
                    setState(() => _filter = entry.$1);
                  },
                  backgroundColor: unselectedChipBg,
                  selectedColor: selectedChipBg,
                  shape: const StadiumBorder(),
                  side: BorderSide(
                    color: _filter == entry.$1
                        ? cs.primary.withValues(alpha: isDark ? 0.44 : 0.32)
                        : hairline,
                    width: 0.5,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                  label: Text(
                    '${entry.$2} · ${entry.$3}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                      color: _filter == entry.$1
                          ? selectedChipFg
                          : unselectedChipFg,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDecisionCard(
    BuildContext context,
    SyncMergeDecision item,
    Color routeBackground,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final remote = item.winner == 'remote';
    final accent = remote ? cs.primary : DesignTokens.defaultWarning;
    final cardFill = _conflictCardFill(context);
    final cardBg = _conflictCompositedCardBg(context, routeBackground);
    final hairline = _conflictHairlineColor(context, accent: accent);
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardRadius = BorderRadius.circular(
      surfaceStyle?.cardRadius ?? DesignTokens.radiusCard,
    );

    final squircleBg = Color.alphaBlend(
      accent.withValues(alpha: isDark ? 0.18 : 0.11),
      cardBg,
    );
    final iconFg = _conflictReadableOn(squircleBg, accent);
    final titleFg = _conflictReadableOn(cardBg, cs.onSurface);
    final mutedFg = _conflictMutedInk(context, cardBg);

    final titleText = remote
        ? I18n.tr('sync_conflict.keep_remote')
        : I18n.tr('sync_conflict.keep_local');
    final timeText = _formatTime(item.decidedAt);

    return AppSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.zero,
      color: cardFill,
      elevation: 0,
      boxShadow: const [],
      borderRadius: cardRadius,
      border: Border.all(color: hairline, width: 0.5),
      child: ClipRRect(
        borderRadius: cardRadius,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 13, 14, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final textScaler = MediaQuery.textScalerOf(context);
                      final direction = Directionality.of(context);
                      final defaultStyle = DefaultTextStyle.of(context).style;

                      final titleStyle = defaultStyle.merge(
                        TextStyle(
                          fontWeight: FontWeight.normal,
                          color: titleFg,
                        ),
                      );
                      final titlePainter = TextPainter(
                        text: TextSpan(text: titleText, style: titleStyle),
                        textDirection: direction,
                        textScaler: textScaler,
                      )..layout();

                      final timeStyle = defaultStyle.merge(
                        TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.normal,
                          color: mutedFg,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      );
                      final timePainter = TextPainter(
                        text: TextSpan(text: timeText, style: timeStyle),
                        textDirection: direction,
                        textScaler: textScaler,
                      )..layout();

                      const iconBoxSize = 28.0;
                      const iconGap = 8.0;
                      const minGap = 10.0;
                      const boldSlack = 12.0;
                      final singleLineRowWidth =
                          iconBoxSize +
                          iconGap +
                          titlePainter.width +
                          minGap +
                          timePainter.width +
                          boldSlack;
                      final fitsOnOneRow =
                          constraints.maxWidth >= singleLineRowWidth;

                      titlePainter.dispose();
                      timePainter.dispose();

                      final iconWidget = Container(
                        width: iconBoxSize,
                        height: iconBoxSize,
                        decoration: BoxDecoration(
                          color: squircleBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: accent.withValues(
                              alpha: isDark ? 0.30 : 0.22,
                            ),
                            width: 0.5,
                          ),
                        ),
                        child: Icon(
                          remote
                              ? Icons.cloud_done_outlined
                              : Icons.phone_android_outlined,
                          color: iconFg,
                          size: 16,
                        ),
                      );
                      final titleWidget = Text(
                        titleText,
                        style: TextStyle(
                          fontWeight: FontWeight.normal,
                          color: titleFg,
                        ),
                      );
                      final timeWidget = Text(
                        timeText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.normal,
                          color: mutedFg,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      );

                      if (fitsOnOneRow) {
                        return Row(
                          children: [
                            iconWidget,
                            const SizedBox(width: iconGap),
                            Expanded(child: titleWidget),
                            const SizedBox(width: minGap),
                            timeWidget,
                          ],
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              iconWidget,
                              const SizedBox(width: iconGap),
                              Expanded(child: titleWidget),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Padding(
                            padding: const EdgeInsets.only(
                              left: iconBoxSize + iconGap,
                            ),
                            child: timeWidget,
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.reason,
                    style: TextStyle(
                      color: mutedFg,
                      height: 1.38,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                  if (item.changedFields.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final field in item.changedFields)
                          _FieldChip(field: field, cardBackground: cardBg),
                      ],
                    ),
                  ],
                  const SizedBox(height: 9),
                  Container(height: 0.5, color: _conflictHairlineColor(context)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _InfoChip(
                        label: I18n.tr('sync_conflict.type'),
                        value: item.itemType,
                        cardBackground: cardBg,
                      ),
                      _InfoChip(
                        label: I18n.tr('sync_conflict.item'),
                        value: item.itemId,
                        cardBackground: cardBg,
                      ),
                      if (item.workspaceId.isNotEmpty)
                        _InfoChip(
                          label: I18n.tr('sync_conflict.workspace'),
                          value: item.workspaceId,
                          cardBackground: cardBg,
                        ),
                      if (item.localUpdatedAt.isNotEmpty)
                        _InfoChip(
                          label: I18n.tr('sync_conflict.local'),
                          value: item.localUpdatedAt,
                          cardBackground: cardBg,
                        ),
                      if (item.remoteUpdatedAt.isNotEmpty)
                        _InfoChip(
                          label: I18n.tr('sync_conflict.remote'),
                          value: item.remoteUpdatedAt,
                          cardBackground: cardBg,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 3,
              child: ColoredBox(color: accent),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime value) {
    return I18nDateFormat.shortDateTime(value);
  }
}

class _SyncStatusCard extends StatelessWidget {
  final Color routeBackground;

  const _SyncStatusCard({required this.routeBackground});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CloudSyncProvider?>();
    final status = _SyncStatus.fromProvider(provider);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = status.color(cs);
    final cardFill = _conflictCardFill(context);
    final cardBg = _conflictCompositedCardBg(context, routeBackground);
    final hairline = _conflictHairlineColor(context, accent: accent);

    final squircleBg = Color.alphaBlend(
      accent.withValues(alpha: isDark ? 0.18 : 0.11),
      cardBg,
    );
    final iconFg = _conflictReadableOn(squircleBg, accent);
    final titleFg = _conflictReadableOn(cardBg, cs.onSurface);
    final messageFg = _conflictMutedInk(context, cardBg);

    return AppSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      color: cardFill,
      elevation: 0,
      boxShadow: const [],
      border: Border.all(color: hairline, width: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: squircleBg,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.30 : 0.22),
                    width: 0.5,
                  ),
                ),
                child: Icon(status.icon, size: 17, color: iconFg),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  status.title,
                  style: TextStyle(
                    fontWeight: FontWeight.normal,
                    color: titleFg,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            status.message,
            style: TextStyle(
              color: messageFg,
              height: 1.38,
              fontWeight: FontWeight.normal,
            ),
          ),
          const SizedBox(height: 10),
          Container(height: 0.5, color: _conflictHairlineColor(context)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _InfoChip(
                label: _syncText('自动同步', 'Auto sync'),
                value: status.autoSyncLabel,
                cardBackground: cardBg,
              ),
              _InfoChip(
                label: _syncText('本机改动', 'Local changes'),
                value: status.pendingLabel,
                cardBackground: cardBg,
              ),
              _InfoChip(
                label: _syncText('同步任务', 'Sync task'),
                value: status.syncingLabel,
                cardBackground: cardBg,
              ),
              _InfoChip(
                label: _syncText('远端拉取', 'Remote pull'),
                value: status.remotePullLabel,
                cardBackground: cardBg,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SyncStatus {
  final IconData icon;
  final String title;
  final String message;
  final String autoSyncLabel;
  final String pendingLabel;
  final String syncingLabel;
  final String remotePullLabel;
  final bool hasError;
  final bool hasWarning;

  const _SyncStatus({
    required this.icon,
    required this.title,
    required this.message,
    required this.autoSyncLabel,
    required this.pendingLabel,
    required this.syncingLabel,
    required this.remotePullLabel,
    this.hasError = false,
    this.hasWarning = false,
  });

  factory _SyncStatus.fromProvider(CloudSyncProvider? provider) {
    if (provider == null) {
      return _SyncStatus(
        icon: Icons.sync_disabled_outlined,
        title: _syncText('同步状态未接入', 'Sync status unavailable'),
        message: _syncText(
          '当前页面只能显示已记录的冲突，未读取到云同步运行状态。',
          'Only saved conflicts are available; live sync status could not be read.',
        ),
        autoSyncLabel: _syncText('未知', 'Unknown'),
        pendingLabel: _syncText('未知', 'Unknown'),
        syncingLabel: _syncText('未知', 'Unknown'),
        remotePullLabel: _syncText('未知', 'Unknown'),
        hasWarning: true,
      );
    }
    final error = provider.lastError;
    final unavailableStatus = provider.syncUnavailableStatus;
    final queuedRemotePullStatus = provider.queuedRemotePullStatus;
    final retryStatus = provider.syncRetryStatus;
    final realtimeWarning = provider.lastRealtimeWarning;
    final autoSync = provider.config.autoSync;
    final pendingChanges = provider.hasPendingChanges;
    final syncing = provider.isSyncing;
    final pendingLabel = pendingChanges
        ? _syncText('待上传', 'Pending upload')
        : _syncText('无待上传', 'No pending uploads');
    final autoSyncLabel = autoSync
        ? _syncText('开启', 'On')
        : _syncText('关闭', 'Off');
    final syncingLabel = syncing
        ? _syncText('同步中', 'Syncing')
        : _syncText('空闲', 'Idle');
    final remotePullLabel = queuedRemotePullStatus == null
        ? _syncText('无排队', 'None queued')
        : _syncText('已排队', 'Queued');
    if (unavailableStatus != null) {
      final title = !provider.isCloudSyncV2Enabled
          ? _syncText('云同步暂不可用', 'Cloud sync unavailable')
          : provider.isSyncSuspended
          ? _syncText('云同步已暂停', 'Cloud sync paused')
          : !provider.hasAuthenticatedClient
          ? _syncText('未登录云同步账号', 'Sign in to cloud sync')
          : provider.isBackupDisabledByServer
          ? _syncText('云端备份已关闭', 'Cloud backup disabled')
          : _syncText('云同步暂不可用', 'Cloud sync unavailable');
      return _SyncStatus(
        icon: Icons.sync_disabled_outlined,
        title: title,
        message: pendingChanges
            ? '$unavailableStatus ${_syncText('本机改动已保存在本机；恢复云同步条件后才会上传。', 'Changes are saved on this device and will upload when cloud sync is available.')}'
            : unavailableStatus,
        autoSyncLabel: autoSyncLabel,
        pendingLabel: pendingLabel,
        syncingLabel: syncingLabel,
        remotePullLabel: remotePullLabel,
        hasWarning: true,
      );
    }
    if (error != null) {
      return _SyncStatus(
        icon: Icons.error_outline,
        title: pendingChanges
            ? _syncText('本机改动同步未完成', 'Local changes not synced')
            : _syncText('云同步上次未完成', 'Last cloud sync incomplete'),
        message: pendingChanges
            ? '$error\n${_syncText('本机改动已保留，稍后会自动重试。', 'Local changes are retained and will retry automatically.')}'
            : error,
        autoSyncLabel: autoSyncLabel,
        pendingLabel: pendingLabel,
        syncingLabel: syncingLabel,
        remotePullLabel: remotePullLabel,
        hasError: true,
      );
    }
    if (queuedRemotePullStatus != null) {
      return _SyncStatus(
        icon: Icons.cloud_queue_outlined,
        title: _syncText('远端更新已排队', 'Remote updates queued'),
        message: queuedRemotePullStatus,
        autoSyncLabel: autoSyncLabel,
        pendingLabel: pendingLabel,
        syncingLabel: syncingLabel,
        remotePullLabel: _syncText('已排队', 'Queued'),
        hasWarning: true,
      );
    }
    if (syncing) {
      return _SyncStatus(
        icon: Icons.sync_outlined,
        title: _syncText('正在同步', 'Syncing'),
        message: _syncText(
          '正在同步本机改动或拉取云端更新，完成后会刷新本机展示。',
          'Uploading local changes or fetching cloud updates. This page will update when sync finishes.',
        ),
        autoSyncLabel: autoSyncLabel,
        pendingLabel: pendingLabel,
        syncingLabel: _syncText('同步中', 'Syncing'),
        remotePullLabel: _syncText('无排队', 'None queued'),
      );
    }
    if (!autoSync && pendingChanges) {
      return _SyncStatus(
        icon: Icons.sync_disabled_outlined,
        title: _syncText('本机改动未自动上传', 'Automatic upload is off'),
        message: _syncText(
          '本机保存已完成；自动同步关闭期间不会上传。重新开启后会继续同步。',
          'Saved on this device. Changes will upload when automatic sync is enabled again.',
        ),
        autoSyncLabel: _syncText('关闭', 'Off'),
        pendingLabel: _syncText('待上传', 'Pending upload'),
        syncingLabel: _syncText('空闲', 'Idle'),
        remotePullLabel: _syncText('无排队', 'None queued'),
        hasWarning: true,
      );
    }
    if (pendingChanges) {
      return _SyncStatus(
        icon: Icons.upload_file_outlined,
        title: _syncText('本机改动待上传', 'Local changes pending upload'),
        message: _syncText(
          '本机保存已完成，云同步会在后台同步到云端；失败会保留重试，不影响本机数据。',
          'Saved on this device. Changes will upload in the background; failed syncs retain local data for retry.',
        ),
        autoSyncLabel: autoSyncLabel,
        pendingLabel: _syncText('待上传', 'Pending upload'),
        syncingLabel: _syncText('空闲', 'Idle'),
        remotePullLabel: _syncText('无排队', 'None queued'),
        hasWarning: true,
      );
    }
    if (retryStatus != null) {
      return _SyncStatus(
        icon: Icons.cloud_sync_outlined,
        title: _syncText('云同步等待重试', 'Cloud sync awaiting retry'),
        message: autoSync
            ? retryStatus
            : _syncText(
                '云同步上次未完成；自动同步关闭期间不会重试。重新开启后会继续同步。',
                'Last sync was incomplete. It will retry when automatic sync is enabled again.',
              ),
        autoSyncLabel: autoSyncLabel,
        pendingLabel: _syncText('无待上传', 'No pending uploads'),
        syncingLabel: _syncText('空闲', 'Idle'),
        remotePullLabel: remotePullLabel,
        hasWarning: true,
      );
    }
    if (realtimeWarning != null) {
      return _SyncStatus(
        icon: Icons.wifi_tethering_error_rounded,
        title: _syncText('实时同步使用轮询兜底', 'Live sync using polling'),
        message: realtimeWarning,
        autoSyncLabel: autoSyncLabel,
        pendingLabel: _syncText('无待上传', 'No pending uploads'),
        syncingLabel: _syncText('空闲', 'Idle'),
        remotePullLabel: _syncText('无排队', 'None queued'),
        hasWarning: true,
      );
    }
    if (!autoSync) {
      return _SyncStatus(
        icon: Icons.sync_disabled_outlined,
        title: _syncText('自动同步已关闭', 'Automatic sync is off'),
        message: _syncText(
          '本机数据仍可使用；重新开启自动同步后才会继续上传本机改动和拉取远端更新。',
          'Local data is available. Enable automatic sync to upload changes and fetch remote updates.',
        ),
        autoSyncLabel: _syncText('关闭', 'Off'),
        pendingLabel: _syncText('无待上传', 'No pending uploads'),
        syncingLabel: _syncText('空闲', 'Idle'),
        remotePullLabel: _syncText('无排队', 'None queued'),
        hasWarning: true,
      );
    }
    return _SyncStatus(
      icon: Icons.cloud_done_outlined,
      title: _syncText('云同步正常', 'Cloud sync up to date'),
      message: _syncText(
        '没有待上传改动，也没有等待处理的远端更新。',
        'No local changes to upload or remote updates waiting to be applied.',
      ),
      autoSyncLabel: _syncText('开启', 'On'),
      pendingLabel: _syncText('无待上传', 'No pending uploads'),
      syncingLabel: _syncText('空闲', 'Idle'),
      remotePullLabel: _syncText('无排队', 'None queued'),
    );
  }

  Color color(ColorScheme cs) {
    if (hasError) return cs.error;
    if (hasWarning) return DesignTokens.defaultWarning;
    return cs.primary;
  }
}

class _FieldChip extends StatelessWidget {
  final String field;
  final Color cardBackground;

  const _FieldChip({required this.field, required this.cardBackground});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.16 : 0.09),
      cardBackground,
    );
    final fg = _conflictReadableOn(bg, cs.primary);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: cs.primary.withValues(alpha: isDark ? 0.30 : 0.22),
          width: 0.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.edit_note_outlined,
            size: 13,
            color: fg,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              '${_syncText('字段', 'Field')}: $field',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.normal,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _syncText(String zh, String en) =>
    I18n.current == AppLocale.en ? en : zh;

class _InfoChip extends StatelessWidget {
  final String label;
  final String value;
  final Color cardBackground;

  const _InfoChip({
    required this.label,
    required this.value,
    required this.cardBackground,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.30 : 0.46),
      cardBackground,
    );
    final fg = _conflictReadableOn(bg, cs.onSurfaceVariant);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: _conflictHairlineColor(context),
          width: 0.5,
        ),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.normal,
          color: fg,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
