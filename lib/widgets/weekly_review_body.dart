import 'package:flutter/material.dart';

import '../core/design_tokens.dart';
import '../core/i18n.dart';
import '../core/weekly_review_summary.dart';
import 'surface_components.dart';

/// Compact tinted metric strip for weekly review stats and fallback summaries.
class WeeklyReviewStatsStrip extends StatelessWidget {
  final WeeklyReviewStats? stats;
  final String? fallbackSummary;
  final bool showPeriodBadge;

  const WeeklyReviewStatsStrip({
    super.key,
    required this.stats,
    this.fallbackSummary,
    this.showPeriodBadge = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _effectiveCardBackground(context);
    final isEn = I18n.current == AppLocale.en;
    final radius =
        appSurfaceStyleOf(context)?.smallTileRadius ?? DesignTokens.radiusControl;

    if (stats == null) {
      final summary = fallbackSummary?.trim() ?? '';
      if (summary.isEmpty) return const SizedBox.shrink();
      final fg = appReadableForeground(
        cardBg,
        cs.onSurface.withValues(alpha: 0.80),
      );
      return Semantics(
        container: true,
        child: Text(
          summary,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: fg,
            fontWeight: FontWeight.normal,
          ),
        ),
      );
    }

    final resolvedStats = stats!;
    final periodLabel = switch (resolvedStats.period) {
      WeeklyReviewPeriod.thisWeek => isEn ? 'This week' : '本周',
      WeeklyReviewPeriod.lastWeek => isEn ? 'Last week' : '上周',
      WeeklyReviewPeriod.custom => resolvedStats.customPeriodLabel.trim(),
    };

    final items = <({IconData icon, String label, Color accent})>[
      (
        icon: Icons.check_circle_outline,
        label: isEn
            ? 'Tasks ${resolvedStats.completedTodos}/${resolvedStats.totalTodos}'
            : '待办 ${resolvedStats.completedTodos}/${resolvedStats.totalTodos}',
        accent: cs.primary,
      ),
      (
        icon: Icons.timer_outlined,
        label: isEn
            ? 'Focus ${resolvedStats.focusMinutes}m'
            : '专注 ${resolvedStats.focusMinutes}分钟',
        accent: DesignTokens.defaultError,
      ),
      (
        icon: Icons.repeat,
        label: isEn
            ? 'Streak ${resolvedStats.habitStreak}d'
            : '习惯 ${resolvedStats.habitStreak}天',
        accent: cs.tertiary,
      ),
    ];

    final periodTint = cs.primary.withValues(alpha: isDark ? 0.22 : 0.11);
    final periodBg = Color.alphaBlend(periodTint, cardBg);
    final periodFg = appReadableForeground(periodBg, cs.primary);

    return Semantics(
      container: true,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (showPeriodBadge && periodLabel.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: periodTint,
                borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
                border: Border.all(
                  color: cs.primary.withValues(alpha: isDark ? 0.30 : 0.16),
                  width: 0.45,
                ),
              ),
              child: Text(
                periodLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.2,
                  color: periodFg,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ),
          for (final item in items)
            _CompactStatPill(
              icon: item.icon,
              label: item.label,
              accent: item.accent,
              cardBg: cardBg,
              radius: radius,
              isDark: isDark,
              cs: cs,
            ),
        ],
      ),
    );
  }
}

class _CompactStatPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accent;
  final Color cardBg;
  final double radius;
  final bool isDark;
  final ColorScheme cs;

  const _CompactStatPill({
    required this.icon,
    required this.label,
    required this.accent,
    required this.cardBg,
    required this.radius,
    required this.isDark,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) {
    final tint = accent.withValues(alpha: isDark ? 0.14 : 0.075);
    final pillBg = Color.alphaBlend(tint, cardBg);
    final textFg = appReadableForeground(pillBg, cs.onSurface);
    final iconFg = appReadableForeground(pillBg, accent);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.24 : 0.14),
          width: 0.45,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 13.5, color: iconFg)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                height: 1.25,
                color: textFg,
                fontWeight: FontWeight.normal,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders either the 10-line structured [WeeklyReviewGeneration] content or
/// legacy/freeform/Markdown AI review text cleanly without raw syntax leaks.
class WeeklyReviewBody extends StatelessWidget {
  final String content;

  const WeeklyReviewBody({super.key, required this.content});

  @override
  Widget build(BuildContext context) {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return const SizedBox.shrink();

    final parsed = _parseStructuredReview(trimmed);
    if (parsed != null) {
      return _StructuredWeeklyReviewView(review: parsed);
    }
    return _MarkdownFallbackBody(content: trimmed);
  }
}

class _StructuredWeeklyReviewView extends StatelessWidget {
  final _StructuredReview review;

  const _StructuredWeeklyReviewView({required this.review});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _effectiveCardBackground(context);
    final radius =
        appSurfaceStyleOf(context)?.smallTileRadius ?? DesignTokens.radiusControl;
    final sections = <Widget>[];

    if (review.overview != null) {
      sections.add(
        _LabeledInsightBlock(
          label: review.overview!.label,
          body: review.overview!.text,
          accent: cs.primary,
          cardBg: cardBg,
          isDark: isDark,
          cs: cs,
        ),
      );
    }

    if (review.metrics.isNotEmpty) {
      sections.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < review.metrics.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              _ParsedMetricChip(
                metric: review.metrics[i],
                accent: switch (review.metrics[i].kind) {
                  _MetricKind.todos => cs.primary,
                  _MetricKind.focus => DesignTokens.defaultError,
                  _MetricKind.habits => cs.tertiary,
                },
                cardBg: cardBg,
                radius: radius,
                isDark: isDark,
                cs: cs,
              ),
            ],
          ],
        ),
      );
    }

    if (review.observation != null) {
      sections.add(
        _LabeledInsightBlock(
          label: review.observation!.label,
          body: review.observation!.text,
          accent: cs.secondary,
          cardBg: cardBg,
          isDark: isDark,
          cs: cs,
        ),
      );
    }

    if (review.actions.isNotEmpty) {
      final actionTint = cs.primary.withValues(alpha: isDark ? 0.13 : 0.06);
      final actionBg = Color.alphaBlend(actionTint, cardBg);
      final badgeBg = Color.alphaBlend(
        cs.primary.withValues(alpha: isDark ? 0.26 : 0.14),
        actionBg,
      );
      final badgeFg = appReadableForeground(badgeBg, cs.primary);
      final headerFg = appReadableForeground(actionBg, cs.primary);
      final bodyFg = appReadableForeground(actionBg, cs.onSurface);
      final actionsTitle = review.actionsHeading ??
          (review.isEnglish ? 'Next week' : '下周行动');

      sections.add(
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: actionTint,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: cs.primary.withValues(alpha: isDark ? 0.28 : 0.15),
              width: 0.45,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.flag_outlined,
                      size: 14.5,
                      color: headerFg,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      actionsTitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.25,
                        color: headerFg,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < review.actions.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: badgeBg,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.1,
                          color: badgeFg,
                          fontWeight: FontWeight.normal,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        review.actions[i],
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.5,
                          color: bodyFg,
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    }

    for (final note in review.extraLines) {
      sections.add(
        Text(
          note,
          style: TextStyle(
            fontSize: 14.5,
            height: 1.55,
            color: cs.onSurface,
            fontWeight: FontWeight.normal,
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < sections.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            sections[i],
          ],
        ],
      ),
    );
  }
}

class _LabeledInsightBlock extends StatelessWidget {
  final String label;
  final String body;
  final Color accent;
  final Color cardBg;
  final bool isDark;
  final ColorScheme cs;

  const _LabeledInsightBlock({
    required this.label,
    required this.body,
    required this.accent,
    required this.cardBg,
    required this.isDark,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) {
    final chipTint = accent.withValues(alpha: isDark ? 0.20 : 0.10);
    final chipBg = Color.alphaBlend(chipTint, cardBg);
    final chipFg = appReadableForeground(chipBg, accent);
    final bodyFg = appReadableForeground(cardBg, cs.onSurface);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: chipTint,
            borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 1.2,
              color: chipFg,
              fontWeight: FontWeight.normal,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          body,
          style: TextStyle(
            fontSize: 14.5,
            height: 1.55,
            color: bodyFg,
            fontWeight: FontWeight.normal,
          ),
        ),
      ],
    );
  }
}

class _ParsedMetricChip extends StatelessWidget {
  final _ParsedMetric metric;
  final Color accent;
  final Color cardBg;
  final double radius;
  final bool isDark;
  final ColorScheme cs;

  const _ParsedMetricChip({
    required this.metric,
    required this.accent,
    required this.cardBg,
    required this.radius,
    required this.isDark,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) {
    final tint = accent.withValues(alpha: isDark ? 0.14 : 0.07);
    final pillBg = Color.alphaBlend(tint, cardBg);
    final labelFg = appReadableForeground(pillBg, accent);
    final valueFg = appReadableForeground(pillBg, cs.onSurface);
    final icon = switch (metric.kind) {
      _MetricKind.todos => Icons.check_circle_outline,
      _MetricKind.focus => Icons.timer_outlined,
      _MetricKind.habits => Icons.repeat,
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.24 : 0.14),
          width: 0.45,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(child: Icon(icon, size: 13.5, color: labelFg)),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  metric.label,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    color: labelFg,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            metric.value,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: valueFg,
              fontWeight: FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}

class _MarkdownFallbackBody extends StatelessWidget {
  final String content;

  const _MarkdownFallbackBody({required this.content});

  static final RegExp _inlineSyntax = RegExp(r'(\*\*|\*|__|`)');
  static final RegExp _blockLineSyntax = RegExp(
    r'^(?:#{1,6}\s+|>\s*|[-*•]\s+|\d+[.)]\s+|(?:---|\*\*\*|___)\s*$)',
  );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardBg = _effectiveCardBackground(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bodyFg = appReadableForeground(cardBg, cs.onSurface);

    final isPlainSingleParagraph =
        !content.contains('\n') &&
        !_inlineSyntax.hasMatch(content) &&
        !_blockLineSyntax.hasMatch(content);
    if (isPlainSingleParagraph) {
      return Semantics(
        container: true,
        child: Text(
          content,
          style: TextStyle(
            fontSize: 14.5,
            height: 1.55,
            color: bodyFg,
            fontWeight: FontWeight.normal,
          ),
        ),
      );
    }

    final blocks = _parseMarkdownBlocks(content);
    final widgets = <Widget>[];
    final radius =
        appSurfaceStyleOf(context)?.smallTileRadius ?? DesignTokens.radiusControl;
    final accentFg = appReadableForeground(cardBg, cs.primary);

    for (final block in blocks) {
      switch (block.type) {
        case _MdBlockType.divider:
          widgets.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Divider(
                height: 1,
                thickness: 0.45,
                color: cs.outlineVariant.withValues(alpha: 0.35),
              ),
            ),
          );
        case _MdBlockType.heading:
          final headingSize = block.level <= 2 ? 15.5 : 14.5;
          widgets.add(
            Text(
              _stripInlineMarkers(block.text),
              style: TextStyle(
                fontSize: headingSize,
                height: 1.4,
                color: accentFg,
                fontWeight: FontWeight.normal,
              ),
            ),
          );
        case _MdBlockType.quote:
          final quoteTint = cs.primary.withValues(alpha: isDark ? 0.12 : 0.06);
          final quoteBg = Color.alphaBlend(quoteTint, cardBg);
          final quoteFg = appReadableForeground(quoteBg, cs.onSurface);
          final barFg = appReadableForeground(quoteBg, cs.primary);
          widgets.add(
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                color: quoteTint,
                borderRadius: BorderRadius.circular(radius),
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 2.5,
                      decoration: BoxDecoration(
                        color: barFg,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _RichInlineText(
                        text: block.text,
                        baseStyle: TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          color: quoteFg,
                          fontWeight: FontWeight.normal,
                        ),
                        cardBg: quoteBg,
                        cs: cs,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        case _MdBlockType.bullet:
          widgets.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      '• ',
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.55,
                        color: accentFg,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: _RichInlineText(
                    text: block.text,
                    baseStyle: TextStyle(
                      fontSize: 14.5,
                      height: 1.55,
                      color: bodyFg,
                      fontWeight: FontWeight.normal,
                    ),
                    cardBg: cardBg,
                    cs: cs,
                  ),
                ),
              ],
            ),
          );
        case _MdBlockType.ordered:
          final badgeBg = Color.alphaBlend(
            cs.primary.withValues(alpha: isDark ? 0.22 : 0.11),
            cardBg,
          );
          final badgeFg = appReadableForeground(badgeBg, cs.primary);
          widgets.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: badgeBg,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${block.order}',
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.1,
                        color: badgeFg,
                        fontWeight: FontWeight.normal,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _RichInlineText(
                    text: block.text,
                    baseStyle: TextStyle(
                      fontSize: 14.5,
                      height: 1.55,
                      color: bodyFg,
                      fontWeight: FontWeight.normal,
                    ),
                    cardBg: cardBg,
                    cs: cs,
                  ),
                ),
              ],
            ),
          );
        case _MdBlockType.paragraph:
          widgets.add(
            _RichInlineText(
              text: block.text,
              baseStyle: TextStyle(
                fontSize: 14.5,
                height: 1.55,
                color: bodyFg,
                fontWeight: FontWeight.normal,
              ),
              cardBg: cardBg,
              cs: cs,
            ),
          );
      }
    }

    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < widgets.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            widgets[i],
          ],
        ],
      ),
    );
  }
}

class _RichInlineText extends StatelessWidget {
  final String text;
  final TextStyle baseStyle;
  final Color cardBg;
  final ColorScheme cs;

  const _RichInlineText({
    required this.text,
    required this.baseStyle,
    required this.cardBg,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) {
    final spans = _buildInlineSpans(text, baseStyle, cardBg, cs);
    if (spans.length == 1 && spans.first.style == null) {
      return Text(spans.first.text ?? '', style: baseStyle);
    }
    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }
}

List<TextSpan> _buildInlineSpans(
  String text,
  TextStyle baseStyle,
  Color cardBg,
  ColorScheme cs,
) {
  final tokenPattern = RegExp(
    r'\*\*(.+?)\*\*|__(.+?)__|`([^`]+)`|\*([^\s*][^*]*?)\*',
  );
  final spans = <TextSpan>[];
  var cursor = 0;
  for (final match in tokenPattern.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, match.start)));
    }
    final boldText = match.group(1) ?? match.group(2);
    final codeText = match.group(3);
    final italicText = match.group(4);
    if (boldText != null) {
      spans.add(
        TextSpan(
          text: boldText,
          style: baseStyle.copyWith(fontWeight: FontWeight.normal),
        ),
      );
    } else if (codeText != null) {
      final codeBg = Color.alphaBlend(
        cs.surfaceContainerHighest.withValues(alpha: 0.6),
        cardBg,
      );
      spans.add(
        TextSpan(
          text: codeText,
          style: baseStyle.copyWith(
            fontFamily: 'monospace',
            fontSize: (baseStyle.fontSize ?? 14.5) - 1,
            color: appReadableForeground(codeBg, cs.onSurface),
            backgroundColor: codeBg,
          ),
        ),
      );
    } else if (italicText != null) {
      spans.add(
        TextSpan(
          text: italicText,
          style: baseStyle.copyWith(fontStyle: FontStyle.italic),
        ),
      );
    }
    cursor = match.end;
  }
  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor)));
  }
  return spans.isEmpty ? [TextSpan(text: text)] : spans;
}

String _stripInlineMarkers(String text) {
  return text
      .replaceAllMapped(RegExp(r'\*\*(.+?)\*\*|__(.+?)__|`([^`]+)`'), (m) {
        return m.group(1) ?? m.group(2) ?? m.group(3) ?? '';
      })
      .trim();
}

Color _effectiveCardBackground(BuildContext context) {
  final theme = Theme.of(context);
  final surfaceStyle = appSurfaceStyleOf(context);
  final scaffoldBg = theme.scaffoldBackgroundColor;
  final cardFill = surfaceStyle?.cardFillColor;
  return cardFill != null
      ? Color.alphaBlend(cardFill, scaffoldBg)
      : theme.colorScheme.surface;
}

enum _MetricKind { todos, focus, habits }

class _LabeledText {
  final String label;
  final String text;
  const _LabeledText(this.label, this.text);
}

class _ParsedMetric {
  final _MetricKind kind;
  final String label;
  final String value;
  const _ParsedMetric(this.kind, this.label, this.value);
}

class _StructuredReview {
  final bool isEnglish;
  final _LabeledText? overview;
  final List<_ParsedMetric> metrics;
  final _LabeledText? observation;
  final String? actionsHeading;
  final List<String> actions;
  final List<String> extraLines;

  const _StructuredReview({
    required this.isEnglish,
    required this.overview,
    required this.metrics,
    required this.observation,
    required this.actionsHeading,
    required this.actions,
    required this.extraLines,
  });
}

_StructuredReview? _parseStructuredReview(String content) {
  final lines = content
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList(growable: false);
  if (lines.isEmpty) return null;

  var startIndex = 0;
  final firstLine = lines.first;
  final looksLikeReviewTitle =
      firstLine.endsWith('回顾') ||
      RegExp(r'\breview$', caseSensitive: false).hasMatch(firstLine);
  if (looksLikeReviewTitle && lines.length > 1) {
    startIndex = 1;
  }

  _LabeledText? overview;
  final metrics = <_ParsedMetric>[];
  _LabeledText? observation;
  String? actionsHeading;
  final actions = <String>[];
  final extraLines = <String>[];
  var sawEnglishKeyword = RegExp(
    r'\breview$',
    caseSensitive: false,
  ).hasMatch(firstLine);

  for (var i = startIndex; i < lines.length; i++) {
    final line = lines[i];
    final lower = line.toLowerCase();

    if (_matchesBareHeader(line, lower, '数据', 'data')) {
      if (lower.startsWith('data')) sawEnglishKeyword = true;
      continue;
    }
    if (_matchesBareHeader(line, lower, '下周行动', 'next week')) {
      actionsHeading = line.replaceFirst(RegExp(r'[:：]\s*$'), '').trim();
      if (lower.startsWith('next week')) sawEnglishKeyword = true;
      continue;
    }

    final overviewValue = _extractPrefixed(line, ['总览', 'Overview']);
    if (overviewValue != null) {
      if (lower.startsWith('overview')) sawEnglishKeyword = true;
      overview = _LabeledText(overviewValue.$1, overviewValue.$2);
      continue;
    }

    final todoValue = _extractPrefixed(line, ['待办', 'Tasks', 'Todos']);
    if (todoValue != null) {
      if (lower.startsWith('tasks') || lower.startsWith('todos')) {
        sawEnglishKeyword = true;
      }
      metrics.add(
        _ParsedMetric(_MetricKind.todos, todoValue.$1, todoValue.$2),
      );
      continue;
    }

    final focusValue = _extractPrefixed(line, ['专注', 'Focus']);
    if (focusValue != null) {
      if (lower.startsWith('focus')) sawEnglishKeyword = true;
      metrics.add(
        _ParsedMetric(_MetricKind.focus, focusValue.$1, focusValue.$2),
      );
      continue;
    }

    final habitValue = _extractPrefixed(line, ['习惯', 'Habits']);
    if (habitValue != null) {
      if (lower.startsWith('habits')) sawEnglishKeyword = true;
      metrics.add(
        _ParsedMetric(_MetricKind.habits, habitValue.$1, habitValue.$2),
      );
      continue;
    }

    final observationValue = _extractPrefixed(line, ['观察', 'Observation']);
    if (observationValue != null) {
      if (lower.startsWith('observation')) sawEnglishKeyword = true;
      observation = _LabeledText(observationValue.$1, observationValue.$2);
      continue;
    }

    final actionMatch = RegExp(
      r'^(?:行动[一二三四五六七八九十\d]*|Action\s*\d*)\s*[:：]\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(line);
    if (actionMatch != null) {
      final actionText = actionMatch.group(1)!.trim();
      if (actionText.isNotEmpty) {
        if (lower.startsWith('action')) sawEnglishKeyword = true;
        actions.add(actionText);
      }
      continue;
    }

    extraLines.add(line);
  }

  final hasStructuredContent =
      overview != null ||
      metrics.isNotEmpty ||
      observation != null ||
      actions.isNotEmpty;
  if (!hasStructuredContent) return null;

  return _StructuredReview(
    isEnglish: sawEnglishKeyword,
    overview: overview,
    metrics: metrics,
    observation: observation,
    actionsHeading: actionsHeading,
    actions: actions,
    extraLines: extraLines,
  );
}

bool _matchesBareHeader(String line, String lower, String zh, String en) {
  final cleaned = line.replaceFirst(RegExp(r'[:：]\s*$'), '').trim();
  final cleanedLower = lower.replaceFirst(RegExp(r'[:：]\s*$'), '').trim();
  return cleaned == zh || cleanedLower == en;
}

(String, String)? _extractPrefixed(String line, List<String> prefixes) {
  for (final prefix in prefixes) {
    final match = RegExp(
      '^(${RegExp.escape(prefix)})\\s*[:：]\\s*(.+)\$',
      caseSensitive: false,
    ).firstMatch(line);
    if (match != null) {
      final value = match.group(2)!.trim();
      if (value.isNotEmpty) {
        return (match.group(1)!, value);
      }
    }
  }
  return null;
}

enum _MdBlockType { heading, quote, bullet, ordered, divider, paragraph }

class _MdBlock {
  final _MdBlockType type;
  final String text;
  final int level;
  final int order;

  const _MdBlock({
    required this.type,
    this.text = '',
    this.level = 0,
    this.order = 0,
  });
}

List<_MdBlock> _parseMarkdownBlocks(String content) {
  final lines = content.split(RegExp(r'\r?\n'));
  final blocks = <_MdBlock>[];

  for (final rawLine in lines) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty) continue;

    if (RegExp(r'^(?:---|\*\*\*|___)$').hasMatch(trimmed)) {
      blocks.add(const _MdBlock(type: _MdBlockType.divider));
      continue;
    }

    final headingMatch = RegExp(r'^(#{1,6})\s+(.+)$').firstMatch(trimmed);
    if (headingMatch != null) {
      blocks.add(
        _MdBlock(
          type: _MdBlockType.heading,
          level: headingMatch.group(1)!.length,
          text: headingMatch.group(2)!.trim(),
        ),
      );
      continue;
    }

    if (trimmed.startsWith('> ')) {
      blocks.add(
        _MdBlock(type: _MdBlockType.quote, text: trimmed.substring(2).trim()),
      );
      continue;
    }

    final bulletMatch = RegExp(r'^[-*•]\s+(.+)$').firstMatch(trimmed);
    if (bulletMatch != null) {
      blocks.add(
        _MdBlock(
          type: _MdBlockType.bullet,
          text: bulletMatch.group(1)!.trim(),
        ),
      );
      continue;
    }

    final orderedMatch = RegExp(r'^(\d+)[.)]\s+(.+)$').firstMatch(trimmed);
    if (orderedMatch != null) {
      blocks.add(
        _MdBlock(
          type: _MdBlockType.ordered,
          order: int.tryParse(orderedMatch.group(1)!) ?? 1,
          text: orderedMatch.group(2)!.trim(),
        ),
      );
      continue;
    }

    blocks.add(_MdBlock(type: _MdBlockType.paragraph, text: trimmed));
  }

  return blocks;
}
