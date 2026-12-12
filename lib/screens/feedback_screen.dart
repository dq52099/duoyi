import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:duoyi/desktop_web/desktop_embedded_scope.dart';

import '../core/design_tokens.dart';
import '../core/feedback_ui_copy.dart';
import '../core/i18n.dart';
import '../providers/auth_provider.dart';
import '../services/account_local_data_cleaner.dart';
import '../services/api_client.dart';
import '../widgets/empty_state.dart';
import '../widgets/surface_components.dart';
import '../widgets/brand_background.dart'
    show BrandBackground, BrandRouteSurface, LocaleStatePreservingRoute;
import 'login_screen.dart';

Color _statusColor(BuildContext context, String value) {
  return switch (value) {
    'resolved' => DesignTokens.defaultSuccess,
    'closed' => Theme.of(context).colorScheme.onSurfaceVariant,
    'in_progress' => DesignTokens.defaultWarning,
    _ => Theme.of(context).colorScheme.primary,
  };
}

IconData _categoryIcon(String value) {
  return switch (value) {
    'bug' => Icons.bug_report_outlined,
    'wish' => Icons.auto_awesome_outlined,
    _ => Icons.lightbulb_outline,
  };
}

Color _feedbackOpaqueBackdrop(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  final base = isDark ? cs.surface : cs.surfaceContainerLowest;
  return Color.alphaBlend(
    base,
    isDark ? const Color(0xFF121212) : Colors.white,
  );
}

Color _feedbackCardBackground(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final surfaceStyle = appSurfaceStyleOf(context);
  final baseFill = surfaceStyle?.cardFillColor ?? cs.surface;
  return Color.alphaBlend(baseFill, _feedbackOpaqueBackdrop(context));
}

Color _feedbackWorstLightGlassBackground(BuildContext context) {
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
  return _feedbackCardBackground(context);
}

Border _feedbackCardBorder(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  final surfaceStyle = appSurfaceStyleOf(context);
  if (surfaceStyle == AppSurfaceStyle.liquidGlass) {
    final glassBorder = surfaceStyle?.cardBorder;
    if (glassBorder != null) return glassBorder;
  }
  final hairline = isDark
      ? cs.outlineVariant.withValues(alpha: 0.24)
      : (Color.lerp(DesignTokens.defaultBorder, cs.outlineVariant, 0.35) ??
                DesignTokens.defaultBorder)
            .withValues(alpha: 0.78);
  return Border.all(color: hairline, width: 0.5);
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

Color _resolveAccessibleErrorColor(
  BuildContext context,
  Color background,
  Color errorColor,
) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final worstBg = _feedbackWorstLightGlassBackground(context);
  return _resolveAccessibleForeground(
    background,
    errorColor,
    isDark: isDark,
    secondaryBackground: worstBg,
    minContrast: 4.8,
  );
}

Color _resolveSubmitFloatingLabelColor(
  BuildContext context,
  Color cardSurface,
) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  final surfaceStyle = appSurfaceStyleOf(context);
  final isLiquidGlass =
      surfaceStyle != null && (surfaceStyle.cardFillColor?.a ?? 1.0) < 0.8;
  if (isLiquidGlass && !isDark) {
    return const Color(0xFF0864CC);
  }
  return _resolveAccessibleForeground(
    cardSurface,
    cs.primary,
    isDark: isDark,
    secondaryBackground: _feedbackWorstLightGlassBackground(context),
    minContrast: 4.8,
  );
}

class _FeedbackLocaleText extends StatelessWidget {
  final String Function(AppLocale locale) copyBuilder;

  const _FeedbackLocaleText(this.copyBuilder);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) => Text(copyBuilder(locale)),
    );
  }
}

Widget _wrapFeedbackScaffold(
  BuildContext context, {
  required Widget scaffold,
  required Color routeBackground,
  required bool isLiquidGlass,
}) {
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

class FeedbackScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  final String initialCategory;

  const FeedbackScreen({super.key, this.initialCategory = 'feature'});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  static const int _pageSize = 10;

  final List<Map<String, dynamic>> _items = [];
  bool _loading = false;
  Object? _loadError;
  int _page = 1;
  int _totalPages = 1;
  int _total = 0;
  int _loadSerial = 0;

  bool _initialized = false;
  String? _currentUserId;
  String? _currentToken;
  int _currentAccountGeneration = 0;
  Route<void>? _activeDetailRoute;

  @override
  void initState() {
    super.initState();
    I18n.localeListenable.addListener(_handleLocaleChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.watch<AuthProvider>();
    final currentUserId = auth.state.userId;
    final currentToken = auth.state.token;
    final currentGeneration = AccountLocalDataCleaner.accountDataGeneration;
    if (_initialized) {
      if (_currentUserId != currentUserId ||
          _currentToken != currentToken ||
          _currentAccountGeneration != currentGeneration) {
        _currentUserId = currentUserId;
        _currentToken = currentToken;
        _currentAccountGeneration = currentGeneration;
        _onAccountChanged(auth);
      }
    } else {
      _initialized = true;
      _currentUserId = currentUserId;
      _currentToken = currentToken;
      _currentAccountGeneration = currentGeneration;
    }
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_handleLocaleChanged);
    _dismissActiveDetailRoute();
    super.dispose();
  }

  void _handleLocaleChanged() {
    if (mounted) setState(() {});
  }

  void _dismissActiveDetailRoute() {
    final route = _activeDetailRoute;
    _activeDetailRoute = null;
    if (route != null && route.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) {
          route.navigator?.removeRoute(route);
        }
      });
    }
  }

  void _onAccountChanged(AuthProvider auth) {
    _loadSerial++;
    _dismissActiveDetailRoute();
    setState(() {
      _items.clear();
      _page = 1;
      _totalPages = 1;
      _total = 0;
      _loadError = null;
      _loading = false;
    });
    if (auth.state.isLoggedIn) {
      _load(page: 1);
    }
  }

  String _categoryLabel(String value) => FeedbackUiCopy.categoryLabel(value);

  String _statusLabel(String value) => FeedbackUiCopy.statusLabel(value);

  Future<void> _load({int? page}) async {
    final auth = context.read<AuthProvider>();
    if (!auth.state.isLoggedIn) return;

    AuthSessionLease? lease;
    try {
      lease = auth.captureSessionLease();
    } catch (_) {
      return;
    }

    final originClient = auth.client;
    final originUserId = auth.state.userId;
    final originGeneration = AccountLocalDataCleaner.accountDataGeneration;
    final loadSerial = ++_loadSerial;
    final nextPage = page ?? _page;

    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final path = '/api/feedback/me?page=$nextPage&page_size=$_pageSize';
      final raw = await originClient.getRaw(path);

      if (!mounted || loadSerial != _loadSerial) return;
      if (!auth.isSessionLeaseCurrent(lease) ||
          auth.state.userId != originUserId ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(
            originGeneration,
          )) {
        return;
      }

      final res = raw is Map<String, dynamic> ? raw : <String, dynamic>{};
      final list = raw is List<dynamic>
          ? raw
          : (res['items'] as List<dynamic>? ?? const []);
      final rawItems = list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      setState(() {
        _items
          ..clear()
          ..addAll(rawItems);
        _page = raw is Map ? ((res['page'] as num?) ?? nextPage).toInt() : 1;
        _totalPages = raw is Map
            ? ((res['total_pages'] as num?) ?? 1).toInt().clamp(1, 999999)
            : 1;
        _total = raw is Map
            ? ((res['total'] as num?) ?? rawItems.length).toInt()
            : rawItems.length;
      });
    } on ApiException catch (e) {
      if (mounted &&
          loadSerial == _loadSerial &&
          auth.isSessionLeaseCurrent(lease) &&
          auth.state.userId == originUserId &&
          AccountLocalDataCleaner.isCurrentAccountDataGeneration(
            originGeneration,
          )) {
        setState(() => _loadError = e);
      }
    } catch (e) {
      if (mounted &&
          loadSerial == _loadSerial &&
          auth.isSessionLeaseCurrent(lease) &&
          auth.state.userId == originUserId &&
          AccountLocalDataCleaner.isCurrentAccountDataGeneration(
            originGeneration,
          )) {
        setState(() => _loadError = e);
      }
    } finally {
      if (mounted && loadSerial == _loadSerial) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _openSubmit(String category) async {
    final auth = context.read<AuthProvider>();
    if (!auth.state.isLoggedIn) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
      if (!mounted) return;
      if (!context.read<AuthProvider>().state.isLoggedIn) return;
    }
    final submitted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => FeedbackSubmitScreen(initialCategory: category),
      ),
    );
    if (submitted == true && mounted) {
      final currentAuth = context.read<AuthProvider>();
      if (currentAuth.state.isLoggedIn &&
          currentAuth.state.userId == _currentUserId &&
          AccountLocalDataCleaner.isCurrentAccountDataGeneration(
            _currentAccountGeneration,
          )) {
        await _load(page: 1);
      }
    }
  }

  Future<void> _showFeedbackDetail(Map<String, dynamic> item) async {
    final auth = context.read<AuthProvider>();
    final route = DialogRoute<void>(
      context: context,
      builder: (ctx) => _FeedbackDetailDialog(
        item: item,
        originUserId: auth.state.userId,
        originGeneration: AccountLocalDataCleaner.accountDataGeneration,
      ),
    );
    _activeDetailRoute = route;
    await Navigator.of(context).push(route);
    if (_activeDetailRoute == route) {
      _activeDetailRoute = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final loggedIn = auth.state.isLoggedIn;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final routeBackground = isDark ? cs.surface : cs.surfaceContainerLowest;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final cardBg = _feedbackCardBackground(context);
    final worstBg = _feedbackWorstLightGlassBackground(context);
    final squircleTint = cs.primary.withValues(alpha: isDark ? 0.16 : 0.09);
    final squircleFg = _resolveAccessibleForeground(
      Color.alphaBlend(squircleTint, cardBg),
      cs.primary,
      isDark: isDark,
      secondaryBackground: Color.alphaBlend(squircleTint, worstBg),
    );
    final summaryFg = _resolveAccessibleForeground(
      cardBg,
      cs.onSurfaceVariant,
      isDark: isDark,
      secondaryBackground: worstBg,
    );
    final fabBg = Color.alphaBlend(
      cs.primary,
      isDark ? const Color(0xFF121212) : Colors.white,
    );
    final fabFg = appReadableForeground(fabBg, cs.onPrimary);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final errorMessage = _loadError != null
        ? FeedbackUiCopy.formatError(_loadError)
        : null;

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : routeBackground,
      appBar: AppBar(
        title: Text(FeedbackUiCopy.screenTitle()),
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        backgroundColor: routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('feedback_submit_fab'),
        heroTag: 'feedback_submit_fab',
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        backgroundColor: fabBg,
        foregroundColor: fabFg,
        shape: StadiumBorder(
          side: BorderSide(
            color: fabFg.withValues(alpha: isDark ? 0.24 : 0.16),
            width: 0.5,
          ),
        ),
        onPressed: () => _openSubmit(widget.initialCategory),
        icon: const Icon(Icons.add_comment_outlined, size: 18),
        label: Text(
          FeedbackUiCopy.submitButton(),
          style: const TextStyle(fontWeight: FontWeight.normal),
        ),
      ),
      body: AppSecondaryControlTheme(
        child: RefreshIndicator(
          onRefresh: () => _load(page: _page),
          child: ListView(
            padding: EdgeInsets.fromLTRB(12, 12, 12, 92 + bottomInset),
            children: [
              AppSurfaceCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                elevation: 0,
                boxShadow: const [],
                border: _feedbackCardBorder(context),
                child: Row(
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
                        Icons.forum_outlined,
                        size: 15,
                        color: squircleFg,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppSectionHeader(
                            title:
                                FeedbackUiCopy.historySectionTitle(), // title: '反馈记录'
                            padding: EdgeInsets.zero,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            FeedbackUiCopy.historySummary(
                              total: _total,
                              page: _page,
                              totalPages: _totalPages,
                              loggedIn: loggedIn,
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: summaryFg,
                              fontWeight: FontWeight.normal,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (!loggedIn)
                EmptyState(
                  icon: Icons.login_outlined,
                  message: FeedbackUiCopy.loginRecordsRequired(),
                  actionLabel: FeedbackUiCopy.loginSubmitPrefix(
                    widget.initialCategory,
                  ),
                  onAction: () => _openSubmit(widget.initialCategory),
                )
              else if (_loading && _items.isEmpty)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (errorMessage != null && _items.isEmpty)
                EmptyState(
                  icon: Icons.error_outline,
                  message: errorMessage,
                  actionLabel: FeedbackUiCopy.refresh(),
                  onAction: () => _load(page: _page),
                )
              else if (_items.isEmpty)
                EmptyState(
                  icon: Icons.feedback_outlined,
                  message: FeedbackUiCopy.emptyHistory(),
                  actionLabel: FeedbackUiCopy.submitButton(),
                  onAction: () => _openSubmit(widget.initialCategory),
                )
              else ...[
                ..._items.map((item) {
                  final recordId = (item['id'] ?? item['created_at'] ?? '')
                      .toString();
                  return _FeedbackRecordSwipeActions(
                    key: ValueKey('feedback_record_swipe_$recordId'),
                    recordId: recordId,
                    onDetail: () => _showFeedbackDetail(item),
                    child: _FeedbackRecordCard(
                      item: item,
                      categoryLabel: _categoryLabel,
                      statusLabel: _statusLabel,
                      statusColor: (status) => _statusColor(context, status),
                      onTap: () => _showFeedbackDetail(item),
                    ),
                  );
                }),
                const SizedBox(height: 8),
                _FeedbackPagination(
                  key: const ValueKey('feedback_record_pagination'),
                  page: _page,
                  totalPages: _totalPages,
                  loading: _loading,
                  onPrevious: _page <= 1 ? null : () => _load(page: _page - 1),
                  onNext: _page >= _totalPages
                      ? null
                      : () => _load(page: _page + 1),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return _wrapFeedbackScaffold(
      context,
      scaffold: scaffold,
      routeBackground: routeBackground,
      isLiquidGlass: isLiquidGlass,
    );
  }
}

class _FeedbackDetailDialog extends StatefulWidget {
  final Map<String, dynamic> item;
  final String? originUserId;
  final int originGeneration;

  const _FeedbackDetailDialog({
    required this.item,
    required this.originUserId,
    required this.originGeneration,
  });

  @override
  State<_FeedbackDetailDialog> createState() => _FeedbackDetailDialogState();
}

class _FeedbackDetailDialogState extends State<_FeedbackDetailDialog> {
  @override
  void initState() {
    super.initState();
    I18n.localeListenable.addListener(_handleLocaleChanged);
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_handleLocaleChanged);
    super.dispose();
  }

  void _handleLocaleChanged() {
    if (mounted) setState(() {});
  }

  void _safeClose() {
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      route.navigator?.removeRoute(route);
    }
  }

  void _closeDialogByUser() {
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      if (route.isCurrent) {
        Navigator.of(context).pop();
      } else {
        route.navigator?.removeRoute(route);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final currentGeneration = AccountLocalDataCleaner.accountDataGeneration;
    if (auth.state.userId != widget.originUserId ||
        currentGeneration != widget.originGeneration) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _safeClose();
      });
      return const SizedBox.shrink();
    }

    final item = widget.item;
    final category = (item['category'] ?? 'feature').toString();
    final status = (item['status'] ?? 'open').toString();
    final content = (item['content'] ?? '').toString();
    final reply = (item['admin_reply'] ?? '').toString();
    final createdAt = (item['created_at'] ?? '').toString();
    final updatedAt = (item['updated_at'] ?? '').toString();
    final cs = Theme.of(context).colorScheme;

    return AppDialog(
      maxWidth: 620,
      icon: const Icon(Icons.feedback_outlined),
      title: Text(FeedbackUiCopy.detailTitle()),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 520),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _FeedbackDetailBadge(
                    label: FeedbackUiCopy.categoryLabel(category),
                    icon: Icons.category_outlined,
                    color: cs.primary,
                  ),
                  _FeedbackDetailBadge(
                    label: FeedbackUiCopy.statusLabel(status),
                    icon: Icons.radio_button_checked,
                    color: _statusColor(context, status),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (createdAt.isNotEmpty)
                _FeedbackDetailField(
                  label: FeedbackUiCopy.detailSubmittedAt(),
                  value: createdAt,
                ),
              if (updatedAt.isNotEmpty)
                _FeedbackDetailField(
                  label: FeedbackUiCopy.detailUpdatedAt(),
                  value: updatedAt,
                ),
              _FeedbackDetailField(
                label: FeedbackUiCopy.detailContent(),
                value: content.trim().isEmpty
                    ? FeedbackUiCopy.detailEmptyContent()
                    : content,
                multiline: true,
              ),
              if (reply.trim().isNotEmpty)
                _FeedbackDetailField(
                  label: FeedbackUiCopy.detailReply(),
                  value: reply,
                  multiline: true,
                  tint: cs.primary,
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _closeDialogByUser,
          child: Text(FeedbackUiCopy.actionClose()),
        ),
      ],
    );
  }
}

class _FeedbackDetailBadge extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;

  const _FeedbackDetailBadge({
    required this.label,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final rawDialogBg = theme.dialogTheme.backgroundColor ?? cs.surface;
    final dialogBg = Color.alphaBlend(
      rawDialogBg,
      isDark ? const Color(0xFF121212) : Colors.white,
    );
    final pillTint = color.withValues(alpha: isDark ? 0.16 : 0.10);
    final pillBg = Color.alphaBlend(pillTint, dialogBg);
    final pillFg = _resolveAccessibleForeground(
      pillBg,
      color,
      isDark: isDark,
      minContrast: 5.0,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: pillTint,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.28 : 0.20),
          width: 0.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: pillFg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.normal,
                color: pillFg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedbackDetailField extends StatelessWidget {
  final String label;
  final String value;
  final bool multiline;
  final Color? tint;

  const _FeedbackDetailField({
    required this.label,
    required this.value,
    this.multiline = false,
    this.tint,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = tint ?? cs.outlineVariant;
    final rawDialogBg = theme.dialogTheme.backgroundColor ?? cs.surface;
    final dialogBg = Color.alphaBlend(
      rawDialogBg,
      isDark ? const Color(0xFF121212) : Colors.white,
    );
    final fieldTint = accent.withValues(alpha: tint == null ? 0.06 : 0.08);
    final fieldBg = Color.alphaBlend(fieldTint, dialogBg);
    final labelColor = _resolveAccessibleForeground(
      fieldBg,
      cs.onSurface.withValues(alpha: 0.78),
      isDark: isDark,
      minContrast: 5.0,
    );
    final valueColor = _resolveAccessibleForeground(
      fieldBg,
      cs.onSurface.withValues(alpha: multiline ? 0.88 : 0.78),
      isDark: isDark,
      minContrast: 5.0,
    );
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: fieldTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accent.withValues(
            alpha: tint == null ? (isDark ? 0.20 : 0.28) : 0.22,
          ),
          width: 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: appSecondaryControlLabelStyle(
              context,
            ).copyWith(color: labelColor, fontWeight: FontWeight.normal),
          ),
          const SizedBox(height: 4),
          SelectableText(
            value,
            style:
                (multiline
                        ? theme.textTheme.bodyMedium
                        : theme.textTheme.bodySmall)
                    ?.copyWith(
                      color: valueColor,
                      height: multiline ? 1.44 : 1.3,
                      fontWeight: FontWeight.normal,
                    ),
          ),
        ],
      ),
    );
  }
}

enum _FeedbackSubmitErrorType {
  emptyContent,
  accountChanged,
  loginRequired,
  transitionInProgress,
}

class FeedbackSubmitScreen extends StatefulWidget {
  final String initialCategory;

  const FeedbackSubmitScreen({super.key, this.initialCategory = 'feature'});

  @override
  State<FeedbackSubmitScreen> createState() => _FeedbackSubmitScreenState();
}

class _FeedbackSubmitScreenState extends State<FeedbackSubmitScreen> {
  late String _category;
  final _contentCtrl = TextEditingController();
  bool _submitting = false;

  _FeedbackSubmitErrorType? _submitErrorType;
  Object? _rawSubmitError;

  late final AuthProvider _auth;
  late final bool _originIsLoggedIn;
  late final String? _originUserId;
  late final int _originGeneration;
  late final ApiClient _originClient;
  AuthSessionLease? _originSessionLease;
  bool _leaseCaptureFailed = false;

  @override
  void initState() {
    super.initState();
    _category = normalizeFeedbackCategory(widget.initialCategory);
    I18n.localeListenable.addListener(_handleLocaleChanged);
    _auth = context.read<AuthProvider>();
    _originIsLoggedIn = _auth.state.isLoggedIn;
    _originUserId = _auth.state.userId;
    _originGeneration = AccountLocalDataCleaner.accountDataGeneration;
    _originClient = _auth.client;

    if (_originIsLoggedIn) {
      try {
        _originSessionLease = _auth.captureSessionLease();
      } catch (_) {
        _originSessionLease = null;
        _leaseCaptureFailed = true;
      }
    } else {
      _originSessionLease = null;
    }
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_handleLocaleChanged);
    _contentCtrl.dispose();
    super.dispose();
  }

  void _handleLocaleChanged() {
    if (mounted) setState(() {});
  }

  bool _isCurrentSession() {
    if (!mounted) return false;
    if (!_originIsLoggedIn ||
        _originSessionLease == null ||
        _leaseCaptureFailed) {
      return false;
    }
    if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(
      _originGeneration,
    )) {
      return false;
    }
    final currentAuth = context.read<AuthProvider>();
    if (!identical(currentAuth, _auth)) return false;
    if (!currentAuth.state.isLoggedIn) return false;
    if (currentAuth.state.userId != _originUserId) return false;
    if (!currentAuth.isSessionLeaseCurrent(_originSessionLease!)) {
      return false;
    }
    return true;
  }

  Future<void> _submit() async {
    if (_submitting) return;

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ownerRoute = ModalRoute.of(context);

    if (_leaseCaptureFailed) {
      setState(() {
        _submitErrorType = _FeedbackSubmitErrorType.transitionInProgress;
        _rawSubmitError = null;
      });
      return;
    }

    if (!_originIsLoggedIn || _originSessionLease == null) {
      setState(() {
        _submitErrorType = _FeedbackSubmitErrorType.loginRequired;
        _rawSubmitError = null;
      });
      return;
    }

    if (!_isCurrentSession()) {
      setState(() {
        _submitErrorType = _FeedbackSubmitErrorType.accountChanged;
        _rawSubmitError = null;
      });
      return;
    }

    final content = _contentCtrl.text.trim();
    if (content.isEmpty) {
      setState(() {
        _submitErrorType = _FeedbackSubmitErrorType.emptyContent;
        _rawSubmitError = null;
      });
      return;
    }

    setState(() {
      _submitting = true;
      _submitErrorType = null;
      _rawSubmitError = null;
    });

    try {
      await _originClient.post('/api/feedback', {
        'category': _category,
        'content': content,
      });

      if (!mounted || (ownerRoute != null && !ownerRoute.isCurrent)) return;
      if (!_isCurrentSession()) return;

      if (navigator.canPop()) {
        navigator.pop(true);
      }
      messenger?.showSnackBar(
        SnackBar(
          content: _FeedbackLocaleText(
            (locale) => FeedbackUiCopy.submitted(locale),
          ),
        ),
      );
    } on ApiException catch (e) {
      if (mounted && _isCurrentSession()) {
        setState(() {
          _submitErrorType = null;
          _rawSubmitError = e;
        });
      }
    } catch (e) {
      if (mounted && _isCurrentSession()) {
        setState(() {
          _submitErrorType = null;
          _rawSubmitError = e;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  String? _getSubmitErrorMessage() {
    if (_leaseCaptureFailed) {
      return FeedbackUiCopy.accountTransitionInProgress();
    }
    if (_submitErrorType != null) {
      return switch (_submitErrorType!) {
        _FeedbackSubmitErrorType.emptyContent => FeedbackUiCopy.contentEmpty(),
        _FeedbackSubmitErrorType.accountChanged =>
          FeedbackUiCopy.accountChangedReopen(),
        _FeedbackSubmitErrorType.loginRequired =>
          FeedbackUiCopy.loginRequiredReopen(),
        _FeedbackSubmitErrorType.transitionInProgress =>
          FeedbackUiCopy.accountTransitionInProgress(),
      };
    }
    if (_rawSubmitError != null) {
      return FeedbackUiCopy.formatError(_rawSubmitError);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final loggedIn = auth.state.isLoggedIn;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _feedbackCardBackground(context);
    final worstBg = _feedbackWorstLightGlassBackground(context);
    final routeBackground = isDark ? cs.surface : cs.surfaceContainerLowest;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final errorMessage = _getSubmitErrorMessage();
    final canSubmit = loggedIn && !_submitting && !_leaseCaptureFailed;
    final textScaler = MediaQuery.textScalerOf(context);
    final labelStyle = appSecondaryControlLabelStyle(context);
    final floatingColor = _resolveSubmitFloatingLabelColor(context, cardBg);
    final helperColor = _resolveAccessibleForeground(
      cardBg,
      cs.onSurfaceVariant,
      isDark: isDark,
      secondaryBackground: worstBg,
      minContrast: 5.0,
    );
    final topPadding = math.max(14.0, textScaler.scale(18.0));
    final bottomPadding = math.max(10.0, textScaler.scale(12.0));
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final outlineColor = cs.outlineVariant.withValues(
      alpha: isDark ? 0.28 : 0.38,
    );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: outlineColor, width: 0.5),
    );
    final focusedInputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(
        color: cs.primary.withValues(alpha: isDark ? 0.54 : 0.44),
        width: 0.6,
      ),
    );

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : routeBackground,
      appBar: AppBar(
        title: Text(FeedbackUiCopy.submitTitle()),
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        backgroundColor: routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
      ),
      body: AppSecondaryControlTheme(
        child: ListView(
          padding: EdgeInsets.fromLTRB(12, 12, 12, 24 + bottomInset),
          children: [
            AppSurfaceCard(
              key: const ValueKey('feedback_submit_page_card'),
              padding: const EdgeInsets.all(16),
              elevation: 0,
              boxShadow: const [],
              border: _feedbackCardBorder(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppSectionHeader(
                    title: FeedbackUiCopy.submitHeaderTitle(),
                    subtitle: loggedIn
                        ? FeedbackUiCopy.submitHeaderSubtitle()
                        : FeedbackUiCopy.loginSubmitRequired(),
                    padding: EdgeInsets.zero,
                    wrapText: true,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 0.5,
                    color: cs.outlineVariant.withValues(
                      alpha: isDark ? 0.20 : 0.28,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _FeedbackCategoryMenu(
                    selected: _category,
                    enabled: loggedIn && !_submitting,
                    labelFor: (cat, [loc]) =>
                        FeedbackUiCopy.categoryLabel(cat, loc),
                    onSelected: (value) => setState(() {
                      _category = normalizeFeedbackCategory(value);
                      _submitErrorType = null;
                      _rawSubmitError = null;
                    }),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('feedback_submit_content'),
                    controller: _contentCtrl,
                    enabled: loggedIn && !_submitting,
                    minLines: 5,
                    maxLines: 9,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.normal,
                      color: cs.onSurface,
                      height: 1.45,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: inputBorder,
                      enabledBorder: inputBorder,
                      disabledBorder: inputBorder,
                      focusedBorder: focusedInputBorder,
                      contentPadding: EdgeInsets.fromLTRB(
                        11,
                        topPadding,
                        11,
                        bottomPadding,
                      ),
                      label: Text(
                        FeedbackUiCopy.contentLabel(_category),
                        style: labelStyle.copyWith(
                          color: helperColor,
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                      floatingLabelStyle: labelStyle.copyWith(
                        color: floatingColor,
                        fontWeight: FontWeight.normal,
                      ),
                      helper: Text(
                        FeedbackUiCopy.categoryHelp(_category),
                        style: labelStyle.copyWith(
                          color: helperColor,
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                      alignLabelWithHint: true,
                    ),
                  ),
                  if (errorMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorMessage,
                      style: TextStyle(
                        fontWeight: FontWeight.normal,
                        color: _resolveAccessibleErrorColor(
                          context,
                          cardBg,
                          cs.error,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Container(
                    height: 0.5,
                    color: cs.outlineVariant.withValues(
                      alpha: isDark ? 0.18 : 0.26,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      key: const ValueKey('feedback_submit_page_button'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        elevation: 0,
                        side: BorderSide(
                          color: cs.primary.withValues(alpha: 0.22),
                          width: 0.5,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 8,
                        ),
                      ),
                      onPressed: canSubmit ? _submit : null,
                      icon: _submitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_outlined, size: 17),
                      label: Text(
                        _submitting
                            ? FeedbackUiCopy.submitting()
                            : FeedbackUiCopy.submitButton(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return _wrapFeedbackScaffold(
      context,
      scaffold: scaffold,
      routeBackground: routeBackground,
      isLiquidGlass: isLiquidGlass,
    );
  }
}

class _FeedbackCategoryMenu extends StatelessWidget {
  final String selected;
  final bool enabled;
  final String Function(String, [AppLocale?]) labelFor;
  final ValueChanged<String> onSelected;

  const _FeedbackCategoryMenu({
    required this.selected,
    this.enabled = true,
    required this.labelFor,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _feedbackCardBackground(context);
    final worstBg = _feedbackWorstLightGlassBackground(context);
    final pillTint = enabled
        ? cs.primary.withValues(alpha: isDark ? 0.16 : 0.09)
        : cs.onSurface.withValues(alpha: 0.04);
    final pillBg = Color.alphaBlend(pillTint, cardBg);
    final worstPillBg = Color.alphaBlend(pillTint, worstBg);
    final selectedBorder = enabled
        ? cs.primary.withValues(alpha: isDark ? 0.34 : 0.24)
        : cs.outlineVariant.withValues(alpha: 0.18);
    final selectedFg = enabled
        ? _resolveAccessibleForeground(
            pillBg,
            cs.onSurface,
            isDark: isDark,
            secondaryBackground: worstPillBg,
            minContrast: 5.0,
          )
        : cs.onSurface.withValues(alpha: 0.38);
    final iconColor = enabled
        ? _resolveAccessibleForeground(
            pillBg,
            cs.primary,
            isDark: isDark,
            secondaryBackground: worstPillBg,
            minContrast: 4.8,
          )
        : cs.onSurface.withValues(alpha: 0.38);

    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final textScale = MediaQuery.textScalerOf(context).scale(1.0);
            final isNarrow = constraints.maxWidth < 360 || textScale > 1.2;

            final categoryLabelColor = _resolveAccessibleForeground(
              cardBg,
              cs.onSurface.withValues(alpha: enabled ? 0.78 : 0.38),
              isDark: isDark,
              secondaryBackground: worstBg,
              minContrast: enabled ? 5.0 : 3.0,
            );

            final labelWidget = Text(
              FeedbackUiCopy.categoryMenuLabel(locale),
              style: theme.textTheme.labelSmall?.copyWith(
                color: categoryLabelColor,
                fontWeight: FontWeight.normal,
              ),
            );

            final buttonWidget = Listener(
              onPointerDown: enabled
                  ? (_) {
                      FocusScope.of(context, createDependency: false).unfocus();
                      FocusManager.instance.primaryFocus?.unfocus();
                    }
                  : null,
              child: PopupMenuButton<String>(
                enabled: enabled,
                tooltip: FeedbackUiCopy.categoryLabelTooltip(locale),
                initialValue: selected,
                position: PopupMenuPosition.under,
                offset: const Offset(0, 4),
                onSelected: onSelected,
                itemBuilder: (context) => [
                  for (final category in const ['feature', 'bug', 'wish'])
                    PopupMenuItem<String>(
                      value: category,
                      child: ValueListenableBuilder<AppLocale>(
                        valueListenable: I18n.localeListenable,
                        builder: (context, currentLocale, _) {
                          return Row(
                            children: [
                              Icon(
                                _categoryIcon(category),
                                size: 16,
                                color: selected == category
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: AppSecondaryMenuText(
                                  labelFor(category, currentLocale),
                                ),
                              ),
                              if (selected == category)
                                Icon(
                                  Icons.check_rounded,
                                  size: 16,
                                  color: cs.primary,
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                ],
                child: Container(
                  constraints: BoxConstraints(
                    minHeight: 44,
                    maxWidth: constraints.maxWidth,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: pillTint,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: selectedBorder, width: 0.5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _categoryIcon(selected),
                        color: iconColor,
                        size: 15,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          labelFor(selected, locale),
                          style: appSecondaryControlTextStyle(context).copyWith(
                            color: selectedFg,
                            fontWeight: FontWeight.normal,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: iconColor,
                        size: 16,
                      ),
                    ],
                  ),
                ),
              ),
            );

            if (isNarrow) {
              return Column(
                key: const ValueKey('feedback_three_level_menu'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  labelWidget,
                  const SizedBox(height: 6),
                  buttonWidget,
                ],
              );
            }

            return Row(
              key: const ValueKey('feedback_three_level_menu'),
              children: [labelWidget, const SizedBox(width: 10), buttonWidget],
            );
          },
        );
      },
    );
  }
}

class _FeedbackRecordCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final String Function(String) categoryLabel;
  final String Function(String) statusLabel;
  final Color Function(String) statusColor;
  final VoidCallback onTap;

  const _FeedbackRecordCard({
    required this.item,
    required this.categoryLabel,
    required this.statusLabel,
    required this.statusColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final category = (item['category'] ?? 'feature').toString();
    final status = (item['status'] ?? 'open').toString();
    final content = (item['content'] ?? '').toString();
    final reply = (item['admin_reply'] ?? '').toString();
    final createdAt = (item['created_at'] ?? '').toString();
    final color = statusColor(status);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _feedbackCardBackground(context);
    final worstBg = _feedbackWorstLightGlassBackground(context);
    final squircleTint = cs.primary.withValues(alpha: isDark ? 0.16 : 0.09);
    final squircleFg = _resolveAccessibleForeground(
      Color.alphaBlend(squircleTint, cardBg),
      cs.primary,
      isDark: isDark,
      secondaryBackground: Color.alphaBlend(squircleTint, worstBg),
    );
    final titleFg = _resolveAccessibleForeground(
      cardBg,
      cs.onSurface,
      isDark: isDark,
      secondaryBackground: worstBg,
      minContrast: 5.0,
    );
    final timestampColor = _resolveAccessibleForeground(
      cardBg,
      cs.onSurface.withValues(alpha: 0.75),
      isDark: isDark,
      secondaryBackground: worstBg,
      minContrast: 5.0,
    );
    final statusTint = color.withValues(alpha: isDark ? 0.16 : 0.10);
    final statusPillBg = Color.alphaBlend(statusTint, cardBg);
    final worstStatusPillBg = Color.alphaBlend(statusTint, worstBg);
    final statusPillFg = _resolveAccessibleForeground(
      statusPillBg,
      color,
      isDark: isDark,
      secondaryBackground: worstStatusPillBg,
      minContrast: 5.0,
    );
    final replyTint = cs.primary.withValues(alpha: isDark ? 0.12 : 0.06);
    final replyBoxBg = Color.alphaBlend(replyTint, cardBg);
    final worstReplyBoxBg = Color.alphaBlend(replyTint, worstBg);
    final replyHeadingColor = _resolveAccessibleForeground(
      replyBoxBg,
      cs.primary,
      isDark: isDark,
      secondaryBackground: worstReplyBoxBg,
      minContrast: 5.0,
    );
    final replyBodyColor = _resolveAccessibleForeground(
      replyBoxBg,
      cs.onSurface,
      isDark: isDark,
      secondaryBackground: worstReplyBoxBg,
      minContrast: 5.0,
    );
    final dividerColor = cs.outlineVariant.withValues(
      alpha: isDark ? 0.18 : 0.26,
    );

    return AppSurfaceCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.zero,
      elevation: 0,
      boxShadow: const [],
      border: _feedbackCardBorder(context),
      child: InkWell(
        key: const ValueKey('feedback_record_card_tap_target'),
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                overflowAlignment: OverflowBarAlignment.start,
                spacing: 8,
                overflowSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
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
                          _categoryIcon(category),
                          size: 14.5,
                          color: squircleFg,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          categoryLabel(category),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.normal,
                            color: titleFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: statusTint,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: color.withValues(alpha: isDark ? 0.28 : 0.20),
                        width: 0.5,
                      ),
                    ),
                    child: Text(
                      statusLabel(status),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.normal,
                        color: statusPillFg,
                      ),
                    ),
                  ),
                ],
              ),
              if (createdAt.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  createdAt,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: timestampColor,
                    fontWeight: FontWeight.normal,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
              const SizedBox(height: 9),
              Container(height: 0.5, color: dividerColor),
              const SizedBox(height: 9),
              Text(
                content,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: titleFg,
                  fontWeight: FontWeight.normal,
                  height: 1.48,
                ),
              ),
              if (reply.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: replyTint,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: cs.primary.withValues(
                        alpha: isDark ? 0.24 : 0.16,
                      ),
                      width: 0.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        FeedbackUiCopy.detailReply(),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: replyHeadingColor,
                          fontWeight: FontWeight.normal,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        reply,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: replyBodyColor,
                          fontWeight: FontWeight.normal,
                          height: 1.44,
                        ),
                      ),
                    ],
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

class _FeedbackRecordSwipeActions extends StatefulWidget {
  final String recordId;
  final Widget child;
  final VoidCallback onDetail;

  const _FeedbackRecordSwipeActions({
    super.key,
    required this.recordId,
    required this.child,
    required this.onDetail,
  });

  @override
  State<_FeedbackRecordSwipeActions> createState() =>
      _FeedbackRecordSwipeActionsState();
}

class _FeedbackRecordSwipeActionsState
    extends State<_FeedbackRecordSwipeActions> {
  static const double _actionRailWidth = 64;
  static const double _dragOpenThreshold = 40;
  double _dragDistance = 0;
  bool _open = false;

  @override
  void didUpdateWidget(covariant _FeedbackRecordSwipeActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.recordId != oldWidget.recordId) {
      _dragDistance = 0;
      _open = false;
    }
  }

  void _setOpen(bool value) {
    if (_open == value) return;
    setState(() => _open = value);
  }

  void _showDetail() {
    _setOpen(false);
    widget.onDetail();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRect(
      child: GestureDetector(
        key: const ValueKey('feedback_record_swipe_actions'),
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) => _dragDistance = 0,
        onHorizontalDragUpdate: (details) {
          _dragDistance += details.delta.dx;
          if (_dragDistance <= -_dragOpenThreshold) _setOpen(true);
          if (_dragDistance >= _dragOpenThreshold) _setOpen(false);
        },
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity < -120) _setOpen(true);
          if (velocity > 120) _setOpen(false);
          _dragDistance = 0;
        },
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            if (_open)
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.only(right: 4, bottom: 8),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withValues(
                          alpha: 0.92,
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.18),
                          width: 0.45,
                        ),
                      ),
                      child: SizedBox(
                        width: _actionRailWidth,
                        height: 48,
                        child: Center(
                          child: IconButton(
                            key: const ValueKey(
                              'feedback_record_detail_action',
                            ),
                            tooltip: FeedbackUiCopy.detailTooltip(),
                            constraints: const BoxConstraints.tightFor(
                              width: 44,
                              height: 44,
                            ),
                            padding: EdgeInsets.zero,
                            icon: Icon(
                              Icons.visibility_outlined,
                              color: cs.primary,
                              size: 20,
                            ),
                            onPressed: _showDetail,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(
                _open ? -_actionRailWidth : 0,
                0,
                0,
              ),
              child: widget.child,
            ),
            if (_open)
              Positioned.fill(
                right: _actionRailWidth,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => _setOpen(false),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FeedbackPagination extends StatelessWidget {
  final int page;
  final int totalPages;
  final bool loading;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  const _FeedbackPagination({
    super.key,
    required this.page,
    required this.totalPages,
    required this.loading,
    required this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pageLabel = Text(
      FeedbackUiCopy.paginationPage(page, totalPages),
      textAlign: TextAlign.center,
      style: appSecondaryControlLabelStyle(context).copyWith(
        fontWeight: FontWeight.normal,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;
        final controls = [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: loading ? null : onPrevious,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                side: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.36),
                  width: 0.5,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              ),
              icon: const Icon(Icons.chevron_left, size: 18),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(FeedbackUiCopy.paginationPrevious()),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: loading ? null : onNext,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 44),
                elevation: 0,
                side: BorderSide(
                  color: cs.primary.withValues(alpha: 0.22),
                  width: 0.5,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              ),
              icon: const Icon(Icons.chevron_right, size: 18),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(FeedbackUiCopy.paginationNext()),
              ),
            ),
          ),
        ];
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              pageLabel,
              const SizedBox(height: 8),
              Row(children: controls),
            ],
          );
        }
        return Row(
          children: [
            controls[0],
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: pageLabel,
            ),
            controls[2],
          ],
        );
      },
    );
  }
}

String normalizeFeedbackCategory(String value) =>
    FeedbackUiCopy.normalizeCategory(value);

String feedbackCategoryLabel(String value, [AppLocale? locale]) =>
    FeedbackUiCopy.categoryLabel(value, locale);

String feedbackCategoryHelp(String value, [AppLocale? locale]) =>
    FeedbackUiCopy.categoryHelp(value, locale);
