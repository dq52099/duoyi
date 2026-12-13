import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/heatmap_calendar.dart';
import '../core/heatmap_ui_copy.dart';
import '../core/i18n.dart';
import '../core/i18n_date_format.dart';
import '../core/design_tokens.dart';
import 'app_date_format.dart';
import 'app_date_picker.dart';
import 'surface_components.dart' show appControlBorder, appControlBorderSide;

/// Shared calendar geometry and date inspection. Compact cells have one keyboard
/// focus; full-size date controls offer an alternative to tapping small cells.
class CalendarHeatmap extends StatefulWidget {
  final HeatmapCalendarWindow window;
  final String title;
  final bool showTitle;
  final String Function(DateTime) describeDay;
  final Color Function(DateTime) colorForDay;
  final Widget legend;
  final Widget? summary;
  final String? emptyLabel;
  final ValueChanged<DateTime>? onOpenDay;
  final String Function(DateTime)? openDayLabel;

  const CalendarHeatmap({
    super.key,
    required this.window,
    required this.title,
    this.showTitle = true,
    required this.describeDay,
    required this.colorForDay,
    required this.legend,
    this.summary,
    this.emptyLabel,
    this.onOpenDay,
    this.openDayLabel,
  });

  @override
  State<CalendarHeatmap> createState() => _CalendarHeatmapState();
}

class _CalendarHeatmapState extends State<CalendarHeatmap> {
  static final LinkedHashMap<Object, Size> _labelMeasureCache =
      LinkedHashMap<Object, Size>();

  final _scroll = ScrollController();
  final _focus = FocusNode();
  late DateTime _selected = widget.window.today;
  late String _selectedKey = HeatmapCalendarWindow.dateKey(_selected);
  late String _todayKey;
  late List<String> _dayKeys;
  bool _initialScrollDone = false;
  double _pitch = 20;

  @override
  void initState() {
    super.initState();
    _syncWindowCache();
  }

  void _syncWindowCache() {
    _todayKey = HeatmapCalendarWindow.dateKey(widget.window.today);
    final total = widget.window.weeks * 7;
    _dayKeys = List<String>.generate(
      total,
      (index) => HeatmapCalendarWindow.dateKey(widget.window.dayAt(index)),
      growable: false,
    );
  }

  static Size _measureLabel(
    String text,
    TextStyle style,
    TextDirection direction,
    TextScaler scaler,
    Locale? locale,
  ) {
    final key = Object.hash(
      text,
      style.fontSize,
      style.fontFamily,
      style.fontWeight,
      style.letterSpacing,
      scaler.scale(style.fontSize ?? 11.0),
      direction,
      locale,
    );
    final cached = _labelMeasureCache.remove(key);
    if (cached != null) {
      _labelMeasureCache[key] = cached;
      return cached;
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: direction,
      textScaler: scaler,
      locale: locale,
      maxLines: 1,
    )..layout();
    final measured = painter.size;
    painter.dispose();
    if (_labelMeasureCache.length >= 128) {
      _labelMeasureCache.remove(_labelMeasureCache.keys.first);
    }
    _labelMeasureCache[key] = measured;
    return measured;
  }

  @override
  void didUpdateWidget(CalendarHeatmap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.window.start != widget.window.start ||
        oldWidget.window.weeks != widget.window.weeks ||
        oldWidget.window.today != widget.window.today) {
      _syncWindowCache();
    }
    if (!widget.window.contains(_selected)) {
      _selected = widget.window.today;
      _selectedKey = _todayKey;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _select(DateTime day, {bool focusGrid = false}) {
    if (!widget.window.contains(day)) return;
    setState(() {
      _selected = day;
      _selectedKey = HeatmapCalendarWindow.dateKey(day);
    });
    if (focusGrid) _focus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final column =
          HeatmapCalendarWindow.dayDistance(widget.window.start, _selected) ~/
          7;
      final left = column * _pitch;
      final right = left + _pitch;
      final position = _scroll.position;
      if (left < position.pixels) {
        _scroll.jumpTo(left.clamp(0, position.maxScrollExtent));
      } else if (right > position.pixels + position.viewportDimension) {
        _scroll.jumpTo(
          (right - position.viewportDimension).clamp(
            0,
            position.maxScrollExtent,
          ),
        );
      }
    });
  }

  void _move(int days) =>
      _select(HeatmapCalendarWindow.shiftDay(_selected, days));

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft) {
      _move(-7);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _move(7);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      if (_selected.weekday > DateTime.monday) _move(-1);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      if (_selected.weekday < DateTime.sunday) _move(1);
    } else if (key == LogicalKeyboardKey.home) {
      _select(widget.window.start);
    } else if (key == LogicalKeyboardKey.end) {
      _select(widget.window.today);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.space) {
      _select(_selected);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Future<void> _pickDay() async {
    final day = await AppDatePicker.pickSolar(
      context,
      initialDate: _selected,
      firstDate: widget.window.start,
      lastDate: widget.window.today,
    );
    if (!mounted || day == null) return;
    _select(day);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppLocale>(
    valueListenable: I18n.localeListenable,
    builder: (context, locale, _) {
      final copy = HeatmapUiCopy(locale);
      final cs = Theme.of(context).colorScheme;
      final datePattern = AppDateFormat.patternOf(context);
      final textStyle = TextStyle(
        fontSize: DesignTokens.fontSizeCaption,
        color: cs.onSurfaceVariant,
        fontWeight: FontWeight.normal,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.showTitle && widget.title.trim().isNotEmpty) ...[
            ExcludeSemantics(
              child: Text(
                widget.title,
                softWrap: true,
                style: TextStyle(
                  fontSize: DesignTokens.fontSizeBase,
                  color: cs.onSurface,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ),
            const SizedBox(height: DesignTokens.spaceXs),
          ],
          Text(
            copy.range(
              widget.window.start,
              widget.window.today,
              pattern: datePattern,
            ),
            style: textStyle.copyWith(fontSize: DesignTokens.fontSizeCaption),
          ),
          if (widget.summary != null) ...[
            const SizedBox(height: DesignTokens.spaceSm),
            _summaryBanner(context, widget.summary!),
          ],
          const SizedBox(height: DesignTokens.spaceSm),
          LayoutBuilder(
            builder: (context, constraints) {
              final textDirection = Directionality.of(context);
              final textScaler = MediaQuery.textScalerOf(context);
              final appLocale = Localizations.maybeLocaleOf(context);
              final measureStyle = DefaultTextStyle.of(context).style.merge(
                textStyle,
              );
              final scale = textScaler.scale(11) / 11;
              final available = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : 360.0;
              var labelWidth = 0.0;
              var labelHeight = 0.0;
              for (final day in [1, 3, 5, 7]) {
                final size = _measureLabel(
                  copy.weekday(day),
                  measureStyle,
                  textDirection,
                  textScaler,
                  appLocale,
                );
                labelWidth = math.max(labelWidth, size.width);
                labelHeight = math.max(labelHeight, size.height);
              }
              final axisWidth = math.max(32.0, labelWidth + 6);
              final gridViewportWidth = math.max(0.0, available - axisWidth);
              final maxCell = widget.window.weeks <= 16 ? 26.0 : 24.0;
              final fitsCompactWindow =
                  widget.window.weeks <= 12 &&
                  scale <= 1.25 &&
                  gridViewportWidth >= widget.window.weeks * 19.0;
              final cell = fitsCompactWindow
                  ? ((gridViewportWidth - 4.0) / widget.window.weeks - 3)
                        .clamp(16.0, maxCell)
                        .floorToDouble()
                  : ((available - 42) / widget.window.weeks - 3).clamp(
                      16.0,
                      maxCell,
                    );
              _pitch = math.max(cell + 3, labelHeight + 3);
              final start = widget.window.start;
              final months = [(column: 0, date: start)];
              for (
                var month = DateTime(start.year, start.month + 1);
                widget.window.contains(month);
                month = DateTime(month.year, month.month + 1)
              ) {
                final column =
                    HeatmapCalendarWindow.dayDistance(start, month) ~/ 7;
                months.add((column: column, date: month));
              }
              // Month starts are chronological, including a possible second
              // start in column zero. Prefer the new month over a short tail.
              if (start.day != 1 &&
                  months.length > 1 &&
                  months[1].column <= 1) {
                months.removeAt(0);
              }

              final gridWidth = widget.window.weeks * _pitch;
              final fitNoScroll =
                  fitsCompactWindow && gridWidth + 4 <= gridViewportWidth;
              final cellsWidth = fitNoScroll
                  ? gridViewportWidth
                  : gridWidth + 36 * scale;
              final labels = <({double left, double width, String text})>[];
              var headerHeight = 22.0;
              var prevRight = -8.0;
              for (var i = 0; i < months.length; i++) {
                final month = months[i];
                final text = copy.month(month.date);
                final size = _measureLabel(
                  text,
                  measureStyle,
                  textDirection,
                  textScaler,
                  appLocale,
                );
                final width = size.width + 4.0;
                final idealLeft = month.column * _pitch + 1.5;
                final minLeft = prevRight + 8.0;
                final left = math.max(idealLeft, minLeft);
                if (left + width > cellsWidth) continue;
                if (idealLeft < minLeft && i + 1 < months.length) {
                  final nextLeft = months[i + 1].column * _pitch + 1.5;
                  if (left + width + 8.0 > nextLeft) continue;
                }
                labels.add((left: left, width: width, text: text));
                headerHeight = math.max(headerHeight, size.height + 4);
                prevRight = left + width;
              }

              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || _initialScrollDone || !_scroll.hasClients) {
                  return;
                }
                _initialScrollDone = true;
                _scroll.jumpTo(_scroll.position.maxScrollExtent);
              });
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: axisWidth,
                    child: Column(
                      children: [
                        SizedBox(height: headerHeight),
                        for (var day = 1; day <= 7; day++)
                          SizedBox(
                            height: _pitch,
                            child: Center(
                              child: day.isOdd
                                  ? Text(
                                      copy.weekday(day),
                                      style: textStyle.copyWith(
                                        color: cs.onSurfaceVariant,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Focus(
                      key: const ValueKey('heatmap_grid_focus'),
                      focusNode: _focus,
                      onKeyEvent: _handleKey,
                      onFocusChange: (_) {
                        if (mounted) setState(() {});
                      },
                      child: Semantics(
                        label: widget.title,
                        hint: copy.inspectHint,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              DesignTokens.radiusSm,
                            ),
                            border: Border.all(
                              color: _focus.hasFocus
                                  ? cs.primary
                                  : Colors.transparent,
                              width: 0.5,
                            ),
                          ),
                          child: ClipRect(
                            child: Scrollbar(
                              controller: _scroll,
                              child: SingleChildScrollView(
                                key: const ValueKey('heatmap_scroll'),
                                controller: _scroll,
                                scrollDirection: Axis.horizontal,
                                child: SizedBox(
                                  width: cellsWidth,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: cellsWidth,
                                        height: headerHeight,
                                        child: Stack(
                                          children: [
                                            for (final label in labels)
                                              Positioned(
                                                left: label.left,
                                                width: label.width,
                                                child: Text(
                                                  label.text,
                                                  maxLines: 1,
                                                  softWrap: false,
                                                  overflow: TextOverflow.clip,
                                                  style: textStyle,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      RepaintBoundary(
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            for (
                                              var column = 0;
                                              column < widget.window.weeks;
                                              column++
                                            )
                                              Column(
                                                children: [
                                                  for (
                                                    var row = 0;
                                                    row < 7;
                                                    row++
                                                  )
                                                    _cell(
                                                      context,
                                                      column * 7 + row,
                                                      cell,
                                                      copy,
                                                      I18nDateFormat.date(
                                                        widget.window.dayAt(
                                                          column * 7 + row,
                                                        ),
                                                        pattern: datePattern,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          widget.legend,
          const SizedBox(height: 8),
          _dayControls(context, locale, copy),
          if (widget.emptyLabel != null) ...[
            const SizedBox(height: DesignTokens.spaceXs),
            Text(
              widget.emptyLabel!,
              key: const ValueKey('heatmap_empty_hint'),
              style: TextStyle(
                fontSize: DesignTokens.fontSizeCaption,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ],
      );
    },
  );

  Widget _dayControls(
    BuildContext context,
    AppLocale locale,
    HeatmapUiCopy copy,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final date = AppDateFormat.date(context, _selected);
    final detail = widget.describeDay(_selected);
    final openDay = widget.onOpenDay;
    final openLabel = widget.openDayLabel;
    const target = BoxConstraints.tightFor(width: 48, height: 48);
    final pillColor = theme.brightness == Brightness.dark
        ? cs.surfaceContainerHighest.withValues(alpha: 0.6)
        : const Color(0xFFF3F4F6);
    final buttonStyle = TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: EdgeInsets.zero,
      textStyle: theme.textTheme.labelLarge?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.normal,
      ),
    );

    // Keep the picker with its arrows and the selected detail with its action.
    // Each group can take a full line without reducing the tap targets.
    return OverflowBar(
      alignment: MainAxisAlignment.spaceBetween,
      overflowAlignment: OverflowBarAlignment.center,
      spacing: 8,
      overflowSpacing: 8,
      children: [
        Material(
          color: pillColor,
          shape: const StadiumBorder(),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: const ValueKey('heatmap_previous_day'),
                tooltip: locale == AppLocale.en ? 'Previous day' : '前一天',
                constraints: target,
                onPressed: _selectedKey == _dayKeys.first
                    ? null
                    : () => _move(-1),
                icon: const Icon(Icons.chevron_left, size: 20),
              ),
              Flexible(
                child: TextButton(
                  key: const ValueKey('heatmap_selected_date'),
                  style: buttonStyle,
                  onPressed: _pickDay,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(date, maxLines: 1, softWrap: false),
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('heatmap_next_day'),
                tooltip: locale == AppLocale.en ? 'Next day' : '后一天',
                constraints: target,
                onPressed: _selectedKey == _todayKey ? null : () => _move(1),
                icon: const Icon(Icons.chevron_right, size: 20),
              ),
              IconButton(
                key: const ValueKey('heatmap_today'),
                tooltip: copy.today,
                constraints: target,
                onPressed: () => _select(widget.window.today),
                icon: const Icon(Icons.today_outlined, size: 20),
              ),
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Semantics(
                liveRegion: true,
                label: '$date · $detail',
                excludeSemantics: true,
                child: AnimatedSwitcher(
                  duration: DesignTokens.durationFast,
                  child: Container(
                    key: ValueKey(_selectedKey),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        widget.colorForDay(_selected).withValues(
                          alpha: theme.brightness == Brightness.dark
                              ? 0.16
                              : 0.10,
                        ),
                        cs.surface,
                      ),
                      borderRadius: BorderRadius.circular(
                        DesignTokens.radiusControl,
                      ),
                      border: appControlBorder(context),
                    ),
                    child: Text(
                      detail,
                      key: const ValueKey('heatmap_selected_detail'),
                      style: TextStyle(
                        fontSize: DesignTokens.fontSizeSecondary,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (openDay != null && openLabel != null) ...[
              const SizedBox(width: 8),
              Flexible(
                child: TextButton(
                  key: const ValueKey('heatmap_open_day'),
                  style: buttonStyle,
                  onPressed: () => openDay(_selected),
                  child: Text(openLabel(_selected), textAlign: TextAlign.center),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _summaryBanner(BuildContext context, Widget child) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: dark ? 0.12 : 0.07),
        borderRadius: BorderRadius.circular(DesignTokens.radiusControl),
        border: Border.fromBorderSide(appControlBorderSide(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: DesignTokens.spaceMd,
          vertical: DesignTokens.spaceSm,
        ),
        child: child,
      ),
    );
  }

  Widget _cell(
    BuildContext context,
    int dayIndex,
    double cell,
    HeatmapUiCopy copy,
    String formattedDate,
  ) {
    final day = widget.window.dayAt(dayIndex);
    if (!widget.window.contains(day)) {
      return SizedBox(width: _pitch, height: _pitch);
    }
    final cs = Theme.of(context).colorScheme;
    final dayKey = _dayKeys[dayIndex];
    final selected = dayKey == _selectedKey;
    final today = dayKey == _todayKey;
    final color = widget.colorForDay(day);
    final label =
        '$formattedDate · ${widget.describeDay(day)}${today ? ' · ${copy.today}' : ''}';
    return Semantics(
      key: ValueKey('heatmap_day_$dayKey'),
      button: true,
      selected: selected,
      label: label,
      onTap: () => _select(day),
      child: ExcludeSemantics(
        child: Tooltip(
          message: label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _select(day, focusGrid: true),
            child: SizedBox(
              width: _pitch,
              height: _pitch,
              child: Center(
                child: Container(
                  width: cell + 2,
                  height: cell + 2,
                  padding: const EdgeInsets.all(1),
                  decoration: selected
                      ? BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(
                            DesignTokens.radiusSm,
                          ),
                          border: Border.all(color: cs.primary, width: 0.5),
                          boxShadow: [
                            BoxShadow(
                              color: cs.primary.withValues(alpha: 0.28),
                              blurRadius: 0,
                              spreadRadius: 1.0,
                            ),
                          ],
                        )
                      : null,
                  child: Container(
                    key: ValueKey('heatmap_day_fill_$dayKey'),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: today
                        ? Align(
                            alignment: Alignment.bottomRight,
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Container(
                                width: 3,
                                height: 3,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: color.computeLuminance() > 0.179
                                      ? Colors.black
                                      : Colors.white,
                                ),
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
