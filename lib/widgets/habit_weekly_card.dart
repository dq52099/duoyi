import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/design_tokens.dart';
import '../core/habit_icons.dart';
import '../core/i18n.dart';
import '../core/i18n_date_format.dart';
import '../core/main_ui_copy.dart';
import '../models/habit.dart';
import '../providers/habit_provider.dart';
import '../providers/theme_provider.dart';
import '../services/account_local_data_cleaner.dart';
import 'surface_components.dart';

DateTime _habitDateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool _habitExistsOnDate(Habit h, DateTime date) {
  final day = _habitDateOnly(date);
  final start = _habitDateOnly(h.startDate ?? h.createdAt);
  return !day.isBefore(start);
}

typedef _HabitWeekDay = ({
  DateTime date,
  double progress,
  bool scheduled,
  bool allCompleted,
});

typedef _HabitWeekSummary = ({
  List<_HabitWeekDay> days,
  double? average,
  int activeToday,
  int completedToday,
});

class HabitWeeklyCard extends StatefulWidget {
  static const _weekdayLabels = ['一', '二', '三', '四', '五', '六', '日'];

  final Widget? todayProgressFooter;

  const HabitWeeklyCard({super.key, this.todayProgressFooter});

  @override
  State<HabitWeeklyCard> createState() => _HabitWeeklyCardState();
}

class _HabitWeeklyCardState extends State<HabitWeeklyCard> {
  (HabitProvider, int, int)? _summaryKey;
  late _HabitWeekSummary _summary;

  _HabitWeekSummary _summaryFor(HabitProvider provider, DateTime today) {
    final key = (provider, provider.revision, today.millisecondsSinceEpoch);
    if (_summaryKey == key) return _summary;

    final habits = provider.habits;
    final progress = provider.currentWeekProgress();
    final todayIndex = today.weekday - 1;
    var activeToday = 0;
    var completedToday = 0;
    var scheduledDays = 0;
    var total = 0.0;
    final days = List<_HabitWeekDay>.generate(7, (i) {
      final date = DateTime(
        today.year,
        today.month,
        today.day - todayIndex + i,
      );
      final isToday = i == todayIndex;
      var scheduled = false;
      var allCompleted = true;
      for (final habit in habits) {
        if (!habit.activeForDate(date)) continue;
        // Today's status follows the check-in list. The week also excludes
        // dates before a habit was created when it has no explicit start.
        final exists = _habitExistsOnDate(habit, date);
        if (!isToday && !exists) continue;
        final completed = habit.isCompletedForDate(date);
        if (isToday) {
          activeToday++;
          if (completed) completedToday++;
        }
        if (!exists) continue;
        scheduled = true;
        if (!completed) {
          allCompleted = false;
          if (!isToday) break;
        }
      }
      if (scheduled && i <= todayIndex) {
        scheduledDays++;
        total += progress[i];
      }
      return (
        date: date,
        progress: progress[i],
        scheduled: scheduled,
        allCompleted: scheduled && allCompleted,
      );
    }, growable: false);
    _summary = (
      days: days,
      average: scheduledDays == 0 ? null : total / scheduledDays,
      activeToday: activeToday,
      completedToday: completedToday,
    );
    _summaryKey = key;
    return _summary;
  }

  void _showDayDetail(BuildContext context, DateTime date) {
    final habitProvider = context.read<HabitProvider>();
    showAppModalSheet<void>(
      context: context,
      builder: (sheetContext) => ChangeNotifierProvider<HabitProvider>.value(
        value: habitProvider,
        child: _HabitWeeklyDayDetailSheet(date: date),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<HabitProvider>();
    final s = context.watch<ThemeProvider>().brand.strings;
    final isNarrow = MediaQuery.sizeOf(context).width < 350;
    final today = _habitDateOnly(DateTime.now());
    final todayDOW = today.weekday - 1;
    final summary = _summaryFor(provider, today);
    final weekAverage = summary.average ?? 0.0;
    final activeToday = summary.activeToday;
    final completedToday = summary.completedToday;
    final labels = [
      I18n.tr('habit.weekday.1'),
      I18n.tr('habit.weekday.2'),
      I18n.tr('habit.weekday.3'),
      I18n.tr('habit.weekday.4'),
      I18n.tr('habit.weekday.5'),
      I18n.tr('habit.weekday.6'),
      I18n.tr('habit.weekday.7'),
    ];
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = cs.primary;
    final trackColor = Color.alphaBlend(
      cs.onSurface.withValues(alpha: isDark ? 0.20 : 0.09),
      cs.surface,
    );
    final weekPercent = (weekAverage * 100).round();
    final todayStatusText = provider.habits.isEmpty
        ? MainUiCopy.habitNoHabits
        : (activeToday == 0
              ? MainUiCopy.habitNoScheduleToday
              : (completedToday == activeToday
                    ? "${MainUiCopy.habitAllCompletedToday} ($completedToday/$activeToday)"
                    : "${I18n.tr('habit.weekly.today_prefix')}$completedToday/$activeToday${I18n.tr('habit.weekly.today_suffix')}"));

    return Container(
      key: const ValueKey('habit_weekly_overview_card'),
      margin: EdgeInsets.symmetric(horizontal: isNarrow ? 10 : 16, vertical: 6),
      padding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 8 : 14,
        vertical: isNarrow ? 6 : 9,
      ),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: appCardBorder(context),
        boxShadow: isDark ? const [] : DesignTokens.shadowXs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                key: const ValueKey('habit_weekly_overview_icon_box'),
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: isDark ? 0.18 : 0.11),
                  borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
                  border: Border.all(
                    color: primaryColor.withValues(alpha: 0.12),
                    width: 0.5,
                  ),
                ),
                child: Icon(
                  Icons.calendar_view_week_rounded,
                  size: 18,
                  color: primaryColor,
                ),
              ),
              SizedBox(width: isNarrow ? 8 : 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.habitWeekOverview,
                      style: appSecondaryRouteTitleTextStyle(context).copyWith(
                        fontSize: isNarrow ? 13 : 14.5,
                        fontWeight: isNarrow
                            ? DesignTokens.fontWeightRegular
                            : DesignTokens.fontWeightMedium,
                        height: isNarrow ? 1.12 : 1.25,
                      ),
                    ),
                    if (widget.todayProgressFooter == null) ...[
                      const SizedBox(height: 3),
                      Text(
                        todayStatusText,
                        style: appSecondaryControlLabelStyle(context).copyWith(
                          fontSize: isNarrow ? DesignTokens.fontSizeCaption : 12,
                          color: cs.onSurface.withValues(alpha: 0.58),
                          height: isNarrow ? 1.12 : 1.25,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: cs.surface.withValues(alpha: isDark ? 0.26 : 0.72),
                  borderRadius: BorderRadius.circular(13),
                  border: appControlBorder(context),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      summary.average == null ? '—' : '$weekPercent%',
                      key: const ValueKey('habit_weekly_overview_percent'),
                      style: TextStyle(
                        color: primaryColor,
                        fontSize: 15,
                        height: 1.0,
                        fontWeight: DesignTokens.fontWeightRegular,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      I18n.tr('habit.weekly.progress'),
                      style: appSecondaryControlLabelStyle(context).copyWith(
                        fontSize: 10,
                        color: cs.onSurface.withValues(alpha: 0.62),
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              key: const ValueKey('habit_weekly_overview_progress_bar'),
              value: weekAverage.clamp(0.0, 1.0).toDouble(),
              minHeight: 5,
              backgroundColor: cs.surfaceContainerHighest.withValues(
                alpha: isDark ? 0.20 : 0.42,
              ),
              color: primaryColor,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(7, (i) {
              final day = summary.days[i];
              final val = day.progress;
              final isToday = i == todayDOW;
              final isFuture = i > todayDOW;
              final dayDate = day.date;
              final hasNoHabits = !day.scheduled;
              final allCompletedOnDay = day.allCompleted;
              final ringColor = val >= 1.0 || allCompletedOnDay
                  ? DesignTokens.defaultSuccess
                  : cs.primary;
              final textColor = appReadableForeground(cs.surface, cs.onSurface);
              final ringProgress = hasNoHabits || isFuture
                  ? 0.0
                  : allCompletedOnDay ? 1.0 : val.clamp(0.0, 1.0).toDouble();

              final weekdayKey = switch (i) {
                0 => 'mon',
                1 => 'tue',
                2 => 'wed',
                3 => 'thu',
                4 => 'fri',
                5 => 'sat',
                _ => 'sun',
              };
              final weekdayName = I18n.tr('weekday.$weekdayKey');
              final dateSemantics = I18nDateFormat.monthDay(dayDate);

              final String tooltipMessage;
              final String semanticsLabel;
              final String dayValueText;

              if (hasNoHabits) {
                dayValueText = '—';
                final status = isToday
                    ? (MainUiCopy.isEn ? 'Today, no schedule' : '今天未安排')
                    : MainUiCopy.habitNotScheduled;
                tooltipMessage = '$weekdayName ($status)';
                semanticsLabel = MainUiCopy.isEn
                    ? '$dateSemantics $weekdayName, $status'
                    : '$dateSemantics $weekdayName，$status';
              } else if (isFuture) {
                dayValueText = '-';
                tooltipMessage = '$weekdayName (${MainUiCopy.habitUpcoming})';
                semanticsLabel = MainUiCopy.isEn
                    ? '$dateSemantics $weekdayName, ${MainUiCopy.habitUpcoming}'
                    : '$dateSemantics $weekdayName，${MainUiCopy.habitUpcoming}';
              } else if (allCompletedOnDay || val >= 1.0) {
                dayValueText = '100%';
                final todaySuffix = isToday
                    ? (MainUiCopy.isEn ? ' (Today)' : '（今天）')
                    : '';
                tooltipMessage =
                    '$weekdayName 100% (${MainUiCopy.habitCompleted})$todaySuffix';
                semanticsLabel = MainUiCopy.isEn
                    ? '$dateSemantics $weekdayName, 100% ${MainUiCopy.habitCompleted.toLowerCase()}${isToday ? ", today" : ""}'
                    : '$dateSemantics $weekdayName，${MainUiCopy.habitCompleted} 100%${isToday ? "，今天" : ""}';
              } else {
                dayValueText = '${(val * 100).round()}%';
                final todaySuffix = isToday
                    ? (MainUiCopy.isEn ? ' (Today)' : '（今天）')
                    : '';
                tooltipMessage =
                    '$weekdayName ${(val * 100).round()}%$todaySuffix';
                semanticsLabel = MainUiCopy.isEn
                    ? '$dateSemantics $weekdayName, ${(val * 100).round()}% done${isToday ? ", today" : ""}'
                    : '$dateSemantics $weekdayName，完成率 ${(val * 100).round()}%${isToday ? "，今天" : ""}';
              }

              return Tooltip(
                message: tooltipMessage,
                child: Semantics(
                  button: true,
                  enabled: !isFuture,
                  label: semanticsLabel,
                  hint: isFuture
                      ? null
                      : (MainUiCopy.isEn
                            ? 'Tap to view habit details'
                            : '点击查看习惯明细'),
                  child: InkResponse(
                    containedInkWell: true,
                    highlightShape: BoxShape.rectangle,
                    borderRadius: BorderRadius.circular(13),
                    onTap: isFuture
                        ? null
                        : () => _showDayDetail(context, dayDate),
                    child: Container(
                      width: 30,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      decoration: BoxDecoration(
                        color: isToday
                            ? primaryColor.withValues(
                                alpha: isDark ? 0.13 : 0.08,
                              )
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              labels[i],
                              style: TextStyle(
                                fontSize: DesignTokens.fontSizeCaption,
                                fontWeight: DesignTokens.fontWeightRegular,
                                color: isToday
                                    ? primaryColor
                                    : cs.onSurface.withValues(alpha: 0.56),
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Container(
                            key: ValueKey('habit_weekly_overview_day_$i'),
                            width: 25,
                            height: 25,
                            decoration: BoxDecoration(
                              color: cs.surface,
                              shape: BoxShape.circle,
                            ),
                            child: CustomPaint(
                              painter: _WeeklyProgressRing(
                                progress: ringProgress,
                                track: trackColor,
                                color: ringColor,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(4.5),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    dayValueText,
                                    style: TextStyle(
                                      fontSize: 7.5,
                                      height: 1.0,
                                      color: textColor,
                                      fontWeight:
                                          DesignTokens.fontWeightRegular,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: !hasNoHabits && !isFuture &&
                                      (isToday || val > 0 || allCompletedOnDay)
                                  ? ringColor : Colors.transparent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          if (widget.todayProgressFooter != null) ...[
            Divider(
              height: 16,
              thickness: 0.5,
              color: isDark ? cs.outlineVariant : const Color(0xFFECEEF2),
            ),
            widget.todayProgressFooter!,
          ],
        ],
      ),
    );
  }
}

class _WeeklyProgressRing extends CustomPainter {
  final double progress;
  final Color track;
  final Color color;

  const _WeeklyProgressRing({
    required this.progress,
    required this.track,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 1.5;
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawOval(rect, paint);
    if (progress > 0) {
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false,
          paint..color = color);
    }
  }

  @override
  bool shouldRepaint(_WeeklyProgressRing oldDelegate) =>
      progress != oldDelegate.progress ||
      track != oldDelegate.track || color != oldDelegate.color;
}

class _HabitWeeklyDayDetailSheet extends StatefulWidget {
  final DateTime date;

  const _HabitWeeklyDayDetailSheet({required this.date});

  @override
  State<_HabitWeeklyDayDetailSheet> createState() =>
      _HabitWeeklyDayDetailSheetState();
}

class _HabitWeeklyDayDetailSheetState
    extends State<_HabitWeeklyDayDetailSheet> {
  late final int _initialGeneration;
  ModalRoute<dynamic>? _ownRoute;
  NavigatorState? _navigator;
  bool _invalidated = false;

  @override
  void initState() {
    super.initState();
    _initialGeneration = AccountLocalDataCleaner.accountDataGeneration;
    AccountLocalDataCleaner.accountDataGenerationListenable.addListener(
      _onAccountDataGenerationChanged,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ownRoute = ModalRoute.of(context);
    _navigator = Navigator.of(context);
  }

  @override
  void dispose() {
    AccountLocalDataCleaner.accountDataGenerationListenable.removeListener(
      _onAccountDataGenerationChanged,
    );
    super.dispose();
  }

  void _onAccountDataGenerationChanged() {
    _invalidateAndClose();
  }

  void _invalidateAndClose() {
    if (_invalidated) return;
    _invalidated = true;
    if (mounted) {
      setState(() {});
    }
    final route = _ownRoute;
    final nav = _navigator;
    if (route != null && nav != null && route.isActive) {
      if (route.isCurrent) {
        nav.pop();
      } else {
        nav.removeRoute(route);
      }
    }
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool _habitExistsOnDate(Habit h, DateTime date) {
    final day = _dateOnly(date);
    final start = _dateOnly(h.startDate ?? h.createdAt);
    return !day.isBefore(start);
  }

  @override
  Widget build(BuildContext context) {
    if (_invalidated ||
        !AccountLocalDataCleaner.isCurrentAccountDataGeneration(
          _initialGeneration,
        )) {
      if (!_invalidated) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _invalidateAndClose();
        });
      }
      return const SizedBox.shrink();
    }

    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final date = widget.date;
    final weekdayLabel = HabitWeeklyCard._weekdayLabels[date.weekday - 1];
    final dateTitle = MainUiCopy.isEn
        ? '${I18nDateFormat.monthDay(date)} · ${I18n.tr("weekday.${switch (date.weekday) {
            1 => "mon",
            2 => "tue",
            3 => "wed",
            4 => "thu",
            5 => "fri",
            6 => "sat",
            _ => "sun",
          }}")}'
        : '${date.month}月${date.day}日 周$weekdayLabel';

    return Consumer<HabitProvider>(
      builder: (context, provider, child) {
        if (_invalidated ||
            !AccountLocalDataCleaner.isCurrentAccountDataGeneration(
              _initialGeneration,
            )) {
          return const SizedBox.shrink();
        }

        final activeHabits = provider.habits
            .where((h) => _habitExistsOnDate(h, date) && h.activeForDate(date))
            .toList();
        final completedCount = activeHabits
            .where((h) => h.isCompletedForDate(date))
            .length;
        final subtitle = activeHabits.isEmpty
            ? null
            : (MainUiCopy.isEn
                  ? 'Done $completedCount/${activeHabits.length}'
                  : '达标 $completedCount/${activeHabits.length}');

        return AppModalSheet(
          title: dateTitle,
          subtitle: subtitle,
          maxWidth: 520,
          child: activeHabits.isEmpty
              ? AppSurfaceCard(
                  key: const ValueKey('habit_weekly_day_detail_empty'),
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 20,
                  ),
                  borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
                  child: Center(
                    child: Text(
                      MainUiCopy.habitEmptyDayDetail,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: DesignTokens.fontWeightRegular,
                        color: cs.onSurface.withValues(alpha: 0.58),
                      ),
                    ),
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final habit in activeHabits)
                      _buildHabitItem(context, habit, isDark, cs),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildHabitItem(
    BuildContext context,
    Habit habit,
    bool isDark,
    ColorScheme cs,
  ) {
    final date = widget.date;
    final isCompleted = habit.isCompletedForDate(date);
    final progress = habit.progressForDate(date);
    final countText = habit.formatCountForDate(date);
    final habitColor = Color(habit.colorValue);

    return AppSurfaceCard(
      key: ValueKey('habit_day_detail_${habit.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: habitColor.withValues(alpha: isDark ? 0.22 : 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  habitDisplayIconFor(habit),
                  size: 16,
                  color: habitColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  habit.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: DesignTokens.fontWeightRegular,
                    color: cs.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Builder(
                builder: (context) {
                  final completedColor = isDark
                      ? DesignTokens.todoCompletedDark
                      : DesignTokens.defaultSuccess;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isCompleted
                          ? completedColor.withValues(
                              alpha: isDark ? 0.22 : 0.12,
                            )
                          : cs.surfaceContainerHighest.withValues(
                              alpha: isDark ? 0.25 : 0.45,
                            ),
                      borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
                    ),
                    child: Text(
                      isCompleted
                          ? MainUiCopy.habitDone
                          : MainUiCopy.habitNotDone,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: DesignTokens.fontWeightRegular,
                        color: isCompleted
                            ? completedColor
                            : cs.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0).toDouble(),
                    minHeight: 4,
                    backgroundColor: cs.surfaceContainerHighest.withValues(
                      alpha: isDark ? 0.20 : 0.42,
                    ),
                    color: isCompleted
                        ? (isDark
                              ? DesignTokens.todoCompletedDark
                              : DesignTokens.defaultSuccess)
                        : habitColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                countText,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: DesignTokens.fontWeightRegular,
                  color: cs.onSurface.withValues(alpha: 0.7),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
