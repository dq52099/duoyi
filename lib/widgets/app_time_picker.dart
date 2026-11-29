import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/design_tokens.dart';
import '../core/i18n.dart';
import '../core/i18n_date_format.dart';
import 'surface_components.dart';

class AppTimePicker {
  AppTimePicker._();

  static Future<TimeOfDay?> show(
    BuildContext context, {
    required TimeOfDay initialTime,
    String? title,
    String? subtitle,
    String? titleKey,
    String? subtitleKey,
    int minuteStep = 5,
  }) {
    return showAppModalSheet<TimeOfDay>(
      context: context,
      builder: (_) => _AppTimePickerSheet(
        initialTime: initialTime,
        title: title,
        subtitle: subtitle,
        titleKey: titleKey,
        subtitleKey: subtitleKey,
        minuteStep: minuteStep,
      ),
    );
  }

  static String format(TimeOfDay time) {
    return I18nDateFormat.timeOfDay(hour: time.hour, minute: time.minute);
  }

  static TimeOfDay nextHalfHour([DateTime? from]) {
    final now = from ?? DateTime.now();
    if (now.minute < 30) return TimeOfDay(hour: now.hour, minute: 30);
    return TimeOfDay(hour: (now.hour + 1) % 24, minute: 0);
  }
}

class _AppTimePickerSheet extends StatefulWidget {
  final TimeOfDay initialTime;
  final String? title;
  final String? subtitle;
  final String? titleKey;
  final String? subtitleKey;
  final int minuteStep;

  const _AppTimePickerSheet({
    required this.initialTime,
    this.title,
    this.subtitle,
    this.titleKey,
    this.subtitleKey,
    required this.minuteStep,
  });

  @override
  State<_AppTimePickerSheet> createState() => _AppTimePickerSheetState();
}

class _AppTimePickerSheetState extends State<_AppTimePickerSheet> {
  late int _hour;
  late int _minute;
  late List<int> _minutes;
  late FixedExtentScrollController _hourController;
  late FixedExtentScrollController _minuteController;
  ModalRoute<dynamic>? _owningRoute;

  @override
  void initState() {
    super.initState();
    final step = _normalizedStep(widget.minuteStep);
    _minutes = [for (var m = 0; m < 60; m += step) m];
    final rounded = _roundedTime(widget.initialTime);
    _hour = rounded.hour;
    _minute = rounded.minute;
    _hourController = FixedExtentScrollController(initialItem: _hour);
    _minuteController = FixedExtentScrollController(
      initialItem: _minutes.indexOf(_minute).clamp(0, _minutes.length - 1),
    );
    I18n.localeListenable.addListener(_onLocaleChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _owningRoute ??= ModalRoute.of(context);
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_onLocaleChanged);
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  void _handleCancel() {
    if (!mounted) return;
    final route = _owningRoute ?? ModalRoute.of(context);
    if (route == null || !route.isActive || !route.isCurrent) return;
    route.navigator?.pop();
  }

  void _handleConfirm() {
    if (!mounted) return;
    final route = _owningRoute ?? ModalRoute.of(context);
    if (route == null || !route.isActive || !route.isCurrent) return;
    route.navigator?.pop(_value);
  }

  int _normalizedStep(int step) {
    if (step <= 0 || 60 % step != 0) return 5;
    return step;
  }

  TimeOfDay _roundedTime(TimeOfDay time) {
    final step = _normalizedStep(widget.minuteStep);
    final rounded = ((time.minute + step - 1) ~/ step * step)
        .clamp(0, 60)
        .toInt();
    if (rounded == 60) {
      return TimeOfDay(hour: (time.hour + 1) % 24, minute: 0);
    }
    return TimeOfDay(hour: time.hour, minute: rounded);
  }

  TimeOfDay get _value => TimeOfDay(hour: _hour, minute: _minute);

  void _setValue(TimeOfDay value) {
    final rounded = _roundedTime(value);
    setState(() {
      _hour = rounded.hour;
      _minute = rounded.minute;
    });
    _hourController.animateToItem(
      _hour,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
    _minuteController.animateToItem(
      _minutes.indexOf(_minute).clamp(0, _minutes.length - 1),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  void _shiftMinutes(int delta) {
    final total = (_hour * 60 + _minute + delta) % (24 * 60);
    final normalized = total < 0 ? total + 24 * 60 : total;
    _setValue(TimeOfDay(hour: normalized ~/ 60, minute: normalized % 60));
  }

  String _resolveTitle() {
    if (widget.titleKey != null) return I18n.tr(widget.titleKey!);
    if (widget.title != null) return widget.title!;
    return I18n.tr('picker.time.title');
  }

  String? _resolveSubtitle() {
    if (widget.subtitleKey != null) return I18n.tr(widget.subtitleKey!);
    return widget.subtitle;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final pillRadius = BorderRadius.circular(
      appSurfaceStyleOf(context)?.smallTileRadius ?? DesignTokens.radiusLg,
    );
    final pillBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.16 : 0.08),
      cs.surface,
    );
    final pillForeground = appReadableForeground(pillBg, cs.primary);
    final wheelContainerBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.14 : 0.22),
      cs.surface,
    );
    final wheelBorderColor = cs.outlineVariant.withValues(
      alpha: isDark ? 0.22 : 0.30,
    );
    final dividerColor = cs.primary.withValues(alpha: isDark ? 0.28 : 0.20);
    final isZh = I18n.current == AppLocale.zh;
    final captionStyle = theme.textTheme.labelSmall?.copyWith(
      color: cs.onSurfaceVariant,
      fontWeight: FontWeight.normal,
    );
    return AppModalSheet(
      title: _resolveTitle(),
      subtitle: _resolveSubtitle(),
      maxWidth: 400,
      actions: [
        TextButton(
          onPressed: _handleCancel,
          child: Text(I18n.tr('action.cancel')),
        ),
        FilledButton(
          onPressed: _handleConfirm,
          child: Text(I18n.tr('action.confirm')),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            label: AppTimePicker.format(_value),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: pillBg,
                borderRadius: pillRadius,
                border: Border.all(
                  color: cs.primary.withValues(alpha: isDark ? 0.24 : 0.16),
                  width: 0.5,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                AppTimePicker.format(_value),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontSize: 28,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.normal,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: pillForeground,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _TimeShiftButtons(onShift: _shiftMinutes),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              _PresetChip(
                label: I18n.tr('picker.time.preset_morning'),
                onTap: () => _setValue(const TimeOfDay(hour: 9, minute: 0)),
              ),
              _PresetChip(
                label: I18n.tr('picker.time.preset_noon'),
                onTap: () => _setValue(const TimeOfDay(hour: 12, minute: 0)),
              ),
              _PresetChip(
                label: I18n.tr('picker.time.preset_evening'),
                onTap: () => _setValue(const TimeOfDay(hour: 20, minute: 0)),
              ),
              _PresetChip(
                label: I18n.tr('picker.time.preset_now'),
                onTap: () => _setValue(TimeOfDay.now()),
              ),
              _PresetChip(
                label: I18n.tr('picker.time.preset_next_slot'),
                onTap: () => _setValue(AppTimePicker.nextHalfHour()),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Builder(
            builder: (context) {
              final metrics = _wheelMetrics(context);
              final colonWidth = _measureTimeText(
                context,
                ':',
                theme.textTheme.headlineSmall,
              ).width;
              final wheelHeight = math.max(180.0, metrics.height * 4);
              return Container(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                decoration: BoxDecoration(
                  color: wheelContainerBg,
                  borderRadius: DesignTokens.borderRadiusLg,
                  border: Border.all(color: wheelBorderColor, width: 0.45),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Center(
                            child: Text(isZh ? '时' : 'Hr', style: captionStyle),
                          ),
                        ),
                        SizedBox(width: colonWidth + 4),
                        Expanded(
                          child: Center(
                            child: Text(
                              isZh ? '分' : 'Min',
                              style: captionStyle,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: wheelHeight,
                      child: Stack(
                        children: [
                          IgnorePointer(
                            child: Center(
                              child: Container(
                                height: metrics.height,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: cs.primary.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Divider(
                                      height: 0.5,
                                      thickness: 0.5,
                                      color: dividerColor,
                                    ),
                                    Divider(
                                      height: 0.5,
                                      thickness: 0.5,
                                      color: dividerColor,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          LayoutBuilder(
                            builder: (context, constraints) =>
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: SizedBox(
                                    width: math.max(
                                      constraints.maxWidth,
                                      metrics.width * 2 + colonWidth + 16,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: _Wheel(
                                            controller: _hourController,
                                            itemExtent: metrics.height,
                                            count: 24,
                                            labelBuilder: (i) =>
                                                i.toString().padLeft(2, '0'),
                                            onSelectedItemChanged: (i) =>
                                                setState(() => _hour = i),
                                          ),
                                        ),
                                        Text(
                                          ':',
                                          style: theme.textTheme.headlineSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.normal,
                                                color: cs.onSurface.withValues(
                                                  alpha: 0.55,
                                                ),
                                              ),
                                        ),
                                        Expanded(
                                          child: _Wheel(
                                            controller: _minuteController,
                                            itemExtent: metrics.height,
                                            count: _minutes.length,
                                            labelBuilder: (i) => _minutes[i]
                                                .toString()
                                                .padLeft(2, '0'),
                                            onSelectedItemChanged: (i) =>
                                                setState(
                                                  () => _minute = _minutes[i],
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

Size _measureTimeText(BuildContext context, String text, TextStyle? style) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
  )..layout();
  try {
    return painter.size;
  } finally {
    painter.dispose();
  }
}

Size _wheelMetrics(BuildContext context) {
  final style = Theme.of(context).textTheme.titleLarge?.copyWith(
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  double width = 0;
  double height = 44;
  for (var i = 0; i < 60; i++) {
    final size = _measureTimeText(context, i.toString().padLeft(2, '0'), style);
    width = math.max(width, size.width + 8);
    height = math.max(height, size.height + 8);
  }
  return Size(width, height);
}

class _TimeShiftButtons extends StatelessWidget {
  final ValueChanged<int> onShift;
  const _TimeShiftButtons({required this.onShift});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const states = <WidgetState>{};
    final buttonStyle = theme.outlinedButtonTheme.style;
    final textStyle = theme.textTheme.labelLarge?.merge(
      buttonStyle?.textStyle?.resolve(states),
    );
    final padding =
        (buttonStyle?.padding?.resolve(states) ??
                const EdgeInsets.symmetric(horizontal: 24))
            .resolve(Directionality.of(context));
    final labels = [
      I18n.tr('picker.time.earlier_30m'),
      I18n.tr('picker.time.later_30m'),
    ];
    final widths = labels
        .map((label) => _measureTimeText(context, label, textStyle).width)
        .toList();
    final requiredWidth = widths.reduce(math.max) + padding.horizontal + 24 + 8;
    Widget button(int index) => OutlinedButton.icon(
      onPressed: () => onShift(index == 0 ? -30 : 30),
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
      icon: Icon(
        index == 0
            ? Icons.keyboard_arrow_left_rounded
            : Icons.keyboard_arrow_right_rounded,
      ),
      label: Text(labels[index], textAlign: TextAlign.center),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (requiredWidth * 2 + 8 <= constraints.maxWidth) {
          return Row(
            children: [
              Expanded(child: button(0)),
              const SizedBox(width: 8),
              Expanded(child: button(1)),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [button(0), const SizedBox(height: 8), button(1)],
        );
      },
    );
  }
}

class _PresetChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PresetChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      label: Text(label),
      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
      onPressed: onTap,
    );
  }
}

class _Wheel extends StatelessWidget {
  final FixedExtentScrollController controller;
  final double itemExtent;
  final int count;
  final String Function(int index) labelBuilder;
  final ValueChanged<int> onSelectedItemChanged;

  const _Wheel({
    required this.controller,
    required this.itemExtent,
    required this.count,
    required this.labelBuilder,
    required this.onSelectedItemChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: itemExtent,
      physics: const FixedExtentScrollPhysics(),
      perspective: 0.003,
      overAndUnderCenterOpacity: 0.42,
      onSelectedItemChanged: onSelectedItemChanged,
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: count,
        builder: (context, index) {
          final text = labelBuilder(index);
          return Semantics(
            label: text,
            child: Center(
              child: Text(
                text,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: cs.onSurface,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
