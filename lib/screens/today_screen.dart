import '../widgets/app_date_format.dart';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/almanac_locale_format.dart';
import '../core/almanac_ui_copy.dart';
import '../core/app_brand.dart';
import '../core/completion_visibility_policy.dart';
import '../core/design_tokens.dart';
import '../core/desktop_tokens.dart';
import '../core/goal_icons.dart';
import '../core/habit_icons.dart';
import '../core/i18n.dart';
import '../core/calendar_date_navigation.dart';
import '../core/i18n_date_format.dart';
import '../core/lunar_calendar.dart';
import '../core/report_engine.dart';
import '../core/smart_schedule_advisor.dart';
import '../core/smart_todo_draft.dart';
import '../core/today_ui_copy.dart';
import '../core/todo_board_ui_copy.dart';
import '../core/todo_ui_copy.dart';
import '../core/todo_templates.dart';
import '../models/calendar_event.dart';
import '../models/course_schedule.dart' show CourseItem, ScheduleSettings;
import '../models/habit.dart';
import '../models/todo.dart';
import '../providers/anniversary_provider.dart';
import '../providers/app_lock_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/calendar_provider.dart';
import '../providers/course_provider.dart';
import '../providers/diary_provider.dart';
import '../providers/goal_provider.dart';
import '../providers/habit_provider.dart';
import '../providers/pomodoro_provider.dart';
import '../providers/preferences_provider.dart';
import '../providers/share_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/time_audit_provider.dart';
import '../providers/todo_provider.dart';
import '../providers/user_provider.dart';
import '../services/account_local_data_cleaner.dart';
import '../services/app_update_service.dart';
import '../services/holiday_calendar.dart';
import '../services/settings_action_origin.dart';
import '../widgets/brand_background.dart';
import '../widgets/surface_components.dart';
import '../widgets/todo_completion_flow.dart';
import 'almanac_screen.dart';
import 'calendar_screen.dart';
import 'diary_screen.dart';
import 'habit_screen.dart';
import 'pomodoro_screen.dart';
import 'statistics_screen.dart';
import 'today_detail_router.dart';
import 'todo_screen.dart';
import 'todo_detail_screen.dart' show preflightTodoReminderSave;

List<TodoItem> _visibleTodayOverviewTodos(
  Iterable<TodoItem> todos,
  DateTime now,
) {
  final today = CompletionVisibilityPolicy.dateOnly(now);
  return todos.where((todo) {
    if (todo.isArchivedAfterRollover) return false;
    if (todo.isCompleted) {
      final completedAt = todo.completedAt;
      return completedAt != null &&
          CompletionVisibilityPolicy.dateOnly(completedAt) == today;
    }
    final due = todo.dueDate;
    if (due == null) return true;
    final dueDay = CompletionVisibilityPolicy.dateOnly(due);
    if (dueDay.isBefore(today)) return false;
    if (CompletionVisibilityPolicy.isDateOnly(due)) return true;
    return !due.isBefore(now);
  }).toList();
}

VoidCallback _todayTodoCompletionAction(BuildContext context, TodoItem todo) {
  final origin = SettingsActionOrigin(context);
  final todos = context.read<TodoProvider>();
  final share = context.read<ShareProvider?>();

  bool isCurrent({bool checkRoute = true, bool checkTodo = true}) =>
      origin.isCurrent(checkRoute: checkRoute) &&
      identical(context.read<TodoProvider>(), todos) &&
      identical(context.read<ShareProvider?>(), share) &&
      (share?.canEdit(todo.workspaceId) ?? true) &&
      (!checkTodo || todos.todos.any((item) => identical(item, todo)));

  return () async {
    if (!isCurrent()) return;
    if (!todo.isCompleted) {
      await completeTodoWithOptionalTimeRecord(
        context,
        todo,
        isAccessAvailable: () => isCurrent(checkRoute: false),
        isFeedbackAvailable: () => isCurrent(checkTodo: false),
      );
      return;
    }
    try {
      final changed = await todos.reopenTodos([todo.id]);
      if (!context.mounted || changed == 0 || !isCurrent(checkTodo: false)) {
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: ValueListenableBuilder<AppLocale>(
            valueListenable: I18n.localeListenable,
            builder: (_, _, _) =>
                Text(TodoBoardUiCopy.restoredFeedback(todo.title)),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error, stack) {
      debugPrint('[Today] reopen failed: $error\n$stack');
      if (!context.mounted || !isCurrent(checkTodo: false)) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: ValueListenableBuilder<AppLocale>(
            valueListenable: I18n.localeListenable,
            builder: (_, _, _) => Text(TodoUiCopy.completionFailedFeedback),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  };
}

/// 今日概览：登录后展示的聚合首屏。
class TodayScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  (int, int, int, int, int, DateTime)? _reportCacheKey;
  ReportComparison? _cachedReportComparison;

  void _openStatistics() => _go(context, const StatisticsScreen());

  ReportComparison _resolveProductivityComparison({
    required TodoProvider todoP,
    required HabitProvider habitP,
    required PomodoroProvider pomoP,
    required int pomodoroRevision,
    required int pomodoroCount,
    required TimeAuditProvider timeAudit,
    required int timeAuditRevision,
    required DateTime todayKey,
  }) {
    final key = (
      todoP.revision,
      habitP.revision,
      pomodoroRevision,
      pomodoroCount,
      timeAuditRevision,
      todayKey,
    );
    final cached = _cachedReportComparison;
    if (cached != null && _reportCacheKey == key) {
      return cached;
    }
    final weekStart = todayKey.subtract(Duration(days: todayKey.weekday - 1));
    final weekEnd = todayKey;
    final previousWeekStart = weekStart.subtract(const Duration(days: 7));
    final previousWeekEnd = weekEnd.subtract(const Duration(days: 7));
    final timeEntries = timeAudit.entries;
    final weeklyReport = ReportEngine.buildReport(
      start: weekStart,
      end: weekEnd,
      todos: todoP.todos,
      habits: habitP.habits,
      sessions: pomoP.sessions,
      timeEntries: timeEntries,
    );
    final previousWeeklyReport = ReportEngine.buildReport(
      start: previousWeekStart,
      end: previousWeekEnd,
      todos: todoP.todos,
      habits: habitP.habits,
      sessions: pomoP.sessions,
      timeEntries: timeEntries,
    );
    final comparison = ReportEngine.compare(
      current: weeklyReport,
      previous: previousWeeklyReport,
    );
    _reportCacheKey = key;
    _cachedReportComparison = comparison;
    return comparison;
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.select<ThemeProvider, AppBrand>((t) => t.brand);

    final todoP = context.watch<TodoProvider>();
    final habitP = context.watch<HabitProvider>();
    final (todayFocusMinutes, todayFocusCount) =
        context.select<PomodoroProvider, (int, int)>(
          (provider) => (provider.todayFocusMinutes, provider.sessionCountToday),
        );
    final calendarP = context.watch<CalendarProvider?>();
    final diaryP = context.watch<DiaryProvider>();
    final anniP = context.watch<AnniversaryProvider>();
    final courseP = context.watch<CourseProvider>();
    final goalP = context.watch<GoalProvider>();
    final user = context.watch<UserProvider>();
    final showLunar = context.select<PreferencesProvider?, bool>(
      (p) => p?.showLunar ?? true,
    );
    final shareProvider = context.watch<ShareProvider?>();
    context.select<AuthProvider?, Object?>(
      (auth) => (
        auth?.sessionGeneration,
        auth?.isAccountTransitionInProgress,
        auth?.isLocalAccountDataBlocked,
      ),
    );
    context.select<PreferencesProvider?, int?>(
      (prefs) => prefs?.storageGeneration,
    );
    context.select<AppLockProvider?, bool?>((lock) => lock?.isLocked);
    context.select<AppUpdateService?, bool?>((update) => update?.mustUpdate);

    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) {
        final s = brand.strings;
        final now = DateTime.now();
        final todayKey = DateTime(now.year, now.month, now.day);
        final lunar = LunarCalendar.fromSolar(now);
        final term = LunarCalendar.solarTerm(now);
        final festival =
            LunarCalendar.solarFestival(now) ??
            LunarCalendar.lunarFestival(lunar);

        final todayTodos = _visibleTodayOverviewTodos(todoP.todos, now);
        final todayTodosCount = todayTodos.length;
        final completedTodayCount = todoP.todos.where((todo) {
          final completedAt = todo.completedAt;
          if (!todo.isCompleted || completedAt == null) return false;
          return completedAt.year == todayKey.year &&
              completedAt.month == todayKey.month &&
              completedAt.day == todayKey.day;
        }).length;
        final noDueTodayTodos = todayTodos.where(
          (todo) => todo.dueDate == null,
        );
        todayTodos.sort((a, b) {
          if (a.isCompleted != b.isCompleted) {
            return a.isCompleted ? 1 : -1;
          }
          final dueA = a.dueDate;
          final dueB = b.dueDate;
          if (dueA != null && dueB != null) return dueA.compareTo(dueB);
          if (dueA != null) return -1;
          if (dueB != null) return 1;
          return a.quadrant.index.compareTo(b.quadrant.index);
        });

        final activeTodayHabits = habitP.activeHabits
            .where((h) => h.isActiveToday())
            .toList(growable: false);
        final habitDoneTodayCount = activeTodayHabits
            .where((h) => h.isCompletedToday())
            .length;

        final todayScheduleEvents = _collectTodayScheduleEvents(
          calendarP,
          todayKey,
        );

        final todayCourses = courseP.todayCourses
          ..sort((a, b) => a.startSection.compareTo(b.startSection));
        final reminderGroups = _TodayReminderGroups.build(
          datePattern: AppDateFormat.patternOf(context),
          todos: todoP.todos,
          courses: todayCourses,
          courseSettings: courseP.settings,
          now: now,
          todayKey: todayKey,
        );

        // 最近的 3 个纪念日
        final upcomingAnni = [...anniP.items]
          ..sort((a, b) => a.daysRemaining.compareTo(b.daysRemaining));
        final soon = upcomingAnni
            .where((a) => a.daysRemaining >= 0)
            .take(3)
            .toList();

        final activeGoals = goalP.activeGoals.take(2).toList();
        final suggestions = SmartScheduleAdvisor.suggestToday(
          todoP.todos.where(
            (todo) => !CompletionVisibilityPolicy.shouldShowInToday(todo, now),
          ),
          now: now,
          limit: 5,
        );
        final showReminderSection =
            !reminderGroups.isEmpty || suggestions.isNotEmpty;

        // 问候语随主题品牌文案变化（BrandStrings.greetingFor 按时段取词）。
        // 分隔符与用户名兜底跟随 locale：en 下为 "Good afternoon, User"。
        final rawUsername = user.profile.username.trim();
        final displayUsername = rawUsername.isEmpty || rawUsername == '用户'
            ? I18n.tr('profile.default_user')
            : rawUsername;
        final greeting =
            '${s.greetingFor(now)}${I18n.tr('greeting.separator')}$displayUsername';
        final dateStrip = _TodayDateStrip(
          now: now,
          lunar: lunar,
          term: term,
          festival: festival,
          showLunar: showLunar,
          isHoliday: HolidayCalendar.isHoliday(now),
          isWorkMakeupDay: HolidayCalendar.isWorkMakeupDay(now),
          onTap: () => _go(context, AlmanacScreen(initialDate: now)),
        );
        final desktopProductivityCard = _TodayProductivitySection(
          onTap: _openStatistics,
          resolveComparison: _resolveProductivityComparison,
          compactCell: false,
        );

        Widget summaryBar({required bool desktop}) {
          final theme = Theme.of(context);
          final cs = theme.colorScheme;
          final focusUnit = I18n.current == AppLocale.en ? 'm' : '分';
          final focusValue = todayFocusMinutes > 0
              ? '$todayFocusMinutes$focusUnit'
              : (todayFocusCount > 0
                    ? '$todayFocusCount${I18n.tr('today.unit.times')}'
                    : '0$focusUnit');
          final metrics = <_TodaySummaryMetricData>[
            _TodaySummaryMetricData(
              title: s.navTodo,
              value: todayTodos.isEmpty
                  ? '0'
                  : '$completedTodayCount/$todayTodosCount',
              icon: Icons.check_circle_outline,
              accent: cs.primary,
              onTap: () => _go(context, const TodoScreen()),
            ),
            _TodaySummaryMetricData(
              title: s.navHabit,
              value: activeTodayHabits.isEmpty
                  ? '0'
                  : '$habitDoneTodayCount/${activeTodayHabits.length}',
              icon: Icons.repeat,
              accent: cs.tertiary,
              onTap: () => _go(context, const HabitScreen()),
            ),
            _TodaySummaryMetricData(
              title: s.navFocus,
              value: focusValue,
              icon: Icons.timer_outlined,
              accent: cs.primary,
              onTap: () => _go(
                context,
                const PomodoroScreen(useShellBackground: true),
              ),
            ),
            if (desktop)
              _TodaySummaryMetricData(
                title: I18n.tr('today.diary'),
                value: diaryP.entryForDate(now) == null
                    ? I18n.tr('today.diary.unwritten')
                    : I18n.tr('today.diary.written'),
                icon: Icons.book_outlined,
                accent: const Color(0xFF26A69A),
                onTap: () => _go(context, const DiaryScreen()),
              ),
          ];

          return _TodaySummaryBar(
            metrics: metrics,
            trailingCustomCell: desktop
                ? null
                : _TodayProductivitySection(
                    onTap: _openStatistics,
                    resolveComparison: _resolveProductivityComparison,
                    compactCell: true,
                  ),
          );
        }

        Widget todosSection({int maxItems = 6}) {
          final theme = Theme.of(context);
          final cs = theme.colorScheme;
          final visibleTodos = todayTodos.take(maxItems).toList();
          final dividerColor = cs.outlineVariant.withValues(alpha: 0.24);
          return _section(
            I18n.tr('today.todos'),
            subtitle:
                "$todayTodosCount ${I18n.tr('today.unit.item')} · ${I18n.tr('today.completed')} $completedTodayCount · ${I18n.tr('today.no_due')} ${noDueTodayTodos.length}",
            onMore: () =>
                TodayDetailRouter.open(context, TodaySectionKind.todos),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (visibleTodos.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Text(
                      I18n.tr('today.todos.empty'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13.5,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.78),
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < visibleTodos.length; i++) ...[
                    _TodayTodoSwipeTile(
                      key: ValueKey('today_todo_${visibleTodos[i].id}'),
                      todo: visibleTodos[i],
                      canEdit:
                          shareProvider?.canEdit(visibleTodos[i].workspaceId) ??
                          true,
                      showStatusDecoration: false,
                      onToggle: _todayTodoCompletionAction(
                        context,
                        visibleTodos[i],
                      ),
                      onOpen: () => TodayDetailRouter.open(
                        context,
                        TodaySectionKind.todos,
                        id: visibleTodos[i].id,
                      ),
                      trailingLayoutWidth: visibleTodos[i].isCompleted
                          ? null
                          : 44,
                      trailing: visibleTodos[i].isCompleted
                          ? null
                          : Tooltip(
                              message: I18n.current == AppLocale.en
                                  ? 'Start focus'
                                  : '开始专注',
                              child: IconButton(
                                key: ValueKey(
                                  'today_todo_focus_${visibleTodos[i].id}',
                                ),
                                onPressed: () {
                                  final todo = visibleTodos[i];
                                  final prepared = context
                                      .read<PomodoroProvider?>()
                                      ?.prepareFocusTask(
                                        taskName: todo.title,
                                        todoId: todo.id,
                                        tag: todo.tags.firstOrNull,
                                        startIfIdle: true,
                                      );
                                  if (prepared == false) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        duration: const Duration(seconds: 2),
                                        content: Text(
                                          I18n.current == AppLocale.en
                                              ? 'A focus session is already active.'
                                              : '已有进行中的专注，请先结束当前专注。',
                                        ),
                                      ),
                                    );
                                    return;
                                  }
                                  _go(
                                    context,
                                    const PomodoroScreen(
                                      useShellBackground: true,
                                    ),
                                  );
                                },
                                icon: Icon(
                                  Icons.play_circle_outline_rounded,
                                  size: 20,
                                  color: cs.primary.withValues(alpha: 0.78),
                                ),
                                constraints: const BoxConstraints.tightFor(
                                  width: 44,
                                  height: 44,
                                ),
                                padding: EdgeInsets.zero,
                                visualDensity: VisualDensity.standard,
                              ),
                            ),
                    ),
                    if (i < visibleTodos.length - 1)
                      Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: 56,
                        endIndent: 16,
                        color: dividerColor,
                      ),
                  ],
                Divider(
                  height: 1,
                  thickness: 0.5,
                  indent: 16,
                  endIndent: 16,
                  color: dividerColor,
                ),
                _TodayQuickAddRow(todayKey: todayKey),
              ],
            ),
          );
        }

        Widget? habitsSection() {
          if (activeTodayHabits.isEmpty) return null;
          return _TodayHabitsSection(
            habits: activeTodayHabits,
            doneCount: habitDoneTodayCount,
            now: now,
            onOpenList: () =>
                TodayDetailRouter.open(context, TodaySectionKind.habits),
            onOpenHabit: (id) => TodayDetailRouter.open(
              context,
              TodaySectionKind.habits,
              id: id,
            ),
          );
        }

        Widget? scheduleSection() {
          if (todayScheduleEvents.isEmpty) return null;
          return _TodayScheduleSection(
            events: todayScheduleEvents,
            onOpenCalendar: () => _go(
              context,
              CalendarScreen(initialDate: now, useShellBackground: true),
            ),
          );
        }

        Widget? reminderSection() {
          if (!showReminderSection) return null;
          return ValueListenableBuilder<int>(
            key: const ValueKey('today_reminder_section'),
            valueListenable:
                AccountLocalDataCleaner.accountDataGenerationListenable,
            builder: (sectionContext, boundAccountGeneration, _) {
              return _TodayReminderSection(
                groups: reminderGroups,
                suggestions: suggestions,
                todayKey: todayKey,
                now: now,
                onOpenTodo: (id) => TodayDetailRouter.open(
                  sectionContext,
                  TodaySectionKind.todos,
                  id: id,
                  accountGeneration: boundAccountGeneration,
                ),
                onToggleTodo: (todo) =>
                    _todayTodoCompletionAction(sectionContext, todo),
                onOpenCourses: () => TodayDetailRouter.open(
                  sectionContext,
                  TodaySectionKind.courses,
                ),
                onAddToday: (todo) async {
                  if (AccountLocalDataCleaner.accountDataGeneration !=
                      boundAccountGeneration) {
                    return;
                  }
                  final actionNow = DateTime.now();
                  final changed = await sectionContext
                      .read<TodoProvider>()
                      .scheduleTodoForToday(
                        todo.id,
                        now: actionNow,
                        expectedAccountDataGeneration: boundAccountGeneration,
                      );
                  if (!sectionContext.mounted ||
                      AccountLocalDataCleaner.accountDataGeneration !=
                          boundAccountGeneration ||
                      !changed) {
                    return;
                  }
                  ScaffoldMessenger.of(sectionContext).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${I18n.tr('today.added_prefix')}${todo.title}',
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
              );
            },
          );
        }

        Widget? coursesSection() {
          if (todayCourses.isEmpty) return null;
          return Builder(
            builder: (context) {
              final cs = Theme.of(context).colorScheme;
              return _section(
                I18n.tr('today.courses'),
                subtitle:
                    '${todayCourses.length} ${I18n.tr('today.unit.course_section')}',
                onMore: () =>
                    TodayDetailRouter.open(context, TodaySectionKind.courses),
                child: Column(
                  children: todayCourses.map((c) {
                    final accent = Color(c.colorValue);
                    return ListTile(
                      dense: true,
                      leading: Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(
                            DesignTokens.radiusSm,
                          ),
                        ),
                        child: Text(
                          '${c.startSection}',
                          style: TextStyle(
                            fontSize: 13,
                            color: appReadableForeground(cs.surface, accent),
                            fontWeight: FontWeight.normal,
                          ),
                        ),
                      ),
                      title: Text(c.name),
                      subtitle: Text(
                        '${I18n.tr('today.course.period_prefix')}${c.startSection}-${c.endSection}${I18n.tr('today.course.period_suffix')}${c.location.isEmpty ? '' : ' · ${c.location}'}${c.teacher.isEmpty ? '' : ' · ${c.teacher}'}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      onTap: () => TodayDetailRouter.open(
                        context,
                        TodaySectionKind.courses,
                      ),
                    );
                  }).toList(),
                ),
              );
            },
          );
        }

        Widget? anniversariesSection() {
          if (soon.isEmpty) return null;
          return Builder(
            builder: (context) {
              final cs = Theme.of(context).colorScheme;
              return _section(
                I18n.tr('today.upcoming_anniversaries'),
                onMore: () => TodayDetailRouter.open(
                  context,
                  TodaySectionKind.anniversaries,
                ),
                child: Column(
                  children: soon.map((a) {
                    final d = a.daysRemaining;
                    final accent = Color(a.colorValue);
                    return ListTile(
                      dense: true,
                      leading: Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '$d',
                          style: TextStyle(
                            color: appReadableForeground(cs.surface, accent),
                            fontWeight: FontWeight.normal,
                            fontSize: 12.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      title: Text(a.title),
                      subtitle: Text(
                        d == 0
                            ? I18n.tr('today.anniversary.today')
                            : '${I18n.tr('today.anniversary.days_prefix')}$d ${I18n.tr('unit.day')}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      onTap: () => TodayDetailRouter.open(
                        context,
                        TodaySectionKind.anniversaries,
                        id: a.id,
                      ),
                    );
                  }).toList(),
                ),
              );
            },
          );
        }

        Widget? goalsSection() {
          if (activeGoals.isEmpty) return null;
          return Builder(
            builder: (context) {
              final cs = Theme.of(context).colorScheme;
              return _section(
                I18n.tr('today.active_goals'),
                actionLabel: I18n.tr('today.view'),
                onMore: () =>
                    TodayDetailRouter.open(context, TodaySectionKind.goals),
                child: Column(
                  children: activeGoals.map((g) {
                    final p = g.computedProgress;
                    final accent = Color(g.colorValue);
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        goalIconFromName(g.icon),
                        color: accent,
                        size: 18,
                      ),
                      title: Text(g.title),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: p,
                                  minHeight: 4,
                                  color: accent,
                                  backgroundColor: accent.withValues(
                                    alpha: 0.14,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${(p * 100).toStringAsFixed(0)}%',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: cs.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      onTap: () => TodayDetailRouter.open(
                        context,
                        TodaySectionKind.goals,
                        id: g.id,
                      ),
                    );
                  }).toList(),
                ),
              );
            },
          );
        }

        final isDesktopLayout = MediaQuery.sizeOf(context).width >= 1100;
        final habits = habitsSection();
        final schedule = scheduleSection();
        final reminder = reminderSection();
        final courses = coursesSection();
        final anniversaries = anniversariesSection();
        final goals = goalsSection();
        if (isDesktopLayout) {
          return _TodayDesktopDashboard(
            greeting: greeting,
            dateText: showLunar
                ? '${I18nDateFormat.monthDayWithWeekday(now)} · ${AlmanacLocaleFormat.formatLunarDate(lunar)}'
                : I18nDateFormat.monthDayWithWeekday(now),
            onOpenAlmanac: () => _go(context, AlmanacScreen(initialDate: now)),
            productivityCard: desktopProductivityCard,
            metricsGrid: summaryBar(desktop: true),
            todosSection: todosSection(maxItems: 8),
            habitsSection: habits,
            scheduleSection: schedule,
            reminderSection: reminder,
            goalsSection: goals,
            coursesSection: courses,
            anniversariesSection: anniversaries,
          );
        }

        final isUltraNarrow = MediaQuery.sizeOf(context).width < 240;
        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: Text(greeting),
            backgroundColor: Colors.transparent,
          ),
          body: SingleChildScrollView(
            key: const ValueKey('today_screen_list'),
            restorationId: 'today_screen_list',
            // Keep the final card clear of the bottom navigation bar and FAB when
            // the mobile Today list is scrolled to its end, and keep expanded
            // sections (e.g. overdue reminders) mounted & onstage across locale/
            // accessibility typography reflows instead of culling off-viewport
            // sliver children.
            padding: EdgeInsets.fromLTRB(
              isUltraNarrow ? 4 : 12,
              4,
              isUltraNarrow ? 4 : 12,
              112,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                dateStrip,
                const SizedBox(height: 8),
                summaryBar(desktop: false),
                const SizedBox(height: 10),
                todosSection(),
                ?habits,
                ?schedule,
                ?reminder,
                ?goals,
                ?courses,
                ?anniversaries,
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _section(
    String title, {
    String? subtitle,
    required Widget child,
    VoidCallback? onMore,
    String? actionLabel,
  }) {
    return AppSurfaceCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Builder(
            builder: (context) {
              final theme = Theme.of(context);
              final cs = theme.colorScheme;
              return _TodaySectionHeader(
                title: title,
                subtitle: subtitle,
                actionLabel: onMore == null
                    ? null
                    : actionLabel ?? I18n.tr('today.view'),
                onAction: onMore,
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
                titleStyle: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  height: 1.25,
                  fontWeight: FontWeight.normal,
                  color: cs.onSurface,
                ),
                actionTextStyle: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.normal,
                ),
              );
            },
          ),
          child,
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  void _go(BuildContext context, Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BrandRouteSurface(child: screen)),
    );
  }
}

List<CalendarEvent> _collectTodayScheduleEvents(
  CalendarProvider? calendarP,
  DateTime todayKey,
) {
  if (calendarP == null) return const <CalendarEvent>[];
  final byId = <String, CalendarEvent>{};
  for (final event in calendarP.getEventsForDate(
    todayKey,
    activeTypes: const {CalendarEventType.event},
  )) {
    byId[event.id] = event;
  }
  for (final event in calendarP.localEvents) {
    if (event.type != CalendarEventType.event) continue;
    final start = DateTime(event.date.year, event.date.month, event.date.day);
    final rawEnd = event.endDate;
    DateTime end = start;
    if (rawEnd != null && rawEnd.isAfter(event.date)) {
      end = DateTime(rawEnd.year, rawEnd.month, rawEnd.day);
      final endsAtMidnight =
          rawEnd.hour == 0 &&
          rawEnd.minute == 0 &&
          rawEnd.second == 0 &&
          rawEnd.millisecond == 0 &&
          rawEnd.microsecond == 0;
      if (endsAtMidnight && end.isAfter(start)) {
        end = end.subtract(const Duration(days: 1));
      }
      if (end.isBefore(start)) end = start;
    }
    if (!todayKey.isBefore(start) && !todayKey.isAfter(end)) {
      byId.putIfAbsent(event.id, () => event);
    }
  }
  final result = byId.values.toList();
  result.sort((a, b) {
    final ta = a.time;
    final tb = b.time;
    if (ta != null && tb != null) {
      final minA = ta.hour * 60 + ta.minute;
      final minB = tb.hour * 60 + tb.minute;
      if (minA != minB) return minA.compareTo(minB);
    } else if (ta != null) {
      return -1;
    } else if (tb != null) {
      return 1;
    }
    return a.title.compareTo(b.title);
  });
  return result;
}

/// 桌面端左侧边栏 - 日历、快捷入口
class _TodayDesktopLeftSidebar extends StatelessWidget {
  final DateTime now;

  const _TodayDesktopLeftSidebar({required this.now});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 精简月历
        _CompactMonthCalendar(currentDate: now),
        const SizedBox(height: DesktopTokens.cardSpacing),

        // 快捷入口
        _QuickAccessPanel(),
      ],
    );
  }
}

/// 精简月历 - 当月日历，高亮今日
class _CompactMonthCalendar extends StatelessWidget {
  final DateTime currentDate;

  const _CompactMonthCalendar({required this.currentDate});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final now = currentDate;

    // 当月第一天和最后一天
    final firstDay = DateTime.utc(now.year, now.month, 1);
    final lastDay = DateTime.utc(now.year, now.month + 1, 0);

    final firstDayOfWeek = context.select<PreferencesProvider?, int>(
      (p) => CalendarDateNavigation.normalizeFirstDayOfWeek(
        p?.firstDayOfWeek ?? 1,
      ),
    );
    final firstWeekday = (firstDay.weekday - firstDayOfWeek) % 7;

    // 构建日历网格
    final days = <Widget>[];

    // 星期标题
    final weekdays = switch (I18n.current) {
      AppLocale.en => const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
      AppLocale.zh => const ['一', '二', '三', '四', '五', '六', '日'],
    };
    for (final iso in CalendarDateNavigation.orderedWeekdays(firstDayOfWeek)) {
      final weekday = weekdays[iso - 1];
      days.add(
        Center(
          child: Text(
            weekday,
            style: theme.textTheme.labelSmall?.copyWith(
              color: cs.onSurfaceVariant.withValues(alpha: 0.6),
              fontSize: 11,
            ),
          ),
        ),
      );
    }

    // 填充前面的空格
    for (int i = 0; i < firstWeekday; i++) {
      days.add(const SizedBox.shrink());
    }

    // 填充日期
    for (int day = 1; day <= lastDay.day; day++) {
      final isToday = day == now.day;
      final date = DateTime.utc(now.year, now.month, day);
      final isWeekend =
          date.weekday == DateTime.saturday || date.weekday == DateTime.sunday;

      days.add(
        Container(
          alignment: Alignment.center,
          decoration: isToday
              ? BoxDecoration(color: cs.primary, shape: BoxShape.circle)
              : null,
          child: Text(
            '$day',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 13,
              color: isToday
                  ? cs.onPrimary
                  : isWeekend
                  ? cs.onSurfaceVariant.withValues(alpha: 0.5)
                  : cs.onSurface.withValues(alpha: 0.8),
            ),
          ),
        ),
      );
    }

    return AppSurfaceCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // 月份标题
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              I18nDateFormat.yearMonth(now),
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: DesktopTokens.fontSizeCardSubtitle,
                color: cs.onSurface.withValues(
                  alpha: DesktopTokens.opacityTextPrimary,
                ),
              ),
            ),
          ),

          // 日历网格
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 7,
            childAspectRatio: 1,
            mainAxisSpacing: 6,
            crossAxisSpacing: 4,
            children: days,
          ),
        ],
      ),
    );
  }
}

/// 快捷入口面板
class _QuickAccessPanel extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final quickActions = [
      _QuickAction(
        icon: Icons.repeat,
        label: TodayUiCopy.quickAccessHabit,
        color: cs.tertiary,
        onTap: () => Navigator.pushNamed(context, '/habit'),
      ),
      _QuickAction(
        icon: Icons.timer_outlined,
        label: TodayUiCopy.quickAccessPomodoro,
        color: cs.primary,
        onTap: () => Navigator.pushNamed(context, '/pomodoro'),
      ),
      _QuickAction(
        icon: Icons.edit_note_outlined,
        label: TodayUiCopy.quickAccessNotes,
        color: cs.secondary,
        onTap: () => Navigator.pushNamed(context, '/notes'),
      ),
      _QuickAction(
        icon: Icons.calendar_today_outlined,
        label: TodayUiCopy.quickAccessCalendar,
        color: cs.primary,
        onTap: () => Navigator.pushNamed(context, '/calendar'),
      ),
    ];

    return AppSurfaceCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            TodayUiCopy.quickAccessTitle,
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: DesktopTokens.fontSizeCardSubtitle,
              color: cs.onSurface.withValues(
                alpha: DesktopTokens.opacityTextPrimary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            childAspectRatio: 1.25,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: quickActions,
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.25), width: 0.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: DesktopTokens.iconSizeMedium, color: color),
            const SizedBox(height: 6),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: DesktopTokens.fontSizeCaptionSmall,
                color: cs.onSurface.withValues(alpha: 0.75),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TodayDesktopDashboard extends StatelessWidget {
  final String greeting;
  final String dateText;
  final VoidCallback onOpenAlmanac;
  final Widget productivityCard;
  final Widget metricsGrid;
  final Widget todosSection;
  final Widget? habitsSection;
  final Widget? scheduleSection;
  final Widget? reminderSection;
  final Widget? goalsSection;
  final Widget? coursesSection;
  final Widget? anniversariesSection;

  const _TodayDesktopDashboard({
    required this.greeting,
    required this.dateText,
    required this.onOpenAlmanac,
    required this.productivityCard,
    required this.metricsGrid,
    required this.todosSection,
    required this.habitsSection,
    required this.scheduleSection,
    required this.reminderSection,
    required this.goalsSection,
    required this.coursesSection,
    required this.anniversariesSection,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now(); // 用于左侧边栏日历

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Scrollbar(
          child: SingleChildScrollView(
            key: const ValueKey('today_screen_list'),
            primary: true,
            padding: EdgeInsets.fromLTRB(
              DesktopTokens.pageHorizontalPadding,
              DesktopTokens.pageTopPadding,
              DesktopTokens.pageHorizontalPadding,
              DesktopTokens.pageBottomPadding,
            ),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: DesktopTokens.maxContentWidth,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _TodayDesktopHeader(
                      greeting: greeting,
                      dateText: dateText,
                      onOpenAlmanac: onOpenAlmanac,
                    ),
                    const SizedBox(height: DesktopTokens.cardSpacing),

                    // 响应式三栏/两栏布局
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final showLeftSidebar =
                            constraints.maxWidth >=
                            DesktopTokens.todayThreeColumnContentBreakpoint;
                        final moveProductivityToRail =
                            constraints.maxWidth >=
                            DesktopTokens.todayTwoColumnContentBreakpoint;
                        final rightSidebarChildren = <Widget>[
                          if (moveProductivityToRail) ...[
                            productivityCard,
                            const SizedBox(height: DesktopTokens.cardSpacing),
                          ],
                          ?scheduleSection,
                          ?goalsSection,
                          ?coursesSection,
                          ?anniversariesSection,
                        ];

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 左侧边栏（仅在宽度 >= 1400px 时显示）
                            if (showLeftSidebar) ...[
                              SizedBox(
                                width: DesktopTokens.leftSidebarWidth,
                                child: _TodayDesktopLeftSidebar(now: now),
                              ),
                              const SizedBox(
                                width: DesktopTokens.columnSpacing,
                              ),
                            ],

                            // 主内容区
                            Expanded(
                              child: Column(
                                children: [
                                  if (!moveProductivityToRail) ...[
                                    productivityCard,
                                    const SizedBox(
                                      height: DesktopTokens.cardSpacingMedium,
                                    ),
                                  ],
                                  metricsGrid,
                                  const SizedBox(
                                    height: DesktopTokens.cardSpacing,
                                  ),
                                  todosSection,
                                  ?habitsSection,
                                  ?reminderSection,
                                ],
                              ),
                            ),

                            // 右侧边栏
                            if (rightSidebarChildren.isNotEmpty) ...[
                              const SizedBox(
                                width: DesktopTokens.columnSpacing,
                              ),
                              SizedBox(
                                width: DesktopTokens.rightSidebarWidth,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: rightSidebarChildren,
                                ),
                              ),
                            ],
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
  }
}

class _TodayDesktopHeader extends StatelessWidget {
  final String greeting;
  final String dateText;
  final VoidCallback onOpenAlmanac;

  const _TodayDesktopHeader({
    required this.greeting,
    required this.dateText,
    required this.onOpenAlmanac,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final almanacLabel = I18n.current == AppLocale.en ? 'Almanac' : '黄历';
    return AppSurfaceCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(
        horizontal: DesktopTokens.cardPadding,
        vertical: 16,
      ),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.alphaBlend(cs.primary.withValues(alpha: 0.045), cs.surface),
          cs.surface.withValues(alpha: DesktopTokens.opacityCardBackground),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(DesignTokens.radiusControl),
              border: Border.all(
                color: cs.primary.withValues(alpha: 0.14),
                width: 0.6,
              ),
            ),
            child: Icon(Icons.wb_sunny_outlined, size: 21, color: cs.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  greeting,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: DesktopTokens.fontSizePageTitle,
                    height: 1.15,
                    color: cs.onSurface.withValues(
                      alpha: DesktopTokens.opacityTextPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      dateText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: DesktopTokens.fontSizePageSubtitle,
                        color: cs.onSurfaceVariant.withValues(
                          alpha: DesktopTokens.opacityTextSecondary,
                        ),
                        height: 1.2,
                      ),
                    ),
                    InkWell(
                      onTap: onOpenAlmanac,
                      borderRadius: BorderRadius.circular(
                        DesignTokens.radiusSm,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              almanacLabel,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 13,
                                color: cs.primary,
                                fontWeight: FontWeight.normal,
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: cs.primary,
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
          const SizedBox(width: 16),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.today_outlined,
                size: 17,
                color: cs.primary.withValues(alpha: 0.78),
              ),
              const SizedBox(width: 6),
              Text(
                I18n.tr('nav.today'),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.72),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

TextStyle _todayEffectiveTextStyle(BuildContext context, TextStyle? style) {
  final defaultTextStyle = DefaultTextStyle.of(context);
  var effectiveTextStyle = style;
  if (style == null || style.inherit) {
    effectiveTextStyle = defaultTextStyle.style.merge(style);
  }
  if (MediaQuery.boldTextOf(context)) {
    effectiveTextStyle = effectiveTextStyle!.merge(
      const TextStyle(fontWeight: FontWeight.bold),
    );
  }
  final lineHeightScaleFactor =
      MediaQuery.maybeLineHeightScaleFactorOverrideOf(context);
  final letterSpacing = MediaQuery.maybeLetterSpacingOverrideOf(context);
  final wordSpacing = MediaQuery.maybeWordSpacingOverrideOf(context);
  if (lineHeightScaleFactor != null ||
      letterSpacing != null ||
      wordSpacing != null) {
    final overrideTextStyle = TextStyle(
      height: lineHeightScaleFactor,
      letterSpacing: letterSpacing,
      wordSpacing: wordSpacing,
    );
    effectiveTextStyle =
        effectiveTextStyle?.merge(overrideTextStyle) ?? overrideTextStyle;
  }
  return effectiveTextStyle ?? const TextStyle();
}

double _measureTodayTextWidth(
  BuildContext context,
  String text,
  TextStyle? style,
) {
  final effectiveStyle = _todayEffectiveTextStyle(context, style);
  final locale = Localizations.maybeLocaleOf(context);
  final painter = TextPainter(
    text: TextSpan(text: text, style: effectiveStyle, locale: locale),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: locale,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

double _overdueBadgeEstimatedWidth(BuildContext context) {
  // Border (1.4) + horizontal padding (12) + icon (10) + gap (2) + text width.
  return 25.4 +
      _measureTodayTextWidthCached(
        context,
        I18n.tr('todo.status.overdue'),
        const TextStyle(fontSize: 10),
      );
}

class _TodayTextMeasureKey {
  final String text;
  final TextStyle style;
  final TextStyle defaultStyle;
  final double textScale;
  final bool boldText;
  final double? lineHeightScaleFactor;
  final double? letterSpacing;
  final double? wordSpacing;
  final TextDirection textDirection;
  final Locale? locale;

  const _TodayTextMeasureKey({
    required this.text,
    required this.style,
    required this.defaultStyle,
    required this.textScale,
    required this.boldText,
    required this.lineHeightScaleFactor,
    required this.letterSpacing,
    required this.wordSpacing,
    required this.textDirection,
    required this.locale,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _TodayTextMeasureKey &&
          other.text == text &&
          other.style == style &&
          other.defaultStyle == defaultStyle &&
          other.textScale == textScale &&
          other.boldText == boldText &&
          other.lineHeightScaleFactor == lineHeightScaleFactor &&
          other.letterSpacing == letterSpacing &&
          other.wordSpacing == wordSpacing &&
          other.textDirection == textDirection &&
          other.locale == locale;

  @override
  int get hashCode => Object.hash(
    text,
    style,
    defaultStyle,
    textScale,
    boldText,
    lineHeightScaleFactor,
    letterSpacing,
    wordSpacing,
    textDirection,
    locale,
  );
}

const int _maxTodayTextMeasureCacheEntries = 128;
final LinkedHashMap<_TodayTextMeasureKey, double> _todayTextMeasureCache =
    LinkedHashMap<_TodayTextMeasureKey, double>();

double _measureTodayTextWidthCached(
  BuildContext context,
  String text,
  TextStyle? style,
) {
  final key = _TodayTextMeasureKey(
    text: text,
    style: style ?? const TextStyle(),
    defaultStyle: DefaultTextStyle.of(context).style,
    textScale: MediaQuery.textScalerOf(context).scale(1.0),
    boldText: MediaQuery.boldTextOf(context),
    lineHeightScaleFactor: MediaQuery.maybeLineHeightScaleFactorOverrideOf(
      context,
    ),
    letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
    wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
    textDirection: Directionality.of(context),
    locale: Localizations.maybeLocaleOf(context),
  );
  final existing = _todayTextMeasureCache.remove(key);
  if (existing != null) {
    _todayTextMeasureCache[key] = existing;
    return existing;
  }
  final width = _measureTodayTextWidth(context, text, style);
  if (_todayTextMeasureCache.length >= _maxTodayTextMeasureCacheEntries) {
    _todayTextMeasureCache.remove(_todayTextMeasureCache.keys.first);
  }
  _todayTextMeasureCache[key] = width;
  return width;
}

class _TodayDateStrip extends StatelessWidget {
  final DateTime now;
  final LunarDate lunar;
  final String? term;
  final String? festival;
  final bool showLunar;
  final bool isHoliday;
  final bool isWorkMakeupDay;
  final VoidCallback onTap;

  const _TodayDateStrip({
    required this.now,
    required this.lunar,
    required this.term,
    required this.festival,
    this.showLunar = true,
    this.isHoliday = false,
    this.isWorkMakeupDay = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final datePart = I18nDateFormat.monthDayWithWeekday(now);
    final lunarPart = showLunar
        ? (I18n.current == AppLocale.zh
              ? '农历${AlmanacLocaleFormat.formatLunarDate(lunar)}'
              : 'Lunar ${AlmanacLocaleFormat.formatLunarDate(lunar)}')
        : null;
    final badgePart = isWorkMakeupDay
        ? AlmanacUiCopy.makeupWorkdayBadge
        : isHoliday
        ? AlmanacUiCopy.holidayBadge
        : (AlmanacLocaleFormat.formatFestival(festival) ??
              AlmanacLocaleFormat.formatSolarTerm(term));
    final parts = <String>[
      datePart,
      ?lunarPart,
      ?badgePart,
    ];
    final dateSummary = parts.join(' · ');
    final almanacLabel = I18n.current == AppLocale.en ? 'Almanac' : '黄历';

    final dateText = Text(
      dateSummary,
      softWrap: true,
      style: theme.textTheme.bodySmall?.copyWith(
        fontSize: 13,
        color: cs.onSurfaceVariant.withValues(alpha: 0.86),
        height: 1.3,
      ),
    );
    final almanacLink = Semantics(
      button: true,
      label: almanacLabel,
      child: InkWell(
        key: const ValueKey('today_almanac_strip_link'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  almanacLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12.5,
                    color: cs.primary,
                    fontWeight: FontWeight.normal,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 15,
                  color: cs.primary,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final linkWidth =
            12.0 +
            2.0 +
            15.0 +
            _measureTodayTextWidthCached(
              context,
              almanacLabel,
              const TextStyle(fontSize: 12.5),
            );
        final stackStrip =
            availableWidth.isFinite && availableWidth - linkWidth < 120;
        if (stackStrip) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                dateText,
                Align(alignment: Alignment.centerRight, child: almanacLink),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: dateText),
              const SizedBox(width: 8),
              almanacLink,
            ],
          ),
        );
      },
    );
  }
}

class _TodaySummaryMetricData {
  final String title;
  final String value;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  const _TodaySummaryMetricData({
    required this.title,
    required this.value,
    required this.icon,
    required this.accent,
    required this.onTap,
  });
}

class _TodaySummaryBar extends StatelessWidget {
  final List<_TodaySummaryMetricData> metrics;
  final Widget? trailingCustomCell;

  const _TodaySummaryBar({
    required this.metrics,
    this.trailingCustomCell,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final activeCardSkin = context.select<ThemeProvider?, CardSkinReward?>(
      (provider) => provider?.activeCardSkin,
    );
    final hasCardSkin =
        activeCardSkin != null &&
        activeCardSkin.id != ThemeProvider.defaultCardSkinId;
    final themeBorder = surfaceStyle?.cardBorder;
    // AppSurfaceStyle.ios suppresses cardBorder because it relies on cardShadow;
    // supply a hairline border here so the flat summary bar keeps a crisp edge.
    final hasEmptyThemeBorder =
        themeBorder != null &&
        themeBorder.top == BorderSide.none &&
        themeBorder.right == BorderSide.none &&
        themeBorder.bottom == BorderSide.none &&
        themeBorder.left == BorderSide.none;
    final flatBorderColor = isDark
        ? cs.outlineVariant.withValues(alpha: 0.18)
        : (Color.lerp(DesignTokens.defaultBorder, cs.outlineVariant, 0.35) ??
                  DesignTokens.defaultBorder)
              .withValues(alpha: 0.72);
    final flatBorder = !hasCardSkin && hasEmptyThemeBorder
        ? Border.all(color: flatBorderColor, width: 0.5)
        : null;
    final dividerColor = cs.outlineVariant.withValues(alpha: 0.26);
    final cells = <Widget>[
      for (final metric in metrics) _TodaySummaryMetricTile(data: metric),
      ?trailingCustomCell,
    ];

    return AppSurfaceCard(
      key: const ValueKey('today_summary_bar'),
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      border: flatBorder,
      elevation: 0,
      boxShadow: const [],
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          fontFeatures: [FontFeature.tabularFigures()],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = constraints.maxWidth;
            const cellHorizontalPadding = 16.0;
            const titleIconReserve = 17.0;
            final titleStyle = theme.textTheme.bodySmall?.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.normal,
            );
            final valueStyle = theme.textTheme.bodyMedium?.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.normal,
            );
            final trendSampleStyle = const TextStyle(fontSize: 11);

            var requiredCellWidth = 0.0;
            for (final metric in metrics) {
              final titleW =
                  titleIconReserve +
                  _measureTodayTextWidthCached(
                    context,
                    metric.title,
                    titleStyle,
                  );
              final valueW = _measureTodayTextWidthCached(
                context,
                metric.value,
                valueStyle,
              );
              requiredCellWidth = math.max(
                requiredCellWidth,
                cellHorizontalPadding + math.max(titleW, valueW) + 2.0,
              );
            }
            if (trailingCustomCell != null) {
              final scoreLabelW =
                  titleIconReserve +
                  _measureTodayTextWidthCached(
                    context,
                    I18n.tr('today.productivity.score'),
                    titleStyle,
                  );
              final trendSampleText =
                  '+100${I18n.current == AppLocale.en ? ' ' : ''}${I18n.tr('today.unit.point')}';
              final trendFlatText = I18n.tr('today.productivity.flat');
              final trendW =
                  14.0 +
                  math.max(
                    _measureTodayTextWidthCached(
                      context,
                      trendSampleText,
                      trendSampleStyle,
                    ),
                    _measureTodayTextWidthCached(
                      context,
                      trendFlatText,
                      trendSampleStyle,
                    ),
                  );
              requiredCellWidth = math.max(
                requiredCellWidth,
                cellHorizontalPadding + math.max(scoreLabelW, trendW) + 2.0,
              );
            }

            final fitsFour =
                !availableWidth.isFinite ||
                availableWidth >= (requiredCellWidth * 4 + 3.0);
            final fitsTwo =
                !availableWidth.isFinite ||
                availableWidth >= (requiredCellWidth * 2 + 1.0);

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

            if (fitsFour && cells.length == 4) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: cells[0]),
                    verticalDivider,
                    Expanded(child: cells[1]),
                    verticalDivider,
                    Expanded(child: cells[2]),
                    verticalDivider,
                    Expanded(child: cells[3]),
                  ],
                ),
              );
            }

            if (fitsTwo && cells.length == 4) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: cells[0]),
                        verticalDivider,
                        Expanded(child: cells[1]),
                      ],
                    ),
                  ),
                  horizontalDivider,
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: cells[2]),
                        verticalDivider,
                        Expanded(child: cells[3]),
                      ],
                    ),
                  ),
                ],
              );
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cells.length; i++) ...[
                  cells[i],
                  if (i < cells.length - 1) horizontalDivider,
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TodaySummaryMetricTile extends StatelessWidget {
  final _TodaySummaryMetricData data;

  const _TodaySummaryMetricTile({required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final foregroundAccent = appReadableForeground(cs.surface, data.accent);
    return InkWell(
      onTap: data.onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(data.icon, size: 13, color: foregroundAccent),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      data.title,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.84),
                        fontWeight: FontWeight.normal,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                data.value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 16,
                  color: cs.onSurface,
                  fontWeight: FontWeight.normal,
                  height: 1.15,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TodayQuickAddRow extends StatefulWidget {
  final DateTime todayKey;

  const _TodayQuickAddRow({required this.todayKey});

  @override
  State<_TodayQuickAddRow> createState() => _TodayQuickAddRowState();
}

class _TodayQuickAddRowState extends State<_TodayQuickAddRow> {
  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _editing = false;
  bool _submitting = false;
  AuthProvider? _draftAuth;
  Object? _draftAccount;
  SettingsActionOrigin? _draftOrigin;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.watch<AuthProvider?>();
    final account = (
      auth?.sessionGeneration,
      auth?.state.userId,
      auth?.state.isLoggedIn,
      AccountLocalDataCleaner.accountDataGeneration,
    );
    if (!identical(_draftAuth, auth) || _draftAccount != account) {
      _draftAuth = auth;
      _draftAccount = account;
      _draftOrigin = null;
      _ctrl.clear();
      _editing = false;
      _submitting = false;
      _focusNode.unfocus();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _openEditor() {
    _draftOrigin = SettingsActionOrigin(context);
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editing) _focusNode.requestFocus();
    });
  }

  void _cancel() {
    _ctrl.clear();
    if (mounted) setState(() => _editing = false);
  }

  Future<void> _submit() async {
    final raw = _ctrl.text.trim();
    final origin = _draftOrigin;
    if (raw.isEmpty || _submitting || origin == null || !origin.isCurrent()) {
      return;
    }
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    final todoProvider = context.read<TodoProvider?>();
    final shareProvider = context.read<ShareProvider?>();
    final authProvider = context.read<AuthProvider?>();
    if (todoProvider == null) return;
    if (!(shareProvider?.canEdit('private') ?? true)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(TodayUiCopy.readOnlyActionMessage('创建任务')),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final actionNow = DateTime.now();
      final draft = SmartTodoDraftBuilder.fromText(raw, now: actionNow);
      final userId = authProvider?.state.userId;
      final todo = draft.toTodo(createdBy: userId, updatedBy: userId);
      if (draft.hasReminder) {
        final ready = await preflightTodoReminderSave(
          context,
          todo: todo,
          accountGeneration: generation,
          issueTitleBuilder: () => TodoBoardUiCopy.reminderRegisterFailed,
        );
        if (!ready || !origin.isCurrent()) return;
      }
      if (!origin.isCurrent()) return;
      final result = await todoProvider.addTodoWithResult(
        todo,
        waitForReminderSync: draft.hasReminder,
        reportReminderScheduleFailure: draft.hasReminder,
        canWrite: () => origin.isCurrent(checkRoute: false),
      );
      if (!mounted || !origin.isCurrent()) return;
      final issue = result?.issue ??
          (draft.hasReminder ? todoProvider.lastReminderScheduleIssue : null);
      if (issue != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: ValueListenableBuilder<AppLocale>(
              valueListenable: I18n.localeListenable,
              builder: (_, _, _) =>
                  Text(TodoBoardUiCopy.localSavedWithoutReminder(issue)),
            ),
          ),
        );
      }
      if (!mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      _ctrl.clear();
      setState(() => _editing = false);
    } catch (error, stack) {
      debugPrint('[Today] quick add failed: $error\n$stack');
      if (!mounted || !origin.isCurrent()) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: ValueListenableBuilder<AppLocale>(
            valueListenable: I18n.localeListenable,
            builder: (_, _, _) => Text(TodoBoardUiCopy.createFailed),
          ),
        ),
      );
    } finally {
      if (mounted && identical(_draftOrigin, origin)) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final addPrompt = I18n.current == AppLocale.en
        ? "Add today's task"
        : '添加今日待办';
    final submitLabel = I18n.current == AppLocale.en ? 'Add' : '添加';

    if (!_editing) {
      return InkWell(
        key: const ValueKey('today_todo_quick_add_button'),
        onTap: _openEditor,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(Icons.add_rounded, size: 17, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    addPrompt,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13.5,
                      color: cs.primary,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 8, 6),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('today_todo_quick_add_field'),
              controller: _ctrl,
              focusNode: _focusNode,
              enabled: !_submitting,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.normal,
              ),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: I18n.tr('quick.todo.hint'),
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.65),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          IconButton(
            onPressed: _submitting ? null : _cancel,
            tooltip: I18n.tr('action.cancel'),
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: cs.onSurfaceVariant,
            ),
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            padding: EdgeInsets.zero,
          ),
          TextButton(
            onPressed: _submitting ? null : _submit,
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              foregroundColor: cs.primary,
            ),
            child: _submitting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    submitLabel,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TodayHabitsSection extends StatelessWidget {
  final List<Habit> habits;
  final int doneCount;
  final DateTime now;
  final VoidCallback onOpenList;
  final ValueChanged<String> onOpenHabit;

  const _TodayHabitsSection({
    required this.habits,
    required this.doneCount,
    required this.now,
    required this.onOpenList,
    required this.onOpenHabit,
  });

  Future<void> _toggleCheckIn(BuildContext context, Habit habit) async {
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    final habitP = context.read<HabitProvider>();
    if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
      return;
    }
    final current = habitP.habits.where((item) => item.id == habit.id).firstOrNull;
    if (current == null || !current.isActiveToday()) return;
    habit = current;
    if (habit.kind == HabitKind.positive && habit.isCompletedToday()) {
      if (habit.todayCount() > 0) {
        await habitP.decrementHabit(habit.id);
      }
      return;
    }
    if (habit.kind == HabitKind.positive &&
        habit.hasFlexRule &&
        habit.todayCount() >= habit.targetCount) {
      return;
    }
    await habitP.incrementHabit(habit.id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isEn = I18n.current == AppLocale.en;
    final title = isEn ? "Today's Habits" : '今日习惯';
    final subtitle = '$doneCount/${habits.length} ${I18n.tr('today.completed')}';
    final visibleHabits = habits.take(8).toList(growable: false);
    final dividerColor = cs.outlineVariant.withValues(alpha: 0.24);

    return AppSurfaceCard(
      key: const ValueKey('today_habits_section'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TodaySectionHeader(
            title: title,
            subtitle: subtitle,
            actionLabel: I18n.tr('today.view'),
            onAction: onOpenList,
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
            titleStyle: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 14,
              height: 1.25,
              fontWeight: FontWeight.normal,
              color: cs.onSurface,
            ),
            actionTextStyle: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.normal,
            ),
          ),
          for (var i = 0; i < visibleHabits.length; i++) ...[
            _TodayHabitCheckInRow(
              habit: visibleHabits[i],
              now: now,
              onOpen: () => onOpenHabit(visibleHabits[i].id),
              onCheckIn: () => _toggleCheckIn(context, visibleHabits[i]),
            ),
            if (i < visibleHabits.length - 1)
              Divider(
                height: 1,
                thickness: 0.5,
                indent: 56,
                endIndent: 16,
                color: dividerColor,
              ),
          ],
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _TodayHabitCheckInRow extends StatelessWidget {
  final Habit habit;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback onCheckIn;

  const _TodayHabitCheckInRow({
    required this.habit,
    required this.now,
    required this.onOpen,
    required this.onCheckIn,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isEn = I18n.current == AppLocale.en;
    final isNegative = habit.kind == HabitKind.negative;
    final isDone = habit.isCompletedToday();
    final todayCount = habit.todayCount();
    final accent = Color(habit.colorValue);
    final readableAccent = appReadableForeground(cs.surface, accent);

    final metaParts = <String>[
      if (isNegative)
        '$todayCount ${I18n.tr('habit.unit.times')}'
      else if (habit.targetCount > 1 || habit.hasFlexRule)
        habit.formatCountForDate(now),
      if (habit.currentStreak > 0)
        isEn
            ? '${habit.currentStreak}d streak'
            : '连续 ${habit.currentStreak} 天',
    ];
    final metaText = metaParts.join(' · ');

    final checkLabel = isNegative
        ? (isEn ? '+1' : '+1')
        : isDone
        ? (isEn ? 'Done' : '已打卡')
        : (habit.targetCount > 1 ? '+1' : (isEn ? 'Check' : '打卡'));

    final actionFill = isDone && !isNegative
        ? cs.primary.withValues(alpha: 0.12)
        : cs.surfaceContainerHighest.withValues(alpha: 0.45);
    final actionBorder = isDone && !isNegative
        ? cs.primary.withValues(alpha: 0.28)
        : cs.outlineVariant.withValues(alpha: 0.28);
    final actionForeground = isDone && !isNegative ? cs.primary : cs.onSurface;

    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 7, 12, 7),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
              ),
              child: Icon(
                habitDisplayIconFor(habit),
                size: 16,
                color: readableAccent,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    habit.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 14,
                      color: isDone && !isNegative
                          ? cs.onSurface.withValues(alpha: 0.56)
                          : cs.onSurface,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                  if (metaText.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      metaText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.8),
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: '${habit.name} $checkLabel',
              child: InkWell(
                key: ValueKey('today_habit_checkin_${habit.id}'),
                onTap:
                    !isNegative &&
                        habit.hasFlexRule &&
                        !isDone &&
                        todayCount >= habit.targetCount
                    ? null
                    : onCheckIn,
                borderRadius: BorderRadius.circular(999),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: actionFill,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: actionBorder, width: 0.55),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isDone && !isNegative
                                ? Icons.check_circle_rounded
                                : Icons.check_rounded,
                            size: 14,
                            color: actionForeground,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            checkLabel,
                            style: TextStyle(
                              fontSize: 12,
                              color: actionForeground,
                              fontWeight: FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TodaySectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;
  final TextStyle? titleStyle;
  final TextStyle? actionTextStyle;

  const _TodaySectionHeader({
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.fromLTRB(16, 10, 12, 4),
    this.titleStyle,
    this.actionTextStyle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final opaqueBackdrop = Color.alphaBlend(
      theme.scaffoldBackgroundColor,
      isDark ? const Color(0xFF121212) : Colors.white,
    );
    final cardSurface = Color.alphaBlend(
      appSurfaceStyleOf(context)?.cardFillColor ?? cs.surface,
      opaqueBackdrop,
    );
    final actionForeground = appReadableForeground(cardSurface, cs.primary);
    final titleColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style:
              titleStyle ??
              appSecondaryMenuItemTextStyle(context).copyWith(
                color: cs.onSurface,
                fontSize: DesignTokens.fontSizeMd,
                height: 1.25,
                fontWeight: FontWeight.normal,
              ),
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: appSecondaryControlLabelStyle(
              context,
            ).copyWith(color: appSecondaryDescriptionColor(context)),
          ),
        ],
      ],
    );
    final action = onAction == null || actionLabel == null
        ? null
        : TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: actionForeground,
              textStyle:
                  actionTextStyle ??
                  theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.normal,
                  ),
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    actionLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.chevron_right, size: 16, color: actionForeground),
              ],
            ),
          );
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (action == null) return titleColumn;
          if (constraints.maxWidth < 290) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                titleColumn,
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                    child: action,
                  ),
                ),
              ],
            );
          }

          return Row(
            crossAxisAlignment: (subtitle == null || subtitle!.isEmpty)
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Expanded(child: titleColumn),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: (constraints.maxWidth * 0.42).clamp(96.0, 180.0),
                ),
                child: action,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TodayScheduleSection extends StatelessWidget {
  final List<CalendarEvent> events;
  final VoidCallback onOpenCalendar;

  const _TodayScheduleSection({
    required this.events,
    required this.onOpenCalendar,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isEn = I18n.current == AppLocale.en;
    final visible = events.take(5).toList(growable: false);

    return AppSurfaceCard(
      key: const ValueKey('today_schedule_section'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TodaySectionHeader(
            title: isEn ? "Today's Schedule" : '今日日程',
            subtitle: '${events.length} ${I18n.tr('today.unit.item')}',
            actionLabel: I18n.tr('today.view'),
            onAction: onOpenCalendar,
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
            titleStyle: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 14,
              height: 1.25,
              fontWeight: FontWeight.normal,
              color: cs.onSurface,
            ),
            actionTextStyle: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.normal,
            ),
          ),
          for (final event in visible)
            ListTile(
              dense: true,
              leading: SizedBox(
                width: 24,
                child: Center(
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: event.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              minLeadingWidth: 24,
              horizontalTitleGap: 8,
              title: Text(
                event.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.normal,
                ),
              ),
              subtitle: event.subtitle != null && event.subtitle!.isNotEmpty
                  ? Text(
                      event.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                      ),
                    )
                  : null,
              trailing: Text(
                event.time != null
                    ? I18nDateFormat.timeOfDay(
                        hour: event.time!.hour,
                        minute: event.time!.minute,
                      )
                    : (isEn ? 'All day' : '全天'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              onTap: onOpenCalendar,
            ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _TodayProductivitySection extends StatefulWidget {
  final VoidCallback onTap;
  final ReportComparison Function({
    required TodoProvider todoP,
    required HabitProvider habitP,
    required PomodoroProvider pomoP,
    required int pomodoroRevision,
    required int pomodoroCount,
    required TimeAuditProvider timeAudit,
    required int timeAuditRevision,
    required DateTime todayKey,
  }) resolveComparison;
  final bool compactCell;

  const _TodayProductivitySection({
    required this.onTap,
    required this.resolveComparison,
    this.compactCell = true,
  });

  @override
  State<_TodayProductivitySection> createState() =>
      _TodayProductivitySectionState();
}

class _TodayProductivitySectionState extends State<_TodayProductivitySection> {
  TimeAuditProvider? _listenedTimeAudit;
  int _timeAuditRevision = 0;

  void _onTimeAuditChanged() {
    _timeAuditRevision++;
  }

  @override
  void dispose() {
    _listenedTimeAudit?.removeListener(_onTimeAuditChanged);
    _listenedTimeAudit = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final todoP = context.watch<TodoProvider>();
    final habitP = context.watch<HabitProvider>();
    final (pomoRevision, pomoCount) = context.select<PomodoroProvider, (int, int)>(
      (provider) => (provider.persistedRevision, provider.sessions.length),
    );
    final pomoP = context.read<PomodoroProvider>();
    final timeAudit = context.watch<TimeAuditProvider>();
    if (!identical(_listenedTimeAudit, timeAudit)) {
      _listenedTimeAudit?.removeListener(_onTimeAuditChanged);
      _listenedTimeAudit = timeAudit;
      timeAudit.addListener(_onTimeAuditChanged);
      _timeAuditRevision++;
    }

    final now = DateTime.now();
    final todayKey = DateTime(now.year, now.month, now.day);
    final comparison = widget.resolveComparison(
      todoP: todoP,
      habitP: habitP,
      pomoP: pomoP,
      pomodoroRevision: pomoRevision,
      pomodoroCount: pomoCount,
      timeAudit: timeAudit,
      timeAuditRevision: _timeAuditRevision,
      todayKey: todayKey,
    );
    return _TodayProductivityCard(
      comparison: comparison,
      onTap: widget.onTap,
      compactCell: widget.compactCell,
    );
  }
}

class _TodayProductivityCard extends StatelessWidget {
  final ReportComparison comparison;
  final VoidCallback onTap;
  final bool compactCell;

  const _TodayProductivityCard({
    required this.comparison,
    required this.onTap,
    this.compactCell = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final scoreDelta = comparison.productivityScore.difference.round();
    final trendColor = _trendColor(cs, comparison.productivityScore.direction);
    final unitSpacer = I18n.current == AppLocale.en ? ' ' : '';
    final trendText = scoreDelta == 0
        ? I18n.tr('today.productivity.flat')
        : '${scoreDelta > 0 ? '+' : ''}$scoreDelta$unitSpacer${I18n.tr('today.unit.point')}';
    final scoreText = comparison.current.productivityScore.toString();

    if (compactCell) {
      return InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.insights_outlined,
                      size: 13,
                      color: appReadableForeground(cs.surface, cs.primary),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        I18n.tr('today.productivity.score'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.84),
                          fontWeight: FontWeight.normal,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      scoreText,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 16,
                        color: cs.onSurface,
                        fontWeight: FontWeight.normal,
                        height: 1.15,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _trendIcon(comparison.productivityScore.direction),
                          color: trendColor,
                          size: 12,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          trendText,
                          style: TextStyle(
                            fontSize: 11,
                            color: trendColor,
                            fontWeight: FontWeight.normal,
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    final completionRate = (comparison.current.todoCompletionRate * 100)
        .round();
    final focusMinutes = comparison.current.focusMinutes;
    final habitCheckIns = comparison.current.habitCheckIns;
    final scoreProgress =
        (comparison.current.productivityScore.clamp(0, 100)) / 100.0;
    final metaLine =
        '${I18n.tr('today.productivity.completion_rate')} $completionRate% · '
        '${I18n.tr('nav.focus')} $focusMinutes$unitSpacer${I18n.tr('unit.min')} · '
        '${I18n.tr('nav.habit')} $habitCheckIns$unitSpacer${I18n.tr('today.unit.times')}';

    return AppSurfaceCard(
      onTap: onTap,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  I18n.tr('today.productivity.weekly'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    color: cs.onSurface,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ),
              Icon(
                _trendIcon(comparison.productivityScore.direction),
                color: trendColor,
                size: 15,
              ),
              const SizedBox(width: 4),
              Text(
                trendText,
                style: TextStyle(
                  fontSize: 12.5,
                  color: trendColor,
                  fontWeight: FontWeight.normal,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 17,
                color: cs.onSurface.withValues(alpha: 0.38),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                scoreText,
                style: TextStyle(
                  fontSize: 18,
                  color: cs.primary,
                  fontWeight: FontWeight.normal,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                I18n.tr('today.productivity.score'),
                style: TextStyle(
                  fontSize: 12,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: scoreProgress,
              minHeight: 4,
              color: cs.primary,
              backgroundColor: cs.primary.withValues(alpha: 0.12),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            metaLine,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12,
              color: cs.onSurfaceVariant.withValues(alpha: 0.8),
              fontWeight: FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Color _trendColor(ColorScheme cs, ReportTrendDirection direction) =>
      switch (direction) {
        ReportTrendDirection.up => appReadableForeground(
          cs.surface,
          DesignTokens.defaultSuccess,
        ),
        ReportTrendDirection.down => appReadableForeground(
          cs.surface,
          DesignTokens.defaultError,
        ),
        ReportTrendDirection.flat => cs.onSurface.withValues(alpha: 0.62),
      };

  IconData _trendIcon(ReportTrendDirection direction) => switch (direction) {
    ReportTrendDirection.up => Icons.trending_up,
    ReportTrendDirection.down => Icons.trending_down,
    ReportTrendDirection.flat => Icons.trending_flat,
  };
}

bool _todoHasVisibleSubtitle(TodoItem todo, DateTime now) {
  if (todo.isCompleted) return false;
  final visual = CompletionVisibilityPolicy.visualState(todo);
  if (visual != TodoVisualState.normal) return true;
  if (todo.subtasks.isNotEmpty) return true;
  if (todo.listGroupName?.trim().isNotEmpty ?? false) return true;
  final due = todo.dueDate;
  if (due == null) return true;
  if (!CompletionVisibilityPolicy.isDateOnly(due)) return true;
  return due.year != now.year || due.month != now.month || due.day != now.day;
}

class _TodoTodaySubtitle extends StatelessWidget {
  final TodoItem todo;

  const _TodoTodaySubtitle({required this.todo});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    if (!_todoHasVisibleSubtitle(todo, now)) {
      return const SizedBox.shrink();
    }
    final visual = CompletionVisibilityPolicy.visualState(todo);
    final showStatusPill =
        visual != TodoVisualState.normal && visual != TodoVisualState.completed;
    final subtasks = todo.subtasks.take(3).toList();
    final due = todo.dueDate;
    final hasNoDueDate = due == null;
    final hasTime = due != null && !CompletionVisibilityPolicy.isDateOnly(due);
    final hasOtherDay =
        due != null &&
        !hasTime &&
        (due.year != now.year || due.month != now.month || due.day != now.day);
    final hasListGroup = todo.listGroupName?.trim().isNotEmpty ?? false;
    final cs = Theme.of(context).colorScheme;
    final dueColor = visual == TodoVisualState.overdue
        ? cs.error
        : cs.onSurfaceVariant;
    final metaWidgets = <Widget>[
      if (showStatusPill) _TodayTodoStatusPill(visual: visual),
      if (hasTime)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.schedule_rounded, size: 12, color: dueColor),
            const SizedBox(width: 3),
            Text(
              I18nDateFormat.time(due),
              style: TextStyle(fontSize: 12, color: dueColor),
            ),
          ],
        )
      else if (hasOtherDay)
        Text(
          I18nDateFormat.monthDay(due),
          style: TextStyle(fontSize: 12, color: dueColor),
        )
      else if (hasNoDueDate)
        const _TodayNoDueDateLabel(),
      if (hasListGroup) _TodoListTemplateLabel(todo: todo),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (metaWidgets.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: metaWidgets,
            ),
          if (metaWidgets.isNotEmpty && subtasks.isNotEmpty)
            const SizedBox(height: 3),
          for (final subtask in subtasks)
            Row(
              children: [
                Icon(
                  subtask.isCompleted
                      ? Icons.check_circle_outline
                      : Icons.subdirectory_arrow_right,
                  size: 12,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    subtask.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _TodayNoDueDateLabel extends StatelessWidget {
  const _TodayNoDueDateLabel();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Text(
      I18n.tr('today.no_due_date'),
      style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
    );
  }
}

class _TodayTodoStatusPill extends StatelessWidget {
  final TodoVisualState visual;

  const _TodayTodoStatusPill({required this.visual});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (label, icon, color) = switch (visual) {
      TodoVisualState.completed => (
        I18n.tr('today.completed'),
        Icons.check_circle_outline,
        cs.tertiary,
      ),
      TodoVisualState.overdue => (
        I18n.tr('todo.status.overdue'),
        Icons.priority_high_rounded,
        cs.error,
      ),
      TodoVisualState.dueSoon => (
        I18n.tr('todo.status.due_soon'),
        Icons.alarm_outlined,
        DesignTokens.defaultWarning,
      ),
      _ => (
        I18n.tr('todo.status.normal'),
        Icons.radio_button_unchecked,
        cs.onSurfaceVariant,
      ),
    };
    final foreground = appReadableForeground(
      Color.alphaBlend(color.withValues(alpha: 0.10), cs.surface),
      color,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.24), width: 0.55),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 10, color: foreground),
            const SizedBox(width: 3),
            Text(label, style: TextStyle(fontSize: 10, color: foreground)),
          ],
        ),
      ),
    );
  }
}

class _TodoTemplateVisual {
  final IconData icon;
  final Color color;
  final String key;

  const _TodoTemplateVisual({
    required this.icon,
    required this.color,
    required this.key,
  });
}

TodoListTemplate? _todoListTemplateFor(String? name) {
  final target = name?.trim();
  if (target == null || target.isEmpty) return null;
  for (final template in TodoListTemplates.all) {
    if (template.name == target) return template;
  }
  return null;
}

_TodoTemplateVisual _todoTemplateVisual(BuildContext context, TodoItem todo) {
  final template = _todoListTemplateFor(todo.listGroupName);
  if (template != null) {
    return _TodoTemplateVisual(
      icon: template.icon,
      color: template.color,
      key: template.name,
    );
  }
  return _TodoTemplateVisual(
    icon: _todoQuadrantIcon(todo.quadrant),
    color: _todoQuadrantColor(todo.quadrant),
    key: 'quadrant_${todo.quadrant.index}',
  );
}

IconData _todoQuadrantIcon(EisenhowerQuadrant quadrant) {
  return switch (quadrant) {
    EisenhowerQuadrant.urgentImportant => Icons.priority_high_outlined,
    EisenhowerQuadrant.notUrgentImportant => Icons.flag_outlined,
    EisenhowerQuadrant.urgentNotImportant => Icons.bolt_outlined,
    EisenhowerQuadrant.notUrgentNotImportant => Icons.checklist_rounded,
  };
}

Color _todoQuadrantColor(EisenhowerQuadrant quadrant) {
  return switch (quadrant) {
    EisenhowerQuadrant.urgentImportant => const Color(0xFFE53935),
    EisenhowerQuadrant.notUrgentImportant => const Color(0xFFF6A339),
    EisenhowerQuadrant.urgentNotImportant => const Color(0xFF42A5F5),
    EisenhowerQuadrant.notUrgentNotImportant => const Color(0xFF8E8E8E),
  };
}

class _TodoListTemplateLabel extends StatelessWidget {
  final TodoItem todo;

  const _TodoListTemplateLabel({required this.todo});

  @override
  Widget build(BuildContext context) {
    final label = todo.listGroupName?.trim();
    if (label == null || label.isEmpty) return const SizedBox.shrink();
    final template = _todoListTemplateFor(label);
    final cs = Theme.of(context).colorScheme;
    final color = template?.color ?? cs.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          template?.icon ?? Icons.folder_outlined,
          key: ValueKey('today_todo_list_icon_${template?.name ?? 'custom'}'),
          size: 11,
          color: color,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: color),
          ),
        ),
      ],
    );
  }
}

class _TodoTemplateAvatar extends StatelessWidget {
  final TodoItem todo;
  final String keyPrefix;
  final double radius;
  final double iconSize;
  final bool compactDot;

  const _TodoTemplateAvatar({
    required this.todo,
    required this.keyPrefix,
    this.radius = 14,
    this.iconSize = 16,
    this.compactDot = false,
  });

  @override
  Widget build(BuildContext context) {
    final visual = _todoTemplateVisual(context, todo);
    if (compactDot) {
      final cs = Theme.of(context).colorScheme;
      final hasList = todo.listGroupName?.trim().isNotEmpty ?? false;
      final dotColor = todo.isCompleted
          ? cs.outlineVariant.withValues(alpha: 0.65)
          : switch (todo.priority) {
              TodoPriority.urgent => cs.error,
              TodoPriority.high => const Color(0xFFF59E0B),
              TodoPriority.medium => cs.primary,
              _ => hasList
                  ? visual.color
                  : cs.onSurfaceVariant.withValues(alpha: 0.35),
            };
      return Container(
        key: ValueKey('${keyPrefix}_${visual.key}'),
        width: 6,
        height: 6,
        decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
      );
    }
    return CircleAvatar(
      key: ValueKey('${keyPrefix}_${visual.key}'),
      radius: radius,
      backgroundColor: visual.color.withValues(alpha: 0.13),
      child: Icon(visual.icon, size: iconSize, color: visual.color),
    );
  }
}

class _TodayTodoLeading extends StatelessWidget {
  static const double width = 44;
  static const double height = 44;
  static const double touchTargetSize = 44;
  static const double statusButtonSize = 24;

  final Color? statusColor;
  final bool isCompleted;
  final Color? completedCheckColor;
  final ValueChanged<bool?>? onChanged;

  const _TodayTodoLeading({
    required this.statusColor,
    required this.isCompleted,
    required this.completedCheckColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Center(
        child: _TodayTodoStatusToggle(
          color: statusColor,
          isCompleted: isCompleted,
          completedCheckColor: completedCheckColor,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _TodayTodoTitleLine extends StatelessWidget {
  final TodoItem todo;
  final String title;
  final Color? titleColor;
  final bool completed;
  final bool overdue;
  final String iconKeyPrefix;
  final bool allowTitleWrap;

  const _TodayTodoTitleLine({
    required this.todo,
    required this.title,
    required this.completed,
    required this.overdue,
    required this.iconKeyPrefix,
    this.titleColor,
    this.allowTitleWrap = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final effectiveColor = titleColor ?? (overdue ? cs.error : cs.onSurface);
    final titleStyle = TextStyle(
      color: effectiveColor,
      decoration: completed ? TextDecoration.lineThrough : null,
      fontWeight: FontWeight.normal,
    );
    final useCompactDot = iconKeyPrefix == 'today_todo_template_icon';
    final avatar = _TodoTemplateAvatar(
      todo: todo,
      keyPrefix: iconKeyPrefix,
      radius: 10,
      iconSize: 12,
      compactDot: useCompactDot,
    );
    final leadingWidth = useCompactDot ? 6.0 : 20.0;
    final leadingGap = useCompactDot ? 8.0 : 7.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final textScaler = MediaQuery.textScalerOf(context);
        final titleTextWidth = _measureTodayTextWidthCached(
          context,
          title,
          titleStyle,
        );
        final badgeWidth = overdue ? _overdueBadgeEstimatedWidth(context) : 0.0;
        final minTitleReserve = math.min(
          titleTextWidth,
          textScaler.scale(14.0) * 4.0,
        );
        final singleLineFits = !overdue ||
            !maxWidth.isFinite ||
            maxWidth >=
                leadingWidth +
                    leadingGap +
                    minTitleReserve +
                    6.0 +
                    badgeWidth +
                    1.0;
        final wrapTitle = allowTitleWrap || !singleLineFits;
        final titleWidget = Text(
          title,
          maxLines: wrapTitle ? null : 1,
          softWrap: wrapTitle,
          overflow: wrapTitle ? TextOverflow.visible : TextOverflow.ellipsis,
          style: titleStyle,
        );
        final titleRow = Row(
          crossAxisAlignment: wrapTitle
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            useCompactDot && wrapTitle
                ? Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: avatar,
                  )
                : avatar,
            SizedBox(width: leadingGap),
            Expanded(child: titleWidget),
            if (overdue && singleLineFits) ...[
              const SizedBox(width: 6),
              _OverdueReminderBadge(color: cs.error),
            ],
          ],
        );
        if (!overdue || singleLineFits) {
          return titleRow;
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            titleRow,
            const SizedBox(height: 4),
            _OverdueReminderBadge(color: cs.error),
          ],
        );
      },
    );
  }
}

class _TodayTodoStatusToggle extends StatelessWidget {
  final Color? color;
  final bool isCompleted;
  final Color? completedCheckColor;
  final ValueChanged<bool?>? onChanged;

  const _TodayTodoStatusToggle({
    required this.color,
    required this.isCompleted,
    required this.completedCheckColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = color ?? cs.primary;
    final background = isCompleted ? accent : cs.surface;
    final foreground = completedCheckColor ?? cs.onPrimary;
    final enabled = onChanged != null;
    return Semantics(
      button: true,
      checked: isCompleted,
      label: isCompleted
          ? TodayUiCopy.markAsIncomplete
          : TodayUiCopy.markAsComplete,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? () => onChanged?.call(!isCompleted) : null,
          child: SizedBox(
            width: _TodayTodoLeading.touchTargetSize,
            height: _TodayTodoLeading.touchTargetSize,
            child: Center(
              child: Container(
                width: _TodayTodoLeading.statusButtonSize,
                height: _TodayTodoLeading.statusButtonSize,
                decoration: ShapeDecoration(
                  color: background,
                  shape: CircleBorder(
                    side: BorderSide(
                      color: accent.withValues(
                        alpha: isCompleted ? 0.24 : (enabled ? 0.62 : 0.30),
                      ),
                      width: 0.6,
                    ),
                  ),
                ),
                child: isCompleted
                    ? Icon(Icons.check_rounded, size: 15, color: foreground)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TodayTodoSwipeTile extends StatefulWidget {
  final TodoItem todo;
  final VoidCallback onToggle;
  final VoidCallback onOpen;
  final Widget? leading;
  final String? title;
  final Color? titleColor;
  final Color? completedTextColor;
  final Widget? subtitle;
  final Widget? trailing;
  final Color? tileBackground;
  final Color? tileBorderColor;
  final bool showStatusDecoration;
  final String iconKeyPrefix;
  final bool showOverdueBadge;
  final double? trailingLayoutWidth;
  final bool? canEdit;

  const _TodayTodoSwipeTile({
    super.key,
    required this.todo,
    required this.onToggle,
    required this.onOpen,
    this.leading,
    this.title,
    this.titleColor,
    this.completedTextColor,
    this.subtitle,
    this.trailing,
    this.tileBackground,
    this.tileBorderColor,
    this.showStatusDecoration = true,
    this.iconKeyPrefix = 'today_todo_template_icon',
    this.showOverdueBadge = false,
    this.trailingLayoutWidth,
    this.canEdit,
  });

  @override
  State<_TodayTodoSwipeTile> createState() => _TodayTodoSwipeTileState();
}

class _TodayTodoSwipeTileState extends State<_TodayTodoSwipeTile> {
  static const double _swipeActionWidth = 56;
  static const double _swipeOpenThreshold = 30;

  double _swipeOffset = 0;
  bool _dragging = false;

  bool get _swipeOpen => _swipeOffset > 0;
  bool get _swipeActive => _swipeOffset > 0;

  @override
  void didUpdateWidget(covariant _TodayTodoSwipeTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.todo.id != oldWidget.todo.id) {
      _swipeOffset = 0;
      _dragging = false;
    }
  }

  void _closeSwipe() {
    if (!_swipeOpen || !mounted) return;
    setState(() => _swipeOffset = 0);
  }

  void _showReadOnlyMessage(String action) {
    _closeSwipe();
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (context, locale, _) =>
              Text(TodayUiCopy.readOnlyActionMessage(action, locale)),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  bool _canDelete(_TodayTodoDeleteOrigin origin, {bool checkRoute = true}) =>
      mounted &&
      widget.todo.id == origin.id &&
      widget.todo.workspaceId == origin.workspaceId &&
      origin.isCurrent(checkRoute: checkRoute);

  Future<void> _confirmDelete(_TodayTodoDeleteOrigin origin) async {
    if (!_canDelete(origin)) return;
    _closeSwipe();
    ModalRoute<dynamic>? dialogRoute;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final route = ModalRoute.of(dialogCtx);
        dialogRoute = route;
        bool canClose() =>
            dialogCtx.mounted &&
            route?.isActive == true &&
            route?.isCurrent == true;
        return ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (context, locale, _) => AppDialog(
            icon: const Icon(Icons.delete_outline),
            title: Text(TodayUiCopy.deleteTaskTitle(locale)),
            content: Text(TodayUiCopy.deleteTaskContent(origin.title, locale)),
            actions: [
              TextButton(
                onPressed: () {
                  if (canClose()) Navigator.of(dialogCtx).pop(false);
                },
                child: Text(I18n.tr('action.cancel')),
              ),
              FilledButton(
                onPressed: () {
                  if (canClose() && _canDelete(origin, checkRoute: false)) {
                    Navigator.of(dialogCtx).pop(true);
                  }
                },
                child: Text(I18n.tr('action.delete')),
              ),
            ],
          ),
        );
      },
    );
    await dialogRoute?.completed;
    if (confirmed == true && _canDelete(origin)) {
      await origin.todos.deleteTodo(origin.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final providedCanEdit = widget.canEdit;
    if (providedCanEdit != null) {
      return _buildWithPermission(context, providedCanEdit);
    }
    return _TodayTodoTilePermissionScope(
      workspaceId: widget.todo.workspaceId,
      builder: (canEdit) => _buildWithPermission(context, canEdit),
    );
  }

  Widget _buildWithPermission(BuildContext context, bool canEdit) {
    final deleteOrigin = _TodayTodoDeleteOrigin(context, widget.todo);
    final toggleTodo = widget.onToggle;
    final cs = Theme.of(context).colorScheme;
    final todo = widget.todo;
    final visual = CompletionVisibilityPolicy.visualState(todo);
    final isCompleted = visual == TodoVisualState.completed;
    final isOverdue = visual == TodoVisualState.overdue;
    final templateVisual = _todoTemplateVisual(context, todo);
    final statusColor = widget.showStatusDecoration
        ? switch (visual) {
            TodoVisualState.completed => cs.tertiary,
            TodoVisualState.overdue => cs.error,
            TodoVisualState.dueSoon => appReadableForeground(
              cs.surface,
              DesignTokens.defaultWarning,
            ),
            TodoVisualState.normal => templateVisual.color,
            TodoVisualState.archived => cs.outline,
          }
        : null;
    final backgroundAlpha = switch (visual) {
      TodoVisualState.completed => 0.06,
      TodoVisualState.overdue => 0.09,
      TodoVisualState.dueSoon => 0.07,
      TodoVisualState.normal => 0.035,
      TodoVisualState.archived => 0.04,
    };
    final borderAlpha = switch (visual) {
      TodoVisualState.completed => 0.24,
      TodoVisualState.overdue => 0.30,
      TodoVisualState.dueSoon => 0.24,
      TodoVisualState.normal => 0.16,
      TodoVisualState.archived => 0.18,
    };
    final effectiveTileBackground =
        widget.tileBackground ??
        (statusColor == null
            ? null
            : Color.alphaBlend(
                statusColor.withValues(alpha: backgroundAlpha),
                cs.surface,
              ));
    final effectiveTileBorderColor =
        widget.tileBorderColor ?? statusColor?.withValues(alpha: borderAlpha);
    final toggleColor = widget.showStatusDecoration
        ? statusColor
        : switch (visual) {
            TodoVisualState.completed => cs.primary,
            TodoVisualState.overdue => cs.error,
            TodoVisualState.dueSoon => appReadableForeground(
              cs.surface,
              DesignTokens.defaultWarning,
            ),
            TodoVisualState.normal => switch (todo.priority) {
              TodoPriority.urgent => cs.error,
              TodoPriority.high => appReadableForeground(
                cs.surface,
                const Color(0xFFF59E0B),
              ),
              _ => cs.primary,
            },
            TodoVisualState.archived => cs.outline,
          };
    final effectiveTitleColor = todo.isCompleted
        ? widget.completedTextColor ?? cs.onSurface.withValues(alpha: 0.52)
        : widget.titleColor ?? (isOverdue ? cs.error : null);
    final compact = MediaQuery.sizeOf(context).width < 360;
    final leadingWidget =
        widget.leading ??
        _TodayTodoLeading(
          statusColor: toggleColor,
          isCompleted: isCompleted,
          completedCheckColor: widget.showStatusDecoration
              ? cs.onTertiary
              : cs.onPrimary,
          onChanged: canEdit
              ? (_) => toggleTodo()
              : (_) => _showReadOnlyMessage('完成任务'),
        );
    final Widget? effectiveSubtitle = widget.subtitle ??
        (_todoHasVisibleSubtitle(todo, DateTime.now())
            ? _TodoTodaySubtitle(todo: todo)
            : null);
    final trailingWidget = widget.trailing;
    Widget tile = LayoutBuilder(
      builder: (context, constraints) {
        final narrowTile =
            constraints.maxWidth.isFinite && constraints.maxWidth < 210;
        final trailingLayoutWidth = widget.trailingLayoutWidth;
        if (trailingLayoutWidth != null && trailingWidget != null) {
          final horizontalPad = compact ? 16.0 : 24.0;
          final leadingAndGap =
              (widget.leading == null ? _TodayTodoLeading.width : 30.0) + 8.0;
          final minTitleReserve =
              27.0 + MediaQuery.textScalerOf(context).scale(14.0) * 4.5;
          final fitsInline = !narrowTile &&
              (!constraints.maxWidth.isFinite ||
                  (constraints.maxWidth -
                          horizontalPad -
                          leadingAndGap -
                          trailingLayoutWidth) >=
                      minTitleReserve);
          if (!fitsInline) {
            final tileInnerWidth = constraints.maxWidth.isFinite
                ? constraints.maxWidth - 18.0
                : double.infinity;
            final canShareLeadingRow =
                narrowTile &&
                (44.0 + 6.0 + trailingLayoutWidth) <= tileInnerWidth;
            final titleWidget = _TodayTodoTitleLine(
              todo: todo,
              title: widget.title ?? todo.title,
              titleColor: effectiveTitleColor,
              completed: todo.isCompleted,
              overdue: widget.showOverdueBadge || isOverdue,
              iconKeyPrefix: widget.iconKeyPrefix,
              allowTitleWrap: true,
            );
            final styledSubtitle = effectiveSubtitle == null
                ? null
                : DefaultTextStyle.merge(
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    child: effectiveSubtitle,
                  );
            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _swipeOpen ? _closeSwipe : widget.onOpen,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 10, 10),
                  child: narrowTile
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                leadingWidget,
                                if (canShareLeadingRow) trailingWidget,
                              ],
                            ),
                            const SizedBox(height: 4),
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: titleWidget,
                            ),
                            if (styledSubtitle != null) ...[
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: styledSubtitle,
                              ),
                            ],
                            if (!canShareLeadingRow) ...[
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerRight,
                                child: trailingWidget,
                              ),
                            ],
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                leadingWidget,
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        titleWidget,
                                        if (styledSubtitle != null) ...[
                                          const SizedBox(height: 4),
                                          styledSubtitle,
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerRight,
                              child: trailingWidget,
                            ),
                          ],
                        ),
                ),
              ),
            );
          }
        }
        if (narrowTile) {
          return Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _swipeOpen ? _closeSwipe : widget.onOpen,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          leadingWidget,
                          if (trailingWidget != null)
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 96),
                              child: trailingWidget,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: _TodayTodoTitleLine(
                        todo: todo,
                        title: widget.title ?? todo.title,
                        titleColor: effectiveTitleColor,
                        completed: todo.isCompleted,
                        overdue: widget.showOverdueBadge || isOverdue,
                        iconKeyPrefix: widget.iconKeyPrefix,
                        allowTitleWrap: true,
                      ),
                    ),
                    if (effectiveSubtitle != null) ...[
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: DefaultTextStyle.merge(
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                          child: effectiveSubtitle,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }
        return Material(
          color: Colors.transparent,
          child: ListTile(
            dense: true,
            visualDensity: VisualDensity.standard,
            contentPadding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
            horizontalTitleGap: 4,
            minLeadingWidth: widget.leading == null
                ? _TodayTodoLeading.width
                : 30,
            leading: leadingWidget,
            title: _TodayTodoTitleLine(
              todo: todo,
              title: widget.title ?? todo.title,
              titleColor: effectiveTitleColor,
              completed: todo.isCompleted,
              overdue: widget.showOverdueBadge || isOverdue,
              iconKeyPrefix: widget.iconKeyPrefix,
            ),
            subtitle: effectiveSubtitle,
            trailing: trailingWidget == null
                ? null
                : ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: trailingLayoutWidth != null
                          ? math.max(compact ? 72 : 96, trailingLayoutWidth)
                          : (compact ? 72 : 96),
                    ),
                    child: trailingWidget,
                  ),
            onTap: _swipeOpen ? _closeSwipe : widget.onOpen,
          ),
        );
      },
    );
    if (effectiveTileBackground != null || effectiveTileBorderColor != null) {
      tile = Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: effectiveTileBackground ?? Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: effectiveTileBorderColor ?? Colors.transparent,
            width: 0.55,
          ),
        ),
        child: tile,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => setState(() => _dragging = true),
      onHorizontalDragUpdate: (details) {
        final next = (_swipeOffset - details.delta.dx).clamp(
          0.0,
          _swipeActionWidth,
        );
        if (next == _swipeOffset) return;
        setState(() => _swipeOffset = next);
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
          if (_swipeActive)
            Positioned.fill(
              child: RepaintBoundary(
                child: Container(
                  alignment: Alignment.centerRight,
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.62),
                  child: SizedBox(
                    width: _swipeActionWidth,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _TodayTodoSwipeButton(
                          key: const ValueKey('today_todo_swipe_delete_button'),
                          icon: Icons.delete_outline,
                          label: I18n.tr('action.delete'),
                          background: canEdit
                              ? cs.errorContainer.withValues(alpha: 0.64)
                              : cs.surfaceContainerHighest.withValues(
                                  alpha: 0.78,
                                ),
                          foreground: canEdit ? cs.error : cs.onSurfaceVariant,
                          onTap: canEdit
                              ? () => _confirmDelete(deleteOrigin)
                              : () => _showReadOnlyMessage('删除任务'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          AnimatedContainer(
            duration: _dragging
                ? Duration.zero
                : const Duration(milliseconds: 160),
            constraints: const BoxConstraints(
              minHeight: _TodayTodoSwipeButton.touchTargetSize,
            ),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(-_swipeOffset, 0, 0),
            child: RepaintBoundary(child: tile),
          ),
        ],
      ),
    );
  }
}

class _TodayTodoTilePermissionScope extends StatelessWidget {
  final String workspaceId;
  final Widget Function(bool canEdit) builder;

  const _TodayTodoTilePermissionScope({
    required this.workspaceId,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    final canEdit = context.select<ShareProvider?, bool>(
      (share) => share?.canEdit(workspaceId) ?? true,
    );
    return builder(canEdit);
  }
}

class _TodayTodoDeleteOrigin {
  _TodayTodoDeleteOrigin(this.context, TodoItem todo)
    : authority = SettingsActionOrigin(context),
      todos = context.read<TodoProvider>(),
      share = context.read<ShareProvider?>(),
      id = todo.id,
      title = todo.title,
      workspaceId = todo.workspaceId {
    revision = todos.revision;
  }

  final BuildContext context;
  final SettingsActionOrigin authority;
  final TodoProvider todos;
  final ShareProvider? share;
  final String id;
  final String title;
  final String workspaceId;
  late final int revision;

  bool isCurrent({bool checkRoute = true}) {
    if (!authority.isCurrent(checkRoute: checkRoute)) return false;
    try {
      if (!identical(context.read<TodoProvider>(), todos) ||
          !identical(context.read<ShareProvider?>(), share) ||
          todos.revision != revision ||
          !(share?.canEdit(workspaceId) ?? true)) {
        return false;
      }
      return todos.todos.any(
        (todo) => todo.id == id && todo.workspaceId == workspaceId,
      );
    } catch (_) {
      return false;
    }
  }
}

class _TodayTodoSwipeButton extends StatelessWidget {
  // 分数滚动偏移下，全局坐标相减可能略小于 44，留出 1 个逻辑像素余量。
  static const double touchTargetSize = 45;

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  const _TodayTodoSwipeButton({
    super.key,
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox.square(
              dimension: touchTargetSize,
              child: Center(
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: background,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 17, color: foreground),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _TodayReminderKind { todo, course }

class _TodayReminderItem {
  final _TodayReminderKind kind;
  final String id;
  final String title;
  final DateTime time;
  final String subtitle;
  final TodoItem? todo;
  final Color? accentColor;
  final bool completed;

  const _TodayReminderItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.time,
    required this.subtitle,
    this.todo,
    this.accentColor,
    this.completed = false,
  });
}

class _TodayReminderGroups {
  final List<_TodayReminderItem> dueToday;
  final List<_TodayReminderItem> upcoming;
  final List<_TodayReminderItem> overdue;

  const _TodayReminderGroups({
    required this.dueToday,
    required this.upcoming,
    required this.overdue,
  });

  bool get isEmpty => dueToday.isEmpty && upcoming.isEmpty && overdue.isEmpty;

  static _TodayReminderGroups build({
    required Iterable<TodoItem> todos,
    required Iterable<CourseItem> courses,
    required ScheduleSettings courseSettings,
    required DateTime now,
    required DateTime todayKey,
    String? datePattern,
  }) {
    final dueToday = <_TodayReminderItem>[];
    final upcoming = <_TodayReminderItem>[];
    final overdue = <_TodayReminderItem>[];
    final completedToday = <_TodayReminderItem>[];
    final soonLimit = now.add(const Duration(hours: 6));

    for (final todo in todos) {
      if (todo.isArchivedAfterRollover) continue;
      final trigger = _todoTriggerTime(todo);
      if (trigger == null) continue;
      final item = _TodayReminderItem(
        kind: _TodayReminderKind.todo,
        id: todo.id,
        title: todo.title,
        time: trigger,
        subtitle: _todoReminderSubtitle(todo, trigger, now, datePattern),
        todo: todo,
        completed: todo.isCompleted,
      );
      if (todo.isCompleted) {
        if (_sameDay(todo.completedAt ?? trigger, todayKey)) {
          completedToday.add(item);
        }
      } else if (trigger.isBefore(now)) {
        overdue.add(item);
      } else if (_sameDay(trigger, todayKey)) {
        dueToday.add(item);
      } else if (trigger.isBefore(soonLimit)) {
        upcoming.add(item);
      }
    }

    for (final course in courses) {
      final start = courseSettings.sectionStart(todayKey, course.startSection);
      final end = courseSettings.sectionEnd(
        todayKey,
        course.startSection,
        course.sectionCount,
      );
      final item = _TodayReminderItem(
        kind: _TodayReminderKind.course,
        id: course.id,
        title: course.name,
        time: start,
        subtitle:
            '${I18n.tr('today.course.period_prefix')}${course.startSection}-${course.endSection}${I18n.tr('today.course.period_suffix')}${course.location.isEmpty ? '' : ' · ${course.location}'}${course.teacher.isEmpty ? '' : ' · ${course.teacher}'}',
        accentColor: Color(course.colorValue),
      );
      if (end.isBefore(now)) {
        overdue.add(item);
      } else if (start.isBefore(now.add(const Duration(minutes: 30)))) {
        dueToday.add(item);
      } else {
        upcoming.add(item);
      }
    }

    int compare(_TodayReminderItem a, _TodayReminderItem b) =>
        a.time.compareTo(b.time);
    dueToday.sort(compare);
    upcoming.sort(compare);
    overdue.sort(compare);
    completedToday.sort(compare);

    return _TodayReminderGroups(
      dueToday: [...dueToday, ...completedToday],
      upcoming: upcoming,
      overdue: overdue,
    );
  }

  static bool _sameDay(DateTime value, DateTime day) =>
      value.year == day.year &&
      value.month == day.month &&
      value.day == day.day;

  static DateTime? _todoTriggerTime(TodoItem todo) {
    if (todo.hasReminder && todo.reminderAt != null) return todo.reminderAt;
    return todo.dueDate;
  }

  static String _todoReminderSubtitle(
    TodoItem todo,
    DateTime trigger,
    DateTime now,
    String? pattern,
  ) {
    final prefix = trigger.isBefore(now)
        ? TodayUiCopy.reminderPrefixPast
        : _sameDay(trigger, DateTime(now.year, now.month, now.day))
        ? TodayUiCopy.reminderPrefixToday
        : TodayUiCopy.reminderPrefixUpcoming;
    final meta = <String>[
      I18nDateFormat.smartDate(trigger, includeTime: true, pattern: pattern),
      if (todo.listGroupName != null && todo.listGroupName!.isNotEmpty)
        todo.listGroupName!,
    ];
    return '$prefix · ${meta.join(' · ')}';
  }
}

class _TodayReminderSection extends StatefulWidget {
  final _TodayReminderGroups groups;
  final List<SmartScheduleSuggestion> suggestions;
  final DateTime todayKey;
  final DateTime now;
  final ValueChanged<String> onOpenTodo;
  final VoidCallback Function(TodoItem) onToggleTodo;
  final VoidCallback onOpenCourses;
  final Future<void> Function(TodoItem todo) onAddToday;

  const _TodayReminderSection({
    required this.groups,
    required this.suggestions,
    required this.todayKey,
    required this.now,
    required this.onOpenTodo,
    required this.onToggleTodo,
    required this.onOpenCourses,
    required this.onAddToday,
  });

  @override
  State<_TodayReminderSection> createState() => _TodayReminderSectionState();
}

class _TodayReminderSectionState extends State<_TodayReminderSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final total =
        widget.groups.dueToday.length +
        widget.groups.upcoming.length +
        widget.groups.overdue.length;
    final subtitle = TodayUiCopy.reminderSectionSubtitle(
      total: total,
      hasSuggestions: widget.suggestions.isNotEmpty,
    );
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: AppSurfaceCard(
        key: const ValueKey('today_reminder_section_collapsed_by_default'),
        margin: const EdgeInsets.only(bottom: 10),
        padding: EdgeInsets.zero,
        borderRadius: BorderRadius.circular(DesignTokens.radiusCard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final availableWidth = constraints.maxWidth;
                final viewLabel = I18n.tr('today.view');
                final titleText = TodayUiCopy.reminderHeaderTitle;
                final subtitleText = _expanded
                    ? subtitle
                    : '$subtitle · ${TodayUiCopy.collapsedByDefault}';
                final titleStyle = theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  height: 1.25,
                  fontWeight: FontWeight.normal,
                );
                final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurface.withValues(alpha: 0.56),
                  fontWeight: FontWeight.normal,
                );
                final viewTextStyle = theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.normal,
                );

                final chevronIcon = Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: 18,
                  color: cs.onSurfaceVariant,
                );

                Widget buildViewButton() => TextButton(
                  onPressed: () =>
                      TodayDetailRouter.open(context, TodaySectionKind.todos),
                  style: TextButton.styleFrom(
                    foregroundColor: cs.primary,
                    textStyle: viewTextStyle,
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    visualDensity: VisualDensity.standard,
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                  child: Text(viewLabel),
                );

                final viewButtonWidth = math.max(
                  48.0,
                  24.0 +
                      _measureTodayTextWidthCached(
                        context,
                        viewLabel,
                        viewTextStyle,
                      ) +
                      2.0,
                );
                var maxTitleWordWidth = 0.0;
                for (final word in titleText.split(RegExp(r'\s+'))) {
                  if (word.isEmpty) continue;
                  final w = _measureTodayTextWidthCached(
                    context,
                    word,
                    titleStyle,
                  );
                  if (w > maxTitleWordWidth) {
                    maxTitleWordWidth = w;
                  }
                }
                final requiredWordWidth = maxTitleWordWidth + 4.0;
                const normalHorizontalPadding = 24.0;
                const chevronReserve = 24.0;

                final canFitInlineRow = !availableWidth.isFinite ||
                    (availableWidth -
                            normalHorizontalPadding -
                            chevronReserve -
                            viewButtonWidth) >=
                        math.max(requiredWordWidth, 100.0);

                final titleWidget = Text(
                  TodayUiCopy.reminderHeaderTitle,
                  softWrap: true,
                  style: titleStyle,
                );
                final subtitleWidget = Text(
                  subtitleText,
                  softWrap: true,
                  style: subtitleStyle,
                );
                final titleAndSubtitle = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleWidget,
                    const SizedBox(height: 2),
                    subtitleWidget,
                  ],
                );

                if (canFitInlineRow) {
                  return InkWell(
                    key: const ValueKey('today_reminder_header_toggle'),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(DesignTokens.radiusCard),
                    ),
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                      child: Row(
                        children: [
                          chevronIcon,
                          const SizedBox(width: 6),
                          Expanded(child: titleAndSubtitle),
                          buildViewButton(),
                        ],
                      ),
                    ),
                  );
                }

                final canFitChevronBesideTitle =
                    (availableWidth -
                            normalHorizontalPadding -
                            chevronReserve) >=
                        requiredWordWidth;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkWell(
                      key: const ValueKey('today_reminder_header_toggle'),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(DesignTokens.radiusCard),
                      ),
                      onTap: () => setState(() => _expanded = !_expanded),
                      child: Padding(
                        padding: canFitChevronBesideTitle
                            ? const EdgeInsets.fromLTRB(16, 12, 8, 4)
                            : const EdgeInsets.fromLTRB(4, 12, 4, 4),
                        child: canFitChevronBesideTitle
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: chevronIcon,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(child: titleAndSubtitle),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  chevronIcon,
                                  const SizedBox(height: 6),
                                  titleAndSubtitle,
                                ],
                              ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        canFitChevronBesideTitle ? 16 : 4,
                        0,
                        canFitChevronBesideTitle ? 8 : 4,
                        4,
                      ),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: buildViewButton(),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (_expanded && widget.groups.dueToday.isNotEmpty)
              _ReminderGroupBlock(
                title: TodayUiCopy.reminderGroupDueToday,
                items: widget.groups.dueToday.take(4).toList(),
                now: widget.now,
                onOpenTodo: widget.onOpenTodo,
                onToggleTodo: widget.onToggleTodo,
                onOpenCourses: widget.onOpenCourses,
              ),
            if (_expanded && widget.groups.upcoming.isNotEmpty)
              _ReminderGroupBlock(
                title: TodayUiCopy.reminderGroupUpcoming,
                items: widget.groups.upcoming.take(4).toList(),
                now: widget.now,
                onOpenTodo: widget.onOpenTodo,
                onToggleTodo: widget.onToggleTodo,
                onOpenCourses: widget.onOpenCourses,
              ),
            if (_expanded && widget.groups.overdue.isNotEmpty)
              _ReminderGroupBlock(
                title: TodayUiCopy.reminderGroupOverdue,
                items: widget.groups.overdue.take(4).toList(),
                now: widget.now,
                overdue: true,
                onOpenTodo: widget.onOpenTodo,
                onToggleTodo: widget.onToggleTodo,
                onOpenCourses: widget.onOpenCourses,
              ),
            if (_expanded && widget.suggestions.isNotEmpty)
              _SuggestionSection(
                key: const ValueKey('today_suggestion_section'),
                suggestions: widget.suggestions,
                todayKey: widget.todayKey,
                onOpenTodo: widget.onOpenTodo,
                onAddToday: widget.onAddToday,
              ),
            SizedBox(height: _expanded ? 4 : 8),
          ],
        ),
      ),
    );
  }
}

class _ReminderGroupBlock extends StatelessWidget {
  final String title;
  final List<_TodayReminderItem> items;
  final DateTime now;
  final bool overdue;
  final ValueChanged<String> onOpenTodo;
  final VoidCallback Function(TodoItem) onToggleTodo;
  final VoidCallback onOpenCourses;

  const _ReminderGroupBlock({
    required this.title,
    required this.items,
    required this.now,
    required this.onOpenTodo,
    required this.onToggleTodo,
    required this.onOpenCourses,
    this.overdue = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = overdue ? cs.error : cs.primary;
    final backgroundColor = overdue
        ? Color.alphaBlend(
            cs.error.withValues(alpha: 0.10),
            cs.surfaceContainerHighest,
          )
        : cs.surfaceContainerHighest.withValues(alpha: 0.28);
    final borderColor = overdue
        ? cs.error.withValues(alpha: 0.38)
        : color.withValues(alpha: 0.1);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: overdue ? 0.6 : 0.55),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 2),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final titleStyle = Theme.of(context).textTheme.labelMedium
                      ?.copyWith(
                        color: overdue ? cs.error : cs.onSurface,
                        fontWeight: FontWeight.normal,
                      );
                  final countText = TodayUiCopy.itemCount(items.length);
                  final countStyle = Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: cs.onSurfaceVariant);
                  final icon = Icon(
                    overdue
                        ? Icons.warning_amber_outlined
                        : Icons.notifications_none_outlined,
                    size: 16,
                    color: color,
                  );

                  final titleWidth = _measureTodayTextWidthCached(
                    context,
                    title,
                    titleStyle,
                  );
                  final countWidth = _measureTodayTextWidthCached(
                    context,
                    countText,
                    countStyle,
                  );
                  final badgeWidth = overdue
                      ? 8.0 + _overdueBadgeEstimatedWidth(context)
                      : 0.0;
                  final requiredSingleLineWidth =
                      16.0 +
                      6.0 +
                      titleWidth +
                      badgeWidth +
                      8.0 +
                      countWidth +
                      1.0;

                  if (!constraints.maxWidth.isFinite ||
                      constraints.maxWidth >= requiredSingleLineWidth) {
                    return Row(
                      children: [
                        icon,
                        const SizedBox(width: 6),
                        Text(title, style: titleStyle),
                        if (overdue) ...[
                          const SizedBox(width: 8),
                          _OverdueReminderBadge(color: cs.error),
                        ],
                        const Spacer(),
                        Text(countText, style: countStyle),
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          icon,
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              title,
                              softWrap: true,
                              style: titleStyle,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (overdue) _OverdueReminderBadge(color: cs.error),
                          Text(countText, style: countStyle),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
            ...items.map(
              (item) => _TodayReminderTile(
                item: item,
                now: now,
                overdue: overdue,
                onOpenTodo: onOpenTodo,
                onToggleTodo: onToggleTodo,
                onOpenCourses: onOpenCourses,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverdueReminderTitle extends StatelessWidget {
  final String title;
  final Color color;

  const _OverdueReminderTitle({required this.title, required this.color});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final badgeWidth = _overdueBadgeEstimatedWidth(context);
        final textScaler = MediaQuery.textScalerOf(context);
        final titleWidth = _measureTodayTextWidthCached(
          context,
          title,
          TextStyle(color: color),
        );
        final minTitleReserve = math.min(
          titleWidth,
          textScaler.scale(14.0) * 4.0,
        );
        final singleLineFits = !constraints.maxWidth.isFinite ||
            constraints.maxWidth >= badgeWidth + 6.0 + minTitleReserve + 1.0;
        if (singleLineFits) {
          return Row(
            children: [
              _OverdueReminderBadge(color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color),
                ),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _OverdueReminderBadge(color: color),
            const SizedBox(height: 4),
            Text(
              title,
              softWrap: true,
              style: TextStyle(color: color),
            ),
          ],
        );
      },
    );
  }
}

class _OverdueReminderBadge extends StatelessWidget {
  final Color color;

  const _OverdueReminderBadge({required this.color});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.28), width: 0.55),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.priority_high_rounded, size: 10, color: color),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                I18n.tr('todo.status.overdue'),
                style: TextStyle(fontSize: 10, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TodayReminderTile extends StatelessWidget {
  final _TodayReminderItem item;
  final DateTime now;
  final bool overdue;
  final ValueChanged<String> onOpenTodo;
  final VoidCallback Function(TodoItem) onToggleTodo;
  final VoidCallback onOpenCourses;

  const _TodayReminderTile({
    required this.item,
    required this.now,
    required this.overdue,
    required this.onOpenTodo,
    required this.onToggleTodo,
    required this.onOpenCourses,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final todo = item.todo;
    final isTodo = item.kind == _TodayReminderKind.todo;
    final completed = item.completed || (todo?.isCompleted ?? false);
    final overdueTitleColor = cs.error;
    final overdueSubtitleColor = cs.error.withValues(alpha: 0.86);
    final completedColor = const Color(0xFF4CAF50);
    final completedBackground = Color.alphaBlend(
      completedColor.withValues(alpha: 0.08),
      cs.surface,
    );
    final completedBorder = completedColor.withValues(alpha: 0.22);
    final overdueBackground = Color.alphaBlend(
      cs.error.withValues(alpha: 0.08),
      cs.surface,
    );
    final overdueBorder = cs.error.withValues(alpha: 0.26);
    final accent = item.accentColor ?? (overdue ? cs.error : cs.primary);
    final title = overdue
        ? _OverdueReminderTitle(title: item.title, color: overdueTitleColor)
        : Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: completed ? completedColor : cs.onSurface,
              decoration: completed ? TextDecoration.lineThrough : null,
            ),
          );
    if (isTodo && todo != null) {
      final toggleTodo = onToggleTodo(todo);
      return _TodayTodoSwipeTile(
        key: ValueKey('today_reminder_todo_${todo.id}'),
        todo: todo,
        canEdit: context.read<ShareProvider?>()?.canEdit(todo.workspaceId) ?? true,
        onToggle: toggleTodo,
        onOpen: () => onOpenTodo(item.id),
        leading: _TodayTodoLeading(
          statusColor: overdue
              ? cs.error
              : completed
              ? completedColor
              : _todoTemplateVisual(context, todo).color,
          isCompleted: completed,
          completedCheckColor: overdue ? cs.onError : cs.onTertiary,
          onChanged: (_) => toggleTodo(),
        ),
        title: item.title,
        titleColor: overdue
            ? overdueTitleColor
            : completed
            ? completedColor
            : null,
        iconKeyPrefix: 'today_reminder_template_icon',
        showOverdueBadge: overdue,
        subtitle: Text(
          overdue
              ? '${item.subtitle} · ${_pastStatusLabel(item, now)}'
              : item.subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            color: overdue
                ? overdueSubtitleColor
                : completed
                ? completedColor.withValues(alpha: 0.82)
                : cs.onSurfaceVariant,
          ),
        ),
        trailing: Text(
          I18nDateFormat.time(item.time),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: overdue
                ? overdueTitleColor
                : completed
                ? completedColor
                : cs.onSurfaceVariant,
          ),
        ),
        completedTextColor: overdue
            ? overdueTitleColor
            : completed
            ? completedColor
            : null,
        tileBackground: overdue
            ? overdueBackground
            : completed
            ? completedBackground
            : null,
        tileBorderColor: overdue
            ? overdueBorder
            : completed
            ? completedBorder
            : null,
        showStatusDecoration: true,
      );
    }
    Widget tile = ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      leading: const SizedBox(width: 4),
      minLeadingWidth: 4,
      horizontalTitleGap: 4,
      title: Row(
        children: [
          CircleAvatar(
            radius: 10,
            backgroundColor: accent.withValues(alpha: overdue ? 0.18 : 0.14),
            child: Icon(Icons.menu_book_outlined, size: 12, color: accent),
          ),
          const SizedBox(width: 7),
          Expanded(child: title),
        ],
      ),
      subtitle: Text(
        overdue
            ? '${item.subtitle} · ${_pastStatusLabel(item, now)}'
            : item.subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12.5,
          color: overdue
              ? overdueSubtitleColor
              : completed
              ? completedColor.withValues(alpha: 0.82)
              : cs.onSurfaceVariant,
        ),
      ),
      trailing: Text(
        I18nDateFormat.time(item.time),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: overdue
              ? overdueTitleColor
              : completed
              ? completedColor
              : cs.onSurfaceVariant,
        ),
      ),
      onTap: onOpenCourses,
    );
    if (overdue && !isTodo) {
      tile = Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: overdueBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: overdueBorder, width: 0.55),
        ),
        child: tile,
      );
    }
    return tile;
  }

  String _pastStatusLabel(_TodayReminderItem item, DateTime now) {
    final trigger = item.time;
    final triggerDay = DateTime(trigger.year, trigger.month, trigger.day);
    final today = DateTime(now.year, now.month, now.day);
    final days = today.difference(triggerDay).inDays;
    if (days <= 0) {
      final minutes = now.difference(trigger).inMinutes.clamp(1, 999);
      return TodayUiCopy.pastStatusMinutes(
        minutes: minutes,
        isCourse: item.kind == _TodayReminderKind.course,
      );
    }
    return TodayUiCopy.pastStatusDays(days);
  }
}

class _SuggestionSection extends StatefulWidget {
  final List<SmartScheduleSuggestion> suggestions;
  final DateTime todayKey;
  final ValueChanged<String> onOpenTodo;
  final Future<void> Function(TodoItem todo) onAddToday;

  const _SuggestionSection({
    super.key,
    required this.suggestions,
    required this.todayKey,
    required this.onOpenTodo,
    required this.onAddToday,
  });

  @override
  State<_SuggestionSection> createState() => _SuggestionSectionState();
}

class _SuggestionSectionState extends State<_SuggestionSection> {
  final Set<String> _addingTodoIds = <String>{};
  final Map<String, int> _addingTodoOpSeqs = <String, int>{};
  int _addingActionSeq = 0;
  final ExpansibleController _expansionController = ExpansibleController();
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    AccountLocalDataCleaner.accountDataGenerationListenable.addListener(
      _onAccountDataGenerationChanged,
    );
  }

  void _onAccountDataGenerationChanged() {
    if (!mounted) return;
    _addingActionSeq++;
    _addingTodoOpSeqs.clear();
    _addingTodoIds.clear();
    setState(() {});
  }

  @override
  void dispose() {
    AccountLocalDataCleaner.accountDataGenerationListenable.removeListener(
      _onAccountDataGenerationChanged,
    );
    _expansionController.dispose();
    super.dispose();
  }

  Future<void> _addToday(
    TodoItem todo, {
    required int rowGeneration,
    required Future<void> Function(TodoItem todo) action,
  }) async {
    if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(
      rowGeneration,
    )) {
      return;
    }
    if (_addingTodoIds.contains(todo.id)) return;
    final seq = ++_addingActionSeq;
    _addingTodoOpSeqs[todo.id] = seq;
    setState(() => _addingTodoIds.add(todo.id));
    try {
      await action(todo);
    } finally {
      if (mounted && _addingTodoOpSeqs[todo.id] == seq) {
        _addingTodoOpSeqs.remove(todo.id);
        setState(() => _addingTodoIds.remove(todo.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final suggestionsTitle = I18n.tr('today.suggestions');
    final suggestionsSubtitle = _expanded
        ? I18n.tr('today.suggestions.subtitle')
        : '${I18n.tr('today.suggestions.subtitle')} · ${TodayUiCopy.collapsedByDefault}';
    final titleStyle = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.normal,
    );
    final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurface.withValues(alpha: 0.58),
    );
    final addLabel = I18n.tr('today.add_to_today');
    final addButtonTextStyle =
        theme.textButtonTheme.style?.textStyle?.resolve(
          const <WidgetState>{},
        ) ??
        theme.textTheme.labelLarge;
    final addButtonWidth = math.max(
      56.0,
      _measureTodayTextWidthCached(context, addLabel, addButtonTextStyle) +
          22.0,
    );

    return Theme(
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final availableWidth = constraints.maxWidth;
          var maxTitleWordWidth = 0.0;
          for (final word in suggestionsTitle.split(RegExp(r'\s+'))) {
            if (word.isEmpty) continue;
            final w = _measureTodayTextWidthCached(context, word, titleStyle);
            if (w > maxTitleWordWidth) {
              maxTitleWordWidth = w;
            }
          }
          const inlineTilePadding = EdgeInsets.fromLTRB(16, 4, 12, 4);
          const leadingIconSize = 18.0;
          final listTileTheme = ListTileTheme.of(context);
          final effectiveVisualDensity =
              listTileTheme.visualDensity ??
              theme.listTileTheme.visualDensity ??
              theme.visualDensity;
          final horizontalTitleGap =
              listTileTheme.horizontalTitleGap ??
              theme.listTileTheme.horizontalTitleGap ??
              16.0;
          final effectiveTitleGap =
              horizontalTitleGap + effectiveVisualDensity.horizontal * 2.0;
          final minLeadingWidth =
              listTileTheme.minLeadingWidth ??
              theme.listTileTheme.minLeadingWidth ??
              (theme.useMaterial3 ? 24.0 : 40.0);
          final chevronWidth = IconTheme.of(context).size ?? 24.0;
          final leadingReservation = math.max(
            0.0,
            math.max(minLeadingWidth, leadingIconSize) + effectiveTitleGap,
          );
          final trailingReservation = math.max(
            chevronWidth + effectiveTitleGap,
            32.0,
          );
          final inlineOverhead =
              inlineTilePadding.horizontal +
              leadingReservation +
              trailingReservation;
          final reflowHeader = availableWidth.isFinite &&
              (availableWidth - inlineOverhead) < (maxTitleWordWidth + 4.0);
          final leadingSparkIcon = Icon(
            Icons.auto_awesome,
            size: leadingIconSize,
            color: cs.primary.withValues(alpha: 0.72),
          );

          return ExpansionTile(
            key: const PageStorageKey<String>(
              'today_suggestions_expansion_tile',
            ),
            controller: _expansionController,
            initiallyExpanded: _expanded,
            maintainState: true,
            onExpansionChanged: (expanded) {
              setState(() => _expanded = expanded);
            },
            tilePadding: reflowHeader
                ? EdgeInsets.fromLTRB(
                    availableWidth < 240 ? 8 : 14,
                    6,
                    availableWidth < 240 ? 8 : 14,
                    6,
                  )
                : inlineTilePadding,
            childrenPadding: const EdgeInsets.only(bottom: 4),
            leading: reflowHeader ? null : leadingSparkIcon,
            showTrailingIcon: !reflowHeader,
            title: reflowHeader
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          leadingSparkIcon,
                          Icon(
                            _expanded
                                ? Icons.keyboard_arrow_up
                                : Icons.keyboard_arrow_down,
                            size: 20,
                            color: cs.onSurfaceVariant,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        suggestionsTitle,
                        softWrap: true,
                        style: titleStyle,
                      ),
                    ],
                  )
                : Text(
                    suggestionsTitle,
                    softWrap: true,
                    style: titleStyle,
                  ),
            subtitle: Text(
              suggestionsSubtitle,
              softWrap: true,
              style: subtitleStyle,
            ),
            children: widget.suggestions.map((suggestion) {
              final t = suggestion.todo;
              final adding = _addingTodoIds.contains(t.id);
              final rowGeneration =
                  AccountLocalDataCleaner.accountDataGeneration;
              final rowAction = widget.onAddToday;
              final onOpenTodo = widget.onOpenTodo;
              final hasAddAction =
                  !_sameDay(t.date, widget.todayKey) &&
                  !t.isArchivedAfterRollover;
              return _TodayTodoSwipeTile(
                key: ValueKey('today_suggestion_todo_${t.id}'),
                todo: t,
                canEdit:
                    context.read<ShareProvider?>()?.canEdit(t.workspaceId) ??
                    true,
                onToggle: () {},
                onOpen: () => onOpenTodo(t.id),
                title: t.title,
                titleColor: cs.onSurface.withValues(alpha: 0.76),
                iconKeyPrefix: 'today_suggestion_template_icon',
                trailingLayoutWidth: hasAddAction ? addButtonWidth : null,
                subtitle: Text(
                  TodayUiCopy.formatSuggestionReason(suggestion.reason),
                  softWrap: true,
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: !hasAddAction
                    ? null
                    : TextButton(
                        key: ValueKey('today_suggestion_add_${t.id}'),
                        onPressed: adding
                            ? null
                            : () => _addToday(
                                t,
                                rowGeneration: rowGeneration,
                                action: rowAction,
                              ),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(56, 44),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          visualDensity: VisualDensity.standard,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: adding
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                addLabel,
                                softWrap: true,
                                textAlign: TextAlign.center,
                              ),
                      ),
              );
            }).toList(),
          );
        },
      ),
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
