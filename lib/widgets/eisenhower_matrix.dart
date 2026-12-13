import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/completion_visibility_policy.dart';
import '../core/design_tokens.dart';
import '../core/i18n.dart';
import '../core/i18n_date_format.dart';
import '../core/todo_ui_copy.dart';
import '../models/todo.dart';
import '../providers/theme_provider.dart';
import 'surface_components.dart';

const _rowPadding = EdgeInsets.symmetric(horizontal: 10, vertical: 6);
const _labelStyle = TextStyle(fontSize: 13.5, fontWeight: FontWeight.normal);
const _subLabelStyle = TextStyle(fontSize: 11);
const _countStyle = TextStyle(
  fontSize: 11.5,
  fontWeight: FontWeight.normal,
  fontFeatures: [FontFeature.tabularFigures()],
);
const _countPadding = EdgeInsets.symmetric(horizontal: 6, vertical: 1.5);

class EisenhowerMatrix extends StatelessWidget {
  final Map<EisenhowerQuadrant, List<TodoItem>> quadrantGroups;
  final void Function(EisenhowerQuadrant) onQuadrantTap;

  /// 长按拖动条目到目标象限时回调；为 null 时矩阵保持只读。
  final void Function(TodoItem todo, EisenhowerQuadrant target)?
  onTodoQuadrantChanged;

  /// 单条待办的拖拽编辑权限谓词；为 null 时全部允许。
  /// 只读共享工作区成员应返回 false：该行不再可拖拽，投放也被拒收，
  /// 与 tile 级入口的 canEdit 闸保持一致。
  final bool Function(TodoItem todo)? canEditTodo;

  /// 最宽桌面档（调用方按窗口宽度 ≥ DesktopTokens.breakpointThreeColumn
  /// 传入）：四象限单行 4 列横排。false（默认）保持 2×2 竖排，
  /// 紧迫/重要两轴语义不变。
  final bool fourColumn;

  /// 象限卡片内单条待办勾选回调；为 null 时仅展示状态点。
  final ValueChanged<TodoItem>? onToggleTodo;

  const EisenhowerMatrix({
    super.key,
    required this.quadrantGroups,
    required this.onQuadrantTap,
    this.onTodoQuadrantChanged,
    this.canEditTodo,
    this.fourColumn = false,
    this.onToggleTodo,
  });

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final onTodoChanged = onTodoQuadrantChanged;
    final onToggle = onToggleTodo;
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, _, _) {
        final s = themeProvider.brand.strings;
        _QuadrantCard quadrantCard(
          EisenhowerQuadrant quadrant,
          String label,
          String sub,
        ) {
          return _QuadrantCard(
            quadrant: quadrant,
            label: label,
            subLabel: sub,
            items: quadrantGroups[quadrant] ?? [],
            onTodoDropped: onTodoChanged == null
                ? null
                : (todo) => onTodoChanged(todo, quadrant),
            canEditTodo: canEditTodo,
            onToggleTodo: onToggle,
            onTap: () => onQuadrantTap(quadrant),
          );
        }

        final cards = <_QuadrantCard>[
          quadrantCard(
            EisenhowerQuadrant.urgentImportant,
            s.quadrantQ1Label,
            s.quadrantQ1Sub,
          ),
          quadrantCard(
            EisenhowerQuadrant.notUrgentImportant,
            s.quadrantQ2Label,
            s.quadrantQ2Sub,
          ),
          quadrantCard(
            EisenhowerQuadrant.urgentNotImportant,
            s.quadrantQ3Label,
            s.quadrantQ3Sub,
          ),
          quadrantCard(
            EisenhowerQuadrant.notUrgentNotImportant,
            s.quadrantQ4Label,
            s.quadrantQ4Sub,
          ),
        ];

        return LayoutBuilder(
          builder: (context, constraints) {
            var columns = fourColumn ? 4 : 2;
            var width =
                (constraints.maxWidth - DesignTokens.spaceSm * (columns - 1)) /
                columns;
            final scaler = MediaQuery.textScalerOf(context);
            final inheritedStyle = DefaultTextStyle.of(context).style;
            final locale = Localizations.maybeLocaleOf(context);
            TextPainter measureHeader(String text, TextStyle style) {
              return TextPainter(
                text: TextSpan(
                  text: text,
                  style: inheritedStyle.merge(style),
                  locale: locale,
                ),
                textDirection: Directionality.of(context),
                textScaler: scaler,
                locale: locale,
              )..layout();
            }

            final badgeSizes = <_QuadrantCard, Size>{};
            for (final card in cards) {
              if (card.items.isEmpty) continue;
              final count = measureHeader('${card.items.length}', _countStyle);
              badgeSizes[card] = Size(
                count.width + _countPadding.horizontal,
                count.height + _countPadding.vertical,
              );
              count.dispose();
            }

            // Headers share the task inset and reserve the count badge width.
            double titleWidth(_QuadrantCard card) =>
                width - _rowPadding.horizontal - (badgeSizes[card]?.width ?? 0.0);

            if (!fourColumn) {
              for (final card in cards) {
                // CJK headings can wrap between characters. Preserve that
                // grid; use one column when a Latin word cannot fit whole.
                if (!RegExp(r'[A-Za-z]').hasMatch(card.label)) continue;
                final painter = measureHeader(card.label, _labelStyle);
                final needsOneColumn =
                    painter.minIntrinsicWidth > titleWidth(card);
                painter.dispose();
                if (needsOneColumn) {
                  columns = 1;
                  width = constraints.maxWidth;
                  break;
                }
              }
            }
            double wrapHeight(
              String text,
              TextStyle style,
              double maxWidth, {
              double minHeight = 0.0,
            }) {
              final painter = measureHeader(text, style);
              final baseline = math.max(minHeight, painter.height);
              painter.layout(maxWidth: math.max(1.0, maxWidth));
              final extra = math.max(0.0, painter.height - baseline);
              painter.dispose();
              return extra;
            }

            var extraHeight = 0.0;
            for (final card in cards) {
              final titleExtra = wrapHeight(
                card.label,
                _labelStyle,
                titleWidth(card),
                minHeight: badgeSizes[card]?.height ?? 0.0,
              );
              final subExtra = wrapHeight(
                card.subLabel,
                _subLabelStyle,
                width - _rowPadding.horizontal,
              );
              extraHeight = math.max(extraHeight, titleExtra + subExtra);
            }
            // Keep all four cards equally tall while reserving the full header
            // height. Task preview space stays available after labels wrap.
            final height =
                160.0 * scaler.scale(1).clamp(1.0, 1.6) + extraHeight;
            Widget sizedCard(int index) => Expanded(
              child: SizedBox(height: height, child: cards[index]),
            );
            if (columns == 1) {
              return Column(
                children: [
                  for (var i = 0; i < cards.length; i++) ...[
                    if (i > 0) const SizedBox(height: DesignTokens.spaceSm),
                    SizedBox(height: height, child: cards[i]),
                  ],
                ],
              );
            }
            if (fourColumn) {
              return Row(
                children: [
                  sizedCard(0),
                  const SizedBox(width: DesignTokens.spaceSm),
                  sizedCard(1),
                  const SizedBox(width: DesignTokens.spaceSm),
                  sizedCard(2),
                  const SizedBox(width: DesignTokens.spaceSm),
                  sizedCard(3),
                ],
              );
            }
            return Column(
              children: [
                Row(
                  children: [
                    sizedCard(0),
                    const SizedBox(width: DesignTokens.spaceSm),
                    sizedCard(1),
                  ],
                ),
                const SizedBox(height: DesignTokens.spaceSm),
                Row(
                  children: [
                    sizedCard(2),
                    const SizedBox(width: DesignTokens.spaceSm),
                    sizedCard(3),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }
}

TextStyle _matrixEffectiveTextStyle(BuildContext context, TextStyle? style) {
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

class _QuadrantCard extends StatelessWidget {
  final EisenhowerQuadrant quadrant;
  final String label;
  final String subLabel;
  final List<TodoItem> items;
  final VoidCallback onTap;
  final ValueChanged<TodoItem>? onTodoDropped;
  final bool Function(TodoItem)? canEditTodo;
  final ValueChanged<TodoItem>? onToggleTodo;

  const _QuadrantCard({
    required this.quadrant,
    required this.label,
    required this.subLabel,
    required this.items,
    required this.onTap,
    this.onTodoDropped,
    this.canEditTodo,
    this.onToggleTodo,
  });

  Color _bgColor(bool isDark) {
    switch (quadrant) {
      case EisenhowerQuadrant.urgentImportant:
        return isDark ? DesignTokens.todoOverdueDark : DesignTokens.defaultError;
      case EisenhowerQuadrant.notUrgentImportant:
        return isDark ? DesignTokens.todoDueSoonDark : DesignTokens.todoDueSoon;
      case EisenhowerQuadrant.urgentNotImportant:
        return isDark ? const Color(0xFF60A5FA) : DesignTokens.defaultInfo;
      case EisenhowerQuadrant.notUrgentNotImportant:
        return isDark
            ? DesignTokens.todoArchivedDark
            : DesignTokens.defaultTextMuted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bg = _bgColor(isDark);
    final cardRadius = BorderRadius.circular(16);
    final cardFill = isDark ? cs.surface : DesignTokens.defaultSurface;
    // The matrix reserves equal card heights, including wrapped headings.
    // Keep task row estimates consistent with the existing scaled preview.
    final fontScale = MediaQuery.textScalerOf(
      context,
    ).scale(1.0).clamp(1.0, 1.6).toDouble();
    Widget buildCard(bool hovering) => GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: hovering
              ? Color.alphaBlend(
                  bg.withValues(alpha: isDark ? 0.14 : 0.06),
                  cardFill,
                )
              : cardFill,
          borderRadius: cardRadius,
          border: hovering
              ? appControlBorder(context, color: bg.withValues(alpha: 0.55))
              : isDark
              ? appCardBorder(context)
              : appControlBorder(context, color: DesignTokens.defaultBorder),
        ),
        child: ClipRRect(
          borderRadius: cardRadius,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColoredBox(color: bg, child: const SizedBox(height: 3)),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 10, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: _labelStyle.copyWith(color: cs.onSurface),
                          ),
                        ),
                        if (items.isNotEmpty)
                          Container(
                            padding: _countPadding,
                            decoration: BoxDecoration(
                              color: bg.withValues(alpha: isDark ? 0.18 : 0.10),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${items.length}',
                              style: _countStyle.copyWith(color: bg),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subLabel,
                      style: _subLabelStyle.copyWith(
                        color: cs.onSurfaceVariant.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
              if (items.isEmpty)
                Expanded(
                  child: Center(
                    child: Text(
                      TodoUiCopy.eisenhowerEmpty,
                      style: TextStyle(
                        color: isDark
                            ? cs.onSurfaceVariant.withValues(alpha: 0.65)
                            : DesignTokens.defaultTextHint,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final textScaler = MediaQuery.textScalerOf(
                          context,
                        );
                        final textDirection = Directionality.of(context);
                        final locale = Localizations.maybeLocaleOf(context);
                        Size measuredSize(
                          String text,
                          TextStyle style, {
                          int? maxLines,
                          double maxWidth = double.infinity,
                        }) {
                          final painter = TextPainter(
                            text: TextSpan(
                              text: text,
                              style: _matrixEffectiveTextStyle(
                                context,
                                style,
                              ),
                              locale: locale,
                            ),
                            textScaler: textScaler,
                            textDirection: textDirection,
                            locale: locale,
                            maxLines: maxLines,
                          )..layout(
                              maxWidth: maxWidth.isFinite
                                  ? math.max(1.0, maxWidth)
                                  : double.infinity,
                            );
                          final size = painter.size;
                          painter.dispose();
                          return size;
                        }

                        const dotAndGap = 14.0; // 6px dot + 8px gap
                        final rowWidth = math.max(
                          1.0,
                          constraints.maxWidth - _rowPadding.horizontal,
                        );
                        final candidateRows =
                            <
                              ({
                                TodoItem item,
                                double height,
                                bool stackStatus,
                                bool indentStatus,
                                bool isCompleted,
                                bool hasStatus,
                                bool interactiveCheck,
                                double leadingWidth,
                                Color itemColor,
                                TextStyle titleStyle,
                                TextStyle statusStyle,
                                String statusText,
                              })
                            >[];

                        for (final t in items.take(3)) {
                          final interactiveCheck =
                              onToggleTodo != null &&
                              (canEditTodo?.call(t) ?? true);
                          final rowLeadingWidth =
                              interactiveCheck ? 24.0 : dotAndGap;
                          final visual =
                              CompletionVisibilityPolicy.visualState(t);
                          final stateColor =
                              CompletionVisibilityPolicy.colorFor(
                                visual,
                                isDark: isDark,
                              );
                          final isCompleted =
                              visual == TodoVisualState.completed;
                          final isOverdue =
                              visual == TodoVisualState.overdue;
                          final isDueSoon =
                              visual == TodoVisualState.dueSoon;
                          final itemColor =
                              isCompleted || isOverdue || isDueSoon
                              ? stateColor
                              : bg.withValues(alpha: 0.8);
                          final titleStyle = TextStyle(
                            fontSize: 12.5,
                            height: 1.3,
                            color: isCompleted
                                ? cs.onSurfaceVariant
                                : isOverdue
                                ? stateColor
                                : null,
                            decoration: isCompleted
                                ? TextDecoration.lineThrough
                                : null,
                          );
                          final statusText = [
                            if (isCompleted) TodoUiCopy.completed,
                            if (isOverdue) TodoUiCopy.overdue,
                            if (t.dueDate != null)
                              I18nDateFormat.monthDay(t.dueDate!),
                          ].join(' · ');
                          final hasStatus = statusText.isNotEmpty;
                          final statusStyle = TextStyle(
                            fontSize: 10.5,
                            color: isCompleted || isOverdue || isDueSoon
                                ? stateColor
                                : cs.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          );

                          final statusRawWidth = hasStatus
                              ? measuredSize(
                                      statusText,
                                      statusStyle,
                                      maxLines: 1,
                                    ).width +
                                    1.0
                              : 0.0;
                          final statusInlineWidth = hasStatus
                              ? 6.0 + statusRawWidth
                              : 0.0;
                          final titleWidth = measuredSize(
                            t.title,
                            titleStyle,
                            maxLines: 1,
                          ).width;
                          final minTitleReserve = math.min(
                            titleWidth,
                            measuredSize(
                              '字字字',
                              titleStyle,
                              maxLines: 1,
                            ).width,
                          );
                          final stackStatus =
                              hasStatus &&
                              rowWidth.isFinite &&
                              (rowWidth - rowLeadingWidth - statusInlineWidth) <
                                  minTitleReserve;
                          final indentStatus =
                              !rowWidth.isFinite ||
                              (rowWidth - rowLeadingWidth) >=
                                  statusRawWidth;

                          final double contentHeight;
                          if (stackStatus) {
                            final titleAvail = math.max(
                              1.0,
                              rowWidth - rowLeadingWidth,
                            );
                            final statusAvail = math.max(
                              1.0,
                              rowWidth -
                                  (indentStatus ? rowLeadingWidth : 0.0),
                            );
                            final titleH = measuredSize(
                              t.title,
                              titleStyle,
                              maxLines: 1,
                              maxWidth: titleAvail,
                            ).height;
                            final statusH = measuredSize(
                              statusText,
                              statusStyle,
                              maxLines: 1,
                              maxWidth: statusAvail,
                            ).height;
                            final firstLineHeight = math.max(
                              interactiveCheck ? 24.0 : 6.0,
                              titleH,
                            );
                            contentHeight = firstLineHeight + 2.0 + statusH;
                          } else {
                            final titleAvail = rowWidth.isFinite
                                ? math.max(
                                    1.0,
                                    rowWidth -
                                        rowLeadingWidth -
                                        statusInlineWidth,
                                  )
                                : double.infinity;
                            final titleH = measuredSize(
                              t.title,
                              titleStyle,
                              maxLines: 1,
                              maxWidth: titleAvail,
                            ).height;
                            final statusH = hasStatus
                                ? measuredSize(
                                    statusText,
                                    statusStyle,
                                    maxLines: 1,
                                  ).height
                                : 0.0;
                            contentHeight = math.max(titleH, statusH);
                          }

                          candidateRows.add((
                            item: t,
                            height: math.max(
                              contentHeight,
                              interactiveCheck ? 24.0 * fontScale : 0.0,
                            ) + _rowPadding.vertical,
                            stackStatus: stackStatus,
                            indentStatus: indentStatus,
                            isCompleted: isCompleted,
                            hasStatus: hasStatus,
                            interactiveCheck: interactiveCheck,
                            leadingWidth: rowLeadingWidth,
                            itemColor: itemColor,
                            titleStyle: titleStyle,
                            statusStyle: statusStyle,
                            statusText: statusText,
                          ));
                        }

                        final moreLabelHeight =
                            measuredSize(
                              TodoUiCopy.eisenhowerMore(items.length),
                              const TextStyle(fontSize: 11),
                              maxWidth: rowWidth,
                            ).height +
                            2;
                        var visibleCount = 0;
                        var usedHeight = 0.0;
                        for (var i = 0; i < candidateRows.length; i++) {
                          final nextUsed =
                              usedHeight + candidateRows[i].height;
                          final needsMore = (i + 1) < items.length;
                          final totalRequired =
                              nextUsed +
                              (needsMore ? moreLabelHeight : 0.0);
                          if (totalRequired <=
                              constraints.maxHeight + 0.01) {
                            visibleCount = i + 1;
                            usedHeight = nextUsed;
                          } else {
                            break;
                          }
                        }

                        final visibleRows = candidateRows
                            .take(visibleCount)
                            .toList(growable: false);
                        final hiddenCount =
                            items.length - visibleRows.length;

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ...visibleRows.map((entry) {
                              final t = entry.item;
                              final leadingControl = entry.interactiveCheck
                                  ? GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => onToggleTodo!(t),
                                      child: Semantics(
                                        button: true,
                                        checked: entry.isCompleted,
                                        label: t.title,
                                        child: SizedBox(
                                          width: 20,
                                          height: 24,
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: Icon(
                                              entry.isCompleted
                                                  ? Icons.check_circle_rounded
                                                  : Icons.radio_button_unchecked_rounded,
                                              size: 16,
                                              color: entry.itemColor,
                                            ),
                                          ),
                                        ),
                                      ),
                                    )
                                  : Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: entry.itemColor,
                                        shape: BoxShape.circle,
                                      ),
                                    );
                              final leadingGap = SizedBox(
                                width: entry.interactiveCheck ? 4 : 8,
                              );
                              final titleWidget = Expanded(
                                child: Text(
                                  t.title,
                                  style: entry.titleStyle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                              final statusLabel = Text(
                                entry.statusText,
                                style: entry.statusStyle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              );

                              final row = Padding(
                                padding: _rowPadding,
                                child: entry.stackStatus
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              leadingControl,
                                              leadingGap,
                                              titleWidget,
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Padding(
                                            padding: EdgeInsets.only(
                                              left: entry.indentStatus
                                                  ? entry.leadingWidth
                                                  : 0,
                                            ),
                                            child: statusLabel,
                                          ),
                                        ],
                                      )
                                    : Row(
                                        children: [
                                          leadingControl,
                                          leadingGap,
                                          titleWidget,
                                          if (entry.hasStatus)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(
                                                    left: 6,
                                                  ),
                                              child: statusLabel,
                                            ),
                                        ],
                                      ),
                              );
                              // 只读成员（canEditTodo 返回 false）的行
                              // 不进入拖拽，杜绝绕过权限换象限。
                              final canDrag =
                                  onTodoDropped != null &&
                                  (canEditTodo?.call(t) ?? true);
                              if (!canDrag) return row;
                              return LongPressDraggable<TodoItem>(
                                data: t,
                                feedback: Material(
                                  elevation: 4,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    child: Text(
                                      t.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ),
                                childWhenDragging: Opacity(
                                  opacity: 0.4,
                                  child: row,
                                ),
                                child: row,
                              );
                            }),
                            if (hiddenCount > 0)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(10, 2, 10, 0),
                                child: Text(
                                  TodoUiCopy.eisenhowerMore(hiddenCount),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: cs.onSurfaceVariant.withValues(
                                      alpha: 0.72,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (onTodoDropped == null) return buildCard(false);
    return DragTarget<TodoItem>(
      // 拒收同象限与无编辑权限的投放（防御性复查，拖拽源已按权限收口）。
      onWillAcceptWithDetails: (details) =>
          details.data.quadrant != quadrant &&
          (canEditTodo?.call(details.data) ?? true),
      onAcceptWithDetails: (details) => onTodoDropped!(details.data),
      builder: (context, candidates, _) => buildCard(candidates.isNotEmpty),
    );
  }
}
