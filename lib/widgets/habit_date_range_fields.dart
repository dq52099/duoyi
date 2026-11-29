import 'app_date_format.dart';
import 'package:flutter/material.dart';

import '../core/design_tokens.dart';
import '../core/i18n.dart';
import '../core/i18n_date_format.dart';
import 'app_date_picker.dart';
import 'surface_components.dart';

DateTime habitDateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

bool habitDateRangeIsValid(DateTime? startDate, DateTime? endDate) {
  if (startDate == null || endDate == null) return true;
  return !habitDateOnly(endDate).isBefore(habitDateOnly(startDate));
}

String habitDateRangeLabel(
  DateTime? startDate,
  DateTime? endDate, {
  String? pattern,
}) {
  if (startDate == null && endDate == null) {
    return I18n.tr('habit.date_range.long_term');
  }
  if (startDate != null && endDate != null) {
    return '${I18nDateFormat.date(startDate, pattern: pattern)} - ${I18nDateFormat.date(endDate, pattern: pattern)}';
  }
  if (startDate != null) {
    return _dateWithRangeSuffix(
      I18nDateFormat.date(startDate, pattern: pattern),
      'habit.date_range.from_suffix',
    );
  }
  return _dateWithRangeSuffix(
    I18nDateFormat.date(endDate!, pattern: pattern),
    'habit.date_range.until_suffix',
  );
}

/// 单日期 + 起/止标记：zh 为后缀（「2026-01-01 起」）；en 的 from/until 是
/// 前置介词，suffix 键结构无法表达，按语言调整语序（「from 2026-01-01」）。
String _dateWithRangeSuffix(String date, String suffixKey) {
  final suffix = I18n.tr(suffixKey);
  return I18n.current == AppLocale.en ? '$suffix $date' : '$date $suffix';
}

class HabitDateRangeFields extends StatelessWidget {
  final DateTime? startDate;
  final DateTime? endDate;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;

  const HabitDateRangeFields({
    super.key,
    required this.startDate,
    required this.endDate,
    required this.onStartChanged,
    required this.onEndChanged,
  });

  @override
  Widget build(BuildContext context) {
    final startRow = _HabitDateRow(
      label: I18n.tr('habit.date_range.start'),
      value: startDate,
      emptyLabel: I18n.tr('habit.date_range.start_empty'),
      onPick: () => _pickStart(context),
      onClear: startDate == null ? null : () => onStartChanged(null),
    );
    final endRow = _HabitDateRow(
      label: I18n.tr('habit.date_range.end'),
      value: endDate,
      emptyLabel: I18n.tr('habit.date_range.end_empty'),
      onPick: () => _pickEnd(context),
      onClear: endDate == null ? null : () => onEndChanged(null),
    );
    return AppSurfaceCard(
      padding: const EdgeInsets.all(12),
      borderRadius: BorderRadius.circular(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.date_range_outlined, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  I18n.tr('habit.date_range.title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 460) {
                return Row(
                  children: [
                    Expanded(child: startRow),
                    const SizedBox(width: 8),
                    Expanded(child: endRow),
                  ],
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [startRow, const SizedBox(height: 8), endRow],
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _pickStart(BuildContext context) async {
    final first = DateTime(2000);
    final last = endDate == null
        ? DateTime(2100, 12, 31)
        : habitDateOnly(endDate!);
    final initial = _clampDay(startDate ?? DateTime.now(), first, last);
    final picked = await AppDatePicker.pickSolar(
      context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      title: I18n.tr('habit.date_range.pick_start'),
    );
    if (picked != null) onStartChanged(habitDateOnly(picked));
  }

  Future<void> _pickEnd(BuildContext context) async {
    final first = startDate == null
        ? DateTime(2000)
        : habitDateOnly(startDate!);
    final last = DateTime(2100, 12, 31);
    final initial = _clampDay(
      endDate ?? startDate ?? DateTime.now(),
      first,
      last,
    );
    final picked = await AppDatePicker.pickSolar(
      context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      title: I18n.tr('habit.date_range.pick_end'),
    );
    if (picked != null) onEndChanged(habitDateOnly(picked));
  }

  DateTime _clampDay(DateTime value, DateTime first, DateTime last) {
    final day = habitDateOnly(value);
    if (day.isBefore(first)) return first;
    if (day.isAfter(last)) return last;
    return day;
  }
}

class _HabitDateRow extends StatelessWidget {
  final String label;
  final DateTime? value;
  final String emptyLabel;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  const _HabitDateRow({
    required this.label,
    required this.value,
    required this.emptyLabel,
    required this.onPick,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final radius =
        appSurfaceStyleOf(context)?.smallTileRadius ??
        DesignTokens.radiusControl;
    final pillFill = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.18 : 0.28),
      cs.surface,
    );
    final pillBorder = cs.outlineVariant.withValues(
      alpha: isDark ? 0.22 : 0.30,
    );
    return Material(
      color: pillFill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: pillBorder, width: 0.45),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: onPick,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                        fontWeight: DesignTokens.fontWeightRegular,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value == null
                          ? emptyLabel
                          : AppDateFormat.date(context, value!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: value == null
                            ? cs.onSurfaceVariant
                            : cs.onSurface,
                        fontWeight: DesignTokens.fontWeightRegular,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (onClear != null)
                IconButton(
                  tooltip: I18n.tr('action.clear'),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  icon: Icon(
                    Icons.close,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                  onPressed: onClear,
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: cs.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
