import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/design_tokens.dart';
import 'surface_components.dart';

class EmptyState extends StatelessWidget {
  static const double defaultMinCardHeight = 240.0;

  final IconData icon;
  final Widget? iconWidget;
  final String message;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final double? minCardHeight;
  final bool embedded;

  const EmptyState({
    super.key,
    required this.icon,
    this.iconWidget,
    required this.message,
    this.subtitle,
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
        // Smoothly interpolate vertical compactness between 180px and 300px so
        // keyboard animations do not trigger a jarring snap at 280px, while
        // unbounded / tall containers (>=300px) resolve identically.
        final heightScale = !constraints.maxHeight.isFinite
            ? 1.0
            : ((constraints.maxHeight - 180.0) / 120.0).clamp(0.0, 1.0);
        final scale = narrow ? 0.0 : heightScale;
        final outerPadding = embedded
            ? 0.0
            : (narrow ? 8.0 : 12.0 + (24.0 - 12.0) * scale);
        final cardPadding = narrow
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 14)
            : EdgeInsets.lerp(
                const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                embedded
                    ? const EdgeInsets.symmetric(horizontal: 24, vertical: 22)
                    : const EdgeInsets.symmetric(horizontal: 12, vertical: 28),
                scale,
              )!;
        final gap = 10.0 + 6.0 * scale;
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
        final hasSubtitle = subtitle != null && subtitle!.isNotEmpty;
        final content = Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: isDark
                    ? cs.primary.withValues(alpha: 0.14)
                    : DesignTokens.defaultPrimarySoft,
                shape: BoxShape.circle,
              ),
              child: iconWidget ?? Icon(icon, size: 28, color: cs.primary),
            ),
            SizedBox(height: gap),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? cs.onSurface : DesignTokens.defaultText,
                fontSize: 15,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (hasSubtitle) ...[
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isDark
                        ? cs.onSurfaceVariant
                        : DesignTokens.defaultTextMuted,
                    fontSize: 13,
                    height: 1.45,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              SizedBox(height: gap),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                  minimumSize: const Size(44, 44),
                  visualDensity: VisualDensity.standard,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(actionLabel!, textAlign: TextAlign.center),
              ),
            ],
          ],
        );

        final effectiveRadius = BorderRadius.circular(
          surfaceStyle?.cardRadius ?? DesignTokens.radiusCard,
        );
        final bodyContainer = embedded
            ? Container(
                padding: cardPadding,
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: effectiveRadius,
                  border: appCardBorder(context),
                ),
                child: content,
              )
            : Padding(padding: cardPadding, child: content);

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
