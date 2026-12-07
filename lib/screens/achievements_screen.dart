import 'dart:io' show File;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duoyi/desktop_web/desktop_embedded_scope.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/account_preference_writes.dart';
import '../core/achievement_ui_copy.dart';
import '../core/achievements.dart';
import '../core/data_settings_ui_copy.dart';
import '../core/design_tokens.dart' show AppSurfaceStyle, DesignTokens;
import '../core/desktop_tokens.dart';
import '../core/growth_levels.dart';
import '../core/i18n.dart';
import '../core/productivity_challenges.dart';
import '../providers/achievement_provider.dart';
import '../providers/app_lock_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/habit_provider.dart';
import '../providers/theme_provider.dart';
import '../services/account_local_data_cleaner.dart';
import '../services/api_client.dart';
import '../services/app_update_service.dart';
import '../services/settings_action_origin.dart';
import '../services/web_file_download.dart';
import '../widgets/brand_background.dart';
import '../widgets/controller_dialog.dart';
import '../widgets/surface_components.dart';

enum _AchievementSectionTab { all, badges, challenges, shop }

enum _ShopCategoryFilter { all, focusBackdrop, avatarFrame, cardSkin }

Color _achieveOpaqueBackdrop(BuildContext context) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  return Color.alphaBlend(
    theme.scaffoldBackgroundColor,
    isDark ? const Color(0xFF121212) : Colors.white,
  );
}

Color _achieveCardBackground(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  final surfaceStyle = appSurfaceStyleOf(context);
  final effectiveFill = surfaceStyle?.cardFillColor ?? cs.surface;
  return Color.alphaBlend(effectiveFill, _achieveOpaqueBackdrop(context));
}

Color _achieveWorstLightGlassCardBackground(BuildContext context) {
  final surfaceStyle = appSurfaceStyleOf(context);
  if (Theme.of(context).brightness != Brightness.dark &&
      surfaceStyle == AppSurfaceStyle.liquidGlass &&
      surfaceStyle?.cardFillColor != null) {
    return Color.alphaBlend(
      surfaceStyle!.cardFillColor!,
      const Color(0xFFD4E3F6),
    );
  }
  return _achieveCardBackground(context);
}

Color _achieveSteppedColor(
  Color background,
  Color preferred, {
  Color? secondaryBackground,
  double minContrast = 5.0,
}) {
  bool meetsAll(Color candidate) {
    final effectivePrimary = Color.alphaBlend(candidate, background);
    if (appContrastRatio(background, effectivePrimary) < minContrast) {
      return false;
    }
    if (secondaryBackground != null) {
      final effectiveSecondary = Color.alphaBlend(
        candidate,
        secondaryBackground,
      );
      if (appContrastRatio(secondaryBackground, effectiveSecondary) <
          minContrast) {
        return false;
      }
    }
    return true;
  }

  if (meetsAll(preferred)) {
    return appReadableForeground(background, preferred);
  }
  final fallbackInk = background.computeLuminance() < 0.5
      ? Colors.white
      : const Color(0xFF111827);
  final safeInk = appReadableForeground(background, fallbackInk);
  for (var step = 1; step <= 14; step++) {
    final candidate = Color.lerp(preferred, safeInk, step / 14.0) ?? safeInk;
    if (meetsAll(candidate)) {
      return appReadableForeground(background, candidate);
    }
  }
  return safeInk;
}

Border _achieveCardBorder(BuildContext context, {Color? accent}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  if (accent != null) {
    return Border.all(
      color: accent.withValues(alpha: isDark ? 0.34 : 0.24),
      width: 0.5,
    );
  }
  final surfaceStyle = appSurfaceStyleOf(context);
  final themeBorder = surfaceStyle?.cardBorder;
  final hasEmptyThemeBorder =
      themeBorder != null &&
      themeBorder.top == BorderSide.none &&
      themeBorder.right == BorderSide.none &&
      themeBorder.bottom == BorderSide.none &&
      themeBorder.left == BorderSide.none;
  final hairlineColor = isDark
      ? cs.outlineVariant.withValues(alpha: 0.22)
      : (Color.lerp(DesignTokens.defaultBorder, cs.outlineVariant, 0.35) ??
                DesignTokens.defaultBorder)
            .withValues(alpha: 0.72);
  if (themeBorder == null || hasEmptyThemeBorder) {
    return Border.all(color: hairlineColor, width: 0.5);
  }
  return themeBorder;
}

Color _achieveWarmGold(BuildContext context) {
  return Theme.of(context).brightness == Brightness.dark
      ? DesignTokens.todoDueSoonDark
      : DesignTokens.todoDueSoon;
}

class AchievementsScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  const AchievementsScreen({super.key});

  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends State<AchievementsScreen> {
  _AchievementSectionTab _activeTab = _AchievementSectionTab.all;
  _ShopCategoryFilter _shopCategory = _ShopCategoryFilter.all;
  bool _shopBusy = false;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppLocale>(
    valueListenable: I18n.localeListenable,
    builder: (context, _, _) => _buildPage(context),
  );

  Widget _buildPage(BuildContext context) {
    final provider = context.watch<AchievementProvider>();
    final themeProvider = context.watch<ThemeProvider?>();
    final habitProvider = context.watch<HabitProvider?>();
    final authProvider = context.watch<AuthProvider?>();
    final all = Achievements.all;
    final unlocked = provider.unlockedCount;
    final actionOrigin = SettingsActionOrigin(context);
    final actionGeneration = provider.storageGeneration;

    final unlockedAchievements = _unlockedAchievements(provider);
    final challenges = provider.challenges;
    final streakDays = math.max(
      habitProvider?.longestCurrentStreak ?? 0,
      provider.snapshotFor('streak_7').current,
    );

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final routeBackground = isDark ? cs.surface : cs.surfaceContainerLowest;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final bottomPadding = 20.0 + MediaQuery.paddingOf(context).bottom;

    final showChallenges =
        _activeTab == _AchievementSectionTab.all ||
        _activeTab == _AchievementSectionTab.challenges;
    final showBadges =
        _activeTab == _AchievementSectionTab.all ||
        _activeTab == _AchievementSectionTab.badges;
    final showShop =
        _activeTab == _AchievementSectionTab.all ||
        _activeTab == _AchievementSectionTab.shop;
    final showLedger =
        provider.rewardLedger.isNotEmpty &&
        (_activeTab == _AchievementSectionTab.all ||
            _activeTab == _AchievementSectionTab.shop);

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : null,
      appBar: AppBar(
        title: Text(
          '${AchievementUiCopy.text('成就', 'Achievements')} · $unlocked / ${all.length}',
        ),
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: AchievementUiCopy.text('成就分享图', 'Share achievements'),
            icon: const Icon(Icons.ios_share_outlined),
            onPressed: () {
              if (!actionOrigin.isCurrent() ||
                  !identical(context.read<AchievementProvider?>(), provider) ||
                  provider.storageGeneration != actionGeneration) {
                return;
              }
              _showAchievementShareCard(
                context,
                provider: provider,
                unlockedAchievements: unlockedAchievements,
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(12, 10, 12, bottomPadding),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: DesktopTokens.reportMaxContentWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ProgressHeader(
                  unlocked: unlocked,
                  total: all.length,
                  coinBalance: provider.coinBalance,
                  lifetimeCoins: provider.lifetimeCoins,
                  growthLevel: provider.growthLevel,
                  streakDays: streakDays,
                ),
                const SizedBox(height: 10),
                _AchievementSegmentBar(
                  selected: _activeTab,
                  onChanged: (next) {
                    if (_activeTab != next) {
                      setState(() => _activeTab = next);
                    }
                  },
                ),
                if (showLedger && _activeTab == _AchievementSectionTab.all) ...[
                  const SizedBox(height: 12),
                  _RewardLedgerCard(
                    entries: provider.rewardLedger.take(3).toList(),
                  ),
                ],
                if (showChallenges) ...[
                  if (challenges.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    AppSectionHeader(
                      title: AchievementUiCopy.text(
                        '每日/每周挑战',
                        'Daily and weekly challenges',
                      ),
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                    ),
                    for (final challenge in challenges) ...[
                      _ChallengeCard(challenge: challenge),
                      const SizedBox(height: 8),
                    ],
                  ] else if (_activeTab ==
                      _AchievementSectionTab.challenges) ...[
                    const SizedBox(height: 12),
                    _EmptySectionCard(
                      icon: Icons.bolt_outlined,
                      message: AchievementUiCopy.text(
                        '完成待办、习惯、专注或日记后，挑战进度会自动更新',
                        'Complete tasks, habits, focus or diary entries to track daily and weekly challenges.',
                      ),
                    ),
                  ],
                ],
                if (showBadges) ...[
                  const SizedBox(height: 12),
                  AppSectionHeader(
                    title: AchievementUiCopy.text('徽章墙', 'Badge collection'),
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final scale =
                          MediaQuery.textScalerOf(context).scale(14) / 14;
                      final columns = (constraints.maxWidth / (220 * scale))
                          .floor()
                          .clamp(1, 3);
                      return Column(
                        children: [
                          for (
                            var index = 0;
                            index < all.length;
                            index += columns
                          )
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (
                                      var column = 0;
                                      column < columns;
                                      column++
                                    ) ...[
                                      if (column > 0) const SizedBox(width: 10),
                                      Expanded(
                                        child: index + column < all.length
                                            ? _buildBadge(
                                                provider,
                                                all[index + column],
                                              )
                                            : const SizedBox.shrink(),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
                if (showShop) ...[
                  if (themeProvider != null) ...[
                    const SizedBox(height: 12),
                    _ShopSection(
                      themeProvider: themeProvider,
                      achievementProvider: provider,
                      authProvider: authProvider,
                      selectedCategory: _shopCategory,
                      busy: _shopBusy,
                      onCategoryChanged: (category) {
                        if (_shopCategory != category) {
                          setState(() => _shopCategory = category);
                        }
                      },
                      onRedeemOrEquip:
                          ({
                            required itemType,
                            required itemId,
                            required title,
                            required cost,
                            required isUnlocked,
                            required applyLocal,
                            required successMessage,
                          }) => _handleShopAction(
                            context,
                            themeProvider: themeProvider,
                            achievementProvider: provider,
                            itemType: itemType,
                            itemId: itemId,
                            title: title,
                            cost: cost,
                            isUnlocked: isUnlocked,
                            applyLocal: applyLocal,
                            successMessage: successMessage,
                          ),
                    ),
                  ],
                  if (showLedger &&
                      _activeTab == _AchievementSectionTab.shop) ...[
                    const SizedBox(height: 12),
                    _RewardLedgerCard(
                      entries: provider.rewardLedger.take(5).toList(),
                    ),
                  ],
                ],
              ],
            ),
          ),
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

  Widget _buildBadge(AchievementProvider provider, Achievement badge) {
    final snapshot = provider.snapshotFor(badge.id);
    return _BadgeCard(
      ach: badge,
      unlocked: snapshot.unlocked,
      current: badge.current == null && snapshot.target == null
          ? null
          : snapshot.current,
      target: snapshot.target,
      progress: snapshot.progress,
    );
  }

  List<Achievement> _unlockedAchievements(AchievementProvider provider) {
    final items = Achievements.all
        .where((achievement) => provider.snapshotFor(achievement.id).unlocked)
        .toList();
    items.sort((a, b) {
      final aTime =
          provider.snapshotFor(a.id).unlockedAt ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final bTime =
          provider.snapshotFor(b.id).unlockedAt ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return bTime.compareTo(aTime);
    });
    return items;
  }

  bool Function() _shopOperationGuard(
    BuildContext context, {
    required ThemeProvider themeProvider,
    required AchievementProvider achievementProvider,
  }) {
    final auth = context.read<AuthProvider?>();
    final rewardGeneration = achievementProvider.storageGeneration;
    final sessionGeneration = auth?.sessionGeneration ?? 0;
    final route = ModalRoute.of(context);
    final writeGeneration = AccountPreferenceWrites.generation;
    final accountGeneration = AccountLocalDataCleaner.accountDataGeneration;
    final token = auth?.state.token;
    final userId = auth?.state.userId;
    return () {
      if (!context.mounted) return false;
      if (route != null && (!route.isActive || !route.isCurrent)) return false;
      if (AccountPreferenceWrites.isBoundaryActive) return false;
      if (AccountPreferenceWrites.generation != writeGeneration) return false;
      if (!identical(context.read<ThemeProvider?>(), themeProvider)) {
        return false;
      }
      if (!identical(
        context.read<AchievementProvider?>(),
        achievementProvider,
      )) {
        return false;
      }
      if (achievementProvider.storageGeneration != rewardGeneration) {
        return false;
      }
      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(
        accountGeneration,
      )) {
        return false;
      }
      if (auth != null) {
        if (!identical(context.read<AuthProvider?>(), auth)) return false;
        if (auth.sessionGeneration != sessionGeneration) return false;
        if (auth.isAccountTransitionInProgress) return false;
        if (auth.isLocalAccountDataBlocked) return false;
        if (auth.state.token != token || auth.state.userId != userId) {
          return false;
        }
      }
      return true;
    };
  }

  void _showShopSnack(BuildContext context, String Function() messageResolver) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (context, _, _) => Text(messageResolver()),
        ),
      ),
    );
  }

  Object? _nestedShopMap(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      if (data[key] != null) return data[key];
    }
    for (final wrapperKey in const ['data', 'result', 'payload']) {
      final wrapper = data[wrapperKey];
      if (wrapper is Map) {
        final nested = _nestedShopMap(Map<String, dynamic>.from(wrapper), keys);
        if (nested != null) return nested;
      }
    }
    final user = data['user'];
    if (user is Map) {
      return _nestedShopMap(Map<String, dynamic>.from(user), keys);
    }
    return null;
  }

  Future<void> _handleShopAction(
    BuildContext context, {
    required ThemeProvider themeProvider,
    required AchievementProvider achievementProvider,
    required String itemType,
    required String itemId,
    required String title,
    required int cost,
    required bool isUnlocked,
    required Future<void> Function(bool Function() isCurrent) applyLocal,
    required String Function() successMessage,
  }) async {
    final isCurrent = _shopOperationGuard(
      context,
      themeProvider: themeProvider,
      achievementProvider: achievementProvider,
    );
    if (_shopBusy || !mounted || !isCurrent()) return;
    setState(() => _shopBusy = true);
    try {
      final authProvider = context.read<AuthProvider?>();
      if (authProvider != null && authProvider.state.isLoggedIn) {
        try {
          final res = await authProvider.applyThemeShopItem(
            itemType: itemType,
            itemId: itemId,
            title: title,
          );
          if (!isCurrent()) return;
          final themeState = _nestedShopMap(res, const [
            'theme_shop_state',
            'themeShopState',
            'theme',
          ]);
          final rewards = _nestedShopMap(res, const [
            'virtual_rewards',
            'virtualRewards',
            'rewards',
          ]);
          if (themeState is Map) {
            await themeProvider.applyShopStateFromServer(
              themeState,
              trusted: true,
            );
            if (!isCurrent()) return;
          }
          if (rewards is Map) {
            await achievementProvider.applyRewardsSnapshot(rewards);
            if (!isCurrent()) return;
          }
          if (themeState is! Map) {
            await applyLocal(isCurrent);
            if (!isCurrent()) return;
          }
          if (!context.mounted || !isCurrent()) return;
          _showShopSnack(context, successMessage);
          return;
        } catch (error) {
          if (!context.mounted || !isCurrent()) return;
          _showShopSnack(
            context,
            () => userVisibleApiError(
              error,
              fallbackMessage: DataSettingsUiCopy.themeSaveFailed,
            ),
          );
          return;
        }
      }

      final accountGeneration = AccountLocalDataCleaner.accountDataGeneration;
      final rewardGeneration = achievementProvider.storageGeneration;
      final sessionGeneration = authProvider?.sessionGeneration ?? 0;
      final token = authProvider?.state.token;
      final userId = authProvider?.state.userId;

      bool purchaseAuthorized() {
        if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(
          accountGeneration,
        )) {
          return false;
        }
        if (achievementProvider.storageGeneration != rewardGeneration) {
          return false;
        }
        if (authProvider != null) {
          return authProvider.sessionGeneration == sessionGeneration &&
              !authProvider.state.isLoggedIn &&
              !authProvider.isAccountTransitionInProgress &&
              !authProvider.isLocalAccountDataBlocked &&
              authProvider.state.token == token &&
              authProvider.state.userId == userId;
        }
        return true;
      }

      final ok = await themeProvider.redeemGuestItem(
        rewards: achievementProvider,
        itemType: itemType,
        itemId: itemId,
        title: title,
        reason: DataSettingsUiCopy.rewardShopReason,
        isAuthorized: purchaseAuthorized,
      );
      if (!context.mounted || !isCurrent()) return;
      if (!ok) {
        final isInsufficient = achievementProvider.coinBalance < cost;
        final missingCoins = cost - achievementProvider.coinBalance;
        _showShopSnack(
          context,
          () => isInsufficient
              ? DataSettingsUiCopy.insufficientCoins(missingCoins)
              : DataSettingsUiCopy.themeSaveFailed,
        );
        return;
      }
      _showShopSnack(context, successMessage);
    } catch (_) {
      if (context.mounted && isCurrent()) {
        _showShopSnack(context, () => DataSettingsUiCopy.themeSaveFailed);
      }
    } finally {
      if (mounted) setState(() => _shopBusy = false);
    }
  }

  Future<void> _showAchievementShareCard(
    BuildContext context, {
    required AchievementProvider provider,
    required List<Achievement> unlockedAchievements,
  }) async {
    final origin = SettingsActionOrigin(context);
    if (!origin.isCurrent()) return;
    final generation = provider.storageGeneration;
    final snapshot = _AchievementShareSnapshot(
      unlockedCount: provider.unlockedCount,
      totalCount: provider.totalCount,
      coinBalance: provider.coinBalance,
      lifetimeCoins: provider.lifetimeCoins,
      growthLevel: provider.growthLevel,
      achievements: List.unmodifiable(unlockedAchievements),
    );
    final changes = Listenable.merge([
      provider,
      AccountLocalDataCleaner.accountDataGenerationListenable,
      origin.preferences,
      context.read<AuthProvider?>(),
      context.read<AppLockProvider?>(),
      context.read<AppUpdateService?>(),
    ]);
    await showControllerDialog<void>(
      context: context,
      controllers: const <TextEditingController>[],
      builder: (_) => _AchievementShareDialog(
        snapshot: snapshot,
        changes: changes,
        isOwnerCurrent: () =>
            origin.isCurrent(checkRoute: false) &&
            identical(context.read<AchievementProvider?>(), provider) &&
            provider.storageGeneration == generation,
      ),
    );
  }
}

class _AchievementShareSnapshot {
  final int unlockedCount, totalCount, coinBalance, lifetimeCoins;
  final GrowthLevel growthLevel;
  final List<Achievement> achievements;
  const _AchievementShareSnapshot({
    required this.unlockedCount,
    required this.totalCount,
    required this.coinBalance,
    required this.lifetimeCoins,
    required this.growthLevel,
    required this.achievements,
  });

  String markdown() {
    final sb = StringBuffer()
      ..writeln('# ${AchievementUiCopy.text('多仪成就海报', 'Duoyi achievements')}')
      ..writeln()
      ..writeln(
        '- ${AchievementUiCopy.text('已解锁', 'Unlocked')}: $unlockedCount / $totalCount',
      )
      ..writeln(
        '- ${AchievementUiCopy.text('成长等级', 'Growth level')}: Lv.${growthLevel.level} ${AchievementUiCopy.levelTitle(growthLevel)}',
      )
      ..writeln(
        '- ${AchievementUiCopy.text('当前时光币', 'Time coins')}: $coinBalance',
      )
      ..writeln(
        '- ${AchievementUiCopy.text('累计时光币', 'Lifetime coins')}: $lifetimeCoins',
      );
    if (achievements.isNotEmpty) {
      sb
        ..writeln()
        ..writeln('## ${AchievementUiCopy.text('最近解锁', 'Recently unlocked')}');
      for (final badge in achievements.take(8)) {
        sb.writeln(
          '- ${AchievementUiCopy.badgeTitle(badge)}: ${AchievementUiCopy.badgeDescription(badge)}',
        );
      }
    }
    return sb.toString();
  }

  Widget card() => _AchievementShareCard(
    unlockedCount: unlockedCount,
    totalCount: totalCount,
    coinBalance: coinBalance,
    lifetimeCoins: lifetimeCoins,
    growthLevel: growthLevel,
    achievements: achievements.take(5).toList(),
  );
}

class _AchievementSegmentBar extends StatelessWidget {
  final _AchievementSectionTab selected;
  final ValueChanged<_AchievementSectionTab> onChanged;

  const _AchievementSegmentBar({
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _achieveCardBackground(context);
    final worstGlassBg = _achieveWorstLightGlassCardBackground(context);
    final surfaceStyle = appSurfaceStyleOf(context);
    final outerRadius = surfaceStyle?.smallTileRadius ?? DesignTokens.radiusControl;
    final barBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.36 : 0.44),
      cardBg,
    );
    final worstBarBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.36 : 0.44),
      worstGlassBg,
    );
    final selectedBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.24 : 0.14),
      cardBg,
    );
    final worstSelectedBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.24 : 0.14),
      worstGlassBg,
    );
    final selectedFg = _achieveSteppedColor(
      selectedBg,
      cs.primary,
      secondaryBackground: worstSelectedBg,
      minContrast: 5.2,
    );
    final unselectedFg = _achieveSteppedColor(
      barBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstBarBg,
      minContrast: 5.0,
    );

    final segments = [
      (
        tab: _AchievementSectionTab.all,
        label: AchievementUiCopy.text('全部', 'All'),
      ),
      (
        tab: _AchievementSectionTab.badges,
        label: AchievementUiCopy.text('成就', 'Badges'),
      ),
      (
        tab: _AchievementSectionTab.challenges,
        label: AchievementUiCopy.text('挑战', 'Challenges'),
      ),
      (
        tab: _AchievementSectionTab.shop,
        label: AchievementUiCopy.text('商店', 'Shop'),
      ),
    ];

    final textScaler = MediaQuery.textScalerOf(context);
    final directionality = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final defaultStyle = DefaultTextStyle.of(context).style;
    const segmentTextStyle = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.normal,
      height: 1.2,
    );
    final measuredTextStyle = defaultStyle.merge(segmentTextStyle);

    return AppSurfaceCard(
      padding: const EdgeInsets.all(4),
      elevation: 0,
      boxShadow: const [],
      color: barBg,
      borderRadius: BorderRadius.circular(outerRadius),
      border: _achieveCardBorder(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          var maxLabelWidth = 0.0;
          for (final item in segments) {
            final painter = TextPainter(
              text: TextSpan(text: item.label, style: measuredTextStyle),
              textDirection: directionality,
              textScaler: textScaler,
              locale: locale,
              maxLines: 1,
            )..layout();
            if (painter.width > maxLabelWidth) maxLabelWidth = painter.width;
            painter.dispose();
          }
          const perSegmentChrome = 24.0;
          final requiredRowWidth =
              (maxLabelWidth + perSegmentChrome) * segments.length +
              (segments.length - 1) * 4.0;
          final fitsSingleRow =
              !constraints.maxWidth.isFinite ||
              constraints.maxWidth >= requiredRowWidth;

          Widget buildSegment(
            _AchievementSectionTab tab,
            String label, {
            required bool expand,
          }) {
            final isSelected = selected == tab;
            final fg = isSelected ? selectedFg : unselectedFg;
            final boxConstraints = !expand && constraints.maxWidth.isFinite
                ? BoxConstraints(
                    minHeight: 40,
                    maxWidth: constraints.maxWidth,
                  )
                : const BoxConstraints(minHeight: 40);
            final pill = Material(
              color: isSelected ? selectedBg : Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(outerRadius - 2),
                side: isSelected
                    ? BorderSide(
                        color: cs.primary.withValues(alpha: isDark ? 0.36 : 0.24),
                        width: 0.5,
                      )
                    : const BorderSide(color: Colors.transparent, width: 0.5),
              ),
              child: InkWell(
                key: ValueKey('achievement_tab_${tab.name}'),
                borderRadius: BorderRadius.circular(outerRadius - 2),
                onTap: () => onChanged(tab),
                child: ConstrainedBox(
                  constraints: boxConstraints,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Center(
                      widthFactor: expand ? null : 1.0,
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: segmentTextStyle.copyWith(color: fg),
                      ),
                    ),
                  ),
                ),
              ),
            );
            return expand ? Expanded(child: pill) : pill;
          }

          if (fitsSingleRow) {
            return Row(
              children: [
                for (var i = 0; i < segments.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  buildSegment(segments[i].tab, segments[i].label, expand: true),
                ],
              ],
            );
          }

          return Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final item in segments)
                buildSegment(item.tab, item.label, expand: false),
            ],
          );
        },
      ),
    );
  }
}

class _EmptySectionCard extends StatelessWidget {
  final IconData icon;
  final String message;

  const _EmptySectionCard({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardBg = _achieveCardBackground(context);
    final worstBg = _achieveWorstLightGlassCardBackground(context);
    final iconColor = _achieveSteppedColor(
      cardBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstBg,
      minContrast: 4.8,
    );
    return AppSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      elevation: 0,
      boxShadow: const [],
      border: _achieveCardBorder(context),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                cs.primary.withValues(alpha: 0.10),
                cardBg,
              ),
              borderRadius: BorderRadius.circular(
                appSurfaceStyleOf(context)?.smallTileRadius ??
                    DesignTokens.radiusControl,
              ),
              border: Border.all(
                color: cs.primary.withValues(alpha: 0.16),
                width: 0.5,
              ),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.normal,
                color: iconColor,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChallengeCard extends StatelessWidget {
  final ProductivityChallenge challenge;

  const _ChallengeCard({required this.challenge});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final completed = challenge.completed;
    final cardBg = _achieveCardBackground(context);
    final worstBg = _achieveWorstLightGlassCardBackground(context);
    final warmAmber = _achieveWarmGold(context);
    final baseAccent = completed ? warmAmber : cs.primary;
    final squircleBg = Color.alphaBlend(
      baseAccent.withValues(alpha: isDark ? 0.18 : 0.10),
      cardBg,
    );
    final squircleFg = _achieveSteppedColor(
      squircleBg,
      baseAccent,
      secondaryBackground: Color.alphaBlend(
        baseAccent.withValues(alpha: isDark ? 0.18 : 0.10),
        worstBg,
      ),
      minContrast: 4.8,
    );
    final pillBg = Color.alphaBlend(
      baseAccent.withValues(alpha: isDark ? 0.16 : 0.10),
      cardBg,
    );
    final pillFg = _achieveSteppedColor(
      pillBg,
      baseAccent,
      secondaryBackground: Color.alphaBlend(
        baseAccent.withValues(alpha: isDark ? 0.16 : 0.10),
        worstBg,
      ),
      minContrast: 4.8,
    );
    final titleColor = _achieveSteppedColor(
      cardBg,
      cs.onSurface,
      secondaryBackground: worstBg,
      minContrast: 5.0,
    );
    final mutedColor = _achieveSteppedColor(
      cardBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstBg,
      minContrast: 4.8,
    );
    final rewardFg = _achieveSteppedColor(
      cardBg,
      completed ? warmAmber : cs.onSurfaceVariant,
      secondaryBackground: worstBg,
      minContrast: 4.8,
    );

    return AppSurfaceCard(
      padding: const EdgeInsets.all(13),
      elevation: 0,
      boxShadow: const [],
      border: _achieveCardBorder(
        context,
        accent: completed ? warmAmber : null,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final stackReward =
              constraints.maxWidth.isFinite &&
              constraints.maxWidth < 235 * scale;
          final progressCount = Text(
            '${challenge.current.clamp(0, challenge.target)} / ${challenge.target}',
            style: TextStyle(
              color: mutedColor,
              fontSize: 11,
              fontWeight: FontWeight.normal,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          );
          final rewardIcon = Icon(
            completed ? Icons.check_circle_outline : Icons.toll_outlined,
            color: rewardFg,
            size: 18,
          );
          final rewardText = Text(
            '+${challenge.rewardCoins}',
            style: TextStyle(
              color: rewardFg,
              fontWeight: FontWeight.normal,
              fontSize: 12,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: squircleBg,
                  borderRadius: BorderRadius.circular(
                    appSurfaceStyleOf(context)?.smallTileRadius ??
                        DesignTokens.radiusControl,
                  ),
                  border: Border.all(
                    color: baseAccent.withValues(alpha: isDark ? 0.28 : 0.18),
                    width: 0.5,
                  ),
                ),
                child: Icon(challenge.icon, color: squircleFg, size: 18),
              ),
              SizedBox(width: stackReward ? 10 : 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          AchievementUiCopy.challengeTitle(challenge),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.normal,
                            color: titleColor,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: pillBg,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: baseAccent.withValues(alpha: 0.18),
                              width: 0.5,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  AchievementUiCopy.challengePeriod(challenge),
                                  style: TextStyle(
                                    color: pillFg,
                                    fontSize: 11,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AchievementUiCopy.challengeDescription(challenge),
                      style: TextStyle(
                        color: mutedColor,
                        fontSize: 12,
                        fontWeight: FontWeight.normal,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: challenge.progress,
                        minHeight: 4.5,
                        color: baseAccent,
                        backgroundColor: baseAccent.withValues(alpha: 0.14),
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (stackReward)
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            progressCount,
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                rewardIcon,
                                const SizedBox(width: 4),
                                Flexible(child: rewardText),
                              ],
                            ),
                          ],
                        ),
                      )
                    else
                      progressCount,
                  ],
                ),
              ),
              if (!stackReward) ...[
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    rewardIcon,
                    const SizedBox(height: 4),
                    rewardText,
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  final int unlocked;
  final int total;
  final int coinBalance;
  final int lifetimeCoins;
  final GrowthLevel growthLevel;
  final int streakDays;

  const _ProgressHeader({
    required this.unlocked,
    required this.total,
    required this.coinBalance,
    required this.lifetimeCoins,
    required this.growthLevel,
    required this.streakDays,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _achieveCardBackground(context);
    final worstBg = _achieveWorstLightGlassCardBackground(context);
    final warmAmber = _achieveWarmGold(context);
    final titleColor = _achieveSteppedColor(
      cardBg,
      cs.onSurface,
      secondaryBackground: worstBg,
      minContrast: 5.0,
    );
    final mutedColor = _achieveSteppedColor(
      cardBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstBg,
      minContrast: 4.8,
    );
    final squircleBg = Color.alphaBlend(
      warmAmber.withValues(alpha: isDark ? 0.18 : 0.11),
      cardBg,
    );
    final squircleFg = _achieveSteppedColor(
      squircleBg,
      warmAmber,
      secondaryBackground: Color.alphaBlend(
        warmAmber.withValues(alpha: isDark ? 0.18 : 0.11),
        worstBg,
      ),
      minContrast: 4.8,
    );
    final streakBg = Color.alphaBlend(
      warmAmber.withValues(alpha: isDark ? 0.16 : 0.10),
      cardBg,
    );
    final streakFg = _achieveSteppedColor(
      streakBg,
      warmAmber,
      secondaryBackground: Color.alphaBlend(
        warmAmber.withValues(alpha: isDark ? 0.16 : 0.10),
        worstBg,
      ),
      minContrast: 4.8,
    );
    final p = total == 0 ? 0.0 : unlocked / total;

    return AppSurfaceCard(
      padding: const EdgeInsets.all(14),
      elevation: 0,
      boxShadow: const [],
      border: _achieveCardBorder(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final stacked = constraints.maxWidth < 430 * scale;
          final summary = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: squircleBg,
                  borderRadius: BorderRadius.circular(
                    appSurfaceStyleOf(context)?.smallTileRadius ??
                        DesignTokens.radiusControl,
                  ),
                  border: Border.all(
                    color: warmAmber.withValues(alpha: isDark ? 0.30 : 0.20),
                    width: 0.5,
                  ),
                ),
                child: Icon(
                  Icons.emoji_events_outlined,
                  color: squircleFg,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AchievementUiCopy.text('你的成就', 'Your achievements'),
                      style: TextStyle(
                        color: mutedColor,
                        fontSize: 12.5,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '$unlocked / $total',
                          style: TextStyle(
                            color: titleColor,
                            fontSize: 18,
                            fontWeight: FontWeight.normal,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: streakBg,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: warmAmber.withValues(alpha: 0.20),
                              width: 0.5,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.local_fire_department_outlined,
                                size: 12,
                                color: streakFg,
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  AchievementUiCopy.text(
                                    '连续 $streakDays 天',
                                    '${streakDays}d streak',
                                  ),
                                  style: TextStyle(
                                    color: streakFg,
                                    fontSize: 11,
                                    fontWeight: FontWeight.normal,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: p,
                        minHeight: 5,
                        backgroundColor: cs.primary.withValues(alpha: 0.14),
                        color: cs.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final level = _LevelCoinPanel(
            coinBalance: coinBalance,
            lifetimeCoins: lifetimeCoins,
            growthLevel: growthLevel,
            stacked: stacked,
          );
          return stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [summary, const SizedBox(height: 12), level],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: summary),
                    const SizedBox(width: 12),
                    SizedBox(width: 186, child: level),
                  ],
                );
        },
      ),
    );
  }
}

class _LevelCoinPanel extends StatelessWidget {
  final int coinBalance;
  final int lifetimeCoins;
  final GrowthLevel growthLevel;
  final bool stacked;

  const _LevelCoinPanel({
    required this.coinBalance,
    required this.lifetimeCoins,
    required this.growthLevel,
    this.stacked = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _achieveCardBackground(context);
    final worstBg = _achieveWorstLightGlassCardBackground(context);
    final panelBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.34 : 0.42),
      cardBg,
    );
    final worstPanelBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.34 : 0.42),
      worstBg,
    );
    final warmAmber = _achieveWarmGold(context);
    final panelInk = _achieveSteppedColor(
      panelBg,
      cs.onSurface,
      secondaryBackground: worstPanelBg,
      minContrast: 5.0,
    );
    final panelMuted = _achieveSteppedColor(
      panelBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstPanelBg,
      minContrast: 4.8,
    );
    final coinInk = _achieveSteppedColor(
      panelBg,
      warmAmber,
      secondaryBackground: worstPanelBg,
      minContrast: 4.8,
    );
    final isMaxLevel = growthLevel.coinsForNextLevel <= 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: panelBg,
        borderRadius: BorderRadius.circular(
          appSurfaceStyleOf(context)?.smallTileRadius ??
              DesignTokens.radiusControl,
        ),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: isDark ? 0.24 : 0.32),
          width: 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: stacked
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          Text(
            'Lv.${growthLevel.level}',
            style: TextStyle(
              color: panelInk,
              fontSize: 16,
              fontWeight: FontWeight.normal,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            AchievementUiCopy.levelTitle(growthLevel),
            style: TextStyle(
              color: panelMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.normal,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: growthLevel.progress,
              minHeight: 4.5,
              backgroundColor: warmAmber.withValues(alpha: 0.16),
              color: warmAmber,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            isMaxLevel
                ? AchievementUiCopy.text('最高等级', 'Maximum level')
                : AchievementUiCopy.text(
                    '还差 ${growthLevel.coinsRemaining}',
                    '${growthLevel.coinsRemaining} coins to next level',
                  ),
            style: TextStyle(
              color: panelMuted,
              fontSize: 11,
              fontWeight: FontWeight.normal,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 5),
          Text(
            AchievementUiCopy.text(
              '时光币 $coinBalance',
              'Time coins $coinBalance',
            ),
            style: TextStyle(
              color: coinInk,
              fontSize: 11.5,
              fontWeight: FontWeight.normal,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            AchievementUiCopy.text(
              '累计 $lifetimeCoins',
              'Lifetime $lifetimeCoins',
            ),
            style: TextStyle(
              color: panelMuted,
              fontSize: 11,
              fontWeight: FontWeight.normal,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _RewardLedgerCard extends StatelessWidget {
  final List<RewardLedgerEntry> entries;

  const _RewardLedgerCard({required this.entries});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _achieveCardBackground(context);
    final worstBg = _achieveWorstLightGlassCardBackground(context);
    final warmAmber = _achieveWarmGold(context);
    final titleColor = _achieveSteppedColor(
      cardBg,
      cs.onSurface,
      secondaryBackground: worstBg,
      minContrast: 5.0,
    );
    final mutedColor = _achieveSteppedColor(
      cardBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstBg,
      minContrast: 4.8,
    );
    final headerIconFg = _achieveSteppedColor(
      cardBg,
      warmAmber,
      secondaryBackground: worstBg,
      minContrast: 4.8,
    );
    final dividerColor = cs.outlineVariant.withValues(
      alpha: isDark ? 0.22 : 0.30,
    );

    return AppSurfaceCard(
      padding: const EdgeInsets.all(14),
      elevation: 0,
      boxShadow: const [],
      border: _achieveCardBorder(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.toll_outlined, color: headerIconFg, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AchievementUiCopy.text(
                    '最近奖励/兑换',
                    'Recent rewards and redemptions',
                  ),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.normal,
                    color: titleColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0)
              Divider(height: 14, thickness: 0.5, color: dividerColor),
            _RewardLedgerRow(
              entry: entries[i],
              cardBg: cardBg,
              worstBg: worstBg,
              titleColor: titleColor,
              mutedColor: mutedColor,
              warmAmber: warmAmber,
            ),
          ],
        ],
      ),
    );
  }
}

class _RewardLedgerRow extends StatelessWidget {
  final RewardLedgerEntry entry;
  final Color cardBg;
  final Color worstBg;
  final Color titleColor;
  final Color mutedColor;
  final Color warmAmber;

  const _RewardLedgerRow({
    required this.entry,
    required this.cardBg,
    required this.worstBg,
    required this.titleColor,
    required this.mutedColor,
    required this.warmAmber,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isCredit = entry.coins >= 0;
    final accent = isCredit ? warmAmber : cs.error;
    final squircleBg = Color.alphaBlend(
      accent.withValues(alpha: isDark ? 0.16 : 0.10),
      cardBg,
    );
    final squircleFg = _achieveSteppedColor(
      squircleBg,
      accent,
      secondaryBackground: Color.alphaBlend(
        accent.withValues(alpha: isDark ? 0.16 : 0.10),
        worstBg,
      ),
      minContrast: 4.8,
    );
    final deltaColor = _achieveSteppedColor(
      cardBg,
      isCredit ? cs.primary : cs.error,
      secondaryBackground: worstBg,
      minContrast: 4.8,
    );

    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: squircleBg,
            borderRadius: BorderRadius.circular(
              appSurfaceStyleOf(context)?.smallTileRadius ??
                  DesignTokens.radiusControl,
            ),
            border: Border.all(
              color: accent.withValues(alpha: isDark ? 0.26 : 0.16),
              width: 0.5,
            ),
          ),
          child: Icon(
            isCredit ? Icons.add_circle_outline : Icons.redeem_outlined,
            color: squircleFg,
            size: 18,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AchievementUiCopy.ledgerTitle(entry),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.normal,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                AchievementUiCopy.ledgerReason(entry),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.normal,
                  color: mutedColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          isCredit ? '+${entry.coins}' : '${entry.coins}',
          style: TextStyle(
            fontSize: 13,
            color: deltaColor,
            fontWeight: FontWeight.normal,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

typedef _ShopRedeemCallback =
    Future<void> Function({
      required String itemType,
      required String itemId,
      required String title,
      required int cost,
      required bool isUnlocked,
      required Future<void> Function(bool Function() isCurrent) applyLocal,
      required String Function() successMessage,
    });

class _ShopSection extends StatelessWidget {
  final ThemeProvider themeProvider;
  final AchievementProvider achievementProvider;
  final AuthProvider? authProvider;
  final _ShopCategoryFilter selectedCategory;
  final bool busy;
  final ValueChanged<_ShopCategoryFilter> onCategoryChanged;
  final _ShopRedeemCallback onRedeemOrEquip;

  const _ShopSection({
    required this.themeProvider,
    required this.achievementProvider,
    required this.authProvider,
    required this.selectedCategory,
    required this.busy,
    required this.onCategoryChanged,
    required this.onRedeemOrEquip,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _achieveCardBackground(context);
    final worstBg = _achieveWorstLightGlassCardBackground(context);
    final warmAmber = _achieveWarmGold(context);
    final visibleCoins = authProvider?.state.isLoggedIn == true
        ? authProvider!.state.coinBalance
        : achievementProvider.coinBalance;
    final coinChipBg = Color.alphaBlend(
      warmAmber.withValues(alpha: isDark ? 0.16 : 0.10),
      cardBg,
    );
    final coinChipFg = _achieveSteppedColor(
      coinChipBg,
      warmAmber,
      secondaryBackground: Color.alphaBlend(
        warmAmber.withValues(alpha: isDark ? 0.16 : 0.10),
        worstBg,
      ),
      minContrast: 4.8,
    );

    final categoryOptions = [
      (
        filter: _ShopCategoryFilter.all,
        label: AchievementUiCopy.text('全部', 'All'),
      ),
      (
        filter: _ShopCategoryFilter.focusBackdrop,
        label: DataSettingsUiCopy.focusBackdropSectionTitle,
      ),
      (
        filter: _ShopCategoryFilter.avatarFrame,
        label: DataSettingsUiCopy.avatarFrameSectionTitle,
      ),
      (
        filter: _ShopCategoryFilter.cardSkin,
        label: DataSettingsUiCopy.cardSkinSectionTitle,
      ),
    ];

    final hasCustomBackdrop =
        themeProvider.activeFocusBackdrop.id !=
        ThemeProvider.defaultFocusBackdropId;
    final hasCustomFrame =
        themeProvider.activeAvatarFrame.id !=
        ThemeProvider.defaultAvatarFrameId;
    final hasCustomSkin =
        themeProvider.activeCardSkin.id != ThemeProvider.defaultCardSkinId;

    final cards = <Widget>[];
    if (selectedCategory == _ShopCategoryFilter.all ||
        selectedCategory == _ShopCategoryFilter.focusBackdrop) {
      for (final backdrop in themeProvider.focusBackdrops) {
        if (backdrop.cost <= 0 && !hasCustomBackdrop) {
          continue;
        }
        final isActive = themeProvider.activeFocusBackdrop.id == backdrop.id;
        final isUnlocked = themeProvider.isFocusBackdropUnlocked(backdrop.id);
        final name = DataSettingsUiCopy.focusBackdropName(
          backdrop.id,
          backdrop.name,
        );
        final desc = DataSettingsUiCopy.focusBackdropDescription(
          backdrop.id,
          backdrop.description,
        );
        cards.add(
          _ShopRewardCard(
            key: ValueKey('achievement_shop_backdrop_${backdrop.id}'),
            icon: backdrop.icon,
            title: name,
            description: desc,
            cost: backdrop.cost,
            isActive: isActive,
            isUnlocked: isUnlocked,
            canAfford: visibleCoins >= backdrop.cost,
            busy: busy,
            onPressed: () => onRedeemOrEquip(
              itemType: 'focus_backdrop',
              itemId: backdrop.id,
              title: DataSettingsUiCopy.redeemFocusBackdropTitle(name),
              cost: backdrop.cost,
              isUnlocked: isUnlocked,
              applyLocal: (isCurrent) async {
                if (!isCurrent()) return;
                if (!isUnlocked) {
                  await themeProvider.unlockFocusBackdrop(backdrop.id);
                  if (!isCurrent()) return;
                }
                await themeProvider.setFocusBackdrop(backdrop.id);
              },
              successMessage: () {
                final liveName = DataSettingsUiCopy.focusBackdropName(
                  backdrop.id,
                  backdrop.name,
                );
                return isUnlocked
                    ? DataSettingsUiCopy.themeApplied(liveName)
                    : DataSettingsUiCopy.themeRedeemedAndApplied(liveName);
              },
            ),
          ),
        );
      }
    }

    if (selectedCategory == _ShopCategoryFilter.all ||
        selectedCategory == _ShopCategoryFilter.avatarFrame) {
      for (final frame in themeProvider.avatarFrames) {
        if (frame.cost <= 0 && !hasCustomFrame) {
          continue;
        }
        final isActive = themeProvider.activeAvatarFrame.id == frame.id;
        final isUnlocked = themeProvider.isAvatarFrameUnlocked(frame.id);
        final name = DataSettingsUiCopy.avatarFrameName(frame.id, frame.name);
        final desc = DataSettingsUiCopy.avatarFrameDescription(
          frame.id,
          frame.description,
        );
        cards.add(
          _ShopRewardCard(
            key: ValueKey('achievement_shop_frame_${frame.id}'),
            icon: frame.icon,
            title: name,
            description: desc,
            cost: frame.cost,
            isActive: isActive,
            isUnlocked: isUnlocked,
            canAfford: visibleCoins >= frame.cost,
            busy: busy,
            onPressed: () => onRedeemOrEquip(
              itemType: 'avatar_frame',
              itemId: frame.id,
              title: DataSettingsUiCopy.redeemAvatarFrameTitle(name),
              cost: frame.cost,
              isUnlocked: isUnlocked,
              applyLocal: (isCurrent) async {
                if (!isCurrent()) return;
                if (!isUnlocked) {
                  await themeProvider.unlockAvatarFrame(frame.id);
                  if (!isCurrent()) return;
                }
                await themeProvider.setAvatarFrame(frame.id);
              },
              successMessage: () {
                final liveName = DataSettingsUiCopy.avatarFrameName(
                  frame.id,
                  frame.name,
                );
                return isUnlocked
                    ? DataSettingsUiCopy.themeApplied(liveName)
                    : DataSettingsUiCopy.themeRedeemedAndApplied(liveName);
              },
            ),
          ),
        );
      }
    }

    if (selectedCategory == _ShopCategoryFilter.all ||
        selectedCategory == _ShopCategoryFilter.cardSkin) {
      for (final skin in themeProvider.cardSkins) {
        if (skin.cost <= 0 && !hasCustomSkin) {
          continue;
        }
        final isActive = themeProvider.activeCardSkin.id == skin.id;
        final isUnlocked = themeProvider.isCardSkinUnlocked(skin.id);
        final name = DataSettingsUiCopy.cardSkinName(skin.id, skin.name);
        final desc = DataSettingsUiCopy.cardSkinDescription(
          skin.id,
          skin.description,
        );
        cards.add(
          _ShopRewardCard(
            key: ValueKey('achievement_shop_skin_${skin.id}'),
            icon: skin.icon,
            title: name,
            description: desc,
            cost: skin.cost,
            isActive: isActive,
            isUnlocked: isUnlocked,
            canAfford: visibleCoins >= skin.cost,
            busy: busy,
            onPressed: () => onRedeemOrEquip(
              itemType: 'card_skin',
              itemId: skin.id,
              title: DataSettingsUiCopy.redeemCardSkinTitle(name),
              cost: skin.cost,
              isUnlocked: isUnlocked,
              applyLocal: (isCurrent) async {
                if (!isCurrent()) return;
                if (!isUnlocked) {
                  await themeProvider.unlockCardSkin(skin.id);
                  if (!isCurrent()) return;
                }
                await themeProvider.setCardSkin(skin.id);
              },
              successMessage: () {
                final liveName = DataSettingsUiCopy.cardSkinName(
                  skin.id,
                  skin.name,
                );
                return isUnlocked
                    ? DataSettingsUiCopy.themeApplied(liveName)
                    : DataSettingsUiCopy.themeRedeemedAndApplied(liveName);
              },
            ),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                AchievementUiCopy.text('时光币商店', 'Reward shop'),
                style: appSecondaryMenuItemTextStyle(context).copyWith(
                  color: cs.onSurface,
                  fontSize: DesignTokens.fontSizeMd,
                  fontWeight: FontWeight.normal,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: coinChipBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: warmAmber.withValues(alpha: 0.22),
                    width: 0.5,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.toll_outlined, size: 13, color: coinChipFg),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        DataSettingsUiCopy.coinCount(visibleCoins),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: coinChipFg,
                          fontWeight: FontWeight.normal,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final option in categoryOptions)
              _buildCategoryChip(
                context,
                label: option.label,
                selected: selectedCategory == option.filter,
                onTap: () => onCategoryChanged(option.filter),
              ),
          ],
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < cards.length; i++) ...[
          cards[i],
          if (i + 1 < cards.length) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildCategoryChip(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _achieveCardBackground(context);
    final worstBg = _achieveWorstLightGlassCardBackground(context);
    final chipBg = selected
        ? Color.alphaBlend(
            cs.primary.withValues(alpha: isDark ? 0.22 : 0.12),
            cardBg,
          )
        : cardBg;
    final worstChipBg = selected
        ? Color.alphaBlend(
            cs.primary.withValues(alpha: isDark ? 0.22 : 0.12),
            worstBg,
          )
        : worstBg;
    final chipFg = _achieveSteppedColor(
      chipBg,
      selected ? cs.primary : cs.onSurfaceVariant,
      secondaryBackground: worstChipBg,
      minContrast: 4.8,
    );

    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: chipFg,
          fontWeight: FontWeight.normal,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
      backgroundColor: chipBg,
      selectedColor: chipBg,
      side: BorderSide(
        color: selected
            ? cs.primary.withValues(alpha: isDark ? 0.40 : 0.28)
            : cs.outlineVariant.withValues(alpha: isDark ? 0.24 : 0.34),
        width: 0.5,
      ),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
  }
}

class _ShopRewardCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final int cost;
  final bool isActive;
  final bool isUnlocked;
  final bool canAfford;
  final bool busy;
  final VoidCallback onPressed;

  const _ShopRewardCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.cost,
    required this.isActive,
    required this.isUnlocked,
    required this.canAfford,
    required this.busy,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _achieveCardBackground(context);
    final worstBg = _achieveWorstLightGlassCardBackground(context);
    final warmAmber = _achieveWarmGold(context);
    final effectiveAccent = isActive ? cs.primary : warmAmber;
    final squircleBg = Color.alphaBlend(
      effectiveAccent.withValues(alpha: isDark ? 0.16 : 0.10),
      cardBg,
    );
    final squircleFg = _achieveSteppedColor(
      squircleBg,
      effectiveAccent,
      secondaryBackground: Color.alphaBlend(
        effectiveAccent.withValues(alpha: isDark ? 0.16 : 0.10),
        worstBg,
      ),
      minContrast: 4.8,
    );
    final titleColor = _achieveSteppedColor(
      cardBg,
      cs.onSurface,
      secondaryBackground: worstBg,
      minContrast: 5.0,
    );
    final mutedColor = _achieveSteppedColor(
      cardBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstBg,
      minContrast: 4.8,
    );
    final statusBg = Color.alphaBlend(
      (isActive ? cs.primary : cs.surfaceContainerHighest).withValues(
        alpha: isActive ? (isDark ? 0.18 : 0.11) : (isDark ? 0.30 : 0.44),
      ),
      cardBg,
    );
    final statusFg = _achieveSteppedColor(
      statusBg,
      isActive ? cs.primary : cs.onSurfaceVariant,
      minContrast: 4.8,
    );
    final actionBg = isUnlocked
        ? Color.alphaBlend(
            cs.primary.withValues(alpha: isDark ? 0.18 : 0.10),
            cardBg,
          )
        : Color.alphaBlend(
            warmAmber.withValues(alpha: isDark ? 0.20 : 0.12),
            cardBg,
          );
    final actionFg = _achieveSteppedColor(
      actionBg,
      isUnlocked ? cs.primary : warmAmber,
      minContrast: 4.8,
    );
    final actionLabel = isActive
        ? AchievementUiCopy.text('已启用', 'Active')
        : isUnlocked
        ? AchievementUiCopy.text('使用', 'Apply')
        : AchievementUiCopy.text('兑换 $cost', 'Redeem $cost');

    return AppSurfaceCard(
      padding: const EdgeInsets.all(13),
      elevation: 0,
      boxShadow: const [],
      border: _achieveCardBorder(context, accent: isActive ? cs.primary : null),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final stackAction = constraints.maxWidth < 310 * scale;
          final infoRow = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: squircleBg,
                  borderRadius: BorderRadius.circular(
                    appSurfaceStyleOf(context)?.smallTileRadius ??
                        DesignTokens.radiusControl,
                  ),
                  border: Border.all(
                    color: effectiveAccent.withValues(
                      alpha: isDark ? 0.26 : 0.18,
                    ),
                    width: 0.5,
                  ),
                ),
                child: Icon(icon, size: 18, color: squircleFg),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.normal,
                            color: titleColor,
                          ),
                        ),
                        if (isUnlocked)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: statusBg,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: (isActive ? cs.primary : cs.outlineVariant)
                                    .withValues(alpha: 0.22),
                                width: 0.5,
                              ),
                            ),
                            child: Text(
                              isActive
                                  ? AchievementUiCopy.text('已启用', 'Active')
                                  : AchievementUiCopy.text('已拥有', 'Owned'),
                              style: TextStyle(
                                fontSize: 10.5,
                                color: statusFg,
                                fontWeight: FontWeight.normal,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.normal,
                        color: mutedColor,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final actionButton = isActive
              ? Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(
                      appSurfaceStyleOf(context)?.smallTileRadius ??
                          DesignTokens.radiusControl,
                    ),
                    border: Border.all(
                      color: cs.primary.withValues(alpha: 0.24),
                      width: 0.5,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_rounded, size: 15, color: statusFg),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          actionLabel,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.normal,
                            color: statusFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : OutlinedButton(
                  onPressed: busy ? null : onPressed,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: actionBg,
                    foregroundColor: actionFg,
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    side: BorderSide(
                      color: (isUnlocked ? cs.primary : warmAmber).withValues(
                        alpha: canAfford || isUnlocked ? 0.32 : 0.18,
                      ),
                      width: 0.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        appSurfaceStyleOf(context)?.smallTileRadius ??
                            DesignTokens.radiusControl,
                      ),
                    ),
                  ),
                  child: Text(
                    actionLabel,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.normal,
                      color: actionFg,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                );

          if (stackAction) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                infoRow,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: actionButton),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: infoRow),
              const SizedBox(width: 10),
              actionButton,
            ],
          );
        },
      ),
    );
  }
}

class _AchievementShareDialog extends StatefulWidget {
  final _AchievementShareSnapshot snapshot;
  final Listenable changes;
  final bool Function() isOwnerCurrent;
  const _AchievementShareDialog({
    required this.snapshot,
    required this.changes,
    required this.isOwnerCurrent,
  });
  @override
  State<_AchievementShareDialog> createState() =>
      _AchievementShareDialogState();
}

class _AchievementShareDialogState extends State<_AchievementShareDialog> {
  final GlobalKey _cardKey = GlobalKey();
  bool _saving = false;
  bool _removalScheduled = false;

  bool get _current =>
      mounted &&
      widget.isOwnerCurrent() &&
      ModalRoute.of(context)?.isCurrent == true;

  void _removeInvalidRoute() {
    if (_removalScheduled) return;
    _removalScheduled = true;
    final route = ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.isOwnerCurrent() && route?.isActive == true) {
        route!.navigator?.removeRoute(route);
      }
      _removalScheduled = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AchievementProvider?>();
    return AnimatedBuilder(
      animation: widget.changes,
      builder: (context, _) {
        if (!widget.isOwnerCurrent()) {
          _removeInvalidRoute();
          return const SizedBox.shrink();
        }
        return ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (context, _, _) => AppDialog(
            title: Text(AchievementUiCopy.text('成就分享图', 'Share achievements')),
            content: SingleChildScrollView(
              child: RepaintBoundary(
                key: _cardKey,
                child: widget.snapshot.card(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: _saving
                    ? null
                    : () {
                        if (_current) Navigator.of(context).pop();
                      },
                child: Text(AchievementUiCopy.text('关闭', 'Close')),
              ),
              TextButton.icon(
                onPressed: _saving ? null : _copyMarkdown,
                icon: const Icon(Icons.copy, size: 16),
                label: Text(AchievementUiCopy.text('复制文案', 'Copy text')),
              ),
              FilledButton.icon(
                onPressed: _saving ? null : _savePng,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.image_outlined, size: 16),
                label: Text(AchievementUiCopy.text('分享 PNG', 'Share PNG')),
              ),
            ],
          ),
        );
      },
    );
  }

  void _feedback(String zh, String en) {
    if (!_current) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (context, _, _) => Text(AchievementUiCopy.text(zh, en)),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _copyMarkdown() async {
    if (!_current || _saving) return;
    setState(() => _saving = true);
    try {
      await Clipboard.setData(ClipboardData(text: widget.snapshot.markdown()));
      if (!_current) return;
      _feedback('成就文案已复制', 'Achievement text copied');
    } catch (_) {
      _feedback('复制失败，请重试', 'Could not copy. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _savePng() async {
    if (!_current || _saving) return;
    final locale = I18n.current;
    final markdown = widget.snapshot.markdown();
    bool valid() => _current && I18n.current == locale;
    setState(() => _saving = true);
    ui.Image? image;
    File? file;
    bool shared = false;
    try {
      // Capture only after the repaint boundary reflects the selected locale.
      await WidgetsBinding.instance.endOfFrame;
      if (!valid()) return;
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) throw StateError('Share card unavailable');
      image = await boundary.toImage(pixelRatio: 3);
      if (!valid()) return;
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (!valid()) return;
      if (byteData == null) throw StateError('Image encoding failed');
      final pngBytes = byteData.buffer.asUint8List();
      final fileName =
          'duoyi_achievement_${DateTime.now().microsecondsSinceEpoch}.png';
      if (kIsWeb) {
        final result = await WebFileDownload.saveBytes(
          bytes: pngBytes,
          fileName: fileName,
          mimeType: 'image/png',
          shareText: markdown,
          shareSubject: AchievementUiCopy.text('多仪成就海报', 'Duoyi achievements'),
          canProceed: valid,
        );
        if (!valid() || !mounted) return;
        if (result.saved) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AchievementUiCopy.text(
                  '已下载成就海报：$fileName',
                  'Downloaded achievement poster: $fileName',
                ),
              ),
            ),
          );
        }
        return;
      }
      final dir = await getTemporaryDirectory();
      if (!valid()) return;
      file = File('${dir.path}/$fileName');
      await file.writeAsBytes(pngBytes, flush: true);
      if (!valid()) return;
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize || box.size.isEmpty) {
        throw StateError('Share origin unavailable');
      }
      final shareOrigin = box.localToGlobal(Offset.zero) & box.size;
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          sharePositionOrigin: shareOrigin,
          text: markdown,
          subject: AchievementUiCopy.text('多仪成就海报', 'Duoyi achievements'),
        ),
      );
      shared = true;
      if (!valid()) return;
      if (result.status == ShareResultStatus.unavailable) {
        _feedback('系统分享暂不可用，请重试', 'Sharing is unavailable. Please try again.');
      }
    } catch (_) {
      _feedback('分享失败，请重试', 'Could not share. Please try again.');
    } finally {
      image?.dispose();
      // Keep a shared file available for the receiving app; discard aborted captures.
      if (!shared && file != null) {
        try {
          await file.delete();
        } catch (_) {
          /* Best effort temporary cleanup. */
        }
      }
      if (mounted) setState(() => _saving = false);
    }
  }
}

const double _shareCardWidth = 360.0;
const double _shareCardPadding = 22.0;
const double _shareCardBorderWidth = 0.45;
const double _shareMetricSpacing = 8.0;
const double _shareCardInnerWidth =
    _shareCardWidth - 2 * _shareCardPadding - 2 * _shareCardBorderWidth;

class _AchievementShareCard extends StatelessWidget {
  final int unlockedCount;
  final int totalCount;
  final int coinBalance;
  final int lifetimeCoins;
  final GrowthLevel growthLevel;
  final List<Achievement> achievements;

  const _AchievementShareCard({
    required this.unlockedCount,
    required this.totalCount,
    required this.coinBalance,
    required this.lifetimeCoins,
    required this.growthLevel,
    required this.achievements,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final progress = totalCount == 0 ? 0.0 : unlockedCount / totalCount;
    return Container(
      width: _shareCardWidth,
      padding: const EdgeInsets.all(_shareCardPadding),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.16),
          width: _shareCardBorderWidth,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(DesignTokens.radiusCard),
            ),
            child: Icon(Icons.emoji_events, color: cs.primary, size: 24),
          ),
          const SizedBox(height: 10),
          Text(
            AchievementUiCopy.text('多仪成就海报', 'Duoyi achievements'),
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.normal),
          ),
          const SizedBox(height: 4),
          Text(
            AchievementUiCopy.text('持续积累的可见进步', 'See your progress grow'),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 18),
          Text(
            '$unlockedCount / $totalCount',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.normal,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              color: cs.primary,
              backgroundColor: cs.primary.withValues(alpha: 0.14),
            ),
          ),
          const SizedBox(height: 14),
          _buildMetrics(context, cs, progress),
          if (achievements.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              AchievementUiCopy.text('最近解锁', 'Recently unlocked'),
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.normal),
            ),
            const SizedBox(height: 8),
            for (final achievement in achievements)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: achievement.color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        achievement.icon,
                        size: 16,
                        color: achievement.color,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(AchievementUiCopy.badgeTitle(achievement)),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 12),
          Text(
            AchievementUiCopy.text('由多仪生成', 'Created with Duoyi'),
            style: TextStyle(
              fontSize: 11,
              color: cs.onSurface.withValues(alpha: 0.44),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetrics(BuildContext context, ColorScheme cs, double progress) {
    final metrics = [
      (
        label: AchievementUiCopy.text('时光币', 'Time coins'),
        value: '$coinBalance',
      ),
      (
        label: AchievementUiCopy.text('累计', 'Lifetime'),
        value: '$lifetimeCoins',
      ),
      (
        label: AchievementUiCopy.levelTitle(growthLevel),
        value: 'Lv.${growthLevel.level}',
      ),
      (
        label: AchievementUiCopy.text('完成度', 'Progress'),
        value: '${(progress * 100).round()}%',
      ),
    ];

    final textScaler = MediaQuery.textScalerOf(context);
    final defaultTextStyle = DefaultTextStyle.of(context).style;
    final valueStyle = defaultTextStyle.merge(
      const TextStyle(fontSize: 16, fontWeight: FontWeight.normal),
    );
    final labelStyle = defaultTextStyle.merge(
      TextStyle(fontSize: 11, color: cs.onSurface.withValues(alpha: 0.58)),
    );
    final directionality = Directionality.maybeOf(context) ?? TextDirection.ltr;
    final locale = Localizations.maybeLocaleOf(context);

    double measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: directionality,
        locale: locale,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    double maxRequiredWidth = 0.0;
    for (final m in metrics) {
      final valW = measure(m.value, valueStyle);
      if (valW > maxRequiredWidth) maxRequiredWidth = valW;
      for (final word in m.label.split(RegExp(r'\s+'))) {
        if (word.isEmpty) continue;
        final wordW = measure(word, labelStyle);
        if (wordW > maxRequiredWidth) maxRequiredWidth = wordW;
      }
    }

    final minTileWidth = maxRequiredWidth + 24.0;
    final mediaWidth = MediaQuery.sizeOf(context).width;
    final horizontalInset = mediaWidth < 360 ? 12.0 : 20.0;
    final dialogMaxWidth = (mediaWidth - horizontalInset * 2)
        .clamp(0.0, 420.0)
        .toDouble();
    final dialogContentMaxWidth = math.max(0.0, dialogMaxWidth - 48.0);
    final availableWidth = dialogContentMaxWidth >= _shareCardWidth
        ? _shareCardInnerWidth
        : math.max(
            0.0,
            dialogContentMaxWidth -
                2 * _shareCardPadding -
                2 * _shareCardBorderWidth,
          );
    final twoColumnWidth = math.max(
      0.0,
      (availableWidth - _shareMetricSpacing) / 2.0,
    );
    if (minTileWidth > twoColumnWidth) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < metrics.length; i++) ...[
            if (i > 0) const SizedBox(height: _shareMetricSpacing),
            _AchievementShareMetric(
              label: metrics[i].label,
              value: metrics[i].value,
            ),
          ],
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < metrics.length; i += 2) ...[
          if (i > 0) const SizedBox(height: _shareMetricSpacing),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _AchievementShareMetric(
                  label: metrics[i].label,
                  value: metrics[i].value,
                ),
              ),
              if (i + 1 < metrics.length) ...[
                const SizedBox(width: _shareMetricSpacing),
                Expanded(
                  child: _AchievementShareMetric(
                    label: metrics[i + 1].label,
                    value: metrics[i + 1].value,
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _AchievementShareMetric extends StatelessWidget {
  final String label;
  final String value;

  const _AchievementShareMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.normal,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: cs.onSurface.withValues(alpha: 0.58),
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeCard extends StatelessWidget {
  final Achievement ach;
  final bool unlocked;
  final int? current;
  final int? target;
  final double progress;

  const _BadgeCard({
    required this.ach,
    required this.unlocked,
    required this.current,
    required this.target,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _achieveCardBackground(context);
    final worstBg = _achieveWorstLightGlassCardBackground(context);
    final warmAmber = _achieveWarmGold(context);
    final accent = unlocked
        ? (Color.lerp(ach.color, warmAmber, 0.35) ?? warmAmber)
        : cs.onSurfaceVariant;
    final squircleBg = Color.alphaBlend(
      accent.withValues(alpha: unlocked ? (isDark ? 0.18 : 0.11) : 0.08),
      cardBg,
    );
    final squircleFg = _achieveSteppedColor(
      squircleBg,
      unlocked ? accent : cs.onSurfaceVariant,
      secondaryBackground: Color.alphaBlend(
        accent.withValues(alpha: unlocked ? (isDark ? 0.18 : 0.11) : 0.08),
        worstBg,
      ),
      minContrast: 4.8,
    );
    final pillBg = Color.alphaBlend(
      unlocked
          ? accent.withValues(alpha: isDark ? 0.18 : 0.11)
          : cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.30 : 0.44),
      cardBg,
    );
    final pillFg = _achieveSteppedColor(
      pillBg,
      unlocked ? accent : cs.onSurfaceVariant,
      secondaryBackground: Color.alphaBlend(
        unlocked
            ? accent.withValues(alpha: isDark ? 0.18 : 0.11)
            : cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.30 : 0.44),
        worstBg,
      ),
      minContrast: 5.0,
    );
    final titleColor = _achieveSteppedColor(
      cardBg,
      cs.onSurface,
      secondaryBackground: worstBg,
      minContrast: 5.0,
    );
    final descColor = _achieveSteppedColor(
      cardBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstBg,
      minContrast: 4.8,
    );

    return AppSurfaceCard(
      padding: const EdgeInsets.all(12),
      elevation: 0,
      boxShadow: const [],
      border: _achieveCardBorder(context, accent: unlocked ? accent : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: squircleBg,
                  borderRadius: BorderRadius.circular(
                    appSurfaceStyleOf(context)?.smallTileRadius ??
                        DesignTokens.radiusControl,
                  ),
                  border: Border.all(
                    color: accent.withValues(
                      alpha: unlocked ? (isDark ? 0.28 : 0.18) : 0.14,
                    ),
                    width: 0.5,
                  ),
                ),
                child: Icon(ach.icon, color: squircleFg, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      AchievementUiCopy.badgeTitle(ach),
                      style: TextStyle(
                        fontWeight: FontWeight.normal,
                        fontSize: 13.5,
                        color: titleColor,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: pillBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: (unlocked ? accent : cs.outlineVariant)
                              .withValues(alpha: 0.22),
                          width: 0.5,
                        ),
                      ),
                      child: Text(
                        unlocked
                            ? AchievementUiCopy.text('已解锁', 'Unlocked')
                            : AchievementUiCopy.text('进行中', 'In progress'),
                        style: TextStyle(
                          color: pillFg,
                          fontSize: 10.5,
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            AchievementUiCopy.badgeDescription(ach),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.normal,
              color: descColor,
              height: 1.4,
            ),
          ),
          if (current != null && target != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                backgroundColor: (unlocked ? accent : cs.primary).withValues(
                  alpha: 0.12,
                ),
                color: unlocked ? accent : cs.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$current / $target',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.normal,
                color: descColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
