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

Border _goalCardBorder(
  BuildContext context, {
  bool highlighted = false,
  bool forceHairlineOnIos = true,
}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  if (highlighted) {
    return Border.all(color: cs.primary, width: 0.6);
  }
  final surfaceStyle = appSurfaceStyleOf(context);
  final themeBorder = surfaceStyle?.cardBorder;
  final hasEmptyThemeBorder =
      themeBorder != null &&
      themeBorder.top == BorderSide.none &&
      themeBorder.right == BorderSide.none &&
      themeBorder.bottom == BorderSide.none &&
      themeBorder.left == BorderSide.none;
  final hairlineColor = isDark
      ? cs.outlineVariant.withValues(alpha: 0.22)
      : (Color.lerp(DesignTokens.defaultBorder, cs.outlineVariant, 0.35) ??
                DesignTokens.defaultBorder)
            .withValues(alpha: 0.72);
  if (themeBorder == null || (forceHairlineOnIos && hasEmptyThemeBorder)) {
    return Border.all(color: hairlineColor, width: 0.5);
  }
  return themeBorder;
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

Color _goalReadableDeadlineColor(
  Color color,
  Color background, {
  double minContrast = 4.85,
}) {
  return _ensureContrast(color, background, minContrast: minContrast);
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
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final routeBackground = isDark ? cs.surface : cs.surfaceContainerLowest;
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
            ? _buildEmptyGoalsView(context, isEn, dpr, bottomClearance)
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
                        2 + (visibleGoals.isEmpty ? 1 : visibleGoals.length),
                    itemBuilder: (_, i) {
                      if (i == 0) {
                        return Padding(
                          padding: EdgeInsets.only(
                            bottom: compactHeight ? 6 : 10,
                          ),
                          child: _GoalSummaryStrip(
                            activeCount: activeCount,
                            achievedCount: achievedCount,
                            avgProgress: avgProgress,
                            isEn: isEn,
                            compact: compactHeight,
                            onSelectFilter: (filter) =>
                                setState(() => _statusFilter = filter),
                          ),
                        );
                      }
                      if (i == 1) {
                        return _buildFilterAndSearchHeader(
                          context,
                          isEn: isEn,
                          compactHeight: compactHeight,
                          totalCount: allGoals.length,
                          activeCount: activeCount,
                          achievedCount: achievedCount,
                          pausedCount: pausedCount,
                          abandonedCount: abandonedCount,
                        );
                      }
                      if (visibleGoals.isEmpty) {
                        return _buildNoFilterMatches(context, isEn);
                      }
                      final goal = visibleGoals[i - 2];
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
      floatingActionButton: FloatingActionButton.extended(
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
    double bottomClearance,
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
        padding: EdgeInsets.fromLTRB(16, 16, 16, bottomClearance),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: AppSurfaceCard(
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            elevation: 0,
            boxShadow: const [],
            border: _goalCardBorder(context),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(
                      surfaceStyle?.cardRadius ?? 16,
                    ),
                    border: Border.all(
                      color: cs.primary.withValues(alpha: 0.16),
                      width: 0.45,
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
                        side: BorderSide(
                          color: cs.primary.withValues(alpha: 0.34),
                          width: 0.5,
                        ),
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

    final sortButtonBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.34 : 0.48),
      cardBg,
    );
    final sortButtonFg = _ensureContrast(
      appReadableForeground(sortButtonBg, cs.onSurface),
      sortButtonBg,
      minContrast: 4.85,
    );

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
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: sortButtonBg,
          borderRadius: BorderRadius.circular(
            surfaceStyle?.smallTileRadius ?? 12,
          ),
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: isDark ? 0.28 : 0.42),
            width: 0.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sort_rounded, size: 16, color: sortButtonFg),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                sortLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: sortButtonFg,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: sortButtonFg,
            ),
          ],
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
              final textScale = MediaQuery.textScalerOf(context).scale(1.0);
              final stackSort =
                  constraints.maxWidth < 300 ||
                  (constraints.maxWidth < 360 && textScale >= 1.65);
              if (stackSort) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    searchField,
                    SizedBox(height: compactHeight ? 6 : 8),
                    Align(alignment: Alignment.centerRight, child: sortControl),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: searchField),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.44,
                    ),
                    child: sortControl,
                  ),
                ],
              );
            },
          ),
          SizedBox(height: compactHeight ? 6 : 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (filter, label, count) in statusItems) ...[
                  if (filter != statusItems.first.$1) const SizedBox(width: 6),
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
                    onSelected: (_) => setState(() => _statusFilter = filter),
                    backgroundColor: unselectedBg,
                    selectedColor: selectedBg,
                    side: BorderSide(
                      color: _statusFilter == filter
                          ? cs.primary.withValues(alpha: isDark ? 0.42 : 0.30)
                          : cs.outlineVariant.withValues(
                              alpha: isDark ? 0.24 : 0.34,
                            ),
                      width: 0.5,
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
      border: _goalCardBorder(context),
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
                  side: BorderSide(
                    color: cs.primary.withValues(alpha: 0.30),
                    width: 0.5,
                  ),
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

class _GoalSummaryStrip extends StatelessWidget {
  final int activeCount;
  final int achievedCount;
  final double avgProgress;
  final bool isEn;
  final bool compact;
  final ValueChanged<_GoalStatusFilter> onSelectFilter;

  const _GoalSummaryStrip({
    required this.activeCount,
    required this.achievedCount,
    required this.avgProgress,
    required this.isEn,
    this.compact = false,
    required this.onSelectFilter,
  });

  double _measureWidth(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.localeOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _goalFlatCardBackground(context);
    final activeCardSkin = context.select<ThemeProvider?, CardSkinReward?>(
      (provider) => provider?.activeCardSkin,
    );
    final hasCardSkin =
        activeCardSkin != null &&
        activeCardSkin.id != ThemeProvider.defaultCardSkinId;
    final dividerColor = cs.outlineVariant.withValues(alpha: 0.26);

    final sageGreen = isDark
        ? DesignTokens.todoCompletedDark
        : DesignTokens.defaultSuccess;
    final warmAmber = isDark
        ? DesignTokens.todoDueSoonDark
        : DesignTokens.defaultWarning;

    final metrics = [
      (
        label: isEn ? 'Active' : '进行中',
        value: '$activeCount',
        icon: Icons.flag_outlined,
        accent: cs.primary,
        onTap: () => onSelectFilter(_GoalStatusFilter.active),
      ),
      (
        label: isEn ? 'Completed' : '已完成',
        value: '$achievedCount',
        icon: Icons.check_circle_outline,
        accent: sageGreen,
        onTap: () => onSelectFilter(_GoalStatusFilter.achieved),
      ),
      (
        label: isEn ? 'Avg progress' : '平均进度',
        value: '${(avgProgress * 100).round()}%',
        icon: Icons.trending_up_rounded,
        accent: warmAmber,
        onTap: () => onSelectFilter(_GoalStatusFilter.all),
      ),
    ];

    final labelStyle = (theme.textTheme.bodySmall ?? const TextStyle())
        .copyWith(
          fontSize: 12,
          color: _ensureContrast(
            appReadableForeground(cardBg, cs.onSurfaceVariant),
            cardBg,
            minContrast: 4.85,
          ),
          fontWeight: FontWeight.normal,
          height: 1.2,
        );
    final valueStyle = (theme.textTheme.bodyMedium ?? const TextStyle())
        .copyWith(
          fontSize: 16,
          color: cs.onSurface,
          fontWeight: FontWeight.normal,
          height: 1.15,
          fontFeatures: const [FontFeature.tabularFigures()],
        );

    return AppSurfaceCard(
      key: const ValueKey('goal_summary_strip'),
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      border: hasCardSkin ? null : _goalCardBorder(context),
      elevation: 0,
      boxShadow: const [],
      child: compact
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < metrics.length; i++) ...[
                    if (i > 0)
                      Container(width: 0.5, height: 18, color: dividerColor),
                    _GoalSummaryCell(
                      label: metrics[i].label,
                      value: metrics[i].value,
                      icon: metrics[i].icon,
                      accent: metrics[i].accent,
                      cardBg: cardBg,
                      labelStyle: labelStyle,
                      valueStyle: valueStyle.copyWith(fontSize: 13),
                      onTap: metrics[i].onTap,
                      compactRow: true,
                      denseInline: true,
                    ),
                  ],
                ],
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final availableWidth = constraints.maxWidth;
                const cellPadding = 20.0;
                const iconReserve = 18.0;
                var requiredCellWidth = 0.0;
                for (final item in metrics) {
                  final labelW =
                      iconReserve +
                      _measureWidth(context, item.label, labelStyle);
                  final valueW = _measureWidth(context, item.value, valueStyle);
                  requiredCellWidth = math.max(
                    requiredCellWidth,
                    cellPadding + math.max(labelW, valueW) + 2.0,
                  );
                }

                final fitsThree =
                    !availableWidth.isFinite ||
                    availableWidth >= requiredCellWidth * 3 + 2.0;

                final verticalDivider = VerticalDivider(
                  width: 0.5,
                  thickness: 0.5,
                  indent: 10,
                  endIndent: 10,
                  color: dividerColor,
                );
                final horizontalDivider = Divider(
                  height: 0.5,
                  thickness: 0.5,
                  indent: 12,
                  endIndent: 12,
                  color: dividerColor,
                );

                if (fitsThree) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < metrics.length; i++) ...[
                          if (i > 0) verticalDivider,
                          Expanded(
                            child: _GoalSummaryCell(
                              label: metrics[i].label,
                              value: metrics[i].value,
                              icon: metrics[i].icon,
                              accent: metrics[i].accent,
                              cardBg: cardBg,
                              labelStyle: labelStyle,
                              valueStyle: valueStyle,
                              onTap: metrics[i].onTap,
                              compactRow: false,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < metrics.length; i++) ...[
                      if (i > 0) horizontalDivider,
                      _GoalSummaryCell(
                        label: metrics[i].label,
                        value: metrics[i].value,
                        icon: metrics[i].icon,
                        accent: metrics[i].accent,
                        cardBg: cardBg,
                        labelStyle: labelStyle,
                        valueStyle: valueStyle,
                        onTap: metrics[i].onTap,
                        compactRow: true,
                      ),
                    ],
                  ],
                );
              },
            ),
    );
  }
}

class _GoalSummaryCell extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final Color cardBg;
  final TextStyle labelStyle;
  final TextStyle valueStyle;
  final VoidCallback onTap;
  final bool compactRow;
  final bool denseInline;

  const _GoalSummaryCell({
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    required this.cardBg,
    required this.labelStyle,
    required this.valueStyle,
    required this.onTap,
    required this.compactRow,
    this.denseInline = false,
  });

  @override
  Widget build(BuildContext context) {
    final iconColor = _ensureContrast(accent, cardBg, minContrast: 4.85);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: denseInline ? 34 : 44),
        child: Padding(
          padding: denseInline
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 5)
              : const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: denseInline
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 13, color: iconColor),
                    const SizedBox(width: 4),
                    Text(label, style: labelStyle),
                    const SizedBox(width: 6),
                    Text(value, style: valueStyle),
                  ],
                )
              : compactRow
              ? Row(
                  children: [
                    Icon(icon, size: 14, color: iconColor),
                    const SizedBox(width: 6),
                    Expanded(child: Text(label, style: labelStyle)),
                    const SizedBox(width: 8),
                    Text(value, style: valueStyle),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 13, color: iconColor),
                        const SizedBox(width: 4),
                        Flexible(child: Text(label, style: labelStyle)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(value, style: valueStyle),
                  ],
                ),
        ),
      ),
    );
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

  Color _statusColor(BuildContext context, bool isDark) {
    final cs = Theme.of(context).colorScheme;
    return switch (goal.status) {
      GoalStatus.active => cs.primary,
      GoalStatus.paused =>
        isDark ? const Color(0xFF9CA8BC) : cs.onSurfaceVariant,
      GoalStatus.achieved =>
        isDark ? DesignTokens.todoCompletedDark : DesignTokens.defaultSuccess,
      GoalStatus.abandoned => cs.error,
    };
  }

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
    final statusColor = _statusColor(context, isDark);
    final cardBg = _goalFlatCardBackground(context);

    final warmAmber = isDark
        ? DesignTokens.todoDueSoonDark
        : DesignTokens.defaultWarning;
    final isTerminalStatus =
        goal.status == GoalStatus.achieved ||
        goal.status == GoalStatus.abandoned;
    final isOverdue = hasDeadline && days < 0 && !isTerminalStatus;
    final hideDeadlineBadge = hasDeadline && days < 0 && isTerminalStatus;
    final deadlineAccent = !hasDeadline || goal.status == GoalStatus.abandoned
        ? cs.onSurfaceVariant
        : (isOverdue
              ? cs.error
              : (goal.status == GoalStatus.achieved
                    ? (isDark
                          ? DesignTokens.todoCompletedDark
                          : DesignTokens.defaultSuccess)
                    : warmAmber));
    final showDeadlinePill = hasDeadline && !isTerminalStatus;

    final effectiveProgressColor = _goalReadableProgressColor(color, context);
    final secondaryTextColor = _goalReadableSecondaryText(context);

    final statusPillBg = Color.alphaBlend(
      statusColor.withValues(alpha: isDark ? 0.18 : 0.11),
      cardBg,
    );
    final readableStatusColor = _ensureContrast(
      statusColor,
      statusPillBg,
      minContrast: 4.85,
    );

    final deadlinePillBg = showDeadlinePill
        ? Color.alphaBlend(
            deadlineAccent.withValues(alpha: isDark ? 0.18 : 0.10),
            cardBg,
          )
        : cardBg;
    final effectiveDeadlineColor = _goalReadableDeadlineColor(
      deadlineAccent,
      deadlinePillBg,
      minContrast: 4.85,
    );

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
      border: _goalCardBorder(context, highlighted: highlighted),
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
          final textScale = MediaQuery.textScalerOf(context).scale(1.0);
          final isStackedHeader =
              textScale >= 1.35 ||
              (constraints.maxWidth < 360 && textScale >= 1.2);

          Widget buildStatusPill() => Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: statusPillBg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: statusColor.withValues(alpha: isDark ? 0.28 : 0.18),
                width: 0.45,
              ),
            ),
            child: Text(
              _statusText(),
              style: TextStyle(
                fontSize: 12,
                color: readableStatusColor,
                fontWeight: FontWeight.normal,
              ),
            ),
          );

          Widget buildIconBox() => Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: squircleBg,
              borderRadius: BorderRadius.circular(
                surfaceStyle?.smallTileRadius ?? 9,
              ),
              border: Border.all(
                color: color.withValues(alpha: isDark ? 0.28 : 0.18),
                width: 0.45,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              goalIconFromName(goal.icon),
              size: 17,
              color: squircleIconColor,
            ),
          );

          Widget buildDeadlineWidget() {
            if (!showDeadlinePill) {
              return _GoalMetaChip(
                icon: hasDeadline ? Icons.schedule : Icons.all_inclusive,
                label: deadlineLabel,
                color: effectiveDeadlineColor,
              );
            }
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: deadlinePillBg,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: deadlineAccent.withValues(alpha: isDark ? 0.26 : 0.18),
                  width: 0.45,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    days < 0 ? Icons.warning_amber_rounded : Icons.schedule,
                    size: 12,
                    color: effectiveDeadlineColor,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      deadlineLabel,
                      style: TextStyle(
                        fontSize: 12,
                        color: effectiveDeadlineColor,
                        fontWeight: FontWeight.normal,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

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
                    border: Border.all(
                      color: cs.primary.withValues(alpha: isDark ? 0.34 : 0.24),
                      width: 0.5,
                    ),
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
                      Text(
                        quickStepLabel,
                        style: TextStyle(
                          fontSize: 12,
                          color: quickStepFg,
                          fontWeight: FontWeight.normal,
                          fontFeatures: const [FontFeature.tabularFigures()],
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
              if (isStackedHeader)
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
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (isShared)
                                _SharedGoalBadge(
                                  label: _workspaceLabel(
                                    shareProvider,
                                    goal.workspaceId.trim(),
                                  ),
                                ),
                              buildStatusPill(),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    buildIconBox(),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  goal.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    color: cs.onSurface,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ),
                              if (isShared) ...[
                                const SizedBox(width: 6),
                                _SharedGoalBadge(
                                  label: _workspaceLabel(
                                    shareProvider,
                                    goal.workspaceId.trim(),
                                  ),
                                ),
                              ],
                            ],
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
                    const SizedBox(width: 8),
                    buildStatusPill(),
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
                  _GoalMetaChip(
                    icon: Icons.check_circle_outline,
                    label:
                        '${I18n.tr('goal.milestone.prefix')}'
                        '${goal.milestones.where((m) => m.isCompleted).length}/'
                        '${goal.milestones.length}',
                    color: secondaryTextColor,
                  ),
                  if (!hideDeadlineBadge) buildDeadlineWidget(),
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
                  if (showQuickStep) buildQuickStepButton(),
                ],
              ),
              if (goal.milestones.isNotEmpty) ...[
                SizedBox(height: compactHeight ? 6 : 10),
                Divider(
                  height: 0.5,
                  thickness: 0.5,
                  color: cs.outlineVariant.withValues(alpha: 0.22),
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

class _SharedGoalBadge extends StatelessWidget {
  final String label;

  const _SharedGoalBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _goalFlatCardBackground(context);
    final badgeBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.18 : 0.10),
      cardBg,
    );
    final badgeColor = _ensureContrast(cs.primary, badgeBg, minContrast: 4.85);
    return Container(
      constraints: const BoxConstraints(maxWidth: 220),
      padding: const EdgeInsets.symmetric(
        horizontal: DesignTokens.spaceSm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: badgeBg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: cs.primary.withValues(alpha: 0.24),
          width: 0.45,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.groups_2_outlined, size: 12, color: badgeColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: badgeColor,
                fontWeight: FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
