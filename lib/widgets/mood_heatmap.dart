import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../core/heatmap_calendar.dart';
import '../core/heatmap_ui_copy.dart';
import '../core/i18n.dart';
import '../core/design_tokens.dart';
import 'calendar_heatmap.dart';
import '../models/diary_entry.dart';

/// 近 N 周心情热图：每格代表一天，颜色由当天日记的心情决定；无日记则中性灰。
class MoodHeatmap extends StatelessWidget {
  final Map<String, DiaryEntry> entriesByDate;
  final int weeks;
  final DateTime? today;
  final ValueChanged<DateTime>? onOpenDay;

  const MoodHeatmap({
    super.key,
    required this.entriesByDate,
    this.weeks = 12,
    this.today,
    this.onOpenDay,
  });

  /// 五档心情语义色：亮色档沿用既有取值；暗色档换用更亮的同色相档，
  /// 避免暗色主题下沿用亮色档的深色值在深背景上发闷、难以分辨。
  Color _moodColor(Mood m, bool isDark) {
    if (!isDark) {
      return switch (m) {
        Mood.awesome => const Color(0xFF2E7D32),
        Mood.good => const Color(0xFF66BB6A),
        Mood.okay => const Color(0xFFFFCA28),
        Mood.bad => const Color(0xFFEF6C00),
        Mood.terrible => const Color(0xFFD32F2F),
      };
    }
    return switch (m) {
      Mood.awesome => const Color(0xFF4CAF50),
      Mood.good => const Color(0xFF81C784),
      // bad 用 orange400 而非 orange300：与 okay(amber300) 色相只差约 10°，
      // 10px 小色块主要靠明度区分，300 档两档明度几乎相同难以分辨。
      Mood.okay => const Color(0xFFFFD54F),
      Mood.bad => const Color(0xFFFFA726),
      Mood.terrible => const Color(0xFFE57373),
    };
  }

  /// The translucent semantic layer is retained over a visible tile backing.
  Color _emptyColor(ColorScheme cs, bool isDark) {
    return cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.12 : 0.22);
  }

  Color _colorFor(Mood? m, ColorScheme cs, bool isDark) {
    if (m == null) return _emptyColor(cs, isDark);
    return _moodColor(m, isDark);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppLocale>(
    valueListenable: I18n.localeListenable,
    builder: (context, locale, _) {
      final copy = HeatmapUiCopy(locale);
      final theme = Theme.of(context);
      final cs = theme.colorScheme;
      final isDark = theme.brightness == Brightness.dark;
      final window = HeatmapCalendarWindow(weeks: weeks, today: today);
      DiaryEntry? entryFor(DateTime day) =>
          entriesByDate[HeatmapCalendarWindow.dateKey(day)];
      final loggedDays = window.visibleDays
          .where((day) => entryFor(day) != null)
          .length;
      String describe(DateTime day) {
        final entry = entryFor(day);
        if (entry == null) return copy.noEntry;
        return entry.mood == null ? copy.noMood : copy.mood(entry.mood!);
      }

      final noMoodColor = Color.alphaBlend(
        cs.onSurface.withValues(alpha: 0.16),
        cs.surface,
      );
      Color colorFor(DateTime day) {
        final entry = entryFor(day);
        return entry == null
            ? _emptyColor(cs, isDark)
            : entry.mood == null
            ? noMoodColor
            : _moodColor(entry.mood!, isDark);
      }

      Widget sample(Color color, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(DesignTokens.radiusXs),
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.24),
                width: 0.5,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: DesignTokens.fontSizeCaption,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            copy.moodTitle,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.normal),
          ),
          const SizedBox(height: 6),
          _MoodEmptyTileBacking(
            empty: _emptyColor(cs, isDark),
            backing: isDark
                ? Color.alphaBlend(cs.onSurface.withValues(alpha: 0.30), cs.surface)
                : const Color(0xFFECEFF4),
            child: CalendarHeatmap(
            window: window,
            title: copy.moodTitle,
            showTitle: false,
            summary: Text(
              copy.loggedDays(loggedDays),
              style: TextStyle(
                fontSize: DesignTokens.fontSizeSecondary,
                color: cs.primary,
              ),
            ),
            emptyLabel: loggedDays == 0 ? copy.emptyMood : null,
            describeDay: describe,
            colorForDay: colorFor,
            onOpenDay: onOpenDay,
            openDayLabel: (day) =>
                entryFor(day) == null ? copy.writeDiary : copy.openDiary,
            legend: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    sample(_emptyColor(cs, isDark), copy.noEntry),
                    sample(noMoodColor, copy.noMood),
                    for (final mood in Mood.values)
                      sample(_colorFor(mood, cs, isDark), copy.mood(mood)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  copy.moodHint,
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
              ],
            ),
            ),
          ),
        ],
      );
    },
  );
}

/// Paint only beneath the existing empty decorations, preserving the shared
/// calendar's geometry, selection, semantics and legacy theme-color contract.
class _MoodEmptyTileBacking extends SingleChildRenderObjectWidget {
  final Color empty;
  final Color backing;

  const _MoodEmptyTileBacking({
    required this.empty,
    required this.backing,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMoodEmptyTileBacking(empty, backing);

  @override
  void updateRenderObject(BuildContext context, _RenderMoodEmptyTileBacking renderObject) {
    renderObject.update(empty, backing);
  }
}

class _RenderMoodEmptyTileBacking extends RenderProxyBox {
  Color _empty;
  Color _backing;

  _RenderMoodEmptyTileBacking(this._empty, this._backing);

  void update(Color empty, Color backing) {
    if (_empty == empty && _backing == backing) return;
    _empty = empty;
    _backing = backing;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void visit(RenderObject object, Rect clip) {
      var visible = clip;
      if (object is RenderClipRect && object.hasSize) {
        visible = visible.intersect(MatrixUtils.transformRect(
          object.getTransformTo(this), Offset.zero & object.size,
        ));
      }
      if (visible.isEmpty) return;
      if (object is RenderDecoratedBox &&
          object.decoration is BoxDecoration &&
          (object.decoration as BoxDecoration).color == _empty) {
        final rect = MatrixUtils.transformRect(
          object.getTransformTo(this), Offset.zero & object.size,
        );
        final decoration = object.decoration as BoxDecoration;
        context.canvas.save();
        context.canvas.clipRect(visible.shift(offset));
        context.canvas.drawRRect(
          (decoration.borderRadius?.resolve(TextDirection.ltr) ?? BorderRadius.zero)
              .toRRect(rect.shift(offset)),
          Paint()..color = _backing,
        );
        context.canvas.restore();
      }
      object.visitChildren((child) => visit(child, visible));
    }
    child?.visitChildren((object) => visit(object, Offset.zero & size));
    super.paint(context, offset);
  }
}
