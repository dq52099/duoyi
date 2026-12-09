import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/account_preference_writes.dart';
import '../core/announcement_ui_copy.dart';
import '../core/design_tokens.dart';
import '../core/i18n.dart';
import '../providers/auth_provider.dart';
import '../services/account_local_data_cleaner.dart';
import '../services/api_client.dart';
import '../services/settings_action_origin.dart';
import 'package:duoyi/desktop_web/desktop_embedded_scope.dart';

import '../widgets/brand_background.dart'
    show BrandBackground, BrandRouteSurface, LocaleStatePreservingRoute;
import '../widgets/surface_components.dart';

class AnnouncementsScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  const AnnouncementsScreen({super.key});

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

typedef _AnnouncementAccount = ({
  AuthProvider auth,
  ApiClient client,
  int session,
  int generation,
  String? userId,
  String? token,
  bool changing,
  bool blocked,
});

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  bool _loading = false;
  List<Map<String, dynamic>> _items = [];
  Object? _error;
  int _loadSerial = 0;
  _AnnouncementAccount? _account;

  @override
  void initState() {
    super.initState();
    I18n.localeListenable.addListener(_onLocaleChanged);
    AccountLocalDataCleaner.accountDataGenerationListenable.addListener(
      _onAccountInvalidated,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAccount(context.watch<AuthProvider>());
  }

  @override
  void dispose() {
    _loadSerial++;
    I18n.localeListenable.removeListener(_onLocaleChanged);
    AccountLocalDataCleaner.accountDataGenerationListenable.removeListener(
      _onAccountInvalidated,
    );
    super.dispose();
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  _AnnouncementAccount _captureAccount(AuthProvider auth) => (
    auth: auth,
    client: auth.client,
    session: auth.sessionGeneration,
    generation: AccountLocalDataCleaner.accountDataGeneration,
    userId: auth.state.userId,
    token: auth.state.token,
    changing: auth.isAccountTransitionInProgress,
    blocked: auth.isLocalAccountDataBlocked,
  );

  bool _isCurrentAccount(_AnnouncementAccount account) =>
      mounted &&
      account == _account &&
      account == _captureAccount(context.read<AuthProvider>());

  void _onAccountInvalidated() {
    if (!mounted) return;
    setState(() => _syncAccount(context.read<AuthProvider>()));
  }

  void _syncAccount(AuthProvider auth) {
    final account = _captureAccount(auth);
    if (account == _account) return;
    _account = account;
    final serial = ++_loadSerial;
    _items = [];
    _error = null;
    _loading = false;
    if (account.changing || account.blocked) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isCurrentAccount(account) || serial != _loadSerial) return;
      _load(account, SettingsActionOrigin(context));
    });
  }

  Future<void> _load(
    _AnnouncementAccount account,
    SettingsActionOrigin origin,
  ) async {
    if (!_isCurrentAccount(account) ||
        account.changing ||
        account.blocked ||
        !origin.isCurrent()) {
      return;
    }
    final serial = ++_loadSerial;
    bool mayApply() =>
        _isCurrentAccount(account) &&
        serial == _loadSerial &&
        origin.isCurrent();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Reads wait outside tracked writes; cleanup invalidates the captured
      // account before any request can be dispatched for its replacement.
      await AccountPreferenceWrites.waitForBoundary();
      if (!mayApply()) return;
      final list = await account.client.getList('/api/announcements');
      // Eager validation keeps malformed rows inside the load error path.
      final items = list
          .map((item) {
            if (item is! Map<String, dynamic>) {
              throw const FormatException('Invalid announcement row');
            }
            return Map<String, dynamic>.of(item);
          })
          .toList(growable: false);
      if (!mayApply()) return;
      _items = items;
    } catch (e) {
      if (mayApply()) _error = e;
    } finally {
      // Even a covered route must release its own spinner. Older requests
      // cannot stop the loading indicator owned by a newer refresh.
      if (mounted && serial == _loadSerial) {
        setState(() => _loading = false);
      }
    }
  }

  Color _levelColor(String level) {
    switch (level) {
      case 'warning':
        return DesignTokens.defaultWarning;
      case 'critical':
        return Theme.of(context).colorScheme.error;
      default:
        return Theme.of(context).colorScheme.primary;
    }
  }

  Color _opaqueBackdrop(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final base = isDark ? cs.surface : cs.surfaceContainerLowest;
    return Color.alphaBlend(
      base,
      isDark ? const Color(0xFF121212) : Colors.white,
    );
  }

  Color _cardBackground(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final surfaceStyle = appSurfaceStyleOf(context);
    final baseFill = surfaceStyle?.cardFillColor ?? cs.surface;
    return Color.alphaBlend(baseFill, _opaqueBackdrop(context));
  }

  Color _worstLightGlassBackground(BuildContext context) {
    final theme = Theme.of(context);
    final surfaceStyle = appSurfaceStyleOf(context);
    if (theme.brightness != Brightness.dark &&
        surfaceStyle == AppSurfaceStyle.liquidGlass &&
        surfaceStyle?.cardFillColor != null) {
      return Color.alphaBlend(
        surfaceStyle!.cardFillColor!,
        const Color(0xFFD4E3F6),
      );
    }
    return _cardBackground(context);
  }

  Border _announcementCardBorder(BuildContext context, {Color? accent}) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    if (accent == null && surfaceStyle == AppSurfaceStyle.liquidGlass) {
      final glassBorder = surfaceStyle?.cardBorder;
      if (glassBorder != null) return glassBorder;
    }
    final base = isDark
        ? cs.outlineVariant.withValues(alpha: 0.24)
        : (Color.lerp(DesignTokens.defaultBorder, cs.outlineVariant, 0.35) ??
                  DesignTokens.defaultBorder)
              .withValues(alpha: 0.78);
    final resolved = accent == null
        ? base
        : (Color.lerp(base, accent, isDark ? 0.36 : 0.28) ?? base);
    return Border.all(color: resolved, width: 0.5);
  }

  Color _resolveAccessibleForeground(
    Color background,
    Color preferred, {
    required bool isDark,
    Color? secondaryBackground,
    double minContrast = 4.8,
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
    final target = isDark ? Colors.white : const Color(0xFF111827);
    final safe = appReadableForeground(background, target);
    for (var t = 0.05; t <= 0.95; t += 0.05) {
      final candidate = Color.lerp(preferred, safe, t) ?? safe;
      if (meetsAll(candidate)) {
        return appReadableForeground(background, candidate);
      }
    }
    return safe;
  }

  String _levelLabel(String level) {
    switch (level) {
      case 'warning':
        return I18n.tr('announcement.level.warning');
      case 'critical':
        return I18n.tr('announcement.level.critical');
      default:
        return I18n.tr('announcement.level.info');
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = _account!;
    final origin = SettingsActionOrigin(context);
    final accountReady = !account.changing && !account.blocked;
    Future<void> refresh() => _load(account, origin);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final routeBackground = isDark ? cs.surface : cs.surfaceContainerLowest;
    final cardBg = _cardBackground(context);
    final worstBg = _worstLightGlassBackground(context);
    final squircleTint = cs.primary.withValues(alpha: isDark ? 0.16 : 0.09);
    final squircleFg = _resolveAccessibleForeground(
      Color.alphaBlend(squircleTint, cardBg),
      cs.primary,
      isDark: isDark,
      secondaryBackground: Color.alphaBlend(squircleTint, worstBg),
    );
    final heroTitleColor = _resolveAccessibleForeground(
      cardBg,
      cs.onSurface,
      isDark: isDark,
      secondaryBackground: worstBg,
      minContrast: 5.0,
    );
    final heroExplanationColor = _resolveAccessibleForeground(
      cardBg,
      appSecondaryDescriptionColor(context, isHero: true),
      isDark: isDark,
      secondaryBackground: worstBg,
      minContrast: 5.0,
    );
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : routeBackground,
      appBar: AppBar(
        title: Text(I18n.tr('announcement.title')),
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        backgroundColor: routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: AnnouncementUiCopy.refresh,
            onPressed: accountReady && !_loading ? refresh : null,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AppSecondaryControlTheme(
        child: RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            key: const PageStorageKey('announcements_list'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(12, 12, 12, 20 + bottomInset),
            children: [
              AppSurfaceCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                elevation: 0,
                boxShadow: const [],
                border: _announcementCardBorder(context),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: squircleTint,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: cs.primary.withValues(
                            alpha: isDark ? 0.28 : 0.18,
                          ),
                          width: 0.5,
                        ),
                      ),
                      child: Icon(
                        Icons.campaign_outlined,
                        color: squircleFg,
                        size: 15,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            I18n.tr('announcement.center'),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.normal,
                              color: heroTitleColor,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            I18n.tr('announcement.subtitle'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: heroExplanationColor,
                              fontWeight: FontWeight.normal,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              AppSectionHeader(
                title: I18n.tr('announcement.latest'),
                padding: const EdgeInsets.symmetric(horizontal: 2),
              ),
              const SizedBox(height: 8),
              if (!accountReady)
                AppInfoBanner(
                  icon: Icons.account_circle_outlined,
                  message: AnnouncementUiCopy.accountChanging,
                  color: cs.primary,
                )
              else if (_loading)
                Padding(
                  key: const ValueKey('announcements_loading'),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: _AnnouncementLoading(hasItems: _items.isNotEmpty),
                ),
              if (_error != null) ...[
                AppSurfaceCard(
                  key: const ValueKey('announcements_refresh_error'),
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  elevation: 0,
                  boxShadow: const [],
                  border: _announcementCardBorder(context, accent: cs.error),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        AnnouncementUiCopy.errorMessage(
                          _error!,
                          hasItems: _items.isNotEmpty,
                        ),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: heroTitleColor,
                          fontWeight: FontWeight.normal,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          key: const ValueKey('announcements_retry'),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(44, 44),
                          ),
                          onPressed: accountReady && !_loading ? refresh : null,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(AnnouncementUiCopy.retry),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (accountReady && !_loading && _error == null && _items.isEmpty)
                AppSurfaceCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  elevation: 0,
                  boxShadow: const [],
                  border: _announcementCardBorder(context),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: squircleTint,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: cs.primary.withValues(
                              alpha: isDark ? 0.28 : 0.18,
                            ),
                            width: 0.5,
                          ),
                        ),
                        child: Icon(
                          Icons.campaign_outlined,
                          size: 18,
                          color: squircleFg,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        I18n.tr('announcement.empty'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: heroExplanationColor,
                          fontWeight: FontWeight.normal,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: refresh,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          side: BorderSide(
                            color: cs.outlineVariant.withValues(
                              alpha: isDark ? 0.30 : 0.40,
                            ),
                            width: 0.5,
                          ),
                        ),
                        icon: const Icon(Icons.refresh, size: 16),
                        label: Text(I18n.tr('announcement.refresh')),
                      ),
                    ],
                  ),
                ),
              if (_items.isNotEmpty)
                ..._items.map((a) {
                  final level = (a['level'] ?? 'info').toString();
                  final levelColor = _levelColor(level);
                  final pillTint = levelColor.withValues(
                    alpha: isDark ? 0.16 : 0.10,
                  );
                  final pillBg = Color.alphaBlend(pillTint, cardBg);
                  final worstPillBg = Color.alphaBlend(pillTint, worstBg);
                  final pillFg = _resolveAccessibleForeground(
                    pillBg,
                    levelColor,
                    isDark: isDark,
                    secondaryBackground: worstPillBg,
                    minContrast: 5.5,
                  );
                  final isPinned =
                      a['pinned'] == true || a['is_pinned'] == true;
                  final versionTag = (a['version'] ?? '').toString().trim();
                  final metaPillTint = cs.surfaceContainerHighest.withValues(
                    alpha: isDark ? 0.28 : 0.38,
                  );
                  final metaPillFg = _resolveAccessibleForeground(
                    Color.alphaBlend(metaPillTint, cardBg),
                    cs.onSurfaceVariant,
                    isDark: isDark,
                    secondaryBackground: Color.alphaBlend(
                      metaPillTint,
                      worstBg,
                    ),
                    minContrast: 4.8,
                  );
                  final titleText = (a['title'] ?? '').toString();
                  final titleColor = _resolveAccessibleForeground(
                    cardBg,
                    cs.onSurface,
                    isDark: isDark,
                    secondaryBackground: worstBg,
                    minContrast: 5.0,
                  );
                  final titleStyle = theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.normal,
                    color: titleColor,
                    height: 1.35,
                  );
                  final bodyText = (a['body'] ?? '').toString();
                  final bodyColor = _resolveAccessibleForeground(
                    cardBg,
                    cs.onSurface.withValues(alpha: 0.80),
                    isDark: isDark,
                    secondaryBackground: worstBg,
                    minContrast: 5.0,
                  );
                  final createdAtText = (a['created_at'] ?? '').toString();
                  final timestampColor = _resolveAccessibleForeground(
                    cardBg,
                    appSecondaryDescriptionColor(context),
                    isDark: isDark,
                    secondaryBackground: worstBg,
                    minContrast: 4.8,
                  );
                  final dividerColor = cs.outlineVariant.withValues(
                    alpha: isDark ? 0.18 : 0.26,
                  );

                  return AppSurfaceCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    elevation: 0,
                    boxShadow: const [],
                    border: _announcementCardBorder(
                      context,
                      accent: level == 'critical' ? levelColor : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final availableWidth = constraints.maxWidth;
                            final textScaler = MediaQuery.textScalerOf(context);
                            final badgeStyle = TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.normal,
                              color: pillFg,
                            );
                            final badgeLabel = _levelLabel(level);
                            final badgePainter = TextPainter(
                              text: TextSpan(
                                text: badgeLabel,
                                style: badgeStyle,
                              ),
                              textDirection: Directionality.of(context),
                              textScaler: textScaler,
                            )..layout();
                            final badgePillWidth = badgePainter.width + 18.0;
                            badgePainter.dispose();

                            final words = RegExp(
                              r'[A-Za-z0-9]+',
                            ).allMatches(titleText);
                            double maxWordWidth = 0.0;
                            for (final match in words) {
                              final wordPainter = TextPainter(
                                text: TextSpan(
                                  text: match.group(0)!,
                                  style: titleStyle,
                                ),
                                textDirection: Directionality.of(context),
                                textScaler: textScaler,
                              )..layout();
                              if (wordPainter.width > maxWordWidth) {
                                maxWordWidth = wordPainter.width;
                              }
                              wordPainter.dispose();
                            }

                            final hasExtraTags =
                                isPinned || versionTag.isNotEmpty;
                            final remainingWidth =
                                availableWidth - badgePillWidth - 8.0;
                            final bool separateLines =
                                hasExtraTags ||
                                remainingWidth < maxWordWidth ||
                                remainingWidth < 120.0 ||
                                badgePillWidth >= availableWidth * 0.55;

                            final badgeWidget = Container(
                              constraints: BoxConstraints(
                                maxWidth: availableWidth,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: pillTint,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: levelColor.withValues(
                                    alpha: isDark ? 0.28 : 0.20,
                                  ),
                                  width: 0.5,
                                ),
                              ),
                              child: Text(badgeLabel, style: badgeStyle),
                            );

                            final tagsRow = hasExtraTags
                                ? Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      badgeWidget,
                                      if (isPinned)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: metaPillTint,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                            border: Border.all(
                                              color: cs.outlineVariant
                                                  .withValues(
                                                    alpha: isDark ? 0.24 : 0.34,
                                                  ),
                                              width: 0.5,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.push_pin_outlined,
                                                size: 11,
                                                color: metaPillFg,
                                              ),
                                              const SizedBox(width: 3),
                                              Text(
                                                I18n.current == AppLocale.en
                                                    ? 'Pinned'
                                                    : '置顶',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.normal,
                                                  color: metaPillFg,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (versionTag.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: metaPillTint,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                            border: Border.all(
                                              color: cs.outlineVariant
                                                  .withValues(
                                                    alpha: isDark ? 0.24 : 0.34,
                                                  ),
                                              width: 0.5,
                                            ),
                                          ),
                                          child: Text(
                                            versionTag,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.normal,
                                              color: metaPillFg,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                    ],
                                  )
                                : badgeWidget;

                            final titleWidget = Text(
                              titleText,
                              style: titleStyle,
                            );

                            if (separateLines) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  tagsRow,
                                  const SizedBox(height: 7),
                                  titleWidget,
                                ],
                              );
                            }

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                badgeWidget,
                                const SizedBox(width: 8),
                                Expanded(child: titleWidget),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 9),
                        Container(height: 0.5, color: dividerColor),
                        const SizedBox(height: 9),
                        Text(
                          bodyText,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: bodyColor,
                            fontWeight: FontWeight.normal,
                            height: 1.55,
                          ),
                        ),
                        if (createdAtText.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.schedule_outlined,
                                size: 12.5,
                                color: timestampColor,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  createdAtText,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: timestampColor,
                                    fontWeight: FontWeight.normal,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  );
                }),
            ],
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
}

class _AnnouncementLoading extends StatelessWidget {
  const _AnnouncementLoading({required this.hasItems});

  final bool hasItems;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const LinearProgressIndicator(),
      const SizedBox(height: 8),
      Text(
        hasItems ? AnnouncementUiCopy.updating : AnnouncementUiCopy.loading,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}
