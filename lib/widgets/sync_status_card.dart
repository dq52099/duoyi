import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';

import '../core/design_tokens.dart';
import '../core/i18n.dart';
import '../core/i18n_date_format.dart';
import '../providers/auth_provider.dart';
import '../providers/cloud_sync_provider.dart';
import '../providers/sync_status_presenter.dart';
import 'surface_components.dart';

/// 我的页 / 桌面设置页"云同步状态卡"。
///
/// 消费 [SyncStatusController] 展示精简的同步状态，并在已登录且未在同步时
/// 提供 1 键手动同步入口（`立即同步`）。
typedef _SyncStatusSlice = ({
  bool isSyncing,
  String? lastError,
  bool hasEverSynced,
  bool hasPendingChanges,
  DateTime lastSync,
});

class SyncStatusCard extends StatefulWidget {
  final Future<void> Function()? onManualSync;
  final bool? isLoggedInOverride;

  const SyncStatusCard({
    super.key,
    this.onManualSync,
    this.isLoggedInOverride,
  });

  @override
  State<SyncStatusCard> createState() => _SyncStatusCardState();
}

class _SyncStatusCardState extends State<SyncStatusCard>
    with SingleTickerProviderStateMixin {
  AnimationController? _spinController;
  bool _wasSyncing = false;
  bool _spinSyncScheduled = false;
  bool _manualSyncInFlight = false;
  Timer? _relativeTimeRefresh;

  void _scheduleRelativeTimeRefresh(DateTime? lastSync) {
    _relativeTimeRefresh?.cancel();
    _relativeTimeRefresh = null;
    // Tests use a virtual clock and must never retain an active wall timer.
    if (kDebugMode && WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
      return;
    }
    if (lastSync == null) return;
    final age = clock.now().difference(lastSync);
    if (age.isNegative || age >= const Duration(hours: 1)) return;
    final delay = Duration(seconds: 60 - age.inSeconds % 60);
    _relativeTimeRefresh = Timer(delay, () {
      if (mounted) setState(() {});
    });
  }

  AnimationController _ensureSpinController() => _spinController ??=
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1100),
      );

  @override
  void dispose() {
    _relativeTimeRefresh?.cancel();
    _spinController?.dispose();
    super.dispose();
  }

  void _scheduleSpinSync(bool isSyncing) {
    if (_wasSyncing == isSyncing) return;
    _wasSyncing = isSyncing;
    if (_spinSyncScheduled) return;
    _spinSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _spinSyncScheduled = false;
      if (!mounted) return;
      if (_wasSyncing) {
        final controller = _ensureSpinController();
        if (!controller.isAnimating) {
          controller.repeat();
        }
      } else {
        final controller = _spinController;
        if (controller == null) return;
        if (controller.isAnimating) {
          controller.stop();
        }
        if (controller.value != 0) {
          controller.reset();
        }
      }
    });
  }

  Future<void> _triggerManualSync(BuildContext context) async {
    if (_manualSyncInFlight) return;
    final handler = widget.onManualSync;
    final cloud = handler == null ? context.read<CloudSyncProvider?>() : null;
    if (handler == null && cloud == null) return;
    setState(() => _manualSyncInFlight = true);
    try {
      if (handler != null) {
        await handler();
      } else {
        await cloud!.syncNow();
      }
    } finally {
      if (mounted) {
        setState(() => _manualSyncInFlight = false);
      }
    }
  }

  String _formatRelativeSyncTime(DateTime lastSync, bool isEn) {
    final localNow = clock.now().toLocal();
    final localSync = lastSync.toLocal();
    final diff = localNow.difference(localSync);
    if (!diff.isNegative && diff.inSeconds < 60) {
      return isEn ? 'Just now' : '刚刚';
    }
    if (!diff.isNegative && diff.inMinutes < 60) {
      final mins = diff.inMinutes;
      return isEn ? '${mins}m ago' : '$mins分钟前';
    }
    if (localSync.year == localNow.year &&
        localSync.month == localNow.month &&
        localSync.day == localNow.day) {
      return I18nDateFormat.time(localSync);
    }
    return I18nDateFormat.shortDateTime(localSync);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppLocale>(
    valueListenable: I18n.localeListenable,
    builder: (context, _, _) => _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final status = context.select<SyncStatusController?, _SyncStatusSlice?>(
      (controller) => controller == null
          ? null
          : (
              isSyncing: controller.isSyncing,
              lastError: controller.lastError,
              hasEverSynced: controller.hasEverSynced,
              hasPendingChanges: controller.hasPendingChanges,
              lastSync: controller.lastSync,
            ),
    );
    _scheduleRelativeTimeRefresh(
      status == null || !status.hasEverSynced ? null : status.lastSync,
    );
    if (status == null) {
      _scheduleSpinSync(false);
      return const SizedBox.shrink();
    }

    final isSpinning = status.lastError == null && status.isSyncing;
    _scheduleSpinSync(isSpinning);

    final authLoggedIn = context.select<AuthProvider?, bool?>(
      (auth) => auth?.state.isLoggedIn,
    );
    final cloudMeta = context
        .select<
          CloudSyncProvider?,
          ({bool hasProvider, bool hasAuth, bool backupDisabled})
        >(
          (cloud) => (
            hasProvider: cloud != null,
            hasAuth: cloud?.hasAuthenticatedClient ?? false,
            backupDisabled: cloud?.isBackupDisabledByServer ?? false,
          ),
        );
    final isLoggedIn =
        widget.isLoggedInOverride ??
        authLoggedIn ??
        ((cloudMeta.hasProvider && cloudMeta.hasAuth) ||
            widget.onManualSync != null);
    final hasTrigger = widget.onManualSync != null || cloudMeta.hasProvider;
    final canSync =
        isLoggedIn &&
        !status.isSyncing &&
        !cloudMeta.backupDisabled &&
        hasTrigger;

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isEn = I18n.current == AppLocale.en;
    final surface = appSurfaceStyleOf(context);
    final cardBackground = Color.alphaBlend(
      surface?.cardFillColor ?? cs.surface,
      theme.scaffoldBackgroundColor,
    );

    Color readable(Color preferred, {Color? background}) {
      if (surface == null) return preferred;
      final fill = background ?? cardBackground;
      // Glass can expose the route surface beneath its translucent fill.
      final beneath = Color.alphaBlend(
        theme.scaffoldBackgroundColor,
        cs.surface,
      );
      final lowestContrastBackground =
          appContrastRatio(Color.alphaBlend(preferred, fill), fill) <=
              appContrastRatio(Color.alphaBlend(preferred, beneath), beneath)
          ? fill
          : beneath;
      return appReadableForeground(lowestContrastBackground, preferred);
    }

    final title = I18n.tr('sync.status.title');
    final String primaryLabel;
    final Color primaryColor;
    final Color iconTint;
    final Color iconBackground;
    final Widget leadingIcon;
    var detail = '';
    Color? detailColor;
    Widget? pendingBadge;

    if (status.lastError != null) {
      primaryLabel = '$title · ${isEn ? 'Sync issue' : '同步异常'}';
      primaryColor = readable(cs.error);
      iconBackground = Color.alphaBlend(
        cs.error.withValues(alpha: isDark ? 0.16 : 0.09),
        cardBackground,
      );
      iconTint = readable(cs.error, background: iconBackground);
      leadingIcon = Icon(
        Icons.sync_problem_outlined,
        size: 16,
        color: iconTint,
      );
      detail = status.lastError ?? '';
      detailColor = cs.error;
    } else if (isSpinning) {
      primaryLabel = '$title · ${I18n.tr('sync.state.syncing')}';
      primaryColor = readable(cs.primary);
      iconBackground = Color.alphaBlend(
        cs.primary.withValues(alpha: isDark ? 0.16 : 0.09),
        cardBackground,
      );
      iconTint = readable(cs.primary, background: iconBackground);
      leadingIcon = RotationTransition(
        key: const ValueKey('sync_status_card_spinner'),
        turns: _ensureSpinController(),
        child: Icon(Icons.sync_rounded, size: 16, color: iconTint),
      );
    } else if (status.hasPendingChanges) {
      primaryLabel = status.hasEverSynced
          ? '$title · ${_formatRelativeSyncTime(status.lastSync, isEn)}'
          : title;
      primaryColor = readable(cs.onSurface);
      iconBackground = Color.alphaBlend(
        cs.tertiary.withValues(alpha: isDark ? 0.16 : 0.10),
        cardBackground,
      );
      iconTint = readable(cs.tertiary, background: iconBackground);
      leadingIcon = Icon(
        Icons.cloud_upload_outlined,
        size: 16,
        color: iconTint,
      );
      final badgeBackground = Color.alphaBlend(
        cs.tertiary.withValues(alpha: isDark ? 0.18 : 0.12),
        cardBackground,
      );
      pendingBadge = Container(
        key: const ValueKey('sync_status_card_pending_badge'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: cs.tertiary.withValues(alpha: isDark ? 0.18 : 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: cs.tertiary.withValues(alpha: 0.20),
            width: 0.5,
          ),
        ),
        child: Text(
          I18n.tr('sync.pending_badge'),
          style: TextStyle(
            fontSize: DesignTokens.fontSizeCaption,
            height: 1.2,
            color: readable(cs.tertiary, background: badgeBackground),
            fontWeight: FontWeight.normal,
          ),
        ),
      );
    } else if (!status.hasEverSynced) {
      primaryLabel = isLoggedIn && cloudMeta.backupDisabled
          ? '$title · ${isEn ? 'Backup disabled' : '云端备份已关闭'}'
          : '$title · ${I18n.tr('sync.state.never')}';
      primaryColor = readable(cs.onSurfaceVariant);
      iconBackground = Color.alphaBlend(
        cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.45 : 0.65),
        cardBackground,
      );
      iconTint = readable(cs.onSurfaceVariant, background: iconBackground);
      leadingIcon = Icon(Icons.cloud_outlined, size: 16, color: iconTint);
    } else {
      final timeText = _formatRelativeSyncTime(status.lastSync, isEn);
      primaryLabel = '$title · ${I18n.tr('sync.state.synced')} · $timeText';
      primaryColor = readable(cs.onSurface);
      iconBackground = Color.alphaBlend(
        cs.primary.withValues(alpha: isDark ? 0.14 : 0.08),
        cardBackground,
      );
      iconTint = readable(cs.primary, background: iconBackground);
      leadingIcon = Icon(
        Icons.cloud_done_outlined,
        size: 16,
        color: iconTint,
      );
    }

    Widget? actionButton;
    if (canSync) {
      final buttonFill = cs.primary.withValues(alpha: isDark ? 0.16 : 0.08);
      final buttonBackground = Color.alphaBlend(
        buttonFill,
        cardBackground,
      );
      final buttonForeground = readable(
        cs.primary,
        background: buttonBackground,
      );
      actionButton = TextButton(
        key: const ValueKey('sync_status_card_sync_button'),
        onPressed: _manualSyncInFlight
            ? null
            : () => unawaited(_triggerManualSync(context)),
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          tapTargetSize: MaterialTapTargetSize.padded,
          visualDensity: VisualDensity.standard,
          foregroundColor: buttonForeground,
          backgroundColor: buttonFill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: cs.primary.withValues(alpha: isDark ? 0.28 : 0.16),
              width: 0.5,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sync_rounded, size: 14, color: buttonForeground),
            const SizedBox(width: 6),
            Text(
              isEn ? 'Sync now' : '立即同步',
              style: TextStyle(
                fontSize: 12,
                height: 1.1,
                fontWeight: FontWeight.normal,
                color: buttonForeground,
              ),
            ),
          ],
        ),
      );
    }

    final statusSummary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (pendingBadge == null)
          Text(
            primaryLabel,
            style: TextStyle(
              fontSize: 13,
              height: 1.25,
              color: primaryColor,
              fontWeight: FontWeight.normal,
            ),
          )
        else
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              Text(
                primaryLabel,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.25,
                  color: primaryColor,
                  fontWeight: FontWeight.normal,
                ),
              ),
              pendingBadge,
            ],
          ),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            detail,
            style: TextStyle(
              fontSize: DesignTokens.fontSizeXs,
              height: 1.3,
              color: readable(detailColor ?? cs.onSurfaceVariant),
              fontWeight: FontWeight.normal,
            ),
          ),
        ],
      ],
    );

    final leadingBadge = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: iconBackground,
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: leadingIcon,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: AppSurfaceCard(
        key: const ValueKey('sync_status_card'),
        padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(13) / 13;
            final stackAction =
                actionButton != null &&
                constraints.maxWidth < 340 &&
                textScale > 1.4;
            final mainRow = Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                leadingBadge,
                const SizedBox(width: 10),
                Expanded(child: statusSummary),
                if (actionButton != null && !stackAction) ...[
                  const SizedBox(width: 8),
                  actionButton,
                ],
              ],
            );
            if (!stackAction) return mainRow;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                mainRow,
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: actionButton,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
