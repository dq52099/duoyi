import 'package:duoyi/desktop_web/desktop_embedded_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/design_tokens.dart' show AppSurfaceStyle, DesignTokens;
import '../core/desktop_tokens.dart';
import '../core/i18n.dart';
import '../core/lock_settings_ui_copy.dart';
import '../core/settings_ui_copy.dart';
import '../providers/app_lock_provider.dart';
import '../widgets/brand_background.dart';
import '../widgets/controller_dialog.dart';
import '../widgets/settings_picker_tile.dart';
import '../widgets/surface_components.dart';

const double _kLockSettingsHairlineWidth = 0.5;
const double _kLockSettingsSquircleSize = 28.0;

Color _lockSettingsHairlineColor(ColorScheme cs, {required bool isDark}) {
  return isDark
      ? cs.outlineVariant.withValues(alpha: 0.26)
      : const Color(0xFFD6DDE8);
}

Color _lockSettingsReadableForeground(
  Iterable<Color> backgrounds,
  Color preferred, {
  double minContrast = 4.85,
}) {
  final bgList = backgrounds.toList(growable: false);
  if (bgList.isEmpty) return preferred;

  bool meetsAll(Color fg) {
    for (final bg in bgList) {
      final effective = Color.alphaBlend(fg, bg);
      if (appContrastRatio(bg, effective) < minContrast) return false;
    }
    return true;
  }

  if (meetsAll(preferred)) {
    return appReadableForeground(bgList.first, preferred);
  }

  var lumSum = 0.0;
  for (final bg in bgList) {
    lumSum += bg.computeLuminance();
  }
  final avgLum = lumSum / bgList.length;
  final baseOpaque = Color.alphaBlend(preferred, bgList.first);
  var hsl = HSLColor.fromColor(baseOpaque.withValues(alpha: 1.0));
  for (var i = 0; i < 32; i++) {
    final nextL = avgLum >= 0.45
        ? (hsl.lightness - 0.03).clamp(0.0, 1.0)
        : (hsl.lightness + 0.03).clamp(0.0, 1.0);
    if ((nextL - hsl.lightness).abs() < 0.001) break;
    hsl = hsl.withLightness(nextL);
    final candidate = hsl.toColor();
    if (meetsAll(candidate)) {
      return appReadableForeground(bgList.first, candidate);
    }
  }
  final fallback = avgLum >= 0.45 ? const Color(0xFF111827) : Colors.white;
  return appReadableForeground(bgList.first, fallback);
}

class LockSettingsScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  const LockSettingsScreen({super.key});

  @override
  State<LockSettingsScreen> createState() => _LockSettingsScreenState();
}

class _LockSettingsScreenState extends State<LockSettingsScreen> {
  bool _isPinFlowInFlight = false;
  bool _isTimeoutSaveInFlight = false;

  bool get _isBusy => _isPinFlowInFlight || _isTimeoutSaveInFlight;

  @override
  void initState() {
    super.initState();
    I18n.localeListenable.addListener(_onLocaleChanged);
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_onLocaleChanged);
    super.dispose();
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  void _showFeedback(
    ScaffoldMessengerState messenger,
    ModalRoute<dynamic>? originatingRoute,
    ValueGetter<String> messageBuilder,
  ) {
    if (!mounted || originatingRoute == null || !originatingRoute.isCurrent) {
      return;
    }
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (context, _, _) => Text(messageBuilder()),
        ),
      ),
    );
  }

  Future<void> _setPinFlow() async {
    final route = mounted ? ModalRoute.of(context) : null;
    if (!mounted || route == null || !route.isCurrent) return;
    if (_isBusy) return;

    _isPinFlowInFlight = true;
    setState(() {});

    final lock = context.read<AppLockProvider>();
    final messenger = ScaffoldMessenger.of(context);

    try {
      final pin = await _askPin('app_lock.dialog.set_pin', route);
      if (pin == null || !mounted || !route.isCurrent) return;

      final confirm = await _askPin('app_lock.dialog.confirm_pin', route);
      if (confirm == null || !mounted || !route.isCurrent) return;

      if (pin != confirm) {
        _showFeedback(messenger, route, () => I18n.tr('app_lock.pin_mismatch'));
        return;
      }

      final ok = await lock.setPin(pin);
      if (!mounted || !route.isCurrent) return;
      _showFeedback(
        messenger,
        route,
        () => ok
            ? I18n.tr('app_lock.enabled_message')
            : I18n.tr('app_lock.pin_invalid'),
      );
    } catch (_) {
      if (!mounted || !route.isCurrent) return;
      _showFeedback(messenger, route, () => LockSettingsUiCopy.saveFailed);
    } finally {
      _isPinFlowInFlight = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _disableFlow() async {
    final route = mounted ? ModalRoute.of(context) : null;
    if (!mounted || route == null || !route.isCurrent) return;
    if (_isBusy) return;

    _isPinFlowInFlight = true;
    setState(() {});

    final lock = context.read<AppLockProvider>();
    final messenger = ScaffoldMessenger.of(context);

    try {
      final pin = await _askPin('app_lock.dialog.disable_pin', route);
      if (pin == null || !mounted || !route.isCurrent) return;

      final ok = await lock.disable(pin);

      if (!mounted || !route.isCurrent) return;
      if (!ok) {
        _showFeedback(messenger, route, () => I18n.tr('app_lock.pin_wrong'));
        return;
      }
      _showFeedback(
        messenger,
        route,
        () => I18n.tr('app_lock.disabled_message'),
      );
    } catch (_) {
      if (!mounted || !route.isCurrent) return;
      _showFeedback(messenger, route, () => LockSettingsUiCopy.saveFailed);
    } finally {
      _isPinFlowInFlight = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _onTimeoutSelected(int minutes) async {
    final route = mounted ? ModalRoute.of(context) : null;
    if (!mounted || route == null || !route.isCurrent) return;
    if (_isBusy) return;

    _isTimeoutSaveInFlight = true;
    setState(() {});

    final lock = context.read<AppLockProvider>();
    final messenger = ScaffoldMessenger.of(context);

    try {
      await lock.setAutoLockMinutes(minutes);
    } catch (_) {
      if (!mounted || !route.isCurrent) return;
      _showFeedback(messenger, route, () => LockSettingsUiCopy.saveFailed);
    } finally {
      _isTimeoutSaveInFlight = false;
      if (mounted) setState(() {});
    }
  }

  Future<String?> _askPin(
    String titleKey,
    ModalRoute<dynamic>? originatingRoute,
  ) async {
    if (!mounted || originatingRoute == null || !originatingRoute.isCurrent) {
      return null;
    }
    final messenger = ScaffoldMessenger.of(context);
    final v = await showControllerDialog<String>(
      context: context,
      builder: (_) => _PinInputDialog(titleKey: titleKey),
      controllers: const <TextEditingController>[],
    );
    if (!mounted || !originatingRoute.isCurrent) return null;
    if (v == null) return null;
    if (!RegExp(r'^\d{4,8}$').hasMatch(v)) {
      _showFeedback(
        messenger,
        originatingRoute,
        () => I18n.tr('app_lock.pin_invalid'),
      );
      return null;
    }
    return v;
  }

  Widget _buildGroupedMaterialCard({
    required Color fillColor,
    required Color borderColor,
    required double radius,
    required Widget child,
  }) {
    return Material(
      color: fillColor,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(
          color: borderColor,
          width: _kLockSettingsHairlineWidth,
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final lock = context.watch<AppLockProvider>();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final routeBackground = isDark ? cs.surface : cs.surfaceContainerLowest;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final cardRadius = surfaceStyle?.cardRadius ?? DesignTokens.radiusCard;
    final hairlineColor = _lockSettingsHairlineColor(cs, isDark: isDark);

    final cardFill = isDark
        ? Color.alphaBlend(Colors.white.withValues(alpha: 0.045), cs.surface)
        : (isLiquidGlass
              ? (surfaceStyle?.cardFillColor ??
                    Colors.white.withValues(alpha: 0.78))
              : cs.surface);

    final cardBackdropStops = isLiquidGlass
        ? <Color>[
            Color.alphaBlend(cardFill, routeBackground),
            Color.alphaBlend(cardFill, const Color(0xFFDFEAF7)),
            Color.alphaBlend(cardFill, Colors.white),
          ]
        : <Color>[Color.alphaBlend(cardFill, routeBackground)];

    final subtitleColor = _lockSettingsReadableForeground(
      cardBackdropStops,
      cs.onSurface.withValues(alpha: isDark ? 0.72 : 0.74),
      minContrast: 4.85,
    );
    final sectionHeaderColor = _lockSettingsReadableForeground(
      isLiquidGlass
          ? <Color>[routeBackground, const Color(0xFFDFEAF7), Colors.white]
          : <Color>[routeBackground],
      cs.onSurface.withValues(alpha: isDark ? 0.76 : 0.78),
      minContrast: 4.85,
    );
    final bottomPadding = 32.0 + MediaQuery.paddingOf(context).bottom;

    Widget wrapMaxWidth(Widget child) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: DesktopTokens.secondaryMaxContentWidth,
          ),
          child: child,
        ),
      );
    }

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : routeBackground,
      appBar: AppBar(
        title: Text(I18n.tr('app_lock.title')),
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        backgroundColor: routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        shape: Border(
          bottom: BorderSide(
            color: hairlineColor,
            width: _kLockSettingsHairlineWidth,
          ),
        ),
      ),
      body: AppSecondaryControlTheme(
        child: ListView(
          padding: EdgeInsets.fromLTRB(12, 12, 12, bottomPadding),
          children: [
            wrapMaxWidth(
              _buildGroupedMaterialCard(
                fillColor: cardFill,
                borderColor: hairlineColor,
                radius: cardRadius,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _LockIconSquircle(
                        icon: Icons.shield_outlined,
                        usePrimaryAccent: true,
                        cardBackdrop: cardBackdropStops.first,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              I18n.tr('app_lock.hero.title'),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.normal,
                                color: cs.onSurface,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              I18n.tr('app_lock.hero.subtitle'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.normal,
                                color: subtitleColor,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            wrapMaxWidth(
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 15,
                      color: appReadableForeground(routeBackground, cs.primary),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          I18n.tr('app_lock.section.status'),
                          softWrap: true,
                          style: appSecondaryControlLabelStyle(context)
                              .copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.normal,
                                color: sectionHeaderColor,
                                letterSpacing: 0.1,
                              ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            wrapMaxWidth(
              _buildGroupedMaterialCard(
                fillColor: cardFill,
                borderColor: hairlineColor,
                radius: cardRadius,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LockSwitchRow(
                      icon: lock.enabled
                          ? Icons.lock_outline_rounded
                          : Icons.lock_open_rounded,
                      usePrimaryAccent: lock.enabled,
                      cardBackdrop: cardBackdropStops.first,
                      title: I18n.tr('app_lock.enable'),
                      subtitle: lock.enabled
                          ? I18n.tr('app_lock.enabled')
                          : null,
                      subtitleColor: subtitleColor,
                      value: lock.enabled,
                      onChanged: _isBusy
                          ? null
                          : (enabled) {
                              final route = mounted
                                  ? ModalRoute.of(context)
                                  : null;
                              if (!mounted ||
                                  route == null ||
                                  !route.isCurrent) {
                                return;
                              }
                              if (enabled) {
                                _setPinFlow();
                              } else {
                                _disableFlow();
                              }
                            },
                    ),
                    if (lock.enabled) ...[
                      Divider(
                        height: 1,
                        thickness: _kLockSettingsHairlineWidth,
                        indent: 52,
                        endIndent: 12,
                        color: hairlineColor,
                      ),
                      _LockActionRow(
                        icon: Icons.password_rounded,
                        usePrimaryAccent: true,
                        cardBackdrop: cardBackdropStops.first,
                        title: I18n.tr('app_lock.change_pin'),
                        subtitle: I18n.tr('app_lock.change_pin.subtitle'),
                        subtitleColor: subtitleColor,
                        onTap: _isBusy
                            ? null
                            : () {
                                final route = mounted
                                    ? ModalRoute.of(context)
                                    : null;
                                if (!mounted ||
                                    route == null ||
                                    !route.isCurrent) {
                                  return;
                                }
                                _setPinFlow();
                              },
                      ),
                      Divider(
                        height: 1,
                        thickness: _kLockSettingsHairlineWidth,
                        indent: 52,
                        endIndent: 12,
                        color: hairlineColor,
                      ),
                      IgnorePointer(
                        ignoring: _isBusy,
                        child: SettingsPickerTile<int>(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          icon: Icons.timer_outlined,
                          color: appReadableForeground(
                            cardBackdropStops.first,
                            cs.primary,
                          ),
                          titleBuilder: () => I18n.tr('app_lock.auto_lock'),
                          pickerTitleBuilder: () =>
                              SettingsUiCopy.selectAutoLock,
                          currentValue: lock.autoLockMinutes,
                          displayLabelBuilder: () =>
                              SettingsUiCopy.autoLockOptionLabel(
                                lock.autoLockMinutes,
                              ),
                          optionsBuilder: () => [
                            for (final m
                                in SettingsUiCopy.autoLockMinuteOptions)
                              SettingsPickerOption<int>(
                                value: m,
                                title: SettingsUiCopy.autoLockOptionLabel(m),
                                subtitle: m == 0
                                    ? I18n.tr(
                                        'app_lock.auto_lock.every_foreground',
                                      )
                                    : null,
                              ),
                          ],
                          onSelected: (v) async {
                            final route = mounted
                                ? ModalRoute.of(context)
                                : null;
                            if (!mounted || route == null || !route.isCurrent) {
                              return;
                            }
                            await _onTimeoutSelected(v);
                          },
                        ),
                      ),
                      Divider(
                        height: 1,
                        thickness: _kLockSettingsHairlineWidth,
                        indent: 52,
                        endIndent: 12,
                        color: hairlineColor,
                      ),
                      _LockActionRow(
                        icon: Icons.lock_clock_outlined,
                        usePrimaryAccent: false,
                        cardBackdrop: cardBackdropStops.first,
                        title: I18n.tr('app_lock.lock_now'),
                        subtitle: I18n.tr('app_lock.lock_now.subtitle'),
                        subtitleColor: subtitleColor,
                        onTap: _isBusy
                            ? null
                            : () {
                                final route = mounted
                                    ? ModalRoute.of(context)
                                    : null;
                                if (!mounted ||
                                    route == null ||
                                    !route.isCurrent) {
                                  return;
                                }
                                context.read<AppLockProvider>().lock();
                              },
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            wrapMaxWidth(
              _buildGroupedMaterialCard(
                fillColor: cardFill,
                borderColor: hairlineColor,
                radius: cardRadius,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _LockIconSquircle(
                        icon: Icons.info_outline_rounded,
                        usePrimaryAccent: false,
                        cardBackdrop: cardBackdropStops.first,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          I18n.tr('app_lock.tip'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.normal,
                            color: subtitleColor,
                            height: 1.45,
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
    );

    if (!isLiquidGlass) {
      return scaffold;
    }

    final hasBrandSurface =
        DesktopEmbeddedHostScope.isHosted(context) ||
        context.findAncestorWidgetOfExactType<BrandBackground>() != null ||
        context.findAncestorWidgetOfExactType<BrandRouteSurface>() != null;
    if (hasBrandSurface) {
      return scaffold;
    }
    return Material(
      color: routeBackground,
      child: BrandBackground(child: scaffold),
    );
  }
}

class _LockIconSquircle extends StatelessWidget {
  final IconData icon;
  final bool usePrimaryAccent;
  final Color cardBackdrop;

  const _LockIconSquircle({
    required this.icon,
    required this.usePrimaryAccent,
    required this.cardBackdrop,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final tint = cs.surfaceContainerHighest.withValues(
      alpha: isDark ? 0.36 : 0.55,
    );
    final effectiveBg = Color.alphaBlend(tint, cardBackdrop);
    final preferredFg = usePrimaryAccent
        ? cs.primary
        : cs.onSurface.withValues(alpha: 0.78);
    final iconColor = appReadableForeground(effectiveBg, preferredFg);

    return SizedBox.square(
      dimension: _kLockSettingsSquircleSize,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: _lockSettingsHairlineColor(cs, isDark: isDark),
            width: _kLockSettingsHairlineWidth,
          ),
        ),
        child: Icon(icon, color: iconColor, size: 16),
      ),
    );
  }
}

class _LockSwitchRow extends StatelessWidget {
  final IconData icon;
  final bool usePrimaryAccent;
  final Color cardBackdrop;
  final String title;
  final String? subtitle;
  final Color subtitleColor;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const _LockSwitchRow({
    required this.icon,
    required this.usePrimaryAccent,
    required this.cardBackdrop,
    required this.title,
    required this.subtitle,
    required this.subtitleColor,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasSubtitle = subtitle != null && subtitle!.isNotEmpty;

    return InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final textColumn = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    softWrap: true,
                    style: appSecondaryMenuItemTextStyle(context).copyWith(
                      color: cs.onSurface,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                  if (hasSubtitle) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      softWrap: true,
                      style: appSecondaryControlLabelStyle(context).copyWith(
                        color: subtitleColor,
                        fontWeight: FontWeight.normal,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              );

              if (constraints.maxWidth < 190) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _LockIconSquircle(
                          icon: icon,
                          usePrimaryAccent: usePrimaryAccent,
                          cardBackdrop: cardBackdrop,
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: textColumn),
                      ],
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Switch(value: value, onChanged: onChanged),
                    ),
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _LockIconSquircle(
                    icon: icon,
                    usePrimaryAccent: usePrimaryAccent,
                    cardBackdrop: cardBackdrop,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: textColumn),
                  const SizedBox(width: 8),
                  Switch(value: value, onChanged: onChanged),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _LockActionRow extends StatelessWidget {
  final IconData icon;
  final bool usePrimaryAccent;
  final Color cardBackdrop;
  final String title;
  final String? subtitle;
  final Color subtitleColor;
  final VoidCallback? onTap;

  const _LockActionRow({
    required this.icon,
    required this.usePrimaryAccent,
    required this.cardBackdrop,
    required this.title,
    required this.subtitle,
    required this.subtitleColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasSubtitle = subtitle != null && subtitle!.isNotEmpty;

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _LockIconSquircle(
                icon: icon,
                usePrimaryAccent: usePrimaryAccent,
                cardBackdrop: cardBackdrop,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      softWrap: true,
                      style: appSecondaryMenuItemTextStyle(context).copyWith(
                        color: cs.onSurface,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                    if (hasSubtitle) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        softWrap: true,
                        style: appSecondaryControlLabelStyle(context).copyWith(
                          color: subtitleColor,
                          fontWeight: FontWeight.normal,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: cs.onSurface.withValues(alpha: 0.36),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dedicated dialog widget that manages its own TextEditingController lifetime.
///
/// Disposes the controller only when unmounted (after route transition finishes),
/// and dynamically rebuilds when [I18n.localeListenable] changes without losing input.
class _PinInputDialog extends StatefulWidget {
  final String titleKey;

  const _PinInputDialog({required this.titleKey});

  @override
  State<_PinInputDialog> createState() => _PinInputDialogState();
}

class _PinInputDialogState extends State<_PinInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    I18n.localeListenable.addListener(_onLocaleChanged);
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_onLocaleChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: Text(I18n.tr(widget.titleKey)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        obscureText: true,
        maxLength: 8,
        style: appSecondaryControlTextStyle(context).copyWith(
          fontWeight: FontWeight.normal,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        decoration: InputDecoration(
          hintText: I18n.tr('app_lock.pin_hint'),
          counterText: '',
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          onPressed: () {
            final route = mounted ? ModalRoute.of(context) : null;
            if (route == null || !route.isCurrent) return;
            Navigator.pop(context);
          },
          child: Text(I18n.tr('action.cancel')),
        ),
        FilledButton(
          style: appSecondaryFilledButtonStyle(
            context,
          ).copyWith(minimumSize: const WidgetStatePropertyAll(Size(44, 44))),
          onPressed: () {
            final route = mounted ? ModalRoute.of(context) : null;
            if (route == null || !route.isCurrent) return;
            Navigator.pop(context, _controller.text);
          },
          child: Text(I18n.tr('action.confirm')),
        ),
      ],
    );
  }
}
