import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/almanac_ui_copy.dart';
import '../core/calendar_date_navigation.dart';
import '../core/i18n.dart';
import '../services/almanac_tools_service.dart';
import '../widgets/surface_components.dart' show appReadableForeground;
import 'desktop_web_tokens.dart';

/// Unified desktop popup menu button inheriting [DesktopWebTokens] surface,
/// hairline border, transparent tint, `radiusLg`, and CJK-safe fallback text
/// styles across all CanvasKit overlays.
class DesktopPopupMenuButton<T> extends StatelessWidget {
  final T? initialValue;
  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T>? onSelected;
  final PopupMenuCanceled? onCanceled;
  final VoidCallback? onOpened;
  final Widget? child;
  final Widget? icon;
  final String? tooltip;
  final bool enabled;
  final EdgeInsetsGeometry padding;
  final ButtonStyle? style;
  final Offset offset;
  final PopupMenuPosition position;
  final BoxConstraints? constraints;
  final double radius;

  const DesktopPopupMenuButton({
    super.key,
    this.initialValue,
    required this.itemBuilder,
    this.onSelected,
    this.onCanceled,
    this.onOpened,
    this.child,
    this.icon,
    this.tooltip,
    this.enabled = true,
    this.padding = EdgeInsets.zero,
    this.style,
    this.offset = const Offset(0, 4),
    this.position = PopupMenuPosition.under,
    this.constraints = const BoxConstraints(
      minWidth: 168,
      maxWidth: 248,
      maxHeight: 300,
    ),
    this.radius = DesktopWebTokens.radiusLg,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesktopWebTokens.of(context);
    final theme = Theme.of(context);
    final shape = tokens.popupShape(radius: radius);
    final shadowColor = tokens.modalShadow.first.color;
    final safeTextStyle = tokens.bodyStyle.copyWith(fontSize: 13);

    final patchedPopupTheme = theme.popupMenuTheme.copyWith(
      color: tokens.elevatedSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: shadowColor,
      shape: shape,
      position: position,
      textStyle: safeTextStyle,
      labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
        (states) => states.contains(WidgetState.disabled)
            ? safeTextStyle.copyWith(color: tokens.textMuted)
            : safeTextStyle,
      ),
    );

    return Theme(
      data: theme.copyWith(popupMenuTheme: patchedPopupTheme),
      child: PopupMenuButton<T>(
        initialValue: initialValue,
        itemBuilder: itemBuilder,
        onSelected: onSelected,
        onCanceled: onCanceled,
        onOpened: onOpened,
        tooltip: tooltip,
        enabled: enabled,
        padding: padding,
        style: style,
        icon: icon,
        color: tokens.elevatedSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: shadowColor,
        position: position,
        offset: offset,
        shape: shape,
        constraints: constraints,
        child: child,
      ),
    );
  }
}

/// Compact menu item row with CJK-safe typography and optional selection check.
class DesktopPopupMenuItemRow extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Widget? leading;
  final Color? iconColor;
  final Color? textColor;
  final bool selected;
  final bool showCheckSlot;
  final bool destructive;
  final String? trailingText;

  const DesktopPopupMenuItemRow({
    super.key,
    required this.label,
    this.icon,
    this.leading,
    this.iconColor,
    this.textColor,
    this.selected = false,
    this.showCheckSlot = false,
    this.destructive = false,
    this.trailingText,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesktopWebTokens.of(context);
    final resolvedTextColor = destructive
        ? tokens.danger
        : (textColor ?? (selected ? tokens.accent : tokens.textPrimary));
    final resolvedIconColor = destructive
        ? tokens.danger
        : (iconColor ?? (selected ? tokens.accent : tokens.textSecondary));

    return Row(
      children: [
        if (leading != null) ...[
          leading!,
          const SizedBox(width: 8),
        ] else if (showCheckSlot) ...[
          Icon(
            Icons.check_rounded,
            size: 15,
            color: selected ? tokens.accent : Colors.transparent,
          ),
          const SizedBox(width: 8),
        ] else if (icon != null) ...[
          Icon(icon, size: 15, color: resolvedIconColor),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.bodyStyle.copyWith(
              fontSize: 13,
              color: resolvedTextColor,
            ),
          ),
        ),
        if (trailingText != null && trailingText!.isNotEmpty) ...[
          const SizedBox(width: 8),
          Text(
            trailingText!,
            style: tokens.captionStyle.copyWith(
              color: tokens.textMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
  }
}

/// Unified desktop modal dialog shell featuring hairline border, shadow,
/// adaptive width, Escape dismissal, and consistent header/action rhythm.
class DesktopDialogShell extends StatelessWidget {
  final String? title;
  final Widget? titleWidget;
  final IconData? icon;
  final Color? iconColor;
  final String? badgeLabel;
  final Color? badgeColor;
  final Widget child;
  final List<Widget> actions;
  final double maxWidth;
  final double minWidth;
  final double? maxHeight;
  final EdgeInsets insetPadding;
  final EdgeInsetsGeometry contentPadding;
  final bool showCloseButton;
  final bool showDividers;
  final VoidCallback? onClose;

  const DesktopDialogShell({
    super.key,
    this.title,
    this.titleWidget,
    this.icon,
    this.iconColor,
    this.badgeLabel,
    this.badgeColor,
    required this.child,
    this.actions = const [],
    this.maxWidth = 460,
    this.minWidth = 280,
    this.maxHeight,
    this.insetPadding = const EdgeInsets.all(24),
    this.contentPadding = const EdgeInsets.fromLTRB(20, 16, 20, 16),
    this.showCloseButton = true,
    this.showDividers = false,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesktopWebTokens.of(context);
    final isEn = I18n.current == AppLocale.en;
    void close() {
      if (onClose != null) {
        onClose!();
      } else {
        Navigator.of(context).pop();
      }
    }

    final resolvedIconColor = iconColor ?? tokens.accent;
    final resolvedBadgeColor = badgeColor ?? tokens.accent;
    final hasHeader =
        title != null ||
        titleWidget != null ||
        icon != null ||
        badgeLabel != null ||
        showCloseButton;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): close,
      },
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: insetPadding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: minWidth,
            maxWidth: maxWidth,
            maxHeight: maxHeight ?? double.infinity,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: tokens.elevatedSurface,
              borderRadius: BorderRadius.circular(DesktopWebTokens.radiusXl),
              border: Border.all(
                color: tokens.hairlineBorder,
                width: DesktopWebTokens.hairlineWidth,
              ),
              boxShadow: tokens.modalShadow,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(DesktopWebTokens.radiusXl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (hasHeader)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 14, 12),
                      child: Row(
                        children: [
                          if (badgeLabel != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: resolvedBadgeColor.withValues(
                                  alpha: tokens.isDark ? 0.20 : 0.14,
                                ),
                                borderRadius: BorderRadius.circular(
                                  DesktopWebTokens.radiusXs,
                                ),
                              ),
                              child: Text(
                                badgeLabel!,
                                style: tokens.captionStyle.copyWith(
                                  color: resolvedBadgeColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ] else if (icon != null) ...[
                            Container(
                              width: 30,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: resolvedIconColor.withValues(
                                  alpha: tokens.isDark ? 0.18 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(
                                  DesktopWebTokens.radiusSm,
                                ),
                                border: Border.all(
                                  color: resolvedIconColor.withValues(
                                    alpha: tokens.isDark ? 0.30 : 0.22,
                                  ),
                                  width: DesktopWebTokens.hairlineWidth,
                                ),
                              ),
                              child: Icon(
                                icon,
                                size: 16,
                                color: resolvedIconColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: titleWidget ??
                                (title != null
                                    ? Text(
                                        title!,
                                        style: tokens.cardTitleStyle.copyWith(
                                          fontSize: 15.5,
                                        ),
                                      )
                                    : const SizedBox.shrink()),
                          ),
                          if (showCloseButton)
                            IconButton(
                              tooltip: isEn ? 'Close' : '关闭',
                              onPressed: close,
                              icon: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: tokens.textMuted,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                    ),
                  if (hasHeader && showDividers)
                    Divider(
                      height: 1,
                      thickness: DesktopWebTokens.hairlineWidth,
                      color: tokens.hairlineBorder,
                    ),
                  Flexible(
                    child: Padding(
                      padding: contentPadding,
                      child: child,
                    ),
                  ),
                  if (actions.isNotEmpty) ...[
                    if (showDividers)
                      Divider(
                        height: 1,
                        thickness: DesktopWebTokens.hairlineWidth,
                        color: tokens.hairlineBorder,
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          for (var i = 0; i < actions.length; i++) ...[
                            if (i > 0) const SizedBox(width: 8),
                            actions[i],
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a desktop confirmation dialog with optional destructive danger styling.
Future<bool> showDesktopConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmLabel,
  String? cancelLabel,
  bool destructive = false,
  IconData? icon,
}) async {
  final isEn = I18n.current == AppLocale.en;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final tokens = DesktopWebTokens.of(ctx);
      final dangerFg = appReadableForeground(tokens.danger, Colors.white);
      return DesktopDialogShell(
        title: title,
        icon: icon ?? (destructive ? Icons.delete_outline_rounded : null),
        iconColor: destructive ? tokens.danger : tokens.accent,
        maxWidth: 400,
        showCloseButton: false,
        contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(cancelLabel ?? (isEn ? 'Cancel' : '取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: tokens.danger,
                    foregroundColor: dangerFg,
                  )
                : null,
            child: Text(
              confirmLabel ??
                  (destructive
                      ? (isEn ? 'Delete' : '删除')
                      : (isEn ? 'Confirm' : '确认')),
            ),
          ),
        ],
        child: Text(
          message,
          style: tokens.bodyMutedStyle.copyWith(color: tokens.textSecondary),
        ),
      );
    },
  );
  return result == true;
}

/// Clean labeled field wrapper avoiding floating-label top-border clipping.
class DesktopLabeledField extends StatelessWidget {
  final String label;
  final Widget child;

  const DesktopLabeledField({
    super.key,
    required this.label,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesktopWebTokens.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tokens.captionStyle.copyWith(color: tokens.textSecondary),
        ),
        const SizedBox(height: 5),
        child,
      ],
    );
  }
}

/// Desktop search field inheriting [InputDecorationTheme] with live clear button
/// and optional Escape handling.
class DesktopSearchField extends StatelessWidget {
  final Key? fieldKey;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final bool autofocus;
  final bool enabled;
  final double? width;

  const DesktopSearchField({
    super.key,
    this.fieldKey,
    required this.controller,
    this.focusNode,
    required this.hintText,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.autofocus = false,
    this.enabled = true,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesktopWebTokens.of(context);
    final field = ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final hasText = value.text.isNotEmpty;
        return CallbackShortcuts(
          bindings: hasText
              ? {
                  const SingleActivator(LogicalKeyboardKey.escape): () {
                    controller.clear();
                    onChanged?.call('');
                    onClear?.call();
                  },
                }
              : const <ShortcutActivator, VoidCallback>{},
          child: TextField(
            key: fieldKey,
            controller: controller,
            focusNode: focusNode,
            autofocus: autofocus,
            enabled: enabled,
            style: tokens.bodyStyle.copyWith(fontSize: 12.5),
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            decoration: InputDecoration(
              isDense: true,
              hintText: hintText,
              hintStyle: tokens.captionStyle.copyWith(color: tokens.textMuted),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 15,
                color: tokens.textMuted,
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 32,
                minHeight: 30,
              ),
              suffixIcon: hasText
                  ? IconButton(
                      tooltip: I18n.current == AppLocale.en ? 'Clear' : '清空',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: tokens.textMuted,
                      ),
                      onPressed: () {
                        controller.clear();
                        onChanged?.call('');
                        onClear?.call();
                      },
                    )
                  : null,
              suffixIconConstraints: const BoxConstraints(
                minWidth: 28,
                minHeight: 28,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 7,
              ),
            ),
          ),
        );
      },
    );
    if (width != null) {
      return SizedBox(width: width, child: field);
    }
    return field;
  }
}

/// Shared plain-language almanac term explanation dialog used by Calendar & Almanac.
Future<void> showDesktopTermExplanationDialog(
  BuildContext context, {
  required String rawTerm,
  required String badgeLabel,
  required Color badgeColor,
  AppLocale? locale,
}) {
  final effectiveLocale = locale ?? I18n.current;
  final isEn = effectiveLocale == AppLocale.en;
  final info = AlmanacToolsService.explainAlmanacTerm(rawTerm, english: isEn);
  return showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      final tokens = DesktopWebTokens.of(dialogCtx);
      return DesktopDialogShell(
        title: info.localizedTitle(effectiveLocale),
        badgeLabel: badgeLabel,
        badgeColor: badgeColor,
        maxWidth: 380,
        showCloseButton: false,
        contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(AlmanacUiCopy.dialogConfirm(locale: effectiveLocale)),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: tokens.mutedSurface,
                borderRadius: BorderRadius.circular(
                  DesktopWebTokens.radiusPill,
                ),
              ),
              child: Text(info.category, style: tokens.captionStyle),
            ),
            const SizedBox(height: 10),
            Text(
              AlmanacUiCopy.plainExplanationTitle,
              style: tokens.captionStyle.copyWith(color: tokens.textMuted),
            ),
            const SizedBox(height: 4),
            Text(
              info.localizedExplanation(effectiveLocale),
              style: tokens.bodyStyle,
            ),
          ],
        ),
      );
    },
  );
}

/// Pushes a bounded desktop popover anchored to [anchorContext].
Future<T?> showDesktopAnchoredPopover<T>({
  required BuildContext anchorContext,
  required double width,
  required double maxHeight,
  required DesktopWebTokens tokens,
  Key? popoverKey,
  double minWidth = 200.0,
  double minHeight = 160.0,
  required Widget Function(BuildContext routeCtx) builder,
}) {
  final navigator = Navigator.of(anchorContext);
  final renderBox = anchorContext.findRenderObject() as RenderBox?;
  final overlayBox =
      navigator.overlay?.context.findRenderObject() as RenderBox?;
  if (renderBox == null || overlayBox == null || !renderBox.hasSize) {
    return Future<T?>.value(null);
  }
  final topLeft = renderBox.localToGlobal(Offset.zero, ancestor: overlayBox);
  final bottomRight = renderBox.localToGlobal(
    renderBox.size.bottomRight(Offset.zero),
    ancestor: overlayBox,
  );
  return navigator.push<T>(
    _DesktopAnchoredPopoverRoute<T>(
      anchorRect: Rect.fromPoints(topLeft, bottomRight),
      overlaySize: overlayBox.size,
      popoverWidth: width,
      popoverMaxHeight: maxHeight,
      minWidth: minWidth,
      minHeight: minHeight,
      tokens: tokens,
      popoverKey: popoverKey,
      barrierLabel: MaterialLocalizations.of(
        anchorContext,
      ).modalBarrierDismissLabel,
      builder: builder,
    ),
  );
}

class _DesktopAnchoredPopoverRoute<T> extends PopupRoute<T> {
  final Rect anchorRect;
  final Size overlaySize;
  final double popoverWidth;
  final double popoverMaxHeight;
  final double minWidth;
  final double minHeight;
  final DesktopWebTokens tokens;
  final Key? popoverKey;
  final String _barrierLabel;
  final Widget Function(BuildContext routeCtx) builder;

  _DesktopAnchoredPopoverRoute({
    required this.anchorRect,
    required this.overlaySize,
    required this.popoverWidth,
    required this.popoverMaxHeight,
    required this.minWidth,
    required this.minHeight,
    required this.tokens,
    this.popoverKey,
    required String barrierLabel,
    required this.builder,
  }) : _barrierLabel = barrierLabel;

  @override
  Color get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => _barrierLabel;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 120);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    const edgePadding = 8.0;
    const gap = 4.0;
    final clampedWidth = math.min(
      popoverWidth,
      math.max(minWidth, overlaySize.width - edgePadding * 2),
    );
    final left = anchorRect.left.clamp(
      edgePadding,
      math.max(edgePadding, overlaySize.width - clampedWidth - edgePadding),
    ).toDouble();
    final spaceBelow =
        overlaySize.height - anchorRect.bottom - gap - edgePadding;
    final spaceAbove = anchorRect.top - gap - edgePadding;
    final showAbove = spaceBelow < 220 && spaceAbove > spaceBelow;
    final availHeight = math.max(
      minHeight,
      math.min(popoverMaxHeight, showAbove ? spaceAbove : spaceBelow),
    );
    final top = showAbove
        ? math.max(edgePadding, anchorRect.top - gap - availHeight)
        : anchorRect.bottom + gap;

    return Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          width: clampedWidth,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: availHeight),
            child: FadeTransition(
              opacity: animation,
              child: Material(
                type: MaterialType.transparency,
                child: Container(
                  key: popoverKey,
                  decoration: tokens.menuDecoration(
                    radius: DesktopWebTokens.radiusLg,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(
                      DesktopWebTokens.radiusLg,
                    ),
                    child: builder(context),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

enum _GregorianPopoverTab { day, month, year }

/// Shared anchored Gregorian calendar/month/year selector popover respecting
/// [firstDayOfWeek] and smooth decade jumping.
class DesktopGregorianDatePopover extends StatefulWidget {
  final DateTime initialDate;
  final bool startInYearMode;
  final int minYear;
  final int maxYear;
  final int firstDayOfWeek;
  final AppLocale locale;
  final DesktopWebTokens tokens;
  final ValueChanged<DateTime> onSelect;
  final Key? yearToggleKey;
  final Key? monthToggleKey;
  final String? yearKeyPrefix;
  final String? monthKeyPrefix;
  final String? dayKeyPrefix;

  const DesktopGregorianDatePopover({
    super.key,
    required this.initialDate,
    this.startInYearMode = false,
    this.minYear = 1900,
    this.maxYear = 2099,
    this.firstDayOfWeek = DateTime.monday,
    required this.locale,
    required this.tokens,
    required this.onSelect,
    this.yearToggleKey,
    this.monthToggleKey,
    this.yearKeyPrefix,
    this.monthKeyPrefix,
    this.dayKeyPrefix,
  });

  @override
  State<DesktopGregorianDatePopover> createState() =>
      _DesktopGregorianDatePopoverState();
}

class _DesktopGregorianDatePopoverState
    extends State<DesktopGregorianDatePopover> {
  static const double _yearGridHeight = 236.0;
  static const double _yearRowExtent = 32.0;
  static const double _yearRowSpacing = 6.0;
  static const double _yearRowPitch = _yearRowExtent + _yearRowSpacing;

  late _GregorianPopoverTab _tab;
  late int _viewYear;
  late int _viewMonth;
  late int _activeDecade;
  late ScrollController _yearGridCtrl;
  late ScrollController _decadeCtrl;
  final GlobalKey _activeDecadeKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _tab = widget.startInYearMode
        ? _GregorianPopoverTab.year
        : _GregorianPopoverTab.day;
    _viewYear = widget.initialDate.year.clamp(widget.minYear, widget.maxYear);
    _viewMonth = widget.initialDate.month;
    _activeDecade = (_viewYear ~/ 10) * 10;
    _yearGridCtrl = ScrollController(
      initialScrollOffset: _yearScrollOffset(_viewYear),
    );
    final decadeIdx = ((_activeDecade - widget.minYear) ~/ 10).clamp(0, 19);
    _decadeCtrl = ScrollController(
      initialScrollOffset: math.max(0.0, decadeIdx * 52.0 - 96.0),
    );
    if (_tab == _GregorianPopoverTab.year) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollActiveDecadeIntoView(animate: false),
      );
    }
  }

  @override
  void dispose() {
    _yearGridCtrl.dispose();
    _decadeCtrl.dispose();
    super.dispose();
  }

  double _yearScrollOffset(int year) {
    final totalRows = ((widget.maxYear - widget.minYear + 1) + 3) ~/ 4;
    final maxScroll = math.max(
      0.0,
      totalRows * _yearRowPitch - _yearRowSpacing - _yearGridHeight,
    );
    final row = (year.clamp(widget.minYear, widget.maxYear) - widget.minYear) ~/ 4;
    return (row * _yearRowPitch - (_yearGridHeight - _yearRowExtent) / 2)
        .clamp(0.0, maxScroll);
  }

  void _scrollActiveDecadeIntoView({bool animate = true}) {
    if (!mounted) return;
    final ctx = _activeDecadeKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.5,
      duration: animate ? const Duration(milliseconds: 160) : Duration.zero,
      curve: Curves.easeOutCubic,
    );
  }

  void _openYearTab() {
    _activeDecade = (_viewYear ~/ 10) * 10;
    _yearGridCtrl.dispose();
    _yearGridCtrl = ScrollController(
      initialScrollOffset: _yearScrollOffset(_viewYear),
    );
    setState(() => _tab = _GregorianPopoverTab.year);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollActiveDecadeIntoView(animate: false),
    );
  }

  void _jumpToDecade(int decade) {
    setState(() => _activeDecade = decade);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollActiveDecadeIntoView(animate: true),
    );
    if (!_yearGridCtrl.hasClients) return;
    final span = widget.maxYear - widget.minYear;
    final row = ((decade - widget.minYear).clamp(0, span)) ~/ 4;
    final target = (row * _yearRowPitch - 6.0).clamp(
      0.0,
      _yearGridCtrl.position.maxScrollExtent,
    );
    _yearGridCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
    );
  }

  void _stepMonth(int delta) {
    final shifted = DateTime(_viewYear, _viewMonth + delta, 1);
    if (shifted.year < widget.minYear || shifted.year > widget.maxYear) return;
    setState(() {
      _viewYear = shifted.year;
      _viewMonth = shifted.month;
      _activeDecade = (_viewYear ~/ 10) * 10;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final isEn = widget.locale == AppLocale.en;
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final decades = <int>[
      for (var d = (widget.minYear ~/ 10) * 10; d <= widget.maxYear; d += 10) d,
    ];

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _PopoverChipBtn(
                key: widget.yearToggleKey,
                label: isEn ? '$_viewYear' : '$_viewYear年',
                selected: _tab == _GregorianPopoverTab.year,
                tokens: tokens,
                showChevron: true,
                onTap: () {
                  if (_tab == _GregorianPopoverTab.year) {
                    setState(() => _tab = _GregorianPopoverTab.day);
                  } else {
                    _openYearTab();
                  }
                },
              ),
              const SizedBox(width: 6),
              _PopoverChipBtn(
                key: widget.monthToggleKey,
                label: AlmanacUiCopy.monthHeader(_viewMonth, widget.locale),
                selected: _tab == _GregorianPopoverTab.month,
                tokens: tokens,
                showChevron: true,
                onTap: () {
                  setState(() {
                    _tab = _tab == _GregorianPopoverTab.month
                        ? _GregorianPopoverTab.day
                        : _GregorianPopoverTab.month;
                  });
                },
              ),
              const Spacer(),
              _PopoverIconBtn(
                icon: Icons.chevron_left_rounded,
                tokens: tokens,
                onTap: () => _stepMonth(-1),
              ),
              const SizedBox(width: 2),
              _PopoverChipBtn(
                label: isEn ? 'Today' : '今天',
                selected: false,
                tokens: tokens,
                onTap: () => widget.onSelect(todayOnly),
              ),
              const SizedBox(width: 2),
              _PopoverIconBtn(
                icon: Icons.chevron_right_rounded,
                tokens: tokens,
                onTap: () => _stepMonth(1),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_tab == _GregorianPopoverTab.year) ...[
            SizedBox(
              height: 28,
              child: SingleChildScrollView(
                controller: _decadeCtrl,
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var idx = 0; idx < decades.length; idx++) ...[
                      if (idx > 0) const SizedBox(width: 4),
                      Padding(
                        key: decades[idx] == _activeDecade
                            ? _activeDecadeKey
                            : null,
                        padding: EdgeInsets.zero,
                        child: _PopoverChipBtn(
                          label: '${decades[idx]}',
                          selected: decades[idx] == _activeDecade,
                          tokens: tokens,
                          onTap: () => _jumpToDecade(decades[idx]),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: _yearGridHeight,
              child: Scrollbar(
                controller: _yearGridCtrl,
                thumbVisibility: true,
                child: GridView.builder(
                  controller: _yearGridCtrl,
                  padding: const EdgeInsets.only(right: 6),
                  itemCount: widget.maxYear - widget.minYear + 1,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: _yearRowSpacing,
                    crossAxisSpacing: 6,
                    mainAxisExtent: _yearRowExtent,
                  ),
                  itemBuilder: (context, idx) {
                    final year = widget.minYear + idx;
                    return _PopoverChipBtn(
                      key: widget.yearKeyPrefix == null
                          ? null
                          : ValueKey('${widget.yearKeyPrefix}$year'),
                      label: '$year',
                      selected: year == _viewYear,
                      tokens: tokens,
                      centered: true,
                      onTap: () {
                        if (widget.startInYearMode) {
                          final daysInMonth = DateTime(
                            year,
                            _viewMonth + 1,
                            0,
                          ).day;
                          widget.onSelect(
                            DateTime(
                              year,
                              _viewMonth,
                              widget.initialDate.day.clamp(1, daysInMonth),
                            ),
                          );
                        } else {
                          setState(() {
                            _viewYear = year;
                            _activeDecade = (year ~/ 10) * 10;
                            _tab = _GregorianPopoverTab.month;
                          });
                        }
                      },
                    );
                  },
                ),
              ),
            ),
          ] else if (_tab == _GregorianPopoverTab.month) ...[
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 12,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                mainAxisExtent: 36,
              ),
              itemBuilder: (context, idx) {
                final m = idx + 1;
                return _PopoverChipBtn(
                  key: widget.monthKeyPrefix == null
                      ? null
                      : ValueKey('${widget.monthKeyPrefix}$m'),
                  label: AlmanacUiCopy.monthHeader(m, widget.locale),
                  selected: m == _viewMonth,
                  tokens: tokens,
                  centered: true,
                  onTap: () {
                    setState(() {
                      _viewMonth = m;
                      _tab = _GregorianPopoverTab.day;
                    });
                  },
                );
              },
            ),
          ] else ...[
            _buildSolarDayGrid(tokens, isEn, todayOnly),
          ],
        ],
      ),
    );
  }

  Widget _buildSolarDayGrid(
    DesktopWebTokens tokens,
    bool isEn,
    DateTime todayOnly,
  ) {
    final firstDay = CalendarDateNavigation.normalizeFirstDayOfWeek(
      widget.firstDayOfWeek,
    );
    final orderedWeekdays = CalendarDateNavigation.orderedWeekdays(firstDay);
    final firstOfMonth = DateTime(_viewYear, _viewMonth, 1);
    final leading = (firstOfMonth.weekday - firstDay + 7) % 7;
    final daysInMonth = DateTime(_viewYear, _viewMonth + 1, 0).day;
    final rows = ((leading + daysInMonth + 6) ~/ 7).clamp(5, 6);
    const weekdaysEn = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    const weekdaysZh = ['一', '二', '三', '四', '五', '六', '日'];
    final labels = isEn ? weekdaysEn : weekdaysZh;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (final weekday in orderedWeekdays)
              Expanded(
                child: Center(
                  child: Text(
                    labels[weekday - 1],
                    style: tokens.captionStyle.copyWith(
                      fontSize: 11,
                      color: tokens.textMuted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var r = 0; r < rows; r++)
          Padding(
            padding: EdgeInsets.only(bottom: r == rows - 1 ? 0 : 4),
            child: Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final dayNum = r * 7 + c - leading + 1;
                        if (dayNum < 1 || dayNum > daysInMonth) {
                          return const SizedBox(height: 30);
                        }
                        final date = DateTime(_viewYear, _viewMonth, dayNum);
                        final isSel =
                            date.year == widget.initialDate.year &&
                            date.month == widget.initialDate.month &&
                            date.day == widget.initialDate.day;
                        final isToday = date == todayOnly;
                        return InkWell(
                          key: widget.dayKeyPrefix == null
                              ? null
                              : ValueKey(
                                  '${widget.dayKeyPrefix}${date.year}-${date.month}-${date.day}',
                                ),
                          onTap: () => widget.onSelect(date),
                          borderRadius: BorderRadius.circular(
                            DesktopWebTokens.radiusXs,
                          ),
                          child: Container(
                            height: 30,
                            margin: const EdgeInsets.symmetric(horizontal: 1),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isToday
                                  ? tokens.accent
                                  : (isSel
                                        ? tokens.accentSoft
                                        : Colors.transparent),
                              borderRadius: BorderRadius.circular(
                                DesktopWebTokens.radiusXs,
                              ),
                              border: isSel && !isToday
                                  ? Border.all(
                                      color: tokens.accentBorder,
                                      width: DesktopWebTokens.hairlineWidth,
                                    )
                                  : null,
                            ),
                            child: Text(
                              '$dayNum',
                              style: tokens.captionStyle.copyWith(
                                color: isToday
                                    ? tokens.accentForeground
                                    : (isSel
                                          ? tokens.accent
                                          : tokens.textPrimary),
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PopoverChipBtn extends StatelessWidget {
  final String label;
  final bool selected;
  final bool showChevron;
  final bool centered;
  final DesktopWebTokens tokens;
  final VoidCallback onTap;

  const _PopoverChipBtn({
    super.key,
    required this.label,
    required this.selected,
    this.showChevron = false,
    this.centered = false,
    required this.tokens,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(DesktopWebTokens.radiusXs),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        alignment: centered ? Alignment.center : null,
        decoration: BoxDecoration(
          color: selected ? tokens.accentSoft : tokens.mutedSurface,
          borderRadius: BorderRadius.circular(DesktopWebTokens.radiusXs),
          border: Border.all(
            color: selected ? tokens.accentBorder : tokens.hairlineBorder,
            width: DesktopWebTokens.hairlineWidth,
          ),
        ),
        child: Row(
          mainAxisSize: centered ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: centered
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.captionStyle.copyWith(
                  color: selected ? tokens.accent : tokens.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (showChevron) ...[
              const SizedBox(width: 2),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 14,
                color: selected ? tokens.accent : tokens.textMuted,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PopoverIconBtn extends StatelessWidget {
  final IconData icon;
  final DesktopWebTokens tokens;
  final VoidCallback onTap;

  const _PopoverIconBtn({
    required this.icon,
    required this.tokens,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(DesktopWebTokens.radiusXs),
      child: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tokens.mutedSurface,
          borderRadius: BorderRadius.circular(DesktopWebTokens.radiusXs),
          border: Border.all(
            color: tokens.hairlineBorder,
            width: DesktopWebTokens.hairlineWidth,
          ),
        ),
        child: Icon(icon, size: 15, color: tokens.textSecondary),
      ),
    );
  }
}
