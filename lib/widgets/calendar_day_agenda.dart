import 'dart:collection';
import 'dart:math' as math;

import '../core/almanac_locale_format.dart';
import '../core/almanac_ui_copy.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/calendar_provider.dart';
import '../providers/preferences_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/anniversary_provider.dart';
import '../providers/course_provider.dart';
import '../providers/diary_provider.dart';
import '../providers/habit_provider.dart';
import '../providers/time_audit_provider.dart';
import '../providers/todo_provider.dart';
import '../core/completion_visibility_policy.dart';
import '../core/design_tokens.dart';
import '../core/todo_templates.dart';
import '../models/calendar_event.dart';
import '../core/i18n.dart';
import '../core/i18n_date_format.dart';
import '../core/main_ui_copy.dart';
import '../models/diary_entry.dart';
import '../models/habit.dart';
import '../models/todo.dart';
import '../core/calendar_agenda_ui_copy.dart';
import '../core/lunar_calendar.dart';
import '../screens/almanac_screen.dart';
import '../screens/diary_screen.dart';
import '../services/holiday_calendar.dart';
import '../core/calendar_event_display_text.dart';
import 'brand_background.dart' show BrandRouteSurface;
import 'calendar_event_sheet.dart';
import 'surface_components.dart';

class _CachedDayLunarMeta {
  final LunarDate lunar;
  final String? term;
  final String? solarFestival;
  final String? lunarFestival;

  const _CachedDayLunarMeta({
    required this.lunar,
    required this.term,
    required this.solarFestival,
    required this.lunarFestival,
  });
}

final LinkedHashMap<int, _CachedDayLunarMeta> _dayLunarMetaCache =
    LinkedHashMap<int, _CachedDayLunarMeta>();

_CachedDayLunarMeta _resolveDayLunarMeta(DateTime date) {
  final key = date.year * 10000 + date.month * 100 + date.day;
  final cached = _dayLunarMetaCache.remove(key);
  if (cached != null) {
    _dayLunarMetaCache[key] = cached;
    return cached;
  }
  final lunar = LunarCalendar.fromSolar(date);
  final meta = _CachedDayLunarMeta(
    lunar: lunar,
    term: LunarCalendar.solarTerm(date),
    solarFestival: LunarCalendar.solarFestival(date),
    lunarFestival: LunarCalendar.lunarFestival(lunar),
  );
  if (_dayLunarMetaCache.length >= 64) {
    _dayLunarMetaCache.remove(_dayLunarMetaCache.keys.first);
  }
  _dayLunarMetaCache[key] = meta;
  return meta;
}

class CalendarDayAgenda extends StatelessWidget {
  final DateTime date;
  final CalendarProvider calendarProvider;
  final Set<CalendarEventType>? activeTypes;
  final String? projectKey;
  final String? workspaceId;
  final double horizontalPadding;
  final bool scrollable;
  final int? previewLimit;
  final bool? hasActiveFilters;
  final Key? headerKey;
  final bool compactEmptyDiary;
  final double bottomPadding;
  final VoidCallback? onQuickAdd;

  const CalendarDayAgenda({
    super.key,
    required this.date,
    required this.calendarProvider,
    this.activeTypes,
    this.projectKey,
    this.workspaceId,
    this.horizontalPadding = 16,
    this.scrollable = true,
    this.previewLimit,
    this.hasActiveFilters,
    this.headerKey,
    this.compactEmptyDiary = false,
    this.bottomPadding = 24,
    this.onQuickAdd,
  });

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppLocale>(
    valueListenable: I18n.localeListenable,
    builder: (context, locale, child) => _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final s = context.watch<ThemeProvider>().brand.strings;
    final showLunar = context.select<PreferencesProvider?, bool>(
      (p) => p?.showLunar ?? true,
    );
    context.select<HabitProvider?, int?>((p) => p?.revision);
    final anniversaries = context.watch<AnniversaryProvider>();
    final courses = context.watch<CourseProvider>();
    final diary = context.watch<DiaryProvider>();
    final events = calendarProvider.getEventsForDate(
      date,
      activeTypes: activeTypes,
      projectKey: projectKey,
      workspaceId: workspaceId,
    );
    final todoById = {
      for (final todo in context.watch<TodoProvider>().todos) todo.id: todo,
    };
    final visibleEvents = previewLimit == null
        ? events
        : events.take(previewLimit!.clamp(0, events.length)).toList();
    final hiddenEventCount = events.length - visibleEvents.length;
    final timedEvents = visibleEvents.where((e) => e.time != null).toList()
      ..sort(
        (a, b) =>
            _eventStartOnDay(a, date).compareTo(_eventStartOnDay(b, date)),
      );
    final untimedEvents = visibleEvents.where((e) => e.time == null).toList();

    final dayMeta = _resolveDayLunarMeta(date);
    final lunar = dayMeta.lunar;
    final term = dayMeta.term;
    final solarFes = dayMeta.solarFestival;
    final lunarFes = dayMeta.lunarFestival;

    // 纪念日命中
    final hitAnniversaries = anniversaries.itemsAt(date).where((a) {
      final n = a.nextOccurrenceForDate(date);
      return n.year == date.year && n.month == date.month && n.day == date.day;
    }).toList();

    // 课表
    final todayCourses = courses.coursesOfDate(date);

    final todayDiary = diary.entryForDate(date);

    final isFilterActive =
        hasActiveFilters ?? (activeTypes != null || projectKey != null);

    final cs = Theme.of(context).colorScheme;
    final children = [
      // 农历 / 节日 / 节气 / 放假 / 周数星座头（统一单行简洁栏）
      _dayHeader(
        context,
        lunar,
        term,
        solarFes,
        lunarFes,
        showLunar: showLunar,
        showCompactDiaryAction: compactEmptyDiary && todayDiary == null,
      ),

      // 已有日记时展开为紧凑预览行；未设置 compactEmptyDiary 时保留独立入口卡片
      if (!compactEmptyDiary || todayDiary != null)
        Padding(
          padding: EdgeInsets.only(top: compactEmptyDiary ? 10 : 0),
          child: _DiaryQuickEntry(date: date, entry: todayDiary),
        ),

      if (hitAnniversaries.isNotEmpty) ...[
        const SizedBox(height: 8),
        _sectionTitle(CalendarAgendaUiCopy.anniversarySectionTitleForDate(date)),
        ...hitAnniversaries.map(
          (a) => _AnniversaryTile(
            title: a.title,
            color: Color(a.colorValue),
            subtitle: a.yearsPassedForDate(date) != null
                ? CalendarAgendaUiCopy.anniversaryCount(
                    a.yearsPassedForDate(date)! + 1,
                  )
                : null,
          ),
        ),
      ],

      if (todayCourses.isNotEmpty) ...[
        const SizedBox(height: 12),
        _sectionTitle(CalendarAgendaUiCopy.courseSectionTitleForDate(date)),
        ...todayCourses.map(
          (c) => AppSurfaceCard(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Icon(
                  Icons.class_outlined,
                  color: Color(c.colorValue),
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.normal,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        '${CalendarAgendaUiCopy.coursePeriod(c.startSection, c.endSection)}${c.location.isNotEmpty ? ' · ${c.location}' : ''}${c.teacher.isNotEmpty ? ' · ${c.teacher}' : ''}',
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],

      if (timedEvents.isNotEmpty) ...[
        const SizedBox(height: 12),
        _sectionTitle(CalendarAgendaUiCopy.timelineSectionTitle),
        RepaintBoundary(
          child: _CalendarDayTimeGrid(
            date: date,
            events: timedEvents,
            todoById: todoById,
          ),
        ),
      ],

      if (untimedEvents.isNotEmpty) ...[
        const SizedBox(height: 12),
        _sectionTitle(CalendarAgendaUiCopy.allDaySectionTitle),
        ..._buildTimeline(context, untimedEvents, todoById),
      ],

      if (hiddenEventCount > 0)
        _AgendaOverflowNotice(hiddenCount: hiddenEventCount),

      if (events.isEmpty && hitAnniversaries.isEmpty && todayCourses.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isFilterActive
                      ? Icons.filter_alt_off_outlined
                      : Icons.event_available_outlined,
                  size: 38,
                  color: isFilterActive
                      ? cs.onSurfaceVariant.withValues(alpha: 0.48)
                      : cs.primary.withValues(alpha: 0.42),
                ),
                const SizedBox(height: 12),
                Text(
                  isFilterActive
                      ? MainUiCopy.calendarNoEventsDayFilter
                      : (events.isEmpty
                            ? MainUiCopy.calendarNoEventsDay
                            : s.calendarEmpty),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 14.5,
                    fontWeight: FontWeight.normal,
                  ),
                ),
                if (onQuickAdd != null && !isFilterActive) ...[
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: onQuickAdd,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      minimumSize: const Size(0, 36),
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(
                      I18n.current == AppLocale.en ? 'Add schedule' : '添加安排',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      if (!scrollable) const SizedBox(height: 12),
    ];

    if (!scrollable) {
      return Padding(
        key: const ValueKey('calendar_day_agenda_inline_content'),
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }

    return Scrollbar(
      child: ListView(
        key: const ValueKey('calendar_day_agenda_scroll_view'),
        primary: false,
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          0,
          horizontalPadding,
          bottomPadding,
        ),
        children: children,
      ),
    );
  }

  Widget _dayHeader(
    BuildContext context,
    LunarDate lunar,
    String? term,
    String? solarFes,
    String? lunarFes, {
    bool showLunar = true,
    bool showCompactDiaryAction = false,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final headerSurface = Color.alphaBlend(
      surfaceStyle?.cardFillColor ?? cs.surface,
      theme.scaffoldBackgroundColor,
    );
    final lunarForeground = appReadableForeground(headerSurface, cs.onSurface);
    final metaForeground = appReadableForeground(
      headerSurface,
      cs.onSurfaceVariant,
    );
    final actionForeground = appReadableForeground(headerSurface, cs.primary);
    final isHoliday = HolidayCalendar.isHoliday(date);
    final isMakeup = HolidayCalendar.isWorkMakeupDay(date);
    final holidayName = isHoliday ? HolidayCalendar.holidayName(date) : null;
    final isoWeek = LunarCalendar.isoWeekNumber(date);
    var xingZuo = '';
    try {
      xingZuo = AlmanacLocaleFormat.formatXingZuo(LunarCalendar.xingZuo(date));
    } catch (_) {}
    final weekConstellationText = xingZuo.isEmpty
        ? AlmanacUiCopy.isoWeekBadge(isoWeek)
        : '${AlmanacUiCopy.isoWeekBadge(isoWeek)} · $xingZuo';
    final metaChildren = <Widget>[
      if (showLunar)
        Text(
          '${I18n.tr('calendar.chinese_lunar_calendar')} ${AlmanacLocaleFormat.formatLunarDate(lunar)}',
          style: TextStyle(
            fontSize: 13,
            color: lunarForeground,
            fontWeight: FontWeight.normal,
          ),
        ),
      Text(
        showLunar ? '· $weekConstellationText' : weekConstellationText,
        style: TextStyle(
          fontSize: 12,
          color: metaForeground,
          fontWeight: FontWeight.normal,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      if (isHoliday)
        _dayBadge(
          holidayName != null && holidayName.isNotEmpty
              ? '${AlmanacUiCopy.holidayTag} · $holidayName'
              : AlmanacUiCopy.holidayBadge,
          isDark ? const Color(0xFF4DB6AC) : const Color(0xFF00796B),
          (isDark ? const Color(0xFF4DB6AC) : const Color(0xFF00796B))
              .withValues(alpha: 0.10),
          surface: headerSurface,
        ),
      if (isMakeup)
        _dayBadge(
          AlmanacUiCopy.makeupWorkdayBadge,
          isDark ? const Color(0xFFB39DDB) : const Color(0xFF5E35B1),
          (isDark ? const Color(0xFFB39DDB) : const Color(0xFF5E35B1))
              .withValues(alpha: 0.10),
          surface: headerSurface,
        ),
      if (term != null)
        _dayBadge(
          AlmanacLocaleFormat.formatSolarTerm(term)!,
          isDark ? DesignTokens.todoCompletedDark : DesignTokens.defaultSuccess,
          (isDark ? DesignTokens.todoCompletedDark : DesignTokens.defaultSuccess)
              .withValues(alpha: 0.10),
          surface: headerSurface,
        ),
      if (solarFes != null)
        _dayBadge(
          AlmanacLocaleFormat.formatFestival(solarFes)!,
          isDark ? DesignTokens.todoOverdueDark : DesignTokens.defaultError,
          (isDark ? DesignTokens.todoOverdueDark : DesignTokens.defaultError)
              .withValues(alpha: 0.10),
          surface: headerSurface,
        ),
      if (lunarFes != null)
        _dayBadge(
          AlmanacLocaleFormat.formatFestival(lunarFes)!,
          isDark ? DesignTokens.todoDueSoonDark : DesignTokens.todoDueSoon,
          (isDark ? DesignTokens.todoDueSoonDark : DesignTokens.todoDueSoon)
              .withValues(alpha: 0.10),
          surface: headerSurface,
        ),
    ];

    final actionsRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showCompactDiaryAction) ...[
          Semantics(
            button: true,
            label: I18n.tr('diary.write'),
            child: InkWell(
              key: const ValueKey('agenda_compact_write_diary_button'),
              borderRadius: BorderRadius.circular(999),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DiaryEditScreen(entry: null, initialDate: date),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    cs.surfaceContainerHighest.withValues(
                      alpha: isDark ? 0.36 : 0.52,
                    ),
                    headerSurface,
                  ),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.edit_note_rounded,
                      size: 14,
                      color: actionForeground,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      I18n.current == AppLocale.en
                          ? 'Diary'
                          : I18n.tr('diary.write'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: actionForeground,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        Semantics(
          button: true,
          label: AlmanacUiCopy.openAlmanacLabel,
          child: InkWell(
            key: const ValueKey('agenda_open_almanac_chip'),
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => BrandRouteSurface(
                    child: AlmanacScreen(initialDate: date),
                  ),
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AlmanacUiCopy.openAlmanacLabel,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: actionForeground,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                  const SizedBox(width: 1),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 15,
                    color: actionForeground,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Container(
      key: headerKey,
      padding: const EdgeInsets.fromLTRB(6, 11, 4, 10),
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: cs.outlineVariant.withValues(alpha: 0.14),
            width: 0.5,
          ),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (textScale <= 1.2 && constraints.maxWidth >= 300) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: metaChildren,
                  ),
                ),
                const SizedBox(width: 8),
                actionsRow,
              ],
            );
          }
          return SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 5,
              children: [...metaChildren, actionsRow],
            ),
          );
        },
      ),
    );
  }

  Widget _dayBadge(
    String text,
    Color color,
    Color backgroundColor, {
    Color? surface,
  }) {
    final foreground = surface == null
        ? color
        : appReadableForeground(Color.alphaBlend(backgroundColor, surface), color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          color: foreground,
          fontWeight: FontWeight.normal,
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) => Builder(
    builder: (context) {
      final cs = Theme.of(context).colorScheme;
      final style = TextStyle(
        fontSize: 12,
        color: cs.onSurfaceVariant,
        fontWeight: FontWeight.normal,
      );
      const prefixIcons = <String, IconData>{
        '🕘 ': Icons.schedule_outlined,
        '📚 ': Icons.menu_book_outlined,
      };
      for (final entry in prefixIcons.entries) {
        if (text.startsWith(entry.key)) {
          final label = text.substring(entry.key.length);
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  entry.value,
                  size: 15,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Flexible(child: Text(label, style: style)),
              ],
            ),
          );
        }
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(text, style: style),
      );
    },
  );

  List<Widget> _buildTimeline(
    BuildContext context,
    List<CalendarEvent> events,
    Map<String, TodoItem> todoById,
  ) {
    final theme = Theme.of(context);
    final connectorColor = theme.colorScheme.outlineVariant.withValues(
      alpha: theme.brightness == Brightness.dark ? 0.24 : 0.35,
    );
    return List.generate(events.length, (index) {
      final e = events[index];
      final isLast = index == events.length - 1;
      final visual = _calendarEventVisual(e, todoById);
      return RepaintBoundary(
        child: Stack(
          children: [
            if (!isLast)
              Positioned(
                left: 7.5,
                top: 22,
                bottom: 0,
                width: 1,
                child: ColoredBox(color: connectorColor),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 16,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 15),
                    child: Center(
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: visual.color.withValues(alpha: 0.85),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _DraggableEventCard(event: e, todoById: todoById),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    });
  }
}

class _CalendarEventPlacement {
  final double top;
  final double height;
  final double left;
  final double width;

  const _CalendarEventPlacement({
    required this.top,
    required this.height,
    required this.left,
    required this.width,
  });
}

class _CalendarDayTimeGrid extends StatefulWidget {
  static const double _hourHeight = 54;
  static const double _timeColumnWidth = 48;

  final DateTime date;
  final List<CalendarEvent> events;
  final Map<String, TodoItem> todoById;

  const _CalendarDayTimeGrid({
    required this.date,
    required this.events,
    required this.todoById,
  });

  static final LinkedHashMap<Object, double> _timeColumnWidthCache =
      LinkedHashMap<Object, double>();

  static double _resolveTimeColumnWidth(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final defaultTextStyle = DefaultTextStyle.of(context);
    var labelStyle = TextStyle(
      fontSize: 10,
      color: cs.onSurfaceVariant.withValues(alpha: 0.72),
    );
    if (labelStyle.inherit) {
      labelStyle = defaultTextStyle.style.merge(labelStyle);
    }
    if (MediaQuery.boldTextOf(context)) {
      labelStyle = labelStyle.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.maybeOf(context) ?? TextDirection.ltr;
    final locale = Localizations.maybeLocaleOf(context);
    final cacheKey = Object.hash(
      labelStyle.fontSize,
      labelStyle.fontFamily,
      labelStyle.fontWeight,
      labelStyle.letterSpacing,
      labelStyle.height,
      textScaler.scale(10.0),
      textDirection,
      locale,
    );
    final cached = _timeColumnWidthCache.remove(cacheKey);
    if (cached != null) {
      _timeColumnWidthCache[cacheKey] = cached;
      return cached;
    }

    var maxLabelWidth = 0.0;
    final painter = TextPainter(
      textDirection: textDirection,
      textScaler: textScaler,
      locale: locale,
    );
    try {
      for (var hour = 0; hour < 24; hour++) {
        final label = '${hour.toString().padLeft(2, '0')}:00';
        painter.text = TextSpan(text: label, style: labelStyle);
        painter.layout();
        final width = math.max(painter.width, painter.maxIntrinsicWidth);
        if (width > maxLabelWidth) {
          maxLabelWidth = width;
        }
      }
    } finally {
      painter.dispose();
    }
    if (_timeColumnWidthCache.length >= 24) {
      _timeColumnWidthCache.remove(_timeColumnWidthCache.keys.first);
    }
    _timeColumnWidthCache[cacheKey] = math.max(_timeColumnWidth, maxLabelWidth);
    return math.max(_timeColumnWidth, maxLabelWidth);
  }

  @override
  State<_CalendarDayTimeGrid> createState() => _CalendarDayTimeGridState();
}

class _CalendarDayTimeGridState extends State<_CalendarDayTimeGrid> {
  static final LinkedHashMap<Object, double> _compactEventWidthCache =
      LinkedHashMap<Object, double>();
  final ScrollController _horizontalController = ScrollController();

  @override
  void dispose() {
    _horizontalController.dispose();
    super.dispose();
  }

  static double _measureCompactEventWidth(
    BuildContext context,
    CalendarEvent event,
  ) {
    final defaultStyle = DefaultTextStyle.of(context).style;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;
    final locale = Localizations.maybeLocaleOf(context);

    final title = CalendarEventDisplayText.resolveTitle(event);
    var titleStyle = const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.normal,
    );
    if (titleStyle.inherit) {
      titleStyle = defaultStyle.merge(titleStyle);
    }
    if (MediaQuery.boldTextOf(context)) {
      titleStyle = titleStyle.merge(const TextStyle(fontWeight: FontWeight.bold));
    }

    final timeText = event.time == null
        ? null
        : I18nDateFormat.timeOfDay(
            hour: event.time!.hour,
            minute: event.time!.minute,
          );
    var timeStyle = const TextStyle(fontSize: 10);
    if (timeStyle.inherit) {
      timeStyle = defaultStyle.merge(timeStyle);
    }
    if (MediaQuery.boldTextOf(context)) {
      timeStyle = timeStyle.merge(const TextStyle(fontWeight: FontWeight.bold));
    }

    final visual = _eventVisualState(event);
    final isCompleted = visual == TodoVisualState.completed;
    final isOverdue = visual == TodoVisualState.overdue;
    final badgeLabel = (isCompleted || isOverdue)
        ? (isCompleted
              ? MainUiCopy.calendarStatusCompleted
              : MainUiCopy.calendarStatusOverdue)
        : null;
    var badgeStyle = const TextStyle(fontSize: 10);
    if (badgeStyle.inherit) {
      badgeStyle = defaultStyle.merge(badgeStyle);
    }
    if (MediaQuery.boldTextOf(context)) {
      badgeStyle = badgeStyle.merge(const TextStyle(fontWeight: FontWeight.bold));
    }

    final cacheKey = Object.hash(
      title,
      timeText,
      badgeLabel,
      event.hasConflict,
      defaultStyle.fontSize,
      defaultStyle.fontFamily,
      titleStyle.fontWeight,
      defaultStyle.letterSpacing,
      scaler.scale(12.0),
      scaler.scale(10.0),
      direction,
      locale,
    );
    final cached = _compactEventWidthCache.remove(cacheKey);
    if (cached != null) {
      _compactEventWidthCache[cacheKey] = cached;
      return cached;
    }

    final titlePainter = TextPainter(
      text: TextSpan(text: title, style: titleStyle),
      textDirection: direction,
      textScaler: scaler,
      locale: locale,
      maxLines: 1,
    )..layout();
    final rawTitleWidth = titlePainter.width;
    titlePainter.dispose();

    // Cap measured title contribution at 12em of the scaled 12px font for one-line preview.
    final maxTitlePreviewBudget = scaler.scale(12.0) * 12.0;
    final titleWidth = math.min(rawTitleWidth, maxTitlePreviewBudget);

    double timeWidth = 0.0;
    if (timeText != null) {
      final timePainter = TextPainter(
        text: TextSpan(text: timeText, style: timeStyle),
        textDirection: direction,
        textScaler: scaler,
        locale: locale,
        maxLines: 1,
      )..layout();
      timeWidth = timePainter.width;
      timePainter.dispose();
    }

    double badgeWidth = 0.0;
    if (badgeLabel != null) {
      final badgePainter = TextPainter(
        text: TextSpan(text: badgeLabel, style: badgeStyle),
        textDirection: direction,
        textScaler: scaler,
        locale: locale,
        maxLines: 1,
      )..layout();
      badgeWidth = 6.0 + badgePainter.width + 12.0;
      badgePainter.dispose();
    }

    final baseWidth = 16.0 +
        32.0 +
        (event.time != null ? (6.0 + timeWidth) : 0.0) +
        (event.hasConflict ? 18.0 : 0.0) +
        badgeWidth +
        4.0;
    final resolved = baseWidth + titleWidth;
    if (_compactEventWidthCache.length >= 128) {
      _compactEventWidthCache.remove(_compactEventWidthCache.keys.first);
    }
    _compactEventWidthCache[cacheKey] = resolved;
    return resolved;
  }

  (List<_CalendarEventPlacement>, double) _computeEventPlacements(
    BuildContext context,
    double availableWidth,
  ) {
    final events = widget.events;
    final date = widget.date;
    const hourHeight = _CalendarDayTimeGrid._hourHeight;

    if (events.isEmpty) {
      return (<_CalendarEventPlacement>[], availableWidth);
    }

    final rawTops = List<double>.filled(events.length, 0);
    final rawHeights = List<double>.filled(events.length, 0);
    final rawBottoms = List<double>.filled(events.length, 0);

    for (var i = 0; i < events.length; i++) {
      final event = events[i];
      final start = _eventStartOnDay(event, date);
      final end = _eventEndOnDay(event, date);
      final top = _minutesFromDayStart(start) / 60 * hourHeight;
      final durationMinutes = math.max(30, end.difference(start).inMinutes);
      final height = math.max(44.0, durationMinutes / 60 * hourHeight);
      final clampedTop = top.clamp(0.0, hourHeight * 24 - 44).toDouble();
      final clampedHeight = height
          .clamp(44.0, hourHeight * 24 - clampedTop)
          .toDouble();
      rawTops[i] = clampedTop;
      rawHeights[i] = clampedHeight;
      rawBottoms[i] = clampedTop + clampedHeight;
    }

    final parent = List<int>.generate(events.length, (i) => i);
    int find(int i) {
      var root = i;
      while (root != parent[root]) {
        root = parent[root];
      }
      var curr = i;
      while (curr != root) {
        final next = parent[curr];
        parent[curr] = root;
        curr = next;
      }
      return root;
    }

    void union(int i, int j) {
      final rootI = find(i);
      final rootJ = find(j);
      if (rootI != rootJ) {
        parent[rootI] = rootJ;
      }
    }

    for (var i = 0; i < events.length; i++) {
      for (var j = i + 1; j < events.length; j++) {
        final overlap = math.min(rawBottoms[i], rawBottoms[j]) -
            math.max(rawTops[i], rawTops[j]);
        if (overlap > 0.1) {
          union(i, j);
        }
      }
    }

    final groups = <int, List<int>>{};
    for (var i = 0; i < events.length; i++) {
      groups.putIfAbsent(find(i), () => []).add(i);
    }

    final laneAssignments = List<int>.filled(events.length, 0);
    final groupLaneCounts = <int, int>{};

    for (final entry in groups.entries) {
      final groupIndices = entry.value;
      groupIndices.sort((a, b) {
        final cmp = rawTops[a].compareTo(rawTops[b]);
        return cmp != 0 ? cmp : a.compareTo(b);
      });
      final laneEndTimes = <double>[];
      for (final idx in groupIndices) {
        final top = rawTops[idx];
        final bottom = rawBottoms[idx];
        int assigned = -1;
        for (var l = 0; l < laneEndTimes.length; l++) {
          if (laneEndTimes[l] <= top + 0.1) {
            assigned = l;
            laneEndTimes[l] = bottom;
            break;
          }
        }
        if (assigned == -1) {
          assigned = laneEndTimes.length;
          laneEndTimes.add(bottom);
        }
        laneAssignments[idx] = assigned;
      }
      groupLaneCounts[entry.key] = laneEndTimes.length;
    }

    const double laneGap = 4.0;
    final placements = List<_CalendarEventPlacement?>.filled(events.length, null);
    double maxTotalGroupWidth = availableWidth;

    for (final entry in groups.entries) {
      final groupRoot = entry.key;
      final groupIndices = entry.value;
      final k = groupLaneCounts[groupRoot] ?? 1;

      double maxRequiredWidth = 0.0;
      for (final idx in groupIndices) {
        final required = _measureCompactEventWidth(context, events[idx]);
        if (required > maxRequiredWidth) {
          maxRequiredWidth = required;
        }
      }
      final minLaneWidth = math.max(120.0, maxRequiredWidth);

      if (k <= 1) {
        final cardWidth = math.max(availableWidth, minLaneWidth);
        for (final idx in groupIndices) {
          placements[idx] = _CalendarEventPlacement(
            top: rawTops[idx],
            height: rawHeights[idx],
            left: 0.0,
            width: cardWidth,
          );
        }
        if (cardWidth > maxTotalGroupWidth) {
          maxTotalGroupWidth = cardWidth;
        }
      } else {
        final textScale =
            MediaQuery.textScalerOf(context).scale(12.0) / 12.0;
        final minReadableLaneWidth = math.max(165.0, 165.0 * textScale);
        final fitTwoLanes =
            k == 2 && (2 * minReadableLaneWidth + laneGap) <= availableWidth;
        final totalMinGroupWidth = k * minLaneWidth + (k - 1) * laneGap;
        final double laneWidth;
        if (fitTwoLanes || totalMinGroupWidth <= availableWidth) {
          laneWidth = (availableWidth - (k - 1) * laneGap) / k;
        } else {
          laneWidth = minLaneWidth;
        }
        final groupWidth = k * laneWidth + (k - 1) * laneGap;
        if (groupWidth > maxTotalGroupWidth) {
          maxTotalGroupWidth = groupWidth;
        }
        for (final idx in groupIndices) {
          final lane = laneAssignments[idx];
          final left = lane * (laneWidth + laneGap);
          placements[idx] = _CalendarEventPlacement(
            top: rawTops[idx],
            height: rawHeights[idx],
            left: left,
            width: laneWidth,
          );
        }
      }
    }

    return (
      placements.map((p) => p!).toList(growable: false),
      maxTotalGroupWidth,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final timeColumnWidth = _CalendarDayTimeGrid._resolveTimeColumnWidth(context);
    return Container(
      height: _CalendarDayTimeGrid._hourHeight * 24,
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.10),
          width: 0.45,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          final availableEventsWidth = math.max(
            0.0,
            totalWidth - (timeColumnWidth + 8) - 8,
          );
          final (placements, contentWidth) = _computeEventPlacements(
            context,
            availableEventsWidth,
          );

          return Stack(
            children: [
              for (var hour = 0; hour < 24; hour++)
                Positioned(
                  top: hour * _CalendarDayTimeGrid._hourHeight,
                  left: 0,
                  right: 0,
                  height: _CalendarDayTimeGrid._hourHeight,
                  child: RepaintBoundary(
                    child: _TimelineHourRow(
                      hour: hour,
                      timeColumnWidth: timeColumnWidth,
                    ),
                  ),
                ),
              Positioned(
                top: 0,
                bottom: 0,
                left: timeColumnWidth + 8,
                right: 8,
                child: Scrollbar(
                  controller: _horizontalController,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: _horizontalController,
                    scrollDirection: Axis.horizontal,
                    physics: const ClampingScrollPhysics(),
                    child: SizedBox(
                      width: contentWidth,
                      height: _CalendarDayTimeGrid._hourHeight * 24,
                      child: Stack(
                        children: [
                          for (var i = 0; i < widget.events.length; i++)
                            _buildPositionedEvent(
                              context,
                              widget.events[i],
                              placements[i],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPositionedEvent(
    BuildContext context,
    CalendarEvent event,
    _CalendarEventPlacement placement,
  ) {
    return Positioned(
      top: placement.top,
      left: placement.left,
      width: placement.width,
      height: placement.height,
      child: RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: _DraggableEventCard(
            event: event,
            compact: placement.height < 88,
            timelineHeight: placement.height,
            laneWidth: placement.width,
            todoById: widget.todoById,
          ),
        ),
      ),
    );
  }
}

class _AgendaOverflowNotice extends StatelessWidget {
  final int hiddenCount;

  const _AgendaOverflowNotice({required this.hiddenCount});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Text(
        I18n.current == AppLocale.en ? '+$hiddenCount' : '+$hiddenCount 项',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12.5,
          color: cs.onSurfaceVariant.withValues(alpha: 0.72),
        ),
      ),
    );
  }
}

class _TimelineHourRow extends StatelessWidget {
  final int hour;
  final double timeColumnWidth;

  const _TimelineHourRow({
    required this.hour,
    this.timeColumnWidth = _CalendarDayTimeGrid._timeColumnWidth,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final label = '${hour.toString().padLeft(2, '0')}:00';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: timeColumnWidth,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: cs.onSurfaceVariant.withValues(alpha: 0.72),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(top: 10, right: 8),
            height: 1,
            color: cs.outlineVariant.withValues(alpha: 0.08),
          ),
        ),
      ],
    );
  }
}

class _DraggableEventCard extends StatefulWidget {
  final CalendarEvent event;
  final bool compact;
  final double? timelineHeight;
  final double? laneWidth;
  final Map<String, TodoItem> todoById;

  const _DraggableEventCard({
    required this.event,
    required this.todoById,
    this.compact = false,
    this.timelineHeight,
    this.laneWidth,
  });

  @override
  State<_DraggableEventCard> createState() => _DraggableEventCardState();
}

class _DraggableEventCardState extends State<_DraggableEventCard> {
  double _dragDy = 0;

  bool get _canDrag =>
      widget.timelineHeight != null &&
      widget.event.time != null &&
      widget.event.sourceId != null &&
      (widget.event.type == CalendarEventType.todo ||
          widget.event.type == CalendarEventType.timeEntry);

  bool _isTodoCompletedLive(CalendarEvent e) {
    if (e.type == CalendarEventType.todo && e.sourceId != null) {
      return widget.todoById[e.sourceId]?.isCompleted ?? e.isCompleted;
    }
    return e.isCompleted;
  }

  HabitProvider? _maybeHabitProvider(BuildContext context) {
    try {
      return Provider.of<HabitProvider?>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  Habit? _findHabit(HabitProvider? provider, String? habitId) {
    if (provider == null || habitId == null) return null;
    for (final item in provider.habits) {
      if (item.id == habitId) return item;
    }
    return null;
  }

  bool _isHabitCompletedLive(BuildContext context, CalendarEvent e) {
    if (e.type != CalendarEventType.habit || e.sourceId == null) {
      return e.isCompleted;
    }
    final habit = _findHabit(_maybeHabitProvider(context), e.sourceId);
    if (habit != null) {
      return habit.isCompletedForDate(e.date);
    }
    return e.isCompleted;
  }

  Future<void> _toggleTodoCompletion(BuildContext context, String todoId) async {
    try {
      await context.read<TodoProvider>().toggleTodo(todoId);
    } catch (_) {}
  }

  Future<void> _toggleHabitCompletion(
    BuildContext context,
    CalendarEvent e,
  ) async {
    final habitId = e.sourceId;
    if (habitId == null) return;
    final provider = _maybeHabitProvider(context);
    if (provider == null) return;
    final habit = _findHabit(provider, habitId);
    final completed = habit?.isCompletedForDate(e.date) ?? e.isCompleted;
    try {
      if (completed) {
        await provider.decrementHabitForDate(habitId, e.date);
      } else {
        await provider.incrementHabitForDate(habitId, e.date);
      }
    } catch (_) {}
  }

  Widget _buildLeadingIndicatorOrToggle(
    BuildContext context,
    CalendarEvent e, {
    required String title,
    required TodoVisualState visual,
    required _CalendarTodoVisual eventVisual,
    required bool compact,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isTodoCompleted = visual == TodoVisualState.completed;
    final isOverdue = visual == TodoVisualState.overdue;
    final statusColor = isTodoCompleted
        ? cs.tertiary
        : isOverdue
        ? cs.error
        : null;
    if (e.type == CalendarEventType.todo && e.sourceId != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _toggleTodoCompletion(context, e.sourceId!),
        child: Semantics(
          button: true,
          toggled: isTodoCompleted,
          label: title,
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Icon(
              isTodoCompleted
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: compact ? 15 : 17,
              color: statusColor ?? eventVisual.color,
            ),
          ),
        ),
      );
    }
    if (e.type == CalendarEventType.habit &&
        e.sourceId != null &&
        _maybeHabitProvider(context) != null) {
      final habitCompleted = _isHabitCompletedLive(context, e);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _toggleHabitCompletion(context, e),
        child: Semantics(
          button: true,
          toggled: habitCompleted,
          label: title,
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Icon(
              habitCompleted
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: compact ? 15 : 17,
              color: habitCompleted ? cs.tertiary : eventVisual.color,
            ),
          ),
        ),
      );
    }
    return Tooltip(
      message: isTodoCompleted
          ? MainUiCopy.calendarStatusCompleted
          : isOverdue
          ? MainUiCopy.calendarStatusOverdue
          : e.type.label,
      child: Icon(
        isTodoCompleted
            ? Icons.check_circle_outline
            : isOverdue
            ? Icons.schedule
            : eventVisual.icon,
        size: compact ? 14 : 16,
        color: statusColor ?? eventVisual.color,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    final title = CalendarEventDisplayText.resolveTitle(e);
    final subtitle = CalendarEventDisplayText.resolveSubtitle(e);
    final scaler = MediaQuery.textScalerOf(context);
    final regularHeight =
        scaler.scale(13) * 1.2 * 2 +
        (subtitle?.isNotEmpty == true ? 3 + scaler.scale(11) * 1.2 : 0) +
        (e.time != null ? 3 + scaler.scale(11) * 1.2 : 0) +
        16;
    final compact =
        widget.compact ||
        (widget.timelineHeight != null &&
            widget.timelineHeight! - 20.9 < regularHeight);
    final cs = Theme.of(context).colorScheme;
    final visual = _eventVisualState(
      e,
      isCompletedOverride: _isTodoCompletedLive(e),
    );
    final isCompleted = visual == TodoVisualState.completed;
    final isOverdue = visual == TodoVisualState.overdue;
    final statusColor = isCompleted
        ? cs.tertiary
        : isOverdue
        ? cs.error
        : null;
    final radius = BorderRadius.circular(compact ? 8 : 10);
    if (widget.timelineHeight == null && appSurfaceStyleOf(context) != null) {
      return AppSurfaceCard(
        padding: EdgeInsets.zero,
        borderRadius: radius,
        onTap: () => showCalendarEventSheet(context, e),
        border: e.hasConflict || statusColor != null
            ? Border.all(
                color: e.hasConflict
                    ? cs.error.withValues(alpha: 0.36)
                    : statusColor!.withValues(alpha: 0.24),
                width: 0.45,
              )
            : null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: statusColor?.withValues(alpha: 0.03),
            borderRadius: radius,
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: _buildRegularContent(
              context,
              e,
              title: title,
              subtitle: subtitle,
              limitedHeight: false,
            ),
          ),
        ),
      );
    }
    final card = InkWell(
      borderRadius: radius,
      onTap: () => showCalendarEventSheet(context, e),
      child: Container(
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 8, vertical: 6)
            : const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: statusColor == null
              ? cs.surface
              : Color.alphaBlend(
                  statusColor.withValues(alpha: 0.035),
                  cs.surface,
                ),
          borderRadius: radius,
          border: Border.all(
            color: e.hasConflict
                ? cs.error.withValues(alpha: 0.36)
                : statusColor != null
                ? statusColor.withValues(alpha: 0.24)
                : cs.outlineVariant.withValues(
                    alpha: Theme.of(context).brightness == Brightness.dark
                        ? 0.22
                        : 0.14,
                  ),
            width: 0.45,
          ),
        ),
        child: compact
            ? _buildCompactContent(context, e, title: title)
            : _buildRegularContent(
                context,
                e,
                title: title,
                subtitle: subtitle,
                limitedHeight: widget.timelineHeight != null,
              ),
      ),
    );

    if (!_canDrag) return card;
    return GestureDetector(
      onVerticalDragStart: (_) => _dragDy = 0,
      onVerticalDragUpdate: (details) => _dragDy += details.delta.dy,
      onVerticalDragEnd: (_) => _applyDrag(context),
      child: card,
    );
  }

  double _measureSingleLineWidth(
    BuildContext context,
    String text,
    TextStyle style,
  ) {
    final defaultStyle = DefaultTextStyle.of(context).style;
    final resolved = style.inherit ? defaultStyle.merge(style) : style;
    final painter = TextPainter(
      text: TextSpan(text: text, style: resolved),
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width * (MediaQuery.boldTextOf(context) ? 1.15 : 1.0);
    painter.dispose();
    return width;
  }

  Widget _buildCompactContent(
    BuildContext context,
    CalendarEvent e, {
    required String title,
  }) {
    final visual = _eventVisualState(
      e,
      isCompletedOverride: _isTodoCompletedLive(e),
    );
    final eventVisual = _calendarEventVisual(e, widget.todoById);
    final cs = Theme.of(context).colorScheme;
    final isCompleted = visual == TodoVisualState.completed;
    final isOverdue = visual == TodoVisualState.overdue;
    final habitCompleted =
        e.type == CalendarEventType.habit && _isHabitCompletedLive(context, e);
    final showStrike = isCompleted || habitCompleted;
    final accentColor = isCompleted
        ? cs.tertiary
        : isOverdue
        ? cs.error
        : eventVisual.color;
    final timeText = e.time == null
        ? null
        : I18nDateFormat.timeOfDay(
            hour: e.time!.hour,
            minute: e.time!.minute,
          );
    const titleStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.normal);
    const timeStyle = TextStyle(
      fontSize: 10,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    final measuredTitleWidth = _measureSingleLineWidth(
      context,
      title,
      titleStyle,
    );
    final measuredTimeWidth = timeText == null
        ? 0.0
        : _measureSingleLineWidth(context, timeText, timeStyle);
    final textScale = MediaQuery.textScalerOf(context).scale(12.0) / 12.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveLaneWidth =
            widget.laneWidth ?? (constraints.maxWidth + 16.9);
        final narrowLane = effectiveLaneWidth < 165.0;
        const leftChrome = 32.0;
        final minTitleBudget = math.min(
          measuredTitleWidth,
          (narrowLane ? 32.0 : 28.0) * textScale,
        );
        final timeTotalWidth = timeText == null
            ? 0.0
            : (6.0 + measuredTimeWidth);
        final conflictTotalWidth = e.hasConflict ? 18.0 : 0.0;
        final fitsTime =
            timeText != null &&
            (!constraints.maxWidth.isFinite ||
                leftChrome + minTitleBudget + timeTotalWidth <=
                    constraints.maxWidth);
        final fitsConflict =
            e.hasConflict &&
            (!narrowLane ||
                !constraints.maxWidth.isFinite ||
                leftChrome +
                        minTitleBudget +
                        (fitsTime ? timeTotalWidth : 0.0) +
                        conflictTotalWidth <=
                    constraints.maxWidth);

        return Row(
          children: [
            Container(
              width: 3,
              height: 14,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: showStrike ? 0.55 : 0.88),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: 5),
            _buildLeadingIndicatorOrToggle(
              context,
              e,
              title: title,
              visual: visual,
              eventVisual: eventVisual,
              compact: true,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                title,
                key: ValueKey('calendar-compact-title-${e.id}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                  color: showStrike
                      ? cs.onSurfaceVariant
                      : isOverdue
                      ? _readableStateForeground(
                          cs.error,
                          isDark: cs.brightness == Brightness.dark,
                        )
                      : null,
                  decoration: showStrike ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            if (fitsTime) ...[
              const SizedBox(width: 6),
              Flexible(
                fit: FlexFit.loose,
                child: Text(
                  timeText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: cs.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
            if (fitsConflict) ...[
              const SizedBox(width: 4),
              Tooltip(
                message: CalendarAgendaUiCopy.timeConflictTooltip,
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 14,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildRegularContent(
    BuildContext context,
    CalendarEvent e, {
    required String title,
    required String? subtitle,
    required bool limitedHeight,
  }) {
    final visual = _eventVisualState(
      e,
      isCompletedOverride: _isTodoCompletedLive(e),
    );
    final eventVisual = _calendarEventVisual(e, widget.todoById);
    final cs = Theme.of(context).colorScheme;
    final isCompleted = visual == TodoVisualState.completed;
    final isOverdue = visual == TodoVisualState.overdue;
    final statusColor = isCompleted
        ? cs.tertiary
        : isOverdue
        ? cs.error
        : null;
    final habitCompleted =
        e.type == CalendarEventType.habit && _isHabitCompletedLive(context, e);
    final showStrike = isCompleted || habitCompleted;
    final accentColor = statusColor ?? eventVisual.color;
    final statusLabel = isCompleted
        ? MainUiCopy.calendarStatusCompleted
        : MainUiCopy.calendarStatusOverdue;
    final badgeTotalWidth = statusColor == null
        ? 0.0
        : 6.0 +
              _measureSingleLineWidth(
                context,
                statusLabel,
                const TextStyle(fontSize: 10),
              ) +
              14.0;
    final textScale = MediaQuery.textScalerOf(context).scale(13.0) / 13.0;
    final leftFixed = 3.0 + 8.0 + (_canDrag ? 20.0 : 0.0) + 21.0 + 6.0;
    final minTitleBudget = 44.0 * textScale;

    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveLaneWidth =
            widget.laneWidth ?? (constraints.maxWidth + 20.9);
        final narrowLane = effectiveLaneWidth < 165.0;
        final conflictWidth = e.hasConflict ? 18.0 : 0.0;
        final chevronWidth = !limitedHeight && !narrowLane ? 19.0 : 0.0;
        final stackStatus =
            !limitedHeight &&
            (appSurfaceStyleOf(context) != null ||
                narrowLane ||
                (statusColor != null &&
                    constraints.maxWidth.isFinite &&
                    leftFixed +
                            minTitleBudget +
                            badgeTotalWidth +
                            conflictWidth +
                            chevronWidth >
                        constraints.maxWidth));
        final showInlineBadge =
            statusColor != null &&
            !stackStatus &&
            !narrowLane &&
            (!constraints.maxWidth.isFinite ||
                leftFixed + minTitleBudget + badgeTotalWidth <=
                    constraints.maxWidth);
        final showInlineConflict =
            e.hasConflict &&
            !stackStatus &&
            !narrowLane &&
            (!constraints.maxWidth.isFinite ||
                leftFixed +
                        minTitleBudget +
                        (showInlineBadge ? badgeTotalWidth : 0.0) +
                        conflictWidth <=
                    constraints.maxWidth);
        final showInlineChevron =
            !limitedHeight &&
            !narrowLane &&
            (!constraints.maxWidth.isFinite ||
                leftFixed +
                        minTitleBudget +
                        (showInlineBadge ? badgeTotalWidth : 0.0) +
                        (showInlineConflict ? conflictWidth : 0.0) +
                        19.0 <=
                    constraints.maxWidth);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 3,
                  height: 18,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(
                      alpha: showStrike ? 0.55 : 0.88,
                    ),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(width: 8),
                if (_canDrag) ...[
                  Icon(
                    Icons.drag_indicator,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                ],
                _buildLeadingIndicatorOrToggle(
                  context,
                  e,
                  title: title,
                  visual: visual,
                  eventVisual: eventVisual,
                  compact: false,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: limitedHeight ? (narrowLane ? 1 : 2) : null,
                    overflow: limitedHeight ? TextOverflow.ellipsis : null,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.normal,
                      color: showStrike
                          ? cs.onSurfaceVariant
                          : isOverdue
                          ? _readableStateForeground(
                              cs.error,
                              isDark: cs.brightness == Brightness.dark,
                            )
                          : null,
                      decoration: showStrike
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                ),
                if (showInlineBadge) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    fit: FlexFit.loose,
                    child: _CalendarAgendaStatusBadge(
                      label: statusLabel,
                      color: statusColor,
                    ),
                  ),
                ],
                if (showInlineConflict) ...[
                  const SizedBox(width: 2),
                  Tooltip(
                    message: CalendarAgendaUiCopy.timeConflictTooltip,
                    child: Icon(
                      Icons.warning_amber_rounded,
                      size: 16,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                if (showInlineChevron) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right,
                    size: 15,
                    color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                  ),
                ],
              ],
            ),
            if (stackStatus && (statusColor != null || e.hasConflict))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (statusColor != null)
                      _CalendarAgendaStatusBadge(
                        label: statusLabel,
                        color: statusColor,
                        useSurfaceForeground: true,
                      ),
                    if (e.hasConflict)
                      Tooltip(
                        message: CalendarAgendaUiCopy.timeConflictTooltip,
                        child: Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: cs.error,
                        ),
                      ),
                  ],
                ),
              ),
            if (subtitle != null && subtitle.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  subtitle,
                  maxLines: limitedHeight ? 1 : null,
                  overflow: limitedHeight ? TextOverflow.ellipsis : null,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.2,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            if (e.time case final eventTime? when !limitedHeight || !narrowLane)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  I18nDateFormat.timeOfDay(
                    hour: eventTime.hour,
                    minute: eventTime.minute,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.2,
                    color: cs.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _applyDrag(BuildContext context) async {
    if (_dragDy.abs() < 18) return;
    final steps = (_dragDy / 24).round().clamp(-8, 8);
    if (steps == 0) return;
    final delta = Duration(minutes: steps * 15);
    final event = widget.event;
    switch (event.type) {
      case CalendarEventType.todo:
        await _adjustTodo(context, event, delta);
      case CalendarEventType.timeEntry:
        await _adjustTimeEntry(context, event, delta);
      default:
        break;
    }
  }

  Future<void> _adjustTodo(
    BuildContext context,
    CalendarEvent event,
    Duration delta,
  ) async {
    final id = event.sourceId;
    if (id == null) return;
    final provider = context.read<TodoProvider>();
    final matches = provider.todos.where((todo) => todo.id == id);
    if (matches.isEmpty) return;
    final todo = matches.first;
    final base = todo.dueDate ?? todo.date;
    final next = _clampToDay(base.add(delta), event.date);
    final waitForReminderSync = _todoNeedsReminderSync(todo);
    try {
      final saveResult = await provider.updateTodoWithResult(
        todo.id,
        todo.copyWith(dueDate: next),
        waitForReminderSync: waitForReminderSync,
      );
      if (!context.mounted) return;
      if (!saveResult.saved) {
        _showDragFailure(context, CalendarAgendaUiCopy.dragTaskSavingBusy);
        return;
      }
      final reminderIssue = waitForReminderSync
          ? saveResult.reminderSync?.issue
          : null;
      if (reminderIssue != null) {
        _showDragFailure(
          context,
          CalendarAgendaUiCopy.dragReminderWarning(
            I18nDateFormat.time(next),
            reminderIssue,
          ),
        );
        return;
      }
      _showDragResult(context, next);
    } catch (e) {
      if (!context.mounted) return;
      _showDragFailure(context, CalendarAgendaUiCopy.dragTaskSaveFailed(e));
    }
  }

  Future<void> _adjustTimeEntry(
    BuildContext context,
    CalendarEvent event,
    Duration delta,
  ) async {
    final id = event.sourceId;
    if (id == null) return;
    final provider = context.read<TimeAuditProvider>();
    final matches = provider.entries.where((entry) => entry.id == id);
    if (matches.isEmpty) return;
    final entry = matches.first;
    final duration = entry.endAt.difference(entry.startAt);
    final next = _clampToDay(entry.startAt.add(delta), event.date);
    await provider.update(
      entry.copyWith(startAt: next, endAt: next.add(duration)),
    );
    if (!context.mounted) return;
    _showDragResult(context, next);
  }

  DateTime _clampToDay(DateTime value, DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day, 23, 45);
    if (value.isBefore(start)) return start;
    if (value.isAfter(end)) return end;
    return DateTime(day.year, day.month, day.day, value.hour, value.minute);
  }

  void _showDragResult(BuildContext context, DateTime value) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          CalendarAgendaUiCopy.dragAdjustSuccess(I18nDateFormat.time(value)),
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _showDragFailure(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  bool _todoNeedsReminderSync(TodoItem todo) {
    return todo.hasReminder ||
        todo.reminder.enabled ||
        todo.reminderPlan.enabled;
  }
}

TodoVisualState _eventVisualState(
  CalendarEvent event, {
  bool? isCompletedOverride,
}) {
  if (event.type != CalendarEventType.todo) return TodoVisualState.normal;
  if (isCompletedOverride ?? event.isCompleted) return TodoVisualState.completed;
  final dueAt = event.endDate;
  if (dueAt != null && dueAt.isBefore(DateTime.now())) {
    return TodoVisualState.overdue;
  }
  return TodoVisualState.normal;
}

class _CalendarTodoVisual {
  final IconData icon;
  final Color color;

  const _CalendarTodoVisual({required this.icon, required this.color});
}

_CalendarTodoVisual _calendarEventVisual(
  CalendarEvent event,
  Map<String, TodoItem> todoById,
) {
  if (event.type != CalendarEventType.todo || event.sourceId == null) {
    return _CalendarTodoVisual(
      icon: _fallbackEventIcon(event.type),
      color: event.color,
    );
  }
  final todo = todoById[event.sourceId];
  if (todo != null) return _calendarTodoVisual(todo);
  return _CalendarTodoVisual(
    icon: _fallbackEventIcon(event.type),
    color: event.color,
  );
}

_CalendarTodoVisual _calendarTodoVisual(TodoItem todo) {
  final target = todo.listGroupName?.trim();
  if (target != null && target.isNotEmpty) {
    for (final template in TodoListTemplates.all) {
      if (template.name == target) {
        return _CalendarTodoVisual(icon: template.icon, color: template.color);
      }
    }
  }
  return _CalendarTodoVisual(
    icon: switch (todo.quadrant) {
      EisenhowerQuadrant.urgentImportant => Icons.priority_high_outlined,
      EisenhowerQuadrant.notUrgentImportant => Icons.flag_outlined,
      EisenhowerQuadrant.urgentNotImportant => Icons.bolt_outlined,
      EisenhowerQuadrant.notUrgentNotImportant => Icons.checklist_rounded,
    },
    color: switch (todo.quadrant) {
      EisenhowerQuadrant.urgentImportant => DesignTokens.defaultError,
      EisenhowerQuadrant.notUrgentImportant => DesignTokens.todoDueSoon,
      EisenhowerQuadrant.urgentNotImportant => DesignTokens.defaultInfo,
      EisenhowerQuadrant.notUrgentNotImportant => DesignTokens.defaultTextMuted,
    },
  );
}

IconData _fallbackEventIcon(CalendarEventType t) {
  return switch (t) {
    CalendarEventType.event => Icons.event_note_outlined,
    CalendarEventType.todo => Icons.check_circle_outline,
    CalendarEventType.habit => Icons.repeat,
    CalendarEventType.pomodoro => Icons.timer,
    CalendarEventType.anniversary => Icons.celebration_outlined,
    CalendarEventType.course => Icons.class_outlined,
    CalendarEventType.diary => Icons.book_outlined,
    CalendarEventType.countdown => Icons.hourglass_bottom,
    CalendarEventType.goal => Icons.flag_circle_outlined,
    CalendarEventType.timeEntry => Icons.timelapse_outlined,
  };
}

Color _readableStateForeground(Color color, {bool isDark = false}) {
  var resolved = color;
  var iterations = 0;
  if (isDark) {
    while (resolved.computeLuminance() < 0.40 && iterations < 20) {
      resolved = Color.alphaBlend(Colors.white.withValues(alpha: 0.08), resolved);
      iterations++;
    }
  } else {
    while (resolved.computeLuminance() > 0.12 && iterations < 20) {
      resolved = Color.alphaBlend(Colors.black.withValues(alpha: 0.08), resolved);
      iterations++;
    }
  }
  return resolved;
}

class _CalendarAgendaStatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final bool useSurfaceForeground;

  const _CalendarAgendaStatusBadge({
    required this.label,
    required this.color,
    this.useSurfaceForeground = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.24), width: 0.55),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10,
            color: useSurfaceForeground
                ? Theme.of(context).colorScheme.onSurface
                : _readableStateForeground(color, isDark: isDark),
          ),
        ),
      ),
    );
  }
}

DateTime _eventStartOnDay(CalendarEvent event, DateTime day) {
  final dayStart = _dateOnly(day);
  final eventDay = _dateOnly(event.date);
  if (dayStart.isAfter(eventDay)) return dayStart;
  final time = event.time;
  if (time == null) return dayStart;
  return DateTime(day.year, day.month, day.day, time.hour, time.minute);
}

DateTime _eventEndOnDay(CalendarEvent event, DateTime day) {
  final start = _eventStartOnDay(event, day);
  final dayEnd = _dateOnly(day).add(const Duration(days: 1));
  final endDate = event.endDate;
  if (endDate == null || !endDate.isAfter(start)) {
    final fallback = start.add(const Duration(hours: 1));
    return fallback.isAfter(dayEnd) ? dayEnd : fallback;
  }
  final end = DateTime(
    endDate.year,
    endDate.month,
    endDate.day,
    endDate.hour,
    endDate.minute,
  );
  if (end.isAfter(dayEnd)) return dayEnd;
  if (end.isBefore(start)) {
    final fallback = start.add(const Duration(hours: 1));
    return fallback.isAfter(dayEnd) ? dayEnd : fallback;
  }
  return end;
}

int _minutesFromDayStart(DateTime value) => value.hour * 60 + value.minute;

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

class _DiaryQuickEntry extends StatelessWidget {
  final DateTime date;
  final DiaryEntry? entry;
  const _DiaryQuickEntry({required this.date, required this.entry});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasEntry = entry != null;
    return Semantics(
      button: true,
      child: AppSurfaceCard(
        padding: const EdgeInsets.all(12),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DiaryEditScreen(entry: entry, initialDate: date),
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 24),
          child: Row(
            children: [
              Icon(
                hasEntry ? Icons.book : Icons.edit_note,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasEntry
                      ? entry!.title
                      : CalendarAgendaUiCopy.emptyDiaryPrompt,
                  softWrap: true,
                  style: TextStyle(
                    fontSize: 13,
                    color: hasEntry ? cs.onSurface : cs.onSurfaceVariant,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ),
              if (hasEntry && entry!.mood != null)
                Text(entry!.mood!.emoji, style: const TextStyle(fontSize: 16)),
              Icon(Icons.chevron_right, size: 16, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnniversaryTile extends StatelessWidget {
  final String title;
  final Color color;
  final String? subtitle;

  const _AnniversaryTile({
    required this.title,
    required this.color,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AppSurfaceCard(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Icon(Icons.celebration_outlined, color: color, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.normal,
                    fontSize: 13,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
