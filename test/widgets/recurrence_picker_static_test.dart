import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('RecurrencePicker exposes manual max occurrence editing', () {
    final source = File(
      'lib/widgets/recurrence_picker.dart',
    ).readAsStringSync();

    for (final snippet in [
      'final bool supportMaxOccurrences',
      'this.supportMaxOccurrences = true',
      'bool supportMaxOccurrences = true',
      'late final TextEditingController _maxOccurrencesCtrl',
      '_maxOccurrences = widget.initial.maxOccurrences',
      'maxWidth: 440,',
      'final controlText = appSecondaryControlTextStyle(context)',
      'final labelText = appSecondaryControlLabelStyle(context)',
      'child: AppSecondaryControlTheme(',
      'labelStyle: controlText',
      'style: controlText',
      'ReminderEditorUiCopy.weeklyDaysLabel',
      '!widget.supportMaxOccurrences',
      'ReminderEditorUiCopy.maxOccurrencesLabel',
      'prefixIcon: const Icon(Icons.repeat_one',
      'ReminderEditorUiCopy.clearMaxOccurrencesTooltip',
      '_maxOccurrencesCtrl.clear()',
    ]) {
      expect(source, contains(snippet));
    }
    expect(source, isNot(contains('recurrenceSubtitleWithMax')));
    expect(source, isNot(contains('recurrenceSubtitleWithoutMax')));
    expect(source, isNot(contains('maxOccurrencesHelper')));
  });

  test('Todo detail recurrence subtitle uses the complete rule label', () {
    final source = File(
      'lib/screens/todo_detail_screen.dart',
    ).readAsStringSync();

    final repeatTitle = source.indexOf(
      'title: Text(TodoDetailUiCopy.repeatTileTitle)',
    );
    final repeatTrailing = source.indexOf('trailing:', repeatTitle);
    expect(repeatTitle, greaterThanOrEqualTo(0));
    expect(repeatTrailing, greaterThan(repeatTitle));
    final repeatTile = source.substring(repeatTitle, repeatTrailing);
    expect(repeatTile, contains('subtitle: Text('));
    expect(repeatTile, contains('_todo.recurrence.displayLabel('));
    expect(
      repeatTile,
      contains('datePattern: AppDateFormat.patternOf(context)'),
    );
  });

  test('Goal edit hides max occurrences because goal engine is date-based', () {
    final source = File('lib/screens/goal_edit_screen.dart').readAsStringSync();

    expect(source, contains('supportMaxOccurrences: false'));
  });
}
