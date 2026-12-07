import 'package:duoyi/desktop_web/desktop_embedded_scope.dart';

import '../core/almanac_locale_format.dart';
import '../core/design_tokens.dart' show AppSurfaceStyle, DesignTokens;
import '../core/desktop_tokens.dart';
import '../core/reminder_editor_ui_copy.dart';
import '../widgets/brand_background.dart';
import '../core/date_item_ui_copy.dart';
import '../services/date_item_action_origin.dart';
import '../widgets/date_item_feedback.dart';
import '../widgets/app_date_format.dart';
import 'package:flutter/material.dart';
import '../core/i18n.dart';
import '../core/i18n_date_format.dart';
import 'package:provider/provider.dart';
import '../models/anniversary.dart';
import '../models/goal.dart'
    show ReminderKind, normalizeUserSelectableReminderKind;
import '../providers/anniversary_provider.dart';
import '../providers/notification_service.dart';
import '../services/alarm_service.dart';
import '../services/local_notifications.dart';
import '../core/lunar_calendar.dart';
import '../widgets/app_date_picker.dart';
import '../widgets/app_time_picker.dart';
import '../widgets/empty_state.dart';
import '../widgets/surface_components.dart';

Color _anniversaryCardSurface(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  final surfaceStyle = appSurfaceStyleOf(context);
  if (isDark) {
    return Color.alphaBlend(
      Colors.white.withValues(alpha: 0.055),
      cs.surface,
    );
  }
  if (surfaceStyle == AppSurfaceStyle.liquidGlass) {
    return Color.alphaBlend(
      Colors.white.withValues(alpha: 0.80),
      cs.surface,
    );
  }
  return cs.surface;
}

Color _anniversaryGroupSurface(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  return Color.alphaBlend(
    cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.24 : 0.34),
    _anniversaryCardSurface(context),
  );
}

Color _anniversaryReadableOn(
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

Color _anniversaryMutedInk(BuildContext context, Color background) {
  final cs = Theme.of(context).colorScheme;
  final preferred = Color.alphaBlend(
    cs.onSurface.withValues(alpha: 0.70),
    background,
  );
  return _anniversaryReadableOn(background, preferred);
}

Color _anniversaryHairlineColor(BuildContext context, {Color? accent}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final cs = theme.colorScheme;
  final base = isDark
      ? cs.outlineVariant.withValues(alpha: 0.26)
      : const Color(0xFFD6DDE8);
  return accent == null ? base : Color.lerp(base, accent, 0.22)!;
}

String _formatAnniversaryAdvance(int days) {
  if (ReminderEditorUiCopy.isEn && days > 0) {
    return ReminderEditorUiCopy.advanceDurationSummary(
      ReminderEditorUiCopy.durationLabel(days * 1440),
    );
  }
  return '${I18n.tr('countdown.reminder.before_prefix')}$days${I18n.tr('countdown.reminder.before_suffix')}';
}

Future<void> showAnniversaryEditor(
  BuildContext context, {
  Anniversary? item,
  AnniversaryType? fixedType,
}) {
  final editorType =
      item?.type ??
      (fixedType == AnniversaryType.normal
          ? AnniversaryType.memorial
          : fixedType);
  return showAppModalSheet<void>(
    context: context,
    builder: (_) => _AnniversaryEditSheet(editing: item, fixedType: editorType),
  );
}

class AnniversaryScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  final int initialTab;
  final AnniversaryType? fixedType;
  final String? initialAnniversaryId;

  const AnniversaryScreen({
    super.key,
    this.initialTab = 0,
    this.fixedType,
    this.initialAnniversaryId,
  });

  @override
  State<AnniversaryScreen> createState() => _AnniversaryScreenState();
}

class _AnniversaryScreenState extends State<AnniversaryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  late int _tabIndex;
  bool _openedInitialAnniversary = false;

  @override
  void initState() {
    super.initState();
    I18n.localeListenable.addListener(_localeChanged);
    final fixedType = widget.fixedType;
    final initialIndex = fixedType == null
        ? widget.initialTab.clamp(0, 2)
        : switch (fixedType) {
            AnniversaryType.birthday => 1,
            AnniversaryType.memorial => 2,
            AnniversaryType.normal => 0,
            AnniversaryType.custom => 0,
          };
    _tabs = TabController(length: 3, initialIndex: initialIndex, vsync: this);
    _tabIndex = _tabs.index;
    _tabs.addListener(_handleTabChanged);
  }

  void _localeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_localeChanged);
    _tabs.removeListener(_handleTabChanged);
    _tabs.dispose();
    super.dispose();
  }

  void _handleTabChanged() {
    if (_tabIndex == _tabs.index) return;
    setState(() => _tabIndex = _tabs.index);
  }

  String get _title {
    switch (_tabIndex) {
      case 1:
        return I18n.tr('anniversary.birthday');
      case 2:
        return I18n.tr('anniversary.title');
      default:
        return I18n.tr('anniversary.title');
    }
  }

  List<Anniversary> _filter(AnniversaryProvider p, int idx) {
    switch (idx) {
      case 0:
        return p.items;
      case 1:
        return p.items
            .where((e) => e.type == AnniversaryType.birthday)
            .toList();
      case 2:
        return p.items
            .where((e) => e.type == AnniversaryType.memorial)
            .toList();
      default:
        return p.items;
    }
  }

  void _openInitialAnniversaryIfNeeded(AnniversaryProvider provider) {
    if (_openedInitialAnniversary) return;
    final id = widget.initialAnniversaryId;
    if (id == null || id.isEmpty) return;
    final index = provider.items.indexWhere((item) => item.id == id);
    if (index < 0) return;
    _openedInitialAnniversary = true;
    final origin = DateItemActionOrigin.anniversary(context);
    final item = provider.items[index];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!origin.isCurrent()) return;
      showAnniversaryEditor(context, item: item, fixedType: item.type);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AnniversaryProvider>();
    final actionOrigin = DateItemActionOrigin.anniversary(context);
    void add() {
      if (actionOrigin.isCurrent()) _showAddDialog(context);
    }

    _openInitialAnniversaryIfNeeded(provider);
    final theme = Theme.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final routeBackground = theme.brightness == Brightness.dark
        ? cs.surface
        : cs.surfaceContainerLowest;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final fixedType = widget.fixedType;
    final fixedList = fixedType == null
        ? null
        : provider.items.where((e) => e.type == fixedType).toList();
    final canAdd = fixedType != AnniversaryType.normal;
    final fixedTitle = fixedType == null
        ? _title
        : switch (fixedType) {
            AnniversaryType.birthday => I18n.tr('anniversary.birthday'),
            AnniversaryType.memorial => I18n.tr('anniversary.title'),
            AnniversaryType.normal => I18n.tr('countdown.title'),
            AnniversaryType.custom => I18n.tr('anniversary.custom'),
          };
    final fabFg = appReadableForeground(
      cs.primary,
      isDark ? const Color(0xFF111827) : Colors.white,
    );

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : routeBackground,
      appBar: AppBar(
        title: Text(fixedTitle),
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        backgroundColor: routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
        bottom: fixedType == null
            ? TabBar(
                controller: _tabs,
                labelStyle: appSecondaryMenuItemTextStyle(context),
                unselectedLabelStyle: appSecondaryMenuItemTextStyle(context),
                labelColor: cs.onSurface,
                unselectedLabelColor: _anniversaryMutedInk(
                  context,
                  routeBackground,
                ),
                indicatorColor: cs.primary,
                dividerColor: _anniversaryHairlineColor(context),
                dividerHeight: 0.5,
                tabs: [
                  Tab(text: I18n.tr('anniversary.tab.all')),
                  Tab(text: I18n.tr('anniversary.birthday')),
                  Tab(text: I18n.tr('anniversary.title')),
                ],
              )
            : null,
        actions: [
          IconButton(
            icon: const Icon(Icons.today_outlined),
            tooltip: I18n.tr('anniversary.upcoming_30_days'),
            onPressed: () {
              if (actionOrigin.isCurrent()) _showUpcoming(context, provider);
            },
          ),
        ],
      ),
      body: ColoredBox(
        color: isLiquidGlass
            ? Colors.transparent
            : routeBackground.withValues(alpha: 0.92),
        child: AppSecondaryControlTheme(
          child: fixedList == null
              ? TabBarView(
                  controller: _tabs,
                  children: List.generate(3, (i) {
                    return _AnniversaryList(
                      items: _filter(provider, i),
                      onAdd: canAdd ? add : null,
                    );
                  }),
                )
              : _AnniversaryList(
                  items: fixedList,
                  onAdd: canAdd ? add : null,
                  fixedType: fixedType,
                ),
        ),
      ),
      floatingActionButton: canAdd
          ? FloatingActionButton.extended(
              heroTag: 'anniversary_add_fab',
              onPressed: add,
              elevation: 0,
              highlightElevation: 0,
              icon: const Icon(Icons.add),
              label: Text(I18n.tr('action.add')),
              backgroundColor: cs.primary,
              foregroundColor: fabFg,
            )
          : null,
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

  void _showUpcoming(BuildContext context, AnniversaryProvider p) {
    final up = p.upcoming;
    showAppModalSheet(
      context: context,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final isDark = theme.brightness == Brightness.dark;
        final cardBg = _anniversaryCardSurface(sheetContext);
        final datePattern = AppDateFormat.patternOf(sheetContext);
        return AppModalSheet(
          title: I18n.tr('anniversary.upcoming_30_days'),
          child: up.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      I18n.tr('anniversary.upcoming_empty'),
                      style: appSecondaryControlTextStyle(sheetContext)
                          .copyWith(color: _anniversaryMutedInk(sheetContext, cardBg)),
                    ),
                  ),
                )
              : Material(
                  color: _anniversaryGroupSurface(sheetContext),
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: _anniversaryHairlineColor(sheetContext),
                      width: 0.5,
                    ),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: up.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 0.5,
                      thickness: 0.5,
                      color: _anniversaryHairlineColor(sheetContext),
                    ),
                    itemBuilder: (itemContext, index) {
                      final a = up[index];
                      final accent = Color(a.colorValue);
                      final groupBg = _anniversaryGroupSurface(itemContext);
                      final badgeBg = Color.alphaBlend(
                        accent.withValues(alpha: isDark ? 0.18 : 0.12),
                        groupBg,
                      );
                      final badgeFg = _anniversaryReadableOn(badgeBg, accent);
                      final itemTheme = Theme.of(itemContext);
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(vertical: 2),
                        leading: Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.22),
                              width: 0.5,
                            ),
                          ),
                          child: Text(
                            '${a.daysRemaining}',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: badgeFg,
                              fontWeight: FontWeight.normal,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        title: Text(
                          a.title,
                          style: appSecondaryMenuItemTextStyle(
                            itemContext,
                          ).copyWith(color: itemTheme.colorScheme.onSurface),
                        ),
                        subtitle: Text(
                          '${I18nDateFormat.date(a.nextOccurrence, pattern: datePattern)}'
                          '${a.yearsPassed != null ? ' · ${I18n.tr('anniversary.occurrence.prefix')}${a.yearsPassed! + 1}${I18n.tr('anniversary.occurrence.suffix')}' : ''}',
                          style: appSecondaryControlLabelStyle(itemContext)
                              .copyWith(
                                color: _anniversaryMutedInk(
                                  itemContext,
                                  groupBg,
                                ),
                              ),
                        ),
                      );
                    },
                  ),
                ),
        );
      },
    );
  }

  void _showAddDialog(BuildContext context) {
    showAnniversaryEditor(
      context,
      fixedType: widget.fixedType ?? _typeForTab ?? AnniversaryType.memorial,
    );
  }

  AnniversaryType? get _typeForTab {
    return switch (_tabIndex) {
      1 => AnniversaryType.birthday,
      2 => AnniversaryType.memorial,
      _ => null,
    };
  }
}

class BirthdayScreen extends StatelessWidget
    implements LocaleStatePreservingRoute {
  final String? initialAnniversaryId;

  const BirthdayScreen({super.key, this.initialAnniversaryId});

  @override
  Widget build(BuildContext context) {
    return AnniversaryScreen(
      fixedType: AnniversaryType.birthday,
      initialAnniversaryId: initialAnniversaryId,
    );
  }
}

class MemorialAnniversaryScreen extends StatelessWidget
    implements LocaleStatePreservingRoute {
  final String? initialAnniversaryId;

  const MemorialAnniversaryScreen({super.key, this.initialAnniversaryId});

  @override
  Widget build(BuildContext context) {
    return AnniversaryScreen(
      fixedType: AnniversaryType.memorial,
      initialAnniversaryId: initialAnniversaryId,
    );
  }
}

enum _AnniversaryQuickFilter { all, soon30, lunar, pinned }

class _AnniversaryList extends StatefulWidget {
  final List<Anniversary> items;
  final VoidCallback? onAdd;
  final AnniversaryType? fixedType;

  const _AnniversaryList({
    required this.items,
    required this.onAdd,
    this.fixedType,
  });

  @override
  State<_AnniversaryList> createState() => _AnniversaryListState();
}

class _AnniversaryListState extends State<_AnniversaryList> {
  _AnniversaryQuickFilter _filter = _AnniversaryQuickFilter.all;

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final onAdd = widget.onAdd;
    final fixedType = widget.fixedType;
    final name = fixedType?.name ?? 'all';
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final compactHeight = MediaQuery.sizeOf(context).height < 500;
    final titleStyle = appSecondaryRouteTitleTextStyle(context);
    final cardSurface = _anniversaryCardSurface(context);
    final upcoming = items.where((item) => item.daysRemaining >= 0).toList()
      ..sort((a, b) => a.daysRemaining.compareTo(b.daysRemaining));
    final nearest = upcoming.isEmpty ? null : upcoming.first;
    final soonCount = items
        .where((item) => item.daysRemaining >= 0 && item.daysRemaining <= 30)
        .length;
    final lunarCount = items
        .where((item) => item.calendarType == AnniversaryCalendarType.lunar)
        .length;
    final pinnedCount = items.where((item) => item.isPinned).length;
    final filtered = switch (_filter) {
      _AnniversaryQuickFilter.all => items,
      _AnniversaryQuickFilter.soon30 =>
        items
            .where((item) => item.daysRemaining >= 0 && item.daysRemaining <= 30)
            .toList(),
      _AnniversaryQuickFilter.lunar =>
        items
            .where((item) => item.calendarType == AnniversaryCalendarType.lunar)
            .toList(),
      _AnniversaryQuickFilter.pinned =>
        items.where((item) => item.isPinned).toList(),
    };
    final spotlightAccent = fixedType == AnniversaryType.birthday
        ? const Color(0xFFD97757)
        : cs.primary;
    final spotlightBg = Color.alphaBlend(
      spotlightAccent.withValues(alpha: isDark ? 0.16 : 0.10),
      cardSurface,
    );
    final spotlightIconFg = _anniversaryReadableOn(
      spotlightBg,
      spotlightAccent,
    );
    final totalSquircleBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.16 : 0.10),
      cardSurface,
    );
    final soonAccent = isDark
        ? DesignTokens.todoDueSoonDark
        : DesignTokens.defaultWarning;
    final soonSquircleBg = Color.alphaBlend(
      soonAccent.withValues(alpha: isDark ? 0.16 : 0.10),
      cardSurface,
    );
    final unselectedChipBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.34 : 0.48),
      cardSurface,
    );
    final selectedChipBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.22 : 0.12),
      cardSurface,
    );
    final unselectedChipFg = _anniversaryReadableOn(
      unselectedChipBg,
      cs.onSurfaceVariant,
    );
    final selectedChipFg = _anniversaryReadableOn(selectedChipBg, cs.primary);
    final chipItems = <(_AnniversaryQuickFilter, String, int)>[
      (_AnniversaryQuickFilter.all, I18n.tr('anniversary.tab.all'), items.length),
      (
        _AnniversaryQuickFilter.soon30,
        I18n.tr('anniversary.summary.within_30_days'),
        soonCount,
      ),
      if (lunarCount > 0 || _filter == _AnniversaryQuickFilter.lunar)
        (
          _AnniversaryQuickFilter.lunar,
          I18n.tr('calendar.lunar'),
          lunarCount,
        ),
      if (pinnedCount > 0 || _filter == _AnniversaryQuickFilter.pinned)
        (
          _AnniversaryQuickFilter.pinned,
          I18n.tr('countdown.status.pinned'),
          pinnedCount,
        ),
    ];

    final listTitle = fixedType == AnniversaryType.birthday
        ? I18n.tr('anniversary.birthday')
        : fixedType == AnniversaryType.memorial
        ? I18n.tr('anniversary.title')
        : I18n.tr('anniversary.title');
    return items.isEmpty
        ? Padding(
            padding: EdgeInsets.only(
              bottom: onAdd == null ? 0 : (compactHeight ? 24 : 56),
            ),
            child: EmptyState(
              key: ValueKey('anniversary_fixed_$name'),
              icon: fixedType == AnniversaryType.birthday
                  ? Icons.cake_outlined
                  : Icons.event_outlined,
              message: I18n.tr('anniversary.empty'),
              subtitle: fixedType == AnniversaryType.normal
                  ? null
                  : I18n.tr('anniversary.list.subtitle'),
              actionLabel: onAdd == null ? null : I18n.tr('action.add'),
              onAction: onAdd,
            ),
          )
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: DesktopTokens.secondaryMaxContentWidth,
              ),
              child: CustomScrollView(
                key: ValueKey('anniversary_fixed_$name'),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      12,
                      compactHeight ? 8 : 12,
                      12,
                      0,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppSurfaceCard(
                            color: cardSurface,
                            elevation: 0,
                            boxShadow: const [],
                            padding: EdgeInsets.all(compactHeight ? 12 : 14),
                            border: _anniversaryCardBorder(context),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: compactHeight ? 34 : 40,
                                      height: compactHeight ? 34 : 40,
                                      decoration: BoxDecoration(
                                        color: spotlightBg,
                                        borderRadius: BorderRadius.circular(11),
                                        border: Border.all(
                                          color: spotlightAccent.withValues(
                                            alpha: 0.20,
                                          ),
                                          width: 0.5,
                                        ),
                                      ),
                                      child: Icon(
                                        fixedType == AnniversaryType.birthday
                                            ? Icons.cake_outlined
                                            : Icons.favorite_border_rounded,
                                        color: spotlightIconFg,
                                        size: compactHeight ? 19 : 21,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(listTitle, style: titleStyle),
                                          const SizedBox(height: 3),
                                          Text(
                                            nearest == null
                                                ? I18n.tr(
                                                    'countdown.nearest.empty',
                                                  )
                                                : '${I18n.tr('countdown.nearest.prefix')}${nearest.title} · '
                                                      '${I18n.tr('countdown.nearest.days_prefix')}${nearest.daysRemaining} '
                                                      '${I18n.tr('unit.day')}',
                                            softWrap: true,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: _anniversaryMutedInk(
                                                    context,
                                                    cardSurface,
                                                  ),
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    vertical: compactHeight ? 8 : 10,
                                  ),
                                  child: Container(
                                    height: 0.5,
                                    color: _anniversaryHairlineColor(context),
                                  ),
                                ),
                                _AnniversarySummaryStats(
                                  dividerColor: _anniversaryHairlineColor(
                                    context,
                                  ),
                                  total: _AnniversarySummaryStat(
                                    key: const ValueKey(
                                      'anniversary_summary_total',
                                    ),
                                    label: I18n.tr('countdown.summary.total'),
                                    value: '${items.length}',
                                    icon: Icons.layers_outlined,
                                    squircleBg: totalSquircleBg,
                                    color: _anniversaryReadableOn(
                                      totalSquircleBg,
                                      cs.primary,
                                    ),
                                    cardSurface: cardSurface,
                                  ),
                                  soon: _AnniversarySummaryStat(
                                    key: const ValueKey(
                                      'anniversary_summary_within_30_days',
                                    ),
                                    label: I18n.tr(
                                      'anniversary.summary.within_30_days',
                                    ),
                                    value: '$soonCount',
                                    icon: Icons.auto_awesome_outlined,
                                    squircleBg: soonSquircleBg,
                                    color: _anniversaryReadableOn(
                                      soonSquircleBg,
                                      soonAccent,
                                    ),
                                    cardSurface: cardSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: compactHeight ? 8 : 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final (filter, label, count)
                                    in chipItems) ...[
                                  if (filter != chipItems.first.$1)
                                    const SizedBox(width: 6),
                                  ChoiceChip(
                                    key: ValueKey(
                                      'anniversary_filter_${filter.name}',
                                    ),
                                    label: Text(
                                      '$label · $count',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: _filter == filter
                                            ? selectedChipFg
                                            : unselectedChipFg,
                                        fontWeight: FontWeight.normal,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    selected: _filter == filter,
                                    showCheckmark: false,
                                    onSelected: (_) => setState(
                                      () => _filter = _filter == filter &&
                                              filter !=
                                                  _AnniversaryQuickFilter.all
                                          ? _AnniversaryQuickFilter.all
                                          : filter,
                                    ),
                                    backgroundColor: unselectedChipBg,
                                    selectedColor: selectedChipBg,
                                    side: BorderSide(
                                      color: _filter == filter
                                          ? cs.primary.withValues(
                                              alpha: isDark ? 0.44 : 0.32,
                                            )
                                          : _anniversaryHairlineColor(context),
                                      width: 0.5,
                                    ),
                                    shape: const StadiumBorder(),
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: compactHeight ? 2 : 4,
                                    ),
                                    labelPadding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    visualDensity: const VisualDensity(
                                      horizontal: -2,
                                      vertical: -2,
                                    ),
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          SizedBox(height: compactHeight ? 8 : 10),
                          AppSectionHeader(
                            title: I18n.current == AppLocale.en
                                ? '$listTitle ${I18n.tr('anniversary.list.suffix')}'
                                : '$listTitle${I18n.tr('anniversary.list.suffix')}',
                            padding: EdgeInsets.fromLTRB(
                              4,
                              0,
                              4,
                              compactHeight ? 6 : 8,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      12,
                      0,
                      12,
                      MediaQuery.paddingOf(context).bottom + 88,
                    ),
                    sliver: SliverList.builder(
                      itemCount: filtered.isEmpty ? 2 : filtered.length + 1,
                      itemBuilder: (context, index) {
                        if (filtered.isEmpty) {
                          if (index == 1) return const SizedBox(height: 20);
                          return AppSurfaceCard(
                            color: cardSurface,
                            elevation: 0,
                            boxShadow: const [],
                            border: _anniversaryCardBorder(context),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 20,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  I18n.tr('anniversary.upcoming_empty'),
                                  textAlign: TextAlign.center,
                                  style: appSecondaryControlTextStyle(context)
                                      .copyWith(
                                        color: _anniversaryMutedInk(
                                          context,
                                          cardSurface,
                                        ),
                                      ),
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  onPressed: () => setState(
                                    () => _filter = _AnniversaryQuickFilter.all,
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(44, 44),
                                    side: BorderSide(
                                      color: _anniversaryHairlineColor(context),
                                      width: 0.5,
                                    ),
                                  ),
                                  child: Text(I18n.tr('anniversary.tab.all')),
                                ),
                              ],
                            ),
                          );
                        }
                        if (index == filtered.length) {
                          return const SizedBox(height: 20);
                        }
                        final item = filtered[index];
                        final origin = DateItemActionOrigin.anniversary(context);
                        return _AnniversaryCard(
                          key: ValueKey((origin.identity, item.id)),
                          item: item,
                          origin: origin,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
  }
}

class _AnniversarySummaryStats extends StatelessWidget {
  final _AnniversarySummaryStat total;
  final _AnniversarySummaryStat soon;
  final Color dividerColor;

  const _AnniversarySummaryStats({
    required this.total,
    required this.soon,
    required this.dividerColor,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 220.0;
        final twoCols =
            width >= 200 && MediaQuery.textScalerOf(context).scale(13) < 23;
        if (twoCols) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: total),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Container(width: 0.5, color: dividerColor),
                ),
                Expanded(child: soon),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            total,
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Container(height: 0.5, color: dividerColor),
            ),
            soon,
          ],
        );
      },
    );
  }
}

class _AnniversarySummaryStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color squircleBg;
  final Color color;
  final Color cardSurface;

  const _AnniversarySummaryStat({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.squircleBg,
    required this.color,
    required this.cardSurface,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final labelInk = _anniversaryMutedInk(context, cardSurface);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: squircleBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: color.withValues(alpha: 0.16),
                  width: 0.5,
                ),
              ),
              child: Icon(icon, size: 14, color: color),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                value,
                softWrap: true,
                style: appSecondaryRouteTitleTextStyle(context).copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.normal,
                  color: cs.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          label,
          softWrap: true,
          style: appSecondaryControlLabelStyle(
            context,
          ).copyWith(color: labelInk, fontWeight: FontWeight.normal),
        ),
      ],
    );
  }
}

Border _anniversaryCardBorder(BuildContext context, {Color? accent}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final surfaceStyle = appSurfaceStyleOf(context);
  final cs = theme.colorScheme;
  final base = isDark
      ? cs.outlineVariant.withValues(alpha: 0.28)
      : const Color(0xFFD6DDE8);
  final fallback = Border.all(
    color: accent == null ? base : Color.lerp(base, accent, 0.24)!,
    width: 0.5,
  );
  if (surfaceStyle == AppSurfaceStyle.liquidGlass) {
    return surfaceStyle?.cardBorder ?? fallback;
  }
  return fallback;
}

class _AnniversaryCard extends StatefulWidget {
  final Anniversary item;

  final DateItemActionOrigin origin;

  const _AnniversaryCard({super.key, required this.item, required this.origin});

  @override
  State<_AnniversaryCard> createState() => _AnniversaryCardState();
}

class _AnniversaryCardState extends State<_AnniversaryCard>
    with DateItemMutationState<_AnniversaryCard> {
  static const double _swipeActionWidth = 82;
  static const double _swipeOpenThreshold = 32;

  double _swipeOffset = 0;
  bool _dragging = false;

  bool get _swipeOpen => _swipeOffset > 0;

  Anniversary get item => widget.item;

  @override
  void didUpdateWidget(covariant _AnniversaryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.item.id != oldWidget.item.id) {
      _swipeOffset = 0;
      _dragging = false;
    }
  }

  String _typeLabel() => switch (widget.item.type) {
    AnniversaryType.birthday => '🎂 ${I18n.tr('anniversary.birthday')}',
    AnniversaryType.memorial => '💞 ${I18n.tr('anniversary.title')}',
    AnniversaryType.normal => '⏰ ${I18n.tr('anniversary.countdown_short')}',
    AnniversaryType.custom => '🔁 ${I18n.tr('anniversary.custom')}',
  };

  void _closeSwipe() {
    if (!_swipeOpen || !mounted) return;
    setState(() => _swipeOffset = 0);
  }

  Future<void> _confirmDelete(BuildContext context) => runDateItemMutation(
    origin: widget.origin,
    failure: () => DateItemUiCopy.deleteFailed,
    confirm: (operation) =>
        confirmDateItemDeletion(operation, widget.item.title),
    write: (operation) => widget.origin.anniversaries.delete(
      widget.item.id,
      canWrite: operation.isCurrent,
    ),
    onCommitted: _closeSwipe,
  );

  Future<void> _setPinned() {
    final id = widget.item.id;
    final pinned = !widget.item.isPinned;
    final origin = widget.origin;
    return runDateItemMutation(
      origin: origin,
      failure: () => DateItemUiCopy.pinFailed,
      write: (operation) => origin.anniversaries.setPinned(
        id,
        pinned,
        canWrite: operation.isCurrent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final color = Color(item.colorValue);
    final days = item.daysRemaining;
    final isPast = item.type == AnniversaryType.normal && days < 0;
    final next = item.nextOccurrence;
    final lunar = LunarCalendar.fromSolar(next);
    final titleStyle = appSecondaryRouteTitleTextStyle(context);
    final cardSurface = _anniversaryCardSurface(context);
    final metaStyle = appSecondaryControlLabelStyle(
      context,
    ).copyWith(color: _anniversaryMutedInk(context, cardSurface));

    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final hairlineBase = isDark
        ? cs.outlineVariant.withValues(alpha: 0.26)
        : const Color(0xFFD6DDE8);
    final hairlineBorder = Border.all(
      color: Color.lerp(hairlineBase, color, isPast ? 0.10 : 0.22)!,
      width: 0.45,
    );
    final cardBorder = surfaceStyle == AppSurfaceStyle.liquidGlass
        ? (surfaceStyle?.cardBorder ??
              Border.all(color: color.withValues(alpha: 0.12), width: 0.45))
        : hairlineBorder;
    final badgeBg = Color.alphaBlend(
      color.withValues(alpha: isDark ? 0.14 : 0.08),
      cardSurface,
    );
    final badgeInk = _anniversaryReadableOn(badgeBg, color);
    final badgeMetaInk = _anniversaryMutedInk(context, badgeBg);
    final pinInk = _anniversaryReadableOn(cardSurface, color);

    final content = InkWell(
      onTap: _swipeOpen
          ? _closeSwipe
          : () {
              if (!mounted || !widget.origin.isCurrent()) return;
              showAnniversaryEditor(context, item: item, fixedType: item.type);
            },
      onLongPress: _setPinned,
      borderRadius: BorderRadius.circular(14),
      child: AppSurfaceCard(
        margin: const EdgeInsets.only(bottom: 12),
        padding: EdgeInsets.zero,
        color: cardSurface,
        elevation: 0,
        boxShadow: const [],
        borderRadius: BorderRadius.circular(14),
        border: cardBorder,
        child: Stack(
          children: [
            Positioned.fill(
              right: null,
              child: Container(
                width: 5,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isPast ? 0.42 : 0.78),
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(14),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stacked =
                      constraints.maxWidth < 330 ||
                      MediaQuery.textScalerOf(context).scale(14) > 20;
                  return Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: stacked
                            ? constraints.maxWidth
                            : constraints.maxWidth - 124,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (item.isPinned)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 2,
                                      right: 6,
                                    ),
                                    child: Icon(
                                      Icons.push_pin,
                                      size: 14,
                                      color: pinInk,
                                    ),
                                  ),
                                Expanded(
                                  child: Text(
                                    item.title,
                                    style: titleStyle,
                                    softWrap: true,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                _AnniversaryPill(
                                  label: _typeLabel(),
                                  color: color,
                                ),
                                if (item.calendarType ==
                                    AnniversaryCalendarType.lunar)
                                  _AnniversaryPill(
                                    label: I18n.tr('calendar.lunar'),
                                    color: DesignTokens.defaultWarning,
                                    cardSurface: cardSurface,
                                  ),
                                if (item.remind)
                                  _AnniversaryPill(
                                    label:
                                        '${_formatAnniversaryAdvance(item.remindDaysBefore)} '
                                        '${I18nDateFormat.timeOfDay(hour: item.remindHour, minute: item.remindMinute)}',
                                    color: cs.primary,
                                    cardSurface: cardSurface,
                                    icon: Icons.notifications_active_outlined,
                                  ),
                                if (item.yearsPassed != null &&
                                    item.yearsPassed! > 0)
                                  Text(
                                    '${I18n.tr('anniversary.years_elapsed.prefix')}${item.yearsPassed}${I18n.tr('anniversary.years_elapsed.suffix')}',
                                    style: metaStyle,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              item.calendarType == AnniversaryCalendarType.lunar
                                  ? '${I18n.tr('anniversary.next.prefix')}${AppDateFormat.date(context, next)} (${I18n.tr('calendar.chinese_lunar')}: ${AlmanacLocaleFormat.formatLunarDate(lunar)})'
                                  : '${I18n.tr('anniversary.next.prefix')}${AppDateFormat.date(context, next)}',
                              style: metaStyle,
                            ),
                            if (item.description != null &&
                                item.description!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  item.description!,
                                  softWrap: true,
                                  style: metaStyle,
                                ),
                              ),
                          ],
                        ),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: 54,
                          maxWidth: stacked ? constraints.maxWidth : 112,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: color.withValues(alpha: 0.16),
                              width: 0.45,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                isPast
                                    ? I18n.tr('countdown.days.elapsed')
                                    : (days == 0
                                          ? I18n.tr('today.anniversary.today')
                                          : I18n.tr('countdown.days.remaining')),
                                style: metaStyle.copyWith(color: badgeMetaInk),
                              ),
                              const SizedBox(height: 3),
                              Wrap(
                                alignment: WrapAlignment.end,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    days == 0
                                        ? I18n.tr('anniversary.today_short')
                                        : days.abs().toString(),
                                    style: TextStyle(
                                      fontSize: days == 0 ? 14 : 18,
                                      height: 1,
                                      fontWeight: FontWeight.normal,
                                      color: badgeInk,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  if (days != 0)
                                    Text(
                                      I18n.tr('unit.day'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: badgeMetaInk,
                                        fontWeight: FontWeight.normal,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    return dateItemStatus(
      GestureDetector(
        key: ValueKey('anniversary_card_${item.id}'),
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: (details) {
          final nextOffset = (_swipeOffset - details.delta.dx).clamp(
            0.0,
            _swipeActionWidth,
          );
          if (nextOffset == _swipeOffset) return;
          setState(() => _swipeOffset = nextOffset);
        },
        onHorizontalDragEnd: (_) {
          final shouldOpen = _swipeOffset >= _swipeOpenThreshold;
          setState(() {
            _dragging = false;
            _swipeOffset = shouldOpen ? _swipeActionWidth : 0;
          });
        },
        onHorizontalDragCancel: () => setState(() {
          _dragging = false;
          _swipeOffset = _swipeOffset >= _swipeOpenThreshold
              ? _swipeActionWidth
              : 0;
        }),
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            if (_swipeOffset > 0)
              Positioned.fill(
                child: _AnniversaryInlineSwipeActions(
                  margin: const EdgeInsets.only(bottom: 12),
                  onDelete: () => _confirmDelete(context),
                ),
              ),
            AnimatedContainer(
              duration: _dragging
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(-_swipeOffset, 0, 0),
              child: content,
            ),
          ],
        ),
      ),
    );
  }
}

class _AnniversaryInlineSwipeActions extends StatelessWidget {
  final EdgeInsetsGeometry margin;
  final VoidCallback onDelete;

  const _AnniversaryInlineSwipeActions({
    required this.margin,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: margin,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.centerRight,
      child: SizedBox(
        width: _AnniversaryCardState._swipeActionWidth,
        height: double.infinity,
        child: _AnniversaryInlineSwipeButton(
          key: const ValueKey('anniversary_swipe_delete_button'),
          icon: Icons.delete_outline,
          label: I18n.tr('action.delete'),
          background: cs.errorContainer.withValues(alpha: 0.86),
          foreground: cs.onErrorContainer,
          onTap: onDelete,
        ),
      ),
    );
  }
}

class _AnniversaryInlineSwipeButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  const _AnniversaryInlineSwipeButton({
    super.key,
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: foreground,
      fontWeight: FontWeight.normal,
      height: 1.1,
    );
    return Material(
      color: background,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: foreground),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textStyle,
            ),
          ],
        ),
      ),
    );
  }
}

class _AnniversaryPill extends StatelessWidget {
  final String label;
  final Color color;
  final Color? cardSurface;
  final IconData? icon;

  const _AnniversaryPill({
    required this.label,
    required this.color,
    this.cardSurface,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedSurface = cardSurface ?? _anniversaryCardSurface(context);
    final pillBg = Color.alphaBlend(
      color.withValues(alpha: isDark ? 0.16 : 0.10),
      resolvedSurface,
    );
    final pillFg = _anniversaryReadableOn(pillBg, color);
    final maxWidth = (MediaQuery.sizeOf(context).width - 64)
        .clamp(160.0, 240.0)
        .toDouble();
    final iconWidget = icon == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(right: 5),
            child: Icon(icon, size: 12, color: pillFg),
          );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: pillBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.22), width: 0.45),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ?iconWidget,
            Flexible(
              child: Text(
                label,
                softWrap: true,
                style: TextStyle(
                  fontSize: 10.5,
                  color: pillFg,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnniversaryHorizontalScroller extends StatelessWidget {
  final Widget child;

  const _AnniversaryHorizontalScroller({required this.child});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: child,
    );
  }
}

class _AnniversaryEditSheet extends StatefulWidget {
  final Anniversary? editing;
  final AnniversaryType? fixedType;

  const _AnniversaryEditSheet({this.editing, this.fixedType});

  @override
  State<_AnniversaryEditSheet> createState() => _AnniversaryEditSheetState();
}

class _AnniversaryEditSheetState extends State<_AnniversaryEditSheet>
    with DateItemMutationState<_AnniversaryEditSheet> {
  late TextEditingController _title;
  late TextEditingController _desc;
  late DateTime _date;
  AnniversaryType _type = AnniversaryType.normal;
  AnniversaryCalendarType _cal = AnniversaryCalendarType.solar;
  int _colorValue = 0xFFE91E63;
  bool _remind = false;
  int _remindDays = 1;
  TimeOfDay _remindTime = const TimeOfDay(hour: 9, minute: 0);
  ReminderKind _reminderKind = ReminderKind.push;
  bool _ignoreYear = false;
  bool get _saving => dateItemBusy;
  DateItemActionOrigin? _origin;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _origin ??= DateItemActionOrigin.anniversary(context);
  }

  static const _presetColors = <int>[
    0xFFE91E63,
    0xFFFFA726,
    0xFF66BB6A,
    0xFF42A5F5,
    0xFF7E57C2,
    0xFF26A69A,
    0xFF8D6E63,
    0xFFEF5350,
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _title = TextEditingController(text: e?.title ?? '');
    _desc = TextEditingController(text: e?.description ?? '');
    _date = e?.originDate ?? DateTime.now().add(const Duration(days: 1));
    _type = e?.type ?? widget.fixedType ?? AnniversaryType.memorial;
    _cal = e?.calendarType ?? AnniversaryCalendarType.solar;
    _colorValue = e?.colorValue ?? 0xFFE91E63;
    _remind = e?.remind ?? false;
    _remindDays = e?.remindDaysBefore ?? 1;
    _ignoreYear = e?.ignoreYear ?? false;
    _remindTime = TimeOfDay(
      hour: e?.remindHour ?? 9,
      minute: e?.remindMinute ?? 0,
    );
    _reminderKind = normalizeUserSelectableReminderKind(
      e?.reminderKind ?? ReminderKind.push,
    );
    if (_reminderKind == ReminderKind.off) {
      _remind = false;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  Anniversary _buildItem({required bool remind, required ReminderKind kind}) {
    return Anniversary.create(
      id: widget.editing?.id,
      title: _title.text.trim(),
      description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
      solarDate: _date,
      type: _type,
      calendarType: _cal,
      colorValue: _colorValue,
      isPinned: widget.editing?.isPinned ?? false,
      remind: remind,
      remindDaysBefore: _remindDays,
      remindHour: _remindTime.hour,
      remindMinute: _remindTime.minute,
      createdAt: widget.editing?.createdAt,
      reminderKind: remind ? kind : ReminderKind.off,
      ignoreYear: _type == AnniversaryType.birthday ? _ignoreYear : false,
    );
  }

  DateTime _remindAtFor(Anniversary item) {
    final nextDate = item.nextOccurrence;
    return DateTime(
      nextDate.year,
      nextDate.month,
      nextDate.day,
      item.remindHour,
      item.remindMinute,
    ).subtract(Duration(days: item.remindDaysBefore));
  }

  Future<_AnniversaryReminderPreflightResult> _checkReminderBeforeSave(
    Anniversary item,
    DateTime remindAt,
  ) async {
    final issueTitle = I18n.tr('anniversary.reminder.register_failed');
    try {
      switch (item.reminderKind) {
        case ReminderKind.push:
          final notificationService = context.read<NotificationService?>();
          final ready =
              await notificationService
                  ?.ensureReadyForReminder(
                    scheduledTime: remindAt,
                    issueTitle: issueTitle,
                    relatedId: item.id,
                  )
                  .timeout(
                    const Duration(seconds: 5),
                    onTimeout: () => false,
                  ) ??
              true;
          if (ready) return const _AnniversaryReminderPreflightResult.ok();
          final issue = notificationService?.lastScheduleIssue;
          return _AnniversaryReminderPreflightResult.disabled(
            () => issue?.copy == null
                ? I18n.tr('anniversary.reminder.not_registered')
                : issue!.renderMessage(),
          );
        case ReminderKind.popup:
          final notificationService = context.read<NotificationService?>();
          final ready =
              await notificationService
                  ?.ensureReadyForReminder(
                    scheduledTime: remindAt,
                    issueTitle: I18n.tr(
                      'anniversary.reminder.popup_fallback_failed',
                    ),
                    relatedId: item.id,
                  )
                  .timeout(
                    const Duration(seconds: 5),
                    onTimeout: () => false,
                  ) ??
              await LocalNotifications.instance.ensurePermission().timeout(
                const Duration(seconds: 5),
                onTimeout: () => false,
              );
          if (!ready) {
            final issue = notificationService?.lastScheduleIssue;
            return _AnniversaryReminderPreflightResult.disabled(
              () => issue?.copy == null
                  ? I18n.tr('anniversary.reminder.popup_permission_denied')
                  : '${I18n.tr('anniversary.reminder.popup_not_registered_prefix')}${issue!.renderMessage()}',
            );
          }
          return _AnniversaryReminderPreflightResult.warning(
            () => I18n.tr('anniversary.reminder.popup_warning'),
          );
        case ReminderKind.alarm:
          final notificationGranted = await LocalNotifications.instance
              .ensurePermission()
              .timeout(const Duration(seconds: 5), onTimeout: () => false);
          if (!notificationGranted) {
            return _AnniversaryReminderPreflightResult.disabled(
              () => I18n.tr('anniversary.reminder.alarm_permission_denied'),
            );
          }
          final warnings = <String>[];
          final channelIds = await AlarmService.instance
              .notificationChannelIds();
          if (channelIds != null &&
              channelIds.isNotEmpty &&
              !channelIds.contains(AlarmService.channelId)) {
            warnings.add('anniversary.reminder.alarm_channel_missing');
          }
          final exactGranted = await AlarmService.instance
              .hasExactAlarmPermission();
          if (!exactGranted) {
            warnings.add('anniversary.reminder.exact_alarm_missing');
          }
          final fullScreenGranted = await AlarmService.instance
              .hasFullScreenIntentPermission();
          if (!fullScreenGranted) {
            warnings.add('anniversary.reminder.fullscreen_missing');
          }
          if (warnings.isEmpty) {
            return const _AnniversaryReminderPreflightResult.ok();
          }
          return _AnniversaryReminderPreflightResult.warning(
            () => warnings
                .map(I18n.tr)
                .join(I18n.current == AppLocale.zh ? '；' : '; '),
          );
        case ReminderKind.email:
          return _AnniversaryReminderPreflightResult.warning(
            () => I18n.tr('anniversary.reminder.email_warning'),
          );
        case ReminderKind.off:
          return const _AnniversaryReminderPreflightResult.ok();
      }
    } catch (_) {
      return _AnniversaryReminderPreflightResult.disabled(
        () => I18n.tr('anniversary.reminder.not_registered'),
      );
    }
  }

  void _showSnackBarIfPossible(SnackBar snackBar) {
    if (Scaffold.maybeOf(context) == null) return;
    ScaffoldMessenger.of(context).showSnackBar(snackBar);
  }

  Future<void> _save() async {
    if (_saving) return;
    final origin = _origin!;
    if (!origin.isCurrent()) return;
    if (_title.text.trim().isEmpty) {
      _showSnackBarIfPossible(
        SnackBar(
          content: DateItemFeedbackText(
            () => I18n.tr('anniversary.validation.title_required'),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final item = _buildItem(remind: _remind, kind: _reminderKind);
    String Function()? reminderWarning;
    DateItemReminderIssue? syncIssue;
    await runDateItemMutation(
      origin: origin,
      failure: () => DateItemUiCopy.saveFailed,
      retry: _save,
      write: (operation) async {
        if (item.remind && !_remindAtFor(item).isAfter(DateTime.now())) {
          reminderWarning = () => I18n.tr('anniversary.reminder.time_past');
          item.remind = false;
          item.reminderKind = ReminderKind.off;
        }
        if (item.remind) {
          final preflight =
              await _checkReminderBeforeSave(item, _remindAtFor(item)).timeout(
                const Duration(seconds: 5),
                onTimeout: () => _AnniversaryReminderPreflightResult.disabled(
                  () => I18n.tr('anniversary.reminder.not_registered'),
                ),
              );
          if (!operation.isCurrent()) return;
          if (preflight.message.isNotEmpty) {
            reminderWarning = () =>
                '${I18n.tr('anniversary.reminder.saved_prefix')}${preflight.message}';
          }
          if (preflight.disableReminder) {
            item.remind = false;
            item.reminderKind = ReminderKind.off;
          }
        }
        if (!operation.isCurrent()) return;
        if (widget.editing == null) {
          await origin.anniversaries.add(item, canWrite: operation.isCurrent);
        } else {
          await origin.anniversaries.update(
            item,
            canWrite: operation.isCurrent,
          );
        }
        syncIssue = origin.anniversaries.lastReminderIssue;
      },
      onCommitted: () {
        final messenger = ScaffoldMessenger.maybeOf(context);
        final canShowSnackBar = Scaffold.maybeOf(context) != null;
        Navigator.pop(context);
        if (canShowSnackBar) {
          messenger?.showSnackBar(
            SnackBar(
              content: DateItemFeedbackText(
                () => syncIssue != null
                    ? DateItemUiCopy.savedReminderWarning
                    : reminderWarning?.call() ?? I18n.tr('anniversary.saved'),
              ),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      },
    );
  }

  Future<void> _delete() async {
    final editing = widget.editing;
    if (editing == null) return;
    await runDateItemMutation(
      origin: _origin!,
      failure: () => DateItemUiCopy.deleteFailed,
      confirm: (operation) => confirmDateItemDeletion(operation, editing.title),
      write: (operation) => _origin!.anniversaries.delete(
        editing.id,
        canWrite: operation.isCurrent,
      ),
      onCommitted: () => Navigator.pop(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lunar = LunarCalendar.fromSolar(_date);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final groupBg = _anniversaryGroupSurface(context);
    final hairline = _anniversaryHairlineColor(context);
    final fieldLabelStyle = appSecondaryControlLabelStyle(
      context,
    ).copyWith(color: _anniversaryMutedInk(context, groupBg));
    final remindTimeText = I18nDateFormat.timeOfDay(
      hour: _remindTime.hour,
      minute: _remindTime.minute,
    );
    final isTypeLocked = widget.fixedType != null;
    final editorTitle = widget.editing == null
        ? _addTitleForType(_type)
        : _editTitleForType(_type);
    final titleHint = _titleHintForType(_type);
    final unselectedChipBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.34 : 0.46),
      groupBg,
    );
    final selectedChipBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.22 : 0.12),
      groupBg,
    );
    final unselectedChipFg = _anniversaryReadableOn(
      unselectedChipBg,
      cs.onSurfaceVariant,
    );
    final selectedChipFg = _anniversaryReadableOn(selectedChipBg, cs.primary);

    Widget groupedBox(Widget child) => Material(
      color: groupBg,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: hairline, width: 0.5),
      ),
      child: Padding(padding: const EdgeInsets.all(12), child: child),
    );

    return AppSecondaryControlTheme(
      child: AppModalSheet(
        title: editorTitle,
        leadingActions: widget.editing == null
            ? const []
            : [
                TextButton.icon(
                  onPressed: _saving ? null : _delete,
                  style: TextButton.styleFrom(
                    foregroundColor: _anniversaryReadableOn(
                      theme.dialogTheme.backgroundColor ?? cs.surface,
                      cs.error,
                    ),
                    textStyle: appSecondaryControlTextStyle(context),
                    minimumSize: const Size(48, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.standard,
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: Text(I18n.tr('action.delete')),
                ),
              ],
        actions: [
          TextButton(
            onPressed: () {
              if (_origin?.isCurrent() == true) Navigator.pop(context);
            },
            style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
            child: Text(I18n.tr('action.cancel')),
          ),
          FilledButton(
            key: const ValueKey('anniversary_editor_save_button'),
            onPressed: _saving ? null : _save,
            style: appSecondaryFilledButtonStyle(context).copyWith(
              minimumSize: const WidgetStatePropertyAll(Size(56, 44)),
            ),
            child: dateItemWriting
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    widget.editing == null
                        ? I18n.tr('action.add')
                        : I18n.tr('action.save'),
                  ),
          ),
        ],
        child: dateItemStatus(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              groupedBox(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      enabled: !_saving,
                      controller: _title,
                      autofocus: widget.editing == null,
                      decoration: InputDecoration(
                        labelText: I18n.tr('anniversary.field.title'),
                        hintText: titleHint,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      enabled: !_saving,
                      controller: _desc,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: I18n.tr('anniversary.field.description'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              groupedBox(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!isTypeLocked) ...[
                      Text(
                        I18n.tr('anniversary.field.type'),
                        style: fieldLabelStyle,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: AnniversaryType.values
                            .where((t) {
                              return widget.editing != null ||
                                  t != AnniversaryType.normal;
                            })
                            .map((t) {
                              final label = _typeLabelFor(t);
                              final selected = _type == t;
                              return ChoiceChip(
                                showCheckmark: false,
                                shape: const StadiumBorder(),
                                backgroundColor: unselectedChipBg,
                                selectedColor: selectedChipBg,
                                side: BorderSide(
                                  color: selected
                                      ? cs.primary.withValues(
                                          alpha: isDark ? 0.44 : 0.32,
                                        )
                                      : hairline,
                                  width: 0.5,
                                ),
                                label: Text(
                                  label,
                                  style: TextStyle(
                                    color: selected
                                        ? selectedChipFg
                                        : unselectedChipFg,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                                selected: selected,
                                onSelected: (_) => setState(() => _type = t),
                              );
                            })
                            .toList(),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      I18n.tr('anniversary.field.date_type'),
                      style: fieldLabelStyle,
                    ),
                    const SizedBox(height: 6),
                    _AnniversaryHorizontalScroller(
                      child: SegmentedButton<AnniversaryCalendarType>(
                        key: const ValueKey('anniversary_calendar_type_segments'),
                        segments: [
                          ButtonSegment(
                            value: AnniversaryCalendarType.solar,
                            icon: const Icon(Icons.wb_sunny_outlined),
                            label: Text(I18n.tr('calendar.solar')),
                          ),
                          ButtonSegment(
                            value: AnniversaryCalendarType.lunar,
                            icon: const Icon(Icons.nightlight_round),
                            label: Text(I18n.tr('calendar.lunar')),
                          ),
                        ],
                        selected: {_cal},
                        onSelectionChanged: (value) =>
                            setState(() => _cal = value.first),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Divider(height: 0.5, thickness: 0.5, color: hairline),
                    ListTile(
                      key: const ValueKey('anniversary_editor_date_tile'),
                      contentPadding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      leading: Icon(
                        _cal == AnniversaryCalendarType.solar
                            ? Icons.calendar_today_outlined
                            : Icons.nightlight_outlined,
                      ),
                      title: Text(
                        _cal == AnniversaryCalendarType.solar
                            ? '${I18n.tr('calendar.solar')} ${AppDateFormat.date(context, _date)}'
                            : '${I18n.tr('calendar.chinese_lunar_calendar')} ${_formatLunarDate(lunar)}',
                      ),
                      subtitle: Text(
                        _cal == AnniversaryCalendarType.solar
                            ? '${I18n.tr('calendar.corresponding_lunar')}: ${AlmanacLocaleFormat.formatFullLunarDate(lunar)}'
                            : '${I18n.tr('calendar.corresponding_solar')}: ${AppDateFormat.date(context, _date)}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final result = await AppDatePicker.show(
                          context,
                          initialDate: _date,
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2099, 12, 31),
                          titleKey: 'anniversary.field.date_picker_title',
                          initialMode: _cal == AnniversaryCalendarType.solar
                              ? AppDatePickerMode.solar
                              : AppDatePickerMode.lunar,
                          allowIgnoreYear: _type == AnniversaryType.birthday,
                          initialIgnoreYear: _ignoreYear,
                        );
                        if (!mounted) return;
                        if (result != null) {
                          setState(() {
                            _date = result.date;
                            _ignoreYear = result.ignoreYear;
                            _cal = result.mode == AppDatePickerMode.solar
                                ? AnniversaryCalendarType.solar
                                : AnniversaryCalendarType.lunar;
                          });
                        }
                      },
                    ),
                    Divider(height: 0.5, thickness: 0.5, color: hairline),
                    const SizedBox(height: 8),
                    Text(
                      I18n.tr('anniversary.field.color'),
                      style: fieldLabelStyle,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: _presetColors.map((v) {
                        final selected = v == _colorValue;
                        final dotColor = Color(v);
                        final checkInk = appReadableForeground(
                          dotColor,
                          Colors.white,
                        );
                        return GestureDetector(
                          onTap: () => setState(() => _colorValue = v),
                          child: Container(
                            width: 32,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: dotColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? cs.onSurface.withValues(alpha: 0.65)
                                    : cs.outlineVariant.withValues(alpha: 0.25),
                                width: 0.5,
                              ),
                            ),
                            child: selected
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: checkInk,
                                  )
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              groupedBox(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      value: _remind,
                      title: Text(
                        I18n.tr('countdown.field.due_reminder'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: _remind
                          ? Text(
                              '${I18n.tr('countdown.reminder.before_prefix')}$_remindDays${I18n.tr('countdown.reminder.before_suffix')} · $remindTimeText',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            )
                          : Text(
                              I18n.tr('countdown.reminder.closed'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                      onChanged: (v) => setState(() => _remind = v),
                    ),
                    if (_remind) ...[
                      const SizedBox(height: 4),
                      AppSecondaryControlTheme(
                        child: _AnniversaryHorizontalScroller(
                          child: SegmentedButton<ReminderKind>(
                            key: const ValueKey(
                              'anniversary_reminder_kind_segments',
                            ),
                            segments: [
                              ButtonSegment(
                                value: ReminderKind.push,
                                icon: const Icon(Icons.notifications_outlined),
                                label: Text(I18n.tr('reminder.kind.push')),
                              ),
                              ButtonSegment(
                                value: ReminderKind.popup,
                                icon: const Icon(Icons.open_in_new_outlined),
                                label: Text(I18n.tr('reminder.kind.popup')),
                              ),
                              ButtonSegment(
                                value: ReminderKind.alarm,
                                icon: const Icon(Icons.alarm_outlined),
                                label: Text(I18n.tr('reminder.kind.alarm')),
                              ),
                              ButtonSegment(
                                value: ReminderKind.off,
                                icon: const Icon(
                                  Icons.notifications_off_outlined,
                                ),
                                label: Text(I18n.tr('reminder.kind.off')),
                              ),
                            ],
                            selected: {_reminderKind},
                            onSelectionChanged: (selected) => setState(() {
                              _reminderKind = selected.first;
                              if (_reminderKind == ReminderKind.off) {
                                _remind = false;
                              }
                            }),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text('${I18n.tr('countdown.field.remind_days')}:'),
                          Expanded(
                            child: Slider(
                              value: _remindDays.toDouble(),
                              min: 0,
                              max: 30,
                              divisions: 30,
                              label: '$_remindDays',
                              onChanged: (v) =>
                                  setState(() => _remindDays = v.toInt()),
                            ),
                          ),
                        ],
                      ),
                      Divider(height: 0.5, thickness: 0.5, color: hairline),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.schedule),
                        title: Text(I18n.tr('countdown.field.remind_time')),
                        subtitle: Text(remindTimeText),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          final picked = await AppTimePicker.show(
                            context,
                            initialTime: _remindTime,
                            title: I18n.tr('countdown.field.remind_time'),
                            minuteStep: 5,
                          );
                          if (!mounted) return;
                          if (picked != null) {
                            setState(() => _remindTime = picked);
                          }
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          showProgress: false,
        ),
      ),
    );
  }

  String _formatLunarDate(LunarDate lunar) =>
      AlmanacLocaleFormat.formatFullLunarDate(lunar, includeGanzhi: true);

  String _typeLabelFor(AnniversaryType type) {
    return switch (type) {
      AnniversaryType.normal => '⏰ ${I18n.tr('anniversary.countdown_short')}',
      AnniversaryType.birthday => '🎂 ${I18n.tr('anniversary.birthday')}',
      AnniversaryType.memorial => '💞 ${I18n.tr('anniversary.title')}',
      AnniversaryType.custom => '🔁 ${I18n.tr('anniversary.custom')}',
    };
  }

  String _addTitleForType(AnniversaryType type) {
    return switch (type) {
      AnniversaryType.birthday => _actionWithEntry('action.add', type),
      AnniversaryType.memorial => _actionWithEntry('action.add', type),
      AnniversaryType.normal => I18n.tr('countdown.editor.edit_title'),
      AnniversaryType.custom => I18n.tr('anniversary.editor.add_title'),
    };
  }

  String _editTitleForType(AnniversaryType type) {
    return switch (type) {
      AnniversaryType.birthday => _actionWithEntry('action.edit', type),
      AnniversaryType.memorial => _actionWithEntry('action.edit', type),
      AnniversaryType.normal => I18n.tr('countdown.editor.edit_title'),
      AnniversaryType.custom => I18n.tr('anniversary.editor.edit_title'),
    };
  }

  String _titleHintForType(AnniversaryType type) {
    return switch (type) {
      AnniversaryType.birthday => _entryWithTitle(type),
      AnniversaryType.memorial => _entryWithTitle(type),
      AnniversaryType.normal => I18n.tr('countdown.field.title'),
      AnniversaryType.custom => I18n.tr('anniversary.field.title_hint'),
    };
  }

  String _entryLabelFor(AnniversaryType type) {
    return switch (type) {
      AnniversaryType.normal => I18n.tr('anniversary.countdown_short'),
      AnniversaryType.birthday => I18n.tr('anniversary.birthday'),
      AnniversaryType.memorial => I18n.tr('anniversary.title'),
      AnniversaryType.custom => I18n.tr('anniversary.custom'),
    };
  }

  String _actionWithEntry(String actionKey, AnniversaryType type) {
    final action = I18n.tr(actionKey);
    final entry = _entryLabelFor(type);
    return I18n.current == AppLocale.en ? '$action $entry' : '$action$entry';
  }

  String _entryWithTitle(AnniversaryType type) {
    final entry = _entryLabelFor(type);
    final title = I18n.tr('anniversary.field.title');
    return I18n.current == AppLocale.en ? '$entry $title' : '$entry$title';
  }
}

class _AnniversaryReminderPreflightResult {
  final bool disableReminder;
  final String Function()? _resolve;
  String get message => _resolve?.call() ?? '';

  const _AnniversaryReminderPreflightResult._({
    required this.disableReminder,
    String Function()? resolve,
  }) : _resolve = resolve;
  const _AnniversaryReminderPreflightResult.ok()
    : this._(disableReminder: false);
  const _AnniversaryReminderPreflightResult.warning(String Function() resolve)
    : this._(disableReminder: false, resolve: resolve);
  const _AnniversaryReminderPreflightResult.disabled(String Function() resolve)
    : this._(disableReminder: true, resolve: resolve);
}
