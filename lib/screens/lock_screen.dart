import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/design_tokens.dart' show AppSurfaceStyle;
import '../core/i18n.dart';
import '../core/lock_screen_ui_copy.dart';
import '../providers/app_lock_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/preferences_provider.dart';
import '../providers/theme_provider.dart';
import '../services/account_local_data_cleaner.dart';
import '../services/app_haptics.dart';
import '../services/app_update_service.dart';
import '../widgets/brand_background.dart';
import '../widgets/surface_components.dart';

const double _kLockHairlineWidth = 0.5;
const double _kLockKeypadButtonSize = 56.0;

Color _lockHairlineColor(ColorScheme cs, {required bool isDark}) {
  return isDark
      ? cs.outlineVariant.withValues(alpha: 0.28)
      : const Color(0xFFD6DDE8);
}

Color _lockReadableOn(
  Color opaqueBackground,
  Color preferred, {
  double minContrast = 4.85,
}) {
  final effectivePreferred = Color.alphaBlend(preferred, opaqueBackground);
  if (appContrastRatio(opaqueBackground, effectivePreferred) >= minContrast) {
    return appReadableForeground(opaqueBackground, effectivePreferred);
  }
  final bgLum = opaqueBackground.computeLuminance();
  var hsl = HSLColor.fromColor(effectivePreferred.withValues(alpha: 1.0));
  for (var i = 0; i < 32; i++) {
    final nextL = bgLum >= 0.45
        ? (hsl.lightness - 0.03).clamp(0.0, 1.0)
        : (hsl.lightness + 0.03).clamp(0.0, 1.0);
    if ((nextL - hsl.lightness).abs() < 0.001) break;
    hsl = hsl.withLightness(nextL);
    final candidate = hsl.toColor();
    if (appContrastRatio(opaqueBackground, candidate) >= minContrast) {
      return appReadableForeground(opaqueBackground, candidate);
    }
  }
  final fallback = bgLum >= 0.45 ? const Color(0xFF111827) : Colors.white;
  return appReadableForeground(opaqueBackground, fallback);
}

Color _lockPrimaryActionBackground(ColorScheme cs, {required bool isDark}) {
  final base = cs.primary;
  const darkFg = Color(0xFF111827);
  if (appContrastRatio(base, Colors.white) >= 4.85 ||
      appContrastRatio(base, darkFg) >= 4.85) {
    return base;
  }
  final target = isDark ? Colors.white : Colors.black;
  for (final t in const <double>[0.10, 0.16, 0.22, 0.30, 0.38]) {
    final candidate = Color.lerp(base, target, t) ?? base;
    if (appContrastRatio(candidate, Colors.white) >= 4.85 ||
        appContrastRatio(candidate, darkFg) >= 4.85) {
      return candidate;
    }
  }
  return Color.lerp(base, target, isDark ? 0.38 : 0.32) ?? base;
}

/// PIN 解锁页：作为全屏覆盖层挡在主界面之上。
class LockScreen extends StatefulWidget implements LocaleStatePreservingRoute {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _input = '';
  LockScreenError? _error;
  bool _busy = false;
  final FocusNode _focusNode = FocusNode();

  bool get _canSubmit => !_busy && _input.length >= 4 && _input.length <= 8;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _press(String k) {
    if (_busy) return;
    setState(() {
      _error = null;
      if (k == 'del') {
        if (_input.isNotEmpty) {
          _input = _input.substring(0, _input.length - 1);
        }
      } else if (_input.length < 8) {
        _input += k;
      }
    });
  }

  Future<void> _submit() async {
    if (!mounted || _busy || !_canSubmit) return;
    final lock = context.read<AppLockProvider>();
    final accessGeneration = lock.accessGeneration;
    final preferences = context.read<PreferencesProvider?>();
    final preferenceGeneration = preferences?.storageGeneration;
    final auth = context.read<AuthProvider?>();
    final sessionGeneration = auth?.sessionGeneration;
    final wasLoggedIn = auth?.state.isLoggedIn ?? false;
    var userId = auth?.state.userId?.trim();
    final update = context.read<AppUpdateService?>();
    final route = ModalRoute.of(context);
    final accountGeneration = AccountLocalDataCleaner.accountDataGeneration;
    AuthSessionLease? lease;
    if (wasLoggedIn) {
      try {
        lease = auth!.captureSessionLease();
      } catch (_) {
        return;
      }
    }
    bool isCurrent() {
      if (!mounted ||
          lock.accessGeneration != accessGeneration ||
          preferences?.storageGeneration != preferenceGeneration ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(
            accountGeneration,
          ) ||
          (route != null && (!route.isActive || !route.isCurrent))) {
        return false;
      }
      try {
        if (!identical(context.read<AppLockProvider>(), lock) ||
            !identical(context.read<PreferencesProvider?>(), preferences) ||
            !identical(context.read<AuthProvider?>(), auth) ||
            !identical(context.read<AppUpdateService?>(), update) ||
            update?.mustUpdate == true) {
          return false;
        }
        if (auth != null) {
          final currentUserId = auth.state.userId?.trim();
          if (auth.sessionGeneration != sessionGeneration ||
              auth.state.isLoggedIn != wasLoggedIn ||
              auth.isAccountTransitionInProgress ||
              auth.isLocalAccountDataBlocked ||
              (lease != null && !auth.isSessionLeaseCurrent(lease)) ||
              (userId?.isNotEmpty == true && currentUserId != userId)) {
            return false;
          }
          if (currentUserId?.isNotEmpty == true) userId ??= currentUserId;
        }
        return true;
      } catch (_) {
        return false;
      }
    }

    if (!isCurrent() || !lock.isLocked) return;
    final wasLocked = lock.isLocked;
    final pin = _input;
    setState(() {
      _busy = true;
    });

    try {
      await lock.unlockWith(pin, isCurrent: isCurrent);
      if (!mounted || !isCurrent()) return;

      final actuallyUnlocked = wasLocked && !lock.isLocked;
      bool feedbackCurrent() =>
          isCurrent() && (actuallyUnlocked ? !lock.isLocked : lock.isLocked);
      await performAppHaptic(
        context,
        actuallyUnlocked ? AppHaptic.lightImpact : AppHaptic.heavyImpact,
        isCurrent: feedbackCurrent,
      );
      if (!feedbackCurrent()) return;
      setState(() {
        _error = actuallyUnlocked ? null : LockScreenError.wrongPin;
      });
    } catch (_) {
      bool failureCurrent() => isCurrent() && lock.isLocked;
      if (!mounted || !failureCurrent()) return;
      await performAppHaptic(
        context,
        AppHaptic.heavyImpact,
        isCurrent: failureCurrent,
      );
      if (!failureCurrent()) return;
      setState(() {
        _error = LockScreenError.verificationFailed;
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      } else {
        _busy = false;
      }
    }
  }

  KeyEventResult _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_busy) return KeyEventResult.handled;

    if (event.logicalKey == LogicalKeyboardKey.backspace ||
        event.logicalKey == LogicalKeyboardKey.delete) {
      _press('del');
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (_canSubmit) {
        _submit();
      }
      return KeyEventResult.handled;
    }

    final char = event.character;
    if (char != null && RegExp(r'^[0-9]$').hasMatch(char)) {
      _press(char);
      return KeyEventResult.handled;
    }

    final digit = _digitFromKey(event.logicalKey);
    if (digit != null) {
      _press(digit);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  String? _digitFromKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
      return '0';
    }
    if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.numpad1) {
      return '1';
    }
    if (key == LogicalKeyboardKey.digit2 || key == LogicalKeyboardKey.numpad2) {
      return '2';
    }
    if (key == LogicalKeyboardKey.digit3 || key == LogicalKeyboardKey.numpad3) {
      return '3';
    }
    if (key == LogicalKeyboardKey.digit4 || key == LogicalKeyboardKey.numpad4) {
      return '4';
    }
    if (key == LogicalKeyboardKey.digit5 || key == LogicalKeyboardKey.numpad5) {
      return '5';
    }
    if (key == LogicalKeyboardKey.digit6 || key == LogicalKeyboardKey.numpad6) {
      return '6';
    }
    if (key == LogicalKeyboardKey.digit7 || key == LogicalKeyboardKey.numpad7) {
      return '7';
    }
    if (key == LogicalKeyboardKey.digit8 || key == LogicalKeyboardKey.numpad8) {
      return '8';
    }
    if (key == LogicalKeyboardKey.digit9 || key == LogicalKeyboardKey.numpad9) {
      return '9';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // LockScreen 以 const 实例挂在 home Stack 中（见 main.dart），语言切换时
    // 父级不会下发新 widget；监听 I18n.localeListenable 让本页在语言热切换时
    // 重建，品牌词条（s.appTitle）与 PIN 文案即时跟随。
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, _, child) {
        final theme = Theme.of(context);
        final cs = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        final surfaceStyle = appSurfaceStyleOf(context);
        final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
        String appTitle;
        try {
          appTitle = context.watch<ThemeProvider>().brand.strings.appTitle;
        } catch (_) {
          appTitle = I18n.current == AppLocale.zh ? '多仪' : 'Duoyi';
        }

        final errorText = _error != null
            ? LockScreenUiCopy.errorMessage(_error!)
            : null;

        final scaffoldBg = isDark ? cs.surface : theme.scaffoldBackgroundColor;
        final hairlineColor = _lockHairlineColor(cs, isDark: isDark);

        return Scaffold(
          backgroundColor: scaffoldBg,
          body: SafeArea(
            child: Focus(
              focusNode: _focusNode,
              autofocus: true,
              onKeyEvent: (node, event) => _handleKeyEvent(event),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isLandscape =
                      constraints.maxWidth > constraints.maxHeight &&
                      constraints.maxWidth >= 480;
                  final isShort = constraints.maxHeight < 560;
                  final useWideCard = constraints.maxWidth >= 520 && !isShort;
                  final verticalPadding = isLandscape
                      ? 8.0
                      : (isShort ? 12.0 : 24.0);
                  final horizontalPadding = isLandscape ? 16.0 : 20.0;
                  final availableHeight = constraints.hasBoundedHeight
                      ? (constraints.maxHeight - (verticalPadding * 2)).clamp(
                          0.0,
                          double.infinity,
                        )
                      : 0.0;

                  final wideCardBg = isDark
                      ? Color.alphaBlend(
                          Colors.white.withValues(alpha: 0.045),
                          cs.surface,
                        )
                      : (isLiquidGlass
                            ? Color.alphaBlend(
                                Colors.white.withValues(alpha: 0.84),
                                scaffoldBg,
                              )
                            : cs.surface);
                  final panelBg = useWideCard ? wideCardBg : scaffoldBg;
                  final titleColor = _lockReadableOn(panelBg, cs.onSurface);
                  final hintColor = _lockReadableOn(
                    panelBg,
                    cs.onSurfaceVariant,
                  );

                  final squircleSize = isLandscape
                      ? 38.0
                      : (isShort ? 42.0 : 48.0);
                  final squircleBg = isDark
                      ? Color.alphaBlend(
                          cs.primary.withValues(alpha: 0.16),
                          panelBg,
                        )
                      : Color.alphaBlend(
                          cs.primary.withValues(alpha: 0.08),
                          cs.surface,
                        );
                  final squircleIconColor = appReadableForeground(
                    squircleBg,
                    cs.primary,
                  );

                  final pinTrayBg = isDark
                      ? Color.alphaBlend(
                          Colors.white.withValues(alpha: 0.05),
                          panelBg,
                        )
                      : (useWideCard
                            ? Color.alphaBlend(
                                cs.surfaceContainerHighest.withValues(
                                  alpha: 0.34,
                                ),
                                panelBg,
                              )
                            : cs.surface);
                  final activeDotColor = _lockReadableOn(
                    pinTrayBg,
                    cs.primary,
                    minContrast: 3.5,
                  );
                  final enteredCount = _input.length.clamp(0, 8);

                  final errorPillBg = Color.alphaBlend(
                    cs.error.withValues(alpha: isDark ? 0.16 : 0.08),
                    panelBg,
                  );
                  final errorColor = _lockReadableOn(
                    errorPillBg,
                    isDark ? cs.error : const Color(0xFFA23535),
                  );

                  final headerWidget = Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: squircleSize,
                        height: squircleSize,
                        decoration: BoxDecoration(
                          color: squircleBg,
                          borderRadius: BorderRadius.circular(
                            isLandscape ? 10 : 13,
                          ),
                          border: Border.all(
                            color: cs.primary.withValues(
                              alpha: isDark ? 0.32 : 0.22,
                            ),
                            width: _kLockHairlineWidth,
                          ),
                        ),
                        child: Icon(
                          Icons.shield_outlined,
                          size: isLandscape ? 19 : (isShort ? 21 : 24),
                          color: squircleIconColor,
                        ),
                      ),
                      SizedBox(height: isLandscape ? 6 : (isShort ? 8 : 12)),
                      Text(
                        appTitle,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.normal,
                          color: titleColor,
                          letterSpacing: -0.2,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: isLandscape ? 3 : 5),
                      Text(
                        I18n.tr('app_lock.pin_hint_enter'),
                        style: TextStyle(
                          fontSize: isLandscape ? 13 : 13.5,
                          color: hintColor,
                          fontWeight: FontWeight.normal,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: isLandscape ? 8 : (isShort ? 12 : 18)),
                      Semantics(
                        label: LockScreenUiCopy.enteredDigitsSemantics(
                          _input.length,
                        ),
                        child: Container(
                          height: 32,
                          constraints: const BoxConstraints(minWidth: 124),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: pinTrayBg,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: _error != null
                                  ? cs.error.withValues(
                                      alpha: isDark ? 0.44 : 0.34,
                                    )
                                  : hairlineColor,
                              width: _kLockHairlineWidth,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: enteredCount > 0
                                ? List.generate(
                                    enteredCount,
                                    (i) => Container(
                                      key: ValueKey<String>(
                                        'lock_screen_pin_dot_$i',
                                      ),
                                      width: 10,
                                      height: 10,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: activeDotColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  )
                                : List.generate(
                                    4,
                                    (_) => Container(
                                      width: 9,
                                      height: 9,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: cs.onSurface.withValues(
                                            alpha: isDark ? 0.28 : 0.24,
                                          ),
                                          width: _kLockHairlineWidth,
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      if (errorText != null)
                        Padding(
                          padding: EdgeInsets.only(top: isLandscape ? 6 : 10),
                          child: Semantics(
                            liveRegion: true,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: errorPillBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: cs.error.withValues(
                                    alpha: isDark ? 0.36 : 0.24,
                                  ),
                                  width: _kLockHairlineWidth,
                                ),
                              ),
                              child: Text(
                                errorText,
                                style: TextStyle(
                                  color: errorColor,
                                  fontSize: isLandscape ? 12.5 : 13.5,
                                  fontWeight: FontWeight.normal,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );

                  final ctaBg = _lockPrimaryActionBackground(
                    cs,
                    isDark: isDark,
                  );
                  final ctaFg = appReadableForeground(ctaBg, cs.onPrimary);
                  final disabledCtaBg = Color.alphaBlend(
                    cs.surfaceContainerHighest.withValues(
                      alpha: isDark ? 0.30 : 0.52,
                    ),
                    panelBg,
                  );
                  final disabledCtaFg = _lockReadableOn(
                    disabledCtaBg,
                    cs.onSurfaceVariant,
                  );
                  final activeCtaFg = _canSubmit ? ctaFg : disabledCtaFg;

                  final submitButton = Semantics(
                    button: true,
                    enabled: _canSubmit,
                    label: LockScreenUiCopy.unlock,
                    child: Tooltip(
                      message: _canSubmit ? LockScreenUiCopy.submitTooltip : '',
                      child: FilledButton(
                        key: const ValueKey<String>('lock_screen_submit'),
                        onPressed: _canSubmit ? _submit : null,
                        style: FilledButton.styleFrom(
                          elevation: 0,
                          backgroundColor: ctaBg,
                          foregroundColor: ctaFg,
                          disabledBackgroundColor: disabledCtaBg,
                          disabledForegroundColor: disabledCtaFg,
                          minimumSize: Size(isLandscape ? 180 : 208, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          side: BorderSide(
                            color: _canSubmit
                                ? ctaBg.withValues(alpha: 0.24)
                                : hairlineColor,
                            width: _kLockHairlineWidth,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _busy
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.8,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        activeCtaFg,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        LockScreenUiCopy.busyMessage,
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.normal,
                                          color: activeCtaFg,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  LockScreenUiCopy.unlock,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.normal,
                                    color: activeCtaFg,
                                  ),
                                ),
                              ),
                      ),
                    ),
                  );

                  final keyFill = isDark
                      ? Color.alphaBlend(
                          Colors.white.withValues(alpha: 0.065),
                          panelBg,
                        )
                      : (useWideCard
                            ? Color.alphaBlend(
                                cs.surfaceContainerHighest.withValues(
                                  alpha: 0.34,
                                ),
                                panelBg,
                              )
                            : cs.surface);

                  final Widget content;
                  if (isLandscape && !useWideCard) {
                    content = Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 268),
                            child: headerWidget,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 280),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                _Keypad(
                                  onTap: _press,
                                  busy: _busy,
                                  compact: true,
                                  keyFill: keyFill,
                                  panelBg: panelBg,
                                  hairlineColor: hairlineColor,
                                ),
                                const SizedBox(height: 8),
                                submitButton,
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  } else {
                    final innerColumn = Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        headerWidget,
                        SizedBox(height: isShort ? 12 : 20),
                        _Keypad(
                          onTap: _press,
                          busy: _busy,
                          compact: isShort,
                          keyFill: keyFill,
                          panelBg: panelBg,
                          hairlineColor: hairlineColor,
                        ),
                        SizedBox(height: isShort ? 14 : 20),
                        submitButton,
                      ],
                    );
                    content = useWideCard
                        ? ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 400),
                            child: AppSurfaceCard(
                              elevation: 0,
                              boxShadow: const [],
                              color: wideCardBg,
                              border: Border.all(
                                color: hairlineColor,
                                width: _kLockHairlineWidth,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 24,
                              ),
                              child: innerColumn,
                            ),
                          )
                        : ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 344),
                            child: innerColumn,
                          );
                  }

                  return SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                      vertical: verticalPadding,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: availableHeight),
                      child: Center(child: content),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Keypad extends StatelessWidget {
  final void Function(String) onTap;
  final bool busy;
  final bool compact;
  final Color keyFill;
  final Color panelBg;
  final Color hairlineColor;

  const _Keypad({
    required this.onTap,
    required this.busy,
    required this.keyFill,
    required this.panelBg,
    required this.hairlineColor,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const btnSize = _kLockKeypadButtonSize;
    final digitColor = _lockReadableOn(keyFill, cs.onSurface);
    final delIconColor = _lockReadableOn(panelBg, cs.onSurfaceVariant);

    Widget btn(String v, {Widget? child}) {
      final isDel = v == 'del';
      final semanticsLabel = isDel
          ? LockScreenUiCopy.deleteTooltip
          : LockScreenUiCopy.digitSemantics(v);

      return Expanded(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 3,
            vertical: compact ? 2.5 : 4.5,
          ),
          child: Center(
            child: Semantics(
              label: semanticsLabel,
              button: true,
              child: Tooltip(
                message: semanticsLabel,
                child: Material(
                  color: Colors.transparent,
                  child: InkResponse(
                    onTap: busy ? null : () => onTap(v),
                    radius: btnSize / 2 + 4,
                    containedInkWell: true,
                    highlightShape: BoxShape.circle,
                    child: Container(
                      width: btnSize,
                      height: btnSize,
                      alignment: Alignment.center,
                      decoration: isDel
                          ? BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: hairlineColor.withValues(alpha: 0.6),
                                width: _kLockHairlineWidth,
                              ),
                            )
                          : BoxDecoration(
                              shape: BoxShape.circle,
                              color: keyFill,
                              border: Border.all(
                                color: hairlineColor,
                                width: _kLockHairlineWidth,
                              ),
                            ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child:
                            child ??
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                v,
                                style: TextStyle(
                                  fontSize: compact ? 17 : 18,
                                  fontWeight: FontWeight.normal,
                                  color: digitColor,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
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
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [btn('1'), btn('2'), btn('3')]),
          Row(children: [btn('4'), btn('5'), btn('6')]),
          Row(children: [btn('7'), btn('8'), btn('9')]),
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 3,
                    vertical: compact ? 2.5 : 4.5,
                  ),
                  child: const Center(
                    child: SizedBox(width: btnSize, height: btnSize),
                  ),
                ),
              ),
              btn('0'),
              btn(
                'del',
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Icon(
                    Icons.backspace_outlined,
                    size: 20,
                    color: delIconColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
