import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/design_tokens.dart';
import '../core/desktop_tokens.dart';
import '../core/goal_icons.dart';
import '../core/i18n.dart';
import '../core/image_decode_cache.dart';
import '../core/recommended_goals_ui_copy.dart';
import '../desktop_web/desktop_embedded_scope.dart';
import '../models/goal.dart';
import '../models/recurrence.dart';
import '../providers/goal_provider.dart';
import '../providers/share_provider.dart';
import '../providers/theme_provider.dart';
import '../services/goal_editor_origin.dart';
import '../widgets/app_date_format.dart';
import '../widgets/brand_background.dart'
    show BrandBackground, BrandRouteSurface, LocaleStatePreservingRoute;
import '../widgets/surface_components.dart';
import 'goal_edit_screen.dart';
import 'recommended_goals_picker.dart';

Color _goalOpaqueBackdrop(BuildContext context) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  return Color.alphaBlend(
    theme.scaffoldBackgroundColor,
    isDark ? const Color(0xFF121212) : Colors.white,
  );
}

Color _goalFlatCardBackground(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  final surfaceStyle = appSurfaceStyleOf(context);
  final effectiveFill = surfaceStyle?.cardFillColor ?? cs.surface;
  return Color.alphaBlend(effectiveFill, _goalOpaqueBackdrop(context));
}

Color _ensureContrast(Color fg, Color bg, {double minContrast = 4.85}) {
  final bgLum = bg.computeLuminance();
  final curLum = fg.computeLuminance();
  final ratio =
      (math.max(curLum, bgLum) + 0.05) / (math.min(curLum, bgLum) + 0.05);
  if (ratio >= minContrast) return appReadableForeground(bg, fg);

  var hsl = HSLColor.fromColor(fg);
  var result = fg;
  var currentRatio = ratio;
  final shouldLighten = bgLum < 0.5;

  for (var i = 0; i < 36 && currentRatio < minContrast; i++) {
    final nextL = shouldLighten
        ? (hsl.lightness + 0.02).clamp(0.0, 1.0)
        : (hsl.lightness - 0.02).clamp(0.0, 1.0);
    if ((nextL - hsl.lightness).abs() < 0.001 ||
        nextL <= 0.02 ||
        nextL >= 0.98) {
      break;
    }
    hsl = hsl.withLightness(nextL);
    result = hsl.toColor();
    final dLum = result.computeLuminance();
    currentRatio =
        (math.max(dLum, bgLum) + 0.05) / (math.min(dLum, bgLum) + 0.05);
  }
  return appReadableForeground(bg, result);
}

Color _goalReadableProgressColor(Color color, BuildContext context) {
  final cardBg = _goalFlatCardBackground(context);
  return _ensureContrast(color, cardBg, minContrast: 4.85);
}

Color _goalReadableSecondaryText(BuildContext context) {
  final cardBg = _goalFlatCardBackground(context);
  final fallback = Theme.of(context).colorScheme.onSurfaceVariant;
  return _ensureContrast(fallback, cardBg, minContrast: 4.85);
}

enum _GoalStatusFilter { all, active, achieved, paused, abandoned }

enum _GoalSortOrder { defaultOrder, deadlineSoonest, progressDesc, progressAsc }

class GoalScreen extends StatefulWidget implements LocaleStatePreservingRoute {
  final String? initialGoalId;

  const GoalScreen({super.key, this.initialGoalId});

  @override
  State<GoalScreen> createState() => _GoalScreenState();
}

class _GoalScreenState extends State<GoalScreen> {
  final Set<String> _busyGoalIds = <String>{};
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  _GoalStatusFilter _statusFilter = _GoalStatusFilter.all;
  _GoalSortOrder _sortOrder = _GoalSortOrder.defaultOrder;
  String _searchQuery = '';
  String? _highlightedGoalId;
  String? _scrolledGoalId;
  bool _precachedGoalIcon = false;
  final Map<String, GlobalKey> _cardKeys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _highlightedGoalId = widget.initialGoalId;
    I18n.localeListenable.addListener(_onLocaleChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precachedGoalIcon) {
      _precachedGoalIcon = true;
      precacheImage(const AssetImage(goalFeatureIconAsset), context);
    }
  }

  @override
  void didUpdateWidget(covariant GoalScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialGoalId != widget.initialGoalId) {
      _highlightedGoalId = widget.initialGoalId;
      _scrolledGoalId = null;
      if (_highlightedGoalId != null) {
        _statusFilter = _GoalStatusFilter.all;
        _searchQuery = '';
        _searchController.clear();
      }
    }
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_onLocaleChanged);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  GlobalKey _keyForGoal(String id) =>
      _cardKeys.putIfAbsent(id, () => GlobalKey());

  void _scheduleHighlightScroll(List<GoalItem> visibleGoals) {
    final targetId = _highlightedGoalId;
    if (targetId == null || targetId.isEmpty || _scrolledGoalId == targetId) {
      return;
    }
    final targetIndex = visibleGoals.indexWhere((g) => g.id == targetId);
    if (targetIndex < 0) return;
    _scrolledGoalId = targetId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cardContext = _cardKeys[targetId]?.currentContext;
      if (cardContext != null) {
        Scrollable.ensureVisible(
          cardContext,
          duration: const Duration(milliseconds: 220),
          alignment: 0.15,
        );
        return;
      }
      if (_scrollController.hasClients && targetIndex > 0) {
        final maxExtent = _scrollController.position.maxScrollExtent;
        final estimated = (targetIndex * 180.0).clamp(0.0, maxExtent);
        _scrollController.jumpTo(estimated);
      }
    });
  }

  int? _goalsFilterFingerprint;
  String? _goalsFilterQuery;
  _GoalStatusFilter? _goalsFilterStatus;
  _GoalSortOrder? _goalsSortCached;
  List<GoalItem>? _filteredGoalsCached;

  int _goalsFingerprint(List<GoalItem> allGoals) {
    var fp = allGoals.length;
    for (final g in allGoals) {
      fp = Object.hash(
        fp,
        g.id,
        g.status.index,
        g.updatedAt.millisecondsSinceEpoch,
        g.milestones.length,
        g.progress,
        g.autoProgress,
      );
    }
    return fp;
  }

  List<GoalItem> _filterAndSortGoals(List<GoalItem> allGoals) {
    final fp = _goalsFingerprint(allGoals);
    final query = _searchQuery.trim().toLowerCase();
    final cached = _filteredGoalsCached;
    if (cached != null &&
        _goalsFilterFingerprint == fp &&
        _goalsFilterQuery == query &&
        _goalsFilterStatus == _statusFilter &&
        _goalsSortCached == _sortOrder) {
      return cached;
    }
    final filtered = allGoals.where((goal) {
      final matchesStatus = switch (_statusFilter) {
        _GoalStatusFilter.all => true,
        _GoalStatusFilter.active => goal.status == GoalStatus.active,
        _GoalStatusFilter.achieved => goal.status == GoalStatus.achieved,
        _GoalStatusFilter.paused => goal.status == GoalStatus.paused,
        _GoalStatusFilter.abandoned => goal.status == GoalStatus.abandoned,
      };
      if (!matchesStatus) return false;
      if (query.isEmpty) return true;
      if (goal.title.toLowerCase().contains(query)) return true;
      if (goal.description.toLowerCase().contains(query)) return true;
      return goal.milestones.any((m) => m.title.toLowerCase().contains(query));
    }).toList();

    switch (_sortOrder) {
      case _GoalSortOrder.defaultOrder:
        break;
      case _GoalSortOrder.deadlineSoonest:
        filtered.sort((a, b) {
          final aDate = a.targetDate;
          final bDate = b.targetDate;
          if (aDate == null && bDate == null) return 0;
          if (aDate == null) return 1;
          if (bDate == null) return -1;
          return aDate.compareTo(bDate);
        });
      case _GoalSortOrder.progressDesc:
        filtered.sort(
          (a, b) => b.computedProgress.compareTo(a.computedProgress),
        );
      case _GoalSortOrder.progressAsc:
        filtered.sort(
          (a, b) => a.computedProgress.compareTo(b.computedProgress),
        );
    }
    final result = List<GoalItem>.unmodifiable(filtered);
    _goalsFilterFingerprint = fp;
    _goalsFilterQuery = query;
    _goalsFilterStatus = _statusFilter;
    _goalsSortCached = _sortOrder;
    _filteredGoalsCached = result;
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<GoalProvider>();
    final recommendedOrigin = GoalEditorOrigin.capture(context);
    final allGoals = provider.goals;
    final visibleGoals = _filterAndSortGoals(allGoals);
    _scheduleHighlightScroll(visibleGoals);
    final isEn = I18n.current == AppLocale.en;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final routeBackground = theme.scaffoldBackgroundColor;
    final hasBrandSurface =
        DesktopEmbeddedHostScope.isHosted(context) ||
        context.findAncestorWidgetOfExactType<BrandBackground>() != null ||
        context.findAncestorWidgetOfExactType<BrandRouteSurface>() != null;

    final activeCount = allGoals
        .where((g) => g.status == GoalStatus.active)
        .length;
    final achievedCount = allGoals
        .where((g) => g.status == GoalStatus.achieved)
        .length;
    final pausedCount = allGoals
        .where((g) => g.status == GoalStatus.paused)
        .length;
    final abandonedCount = allGoals
        .where((g) => g.status == GoalStatus.abandoned)
        .length;
    final avgProgress = allGoals.isEmpty
        ? 0.0
        : allGoals.fold<double>(0.0, (sum, g) => sum + g.computedProgress) /
              allGoals.length;

    final compactHeight = MediaQuery.sizeOf(context).height < 500;
    final bottomClearance =
        (compactHeight ? 76.0 : 108.0) + MediaQuery.paddingOf(context).bottom;

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : null,
      appBar: AppBar(
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        backgroundColor: isLiquidGlass
            ? Colors.transparent
            : routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              goalFeatureIconAsset,
              width: 22,
              height: 22,
              cacheWidth: ImageDecodeCache.boundedCachePixels(22, dpr),
              cacheHeight: ImageDecodeCache.boundedCachePixels(22, dpr),
              gaplessPlayback: true,
              errorBuilder: (context, error, stackTrace) =>
                  Icon(Icons.flag_circle_outlined, size: 20, color: cs.primary),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                I18n.tr('goal.title'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: DesignTokens.fontSizeMd,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: I18n.tr('goal.recommended_templates'),
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: () {
              if (recommendedOrigin.isCurrent(context)) {
                _openRecommended(context);
              }
            },
          ),
        ],
      ),
      body: AppSecondaryControlTheme(
        child: allGoals.isEmpty
            ? _buildEmptyGoalsView(context, isEn, dpr)
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: DesktopTokens.secondaryMaxContentWidth,
                  ),
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: EdgeInsets.fromLTRB(
                      12,
                      compactHeight ? 6 : 10,
                      12,
                      bottomClearance,
                    ),
                    itemCount:
                        1 + (visibleGoals.isEmpty ? 1 : visibleGoals.length),
                    itemBuilder: (_, i) {
                      if (i == 0) {
                        return _buildFilterAndSearchHeader(
                          context,
                          isEn: isEn,
                          compactHeight: compactHeight,
                          totalCount: allGoals.length,
                          activeCount: activeCount,
                          achievedCount: achievedCount,
                          pausedCount: pausedCount,
                          abandonedCount: abandonedCount,
                          avgProgress: avgProgress,
                        );
                      }
                      if (visibleGoals.isEmpty) {
                        return _buildNoFilterMatches(context, isEn);
                      }
                      final goal = visibleGoals[i - 1];
                      return _GoalCard(
                        key: _keyForGoal(goal.id),
                        goal: goal,
                        highlighted: goal.id == _highlightedGoalId,
                        compactHeight: compactHeight,
                        onToggleMilestone: (milestoneId) =>
                            _toggleMilestone(provider, goal, milestoneId),
                        onQuickStep: _busyGoalIds.contains(goal.id)
                            ? null
                            : () => _quickProgressStep(provider, goal),
                      );
                    },
                  ),
                ),
              ),
      ),
      floatingActionButton: allGoals.isEmpty
          ? null
          : FloatingActionButton.extended(
              heroTag: 'goal_add_fab',
              onPressed: () => _openEdit(context),
              icon: const Icon(Icons.add),
              label: Text(
                I18n.tr('goal.new'),
                style: const TextStyle(fontWeight: FontWeight.normal),
              ),
            ),
    );

    if (!isLiquidGlass || hasBrandSurface) {
      return scaffold;
    }
    return Material(
      color: routeBackground,
      child: BrandBackground(child: scaffold),
    );
  }

  Widget _buildEmptyGoalsView(
    BuildContext context,
    bool isEn,
    double dpr,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardBg = _goalFlatCardBackground(context);
    final iconBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.18 : 0.10),
      cardBg,
    );
    final secondaryColor = _goalReadableSecondaryText(context);
    final outlinedFg = _ensureContrast(
      appReadableForeground(cardBg, cs.primary),
      cardBg,
      minContrast: 4.85,
    );

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.paddingOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: AppSurfaceCard(
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            elevation: 0,
            boxShadow: const [],
            border: appCardBorder(context),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(
                      surfaceStyle?.cardRadius ?? DesignTokens.radiusCard,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Image.asset(
                    goalFeatureIconAsset,
                    width: 34,
                    height: 34,
                    cacheWidth: ImageDecodeCache.boundedCachePixels(34, dpr),
                    cacheHeight: ImageDecodeCache.boundedCachePixels(34, dpr),
                    gaplessPlayback: true,
                    errorBuilder: (context, error, stackTrace) => Icon(
                      Icons.flag_circle_outlined,
                      size: 30,
                      color: cs.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  I18n.tr('goal.empty'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15.5,
                    color: cs.onSurface,
                    fontWeight: FontWeight.normal,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isEn
                      ? 'Break big ambitions into milestones or pick a ready-made template'
                      : '把长期愿望拆成可执行里程碑，或从推荐模板快速起步',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: secondaryColor,
                    fontWeight: FontWeight.normal,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: () => _openEdit(context),
                      style: appSecondaryFilledButtonStyle(context).copyWith(
                        minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(
                        I18n.tr('goal.create'),
                        style: const TextStyle(fontWeight: FontWeight.normal),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _openRecommended(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: outlinedFg,
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                  side: appControlBorderSide(context),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            surfaceStyle?.smallTileRadius ??
                                DesignTokens.radiusControl,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                      label: Text(
                        I18n.tr('goal.recommended_templates'),
                        style: const TextStyle(fontWeight: FontWeight.normal),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterAndSearchHeader(
    BuildContext context, {
    required bool isEn,
    required bool compactHeight,
    required int totalCount,
    required int activeCount,
    required int achievedCount,
    required int pausedCount,
    required int abandonedCount,
    required double avgProgress,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardBg = _goalFlatCardBackground(context);
    final selectedBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.22 : 0.12),
      cardBg,
    );
    final unselectedBg = cardBg;
    final selectedFg = _ensureContrast(
      cs.primary,
      selectedBg,
      minContrast: 4.85,
    );
    final unselectedFg = _ensureContrast(
      cs.onSurfaceVariant,
      unselectedBg,
      minContrast: 4.85,
    );

    final averageLabel = isEn ? 'Avg progress' : '平均进度';
    final statusItems = <(_GoalStatusFilter, String, int)>[
      (_GoalStatusFilter.all, isEn ? 'All' : '全部', totalCount),
      (_GoalStatusFilter.active, isEn ? 'Active' : '进行中', activeCount),
      (_GoalStatusFilter.achieved, isEn ? 'Achieved' : '已达成', achievedCount),
      (_GoalStatusFilter.paused, isEn ? 'Paused' : '已暂停', pausedCount),
      if (abandonedCount > 0 || _statusFilter == _GoalStatusFilter.abandoned)
        (
          _GoalStatusFilter.abandoned,
          isEn ? 'Abandoned' : '已放弃',
          abandonedCount,
        ),
    ];

    final sortLabel = switch (_sortOrder) {
      _GoalSortOrder.defaultOrder => isEn ? 'Default' : '默认排序',
      _GoalSortOrder.deadlineSoonest => isEn ? 'Deadline' : '截止日期',
      _GoalSortOrder.progressDesc => isEn ? 'Progress ↓' : '进度降序',
      _GoalSortOrder.progressAsc => isEn ? 'Progress ↑' : '进度升序',
    };

    final sortButtonFg = _sortOrder == _GoalSortOrder.defaultOrder
        ? unselectedFg
        : _ensureContrast(cs.primary, cardBg);

    final sortControl = PopupMenuButton<_GoalSortOrder>(
      key: const ValueKey('goal_sort_button'),
      initialValue: _sortOrder,
      tooltip: isEn ? 'Sort goals' : '目标排序',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      onSelected: (value) => setState(() => _sortOrder = value),
      itemBuilder: (_) {
        final options = [
          (_GoalSortOrder.defaultOrder, isEn ? 'Default order' : '默认排序'),
          (
            _GoalSortOrder.deadlineSoonest,
            isEn ? 'Deadline soonest' : '截止日期最近',
          ),
          (_GoalSortOrder.progressDesc, isEn ? 'Highest progress' : '进度从高到低'),
          (_GoalSortOrder.progressAsc, isEn ? 'Lowest progress' : '进度从低到高'),
        ];
        return [
          for (final (order, label) in options)
            PopupMenuItem(
              value: order,
              child: Row(
                children: [
                  Expanded(child: AppSecondaryMenuText(label)),
                  if (_sortOrder == order) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.check_rounded, size: 16, color: cs.primary),
                  ],
                ],
              ),
            ),
        ];
      },
      child: Container(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(
            surfaceStyle?.smallTileRadius ?? DesignTokens.radiusControl,
          ),
          border: appControlBorder(context),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
            final compact = constraints.maxWidth < 102 * scale;
            return Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.sort_rounded,
                  size: 20,
                  color: sortButtonFg,
                  semanticLabel: compact ? sortLabel : null,
                ),
                if (!compact) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      sortLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: sortButtonFg),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );

    final searchField = TextField(
      key: const ValueKey('goal_search_field'),
      controller: _searchController,
      onChanged: (value) => setState(() => _searchQuery = value),
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.normal),
      decoration: InputDecoration(
        hintText: isEn ? 'Search goals or milestones...' : '搜索目标标题、描述或里程碑...',
        prefixIcon: const Icon(Icons.search, size: 18),
        suffixIcon: _searchQuery.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close, size: 18),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              ),
        isDense: true,
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: compactHeight ? 8 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              return Row(
                children: [
                  Expanded(child: searchField),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.36,
                    ),
                    child: sortControl,
                  ),
                ],
              );
            },
          ),
          SizedBox(height: compactHeight ? 6 : 8),
          Wrap(
            key: const ValueKey('goal_summary_strip'),
            spacing: 12,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (filter, label, count) in statusItems) ...[
                      if (filter != statusItems.first.$1)
                        const SizedBox(width: 6),
                      ChoiceChip(
                        key: ValueKey('goal_filter_${filter.name}'),
                        label: Text(
                          '$label $count',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: _statusFilter == filter
                                ? selectedFg
                                : unselectedFg,
                            fontWeight: FontWeight.normal,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        selected: _statusFilter == filter,
                        showCheckmark: false,
                        onSelected: (_) =>
                            setState(() => _statusFilter = filter),
                        backgroundColor: unselectedBg,
                        selectedColor: selectedBg,
                        side: appControlBorderSide(
                          context,
                          selected: _statusFilter == filter,
                        ),
                        shape: const StadiumBorder(),
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: compactHeight ? 2 : 4,
                        ),
                        labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                        visualDensity: const VisualDensity(
                          horizontal: -2,
                          vertical: -2,
                        ),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ],
                  ],
                ),
              ),
              InkWell(
                onTap: () =>
                    setState(() => _statusFilter = _GoalStatusFilter.all),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '$averageLabel ${(avgProgress * 100).round()}%',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNoFilterMatches(BuildContext context, bool isEn) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final secondaryColor = _goalReadableSecondaryText(context);
    final cardBg = _goalFlatCardBackground(context);
    final resetFg = _ensureContrast(
      appReadableForeground(cardBg, cs.primary),
      cardBg,
      minContrast: 4.85,
    );

    return AppSurfaceCard(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      elevation: 0,
      boxShadow: const [],
      border: appCardBorder(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.filter_list_off_rounded, size: 32, color: secondaryColor),
          const SizedBox(height: 10),
          Text(
            isEn ? 'No matching goals' : '没有符合条件的目标',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              color: cs.onSurface,
              fontWeight: FontWeight.normal,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isEn
                ? 'Try clearing filters or create a new goal'
                : '可以重置筛选条件，或直接新建 / 选用模板',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: secondaryColor,
              fontWeight: FontWeight.normal,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () {
                  _searchController.clear();
                  setState(() {
                    _searchQuery = '';
                    _statusFilter = _GoalStatusFilter.all;
                    _sortOrder = _GoalSortOrder.defaultOrder;
                  });
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: resetFg,
                  side: appControlBorderSide(context),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(
                  isEn ? 'Reset filters' : '重置筛选',
                  style: const TextStyle(fontWeight: FontWeight.normal),
                ),
              ),
              FilledButton.icon(
                onPressed: () => _openEdit(context),
                style: appSecondaryFilledButtonStyle(context),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(
                  I18n.tr('goal.create'),
                  style: const TextStyle(fontWeight: FontWeight.normal),
                ),
              ),
              TextButton.icon(
                onPressed: () => _openRecommended(context),
                style: TextButton.styleFrom(foregroundColor: resetFg),
                icon: const Icon(Icons.auto_awesome_outlined, size: 16),
                label: Text(
                  I18n.tr('goal.recommended_templates'),
                  style: const TextStyle(fontWeight: FontWeight.normal),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _toggleMilestone(
    GoalProvider provider,
    GoalItem goal,
    String milestoneId,
  ) async {
    try {
      await provider.toggleMilestone(goal.id, milestoneId);
    } catch (error) {
      if (!mounted) return;
      final isEn = I18n.current == AppLocale.en;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            error is StateError
                ? error.message
                : (isEn ? 'Unable to update milestone' : '无法更新里程碑状态'),
          ),
        ),
      );
    }
  }

  Future<void> _quickProgressStep(GoalProvider provider, GoalItem goal) async {
    if (!mounted || !_busyGoalIds.add(goal.id)) return;
    setState(() {});
    goal =
        provider.goals.where((item) => item.id == goal.id).firstOrNull ?? goal;
    final isEn = I18n.current == AppLocale.en;
    try {
      if (goal.autoProgress && goal.milestones.isNotEmpty) {
        final next = goal.milestones.where((m) => !m.isCompleted).firstOrNull;
        if (next == null) return;
        await provider.toggleMilestone(goal.id, next.id);
        if (!mounted) return;
        _showUndoSnackBar(
          isEn ? 'Completed "${next.title}"' : '已完成里程碑「${next.title}」',
          () => provider.toggleMilestone(goal.id, next.id),
        );
        return;
      }

      if (!goal.autoProgress) {
        final prevProgress = goal.progress;
        final prevStatus = goal.status;
        final nextProgress =
            ((prevProgress + 0.1).clamp(0.0, 1.0) * 100).round() / 100.0;
        if (nextProgress <= prevProgress && prevProgress >= 1.0) return;
        await provider.setManualProgress(goal.id, nextProgress);
        if (!mounted) return;
        final pct = (nextProgress * 100).round();
        _showUndoSnackBar(
          isEn ? 'Progress updated to $pct%' : '进度已更新至 $pct%',
          () async {
            await provider.setManualProgress(goal.id, prevProgress);
            if (prevStatus != GoalStatus.achieved && nextProgress >= 1.0) {
              await provider.setStatus(goal.id, prevStatus);
            }
          },
        );
        return;
      }

      final prevStatus = goal.status;
      final prevProgress = goal.progress;
      await provider.setStatus(goal.id, GoalStatus.achieved);
      if (!mounted) return;
      _showUndoSnackBar(
        isEn ? 'Marked "${goal.title}" achieved' : '已标记「${goal.title}」达成',
        () async {
          await provider.setStatus(goal.id, prevStatus);
          if (goal.autoProgress) {
            final current = provider.goals
                .where((g) => g.id == goal.id)
                .firstOrNull;
            if (current != null) {
              current.progress = prevProgress;
              await provider.update(current);
            }
          }
        },
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            error is StateError
                ? error.message
                : (isEn ? 'Unable to update goal progress' : '无法更新目标进度'),
          ),
        ),
      );
    } finally {
      _busyGoalIds.remove(goal.id);
      if (mounted) setState(() {});
    }
  }

  void _showUndoSnackBar(String message, Future<void> Function() onUndo) {
    final isEn = I18n.current == AppLocale.en;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          content: Text(message),
          action: SnackBarAction(
            label: isEn ? 'Undo' : '撤销',
            onPressed: () {
              onUndo().catchError((Object _) {});
            },
          ),
        ),
      );
  }

  void _openEdit(BuildContext context, {GoalItem? goal}) {
    final hasTheme = context.read<ThemeProvider?>() != null;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => hasTheme
            ? BrandRouteSurface(child: GoalEditScreen(goal: goal))
            : GoalEditScreen(goal: goal),
      ),
    );
  }

  Future<void> _openRecommended(BuildContext context) async {
    final hasTheme = context.read<ThemeProvider?>() != null;
    final added = await Navigator.push<GoalItem>(
      context,
      MaterialPageRoute<GoalItem>(
        builder: (_) => hasTheme
            ? const BrandRouteSurface(child: RecommendedGoalsPicker())
            : const RecommendedGoalsPicker(),
      ),
    );
    if (!mounted || added == null) return;
    setState(() {
      _statusFilter = _GoalStatusFilter.all;
      _searchQuery = '';
      _searchController.clear();
      _highlightedGoalId = added.id;
      _scrolledGoalId = null;
    });
  }
}

class _GoalCard extends StatelessWidget {
  final GoalItem goal;
  final bool highlighted;
  final bool compactHeight;
  final ValueChanged<String>? onToggleMilestone;
  final VoidCallback? onQuickStep;

  const _GoalCard({
    super.key,
    required this.goal,
    this.highlighted = false,
    this.compactHeight = false,
    this.onToggleMilestone,
    this.onQuickStep,
  });

  String _statusText() => switch (goal.status) {
    GoalStatus.active => I18n.tr('goal.status.active'),
    GoalStatus.paused => I18n.tr('goal.status.paused'),
    GoalStatus.achieved => I18n.tr('goal.status.achieved'),
    GoalStatus.abandoned => I18n.tr('goal.status.abandoned'),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isEn = I18n.current == AppLocale.en;
    final color = Color(goal.colorValue);
    final progress = goal.computedProgress.clamp(0.0, 1.0);
    final days = goal.daysRemaining;
    final hasDeadline = goal.targetDate != null;
    final deadlineLabel = hasDeadline
        ? (days >= 0
              ? '${I18n.tr('goal.days_remaining.prefix')}$days'
                    '${I18n.tr('goal.days_remaining.suffix')}'
              : '${I18n.tr('goal.overdue.prefix')}${-days}'
                    '${I18n.tr('goal.overdue.suffix')}')
        : (isEn ? 'No deadline' : '无期限');

    final shareProvider = context.watch<ShareProvider?>();
    final canEdit = shareProvider?.canEdit(goal.workspaceId) ?? true;
    final isShared =
        goal.workspaceId.trim().isNotEmpty &&
        goal.workspaceId.trim() != 'private';
    final cardBg = _goalFlatCardBackground(context);

    final isTerminalStatus =
        goal.status == GoalStatus.achieved ||
        goal.status == GoalStatus.abandoned;
    final isOverdue = hasDeadline && days < 0 && !isTerminalStatus;
    final hideDeadline = hasDeadline && days < 0 && isTerminalStatus;
    final effectiveProgressColor = _goalReadableProgressColor(color, context);
    final secondaryTextColor = _goalReadableSecondaryText(context);

    final deadlineColor = isOverdue
        ? _ensureContrast(cs.error, cardBg)
        : secondaryTextColor;
    final squircleBg = Color.alphaBlend(
      color.withValues(alpha: isDark ? 0.18 : 0.12),
      cardBg,
    );
    final squircleIconColor = _ensureContrast(
      color,
      squircleBg,
      minContrast: 4.85,
    );

    final nextPendingMilestone = goal.milestones
        .where((m) => !m.isCompleted)
        .firstOrNull;
    final showQuickStep =
        goal.status == GoalStatus.active &&
        canEdit &&
        onQuickStep != null &&
        (!goal.autoProgress
            ? goal.progress < 1.0
            : (goal.milestones.isEmpty || nextPendingMilestone != null));
    final quickStepLabel = !goal.autoProgress
        ? '+10%'
        : (nextPendingMilestone != null
              ? (isEn ? '+1 step' : '+1 步')
              : (isEn ? 'Achieve' : '达成'));
    final quickStepBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.20 : 0.10),
      cardBg,
    );
    final quickStepFg = _ensureContrast(
      cs.primary,
      quickStepBg,
      minContrast: 4.85,
    );

    final targetDateText = goal.targetDate == null
        ? null
        : AppDateFormat.date(context, goal.targetDate!);

    final hasRecurrence = goal.recurrence.frequency != RecurrenceFrequency.none;
    final recurrenceLabel = hasRecurrence
        ? RecommendedGoalsUiCopy.recurrence(goal.recurrence, goal.scheduling)
        : null;

    return AppSurfaceCard(
      margin: EdgeInsets.only(bottom: compactHeight ? 8 : 10),
      padding: EdgeInsets.all(compactHeight ? 11 : 14),
      elevation: 0,
      boxShadow: const [],
      borderRadius: BorderRadius.circular(
        surfaceStyle?.cardRadius ?? DesignTokens.radiusCard,
      ),
      border: highlighted
          ? appControlBorder(context, selected: true)
          : appCardBorder(context),
      onTap: () {
        final hasTheme = context.read<ThemeProvider?>() != null;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => hasTheme
                ? BrandRouteSurface(child: GoalEditScreen(goal: goal))
                : GoalEditScreen(goal: goal),
          ),
        );
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final stepInHeader =
              showQuickStep && constraints.maxWidth >= 300 * scale;

          Widget buildIconBox() => Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: squircleBg,
              borderRadius: BorderRadius.circular(
                surfaceStyle?.smallTileRadius ?? DesignTokens.radiusControl,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              goalIconFromName(goal.icon),
              size: 17,
              color: squircleIconColor,
            ),
          );

          Widget buildQuickStepButton() => Material(
            color: Colors.transparent,
            child: InkWell(
              key: ValueKey('goal_quick_progress_${goal.id}'),
              borderRadius: BorderRadius.circular(999),
              onTap: onQuickStep,
              child: Tooltip(
                message: nextPendingMilestone != null
                    ? (isEn
                          ? 'Complete next step: ${nextPendingMilestone.title}'
                          : '完成下一步：${nextPendingMilestone.title}')
                    : (isEn ? 'Quick update progress' : '快速推进进度'),
                child: Ink(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: quickStepBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        goal.autoProgress && goal.milestones.isEmpty
                            ? Icons.check_rounded
                            : Icons.bolt_rounded,
                        size: 13,
                        color: quickStepFg,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          quickStepLabel,
                          style: TextStyle(
                            fontSize: 12,
                            color: quickStepFg,
                            fontWeight: FontWeight.normal,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  buildIconBox(),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          goal.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            color: cs.onSurface,
                            fontWeight: FontWeight.normal,
                          ),
                        ),
                        if (goal.description.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            goal.description,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: secondaryTextColor,
                              fontWeight: FontWeight.normal,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (stepInHeader) ...[
                    const SizedBox(width: 8),
                    buildQuickStepButton(),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progress,
                        backgroundColor: color.withValues(
                          alpha: isDark ? 0.18 : 0.11,
                        ),
                        color: color,
                        minHeight: 6,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${(progress * 100).toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 13,
                      color: effectiveProgressColor,
                      fontWeight: FontWeight.normal,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.start,
                children: [
                  Text(
                    _statusText(),
                    style: TextStyle(fontSize: 12.5, color: secondaryTextColor),
                  ),
                  if (isShared)
                    _GoalMetaChip(
                      icon: Icons.groups_2_outlined,
                      label: _workspaceLabel(
                        shareProvider,
                        goal.workspaceId.trim(),
                      ),
                      color: secondaryTextColor,
                    ),
                  _GoalMetaChip(
                    icon: Icons.check_circle_outline,
                    label:
                        '${I18n.tr('goal.milestone.prefix')}'
                        '${goal.milestones.where((m) => m.isCompleted).length}/'
                        '${goal.milestones.length}',
                    color: secondaryTextColor,
                  ),
                  if (!hideDeadline)
                    _GoalMetaChip(
                      icon: isOverdue
                          ? Icons.warning_amber_rounded
                          : (hasDeadline
                                ? Icons.schedule
                                : Icons.all_inclusive),
                      label: deadlineLabel,
                      color: deadlineColor,
                    ),
                  if (targetDateText != null)
                    _GoalMetaChip(
                      icon: Icons.event_outlined,
                      label: targetDateText,
                      color: secondaryTextColor,
                    ),
                  if (recurrenceLabel != null)
                    _GoalMetaChip(
                      icon: Icons.repeat_rounded,
                      label: recurrenceLabel,
                      color: secondaryTextColor,
                    ),
                  if (goal.dailyTargetCount != null &&
                      goal.dailyTargetCount! > 0)
                    _GoalMetaChip(
                      icon: Icons.format_list_numbered,
                      label: isEn
                          ? '${goal.dailyTargetCount}/day'
                          : '每日 ${goal.dailyTargetCount} 次',
                      color: secondaryTextColor,
                    ),
                  if (goal.timeTargetSeconds != null &&
                      goal.timeTargetSeconds! > 0)
                    _GoalMetaChip(
                      icon: Icons.hourglass_bottom_outlined,
                      label: RecommendedGoalsUiCopy.duration(
                        goal.timeTargetSeconds!,
                      ),
                      color: secondaryTextColor,
                    ),
                  if (showQuickStep && !stepInHeader) buildQuickStepButton(),
                ],
              ),
              if (goal.milestones.isNotEmpty) ...[
                SizedBox(height: compactHeight ? 6 : 10),
                Divider(
                  height: 0.5,
                  thickness: 0.5,
                  color: appControlBorderSide(context).color,
                ),
                SizedBox(height: compactHeight ? 4 : 6),
                Column(
                  children: [
                    for (final milestone in goal.milestones)
                      InkWell(
                        key: ValueKey(
                          'goal_inline_milestone_${goal.id}_${milestone.id}',
                        ),
                        borderRadius: BorderRadius.circular(8),
                        onTap: !canEdit || onToggleMilestone == null
                            ? null
                            : () => onToggleMilestone!(milestone.id),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: compactHeight ? 1 : 2,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: compactHeight ? 24 : 28,
                                height: compactHeight ? 24 : 28,
                                child: Checkbox(
                                  value: milestone.isCompleted,
                                  onChanged:
                                      !canEdit || onToggleMilestone == null
                                      ? null
                                      : (_) => onToggleMilestone!(milestone.id),
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  milestone.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: milestone.isCompleted
                                        ? secondaryTextColor
                                        : cs.onSurface.withValues(alpha: 0.86),
                                    decoration: milestone.isCompleted
                                        ? TextDecoration.lineThrough
                                        : null,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  String _workspaceLabel(ShareProvider? provider, String workspaceId) {
    for (final workspace in provider?.workspaces ?? const []) {
      if (workspace.id == workspaceId) return workspace.name;
    }
    return I18n.current == AppLocale.en ? 'Shared' : '共享';
  }
}

class _GoalMetaChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _GoalMetaChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: color,
              fontWeight: FontWeight.normal,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
