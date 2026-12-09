import 'dart:async';

import 'package:duoyi/desktop_web/desktop_embedded_scope.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/design_tokens.dart' show AppSurfaceStyle, DesignTokens;
import '../core/desktop_tokens.dart';
import '../core/global_search.dart';
import '../core/i18n.dart';
import '../providers/anniversary_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/calendar_provider.dart';
import '../providers/countdown_provider.dart';
import '../providers/course_provider.dart';
import '../providers/diary_provider.dart';
import '../providers/goal_provider.dart';
import '../providers/habit_provider.dart';
import '../providers/note_provider.dart';
import '../providers/pomodoro_provider.dart';
import '../providers/time_audit_provider.dart';
import '../providers/todo_provider.dart';
import '../services/account_local_data_cleaner.dart';
import '../widgets/brand_background.dart';
import '../widgets/empty_state.dart';
import '../widgets/surface_components.dart';
import 'anniversary_screen.dart';
import 'calendar_screen.dart';
import 'countdown_screen.dart';
import 'course_schedule_screen.dart';
import 'diary_screen.dart';
import 'goal_screen.dart';
import 'habit_detail_screen.dart';
import 'habit_screen.dart';
import 'note_screen.dart';
import 'pomodoro_screen.dart';
import 'time_audit_screen.dart';
import 'todo_detail_screen.dart';

Color _searchOpaqueBackdrop(BuildContext context) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  return Color.alphaBlend(
    theme.scaffoldBackgroundColor,
    isDark ? const Color(0xFF121212) : Colors.white,
  );
}

Color _searchCardBackground(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  final surfaceStyle = appSurfaceStyleOf(context);
  final effectiveFill = surfaceStyle?.cardFillColor ?? cs.surface;
  return Color.alphaBlend(effectiveFill, _searchOpaqueBackdrop(context));
}

Color _searchWorstLightGlassBackground(BuildContext context) {
  final surfaceStyle = appSurfaceStyleOf(context);
  if (Theme.of(context).brightness != Brightness.dark &&
      surfaceStyle == AppSurfaceStyle.liquidGlass &&
      surfaceStyle?.cardFillColor != null) {
    return Color.alphaBlend(
      surfaceStyle!.cardFillColor!,
      const Color(0xFFD4E3F6),
    );
  }
  return _searchCardBackground(context);
}

Color _searchSteppedColor(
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

Border _searchCardBorder(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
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

class SearchScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  static const String recentHistoryPrefsKey = 'search_recent_queries_v1_guest';
  static const int maxRecentQueries = 8;

  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<SearchHit> _hits = [];
  String _query = '';
  SearchKind? _selectedKind;
  List<String> _recentQueries = const [];
  String? _historyKey;
  int _historyRevision = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.watch<AuthProvider?>();
    final state = auth?.state;
    final accountId = state?.isLoggedIn == true
        ? (state?.userId ?? state?.username)
        : null;
    final key = accountId == null
        ? SearchScreen.recentHistoryPrefsKey
        : 'search_recent_queries_v1_account_${Uri.encodeComponent(accountId)}';
    if (_historyKey == key) return;
    final hadAccount = _historyKey != null;
    _historyKey = key;
    _historyRevision++;
    _recentQueries = const [];
    if (hadAccount) {
      _debounce?.cancel();
      _hits = [];
      _query = '';
      _selectedKind = null;
      _ctrl.clear();
    }
    unawaited(_loadRecentQueries());
  }

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_syncControllerState);
    I18n.localeListenable.addListener(_onLocaleChanged);
    AccountLocalDataCleaner.accountDataGenerationListenable.addListener(
      _onAccountDataInvalidated,
    );
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_onLocaleChanged);
    AccountLocalDataCleaner.accountDataGenerationListenable.removeListener(
      _onAccountDataInvalidated,
    );
    _ctrl.removeListener(_syncControllerState);
    _ctrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onAccountDataInvalidated() {
    if (!mounted) return;
    _historyRevision++;
    _debounce?.cancel();
    _recentQueries = const [];
    _hits = [];
    _query = '';
    _selectedKind = null;
    _ctrl.clear();
    setState(() {});
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  void _syncControllerState() {
    if (mounted) setState(() {});
  }

  Future<void> _loadRecentQueries() async {
    final key = _historyKey;
    final revision = _historyRevision;
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved =
          prefs.getStringList(key ?? SearchScreen.recentHistoryPrefsKey) ??
          const <String>[];
      final cleaned = _sanitizeHistory(saved);
      if (!mounted ||
          key != _historyKey ||
          revision != _historyRevision ||
          generation != AccountLocalDataCleaner.accountDataGeneration) {
        return;
      }
      if (!_listEquals(cleaned, _recentQueries)) {
        setState(() => _recentQueries = cleaned);
      }
    } catch (_) {
      // Ignore storage errors on constrained/mock test bindings.
    }
  }

  Future<void> _recordRecentQuery(String raw) async {
    final q = raw.trim();
    if (q.isEmpty) return;
    final key = _historyKey;
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    final revision = ++_historyRevision;
    final next = <String>[
      q,
      ..._recentQueries.where((item) => item != q),
    ].take(SearchScreen.maxRecentQueries).toList(growable: false);
    if (_listEquals(next, _recentQueries)) return;
    if (mounted) {
      setState(() => _recentQueries = next);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted ||
          key != _historyKey ||
          generation != AccountLocalDataCleaner.accountDataGeneration) {
        return;
      }
      if (revision != _historyRevision) return;
      await prefs.setStringList(
        key ?? SearchScreen.recentHistoryPrefsKey,
        next,
      );
    } catch (_) {
      // Ignore storage errors cleanly.
    }
  }

  Future<void> _clearRecentQueries() async {
    if (_recentQueries.isEmpty) return;
    final key = _historyKey;
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    final revision = ++_historyRevision;
    if (mounted) {
      setState(() => _recentQueries = const []);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted ||
          key != _historyKey ||
          generation != AccountLocalDataCleaner.accountDataGeneration) {
        return;
      }
      if (revision != _historyRevision) return;
      await prefs.remove(key ?? SearchScreen.recentHistoryPrefsKey);
    } catch (_) {
      // Ignore storage errors cleanly.
    }
  }

  static List<String> _sanitizeHistory(List<String> raw) {
    final seen = <String>{};
    final out = <String>[];
    for (final item in raw) {
      final trimmed = item.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) {
        out.add(trimmed);
        if (out.length >= SearchScreen.maxRecentQueries) break;
      }
    }
    return List<String>.unmodifiable(out);
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _applySearch(String raw, {bool recordHistory = true}) {
    final q = raw.trim();
    if (!mounted) return;
    if (q.isEmpty) {
      setState(() {
        _hits = [];
        _query = '';
        _selectedKind = null;
      });
      return;
    }
    final hits = GlobalSearch.run(
      query: q,
      todos: context.read<TodoProvider>().todos,
      habits: context.read<HabitProvider>().habits,
      notes: context.read<NoteProvider>().notes,
      diaries: context.read<DiaryProvider>().entries,
      anniversaries: context.read<AnniversaryProvider>().items,
      countdowns: context.read<CountdownProvider>().items,
      goals: context.read<GoalProvider>().goals,
      courses: context.read<CourseProvider>().courses,
      calendarEvents: context.read<CalendarProvider>().events,
      timeEntries: context.read<TimeAuditProvider>().entries,
      pomodoroSessions: context.read<PomodoroProvider?>()?.sessions ?? const [],
    );
    setState(() {
      _hits = hits;
      _query = q;
      if (_selectedKind != null && !hits.any((h) => h.kind == _selectedKind)) {
        _selectedKind = null;
      }
    });
    if (recordHistory && hits.isNotEmpty) {
      unawaited(_recordRecentQuery(q));
    }
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () {
      _applySearch(v);
    });
  }

  void _onSubmitted(String v) {
    _debounce?.cancel();
    final q = v.trim();
    if (q.isNotEmpty) {
      unawaited(_recordRecentQuery(q));
    }
    _applySearch(v, recordHistory: false);
  }

  void _selectRecentQuery(String query) {
    _debounce?.cancel();
    _ctrl.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    _applySearch(query);
  }

  void _open(SearchHit h) {
    unawaited(_recordRecentQuery(_query));
    switch (h.kind) {
      case SearchKind.todo:
        final accountGeneration = AccountLocalDataCleaner.accountDataGeneration;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BrandRouteSurface(
              child: TodoDetailScreen(
                todoId: h.sourceId,
                accountGeneration: accountGeneration,
              ),
            ),
          ),
        );
        break;
      case SearchKind.habit:
        final hasHabit = context.read<HabitProvider>().habits.any(
          (item) => item.id == h.sourceId,
        );
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BrandRouteSurface(
              child: hasHabit && h.sourceId.isNotEmpty
                  ? HabitDetailScreen(habitId: h.sourceId)
                  : const HabitScreen(),
            ),
          ),
        );
        break;
      case SearchKind.note:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                BrandRouteSurface(child: NoteScreen(initialNoteId: h.sourceId)),
          ),
        );
        break;
      case SearchKind.diary:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BrandRouteSurface(
              child: DiaryScreen(initialEntryId: h.sourceId),
            ),
          ),
        );
        break;
      case SearchKind.anniversary:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BrandRouteSurface(
              child: AnniversaryScreen(initialAnniversaryId: h.sourceId),
            ),
          ),
        );
        break;
      case SearchKind.countdown:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BrandRouteSurface(
              child: CountdownScreen(initialCountdownId: h.sourceId),
            ),
          ),
        );
        break;
      case SearchKind.goal:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                BrandRouteSurface(child: GoalScreen(initialGoalId: h.sourceId)),
          ),
        );
        break;
      case SearchKind.course:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BrandRouteSurface(
              child: CourseScheduleScreen(initialCourseId: h.sourceId),
            ),
          ),
        );
        break;
      case SearchKind.calendarEvent:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                BrandRouteSurface(child: CalendarScreen(initialDate: h.when)),
          ),
        );
        break;
      case SearchKind.timeEntry:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BrandRouteSurface(
              child: TimeAuditScreen(
                initialEntryId: h.sourceId,
                openInitialEntrySheet: false,
              ),
            ),
          ),
        );
        break;
      case SearchKind.pomodoro:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const BrandRouteSurface(child: PomodoroScreen()),
          ),
        );
        break;
    }
  }

  static final RegExp _atxHeadingPrefixPattern = RegExp(r'^#{1,6}\s+');

  String _displayHitTitle(SearchHit h) {
    final raw = h.title;
    if (h.kind != SearchKind.note || h.generatedTitle != null) {
      return raw;
    }
    final trimmed = raw.trim();
    final stripped = trimmed.replaceFirst(_atxHeadingPrefixPattern, '').trim();
    return stripped.isNotEmpty ? stripped : raw;
  }

  Widget _highlight(String text, String q, Color highlightColor) {
    if (q.isEmpty) return Text(text);
    final lower = text.toLowerCase();
    final qLower = q.toLowerCase();
    final idx = lower.indexOf(qLower);
    if (idx < 0) return Text(text);
    final end = idx + q.length;
    return RichText(
      textScaler: MediaQuery.textScalerOf(context),
      text: TextSpan(
        style: DefaultTextStyle.of(context).style,
        children: [
          TextSpan(text: text.substring(0, idx)),
          TextSpan(
            text: text.substring(idx, end),
            style: TextStyle(
              color: highlightColor,
              fontWeight: FontWeight.normal,
            ),
          ),
          TextSpan(text: text.substring(end)),
        ],
      ),
    );
  }

  IconData _iconForKind(SearchKind kind) => switch (kind) {
    SearchKind.todo => Icons.check_circle_outline,
    SearchKind.habit => Icons.repeat,
    SearchKind.note => Icons.edit_note,
    SearchKind.diary => Icons.book_outlined,
    SearchKind.anniversary => Icons.celebration_outlined,
    SearchKind.countdown => Icons.hourglass_bottom,
    SearchKind.goal => Icons.flag_circle_outlined,
    SearchKind.course => Icons.class_outlined,
    SearchKind.calendarEvent => Icons.event_available_outlined,
    SearchKind.timeEntry => Icons.timelapse_outlined,
    SearchKind.pomodoro => Icons.timer_outlined,
  };

  String _kindLabelFor(SearchKind kind) => switch (kind) {
    SearchKind.todo => I18n.tr('search.kind.todo'),
    SearchKind.habit => I18n.tr('search.kind.habit'),
    SearchKind.note => I18n.tr('search.kind.note'),
    SearchKind.diary => I18n.tr('search.kind.diary'),
    SearchKind.anniversary => I18n.tr('search.kind.anniversary'),
    SearchKind.countdown => I18n.tr('search.kind.countdown'),
    SearchKind.goal => I18n.tr('search.kind.goal'),
    SearchKind.course => I18n.tr('search.kind.course'),
    SearchKind.calendarEvent => I18n.tr('search.kind.event'),
    SearchKind.timeEntry => I18n.tr('search.kind.time_entry'),
    SearchKind.pomodoro => I18n.current == AppLocale.en ? 'Focus' : '专注记录',
  };

  Widget _resultCard(SearchHit h) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _searchCardBackground(context);
    final worstGlassBg = _searchWorstLightGlassBackground(context);
    final squircleBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.16 : 0.09),
      cardBg,
    );
    final squircleFg = _searchSteppedColor(
      squircleBg,
      cs.primary,
      secondaryBackground: Color.alphaBlend(
        cs.primary.withValues(alpha: isDark ? 0.16 : 0.09),
        worstGlassBg,
      ),
      minContrast: 4.8,
    );
    final highlightColor = _searchSteppedColor(
      cardBg,
      cs.primary,
      secondaryBackground: worstGlassBg,
      minContrast: 5.0,
    );
    final pillBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.16 : 0.10),
      cardBg,
    );
    final pillFg = _searchSteppedColor(
      pillBg,
      cs.primary,
      secondaryBackground: Color.alphaBlend(
        cs.primary.withValues(alpha: isDark ? 0.16 : 0.10),
        worstGlassBg,
      ),
      minContrast: 5.0,
    );
    final titleFg = _searchSteppedColor(
      cardBg,
      cs.onSurface,
      secondaryBackground: worstGlassBg,
      minContrast: 5.0,
    );
    final secondaryFg = _searchSteppedColor(
      cardBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstGlassBg,
      minContrast: 4.8,
    );

    return AppSurfaceCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      elevation: 0,
      boxShadow: const [],
      border: _searchCardBorder(context),
      onTap: () => _open(h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: squircleBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: cs.primary.withValues(alpha: isDark ? 0.24 : 0.16),
                width: 0.5,
              ),
            ),
            child: Icon(h.icon, size: 15, color: squircleFg),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: cs.primary.withValues(alpha: 0.18),
                            width: 0.5,
                          ),
                        ),
                        child: Text(
                          h.kindLabel,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: pillFg,
                            fontWeight: FontWeight.normal,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      if (h.when != null)
                        Text(
                          '${h.when!.month}/${h.when!.day}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: secondaryFg,
                            fontWeight: FontWeight.normal,
                            fontSize: 12,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                DefaultTextStyle(
                  style: theme.textTheme.bodyMedium!.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.normal,
                    color: titleFg,
                    height: 1.3,
                  ),
                  child: _highlight(
                    _displayHitTitle(h),
                    _query,
                    highlightColor,
                  ),
                ),
                if (h.subtitle != null && h.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  DefaultTextStyle(
                    style: theme.textTheme.bodySmall!.copyWith(
                      color: secondaryFg,
                      fontWeight: FontWeight.normal,
                      height: 1.35,
                    ),
                    child: _highlight(h.subtitle!, _query, highlightColor),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: secondaryFg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyOrHistory(
    BuildContext context,
    ThemeData theme,
    ColorScheme cs,
  ) {
    final isEn = I18n.current == AppLocale.en;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = _searchCardBackground(context);
    final worstGlassBg = _searchWorstLightGlassBackground(context);
    final titleFg = _searchSteppedColor(
      cardBg,
      cs.onSurface,
      secondaryBackground: worstGlassBg,
      minContrast: 5.0,
    );
    final secondaryFg = _searchSteppedColor(
      cardBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstGlassBg,
      minContrast: 4.8,
    );
    final primaryFg = _searchSteppedColor(
      cardBg,
      cs.primary,
      secondaryBackground: worstGlassBg,
      minContrast: 4.8,
    );
    final scopeBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.30 : 0.40),
      cardBg,
    );
    final scopeFg = _searchSteppedColor(
      scopeBg,
      cs.onSurfaceVariant,
      minContrast: 4.8,
    );
    final squircleBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.16 : 0.09),
      cardBg,
    );
    final squircleFg = _searchSteppedColor(
      squircleBg,
      cs.primary,
      secondaryBackground: Color.alphaBlend(
        cs.primary.withValues(alpha: isDark ? 0.16 : 0.09),
        worstGlassBg,
      ),
      minContrast: 4.8,
    );
    const scopePreviewKinds = [
      SearchKind.todo,
      SearchKind.habit,
      SearchKind.calendarEvent,
      SearchKind.note,
      SearchKind.diary,
      SearchKind.timeEntry,
    ];
    final bottomPadding = 20.0 + MediaQuery.paddingOf(context).bottom;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: DesktopTokens.secondaryMaxContentWidth,
        ),
        child: ListView(
          padding: EdgeInsets.fromLTRB(12, 12, 12, bottomPadding),
          children: [
            AppSurfaceCard(
              padding: const EdgeInsets.all(14),
              elevation: 0,
              boxShadow: const [],
              border: _searchCardBorder(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: squircleBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: cs.primary.withValues(
                              alpha: isDark ? 0.24 : 0.16,
                            ),
                            width: 0.5,
                          ),
                        ),
                        child: Icon(
                          Icons.search_rounded,
                          size: 16,
                          color: squircleFg,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          I18n.tr('search.empty'),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.normal,
                            color: titleFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final kind in scopePreviewKinds)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: scopeBg,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: cs.outlineVariant.withValues(
                                alpha: isDark ? 0.24 : 0.34,
                              ),
                              width: 0.5,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _iconForKind(kind),
                                size: 12,
                                color: scopeFg,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _kindLabelFor(kind),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.normal,
                                  color: scopeFg,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (_recentQueries.isNotEmpty) ...[
              const SizedBox(height: 10),
              AppSurfaceCard(
                key: const ValueKey('search_recent_history_card'),
                padding: const EdgeInsets.all(14),
                elevation: 0,
                boxShadow: const [],
                border: _searchCardBorder(context),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.history_rounded, size: 16, color: primaryFg),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            isEn ? 'Recent searches' : '最近搜索',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.normal,
                              color: titleFg,
                            ),
                          ),
                        ),
                        TextButton(
                          key: const ValueKey('search_clear_history'),
                          onPressed: _clearRecentQueries,
                          style: TextButton.styleFrom(
                            foregroundColor: primaryFg,
                            minimumSize: const Size(44, 44),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            tapTargetSize: MaterialTapTargetSize.padded,
                          ),
                          child: Text(
                            isEn ? 'Clear' : '清空',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.normal,
                              color: primaryFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final q in _recentQueries)
                          ActionChip(
                            avatar: Icon(
                              Icons.history_rounded,
                              size: 14,
                              color: secondaryFg,
                            ),
                            label: Text(
                              q,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.normal,
                                color: titleFg,
                              ),
                            ),
                            backgroundColor: scopeBg,
                            side: BorderSide(
                              color: cs.outlineVariant.withValues(
                                alpha: isDark ? 0.26 : 0.36,
                              ),
                              width: 0.5,
                            ),
                            shape: const StadiumBorder(),
                            onPressed: () => _selectRecentQuery(q),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildKindFilterStrip(BuildContext context) {
    final counts = <SearchKind, int>{};
    for (final hit in _hits) {
      counts[hit.kind] = (counts[hit.kind] ?? 0) + 1;
    }
    final activeKinds = [
      for (final kind in SearchKind.values)
        if ((counts[kind] ?? 0) > 0) kind,
    ];
    if (activeKinds.length <= 1) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isEn = I18n.current == AppLocale.en;
    final cardBg = _searchCardBackground(context);
    final worstGlassBg = _searchWorstLightGlassBackground(context);
    final selectedBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.22 : 0.13),
      cardBg,
    );
    final worstSelectedBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.22 : 0.13),
      worstGlassBg,
    );
    final selectedFg = _searchSteppedColor(
      selectedBg,
      cs.primary,
      secondaryBackground: worstSelectedBg,
      minContrast: 5.0,
    );
    final unselectedFg = _searchSteppedColor(
      cardBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstGlassBg,
      minContrast: 4.8,
    );

    Widget buildChip({
      required Key key,
      required bool selected,
      required String label,
      required ValueChanged<bool> onSelected,
    }) {
      return FilterChip(
        key: key,
        selected: selected,
        showCheckmark: false,
        shape: const StadiumBorder(),
        backgroundColor: cardBg,
        selectedColor: selectedBg,
        side: BorderSide(
          color: selected
              ? cs.primary.withValues(alpha: isDark ? 0.42 : 0.30)
              : cs.outlineVariant.withValues(alpha: isDark ? 0.24 : 0.34),
          width: 0.5,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
        materialTapTargetSize: MaterialTapTargetSize.padded,
        label: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.normal,
            color: selected ? selectedFg : unselectedFg,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        onSelected: onSelected,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            buildChip(
              key: const ValueKey('search_filter_all'),
              selected: _selectedKind == null,
              label: isEn ? 'All (${_hits.length})' : '全部 (${_hits.length})',
              onSelected: (_) {
                if (mounted) setState(() => _selectedKind = null);
              },
            ),
            for (final kind in activeKinds) ...[
              const SizedBox(width: 8),
              buildChip(
                key: ValueKey('search_filter_${kind.name}'),
                selected: _selectedKind == kind,
                label: '${_kindLabelFor(kind)} (${counts[kind]})',
                onSelected: (_) {
                  if (mounted) {
                    setState(() {
                      _selectedKind = _selectedKind == kind ? null : kind;
                    });
                  }
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildGroupedSections(
    BuildContext context,
    List<SearchHit> visibleHits,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final opaqueBg = _searchOpaqueBackdrop(context);
    final worstGlassBg = _searchWorstLightGlassBackground(context);
    final headerFg = _searchSteppedColor(
      opaqueBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstGlassBg,
      minContrast: 4.8,
    );

    final grouped = <SearchKind, List<SearchHit>>{};
    for (final hit in visibleHits) {
      (grouped[hit.kind] ??= <SearchHit>[]).add(hit);
    }

    final sections = <Widget>[];
    for (final kind in SearchKind.values) {
      final groupHits = grouped[kind];
      if (groupHits == null || groupHits.isEmpty) continue;
      sections.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
          child: Row(
            children: [
              Icon(_iconForKind(kind), size: 14, color: headerFg),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${_kindLabelFor(kind)} · ${groupHits.length}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.normal,
                    color: headerFg,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      for (final hit in groupHits) {
        sections.add(_resultCard(hit));
      }
    }
    return sections;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final routeBackground = isDark ? cs.surface : cs.surfaceContainerLowest;
    final hasBrandBackground =
        DesktopEmbeddedHostScope.isHosted(context) ||
        context.findAncestorWidgetOfExactType<BrandBackground>() != null;
    final visibleHits = _selectedKind == null
        ? _hits
        : _hits.where((h) => h.kind == _selectedKind).toList(growable: false);
    const transparentBackground = Colors.transparent;
    final hasQuery = _query.trim().isNotEmpty;

    final cardBg = _searchCardBackground(context);
    final worstGlassBg = _searchWorstLightGlassBackground(context);
    final fieldFill = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.34 : 0.44),
      routeBackground,
    );
    final fieldOutline = cs.outlineVariant.withValues(
      alpha: isDark ? 0.28 : 0.38,
    );
    final fieldMutedFg = _searchSteppedColor(
      fieldFill,
      cs.onSurfaceVariant,
      minContrast: 4.8,
    );
    final squircleBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.16 : 0.09),
      cardBg,
    );
    final squircleFg = _searchSteppedColor(
      squircleBg,
      cs.primary,
      secondaryBackground: Color.alphaBlend(
        cs.primary.withValues(alpha: isDark ? 0.16 : 0.09),
        worstGlassBg,
      ),
      minContrast: 4.8,
    );
    final summaryTitleFg = _searchSteppedColor(
      cardBg,
      cs.onSurface,
      secondaryBackground: worstGlassBg,
      minContrast: 5.0,
    );
    final summarySubtitleFg = _searchSteppedColor(
      cardBg,
      cs.onSurfaceVariant,
      secondaryBackground: worstGlassBg,
      minContrast: 4.8,
    );

    final bottomPadding = 20.0 + MediaQuery.paddingOf(context).bottom;

    final scaffold = Scaffold(
      backgroundColor: transparentBackground,
      resizeToAvoidBottomInset: hasQuery
          ? _hits.isNotEmpty
          : _recentQueries.isNotEmpty,
      appBar: AppBar(
        backgroundColor: routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
        titleSpacing: 4,
        title: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: TextField(
            controller: _ctrl,
            autofocus: true,
            textInputAction: TextInputAction.search,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.normal,
              color: cs.onSurface,
            ),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: fieldFill,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 7,
              ),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 18,
                color: fieldMutedFg,
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 34,
                minHeight: 34,
              ),
              suffixIcon: _ctrl.text.isNotEmpty
                  ? IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: fieldMutedFg,
                      ),
                      tooltip: I18n.tr('search.clear'),
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: () {
                        _ctrl.clear();
                        _onChanged('');
                      },
                    )
                  : null,
              suffixIconConstraints: const BoxConstraints(
                minWidth: 44,
                minHeight: 44,
              ),
              hintText: I18n.tr('search.hint'),
              hintStyle: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.normal,
                color: fieldMutedFg,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(color: fieldOutline, width: 0.5),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(color: fieldOutline, width: 0.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(
                  color: cs.primary.withValues(alpha: 0.55),
                  width: 0.6,
                ),
              ),
            ),
            onChanged: _onChanged,
            onSubmitted: _onSubmitted,
          ),
        ),
      ),
      body: AppSecondaryControlTheme(
        child: _query.isEmpty
            ? _buildEmptyOrHistory(context, theme, cs)
            : _hits.isEmpty
            ? EmptyState(
                icon: Icons.search_off_rounded,
                message:
                    '${I18n.tr('search.no_results.prefix')}"$_query"${I18n.tr('search.no_results.suffix')}',
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: DesktopTokens.secondaryMaxContentWidth,
                  ),
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(12, 10, 12, bottomPadding),
                    children: [
                      AppSurfaceCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        elevation: 0,
                        boxShadow: const [],
                        border: _searchCardBorder(context),
                        child: Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: squircleBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: cs.primary.withValues(
                                    alpha: isDark ? 0.24 : 0.16,
                                  ),
                                  width: 0.5,
                                ),
                              ),
                              child: Icon(
                                Icons.search_rounded,
                                size: 16,
                                color: squircleFg,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    I18n.tr('search.results.title'),
                                    style:
                                        appSecondaryMenuItemTextStyle(
                                          context,
                                        ).copyWith(
                                          fontSize: 13,
                                          fontWeight: FontWeight.normal,
                                          color: summaryTitleFg,
                                        ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${I18n.tr('search.results.summary_prefix')}$_query${I18n.tr('search.results.summary_middle')}${_hits.length}${I18n.tr('search.results.summary_suffix')}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: summarySubtitleFg,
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
                      _buildKindFilterStrip(context),
                      const SizedBox(height: 4),
                      ..._buildGroupedSections(context, visibleHits),
                    ],
                  ),
                ),
              ),
      ),
    );
    return ColoredBox(
      color: !hasBrandBackground ? routeBackground : transparentBackground,
      child: !hasBrandBackground ? BrandBackground(child: scaffold) : scaffold,
    );
  }
}
