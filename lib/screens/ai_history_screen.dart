import 'dart:math' as math;

import '../widgets/app_date_format.dart';
import '../core/i18n_date_format.dart';
import 'package:flutter/material.dart';
import '../core/i18n.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/ai_service.dart';
import '../widgets/empty_state.dart';
import '../core/design_tokens.dart';
import '../core/desktop_tokens.dart';
import '../core/weekly_review_summary.dart';
import '../widgets/surface_components.dart';
import '../widgets/controller_dialog.dart';
import '../widgets/weekly_review_body.dart';
import 'package:duoyi/desktop_web/desktop_embedded_scope.dart';

import '../widgets/brand_background.dart'
    show BrandBackground, BrandRouteSurface, LocaleStatePreservingRoute;
import '../services/settings_action_origin.dart';
import '../services/account_local_data_cleaner.dart';
import '../providers/auth_provider.dart';
import '../core/account_ui_copy.dart';

class _HistoryActionOrigin {
  _HistoryActionOrigin(BuildContext context, AiService ai)
    : settings = SettingsActionOrigin(context),
      historyGeneration = ai.historyGeneration;

  final SettingsActionOrigin settings;
  final int historyGeneration;
}

/// AI 周回顾历史：本地持久化最近 50 条。
class AiHistoryScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  const AiHistoryScreen({super.key});

  @override
  State<AiHistoryScreen> createState() => _AiHistoryScreenState();
}

class _AiHistoryScreenState extends State<AiHistoryScreen> {
  final Set<String> _expandedReviewIds = <String>{};
  AiService? _owner;
  AuthProvider? _authOwner;
  int? _historyGeneration;
  int? _accountGeneration;
  int? _sessionGeneration;

  @override
  void initState() {
    super.initState();
    I18n.localeListenable.addListener(_localeChanged);
  }

  void _localeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ai = context.watch<AiService>();
    final auth = context.watch<AuthProvider?>();
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    if (!identical(_owner, ai) ||
        !identical(_authOwner, auth) ||
        _historyGeneration != ai.historyGeneration ||
        _accountGeneration != generation ||
        _sessionGeneration != auth?.sessionGeneration) {
      _expandedReviewIds.clear();
    }
    _owner = ai;
    _authOwner = auth;
    _historyGeneration = ai.historyGeneration;
    _accountGeneration = generation;
    _sessionGeneration = auth?.sessionGeneration;
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_localeChanged);
    super.dispose();
  }

  bool _isCurrent(
    AiService ai,
    _HistoryActionOrigin origin, {
    bool checkRoute = true,
  }) =>
      mounted &&
      identical(context.read<AiService>(), ai) &&
      ai.historyGeneration == origin.historyGeneration &&
      origin.settings.isCurrent(checkRoute: checkRoute);

  Widget _liveText(String key) => ValueListenableBuilder<AppLocale>(
    valueListenable: I18n.localeListenable,
    builder: (_, _, _) => Text(I18n.tr(key)),
  );

  Future<void> _perform(
    AiService ai,
    _HistoryActionOrigin origin,
    Future<void> Function() action, {
    VoidCallback? retry,
  }) async {
    if (!_isCurrent(ai, origin)) return;
    try {
      await action();
    } on AiReviewDiscardedException {
      // The service/account boundary invalidated the operation.
    } on AiException catch (error) {
      _showActionError(ai, origin, error, retry: retry);
    } catch (error) {
      _showActionError(ai, origin, error, retry: retry);
    }
  }

  void _showActionError(
    AiService ai,
    _HistoryActionOrigin origin,
    Object error, {
    VoidCallback? retry,
  }) {
    if (!mounted || !_isCurrent(ai, origin)) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (_, _, _) {
            final message = error is AiException
                ? error.message
                : AccountUiCopy.formatError(error);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message),
                if (retry != null)
                  TextButton(
                    onPressed: () {
                      if (!_isCurrent(ai, origin)) return;
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      retry();
                    },
                    child: Text(AccountUiCopy.actionRetry),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmClear(AiService ai, _HistoryActionOrigin origin) async {
    if (!_isCurrent(ai, origin)) return;
    ModalRoute<dynamic>? dialogRoute;
    final ok = await showControllerDialog<bool>(
      context: context,
      controllers: const [],
      builder: (ctx) {
        dialogRoute = ModalRoute.of(ctx);
        return ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (_, _, _) => AppDialog(
            title: Text(I18n.tr('ai_history.clear.title')),
            icon: const Icon(Icons.delete_sweep_outlined),
            content: Text(I18n.tr('ai_history.clear.content')),
            actions: [
              TextButton(
                onPressed: () {
                  if (dialogRoute?.isCurrent == true) Navigator.pop(ctx, false);
                },
                child: Text(I18n.tr('action.cancel')),
              ),
              FilledButton(
                onPressed: () {
                  if (_isCurrent(ai, origin, checkRoute: false) &&
                      dialogRoute?.isActive == true &&
                      dialogRoute?.isCurrent == true) {
                    Navigator.pop(ctx, true);
                  }
                },
                child: Text(I18n.tr('ai_history.clear.action')),
              ),
            ],
          ),
        );
      },
    );
    await dialogRoute?.completed;
    if (ok != true || !_isCurrent(ai, origin)) return;
    await _perform(
      ai,
      origin,
      ai.clearReviewHistory,
      retry: () => _confirmClear(ai, origin),
    );
  }

  Future<void> _showEntryMenu(
    BuildContext buttonContext,
    AiService ai,
    AiReviewEntry entry,
    _HistoryActionOrigin origin,
  ) async {
    bool entryCurrent() =>
        _isCurrent(ai, origin) &&
        ai.reviewHistory.any((item) => identical(item, entry));
    if (!entryCurrent()) return;
    final button = buttonContext.findRenderObject()! as RenderBox;
    final overlay =
        Navigator.of(buttonContext).overlay!.context.findRenderObject()!
            as RenderBox;
    final rect = Rect.fromPoints(
      button.localToGlobal(
        Offset(0, button.size.height + 4),
        ancestor: overlay,
      ),
      button.localToGlobal(
        Offset(button.size.width, button.size.height + 4),
        ancestor: overlay,
      ),
    );
    ModalRoute<dynamic>? menuRoute;
    final selected = await showMenu<String>(
      context: buttonContext,
      position: RelativeRect.fromRect(rect, Offset.zero & overlay.size),
      surfaceTintColor: Colors.transparent,
      requestFocus: false,
      items: [
        for (final value in ['copy', 'delete'])
          PopupMenuItem(
            value: value,
            child: ValueListenableBuilder<AppLocale>(
              valueListenable: I18n.localeListenable,
              builder: (ctx, _, _) {
                menuRoute = ModalRoute.of(ctx);
                final cs = Theme.of(ctx).colorScheme;
                final isDelete = value == 'delete';
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isDelete
                          ? Icons.delete_outline
                          : Icons.copy_outlined,
                      size: 18,
                      color: isDelete ? cs.error : cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    AppSecondaryMenuText(
                      I18n.tr('ai_history.$value'),
                      color: isDelete ? cs.error : null,
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );
    await menuRoute?.completed;
    if (!entryCurrent()) return;
    if (selected == 'copy') {
      await _perform(ai, origin, () async {
        if (!entryCurrent()) return;
        await Clipboard.setData(ClipboardData(text: entry.content));
        if (!mounted || !_isCurrent(ai, origin)) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: _liveText('ai_history.copy.done')));
      });
    } else if (selected == 'delete') {
      Future<void> remove() async {
        // A failed write can remove the in-memory entry. Retrying its original
        // deletion is safe unless the ID has since been reused by another item.
        if (ai.reviewHistory.any(
          (item) => item.id == entry.id && !identical(item, entry),
        )) {
          return;
        }
        await ai.deleteReview(entry.id);
      }

      Future<void> delete() =>
          _perform(ai, origin, remove, retry: () => delete());
      await delete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final datePattern = AppDateFormat.patternOf(context);
    final ai = context.watch<AiService>();
    final origin = _HistoryActionOrigin(context, ai);
    final items = ai.reviewHistory;

    final textScaler = MediaQuery.textScalerOf(context);
    final titleStyle = Theme.of(context).appBarTheme.titleTextStyle ??
        Theme.of(context).textTheme.titleLarge ??
        const TextStyle(fontSize: 16.0);
    final titleSpacing = Theme.of(context).appBarTheme.titleSpacing ??
        NavigationToolbar.kMiddleSpacing;
    final hasLeading =
        ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final leadingWidth = hasLeading
        ? (Theme.of(context).appBarTheme.leadingWidth ?? kToolbarHeight)
        : 0.0;
    final actionsWidth = items.isNotEmpty ? 48.0 : 0.0;
    final occupiedTitleWidth =
        leadingWidth + actionsWidth + (titleSpacing * 2.0);
    final availableTitleWidth = math.max(
      0.0,
      MediaQuery.sizeOf(context).width - occupiedTitleWidth,
    );
    final titlePainter = TextPainter(
      text: TextSpan(text: I18n.tr('ai_history.title'), style: titleStyle),
      textDirection: Directionality.of(context),
      textScaler: textScaler.clamp(maxScaleFactor: 1.34),
    )..layout(maxWidth: availableTitleWidth);
    final titleLineCount = titlePainter.computeLineMetrics().length;
    final titleHeight = titlePainter.height;
    titlePainter.dispose();

    final baseToolbarHeight =
        Theme.of(context).appBarTheme.toolbarHeight ?? kToolbarHeight;
    final effectiveToolbarHeight = titleLineCount > 1
        ? math.max(baseToolbarHeight, titleHeight + 16.0)
        : baseToolbarHeight;
    final routeBackground = Theme.of(context).scaffoldBackgroundColor;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : routeBackground,
      appBar: AppBar(
        title: Text(
          I18n.tr('ai_history.title'),
          softWrap: true,
          overflow: TextOverflow.visible,
        ),
        toolbarHeight: effectiveToolbarHeight,
        actions: [
          if (items.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: I18n.tr('ai_history.clear.tooltip'),
              onPressed: () => _confirmClear(ai, origin),
            ),
        ],
      ),
      body: items.isEmpty
          ? EmptyState(
              icon: Icons.auto_awesome,
              message: I18n.current == AppLocale.en
                  ? 'No AI reviews yet'
                  : '暂无 AI 回顾',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: items.length,
              separatorBuilder: (context, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final e = items[i];
                final theme = Theme.of(context);
                final cs = theme.colorScheme;
                final isEn = I18n.current == AppLocale.en;
                final createdAt = I18nDateFormat.fullDateTime(
                  e.createdAt,
                  pattern: datePattern,
                );
                final expanded = _expandedReviewIds.contains(e.id);
                final cardFill = surfaceStyle?.cardFillColor;
                final cardBg = cardFill != null
                    ? Color.alphaBlend(cardFill, routeBackground)
                    : cs.surface;
                final dateFg = appReadableForeground(
                  cardBg,
                  cs.onSurface.withValues(alpha: 0.74),
                );
                final (kindLabel, kindColor) = _reviewKindMeta(
                  e,
                  cs,
                  isEn: isEn,
                );
                final weeklyStats =
                    e.weeklyStats ?? WeeklyReviewStats.fromLegacy(e.summary);
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: DesktopTokens.secondaryMaxContentWidth,
                    ),
                    child: AppSurfaceCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Icon(
                                  Icons.auto_awesome,
                                  size: 18,
                                  color: cs.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    top: 12,
                                    bottom: 4,
                                  ),
                                  child: Text(
                                    createdAt,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 13,
                                      height: 1.35,
                                      color: dateFg,
                                      fontWeight: FontWeight.normal,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                key: ValueKey('ai_history_toggle_${e.id}'),
                                tooltip: I18n.tr(
                                  expanded
                                      ? 'mine.ai.collapse'
                                      : 'mine.ai.expand',
                                ),
                                visualDensity: VisualDensity.standard,
                                constraints: const BoxConstraints(
                                  minWidth: 44,
                                  minHeight: 44,
                                ),
                                iconSize: 18,
                                onPressed: () {
                                  if (!_isCurrent(ai, origin)) return;
                                  setState(() {
                                    if (expanded) {
                                      _expandedReviewIds.remove(e.id);
                                    } else {
                                      _expandedReviewIds.add(e.id);
                                    }
                                  });
                                },
                                icon: Icon(
                                  expanded
                                      ? Icons.keyboard_arrow_up
                                      : Icons.keyboard_arrow_down,
                                ),
                              ),
                              Builder(
                                builder: (buttonContext) => IconButton(
                                  key: ValueKey('ai_history_menu_${e.id}'),
                                  iconSize: 18,
                                  visualDensity: VisualDensity.standard,
                                  constraints: const BoxConstraints(
                                    minWidth: 44,
                                    minHeight: 44,
                                  ),
                                  tooltip: MaterialLocalizations.of(
                                    context,
                                  ).showMenuTooltip,
                                  icon: const Icon(Icons.more_vert),
                                  onPressed: () => _showEntryMenu(
                                    buttonContext,
                                    ai,
                                    e,
                                    origin,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final isDark = theme.brightness == Brightness.dark;
                              final isPrimaryKind = kindColor == cs.primary;
                              final kindTint = isPrimaryKind
                                  ? cs.primary.withValues(
                                      alpha: isDark ? 0.18 : 0.09,
                                    )
                                  : cs.surfaceContainerHighest.withValues(
                                      alpha: isDark ? 0.36 : 0.55,
                                    );
                              final kindBg = Color.alphaBlend(kindTint, cardBg);
                              final kindFg = appReadableForeground(
                                kindBg,
                                isPrimaryKind
                                    ? cs.primary
                                    : cs.onSurface.withValues(alpha: 0.74),
                              );
                              final modelFg = appReadableForeground(
                                cardBg,
                                cs.onSurface.withValues(alpha: 0.68),
                              );

                              return Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: constraints.maxWidth,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: kindTint,
                                        borderRadius: BorderRadius.circular(
                                          DesignTokens.radiusPill,
                                        ),
                                        border: Border.all(
                                          color: isPrimaryKind
                                              ? cs.primary.withValues(
                                                  alpha: isDark ? 0.24 : 0.14,
                                                )
                                              : cs.outlineVariant.withValues(
                                                  alpha: isDark ? 0.22 : 0.16,
                                                ),
                                          width: 0.45,
                                        ),
                                      ),
                                      child: Text(
                                        kindLabel,
                                        softWrap: true,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontSize: 12,
                                              color: kindFg,
                                              fontWeight: FontWeight.normal,
                                              height: 1.15,
                                            ),
                                      ),
                                    ),
                                  ),
                                  if (e.model.isNotEmpty)
                                    ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: constraints.maxWidth,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          ExcludeSemantics(
                                            child: Icon(
                                              Icons.memory_outlined,
                                              size: 13,
                                              color: modelFg,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              e.model,
                                              softWrap: true,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    fontSize: 12,
                                                    color: modelFg,
                                                    fontWeight:
                                                        FontWeight.normal,
                                                    height: 1.15,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                          WeeklyReviewStatsStrip(
                            stats: weeklyStats,
                            fallbackSummary: e.displaySummary,
                          ),
                          ClipRect(
                            key: ValueKey('ai_history_content_${e.id}'),
                            child: AnimatedSize(
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              child: expanded
                                  ? Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Divider(
                                            height: 1,
                                            thickness: 0.45,
                                            color: cs.outlineVariant.withValues(
                                              alpha: 0.25,
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          WeeklyReviewBody(content: e.content),
                                        ],
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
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

(String, Color) _reviewKindMeta(
  AiReviewEntry entry,
  ColorScheme cs, {
  required bool isEn,
}) {
  if (entry.kind == AiService.weeklyReviewKind ||
      entry.weeklyStats != null ||
      WeeklyReviewStats.fromLegacy(entry.summary) != null ||
      RegExp(r'^(本周|上周|this week|last week)').hasMatch(entry.summary)) {
    return (isEn ? 'Weekly review' : '周回顾', cs.primary);
  }
  if (entry.summary.startsWith('统计报告 AI 解读：') ||
      entry.summary.startsWith('Report AI review:')) {
    return (isEn ? 'Report review' : '统计解读', cs.onSurfaceVariant);
  }
  if (entry.summary.startsWith('日记深度复盘：') ||
      entry.summary.startsWith('Diary deep review:')) {
    return (isEn ? 'Diary review' : '日记复盘', cs.onSurfaceVariant);
  }
  return (isEn ? 'AI review' : 'AI 回顾', cs.onSurfaceVariant);
}
