import 'dart:io' show Directory, File;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../core/app_update_ui_copy.dart';
import '../core/app_version.dart';
import '../core/brand_strings.dart';
import '../core/design_tokens.dart';
import '../core/desktop_tokens.dart';
import '../core/i18n.dart';
import '../core/weekly_review_summary.dart';
import '../providers/todo_provider.dart';
import '../providers/habit_provider.dart';
import '../providers/pomodoro_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/user_provider.dart';
import '../providers/notification_service.dart';
import '../providers/auth_provider.dart';
import '../providers/app_lock_provider.dart';
import '../providers/preferences_provider.dart';
import '../providers/achievement_provider.dart';
import '../services/ai_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../services/app_update_installer.dart';
import '../services/app_update_service.dart';
import '../services/web_page_reload.dart';
import '../widgets/brand_background.dart';
import '../widgets/cached_avatar_image.dart';
import '../widgets/force_update_gate.dart';
import '../core/account_ui_copy.dart';
import '../services/account_local_data_cleaner.dart';
import '../services/settings_action_origin.dart';
import '../providers/sync_status_presenter.dart';
import '../widgets/account_status_chip.dart';
import '../widgets/surface_components.dart';
import '../widgets/sync_status_card.dart';
import '../widgets/weekly_review_body.dart';
import 'theme_picker_screen.dart';
import 'login_screen.dart';
import 'announcements_screen.dart';
import 'feedback_screen.dart';
import 'note_screen.dart';
import 'statistics_screen.dart';
import 'time_audit_screen.dart';
import 'pomodoro_screen.dart';
import 'countdown_screen.dart';
import 'anniversary_screen.dart' as anniversary;
import 'diary_screen.dart';
import 'goal_screen.dart';
import 'course_schedule_screen.dart';
import 'almanac_screen.dart';
import 'admin_screen.dart';
import 'achievements_screen.dart';
import 'backup_screen.dart';
import 'lock_settings_screen.dart';
import 'export_screen.dart';
import 'search_screen.dart';
import 'ai_history_screen.dart';
import 'preferences_screen.dart';
import 'integrations_screen.dart';
import 'share_screen.dart';
import 'sync_conflict_log_screen.dart';
import 'profile_screen.dart';
import 'more_apps_screen.dart';
import 'notification_history_screen.dart';

const double _mineHeaderCompactHeight = 102;
const double _mineHeaderRegularHeight = 84;

typedef _MineThemeSlice = ({BrandStrings strings, String brandName});

typedef _MineAuthSlice = ({
  String? userId,
  String? username,
  String? displayName,
  String? avatar,
  int coinBalance,
  bool isLoggedIn,
  bool isAdmin,
});

typedef _MineHeaderProfileSlice = ({
  String username,
  String displayName,
  String avatarUrl,
  String avatarInitials,
});

typedef _MineStatsProfileSlice = ({int currentStreak, int productivityScore});

class _MineFeedbackText extends StatelessWidget {
  const _MineFeedbackText(this.message);

  final ValueGetter<String> message;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppLocale>(
    valueListenable: I18n.localeListenable,
    builder: (context, _, _) => Text(message()),
  );
}

class MineScreen extends StatefulWidget implements LocaleStatePreservingRoute {
  final List<int>? visibleBottomNavTabs;
  final bool useShellBackground;

  const MineScreen({
    super.key,
    this.visibleBottomNavTabs,
    this.useShellBackground = false,
  });

  @override
  State<MineScreen> createState() => _MineScreenState();
}

class _MineScreenState extends State<MineScreen> {
  List<int>? get visibleBottomNavTabs => widget.visibleBottomNavTabs;
  bool get useShellBackground => widget.useShellBackground;
  bool _updateDialogActive = false;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) {
        final theme = context.select<ThemeProvider, _MineThemeSlice>(
          (provider) => (
            strings: provider.brand.strings,
            brandName: provider.brand.localizedName,
          ),
        );
        final s = theme.strings;
        final cs = Theme.of(context).colorScheme;
        final routeBackground = Theme.of(context).brightness == Brightness.dark
            ? cs.surface
            : cs.surfaceContainerLowest;
        final scaffoldBackground = useShellBackground
            ? Colors.transparent
            : routeBackground;
        final toolbarBackground = useShellBackground
            ? Colors.transparent
            : routeBackground.withValues(alpha: 0.96);

        final mineHeader = _MineHeaderSection(
          actionContext: context,
          onShowAvatarPreview: _showAvatarPreview,
          onPickAndSaveAvatar: _pickAndSaveAvatar,
          onConfirmLogout: _confirmLogout,
          onOpenProfileEditor: _openProfileEditor,
        );

        final mineStats = _MineStatsSection();

        final aiAssistant = _MineAiAssistantSection();
        final isWidescreen =
            MediaQuery.widthOf(context) >= DesktopTokens.breakpointTwoColumn;
        final tileColumns = isWidescreen ? 2 : 1;
        final mineMenuOrderKey = context.select<PreferencesProvider?, String>(
          (p) => (p?.mineMenuOrder ?? PreferencesProvider.defaultMineMenuOrder)
              .join(','),
        );
        final mineMenuOrder = mineMenuOrderKey
            .split(',')
            .map(int.parse)
            .toList(growable: false);
        Widget capped(Widget child) => isWidescreen
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: DesktopTokens.secondaryMaxContentWidth,
                  ),
                  child: child,
                ),
              )
            : child;

        return Scaffold(
          backgroundColor: scaffoldBackground,
          appBar: AppBar(
            title: Text(s.mineTitle),
            backgroundColor: toolbarBackground,
            surfaceTintColor: Colors.transparent,
            actions: [
              IconButton(
                key: const ValueKey('mine_sort_menu_button'),
                tooltip: _mineSortMenuLabel(locale),
                icon: const Icon(Icons.swap_vert),
                onPressed: () => _showMineMenuSortSheet(context),
              ),
              IconButton(
                tooltip: I18n.tr('quick.menu.search'),
                icon: const Icon(Icons.search),
                onPressed: () =>
                    _openBrandedRoute(context, const SearchScreen()),
              ),
            ],
          ),
          body: ListView.builder(
            key: const PageStorageKey<String>('mine_screen_list'),
            restorationId: 'mine_screen_list',
            // Header, metrics, assistant and menu cards isolate their own paint.
            addRepaintBoundaries: false,
            itemCount: 10,
            itemBuilder: (context, index) {
              final slotIndex = (index >= 4 && index < 10)
                  ? mineMenuOrder[index - 4]
                  : index;
              Widget buildSlot() {
                switch (slotIndex) {
                case 0:
                  return capped(mineHeader);
                case 1:
                  return capped(mineStats);
                case 2:
                  return capped(aiAssistant);
                case 3:
                  return const SizedBox(height: 14);
                case 4:
                  return capped(
                      _TileGroup(
                        columns: tileColumns,
                        title: I18n.tr('mine.group.action_plan'),
                        icon: Icons.explore_outlined,
                        children: [
                          _Tile(
                            icon: Icons.flag_circle_outlined,
                            label: I18n.tr('goal.title'),
                            color: cs.primary,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const BrandRouteSurface(child: GoalScreen()),
                              ),
                            ),
                          ),
                          _Tile(
                            icon: Icons.timer_outlined,
                            label: I18n.tr('mine.tile.pomodoro'),
                            color: cs.mineAmber,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const BrandRouteSurface(
                                  child: PomodoroScreen(useShellBackground: true),
                                ),
                              ),
                            ),
                          ),
                          _Tile(
                            icon: Icons.apps_outlined,
                            label: I18n.tr('mine.tile.more_apps'),
                            onTap: () => _openMoreApplications(context),
                          ),
                        ],
                      ),
                  );
                case 5:
                  return capped(_MineRecordReviewGroup(columns: tileColumns));
                case 6:
                  return capped(
                      _TileGroup(
                        columns: tileColumns,
                        title: I18n.tr('mine.group.schedule'),
                        icon: Icons.calendar_today_outlined,
                        children: [
                          _Tile(
                            icon: Icons.school_outlined,
                            label: I18n.tr('mine.tile.courses'),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const BrandRouteSurface(
                                  child: CourseScheduleScreen(),
                                ),
                              ),
                            ),
                          ),
                          _Tile(
                            icon: Icons.calendar_month_outlined,
                            label: I18n.tr('today.almanac.title'),
                            color: cs.primary,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const BrandRouteSurface(
                                  child: AlmanacScreen(
                                    initialMode: AlmanacEntryMode.calendar,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          _Tile(
                            icon: Icons.hourglass_bottom_outlined,
                            label: I18n.tr('countdown.title'),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const BrandRouteSurface(
                                  child: CountdownScreen(),
                                ),
                              ),
                            ),
                          ),
                          _Tile(
                            icon: Icons.event_available_outlined,
                            label: I18n.tr('anniversary.title'),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const BrandRouteSurface(
                                  child: anniversary.MemorialAnniversaryScreen(),
                                ),
                              ),
                            ),
                          ),
                          _Tile(
                            icon: Icons.cake_outlined,
                            label: I18n.tr('anniversary.birthday'),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const BrandRouteSurface(
                                  child: anniversary.BirthdayScreen(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                  );
                case 7:
                  return capped(
                      _TileGroup(
                        columns: tileColumns,
                        title: I18n.tr('mine.group.personal'),
                        icon: Icons.tune_outlined,
                        children: [
                          _Tile(
                            icon: Icons.palette_outlined,
                            label: s.mineThemeLabel,
                            color: cs.primary,
                            trailing: Text(
                              theme.brandName,
                              style: TextStyle(
                                color: cs.onSurface.withValues(alpha: 0.66),
                                fontSize: 12.5,
                              ),
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const BrandRouteSurface(
                                  child: ThemePickerScreen(),
                                ),
                              ),
                            ),
                          ),
                          _Tile(
                            icon: Icons.tune,
                            label: I18n.tr('preferences.title'),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const BrandRouteSurface(
                                  child: PreferencesScreen(),
                                ),
                              ),
                            ),
                          ),
                          _Tile(
                            icon: Icons.lock_outline,
                            label: I18n.tr('app_lock.title'),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const BrandRouteSurface(
                                  child: LockSettingsScreen(),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                  );
                case 8:
                  return capped(
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // 云同步状态卡：上次同步时间 / 进行中 / 未同步角标 / 失败原因
                          // 与自动重试提示，紧贴"数据协作"分组（含同步冲突记录入口）上方。
                          const SyncStatusCard(),
                          _TileGroup(
                            columns: tileColumns,
                            title: I18n.tr('mine.group.data'),
                            icon: Icons.hub_outlined,
                            children: [
                              _Tile(
                                icon: Icons.groups_2_outlined,
                                label: I18n.tr('share.title'),
                                color: cs.primary,
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const BrandRouteSurface(
                                      child: ShareScreen(),
                                    ),
                                  ),
                                ),
                              ),
                              _Tile(
                                icon: Icons.extension_outlined,
                                label: I18n.tr('mine.tile.integrations'),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const BrandRouteSurface(
                                      child: IntegrationsScreen(),
                                    ),
                                  ),
                                ),
                              ),
                              _Tile(
                                icon: Icons.sync_problem_outlined,
                                label: I18n.tr('sync_conflict.title'),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const BrandRouteSurface(
                                      child: SyncConflictLogScreen(),
                                    ),
                                  ),
                                ),
                              ),
                              _Tile(
                                icon: Icons.event_note_outlined,
                                label: I18n.tr('export.title'),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const BrandRouteSurface(
                                      child: ExportScreen(),
                                    ),
                                  ),
                                ),
                              ),
                              _Tile(
                                icon: Icons.backup_outlined,
                                label: I18n.tr('mine.tile.backup'),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const BrandRouteSurface(
                                      child: BackupScreen(
                                        initialMode: BackupEntryMode.backup,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              _Tile(
                                icon: Icons.restore_outlined,
                                label: I18n.tr('mine.tile.restore'),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const BrandRouteSurface(
                                      child: BackupScreen(
                                        initialMode: BackupEntryMode.restore,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                  );
                case 9:
                  return capped(
                    _MineNotificationSupportGroup(
                      columns: tileColumns,
                      updateDialogActive: _updateDialogActive,
                      aboutLabel: s.mineAboutLabel,
                      onOpenNotificationHistory: _openNotificationHistory,
                      onOpenNotificationSettings: _openNotificationSettings,
                      onOpenFeedback: _openFeedback,
                      onShowUpdateDialog: _showUpdateDialog,
                      onAbout: _aboutDialog,
                    ),
                  );
                }
                return const SizedBox.shrink();
              }

              final item = buildSlot();
              return index == 9
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 32),
                      child: item,
                    )
                  : item;
            },
          ),
        );
      },
    );
  }

  void _openProfileEditor(BuildContext context, {bool avatarOnly = false}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BrandRouteSurface(
          remountOnLocaleChange: false,
          child: ProfileScreen(openAvatarSheetOnStart: avatarOnly),
        ),
      ),
    );
  }

  String _mineSortMenuLabel(AppLocale locale) =>
      locale == AppLocale.en ? 'Sort menu' : '菜单排序';

  void _showMineMenuSortSheet(BuildContext context) {
    showAppModalSheet<void>(
      context: context,
      builder: (_) => const _MineMenuSortSheet(),
    );
  }

  // A disposed dialog can leave its popped Future unresolved. Keep the
  // interaction guard on its originating view so it cannot block a new page.
  static final Expando<Object> _logoutOperations = Expando<Object>();

  Future<void> _confirmLogout(BuildContext context) async {
    if (!context.mounted || _logoutOperations[context] != null) return;
    final actionOrigin = SettingsActionOrigin(context);
    if (!actionOrigin.isCurrent()) return;
    final auth = context.read<AuthProvider>();
    final lock = context.read<AppLockProvider?>();
    final updater = context.read<AppUpdateService?>();
    final originUserProvider = context.read<UserProvider>();
    final ownerRoute = ModalRoute.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final originGeneration = AccountLocalDataCleaner.accountDataGeneration;
    final originUserId = auth.state.userId;
    final originIsLoggedIn = auth.state.isLoggedIn;
    final originSessionGeneration = auth.sessionGeneration;
    if (!originIsLoggedIn) return;

    AuthSessionLease? sessionLease;
    try {
      sessionLease = auth.captureSessionLease();
    } catch (e) {
      if (ownerRoute != null && !ownerRoute.isCurrent) return;
      messenger?.showSnackBar(
        SnackBar(
          content: _MineFeedbackText(() => AccountUiCopy.formatError(e)),
        ),
      );
      return;
    }

    final operation = Object();
    _logoutOperations[context] = operation;
    try {
      ModalRoute<dynamic>? selectedDialog;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (dialogCtx, locale, _) => AppDialog(
            icon: const Icon(Icons.logout),
            title: Text(I18n.tr('mine.logout.confirm_title')),
            content: Text(
              I18n.tr('mine.logout.confirm_content'),
              style: TextStyle(
                fontSize: MediaQuery.sizeOf(dialogCtx).width < 360
                    ? 12.0
                    : 14.0,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  final route = ModalRoute.of(ctx);
                  if (!ctx.mounted ||
                      route == null ||
                      !route.isActive ||
                      !route.isCurrent) {
                    return;
                  }
                  selectedDialog = route;
                  Navigator.pop(ctx, false);
                },
                child: Text(I18n.tr('action.cancel')),
              ),
              FilledButton(
                onPressed: () {
                  final route = ModalRoute.of(ctx);
                  if (!ctx.mounted ||
                      route == null ||
                      !route.isActive ||
                      !route.isCurrent ||
                      !actionOrigin.isCurrent(checkRoute: false)) {
                    return;
                  }
                  selectedDialog = route;
                  Navigator.pop(ctx, true);
                },
                style: appSecondaryFilledButtonStyle(ctx),
                child: Text(I18n.tr('auth.logout')),
              ),
            ],
          ),
        ),
      );
      await selectedDialog?.completed;
      if (confirmed != true || !context.mounted) return;
      if (!actionOrigin.isCurrent()) return;
      if (ownerRoute != null && !ownerRoute.isCurrent) return;

      final isCurrentSession =
          AccountLocalDataCleaner.isCurrentAccountDataGeneration(
            originGeneration,
          ) &&
          auth.state.userId == originUserId &&
          auth.state.isLoggedIn == originIsLoggedIn &&
          auth.isSessionLeaseCurrent(sessionLease);

      if (!isCurrentSession) {
        messenger?.showSnackBar(
          SnackBar(
            content: _MineFeedbackText(
              () => AccountUiCopy.accountChanged,
            ),
          ),
        );
        return;
      }

      var cleanupFailed = false;
      try {
        await auth.logout();
      } catch (_) {
        cleanupFailed = true;
      }
      if (!context.mounted || (ownerRoute != null && !ownerRoute.isCurrent)) {
        return;
      }
      // Logout intentionally invalidates its starting lease and local data.
      // Feedback still belongs to the original view and provider instances.
      if (!identical(context.read<AuthProvider>(), auth) ||
          !identical(context.read<UserProvider>(), originUserProvider) ||
          !identical(
            context.read<PreferencesProvider?>(),
            actionOrigin.preferences,
          ) ||
          !identical(context.read<AppLockProvider?>(), lock) ||
          !identical(context.read<AppUpdateService?>(), updater) ||
          lock?.isLocked == true ||
          updater?.mustUpdate == true ||
          auth.isAccountTransitionInProgress ||
          (auth.sessionGeneration != originSessionGeneration &&
              auth.sessionGeneration != originSessionGeneration + 1)) {
        return;
      }
      if (auth.state.isLoggedIn) {
        if (auth.state.userId != originUserId) return;
        messenger?.showSnackBar(
          SnackBar(
            content: _MineFeedbackText(
              () => AccountUiCopy.feedbackLogoutFailed,
            ),
          ),
        );
        return;
      }
      messenger?.showSnackBar(
        SnackBar(
          content: _MineFeedbackText(
            () => cleanupFailed
                ? I18n.tr('mine.logout.cleanup_failed')
                : I18n.tr('mine.logout.done'),
          ),
        ),
      );
    } finally {
      if (identical(_logoutOperations[context], operation)) {
        _logoutOperations[context] = null;
      }
    }
  }

  Future<void> _pickAndSaveAvatar(BuildContext context) async {
    if (!context.mounted) return;
    final actionOrigin = SettingsActionOrigin(context);
    if (!actionOrigin.isCurrent()) return;
    final auth = context.read<AuthProvider>();
    final userProvider = context.read<UserProvider>();
    final ownerRoute = ModalRoute.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final originGeneration = AccountLocalDataCleaner.accountDataGeneration;
    final originUserId = auth.state.userId;
    final originIsLoggedIn = auth.state.isLoggedIn;
    AuthSessionLease? sessionLease;
    var startupComplete = false;

    bool isCurrentAvatarFlow() {
      if (!context.mounted ||
          !actionOrigin.isCurrent() ||
          !identical(context.read<UserProvider>(), userProvider) ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(
            originGeneration,
          )) {
        return false;
      }
      if (auth.state.userId != originUserId) return false;
      if (auth.state.isLoggedIn != originIsLoggedIn) return false;
      if (sessionLease != null && !auth.isSessionLeaseCurrent(sessionLease)) {
        return false;
      }
      if (originIsLoggedIn && sessionLease == null) {
        return false;
      }
      return true;
    }

    try {
      if (originIsLoggedIn) {
        sessionLease = auth.captureSessionLease();
      }
      startupComplete = true;
      final file = await openFile(
        acceptedTypeGroups: [
          XTypeGroup(
            label: I18n.tr('mine.avatar.title'),
            extensions: ['jpg', 'jpeg', 'png', 'webp', 'gif'],
            mimeTypes: ['image/jpeg', 'image/png', 'image/webp', 'image/gif'],
          ),
        ],
      );
      if (file == null || !isCurrentAvatarFlow()) return;
      if (auth.state.isLoggedIn) {
        final bytes = await file.readAsBytes();
        if (!isCurrentAvatarFlow()) return;
        if (bytes.isEmpty) {
          throw Exception(I18n.tr('profile.avatar.file_empty'));
        }
        if (bytes.length > 3 * 1024 * 1024) {
          throw Exception(I18n.tr('profile.avatar.too_large'));
        }
        await auth.uploadAvatarBytes(
          filename: file.name,
          bytes: bytes,
          sessionLease: sessionLease,
        );
        if (!isCurrentAvatarFlow()) return;
        final state = auth.state;
        await userProvider.updateProfile(
          username: _firstNonEmpty([
            state.username,
            userProvider.profile.username,
            I18n.tr('profile.default_user'),
          ]),
          displayName: state.displayName ?? '',
          email: state.email ?? '',
          emailVerified: state.emailVerified,
          avatarUrl: state.avatar ?? '',
          bio: state.bio ?? '',
        );
      } else {
        final storedPath = await _copyLocalAvatarFile(file);
        if (!isCurrentAvatarFlow()) return;
        final profile = userProvider.profile;
        await userProvider.updateProfile(
          username: profile.username,
          avatarInitials: profile.avatarInitials,
          displayName: profile.displayName,
          email: profile.email,
          emailVerified: profile.emailVerified,
          avatarUrl: storedPath,
          bio: profile.bio,
        );
      }
      if (!isCurrentAvatarFlow()) return;
      if (ownerRoute != null && !ownerRoute.isCurrent) return;
      messenger?.showSnackBar(
        SnackBar(
          content: _MineFeedbackText(() => AccountUiCopy.feedbackAvatarSaved),
        ),
      );
    } catch (e) {
      if (!startupComplete) {
        final isCurrentStartupContext =
            context.mounted &&
            actionOrigin.isCurrent() &&
            AccountLocalDataCleaner.isCurrentAccountDataGeneration(
              originGeneration,
            ) &&
            auth.state.userId == originUserId &&
            auth.state.isLoggedIn == originIsLoggedIn &&
            (ownerRoute == null || ownerRoute.isCurrent);
        if (!isCurrentStartupContext) return;
        messenger?.showSnackBar(
          SnackBar(
            content: _MineFeedbackText(
              () =>
                  '${I18n.tr('profile.avatar.save_failed_prefix')}${AccountUiCopy.formatError(e)}',
            ),
          ),
        );
        return;
      }
      if (!isCurrentAvatarFlow() ||
          (ownerRoute != null && !ownerRoute.isCurrent)) {
        return;
      }
      messenger?.showSnackBar(
        SnackBar(
          content: _MineFeedbackText(
            () =>
                '${I18n.tr('profile.avatar.save_failed_prefix')}${AccountUiCopy.formatError(e)}',
          ),
        ),
      );
    }
  }

  void _showAvatarPreview(BuildContext context) {
    if (!context.mounted) return;
    final actionOrigin = SettingsActionOrigin(context);
    if (!actionOrigin.isCurrent()) return;
    final auth = context.read<AuthProvider>();
    final userProvider = context.read<UserProvider>();
    final profile = userProvider.profile;
    final originGeneration = AccountLocalDataCleaner.accountDataGeneration;
    final originUserId = auth.state.userId;
    final originIsLoggedIn = auth.state.isLoggedIn;
    AuthSessionLease? originSessionLease;
    try {
      if (originIsLoggedIn) {
        originSessionLease = auth.captureSessionLease();
      }
    } catch (_) {
      originSessionLease = null;
    }

    final displayName = auth.state.isLoggedIn
        ? _firstNonEmpty([
            auth.state.displayName,
            auth.state.username,
            profile.displayName,
            profile.username,
          ])
        : _firstNonEmpty([profile.displayName, profile.username]);
    final avatar = auth.state.isLoggedIn
        ? _firstNonEmpty([
            auth.state.avatar,
            profile.avatarUrl,
            profile.avatarInitials,
          ])
        : _firstNonEmpty([profile.avatarUrl, profile.avatarInitials]);

    bool isCurrentPreviewAccount() {
      if (!context.mounted) return false;
      if (!actionOrigin.isCurrent(checkRoute: false) ||
          !identical(context.read<UserProvider>(), userProvider)) {
        return false;
      }
      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(
        originGeneration,
      )) {
        return false;
      }
      if (auth.state.userId != originUserId) return false;
      if (auth.state.isLoggedIn != originIsLoggedIn) return false;
      if (originSessionLease != null &&
          !auth.isSessionLeaseCurrent(originSessionLease)) {
        return false;
      }
      if (originIsLoggedIn && originSessionLease == null) return false;
      return true;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AvatarPreviewScreen(
          avatar: avatar,
          displayName: displayName,
          cacheKey: _avatarCacheKey(avatar, auth.state.userId),
          canEdit: isCurrentPreviewAccount,
          onEdit: () {
            if (!isCurrentPreviewAccount()) return;
            _pickAndSaveAvatar(context);
          },
        ),
      ),
    );
  }

  Future<void> _showUpdateDialog(
    BuildContext context,
    AppUpdateService u,
  ) async {
    if (!mounted || !context.mounted || _updateDialogActive || u.checking) {
      return;
    }
    final origin = SettingsActionOrigin(context);
    bool isCurrent() =>
        origin.isCurrent() && identical(context.read<AppUpdateService?>(), u);
    if (!isCurrent()) return;
    setState(() => _updateDialogActive = true);
    final notesScrollController = ScrollController();
    try {
      await u.checkNow();
      if (!mounted || !context.mounted || !isCurrent()) return;
      final navigator = Navigator.of(context, rootNavigator: true);
      final route = DialogRoute<void>(
        context: context,
        themes: InheritedTheme.capture(from: context, to: navigator.context),
        barrierDismissible: !u.mustUpdate,
        builder: (ctx) => ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (dialogCtx, locale, _) => Consumer<AppUpdateService>(
            builder: (context, updater, _) {
              final cs = Theme.of(context).colorScheme;
              final notes = updater.latestNotesForDisplay;
              final canInstall =
                  updater.hasUpdate &&
                  (updater.latestUrl != null ||
                      updater.hasDownloadedInstaller) &&
                  AppUpdateInstaller.supportsInstall;
              final primaryStyle = FilledButton.styleFrom(
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    DesignTokens.radiusControlIos,
                  ),
                ),
              );

              // The translations are inline prefixes. The card uses captions.
              String caption(String prefix) =>
                  prefix.replaceFirst(RegExp(r'[:：]\s*$'), '');

              String? status;
              if (updater.hasUpdate) {
                status = kIsWeb
                    ? I18n.tr('mine.update.web_available')
                    : I18n.tr('mine.update.available');
              } else if (updater.error == null && !updater.checking) {
                status = I18n.tr('mine.update.up_to_date');
              }

              String? progressLabel;
              if (updater.installing) {
                progressLabel = I18n.tr('mine.update.installing');
              } else if (updater.downloading) {
                final progress = updater.downloadProgress;
                if (progress == null) {
                  progressLabel = I18n.tr('mine.update.downloading');
                } else {
                  final percent = (progress * 100).clamp(0, 100);
                  progressLabel =
                      "${I18n.tr('mine.update.downloading_progress_prefix')}"
                      "${percent.toStringAsFixed(0)}%";
                }
              } else if (updater.checking) {
                progressLabel = I18n.tr('mine.update.checking');
              }

              final blockedReason = updater.forceUpdateBlockedReason;
              final missingPackage = blockedReason == null
                  ? I18n.tr('mine.update.package_missing_message')
                  : "${I18n.tr('mine.update.package_broken_prefix')}"
                        "$blockedReason"
                        "${I18n.tr('mine.update.package_broken_suffix')}";

              return PopScope(
                canPop: kIsWeb || (!updater.mustUpdate && !updater.busy),
                child: AppDialog(
                  title: Text(
                    I18n.tr(
                      updater.mustUpdate
                          ? 'mine.update.required_title'
                          : 'mine.update.check_title',
                    ),
                  ),
                  // Give AlertDialog an intrinsic width before the responsive
                  // version strip lays out within the dialog's actual bounds.
                  content: SizedBox(
                    width: MediaQuery.sizeOf(context).width,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        UpdateVersionCard(
                          updater: updater,
                          currentLabel: caption(
                            I18n.tr('mine.update.current_version_prefix'),
                          ),
                          latestLabel: caption(
                            I18n.tr('mine.update.remote_version_prefix'),
                          ),
                          minimumLabel: kIsWeb
                              ? null
                              : caption(
                                  I18n.tr('mine.update.min_supported_prefix'),
                                ),
                          status: status,
                        ),
                        if (updater.mustUpdate)
                          AppInfoBanner(
                            icon: Icons.system_update_alt_rounded,
                            title: I18n.tr('mine.update.force_banner_title'),
                            message: I18n.tr(
                              'mine.update.force_banner_message',
                            ),
                            color: cs.error,
                          ),
                        if (updater.error != null)
                          UpdateErrorCard(
                            message: AccountUiCopy.formatError(updater.error),
                          ),
                        if (progressLabel != null)
                          UpdateProgressCard(
                            updater: updater,
                            label: progressLabel,
                          )
                        else if (updater.hasDownloadedInstaller &&
                            !updater.busy)
                          Center(
                            child: UpdateStatusPill(
                              icon: Icons.check_circle_outline_rounded,
                              label: AppUpdateUiCopy.downloadedReadyHint(),
                            ),
                          ),
                        if (notes.isNotEmpty)
                          UpdateReleaseNotes(
                            heading: I18n.tr('mine.update.notes'),
                            notes: notes,
                            controller: notesScrollController,
                            compact: true,
                          ),
                        if (!kIsWeb &&
                            updater.hasUpdate &&
                            updater.latestAssetName != null)
                          _UpdatePackageInfo(
                            assetName: updater.latestAssetName!,
                            fileSizeBytes: updater.latestFileSizeBytes,
                          ),
                        if (!kIsWeb &&
                            (updater.mustUpdate || updater.hasUpdate) &&
                            updater.latestUrl == null &&
                            !updater.hasDownloadedInstaller)
                          AppInfoBanner(
                            icon: Icons.link_off_outlined,
                            title: I18n.tr('mine.update.package_missing_title'),
                            message: missingPackage,
                            color: cs.error,
                          ),
                      ],
                    ),
                  ),
                  actions: [
                    if (updater.downloading)
                      TextButton(
                        onPressed: updater.cancelDownload,
                        child: Text(AppUpdateUiCopy.cancelDownload()),
                      )
                    else if (!updater.mustUpdate)
                      TextButton(
                        onPressed: !kIsWeb && updater.busy
                            ? null
                            : () => Navigator.pop(ctx),
                        child: Text(I18n.tr('action.close')),
                      )
                    else if (!canInstall && !updater.installing)
                      TextButton(
                        onPressed: updater.busy ? null : updater.checkNow,
                        child: Text(AppUpdateUiCopy.recheckUpdate()),
                      ),
                    if (kIsWeb)
                      FilledButton(
                        style: primaryStyle,
                        onPressed: () => reloadWebPage(),
                        child: Text(I18n.tr('mine.update.web_refresh')),
                      )
                    else if (canInstall && !updater.downloading)
                      FilledButton.icon(
                        style: primaryStyle,
                        onPressed: updater.busy
                            ? null
                            : () async {
                                await updater.downloadAndInstallLatest();
                                if (!context.mounted) return;
                                if (updater.error != null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        AccountUiCopy.formatError(
                                          updater.error,
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              },
                        icon: Icon(
                          updater.hasDownloadedInstaller
                              ? Icons.install_mobile_rounded
                              : Icons.download_for_offline_outlined,
                        ),
                        label: Text(
                          I18n.tr(
                            updater.hasDownloadedInstaller
                                ? 'mine.update.install_downloaded'
                                : 'mine.update.download_and_install',
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await navigator.push(route);
      await route.completed;
    } finally {
      notesScrollController.dispose();
      if (mounted) setState(() => _updateDialogActive = false);
    }
  }

  Future<void> _openNotificationSettings(BuildContext context) async {
    _openBrandedRoute(context, const NotificationSettingsScreen());
  }

  void _openMoreApplications(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BrandRouteSurface(
          child: MoreApplicationsScreen(
            visibleBottomNavTabs: visibleBottomNavTabs,
          ),
        ),
      ),
    );
  }

  void _openNotificationHistory(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const BrandRouteSurface(
          child: NotificationHistoryScreen(markReadOnOpen: true),
        ),
      ),
    );
  }

  void _openFeedback(BuildContext context, String category) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            BrandRouteSurface(child: FeedbackScreen(initialCategory: category)),
      ),
    );
  }

  void _openBrandedRoute(BuildContext context, Widget child) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BrandRouteSurface(child: child)),
    );
  }

  void _aboutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (dialogCtx, locale, _) => AppDialog(
          title: Text(I18n.tr('mine.about.title')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "${I18n.tr('mine.about.version_prefix')}${AppVersion.display}",
              ),
              const SizedBox(height: 4),
              Text(I18n.tr('nav.todo')),
              Text(I18n.tr('nav.habit')),
              Text(I18n.tr('nav.calendar')),
              Text(I18n.tr('mine.tile.pomodoro')),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(I18n.tr('mine.about.ok')),
            ),
          ],
        ),
      ),
    );
  }
}

int _mineTodoRate(TodoProvider provider) {
  return provider.mineCompletionRate;
}

int _mineWeeklyFocus(PomodoroProvider provider) {
  return provider.mineWeeklyFocusMinutes;
}

String _firstNonEmpty(List<String?> values) {
  for (final value in values) {
    final trimmed = value?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
  }
  return '';
}

class _MineHeaderSection extends StatelessWidget {
  final BuildContext actionContext;
  final void Function(BuildContext context) onShowAvatarPreview;
  final void Function(BuildContext context) onPickAndSaveAvatar;
  final void Function(BuildContext context) onConfirmLogout;
  final void Function(BuildContext context, {bool avatarOnly})
  onOpenProfileEditor;

  const _MineHeaderSection({
    required this.actionContext,
    required this.onShowAvatarPreview,
    required this.onPickAndSaveAvatar,
    required this.onConfirmLogout,
    required this.onOpenProfileEditor,
  });

  @override
  Widget build(BuildContext context) {
    context.select<AuthProvider, (int, bool, bool)>(
      (provider) => (
        provider.sessionGeneration,
        provider.isAccountTransitionInProgress,
        provider.isLocalAccountDataBlocked,
      ),
    );
    context.select<AuthProvider, AuthProvider>((provider) => provider);
    context.select<UserProvider, UserProvider>((provider) => provider);
    context.select<PreferencesProvider?, PreferencesProvider?>(
      (provider) => provider,
    );
    context.select<AppLockProvider?, AppLockProvider?>((provider) => provider);
    context.select<AppUpdateService?, AppUpdateService?>(
      (provider) => provider,
    );
    context.select<PreferencesProvider?, int?>(
      (provider) => provider?.storageGeneration,
    );
    final actionOrigin = SettingsActionOrigin(actionContext);
    final originUserProvider = actionContext.read<UserProvider>();
    bool canAct() =>
        actionOrigin.isCurrent() &&
        identical(actionContext.read<UserProvider>(), originUserProvider);
    final auth = context.select<AuthProvider, _MineAuthSlice>((provider) {
      final state = provider.state;
      return (
        userId: state.userId,
        username: state.username,
        displayName: state.displayName,
        avatar: state.avatar,
        coinBalance: state.coinBalance,
        isLoggedIn: state.isLoggedIn,
        isAdmin: state.isAdmin,
      );
    });
    final profile = context.select<UserProvider, _MineHeaderProfileSlice>((
      provider,
    ) {
      final p = provider.profile;
      return (
        username: p.username,
        displayName: p.displayName,
        avatarUrl: p.avatarUrl,
        avatarInitials: p.avatarInitials,
      );
    });
    final avatarFrame = context.select<ThemeProvider, AvatarFrameReward>(
      (provider) => provider.activeAvatarFrame,
    );
    final coins = auth.isLoggedIn
        ? auth.coinBalance
        : context.select<AchievementProvider, int>(
            (provider) => provider.coinBalance,
          );
    final cs = Theme.of(context).colorScheme;
    // These are persisted model defaults, not user-authored Chinese names.
    final isEnglishGuest =
        I18n.current == AppLocale.en &&
        !auth.isLoggedIn &&
        profile.displayName.trim().isEmpty &&
        (profile.username.trim().isEmpty || profile.username.trim() == '用户');
    final realDisplayName = auth.isLoggedIn
        ? _firstNonEmpty([
            auth.displayName,
            profile.displayName,
            auth.username,
            profile.username,
          ])
        : _firstNonEmpty([profile.displayName, profile.username]);
    final localDisplayName = isEnglishGuest
        ? 'Guest'
        : _firstNonEmpty([
            profile.displayName,
            profile.username,
            I18n.tr('profile.default_user'),
          ]);
    final displayName = auth.isLoggedIn
        ? _firstNonEmpty([
            auth.displayName,
            profile.displayName,
            auth.username,
            localDisplayName,
          ])
        : localDisplayName;
    final localAvatarValue = _firstNonEmpty([
      profile.avatarUrl,
      profile.avatarInitials,
    ]);
    final guestAvatarValue =
        isEnglishGuest &&
            (localAvatarValue.isEmpty ||
                localAvatarValue == '我' ||
                localAvatarValue == '用')
        ? 'M'
        : localAvatarValue;
    final avatarValue = auth.isLoggedIn
        ? _firstNonEmpty([
            auth.avatar,
            profile.avatarUrl,
            profile.avatarInitials,
          ])
        : guestAvatarValue;

    final syncState = context.select<SyncStatusController?, (bool, bool)>(
      (controller) => (
        controller?.isSyncing ?? false,
        controller?.lastError != null,
      ),
    );
    final AccountDisplayStatus displayStatus;
    if (!auth.isLoggedIn) {
      displayStatus = AccountDisplayStatus.notLoggedIn;
    } else if (syncState.$1) {
      displayStatus = AccountDisplayStatus.syncing;
    } else if (syncState.$2) {
      displayStatus = AccountDisplayStatus.syncFailed;
    } else {
      displayStatus = AccountDisplayStatus.loggedIn;
    }

    final width = MediaQuery.widthOf(context);
    final hPad = width < 350 ? 12.0 : 16.0;
    final ultraCompact = width < 340;
    return RepaintBoundary(
      child: AppSurfaceCard(
        margin: EdgeInsets.fromLTRB(hPad, 8, hPad, 12),
        padding: ultraCompact
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 360;
            final avatarSize = compact ? 50.0 : 56.0;
            final hitOffset = avatarSize / 2 + 2.0;
            final badgeInset = avatarSize - hitOffset - 22.0;
            final hasAvatarFrame =
                avatarFrame.id != ThemeProvider.defaultAvatarFrameId;
            final textScaler = MediaQuery.textScalerOf(context);
            final textScale = textScaler.scale(14) / 14;
            final stackAccountAction = constraints.maxWidth < 220 ||
                (textScale > 1.15 &&
                    (compact || constraints.maxWidth < 220 * textScale));
            final baseHeaderHeight = compact
                ? _mineHeaderCompactHeight
                : _mineHeaderRegularHeight;
            final headerHeight = textScale > 1.15
                ? baseHeaderHeight * textScale.clamp(1.0, 1.55)
                : baseHeaderHeight;
            final avatar = SizedBox.square(
              dimension: avatarSize + 2,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    child: Tooltip(
                      message: I18n.tr('mine.avatar.view'),
                      child: Semantics(
                        button: true,
                        label: I18n.tr('mine.avatar.view'),
                        child: InkWell(
                          key: const ValueKey('mine_avatar_preview_button'),
                          customBorder: const CircleBorder(),
                          onTap: () {
                            if (canAct()) onShowAvatarPreview(actionContext);
                          },
                          child: Container(
                            width: avatarSize,
                            height: avatarSize,
                            padding: EdgeInsets.all(hasAvatarFrame ? 3 : 2),
                            decoration: hasAvatarFrame
                                ? BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      colors: avatarFrame.colors,
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: avatarFrame.colors.first
                                            .withValues(alpha: 0.12),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  )
                                : BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: cs.primary.withValues(alpha: 0.16),
                                  ),
                            child: Hero(
                              tag: 'mine-avatar-preview',
                              child: _ProfileAvatar(
                                avatar: avatarValue,
                                displayName: realDisplayName,
                                radius: avatarSize / 2 - (hasAvatarFrame ? 3 : 2),
                                cacheKey: _avatarCacheKey(
                                  avatarValue,
                                  auth.userId,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: hitOffset,
                    top: hitOffset,
                    child: SizedBox.square(
                      key: const ValueKey('mine_avatar_edit_button'),
                      dimension: 44,
                      child: Tooltip(
                        message: I18n.tr('mine.avatar.edit'),
                        child: Semantics(
                          button: true,
                          label: I18n.tr('mine.avatar.edit'),
                          child: Material(
                            color: Colors.transparent,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () {
                                if (canAct()) {
                                  onPickAndSaveAvatar(actionContext);
                                }
                              },
                              child: Align(
                                alignment: Alignment.topLeft,
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    left: badgeInset,
                                    top: badgeInset,
                                  ),
                                  child: Builder(
                                    builder: (context) {
                                      final badgeBg = cs.primary;
                                      final badgeInk = appReadableForeground(
                                        badgeBg,
                                        cs.onPrimary,
                                      );
                                      return Container(
                                        width: 24,
                                        height: 24,
                                        padding: const EdgeInsets.all(2),
                                        decoration: BoxDecoration(
                                          color: cs.surface,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: cs.shadow.withValues(
                                                alpha: 0.10,
                                              ),
                                              blurRadius: 4,
                                              offset: const Offset(0, 1),
                                            ),
                                          ],
                                        ),
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: badgeBg,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Center(
                                            child: Icon(
                                              Icons.edit_rounded,
                                              size: 13,
                                              color: badgeInk,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
            final theme = Theme.of(context);
            final isDark = theme.brightness == Brightness.dark;
            final surfaceStyle = appSurfaceStyleOf(context);
            final headerCardBg = surfaceStyle?.cardFillColor != null
                ? Color.alphaBlend(
                    surfaceStyle!.cardFillColor!,
                    theme.scaffoldBackgroundColor,
                  )
                : cs.surface;
            final logoutFill = cs.surfaceContainerHighest.withValues(
              alpha: isDark ? 0.36 : 0.60,
            );
            final logoutFg = appReadableForeground(
              Color.alphaBlend(logoutFill, headerCardBg),
              cs.onSurface.withValues(alpha: 0.72),
            );
            final username = auth.isLoggedIn
                ? _firstNonEmpty([auth.username, profile.username])
                : profile.username;
            final accountAction = auth.isLoggedIn
                ? SizedBox.square(
                    dimension: 44,
                    child: Tooltip(
                      message: I18n.tr('auth.logout'),
                      child: IconButton(
                        key: const ValueKey('mine_top_logout_button'),
                        onPressed: () {
                          if (canAct()) onConfirmLogout(actionContext);
                        },
                        icon: Icon(
                          Icons.logout_outlined,
                          size: 17,
                          semanticLabel: I18n.tr('auth.logout'),
                        ),
                        style: IconButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          backgroundColor: logoutFill,
                          foregroundColor: logoutFg,
                          shape: CircleBorder(
                            side: BorderSide(
                              color: cs.outlineVariant.withValues(
                                alpha: isDark ? 0.22 : 0.16,
                              ),
                              width: 0.45,
                            ),
                          ),
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  )
                : ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 64,
                      minHeight: 44,
                    ),
                    child: FilledButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                      ),
                      style: appSecondaryFilledButtonStyle(context).copyWith(
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                        ),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              surfaceStyle?.smallTileRadius ?? 12,
                            ),
                          ),
                        ),
                      ),
                      child: Text(
                        I18n.tr('auth.login'),
                        softWrap: true,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: DesignTokens.fontWeightMedium,
                        ),
                      ),
                    ),
                  );
            final nameText = displayName.trim().isEmpty
                ? I18n.tr('profile.default_user')
                : displayName.trim();
            final usernameText = isEnglishGuest ? 'guest' : username.trim();
            final identityChip = usernameText.isEmpty
                ? null
                : _MineUserLineChip(
                    label: '@$usernameText',
                    color: cs.onSurfaceVariant,
                  );
            final rewardChips = <Widget>[
              AccountStatusChip(status: displayStatus, wrapLabel: true),
              if (auth.isLoggedIn)
                _MineUserLineChip(
                  label: '${I18n.tr('profile.coins')} $coins',
                  icon: Icons.toll_outlined,
                  color: cs.onSurfaceVariant,
                  tabularFigures: true,
                )
              else if (coins > 0)
                _MineUserLineChip(
                  label: '${I18n.tr('profile.coins')} $coins',
                  icon: Icons.toll_outlined,
                  color: cs.onSurfaceVariant,
                  tabularFigures: true,
                ),
              if (auth.isLoggedIn && auth.isAdmin)
                _MineUserLineChip(
                  label: I18n.tr('mine.badge.admin'),
                  color: cs.primary,
                ),
            ];
            return ConstrainedBox(
              key: const ValueKey('mine_header_stable_box'),
              constraints: BoxConstraints(minHeight: headerHeight),
              child: Row(
                key: const ValueKey('mine_user_info_row'),
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Center(key: const ValueKey('mine_avatar_row'), child: avatar),
                  SizedBox(width: ultraCompact ? 10 : 12),
                  Expanded(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: headerHeight),
                      child: Semantics(
                        button: true,
                        label: I18n.tr('mine.view_profile_semantics'),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(
                            DesignTokens.radiusCard,
                          ),
                          onTap: () => onOpenProfileEditor(context),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 4,
                              horizontal: 2,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  nameText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        fontSize: 16,
                                        fontWeight: DesignTokens.fontWeightMedium,
                                        color: cs.onSurface,
                                        height: 1.2,
                                      ),
                                ),
                                const SizedBox(height: 6),
                                _MineHeaderMetadata(
                                  compact: compact,
                                  identityChip: identityChip,
                                  rewardChips: rewardChips,
                                ),
                                if (stackAccountAction) ...[
                                  const SizedBox(height: 8),
                                  Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: accountAction,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (!stackAccountAction) ...[
                    const SizedBox(width: 8),
                    Center(child: accountAction),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

extension _MineAccents on ColorScheme {
  Color get mineSage => brightness == Brightness.dark
      ? const Color(0xFF65C7B5)
      : DesignTokens.defaultAccent;

  Color get mineAmber => brightness == Brightness.dark
      ? DesignTokens.todoDueSoonDark
      : DesignTokens.defaultWarning;

  Color get mineIndigo => brightness == Brightness.dark
      ? const Color(0xFF818CF8)
      : const Color(0xFF4F5BD5);
}

class _MineStatsSection extends StatelessWidget {
  const _MineStatsSection();

  @override
  Widget build(BuildContext context) {
    final hPad = MediaQuery.widthOf(context) < 350 ? 12.0 : 16.0;
    final cs = Theme.of(context).colorScheme;
    final hasTodos = context.select<TodoProvider, bool>(
      (provider) => provider.todos.isNotEmpty,
    );
    final todoCompletionRate = context.select<TodoProvider, int>(_mineTodoRate);
    final hasSessions = context.select<PomodoroProvider, bool>(
      (provider) => provider.sessions.isNotEmpty,
    );
    final weeklyFocus = context.select<PomodoroProvider, int>(_mineWeeklyFocus);
    final profile = context.select<UserProvider, _MineStatsProfileSlice>((
      provider,
    ) {
      final p = provider.profile;
      return (
        currentStreak: p.currentStreak,
        productivityScore: p.productivityScore,
      );
    });

    final valueStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: cs.onSurface,
      fontSize: 20,
      height: 1.15,
      fontWeight: DesignTokens.fontWeightSemibold,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    Widget metric({
      required String title,
      required String value,
      required IconData icon,
      required Color color,
      String? unit,
    }) {
      return AppMetricCard(
        title: title,
        titleMaxLines: null,
        value: value,
        valueStyle: valueStyle,
        icon: icon,
        color: color,
        unit: unit,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 12),
      child: _MineStatsGrid(
        cards: [
          metric(
            title: I18n.tr('mine.stats.todos'),
            value: hasTodos
                ? '$todoCompletionRate'
                : AccountUiCopy.noDataPlaceholder,
            unit: hasTodos ? '%' : null,
            icon: Icons.check_circle_outline,
            color: cs.primary,
          ),
          metric(
            title: I18n.tr('mine.stats.streak'),
            value: '${profile.currentStreak}',
            unit: I18n.tr('unit.day'),
            icon: Icons.repeat,
            color: cs.mineSage,
          ),
          metric(
            title: I18n.tr('mine.stats.focus'),
            value: (hasSessions || weeklyFocus > 0)
                ? '$weeklyFocus'
                : AccountUiCopy.noDataPlaceholder,
            unit: (hasSessions || weeklyFocus > 0)
                ? I18n.tr('unit.minute')
                : null,
            icon: Icons.timer_outlined,
            color: cs.mineAmber,
          ),
          metric(
            title: I18n.tr('mine.stats.productivity'),
            value: '${profile.productivityScore}',
            icon: Icons.auto_awesome,
            color: cs.mineIndigo,
          ),
        ],
      ),
    );
  }
}

class _MineAiAssistantSection extends StatelessWidget {
  const _MineAiAssistantSection();

  @override
  Widget build(BuildContext context) {
    final hPad = MediaQuery.widthOf(context) < 350 ? 12.0 : 16.0;
    final aiEnabled = context.select<AiService, bool>((ai) => ai.enabled);
    final isAdmin = context.select<AuthProvider, bool>(
      (auth) => auth.state.isAdmin,
    );
    return RepaintBoundary(
      child: Padding(
        padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 14),
        child: aiEnabled
            ? _AiWeeklyReviewCard(
                todoProvider: context.read<TodoProvider>(),
                pomodoroProvider: context.read<PomodoroProvider>(),
                habitProvider: context.read<HabitProvider>(),
              )
            : _MineAiDisabledCard(
                title: I18n.tr('mine.ai_assistant'),
                isAdmin: isAdmin,
                onOpenAdmin: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        const BrandRouteSurface(child: AdminScreen()),
                  ),
                ),
              ),
      ),
    );
  }
}

class _MineAiDisabledCard extends StatelessWidget {
  final String title;
  final bool isAdmin;
  final VoidCallback onOpenAdmin;

  const _MineAiDisabledCard({
    required this.title,
    required this.isAdmin,
    required this.onOpenAdmin,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isEn = I18n.current == AppLocale.en;
    final iconRadius =
        appSurfaceStyleOf(context)?.smallTileRadius ?? DesignTokens.radiusControl;
    final iconTint = cs.surfaceContainerHighest.withValues(
      alpha: isDark ? 0.36 : 0.55,
    );
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardBg = surfaceStyle?.cardFillColor != null
        ? Color.alphaBlend(surfaceStyle!.cardFillColor!, theme.scaffoldBackgroundColor)
        : cs.surface;
    final iconFg = appReadableForeground(
      Color.alphaBlend(iconTint, cardBg),
      cs.primary,
    );

    return AppSurfaceCard(
      padding: const EdgeInsets.all(16),
      onTap: isAdmin ? onOpenAdmin : null,
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: iconTint,
              borderRadius: BorderRadius.circular(iconRadius),
            ),
            child: Icon(Icons.auto_awesome, color: iconFg, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 6,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    color: cs.onSurface,
                    fontWeight: DesignTokens.fontWeightMedium,
                  ),
                ),
                if (isAdmin)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          isEn ? 'Configure' : '去配置',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: appReadableForeground(cardBg, cs.primary),
                            fontWeight: DesignTokens.fontWeightMedium,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: cs.onSurface.withValues(alpha: 0.45),
                      ),
                    ],
                  )
                else
                  Text(
                    isEn ? 'Off' : '未启用',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: appReadableForeground(
                        cardBg,
                        cs.onSurface.withValues(alpha: 0.62),
                      ),
                      fontWeight: DesignTokens.fontWeightRegular,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MineRecordReviewGroup extends StatelessWidget {
  final int columns;

  const _MineRecordReviewGroup({this.columns = 1});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final aiEnabled = context.select<AiService, bool>((ai) => ai.enabled);
    final aiReviewHistoryCount = context.select<AiService, int>(
      (ai) => ai.reviewHistory.length,
    );
    return _TileGroup(
      columns: columns,
      title: I18n.tr('mine.group.review'),
      icon: Icons.insights_outlined,
      children: [
        _Tile(
          icon: Icons.access_time,
          label: I18n.tr('time_audit.title'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const BrandRouteSurface(child: TimeAuditScreen()),
            ),
          ),
        ),
        _Tile(
          icon: Icons.pie_chart_outline,
          label: I18n.tr('mine.tile.statistics'),
          color: cs.primary,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  const BrandRouteSurface(child: StatisticsScreen()),
            ),
          ),
        ),
        _Tile(
          icon: Icons.book_outlined,
          label: I18n.tr('diary.title'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const BrandRouteSurface(child: DiaryScreen()),
            ),
          ),
        ),
        _Tile(
          icon: Icons.edit_note,
          label: I18n.tr('note.title'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const BrandRouteSurface(child: NoteScreen()),
            ),
          ),
        ),
        _Tile(
          icon: Icons.emoji_events_outlined,
          label: I18n.tr('mine.tile.achievements'),
          color: cs.mineAmber,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  const BrandRouteSurface(child: AchievementsScreen()),
            ),
          ),
        ),
        if (aiEnabled)
          _Tile(
            icon: Icons.history,
            label: I18n.tr('ai_history.title'),
            color: cs.primary,
            trailing: aiReviewHistoryCount == 0
                ? null
                : Text(
                    '$aiReviewHistoryCount',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    const BrandRouteSurface(child: AiHistoryScreen()),
              ),
            ),
          ),
      ],
    );
  }
}

class _MineNotificationSupportGroup extends StatelessWidget {
  final int columns;
  final bool updateDialogActive;
  final String aboutLabel;
  final void Function(BuildContext context) onOpenNotificationHistory;
  final void Function(BuildContext context) onOpenNotificationSettings;
  final void Function(BuildContext context, String type) onOpenFeedback;
  final void Function(BuildContext context, AppUpdateService updater)
  onShowUpdateDialog;
  final void Function(BuildContext context) onAbout;

  const _MineNotificationSupportGroup({
    this.columns = 1,
    required this.updateDialogActive,
    required this.aboutLabel,
    required this.onOpenNotificationHistory,
    required this.onOpenNotificationSettings,
    required this.onOpenFeedback,
    required this.onShowUpdateDialog,
    required this.onAbout,
  });

  @override
  Widget build(BuildContext context) {
    final notificationHistoryCount = context.select<NotificationService, int>(
      (service) => service.historyCount,
    );
    final hasUnreadNotificationHistory = context
        .select<NotificationService, bool>(
          (service) => service.hasUnreadHistory,
        );
    final isAdmin = context.select<AuthProvider, bool>(
      (auth) => auth.state.isLoggedIn && auth.state.isAdmin,
    );
    final updater = context.read<AppUpdateService>();
    final updateChecking = context.select<AppUpdateService, bool>(
      (service) => service.checking,
    );
    final updateHasUpdate = context.select<AppUpdateService, bool>(
      (service) => service.hasUpdate,
    );
    final updateLatestVersion = context.select<AppUpdateService, String?>(
      (service) => service.latestVersion,
    );
    final cs = Theme.of(context).colorScheme;
    return _TileGroup(
      columns: columns,
      title: I18n.tr('mine.group.notifications'),
      icon: Icons.support_agent_outlined,
      children: [
        _Tile(
          icon: Icons.history_toggle_off_outlined,
          label: I18n.tr('mine.tile.notification_history'),
          subtitle: notificationHistoryCount == 0
              ? null
              : '$notificationHistoryCount${I18n.tr('mine.tile.notification_history.count_suffix')}',
          trailing: notificationHistoryCount == 0
              ? null
              : hasUnreadNotificationHistory
              ? const _UnreadDot()
              : null,
          onTap: () => onOpenNotificationHistory(context),
        ),
        _Tile(
          icon: Icons.notifications_outlined,
          label: I18n.tr('mine.tile.notification_settings'),
          onTap: () => onOpenNotificationSettings(context),
        ),
        if (isAdmin)
          _Tile(
            icon: Icons.admin_panel_settings_outlined,
            label: I18n.tr('mine.tile.admin'),
            color: cs.primary,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const BrandRouteSurface(child: AdminScreen()),
              ),
            ),
          ),
        _Tile(
          icon: Icons.campaign_outlined,
          label: I18n.tr('announcement.title'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  const BrandRouteSurface(child: AnnouncementsScreen()),
            ),
          ),
        ),
        _Tile(
          icon: Icons.forum_outlined,
          label: I18n.tr('mine.tile.feedback'),
          onTap: () => onOpenFeedback(context, 'feature'),
        ),
        _Tile(
          icon: Icons.system_update,
          label: I18n.tr('mine.tile.check_updates'),
          color: updateHasUpdate ? cs.primary : null,
          trailing: updateChecking
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : (updateHasUpdate
                    ? _UpdateAvailableBadge(version: updateLatestVersion)
                    : null),
          onTap: updateChecking || updateDialogActive
              ? null
              : () => onShowUpdateDialog(context, updater),
        ),
        _Tile(
          icon: Icons.info_outline,
          label: aboutLabel,
          onTap: () => onAbout(context),
        ),
      ],
    );
  }
}

class _UpdatePackageInfo extends StatelessWidget {
  const _UpdatePackageInfo({required this.assetName, this.fileSizeBytes});

  final String assetName;
  final int? fileSizeBytes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final size = fileSizeBytes;
    final labelStyle = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
      fontWeight: DesignTokens.fontWeightMedium,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return AppSurfaceCard(
      padding: const EdgeInsets.all(12),
      borderRadius: BorderRadius.circular(DesignTokens.radiusCardIos),
      color: cs.surfaceContainerHighest.withValues(alpha: 0.24),
      border: Border.all(
        color: appSurfaceStyleOf(context) == AppSurfaceStyle.ios
            ? DesignTokens.paperHairline
            : cs.outlineVariant.withValues(alpha: 0.35),
        width: 0.5,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(I18n.tr('mine.update.package_label'), style: labelStyle),
              if (size != null)
                Text(AppUpdateUiCopy.formatByteSize(size), style: labelStyle),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _breakableUpdateAssetName(assetName),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.onSurface,
              height: 1.45,
              fontWeight: DesignTokens.fontWeightRegular,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

String _breakableUpdateAssetName(String value) {
  final trimmed = value.trim();
  if (trimmed.length <= 24) return trimmed;
  final buffer = StringBuffer();
  var runLength = 0;
  for (final codePoint in trimmed.runes) {
    final char = String.fromCharCode(codePoint);
    buffer.write(char);
    runLength += 1;
    if (_isUpdateAssetBreakPoint(char) || runLength >= 16) {
      buffer.write('\u{200B}');
      runLength = 0;
    }
  }
  return buffer.toString();
}

bool _isUpdateAssetBreakPoint(String char) {
  return switch (char) {
    '-' || '_' || '.' || '/' || '+' => true,
    _ => false,
  };
}

class _ProfileAvatar extends StatelessWidget {
  final String? avatar;
  final String displayName;
  final double radius;
  final Object? cacheKey;

  const _ProfileAvatar({
    required this.avatar,
    required this.displayName,
    required this.radius,
    this.cacheKey,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final value = avatar?.trim() ?? '';
    final networkUrl = _networkAvatarUrl(value);
    final localPath = _localAvatarPath(value);
    final fallback = (networkUrl != null || localPath != null)
        ? displayName
        : (value.isNotEmpty ? value : displayName);
    final hasUserText = fallback.trim().isNotEmpty;
    final letter = hasUserText ? fallback.trim().characters.first : '';
    final avatarPixels = _avatarDecodePixels(context, radius * 2);

    return CircleAvatar(
      radius: radius,
      backgroundColor: cs.primary,
      child: networkUrl != null
          ? ClipOval(
              child: CachedAvatarImage(
                url: networkUrl,
                cacheKey: cacheKey ?? _avatarCacheKey(networkUrl, null),
                width: radius * 2,
                height: radius * 2,
                fallbackBuilder: (_) => _ProfileAvatarLetter(
                  letter: letter,
                  radius: radius,
                  color: cs.onPrimary,
                ),
              ),
            )
          : localPath != null
          ? ClipOval(
              child: Image.file(
                File(localPath),
                width: radius * 2,
                height: radius * 2,
                cacheWidth: avatarPixels,
                cacheHeight: avatarPixels,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _ProfileAvatarLetter(
                  letter: letter,
                  radius: radius,
                  color: cs.onPrimary,
                ),
              ),
            )
          : _ProfileAvatarLetter(
              letter: letter,
              radius: radius,
              color: cs.onPrimary,
            ),
    );
  }
}

class _MineUserLineChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final bool tabularFigures;

  const _MineUserLineChip({
    required this.label,
    required this.color,
    this.icon,
    this.tabularFigures = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isNeutral = color == cs.onSurfaceVariant;
    final textColor = isNeutral
        ? cs.onSurface.withValues(alpha: 0.72)
        : Color.alphaBlend(
            color.withValues(alpha: 0.48),
            cs.onSurface,
          );
    final iconColor = isNeutral
        ? cs.onSurface.withValues(alpha: 0.58)
        : color;
    return Container(
      constraints: const BoxConstraints(minHeight: 20, maxWidth: 160),
      padding: EdgeInsets.zero,
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: iconColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: textColor,
                fontWeight: DesignTokens.fontWeightRegular,
                height: 1.1,
                fontFeatures: tabularFigures
                    ? const [FontFeature.tabularFigures()]
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MineHeaderMetadata extends StatelessWidget {
  final bool compact;
  final Widget? identityChip;
  final List<Widget> rewardChips;

  const _MineHeaderMetadata({
    required this.compact,
    required this.identityChip,
    required this.rewardChips,
  });

  @override
  Widget build(BuildContext context) {
    final spacing = compact ? 8.0 : 10.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final identityMaxWidth = maxWidth.clamp(0.0, compact ? 112.0 : 170.0);
        final metadata = <Widget>[
          if (identityChip != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: identityMaxWidth),
              child: identityChip!,
            ),
          ...rewardChips,
        ];
        final rewards = Wrap(
          spacing: spacing,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: rewardChips,
        );

        if (compact) {
          return Column(
            key: const ValueKey('mine_header_metadata_compact'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (identityChip != null) ...[
                metadata.first,
                const SizedBox(height: 2),
              ],
              rewards,
            ],
          );
        }

        return Wrap(
          key: const ValueKey('mine_header_metadata_regular'),
          spacing: spacing,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: metadata,
        );
      },
    );
  }
}

class _AvatarPreviewScreen extends StatelessWidget {
  final String? avatar;
  final String displayName;
  final Object? cacheKey;
  final VoidCallback? onEdit;
  final bool Function()? canEdit;

  const _AvatarPreviewScreen({
    required this.avatar,
    required this.displayName,
    this.cacheKey,
    this.onEdit,
    this.canEdit,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, child) {
        return Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            titleTextStyle: appSecondaryRouteTitleTextStyle(
              context,
            ).copyWith(color: Colors.white),
            title: Text(I18n.tr('mine.avatar.title')),
            actions: [
              if (onEdit != null)
                IconButton(
                  tooltip: I18n.tr('mine.avatar.edit'),
                  onPressed: () async {
                    final route = ModalRoute.of(context);
                    if (!context.mounted ||
                        route == null ||
                        !route.isActive ||
                        !route.isCurrent ||
                        canEdit?.call() == false) {
                      return;
                    }
                    Navigator.of(context).pop();
                    await route.completed;
                    if (canEdit?.call() == false) return;
                    onEdit!();
                  },
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          body: child!,
        );
      },
      child: Center(
        child: Hero(
          tag: 'mine-avatar-preview',
          child: _ProfileAvatarFullImage(
            avatar: avatar,
            displayName: displayName,
            cacheKey: cacheKey,
          ),
        ),
      ),
    );
  }
}

class _ProfileAvatarFullImage extends StatelessWidget {
  final String? avatar;
  final String displayName;
  final Object? cacheKey;

  const _ProfileAvatarFullImage({
    required this.avatar,
    required this.displayName,
    this.cacheKey,
  });

  @override
  Widget build(BuildContext context) {
    final value = avatar?.trim() ?? '';
    final networkUrl = _networkAvatarUrl(value);
    final localPath = _localAvatarPath(value);
    final image = networkUrl != null
        ? CachedAvatarImage(
            url: networkUrl,
            cacheKey: cacheKey ?? _avatarCacheKey(networkUrl, null),
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.contain,
            fallbackBuilder: _fallbackAvatar,
          )
        : localPath != null
        ? Image.file(
            File(localPath),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => _fallbackAvatar(context),
          )
        : null;

    return SizedBox.expand(
      child: InteractiveViewer(
        minScale: 0.8,
        maxScale: 4,
        child: Center(child: image ?? _fallbackAvatar(context)),
      ),
    );
  }

  Widget _fallbackAvatar(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final radius = (size.shortestSide * 0.28).clamp(84.0, 150.0);
    final value = avatar?.trim() ?? '';
    final networkUrl = _networkAvatarUrl(value);
    final localPath = _localAvatarPath(value);
    final fallback = (networkUrl != null || localPath != null)
        ? displayName
        : (value.isNotEmpty ? value : displayName);
    final hasUserText = fallback.trim().isNotEmpty;
    final letter = hasUserText ? fallback.trim().characters.first : '';
    return CircleAvatar(
      radius: radius,
      backgroundColor: Theme.of(context).colorScheme.primary,
      child: _ProfileAvatarLetter(
        letter: letter,
        radius: radius,
        color: Theme.of(context).colorScheme.onPrimary,
      ),
    );
  }
}

class _ProfileAvatarLetter extends StatelessWidget {
  final String letter;
  final double radius;
  final Color color;

  const _ProfileAvatarLetter({
    required this.letter,
    required this.radius,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    if (letter.trim().isEmpty) {
      return Icon(Icons.person, size: radius * 1.15, color: color);
    }
    return Text(
      letter,
      style: TextStyle(
        fontSize: radius * 0.62,
        color: color,
        fontWeight: DesignTokens.fontWeightMedium,
      ),
    );
  }
}

String? _localAvatarPath(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  if (_networkAvatarUrl(trimmed) != null) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri != null && uri.scheme == 'file') {
    return uri.toFilePath();
  }
  if (trimmed.startsWith('/') || RegExp(r'^[A-Za-z]:[\\/]').hasMatch(trimmed)) {
    return trimmed;
  }
  return null;
}

String? _networkAvatarUrl(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
    return trimmed;
  }
  final pathSegments = Uri.tryParse(trimmed)?.pathSegments ?? const <String>[];
  if (pathSegments.isNotEmpty &&
      (pathSegments.first == 'api' || pathSegments.first == 'uploads')) {
    final base = Uri.base;
    if (base.scheme == 'http' || base.scheme == 'https') {
      return base.resolve(trimmed).toString();
    }
    return trimmed;
  }
  return null;
}

int? _avatarDecodePixels(BuildContext context, double logicalSize) {
  if (!logicalSize.isFinite || logicalSize <= 0) return null;
  final pixels = (logicalSize * MediaQuery.devicePixelRatioOf(context)).ceil();
  return pixels.clamp(1, 4096).toInt();
}

/// 头像缓存键。
///
/// 仅由 `userId` 与头像值（服务端 URL / 本地带微秒时间戳的文件名）决定：
/// 这两者都会在用户真正更换头像时变化，足以失效旧缓存。
/// 注意**不要**混入 `profile.updatedAt` —— 它会随每次统计重算（待办完成数、
/// 专注分钟、连续打卡）而刷新，登录后云同步回写数据时会频繁变动，导致头像被
/// 反复重新解码/读盘，滑动“我的”页面时产生明显卡顿。
String _avatarCacheKey(String? avatarUrl, String? userId) {
  return '${userId ?? ''}|${avatarUrl?.trim() ?? ''}';
}

Future<String> _copyLocalAvatarFile(XFile file) async {
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) {
    throw Exception(I18n.tr('profile.avatar.file_empty'));
  }
  if (bytes.length > 3 * 1024 * 1024) {
    throw Exception(I18n.tr('profile.avatar.too_large'));
  }
  final root = await getApplicationDocumentsDirectory();
  final dir = Directory('${root.path}/profile_avatars');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  final filename =
      'avatar_${DateTime.now().microsecondsSinceEpoch}${_avatarExtensionFor(file.name)}';
  final target = File('${dir.path}/$filename');
  await target.writeAsBytes(bytes, flush: true);
  return target.path;
}

String _avatarExtensionFor(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.jpeg')) return '.jpg';
  for (final extension in ['.jpg', '.png', '.webp', '.gif']) {
    if (lower.endsWith(extension)) return extension;
  }
  return '.png';
}

class _MineStatsGrid extends StatelessWidget {
  final List<Widget> cards;

  const _MineStatsGrid({required this.cards});

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final scale = textScaler.scale(14) / 14;
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 520;
          const gap = 10.0;
          final capacity = ((constraints.maxWidth + gap) / (144 * scale + gap))
              .floor();
          final columns = !compact && capacity >= 4
              ? 4
              : capacity >= 2
              ? 2
              : 1;
          final baseHeight = compact ? 70.0 : 68.0;

          return DefaultTextStyle.merge(
            style: const TextStyle(
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            child: Column(
              key: const ValueKey('mine_stats_stable_grid'),
              children: [
                for (var start = 0; start < cards.length; start += columns) ...[
                  if (start > 0) const SizedBox(height: gap),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < columns; i++) ...[
                        if (i > 0) const SizedBox(width: gap),
                        Expanded(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: baseHeight),
                            child: start + i < cards.length
                                ? cards[start + i]
                                : const SizedBox.shrink(),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AiWeeklyReviewCard extends StatefulWidget {
  final TodoProvider todoProvider;
  final PomodoroProvider pomodoroProvider;
  final HabitProvider habitProvider;
  const _AiWeeklyReviewCard({
    required this.todoProvider,
    required this.pomodoroProvider,
    required this.habitProvider,
  });

  @override
  State<_AiWeeklyReviewCard> createState() => _AiWeeklyReviewCardState();
}

class _AiWeeklyReviewCardState extends State<_AiWeeklyReviewCard> {
  bool _busy = false;
  AiReviewEntry? _review;
  String? get _result => _review?.content;
  String? get _summary => _review?.displaySummary;
  Object? _error;
  bool _generatedToday = false;
  bool _reviewExpanded = false;
  AiService? _owner;
  AuthProvider? _authOwner;
  int? _historyGeneration;
  final Set<AiReviewEntry> _discardedReviews = {};
  int? _sessionGeneration;
  int? _accountGeneration;
  int _runSequence = 0;

  @override
  void initState() {
    super.initState();
    AccountLocalDataCleaner.accountDataGenerationListenable.addListener(
      _onAccountDataGenerationChanged,
    );
  }

  @override
  void dispose() {
    AccountLocalDataCleaner.accountDataGenerationListenable.removeListener(
      _onAccountDataGenerationChanged,
    );
    super.dispose();
  }

  void _onAccountDataGenerationChanged() {
    if (mounted) setState(() {});
  }

  void _syncDependencies(AiService ai, AuthProvider? auth) {
    final accountGeneration = AccountLocalDataCleaner.accountDataGeneration;
    final historyChanged =
        !identical(_owner, ai) || _historyGeneration != ai.historyGeneration;
    final ownerChanged =
        historyChanged ||
        !identical(_authOwner, auth) ||
        _sessionGeneration != auth?.sessionGeneration ||
        _accountGeneration != accountGeneration;
    if (historyChanged) {
      _discardedReviews.clear();
    } else if (ownerChanged) {
      if (_review != null) _discardedReviews.add(_review!);
      _discardedReviews.addAll(ai.reviewHistory);
    }
    _owner = ai;
    _authOwner = auth;
    _historyGeneration = ai.historyGeneration;
    _sessionGeneration = auth?.sessionGeneration;
    _accountGeneration = accountGeneration;
    if (ownerChanged) {
      _runSequence++;
      _busy = false;
    }
    final cached = _savedReview(ai, DateTime.now());
    final sameContent =
        cached != null &&
        _review != null &&
        cached.id == _review!.id &&
        cached.content == _review!.content;
    if (ownerChanged || !identical(cached, _review)) {
      _review = cached;
      _generatedToday = cached != null;
      if (ownerChanged || !sameContent) {
        _reviewExpanded = false;
      }
      _error = null;
    }
  }

  AiReviewEntry? _savedReview(AiService ai, DateTime day) {
    final candidate = ai.weeklyReviewForDay(day);
    return _discardedReviews.contains(candidate) ? null : candidate;
  }

  WeeklyReviewStats _currentStatsFor(DateTime now) {
    final range = _reviewRange(now);
    final completed = widget.todoProvider.completedTodos
        .where((t) => _inRange(t.completedAt ?? t.updatedAt, range))
        .length;
    final total = widget.todoProvider.todos
        .where(
          (t) =>
              _inRange(t.date, range) ||
              (t.isCompleted && _inRange(t.completedAt ?? t.updatedAt, range)),
        )
        .length;
    final focus =
        widget.pomodoroProvider.sessions
            .where(
              (s) => s.type.name == 'focus' && _inRange(s.startTime, range),
            )
            .fold(0, (sum, s) => sum + s.durationSeconds) ~/
        60;
    final streak = widget.habitProvider.longestCurrentStreak;
    return WeeklyReviewStats(
      completedTodos: completed,
      totalTodos: total,
      focusMinutes: focus,
      habitStreak: streak,
      period: now.weekday == DateTime.monday
          ? WeeklyReviewPeriod.lastWeek
          : WeeklyReviewPeriod.thisWeek,
      customPeriodLabel: _reviewRangeLabel(now),
    );
  }

  Future<void> _run(
    SettingsActionOrigin origin,
    AiService ai,
    int historyGeneration,
  ) async {
    if (_busy ||
        ai.historyGeneration != historyGeneration ||
        !origin.isCurrent() ||
        !identical(context.read<AiService>(), ai)) {
      return;
    }
    final cached = _savedReview(ai, DateTime.now());
    if (cached == null && ai.weeklyReviewForDay(DateTime.now()) != null) return;
    if (cached != null) {
      setState(() {
        _review = cached;
        _generatedToday = true;
        _reviewExpanded = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final sequence = ++_runSequence;
    bool isCurrent() =>
        mounted &&
        sequence == _runSequence &&
        ai.historyGeneration == historyGeneration &&
        origin.isCurrent() &&
        identical(context.read<AiService>(), ai);
    try {
      final now = DateTime.now();
      final stats = _currentStatsFor(now);
      final label = _reviewRangeLabel(now);
      await ai.weeklyReview(
        completedTodos: stats.completedTodos,
        totalTodos: stats.totalTodos,
        weeklyFocusMinutes: stats.focusMinutes,
        habitStreak: stats.habitStreak,
        periodLabel: label,
        period: stats.period,
        ownerIsCurrent: isCurrent,
      );
      if (!isCurrent() || sequence != _runSequence) return;
      // A same-day cache can win while generating. Display its saved facts,
      // never the possibly different numbers submitted by this attempt.
      final saved = _savedReview(ai, now);
      if (saved == null) return;
      _review = saved;
      _generatedToday = true;
      _reviewExpanded = true;
    } on AiReviewDiscardedException {
      // The account/service boundary invalidated this request.
    } on AiException catch (e) {
      if (isCurrent() && sequence == _runSequence) _error = e;
    } catch (e) {
      if (isCurrent() && sequence == _runSequence) _error = e;
    } finally {
      if (mounted && sequence == _runSequence) {
        setState(() => _busy = false);
      }
    }
  }

  ({DateTime start, DateTime end}) _reviewRange(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final thisMonday = today.subtract(Duration(days: today.weekday - 1));
    final start = now.weekday == DateTime.monday
        ? thisMonday.subtract(const Duration(days: 7))
        : thisMonday;
    return (start: start, end: start.add(const Duration(days: 7)));
  }

  String _reviewRangeLabel(DateTime now) => I18n.tr(
    now.weekday == DateTime.monday
        ? 'mine.ai.range.last_week'
        : 'mine.ai.range.this_week',
  );

  bool _inRange(DateTime at, ({DateTime start, DateTime end}) range) {
    return !at.isBefore(range.start) && at.isBefore(range.end);
  }

  @override
  Widget build(BuildContext context) {
    final aiSelection = context
        .select<AiService, (AiService, int, bool, int, String?)>((service) {
          final todayReview = service.weeklyReviewForDay(DateTime.now());
          return (
            service,
            service.historyGeneration,
            service.enabled,
            service.reviewHistory.length,
            todayReview?.id,
          );
        });
    final ai = aiSelection.$1;
    final historyGeneration = aiSelection.$2;
    final hasHistory = aiSelection.$4 > 0;
    final auth = context
        .select<
          AuthProvider?,
          (
            AuthProvider?,
            int?,
            bool?,
            String?,
            String?,
            bool?,
            bool?,
            Object?,
          )
        >(
          (provider) => (
            provider,
            provider?.sessionGeneration,
            provider?.state.isLoggedIn,
            provider?.state.userId,
            provider?.state.token,
            provider?.isAccountTransitionInProgress,
            provider?.isLocalAccountDataBlocked,
            provider?.client,
          ),
        )
        .$1;
    context.select<PreferencesProvider?, (PreferencesProvider?, int?)>(
      (provider) => (provider, provider?.storageGeneration),
    );
    context.select<AppLockProvider?, (AppLockProvider?, bool?)>(
      (provider) => (provider, provider?.isLocked),
    );
    context.select<AppUpdateService?, (AppUpdateService?, bool?)>(
      (provider) => (provider, provider?.mustUpdate),
    );
    context.select<TodoProvider?, (TodoProvider?, int?, int?, int?)>(
      (provider) => (
        provider,
        provider?.revision,
        provider?.completedTodoCount,
        provider?.todos.length,
      ),
    );
    context.select<
      PomodoroProvider?,
      (PomodoroProvider?, int?, int?, int?, int?)
    >(
      (provider) => (
        provider,
        provider?.persistedRevision,
        provider?.storageGeneration,
        provider?.sessions.length,
        provider?.mineWeeklyFocusMinutes,
      ),
    );
    context.select<HabitProvider?, (HabitProvider?, int?, int?)>(
      (provider) => (
        provider,
        provider?.revision,
        provider?.longestCurrentStreak,
      ),
    );
    _syncDependencies(ai, auth);

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardBg = surfaceStyle?.cardFillColor != null
        ? Color.alphaBlend(
            surfaceStyle!.cardFillColor!,
            theme.scaffoldBackgroundColor,
          )
        : cs.surface;
    final iconRadius = surfaceStyle?.smallTileRadius ?? DesignTokens.radiusControl;
    final iconTint = cs.primary.withValues(alpha: isDark ? 0.18 : 0.12);
    final iconFg = appReadableForeground(
      Color.alphaBlend(iconTint, cardBg),
      cs.primary,
    );
    final hasReview = _result != null;
    final actionOrigin = SettingsActionOrigin(context);
    final now = DateTime.now();

    return AppSurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final textScaler = MediaQuery.textScalerOf(context);
              final textScale = textScaler.scale(14) / 14;
              final titleText = I18n.tr('mine.ai.review_title');
              final titleStyle = TextStyle(
                fontSize: 15.5,
                height: 1.25,
                color: cs.onSurface,
                fontWeight: DesignTokens.fontWeightMedium,
              );
              final direction = Directionality.of(context);
              double measureText(String text, TextStyle style) {
                final painter = TextPainter(
                  text: TextSpan(text: text, style: style),
                  textDirection: direction,
                  textScaler: textScaler,
                  maxLines: 1,
                )..layout();
                final width = painter.width;
                painter.dispose();
                return width;
              }

              final titleWidth = measureText(titleText, titleStyle);
              const generateTextStyle = TextStyle(
                fontSize: 13.5,
                fontWeight: DesignTokens.fontWeightMedium,
              );
              const badgeTextStyle = TextStyle(
                fontSize: 11.5,
                fontWeight: DesignTokens.fontWeightRegular,
              );
              final showGenerateButton =
                  !hasReview && !_generatedToday && _error == null;
              final generateWidth = showGenerateButton
                  ? math.max(
                      44.0,
                      measureText(
                            I18n.tr('mine.ai.generate'),
                            generateTextStyle,
                          ) +
                          28.0,
                    )
                  : 0.0;
              final statusPillWidth = hasReview
                  ? measureText(
                          I18n.tr('mine.ai.generated_today'),
                          badgeTextStyle,
                        ) +
                        20.0
                  : 0.0;
              final trailingWidth =
                  (hasHistory ? 44.0 : 0.0) +
                  generateWidth +
                  statusPillWidth +
                  (hasReview ? 44.0 : 0.0);
              final shouldWrap =
                  constraints.maxWidth < 300 && textScale > 1.15 ||
                  textScale > 1.45 ||
                  (42.0 + titleWidth + 8.0 + trailingWidth >
                      constraints.maxWidth);

              final iconBox = Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconTint,
                  borderRadius: BorderRadius.circular(iconRadius),
                ),
                child: Icon(Icons.auto_awesome, color: iconFg, size: 18),
              );
              final titleWidget = Text(titleText, style: titleStyle);
              final historyButton = hasHistory
                  ? IconButton(
                      key: const ValueKey('mine_ai_review_history_button'),
                      tooltip: I18n.tr('ai_history.title'),
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      visualDensity: VisualDensity.standard,
                      iconSize: 18,
                      color: cs.onSurfaceVariant,
                      onPressed: () {
                        if (!actionOrigin.isCurrent()) return;
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const BrandRouteSurface(
                              child: AiHistoryScreen(),
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.history),
                    )
                  : null;
              final toggleButton = hasReview
                  ? IconButton(
                      key: const ValueKey('mine_ai_review_toggle'),
                      tooltip: I18n.tr(
                        _reviewExpanded ? 'mine.ai.collapse' : 'mine.ai.expand',
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      visualDensity: VisualDensity.standard,
                      onPressed: () =>
                          setState(() => _reviewExpanded = !_reviewExpanded),
                      icon: Icon(
                        _reviewExpanded
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                      ),
                    )
                  : null;

              Widget? generateButton;
              if (showGenerateButton) {
                final buttonTint = cs.primary.withValues(
                  alpha: isDark ? 0.22 : 0.12,
                );
                final buttonBg = Color.alphaBlend(buttonTint, cardBg);
                final buttonFg = appReadableForeground(buttonBg, cs.primary);
                generateButton = TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(actionOrigin, ai, historyGeneration),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    backgroundColor: buttonTint,
                    foregroundColor: buttonFg,
                    shape: const StadiumBorder(),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: generateTextStyle,
                  ),
                  child: _busy
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: buttonFg,
                          ),
                        )
                      : Text(I18n.tr('mine.ai.generate')),
                );
              }

              final statusBadgeFill = cs.surfaceContainerHighest.withValues(
                alpha: isDark ? 0.36 : 0.55,
              );
              final statusBadgeFg = appReadableForeground(
                Color.alphaBlend(statusBadgeFill, cardBg),
                cs.onSurface.withValues(alpha: 0.70),
              );
              final statusBadge = hasReview
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: statusBadgeFill,
                        borderRadius: BorderRadius.circular(
                          DesignTokens.radiusPill,
                        ),
                      ),
                      child: Text(
                        I18n.tr('mine.ai.generated_today'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.15,
                          color: statusBadgeFg,
                          fontWeight: DesignTokens.fontWeightRegular,
                        ),
                      ),
                    )
                  : null;

              if (shouldWrap) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        iconBox,
                        const SizedBox(width: 8),
                        Expanded(child: titleWidget),
                        ?toggleButton,
                      ],
                    ),
                    if (historyButton != null ||
                        generateButton != null ||
                        statusBadge != null) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ?historyButton,
                          ?statusBadge,
                          ?generateButton,
                        ],
                      ),
                    ],
                  ],
                );
              }

              return Row(
                children: [
                  iconBox,
                  const SizedBox(width: 8),
                  Expanded(child: titleWidget),
                  ?historyButton,
                  if (statusBadge != null) ...[
                    const SizedBox(width: 4),
                    statusBadge,
                  ],
                  if (generateButton != null) ...[
                    const SizedBox(width: 4),
                    generateButton,
                  ],
                  ?toggleButton,
                ],
              );
            },
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Builder(
                builder: (context) {
                  final err = _error!;
                  final message = err is AiException
                      ? err.message
                      : AccountUiCopy.formatError(err);
                  final isEn = I18n.current == AppLocale.en;
                  final showLogin =
                      _authOwner != null && !_authOwner!.state.isLoggedIn;
                  final errorTint = cs.error.withValues(
                    alpha: isDark ? 0.16 : 0.08,
                  );
                  final errorBg = Color.alphaBlend(errorTint, cardBg);
                  final errorFg = appReadableForeground(errorBg, cs.error);
                  final actionTint = cs.error.withValues(
                    alpha: isDark ? 0.24 : 0.12,
                  );
                  final actionBg = Color.alphaBlend(actionTint, errorBg);
                  final actionFg = appReadableForeground(actionBg, cs.error);

                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    decoration: BoxDecoration(
                      color: errorTint,
                      borderRadius: BorderRadius.circular(iconRadius),
                      border: Border.all(
                        color: cs.error.withValues(alpha: isDark ? 0.30 : 0.18),
                        width: 0.45,
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (context, errorConstraints) {
                        final actionButton = TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            backgroundColor: actionTint,
                            foregroundColor: actionFg,
                            shape: const StadiumBorder(),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: DesignTokens.fontWeightMedium,
                            ),
                          ),
                          onPressed: _busy
                              ? null
                              : showLogin
                              ? () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const LoginScreen(),
                                    ),
                                  );
                                }
                              : () => _run(actionOrigin, ai, historyGeneration),
                          child: Text(
                            showLogin
                                ? (isEn ? 'Sign in' : '去登录')
                                : I18n.tr('action.retry'),
                          ),
                        );

                        return Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: errorConstraints.maxWidth,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Icon(
                                      Icons.error_outline,
                                      size: 16,
                                      color: errorFg,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      message,
                                      style: TextStyle(
                                        color: errorFg,
                                        fontSize: 13.5,
                                        height: 1.45,
                                        fontWeight: DesignTokens.fontWeightRegular,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            actionButton,
                          ],
                        );
                      },
                    ),
                  );
                },
              ),
            )
          else if (_result != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WeeklyReviewStatsStrip(
                    stats:
                        _review?.weeklyStats ??
                        WeeklyReviewStats.fromLegacy(_review?.summary ?? ''),
                    fallbackSummary: _summary,
                  ),
                  ClipRect(
                    key: const ValueKey('mine_ai_review_content'),
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: _reviewExpanded
                          ? Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Divider(
                                    height: 1,
                                    thickness: 0.45,
                                    color: cs.outlineVariant.withValues(
                                      alpha: isDark ? 0.28 : 0.22,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  WeeklyReviewBody(content: _result!),
                                ],
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                  if (_reviewExpanded) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton.icon(
                        key: const ValueKey('mine_ai_review_copy_button'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          visualDensity: VisualDensity.standard,
                          foregroundColor: appReadableForeground(
                            cardBg,
                            cs.onSurface.withValues(alpha: 0.72),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          textStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: DesignTokens.fontWeightMedium,
                          ),
                        ),
                        onPressed: () async {
                          final text = _result;
                          if (text == null || text.isEmpty) return;
                          final messenger = ScaffoldMessenger.maybeOf(context);
                          await Clipboard.setData(ClipboardData(text: text));
                          if (!mounted) return;
                          messenger?.showSnackBar(
                            SnackBar(
                              content: _MineFeedbackText(
                                () => I18n.tr('ai_history.copy.done'),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_outlined, size: 15),
                        label: Text(
                          I18n.current == AppLocale.en
                              ? 'Copy review'
                              : '复制回顾',
                        ),
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 4),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        visualDensity: VisualDensity.standard,
                        foregroundColor: appReadableForeground(
                          cardBg,
                          cs.primary,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 8,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: DesignTokens.fontWeightMedium,
                        ),
                      ),
                      onPressed: () => setState(() => _reviewExpanded = true),
                      icon: const Icon(Icons.chevron_right, size: 16),
                      label: Text(I18n.tr('mine.ai.expand_full')),
                    ),
                  ],
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: WeeklyReviewStatsStrip(stats: _currentStatsFor(now)),
            ),
        ],
      ),
    );
  }
}

class _TileGroup extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;
  final int columns;

  const _TileGroup({
    required this.title,
    required this.icon,
    required this.children,
    this.columns = 1,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hPad = MediaQuery.widthOf(context) < 350 ? 12.0 : 16.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
            child: Row(
              children: [
                Icon(icon, size: 15, color: cs.primary.withValues(alpha: 0.82)),
                const SizedBox(width: 6),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      softWrap: true,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13.5,
                        height: 1.2,
                        fontWeight: DesignTokens.fontWeightMedium,
                        letterSpacing: 0.15,
                        color: cs.onSurface.withValues(alpha: 0.78),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          RepaintBoundary(
            child: AppSurfaceCard(
              color: appSurfaceStyleOf(context) == null
                  ? cs.surfaceContainerLow
                  : null,
              elevation: 0,
              border:
                  appSurfaceStyleOf(context)?.cardBorder ??
                  Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.16),
                    width: 0.45,
                  ),
              padding: EdgeInsets.zero,
              child: columns > 1
                  ? LayoutBuilder(
                      builder: (context, constraints) {
                        const gap = DesignTokens.spaceXs;
                        final cellWidth = (constraints.maxWidth - gap) / 2;
                        if (cellWidth < 240) return _singleColumn(cs);
                        return Wrap(
                          spacing: gap,
                          crossAxisAlignment: WrapCrossAlignment.start,
                          children: [
                            for (var i = 0; i < children.length; i++)
                              SizedBox(
                                width: cellWidth,
                                child: Column(
                                  children: [
                                    if (i >= 2) _divider(cs),
                                    children[i],
                                  ],
                                ),
                              ),
                          ],
                        );
                      },
                    )
                  : _singleColumn(cs),
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider(ColorScheme cs) => Divider(
    height: 0.5,
    thickness: 0.5,
    indent: 62,
    endIndent: 16,
    color: cs.outlineVariant.withValues(alpha: 0.48),
  );

  Widget _singleColumn(ColorScheme cs) {
    return Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) _divider(cs),
          children[i],
        ],
      ],
    );
  }
}

class _UpdateAvailableBadge extends StatelessWidget {
  final String? version;

  const _UpdateAvailableBadge({this.version});

  @override
  Widget build(BuildContext context) {
    final hasVersion = version != null && version!.trim().isNotEmpty;
    final text = hasVersion
        ? "${I18n.tr('mine.update.badge_version_prefix').trim()}\n${version!.trim()}"
        : I18n.tr('mine.update.badge');
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final surfaceStyle = appSurfaceStyleOf(context);
    final scaffoldBg = theme.scaffoldBackgroundColor;
    final cardFill = surfaceStyle?.cardFillColor;
    final cardBg = cardFill != null
        ? Color.alphaBlend(cardFill, scaffoldBg)
        : cs.surface;
    final fillBg = cs.error.withValues(alpha: 0.12);
    final compositedBg = Color.alphaBlend(fillBg, cardBg);
    final foreground = appReadableForeground(compositedBg, cs.error);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 118),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: cs.error, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: fillBg,
                borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
              ),
              child: Text(
                text,
                textAlign: TextAlign.center,
                softWrap: true,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: DesignTokens.fontWeightRegular,
                  height: 1.15,
                  color: foreground,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UnreadDot extends StatelessWidget {
  const _UnreadDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.error,
        shape: BoxShape.circle,
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final Color? color;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _Tile({
    required this.icon,
    required this.label,
    this.subtitle,
    this.color,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardBg = surfaceStyle?.cardFillColor != null
        ? Color.alphaBlend(
            surfaceStyle!.cardFillColor!,
            theme.scaffoldBackgroundColor,
          )
        : (surfaceStyle == null ? cs.surfaceContainerLow : cs.surface);
    final accent = color ?? switch (icon) {
      Icons.access_time ||
      Icons.hourglass_bottom_outlined ||
      Icons.notifications_outlined ||
      Icons.sync_problem_outlined => cs.mineAmber,
      Icons.book_outlined ||
      Icons.event_available_outlined ||
      Icons.lock_outline ||
      Icons.backup_outlined ||
      Icons.forum_outlined => cs.mineSage,
      Icons.apps_outlined ||
      Icons.school_outlined ||
      Icons.edit_note ||
      Icons.cake_outlined ||
      Icons.extension_outlined ||
      Icons.history_toggle_off_outlined => cs.mineIndigo,
      _ => cs.primary,
    };
    final tileTint = accent.withValues(alpha: isDark ? 0.16 : 0.10);
    final iconFg = appReadableForeground(
      Color.alphaBlend(tileTint, cardBg),
      Color.alphaBlend(cs.onSurface.withValues(alpha: 0.22), accent),
    );
    final stackTrailing = trailing != null &&
        (MediaQuery.widthOf(context) < 300 ||
            MediaQuery.textScalerOf(context).scale(14) > 21);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DesignTokens.radiusControl),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 34,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: tileTint,
                    borderRadius: BorderRadius.circular(
                      (surfaceStyle?.smallTileRadius ?? 12) * 0.75,
                    ),
                  ),
                  child: Icon(icon, color: iconFg, size: 17),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      softWrap: true,
                      style: appSecondaryMenuItemTextStyle(context).copyWith(
                        fontSize: 15,
                        height: 1.3,
                        color: cs.onSurface,
                        fontWeight: DesignTokens.fontWeightMedium,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        softWrap: true,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12.5,
                          height: 1.25,
                          color: cs.onSurface.withValues(alpha: 0.68),
                        ),
                      ),
                    ],
                    if (stackTrailing) ...[
                      const SizedBox(height: 6),
                      trailing!,
                    ],
                  ],
                ),
              ),
              if (!stackTrailing) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 118),
                  child:
                      trailing ??
                      Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: cs.onSurface.withValues(alpha: 0.34),
                      ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MineMenuSortSheet extends StatefulWidget {
  const _MineMenuSortSheet();

  @override
  State<_MineMenuSortSheet> createState() => _MineMenuSortSheetState();
}

class _MineMenuSortSheetState extends State<_MineMenuSortSheet> {
  @override
  void initState() {
    super.initState();
    I18n.localeListenable.addListener(_onLocaleChanged);
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_onLocaleChanged);
    super.dispose();
  }

  (String, IconData) _groupMeta(int groupIndex) {
    return switch (groupIndex) {
      4 => (I18n.tr('mine.group.action_plan'), Icons.explore_outlined),
      5 => (I18n.tr('mine.group.review'), Icons.insights_outlined),
      6 => (I18n.tr('mine.group.schedule'), Icons.calendar_today_outlined),
      7 => (I18n.tr('mine.group.personal'), Icons.tune_outlined),
      8 => (I18n.tr('mine.group.data'), Icons.hub_outlined),
      _ => (I18n.tr('mine.group.notifications'), Icons.notifications_none_outlined),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isEn = I18n.current == AppLocale.en;
    final prefs = context.watch<PreferencesProvider?>();
    final order =
        prefs?.mineMenuOrder ?? PreferencesProvider.defaultMineMenuOrder;
    final cs = Theme.of(context).colorScheme;

    return AppModalSheet(
      title: isEn ? 'Sort menu' : '菜单排序',
      maxWidth: 520,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < order.length; i++) ...[
            Builder(
              builder: (context) {
                final groupIndex = order[i];
                final (label, icon) = _groupMeta(groupIndex);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Icon(icon, size: 18, color: cs.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          softWrap: true,
                          style: appSecondaryMenuItemTextStyle(context),
                        ),
                      ),
                      IconButton(
                        key: ValueKey('mine_sort_up_$groupIndex'),
                        tooltip: isEn ? 'Move up' : '上移',
                        icon: const Icon(Icons.arrow_upward, size: 18),
                        visualDensity: VisualDensity.compact,
                        onPressed: prefs == null || i == 0
                            ? null
                            : () => prefs.moveMineMenuGroup(groupIndex, -1),
                      ),
                      IconButton(
                        key: ValueKey('mine_sort_down_$groupIndex'),
                        tooltip: isEn ? 'Move down' : '下移',
                        icon: const Icon(Icons.arrow_downward, size: 18),
                        visualDensity: VisualDensity.compact,
                        onPressed: prefs == null || i == order.length - 1
                            ? null
                            : () => prefs.moveMineMenuGroup(groupIndex, 1),
                      ),
                    ],
                  ),
                );
              },
            ),
            if (i < order.length - 1)
              Divider(
                height: 1,
                color: cs.outlineVariant.withValues(alpha: 0.14),
              ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                key: const ValueKey('mine_sort_reset_button'),
                onPressed: prefs == null ? null : () => prefs.resetMineMenuOrder(),
                child: Text(isEn ? 'Reset' : '恢复默认'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: appSecondaryFilledButtonStyle(context),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(isEn ? 'Done' : '完成'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
