import 'package:duoyi/desktop_web/desktop_embedded_scope.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/account_preference_writes.dart';
import '../core/app_brand.dart';
import '../core/data_settings_ui_copy.dart';
import '../core/design_tokens.dart';
import '../core/desktop_tokens.dart';
import '../core/i18n.dart';
import '../providers/achievement_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../services/account_local_data_cleaner.dart';
import '../services/api_client.dart';
import '../widgets/brand_background.dart';
import '../widgets/surface_components.dart';

const double _kThemeHairlineWidth = 0.5;

class ThemePickerScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  const ThemePickerScreen({super.key});

  @override
  State<ThemePickerScreen> createState() => _ThemePickerScreenState();
}

class _ThemePickerScreenState extends State<ThemePickerScreen> {
  bool _shopBusy = false;

  Color _hairlineBorderColor(ColorScheme cs, {required bool isDark}) {
    return isDark
        ? cs.outlineVariant.withValues(alpha: 0.26)
        : const Color(0xFFD6DDE8);
  }

  Color _resolveReadableForeground({
    required Iterable<Color> backgrounds,
    required Color preferred,
    double minContrast = 4.85,
  }) {
    final bgList = backgrounds.toList(growable: false);
    if (bgList.isEmpty) {
      return preferred;
    }

    bool meetsAll(Color fg, double threshold) {
      for (final bg in bgList) {
        final effective = Color.alphaBlend(fg, bg);
        if (appContrastRatio(bg, effective) < threshold) {
          return false;
        }
      }
      return true;
    }

    if (meetsAll(preferred, minContrast)) {
      return appReadableForeground(bgList.first, preferred);
    }

    var lumSum = 0.0;
    for (final bg in bgList) {
      lumSum += bg.computeLuminance();
    }
    final avgLum = lumSum / bgList.length;
    var hsl = HSLColor.fromColor(preferred.withValues(alpha: 1.0));
    for (var step = 0; step < 32; step++) {
      final nextL = avgLum >= 0.45
          ? (hsl.lightness - 0.03).clamp(0.0, 1.0)
          : (hsl.lightness + 0.03).clamp(0.0, 1.0);
      if ((nextL - hsl.lightness).abs() < 0.001) break;
      hsl = hsl.withLightness(nextL);
      final candidate = hsl.toColor();
      if (meetsAll(candidate, minContrast)) {
        return appReadableForeground(bgList.first, candidate);
      }
    }

    double minRatio(Color fg) {
      var min = double.infinity;
      for (final bg in bgList) {
        final r = appContrastRatio(bg, fg);
        if (r < min) min = r;
      }
      return min;
    }

    Color worstBgFor(Color fg) {
      var worst = bgList.first;
      var min = double.infinity;
      for (final bg in bgList) {
        final r = appContrastRatio(bg, fg);
        if (r < min) {
          min = r;
          worst = bg;
        }
      }
      return worst;
    }

    const dark = Color(0xFF111827);
    final candidates = <Color>[dark, Colors.white, Colors.black];
    Color best = dark;
    var bestMin = -1.0;
    for (final c in candidates) {
      final r = minRatio(c);
      if (r > bestMin) {
        bestMin = r;
        best = c;
      }
    }
    return appReadableForeground(worstBgFor(best), best);
  }

  Color _balanceForegroundColor({
    required Iterable<Color> surfaces,
    required ColorScheme cs,
  }) {
    return _resolveReadableForeground(
      backgrounds: surfaces,
      preferred: cs.primary,
      minContrast: 4.85,
    );
  }

  Color _priceForegroundColor({
    required Iterable<Color> surfaces,
    required Color accent,
    required bool isDark,
  }) {
    final alpha = isDark ? 0.16 : 0.10;
    final chipBackgrounds = surfaces.map(
      (s) => Color.alphaBlend(accent.withValues(alpha: alpha), s),
    );
    return _resolveReadableForeground(
      backgrounds: chipBackgrounds,
      preferred: accent,
      minContrast: 4.85,
    );
  }

  Color _descriptionForegroundColor({
    required Iterable<Color> surfaces,
    required ColorScheme cs,
    required bool isDark,
  }) {
    final preferred = cs.onSurface.withValues(alpha: isDark ? 0.72 : 0.74);
    final blendedPreferred = surfaces.isEmpty
        ? preferred
        : Color.alphaBlend(preferred, surfaces.first);
    return _resolveReadableForeground(
      backgrounds: surfaces,
      preferred: blendedPreferred,
      minContrast: 4.65,
    );
  }

  Color _widgetLabelForegroundColor({
    required Iterable<Color> surfaces,
    required ColorScheme cs,
    required bool isDark,
  }) {
    final preferred = cs.onSurface.withValues(alpha: isDark ? 0.78 : 0.78);
    final blendedPreferred = surfaces.isEmpty
        ? preferred
        : Color.alphaBlend(preferred, surfaces.first);
    return _resolveReadableForeground(
      backgrounds: surfaces,
      preferred: blendedPreferred,
      minContrast: 4.85,
    );
  }

  Color _inactiveOptionIconColor({
    required Iterable<Color> surfaces,
    required ColorScheme cs,
    required bool isDark,
  }) {
    final preferred = cs.onSurface.withValues(alpha: isDark ? 0.54 : 0.52);
    final blendedPreferred = surfaces.isEmpty
        ? preferred
        : Color.alphaBlend(preferred, surfaces.first);
    return _resolveReadableForeground(
      backgrounds: surfaces,
      preferred: blendedPreferred,
      minContrast: 3.4,
    );
  }

  Color _syncNoticeSubtitleForegroundColor({
    required BuildContext context,
    required Iterable<Color> routeSurfaces,
    required ColorScheme cs,
    required bool isDark,
  }) {
    if (isDark) {
      return appSecondaryDescriptionColor(context);
    }
    final preferred = Color.alphaBlend(
      appSecondaryDescriptionColor(context),
      routeSurfaces.first,
    );
    return _resolveReadableForeground(
      backgrounds: routeSurfaces,
      preferred: preferred,
      minContrast: 4.65,
    );
  }

  Color _activeOptionCheckmarkColor({
    required Color activeSurface,
    required Color accent,
    required ColorScheme cs,
  }) {
    return _resolveReadableForeground(
      backgrounds: [activeSurface],
      preferred: accent == cs.surface ? cs.primary : accent,
      minContrast: 4.85,
    );
  }

  String _styleDescription(BrandStyle style) {
    switch (style) {
      case BrandStyle.defaultBrand:
        return I18n.tr('theme.style.default.description');
      case BrandStyle.re0:
        return I18n.tr('theme.style.re0.description');
      case BrandStyle.genshin:
        return I18n.tr('theme.style.genshin.description');
      case BrandStyle.starRail:
        return I18n.tr('theme.style.star_rail.description');
      case BrandStyle.wuthering:
        return I18n.tr('theme.style.wuthering.description');
      case BrandStyle.zzz:
        return I18n.tr('theme.style.zzz.description');
      case BrandStyle.yanyun:
        return I18n.tr('theme.style.yanyun.description');
      case BrandStyle.botw:
        return I18n.tr('theme.style.botw.description');
      case BrandStyle.liquidGlass:
        return I18n.tr('theme.style.liquid_glass.description');
    }
  }

  String _styleName(AppBrand brand) => brand.localizedName;

  String _styleTag(BrandStyle style, AppLocale locale) {
    final (zh, en) = switch (style) {
      BrandStyle.defaultBrand => ('暖纸极简', 'Warm Paper'),
      BrandStyle.liquidGlass => ('液态玻璃', 'Liquid Glass'),
      BrandStyle.re0 => ('柔光手账', 'Soft Journal'),
      BrandStyle.genshin => ('提瓦特金纹', 'Gold Parchment'),
      BrandStyle.starRail => ('星海 HUD', 'Starlight HUD'),
      BrandStyle.wuthering => ('潮汐极简', 'Tide Minimal'),
      BrandStyle.zzz => ('街头机能', 'Urban Street'),
      BrandStyle.yanyun => ('宣纸墨韵', 'Xuan Scroll'),
      BrandStyle.botw => ('希卡石板', 'Sheikah Slate'),
    };
    return locale == AppLocale.en ? en : zh;
  }

  Widget _swatch(Color color, ColorScheme cs) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: cs.onSurface.withValues(alpha: 0.14),
          width: _kThemeHairlineWidth,
        ),
      ),
    );
  }

  int _visibleCoinBalance(
    AuthProvider authProvider,
    AchievementProvider achievementProvider,
  ) {
    return authProvider.state.isLoggedIn
        ? authProvider.state.coinBalance
        : achievementProvider.coinBalance;
  }

  bool Function() _accountOperationGuard(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final theme = context.read<ThemeProvider>();
    final rewards = context.read<AchievementProvider>();
    final rewardGeneration = rewards.storageGeneration;
    final sessionGeneration = auth.sessionGeneration;
    final route = ModalRoute.of(context);
    final writeGeneration = AccountPreferenceWrites.generation;
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    final token = auth.state.token;
    final userId = auth.state.userId;
    return () =>
        context.mounted &&
        (route == null || (route.isActive && route.isCurrent)) &&
        !AccountPreferenceWrites.isBoundaryActive &&
        AccountPreferenceWrites.generation == writeGeneration &&
        identical(context.read<AuthProvider>(), auth) &&
        identical(context.read<ThemeProvider>(), theme) &&
        identical(context.read<AchievementProvider>(), rewards) &&
        rewards.storageGeneration == rewardGeneration &&
        auth.sessionGeneration == sessionGeneration &&
        !auth.isAccountTransitionInProgress &&
        !auth.isLocalAccountDataBlocked &&
        AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation) &&
        auth.state.token == token &&
        auth.state.userId == userId;
  }

  List<Widget> _buildOptionGridRows(List<Widget> cards, bool useTwoColumns) {
    if (!useTwoColumns) return cards;
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += 2) {
      final first = cards[i];
      final second = i + 1 < cards.length ? cards[i + 1] : null;
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: 12),
            Expanded(child: second ?? const SizedBox.shrink()),
          ],
        ),
      );
    }
    return rows;
  }

  List<Widget> _wrapDesktopWidth(List<Widget> children) {
    return children
        .map(
          (child) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: DesktopTokens.reportMaxContentWidth,
              ),
              child: child,
            ),
          ),
        )
        .toList(growable: false);
  }

  Future<bool> _applyThemeShopItem(
    BuildContext context, {
    required ThemeProvider themeProvider,
    required AchievementProvider achievementProvider,
    required String itemType,
    required String itemId,
    required String title,
    required int cost,
    required bool isUnlocked,
    required Future<void> Function(bool Function() isCurrent) applyLocal,
  }) async {
    if (_shopBusy || !mounted || !_accountOperationGuard(context)()) {
      return false;
    }
    setState(() => _shopBusy = true);
    try {
      return await _applyThemeShopItemNow(
        context,
        themeProvider: themeProvider,
        achievementProvider: achievementProvider,
        itemType: itemType,
        itemId: itemId,
        title: title,
        cost: cost,
        isUnlocked: isUnlocked,
        applyLocal: applyLocal,
      );
    } finally {
      if (mounted) setState(() => _shopBusy = false);
    }
  }

  Future<bool> _applyThemeShopItemNow(
    BuildContext context, {
    required ThemeProvider themeProvider,
    required AchievementProvider achievementProvider,
    required String itemType,
    required String itemId,
    required String title,
    required int cost,
    required bool isUnlocked,
    required Future<void> Function(bool Function() isCurrent) applyLocal,
  }) async {
    final isCurrent = _accountOperationGuard(context);
    if (!isCurrent()) return false;
    final authProvider = context.read<AuthProvider>();
    if (authProvider.state.isLoggedIn) {
      try {
        final res = await authProvider.applyThemeShopItem(
          itemType: itemType,
          itemId: itemId,
          title: title,
        );
        if (!isCurrent()) return false;
        final themeState = _nestedMapValue(res, const [
          'theme_shop_state',
          'themeShopState',
          'theme',
        ]);
        final rewards = _nestedMapValue(res, const [
          'virtual_rewards',
          'virtualRewards',
          'rewards',
        ]);
        if (themeState is Map) {
          if (!isCurrent()) return false;
          await themeProvider.applyShopStateFromServer(
            themeState,
            trusted: true,
          );
          if (!isCurrent()) return false;
        }
        if (rewards is Map) {
          if (!isCurrent()) return false;
          await achievementProvider.applyRewardsSnapshot(rewards);
          if (!isCurrent()) return false;
        }
        if (themeState is! Map) {
          if (!isCurrent()) return false;
          await applyLocal(isCurrent);
        }
        return isCurrent();
      } catch (e) {
        if (!context.mounted || !isCurrent()) return false;
        _showDynamicFeedback(
          context,
          () => userVisibleApiError(
            e,
            fallbackMessage: DataSettingsUiCopy.themeSaveFailed,
          ),
        );
        return false;
      }
    }

    final accountGeneration = AccountLocalDataCleaner.accountDataGeneration;
    final sessionGeneration = authProvider.sessionGeneration;
    final token = authProvider.state.token;
    final userId = authProvider.state.userId;
    // Saving belongs to the captured account, even if this view is dismissed.
    bool purchaseAuthorized() =>
        AccountLocalDataCleaner.isCurrentAccountDataGeneration(
          accountGeneration,
        ) &&
        authProvider.sessionGeneration == sessionGeneration &&
        !authProvider.state.isLoggedIn &&
        !authProvider.isAccountTransitionInProgress &&
        !authProvider.isLocalAccountDataBlocked &&
        authProvider.state.token == token &&
        authProvider.state.userId == userId;
    try {
      final ok = await themeProvider.redeemGuestItem(
        rewards: achievementProvider,
        itemType: itemType,
        itemId: itemId,
        title: title,
        reason: DataSettingsUiCopy.rewardShopReason,
        isAuthorized: purchaseAuthorized,
      );
      if (!context.mounted || !isCurrent()) return false;
      if (!ok) {
        final isInsufficient = achievementProvider.coinBalance < cost;
        final missingCoins = cost - achievementProvider.coinBalance;
        _showDynamicFeedback(
          context,
          () => isInsufficient
              ? DataSettingsUiCopy.insufficientCoins(missingCoins)
              : DataSettingsUiCopy.themeSaveFailed,
        );
        return false;
      }
      return ok;
    } catch (_) {
      if (!context.mounted || !isCurrent()) return false;
      _showDynamicFeedback(context, () => DataSettingsUiCopy.themeSaveFailed);
      return false;
    }
  }

  Object? _nestedMapValue(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      if (data[key] != null) return data[key];
    }
    for (final wrapperKey in const ['data', 'result', 'payload']) {
      final wrapper = data[wrapperKey];
      if (wrapper is Map) {
        final nested = _nestedMapValue(
          Map<String, dynamic>.from(wrapper),
          keys,
        );
        if (nested != null) return nested;
      }
    }
    final user = data['user'];
    if (user is Map) {
      return _nestedMapValue(Map<String, dynamic>.from(user), keys);
    }
    return null;
  }

  Future<void> _handleBrandTap(
    BuildContext context,
    ThemeProvider themeProvider,
    AchievementProvider achievementProvider,
    AppBrand brand,
  ) async {
    final isCurrent = _accountOperationGuard(context);
    if (!isCurrent()) return;
    final isUnlocked = themeProvider.isBrandUnlocked(brand.id);
    final cost = themeProvider.brandCost(brand.id);
    final ok = await _applyThemeShopItem(
      context,
      themeProvider: themeProvider,
      achievementProvider: achievementProvider,
      itemType: 'brand',
      itemId: brand.id,
      title: DataSettingsUiCopy.redeemThemeTitle(_styleName(brand)),
      cost: cost,
      isUnlocked: isUnlocked,
      applyLocal: (isCurrent) async {
        if (!isCurrent()) return;
        if (!isUnlocked) {
          await themeProvider.unlockBrand(brand.id);
          if (!isCurrent()) return;
        }
        if (!isCurrent()) return;
        await themeProvider.setBrand(brand.id);
      },
    );
    if (!context.mounted || !isCurrent()) return;
    if (!ok) {
      return;
    }
    final brandId = brand.id;
    _showDynamicFeedback(context, () {
      final name = AppBrands.byId(brandId).localizedName;
      return isUnlocked
          ? DataSettingsUiCopy.themeApplied(name)
          : DataSettingsUiCopy.themeRedeemedAndApplied(name);
    });
  }

  Future<void> _handleFocusBackdropTap(
    BuildContext context,
    ThemeProvider themeProvider,
    AchievementProvider achievementProvider,
    FocusBackdropReward backdrop,
  ) async {
    final isCurrent = _accountOperationGuard(context);
    if (!isCurrent()) return;
    final isUnlocked = themeProvider.isFocusBackdropUnlocked(backdrop.id);
    final ok = await _applyThemeShopItem(
      context,
      themeProvider: themeProvider,
      achievementProvider: achievementProvider,
      itemType: 'focus_backdrop',
      itemId: backdrop.id,
      title: DataSettingsUiCopy.redeemFocusBackdropTitle(
        DataSettingsUiCopy.focusBackdropName(backdrop.id, backdrop.name),
      ),
      cost: backdrop.cost,
      isUnlocked: isUnlocked,
      applyLocal: (isCurrent) async {
        if (!isCurrent()) return;
        if (!isUnlocked) {
          await themeProvider.unlockFocusBackdrop(backdrop.id);
          if (!isCurrent()) return;
        }
        if (!isCurrent()) return;
        await themeProvider.setFocusBackdrop(backdrop.id);
      },
    );
    if (!context.mounted || !isCurrent()) return;
    if (!ok) {
      return;
    }
    final backdropId = backdrop.id;
    final fallbackName = backdrop.name;
    _showDynamicFeedback(context, () {
      final name = DataSettingsUiCopy.focusBackdropName(
        backdropId,
        fallbackName,
      );
      return isUnlocked
          ? DataSettingsUiCopy.themeApplied(name)
          : DataSettingsUiCopy.themeRedeemedAndApplied(name);
    });
  }

  Future<void> _handleAvatarFrameTap(
    BuildContext context,
    ThemeProvider themeProvider,
    AchievementProvider achievementProvider,
    AvatarFrameReward frame,
  ) async {
    final isCurrent = _accountOperationGuard(context);
    if (!isCurrent()) return;
    final isUnlocked = themeProvider.isAvatarFrameUnlocked(frame.id);
    final ok = await _applyThemeShopItem(
      context,
      themeProvider: themeProvider,
      achievementProvider: achievementProvider,
      itemType: 'avatar_frame',
      itemId: frame.id,
      title: DataSettingsUiCopy.redeemAvatarFrameTitle(
        DataSettingsUiCopy.avatarFrameName(frame.id, frame.name),
      ),
      cost: frame.cost,
      isUnlocked: isUnlocked,
      applyLocal: (isCurrent) async {
        if (!isCurrent()) return;
        if (!isUnlocked) {
          await themeProvider.unlockAvatarFrame(frame.id);
          if (!isCurrent()) return;
        }
        if (!isCurrent()) return;
        await themeProvider.setAvatarFrame(frame.id);
      },
    );
    if (!context.mounted || !isCurrent()) return;
    if (!ok) {
      return;
    }
    final frameId = frame.id;
    final fallbackName = frame.name;
    _showDynamicFeedback(context, () {
      final name = DataSettingsUiCopy.avatarFrameName(frameId, fallbackName);
      return isUnlocked
          ? DataSettingsUiCopy.themeApplied(name)
          : DataSettingsUiCopy.themeRedeemedAndApplied(name);
    });
  }

  Future<void> _handleCardSkinTap(
    BuildContext context,
    ThemeProvider themeProvider,
    AchievementProvider achievementProvider,
    CardSkinReward skin,
  ) async {
    final isCurrent = _accountOperationGuard(context);
    if (!isCurrent()) return;
    final isUnlocked = themeProvider.isCardSkinUnlocked(skin.id);
    final ok = await _applyThemeShopItem(
      context,
      themeProvider: themeProvider,
      achievementProvider: achievementProvider,
      itemType: 'card_skin',
      itemId: skin.id,
      title: DataSettingsUiCopy.redeemCardSkinTitle(
        DataSettingsUiCopy.cardSkinName(skin.id, skin.name),
      ),
      cost: skin.cost,
      isUnlocked: isUnlocked,
      applyLocal: (isCurrent) async {
        if (!isCurrent()) return;
        if (!isUnlocked) {
          await themeProvider.unlockCardSkin(skin.id);
          if (!isCurrent()) return;
        }
        if (!isCurrent()) return;
        await themeProvider.setCardSkin(skin.id);
      },
    );
    if (!context.mounted || !isCurrent()) return;
    if (!ok) {
      return;
    }
    final skinId = skin.id;
    final fallbackName = skin.name;
    _showDynamicFeedback(context, () {
      final name = DataSettingsUiCopy.cardSkinName(skinId, fallbackName);
      return isUnlocked
          ? DataSettingsUiCopy.themeApplied(name)
          : DataSettingsUiCopy.themeRedeemedAndApplied(name);
    });
  }

  String _widgetBackgroundLabel(String id) {
    if (id == ThemeProvider.widgetFollowThemeId) {
      return DataSettingsUiCopy.widgetFollowCurrentTheme;
    }
    return AppBrands.byId(id).localizedName;
  }

  String _widgetCardSkinLabel(ThemeProvider themeProvider, String id) {
    if (id == ThemeProvider.widgetFollowCardSkinId) {
      return DataSettingsUiCopy.widgetFollowCardSkin;
    }
    final skin = themeProvider.cardSkinById(id);
    return DataSettingsUiCopy.cardSkinName(skin.id, skin.name);
  }

  void _showDynamicFeedback(
    BuildContext context,
    String Function() messageResolver,
  ) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (context, locale, child) => Text(messageResolver()),
        ),
      ),
    );
  }

  Future<void> _handleWidgetBackgroundTap(
    BuildContext context,
    ThemeProvider themeProvider,
    String id,
  ) async {
    if (_shopBusy || !mounted) return;
    final targetId = id;
    final isCurrent = _accountOperationGuard(context);
    if (!isCurrent()) return;
    setState(() => _shopBusy = true);
    try {
      final ok = await themeProvider.setWidgetBackgroundBrand(targetId);
      if (!context.mounted || !isCurrent()) return;
      _showDynamicFeedback(
        context,
        () => ok
            ? DataSettingsUiCopy.widgetBackgroundSwitched(
                _widgetBackgroundLabel(targetId),
              )
            : DataSettingsUiCopy.unlockThemeFirst,
      );
    } catch (_) {
      if (context.mounted && isCurrent()) {
        _showDynamicFeedback(context, () => DataSettingsUiCopy.themeSaveFailed);
      }
    } finally {
      if (mounted) setState(() => _shopBusy = false);
    }
  }

  Future<void> _handleWidgetCardSkinTap(
    BuildContext context,
    ThemeProvider themeProvider,
    String id,
  ) async {
    if (_shopBusy || !mounted) return;
    final targetId = id;
    final isCurrent = _accountOperationGuard(context);
    if (!isCurrent()) return;
    setState(() => _shopBusy = true);
    try {
      final ok = await themeProvider.setWidgetCardSkin(targetId);
      if (!context.mounted || !isCurrent()) return;
      _showDynamicFeedback(
        context,
        () => ok
            ? DataSettingsUiCopy.widgetCardSkinSwitched(
                _widgetCardSkinLabel(themeProvider, targetId),
              )
            : DataSettingsUiCopy.unlockCardSkinFirst,
      );
    } catch (_) {
      if (context.mounted && isCurrent()) {
        _showDynamicFeedback(context, () => DataSettingsUiCopy.themeSaveFailed);
      }
    } finally {
      if (mounted) setState(() => _shopBusy = false);
    }
  }

  Widget _focusBackdropPreview(
    BuildContext context,
    FocusBackdropReward backdrop,
    ColorScheme cs,
  ) {
    final radius = appSurfaceStyleOf(context)?.smallTileRadius ?? 12.0;
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: backdrop.colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: cs.onSurface.withValues(alpha: 0.14),
          width: _kThemeHairlineWidth,
        ),
      ),
      child: Icon(backdrop.icon, color: Colors.white, size: 22),
    );
  }

  Widget _avatarFramePreview(AvatarFrameReward frame, ColorScheme cs) {
    return Container(
      width: 48,
      height: 48,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: frame.colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: CircleAvatar(
        backgroundColor: cs.surface,
        child: Icon(
          frame.icon,
          color: appReadableForeground(cs.surface, frame.colors.first),
          size: 20,
        ),
      ),
    );
  }

  Widget _cardSkinPreview(
    BuildContext context,
    CardSkinReward skin,
    ColorScheme cs,
  ) {
    final radius = appSurfaceStyleOf(context)?.smallTileRadius ?? 12.0;
    final previewBg = Color.alphaBlend(
      skin.colors.first.withValues(alpha: 0.5),
      cs.surface,
    );
    return Container(
      width: 48,
      height: 48,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: skin.colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.36),
          width: _kThemeHairlineWidth,
        ),
      ),
      child: Align(
        alignment: Alignment.topLeft,
        child: Icon(
          skin.icon,
          size: 18,
          color: appReadableForeground(
            previewBg,
            cs.onSurface.withValues(alpha: 0.72),
          ),
        ),
      ),
    );
  }

  Widget _brandOption(
    BuildContext context, {
    required AppBrand brand,
    required AppLocale locale,
    required bool isActive,
    required bool isUnlocked,
    required int cost,
    required VoidCallback? onTap,
  }) {
    final preview = brand.theme;
    final style = preview.extension<AppSurfaceStyle>()!;
    final cs = preview.colorScheme;
    final isDark = preview.brightness == Brightness.dark;
    final accent = cs.primary;
    // 先叠在品牌自己的底色上，避免当前主题的明暗和卡片皮肤改变预览对比度。
    final base = Color.alphaBlend(
      style.cardFillColor ?? cs.surface,
      preview.scaffoldBackgroundColor,
    );
    final surface = isActive
        ? Color.alphaBlend(accent.withValues(alpha: isDark ? 0.14 : 0.08), base)
        : base;
    final tagColor = Color.alphaBlend(
      accent.withValues(alpha: isDark ? 0.16 : 0.10),
      surface,
    );
    final name = _styleName(brand);
    final tag = _styleTag(brand.style, locale);
    final text = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(style.cardRadius);
    final card = AppSurfaceCard(
      padding: const EdgeInsets.all(14),
      color: surface,
      borderRadius: radius,
      border: style.cardBorder,
      boxShadow: const [],
      onTap: onTap,
      child: _ThemeOptionRow(
        preview: BrandBackgroundThumbnail(
          key: ValueKey('theme_card_bg_${brand.id}'),
          brand: brand,
          fallback: Icon(
            Icons.palette_outlined,
            color: appReadableForeground(
              Color.alphaBlend(accent.withValues(alpha: 0.15), surface),
              accent,
            ),
            size: 24,
          ),
        ),
        details: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // 液态玻璃等主题的名称与风格相同时，只展示一次。
                if (name != tag)
                  Text(
                    name,
                    style: text.titleMedium?.copyWith(
                      fontWeight: DesignTokens.fontWeightMedium,
                      color: cs.onSurface,
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tagColor,
                    borderRadius: BorderRadius.circular(
                      DesignTokens.radiusPill,
                    ),
                  ),
                  child: Text(
                    tag,
                    style: (name == tag ? text.titleMedium : text.labelSmall)
                        ?.copyWith(
                          fontWeight: DesignTokens.fontWeightMedium,
                          color: appReadableForeground(tagColor, accent),
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _styleDescription(brand.style),
              style: text.bodySmall?.copyWith(
                fontWeight: DesignTokens.fontWeightRegular,
                color: _descriptionForegroundColor(
                  surfaces: [surface],
                  cs: cs,
                  isDark: isDark,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _swatch(cs.primary, cs),
                _swatch(cs.secondary, cs),
                _swatch(cs.tertiary, cs),
              ],
            ),
          ],
        ),
        trailing: _buildOptionTrailing(
          isActive: isActive,
          isUnlocked: isUnlocked,
          cost: cost,
          accent: accent,
          activeSurface: surface,
          unselectedCardSurfaces: [base],
          cs: cs,
          isDark: isDark,
        ),
      ),
    );
    // 点击时 AppSurfaceCard 会裁剪水波纹，阴影绘制在裁剪区域之外。
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: style.cardShadow,
      ),
      child: card,
    );
  }

  Widget _buildOptionTrailing({
    required bool isActive,
    required bool isUnlocked,
    required int cost,
    required Color accent,
    required Color activeSurface,
    required Iterable<Color> unselectedCardSurfaces,
    required ColorScheme cs,
    required bool isDark,
  }) {
    final pillAlpha = isDark ? 0.16 : 0.10;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Icon(
          isActive
              ? Icons.check_circle
              : isUnlocked
              ? Icons.radio_button_unchecked
              : Icons.lock_outline,
          size: 20,
          color: isActive
              ? _activeOptionCheckmarkColor(
                  activeSurface: activeSurface,
                  accent: accent,
                  cs: cs,
                )
              : _inactiveOptionIconColor(
                  surfaces: unselectedCardSurfaces,
                  cs: cs,
                  isDark: isDark,
                ),
        ),
        if (!isUnlocked) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: pillAlpha),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: accent.withValues(alpha: isDark ? 0.28 : 0.20),
                width: _kThemeHairlineWidth,
              ),
            ),
            child: Text(
              DataSettingsUiCopy.coinCost(cost),
              style: TextStyle(
                color: _priceForegroundColor(
                  surfaces: unselectedCardSurfaces,
                  accent: accent,
                  isDark: isDark,
                ),
                fontSize: 11,
                fontWeight: DesignTokens.fontWeightRegular,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _widgetThemeChoice({
    required BuildContext context,
    required String label,
    required bool selected,
    required Color baseSurface,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    final selectedBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.18 : 0.12),
      baseSurface,
    );
    final unselectedBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.34 : 0.44),
      baseSurface,
    );
    final selectedForeground = _resolveReadableForeground(
      backgrounds: [selectedBg],
      preferred: cs.primary,
      minContrast: 4.85,
    );
    final unselectedForeground = _resolveReadableForeground(
      backgrounds: [unselectedBg],
      preferred: cs.onSurfaceVariant,
      minContrast: 4.85,
    );
    final labelStyle = appSecondaryMenuItemTextStyle(context).copyWith(
      fontWeight: DesignTokens.fontWeightRegular,
      color: selected ? selectedForeground : unselectedForeground,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: label, style: labelStyle),
          textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final textWidth = painter.width;
        painter.dispose();

        final maxAvailable = constraints.maxWidth;
        const chipHorizontalPadding = 32.0;
        final bool needsWrap =
            maxAvailable.isFinite &&
            (textWidth + chipHorizontalPadding > maxAvailable);

        // RawChip measures the label height at the full chip width, then lays
        // the label out again after removing the chip and label padding.
        final chipTheme = ChipTheme.of(context);
        final chipPadding = (chipTheme.padding ?? const EdgeInsets.all(8.0))
            .resolve(Directionality.maybeOf(context) ?? TextDirection.ltr);
        final labelFontSize =
            labelStyle.fontSize ??
            chipTheme.labelStyle?.fontSize ??
            Theme.of(context).textTheme.labelLarge?.fontSize ??
            14.0;
        final labelFontSizeRatio =
            MediaQuery.textScalerOf(context).scale(labelFontSize) / 14.0;
        final chipLabelPadding =
            (chipTheme.labelPadding ??
                    EdgeInsets.lerp(
                      const EdgeInsets.symmetric(horizontal: 8.0),
                      const EdgeInsets.symmetric(horizontal: 4.0),
                      (labelFontSizeRatio - 1.0).clamp(0.0, 1.0).toDouble(),
                    )!)
                .resolve(Directionality.maybeOf(context) ?? TextDirection.ltr);
        final labelMaxWidth =
            (maxAvailable -
                    chipPadding.horizontal -
                    chipLabelPadding.horizontal)
                .clamp(0.0, double.infinity)
                .toDouble();
        final labelText = Text(
          label,
          softWrap: true,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
        );

        final chip = ChoiceChip(
          label: maxAvailable.isFinite
              ? ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: labelMaxWidth),
                  child: labelText,
                )
              : labelText,
          padding: chipPadding,
          labelPadding: chipLabelPadding,
          selected: selected,
          onSelected: _shopBusy ? null : (_) => onTap(),
          labelStyle: labelStyle,
          selectedColor: selectedBg,
          backgroundColor: unselectedBg,
          side: BorderSide(
            color: selected
                ? cs.primary.withValues(alpha: isDark ? 0.44 : 0.36)
                : _hairlineBorderColor(cs, isDark: isDark),
            width: _kThemeHairlineWidth,
          ),
          showCheckmark: false,
          visualDensity: VisualDensity.comfortable,
          materialTapTargetSize: MaterialTapTargetSize.padded,
        );

        if (needsWrap) {
          return ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxAvailable),
            child: chip,
          );
        }
        return chip;
      },
    );
  }

  Widget _widgetThemeSection(
    BuildContext context,
    ThemeProvider provider, {
    required Iterable<Color> surfaces,
    required Color standardCardBase,
    required bool isDark,
  }) {
    final cs = Theme.of(context).colorScheme;
    final availableBrands = provider.brands
        .where((brand) => provider.isBrandUnlocked(brand.id))
        .toList(growable: false);
    final availableSkins = provider.cardSkins
        .where((skin) => provider.isCardSkinUnlocked(skin.id))
        .toList(growable: false);
    final backgroundChoices = <({String id, String label})>[
      (
        id: ThemeProvider.widgetFollowThemeId,
        label: _widgetBackgroundLabel(ThemeProvider.widgetFollowThemeId),
      ),
      for (final brand in availableBrands)
        (id: brand.id, label: _widgetBackgroundLabel(brand.id)),
    ];
    final cardSkinChoices = <({String id, String label})>[
      (
        id: ThemeProvider.widgetFollowCardSkinId,
        label: _widgetCardSkinLabel(
          provider,
          ThemeProvider.widgetFollowCardSkinId,
        ),
      ),
      for (final skin in availableSkins)
        (id: skin.id, label: _widgetCardSkinLabel(provider, skin.id)),
    ];
    final squircleBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.36 : 0.55),
      standardCardBase,
    );
    final squircleIconFg = appReadableForeground(squircleBg, cs.primary);

    return AppSurfaceCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(14),
      elevation: 0,
      boxShadow: const [],
      border: Border.all(
        color: _hairlineBorderColor(cs, isDark: isDark),
        width: _kThemeHairlineWidth,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: squircleBg,
                  borderRadius: BorderRadius.circular(
                    DesignTokens.radiusControl,
                  ),
                  border: Border.all(
                    color: _hairlineBorderColor(cs, isDark: isDark),
                    width: _kThemeHairlineWidth,
                  ),
                ),
                child: Icon(
                  Icons.widgets_outlined,
                  color: squircleIconFg,
                  size: 17,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DataSettingsUiCopy.widgetThemeTitle,
                      style: appSecondaryRouteTitleTextStyle(
                        context,
                      ).copyWith(
                        fontSize: 14,
                        fontWeight: DesignTokens.fontWeightRegular,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      DataSettingsUiCopy.widgetThemeSubtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: DesignTokens.fontWeightRegular,
                        color: _descriptionForegroundColor(
                          surfaces: surfaces,
                          cs: cs,
                          isDark: isDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(
            height: 1,
            thickness: _kThemeHairlineWidth,
            color: _hairlineBorderColor(cs, isDark: isDark),
          ),
          const SizedBox(height: 12),
          Text(
            DataSettingsUiCopy.widgetBackgroundLabel,
            style: appSecondaryControlTextStyle(context).copyWith(
              fontWeight: DesignTokens.fontWeightRegular,
              color: _widgetLabelForegroundColor(
                surfaces: surfaces,
                cs: cs,
                isDark: isDark,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in backgroundChoices)
                _widgetThemeChoice(
                  context: context,
                  label: item.label,
                  selected: provider.activeWidgetBackgroundId == item.id,
                  baseSurface: standardCardBase,
                  isDark: isDark,
                  onTap: () =>
                      _handleWidgetBackgroundTap(context, provider, item.id),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            DataSettingsUiCopy.widgetCardSkinLabel,
            style: appSecondaryControlTextStyle(context).copyWith(
              fontWeight: DesignTokens.fontWeightRegular,
              color: _widgetLabelForegroundColor(
                surfaces: surfaces,
                cs: cs,
                isDark: isDark,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in cardSkinChoices)
                _widgetThemeChoice(
                  context: context,
                  label: item.label,
                  selected: provider.activeWidgetCardSkinId == item.id,
                  baseSurface: standardCardBase,
                  isDark: isDark,
                  onTap: () =>
                      _handleWidgetCardSkinTap(context, provider, item.id),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) {
        final themeProvider = context.watch<ThemeProvider>();
        final achievementProvider = context.watch<AchievementProvider>();
        final authProvider = context.watch<AuthProvider>();
        final currentBrand = themeProvider.brand;
        final cs = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final surfaceStyle = appSurfaceStyleOf(context);
        final isLiquidGlass = currentBrand.style == BrandStyle.liquidGlass;
        final isKnownSurface =
            currentBrand.id == AppBrands.defaultBrand.id ||
            currentBrand.id == AppBrands.liquidGlass.id;
        final routeBackground = isKnownSurface
            ? Theme.of(context).scaffoldBackgroundColor
            : (isDark ? cs.surface : cs.surfaceContainerLowest);
        final routeSurfaces = isLiquidGlass
            ? <Color>[
                routeBackground,
                const Color(0xFFDFEAF7),
                const Color(0xFFF6FAFF),
              ]
            : <Color>[routeBackground];
        final standardCardBase = Color.alphaBlend(
          surfaceStyle?.cardFillColor ?? cs.surface,
          routeBackground,
        );
        final activeCardSkin = themeProvider.activeCardSkin;
        final useCardSkin =
            activeCardSkin.id != ThemeProvider.defaultCardSkinId;
        final skinStart = useCardSkin
            ? Color.alphaBlend(
                activeCardSkin.colors.first.withValues(
                  alpha: isDark ? 0.22 : 0.18,
                ),
                routeBackground,
              )
            : standardCardBase;
        final skinMid = useCardSkin
            ? Color.alphaBlend(
                activeCardSkin.colors.last.withValues(
                  alpha: isDark ? 0.18 : 0.12,
                ),
                routeBackground,
              )
            : standardCardBase;
        final skinEnd = useCardSkin
            ? Color.alphaBlend(
                cs.surface.withValues(alpha: isDark ? 0.94 : 0.96),
                routeBackground,
              )
            : standardCardBase;
        final defaultGradStart = Color.alphaBlend(
          Color.alphaBlend(
            cs.primary.withValues(alpha: isDark ? 0.045 : 0.025),
            cs.surface,
          ),
          routeBackground,
        );
        final glassCoolBase = Color.alphaBlend(
          surfaceStyle?.cardFillColor ?? cs.surface,
          const Color(0xFFDFEAF7),
        );
        final glassLightBase = Color.alphaBlend(
          surfaceStyle?.cardFillColor ?? cs.surface,
          Colors.white,
        );
        final unselectedCardSurfaces = useCardSkin
            ? <Color>[
                skinStart,
                Color.lerp(skinStart, skinMid, 0.5)!,
                skinMid,
                Color.lerp(skinMid, skinEnd, 0.5)!,
                skinEnd,
                if (isLiquidGlass) glassCoolBase,
                if (isLiquidGlass) glassLightBase,
              ]
            : <Color>[
                if (surfaceStyle?.cardFillColor == null) defaultGradStart,
                standardCardBase,
                if (isLiquidGlass) glassCoolBase,
                if (isLiquidGlass) glassLightBase,
              ];
        final topStart = Color.alphaBlend(
          cs.primary.withValues(alpha: isDark ? 0.08 : 0.05),
          cs.surface,
        );
        final topEnd = cs.surface;
        final topCardSurfaces = <Color>[
          topStart,
          Color.lerp(topStart, topEnd, 0.5)!,
          topEnd,
        ];
        final hairlineColor = _hairlineBorderColor(cs, isDark: isDark);
        final heroSquircleBg = Color.alphaBlend(
          cs.primary.withValues(alpha: isDark ? 0.16 : 0.10),
          topStart,
        );
        final bottomPadding = 36.0 + MediaQuery.paddingOf(context).bottom;

        final scaffold = Scaffold(
          backgroundColor: isLiquidGlass ? Colors.transparent : routeBackground,
          appBar: AppBar(
            title: Text(I18n.tr('theme.title')),
            backgroundColor: routeBackground.withValues(alpha: 0.96),
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
            elevation: 0,
            shape: Border(
              bottom: BorderSide(
                color: hairlineColor,
                width: _kThemeHairlineWidth,
              ),
            ),
            bottom: _shopBusy
                ? const PreferredSize(
                    preferredSize: Size.fromHeight(3),
                    child: LinearProgressIndicator(minHeight: 2),
                  )
                : null,
          ),
          body: AppSecondaryControlTheme(
            child: Builder(
              builder: (context) {
                final useTwoColumns = MediaQuery.sizeOf(context).width >= 760;
                return ListView(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, bottomPadding),
                  children: _wrapDesktopWidth([
                    // Summary hero card (sole AppSurfaceCard with gradient != null
                    // to preserve summaryCardFinder() contract).
                    AppSurfaceCard(
                      padding: const EdgeInsets.all(14),
                      elevation: 0,
                      boxShadow: const [],
                      border: Border.all(
                        color: hairlineColor,
                        width: _kThemeHairlineWidth,
                      ),
                      gradient: LinearGradient(
                        colors: [topStart, topEnd],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: heroSquircleBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: cs.primary.withValues(
                                  alpha: isDark ? 0.28 : 0.18,
                                ),
                                width: _kThemeHairlineWidth,
                              ),
                            ),
                            child: Icon(
                              Icons.palette_outlined,
                              color: appReadableForeground(
                                heroSquircleBg,
                                cs.primary,
                              ),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _styleName(currentBrand),
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        fontWeight:
                                            DesignTokens.fontWeightRegular,
                                        color: cs.onSurface,
                                      ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _styleDescription(currentBrand.style),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        fontWeight:
                                            DesignTokens.fontWeightRegular,
                                        color: _descriptionForegroundColor(
                                          surfaces: topCardSurfaces,
                                          cs: cs,
                                          isDark: isDark,
                                        ),
                                      ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.toll_outlined,
                                      size: 14,
                                      color: _balanceForegroundColor(
                                        surfaces: topCardSurfaces,
                                        cs: cs,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        DataSettingsUiCopy.coinCount(
                                          _visibleCoinBalance(
                                            authProvider,
                                            achievementProvider,
                                          ),
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              fontWeight:
                                                  DesignTokens.fontWeightRegular,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                              color: _balanceForegroundColor(
                                                surfaces: topCardSurfaces,
                                                cs: cs,
                                              ),
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    // 外观风格 / 主题色
                    AppSectionHeader(
                      title: I18n.tr('theme.section.styles'),
                      subtitle: I18n.tr('theme.section.styles.subtitle'),
                      padding: EdgeInsets.zero,
                      wrapText: true,
                    ),
                    const SizedBox(height: 8),
                    ..._buildOptionGridRows(
                      themeProvider.brands.map((brand) {
                        return _brandOption(
                          context,
                          brand: brand,
                          locale: locale,
                          isActive: brand.style == currentBrand.style,
                          isUnlocked: themeProvider.isBrandUnlocked(brand.id),
                          cost: themeProvider.brandCost(brand.id),
                          onTap: _shopBusy
                              ? null
                              : () => _handleBrandTap(
                                  context,
                                  themeProvider,
                                  achievementProvider,
                                  brand,
                                ),
                        );
                      }).toList(growable: false),
                      useTwoColumns,
                    ),
                    const SizedBox(height: 8),
                    // 专注背景样式
                    AppSectionHeader(
                      title: DataSettingsUiCopy.focusBackdropSectionTitle,
                      subtitle: DataSettingsUiCopy.focusBackdropSectionSubtitle,
                      padding: EdgeInsets.zero,
                      wrapText: true,
                    ),
                    const SizedBox(height: 8),
                    ..._buildOptionGridRows(
                      themeProvider.focusBackdrops.map((backdrop) {
                        final isActive =
                            themeProvider.activeFocusBackdrop.id == backdrop.id;
                        final isUnlocked = themeProvider
                            .isFocusBackdropUnlocked(backdrop.id);
                        final accent = backdrop.colors.first;
                        final activeSurface = Color.alphaBlend(
                          accent.withValues(alpha: isDark ? 0.14 : 0.08),
                          standardCardBase,
                        );
                        return AppSurfaceCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          elevation: 0,
                          boxShadow: const [],
                          color: isActive ? activeSurface : null,
                          border: Border.all(
                            color: isActive
                                ? accent.withValues(alpha: isDark ? 0.48 : 0.38)
                                : hairlineColor,
                            width: _kThemeHairlineWidth,
                          ),
                          onTap: _shopBusy
                              ? null
                              : () => _handleFocusBackdropTap(
                                  context,
                                  themeProvider,
                                  achievementProvider,
                                  backdrop,
                                ),
                          child: _ThemeOptionRow(
                            preview: _focusBackdropPreview(
                              context,
                              backdrop,
                              cs,
                            ),
                            details: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  DataSettingsUiCopy.focusBackdropName(
                                    backdrop.id,
                                    backdrop.name,
                                  ),
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        fontWeight:
                                            DesignTokens.fontWeightRegular,
                                        color: cs.onSurface,
                                      ),
                                ),
                              ],
                            ),
                            trailing: _buildOptionTrailing(
                              isActive: isActive,
                              isUnlocked: isUnlocked,
                              cost: backdrop.cost,
                              accent: accent,
                              activeSurface: activeSurface,
                              unselectedCardSurfaces: unselectedCardSurfaces,
                              cs: cs,
                              isDark: isDark,
                            ),
                          ),
                        );
                      }).toList(growable: false),
                      useTwoColumns,
                    ),
                    const SizedBox(height: 8),
                    // 头像装饰
                    AppSectionHeader(
                      title: DataSettingsUiCopy.avatarFrameSectionTitle,
                      subtitle: DataSettingsUiCopy.avatarFrameSectionSubtitle,
                      padding: EdgeInsets.zero,
                      wrapText: true,
                    ),
                    const SizedBox(height: 8),
                    ..._buildOptionGridRows(
                      themeProvider.avatarFrames.map((frame) {
                        final isActive =
                            themeProvider.activeAvatarFrame.id == frame.id;
                        final isUnlocked = themeProvider.isAvatarFrameUnlocked(
                          frame.id,
                        );
                        final accent = frame.colors.first;
                        final activeSurface = Color.alphaBlend(
                          accent.withValues(alpha: isDark ? 0.14 : 0.08),
                          standardCardBase,
                        );
                        return AppSurfaceCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          elevation: 0,
                          boxShadow: const [],
                          color: isActive ? activeSurface : null,
                          border: Border.all(
                            color: isActive
                                ? accent.withValues(alpha: isDark ? 0.48 : 0.38)
                                : hairlineColor,
                            width: _kThemeHairlineWidth,
                          ),
                          onTap: _shopBusy
                              ? null
                              : () => _handleAvatarFrameTap(
                                  context,
                                  themeProvider,
                                  achievementProvider,
                                  frame,
                                ),
                          child: _ThemeOptionRow(
                            preview: _avatarFramePreview(frame, cs),
                            details: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  DataSettingsUiCopy.avatarFrameName(
                                    frame.id,
                                    frame.name,
                                  ),
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        fontWeight:
                                            DesignTokens.fontWeightRegular,
                                        color: cs.onSurface,
                                      ),
                                ),
                              ],
                            ),
                            trailing: _buildOptionTrailing(
                              isActive: isActive,
                              isUnlocked: isUnlocked,
                              cost: frame.cost,
                              accent: accent,
                              activeSurface: activeSurface,
                              unselectedCardSurfaces: unselectedCardSurfaces,
                              cs: cs,
                              isDark: isDark,
                            ),
                          ),
                        );
                      }).toList(growable: false),
                      useTwoColumns,
                    ),
                    const SizedBox(height: 8),
                    // 背景与卡片样式
                    AppSectionHeader(
                      title: DataSettingsUiCopy.cardSkinSectionTitle,
                      subtitle: DataSettingsUiCopy.cardSkinSectionSubtitle,
                      padding: EdgeInsets.zero,
                      wrapText: true,
                    ),
                    const SizedBox(height: 8),
                    ..._buildOptionGridRows(
                      themeProvider.cardSkins.map((skin) {
                        final isActive =
                            themeProvider.activeCardSkin.id == skin.id;
                        final isUnlocked = themeProvider.isCardSkinUnlocked(
                          skin.id,
                        );
                        final accent = skin.colors.first;
                        final activeSurface = Color.alphaBlend(
                          accent.withValues(alpha: isDark ? 0.16 : 0.10),
                          standardCardBase,
                        );
                        return AppSurfaceCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          elevation: 0,
                          boxShadow: const [],
                          color: isActive ? activeSurface : null,
                          border: Border.all(
                            color: isActive
                                ? accent.withValues(alpha: isDark ? 0.48 : 0.38)
                                : hairlineColor,
                            width: _kThemeHairlineWidth,
                          ),
                          onTap: _shopBusy
                              ? null
                              : () => _handleCardSkinTap(
                                  context,
                                  themeProvider,
                                  achievementProvider,
                                  skin,
                                ),
                          child: _ThemeOptionRow(
                            preview: _cardSkinPreview(context, skin, cs),
                            details: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  DataSettingsUiCopy.cardSkinName(
                                    skin.id,
                                    skin.name,
                                  ),
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        fontWeight:
                                            DesignTokens.fontWeightRegular,
                                        color: cs.onSurface,
                                      ),
                                ),
                              ],
                            ),
                            trailing: _buildOptionTrailing(
                              isActive: isActive,
                              isUnlocked: isUnlocked,
                              cost: skin.cost,
                              accent: accent,
                              activeSurface: activeSurface,
                              unselectedCardSurfaces: unselectedCardSurfaces,
                              cs: cs,
                              isDark: isDark,
                            ),
                          ),
                        );
                      }).toList(growable: false),
                      useTwoColumns,
                    ),
                    const SizedBox(height: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppSectionHeader(
                          title: DataSettingsUiCopy.widgetSyncNoticeTitle,
                          padding: EdgeInsets.zero,
                          wrapText: true,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          DataSettingsUiCopy.widgetSyncNoticeSubtitle,
                          style: appSecondaryControlLabelStyle(context)
                              .copyWith(
                                fontWeight: DesignTokens.fontWeightRegular,
                                color: _syncNoticeSubtitleForegroundColor(
                                  context: context,
                                  routeSurfaces: routeSurfaces,
                                  cs: cs,
                                  isDark: isDark,
                                ),
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _widgetThemeSection(
                      context,
                      themeProvider,
                      surfaces: unselectedCardSurfaces,
                      standardCardBase: standardCardBase,
                      isDark: isDark,
                    ),
                  ]),
                );
              },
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
      },
    );
  }
}

/// Gives enlarged text room without competing with price and status.
class _ThemeOptionRow extends StatelessWidget {
  final Widget preview;
  final Widget details;
  final Widget trailing;

  const _ThemeOptionRow({
    required this.preview,
    required this.details,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        if (constraints.maxWidth < 340 || scale > 1.3) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  preview,
                  const SizedBox(width: 12),
                  Expanded(child: details),
                ],
              ),
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerRight, child: trailing),
            ],
          );
        }
        return Row(
          children: [
            preview,
            const SizedBox(width: 12),
            Expanded(child: details),
            const SizedBox(width: 10),
            trailing,
          ],
        );
      },
    );
  }
}
