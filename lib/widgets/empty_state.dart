import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/design_tokens.dart';
import 'surface_components.dart';

class EmptyState extends StatelessWidget {
  static const double defaultMinCardHeight = 240.0;

  final IconData icon;
  final Widget? iconWidget;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final double? minCardHeight;
  final bool embedded;

  const EmptyState({
    super.key,
    required this.icon,
    this.iconWidget,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.minCardHeight,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth.isFinite
            ? constraints.maxWidth < 320
            : false;
        final compact =
            narrow ||
            (constraints.maxHeight.isFinite
                ? constraints.maxHeight < 280
                : false);
        final outerPadding = embedded
            ? 0.0
            : (narrow ? 8.0 : (compact ? 12.0 : 24.0));
        final cardPadding = narrow
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 14)
            : compact
            ? const EdgeInsets.symmetric(horizontal: 18, vertical: 14)
            : (embedded
                  ? const EdgeInsets.symmetric(horizontal: 24, vertical: 22)
                  : const EdgeInsets.symmetric(horizontal: 32, vertical: 28));
        final iconSize = compact ? 44.0 : (embedded ? 56.0 : 72.0);
        final iconGlyphSize = compact ? 24.0 : (embedded ? 28.0 : 36.0);
        final gap = compact ? 10.0 : (embedded ? 14.0 : 20.0);
        final cardWidth = constraints.maxWidth.isFinite
            ? math.max(
                0.0,
                math.min(520.0, constraints.maxWidth - outerPadding * 2),
              )
            : 520.0;
        final maxAvailableHeight = constraints.maxHeight.isFinite
            ? math.max(0.0, constraints.maxHeight - outerPadding * 2)
            : double.infinity;
        final effectiveMinHeight = minCardHeight != null
            ? (constraints.maxHeight.isFinite
                  ? math.max(0.0, math.min(minCardHeight!, maxAvailableHeight))
                  : math.max(0.0, minCardHeight!))
            : 0.0;
        final surfaceStyle = appSurfaceStyleOf(context);
        final buttonRadius =
            surfaceStyle?.smallTileRadius ?? DesignTokens.radiusControl;
        final content = Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: iconSize,
              height: iconSize,
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(compact ? 14 : 20),
                border: Border.all(
                  color: cs.primary.withValues(alpha: 0.12),
                  width: 0.45,
                ),
              ),
              child:
                  iconWidget ??
                  Icon(icon, size: iconGlyphSize, color: cs.primary),
            ),
            SizedBox(height: gap),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: cs.onSurface.withValues(alpha: 0.78),
                fontSize: compact ? 13 : 15,
                height: compact ? 1.35 : 1.55,
                fontWeight: FontWeight.normal,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              SizedBox(height: gap),
              SizedBox(
                width: narrow ? double.infinity : null,
                child: FilledButton.tonalIcon(
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(buttonRadius),
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(
                    actionLabel!,
                    style: const TextStyle(fontWeight: FontWeight.normal),
                  ),
                ),
              ),
            ],
          ],
        );

        final effectiveRadius = BorderRadius.circular(
          surfaceStyle?.cardRadius ?? DesignTokens.radiusCard,
        );
        final styleBorder = surfaceStyle?.cardBorder;
        final effectiveBorder =
            (styleBorder != null && styleBorder != const Border())
                ? styleBorder
                : Border.all(
                    color: cs.outlineVariant.withValues(
                      alpha: isDark ? 0.20 : 0.24,
                    ),
                    width: 0.5,
                  );
        final bodyContainer = embedded
            ? Container(
                padding: cardPadding,
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: effectiveRadius,
                  border: effectiveBorder,
                ),
                child: content,
              )
            : AppSurfaceCard(
                padding: cardPadding,
                borderRadius: effectiveRadius,
                border: effectiveBorder,
                child: content,
              );

        return Center(
          child: SingleChildScrollView(
            primary: false,
            child: Padding(
              padding: EdgeInsets.all(outerPadding),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: cardWidth,
                  maxWidth: cardWidth,
                  minHeight: effectiveMinHeight,
                ),
                child: bodyContainer,
              ),
            ),
          ),
        );
      },
    );
  }
}
