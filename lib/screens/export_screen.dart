import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/account_preference_writes.dart';
import '../core/design_tokens.dart';
import '../core/export_ui_copy.dart';
import '../core/i18n.dart';
import '../models/calendar_event.dart';
import '../providers/auth_provider.dart';
import '../services/account_local_data_cleaner.dart';
import '../services/api_client.dart';
import '../services/settings_action_origin.dart';
import 'package:duoyi/desktop_web/desktop_embedded_scope.dart';

import '../widgets/brand_background.dart'
    show BrandBackground, BrandRouteSurface, LocaleStatePreservingRoute;
import '../providers/anniversary_provider.dart';
import '../providers/calendar_provider.dart';
import '../providers/countdown_provider.dart';
import '../providers/course_provider.dart';
import '../providers/diary_provider.dart';
import '../providers/goal_provider.dart';
import '../providers/habit_provider.dart';
import '../providers/pomodoro_provider.dart';
import '../providers/todo_provider.dart';
import '../services/calendar_sync_service.dart';
import '../services/ics_exporter.dart';
import '../services/web_file_download.dart';
import '../widgets/surface_components.dart';

Color _exportCardFill(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  final surfaceStyle = appSurfaceStyleOf(context);
  if (surfaceStyle?.cardFillColor != null) {
    return surfaceStyle!.cardFillColor!;
  }
  if (isDark) {
    return Color.alphaBlend(
      Colors.white.withValues(alpha: 0.05),
      cs.surface,
    );
  }
  return cs.surface;
}

Color _exportHairlineColor(BuildContext context, {Color? accent}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final cs = theme.colorScheme;
  final base = isDark
      ? cs.outlineVariant.withValues(alpha: 0.26)
      : const Color(0xFFD6DDE8);
  return accent == null ? base : Color.lerp(base, accent, 0.24)!;
}

Color _exportReadableOn(
  Color background,
  Color preferred, {
  double minContrast = 5.0,
}) {
  final opaqueBg = background.a < 1.0
      ? Color.alphaBlend(
          background,
          preferred.computeLuminance() > 0.5
              ? const Color(0xFF111827)
              : Colors.white,
        )
      : background;
  final initial = appReadableForeground(opaqueBg, preferred);
  if (appContrastRatio(opaqueBg, Color.alphaBlend(initial, opaqueBg)) >=
      minContrast) {
    return initial;
  }
  final bgLum = opaqueBg.computeLuminance();
  var hsl = HSLColor.fromColor(preferred);
  for (var i = 0; i < 36; i++) {
    final nextL = bgLum < 0.5
        ? (hsl.lightness + 0.025).clamp(0.0, 1.0)
        : (hsl.lightness - 0.025).clamp(0.0, 1.0);
    if ((nextL - hsl.lightness).abs() < 0.001) break;
    hsl = hsl.withLightness(nextL);
    final candidate = hsl.toColor();
    if (appContrastRatio(opaqueBg, candidate) >= minContrast) {
      return appReadableForeground(opaqueBg, candidate);
    }
  }
  final extreme = bgLum < 0.5
      ? const Color(0xFFF8FAFC)
      : const Color(0xFF111827);
  return appReadableForeground(opaqueBg, extreme);
}

Color _exportMutedInk(BuildContext context, Color background) {
  final cs = Theme.of(context).colorScheme;
  final preferred = Color.alphaBlend(
    cs.onSurface.withValues(alpha: 0.76),
    background,
  );
  return _exportReadableOn(background, preferred, minContrast: 5.8);
}

/// iCalendar 导出：生成 .ics 文本供复制或订阅。
class ExportScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  const ExportScreen({super.key});

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

typedef _ExportAccount = ({
  AuthProvider auth,
  ApiClient client,
  int session,
  int generation,
  String? userId,
  String? token,
  bool changing,
  bool blocked,
});

class _ExportSources {
  const _ExportSources(this.providers, this.data);
  final List<ChangeNotifier> providers;
  final String data;

  bool matches(_ExportSources? other) =>
      other != null &&
      listEquals(providers, other.providers) &&
      data == other.data;
}

class _ExportScreenState extends State<ExportScreen> {
  bool _includeAnniversaries = true;
  bool _includeCalendar = true;
  String? _ics;
  bool _pushingCalDav = false;

  void _rebuildCalendarIndex() {
    final ann = context.read<AnniversaryProvider>();
    final cal = context.read<CalendarProvider>();

    // 先刷新一次日历索引
    cal.rebuild(
      context.read<TodoProvider>().todos,
      context.read<HabitProvider>().habits,
      context.read<PomodoroProvider>().sessions,
      Theme.of(context).colorScheme,
      anniversaries: ann.items,
      courses: context.read<CourseProvider>().courses,
      courseSettings: context.read<CourseProvider>().settings,
      diaries: context.read<DiaryProvider>().entries,
      countdowns: context.read<CountdownProvider>().items,
      goals: context.read<GoalProvider>().goals,
    );
  }

  _ExportAccount? _account;
  _ExportSources? _sources;
  int _revision = 0;
  int _pushSerial = 0;
  bool _copying = false;
  bool _downloading = false;

  @override
  void initState() {
    super.initState();
    I18n.localeListenable.addListener(_onLocaleChanged);
    AccountLocalDataCleaner.accountDataGenerationListenable.addListener(
      _onAccountChanged,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final account = _captureAccount(context.watch<AuthProvider>());
    final sources = _captureSources(watch: true);
    if (account != _account || !sources.matches(_sources)) {
      _invalidate();
      _account = account;
      _sources = sources;
    }
  }

  @override
  void dispose() {
    _revision++;
    _pushSerial++;
    I18n.localeListenable.removeListener(_onLocaleChanged);
    AccountLocalDataCleaner.accountDataGenerationListenable.removeListener(
      _onAccountChanged,
    );
    super.dispose();
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  void _onAccountChanged() {
    if (!mounted) return;
    setState(() {
      _invalidate();
      _account = _captureAccount(context.read<AuthProvider>());
    });
  }

  _ExportAccount _captureAccount(AuthProvider auth) => (
    auth: auth,
    client: auth.client,
    session: auth.sessionGeneration,
    generation: AccountLocalDataCleaner.accountDataGeneration,
    userId: auth.state.userId,
    token: auth.state.token,
    changing: auth.isAccountTransitionInProgress,
    blocked: auth.isLocalAccountDataBlocked,
  );

  // Compare actual data as well as provider identity. This also rejects retained
  // callbacks before a provider notification has rebuilt this page.
  _ExportSources _captureSources({bool watch = false}) {
    T source<T>() => watch ? context.watch<T>() : context.read<T>();
    final ann = source<AnniversaryProvider>();
    final cal = source<CalendarProvider>();
    final todo = source<TodoProvider>();
    final habit = source<HabitProvider>();
    final focus = source<PomodoroProvider>();
    final course = source<CourseProvider>();
    final diary = source<DiaryProvider>();
    final countdown = source<CountdownProvider>();
    final goal = source<GoalProvider>();
    return _ExportSources(
      [ann, cal, todo, habit, focus, course, diary, countdown, goal],
      jsonEncode([
        ann.items.map((v) => v.toJson()).toList(),
        cal.sourceRevision,
        todo.todos.map((v) => v.toJson()).toList(),
        habit.habits.map((v) => v.toJson()).toList(),
        focus.sessions.map((v) => v.toJson()).toList(),
        course.courses.map((v) => v.toJson()).toList(),
        course.settings.toJson(),
        diary.entries.map((v) => v.toJson()).toList(),
        countdown.items.map((v) => v.toJson()).toList(),
        goal.goals.map((v) => v.toJson()).toList(),
      ]),
    );
  }

  void _invalidate() {
    _revision++;
    _ics = null;
    _copying = false;
    _downloading = false;
  }

  bool _mayAct(_ExportAccount account, SettingsActionOrigin origin) =>
      mounted &&
      account == _account &&
      account == _captureAccount(context.read<AuthProvider>()) &&
      !account.changing &&
      !account.blocked &&
      !AccountPreferenceWrites.isBoundaryActive &&
      origin.isCurrent();

  bool _mayExport(
    _ExportAccount account,
    SettingsActionOrigin origin,
    int revision,
    _ExportSources sources,
  ) =>
      _mayAct(account, origin) &&
      revision == _revision &&
      sources.matches(_captureSources());

  void _changeRange(bool value, {required bool anniversaries}) {
    if ((anniversaries ? _includeAnniversaries : _includeCalendar) == value) {
      return;
    }
    setState(() {
      if (anniversaries) {
        _includeAnniversaries = value;
      } else {
        _includeCalendar = value;
      }
      _invalidate();
    });
  }

  void _applyScopePreset({
    required bool anniversaries,
    required bool calendar,
  }) {
    if (_includeAnniversaries == anniversaries &&
        _includeCalendar == calendar) {
      return;
    }
    setState(() {
      _includeAnniversaries = anniversaries;
      _includeCalendar = calendar;
      _invalidate();
    });
  }

  void _generate(
    _ExportAccount account,
    SettingsActionOrigin origin,
    int revision,
    _ExportSources sources,
  ) {
    if (!_mayExport(account, origin, revision, sources) ||
        (!_includeAnniversaries && !_includeCalendar)) {
      return;
    }
    _rebuildCalendarIndex();
    final items = context.read<AnniversaryProvider>().items;
    final ids = items.map((a) => a.id).toSet();
    final events = context.read<CalendarProvider>().events.where(
      (event) =>
          !(event.type == CalendarEventType.anniversary &&
              event.sourceId != null &&
              ids.contains(event.sourceId) &&
              event.id == 'anniversary_${event.sourceId}' &&
              event.displayMetadata is AnniversaryDisplayMetadata),
    );
    final text = IcsExporter.combine(
      anniversaries: _includeAnniversaries ? items : const [],
      events: _includeCalendar ? events : const [],
      calendarName: _includeCalendar
          ? ExportUiCopy.current().eventsCalendarName
          : ExportUiCopy.current().anniversariesCalendarName,
    );
    setState(() {
      _invalidate();
      _sources = _captureSources();
      _ics = text;
    });
  }

  Future<void> _pushCalDav(
    _ExportAccount account,
    SettingsActionOrigin origin,
    CalendarSyncProvider sync,
    CalDavWriteTarget target,
    int targetRevision,
  ) async {
    bool current() =>
        _mayAct(account, origin) &&
        identical(sync, context.read<CalendarSyncProvider>()) &&
        identical(target, sync.writeTarget) &&
        targetRevision == sync.writeTargetRevision &&
        !sync.isUpdatingWriteTarget;
    if (!current() || _pushingCalDav || !target.isConfigured) return;
    bool mayReport() =>
        _mayAct(account, origin) &&
        identical(sync, context.read<CalendarSyncProvider>()) &&
        sync.writeTargetRevision == targetRevision;
    final serial = ++_pushSerial;
    setState(() => _pushingCalDav = true);
    try {
      _rebuildCalendarIndex();
      // CalDAV always receives the full calendar. Its stale UID deletion
      // contract must never depend on the independent ICS range switches.
      final events = List<CalendarEvent>.of(
        context.read<CalendarProvider>().events,
      );
      final count = await sync.pushEventsToCalDav(events, isCurrent: current);
      // A successful push updates the target's timestamp, so the service owns
      // target validation; the UI checks the invoking account and route here.
      if (!mayReport() || serial != _pushSerial) return;
      _showFeedback(
        _ExportFeedbackKind.pushed,
        count: count,
        conflicts: sync.lastCalDavConflicts.length,
      );
    } on AccountPreferenceWriteCanceled {
      // Work already sent may finish remotely; no further work or stale UI.
    } catch (_) {
      if (mayReport() && serial == _pushSerial) {
        _showFeedback(_ExportFeedbackKind.pushFailed);
      }
    } finally {
      if (mounted && serial == _pushSerial) {
        setState(() => _pushingCalDav = false);
      }
    }
  }

  Future<void> _copy(
    _ExportAccount account,
    SettingsActionOrigin origin,
    int revision,
    _ExportSources sources,
    String text,
  ) async {
    bool current() =>
        _mayExport(account, origin, revision, sources) && _ics == text;
    if (!current() || _copying) return;
    setState(() => _copying = true);
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (current()) _showFeedback(_ExportFeedbackKind.copied);
    } catch (_) {
      if (current()) _showFeedback(_ExportFeedbackKind.copyFailed);
    } finally {
      if (mounted && revision == _revision) setState(() => _copying = false);
    }
  }

  Future<void> _downloadIcs(
    _ExportAccount account,
    SettingsActionOrigin origin,
    int revision,
    _ExportSources sources,
    String text,
  ) async {
    bool current() =>
        _mayExport(account, origin, revision, sources) && _ics == text;
    if (!current() || _downloading) return;
    setState(() => _downloading = true);
    try {
      final now = DateTime.now();
      final dateTag =
          '${now.year.toString().padLeft(4, '0')}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
      final result = await WebFileDownload.saveText(
        content: text,
        fileName: 'duoyi_calendar_$dateTag.ics',
        mimeType: 'text/calendar;charset=utf-8',
        shareSubject: 'Duoyi Calendar (.ics)',
        canProceed: current,
      );
      if (current() && result.saved) {
        _showFeedback(_ExportFeedbackKind.downloaded);
      }
    } catch (_) {
      if (current()) _showFeedback(_ExportFeedbackKind.downloadFailed);
    } finally {
      if (mounted && revision == _revision) setState(() => _downloading = false);
    }
  }

  void _showFeedback(
    _ExportFeedbackKind kind, {
    int count = 0,
    int conflicts = 0,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: _ExportFeedback(kind, count: count, conflicts: conflicts),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = _account!;
    final origin = SettingsActionOrigin(context);
    final revision = _revision;
    final sources = _sources!;
    final copy = ExportUiCopy.current();
    final isEn = I18n.current == AppLocale.en;
    final text = _ics;
    final ready = !account.changing && !account.blocked;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final routeBackground = isDark ? cs.surface : cs.surfaceContainerLowest;
    final calendarSync = context.watch<CalendarSyncProvider>();
    final target = calendarSync.writeTarget;
    final targetRevision = calendarSync.writeTargetRevision;
    final canPushCalDav =
        ready &&
        !calendarSync.isUpdatingWriteTarget &&
        target?.isConfigured == true;
    final surfaceStyle = appSurfaceStyleOf(context);
    final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
    final cardFill = _exportCardFill(context);
    final cardBackground = Color.alphaBlend(cardFill, routeBackground);
    final hairline = _exportHairlineColor(context);

    final primarySquircleBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.18 : 0.11),
      cardBackground,
    );
    final primarySquircleFg = _exportReadableOn(primarySquircleBg, cs.primary);
    final neutralSquircleBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.36 : 0.55),
      cardBackground,
    );
    final neutralSquircleFg = _exportReadableOn(neutralSquircleBg, cs.primary);

    final titleFg = _exportReadableOn(cardBackground, cs.onSurface);
    final mutedFg = _exportMutedInk(context, cardBackground);
    final copyForeground = _exportReadableOn(
      cardBackground,
      isLiquidGlass ? cs.onSurface : cs.primary,
      minContrast: 5.6,
    );

    final unselectedChipBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.28 : 0.44),
      cardBackground,
    );
    final selectedChipBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.22 : 0.12),
      cardBackground,
    );
    final unselectedChipFg = _exportReadableOn(
      unselectedChipBg,
      cs.onSurfaceVariant,
    );
    final selectedChipFg = _exportReadableOn(selectedChipBg, cs.primary);

    final titleStyle = appSecondaryRouteTitleTextStyle(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final appBarTheme = theme.appBarTheme;
    final titleSpacing =
        appBarTheme.titleSpacing ?? NavigationToolbar.kMiddleSpacing;
    final hasLeading =
        ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final leadingWidth =
        hasLeading ? (appBarTheme.leadingWidth ?? kToolbarHeight) : 0.0;
    const actionsWidth = 0.0;
    final availableTitleWidth = math.max(
      0.0,
      MediaQuery.sizeOf(context).width -
          leadingWidth -
          actionsWidth -
          (titleSpacing * 2.0),
    );
    final titlePainter = TextPainter(
      text: TextSpan(text: I18n.tr('export.title'), style: titleStyle),
      textDirection: Directionality.of(context),
      textScaler: textScaler.clamp(maxScaleFactor: 1.34),
    )..layout(maxWidth: availableTitleWidth);
    final titleLineCount = titlePainter.computeLineMetrics().length;
    final titleHeight = titlePainter.height;
    titlePainter.dispose();

    final baseToolbarHeight = appBarTheme.toolbarHeight ?? kToolbarHeight;
    final effectiveToolbarHeight = titleLineCount > 1
        ? math.max(baseToolbarHeight, titleHeight + 16.0)
        : baseToolbarHeight;
    final bottomPadding = 36.0 + MediaQuery.paddingOf(context).bottom;

    final scopePresets = <(String, bool, bool)>[
      (isEn ? 'Full scope' : '全部范围', true, true),
      (isEn ? 'Schedule only' : '仅日程', false, true),
      (isEn ? 'Memorials only' : '仅纪念日', true, false),
    ];

    final calDavConfigured = target?.isConfigured == true;
    final calDavStatusBg = calDavConfigured
        ? Color.alphaBlend(
            DesignTokens.defaultSuccess.withValues(alpha: isDark ? 0.18 : 0.11),
            cardBackground,
          )
        : unselectedChipBg;
    final calDavStatusFg = _exportReadableOn(
      calDavStatusBg,
      calDavConfigured ? DesignTokens.defaultSuccess : cs.onSurfaceVariant,
    );

    final codeBoxBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.32 : 0.48),
      cardBackground,
    );
    final codeBoxFg = _exportReadableOn(codeBoxBg, cs.onSurface);

    // Keep range controls and the generated preview mounted together.
    final body = AppSecondaryControlTheme(
      child: SingleChildScrollView(
        key: const PageStorageKey('export_list'),
        padding: EdgeInsets.fromLTRB(12, 12, 12, bottomPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSurfaceCard(
              padding: const EdgeInsets.all(14),
              color: cardFill,
              elevation: 0,
              boxShadow: const [],
              border: Border.all(color: hairline, width: 0.5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: primarySquircleBg,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: cs.primary.withValues(
                              alpha: isDark ? 0.30 : 0.22,
                            ),
                            width: 0.5,
                          ),
                        ),
                        child: Icon(
                          Icons.event_note_outlined,
                          color: primarySquircleFg,
                          size: 17,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              I18n.tr('export.hero.title'),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.normal,
                                color: titleFg,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              I18n.tr('export.hero.subtitle'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12.5,
                                height: 1.38,
                                fontWeight: FontWeight.normal,
                                color: mutedFg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  Container(height: 0.5, color: hairline),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: unselectedChipBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: hairline, width: 0.5),
                        ),
                        child: Text(
                          'iCalendar (.ics)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.normal,
                            color: unselectedChipFg,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: calDavStatusBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: calDavConfigured
                                ? DesignTokens.defaultSuccess.withValues(
                                    alpha: isDark ? 0.34 : 0.24,
                                  )
                                : hairline,
                            width: 0.5,
                          ),
                        ),
                        child: Text(
                          calDavConfigured
                              ? (isEn ? 'CalDAV ready' : 'CalDAV 已就绪')
                              : (isEn ? 'Local snapshot' : '本机快照导出'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.normal,
                            color: calDavStatusFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            AppSurfaceCard(
              padding: const EdgeInsets.all(14),
              color: cardFill,
              elevation: 0,
              boxShadow: const [],
              border: Border.all(color: hairline, width: 0.5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: neutralSquircleBg,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: hairline, width: 0.5),
                        ),
                        child: Icon(
                          Icons.tune_rounded,
                          color: neutralSquircleFg,
                          size: 17,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              I18n.tr('export.range.title'),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.normal,
                                color: titleFg,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              I18n.tr('export.range.subtitle'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12.5,
                                height: 1.34,
                                fontWeight: FontWeight.normal,
                                color: mutedFg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in scopePresets)
                        ChoiceChip(
                          selected:
                              _includeAnniversaries == preset.$2 &&
                              _includeCalendar == preset.$3,
                          showCheckmark: false,
                          onSelected: ready
                              ? (_) {
                                  if (_mayExport(
                                    account,
                                    origin,
                                    revision,
                                    sources,
                                  )) {
                                    _applyScopePreset(
                                      anniversaries: preset.$2,
                                      calendar: preset.$3,
                                    );
                                  }
                                }
                              : null,
                          backgroundColor: unselectedChipBg,
                          selectedColor: selectedChipBg,
                          disabledColor: unselectedChipBg.withValues(
                            alpha: 0.6,
                          ),
                          shape: const StadiumBorder(),
                          side: BorderSide(
                            color:
                                _includeAnniversaries == preset.$2 &&
                                    _includeCalendar == preset.$3
                                ? cs.primary.withValues(
                                    alpha: isDark ? 0.44 : 0.32,
                                  )
                                : hairline,
                            width: 0.5,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          labelPadding: const EdgeInsets.symmetric(
                            horizontal: 2,
                          ),
                          label: Text(
                            preset.$1,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.normal,
                              color:
                                  _includeAnniversaries == preset.$2 &&
                                      _includeCalendar == preset.$3
                                  ? selectedChipFg
                                  : unselectedChipFg,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(height: 0.5, color: hairline),
                  const SizedBox(height: 2),
                  AppSwitchTile(
                    icon: Icons.cake_outlined,
                    color: DesignTokens.defaultAccent,
                    title: I18n.tr('export.include_anniversaries'),
                    subtitle: copy.anniversaryRangeHint,
                    value: _includeAnniversaries,
                    onChanged: ready
                        ? (v) {
                            if (_mayExport(
                              account,
                              origin,
                              revision,
                              sources,
                            )) {
                              _changeRange(v, anniversaries: true);
                            }
                          }
                        : null,
                  ),
                  Divider(
                    height: 1,
                    thickness: 0.5,
                    indent: 46,
                    color: hairline,
                  ),
                  AppSwitchTile(
                    icon: Icons.calendar_month_outlined,
                    color: cs.primary,
                    title: I18n.tr('export.include_calendar'),
                    subtitle: I18n.tr('export.include_calendar.subtitle'),
                    value: _includeCalendar,
                    onChanged: ready
                        ? (v) {
                            if (_mayExport(
                              account,
                              origin,
                              revision,
                              sources,
                            )) {
                              _changeRange(v, anniversaries: false);
                            }
                          }
                        : null,
                  ),
                  if (!ready ||
                      (!_includeAnniversaries && !_includeCalendar)) ...[
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: unselectedChipBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: hairline, width: 0.5),
                      ),
                      child: Text(
                        ready ? copy.chooseRange : copy.accountChanging,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          fontWeight: FontWeight.normal,
                          color: unselectedChipFg,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Container(height: 0.5, color: hairline),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final stackActions =
                          constraints.maxWidth < 340 ||
                          textScaler.scale(14) > 16.5;
                      final pushBtn = OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          side: BorderSide(color: hairline, width: 0.5),
                          foregroundColor: _exportReadableOn(
                            cardBackground,
                            cs.onSurface,
                          ),
                          visualDensity: VisualDensity.standard,
                        ),
                        onPressed: canPushCalDav && !_pushingCalDav
                            ? () => _pushCalDav(
                                account,
                                origin,
                                calendarSync,
                                target!,
                                targetRevision,
                              )
                            : null,
                        icon: _pushingCalDav
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.cloud_upload_outlined, size: 18),
                        label: Text(
                          I18n.tr('export.push_caldav'),
                          textAlign: TextAlign.center,
                        ),
                      );
                      final generateBtn = FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          visualDensity: VisualDensity.standard,
                        ),
                        key: const ValueKey('export_generate'),
                        onPressed:
                            ready &&
                                (_includeAnniversaries || _includeCalendar)
                            ? () => _generate(
                                account,
                                origin,
                                revision,
                                sources,
                              )
                            : null,
                        icon: const Icon(
                          Icons.file_download_outlined,
                          size: 18,
                        ),
                        label: Text(
                          I18n.tr('export.generate_ics'),
                          textAlign: TextAlign.center,
                        ),
                      );

                      if (stackActions) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            generateBtn,
                            const SizedBox(height: 8),
                            pushBtn,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: pushBtn),
                          const SizedBox(width: 8),
                          Expanded(child: generateBtn),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  Text(
                    copy.calDavScope,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      height: 1.36,
                      fontWeight: FontWeight.normal,
                      color: mutedFg,
                    ),
                  ),
                ],
              ),
            ),
            if (_ics != null) ...[
              const SizedBox(height: 10),
              AppSurfaceCard(
                padding: const EdgeInsets.all(14),
                color: cardFill,
                elevation: 0,
                boxShadow: const [],
                border: Border.all(color: hairline, width: 0.5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Builder(
                      builder: (context) {
                        final stackPreviewPill =
                            MediaQuery.sizeOf(context).width < 360 ||
                            textScaler.scale(14) > 16.5;
                        final linesPill = Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: unselectedChipBg,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: hairline, width: 0.5),
                          ),
                          child: Text(
                            '${_ics!.trim().split('\n').length} ${isEn ? 'lines' : '行'}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.normal,
                              color: unselectedChipFg,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        );
                        final previewTitle = Text(
                          I18n.tr('export.content.title'),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 14.5,
                            fontWeight: FontWeight.normal,
                            color: titleFg,
                          ),
                        );
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: neutralSquircleBg,
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(color: hairline, width: 0.5),
                              ),
                              child: Icon(
                                Icons.description_outlined,
                                color: neutralSquircleFg,
                                size: 17,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: stackPreviewPill
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        previewTitle,
                                        const SizedBox(height: 5),
                                        linesPill,
                                      ],
                                    )
                                  : Row(
                                      children: [
                                        Expanded(child: previewTitle),
                                        const SizedBox(width: 8),
                                        linesPill,
                                      ],
                                    ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: copyForeground,
                            minimumSize: const Size(44, 44),
                            visualDensity: VisualDensity.standard,
                          ),
                          key: const ValueKey('export_copy'),
                          onPressed: _copying
                              ? null
                              : () => _copy(
                                  account,
                                  origin,
                                  revision,
                                  sources,
                                  text!,
                                ),
                          icon: const Icon(Icons.copy, size: 14),
                          label: Text(I18n.tr('export.copy')),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: copyForeground,
                            minimumSize: const Size(44, 44),
                            visualDensity: VisualDensity.standard,
                          ),
                          key: const ValueKey('export_download'),
                          onPressed: _downloading
                              ? null
                              : () => _downloadIcs(
                                  account,
                                  origin,
                                  revision,
                                  sources,
                                  text!,
                                ),
                          icon: const Icon(Icons.download_outlined, size: 14),
                          label: Text(
                            isEn ? 'Download .ics' : '下载 .ics 文件',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      copy.snapshotHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        height: 1.36,
                        fontWeight: FontWeight.normal,
                        color: mutedFg,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 220,
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: codeBoxBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: hairline, width: 0.5),
                      ),
                      child: SingleChildScrollView(
                        child: SelectableText(
                          _ics!,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            height: 1.42,
                            fontWeight: FontWeight.normal,
                            color: codeBoxFg,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );

    final scaffold = Scaffold(
      backgroundColor: isLiquidGlass ? Colors.transparent : routeBackground,
      appBar: AppBar(
        title: Text(
          I18n.tr('export.title'),
          softWrap: true,
          overflow: TextOverflow.visible,
        ),
        toolbarHeight: effectiveToolbarHeight,
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        backgroundColor: routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
      ),
      body: body,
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

enum _ExportFeedbackKind {
  copied,
  copyFailed,
  downloaded,
  downloadFailed,
  pushed,
  pushFailed,
}

class _ExportFeedback extends StatelessWidget {
  const _ExportFeedback(this.kind, {this.count = 0, this.conflicts = 0});
  final _ExportFeedbackKind kind;
  final int count;
  final int conflicts;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppLocale>(
    valueListenable: I18n.localeListenable,
    builder: (context, _, _) {
      final copy = ExportUiCopy.current();
      final isEn = I18n.current == AppLocale.en;
      return Text(switch (kind) {
        _ExportFeedbackKind.copied => I18n.tr('export.copy.done'),
        _ExportFeedbackKind.copyFailed => copy.copyFailed,
        _ExportFeedbackKind.downloaded =>
          isEn ? 'Downloaded .ics calendar file' : '已导出 .ics 日历文件',
        _ExportFeedbackKind.downloadFailed =>
          isEn ? 'Failed to export .ics file. Please try again.' : '导出 .ics 文件失败，请重试',
        _ExportFeedbackKind.pushFailed => copy.pushFailed,
        _ExportFeedbackKind.pushed =>
          conflicts == 0
              ? '${I18n.tr('export.caldav.success.prefix')}$count${I18n.tr('export.caldav.success.suffix')}'
              : '${I18n.tr('export.caldav.conflict.prefix')}$count${I18n.tr('export.caldav.conflict.middle')}$conflicts${I18n.tr('export.caldav.conflict.suffix')}',
      });
    },
  );
}
