import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/account_preference_writes.dart';
import '../core/app_brand.dart';
import '../core/calendar_date_navigation.dart';
import '../core/design_tokens.dart';
import '../core/i18n.dart';
import '../core/platform_info.dart';
import '../core/web_target.dart';
import '../core/widget_ui_copy.dart';
import '../models/pomodoro.dart';
import '../providers/anniversary_provider.dart';
import '../providers/app_lock_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/calendar_provider.dart';
import '../providers/countdown_provider.dart';
import '../providers/course_provider.dart';
import '../providers/diary_provider.dart';
import '../providers/goal_provider.dart';
import '../providers/habit_provider.dart';
import '../providers/note_provider.dart';
import '../providers/pomodoro_provider.dart';
import '../providers/preferences_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/todo_provider.dart';
import '../services/account_local_data_cleaner.dart';
import '../services/android_widget_manager.dart';
import '../services/app_update_service.dart';
import '../services/holiday_calendar.dart';
import '../services/home_widget_service.dart';
import '../services/widget_display_mode_store.dart';
import '../services/widget_focus_projection.dart';
import '../services/widget_habit_progress.dart';
import '../services/widget_schedule_projection.dart';
import '../widgets/brand_background.dart'
    show BrandBackground, BrandRouteSurface, LocaleStatePreservingRoute;
import '../widgets/controller_dialog.dart';
import '../widgets/surface_components.dart';
import 'calendar_screen.dart';
import 'theme_picker_screen.dart';

Widget _widgetFeedback(
  ValueGetter<String> message, {
  ValueGetter<String>? actionLabel,
  VoidCallback? onAction,
}) {
  return ValueListenableBuilder<AppLocale>(
    valueListenable: I18n.localeListenable,
    builder: (context, _, _) {
      if (actionLabel == null || onAction == null) return Text(message());
      final theme = Theme.of(context);
      final cs = theme.colorScheme;
      final snackBarBackground = Color.alphaBlend(
        theme.snackBarTheme.backgroundColor ??
            (theme.useMaterial3
                ? cs.inverseSurface
                : cs.surfaceContainerHighest),
        cs.surface,
      );
      final actionForeground = appReadableForeground(
        snackBarBackground,
        theme.snackBarTheme.actionTextColor ?? cs.primary,
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message()),
          TextButton(
            key: const ValueKey('widget_style_retry'),
            style: TextButton.styleFrom(foregroundColor: actionForeground),
            onPressed: onAction,
            child: Text(actionLabel()),
          ),
        ],
      );
    },
  );
}

typedef _WidgetCategory = WidgetCategory;

extension _WidgetCategoryX on _WidgetCategory {
  String get label => WidgetUiCopy.categoryLabel(this);
}

Color _widgetReadableColor(
  Color background,
  Color preferred, {
  double minRatio = 4.8,
}) {
  final blended = Color.alphaBlend(preferred, background);
  if (appContrastRatio(background, blended) >= minRatio) {
    return blended;
  }
  final darkContrast = appContrastRatio(background, const Color(0xFF111827));
  final lightContrast = appContrastRatio(background, Colors.white);
  final target = darkContrast >= lightContrast
      ? const Color(0xFF111827)
      : Colors.white;
  for (final t in const [0.18, 0.34, 0.50, 0.66, 0.82, 1.0]) {
    final candidate = Color.lerp(blended, target, t) ?? target;
    if (appContrastRatio(background, candidate) >= minRatio) {
      return candidate;
    }
  }
  return appReadableForeground(background, preferred);
}

Color _widgetCatalogAccentColor(ColorScheme cs, bool isDark, int slot) {
  final tone = switch (slot % 4) {
    0 => isDark ? const Color(0xFF91BCFF) : const Color(0xFF245BC4),
    1 => isDark ? const Color(0xFF9BD6B5) : const Color(0xFF326C54),
    2 => isDark ? const Color(0xFFFFCD80) : const Color(0xFF935611),
    _ => isDark ? const Color(0xFFBCB3FF) : const Color(0xFF594CBB),
  };
  return Color.lerp(tone, cs.primary, 0.10)!;
}

class _WidgetCatalogItem {
  final DuoyiWidgetKind kind;
  final _WidgetCategory category;
  final IconData icon;
  final int accentSlot;
  final Widget Function(WidgetDisplayMode mode, TargetPlatform platform)
  previewBuilder;

  const _WidgetCatalogItem({
    required this.kind,
    required this.category,
    required this.icon,
    required this.accentSlot,
    required this.previewBuilder,
  });

  Color colorFor(ColorScheme cs, bool isDark) =>
      _widgetCatalogAccentColor(cs, isDark, accentSlot);

  String get title => WidgetUiCopy.catalogTitle(kind);
  String get subtitle => WidgetUiCopy.catalogSubtitle(kind);
}

final List<_WidgetCatalogItem> _widgetCatalog = [
  _WidgetCatalogItem(
    kind: DuoyiWidgetKind.todo,
    category: _WidgetCategory.productivity,
    icon: Icons.checklist_rtl_outlined,
    accentSlot: 0,
    previewBuilder: (mode, platform) =>
        WidgetPreviewCard.todo(displayMode: mode, platformOverride: platform),
  ),
  _WidgetCatalogItem(
    kind: DuoyiWidgetKind.focus,
    category: _WidgetCategory.productivity,
    icon: Icons.timer_outlined,
    accentSlot: 1,
    previewBuilder: (mode, platform) =>
        WidgetPreviewCard.focus(displayMode: mode, platformOverride: platform),
  ),
  _WidgetCatalogItem(
    kind: DuoyiWidgetKind.habit,
    category: _WidgetCategory.life,
    icon: Icons.self_improvement_outlined,
    accentSlot: 2,
    previewBuilder: (mode, platform) =>
        WidgetPreviewCard.habit(displayMode: mode, platformOverride: platform),
  ),
  _WidgetCatalogItem(
    kind: DuoyiWidgetKind.calendar,
    category: _WidgetCategory.life,
    icon: Icons.calendar_month_outlined,
    accentSlot: 3,
    previewBuilder: (mode, platform) => WidgetPreviewCard.calendar(
      displayMode: mode,
      platformOverride: platform,
    ),
  ),
  _WidgetCatalogItem(
    kind: DuoyiWidgetKind.schedule,
    category: _WidgetCategory.productivity,
    icon: Icons.event_note_outlined,
    accentSlot: 4,
    previewBuilder: (mode, platform) => WidgetPreviewCard.schedule(
      displayMode: mode,
      platformOverride: platform,
    ),
  ),
  _WidgetCatalogItem(
    kind: DuoyiWidgetKind.goal,
    category: _WidgetCategory.productivity,
    icon: Icons.flag_outlined,
    accentSlot: 5,
    previewBuilder: (mode, platform) =>
        WidgetPreviewCard.goal(displayMode: mode, platformOverride: platform),
  ),
  _WidgetCatalogItem(
    kind: DuoyiWidgetKind.course,
    category: _WidgetCategory.productivity,
    icon: Icons.school_outlined,
    accentSlot: 6,
    previewBuilder: (mode, platform) =>
        WidgetPreviewCard.course(displayMode: mode, platformOverride: platform),
  ),
  _WidgetCatalogItem(
    kind: DuoyiWidgetKind.note,
    category: _WidgetCategory.life,
    icon: Icons.edit_note_outlined,
    accentSlot: 7,
    previewBuilder: (mode, platform) =>
        WidgetPreviewCard.note(displayMode: mode, platformOverride: platform),
  ),
  _WidgetCatalogItem(
    kind: DuoyiWidgetKind.anniversary,
    category: _WidgetCategory.life,
    icon: Icons.event_available_outlined,
    accentSlot: 8,
    previewBuilder: (mode, platform) => WidgetPreviewCard.anniversary(
      displayMode: mode,
      platformOverride: platform,
    ),
  ),
  _WidgetCatalogItem(
    kind: DuoyiWidgetKind.diary,
    category: _WidgetCategory.life,
    icon: Icons.book_outlined,
    accentSlot: 9,
    previewBuilder: (mode, platform) =>
        WidgetPreviewCard.diary(displayMode: mode, platformOverride: platform),
  ),
];

class WidgetScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  const WidgetScreen({
    super.key,
    this.hostPlatform,
    this.isActive = true,
    this.activityRevision,
  });

  /// Allows embedding and fixtures to choose the host without changing globals.
  final WidgetHostPlatform? hostPlatform;
  final bool isActive;

  /// Invalidates retained actions even when the shell leaves and returns before
  /// Flutter builds an inactive frame.
  final ValueListenable<int>? activityRevision;

  @override
  State<WidgetScreen> createState() => _WidgetScreenState();
}

class _WidgetScreenState extends State<WidgetScreen>
    with WidgetsBindingObserver {
  WidgetHostPlatform get _hostPlatform =>
      widget.hostPlatform ??
      (kIsWeb
          ? WidgetHostPlatform.web
          : PlatformInfo.isIOS
          ? WidgetHostPlatform.ios
          : PlatformInfo.isAndroid
          ? WidgetHostPlatform.android
          : WidgetHostPlatform.desktop);
  WidgetDisplayMode _displayMode = WidgetDisplayMode.standard;
  AndroidWidgetPinResult? _pinSupport;
  bool _checkingPinSupport = true;
  bool _canOpenWidgetSettings = false;
  bool _refreshingData = false;
  _WidgetCategory _selectedCategory = _WidgetCategory.all;
  bool _useRealData = false;
  bool? _previewDarkOverride;
  bool _userChangedDisplayMode = false;
  int _pinSupportSeq = 0;
  int _displayModeSeq = 0;
  int _loadDisplayModeSeq = 0;
  int _refreshSeq = 0;
  bool _isUpdatingDisplayMode = false;
  bool _loadingDisplayMode = true;
  bool _displayModeLoadFailed = false;
  WidgetDisplayModeSelection? _displayModeSelection;

  bool get _displayModeSyncPending => _displayModeSelection?.pending ?? false;

  bool get _displayModeUnavailable =>
      _loadingDisplayMode ||
      _displayModeLoadFailed ||
      _isUpdatingDisplayMode ||
      (_refreshingData && _displayModeSyncPending);
  int _hostGeneration = 0;
  int _activityGeneration = 0;
  Object? _pinSupportOperation;
  final Set<DuoyiWidgetKind> _pendingPinRequests = {};
  // A request can outlive its tile when filtering or scrolling the gallery.
  final _pinRevisions = {
    for (final kind in DuoyiWidgetKind.values) kind: ValueNotifier<int>(0),
  };

  @override
  void didUpdateWidget(covariant WidgetScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.activityRevision, widget.activityRevision)) {
      oldWidget.activityRevision?.removeListener(_invalidateActivity);
      widget.activityRevision?.addListener(_invalidateActivity);
      _invalidateActivity();
    }
    if (oldWidget.isActive != widget.isActive) _invalidateActivity();
    if (oldWidget.hostPlatform == widget.hostPlatform) return;
    _hostGeneration++;
    _pinSupportSeq++;
    _pinSupportOperation = null;
    _pinSupport = null;
    _checkingPinSupport = true;
    _canOpenWidgetSettings = false;
    _loadPinSupport();
  }

  void _invalidateActivity() {
    _activityGeneration++;
  }

  bool _beginPinRequest(DuoyiWidgetKind kind) {
    if (!mounted || _displayModeUnavailable || !_pendingPinRequests.add(kind)) {
      return false;
    }
    _pinRevisions[kind]!.value++;
    return true;
  }

  void _endPinRequest(DuoyiWidgetKind kind) {
    if (_pendingPinRequests.remove(kind) && mounted) {
      _pinRevisions[kind]!.value++;
    }
  }

  @override
  void initState() {
    super.initState();
    widget.activityRevision?.addListener(_invalidateActivity);
    WidgetsBinding.instance.addObserver(this);
    I18n.localeListenable.addListener(_onLocaleChanged);
    AccountLocalDataCleaner.accountDataGenerationListenable.addListener(
      _onAccountDataChanged,
    );
    _loadDisplayMode();
    _loadPinSupport();
  }

  @override
  void dispose() {
    for (final revision in _pinRevisions.values) {
      revision.dispose();
    }
    widget.activityRevision?.removeListener(_invalidateActivity);
    I18n.localeListenable.removeListener(_onLocaleChanged);
    AccountLocalDataCleaner.accountDataGenerationListenable.removeListener(
      _onAccountDataChanged,
    );
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onLocaleChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onAccountDataChanged() {
    if (!mounted) return;
    _displayModeSeq++;
    _loadDisplayModeSeq++;
    _refreshSeq++;
    _userChangedDisplayMode = false;
    _isUpdatingDisplayMode = false;
    _loadingDisplayMode = true;
    _displayModeLoadFailed = false;
    _displayModeSelection = null;
    _refreshingData = false;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _displayMode = WidgetDisplayMode.standard;
    });
    _loadDisplayMode();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadPinSupport();
    }
  }

  Future<void> _loadDisplayMode() async {
    final accountGeneration = AccountLocalDataCleaner.accountDataGeneration;
    final readSeq = ++_loadDisplayModeSeq;
    bool isCurrent() =>
        mounted &&
        readSeq == _loadDisplayModeSeq &&
        !_userChangedDisplayMode &&
        AccountLocalDataCleaner.isCurrentAccountDataGeneration(
          accountGeneration,
        );
    try {
      final selection = await WidgetDisplayModeStore.read();
      if (!isCurrent()) return;
      setState(() {
        _displayModeSeq++;
        _displayModeSelection = selection;
        _displayMode = WidgetDisplayMode.fromId(selection.mode);
        _loadingDisplayMode = false;
        _displayModeLoadFailed = false;
      });
    } catch (_) {
      if (!isCurrent()) return;
      setState(() {
        _loadingDisplayMode = false;
        _displayModeLoadFailed = true;
      });
    }
  }

  void _retryDisplayModeLoad(_WidgetActionOrigin origin) {
    if (!mounted ||
        !_displayModeLoadFailed ||
        _loadingDisplayMode ||
        _isUpdatingDisplayMode ||
        !origin.isCurrent(context)) {
      return;
    }
    setState(() {
      _loadingDisplayMode = true;
      _displayModeLoadFailed = false;
    });
    _loadDisplayMode();
  }

  Future<void> _loadPinSupport() async {
    if (_hostPlatform != WidgetHostPlatform.android) {
      _pinSupportSeq++;
      if (!mounted) return;
      setState(() {
        _pinSupport = AndroidWidgetPinResult.unsupportedPlatform;
        _checkingPinSupport = false;
        _canOpenWidgetSettings = false;
      });
      return;
    }
    if (_pinSupportOperation != null || !mounted) return;
    final operation = Object();
    _pinSupportOperation = operation;
    final seq = ++_pinSupportSeq;
    setState(() => _checkingPinSupport = true);
    try {
      final support = await AndroidWidgetManager.checkPinSupport();
      if (!mounted ||
          seq != _pinSupportSeq ||
          _hostPlatform != WidgetHostPlatform.android) {
        return;
      }
      final canOpenSettings =
          await AndroidWidgetManager.canOpenWidgetSettings();
      if (!mounted ||
          seq != _pinSupportSeq ||
          _hostPlatform != WidgetHostPlatform.android) {
        return;
      }
      setState(() {
        _pinSupport = support;
        _checkingPinSupport = false;
        _canOpenWidgetSettings = canOpenSettings;
      });
    } finally {
      if (identical(_pinSupportOperation, operation)) {
        _pinSupportOperation = null;
      }
    }
  }

  Future<bool> _deliverDisplayMode(
    WidgetDisplayModeSelection selection, {
    required int homeWidgetAccountGeneration,
    required int preferenceGeneration,
    required bool Function() isCurrent,
  }) async {
    if (!isCurrent()) return false;
    final synced = await HomeWidgetService.setDisplayMode(
      selection.mode,
      expectedAccountGeneration: homeWidgetAccountGeneration,
      expectedPreferenceGeneration: preferenceGeneration,
    );
    if (!synced || !isCurrent()) return false;
    return WidgetDisplayModeStore.acknowledge(selection, isCurrent: isCurrent);
  }

  Future<void> _setDisplayMode(
    WidgetDisplayMode mode,
    _WidgetActionOrigin origin, {
    WidgetDisplayModeSelection? retryIntent,
  }) async {
    if (!mounted ||
        _isUpdatingDisplayMode ||
        _refreshingData ||
        !origin.isCurrent(context) ||
        (retryIntent != null &&
            (!_displayModeSyncPending ||
                _displayModeSelection?.intentId != retryIntent.intentId))) {
      return;
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    // Capture ownership before queueing, including work from another page.
    final homeGeneration = HomeWidgetService.accountGeneration;
    final preferenceGeneration = AccountPreferenceWrites.generation;
    final accountGeneration = AccountLocalDataCleaner.accountDataGeneration;
    final seq = ++_displayModeSeq;
    bool isCurrent() =>
        mounted &&
        seq == _displayModeSeq &&
        origin.isAccountCurrent(context) &&
        homeGeneration == HomeWidgetService.accountGeneration &&
        preferenceGeneration == AccountPreferenceWrites.generation &&
        AccountLocalDataCleaner.isCurrentAccountDataGeneration(
          accountGeneration,
        );
    _userChangedDisplayMode = true;
    setState(() {
      _displayMode = mode;
      _loadingDisplayMode = false;
      _displayModeLoadFailed = false;
      _isUpdatingDisplayMode = true;
    });

    void showFailure(WidgetDisplayModeSelection? intent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: _widgetFeedback(
            () => WidgetUiCopy.styleSyncFailed,
            actionLabel: () => WidgetUiCopy.actionRetry,
            onAction: () {
              if (!isCurrent() || !origin.isCurrent(context)) return;
              _setDisplayMode(mode, origin, retryIntent: intent);
            },
          ),
        ),
      );
    }

    await WidgetDisplayModeStore.runOperation(() async {
      WidgetDisplayModeSelection? committed;
      try {
        if (!mounted || !isCurrent()) return;
        if (retryIntent == null) {
          committed = await WidgetDisplayModeStore.save(
            mode.id,
            isCurrent: isCurrent,
          );
        } else {
          final saved = await WidgetDisplayModeStore.read();
          if (!mounted || !isCurrent()) return;
          if (!saved.pending ||
              saved.intentId != retryIntent.intentId ||
              saved.mode != retryIntent.mode) {
            setState(() {
              _displayModeSelection = saved;
              _displayMode = WidgetDisplayMode.fromId(saved.mode);
            });
            return;
          }
          committed = saved;
        }
        if (!isCurrent()) return;
        if (committed == null) throw const AccountPreferenceWriteCanceled();
        final selection = committed;
        setState(() => _displayModeSelection = selection);
        final synced = await _deliverDisplayMode(
          selection,
          homeWidgetAccountGeneration: homeGeneration,
          preferenceGeneration: preferenceGeneration,
          isCurrent: isCurrent,
        );
        if (!mounted || !isCurrent()) return;
        // Re-read the durable record, including an acknowledgement that failed
        // after native delivery or a competing update with a newer identity.
        final saved = await WidgetDisplayModeStore.read();
        if (!mounted || !isCurrent()) return;
        setState(() {
          _displayModeSelection = saved;
          _displayMode = WidgetDisplayMode.fromId(saved.mode);
        });
        if (!mounted || !origin.isCurrent(context)) return;
        if (synced) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: _widgetFeedback(
                () => WidgetUiCopy.hostStyleSyncSuccess(
                  mode.label,
                  _hostPlatform,
                ),
              ),
            ),
          );
        } else {
          showFailure(selection);
        }
      } catch (_) {
        if (!mounted || !isCurrent()) return;
        try {
          final saved = await WidgetDisplayModeStore.read();
          if (!mounted || !isCurrent()) return;
          setState(() {
            _displayModeSelection = saved;
            _displayMode = WidgetDisplayMode.fromId(saved.mode);
            _userChangedDisplayMode = false;
          });
        } catch (_) {
          if (!mounted || !isCurrent()) return;
          setState(() {
            _displayModeSelection = null;
            _displayModeLoadFailed = true;
            _userChangedDisplayMode = false;
          });
        }
        if (mounted && isCurrent() && origin.isCurrent(context)) {
          showFailure(committed);
        }
      } finally {
        if (mounted && seq == _displayModeSeq) {
          setState(() => _isUpdatingDisplayMode = false);
        }
      }
    });
  }

  Future<void> _openWidgetSettings(_WidgetActionOrigin origin) async {
    if (!mounted ||
        _hostPlatform != WidgetHostPlatform.android ||
        !origin.isCurrent(context)) {
      return;
    }
    final opened = await AndroidWidgetManager.openWidgetSettings();
    if (!mounted || !origin.isCurrent(context)) return;
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: _widgetFeedback(() => WidgetUiCopy.cannotOpenSettings),
        ),
      );
    }
  }

  void _setPinSupport(AndroidWidgetPinResult support) {
    _pinSupportSeq++;
    if (!mounted || (!_checkingPinSupport && _pinSupport == support)) return;
    setState(() {
      _pinSupport = support;
      _checkingPinSupport = false;
    });
  }

  Future<void> _refreshWidgetData(_WidgetActionOrigin origin) async {
    if (_refreshingData ||
        _displayModeUnavailable ||
        !origin.isCurrent(context)) {
      return;
    }
    final accountGeneration = AccountLocalDataCleaner.accountDataGeneration;
    final preferenceGeneration = AccountPreferenceWrites.generation;
    final homeGeneration = HomeWidgetService.accountGeneration;
    final seq = ++_refreshSeq;
    var styleSeq = _displayModeSeq;
    bool isCurrent() =>
        mounted &&
        seq == _refreshSeq &&
        styleSeq == _displayModeSeq &&
        origin.isCurrent(context) &&
        preferenceGeneration == AccountPreferenceWrites.generation &&
        homeGeneration == HomeWidgetService.accountGeneration &&
        AccountLocalDataCleaner.isCurrentAccountDataGeneration(
          accountGeneration,
        );
    var hadPendingRecovery = _displayModeSyncPending;
    setState(() {
      _refreshingData = true;
      // Invalidate unsent pin preflight before the first recovery await.
      if (_displayModeSyncPending) styleSeq = ++_displayModeSeq;
    });
    try {
      final styleSynced = await WidgetDisplayModeStore.runOperation(() async {
        if (!isCurrent()) return false;
        final saved = await WidgetDisplayModeStore.read();
        if (!isCurrent()) return false;
        if (saved.pending) hadPendingRecovery = true;
        setState(() {
          _displayModeSelection = saved;
          final mode = WidgetDisplayMode.fromId(saved.mode);
          if (saved.pending || mode != _displayMode) {
            styleSeq = ++_displayModeSeq;
          }
          _displayMode = mode;
        });
        // A page load or ordinary data refresh never reapplies an already
        // acknowledged/legacy mode, preserving per-instance pin choices.
        if (!saved.pending) return true;
        setState(() => _isUpdatingDisplayMode = true);
        final synced = await _deliverDisplayMode(
          saved,
          homeWidgetAccountGeneration: homeGeneration,
          preferenceGeneration: preferenceGeneration,
          isCurrent: isCurrent,
        );
        if (!isCurrent()) return false;
        final confirmed = await WidgetDisplayModeStore.read();
        if (!isCurrent()) return false;
        setState(() => _displayModeSelection = confirmed);
        return synced;
      });
      if (!mounted || !isCurrent()) return;
      final success =
          styleSynced && await HomeWidgetService.refreshDashboardData();
      if (!mounted || !isCurrent()) return;
      final messenger = ScaffoldMessenger.of(context);
      if (hadPendingRecovery && success) {
        messenger.removeCurrentSnackBar();
      }
      messenger.showSnackBar(
        SnackBar(
          content: _widgetFeedback(
            () => success
                ? WidgetUiCopy.refreshSuccess
                : WidgetUiCopy.refreshFailed,
          ),
        ),
      );
    } catch (_) {
      if (!mounted || !isCurrent()) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: _widgetFeedback(() => WidgetUiCopy.refreshFailed)),
      );
    } finally {
      if (mounted && seq == _refreshSeq) {
        setState(() {
          _refreshingData = false;
          _isUpdatingDisplayMode = false;
        });
      }
    }
  }

  Widget _buildPreviewToolbar(BuildContext context) {
    final effectiveDark = _WidgetPreviewScope.of(context).resolvedTheme.dark;
    return _WidgetPreviewToolbar(
      useRealData: _useRealData,
      previewDark: effectiveDark,
      onDataSourceChanged: (realData) {
        if (_useRealData == realData) return;
        setState(() => _useRealData = realData);
      },
      onDarkPreviewChanged: (dark) {
        if (effectiveDark == dark && _previewDarkOverride != null) return;
        setState(() => _previewDarkOverride = dark);
      },
      onOpenThemeStudio: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const BrandRouteSurface(child: ThemePickerScreen()),
          ),
        );
      },
    );
  }

  Widget _buildCatalogCard(
    _WidgetCatalogItem item,
    ColorScheme screenCs,
    bool isDark,
  ) {
    final isNarrow = MediaQuery.sizeOf(context).width < 350;
    final accent = item.colorFor(screenCs, isDark);
    return RepaintBoundary(
      child: AppSurfaceCard(
        key: ValueKey('widget_gallery_${item.kind.name}'),
        borderRadius: BorderRadius.circular(
          appSurfaceStyleOf(context)?.cardRadius ?? DesignTokens.radiusCard,
        ),
        padding: EdgeInsets.all(isNarrow ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _WidgetCatalogTile(
              icon: item.icon,
              title: item.title,
              subtitle: item.subtitle,
              color: accent,
            ),
            const SizedBox(height: DesignTokens.spaceMd),
            _WidgetShowcaseStage(
              accent: accent,
              child: item.previewBuilder(
                _displayMode,
                _hostPlatform == WidgetHostPlatform.android
                    ? TargetPlatform.android
                    : TargetPlatform.iOS,
              ),
            ),
            const SizedBox(height: DesignTokens.spaceMd),
            ListenableBuilder(
              listenable: _pinRevisions[item.kind]!,
              builder: (context, _) => _AddWidgetButton(
                hostPlatform: _hostPlatform,
                isActive: widget.isActive,
                hostGeneration: _hostGeneration,
                activityGeneration: () => _activityGeneration,
                key: ValueKey(item.kind),
                requesting: _pendingPinRequests.contains(item.kind),
                beginRequest: () => _beginPinRequest(item.kind),
                endRequest: () => _endPinRequest(item.kind),
                pinSupport: _pinSupport,
                checkingPinSupport: _checkingPinSupport,
                kind: item.kind,
                displayMode: _displayMode,
                styleStatusLabel: _loadingDisplayMode
                    ? WidgetUiCopy.loadingStyle
                    : _displayModeLoadFailed
                    ? WidgetUiCopy.styleLoadFailed
                    : (_isUpdatingDisplayMode ||
                          (_refreshingData && _displayModeSyncPending))
                    ? WidgetUiCopy.updatingStyle
                    : null,
                styleRevision: _displayModeSeq,
                currentStyleRevision: () => _displayModeSeq,
                canOpenWidgetSettings: _canOpenWidgetSettings,
                onPinSupportChanged: _setPinSupport,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final retryIntent = _displayModeSelection;
    final hostGeneration = _hostGeneration;
    final activityGeneration = _activityGeneration;
    final wasActive = widget.isActive;
    final settingsOrigin = _WidgetActionOrigin.capture(
      context,
      isCallerAvailable: () =>
          mounted &&
          wasActive &&
          widget.isActive &&
          _activityGeneration == activityGeneration &&
          _hostGeneration == hostGeneration,
    );
    final routeBackground = Theme.of(context).scaffoldBackgroundColor;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenCs = Theme.of(context).colorScheme;
    final hPad = MediaQuery.sizeOf(context).width < 350 ? 12.0 : 16.0;
    final compact = MediaQuery.sizeOf(context).shortestSide < 350;
    final panelGap = compact ? 12.0 : 14.0;
    final catalogGap = compact ? 16.0 : 18.0;
    final filteredCatalog = _selectedCategory == _WidgetCategory.all
        ? _widgetCatalog
        : _widgetCatalog
              .where((item) => item.category == _selectedCategory)
              .toList();

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : routeBackground,
      appBar: AppBar(
        title: Text(WidgetUiCopy.screenTitle),
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        backgroundColor: routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
        actions: [
          if (_hostPlatform == WidgetHostPlatform.android ||
              _hostPlatform == WidgetHostPlatform.ios)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: WidgetUiCopy.refreshTooltip,
              onPressed: _refreshingData || _displayModeUnavailable
                  ? null
                  : () => _refreshWidgetData(settingsOrigin),
            ),
        ],
      ),
      body: _WidgetPreviewScope.resolve(
        context,
        darkOverride: _previewDarkOverride,
        useRealData: _useRealData,
        child: _WidgetGalleryFrame(
          child: AppSecondaryControlTheme(
            child: WebTarget.isDesktopWebBuild
                ? const _DesktopWebWidgetFallback()
                : ListView.builder(
                    addRepaintBoundaries: false,
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      12,
                      hPad,
                      40 + MediaQuery.paddingOf(context).bottom,
                    ),
                    itemCount: 7 + filteredCatalog.length * 2,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return _WidgetDisplayModePanel(
                          hostPlatform: _hostPlatform,
                          value: _displayMode,
                          enabled: !_isUpdatingDisplayMode && !_refreshingData,
                          loading: _loadingDisplayMode,
                          loadFailed: _displayModeLoadFailed,
                          onReload: () => _retryDisplayModeLoad(settingsOrigin),
                          syncPending: _displayModeSyncPending,
                          syncing: _isUpdatingDisplayMode || _refreshingData,
                          onRetrySync: retryIntent == null
                              ? null
                              : () => _setDisplayMode(
                                  _displayMode,
                                  settingsOrigin,
                                  retryIntent: retryIntent,
                                ),
                          onChanged: _isUpdatingDisplayMode || _refreshingData
                              ? null
                              : (mode) => _setDisplayMode(mode, settingsOrigin),
                        );
                      }
                      if (index == 1) return SizedBox(height: panelGap);
                      if (index == 2) {
                        return _WidgetPinSupportBanner(
                          hostPlatform: _hostPlatform,
                          result: _pinSupport,
                          checking: _checkingPinSupport,
                          canOpenSettings: _canOpenWidgetSettings,
                          onRefresh: () {
                            if (settingsOrigin.isCurrent(context)) {
                              _loadPinSupport();
                            }
                          },
                          onOpenSettings: () =>
                              _openWidgetSettings(settingsOrigin),
                        );
                      }
                      if (index == 3) return SizedBox(height: panelGap);
                      if (index == 4) {
                        return _WidgetCategoryFilter(
                          selected: _selectedCategory,
                          onSelected: (category) {
                            setState(() => _selectedCategory = category);
                          },
                        );
                      }
                      if (filteredCatalog.isEmpty) {
                        if (index == 5) return SizedBox(height: panelGap);
                        return _buildPreviewToolbar(context);
                      }
                      if (index == 5) return SizedBox(height: catalogGap);
                      if (index == 6) {
                        return _buildCatalogCard(
                          filteredCatalog.first,
                          screenCs,
                          isDark,
                        );
                      }
                      if (index == 7) return SizedBox(height: panelGap);
                      if (index == 8) {
                        return _buildPreviewToolbar(context);
                      }
                      final catalogIndex = (index - 9) ~/ 2 + 1;
                      if ((index - 9).isEven) {
                        return SizedBox(
                          height: catalogIndex == 1 ? panelGap : catalogGap,
                        );
                      }
                      return _buildCatalogCard(
                        filteredCatalog[catalogIndex],
                        screenCs,
                        isDark,
                      );
                    },
                  ),
          ),
        ),
      ),
    );

    if (!isLiquidGlass) {
      return scaffold;
    }

    final hasBrandSurface =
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

class _WidgetGalleryFrame extends StatelessWidget {
  const _WidgetGalleryFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: child,
    ),
  );
}

class _WidgetShowcaseStage extends StatelessWidget {
  const _WidgetShowcaseStage({required this.accent, required this.child});

  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isNarrow = MediaQuery.sizeOf(context).width < 350;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final base = theme.colorScheme.surface;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(
          appSurfaceStyleOf(context)?.smallTileRadius ??
              DesignTokens.radiusControl,
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              accent.withValues(alpha: dark ? 0.08 : 0.05),
              base,
            ),
            Color.alphaBlend(
              accent.withValues(alpha: dark ? 0.15 : 0.10),
              base,
            ),
          ],
        ),
      ),
      child: Padding(
        // Keep the preview width and its aspect-ratio sizing unchanged.
        padding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 12 : 16,
          vertical: isNarrow ? 10 : 12,
        ),
        child: child,
      ),
    );
  }
}

// Text applies this system accessibility preference at render time too.
TextStyle _widgetMeasurementStyle(BuildContext context, TextStyle style) {
  final inherited = DefaultTextStyle.of(context).style.merge(style);
  return inherited.copyWith(
    fontWeight: MediaQuery.boldTextOf(context)
        ? FontWeight.bold
        : inherited.fontWeight,
    height: MediaQuery.maybeLineHeightScaleFactorOverrideOf(context),
    letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
    wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
  );
}

Axis _widgetSegmentDirection(
  BuildContext context,
  BoxConstraints constraints,
  Iterable<String> labels,
) {
  var widest = 0.0;
  final textStyle = _widgetMeasurementStyle(
    context,
    appSecondaryControlTextStyle(context),
  );
  for (final label in labels) {
    final size = _measureWidgetText(context, label, textStyle);
    if (size.width > widest) widest = size.width;
  }
  // Flutter gives every horizontal segment the same width. Measuring the
  // longest label also protects languages with uneven label lengths.
  final requiredWidth = (widest + 36) * labels.length;
  return constraints.maxWidth < requiredWidth ? Axis.vertical : Axis.horizontal;
}

class _DesktopWebWidgetFallback extends StatelessWidget {
  const _DesktopWebWidgetFallback();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = _widgetCatalogAccentColor(cs, isDark, 3);
    return ListView(
      key: const ValueKey('desktop_web_widget_fallback'),
      padding: EdgeInsets.fromLTRB(
        12,
        8,
        12,
        36 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        AppSectionHeader(
          title: WidgetUiCopy.desktopWebTitle,
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
        ),
        const SizedBox(height: 12),
        AppSurfaceCard(
          padding: const EdgeInsets.all(DesignTokens.spaceMd),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _WidgetCatalogTile(
                icon: Icons.calendar_month_outlined,
                title: WidgetUiCopy.catalogTitle(DuoyiWidgetKind.calendar),
                color: accent,
              ),
              const SizedBox(height: 12),
              _WidgetShowcaseStage(
                accent: accent,
                child: const WidgetPreviewCard.calendar(
                  displayMode: WidgetDisplayMode.detailed,
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CalendarScreen()),
                  ),
                  style: appSecondaryFilledButtonStyle(context).copyWith(
                    minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
                    visualDensity: VisualDensity.standard,
                  ),
                  icon: const Icon(Icons.calendar_month_outlined, size: 18),
                  label: Text(WidgetUiCopy.desktopWebOpenCalendar),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WidgetCategoryFilter extends StatelessWidget {
  final _WidgetCategory selected;
  final ValueChanged<_WidgetCategory> onSelected;

  const _WidgetCategoryFilter({
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final direction = _widgetSegmentDirection(
          context,
          constraints,
          _WidgetCategory.values.map((category) => category.label),
        );
        const segmentPadding = EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 4,
        );
        final segmentMinWidth =
            direction == Axis.vertical &&
                constraints.maxWidth > segmentPadding.horizontal
            ? constraints.maxWidth - segmentPadding.horizontal
            : 0.0;
        final segmented = SegmentedButton<_WidgetCategory>(
          direction: direction,
          style: ButtonStyle(
            textStyle: WidgetStatePropertyAll(
              appSecondaryControlTextStyle(context),
            ),
            visualDensity: VisualDensity(vertical: 1),
            shape: WidgetStatePropertyAll<OutlinedBorder>(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.all(
                  Radius.circular(
                    appSurfaceStyleOf(context)?.smallTileRadius ?? 10,
                  ),
                ),
              ),
            ),
            padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
              segmentPadding,
            ),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          segments: [
            for (final cat in _WidgetCategory.values)
              ButtonSegment<_WidgetCategory>(
                value: cat,
                label: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: segmentMinWidth,
                    minHeight: 44,
                  ),
                  child: Center(
                    child: Text(
                      cat.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
          ],
          selected: {selected},
          showSelectedIcon: false,
          onSelectionChanged: (next) => onSelected(next.single),
        );
        return SizedBox(width: double.infinity, child: segmented);
      },
    );
  }
}

class _WidgetPreviewToolbar extends StatelessWidget {
  final bool useRealData;
  final bool previewDark;
  final ValueChanged<bool> onDataSourceChanged;
  final ValueChanged<bool> onDarkPreviewChanged;
  final VoidCallback onOpenThemeStudio;

  const _WidgetPreviewToolbar({
    required this.useRealData,
    required this.previewDark,
    required this.onDataSourceChanged,
    required this.onDarkPreviewChanged,
    required this.onOpenThemeStudio,
  });

  @override
  Widget build(BuildContext context) {
    final locale = I18n.current;
    final sampleLabel = switch (locale) {
      AppLocale.zh => '示例预览',
      AppLocale.en => 'Sample',
    };
    final realLabel = switch (locale) {
      AppLocale.zh => '实时数据',
      AppLocale.en => 'Live Data',
    };
    final lightLabel = switch (locale) {
      AppLocale.zh => '浅色',
      AppLocale.en => 'Light',
    };
    final darkLabel = switch (locale) {
      AppLocale.zh => '深色',
      AppLocale.en => 'Dark',
    };
    final studioLabel = switch (locale) {
      AppLocale.zh => '外观配色',
      AppLocale.en => 'Appearance',
    };
    return AppSurfaceCard(
      key: const ValueKey('widget_preview_toolbar'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _WidgetPreviewSegmentToggle(
            key: const ValueKey('widget_preview_data_toggle'),
            firstLabel: sampleLabel,
            secondLabel: realLabel,
            secondSelected: useRealData,
            onChanged: onDataSourceChanged,
          ),
          _WidgetPreviewSegmentToggle(
            key: const ValueKey('widget_preview_dark_toggle'),
            firstLabel: lightLabel,
            secondLabel: darkLabel,
            secondSelected: previewDark,
            onChanged: onDarkPreviewChanged,
          ),
          FilledButton.icon(
            key: const ValueKey('widget_open_theme_studio'),
            onPressed: onOpenThemeStudio,
            style: appSecondaryFilledButtonStyle(context).copyWith(
              minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
              visualDensity: VisualDensity.standard,
            ),
            icon: const Icon(Icons.palette_outlined, size: 17),
            label: Text(studioLabel),
          ),
        ],
      ),
    );
  }
}

class _WidgetPreviewSegmentToggle extends StatelessWidget {
  final String firstLabel;
  final String secondLabel;
  final bool secondSelected;
  final ValueChanged<bool> onChanged;

  const _WidgetPreviewSegmentToggle({
    super.key,
    required this.firstLabel,
    required this.secondLabel,
    required this.secondSelected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final radius = surfaceStyle?.smallTileRadius ?? 10.0;
    final containerBg = isDark
        ? Color.alphaBlend(
            Colors.white.withValues(alpha: 0.04),
            cs.surface,
          )
        : Color.alphaBlend(
            cs.surfaceContainerHighest.withValues(alpha: 0.34),
            cs.surface,
          );
    return Material(
      type: MaterialType.transparency,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: containerBg,
          borderRadius: BorderRadius.circular(radius),
          border: appControlBorder(context),
        ),
        child: Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _SegmentChip(
              label: firstLabel,
              selected: !secondSelected,
              radius: radius - 2,
              onTap: () => onChanged(false),
            ),
            _SegmentChip(
              label: secondLabel,
              selected: secondSelected,
              radius: radius - 2,
              onTap: () => onChanged(true),
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentChip extends StatelessWidget {
  final String label;
  final bool selected;
  final double radius;
  final VoidCallback onTap;

  const _SegmentChip({
    required this.label,
    required this.selected,
    required this.radius,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardBase = Color.alphaBlend(
      surfaceStyle?.cardFillColor ?? cs.surface,
      surfaceStyle == AppSurfaceStyle.liquidGlass && !isDark
          ? const Color(0xFFDFEAF7)
          : theme.scaffoldBackgroundColor,
    );
    final fill = selected
        ? Color.alphaBlend(
            cs.primary.withValues(alpha: isDark ? 0.18 : 0.11),
            cs.surface,
          )
        : Colors.transparent;
    final effectiveFill = Color.alphaBlend(fill, cardBase);
    final foreground = selected
        ? _widgetReadableColor(effectiveFill, cs.onSurface, minRatio: 4.8)
        : _widgetReadableColor(
            effectiveFill,
            cs.onSurface.withValues(alpha: 0.72),
            minRatio: 4.8,
          );
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(radius),
            border: selected
                ? appControlBorder(context, selected: true)
                : null,
          ),
          child: Align(
            alignment: Alignment.center,
            widthFactor: 1.0,
            heightFactor: 1.0,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: foreground,
                fontWeight: selected
                    ? DesignTokens.fontWeightMedium
                    : DesignTokens.fontWeightRegular,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WidgetPinSupportBanner extends StatelessWidget {
  final WidgetHostPlatform hostPlatform;
  final AndroidWidgetPinResult? result;
  final bool checking;
  final bool canOpenSettings;
  final VoidCallback onRefresh;
  final VoidCallback onOpenSettings;

  const _WidgetPinSupportBanner({
    required this.hostPlatform,
    required this.result,
    required this.checking,
    required this.canOpenSettings,
    required this.onRefresh,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final support = result;
    final manualHost = hostPlatform != WidgetHostPlatform.android;
    final supported = support == AndroidWidgetPinResult.requested;
    final blocked =
        support == AndroidWidgetPinResult.unsupportedLauncher ||
        support == AndroidWidgetPinResult.unsupportedPlatform ||
        support == AndroidWidgetPinResult.unavailable;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final color = manualHost
        ? cs.primary
        : checking
        ? cs.secondary
        : supported
        ? cs.primary
        : blocked
        ? cs.error
        : cs.secondary;
    final title = manualHost
        ? WidgetUiCopy.hostSupportTitle(hostPlatform)
        : checking
        ? WidgetUiCopy.pinSupportCheckingTitle
        : supported
        ? WidgetUiCopy.pinSupportSupportedTitle
        : WidgetUiCopy.pinSupportResultTitle(support);
    final message = manualHost
        ? WidgetUiCopy.hostSupportMessage(hostPlatform)
        : checking
        ? WidgetUiCopy.pinSupportCheckingMessage
        : supported
        ? WidgetUiCopy.pinSupportSupportedMessage
        : WidgetUiCopy.pinSupportResultMessage(support);
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final iconRadius = surfaceStyle?.smallTileRadius ?? 10.0;
    final worstBase = isLiquidGlass && !isDark
        ? const Color(0xFFDFEAF7)
        : theme.scaffoldBackgroundColor;
    final cardBase = Color.alphaBlend(
      surfaceStyle?.cardFillColor ?? cs.surface,
      worstBase,
    );
    final tintAlpha = isDark ? 0.12 : 0.055;
    final bannerBackground = Color.alphaBlend(
      color.withValues(alpha: tintAlpha),
      cardBase,
    );
    final iconBg = Color.alphaBlend(
      color.withValues(alpha: isDark ? 0.18 : 0.10),
      bannerBackground,
    );
    final iconForeground = _widgetReadableColor(iconBg, color, minRatio: 4.8);
    final titleForeground = _widgetReadableColor(
      bannerBackground,
      cs.onSurface,
      minRatio: 5.0,
    );
    final messageForeground = _widgetReadableColor(
      bannerBackground,
      cs.onSurface.withValues(alpha: 0.74),
      minRatio: 4.8,
    );
    final actionForeground = _widgetReadableColor(
      bannerBackground,
      cs.primary,
      minRatio: 4.8,
    );
    return AppSurfaceCard(
      padding: const EdgeInsets.all(12),
      color: color.withValues(alpha: tintAlpha),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 600;
          final headerAndBody = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.18 : 0.10),
                  borderRadius: BorderRadius.circular(iconRadius),
                  border: appControlBorder(
                    context,
                    color: color.withValues(alpha: isDark ? 0.24 : 0.16),
                  ),
                ),
                child: Icon(
                  supported ? Icons.check_circle_outline : Icons.info_outline,
                  size: 18,
                  color: iconForeground,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: titleForeground,
                        fontWeight: DesignTokens.fontWeightMedium,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      message,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: messageForeground,
                        fontWeight: DesignTokens.fontWeightRegular,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final actions = Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.end,
            children: [
              if (!manualHost && canOpenSettings)
                TextButton.icon(
                  onPressed: checking ? null : onOpenSettings,
                  icon: const Icon(Icons.settings_outlined, size: 16),
                  label: Text(WidgetUiCopy.actionAppSettings),
                  style: TextButton.styleFrom(
                    foregroundColor: actionForeground,
                    iconColor: actionForeground,
                    visualDensity: VisualDensity.standard,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    minimumSize: const Size(44, 44),
                    textStyle: appSecondaryControlTextStyle(context),
                  ),
                ),
              if (!manualHost)
                TextButton.icon(
                  onPressed: checking ? null : onRefresh,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: Text(WidgetUiCopy.actionRecheck),
                  style: TextButton.styleFrom(
                    foregroundColor: actionForeground,
                    iconColor: actionForeground,
                    visualDensity: VisualDensity.standard,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    minimumSize: const Size(44, 44),
                    textStyle: appSecondaryControlTextStyle(context),
                  ),
                ),
            ],
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                headerAndBody,
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: actions),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: headerAndBody),
              const SizedBox(width: 8),
              actions,
            ],
          );
        },
      ),
    );
  }
}

enum WidgetDisplayMode {
  compact('compact', '2x2', 1.0, 320),
  standard('standard', '3x2', 1.5, 480),
  detailed('detailed', '4x3', 4 / 3, 640);

  final String id;
  final String previewCellLabel;
  final double previewAspectRatio;
  final double previewMaxWidth;

  const WidgetDisplayMode(
    this.id,
    this.previewCellLabel,
    this.previewAspectRatio,
    this.previewMaxWidth,
  );

  static WidgetDisplayMode fromId(String? id) {
    return WidgetDisplayMode.values.firstWhere(
      (mode) => mode.id == id,
      orElse: () => WidgetDisplayMode.standard,
    );
  }

  AndroidWidgetStyle get androidStyle {
    return AndroidWidgetStyle.fromId(id);
  }

  String get launcherRequestLabel => previewCellLabel.replaceAll('x', '×');

  String get label => WidgetUiCopy.displayModeLabel(id);
  String get description => WidgetUiCopy.displayModeDescription(id);

  double aspectRatio({bool isAndroid = false}) {
    if (this == WidgetDisplayMode.standard && isAndroid) {
      return 18 / 11;
    }
    return previewAspectRatio;
  }
}

class _WidgetDisplayModePanel extends StatelessWidget {
  final WidgetHostPlatform hostPlatform;
  final WidgetDisplayMode value;
  final bool enabled;
  final bool loading;
  final bool loadFailed;
  final VoidCallback onReload;
  final bool syncPending;
  final bool syncing;
  final VoidCallback? onRetrySync;
  final ValueChanged<WidgetDisplayMode>? onChanged;

  const _WidgetDisplayModePanel({
    required this.hostPlatform,
    required this.value,
    this.enabled = true,
    required this.loading,
    required this.loadFailed,
    required this.onReload,
    required this.syncPending,
    required this.syncing,
    required this.onRetrySync,
    required this.onChanged,
  });

  String _label(WidgetDisplayMode mode) =>
      hostPlatform == WidgetHostPlatform.android
      ? '${mode.label} ${mode.launcherRequestLabel}'
      : mode.label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isPriorityTheme = surfaceStyle != null;
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final cardFill = surfaceStyle?.cardFillColor ?? cs.surface;
    final cardBackground = Color.alphaBlend(
      cardFill,
      isLiquidGlass && !isDark
          ? const Color(0xFFDFEAF7)
          : theme.scaffoldBackgroundColor,
    );
    final retryButtonStyle = TextButton.styleFrom(
      foregroundColor: isPriorityTheme
          ? _widgetReadableColor(cardBackground, cs.onSurface, minRatio: 5.0)
          : _widgetReadableColor(cardBackground, cs.primary, minRatio: 4.8),
      minimumSize: const Size(44, 44),
      visualDensity: VisualDensity.standard,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final errorColor = _widgetReadableColor(
      cardBackground,
      cs.error,
      minRatio: 4.8,
    );
    final descColor = _widgetReadableColor(
      cardBackground,
      cs.onSurface.withValues(alpha: 0.74),
      minRatio: 4.8,
    );
    final hairline = appControlBorderSide(context);
    final iconBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.16 : 0.10),
      cardBackground,
    );
    final iconFg = _widgetReadableColor(iconBg, cs.primary, minRatio: 4.8);
    return AppSurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(
                    surfaceStyle?.smallTileRadius ?? DesignTokens.radiusControl,
                  ),
                  border: appControlBorder(
                    context,
                    color: cs.primary.withValues(alpha: isDark ? 0.24 : 0.16),
                  ),
                ),
                child: Icon(Icons.tune, size: 16, color: iconFg),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  WidgetUiCopy.stylePanelTitle,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: DesignTokens.fontWeightSemibold,
                    color: _widgetReadableColor(
                      cardBackground,
                      cs.onSurface,
                      minRatio: 5.0,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final direction = _widgetSegmentDirection(
                context,
                constraints,
                WidgetDisplayMode.values.map(_label),
              );
              const segmentPadding = EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 4,
              );
              final segmentMinWidth =
                  direction == Axis.vertical &&
                      constraints.maxWidth > segmentPadding.horizontal
                  ? constraints.maxWidth - segmentPadding.horizontal
                  : 0.0;
              final segmented = SegmentedButton<WidgetDisplayMode>(
                direction: direction,
                style: ButtonStyle(
                  textStyle: WidgetStatePropertyAll(
                    appSecondaryControlTextStyle(context),
                  ),
                  visualDensity: VisualDensity(vertical: 1),
                  shape: WidgetStatePropertyAll<OutlinedBorder>(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(
                        Radius.circular(
                          appSurfaceStyleOf(context)?.smallTileRadius ?? 10,
                        ),
                      ),
                    ),
                  ),
                  padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
                    segmentPadding,
                  ),
                  tapTargetSize: MaterialTapTargetSize.padded,
                ),
                segments: [
                  for (final mode in WidgetDisplayMode.values)
                    ButtonSegment(
                      value: mode,
                      label: ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: segmentMinWidth,
                          minHeight: 44,
                        ),
                        child: Center(
                          child: Text(
                            _label(mode),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                ],
                selected: {value},
                showSelectedIcon: false,
                onSelectionChanged: enabled && onChanged != null
                    ? (next) => onChanged!(next.single)
                    : null,
              );
              return SizedBox(width: double.infinity, child: segmented);
            },
          ),
          const SizedBox(height: 8),
          Text(
            WidgetUiCopy.hostStyleDescription(value.id, hostPlatform),
            style: TextStyle(
              fontSize: 12,
              fontWeight: DesignTokens.fontWeightRegular,
              color: descColor,
            ),
          ),
          if (syncPending && !loading && !loadFailed) ...[
            Divider(
              height: 16,
              thickness: hairline.width,
              color: hairline.color,
            ),
            Semantics(
              liveRegion: true,
              child: Text(
                syncing
                    ? WidgetUiCopy.updatingStyle
                    : WidgetUiCopy.styleSyncPending,
                key: const ValueKey('widget_style_sync_pending'),
                style: TextStyle(fontSize: 12, color: descColor),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                key: const ValueKey('widget_style_sync_retry'),
                onPressed: syncing ? null : onRetrySync,
                style: retryButtonStyle,
                icon: const Icon(Icons.refresh, size: 16),
                label: Text(WidgetUiCopy.actionRetry),
              ),
            ),
          ],
          if (loading || loadFailed) ...[
            Divider(
              height: 16,
              thickness: hairline.width,
              color: hairline.color,
            ),
            Semantics(
              liveRegion: true,
              child: Text(
                loading
                    ? WidgetUiCopy.loadingStyle
                    : WidgetUiCopy.styleLoadFailed,
                style: TextStyle(
                  fontSize: 12,
                  color: loadFailed ? errorColor : descColor,
                ),
              ),
            ),
            if (loadFailed)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  key: const ValueKey('widget_style_load_retry'),
                  onPressed: onReload,
                  style: retryButtonStyle,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: Text(WidgetUiCopy.actionRetry),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Keeps widget operations and feedback attached to their original session.
class _WidgetActionOrigin {
  _WidgetActionOrigin._({
    required this.auth,
    required this.lock,
    required this.update,
    required this.route,
    required this.sessionLease,
    required this.leaseFailed,
    required this.isCallerAvailable,
  }) : accountGeneration = AccountLocalDataCleaner.accountDataGeneration,
       sessionGeneration = auth?.sessionGeneration,
       wasLoggedIn = auth?.state.isLoggedIn ?? false,
       _userId = _normalize(auth?.state.userId);

  final AuthProvider? auth;
  final AppLockProvider? lock;
  final AppUpdateService? update;
  final ModalRoute<dynamic>? route;
  final AuthSessionLease? sessionLease;
  final bool leaseFailed;
  final bool Function() isCallerAvailable;
  final int accountGeneration;
  final int? sessionGeneration;
  final bool wasLoggedIn;
  String? _userId;

  static String? _normalize(String? raw) {
    final value = raw?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  static _WidgetActionOrigin capture(
    BuildContext context, {
    required bool Function() isCallerAvailable,
  }) {
    final auth = context.read<AuthProvider?>();
    AuthSessionLease? lease;
    var failed = false;
    if (auth?.state.isLoggedIn == true) {
      try {
        lease = auth!.captureSessionLease();
      } catch (_) {
        failed = true;
      }
    }
    return _WidgetActionOrigin._(
      auth: auth,
      lock: context.read<AppLockProvider?>(),
      update: context.read<AppUpdateService?>(),
      route: ModalRoute.of(context),
      sessionLease: lease,
      leaseFailed: failed,
      isCallerAvailable: isCallerAvailable,
    );
  }

  bool isCurrent(BuildContext context, {bool checkRoute = true}) {
    if (!isAccountCurrent(context)) return false;
    if (!isCallerAvailable() ||
        (route != null &&
            (!route!.isActive || (checkRoute && !route!.isCurrent))) ||
        lock?.isLocked == true ||
        update?.mustUpdate == true) {
      return false;
    }
    return true;
  }

  bool isAccountCurrent(BuildContext context) {
    if (!context.mounted ||
        leaseFailed ||
        !AccountLocalDataCleaner.isCurrentAccountDataGeneration(
          accountGeneration,
        )) {
      return false;
    }
    try {
      if (!identical(context.read<AuthProvider?>(), auth) ||
          !identical(context.read<AppLockProvider?>(), lock) ||
          !identical(context.read<AppUpdateService?>(), update)) {
        return false;
      }
      final currentAuth = auth;
      if (currentAuth != null) {
        if (currentAuth.sessionGeneration != sessionGeneration ||
            currentAuth.state.isLoggedIn != wasLoggedIn ||
            currentAuth.isAccountTransitionInProgress ||
            currentAuth.isLocalAccountDataBlocked ||
            (sessionLease != null &&
                !currentAuth.isSessionLeaseCurrent(sessionLease!))) {
          return false;
        }
        final id = _normalize(currentAuth.state.userId);
        if (_userId != null && id != _userId) return false;
        _userId ??= id;
      }
      return true;
    } catch (_) {
      return false;
    }
  }
}

class _AddWidgetButton extends StatefulWidget {
  final WidgetHostPlatform hostPlatform;
  final bool isActive;
  final int hostGeneration;
  final ValueGetter<int> activityGeneration;
  final bool requesting;
  final bool Function() beginRequest;
  final VoidCallback endRequest;
  final DuoyiWidgetKind kind;
  final WidgetDisplayMode displayMode;
  final String? styleStatusLabel;
  final int styleRevision;
  final ValueGetter<int> currentStyleRevision;
  final AndroidWidgetPinResult? pinSupport;
  final bool checkingPinSupport;
  final bool canOpenWidgetSettings;
  final ValueChanged<AndroidWidgetPinResult> onPinSupportChanged;

  const _AddWidgetButton({
    required this.hostPlatform,
    required this.isActive,
    required this.hostGeneration,
    required this.activityGeneration,
    required this.requesting,
    required this.beginRequest,
    required this.endRequest,
    super.key,
    required this.kind,
    required this.displayMode,
    required this.styleStatusLabel,
    required this.styleRevision,
    required this.currentStyleRevision,
    required this.pinSupport,
    required this.checkingPinSupport,
    required this.canOpenWidgetSettings,
    required this.onPinSupportChanged,
  });

  @override
  State<_AddWidgetButton> createState() => _AddWidgetButtonState();
}

class _AddWidgetButtonState extends State<_AddWidgetButton> {
  bool _showingHelp = false;

  @override
  Widget build(BuildContext context) {
    final host = widget.hostPlatform;
    final hostGeneration = widget.hostGeneration;
    final activityGeneration = widget.activityGeneration();
    final wasActive = widget.isActive;
    final origin = _WidgetActionOrigin.capture(
      context,
      isCallerAvailable: () =>
          mounted &&
          wasActive &&
          widget.isActive &&
          widget.activityGeneration() == activityGeneration &&
          widget.hostPlatform == host &&
          widget.hostGeneration == hostGeneration,
    );
    final support = widget.pinSupport;
    final manualHost = widget.hostPlatform != WidgetHostPlatform.android;
    final disabledByPlatform =
        !widget.checkingPinSupport &&
        support != null &&
        support != AndroidWidgetPinResult.requested;
    final label = manualHost
        ? WidgetUiCopy.hostAddAction(widget.hostPlatform)
        : widget.styleStatusLabel != null
        ? widget.styleStatusLabel!
        : widget.checkingPinSupport
        ? WidgetUiCopy.checkingDesktopSupport
        : disabledByPlatform
        ? WidgetUiCopy.pinDisabledAction(support)
        : widget.requesting
        ? WidgetUiCopy.requestingAdd
        : WidgetUiCopy.addWidgetButtonLabel(
            modeLabel: widget.displayMode.label,
            launcherRequestLabel: widget.displayMode.launcherRequestLabel,
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 280.0;
        return Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: maxWidth,
            child: FilledButton.icon(
              onPressed: manualHost
                  ? () => _showPinWidgetHelp(
                      context,
                      AndroidWidgetPinResult.unsupportedPlatform,
                      origin,
                    )
                  : widget.styleStatusLabel != null ||
                        widget.requesting ||
                        widget.checkingPinSupport
                  ? null
                  : disabledByPlatform
                  ? () => _showPinWidgetHelp(context, support, origin)
                  : () => _request(context, origin),
              style: appSecondaryFilledButtonStyle(context).copyWith(
                minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      appSurfaceStyleOf(context)?.smallTileRadius ?? 12,
                    ),
                  ),
                ),
                textStyle: WidgetStatePropertyAll(
                  appSecondaryControlTextStyle(context).copyWith(
                    fontWeight: DesignTokens.fontWeightMedium,
                  ),
                ),
                visualDensity: VisualDensity.standard,
              ),
              icon: widget.requesting && !_showingHelp && !manualHost
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      manualHost || disabledByPlatform
                          ? Icons.help_outline
                          : widget.styleStatusLabel != null
                          ? Icons.hourglass_empty
                          : Icons.add_to_home_screen_outlined,
                      size: 18,
                    ),
              label: Semantics(
                label: '${WidgetUiCopy.catalogTitle(widget.kind)} $label',
                excludeSemantics: true,
                child: Text(label, textAlign: TextAlign.center),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _request(
    BuildContext context,
    _WidgetActionOrigin origin,
  ) async {
    if (widget.hostPlatform != WidgetHostPlatform.android ||
        !origin.isCurrent(context) ||
        widget.currentStyleRevision() != widget.styleRevision ||
        !widget.beginRequest()) {
      return;
    }
    final requestedKind = widget.kind;
    final requestedMode = widget.displayMode;
    final requestedStyleRevision = widget.styleRevision;
    // Keep the page-owned lease even if filtering disposes this button.
    final endRequest = widget.endRequest;
    try {
      final support = await AndroidWidgetManager.checkPinSupport();
      if (!context.mounted ||
          !origin.isCurrent(context) ||
          widget.currentStyleRevision() != requestedStyleRevision) {
        return;
      }
      // A style selection can finish (or return to the same value) while the
      // launcher support query is pending. Only hand off the original choice
      // when no intervening style operation has occurred.
      widget.onPinSupportChanged(support);
      if (support != AndroidWidgetPinResult.requested) {
        await AndroidWidgetManager.refreshAllWidgets();
        if (!context.mounted || !origin.isCurrent(context)) return;
        await _showPinWidgetHelp(context, support, origin);
        return;
      }
      final request = await AndroidWidgetManager.requestPinWidgetDetailed(
        requestedKind,
        style: requestedMode.androidStyle,
      );
      if (request.result == AndroidWidgetPinResult.requested) {
        if (context.mounted && origin.isCurrent(context)) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: _widgetFeedback(
                () => WidgetUiCopy.pinInitiatedSnackBar(requestedMode.label),
              ),
            ),
          );
        }
        final requestId = request.requestId;
        if (requestId == null || requestId.isEmpty) return;
        final confirmation = await AndroidWidgetManager.waitForPinResult(
          requestId,
        );
        if (!context.mounted || !origin.isCurrent(context)) return;
        if (confirmation.isSuccess) {
          await AndroidWidgetManager.refreshAllWidgets();
          if (!context.mounted || !origin.isCurrent(context)) return;
          ScaffoldMessenger.of(context).removeCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: _widgetFeedback(
                () => WidgetUiCopy.pinSuccessSnackBar(requestedMode.label),
              ),
            ),
          );
          return;
        }
        await AndroidWidgetManager.refreshAllWidgets();
        if (!context.mounted || !origin.isCurrent(context)) return;
        ScaffoldMessenger.of(context).removeCurrentSnackBar();
        await _showPinWidgetConfirmationFailureHelp(
          context,
          confirmation,
          origin,
        );
        return;
      }
      if (!context.mounted || !origin.isCurrent(context)) return;
      await AndroidWidgetManager.refreshAllWidgets();
      if (!context.mounted || !origin.isCurrent(context)) return;
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      await _showPinWidgetHelp(context, request.result, origin);
    } finally {
      endRequest();
    }
  }

  Future<void> _showPinWidgetHelp(
    BuildContext context,
    AndroidWidgetPinResult result,
    _WidgetActionOrigin origin,
  ) async {
    final host = widget.hostPlatform;
    await _showHelp(
      context,
      origin,
      title: () => host == WidgetHostPlatform.android
          ? WidgetUiCopy.addDialogTitle
          : WidgetUiCopy.hostHelpTitle(host),
      message: () => host == WidgetHostPlatform.android
          ? WidgetUiCopy.pinHelpMessage(result)
          : WidgetUiCopy.hostHelpMessage(host),
    );
  }

  Future<void> _showPinWidgetConfirmationFailureHelp(
    BuildContext context,
    AndroidWidgetPinConfirmation confirmation,
    _WidgetActionOrigin origin,
  ) async {
    await _showHelp(
      context,
      origin,
      title: () => WidgetUiCopy.pinConfirmationFailure(confirmation.status).$1,
      message: () =>
          WidgetUiCopy.pinConfirmationFailure(confirmation.status).$2,
    );
  }

  Future<void> _showHelp(
    BuildContext context,
    _WidgetActionOrigin origin, {
    required ValueGetter<String> title,
    required ValueGetter<String> message,
  }) async {
    if (!context.mounted || !origin.isCurrent(context)) return;
    final canOpenSettings =
        widget.hostPlatform == WidgetHostPlatform.android &&
        widget.canOpenWidgetSettings;
    setState(() => _showingHelp = true);
    try {
      await showControllerDialog<void>(
        context: context,
        controllers: const [],
        builder: (dialogContext) {
          final dialogRoute = ModalRoute.of(dialogContext);
          bool canDismiss() =>
              dialogContext.mounted &&
              dialogRoute?.isActive == true &&
              dialogRoute?.isCurrent == true;
          bool canAct() =>
              canDismiss() && origin.isCurrent(context, checkRoute: false);
          return ValueListenableBuilder<AppLocale>(
            valueListenable: I18n.localeListenable,
            builder: (ctx, _, _) => AppDialog(
              title: Text(title()),
              content: Text(message()),
              actions: [
                if (canOpenSettings)
                  TextButton.icon(
                    onPressed: () async {
                      if (!canAct()) return;
                      Navigator.of(dialogContext).pop();
                      await _openWidgetSettings(context, origin);
                    },
                    icon: const Icon(Icons.settings_outlined),
                    label: Text(WidgetUiCopy.actionOpenPermissions),
                  ),
                FilledButton(
                  onPressed: () {
                    if (canDismiss()) Navigator.of(dialogContext).pop();
                  },
                  style: appSecondaryFilledButtonStyle(ctx),
                  child: Text(WidgetUiCopy.actionGotIt),
                ),
              ],
            ),
          );
        },
      );
    } finally {
      if (mounted) setState(() => _showingHelp = false);
    }
  }

  Future<void> _openWidgetSettings(
    BuildContext context,
    _WidgetActionOrigin origin,
  ) async {
    if (widget.hostPlatform != WidgetHostPlatform.android ||
        !origin.isCurrent(context)) {
      return;
    }
    final opened = await AndroidWidgetManager.openWidgetSettings();
    if (!context.mounted || !origin.isCurrent(context)) return;
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: _widgetFeedback(() => WidgetUiCopy.cannotOpenSettings),
        ),
      );
    }
  }
}

T? _watchOptionalProvider<T extends Object>(BuildContext context) {
  try {
    return Provider.of<T>(context, listen: true);
  } on ProviderNotFoundException {
    return null;
  }
}

class _WidgetPreviewScope extends InheritedWidget {
  final HomeWidgetThemePayload resolvedTheme;
  final AppBrand resolvedBrand;
  final ThemeData previewTheme;
  final Color background;
  final Color? imageOverlay;
  final Color metricColor;
  final bool? darkOverride;
  final bool useRealData;
  final AppLocale locale;

  const _WidgetPreviewScope({
    required this.resolvedTheme,
    required this.resolvedBrand,
    required this.previewTheme,
    required this.background,
    required this.imageOverlay,
    required this.metricColor,
    required this.darkOverride,
    required this.useRealData,
    required this.locale,
    required super.child,
  });

  // Resolve the native palette and Flutter typography once for the whole list.
  // Standalone previews also use this path, with or without an app provider.
  factory _WidgetPreviewScope.resolve(
    BuildContext context, {
    required bool? darkOverride,
    required bool useRealData,
    required Widget child,
  }) {
    ThemeProvider? fallback;
    ThemeProvider themeProvider;
    try {
      themeProvider = context.watch<ThemeProvider>();
    } on ProviderNotFoundException {
      fallback = ThemeProvider();
      themeProvider = fallback;
    }
    final AppBrand brand;
    final HomeWidgetThemePayload payload;
    try {
      brand = themeProvider.activeWidgetBackgroundBrand;
      payload = HomeWidgetThemePayload.fromThemeProvider(
        themeProvider,
        darkOverride: darkOverride,
      );
    } finally {
      fallback?.dispose();
    }

    final base = brand.theme;
    final brightness = payload.dark ? Brightness.dark : Brightness.light;
    final background = Color.alphaBlend(
      payload.background,
      payload.dark ? const Color(0xFF0B0F17) : Colors.white,
    );
    // Bound the luminance of even a completely white or black photo under
    // small type. Opaque badges use the native palette as their own base.
    final imageOverlay = brand.backgroundAsset == null
        ? null
        : Color.lerp(
            background,
            payload.dark ? Colors.black : Colors.white,
            0.50,
          )!.withValues(alpha: payload.dark ? 0.82 : 0.88);
    final contrastBase = imageOverlay == null
        ? background
        : Color.alphaBlend(
            imageOverlay,
            payload.dark ? Colors.white : Colors.black,
          );
    final text = _widgetReadableColor(contrastBase, payload.text, minRatio: 4.5);
    final scheme = base.colorScheme.copyWith(
      brightness: brightness,
      primary: payload.primary,
      onPrimary: appReadableForeground(payload.primary, payload.onPrimary),
      secondary: payload.accentEnd,
      surface: payload.surface,
      onSurface: text,
      onSurfaceVariant: _widgetReadableColor(
        contrastBase,
        payload.mutedText,
        minRatio: 4.5,
      ),
      outlineVariant: payload.border,
    );
    final body = Theme.of(context).textTheme.bodyMedium;
    return _WidgetPreviewScope(
      resolvedTheme: payload,
      resolvedBrand: brand,
      previewTheme: base.copyWith(
        brightness: brightness,
        colorScheme: scheme,
        textTheme: base.textTheme.apply(
          fontFamily: body?.fontFamily,
          fontFamilyFallback: body?.fontFamilyFallback,
          bodyColor: text,
          displayColor: text,
        ),
      ),
      background: background,
      imageOverlay: imageOverlay,
      metricColor: _widgetReadableColor(contrastBase, payload.primary),
      darkOverride: darkOverride,
      useRealData: useRealData,
      locale: I18n.current,
      child: child,
    );
  }

  static _WidgetPreviewScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_WidgetPreviewScope>();

  static _WidgetPreviewScope of(BuildContext context) => maybeOf(context)!;

  @override
  bool updateShouldNotify(_WidgetPreviewScope oldWidget) =>
      oldWidget.locale != locale ||
      oldWidget.darkOverride != darkOverride ||
      oldWidget.useRealData != useRealData ||
      oldWidget.resolvedBrand != resolvedBrand ||
      oldWidget.resolvedTheme.signature != resolvedTheme.signature ||
      oldWidget.previewTheme != previewTheme;
}

class _WidgetPreviewDataScope extends InheritedWidget {
  final bool useRealData;

  const _WidgetPreviewDataScope({
    required this.useRealData,
    required super.child,
  });

  static bool isRealData(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_WidgetPreviewDataScope>()
          ?.useRealData ??
      false;

  @override
  bool updateShouldNotify(_WidgetPreviewDataScope oldWidget) =>
      oldWidget.useRealData != useRealData;
}

class WidgetPreviewCard extends StatelessWidget {
  final WidgetPreviewKind kind;
  final WidgetDisplayMode displayMode;
  final TargetPlatform? platformOverride;
  final bool? darkOverride;
  final bool? useRealData;

  const WidgetPreviewCard.todo({
    super.key,
    this.displayMode = WidgetDisplayMode.standard,
    this.platformOverride,
    this.darkOverride,
    this.useRealData,
  }) : kind = WidgetPreviewKind.todo;
  const WidgetPreviewCard.focus({
    super.key,
    this.displayMode = WidgetDisplayMode.standard,
    this.platformOverride,
    this.darkOverride,
    this.useRealData,
  }) : kind = WidgetPreviewKind.focus;
  const WidgetPreviewCard.habit({
    super.key,
    this.displayMode = WidgetDisplayMode.standard,
    this.platformOverride,
    this.darkOverride,
    this.useRealData,
  }) : kind = WidgetPreviewKind.habit;
  const WidgetPreviewCard.calendar({
    super.key,
    this.displayMode = WidgetDisplayMode.standard,
    this.platformOverride,
    this.darkOverride,
    this.useRealData,
  }) : kind = WidgetPreviewKind.calendar;
  const WidgetPreviewCard.schedule({
    super.key,
    this.displayMode = WidgetDisplayMode.standard,
    this.platformOverride,
    this.darkOverride,
    this.useRealData,
  }) : kind = WidgetPreviewKind.schedule;
  const WidgetPreviewCard.goal({
    super.key,
    this.displayMode = WidgetDisplayMode.standard,
    this.platformOverride,
    this.darkOverride,
    this.useRealData,
  }) : kind = WidgetPreviewKind.goal;
  const WidgetPreviewCard.course({
    super.key,
    this.displayMode = WidgetDisplayMode.standard,
    this.platformOverride,
    this.darkOverride,
    this.useRealData,
  }) : kind = WidgetPreviewKind.course;
  const WidgetPreviewCard.note({
    super.key,
    this.displayMode = WidgetDisplayMode.standard,
    this.platformOverride,
    this.darkOverride,
    this.useRealData,
  }) : kind = WidgetPreviewKind.note;
  const WidgetPreviewCard.anniversary({
    super.key,
    this.displayMode = WidgetDisplayMode.standard,
    this.platformOverride,
    this.darkOverride,
    this.useRealData,
  }) : kind = WidgetPreviewKind.anniversary;
  const WidgetPreviewCard.diary({
    super.key,
    this.displayMode = WidgetDisplayMode.standard,
    this.platformOverride,
    this.darkOverride,
    this.useRealData,
  }) : kind = WidgetPreviewKind.diary;

  bool _resolveIsAndroid(BuildContext context) {
    if (platformOverride != null) {
      return platformOverride == TargetPlatform.android;
    }
    return PlatformInfo.isAndroid;
  }

  @override
  Widget build(BuildContext context) {
    final scope = _WidgetPreviewScope.maybeOf(context);
    if (scope != null &&
        (darkOverride == null || darkOverride == scope.darkOverride)) {
      return _buildCard(context, scope);
    }
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, _, _) => _WidgetPreviewScope.resolve(
        context,
        darkOverride: darkOverride,
        useRealData: useRealData ?? scope?.useRealData ?? false,
        child: Builder(
          builder: (context) =>
              _buildCard(context, _WidgetPreviewScope.of(context)),
        ),
      ),
    );
  }

  Widget _buildCard(BuildContext context, _WidgetPreviewScope scope) {
    final effectiveUseRealData = useRealData ?? scope.useRealData;
    final widgetTheme = scope.resolvedTheme;
    final previewTheme = scope.previewTheme;
    final cs = previewTheme.colorScheme;
    final accent = widgetTheme.primary;
    final title = WidgetUiCopy.previewTitle(kind);
    final headerTitle = effectiveUseRealData
        ? title
        : WidgetUiCopy.previewSampleBadge(title);
    final previewBackgroundAsset = scope.resolvedBrand.backgroundAsset;
    final imageBacked = previewBackgroundAsset != null;
    final previewBackground = widgetTheme.background;
    final previewCardRadius = widgetTheme.cornerRadiusDp.toDouble();
    final isAndroidPlatform = _resolveIsAndroid(context);
    final baseAspectRatio = displayMode.aspectRatio(
      isAndroid: isAndroidPlatform,
    );
    final showFooter = isAndroidPlatform
        ? displayMode == WidgetDisplayMode.detailed
        : displayMode != WidgetDisplayMode.compact;
    final navigation = showFooter
        ? _WidgetPreviewNav(
            selectedIndex: switch (kind) {
              WidgetPreviewKind.todo => 0,
              WidgetPreviewKind.focus => 3,
              WidgetPreviewKind.habit => 1,
              _ => 2,
            },
            accent: accent,
          )
        : null;
    return _WidgetPreviewDataScope(
      useRealData: effectiveUseRealData,
      child: Theme(
        data: previewTheme,
        child: DefaultTextStyle.merge(
          style: previewTheme.textTheme.bodyMedium,
          child: Builder(
            builder: (context) {
              return Semantics(
                label:
                    '$title ${isAndroidPlatform ? displayMode.previewCellLabel : displayMode.label}',
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final available = constraints.maxWidth.isFinite
                        ? constraints.maxWidth
                        : displayMode.previewMaxWidth;
                    final width = available < displayMode.previewMaxWidth
                        ? available
                        : displayMode.previewMaxWidth;
                    final bodyWidth =
                        width - 24 - widgetTheme.borderWidthDp * 2;
                    final cellTag = isAndroidPlatform
                        ? displayMode.previewCellLabel
                        : displayMode.label;
                    final now = DateTime.now();
                    final dateLabel = effectiveUseRealData
                        ? '${now.month}/${now.day} · $cellTag'
                        : WidgetUiCopy.sampleHeaderDate(cellTag);
                    final header = _previewHeader(
                      context,
                      kind: kind,
                      title: headerTitle,
                      date: dateLabel,
                      width: bodyWidth,
                    );
                    final focusMetrics = kind == WidgetPreviewKind.focus
                        ? _WidgetPreviewFocusBody.metricsFor(
                            context,
                            displayMode == WidgetDisplayMode.compact ? 1 : 2,
                            bodyWidth,
                          )
                        : const <_WidgetPreviewMetric>[];
                    final primaryHeight = switch (kind) {
                      WidgetPreviewKind.todo => _WidgetPreviewTodoRow(
                        text: WidgetUiCopy.todoItem1,
                      ).heightFor(context, bodyWidth),
                      WidgetPreviewKind.focus =>
                        focusMetrics
                            .map(
                              (metric) => metric.heightFor(
                                context,
                                bodyWidth / focusMetrics.length,
                              ),
                            )
                            .reduce((a, b) => a > b ? a : b),
                      WidgetPreviewKind.habit => _WidgetPreviewQuickAdd(
                        label: WidgetUiCopy.habitCheckInButton,
                      ).heightFor(context, bodyWidth),
                      WidgetPreviewKind.calendar => _widgetPreviewTextSize(
                        context,
                        WidgetUiCopy.calendarCurrentDay,
                        11,
                        width: bodyWidth,
                        maxLines: null,
                      ).height,
                      WidgetPreviewKind.schedule => _WidgetPreviewLine.event(
                        icon: Icons.notifications_active_outlined,
                        text: WidgetUiCopy.scheduleItem1,
                      ).heightFor(context, bodyWidth),
                      WidgetPreviewKind.goal => _WidgetPreviewLine(
                        icon: Icons.flag_outlined,
                        text: WidgetUiCopy.goalItem1,
                      ).heightFor(context, bodyWidth),
                      WidgetPreviewKind.course => _WidgetPreviewLine.event(
                        icon: Icons.school_outlined,
                        text: WidgetUiCopy.courseItem1,
                      ).heightFor(context, bodyWidth),
                      WidgetPreviewKind.note => _WidgetPreviewLine.event(
                        icon: Icons.edit_note_outlined,
                        text: WidgetUiCopy.noteItem1,
                      ).heightFor(context, bodyWidth),
                      WidgetPreviewKind.anniversary => _WidgetPreviewLine.event(
                        icon: Icons.event_available_outlined,
                        text: WidgetUiCopy.anniversaryItem1,
                        countdown: true,
                      ).heightFor(context, bodyWidth),
                      WidgetPreviewKind.diary => _WidgetPreviewLine.event(
                        icon: Icons.book_outlined,
                        text: WidgetUiCopy.diaryItem1,
                      ).heightFor(context, bodyWidth),
                    };
                    final aspectHeight =
                        width /
                        baseAspectRatio *
                        (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(
                          1.0,
                          2.0,
                        );
                    final baseMinimumHeight =
                        24 +
                        header.height +
                        10 +
                        primaryHeight +
                        widgetTheme.borderWidthDp * 2 +
                        1;
                    final baseCardHeight = aspectHeight > baseMinimumHeight
                        ? aspectHeight
                        : baseMinimumHeight;
                    final cardHeight = baseCardHeight + header.extraHeight;
                    final surfaceCard = Container(
                      key: const ValueKey('widget_preview_surface'),
                      clipBehavior: Clip.hardEdge,
                      decoration: BoxDecoration(
                        color: imageBacked ? cs.surface : previewBackground,
                        borderRadius: BorderRadius.circular(previewCardRadius),
                        border: widgetTheme.borderWidthDp == 0
                            ? null
                            : Border.all(
                                color: widgetTheme.border,
                                width: widgetTheme.borderWidthDp.toDouble(),
                              ),
                      ),
                      child: Stack(
                        children: [
                          if (imageBacked)
                            Positioned.fill(
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final dpr = MediaQuery.devicePixelRatioOf(
                                    context,
                                  ).clamp(1.0, 3.0);
                                  final cacheWidth =
                                      (constraints.maxWidth * dpr)
                                          .ceil()
                                          .clamp(1, 1600);
                                  final cacheHeight =
                                      (constraints.maxHeight * dpr)
                                          .ceil()
                                          .clamp(1, 1600);
                                  return Image.asset(
                                    previewBackgroundAsset,
                                    fit: BoxFit.cover,
                                    alignment: Alignment.center,
                                    cacheWidth: cacheWidth,
                                    cacheHeight: cacheHeight,
                                    filterQuality: FilterQuality.low,
                                    gaplessPlayback: true,
                                    errorBuilder: (context, error, stack) =>
                                        DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: previewBackground,
                                          ),
                                        ),
                                  );
                                },
                              ),
                            ),
                          if (imageBacked)
                            Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: scope.imageOverlay,
                                ),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                header.child,
                                const SizedBox(height: 10),
                                Expanded(
                                  child: _WidgetPreviewContentFrame(
                                    mode: displayMode,
                                    navigation: navigation,
                                    child: switch (kind) {
                                      WidgetPreviewKind.todo =>
                                        _WidgetPreviewTodoBody(),
                                      WidgetPreviewKind.focus =>
                                        _WidgetPreviewFocusBody(),
                                      WidgetPreviewKind.habit =>
                                        _WidgetPreviewHabitBody(),
                                      WidgetPreviewKind.calendar =>
                                        _WidgetPreviewCalendarBody(),
                                      WidgetPreviewKind.schedule =>
                                        _WidgetPreviewScheduleBody(),
                                      WidgetPreviewKind.goal =>
                                        _WidgetPreviewGoalBody(),
                                      WidgetPreviewKind.course =>
                                        _WidgetPreviewCourseBody(),
                                      WidgetPreviewKind.note =>
                                        _WidgetPreviewNoteBody(),
                                      WidgetPreviewKind.anniversary =>
                                        _WidgetPreviewAnniversaryBody(),
                                      WidgetPreviewKind.diary =>
                                        _WidgetPreviewDiaryBody(),
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                    return Align(
                      alignment: Alignment.center,
                      child: RepaintBoundary(
                        child: SizedBox(
                          width: width,
                          height: cardHeight,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: previewBackground.a < 1.0
                                  ? const Color(0xFF0B0F17)
                                  : null,
                              borderRadius: BorderRadius.circular(
                                previewCardRadius,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: widgetTheme.dark
                                      ? const Color(0x40060912)
                                      : const Color(0x22213250),
                                  offset: const Offset(0, 3),
                                  blurRadius: 10,
                                  spreadRadius: -3,
                                ),
                              ],
                            ),
                            child: surfaceCard,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

const _tabularFigures = [FontFeature.tabularFigures()];

/// Keep the density and date together. If the title needs its own row,
/// account for every wrapped line before allocating space to the body.
({Widget child, double height, double extraHeight}) _previewHeader(
  BuildContext context, {
  required WidgetPreviewKind kind,
  required String title,
  required String date,
  required double width,
}) {
  const titleWeight = DesignTokens.fontWeightSemibold;
  const dateWeight = DesignTokens.fontWeightMedium;
  const badgePadding = EdgeInsets.symmetric(horizontal: 7, vertical: 2);
  final scope = _WidgetPreviewScope.of(context);
  final cs = scope.previewTheme.colorScheme;
  final badgeFill = Color.alphaBlend(
    cs.primary.withValues(alpha: 0.10),
    scope.background,
  );
  final badgeInk = _widgetReadableColor(badgeFill, cs.primary);
  final titleSize = _widgetPreviewTextSize(
    context,
    title,
    13,
    fontWeight: titleWeight,
  );
  final dateSize = _widgetPreviewTextSize(
    context,
    date,
    10,
    fontWeight: dateWeight,
    tabular: true,
  );
  final glyph = _widgetPreviewTextSize(context, '↻', 11);
  final diameter = math.max(20.0, math.max(glyph.width, glyph.height) + 4);
  final titleWidth = width - 22;
  final dateWidth = width - diameter - 6 - badgePadding.horizontal;
  final inline = titleSize.width + 22 + 8 + dateSize.width <= dateWidth;
  final titleHeight = math.max(16.0, titleSize.height);
  final badgeHeight = math.max(diameter, dateSize.height + badgePadding.vertical);
  final height = inline
      ? math.max(titleHeight, badgeHeight)
      : titleHeight + 4 + badgeHeight;
  var extraHeight = 0.0;
  if (titleSize.width > titleWidth) {
    extraHeight += _widgetPreviewTextSize(
      context,
      title,
      13,
      fontWeight: titleWeight,
      width: titleWidth,
      maxLines: null,
    ).height - titleHeight;
  }
  if (dateSize.width > dateWidth) {
    final wrapped = _widgetPreviewTextSize(
      context,
      date,
      10,
      fontWeight: dateWeight,
      tabular: true,
      width: dateWidth,
      maxLines: null,
    );
    extraHeight += math.max(
      0.0,
      wrapped.height + badgePadding.vertical - badgeHeight,
    );
  }

  final heading = Row(
    children: [
      Icon(
        switch (kind) {
          WidgetPreviewKind.todo => Icons.checklist_rtl_outlined,
          WidgetPreviewKind.focus => Icons.timer_outlined,
          WidgetPreviewKind.habit => Icons.self_improvement_outlined,
          WidgetPreviewKind.calendar => Icons.calendar_month_outlined,
          WidgetPreviewKind.schedule => Icons.event_note_outlined,
          WidgetPreviewKind.goal => Icons.flag_outlined,
          WidgetPreviewKind.course => Icons.school_outlined,
          WidgetPreviewKind.note => Icons.edit_note_outlined,
          WidgetPreviewKind.anniversary => Icons.event_available_outlined,
          WidgetPreviewKind.diary => Icons.book_outlined,
        },
        size: 16,
        color: scope.metricColor,
      ),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: titleWeight,
            color: cs.onSurface,
          ),
        ),
      ),
    ],
  );
  final badge = Container(
    padding: badgePadding,
    decoration: BoxDecoration(
      color: badgeFill,
      borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
    ),
    child: Text(
      date,
      style: TextStyle(
        fontSize: 10,
        fontWeight: dateWeight,
        fontFeatures: _tabularFigures,
        color: badgeInk,
      ),
    ),
  );
  final refresh = Container(
    width: diameter,
    height: diameter,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: badgeFill, shape: BoxShape.circle),
    child: Text(
      '↻',
      style: TextStyle(
        fontSize: 11,
        color: badgeInk,
        fontWeight: DesignTokens.fontWeightRegular,
      ),
    ),
  );
  return (
    height: height,
    extraHeight: extraHeight,
    child: inline
        ? Row(
            children: [
              Expanded(child: heading),
              const SizedBox(width: 8),
              badge,
              const SizedBox(width: 6),
              refresh,
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              heading,
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: badge,
                    ),
                  ),
                  const SizedBox(width: 6),
                  refresh,
                ],
              ),
            ],
          ),
  );
}

class _WidgetPreviewDensity extends StatelessWidget {
  final WidgetDisplayMode mode;
  final Widget child;

  const _WidgetPreviewDensity({required this.mode, required this.child});

  @override
  Widget build(BuildContext context) {
    final maxLines = switch (mode) {
      WidgetDisplayMode.compact => 1,
      WidgetDisplayMode.standard => 2,
      WidgetDisplayMode.detailed => 3,
    };
    return _WidgetPreviewDensityScope(maxLines: maxLines, child: child);
  }
}

class _WidgetPreviewContentFrame extends StatelessWidget {
  final WidgetDisplayMode mode;
  final Widget child;
  final _WidgetPreviewNav? navigation;

  const _WidgetPreviewContentFrame({
    required this.mode,
    required this.child,
    this.navigation,
  });

  @override
  Widget build(BuildContext context) => _WidgetPreviewDensity(
    mode: mode,
    child: _WidgetPreviewListScope(navigation: navigation, child: child),
  );
}

class _WidgetPreviewListScope extends InheritedWidget {
  final _WidgetPreviewNav? navigation;

  const _WidgetPreviewListScope({
    required this.navigation,
    required super.child,
  });

  static _WidgetPreviewNav? navigationOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_WidgetPreviewListScope>()
      ?.navigation;

  @override
  bool updateShouldNotify(_WidgetPreviewListScope oldWidget) =>
      oldWidget.navigation != navigation;
}

class _WidgetPreviewDensityScope extends InheritedWidget {
  final int maxLines;

  const _WidgetPreviewDensityScope({
    required this.maxLines,
    required super.child,
  });

  static int maxLinesOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<_WidgetPreviewDensityScope>()
            ?.maxLines ??
        2;
  }

  @override
  bool updateShouldNotify(_WidgetPreviewDensityScope oldWidget) {
    return maxLines != oldWidget.maxLines;
  }
}

Size _widgetPreviewTextSize(
  BuildContext context,
  String text,
  double fontSize, {
  double width = double.infinity,
  int? maxLines = 1,
  FontWeight fontWeight = DesignTokens.fontWeightRegular,
  bool tabular = false,
}) {
  return _measureWidgetText(
    context,
    text,
    _widgetMeasurementStyle(
      context,
      TextStyle(
        fontSize: fontSize,
        fontWeight: fontWeight,
        fontFeatures: tabular ? _tabularFigures : null,
      ),
    ),
    width: width.clamp(0.0, double.infinity),
    maxLines: maxLines,
    locale: Localizations.maybeLocaleOf(context),
    textHeightBehavior:
        DefaultTextStyle.of(context).textHeightBehavior ??
        DefaultTextHeightBehavior.maybeOf(context),
  );
}

// The resolved style includes size, weight, tabular figures, font family and
// fallbacks, as well as the effective line height, letter and word spacing.
typedef _WidgetPreviewTextSizeKey = ({
  String text,
  TextStyle style,
  double width,
  int? maxLines,
  TextScaler textScale,
  bool boldText,
  TextDirection textDirection,
  Locale? locale,
  TextHeightBehavior? textHeightBehavior,
});

const _maxWidgetPreviewTextSizes = 512;
final _widgetPreviewTextSizeCache = () {
  final cache = <_WidgetPreviewTextSizeKey, Size>{};
  PaintingBinding.instance.systemFonts.addListener(cache.clear);
  return cache;
}();

Size _measureWidgetText(
  BuildContext context,
  String text,
  TextStyle style, {
  double width = double.infinity,
  int? maxLines,
  Locale? locale,
  TextHeightBehavior? textHeightBehavior,
}) {
  final key = (
    text: text,
    style: style,
    width: width,
    maxLines: maxLines,
    textScale: MediaQuery.textScalerOf(context),
    boldText: MediaQuery.boldTextOf(context),
    textDirection: Directionality.of(context),
    locale: locale,
    textHeightBehavior: textHeightBehavior,
  );
  final cache = _widgetPreviewTextSizeCache;
  final cached = cache.remove(key);
  if (cached != null) {
    cache[key] = cached;
    return cached;
  }
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: maxLines,
    textDirection: key.textDirection,
    textScaler: key.textScale,
    locale: locale,
    textHeightBehavior: textHeightBehavior,
  );
  try {
    painter.layout(maxWidth: width);
    final size = painter.size;
    if (cache.length >= _maxWidgetPreviewTextSizes) {
      cache.remove(cache.keys.first);
    }
    cache[key] = size;
    return size;
  } finally {
    painter.dispose();
  }
}

class _WidgetPreviewPart {
  final Widget child;
  final double height;
  final double gap;
  final int priority;
  final bool optional;

  const _WidgetPreviewPart({
    required this.child,
    required this.height,
    this.gap = 0,
    this.priority = 0,
    this.optional = false,
  });

  double get extent => height + gap;
}

/// Select by content priority, then preserve visual order. Navigation is last.
class _WidgetPreviewParts extends StatelessWidget {
  final List<_WidgetPreviewPart> parts;

  const _WidgetPreviewParts({required this.parts});

  @override
  Widget build(BuildContext context) {
    final navigation = _WidgetPreviewListScope.navigationOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final requiredOrder = [
          for (var i = 0; i < parts.length; i++)
            if (!parts[i].optional) i,
        ]..sort((a, b) {
            final priority = parts[a].priority.compareTo(parts[b].priority);
            return priority == 0 ? a.compareTo(b) : priority;
          });
        final optionalOrder = [
          for (var i = 0; i < parts.length; i++)
            if (parts[i].optional) i,
        ]..sort((a, b) {
            final priority = parts[a].priority.compareTo(parts[b].priority);
            return priority == 0 ? a.compareTo(b) : priority;
          });
        final selected = <int>{};
        var usedHeight = 0.0;
        for (final index in requiredOrder) {
          if (usedHeight + parts[index].extent > constraints.maxHeight) break;
          selected.add(index);
          usedHeight += parts[index].extent;
        }
        final allRequiredSelected = optionalOrder.isEmpty
            ? selected.length == parts.length
            : selected.length == requiredOrder.length;
        final navHeight = navigation != null && allRequiredSelected
            ? navigation.heightFor(context, constraints.maxWidth)
            : double.infinity;
        final showNavigation =
            navigation != null &&
            usedHeight + 10 + navHeight <= constraints.maxHeight;
        final reservedNavHeight = showNavigation ? 10.0 + navHeight : 0.0;
        if (allRequiredSelected) {
          for (final index in optionalOrder) {
            if (usedHeight + reservedNavHeight + parts[index].extent <=
                constraints.maxHeight) {
              selected.add(index);
              usedHeight += parts[index].extent;
            }
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < parts.length; index++)
              if (selected.contains(index))
                SizedBox(
                  height: parts[index].extent,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: parts[index].gap),
                    child: parts[index].child,
                  ),
                ),
            if (showNavigation) ...[
              const Spacer(),
              const SizedBox(height: 10),
              navigation,
            ],
          ],
        );
      },
    );
  }
}

class _WidgetPreviewProgressBar extends StatelessWidget {
  static const height = 8.0;
  final double progress;
  final bool focus;

  const _WidgetPreviewProgressBar({required this.progress, this.focus = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final end = focus
        ? const Color(0xFFF59E0B)
        : cs.brightness == Brightness.dark
        ? const Color(0xFF4ADE80)
        : const Color(0xFF2F8F83);
    final radius = BorderRadius.circular(DesignTokens.radiusPill);
    return Container(
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.13),
        borderRadius: radius,
      ),
      child: FractionallySizedBox(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: progress.clamp(0.0, 1.0),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [cs.primary, end]),
            borderRadius: radius,
          ),
        ),
      ),
    );
  }
}

class _WidgetPreviewStatusPill extends StatelessWidget {
  final String label;
  final bool accentTone;

  const _WidgetPreviewStatusPill({
    required this.label,
    this.accentTone = false,
  });

  @override
  Widget build(BuildContext context) {
    final scope = _WidgetPreviewScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final bg = Color.alphaBlend(
      accentTone
          ? cs.primary.withValues(alpha: 0.13)
          : cs.onSurface.withValues(alpha: 0.06),
      scope.background,
    );
    final fg = _widgetReadableColor(
      bg,
      accentTone ? cs.primary : cs.onSurfaceVariant,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10,
          color: fg,
          fontWeight: DesignTokens.fontWeightMedium,
          fontFeatures: _tabularFigures,
        ),
      ),
    );
  }
}

class _WidgetPreviewTodoBody extends StatelessWidget {
  const _WidgetPreviewTodoBody();

  @override
  Widget build(BuildContext context) {
    final maxLines = _WidgetPreviewDensityScope.maxLinesOf(context);
    final useRealData = _WidgetPreviewDataScope.isRealData(context);
    final locale = I18n.current;
    final List<String> itemTitles;
    final String summaryText;
    if (useRealData) {
      final todoProvider = _watchOptionalProvider<TodoProvider>(context);
      final todayTodos = todoProvider?.visibleTodayTodos(DateTime.now()) ?? [];
      if (todayTodos.isEmpty) {
        itemTitles = [
          switch (locale) {
            AppLocale.zh => '今日暂无待办',
            AppLocale.en => 'No open tasks today',
          },
        ];
      } else {
        itemTitles = todayTodos.take(3).map((t) => t.title).toList();
      }
      summaryText = switch (locale) {
        AppLocale.zh => '共 ${todayTodos.length} 项待办',
        AppLocale.en => '${todayTodos.length} tasks today',
      };
    } else {
      itemTitles = [
        WidgetUiCopy.todoItem1,
        WidgetUiCopy.todoItem2,
        WidgetUiCopy.todoItem3,
      ];
      summaryText = WidgetUiCopy.todoSummaryCount;
    }
    final rows = [
      _WidgetPreviewTodoRow(text: itemTitles[0]),
      if (maxLines >= 2 && itemTitles.length > 1)
        _WidgetPreviewTodoRow(text: itemTitles[1]),
      if (maxLines >= 3 && itemTitles.length > 2)
        _WidgetPreviewTodoRow(text: itemTitles[2]),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final summary = _WidgetPreviewLine(
          icon: Icons.checklist_rtl_outlined,
          text: summaryText,
        );
        final add = _WidgetPreviewQuickAdd(label: WidgetUiCopy.todoQuickAdd);
        return _WidgetPreviewParts(
          parts: [
            for (var i = 0; i < rows.length; i++)
              _WidgetPreviewPart(
                priority: i,
                child: Padding(
                  padding: EdgeInsets.only(top: i > 0 ? 7 : 0),
                  child: rows[i],
                ),
                height:
                    rows[i].heightFor(context, constraints.maxWidth) +
                    (i > 0 ? 7 : 0),
              ),
            if (maxLines >= 3) ...[
              _WidgetPreviewPart(
                priority: rows.length,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: summary,
                ),
                height: summary.heightFor(context, constraints.maxWidth) + 8,
              ),
              _WidgetPreviewPart(
                priority: rows.length + 1,
                child: add,
                height: add.heightFor(context, constraints.maxWidth),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _WidgetPreviewFocusBody extends StatelessWidget {
  const _WidgetPreviewFocusBody();

  static List<_WidgetPreviewMetric> metricsFor(
    BuildContext context,
    int maxLines,
    double width,
  ) {
    final metricColor = _WidgetPreviewScope.of(context).metricColor;
    final useRealData = _WidgetPreviewDataScope.isRealData(context);
    final String sessionsVal;
    final String minutesVal;
    final String nextVal;
    if (useRealData) {
      final pomodoro = _watchOptionalProvider<PomodoroProvider>(context);
      final now = DateTime.now();
      final totalSecs =
          pomodoro
              ?.focusSessionsForDate(now)
              .fold<int>(0, (sum, s) => sum + s.durationSeconds) ??
          0;
      sessionsVal = '${pomodoro?.sessionCountToday ?? 0}';
      minutesVal = '${totalSecs ~/ 60}';
      nextVal = '${(pomodoro?.effectiveFocusDuration ?? 1500) ~/ 60}';
    } else {
      sessionsVal = '2';
      minutesVal = '50';
      nextVal = '25';
    }
    final metrics = [
      _WidgetPreviewMetric(
        value: sessionsVal,
        label: WidgetUiCopy.focusMetricSessions,
        color: metricColor,
      ),
      _WidgetPreviewMetric(
        value: minutesVal,
        label: WidgetUiCopy.focusMetricDuration,
        color: metricColor,
      ),
      _WidgetPreviewMetric(
        value: nextVal,
        label: WidgetUiCopy.focusMetricNext,
        color: metricColor,
      ),
    ];
    final allMetricsFit =
        maxLines > 1 &&
        metrics.every((metric) => metric.widthFor(context) <= width / 3);
    return allMetricsFit
        ? metrics
        : [
            _WidgetPreviewMetric(
              value: nextVal,
              label: WidgetUiCopy.focusTimerUnit,
              color: metricColor,
              inline: true,
            ),
          ];
  }

  @override
  Widget build(BuildContext context) {
    final maxLines = _WidgetPreviewDensityScope.maxLinesOf(context);
    final useRealData = _WidgetPreviewDataScope.isRealData(context);
    final locale = I18n.current;
    final pomodoro = useRealData
        ? _watchOptionalProvider<PomodoroProvider>(context)
        : null;
    final focusState =
        pomodoro?.state ??
        const PomodoroState(
          remainingSeconds: 16 * 60,
          totalSeconds: 25 * 60,
          isRunning: true,
          type: PomodoroType.focus,
          completedSessions: 2,
        );
    final progressRatio = useRealData && pomodoro == null
        ? 0.0
        : widgetFocusProgressRatio(focusState);
    final stateLabel = useRealData && pomodoro == null
        ? widgetFocusStateLabel(
            const PomodoroState(
              remainingSeconds: 25 * 60,
              totalSeconds: 25 * 60,
              isRunning: false,
              type: PomodoroType.focus,
              completedSessions: 0,
            ),
            locale: locale,
          )
        : widgetFocusStateLabel(focusState, locale: locale);
    final buttonLabel = useRealData && pomodoro != null
        ? (focusState.isRunning
              ? switch (locale) {
                  AppLocale.zh => '暂停专注',
                  AppLocale.en => 'Pause Focus',
                }
              : progressRatio > 0 && progressRatio < 1.0
              ? switch (locale) {
                  AppLocale.zh => '继续专注',
                  AppLocale.en => 'Resume Focus',
                }
              : WidgetUiCopy.focusStartButton)
        : WidgetUiCopy.focusStartButton;

    return LayoutBuilder(
      builder: (context, constraints) {
        final displayed = metricsFor(context, maxLines, constraints.maxWidth);
        final columnWidth = constraints.maxWidth / displayed.length;
        final metricHeight = displayed
            .map((metric) => metric.heightFor(context, columnWidth))
            .reduce((a, b) => a > b ? a : b);
        final start = _WidgetPreviewQuickAdd(
          label: buttonLabel,
          fontSize: 12,
          primary: true,
        );
        final stateHeight = math.max(
          22.0,
          _widgetPreviewTextSize(
            context,
            stateLabel,
            10,
            fontWeight: DesignTokens.fontWeightMedium,
            tabular: true,
          ).height + 6,
        );
        final details = useRealData
            ? [
                _WidgetPreviewLine(
                  icon: Icons.timer_outlined,
                  text: pomodoro != null
                      ? nextFocusWidgetLabel(pomodoro, locale: locale)
                      : WidgetUiCopy.focusLine1,
                ),
                if (maxLines >= 3 && (focusState.taskName?.isNotEmpty ?? false))
                  _WidgetPreviewLine(
                    icon: Icons.play_circle_outline,
                    text: focusState.taskName!,
                  ),
              ]
            : [
                _WidgetPreviewLine(
                  icon: Icons.timer_outlined,
                  text: WidgetUiCopy.focusLine1,
                ),
                if (maxLines >= 3)
                  _WidgetPreviewLine(
                    icon: Icons.play_circle_outline,
                    text: WidgetUiCopy.focusLine2,
                  ),
                if (maxLines >= 3)
                  _WidgetPreviewLine(
                    icon: Icons.touch_app_outlined,
                    text: WidgetUiCopy.focusLine3,
                  ),
              ];
        return _WidgetPreviewParts(
          parts: [
            _WidgetPreviewPart(
              height: metricHeight,
              child: Row(
                children: [
                  for (final metric in displayed) Expanded(child: metric),
                ],
              ),
            ),
            _WidgetPreviewPart(
              optional: true,
              priority: 10,
              height: stateHeight + 8,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Flexible(
                      child: _WidgetPreviewStatusPill(
                        label: stateLabel,
                        accentTone: focusState.isRunning,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _WidgetPreviewProgressBar(
                        progress: progressRatio,
                        focus: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (maxLines >= 2) ...[
              _WidgetPreviewPart(
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: start,
                ),
                height: start.heightFor(context, constraints.maxWidth) + 8,
              ),
              for (var i = 0; i < details.length; i++)
                _WidgetPreviewPart(
                  child: Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 8 : 0),
                    child: details[i],
                  ),
                  height:
                      details[i].heightFor(context, constraints.maxWidth) +
                      (i == 0 ? 8 : 0),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _WidgetPreviewHabitBody extends StatelessWidget {
  const _WidgetPreviewHabitBody();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final percentColor = _WidgetPreviewScope.of(context).metricColor;
    final maxLines = _WidgetPreviewDensityScope.maxLinesOf(context);
    final useRealData = _WidgetPreviewDataScope.isRealData(context);
    final locale = I18n.current;
    final int percentValue;
    final double ratioValue;
    final String firstLineText;
    final String streakLineText;
    final List<({String label, bool done})> checkChips;
    if (useRealData) {
      final habitProvider = _watchOptionalProvider<HabitProvider>(context);
      final now = DateTime.now();
      final active =
          habitProvider?.habits.where((h) => h.activeForDate(now)).toList() ??
          const [];
      final completed = active
          .where((h) => h.isCompletedForDate(now))
          .toList();
      percentValue = widgetHabitCompletionPercent(
        activeCount: active.length,
        completedCount: completed.length,
      );
      ratioValue = widgetHabitCompletionRatio(
        activeCount: active.length,
        completedCount: completed.length,
      );
      final ratioLabel = widgetHabitSummaryRatioText(
        activeCount: active.length,
        completedCount: completed.length,
      );
      firstLineText = active.isEmpty
          ? switch (locale) {
              AppLocale.zh => '今日暂无活跃习惯',
              AppLocale.en => 'No active habits today',
            }
          : '$ratioLabel · ${active.first.name}';
      final streak = habitProvider?.longestCurrentStreak ?? 0;
      streakLineText = switch (locale) {
        AppLocale.zh => '最长连续 $streak 天',
        AppLocale.en => 'Best streak: ${streak}d',
      };
      checkChips = [
        for (final h in active.take(3))
          (
            label: '${h.isCompletedForDate(now) ? '✓' : '○'} ${h.name}',
            done: h.isCompletedForDate(now),
          ),
      ];
    } else {
      percentValue = 80;
      ratioValue = 0.80;
      firstLineText = WidgetUiCopy.habitLine1;
      streakLineText = WidgetUiCopy.habitLine2;
      checkChips = switch (locale) {
        AppLocale.zh => const [
          (label: '✓ 晨间阅读', done: true),
          (label: '✓ 运动打卡', done: true),
          (label: '○ 23:00 早睡', done: false),
        ],
        AppLocale.en => const [
          (label: '✓ Reading', done: true),
          (label: '✓ Workout', done: true),
          (label: '○ Sleep', done: false),
        ],
      };
    }
    final percentText = '$percentValue%';
    return LayoutBuilder(
      builder: (context, constraints) {
        final button = _WidgetPreviewQuickAdd(
          label: WidgetUiCopy.habitCheckInButton,
        );
        final buttonHeight = button.heightFor(context, constraints.maxWidth);
        final percent = _widgetPreviewTextSize(
          context,
          percentText,
          14,
          fontWeight: DesignTokens.fontWeightSemibold,
          tabular: true,
        );
        final inlinePercent = percent.width + 24 < constraints.maxWidth;
        const percentSpacing = 6.0;
        final reservedPercentWidth = inlinePercent
            ? percent.width + percentSpacing
            : 0.0;
        final titleWidth = (constraints.maxWidth - reservedPercentWidth).clamp(
          0.0,
          double.infinity,
        );
        final titleHeight = _widgetPreviewTextSize(
          context,
          WidgetUiCopy.habitTitle,
          11,
          fontWeight: DesignTokens.fontWeightMedium,
          width: titleWidth,
          maxLines: null,
        ).height;
        final summaryHeight = inlinePercent
            ? math.max(titleHeight, percent.height)
            : titleHeight;
        final summary = _WidgetPreviewPart(
          priority: 1,
          height: summaryHeight,
          gap: 6,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  WidgetUiCopy.habitTitle,
                  softWrap: true,
                  style: TextStyle(
                    fontSize: 11,
                    color: cs.onSurfaceVariant,
                    fontWeight: DesignTokens.fontWeightMedium,
                  ),
                ),
              ),
              if (inlinePercent) ...[
                const SizedBox(width: percentSpacing),
                Text(
                  percentText,
                  style: TextStyle(
                    fontSize: 14,
                    color: percentColor,
                    fontWeight: DesignTokens.fontWeightSemibold,
                    fontFeatures: _tabularFigures,
                  ),
                ),
              ],
            ],
          ),
        );
        // Android also keeps the summary when even one check-in cannot fit.
        if (buttonHeight > constraints.maxHeight) {
          return _WidgetPreviewParts(
            parts: [
              _WidgetPreviewPart(child: summary.child, height: summary.height),
            ],
          );
        }
        final first = _WidgetPreviewLine(
          icon: Icons.self_improvement_outlined,
          text: firstLineText,
        );
        const hintPadding = EdgeInsets.symmetric(horizontal: 10, vertical: 6);
        final hintFill = Color.alphaBlend(
          cs.primary.withValues(
            alpha: cs.brightness == Brightness.dark ? 0.14 : 0.07,
          ),
          _WidgetPreviewScope.of(context).background,
        );
        final hintInk = _widgetReadableColor(hintFill, cs.primary);
        final chipHeight = checkChips.isEmpty
            ? 0.0
            : _widgetPreviewTextSize(
                    context,
                    checkChips.first.label,
                    10,
                  ).height +
                  6;
        return _WidgetPreviewParts(
          parts: [
            summary,
            _WidgetPreviewPart(
              optional: true,
              priority: 10,
              height: _WidgetPreviewProgressBar.height,
              gap: 8,
              child: _WidgetPreviewProgressBar(progress: ratioValue),
            ),
            _WidgetPreviewPart(
              priority: 2,
              child: first,
              height: first.heightFor(context, constraints.maxWidth),
              gap: 6,
            ),
            if (maxLines >= 2)
              _WidgetPreviewPart(
                priority: 3,
                height: hintPadding.vertical +
                    math.max(
                      13.0,
                      _widgetPreviewTextSize(
                        context,
                        streakLineText,
                        11,
                        width: constraints.maxWidth - hintPadding.horizontal - 19,
                        maxLines: null,
                      ).height,
                    ),
                gap: 8,
                child: Container(
                  padding: hintPadding,
                  decoration: BoxDecoration(
                    color: hintFill,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.local_fire_department_outlined,
                        size: 13,
                        color: hintInk,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          streakLineText,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: DesignTokens.fontWeightRegular,
                            color: hintInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (checkChips.isNotEmpty)
              _WidgetPreviewPart(
                optional: true,
                priority: 11,
                height: chipHeight,
                gap: 8,
                child: Row(
                  children: [
                    for (var i = 0; i < checkChips.length; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Flexible(
                        child: _WidgetPreviewStatusPill(
                          label: checkChips[i].label,
                          accentTone: checkChips[i].done,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            _WidgetPreviewPart(
              priority: 0,
              child: button,
              height: buttonHeight,
            ),
          ],
        );
      },
    );
  }
}

class _WidgetPreviewCalendarBody extends StatelessWidget {
  const _WidgetPreviewCalendarBody();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxLines = _WidgetPreviewDensityScope.maxLinesOf(context);
    final useRealData = _WidgetPreviewDataScope.isRealData(context);
    final locale = I18n.current;
    final prefsProvider = _watchOptionalProvider<PreferencesProvider>(context);
    final calendar = useRealData
        ? _watchOptionalProvider<CalendarProvider>(context)
        : null;
    final firstDayOfWeek = CalendarDateNavigation.normalizeFirstDayOfWeek(
      prefsProvider?.firstDayOfWeek ?? 1,
    );
    final now = DateTime.now();
    final year = useRealData ? now.year : 2026;
    final month = useRealData ? now.month : 5;
    final todayDay = useRealData ? now.day : 17;
    final daysInMonth = DateUtils.getDaysInMonth(year, month);
    final focusDate = DateTime(year, month, todayDay);
    final startOffset = (DateTime.utc(year, month).weekday - firstDayOfWeek) % 7;
    final totalWeeks = ((startOffset + daysInMonth) / 7).ceil();
    final currentWeekIndex = (startOffset + todayDay - 1) ~/ 7;
    final visibleWeeks = switch (maxLines) {
      1 => [currentWeekIndex],
      2 => [
        currentWeekIndex - 1,
        currentWeekIndex,
        currentWeekIndex + 1,
        currentWeekIndex + 2,
      ].where((index) => index >= 0 && index < totalWeeks).toList(),
      _ => List.generate(totalWeeks, (index) => index),
    };
    final weekLabels = [
      for (final iso in CalendarDateNavigation.orderedWeekdays(firstDayOfWeek))
        WidgetUiCopy.calendarWeekLabels[iso - 1],
    ];
    final monthWeeks = List.generate(
      totalWeeks,
      (row) => List<int?>.generate(7, (col) {
        final day = row * 7 + col - startOffset + 1;
        return day >= 1 && day <= daysInMonth ? day : null;
      }),
    );
    final lunarSummary = homeWidgetCalendarSummary(focusDate, locale: locale);
    final holidayBadge = homeWidgetCalendarDayBadge(focusDate, locale: locale);
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellWidth = constraints.maxWidth / 7;
        final dateSizes = [
          // Tabular digits share an advance. Check the two-digit forms too
          // for fonts that fall back to proportional numerals.
          for (var digit = 0; digit < 10; digit++)
            _widgetPreviewTextSize(context, '$digit$digit', 10, tabular: true),
        ];
        final labelSizes = [
          for (final label in weekLabels)
            _widgetPreviewTextSize(context, label, 10),
        ];
        final rowHeight = dateSizes
            .map((size) => size.height + 4)
            .fold(20.0, (height, next) => height > next ? height : next);
        final weekdayHeight = labelSizes
            .map((size) => size.height)
            .fold(0.0, (height, next) => height > next ? height : next);
        final today = _WidgetPreviewQuickAdd(label: WidgetUiCopy.calendarToday);
        final todayWidth =
            _widgetPreviewTextSize(
              context,
              WidgetUiCopy.calendarToday,
              11,
              fontWeight: DesignTokens.fontWeightMedium,
            ).width +
            _WidgetPreviewQuickAdd.insets.horizontal;
        final headerHeight = today.heightFor(context, todayWidth);
        final cellsFit =
            dateSizes.every((size) => size.width + 8 <= cellWidth) &&
            labelSizes.every((size) => size.width <= cellWidth);
        if (!cellsFit ||
            headerHeight + 7 + weekdayHeight + 4 + rowHeight + 3 >
                constraints.maxHeight) {
          final currentDateStr = useRealData
              ? '$year-${month.toString().padLeft(2, '0')}-${todayDay.toString().padLeft(2, '0')}'
              : WidgetUiCopy.calendarCurrentDate;
          final currentDayStr = useRealData
              ? '$todayDay'
              : WidgetUiCopy.calendarCurrentDay;
          final fullDateHeight = _widgetPreviewTextSize(
            context,
            currentDateStr,
            11,
            width: constraints.maxWidth - 19,
            maxLines: null,
          ).height;
          final compactDate = fullDateHeight > constraints.maxHeight;
          final dateLabel = compactDate ? currentDayStr : currentDateStr;
          final height = compactDate
              ? _widgetPreviewTextSize(
                  context,
                  dateLabel,
                  11,
                  width: constraints.maxWidth,
                  maxLines: null,
                ).height
              : fullDateHeight;
          return _WidgetPreviewParts(
            parts: [
              _WidgetPreviewPart(
                height: height > 13 ? height : 13,
                child: Row(
                  children: [
                    if (!compactDate) ...[
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 13,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        dateLabel,
                        softWrap: true,
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurfaceVariant,
                          fontWeight: DesignTokens.fontWeightRegular,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        final monthLabel = WidgetUiCopy.calendarMonthHeader(year, month);
        final monthSize = _widgetPreviewTextSize(
          context,
          monthLabel,
          11,
          fontWeight: DesignTokens.fontWeightSemibold,
        );
        final lunarSize = _widgetPreviewTextSize(
          context,
          lunarSummary,
          10,
          fontWeight: DesignTokens.fontWeightMedium,
          tabular: true,
        );
        final lunarPill = _WidgetPreviewStatusPill(
          label: lunarSummary,
          accentTone: true,
        );
        // Reserve both gaps and the badge insets without shrinking the month.
        final inlineLunar = holidayBadge == null &&
            lunarSize.height + 4 <= headerHeight &&
            monthSize.width + todayWidth + lunarSize.width + 26 <=
                constraints.maxWidth;
        return _WidgetPreviewParts(
          parts: [
            _WidgetPreviewPart(
              height: headerHeight,
              gap: 7,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      monthLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurface,
                        fontWeight: DesignTokens.fontWeightSemibold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(width: todayWidth, child: today),
                  if (inlineLunar) ...[
                    const SizedBox(width: 6),
                    lunarPill,
                  ],
                ],
              ),
            ),
            _WidgetPreviewPart(
              height: weekdayHeight,
              gap: 4,
              child: Row(
                children: [
                  for (final label in weekLabels)
                    Expanded(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10,
                          color: cs.onSurfaceVariant,
                          fontWeight: DesignTokens.fontWeightRegular,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            for (final index in visibleWeeks)
              _WidgetPreviewPart(
                priority: index == currentWeekIndex
                    ? 0
                    : (index - currentWeekIndex).abs(),
                height: rowHeight,
                gap: 3,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final day in monthWeeks[index])
                      Expanded(
                        child: _WidgetPreviewCalendarCell(
                          day: day,
                          isToday: day == todayDay,
                          hasEvent: day != null &&
                              (useRealData
                                  ? calendar?.hasEventsOnDate(
                                          DateTime(year, month, day),
                                        ) ??
                                        false
                                  : const {6, 12, 15, 20, 26}.contains(day)),
                          isHoliday:
                              day != null &&
                              HolidayCalendar.isHoliday(
                                DateTime(year, month, day),
                              ),
                          isMakeup:
                              day != null &&
                              HolidayCalendar.isWorkMakeupDay(
                                DateTime(year, month, day),
                              ),
                        ),
                      ),
                  ],
                ),
              ),
            if (!inlineLunar)
              _WidgetPreviewPart(
                optional: true,
                priority: 100,
                height: lunarSize.height + 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(child: lunarPill),
                    if (holidayBadge != null) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: _WidgetPreviewStatusPill(
                          label: holidayBadge,
                          accentTone: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _WidgetPreviewCalendarCell extends StatelessWidget {
  final int? day;
  final bool isToday;
  final bool hasEvent;
  final bool isHoliday;
  final bool isMakeup;

  const _WidgetPreviewCalendarCell({
    required this.day,
    this.isToday = false,
    this.hasEvent = false,
    this.isHoliday = false,
    this.isMakeup = false,
  });

  @override
  Widget build(BuildContext context) {
    if (day == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final foreground = isToday ? cs.onPrimary : cs.onSurface;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isToday ? cs.primary : Colors.transparent,
        shape: BoxShape.circle,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            '$day',
            maxLines: 1,
            style: TextStyle(
              fontSize: 10,
              color: foreground,
              fontWeight: DesignTokens.fontWeightRegular,
              fontFeatures: _tabularFigures,
            ),
          ),
          if (hasEvent || isHoliday || isMakeup)
            Positioned(
              bottom: 1,
              child: Container(
                width: 3,
                height: 3,
                decoration: BoxDecoration(
                  color: isToday
                      ? foreground
                      : isMakeup
                      ? cs.secondary
                      : cs.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WidgetPreviewScheduleBody extends StatelessWidget {
  const _WidgetPreviewScheduleBody();

  @override
  Widget build(BuildContext context) {
    final useRealData = _WidgetPreviewDataScope.isRealData(context);
    final locale = I18n.current;
    final List<String> items;
    if (useRealData) {
      final calendar = _watchOptionalProvider<CalendarProvider>(context);
      final todos = _watchOptionalProvider<TodoProvider>(context);
      final habits = _watchOptionalProvider<HabitProvider>(context);
      final pomodoro = _watchOptionalProvider<PomodoroProvider>(context);
      final anniversaries = _watchOptionalProvider<AnniversaryProvider>(
        context,
      );
      final courses = _watchOptionalProvider<CourseProvider>(context);
      final diaries = _watchOptionalProvider<DiaryProvider>(context);
      final countdowns = _watchOptionalProvider<CountdownProvider>(context);
      final goals = _watchOptionalProvider<GoalProvider>(context);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final events = calendar == null
          ? const <String>[]
          : homeWidgetScheduleEvents(
              calendar.buildEventsForDateSnapshot(
                today,
                todos?.todos ?? const [],
                habits?.habits ?? const [],
                pomodoro?.focusSessionsForDate(today) ?? const [],
                Theme.of(context).colorScheme,
                anniversaries: anniversaries?.itemsAt(today),
                courses: courses?.coursesOfDate(today),
                courseSettings: courses?.settings,
                diaries: diaries?.entries,
                countdowns: countdowns?.items,
                goals: goals?.activeGoals,
                now: now,
              ),
            ).take(3).map(homeWidgetScheduleEventLabel).toList();
      items = events.isNotEmpty
          ? events
          : [
              switch (locale) {
                AppLocale.zh => '今日暂无日程安排',
                AppLocale.en => 'No schedule events today',
              },
            ];
    } else {
      items = [
        WidgetUiCopy.scheduleItem1,
        WidgetUiCopy.scheduleItem2,
        WidgetUiCopy.scheduleItem3,
      ];
    }
    const icons = [
      Icons.notifications_active_outlined,
      Icons.event_note_outlined,
      Icons.event_available_outlined,
    ];
    return _WidgetPreviewLineList(
      lines: [
        for (var i = 0; i < items.length; i++)
          _WidgetPreviewLine.event(
            icon: icons[i % icons.length],
            text: items[i],
          ),
      ],
    );
  }
}

class _WidgetPreviewGoalBody extends StatelessWidget {
  const _WidgetPreviewGoalBody();

  @override
  Widget build(BuildContext context) {
    final useRealData = _WidgetPreviewDataScope.isRealData(context);
    final locale = I18n.current;
    final List<({String text, double progress, String badge})> entries;
    if (useRealData) {
      final goals = _watchOptionalProvider<GoalProvider>(context)?.activeGoals;
      if (goals == null || goals.isEmpty) {
        entries = [
          (
            text: switch (locale) {
              AppLocale.zh => '暂无进行中的目标',
              AppLocale.en => 'No active goals',
            },
            progress: 0.0,
            badge: '0%',
          ),
        ];
      } else {
        entries = [
          for (final g in goals.take(3))
            (
              text: '${g.title} · ${(g.computedProgress * 100).round()}%',
              progress: g.computedProgress.clamp(0.0, 1.0).toDouble(),
              badge: '${(g.computedProgress * 100).round()}%',
            ),
        ];
      }
    } else {
      entries = [
        (text: WidgetUiCopy.goalItem1, progress: 0.68, badge: '68%'),
        (text: WidgetUiCopy.goalItem2, progress: 0.50, badge: '50%'),
        (text: WidgetUiCopy.goalItem3, progress: 1.0, badge: '100%'),
      ];
    }
    const icons = [
      Icons.flag_outlined,
      Icons.trending_up_outlined,
      Icons.check_circle_outline,
    ];
    return _WidgetPreviewLineList(
      lines: [
        for (var i = 0; i < entries.length; i++)
          _WidgetPreviewLine(
            icon: icons[i % icons.length],
            text: entries[i].text,
          ),
      ],
      progressItems: [
        for (final entry in entries)
          (progress: entry.progress, badge: entry.badge),
      ],
    );
  }
}

class _WidgetPreviewCourseBody extends StatelessWidget {
  const _WidgetPreviewCourseBody();

  @override
  Widget build(BuildContext context) {
    final useRealData = _WidgetPreviewDataScope.isRealData(context);
    final locale = I18n.current;
    final List<String> items;
    if (useRealData) {
      final courseProvider = _watchOptionalProvider<CourseProvider>(context);
      final now = DateTime.now();
      final todayCourses = courseProvider?.coursesOfDate(now) ?? const [];
      if (todayCourses.isEmpty) {
        items = [
          switch (locale) {
            AppLocale.zh => '今日无课程安排',
            AppLocale.en => 'No classes today',
          },
        ];
      } else {
        final settings = courseProvider!.settings;
        items = [
          for (final c in todayCourses.take(3))
            '${settings.sectionTimeRangeLabel(c.startSection, c.sectionCount)} · ${c.name}${c.location.isEmpty ? '' : ' (${c.location})'}',
        ];
      }
    } else {
      items = [
        WidgetUiCopy.courseItem1,
        WidgetUiCopy.courseItem2,
        WidgetUiCopy.courseItem3,
      ];
    }
    const icons = [
      Icons.school_outlined,
      Icons.school_outlined,
      Icons.event_note_outlined,
    ];
    return _WidgetPreviewLineList(
      lines: [
        for (var i = 0; i < items.length; i++)
          _WidgetPreviewLine.event(
            icon: icons[i % icons.length],
            text: items[i],
          ),
      ],
    );
  }
}

class _WidgetPreviewNoteBody extends StatelessWidget {
  const _WidgetPreviewNoteBody();

  @override
  Widget build(BuildContext context) {
    final useRealData = _WidgetPreviewDataScope.isRealData(context);
    final locale = I18n.current;
    final List<String> items;
    if (useRealData) {
      final notes = _watchOptionalProvider<NoteProvider>(context)?.activeNotes;
      if (notes == null || notes.isEmpty) {
        items = [
          switch (locale) {
            AppLocale.zh => '暂无活跃笔记',
            AppLocale.en => 'No active notes',
          },
        ];
      } else {
        items = [for (final n in notes.take(3)) n.titleFor(locale)];
      }
    } else {
      items = [
        WidgetUiCopy.noteItem1,
        WidgetUiCopy.noteItem2,
        WidgetUiCopy.noteItem3,
      ];
    }
    const icons = [
      Icons.edit_note_outlined,
      Icons.lightbulb_outline,
      Icons.menu_book_outlined,
    ];
    return _WidgetPreviewLineList(
      lines: [
        for (var i = 0; i < items.length; i++)
          _WidgetPreviewLine.event(
            icon: icons[i % icons.length],
            text: items[i],
          ),
      ],
    );
  }
}

class _WidgetPreviewAnniversaryBody extends StatelessWidget {
  const _WidgetPreviewAnniversaryBody();

  @override
  Widget build(BuildContext context) {
    final useRealData = _WidgetPreviewDataScope.isRealData(context);
    final locale = I18n.current;
    final List<String> items;
    if (useRealData) {
      final provider = _watchOptionalProvider<AnniversaryProvider>(context);
      final now = DateTime.now();
      final list = provider?.itemsAt(now) ?? const [];
      if (list.isEmpty) {
        items = [
          switch (locale) {
            AppLocale.zh => '暂无纪念日记录',
            AppLocale.en => 'No anniversaries yet',
          },
        ];
      } else {
        items = [
          for (final a in list.take(3))
            '${a.title} · ${a.daysRemainingForDate(now)}d',
        ];
      }
    } else {
      items = [
        WidgetUiCopy.anniversaryItem1,
        WidgetUiCopy.anniversaryItem2,
        WidgetUiCopy.anniversaryItem3,
      ];
    }
    return _WidgetPreviewLineList(
      lines: [
        for (final text in items)
          _WidgetPreviewLine.event(
            icon: Icons.event_available_outlined,
            text: text,
            countdown: text.contains(' · '),
          ),
      ],
    );
  }
}

class _WidgetPreviewDiaryBody extends StatelessWidget {
  const _WidgetPreviewDiaryBody();

  @override
  Widget build(BuildContext context) {
    final useRealData = _WidgetPreviewDataScope.isRealData(context);
    final locale = I18n.current;
    final List<String> items;
    if (useRealData) {
      final entries = _watchOptionalProvider<DiaryProvider>(context)?.entries;
      if (entries == null || entries.isEmpty) {
        items = [
          switch (locale) {
            AppLocale.zh => '暂无日记内容',
            AppLocale.en => 'No diary entries yet',
          },
        ];
      } else {
        items = [
          for (final e in entries.take(3))
            '${e.date.month}/${e.date.day} · ${e.titleFor(locale)}',
        ];
      }
    } else {
      items = [
        WidgetUiCopy.diaryItem1,
        WidgetUiCopy.diaryItem2,
        WidgetUiCopy.diaryItem3,
      ];
    }
    return _WidgetPreviewLineList(
      lines: [
        for (final text in items)
          _WidgetPreviewLine.event(icon: Icons.book_outlined, text: text),
      ],
    );
  }
}

class _WidgetPreviewLineList extends StatelessWidget {
  final List<_WidgetPreviewLine> lines;
  final List<({double progress, String badge})>? progressItems;

  const _WidgetPreviewLineList({
    required this.lines,
    this.progressItems,
  });

  @override
  Widget build(BuildContext context) {
    final maxLines = _WidgetPreviewDensityScope.maxLinesOf(context);
    final navigation = _WidgetPreviewListScope.navigationOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final candidates = lines.take(maxLines).toList(growable: false);
        final visible = <_WidgetPreviewLine>[];
        var usedHeight = 0.0;
        for (final line in candidates) {
          final rowHeight = line.heightFor(context, constraints.maxWidth);
          if (usedHeight + rowHeight > constraints.maxHeight) break;
          visible.add(line);
          usedHeight += rowHeight;
        }
        // Content wins over navigation. Never shrink enlarged text to fit.
        final navHeight = navigation != null && visible.length == candidates.length
            ? navigation.heightFor(context, constraints.maxWidth)
            : double.infinity;
        final showNavigation =
            navigation != null &&
            usedHeight + 10 + navHeight <= constraints.maxHeight;
        final reservedNav = showNavigation ? 10.0 + navHeight : 0.0;
        final shownBars = progressItems != null &&
                visible.length == candidates.length
            ? progressItems!.take(visible.length).toList(growable: false)
            : const <({double progress, String badge})>[];
        final badgeHeight = shownBars.isEmpty
            ? 0.0
            : _widgetPreviewTextSize(
                    context,
                    shownBars.first.badge,
                    10,
                    fontWeight: DesignTokens.fontWeightSemibold,
                    tabular: true,
                  ).height +
                  12 +
                  _WidgetPreviewProgressBar.height;
        final showProgressBars =
            shownBars.isNotEmpty &&
            usedHeight + reservedNav + badgeHeight <= constraints.maxHeight;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...visible,
            if (showProgressBars) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < shownBars.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            shownBars[i].badge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              color: _WidgetPreviewScope.of(context).metricColor,
                              fontWeight: DesignTokens.fontWeightSemibold,
                              fontFeatures: _tabularFigures,
                            ),
                          ),
                          const SizedBox(height: 4),
                          _WidgetPreviewProgressBar(
                            progress: shownBars[i].progress,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ],
            if (showNavigation) ...[
              const Spacer(),
              const SizedBox(height: 10),
              navigation,
            ],
          ],
        );
      },
    );
  }
}

class _WidgetPreviewQuickAdd extends StatelessWidget {
  // The preview's measured insets include both edges of the painted border.
  static const insets = EdgeInsets.symmetric(
    horizontal: 20.9 / 2,
    vertical: 10.9 / 2,
  );

  final String label;
  final double fontSize;
  final bool primary;

  const _WidgetPreviewQuickAdd({
    required this.label,
    this.fontSize = 11,
    this.primary = false,
  });

  double heightFor(BuildContext context, double width) {
    final height =
        _widgetPreviewTextSize(
          context,
          label,
          fontSize,
          width: width - insets.horizontal,
          maxLines: null,
          fontWeight: DesignTokens.fontWeightMedium,
        ).height +
        insets.vertical;
    return height > 24 ? height : 24;
  }

  @override
  Widget build(BuildContext context) {
    final scope = _WidgetPreviewScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final backgroundColor = primary
        ? cs.primary
        : Color.alphaBlend(
            cs.primary.withValues(alpha: 0.11),
            scope.background,
          );
    final foregroundColor = primary
        ? cs.onPrimary
        : _widgetReadableColor(backgroundColor, cs.primary);
    final border = appControlBorder(
      context,
      color: cs.primary.withValues(alpha: 0.18),
    );
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        constraints: const BoxConstraints(minHeight: 24),
        padding: insets.subtract(border.dimensions),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
          border: border,
        ),
        child: Text(
          label,
          softWrap: true,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: foregroundColor,
            fontSize: fontSize,
            fontWeight: DesignTokens.fontWeightMedium,
          ),
        ),
      ),
    );
  }
}

class _WidgetPreviewLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool showMarker;
  final bool countdown;

  const _WidgetPreviewLine({required this.icon, required this.text})
    : showMarker = false,
      countdown = false;

  const _WidgetPreviewLine.event({
    required this.icon,
    required this.text,
    this.countdown = false,
  }) : showMarker = true;

  static const _markerInset = 9.0;
  static const _pillPadding = EdgeInsets.symmetric(horizontal: 8);

  double heightFor(BuildContext context, double width) {
    final size = _widgetPreviewTextSize(
      context,
      text,
      11,
      width: width -
          19 -
          (showMarker ? _markerInset : 0) -
          (countdown ? _pillPadding.horizontal : 0),
      tabular: countdown,
      maxLines: null,
    );
    return math.max(size.height, 13.0) + 4;
  }

  @override
  Widget build(BuildContext context) {
    final scope = _WidgetPreviewScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final pill = countdown
        ? Color.alphaBlend(cs.primary.withValues(alpha: 0.11), scope.background)
        : null;
    final label = Text(
      text,
      softWrap: true,
      style: TextStyle(
        fontSize: 11,
        color: pill != null
            ? _widgetReadableColor(pill, cs.primary)
            : showMarker
            ? cs.onSurface
            : cs.onSurfaceVariant,
        fontWeight: DesignTokens.fontWeightRegular,
        fontFeatures: countdown ? _tabularFigures : null,
      ),
    );
    final row = Row(
      children: [
        Icon(icon, size: 13, color: scope.metricColor),
        const SizedBox(width: 6),
        Expanded(
          child: pill == null
              ? label
              : Container(
                  padding: _pillPadding,
                  decoration: BoxDecoration(
                    color: pill,
                    borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
                  ),
                  child: label,
                ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: showMarker
          ? Stack(
              children: [
                PositionedDirectional(
                  start: 0,
                  top: 1,
                  bottom: 1,
                  width: 0.5,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.50),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: _markerInset),
                  child: row,
                ),
              ],
            )
          : row,
    );
  }
}

class _WidgetPreviewTodoRow extends StatelessWidget {
  final String text;

  const _WidgetPreviewTodoRow({required this.text});

  Size _controlSize(BuildContext context) {
    final size = _widgetPreviewTextSize(context, '○', 13);
    return Size(
      size.width + 4 > 22 ? size.width + 4 : 22,
      size.height + 4 > 22 ? size.height + 4 : 22,
    );
  }

  double heightFor(BuildContext context, double width) {
    final control = _controlSize(context);
    final textWidth = (width - control.width - 7).clamp(0.0, double.infinity);
    final title = _widgetPreviewTextSize(
      context,
      text,
      12,
      width: textWidth,
      maxLines: null,
    );
    return control.height > title.height ? control.height : title.height;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final controlSize = _controlSize(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: controlSize.width,
          height: controlSize.height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.08),
            shape: BoxShape.circle,
          ),
          child: Text(
            '○',
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: TextStyle(
              foreground: Paint()
                ..color = _WidgetPreviewScope.of(context).metricColor
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5,
              fontSize: 13,
              fontWeight: DesignTokens.fontWeightRegular,
            ),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            softWrap: true,
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurface,
              fontWeight: DesignTokens.fontWeightRegular,
            ),
          ),
        ),
      ],
    );
  }
}

class _WidgetPreviewMetric extends StatelessWidget {
  final String value;
  final String label;
  final Color color;
  final bool inline;

  const _WidgetPreviewMetric({
    required this.value,
    required this.label,
    required this.color,
    this.inline = false,
  });

  Size _valueSize(BuildContext context) => _widgetPreviewTextSize(
    context,
    value,
    15,
    fontWeight: DesignTokens.fontWeightSemibold,
    tabular: true,
  );

  double widthFor(BuildContext context) {
    final valueWidth = _valueSize(context).width;
    final labelWidth = _widgetPreviewTextSize(context, label, 10).width;
    return inline
        ? valueWidth + 4 + labelWidth
        : (valueWidth > labelWidth ? valueWidth : labelWidth);
  }

  double heightFor(BuildContext context, double width) {
    final valueSize = _valueSize(context);
    final labelWidth = inline
        ? (width - valueSize.width - 4).clamp(0.0, double.infinity)
        : width;
    final labelHeight = _widgetPreviewTextSize(
      context,
      label,
      10,
      width: labelWidth,
      maxLines: null,
    ).height;
    return inline
        ? (valueSize.height > labelHeight ? valueSize.height : labelHeight)
        : valueSize.height + 2 + labelHeight;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final children = <Widget>[
      Text(
        value,
        style: TextStyle(
          fontSize: 15,
          fontWeight: DesignTokens.fontWeightSemibold,
          fontFeatures: _tabularFigures,
          color: color,
        ),
      ),
      if (inline) const SizedBox(width: 4) else const SizedBox(height: 2),
      Text(
        label,
        softWrap: true,
        style: TextStyle(
          fontSize: 10,
          color: cs.onSurfaceVariant,
          fontWeight: DesignTokens.fontWeightRegular,
        ),
      ),
    ];
    return inline
        ? Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              children[0],
              children[1],
              Flexible(child: children[2]),
            ],
          )
        : Column(children: children);
  }
}

class _WidgetPreviewNav extends StatelessWidget {
  final int selectedIndex;
  final Color accent;

  const _WidgetPreviewNav({required this.selectedIndex, required this.accent});

  static const _spacing = 4.0;
  static const _padding = EdgeInsets.symmetric(horizontal: 7, vertical: 3);

  double heightFor(BuildContext context, double width) {
    var runWidth = 0.0;
    var runHeight = 0.0;
    var contentHeight = 0.0;
    for (final label in WidgetUiCopy.previewNavLabels) {
      final size = _widgetPreviewTextSize(context, label, 11);
      final itemWidth = size.width + _padding.horizontal;
      if (itemWidth > width) return double.infinity;
      if (runWidth > 0 && runWidth + _spacing + itemWidth > width) {
        contentHeight += runHeight + _spacing;
        runWidth = 0;
        runHeight = 0;
      }
      runWidth += (runWidth > 0 ? _spacing : 0.0) + itemWidth;
      runHeight = math.max(runHeight, size.height + _padding.vertical);
    }
    return math.max(30.0, contentHeight + runHeight + 4);
  }

  @override
  Widget build(BuildContext context) {
    final labels = WidgetUiCopy.previewNavLabels;
    final cs = Theme.of(context).colorScheme;
    final scope = _WidgetPreviewScope.of(context);
    final fill = Color.alphaBlend(
      scope.resolvedTheme.navBackground,
      scope.background,
    );
    final selectedFill = Color.alphaBlend(
      accent.withValues(alpha: scope.resolvedTheme.dark ? 0.23 : 0.14),
      fill,
    );
    final ink = _widgetReadableColor(fill, cs.onSurfaceVariant);
    final selectedInk = _widgetReadableColor(selectedFill, accent);
    return Container(
      key: const ValueKey('widget_preview_navigation'),
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 30),
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Wrap(
        alignment: WrapAlignment.spaceEvenly,
        spacing: _spacing,
        runSpacing: _spacing,
        children: [
          for (var i = 0; i < labels.length; i++)
            Semantics(
              selected: i == selectedIndex,
              child: Container(
                padding: _padding,
                decoration: BoxDecoration(
                  color: i == selectedIndex ? selectedFill : fill,
                  borderRadius: BorderRadius.circular(DesignTokens.radiusPill),
                ),
                child: Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: DesignTokens.fontWeightRegular,
                    color: i == selectedIndex ? selectedInk : ink,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WidgetCatalogTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color color;

  const _WidgetCatalogTile({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final cardBg = Color.alphaBlend(
      surfaceStyle?.cardFillColor ?? cs.surface,
      isLiquidGlass && !isDark
          ? const Color(0xFFDFEAF7)
          : theme.scaffoldBackgroundColor,
    );
    final iconBg = Color.alphaBlend(
      color.withValues(alpha: isDark ? 0.16 : 0.10),
      cardBg,
    );
    final iconFg = _widgetReadableColor(iconBg, color, minRatio: 4.8);
    final titleColor = _widgetReadableColor(
      cardBg,
      cs.onSurface,
      minRatio: 5.0,
    );
    final subtitleColor = _widgetReadableColor(
      cardBg,
      cs.onSurfaceVariant,
      minRatio: 4.8,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(
              surfaceStyle?.smallTileRadius ?? DesignTokens.radiusControl,
            ),
          ),
          child: Icon(icon, size: 18, color: iconFg),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: DesignTokens.fontSizeSection,
                    fontWeight: DesignTokens.fontWeightSemibold,
                    color: titleColor,
                  ),
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: DesignTokens.fontWeightRegular,
                    color: subtitleColor,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
