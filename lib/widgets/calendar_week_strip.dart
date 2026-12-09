import 'app_date_format.dart';
import 'package:flutter/material.dart';
import '../core/calendar_date_navigation.dart';
import '../core/calendar_ui_copy.dart';
import '../core/completion_visibility_policy.dart';
import '../core/design_tokens.dart';
import '../core/i18n.dart';
import '../core/i18n_date_format.dart';
import '../core/main_ui_copy.dart';
import '../models/calendar_event.dart';
import '../providers/calendar_provider.dart';
import '../core/calendar_event_display_text.dart';
import 'calendar_event_sheet.dart';
import 'surface_components.dart';

class _WeekEventsCache {
  String signature = '';
  List<_WeekDayEvents> weekEvents = const <_WeekDayEvents>[];
}

class CalendarWeekStrip extends StatelessWidget {
  static final Expando<_WeekEventsCache> _weekEventsCache =
      Expando<_WeekEventsCache>('calendar_week_strip_events');

  final DateTime selectedDay;
  final Map<String, List<CalendarEventType>> dateEventTypes;
  final CalendarProvider calendarProvider;
  final void Function(DateTime) onDaySelected;
  final Set<CalendarEventType>? activeTypes;
  final String? projectKey;
  final String? workspaceId;
  final bool? hasActiveFilters;
  final int firstDayOfWeek;

  const CalendarWeekStrip({
    super.key,
    required this.selectedDay,
    required this.dateEventTypes,
    required this.calendarProvider,
    required this.onDaySelected,
    this.activeTypes,
    this.projectKey,
    this.workspaceId,
    this.hasActiveFilters,
    this.firstDayOfWeek = DateTime.monday,
  });

  List<_WeekDayEvents> _resolveWeekEvents(List<DateTime?> days) {
    if (calendarProvider.runtimeType == CalendarProvider) {
      final firstDay = days.whereType<DateTime>().firstOrNull;
      final typesKey = activeTypes == null
          ? '*'
          : (activeTypes!.map((t) => t.index).toList()..sort()).join(',');
      final sig =
          '${calendarProvider.cacheEpoch}|${firstDay?.year}-${firstDay?.month}-${firstDay?.day}|$typesKey|${projectKey ?? ''}|${workspaceId ?? ''}';
      final cache =
          _weekEventsCache[calendarProvider] ??
          (_weekEventsCache[calendarProvider] = _WeekEventsCache());
      if (cache.signature == sig) {
        return cache.weekEvents;
      }
      final grouped = List<_WeekDayEvents>.unmodifiable([
        for (final d in days.whereType<DateTime>())
          _WeekDayEvents(
            date: d,
            events: List<CalendarEvent>.unmodifiable(
              calendarProvider.getEventsForDate(
                d,
                activeTypes: activeTypes,
                projectKey: projectKey,
                workspaceId: workspaceId,
              )..sort(_compareEvents),
            ),
          ),
      ]);
      cache.signature = sig;
      cache.weekEvents = grouped;
      return grouped;
    }
    return [
      for (final d in days.whereType<DateTime>())
        _WeekDayEvents(
          date: d,
          events: calendarProvider.getEventsForDate(
            d,
            activeTypes: activeTypes,
            projectKey: projectKey,
            workspaceId: workspaceId,
          )..sort(_compareEvents),
        ),
    ];
  }

  static Color _colorFor(CalendarEventType t, ColorScheme cs) {
    final isDark = cs.brightness == Brightness.dark;
    switch (t) {
      case CalendarEventType.event:
        return const Color(0xFF5B6EE1);
      case CalendarEventType.todo:
        return cs.primary;
      case CalendarEventType.habit:
        return cs.tertiary;
      case CalendarEventType.pomodoro:
        return isDark ? DesignTokens.todoOverdueDark : DesignTokens.defaultError;
      case CalendarEventType.anniversary:
        return const Color(0xFFE91E63);
      case CalendarEventType.course:
        return const Color(0xFF42A5F5);
      case CalendarEventType.diary:
        return const Color(0xFF26A69A);
      case CalendarEventType.countdown:
        return isDark
            ? DesignTokens.todoDueSoonDark
            : DesignTokens.defaultWarning;
      case CalendarEventType.goal:
        return const Color(0xFFFFA726);
      case CalendarEventType.timeEntry:
        return const Color(0xFF78909C);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final days = CalendarDateNavigation.weekDays(
      selectedDay,
      firstDayOfWeek: firstDayOfWeek,
    );
    final weekdayOrder = CalendarDateNavigation.orderedWeekdays(firstDayOfWeek);
    final labels = [
      I18n.tr('weekday.mon'),
      I18n.tr('weekday.tue'),
      I18n.tr('weekday.wed'),
      I18n.tr('weekday.thu'),
      I18n.tr('weekday.fri'),
      I18n.tr('weekday.sat'),
      I18n.tr('weekday.sun'),
    ];
    final today = DateTime.now();
    final weekEvents = _resolveWeekEvents(days);

    final textScaler = MediaQuery.textScalerOf(context);
    final scale = textScaler.scale(14) / 14;
    final double tileWidth;
    final double tileHeight;
    if (scale <= 1.05) {
      tileWidth = 48.0;
      tileHeight = 64.0;
    } else {
      final weekdayLabelHeight = textScaler.scale(12) * 1.3;
      final dayNumHeight = textScaler.scale(16) * 1.3;
      const dotsHeight = 7.0;
      tileHeight = (weekdayLabelHeight + dayNumHeight + dotsHeight + 18.0)
          .clamp(64.0, 115.0);
      final weekdayLabelWidth = textScaler.scale(12) * 3.2;
      final dayNumWidth = textScaler.scale(16) * 2.2;
      final contentWidth =
          weekdayLabelWidth > dayNumWidth ? weekdayLabelWidth : dayNumWidth;
      tileWidth = (contentWidth + 16.0).clamp(48.0, 96.0);
    }

    final selectedBackground = Color.alphaBlend(
      cs.primary.withValues(
        alpha: Theme.of(context).brightness == Brightness.dark ? 0.20 : 0.13,
      ),
      cs.surface,
    );
    final selectedForeground = cs.onSurface;
    final todayForeground = appReadableForeground(cs.primary, Colors.white);
    final todayBadgeSize = textScaler.scale(16) * 1.7;
    final tileRadius = BorderRadius.circular(10);
    final selectedTileDecoration = BoxDecoration(
      color: selectedBackground,
      borderRadius: tileRadius,
      border: Border.all(
        color: cs.primary.withValues(alpha: 0.26),
        width: 0.45,
      ),
    );
    final todayTileDecoration = BoxDecoration(
      color: cs.primary,
      shape: BoxShape.circle,
    );
    final selectedDayLabelStyle = TextStyle(
      fontSize: 12,
      color: selectedForeground.withValues(alpha: 0.70),
    );
    final defaultDayLabelStyle = TextStyle(
      fontSize: 12,
      color: cs.onSurfaceVariant,
    );
    final selectedDayNumStyle = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.normal,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: selectedForeground,
    );
    const defaultDayNumStyle = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.normal,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    const emptyDayTypes = <CalendarEventType>[];

    final stripCard = RepaintBoundary(
      child: AppSurfaceCard(
        key: const ValueKey('calendar_week_strip_skin_card'),
        margin: const EdgeInsets.fromLTRB(8, 8, 8, 6),
        padding: const EdgeInsets.symmetric(vertical: 6),
        borderRadius: BorderRadius.circular(12),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: days.asMap().entries.map((slot) {
              final d = slot.value;
              if (d == null) {
                return Semantics(
                  key: ValueKey('calendar_week_unavailable_${slot.key}'),
                  label:
                      '${labels[weekdayOrder[slot.key] - 1]}, ${CalendarUiCopy.unavailable}',
                  enabled: false,
                  button: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: SizedBox(width: tileWidth, height: tileHeight),
                  ),
                );
              }
              final key =
                  '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
              final types = dateEventTypes[key] ?? emptyDayTypes;
              final isSelected =
                  d.year == selectedDay.year &&
                  d.month == selectedDay.month &&
                  d.day == selectedDay.day;
              final isToday =
                  d.year == today.year &&
                  d.month == today.month &&
                  d.day == today.day;

              final semanticLabel = _weekDaySemanticLabel(
                d,
                pattern: AppDateFormat.patternOf(context),
                weekdayLabel: labels[d.weekday - 1],
                isToday: isToday,
                isSelected: isSelected,
                eventTypeCount: types.length,
              );

              return Semantics(
                button: true,
                selected: isSelected,
                label: semanticLabel,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: SizedBox(
                    width: tileWidth,
                    height: tileHeight,
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: tileRadius,
                      child: InkWell(
                        borderRadius: tileRadius,
                        onTap: () => onDaySelected(d),
                        child: Ink(
                          decoration: isSelected
                              ? selectedTileDecoration
                              : null,
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  labels[d.weekday - 1],
                                  maxLines: 1,
                                  style: isSelected
                                      ? selectedDayLabelStyle
                                      : defaultDayLabelStyle,
                                ),
                                Container(
                                  width: isToday ? todayBadgeSize : null,
                                  height: isToday ? todayBadgeSize : null,
                                  alignment: isToday ? Alignment.center : null,
                                  decoration: isToday
                                      ? todayTileDecoration
                                      : null,
                                  child: Text(
                                    '${d.day}',
                                    maxLines: 1,
                                    style: isToday
                                        ? defaultDayNumStyle.copyWith(
                                            color: todayForeground,
                                          )
                                        : (isSelected
                                              ? selectedDayNumStyle
                                              : defaultDayNumStyle),
                                  ),
                                ),
                                if (types.isNotEmpty)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: types
                                        .take(3)
                                        .map(
                                          (t) => Container(
                                            width: 5,
                                            height: 5,
                                            margin: const EdgeInsets.only(
                                              right: 1,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _colorFor(t, cs),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );

    final agenda = RepaintBoundary(
      child: _WeekAgendaList(
        days: weekEvents,
        onDaySelected: onDaySelected,
        hasActiveFilters:
            hasActiveFilters ?? (activeTypes != null || projectKey != null),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        const verticalChrome = 26.0;
        final stripHeight = tileHeight + verticalChrome;
        final minAgendaHeight =
            (textScaler.scale(120.0) + 20.0).clamp(120.0, 200.0);
        final canFitAtOnce = constraints.hasBoundedHeight &&
            constraints.maxHeight >= (stripHeight + minAgendaHeight);

        if (canFitAtOnce) {
          return Column(
            children: [
              stripCard,
              Expanded(child: agenda),
            ],
          );
        }

        final agendaHeight =
            (textScaler.scale(130.0) + 120.0).clamp(240.0, 420.0);
        return SingleChildScrollView(
          primary: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              stripCard,
              SizedBox(
                height: agendaHeight,
                child: agenda,
              ),
            ],
          ),
        );
      },
    );
  }

  static int _compareEvents(CalendarEvent a, CalendarEvent b) {
    final aMinutes = (a.time?.hour ?? 0) * 60 + (a.time?.minute ?? 0);
    final bMinutes = (b.time?.hour ?? 0) * 60 + (b.time?.minute ?? 0);
    final time = aMinutes.compareTo(bMinutes);
    if (time != 0) return time;
    return a.title.compareTo(b.title);
  }

  String _weekDaySemanticLabel(
    DateTime date, {
    required String weekdayLabel,
    required bool isToday,
    required bool isSelected,
    required int eventTypeCount,
    String? pattern,
  }) {
    if (MainUiCopy.isEn) {
      final parts = <String>[
        I18nDateFormat.date(date, pattern: pattern),
        weekdayLabel,
        if (isToday) MainUiCopy.calendarBackToToday,
        if (isSelected) 'Selected',
        eventTypeCount > 0
            ? '$eventTypeCount event type${eventTypeCount > 1 ? "s" : ""}'
            : MainUiCopy.calendarNoEventsDay,
      ];
      return parts.join(', ');
    }
    final parts = <String>[
      I18nDateFormat.date(date, pattern: pattern),
      weekdayLabel,
      if (isToday) MainUiCopy.calendarBackToToday,
      if (isSelected) '已选中',
      eventTypeCount > 0
          ? '$eventTypeCount 类事项'
          : MainUiCopy.calendarNoEventsDay,
    ];
    return parts.join('，');
  }
}

class _WeekDayEvents {
  final DateTime date;
  final List<CalendarEvent> events;

  const _WeekDayEvents({required this.date, required this.events});
}

class _WeekAgendaList extends StatelessWidget {
  final List<_WeekDayEvents> days;
  final void Function(DateTime) onDaySelected;
  final bool hasActiveFilters;

  const _WeekAgendaList({
    required this.days,
    required this.onDaySelected,
    required this.hasActiveFilters,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final visibleDays = days.where((day) => day.events.isNotEmpty).toList();
    if (visibleDays.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasActiveFilters
                    ? Icons.filter_alt_off_outlined
                    : Icons.event_note_outlined,
                size: 40,
                color: cs.outlineVariant.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 12),
              Text(
                hasActiveFilters
                    ? MainUiCopy.calendarNoEventsWeekFilter
                    : MainUiCopy.calendarNoEventsWeek,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
              ),
              if (hasActiveFilters) ...[
                const SizedBox(height: 6),
                Text(
                  MainUiCopy.calendarEmptyFilterHint,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Scrollbar(
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
        itemCount: visibleDays.length,
        itemBuilder: (context, index) {
          final day = visibleDays[index];
          return RepaintBoundary(
            child: _WeekDaySection(day: day, onDaySelected: onDaySelected),
          );
        },
      ),
    );
  }
}

class _WeekDaySection extends StatelessWidget {
  final _WeekDayEvents day;
  final void Function(DateTime) onDaySelected;

  const _WeekDaySection({required this.day, required this.onDaySelected});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final weekdayKey = switch (day.date.weekday) {
      1 => 'mon',
      2 => 'tue',
      3 => 'wed',
      4 => 'thu',
      5 => 'fri',
      6 => 'sat',
      _ => 'sun',
    };
    final label = I18n.tr('weekday.$weekdayKey');
    final countSuffix = MainUiCopy.isEn ? 'items' : '项';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => onDaySelected(day.date),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Text(
                    '$label ${day.date.month}/${day.date.day}',
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${day.events.length} $countSuffix',
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          for (final event in day.events) _WeekEventTile(event: event),
        ],
      ),
    );
  }
}

class _WeekEventTile extends StatelessWidget {
  final CalendarEvent event;

  const _WeekEventTile({required this.event});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final visual = _weekEventVisualState(event);
    final isCompleted = visual == TodoVisualState.completed;
    final isOverdue = visual == TodoVisualState.overdue;
    final statusColor = isCompleted
        ? cs.tertiary
        : isOverdue
        ? cs.error
        : null;
    final time = event.time == null
        ? null
        : I18nDateFormat.timeOfDay(
            hour: event.time!.hour,
            minute: event.time!.minute,
          );
    final title = CalendarEventDisplayText.resolveTitle(event);
    final subtitle = CalendarEventDisplayText.resolveSubtitle(event);
    final detail = switch ((time, subtitle)) {
      (final t?, final s?) when s.isNotEmpty => '$t · $s',
      (final t?, _) => t,
      (_, final s?) when s.isNotEmpty => s,
      _ => null,
    };
    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => showCalendarEventSheet(context, event),
          child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: statusColor == null
                ? cs.surface
                : Color.alphaBlend(
                    statusColor.withValues(alpha: 0.07),
                    cs.surface,
                  ),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: event.hasConflict
                  ? cs.error.withValues(alpha: 0.35)
                  : statusColor != null
                  ? statusColor.withValues(alpha: 0.24)
                  : cs.outlineVariant.withValues(alpha: 0.12),
              width: event.hasConflict ? 0.6 : 0.45,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 34,
                decoration: BoxDecoration(
                  color: (statusColor ?? event.color).withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.normal,
                        decoration: isCompleted
                            ? TextDecoration.lineThrough
                            : null,
                        color: isCompleted
                            ? cs.onSurfaceVariant
                            : isOverdue
                            ? cs.error
                            : cs.onSurface,
                      ),
                    ),
                    if (statusColor != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: _WeekEventStatusBadge(
                          label: isCompleted
                              ? MainUiCopy.calendarStatusCompleted
                              : MainUiCopy.calendarStatusOverdue,
                          color: statusColor,
                        ),
                      ),
                    if (detail != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, size: 16, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

TodoVisualState _weekEventVisualState(CalendarEvent event) {
  if (event.isCompleted) return TodoVisualState.completed;
  final dueAt = event.endDate;
  if (event.type == CalendarEventType.todo &&
      dueAt != null &&
      dueAt.isBefore(DateTime.now())) {
    return TodoVisualState.overdue;
  }
  return TodoVisualState.normal;
}

class _WeekEventStatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _WeekEventStatusBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.24), width: 0.55),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(label, style: TextStyle(fontSize: 10, color: color)),
      ),
    );
  }
}
