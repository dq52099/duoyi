import 'package:duoyi/core/i18n.dart';
import 'package:duoyi/models/calendar_event.dart';
import 'package:duoyi/models/habit.dart';
import 'package:duoyi/models/pomodoro.dart';
import 'package:duoyi/models/todo.dart';
import 'package:duoyi/providers/calendar_provider.dart';
import 'package:duoyi/providers/habit_provider.dart';
import 'package:duoyi/widgets/app_date_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'AppDatePicker.pickSolar inline year-month grid jumps without ListWheelScrollView',
    (tester) async {
      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      DateTime? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  picked = await AppDatePicker.pickSolar(
                    context,
                    initialDate: DateTime(2026, 5, 10),
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2099, 12, 31),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final ymToggle = find.byKey(const ValueKey('solar_picker_ym_toggle'));
      expect(ymToggle, findsOneWidget);
      expect(find.byType(ListWheelScrollView), findsNothing);

      await tester.ensureVisible(ymToggle);
      await tester.tap(ymToggle);
      await tester.pumpAndSettle();

      // Inline Gregorian year/month grid must never introduce ListWheelScrollView.
      expect(find.byType(ListWheelScrollView), findsNothing);

      final prevYears = find.byKey(const ValueKey('solar_picker_year_prev'));
      expect(prevYears, findsOneWidget);
      await tester.ensureVisible(prevYears);
      await tester.tap(prevYears);
      await tester.pumpAndSettle();

      final year2015 = find.byKey(const ValueKey('solar_picker_year_2015'));
      expect(year2015, findsOneWidget);
      await tester.ensureVisible(year2015);
      await tester.tap(year2015);
      await tester.pumpAndSettle();

      final monthNov = find.byKey(const ValueKey('solar_picker_month_11'));
      expect(monthNov, findsOneWidget);
      await tester.ensureVisible(monthNov);
      await tester.tap(monthNov);
      await tester.pumpAndSettle();

      final targetDay = find.byKey(const ValueKey('solar-day-2015-11-18'));
      expect(targetDay, findsOneWidget);
      await tester.ensureVisible(targetDay);
      await tester.tap(targetDay);
      await tester.pumpAndSettle();

      await tester.tap(find.text(I18n.tr('action.confirm')));
      await tester.pumpAndSettle();

      expect(picked, DateTime(2015, 11, 18));
    },
  );

  test(
    'CalendarProvider indexes events by civil day and invalidates on mutations',
    () async {
      final provider = CalendarProvider();
      addTearDown(provider.dispose);

      const cs = ColorScheme.light();
      final todo = TodoItem(
        id: 'todo-1',
        title: 'Sprint Review',
        date: DateTime(2026, 6, 15),
        isCompleted: true,
      );

      provider.rebuild([todo], const <Habit>[], const <PomodoroSession>[], cs);
      final initialEpoch = provider.cacheEpoch;

      expect(provider.hasEventsOnDate(DateTime(2026, 6, 14)), isFalse);
      expect(provider.hasEventsOnDate(DateTime(2026, 6, 15)), isTrue);
      expect(provider.hasEventsOnDate(DateTime(2026, 6, 16)), isFalse);
      expect(
        provider.hasEventsOnDate(
          DateTime(2026, 6, 15),
          activeTypes: {CalendarEventType.event},
        ),
        isFalse,
      );
      expect(
        provider
            .getEventsForDate(
              DateTime(2026, 6, 15),
              activeTypes: {CalendarEventType.todo},
            )
            .map((e) => e.title),
        ['Sprint Review'],
      );

      await provider.addLocalEvent(
        CalendarEvent(
          id: 'local-1',
          title: 'Dentist',
          date: DateTime(2026, 6, 16, 10, 0),
          type: CalendarEventType.event,
          color: Colors.blue,
        ),
      );
      provider.rebuild([todo], const <Habit>[], const <PomodoroSession>[], cs);

      expect(provider.cacheEpoch, greaterThan(initialEpoch));
      expect(provider.hasEventsOnDate(DateTime(2026, 6, 16)), isTrue);
      expect(
        provider.getEventsForDate(DateTime(2026, 6, 16)).map((e) => e.title),
        ['Dentist'],
      );

      final beforeDeleteEpoch = provider.cacheEpoch;
      await provider.deleteLocalEvent('local-1');
      provider.rebuild([todo], const <Habit>[], const <PomodoroSession>[], cs);

      expect(provider.cacheEpoch, greaterThan(beforeDeleteEpoch));
      expect(provider.hasEventsOnDate(DateTime(2026, 6, 16)), isFalse);
    },
  );

  test(
    'HabitProvider.combinedHeatmap hits cache on stable revision and invalidates on mutation',
    () async {
      final provider = HabitProvider();
      addTearDown(provider.dispose);

      final anchor = DateTime(2026, 5, 10);
      final first = provider.combinedHeatmap(12, today: anchor);
      final second = provider.combinedHeatmap(12, today: anchor);

      expect(identical(first, second), isTrue);
      expect(first['2026-05-10'], 0);

      final revBefore = provider.revision;
      await provider.addHabit(
        Habit(
          id: 'h-1',
          name: 'Reading',
          targetCount: 1,
          startDate: DateTime(2026, 5, 1),
          createdAt: DateTime(2026, 5, 1),
          completions: {'2026-05-10': 1},
        ),
      );

      expect(provider.revision, greaterThan(revBefore));
      final afterAdd = provider.combinedHeatmap(12, today: anchor);
      expect(identical(first, afterAdd), isFalse);
      expect(afterAdd['2026-05-10'], 5);
    },
  );
}
