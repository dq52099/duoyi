import 'package:flutter/material.dart';

import '../core/almanac_locale_format.dart';
import '../core/almanac_ui_copy.dart';
import '../core/design_tokens.dart';
import '../core/i18n.dart';
import '../core/i18n_date_format.dart';
import '../core/lunar_calendar.dart';
import '../services/almanac_tools_service.dart';
import '../services/holiday_calendar.dart';
import '../widgets/app_date_format.dart';
import '../widgets/app_date_picker.dart';
import '../widgets/brand_background.dart'
    show BrandBackground, BrandRouteSurface, LocaleStatePreservingRoute;
import '../widgets/surface_components.dart';
import 'almanac_screen.dart';

/// 万年历工具中心（P0/P1/P2）：
/// 0: 择吉日查询
/// 1: 法定放假安排与倒计时
/// 2: 日期计算与公农历互转
/// 3: 全年 24 节气表与生辰八字简排
class AlmanacToolsScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  final int initialTab;
  final DateTime? initialDate;
  final String? initialActivity;
  final DateTime? initialSecondDate;

  const AlmanacToolsScreen({
    super.key,
    this.initialTab = 0,
    this.initialDate,
    this.initialActivity,
    this.initialSecondDate,
  });

  @override
  State<AlmanacToolsScreen> createState() => _AlmanacToolsScreenState();
}

class _AlmanacToolsScreenState extends State<AlmanacToolsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      initialIndex: widget.initialTab.clamp(0, 3),
      vsync: this,
    );
    I18n.localeListenable.addListener(_onLocaleChanged);
  }

  void _onLocaleChanged() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_onLocaleChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _openAlmanacDate(DateTime date) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            BrandRouteSurface(child: AlmanacScreen(initialDate: date)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final routeBackground = isDark ? cs.surface : cs.surfaceContainerLowest;
    final hasBrandSurface =
        context.findAncestorWidgetOfExactType<BrandBackground>() != null ||
        context.findAncestorWidgetOfExactType<BrandRouteSurface>() != null;
    final tabSurface = isLiquidGlass && !isDark
        ? const Color(0xFFE5EEF8)
        : routeBackground;
    final activeTabInk = almanacReadableInk(tabSurface, cs.onSurface);
    final inactiveTabInk = almanacReadableInk(tabSurface, cs.onSurfaceVariant);
    final indicatorInk = almanacReadableInk(tabSurface, cs.primary);
    final baseDate = _dateOnly(widget.initialDate ?? DateTime.now());

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : routeBackground,
      appBar: AppBar(
        title: Text(AlmanacUiCopy.almanacToolsTitle),
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        centerTitle: false,
        titleSpacing: 4,
        leadingWidth: 44,
        backgroundColor: isLiquidGlass
            ? Colors.transparent
            : routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: activeTabInk,
          unselectedLabelColor: inactiveTabInk,
          indicatorColor: indicatorInk,
          dividerColor: cs.outlineVariant.withValues(
            alpha: isDark ? 0.22 : 0.28,
          ),
          dividerHeight: 0.5,
          labelStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.normal,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.normal,
          ),
          tabs: [
            Tab(
              key: const ValueKey('almanac_tools_tab_0'),
              text: AlmanacUiCopy.tabAuspiciousPicker,
            ),
            Tab(
              key: const ValueKey('almanac_tools_tab_1'),
              text: AlmanacUiCopy.tabHolidaySchedule,
            ),
            Tab(
              key: const ValueKey('almanac_tools_tab_2'),
              text: AlmanacUiCopy.tabDateTools,
            ),
            Tab(
              key: const ValueKey('almanac_tools_tab_3'),
              text: AlmanacUiCopy.tabSolarTermsBazi,
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _AuspiciousFinderTab(
            initialDate: baseDate,
            initialActivity: widget.initialActivity,
            onOpenAlmanac: _openAlmanacDate,
          ),
          _HolidayScheduleTab(
            initialDate: baseDate,
            onOpenAlmanac: _openAlmanacDate,
          ),
          _DateToolsTab(
            initialDate: baseDate,
            initialSecondDate: widget.initialSecondDate,
            onOpenAlmanac: _openAlmanacDate,
          ),
          _SolarTermsBaziTab(
            initialDate: baseDate,
            onOpenAlmanac: _openAlmanacDate,
          ),
        ],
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
}

// ---------------------------------------------------------------------------
// Tab 1: 择吉日查询
// ---------------------------------------------------------------------------
class _AuspiciousFinderTab extends StatefulWidget {
  final DateTime initialDate;
  final String? initialActivity;
  final ValueChanged<DateTime> onOpenAlmanac;

  const _AuspiciousFinderTab({
    required this.initialDate,
    required this.initialActivity,
    required this.onOpenAlmanac,
  });

  @override
  State<_AuspiciousFinderTab> createState() => _AuspiciousFinderTabState();
}

class _AuspiciousFinderTabState extends State<_AuspiciousFinderTab> {
  static const List<int> _rangeOptions = <int>[30, 90, 180, 365];

  late final TextEditingController _queryController;
  late DateTime _startDate;
  int _rangeDays = 90;
  bool _weekendsOrHolidaysOnly = false;
  String? _avoidZodiac;
  AuspiciousActivityPreset? _selectedPreset;

  @override
  void initState() {
    super.initState();
    _startDate = _clampSupportedSolar(widget.initialDate);
    final seed = widget.initialActivity?.trim();
    final activity = (seed != null && seed.isNotEmpty) ? seed : '嫁娶';
    for (final preset in AlmanacToolsService.presetActivities) {
      if (activity == preset.key ||
          activity == preset.labelZh ||
          activity.toLowerCase() == preset.labelEn.toLowerCase()) {
        _selectedPreset = preset;
        break;
      }
    }
    _queryController = TextEditingController(
      text:
          _selectedPreset?.localizedLabel() ??
          AlmanacLocaleFormat.formatActivityTerm(activity),
    );
    I18n.localeListenable.addListener(_localizePreset);
  }

  void _localizePreset() {
    final preset = _selectedPreset;
    if (preset != null) _queryController.text = preset.localizedLabel();
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_localizePreset);
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _pickStartDate() async {
    final picked = await AppDatePicker.pickSolar(
      context,
      initialDate: _startDate,
      firstDate: DateTime(1900),
      lastDate: DateTime(2099, 12, 31),
      title: AlmanacUiCopy.startDateLabel,
    );
    if (!mounted || picked == null) return;
    setState(() => _startDate = _clampSupportedSolar(picked));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardRadius = surfaceStyle?.cardRadius ?? DesignTokens.radiusCard;
    final cardBg = almanacCardSurface(context);
    final hairline = cs.outlineVariant.withValues(alpha: isDark ? 0.22 : 0.28);
    final selectedBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.22 : 0.14),
      cardBg,
    );
    final unselectedBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.18 : 0.26),
      cardBg,
    );
    final selectedInk = almanacReadableInk(selectedBg, cs.onSurface);
    final unselectedInk = almanacReadableInk(unselectedBg, cs.onSurface);
    final primaryInk = almanacReadableInk(unselectedBg, cs.primary);
    final cardPrimaryInk = almanacReadableInk(cardBg, cs.primary);
    final mutedCardInk = almanacReadableInk(cardBg, cs.onSurfaceVariant);
    final sage = AlmanacPalette.auspiciousGreen(isDark: isDark);
    final query = _queryController.text.trim();
    final matches = query.isEmpty
        ? const <AuspiciousDayMatch>[]
        : AlmanacToolsService.findAuspiciousDays(
            activity: _selectedPreset?.key ?? query,
            startDate: _startDate,
            rangeDays: _rangeDays,
            weekendsOrHolidaysOnly: _weekendsOrHolidaysOnly,
            avoidZodiac: _avoidZodiac,
          );

    return Scrollbar(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          14,
          12,
          14,
          36 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppSurfaceCard(
                  padding: const EdgeInsets.all(14),
                  elevation: 0,
                  boxShadow: const [],
                  borderRadius: BorderRadius.circular(cardRadius),
                  border: Border.all(color: hairline, width: 0.5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AlmanacUiCopy.selectActivityLabel,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: almanacReadableInk(cardBg, cs.onSurface),
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: const ValueKey('auspicious_activity_input'),
                        controller: _queryController,
                        onChanged: (_) =>
                            setState(() => _selectedPreset = null),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: AlmanacUiCopy.searchActivityHint,
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 19,
                          ),
                          suffixIcon: query.isEmpty
                              ? null
                              : IconButton(
                                  constraints: const BoxConstraints(
                                    minWidth: 44,
                                    minHeight: 44,
                                  ),
                                  onPressed: () {
                                    _queryController.clear();
                                    setState(() => _selectedPreset = null);
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final preset
                              in AlmanacToolsService.presetActivities)
                            Builder(
                              builder: (context) {
                                final isSelected =
                                    query == preset.key ||
                                    query == preset.labelZh ||
                                    query.toLowerCase() ==
                                        preset.labelEn.toLowerCase();
                                return ChoiceChip(
                                  key: ValueKey(
                                    'auspicious_preset_${preset.key}',
                                  ),
                                  shape: const StadiumBorder(),
                                  showCheckmark: false,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.padded,
                                  label: Text(
                                    preset.localizedLabel(),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isSelected
                                          ? selectedInk
                                          : unselectedInk,
                                      fontWeight: FontWeight.normal,
                                    ),
                                  ),
                                  selected: isSelected,
                                  backgroundColor: unselectedBg,
                                  selectedColor: selectedBg,
                                  side: BorderSide(
                                    color: isSelected
                                        ? cs.primary.withValues(alpha: 0.40)
                                        : hairline,
                                    width: 0.5,
                                  ),
                                  onSelected: (_) {
                                    _selectedPreset = preset;
                                    _queryController.text = preset
                                        .localizedLabel();
                                    setState(() {});
                                  },
                                );
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Divider(height: 1, thickness: 0.5, color: hairline),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ActionChip(
                            key: const ValueKey('auspicious_start_date_chip'),
                            shape: const StadiumBorder(),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            backgroundColor: unselectedBg,
                            avatar: Icon(
                              Icons.calendar_today_outlined,
                              size: 15,
                              color: primaryInk,
                            ),
                            label: Text(
                              '${AlmanacUiCopy.startDateLabel}: ${AppDateFormat.date(context, _startDate)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: unselectedInk,
                                fontWeight: FontWeight.normal,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            side: BorderSide(color: hairline, width: 0.5),
                            onPressed: _pickStartDate,
                          ),
                          for (final days in _rangeOptions)
                            ChoiceChip(
                              key: ValueKey('auspicious_range_$days'),
                              shape: const StadiumBorder(),
                              showCheckmark: false,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.padded,
                              label: Text(
                                AlmanacUiCopy.rangeDaysOption(days),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _rangeDays == days
                                      ? selectedInk
                                      : unselectedInk,
                                  fontWeight: FontWeight.normal,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              selected: _rangeDays == days,
                              backgroundColor: unselectedBg,
                              selectedColor: selectedBg,
                              side: BorderSide(
                                color: _rangeDays == days
                                    ? cs.primary.withValues(alpha: 0.40)
                                    : hairline,
                                width: 0.5,
                              ),
                              onSelected: (_) =>
                                  setState(() => _rangeDays = days),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilterChip(
                            key: const ValueKey('auspicious_weekends_filter'),
                            shape: const StadiumBorder(),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            selected: _weekendsOrHolidaysOnly,
                            checkmarkColor: almanacReadableInk(
                              selectedBg,
                              cs.primary,
                            ),
                            label: Text(
                              AlmanacUiCopy.weekendsOrHolidaysOnlyLabel,
                              style: TextStyle(
                                fontSize: 12,
                                color: _weekendsOrHolidaysOnly
                                    ? selectedInk
                                    : unselectedInk,
                                fontWeight: FontWeight.normal,
                              ),
                            ),
                            backgroundColor: unselectedBg,
                            selectedColor: selectedBg,
                            side: BorderSide(
                              color: _weekendsOrHolidaysOnly
                                  ? cs.primary.withValues(alpha: 0.40)
                                  : hairline,
                              width: 0.5,
                            ),
                            onSelected: (v) =>
                                setState(() => _weekendsOrHolidaysOnly = v),
                          ),
                          PopupMenuButton<String>(
                            key: const ValueKey('auspicious_zodiac_filter'),
                            position: PopupMenuPosition.under,
                            offset: const Offset(0, 4),
                            constraints: const BoxConstraints(maxHeight: 320),
                            surfaceTintColor: Colors.transparent,
                            onSelected: (value) {
                              setState(() {
                                _avoidZodiac = value.isEmpty ? null : value;
                              });
                            },
                            itemBuilder: (context) => [
                              PopupMenuItem<String>(
                                value: '',
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: AppSecondaryMenuText(
                                        AlmanacUiCopy.noZodiacFilterLabel,
                                        color: _avoidZodiac == null
                                            ? cs.primary
                                            : null,
                                      ),
                                    ),
                                    if (_avoidZodiac == null)
                                      Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: cs.primary,
                                      ),
                                  ],
                                ),
                              ),
                              for (final z in AlmanacToolsService.zodiacOptions)
                                PopupMenuItem<String>(
                                  value: z,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: AppSecondaryMenuText(
                                          AlmanacLocaleFormat.formatZodiac(z),
                                          color: _avoidZodiac == z
                                              ? cs.primary
                                              : null,
                                        ),
                                      ),
                                      if (_avoidZodiac == z)
                                        Icon(
                                          Icons.check_rounded,
                                          size: 16,
                                          color: cs.primary,
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: ShapeDecoration(
                                color: _avoidZodiac != null
                                    ? selectedBg
                                    : unselectedBg,
                                shape: StadiumBorder(
                                  side: BorderSide(
                                    color: _avoidZodiac != null
                                        ? cs.primary.withValues(alpha: 0.40)
                                        : hairline,
                                    width: 0.5,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.pets_outlined,
                                    size: 14,
                                    color: _avoidZodiac != null
                                        ? almanacReadableInk(
                                            selectedBg,
                                            cs.primary,
                                          )
                                        : primaryInk,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      _avoidZodiac == null
                                          ? '${AlmanacUiCopy.avoidZodiacLabel}: ${AlmanacUiCopy.noZodiacFilterLabel}'
                                          : '${AlmanacUiCopy.avoidZodiacLabel}: ${AlmanacLocaleFormat.formatZodiac(_avoidZodiac!)}',
                                      style:
                                          appSecondaryControlTextStyle(
                                            context,
                                          ).copyWith(
                                            color: _avoidZodiac != null
                                                ? selectedInk
                                                : unselectedInk,
                                            fontWeight: FontWeight.normal,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 16,
                                    color: _avoidZodiac != null
                                        ? selectedInk
                                        : almanacReadableInk(
                                            unselectedBg,
                                            cs.onSurfaceVariant,
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    AlmanacUiCopy.auspiciousMatchesSummary(matches.length),
                    key: const ValueKey('auspicious_matches_summary'),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: almanacReadableInk(
                        Theme.of(context).scaffoldBackgroundColor,
                        cs.onSurfaceVariant,
                      ),
                      fontWeight: FontWeight.normal,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (matches.isEmpty)
                  AppSurfaceCard(
                    padding: const EdgeInsets.all(24),
                    elevation: 0,
                    boxShadow: const [],
                    borderRadius: BorderRadius.circular(cardRadius),
                    border: Border.all(color: hairline, width: 0.5),
                    child: Text(
                      AlmanacLocaleFormat.isEn ? 'No matching dates' : '暂无匹配日期',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13.5, color: mutedCardInk),
                    ),
                  )
                else
                  for (final match in matches)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppSurfaceCard(
                        padding: const EdgeInsets.all(14),
                        elevation: 0,
                        boxShadow: const [],
                        borderRadius: BorderRadius.circular(cardRadius),
                        border: Border.all(color: hairline, width: 0.5),
                        onTap: () => widget.onOpenAlmanac(match.date),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 5,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        AlmanacUiCopy.fullDateTitle(
                                          match.date,
                                          null,
                                          AppDateFormat.patternOf(context),
                                        ),
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          color: almanacReadableInk(
                                            cardBg,
                                            cs.onSurface,
                                          ),
                                          fontWeight: FontWeight.normal,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                      _ToolPill(
                                        text:
                                            AlmanacLocaleFormat.formatLunarDate(
                                              match.lunarDate,
                                            ),
                                        color: cs.primary,
                                      ),
                                      if (match.isHoliday)
                                        _ToolPill(
                                          text:
                                              match.holidayName != null &&
                                                  match.holidayName!.isNotEmpty
                                              ? '${AlmanacUiCopy.holidayTag} · ${match.holidayName}'
                                              : AlmanacUiCopy.holidayTag,
                                          color: AlmanacPalette.holidayTeal(
                                            isDark: isDark,
                                          ),
                                        )
                                      else if (match.isWeekend &&
                                          !match.isWorkMakeupDay)
                                        _ToolPill(
                                          text: AlmanacUiCopy.weekendTag,
                                          color: AlmanacPalette.termGreen(
                                            isDark: isDark,
                                          ),
                                        ),
                                      if (match.tianShen.isNotEmpty)
                                        _ToolPill(
                                          text:
                                              '${AlmanacLocaleFormat.formatTianShen(match.tianShen)} · ${AlmanacLocaleFormat.formatTianShenType(match.tianShenType)}',
                                          color: match.isHuangDao
                                              ? AlmanacPalette.huangDaoAmber(
                                                  isDark: isDark,
                                                )
                                              : cs.onSurfaceVariant,
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 19,
                                  color: cardPrimaryInk,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Divider(height: 1, thickness: 0.5, color: hairline),
                            const SizedBox(height: 8),
                            Text(
                              '${AlmanacLocaleFormat.formatGanzhiLine(match.detail)} · ${AlmanacLocaleFormat.formatClash(match.detail)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: mutedCardInk,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 1.5,
                                  ),
                                  decoration: ShapeDecoration(
                                    color: sage.withValues(
                                      alpha: isDark ? 0.16 : 0.10,
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                  child: Text(
                                    AlmanacUiCopy.auspiciousLabel,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: almanacReadableInk(
                                        Color.alphaBlend(
                                          sage.withValues(
                                            alpha: isDark ? 0.16 : 0.10,
                                          ),
                                          cardBg,
                                        ),
                                        sage,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    AlmanacLocaleFormat.formatActivitiesPreview(
                                      match.detail.suitable,
                                      maxTerms: 6,
                                    ),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: almanacReadableInk(
                                        cardBg,
                                        cs.onSurface.withValues(alpha: 0.86),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 2: 法定放假安排与倒计时
// ---------------------------------------------------------------------------
class _HolidayScheduleTab extends StatefulWidget {
  final DateTime initialDate;
  final ValueChanged<DateTime> onOpenAlmanac;

  const _HolidayScheduleTab({
    required this.initialDate,
    required this.onOpenAlmanac,
  });

  @override
  State<_HolidayScheduleTab> createState() => _HolidayScheduleTabState();
}

class _HolidayScheduleTabState extends State<_HolidayScheduleTab> {
  late int _selectedYear;

  @override
  void initState() {
    super.initState();
    final years = HolidayCalendar.supportedYears;
    final preferred = widget.initialDate.year;
    _selectedYear = years.contains(preferred)
        ? preferred
        : (years.isNotEmpty ? years.last : preferred);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardRadius = surfaceStyle?.cardRadius ?? DesignTokens.radiusCard;
    final tileRadius =
        surfaceStyle?.smallTileRadius ?? DesignTokens.radiusControl;
    final cardBg = almanacCardSurface(context);
    final hairline = cs.outlineVariant.withValues(alpha: isDark ? 0.22 : 0.28);
    final holidayColor = AlmanacPalette.holidayTeal(isDark: isDark);
    final makeupColor = AlmanacPalette.makeupIndigo(isDark: isDark);
    final selectedBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.22 : 0.14),
      cardBg,
    );
    final unselectedBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.18 : 0.26),
      cardBg,
    );
    final selectedInk = almanacReadableInk(selectedBg, cs.onSurface);
    final unselectedInk = almanacReadableInk(unselectedBg, cs.onSurface);
    final heroBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.12 : 0.06),
      cardBg,
    );
    final years = HolidayCalendar.supportedYears;
    final now = _dateOnly(DateTime.now());
    final nextHoliday = HolidayCalendar.nextHoliday(now);
    final schedules = HolidayCalendar.schedulesForYear(_selectedYear);

    return Scrollbar(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          14,
          12,
          14,
          36 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (nextHoliday != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AppSurfaceCard(
                      key: const ValueKey('holiday_next_countdown_hero'),
                      padding: const EdgeInsets.all(15),
                      elevation: 0,
                      boxShadow: const [],
                      borderRadius: BorderRadius.circular(cardRadius),
                      color: heroBg,
                      border: Border.all(
                        color: cs.primary.withValues(
                          alpha: isDark ? 0.30 : 0.22,
                        ),
                        width: 0.5,
                      ),
                      onTap: () => widget.onOpenAlmanac(nextHoliday.startDate),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.celebration_outlined,
                                size: 18,
                                color: almanacReadableInk(heroBg, cs.primary),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  AlmanacUiCopy.nextHolidayHeroTitle(
                                    nextHoliday,
                                    now,
                                  ),
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: almanacReadableInk(
                                      heroBg,
                                      cs.onSurface,
                                    ),
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _ToolPill(
                                text: AlmanacUiCopy.holidayDaysBadge(
                                  nextHoliday.totalDays,
                                ),
                                color: holidayColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${I18nDateFormat.date(nextHoliday.startDate)} – ${I18nDateFormat.date(nextHoliday.endDate)}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: almanacReadableInk(
                                heroBg,
                                cs.onSurfaceVariant,
                              ),
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          if (nextHoliday.localizedBridgeLeaveTip().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                '${AlmanacUiCopy.bridgeLeaveTipLabel}: ${nextHoliday.localizedBridgeLeaveTip()}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: almanacReadableInk(heroBg, cs.primary),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final y in years)
                      ChoiceChip(
                        key: ValueKey('holiday_year_chip_$y'),
                        shape: const StadiumBorder(),
                        showCheckmark: false,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        label: Text(
                          AlmanacUiCopy.yearHeader(y),
                          style: TextStyle(
                            fontSize: 13,
                            color: _selectedYear == y
                                ? selectedInk
                                : unselectedInk,
                            fontWeight: FontWeight.normal,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        selected: _selectedYear == y,
                        backgroundColor: unselectedBg,
                        selectedColor: selectedBg,
                        side: BorderSide(
                          color: _selectedYear == y
                              ? cs.primary.withValues(alpha: 0.40)
                              : hairline,
                          width: 0.5,
                        ),
                        onSelected: (_) => setState(() => _selectedYear = y),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final item in schedules)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppSurfaceCard(
                      key: ValueKey('holiday_card_${item.id}'),
                      padding: const EdgeInsets.all(14),
                      elevation: 0,
                      boxShadow: const [],
                      borderRadius: BorderRadius.circular(cardRadius),
                      border: Border.all(color: hairline, width: 0.5),
                      onTap: () => widget.onOpenAlmanac(item.startDate),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.localizedName(),
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: almanacReadableInk(
                                      cardBg,
                                      cs.onSurface,
                                    ),
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _ToolPill(
                                text: AlmanacUiCopy.holidayDaysBadge(
                                  item.totalDays,
                                ),
                                color: holidayColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${I18nDateFormat.date(item.startDate)} – ${I18nDateFormat.date(item.endDate)}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: almanacReadableInk(
                                cardBg,
                                cs.onSurfaceVariant,
                              ),
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Divider(height: 1, thickness: 0.5, color: hairline),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${AlmanacUiCopy.makeupWorkdaysLabel}:',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: almanacReadableInk(
                                    cardBg,
                                    cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              if (item.makeupDates.isEmpty)
                                _ToolPill(
                                  text: AlmanacUiCopy.noMakeupWorkdaysLabel,
                                  color: cs.onSurfaceVariant,
                                )
                              else
                                for (final m in item.makeupDates)
                                  ActionChip(
                                    shape: const StadiumBorder(),
                                    visualDensity: VisualDensity.compact,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.padded,
                                    backgroundColor: Color.alphaBlend(
                                      makeupColor.withValues(
                                        alpha: isDark ? 0.14 : 0.08,
                                      ),
                                      cardBg,
                                    ),
                                    label: Text(
                                      I18nDateFormat.monthDay(m),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: almanacReadableInk(
                                          Color.alphaBlend(
                                            makeupColor.withValues(
                                              alpha: isDark ? 0.14 : 0.08,
                                            ),
                                            cardBg,
                                          ),
                                          makeupColor,
                                        ),
                                        fontWeight: FontWeight.normal,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    side: BorderSide(
                                      color: makeupColor.withValues(
                                        alpha: 0.26,
                                      ),
                                      width: 0.5,
                                    ),
                                    onPressed: () => widget.onOpenAlmanac(m),
                                  ),
                            ],
                          ),
                          if (item.localizedBridgeLeaveTip().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: cs.primary.withValues(
                                  alpha: isDark ? 0.10 : 0.055,
                                ),
                                borderRadius: BorderRadius.circular(tileRadius),
                                border: Border.all(
                                  color: cs.primary.withValues(alpha: 0.16),
                                  width: 0.5,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.lightbulb_outline_rounded,
                                    size: 15,
                                    color: almanacReadableInk(
                                      Color.alphaBlend(
                                        cs.primary.withValues(
                                          alpha: isDark ? 0.10 : 0.055,
                                        ),
                                        cardBg,
                                      ),
                                      cs.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '${AlmanacUiCopy.bridgeLeaveTipLabel}: ${item.localizedBridgeLeaveTip()}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: almanacReadableInk(
                                          Color.alphaBlend(
                                            cs.primary.withValues(
                                              alpha: isDark ? 0.10 : 0.055,
                                            ),
                                            cardBg,
                                          ),
                                          cs.onSurface.withValues(alpha: 0.86),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 3: 日期间隔 / 日期加减推算 / 公农历（含闰月）互转
// ---------------------------------------------------------------------------
class _DateToolsTab extends StatefulWidget {
  final DateTime initialDate;
  final DateTime? initialSecondDate;
  final ValueChanged<DateTime> onOpenAlmanac;

  const _DateToolsTab({
    required this.initialDate,
    required this.initialSecondDate,
    required this.onOpenAlmanac,
  });

  @override
  State<_DateToolsTab> createState() => _DateToolsTabState();
}

class _DateToolsTabState extends State<_DateToolsTab> {
  // (a) Interval state
  late DateTime _intervalStart;
  late DateTime _intervalEnd;
  bool _inclusive = false;

  // (b) Offset state
  late DateTime _offsetBase;
  late final TextEditingController _offsetController;
  bool _offsetWorkdaysOnly = false;

  // (c) Solar <-> Lunar converter state
  bool _solarToLunarMode = true;
  late DateTime _convSolar;
  int _convLunarYear = 2025;
  int _convLunarMonth = 6;
  int _convLunarDay = 1;
  bool _convIsLeap = false;

  @override
  void initState() {
    super.initState();
    _intervalStart = _clampSupportedSolar(widget.initialDate);
    _intervalEnd = _clampSupportedSolar(
      widget.initialSecondDate ??
          widget.initialDate.add(const Duration(days: 30)),
    );
    _offsetBase = _clampSupportedSolar(widget.initialDate);
    _offsetController = TextEditingController(text: '30');
    _convSolar = _clampSupportedSolar(widget.initialDate);
    final seedLunar =
        LunarCalendar.tryFromSolar(_convSolar) ?? const LunarDate(2025, 6, 1);
    _convLunarYear = seedLunar.year.clamp(1900, 2099);
    _convLunarMonth = seedLunar.month;
    _convLunarDay = seedLunar.day;
    _convIsLeap = seedLunar.isLeapMonth;
  }

  @override
  void dispose() {
    _offsetController.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickSolar(DateTime current, String title) {
    return AppDatePicker.pickSolar(
      context,
      initialDate: current,
      firstDate: DateTime(1900),
      lastDate: DateTime(2099, 12, 31),
      title: title,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardRadius = surfaceStyle?.cardRadius ?? DesignTokens.radiusCard;
    final tileRadius =
        surfaceStyle?.smallTileRadius ?? DesignTokens.radiusControl;
    final cardBg = almanacCardSurface(context);
    final hairline = cs.outlineVariant.withValues(alpha: isDark ? 0.22 : 0.28);
    final selectedBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.22 : 0.14),
      cardBg,
    );
    final unselectedBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.18 : 0.26),
      cardBg,
    );
    final selectedInk = almanacReadableInk(selectedBg, cs.onSurface);
    final unselectedInk = almanacReadableInk(unselectedBg, cs.onSurface);
    final primaryIconInk = almanacReadableInk(unselectedBg, cs.primary);
    final resultBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.11 : 0.055),
      cardBg,
    );
    final holidayColor = AlmanacPalette.holidayTeal(isDark: isDark);
    final makeupColor = AlmanacPalette.makeupIndigo(isDark: isDark);
    final interval = AlmanacToolsService.calculateDateInterval(
      _intervalStart,
      _intervalEnd,
      inclusive: _inclusive,
    );
    final delta = int.tryParse(_offsetController.text.trim()) ?? 0;
    final safeDelta = delta.clamp(-36500, 36500).toInt();
    final offsetResult = AlmanacToolsService.offsetDate(
      _offsetBase,
      safeDelta,
      workdaysOnly: _offsetWorkdaysOnly,
    );

    final leapOfYear = LunarCalendar.leapMonthOfLunarYear(_convLunarYear);
    final effectiveIsLeap = _convIsLeap && leapOfYear == _convLunarMonth;
    final maxLunarDay = (() {
      final d = LunarCalendar.daysInLunarMonth(
        _convLunarYear,
        _convLunarMonth,
        isLeap: effectiveIsLeap,
      );
      return d > 0 ? d : 29;
    })();
    final safeLunarDay = _convLunarDay.clamp(1, maxLunarDay).toInt();

    final conversionDetail = _solarToLunarMode
        ? AlmanacToolsService.solarToLunarDetail(_convSolar)
        : AlmanacToolsService.lunarToSolarDetail(
            _convLunarYear,
            _convLunarMonth,
            safeLunarDay,
            isLeap: effectiveIsLeap,
          );

    return Scrollbar(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          14,
          12,
          14,
          36 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // (a) Interval calculator
                AppSurfaceCard(
                  key: const ValueKey('date_interval_card'),
                  padding: const EdgeInsets.all(14),
                  elevation: 0,
                  boxShadow: const [],
                  borderRadius: BorderRadius.circular(cardRadius),
                  border: Border.all(color: hairline, width: 0.5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AlmanacUiCopy.intervalCalcTitle,
                        style: TextStyle(
                          fontSize: 15,
                          color: almanacReadableInk(cardBg, cs.onSurface),
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ActionChip(
                            key: const ValueKey('interval_start_picker'),
                            shape: const StadiumBorder(),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            backgroundColor: unselectedBg,
                            label: Text(
                              '${AlmanacUiCopy.startDateLabel}: ${AppDateFormat.date(context, _intervalStart)}',
                              style: TextStyle(
                                color: unselectedInk,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            side: BorderSide(color: hairline, width: 0.5),
                            onPressed: () async {
                              final p = await _pickSolar(
                                _intervalStart,
                                AlmanacUiCopy.startDateLabel,
                              );
                              if (!mounted || p == null) return;
                              setState(() => _intervalStart = p);
                            },
                          ),
                          IconButton(
                            tooltip: 'Swap',
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            color: almanacReadableInk(cardBg, cs.primary),
                            onPressed: () {
                              setState(() {
                                final tmp = _intervalStart;
                                _intervalStart = _intervalEnd;
                                _intervalEnd = tmp;
                              });
                            },
                            icon: const Icon(
                              Icons.swap_horiz_rounded,
                              size: 20,
                            ),
                          ),
                          ActionChip(
                            key: const ValueKey('interval_end_picker'),
                            shape: const StadiumBorder(),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            backgroundColor: unselectedBg,
                            label: Text(
                              '${AlmanacUiCopy.endDateLabel}: ${AppDateFormat.date(context, _intervalEnd)}',
                              style: TextStyle(
                                color: unselectedInk,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            side: BorderSide(color: hairline, width: 0.5),
                            onPressed: () async {
                              final p = await _pickSolar(
                                _intervalEnd,
                                AlmanacUiCopy.endDateLabel,
                              );
                              if (!mounted || p == null) return;
                              setState(() => _intervalEnd = p);
                            },
                          ),
                          FilterChip(
                            shape: const StadiumBorder(),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            selected: _inclusive,
                            checkmarkColor: almanacReadableInk(
                              selectedBg,
                              cs.primary,
                            ),
                            label: Text(
                              AlmanacUiCopy.includeEndDateLabel,
                              style: TextStyle(
                                color: _inclusive ? selectedInk : unselectedInk,
                              ),
                            ),
                            backgroundColor: unselectedBg,
                            selectedColor: selectedBg,
                            side: BorderSide(
                              color: _inclusive
                                  ? cs.primary.withValues(alpha: 0.40)
                                  : hairline,
                              width: 0.5,
                            ),
                            onSelected: (v) => setState(() => _inclusive = v),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final scale = MediaQuery.textScalerOf(
                            context,
                          ).scale(1);
                          final cols =
                              (constraints.maxWidth < 400 || scale >= 1.5)
                              ? 2
                              : (constraints.maxWidth < 680 ? 3 : 6);
                          const spacing = 8.0;
                          final itemWidth =
                              (constraints.maxWidth - spacing * (cols - 1)) /
                              cols;
                          final metrics = [
                            _MetricPill(
                              key: const ValueKey('interval_calendar_days'),
                              label: AlmanacUiCopy.calendarDaysLabel,
                              value: '${interval.calendarDays}',
                              color: cs.primary,
                            ),
                            _MetricPill(
                              label: AlmanacUiCopy.workdaysLabel,
                              value: '${interval.workdays}',
                              color: AlmanacPalette.workdayBlue(isDark: isDark),
                            ),
                            _MetricPill(
                              label: AlmanacUiCopy.restDaysLabel,
                              value: '${interval.restDays}',
                              color: holidayColor,
                            ),
                            _MetricPill(
                              label: AlmanacUiCopy.weekendDaysLabel,
                              value: '${interval.weekendDays}',
                              color: AlmanacPalette.termGreen(isDark: isDark),
                            ),
                            _MetricPill(
                              label: AlmanacUiCopy.holidayDaysLabel,
                              value: '${interval.holidayDays}',
                              color: AlmanacPalette.sanFuOrange(isDark: isDark),
                            ),
                            _MetricPill(
                              label: AlmanacUiCopy.makeupDaysLabel,
                              value: '${interval.makeupWorkdays}',
                              color: makeupColor,
                            ),
                          ];
                          return Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: [
                              for (final metric in metrics)
                                SizedBox(width: itemWidth, child: metric),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // (b) Offset calculator
                AppSurfaceCard(
                  key: const ValueKey('date_offset_card'),
                  padding: const EdgeInsets.all(14),
                  elevation: 0,
                  boxShadow: const [],
                  borderRadius: BorderRadius.circular(cardRadius),
                  border: Border.all(color: hairline, width: 0.5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AlmanacUiCopy.offsetCalcTitle,
                        style: TextStyle(
                          fontSize: 15,
                          color: almanacReadableInk(cardBg, cs.onSurface),
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ActionChip(
                            shape: const StadiumBorder(),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            backgroundColor: unselectedBg,
                            label: Text(
                              '${AlmanacUiCopy.baseDateLabel}: ${AppDateFormat.date(context, _offsetBase)}',
                              style: TextStyle(
                                color: unselectedInk,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            side: BorderSide(color: hairline, width: 0.5),
                            onPressed: () async {
                              final p = await _pickSolar(
                                _offsetBase,
                                AlmanacUiCopy.baseDateLabel,
                              );
                              if (!mounted || p == null) return;
                              setState(() => _offsetBase = p);
                            },
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 170),
                            child: TextField(
                              key: const ValueKey('date_offset_input'),
                              controller: _offsetController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    signed: true,
                                  ),
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: AlmanacUiCopy.deltaDaysLabel,
                              ),
                            ),
                          ),
                          FilterChip(
                            key: const ValueKey('date_offset_workdays_chip'),
                            shape: const StadiumBorder(),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            selected: _offsetWorkdaysOnly,
                            checkmarkColor: almanacReadableInk(
                              selectedBg,
                              cs.primary,
                            ),
                            label: Text(
                              AlmanacUiCopy.workdaysOnlyLabel,
                              style: TextStyle(
                                color: _offsetWorkdaysOnly
                                    ? selectedInk
                                    : unselectedInk,
                              ),
                            ),
                            backgroundColor: unselectedBg,
                            selectedColor: selectedBg,
                            side: BorderSide(
                              color: _offsetWorkdaysOnly
                                  ? cs.primary.withValues(alpha: 0.40)
                                  : hairline,
                              width: 0.5,
                            ),
                            onSelected: (v) =>
                                setState(() => _offsetWorkdaysOnly = v),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final d in const [-30, -7, 7, 30, 90, 100])
                            ActionChip(
                              shape: const StadiumBorder(),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.padded,
                              backgroundColor: unselectedBg,
                              label: Text(
                                d > 0 ? '+$d' : '$d',
                                style: TextStyle(
                                  color: unselectedInk,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              side: BorderSide(color: hairline, width: 0.5),
                              onPressed: () {
                                _offsetController.text = '$d';
                                setState(() {});
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: resultBg,
                          borderRadius: BorderRadius.circular(tileRadius),
                          border: Border.all(
                            color: cs.primary.withValues(alpha: 0.20),
                            width: 0.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${AlmanacUiCopy.targetDateLabel}: ${AlmanacUiCopy.fullDateTitle(offsetResult.targetDate, null, AppDateFormat.patternOf(context))}',
                                    key: const ValueKey('date_offset_result'),
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: almanacReadableInk(
                                        resultBg,
                                        cs.onSurface,
                                      ),
                                      fontWeight: FontWeight.normal,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (offsetResult.lunarDate != null)
                                        _ToolPill(
                                          text:
                                              AlmanacLocaleFormat.formatLunarDate(
                                                offsetResult.lunarDate!,
                                              ),
                                          color: cs.primary,
                                        ),
                                      _ToolPill(
                                        text: AlmanacUiCopy.isoWeekBadge(
                                          offsetResult.isoWeekNumber,
                                        ),
                                        color: cs.secondary,
                                      ),
                                      if (offsetResult.isHoliday)
                                        _ToolPill(
                                          text:
                                              offsetResult.holidayName ??
                                              AlmanacUiCopy.holidayBadge,
                                          color: holidayColor,
                                        ),
                                      if (offsetResult.isWorkMakeupDay)
                                        _ToolPill(
                                          text:
                                              AlmanacUiCopy.makeupWorkdayBadge,
                                          color: makeupColor,
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: AlmanacUiCopy.openAlmanacLabel,
                              constraints: const BoxConstraints(
                                minWidth: 44,
                                minHeight: 44,
                              ),
                              onPressed: () =>
                                  widget.onOpenAlmanac(offsetResult.targetDate),
                              icon: Icon(
                                Icons.open_in_new_rounded,
                                size: 18,
                                color: almanacReadableInk(resultBg, cs.primary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // (c) Standalone Solar <-> Lunar Converter (active leap month support)
                AppSurfaceCard(
                  key: const ValueKey('solar_lunar_converter_card'),
                  padding: const EdgeInsets.all(14),
                  elevation: 0,
                  boxShadow: const [],
                  borderRadius: BorderRadius.circular(cardRadius),
                  border: Border.all(color: hairline, width: 0.5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AlmanacUiCopy.solarLunarConverterTitle,
                        style: TextStyle(
                          fontSize: 15,
                          color: almanacReadableInk(cardBg, cs.onSurface),
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _ToolsConverterModeSwitch(
                        key: const ValueKey('converter_mode_segmented'),
                        solarToLunarMode: _solarToLunarMode,
                        cardBg: cardBg,
                        hairline: hairline,
                        onChanged: (mode) =>
                            setState(() => _solarToLunarMode = mode),
                      ),
                      const SizedBox(height: 12),
                      if (_solarToLunarMode)
                        ActionChip(
                          key: const ValueKey('converter_solar_date_chip'),
                          shape: const StadiumBorder(),
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                          backgroundColor: unselectedBg,
                          avatar: Icon(
                            Icons.calendar_month_outlined,
                            size: 16,
                            color: primaryIconInk,
                          ),
                          label: Text(
                            AppDateFormat.date(context, _convSolar),
                            style: TextStyle(
                              color: unselectedInk,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          side: BorderSide(color: hairline, width: 0.5),
                          onPressed: () async {
                            final p = await _pickSolar(
                              _convSolar,
                              AlmanacUiCopy.solarToLunarTab,
                            );
                            if (!mounted || p == null) return;
                            setState(() => _convSolar = p);
                          },
                        )
                      else
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                AppCompactDropdown<int>(
                                  key: const ValueKey('converter_lunar_year'),
                                  value: _convLunarYear,
                                  minWidth: 148,
                                  items: [
                                    for (var y = 1900; y < 2100; y++)
                                      DropdownMenuItem<int>(
                                        value: y,
                                        child: AppSecondaryMenuText(
                                          AlmanacLocaleFormat.formatLunarYear(
                                            y,
                                          ),
                                        ),
                                      ),
                                  ],
                                  onChanged: (y) {
                                    if (y == null) return;
                                    setState(() {
                                      _convLunarYear = y;
                                      final lm =
                                          LunarCalendar.leapMonthOfLunarYear(y);
                                      if (lm != _convLunarMonth) {
                                        _convIsLeap = false;
                                      }
                                    });
                                  },
                                ),
                                AppCompactDropdown<int>(
                                  key: const ValueKey('converter_lunar_month'),
                                  value: _convLunarMonth,
                                  minWidth: 92,
                                  items: [
                                    for (var m = 1; m <= 12; m++)
                                      DropdownMenuItem<int>(
                                        value: m,
                                        child: AppSecondaryMenuText(
                                          AlmanacUiCopy.isEn
                                              ? 'Month $m'
                                              : LunarCalendar.monthName(m),
                                        ),
                                      ),
                                  ],
                                  onChanged: (m) {
                                    if (m == null) return;
                                    setState(() {
                                      _convLunarMonth = m;
                                      if (leapOfYear != m) {
                                        _convIsLeap = false;
                                      }
                                    });
                                  },
                                ),
                                AppCompactDropdown<int>(
                                  key: const ValueKey('converter_lunar_day'),
                                  value: safeLunarDay,
                                  minWidth: 88,
                                  items: [
                                    for (var d = 1; d <= maxLunarDay; d++)
                                      DropdownMenuItem<int>(
                                        value: d,
                                        child: AppSecondaryMenuText(
                                          AlmanacUiCopy.isEn
                                              ? 'Day $d'
                                              : LunarCalendar.dayName(d),
                                        ),
                                      ),
                                  ],
                                  onChanged: (d) {
                                    if (d == null) return;
                                    setState(() => _convLunarDay = d);
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (leapOfYear > 0)
                              FilterChip(
                                key: const ValueKey(
                                  'converter_leap_month_switch',
                                ),
                                shape: const StadiumBorder(),
                                materialTapTargetSize:
                                    MaterialTapTargetSize.padded,
                                selected: effectiveIsLeap,
                                checkmarkColor: almanacReadableInk(
                                  selectedBg,
                                  cs.primary,
                                ),
                                label: Text(
                                  AlmanacUiCopy.isEn
                                      ? '${AlmanacUiCopy.isLeapMonthLabel} · Month $leapOfYear'
                                      : '${AlmanacUiCopy.isLeapMonthLabel} · ${LunarCalendar.monthName(leapOfYear, isLeap: true)}',
                                  style: TextStyle(
                                    color: effectiveIsLeap
                                        ? selectedInk
                                        : unselectedInk,
                                  ),
                                ),
                                backgroundColor: unselectedBg,
                                selectedColor: selectedBg,
                                side: BorderSide(
                                  color: effectiveIsLeap
                                      ? cs.primary.withValues(alpha: 0.40)
                                      : hairline,
                                  width: 0.5,
                                ),
                                onSelected: (selected) {
                                  setState(() {
                                    if (selected) {
                                      _convLunarMonth = leapOfYear;
                                    }
                                    _convIsLeap = selected;
                                  });
                                },
                              )
                            else
                              Text(
                                AlmanacUiCopy.yearHasNoLeapMonth,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: almanacReadableInk(
                                    cardBg,
                                    cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      const SizedBox(height: 12),
                      if (conversionDetail != null)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: resultBg,
                            borderRadius: BorderRadius.circular(tileRadius),
                            border: Border.all(
                              color: cs.primary.withValues(alpha: 0.20),
                              width: 0.5,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      AlmanacUiCopy.fullDateTitle(
                                        conversionDetail.solarDate,
                                        null,
                                        AppDateFormat.patternOf(context),
                                      ),
                                      key: const ValueKey(
                                        'converter_solar_result',
                                      ),
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        color: almanacReadableInk(
                                          resultBg,
                                          cs.onSurface,
                                        ),
                                        fontWeight: FontWeight.normal,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: AlmanacUiCopy.openAlmanacLabel,
                                    constraints: const BoxConstraints(
                                      minWidth: 44,
                                      minHeight: 44,
                                    ),
                                    onPressed: () => widget.onOpenAlmanac(
                                      conversionDetail.solarDate,
                                    ),
                                    icon: Icon(
                                      Icons.open_in_new_rounded,
                                      size: 18,
                                      color: almanacReadableInk(
                                        resultBg,
                                        cs.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                AlmanacLocaleFormat.formatFullLunarDate(
                                  conversionDetail.lunarDate,
                                  includeGanzhi: true,
                                ),
                                key: const ValueKey('converter_lunar_result'),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: almanacReadableInk(
                                    resultBg,
                                    cs.primary,
                                  ),
                                ),
                              ),
                              if (conversionDetail.detail != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  AlmanacLocaleFormat.formatGanzhiLine(
                                    conversionDetail.detail!,
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: almanacReadableInk(
                                      resultBg,
                                      cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  _ToolPill(
                                    text: AlmanacLocaleFormat.formatZodiac(
                                      conversionDetail.zodiac,
                                    ),
                                    color: cs.primary,
                                  ),
                                  _ToolPill(
                                    text: AlmanacLocaleFormat.formatXingZuo(
                                      conversionDetail.xingZuo,
                                    ),
                                    color: cs.secondary,
                                  ),
                                  _ToolPill(
                                    text: AlmanacUiCopy.isoWeekBadge(
                                      conversionDetail.isoWeekNumber,
                                    ),
                                    color: holidayColor,
                                  ),
                                  if (conversionDetail.tianShen.isNotEmpty)
                                    _ToolPill(
                                      text:
                                          '${AlmanacLocaleFormat.formatTianShen(conversionDetail.tianShen)} (${AlmanacLocaleFormat.formatTianShenType(conversionDetail.tianShenType)})',
                                      color: AlmanacPalette.huangDaoAmber(
                                        isDark: isDark,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        )
                      else
                        Text(
                          AlmanacUiCopy.unavailable,
                          style: TextStyle(
                            color: almanacReadableInk(
                              cardBg,
                              cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolsConverterModeSwitch extends StatelessWidget {
  final bool solarToLunarMode;
  final Color cardBg;
  final Color hairline;
  final ValueChanged<bool> onChanged;

  const _ToolsConverterModeSwitch({
    super.key,
    required this.solarToLunarMode,
    required this.cardBg,
    required this.hairline,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final trackBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.24 : 0.36),
      cardBg,
    );
    final activeBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.24 : 0.14),
      cardBg,
    );
    final activeInk = almanacReadableInk(activeBg, cs.onSurface);
    final inactiveInk = almanacReadableInk(trackBg, cs.onSurfaceVariant);

    Widget buildTab(bool isSolarToLunar, String label) {
      final selected = solarToLunarMode == isSolarToLunar;
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
          onTap: () => onChanged(isSolarToLunar),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: selected ? activeBg : Colors.transparent,
              shape: StadiumBorder(
                side: selected
                    ? BorderSide(
                        color: cs.primary.withValues(alpha: 0.34),
                        width: 0.5,
                      )
                    : BorderSide.none,
              ),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: selected ? activeInk : inactiveInk,
                fontWeight: FontWeight.normal,
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1.0);
        final stacked = constraints.maxWidth < 260 || scale >= 1.85;
        return Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: trackBg,
            borderRadius: BorderRadius.circular(
              stacked ? DesignTokens.radiusControl : DesignTokens.radiusPill,
            ),
            border: Border.all(color: hairline, width: 0.5),
          ),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    buildTab(true, AlmanacUiCopy.solarToLunarTab),
                    const SizedBox(height: 3),
                    buildTab(false, AlmanacUiCopy.lunarToSolarTab),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: buildTab(true, AlmanacUiCopy.solarToLunarTab),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: buildTab(false, AlmanacUiCopy.lunarToSolarTab),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 4: 24节气时刻表 & 生辰八字简排
// ---------------------------------------------------------------------------
class _SolarTermsBaziTab extends StatefulWidget {
  final DateTime initialDate;
  final ValueChanged<DateTime> onOpenAlmanac;

  const _SolarTermsBaziTab({
    required this.initialDate,
    required this.onOpenAlmanac,
  });

  @override
  State<_SolarTermsBaziTab> createState() => _SolarTermsBaziTabState();
}

class _SolarTermsBaziTabState extends State<_SolarTermsBaziTab> {
  late int _termsYear;
  late DateTime _birthDate;
  int _birthHour = 12;

  @override
  void initState() {
    super.initState();
    _termsYear = widget.initialDate.year.clamp(1900, 2099);
    _birthDate = _clampSupportedSolar(widget.initialDate);
  }

  String _formatDateTime(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d $hh:$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardRadius = surfaceStyle?.cardRadius ?? DesignTokens.radiusCard;
    final tileRadius =
        surfaceStyle?.smallTileRadius ?? DesignTokens.radiusControl;
    final cardBg = almanacCardSurface(context);
    final hairline = cs.outlineVariant.withValues(alpha: isDark ? 0.22 : 0.28);
    final chipBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.18 : 0.26),
      cardBg,
    );
    final termAccent = AlmanacPalette.cinnabar(isDark: isDark);
    final termBannerBg = Color.alphaBlend(
      termAccent.withValues(alpha: isDark ? 0.11 : 0.055),
      cardBg,
    );
    final now = DateTime.now();
    final nextTerm = LunarCalendar.nextSolarTerm(now);
    final terms = LunarCalendar.yearSolarTerms(_termsYear);
    final birthDateTime = DateTime(
      _birthDate.year,
      _birthDate.month,
      _birthDate.day,
      _birthHour,
    );
    final bazi = LunarCalendar.tryEightChar(birthDateTime);

    return Scrollbar(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          14,
          12,
          14,
          36 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // BaZi card
                AppSurfaceCard(
                  key: const ValueKey('bazi_calculator_card'),
                  padding: const EdgeInsets.all(14),
                  elevation: 0,
                  boxShadow: const [],
                  borderRadius: BorderRadius.circular(cardRadius),
                  border: Border.all(color: hairline, width: 0.5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AlmanacUiCopy.baziTitle,
                        style: TextStyle(
                          fontSize: 15,
                          color: almanacReadableInk(cardBg, cs.onSurface),
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ActionChip(
                            key: const ValueKey('bazi_birth_date_chip'),
                            shape: const StadiumBorder(),
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            backgroundColor: chipBg,
                            avatar: Icon(
                              Icons.cake_outlined,
                              size: 16,
                              color: almanacReadableInk(chipBg, cs.primary),
                            ),
                            label: Text(
                              '${AlmanacUiCopy.birthDateTimeLabel}: ${AppDateFormat.date(context, _birthDate)}',
                              style: TextStyle(
                                color: almanacReadableInk(chipBg, cs.onSurface),
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            side: BorderSide(color: hairline, width: 0.5),
                            onPressed: () async {
                              final p = await AppDatePicker.pickSolar(
                                context,
                                initialDate: _birthDate,
                                firstDate: DateTime(1900),
                                lastDate: DateTime(2099, 12, 31),
                                title: AlmanacUiCopy.birthDateTimeLabel,
                              );
                              if (!mounted || p == null) return;
                              setState(() => _birthDate = p);
                            },
                          ),
                          AppCompactDropdown<int>(
                            key: const ValueKey('bazi_birth_hour'),
                            value: _birthHour,
                            minWidth: 92,
                            items: [
                              for (var h = 0; h < 24; h++)
                                DropdownMenuItem<int>(
                                  value: h,
                                  child: AppSecondaryMenuText(
                                    '${h.toString().padLeft(2, '0')}:00',
                                  ),
                                ),
                            ],
                            onChanged: (h) {
                              if (h == null) return;
                              setState(() => _birthHour = h);
                            },
                          ),
                        ],
                      ),
                      if (bazi != null) ...[
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final scale = MediaQuery.textScalerOf(
                              context,
                            ).scale(1.0);
                            final twoCols =
                                constraints.maxWidth < 460 || scale >= 1.4;
                            final pillarBg = Color.alphaBlend(
                              cs.primary.withValues(
                                alpha: isDark ? 0.12 : 0.055,
                              ),
                              cardBg,
                            );
                            final pillars = [
                              (
                                AlmanacUiCopy.yearPillarLabel,
                                bazi.yearGanZhi,
                                bazi.yearWuXing,
                                bazi.yearNaYin,
                              ),
                              (
                                AlmanacUiCopy.monthPillarLabel,
                                bazi.monthGanZhi,
                                bazi.monthWuXing,
                                bazi.monthNaYin,
                              ),
                              (
                                AlmanacUiCopy.dayPillarLabel,
                                bazi.dayGanZhi,
                                bazi.dayWuXing,
                                bazi.dayNaYin,
                              ),
                              (
                                AlmanacUiCopy.timePillarLabel,
                                bazi.timeGanZhi,
                                bazi.timeWuXing,
                                bazi.timeNaYin,
                              ),
                            ];
                            Widget buildPillar(
                              (String, String, String, String) p,
                            ) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: pillarBg,
                                  borderRadius: BorderRadius.circular(
                                    tileRadius,
                                  ),
                                  border: Border.all(
                                    color: cs.primary.withValues(alpha: 0.18),
                                    width: 0.5,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      p.$1,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: almanacReadableInk(
                                          pillarBg,
                                          cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      AlmanacLocaleFormat.formatGanZhi(p.$2),
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: almanacReadableInk(
                                          pillarBg,
                                          cs.primary,
                                        ),
                                        fontWeight: FontWeight.normal,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${AlmanacLocaleFormat.formatWuXing(p.$3)} · ${AlmanacLocaleFormat.formatNaYin(p.$4)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: almanacReadableInk(
                                          pillarBg,
                                          cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }

                            if (twoCols) {
                              return Column(
                                children: [
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: buildPillar(pillars[0]),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: buildPillar(pillars[1]),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: buildPillar(pillars[2]),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: buildPillar(pillars[3]),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            }
                            return IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var i = 0; i < pillars.length; i++) ...[
                                    if (i > 0) const SizedBox(width: 8),
                                    Expanded(child: buildPillar(pillars[i])),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _ToolPill(
                              text: AlmanacLocaleFormat.formatZodiac(
                                bazi.zodiac,
                              ),
                              color: cs.primary,
                            ),
                            _ToolPill(
                              text:
                                  '${AlmanacUiCopy.dayMasterLabel}: ${bazi.dayMaster} (${AlmanacLocaleFormat.formatWuXing(bazi.dayMasterWuXing)})',
                              color: AlmanacPalette.huangDaoAmber(
                                isDark: isDark,
                              ),
                            ),
                            _ToolPill(
                              text:
                                  '${AlmanacUiCopy.wuXingSummaryLabel}: ${bazi.wuXingCounts.entries.map((e) => '${AlmanacLocaleFormat.formatWuXing(e.key)} ${e.value}').join(' · ')}',
                              color: AlmanacPalette.holidayTeal(isDark: isDark),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 24 Solar Terms Card
                AppSurfaceCard(
                  key: const ValueKey('solar_terms_24_card'),
                  padding: const EdgeInsets.all(14),
                  elevation: 0,
                  boxShadow: const [],
                  borderRadius: BorderRadius.circular(cardRadius),
                  border: Border.all(color: hairline, width: 0.5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Text(
                            AlmanacUiCopy.yearSolarTermsTitle,
                            style: TextStyle(
                              fontSize: 15,
                              color: almanacReadableInk(cardBg, cs.onSurface),
                              fontWeight: FontWeight.normal,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                constraints: const BoxConstraints(
                                  minWidth: 44,
                                  minHeight: 44,
                                ),
                                onPressed: _termsYear <= 1900
                                    ? null
                                    : () => setState(() => _termsYear--),
                                icon: const Icon(Icons.chevron_left, size: 20),
                              ),
                              Semantics(
                                button: true,
                                label: AlmanacUiCopy.selectDateTooltip,
                                child: Material(
                                  color: Colors.transparent,
                                  borderRadius: BorderRadius.circular(
                                    DesignTokens.radiusPill,
                                  ),
                                  child: InkWell(
                                    key: const ValueKey(
                                      'solar_terms_year_button',
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      DesignTokens.radiusPill,
                                    ),
                                    onTap: _pickSolarTermsYear,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 5,
                                      ),
                                      decoration: ShapeDecoration(
                                        color: Color.alphaBlend(
                                          cs.primary.withValues(
                                            alpha: isDark ? 0.16 : 0.08,
                                          ),
                                          cardBg,
                                        ),
                                        shape: StadiumBorder(
                                          side: BorderSide(
                                            color: cs.primary.withValues(
                                              alpha: 0.24,
                                            ),
                                            width: 0.5,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            AlmanacUiCopy.yearHeader(
                                              _termsYear,
                                            ),
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              color: almanacReadableInk(
                                                Color.alphaBlend(
                                                  cs.primary.withValues(
                                                    alpha: isDark ? 0.16 : 0.08,
                                                  ),
                                                  cardBg,
                                                ),
                                                cs.primary,
                                              ),
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 2),
                                          Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 16,
                                            color: almanacReadableInk(
                                              Color.alphaBlend(
                                                cs.primary.withValues(
                                                  alpha: isDark ? 0.16 : 0.08,
                                                ),
                                                cardBg,
                                              ),
                                              cs.primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                constraints: const BoxConstraints(
                                  minWidth: 44,
                                  minHeight: 44,
                                ),
                                onPressed: _termsYear >= 2099
                                    ? null
                                    : () => setState(() => _termsYear++),
                                icon: const Icon(Icons.chevron_right, size: 20),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (nextTerm != null)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 8, bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: termBannerBg,
                            borderRadius: BorderRadius.circular(tileRadius),
                            border: Border.all(
                              color: termAccent.withValues(alpha: 0.24),
                              width: 0.5,
                            ),
                          ),
                          child: Text(
                            '${AlmanacUiCopy.nextSolarTermLabel}: ${AlmanacUiCopy.solarTermCountdownText(nextTerm)} (${_formatDateTime(nextTerm.exactDateTime)})',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: almanacReadableInk(
                                termBannerBg,
                                termAccent,
                              ),
                            ),
                          ),
                        ),
                      for (var i = 0; i < terms.length; i++) ...[
                        if (i > 0)
                          Divider(height: 1, thickness: 0.5, color: hairline),
                        InkWell(
                          onTap: () =>
                              widget.onOpenAlmanac(terms[i].exactDateTime),
                          borderRadius: BorderRadius.circular(
                            DesignTokens.radiusSm,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 9,
                            ),
                            child: Row(
                              children: [
                                _ToolPill(
                                  text:
                                      AlmanacLocaleFormat.formatSolarTerm(
                                        terms[i].name,
                                      ) ??
                                      terms[i].name,
                                  color:
                                      nextTerm != null &&
                                          terms[i].exactDateTime ==
                                              nextTerm.exactDateTime
                                      ? cs.primary
                                      : termAccent,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _formatDateTime(terms[i].exactDateTime),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      color: almanacReadableInk(
                                        cardBg,
                                        cs.onSurface.withValues(alpha: 0.88),
                                      ),
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 16,
                                  color: almanacReadableInk(
                                    cardBg,
                                    cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickSolarTermsYear() async {
    final columns =
        MediaQuery.sizeOf(context).width < 340 ||
            MediaQuery.textScalerOf(context).scale(1) >= 1.6
        ? 3
        : 4;
    final itemExtent =
        (MediaQuery.textScalerOf(context).scale(13.0) * 1.35 + 20.0).clamp(
          40.0,
          68.0,
        );
    final initialRow = ((_termsYear - 1900) ~/ columns - 2).clamp(
      0,
      199 ~/ columns,
    );
    final controller = ScrollController(
      initialScrollOffset: initialRow * (itemExtent + 6.0),
    );
    try {
      final picked = await showDialog<int>(
        context: context,
        builder: (dialogContext) {
          final theme = Theme.of(dialogContext);
          final cs = theme.colorScheme;
          final isDark = theme.brightness == Brightness.dark;
          final dialogBg = theme.dialogTheme.backgroundColor ?? cs.surface;
          final selectedFill = Color.alphaBlend(
            cs.primary.withValues(alpha: isDark ? 0.22 : 0.14),
            dialogBg,
          );
          final itemFill = Color.alphaBlend(
            cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.22 : 0.36),
            dialogBg,
          );
          final pillRadius = BorderRadius.circular(DesignTokens.radiusSm);
          return AppDialog(
            title: Text(
              AlmanacUiCopy.selectDateTooltip,
              style: const TextStyle(fontWeight: FontWeight.normal),
            ),
            content: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 320,
                maxHeight: (MediaQuery.sizeOf(dialogContext).height * 0.48)
                    .clamp(130.0, 260.0),
              ),
              child: SizedBox(
                width: double.maxFinite,
                child: Scrollbar(
                  controller: controller,
                  thumbVisibility: true,
                  child: GridView.builder(
                    controller: controller,
                    itemCount: 200,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                      mainAxisExtent: itemExtent,
                    ),
                    itemBuilder: (context, index) {
                      final year = 1900 + index;
                      final isCurrent = year == _termsYear;
                      final cellBg = isCurrent ? selectedFill : itemFill;
                      return Material(
                        color: Colors.transparent,
                        borderRadius: pillRadius,
                        child: InkWell(
                          key: ValueKey('solar_terms_year_option_$year'),
                          borderRadius: pillRadius,
                          onTap: () => Navigator.of(dialogContext).pop(year),
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: cellBg,
                              borderRadius: pillRadius,
                              border: Border.all(
                                color: isCurrent
                                    ? cs.primary.withValues(alpha: 0.40)
                                    : cs.outlineVariant.withValues(alpha: 0.22),
                                width: 0.5,
                              ),
                            ),
                            child: Text(
                              '$year',
                              style: TextStyle(
                                fontSize: 13,
                                color: almanacReadableInk(cellBg, cs.onSurface),
                                fontWeight: FontWeight.normal,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(I18n.tr('action.cancel')),
              ),
            ],
          );
        },
      );
      if (!mounted || picked == null) return;
      setState(() => _termsYear = picked.clamp(1900, 2099));
    } finally {
      controller.dispose();
    }
  }
}

class _ToolPill extends StatelessWidget {
  final String text;
  final Color color;

  const _ToolPill({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final adapted = AlmanacPalette.adapt(color, isDark: isDark);
    final cardBg = almanacCardSurface(context);
    final pillBg = Color.alphaBlend(
      adapted.withValues(alpha: isDark ? 0.14 : 0.09),
      cardBg,
    );
    final fg = almanacReadableInk(
      pillBg,
      Color.lerp(adapted, cs.onSurface, 0.14) ?? adapted,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: ShapeDecoration(
        color: pillBg,
        shape: StadiumBorder(
          side: BorderSide(color: adapted.withValues(alpha: 0.24), width: 0.5),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          color: fg,
          fontWeight: FontWeight.normal,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricPill({
    super.key,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final adapted = AlmanacPalette.adapt(color, isDark: isDark);
    final cardBg = almanacCardSurface(context);
    final pillBg = Color.alphaBlend(
      adapted.withValues(alpha: isDark ? 0.13 : 0.075),
      cardBg,
    );
    final valueFg = almanacReadableInk(
      pillBg,
      Color.lerp(adapted, cs.onSurface, 0.10) ?? adapted,
    );
    final labelFg = almanacReadableInk(pillBg, cs.onSurfaceVariant);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: pillBg,
        borderRadius: BorderRadius.circular(
          appSurfaceStyleOf(context)?.smallTileRadius ??
              DesignTokens.radiusControl,
        ),
        border: Border.all(color: adapted.withValues(alpha: 0.20), width: 0.5),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              color: valueFg,
              fontWeight: FontWeight.normal,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: labelFg,
              fontWeight: FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime _clampSupportedSolar(DateTime d) {
  final day = _dateOnly(d);
  if (day.isBefore(DateTime(1900))) return DateTime(1900);
  if (day.isAfter(DateTime(2099, 12, 31))) return DateTime(2099, 12, 31);
  return day;
}
