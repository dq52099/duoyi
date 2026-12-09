import 'package:duoyi/desktop_web/desktop_embedded_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../core/ai_schedule_ui_copy.dart';
import '../core/calendar_event_sheet_ui_copy.dart';
import '../core/design_tokens.dart' show DesignTokens;
import '../core/i18n.dart';
import '../core/i18n_date_format.dart';
import '../core/recommended_goals_ui_copy.dart';
import '../core/today_ui_copy.dart';
import '../models/calendar_event.dart';
import '../models/goal.dart' show ReminderKind;
import '../providers/auth_provider.dart';
import '../providers/calendar_provider.dart';
import '../providers/cloud_sync_provider.dart';
import '../providers/notification_service.dart';
import '../providers/theme_provider.dart';
import '../providers/todo_provider.dart';
import '../services/account_local_data_cleaner.dart';
import '../services/ai_service.dart';
import '../services/local_notifications.dart';
import '../services/reminder_issue_copy.dart' show NotificationIssueTitle;
import '../services/reminder_scheduler.dart';
import '../widgets/app_date_format.dart';
import '../widgets/app_date_picker.dart';
import '../widgets/app_time_picker.dart';
import '../widgets/brand_background.dart'
    show BrandBackground, BrandRouteSurface, LocaleStatePreservingRoute;
import '../widgets/surface_components.dart';
import 'goal_edit_screen.dart';

enum _ScheduleAnchorChoice { today, tomorrow, custom }

enum _ScheduleModeChoice { auto, calendar, todo }

enum _QuickPresetKind { morning, noon, evening, focus, study, work }

class AiScheduleScreen extends StatefulWidget
    implements LocaleStatePreservingRoute {
  final String initialText;
  final DateTime? initialDate;

  const AiScheduleScreen({super.key, this.initialText = '', this.initialDate});

  @override
  State<AiScheduleScreen> createState() => _AiScheduleScreenState();
}

class _CreationOutcome {
  final bool isCalendar;
  final String title;
  final DateTime startAt;
  final bool reminderFailed;
  final String Function([AppLocale? locale])? reminderStatusBuilder;
  final int accountGeneration;
  final String? userId;

  const _CreationOutcome({
    required this.isCalendar,
    required this.title,
    required this.startAt,
    required this.reminderFailed,
    this.reminderStatusBuilder,
    required this.accountGeneration,
    this.userId,
  });
}

class _AiScheduleScreenState extends State<AiScheduleScreen> {
  late final TextEditingController _inputCtrl;
  late final FocusNode _inputFocusNode;

  AiScheduleDraft? _draft;
  String? _draftSourceInput;
  int _recognizeRequestId = 0;
  bool _loading = false;
  bool _saving = false;
  String Function()? _errorBuilder;

  _ScheduleAnchorChoice _anchorChoice = _ScheduleAnchorChoice.today;
  DateTime? _customAnchorDate;
  _ScheduleModeChoice _modeChoice = _ScheduleModeChoice.auto;
  bool? _reminderPreference;
  _QuickPresetKind? _selectedPreset;
  String? _lastPresetSnippet;

  AiScheduleType? _draftTypeOverride;
  DateTime? _draftStartOverride;
  bool _draftTimeEdited = false;
  DateTime? _draftEndOverride;
  bool? _draftReminderOverride;
  bool _includeMainDraft = true;
  final Set<int> _excludedSubtaskIndices = <int>{};

  bool _originRevoked = false;
  bool _disposed = false;
  bool _cleanupScheduled = false;
  bool _intentInitialized = false;
  AuthProvider? _initialAuth;
  String? _initialUserId;
  bool _initialIsLoggedIn = false;
  AuthSessionLease? _initialSessionLease;
  int _initialAccountGeneration = 0;
  ModalRoute<dynamic>? _route;

  _CreationOutcome? _creationOutcome;
  DialogRoute<void>? _completionDialogRoute;

  @override
  void initState() {
    super.initState();
    _inputCtrl = TextEditingController(text: widget.initialText);
    _inputFocusNode = FocusNode();
    if (widget.initialDate != null) {
      _anchorChoice = _ScheduleAnchorChoice.custom;
      _customAnchorDate = widget.initialDate;
    }
    I18n.localeListenable.addListener(_onLocaleChanged);
    AccountLocalDataCleaner.accountDataGenerationListenable.addListener(
      _onAccountDataGenerationChanged,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final currentAuth = _observeAuthProvider();
    if (!_intentInitialized) {
      _intentInitialized = true;
      _route = ModalRoute.of(context);
      _initialAccountGeneration = AccountLocalDataCleaner.accountDataGeneration;
      _initialAuth = currentAuth;
      if (currentAuth != null) {
        _initialUserId = currentAuth.state.userId;
        _initialIsLoggedIn = currentAuth.state.isLoggedIn;
        if (currentAuth.state.isLoggedIn) {
          try {
            _initialSessionLease = currentAuth.captureSessionLease();
          } catch (_) {
            _initialSessionLease = null;
          }
        }
        currentAuth.addListener(_onAuthChanged);
      }
    } else {
      if (!identical(currentAuth, _initialAuth)) {
        _handleAccountInvalidated();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    final dialogRoute = _completionDialogRoute;
    _completionDialogRoute = null;
    _detachAndRemoveDialogRoute(dialogRoute);

    _initialAuth?.removeListener(_onAuthChanged);
    AccountLocalDataCleaner.accountDataGenerationListenable.removeListener(
      _onAccountDataGenerationChanged,
    );
    I18n.localeListenable.removeListener(_onLocaleChanged);
    _inputFocusNode.dispose();
    _inputCtrl.dispose();
    super.dispose();
  }

  void _onLocaleChanged() {
    _safeSetState(() {});
  }

  void _onAuthChanged() {
    if (!mounted || _disposed) return;
    if (_initialUserId == null && _initialAuth?.state.userId != null) {
      _initialUserId = _initialAuth?.state.userId;
    }
    if (!_isCurrentAccountIntent()) {
      _handleAccountInvalidated();
    }
  }

  void _onAccountDataGenerationChanged() {
    if (!mounted || _disposed) return;
    if (!_isCurrentAccountIntent()) {
      _handleAccountInvalidated();
    }
  }

  void _safeSetState(VoidCallback fn) {
    if (!mounted || _disposed) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        WidgetsBinding.instance.buildOwner?.debugBuilding == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && mounted) setState(fn);
      });
    } else {
      setState(fn);
    }
  }

  void _resetDraftOverrides() {
    _draftTypeOverride = null;
    _draftStartOverride = null;
    _draftTimeEdited = false;
    _draftEndOverride = null;
    _draftReminderOverride = null;
    _includeMainDraft = true;
    _excludedSubtaskIndices.clear();
  }

  void _handleAccountInvalidated() {
    _originRevoked = true;
    _draft = null;
    _draftSourceInput = null;
    _creationOutcome = null;
    _loading = false;
    _saving = false;
    _selectedPreset = null;
    _lastPresetSnippet = null;
    _resetDraftOverrides();
    _errorBuilder = () => AiScheduleUiCopy.accountChanged;

    final dialogRoute = _completionDialogRoute;
    _completionDialogRoute = null;
    _detachAndRemoveDialogRoute(dialogRoute);

    _scheduleOrPerformLiveOriginCleanup();
  }

  void _detachAndRemoveDialogRoute(DialogRoute<void>? route) {
    if (route == null) return;
    void doRemove() {
      if (route.isActive && route.navigator?.mounted == true) {
        route.navigator!.removeRoute(route);
      }
    }

    // Navigator can also be locked during an idle-phase push notification.
    // Remove our captured route after that transition, even if its owner has
    // already been disposed. No BuildContext or owner State is needed here.
    WidgetsBinding.instance.addPostFrameCallback((_) => doRemove());
    WidgetsBinding.instance.scheduleFrame();
  }

  void _scheduleOrPerformLiveOriginCleanup() {
    if (_disposed || !mounted) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    final isBuildingOrLocked =
        phase == SchedulerPhase.persistentCallbacks ||
        WidgetsBinding.instance.buildOwner?.debugBuilding == true;

    if (isBuildingOrLocked) {
      if (!_cleanupScheduled) {
        _cleanupScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _cleanupScheduled = false;
          if (_disposed || !mounted) return;
          _inputCtrl.clear();
          setState(() {});
        });
      }
    } else {
      _inputCtrl.clear();
      setState(() {});
    }
  }

  bool Function() _captureOriginGuard() {
    final initialAuth = _initialAuth;
    final initialUserId = _initialUserId;
    final initialIsLoggedIn = _initialIsLoggedIn;
    final initialSessionLease = _initialSessionLease;
    final initialAccountGeneration = _initialAccountGeneration;

    return () {
      if (_originRevoked) {
        return false;
      }
      if (initialIsLoggedIn && initialSessionLease == null) {
        return false;
      }
      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(
            initialAccountGeneration,
          ) ||
          initialAccountGeneration !=
              AccountLocalDataCleaner.accountDataGeneration) {
        return false;
      }
      if (initialAuth != null) {
        if (initialUserId != null && initialUserId.isNotEmpty) {
          if (initialAuth.state.userId != initialUserId) {
            return false;
          }
        }
        if (initialAuth.state.isLoggedIn != initialIsLoggedIn) {
          return false;
        }
        if (initialIsLoggedIn) {
          if (initialSessionLease == null ||
              !initialAuth.isSessionLeaseCurrent(initialSessionLease)) {
            return false;
          }
        }
        if (initialAuth.isAccountTransitionInProgress ||
            initialAuth.isLocalAccountDataBlocked) {
          return false;
        }
      }
      return true;
    };
  }

  AuthProvider? _observeAuthProvider() {
    try {
      return Provider.of<AuthProvider>(context, listen: true);
    } on ProviderNotFoundException {
      return null;
    }
  }

  AuthProvider? _peekCurrentAuthProvider() {
    try {
      return Provider.of<AuthProvider>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  bool _isCurrentAccountIntent() {
    if (_originRevoked) {
      return false;
    }
    if (_initialIsLoggedIn && _initialSessionLease == null) {
      return false;
    }
    if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(
          _initialAccountGeneration,
        ) ||
        _initialAccountGeneration !=
            AccountLocalDataCleaner.accountDataGeneration) {
      return false;
    }
    if (mounted && !_disposed) {
      final currentAuth = _peekCurrentAuthProvider();
      if (_initialAuth != null) {
        if (currentAuth == null || !identical(currentAuth, _initialAuth)) {
          return false;
        }
      } else if (currentAuth != null) {
        return false;
      }
    }
    final auth = _initialAuth;
    if (auth != null) {
      if (_initialUserId != null && _initialUserId!.isNotEmpty) {
        if (auth.state.userId != _initialUserId) {
          return false;
        }
      }
      if (auth.state.isLoggedIn != _initialIsLoggedIn) {
        return false;
      }
      if (_initialIsLoggedIn) {
        if (_initialSessionLease == null ||
            !auth.isSessionLeaseCurrent(_initialSessionLease!)) {
          return false;
        }
      }
      if (auth.isAccountTransitionInProgress ||
          auth.isLocalAccountDataBlocked) {
        return false;
      }
    } else if (mounted && !_disposed) {
      final currentAuth = _peekCurrentAuthProvider();
      if (currentAuth != null && currentAuth.state.isLoggedIn) {
        return false;
      }
    }
    return true;
  }

  DateTime? _effectiveAnchorNow() {
    final now = DateTime.now();
    return switch (_anchorChoice) {
      _ScheduleAnchorChoice.today => widget.initialDate,
      _ScheduleAnchorChoice.tomorrow => DateTime(
        now.year,
        now.month,
        now.day + 1,
        now.hour,
        now.minute,
      ),
      _ScheduleAnchorChoice.custom => _customAnchorDate ?? widget.initialDate,
    };
  }

  String _presetLabel(_QuickPresetKind kind) => switch (kind) {
    _QuickPresetKind.morning => I18n.tr('picker.time.preset_morning'),
    _QuickPresetKind.noon => I18n.tr('picker.time.preset_noon'),
    _QuickPresetKind.evening => I18n.tr('picker.time.preset_evening'),
    _QuickPresetKind.focus => I18n.tr('time_entry.category.focus'),
    _QuickPresetKind.study => I18n.tr('time_entry.category.study'),
    _QuickPresetKind.work => I18n.tr('time_entry.category.work'),
  };

  void _toggleQuickPreset(_QuickPresetKind kind) {
    if (_loading || _saving) return;
    final label = _presetLabel(kind);
    final currentText = _inputCtrl.text;
    final previousSnippet = _lastPresetSnippet;

    if (_selectedPreset == kind) {
      setState(() {
        _selectedPreset = null;
        if (previousSnippet != null && currentText.trim() == previousSnippet) {
          _inputCtrl.clear();
        }
        _lastPresetSnippet = null;
      });
      return;
    }

    var nextText = currentText;
    if (currentText.trim().isEmpty ||
        (previousSnippet != null && currentText.trim() == previousSnippet)) {
      nextText = label;
    } else if (!currentText.contains(label)) {
      nextText = '${currentText.trimRight()} $label';
    }

    setState(() {
      _selectedPreset = kind;
      _lastPresetSnippet = label;
      _errorBuilder = null;
      _inputCtrl.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: nextText.length),
      );
    });
  }

  Future<void> _selectCustomAnchorDate() async {
    if (_loading || _saving) return;
    final base = _customAnchorDate ?? widget.initialDate ?? DateTime.now();
    final picked = await AppDatePicker.pickSolar(
      context,
      initialDate: base,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      title: I18n.tr('picker.date.title'),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _anchorChoice = _ScheduleAnchorChoice.custom;
      _customAnchorDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        base.hour,
        base.minute,
      );
    });
  }

  AiScheduleDraft _effectiveDraft(AiScheduleDraft raw) {
    final effectiveType =
        _draftTypeOverride ??
        switch (_modeChoice) {
          _ScheduleModeChoice.auto => raw.type,
          _ScheduleModeChoice.calendar => AiScheduleType.calendar,
          _ScheduleModeChoice.todo => AiScheduleType.todo,
        };
    final effectiveStart = _draftStartOverride ?? raw.startAt;
    var effectiveEnd = _draftEndOverride ?? raw.endAt;
    if ((_draftTypeOverride != null ||
            _modeChoice != _ScheduleModeChoice.auto ||
            _draftStartOverride != null) &&
        effectiveType == AiScheduleType.calendar &&
        effectiveEnd == null &&
        !raw.allDay) {
      effectiveEnd = effectiveStart.add(const Duration(hours: 1));
    }
    if (effectiveEnd != null && !effectiveEnd.isAfter(effectiveStart)) {
      effectiveEnd = effectiveStart.add(const Duration(minutes: 30));
    }
    final effectiveReminder =
        _draftReminderOverride ?? _reminderPreference ?? raw.reminderEnabled;
    final filteredSubtasks = <String>[
      for (var i = 0; i < raw.subtasks.length; i++)
        if (!_excludedSubtaskIndices.contains(i)) raw.subtasks[i],
    ];
    final unchanged =
        effectiveType == raw.type &&
        effectiveStart == raw.startAt &&
        effectiveEnd == raw.endAt &&
        effectiveReminder == raw.reminderEnabled &&
        !_draftTimeEdited &&
        _excludedSubtaskIndices.isEmpty;
    if (unchanged) return raw;
    return AiScheduleDraft(
      type: effectiveType,
      title: raw.title,
      startAt: effectiveStart,
      endAt: effectiveType == AiScheduleType.calendar ? effectiveEnd : null,
      allDay: raw.allDay && !_draftTimeEdited,
      reminderEnabled: effectiveReminder,
      notes: raw.notes,
      subtasks: filteredSubtasks,
      source: raw.source,
      warning: raw.warning,
      warningKind: raw.warningKind,
    );
  }

  Future<void> _editDraftDate(AiScheduleDraft current) async {
    if (_loading || _saving || _creationOutcome != null) return;
    final picked = await AppDatePicker.pickSolar(
      context,
      initialDate: current.startAt,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      title: I18n.tr('calendar.picker.start_date'),
    );
    if (!mounted || picked == null) return;
    final nextStart = DateTime(
      picked.year,
      picked.month,
      picked.day,
      current.startAt.hour,
      current.startAt.minute,
    );
    final duration = current.endAt?.difference(current.startAt);
    setState(() {
      _draftStartOverride = nextStart;
      if (duration != null && !duration.isNegative && duration.inMinutes > 0) {
        _draftEndOverride = nextStart.add(duration);
      }
    });
  }

  Future<void> _editDraftTime(AiScheduleDraft current) async {
    if (_loading || _saving || _creationOutcome != null) return;
    final picked = await AppTimePicker.show(
      context,
      initialTime: TimeOfDay.fromDateTime(current.startAt),
      title: I18n.tr('calendar.picker.start_time'),
    );
    if (!mounted || picked == null) return;
    final nextStart = DateTime(
      current.startAt.year,
      current.startAt.month,
      current.startAt.day,
      picked.hour,
      picked.minute,
    );
    final duration = current.endAt?.difference(current.startAt);
    setState(() {
      _draftTimeEdited = true;
      _draftStartOverride = nextStart;
      if (duration != null && !duration.isNegative && duration.inMinutes > 0) {
        _draftEndOverride = nextStart.add(duration);
      } else if (current.isCalendar) {
        _draftEndOverride = nextStart.add(const Duration(hours: 1));
      }
    });
  }

  void _cycleDraftDuration(AiScheduleDraft current) {
    if (_loading ||
        _saving ||
        _creationOutcome != null ||
        !current.isCalendar) {
      return;
    }
    const durations = <int>[30, 60, 90, 120];
    final currentMinutes =
        current.endAt?.difference(current.startAt).inMinutes ?? 60;
    final idx = durations.indexWhere((m) => m > currentMinutes);
    final nextMinutes = durations[idx < 0 ? 0 : idx];
    setState(() {
      _draftStartOverride ??= current.startAt;
      _draftEndOverride = current.startAt.add(Duration(minutes: nextMinutes));
    });
  }

  Future<void> _recognize() async {
    if (_loading || _saving) return;
    final input = _inputCtrl.text.trim();
    final route = _route ?? ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    if (!_isCurrentAccountIntent()) {
      _handleAccountInvalidated();
      return;
    }
    if (input.isEmpty) {
      _safeSetState(() {
        if (_disposed || !mounted) return;
        _errorBuilder = () => AiScheduleUiCopy.emptyInput;
      });
      return;
    }
    if (_creationOutcome != null) {
      if (_draftSourceInput == input) {
        _showCompletionDialog(_creationOutcome!);
        return;
      }
      _creationOutcome = null;
    }
    _inputFocusNode.unfocus();
    final requestId = ++_recognizeRequestId;
    _safeSetState(() {
      if (_disposed || !mounted) return;
      _loading = true;
      _errorBuilder = null;
      _draft = null;
      _draftSourceInput = null;
      _resetDraftOverrides();
    });
    try {
      final draft = await context.read<AiService>().createScheduleDraft(
        input,
        now: _effectiveAnchorNow(),
      );
      if (!mounted) return;
      if (requestId != _recognizeRequestId ||
          !_isCurrentAccountIntent() ||
          (route != null && !route.isCurrent) ||
          _inputCtrl.text.trim() != input) {
        return;
      }
      _safeSetState(() {
        if (_disposed || !mounted) return;
        if (requestId != _recognizeRequestId ||
            !_isCurrentAccountIntent() ||
            (route != null && !route.isCurrent) ||
            _inputCtrl.text.trim() != input) {
          return;
        }
        _draft = draft;
        _draftSourceInput = input;
        _resetDraftOverrides();
      });
    } on AiScheduleDiscardedException {
      if (mounted &&
          requestId == _recognizeRequestId &&
          _isCurrentAccountIntent() &&
          (route == null || route.isCurrent)) {
        _safeSetState(() {
          if (_disposed || !mounted) return;
          if (requestId != _recognizeRequestId || !_isCurrentAccountIntent()) {
            return;
          }
          _draft = null;
          _errorBuilder = () => AiScheduleUiCopy.accountChanged;
        });
      }
    } catch (e) {
      if (mounted &&
          requestId == _recognizeRequestId &&
          _isCurrentAccountIntent() &&
          (route == null || route.isCurrent)) {
        _safeSetState(() {
          if (_disposed || !mounted) return;
          if (requestId != _recognizeRequestId || !_isCurrentAccountIntent()) {
            return;
          }
          _errorBuilder = () => AiScheduleUiCopy.recognizeError(e);
        });
      }
    } finally {
      if (mounted && requestId == _recognizeRequestId) {
        _safeSetState(() {
          if (_disposed || !mounted) return;
          if (requestId == _recognizeRequestId) {
            _loading = false;
          }
        });
      }
    }
  }

  Future<void> _create() async {
    if (_saving || _loading) return;
    if (_creationOutcome != null) {
      _showCompletionDialog(_creationOutcome!);
      return;
    }
    final rawDraft = _draft;
    if (rawDraft == null || !_includeMainDraft) return;
    final draft = _effectiveDraft(rawDraft);
    final route = _route ?? ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    if (!_isCurrentAccountIntent()) {
      _handleAccountInvalidated();
      return;
    }
    if (_draftSourceInput != _inputCtrl.text.trim()) {
      _safeSetState(() {
        if (_disposed || !mounted) return;
        _errorBuilder = () => AiScheduleUiCopy.inputChanged;
      });
      return;
    }

    final calendarProvider = context.read<CalendarProvider>();
    final todoProvider = context.read<TodoProvider>();
    final notificationService = context.read<NotificationService>();
    final originGuard = _captureOriginGuard();
    bool canContinuePreflight() =>
        mounted && (route == null || route.isCurrent) && originGuard();

    _safeSetState(() {
      if (_disposed || !mounted) return;
      _saving = true;
      _errorBuilder = null;
    });

    String Function([AppLocale? locale])? reminderStatusBuilder;
    var reminderFailed = false;
    _CreationOutcome? outcome;

    try {
      if (draft.isCalendar) {
        final event = _toCalendarEvent(draft);
        if (draft.reminderEnabled) {
          final ready = await notificationService.ensureReadyForReminder(
            scheduledTime: draft.startAt,
            issueTitle: AiScheduleUiCopy.eventReminderIssueTitle,
            issueTitleCode: NotificationIssueTitle.aiRegistrationFailed,
            relatedId: event.id,
            canContinue: canContinuePreflight,
          );
          if (!mounted ||
              !_isCurrentAccountIntent() ||
              (route != null && !route.isCurrent)) {
            return;
          }
          if (!ready) {
            final issue = notificationService.lastScheduleIssue;
            _safeSetState(() {
              if (_disposed || !mounted) return;
              if (!_isCurrentAccountIntent()) return;
              _errorBuilder = () =>
                  AiScheduleUiCopy.renderReminderIssue(issue, I18n.current);
            });
            return;
          }
        }
        if (!mounted ||
            !_isCurrentAccountIntent() ||
            (route != null && !route.isCurrent)) {
          return;
        }
        await calendarProvider.addLocalEvent(event, canWrite: originGuard);
        if (!mounted || !_isCurrentAccountIntent()) return;
        final persisted = calendarProvider.localEvents.any(
          (e) => e.id == event.id,
        );
        if (!persisted) {
          _safeSetState(() {
            if (_disposed || !mounted) return;
            if (!_isCurrentAccountIntent()) return;
            _errorBuilder = () => AiScheduleUiCopy.genericSaveFailed;
          });
          return;
        }

        if (draft.reminderEnabled) {
          final startLocal = draft.startAt.toLocal();
          final dateParam =
              '${startLocal.year.toString().padLeft(4, '0')}-'
              '${startLocal.month.toString().padLeft(2, '0')}-'
              '${startLocal.day.toString().padLeft(2, '0')}';
          final eventPayload =
              'duoyi://calendar?date=$dateParam&eventId=${Uri.encodeComponent(event.id)}';
          try {
            await notificationService.scheduleCalendarReminder(
              calendarEventId: event.id,
              title: AiScheduleUiCopy.calendarReminderTitle,
              body: draft.title,
              when: draft.startAt,
              payload: eventPayload,
              canContinue: originGuard,
            );
            if (!mounted || !_isCurrentAccountIntent()) return;
            reminderStatusBuilder = ([loc]) =>
                AiScheduleUiCopy.reminderRegistered;
          } catch (e) {
            reminderFailed = true;
            reminderStatusBuilder = ([loc]) =>
                AiScheduleUiCopy.renderReminderIssue(e, loc);
          }
        }
        if (!mounted || !_isCurrentAccountIntent()) return;
        outcome = _CreationOutcome(
          isCalendar: true,
          title: draft.title,
          startAt: draft.startAt,
          reminderFailed: reminderFailed,
          reminderStatusBuilder: reminderStatusBuilder,
          accountGeneration: _initialAccountGeneration,
          userId: _initialUserId,
        );
        _safeSetState(() {
          if (_disposed || !mounted) return;
          if (!_isCurrentAccountIntent()) return;
          _creationOutcome = outcome;
        });
      } else {
        final todo = draft.toTodo();
        if (draft.reminderEnabled) {
          final preflight = preflightTodoReminderPlan(todo);
          final blockingIssue = preflight.blockingIssue;
          if (blockingIssue != null) {
            if (!mounted) return;
            _safeSetState(() {
              if (_disposed || !mounted) return;
              if (!_isCurrentAccountIntent()) return;
              _errorBuilder = () => AiScheduleUiCopy.renderReminderIssue(
                blockingIssue,
                I18n.current,
              );
            });
            return;
          }
          final usesPush = preflight.kinds.contains(ReminderKind.push);
          final usesPopup = preflight.kinds.contains(ReminderKind.popup);
          final usesAlarm = preflight.kinds.contains(ReminderKind.alarm);
          if (usesPush || usesPopup) {
            final ready = await notificationService.ensureReadyForReminder(
              scheduledTime: preflight.firstScheduledTime ?? draft.startAt,
              issueTitle: AiScheduleUiCopy.taskReminderIssueTitle,
              issueTitleCode: NotificationIssueTitle.aiRegistrationFailed,
              relatedId: todo.id,
              canContinue: canContinuePreflight,
            );
            if (!mounted ||
                !_isCurrentAccountIntent() ||
                (route != null && !route.isCurrent)) {
              return;
            }
            if (!ready) {
              final issue = notificationService.lastScheduleIssue;
              _safeSetState(() {
                if (_disposed || !mounted) return;
                if (!_isCurrentAccountIntent()) return;
                _errorBuilder = () =>
                    AiScheduleUiCopy.renderReminderIssue(issue, I18n.current);
              });
              return;
            }
          }
          final usesAlarmOnly = usesAlarm && !usesPush && !usesPopup;
          if (usesAlarmOnly) {
            final hasPermission = await LocalNotifications.instance
                .ensurePermission();
            if (!mounted ||
                !_isCurrentAccountIntent() ||
                (route != null && !route.isCurrent)) {
              return;
            }
            if (!hasPermission) {
              _safeSetState(() {
                if (_disposed || !mounted) return;
                if (!_isCurrentAccountIntent()) return;
                _errorBuilder = () => AiScheduleUiCopy.alarmPermissionRequired;
              });
              return;
            }
          }
        }
        if (!mounted ||
            !_isCurrentAccountIntent() ||
            (route != null && !route.isCurrent)) {
          return;
        }
        if (draft.reminderEnabled) {
          notificationService.clearScheduleIssue();
          final reminderSyncResult = await todoProvider.addTodoWithResult(
            todo,
            waitForReminderSync: true,
            reportReminderScheduleFailure: true,
            canWrite: originGuard,
          );
          if (!mounted || !_isCurrentAccountIntent()) return;
          if (reminderSyncResult == null) {
            _safeSetState(() {
              if (_disposed || !mounted) return;
              if (!_isCurrentAccountIntent()) return;
              _errorBuilder = () => AiScheduleUiCopy.genericSaveFailed;
            });
            return;
          }
          if (reminderSyncResult.hasIssue) {
            reminderFailed = true;
            reminderStatusBuilder = ([loc]) =>
                AiScheduleUiCopy.renderReminderIssue(
                  reminderSyncResult.issueCopy,
                  loc,
                );
          } else {
            reminderStatusBuilder = ([loc]) =>
                AiScheduleUiCopy.taskReminderSubmitted;
          }
        } else {
          final result = await todoProvider.addTodoWithResult(
            todo,
            waitForReminderSync: true,
            canWrite: originGuard,
          );
          if (!mounted || !_isCurrentAccountIntent()) return;
          final persisted =
              result != null && todoProvider.todos.any((t) => t.id == todo.id);
          if (!persisted) {
            _safeSetState(() {
              if (_disposed || !mounted) return;
              if (!_isCurrentAccountIntent()) return;
              _errorBuilder = () => AiScheduleUiCopy.genericSaveFailed;
            });
            return;
          }
        }
        if (!mounted || !_isCurrentAccountIntent()) return;
        outcome = _CreationOutcome(
          isCalendar: false,
          title: draft.title,
          startAt: draft.startAt,
          reminderFailed: reminderFailed,
          reminderStatusBuilder: reminderStatusBuilder,
          accountGeneration: _initialAccountGeneration,
          userId: _initialUserId,
        );
        _safeSetState(() {
          if (_disposed || !mounted) return;
          if (!_isCurrentAccountIntent()) return;
          _creationOutcome = outcome;
        });
      }
    } catch (e) {
      if (mounted &&
          outcome == null &&
          _isCurrentAccountIntent() &&
          (route == null || route.isCurrent)) {
        _safeSetState(() {
          if (_disposed || !mounted) return;
          if (!_isCurrentAccountIntent()) return;
          _errorBuilder = () => AiScheduleUiCopy.saveError(e);
        });
      }
    } finally {
      if (mounted) {
        _safeSetState(() {
          if (_disposed || !mounted) return;
          _saving = false;
        });
      }
    }

    if (outcome != null && mounted && _isCurrentAccountIntent()) {
      await _showCompletionDialog(outcome);
    }
  }

  Future<void> _showCompletionDialog(_CreationOutcome outcome) async {
    if (!mounted || !_isCurrentAccountIntent()) return;
    final route = _route ?? ModalRoute.of(context);
    final navigator = Navigator.of(context);
    if (route != null && !route.isCurrent) {
      return;
    }

    final dialogRoute = DialogRoute<void>(
      context: context,
      builder: (dialogCtx) => _AiScheduleCompletionDialog(
        isCalendar: outcome.isCalendar,
        title: outcome.title,
        startAt: outcome.startAt,
        reminderFailed: outcome.reminderFailed,
        reminderStatusBuilder: outcome.reminderStatusBuilder,
        onDone: () {
          if (ModalRoute.of(dialogCtx)?.isCurrent == true) {
            Navigator.of(dialogCtx).pop();
          }
        },
      ),
    );
    _completionDialogRoute = dialogRoute;
    try {
      await navigator.push(dialogRoute);
    } finally {
      if (identical(_completionDialogRoute, dialogRoute)) {
        _completionDialogRoute = null;
      }
    }

    if (!mounted || !_isCurrentAccountIntent()) return;
    if (route != null && route.isCurrent) {
      navigator.pop(true);
    }
  }

  Future<void> _openNewGoal() async {
    if (_loading || _saving) return;
    final route = _route ?? ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    if (!_isCurrentAccountIntent()) {
      _handleAccountInvalidated();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const BrandRouteSurface(child: GoalEditScreen()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final routeBackground = isDark ? cs.surface : cs.surfaceContainerLowest;
    final hasBrandSurface =
        DesktopEmbeddedHostScope.isHosted(context) ||
        context.findAncestorWidgetOfExactType<BrandRouteSurface>() != null ||
        context.findAncestorWidgetOfExactType<BrandBackground>() != null;
    final aiEnabled = context.watch<AiService>().enabled;
    final error = _errorBuilder?.call();
    final media = MediaQuery.of(context);
    final compactHeight = MediaQuery.sizeOf(context).height < 480;
    final textScaler = media.textScaler;
    final scaleRatio = textScaler.scale(14.0) / 14.0;
    final hasCardSkin = _hasCustomCardSkin(context);
    final cardBg = _aiScheduleCardBackground(context);
    final effectiveDraft = _draft == null ? null : _effectiveDraft(_draft!);

    return Scaffold(
      backgroundColor: hasBrandSurface ? Colors.transparent : routeBackground,
      appBar: AppBar(
        title: Text(AiScheduleUiCopy.screenTitle),
        titleTextStyle: appSecondaryRouteTitleTextStyle(context),
        backgroundColor: routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
      ),
      body: AppSecondaryControlTheme(
        child: SafeArea(
          top: false,
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              compactHeight ? 8 : 12,
              16,
              (compactHeight ? 20 : 24) + media.padding.bottom,
            ),
            children: [
              // Keep all sections inside one Column so ListView does not omit
              // newly revealed draft cards from onstage finders before scrolling.
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!aiEnabled) ...[
                    AppInfoBanner(
                      icon: Icons.offline_bolt_outlined,
                      color: cs.tertiary,
                      title: AiScheduleUiCopy.aiDisabledTitle,
                      message: AiScheduleUiCopy.aiDisabledMessage,
                    ),
                    SizedBox(height: compactHeight ? 8 : 12),
                  ],
                  _buildPromptAndConfigCard(
                    context,
                    cs: cs,
                    isDark: isDark,
                    cardBg: cardBg,
                    hasCardSkin: hasCardSkin,
                    compactHeight: compactHeight,
                    scaleRatio: scaleRatio,
                  ),
                  if (_loading) ...[
                    const SizedBox(height: 12),
                    _AiScheduleLoadingCard(
                      cardBg: cardBg,
                      hasCardSkin: hasCardSkin,
                    ),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    _AiScheduleErrorCard(
                      error: error,
                      cardBg: cardBg,
                      canRetry:
                          !_originRevoked &&
                          !_loading &&
                          !_saving &&
                          _draft == null &&
                          _inputCtrl.text.trim().isNotEmpty,
                      onRetry: _recognize,
                    ),
                  ],
                  if (_creationOutcome != null) ...[
                    const SizedBox(height: 12),
                    AppInfoBanner(
                      icon: _creationOutcome!.reminderFailed
                          ? Icons.notification_important_outlined
                          : Icons.check_circle_outline,
                      color: _creationOutcome!.reminderFailed
                          ? cs.tertiary
                          : cs.primary,
                      title: AiScheduleUiCopy.dialogTitle(
                        isCalendar: _creationOutcome!.isCalendar,
                        reminderFailed: _creationOutcome!.reminderFailed,
                      ),
                      message: AiScheduleUiCopy.createdItemSummary(
                        _creationOutcome!.isCalendar,
                        _creationOutcome!.title,
                      ),
                    ),
                    if (effectiveDraft != null) ...[
                      const SizedBox(height: 12),
                      _AiScheduleDraftCard(
                        draft: effectiveDraft,
                        rawDraft: _draft!,
                        readOnly: true,
                        includeMain: _includeMainDraft,
                        excludedSubtasks: _excludedSubtaskIndices,
                      ),
                    ],
                    const SizedBox(height: 12),
                    _buildOutcomeActions(context, scaleRatio: scaleRatio),
                  ] else if (effectiveDraft != null) ...[
                    const SizedBox(height: 12),
                    if (effectiveDraft.warning != null ||
                        effectiveDraft.warningKind != null) ...[
                      AppInfoBanner(
                        icon: Icons.warning_amber_outlined,
                        color: cs.tertiary,
                        title: AiScheduleUiCopy.warningTitle(effectiveDraft),
                        message: AiScheduleUiCopy.warningMessage(
                          effectiveDraft,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    AppInfoBanner(
                      icon: Icons.fact_check_outlined,
                      color: cs.primary,
                      title: AiScheduleUiCopy.draftTitle,
                      message: effectiveDraft.source == AiScheduleSource.ai
                          ? AiScheduleUiCopy.draftAiMessage
                          : AiScheduleUiCopy.draftFallbackMessage,
                    ),
                    const SizedBox(height: 12),
                    _AiScheduleDraftCard(
                      draft: effectiveDraft,
                      rawDraft: _draft!,
                      readOnly: _saving || _loading,
                      includeMain: _includeMainDraft,
                      excludedSubtasks: _excludedSubtaskIndices,
                      onToggleIncludeMain: () => setState(
                        () => _includeMainDraft = !_includeMainDraft,
                      ),
                      onToggleType: () => setState(() {
                        _draftTypeOverride = effectiveDraft.isCalendar
                            ? AiScheduleType.todo
                            : AiScheduleType.calendar;
                      }),
                      onToggleReminder: () => setState(() {
                        _draftReminderOverride =
                            !effectiveDraft.reminderEnabled;
                      }),
                      onEditDate: () => _editDraftDate(effectiveDraft),
                      onEditTime: () => _editDraftTime(effectiveDraft),
                      onCycleDuration: () =>
                          _cycleDraftDuration(effectiveDraft),
                      onToggleSubtask: (index) => setState(() {
                        if (_excludedSubtaskIndices.contains(index)) {
                          _excludedSubtaskIndices.remove(index);
                        } else {
                          _excludedSubtaskIndices.add(index);
                        }
                      }),
                    ),
                    const SizedBox(height: 12),
                    _buildApplyBar(
                      context,
                      effectiveDraft: effectiveDraft,
                      cardBg: cardBg,
                      hasCardSkin: hasCardSkin,
                    ),
                  ],
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const ValueKey('ai_schedule_new_goal_button'),
                    onPressed: (_loading || _saving) ? null : _openNewGoal,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _ensureAiScheduleContrast(
                        cs.primary,
                        _aiScheduleOpaqueBackdrop(context),
                      ),
                      side: BorderSide(
                        color: cs.outlineVariant.withValues(
                          alpha: isDark ? 0.34 : 0.45,
                        ),
                        width: 0.5,
                      ),
                      minimumSize: const Size.fromHeight(44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(Icons.flag_circle_outlined, size: 18),
                    label: Text(
                      AiScheduleUiCopy.isEn() ? 'New goal' : '新建目标',
                      style: const TextStyle(fontWeight: FontWeight.normal),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPromptAndConfigCard(
    BuildContext context, {
    required ColorScheme cs,
    required bool isDark,
    required Color cardBg,
    required bool hasCardSkin,
    required bool compactHeight,
    required double scaleRatio,
  }) {
    final surfaceStyle = appSurfaceStyleOf(context);
    final controlRadius =
        surfaceStyle?.smallTileRadius ?? DesignTokens.radiusControl;
    final titleColor = _ensureAiScheduleContrast(cs.onSurface, cardBg);
    final subtitleColor = _ensureAiScheduleContrast(
      appSecondaryDescriptionColor(context),
      cardBg,
    );
    final squircleBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.20 : 0.10),
      cardBg,
    );
    final squircleFg = _ensureAiScheduleContrast(cs.primary, squircleBg);
    final inputBg = isDark
        ? Color.alphaBlend(Colors.white.withValues(alpha: 0.05), cardBg)
        : Color.alphaBlend(
            cs.surfaceContainerHighest.withValues(alpha: 0.36),
            cardBg,
          );
    final hintColor = _ensureAiScheduleContrast(
      appSecondaryDescriptionColor(context),
      inputBg,
    );
    final inputHairline = isDark
        ? cs.outlineVariant.withValues(alpha: 0.28)
        : (Color.lerp(DesignTokens.defaultBorder, cs.outlineVariant, 0.35) ??
                  DesignTokens.defaultBorder)
              .withValues(alpha: 0.78);

    final filledStyle = _aiSchedulePrimaryButtonStyle(
      context,
      cardBg: cardBg,
      isLoading: _loading,
      compact: compactHeight,
    );
    final disabledBtnBg =
        Color.lerp(
          cs.surfaceContainerHighest,
          cs.primary,
          isDark ? 0.22 : 0.16,
        ) ??
        cs.surfaceContainerHighest;
    final loadingIndicatorColor = _ensureAiScheduleContrast(
      cs.primary,
      disabledBtnBg,
    );

    final anchorDisplayDate =
        _customAnchorDate ?? widget.initialDate ?? DateTime.now();

    return AppSurfaceCard(
      padding: EdgeInsets.symmetric(
        horizontal: 16,
        vertical: compactHeight ? 10 : 16,
      ),
      elevation: 0,
      boxShadow: const [],
      border: hasCardSkin ? null : _aiScheduleCardBorder(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stackHeader =
              constraints.maxWidth < 250 ||
              (!compactHeight && scaleRatio >= 1.45);

          final squircle = Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: squircleBg,
              borderRadius: BorderRadius.circular(controlRadius),
              border: Border.all(
                color: cs.primary.withValues(alpha: isDark ? 0.30 : 0.18),
                width: 0.5,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.auto_awesome_outlined,
              size: 17,
              color: squircleFg,
            ),
          );

          final titleWidget = Text(
            AiScheduleUiCopy.inputTitle,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.normal,
              color: titleColor,
              height: 1.28,
            ),
          );

          final subtitleWidget = Text(
            AiScheduleUiCopy.inputSubtitle,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.normal,
              color: subtitleColor,
              height: compactHeight ? 1.28 : 1.38,
            ),
          );

          final quickPresets = Wrap(
            spacing: compactHeight ? 5 : 6,
            runSpacing: compactHeight ? 5 : 6,
            children: [
              for (final kind in _QuickPresetKind.values)
                _buildHairlineChoicePill(
                  context,
                  cardBg: cardBg,
                  label: _presetLabel(kind),
                  selected: _selectedPreset == kind,
                  compact: compactHeight,
                  icon: switch (kind) {
                    _QuickPresetKind.morning => Icons.wb_sunny_outlined,
                    _QuickPresetKind.noon => Icons.light_mode_outlined,
                    _QuickPresetKind.evening => Icons.nights_stay_outlined,
                    _QuickPresetKind.focus =>
                      Icons.center_focus_strong_outlined,
                    _QuickPresetKind.study => Icons.menu_book_outlined,
                    _QuickPresetKind.work => Icons.work_outline,
                  },
                  onTap: (_loading || _saving)
                      ? null
                      : () => _toggleQuickPreset(kind),
                ),
            ],
          );

          final divider = Divider(
            height: 0.5,
            thickness: 0.5,
            color: cs.outlineVariant.withValues(alpha: isDark ? 0.24 : 0.34),
          );

          final configOptions = Wrap(
            spacing: compactHeight ? 5 : 6,
            runSpacing: compactHeight ? 5 : 6,
            children: [
              _buildHairlineChoicePill(
                context,
                cardBg: cardBg,
                label: I18n.tr('picker.action.today'),
                selected: _anchorChoice == _ScheduleAnchorChoice.today,
                compact: compactHeight,
                icon: Icons.today_outlined,
                onTap: (_loading || _saving)
                    ? null
                    : () => setState(
                        () => _anchorChoice = _ScheduleAnchorChoice.today,
                      ),
              ),
              _buildHairlineChoicePill(
                context,
                cardBg: cardBg,
                label: I18n.tr('preferences.daily_reminder.scope.tomorrow'),
                selected: _anchorChoice == _ScheduleAnchorChoice.tomorrow,
                compact: compactHeight,
                icon: Icons.event_outlined,
                onTap: (_loading || _saving)
                    ? null
                    : () => setState(
                        () => _anchorChoice = _ScheduleAnchorChoice.tomorrow,
                      ),
              ),
              _buildHairlineChoicePill(
                context,
                cardBg: cardBg,
                label: _anchorChoice == _ScheduleAnchorChoice.custom
                    ? AppDateFormat.date(context, anchorDisplayDate)
                    : I18n.tr('picker.date.title'),
                selected: _anchorChoice == _ScheduleAnchorChoice.custom,
                compact: compactHeight,
                icon: Icons.calendar_month_outlined,
                onTap: (_loading || _saving) ? null : _selectCustomAnchorDate,
              ),
              _buildHairlineChoicePill(
                context,
                cardBg: cardBg,
                label: I18n.tr('countdown.category.default'),
                selected: _modeChoice == _ScheduleModeChoice.auto,
                compact: compactHeight,
                onTap: (_loading || _saving)
                    ? null
                    : () => setState(
                        () => _modeChoice = _ScheduleModeChoice.auto,
                      ),
              ),
              _buildHairlineChoicePill(
                context,
                cardBg: cardBg,
                label: AiScheduleUiCopy.calendarType,
                selected: _modeChoice == _ScheduleModeChoice.calendar,
                compact: compactHeight,
                icon: Icons.event_available_outlined,
                onTap: (_loading || _saving)
                    ? null
                    : () => setState(
                        () => _modeChoice = _ScheduleModeChoice.calendar,
                      ),
              ),
              _buildHairlineChoicePill(
                context,
                cardBg: cardBg,
                label: AiScheduleUiCopy.todoType,
                selected: _modeChoice == _ScheduleModeChoice.todo,
                compact: compactHeight,
                icon: Icons.checklist_rounded,
                onTap: (_loading || _saving)
                    ? null
                    : () => setState(
                        () => _modeChoice = _ScheduleModeChoice.todo,
                      ),
              ),
              _buildHairlineChoicePill(
                context,
                cardBg: cardBg,
                label: switch (_reminderPreference) {
                  true =>
                    '${AiScheduleUiCopy.reminderLabel}: ${I18n.tr('reminder.kind.push')}',
                  false =>
                    '${AiScheduleUiCopy.reminderLabel}: ${I18n.tr('reminder.kind.off')}',
                  null => AiScheduleUiCopy.reminderLabel,
                },
                selected: _reminderPreference == true,
                compact: compactHeight,
                icon: _reminderPreference == false
                    ? Icons.notifications_off_outlined
                    : Icons.notifications_active_outlined,
                onTap: (_loading || _saving)
                    ? null
                    : () => setState(() {
                        _reminderPreference = switch (_reminderPreference) {
                          null => true,
                          true => false,
                          false => null,
                        };
                      }),
              ),
            ],
          );

          final recognizeButton = Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: (_loading || _saving) ? null : _recognize,
                  style: filledStyle,
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (_loading)
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: loadingIndicatorColor,
                          ),
                        )
                      else
                        const Icon(Icons.manage_search_outlined, size: 18),
                      Text(
                        _loading
                            ? AiScheduleUiCopy.recognizing
                            : AiScheduleUiCopy.recognize,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.normal),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (stackHeader) ...[
                squircle,
                const SizedBox(height: 8),
                titleWidget,
                const SizedBox(height: 3),
                subtitleWidget,
              ] else ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    squircle,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          titleWidget,
                          const SizedBox(height: 2),
                          subtitleWidget,
                        ],
                      ),
                    ),
                  ],
                ),
              ],
              SizedBox(height: compactHeight ? 8 : 12),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _inputCtrl,
                builder: (context, value, _) {
                  final showClear =
                      value.text.isNotEmpty && !_loading && !_saving;
                  return TextField(
                    controller: _inputCtrl,
                    focusNode: _inputFocusNode,
                    autofocus:
                        !_loading && _draft == null && _creationOutcome == null,
                    minLines: compactHeight ? 1 : 3,
                    maxLines: compactHeight ? 2 : 5,
                    scrollPadding: compactHeight
                        ? const EdgeInsets.all(8)
                        : const EdgeInsets.all(20),
                    textInputAction: TextInputAction.newline,
                    style: TextStyle(
                      fontSize: compactHeight ? 13.5 : 14.5,
                      fontWeight: FontWeight.normal,
                      color: titleColor,
                      height: compactHeight ? 1.35 : 1.45,
                    ),
                    decoration: InputDecoration(
                      hintText: AiScheduleUiCopy.inputHint,
                      hintStyle: TextStyle(
                        fontSize: compactHeight ? 13.5 : 14,
                        fontWeight: FontWeight.normal,
                        color: hintColor,
                      ),
                      filled: true,
                      fillColor: inputBg,
                      contentPadding: compactHeight
                          ? const EdgeInsets.fromLTRB(12, 8, 12, 8)
                          : const EdgeInsets.fromLTRB(14, 12, 12, 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(controlRadius),
                        borderSide: BorderSide(
                          color: inputHairline,
                          width: 0.5,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(controlRadius),
                        borderSide: BorderSide(
                          color: inputHairline,
                          width: 0.5,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(controlRadius),
                        borderSide: BorderSide(color: cs.primary, width: 0.6),
                      ),
                      suffixIcon: showClear
                          ? IconButton(
                              tooltip: I18n.tr('action.clear'),
                              icon: Icon(
                                Icons.close_rounded,
                                size: 17,
                                color: hintColor,
                              ),
                              onPressed: () {
                                setState(() {
                                  _inputCtrl.clear();
                                  _selectedPreset = null;
                                  _lastPresetSnippet = null;
                                });
                              },
                            )
                          : null,
                    ),
                  );
                },
              ),
              if (compactHeight) ...[
                // Keep the primary recognition action directly beneath the
                // input in short landscape so both remain inside the viewport.
                const SizedBox(height: 8),
                recognizeButton,
                const SizedBox(height: 8),
                divider,
                const SizedBox(height: 8),
                quickPresets,
                const SizedBox(height: 6),
                configOptions,
              ] else ...[
                const SizedBox(height: 10),
                quickPresets,
                const SizedBox(height: 10),
                divider,
                const SizedBox(height: 10),
                configOptions,
                const SizedBox(height: 12),
                recognizeButton,
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildApplyBar(
    BuildContext context, {
    required AiScheduleDraft effectiveDraft,
    required Color cardBg,
    required bool hasCardSkin,
  }) {
    final cs = Theme.of(context).colorScheme;
    final buttonStyle = _aiSchedulePrimaryButtonStyle(
      context,
      cardBg: cardBg,
      isLoading: _saving,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disabledBg =
        Color.lerp(
          cs.surfaceContainerHighest,
          cs.primary,
          isDark ? 0.22 : 0.16,
        ) ??
        cs.surfaceContainerHighest;
    final savingIndicatorColor = _ensureAiScheduleContrast(
      cs.primary,
      disabledBg,
    );
    final canApply = !_saving && _includeMainDraft;
    final selectedCount =
        (_includeMainDraft ? 1 : 0) + effectiveDraft.subtasks.length;
    final summaryText = _includeMainDraft
        ? '${effectiveDraft.isCalendar ? AiScheduleUiCopy.calendarType : AiScheduleUiCopy.todoType} · ${TodayUiCopy.itemCount(selectedCount)}'
        : AiScheduleUiCopy.confirmCardTitle;
    final mutedFg = _ensureAiScheduleContrast(
      appSecondaryDescriptionColor(context),
      cardBg,
    );

    return AppSurfaceCard(
      padding: const EdgeInsets.all(14),
      elevation: 0,
      boxShadow: const [],
      border: hasCardSkin ? null : _aiScheduleCardBorder(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  summaryText,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: mutedFg,
                    fontWeight: FontWeight.normal,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: canApply ? _create : null,
            style: buttonStyle,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                if (_saving)
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: savingIndicatorColor,
                    ),
                  )
                else
                  const Icon(Icons.check_circle_outline, size: 18),
                Text(
                  _saving ? AiScheduleUiCopy.saving : AiScheduleUiCopy.create,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.normal),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOutcomeActions(
    BuildContext context, {
    required double scaleRatio,
  }) {
    final cs = Theme.of(context).colorScheme;
    final backdrop = _aiScheduleOpaqueBackdrop(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final detailsFg = _ensureAiScheduleContrast(cs.onSurface, backdrop);
    final buttonStyle = _aiSchedulePrimaryButtonStyle(
      context,
      cardBg: backdrop,
      isLoading: false,
    );

    final detailsBtn = OutlinedButton(
      onPressed: () => _showCompletionDialog(_creationOutcome!),
      style: OutlinedButton.styleFrom(
        foregroundColor: detailsFg,
        side: BorderSide(
          color: cs.outlineVariant.withValues(alpha: isDark ? 0.34 : 0.45),
          width: 0.5,
        ),
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
      child: Text(
        AiScheduleUiCopy.viewDetails,
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.normal),
      ),
    );

    final doneBtn = FilledButton(
      onPressed: () {
        final r = _route ?? ModalRoute.of(context);
        if (r != null && r.isCurrent) {
          Navigator.of(context).pop(true);
        }
      },
      style: buttonStyle,
      child: Text(
        AiScheduleUiCopy.done,
        textAlign: TextAlign.center,
        style: const TextStyle(fontWeight: FontWeight.normal),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (scaleRatio >= 1.45 || constraints.maxWidth < 330) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [detailsBtn, const SizedBox(height: 10), doneBtn],
          );
        }
        return Row(
          children: [
            Expanded(child: detailsBtn),
            const SizedBox(width: 12),
            Expanded(child: doneBtn),
          ],
        );
      },
    );
  }
}

CalendarEvent _toCalendarEvent(AiScheduleDraft draft) {
  final id = 'ai_${DateTime.now().microsecondsSinceEpoch}';
  return CalendarEvent(
    id: id,
    sourceId: id,
    title: draft.title,
    date: draft.startAt,
    time: draft.allDay ? null : TimeOfDay.fromDateTime(draft.startAt),
    endDate: draft.endAt,
    type: CalendarEventType.event,
    color: DesignTokens.defaultPrimary,
    subtitle: AiScheduleUiCopy.calendarSubtitle(draft.allDay),
    note: draft.notes,
  );
}

bool _hasCustomCardSkin(BuildContext context) {
  try {
    final activeSkin = context.select<ThemeProvider?, CardSkinReward?>(
      (provider) => provider?.activeCardSkin,
    );
    return activeSkin != null &&
        activeSkin.id != ThemeProvider.defaultCardSkinId;
  } catch (_) {
    return false;
  }
}

Color _aiScheduleOpaqueBackdrop(BuildContext context) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  return Color.alphaBlend(
    theme.scaffoldBackgroundColor,
    isDark ? const Color(0xFF121212) : Colors.white,
  );
}

Color _aiScheduleCardBackground(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  final surfaceStyle = appSurfaceStyleOf(context);
  final effectiveFill = surfaceStyle?.cardFillColor ?? cs.surface;
  final backdrop =
      !isDark &&
          surfaceStyle?.cardFillColor != null &&
          surfaceStyle!.cardFillColor!.a < 1.0
      ? const Color(0xFFCCDFF5)
      : _aiScheduleOpaqueBackdrop(context);
  return Color.alphaBlend(effectiveFill, backdrop);
}

Border _aiScheduleCardBorder(BuildContext context, {bool highlighted = false}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  if (highlighted) {
    return Border.all(color: cs.primary, width: 0.6);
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

Color _ensureAiScheduleContrast(
  Color preferred,
  Color bg, {
  double minContrast = 4.85,
}) {
  final effectivePreferred = Color.alphaBlend(preferred, bg);
  var currentRatio = appContrastRatio(bg, effectivePreferred);
  if (currentRatio >= minContrast) {
    return appReadableForeground(bg, preferred);
  }

  final bgLum = bg.computeLuminance();
  var hsl = HSLColor.fromColor(effectivePreferred);
  var result = effectivePreferred;
  final shouldLighten = bgLum < 0.5;
  for (var i = 0; i < 36 && currentRatio < minContrast; i++) {
    final nextL = shouldLighten
        ? (hsl.lightness + 0.02).clamp(0.0, 1.0)
        : (hsl.lightness - 0.02).clamp(0.0, 1.0);
    if ((nextL - hsl.lightness).abs() < 0.001 ||
        nextL <= 0.02 ||
        nextL >= 0.98) {
      break;
    }
    hsl = hsl.withLightness(nextL);
    result = hsl.toColor();
    currentRatio = appContrastRatio(bg, result);
  }
  return appReadableForeground(bg, result);
}

ButtonStyle _aiSchedulePrimaryButtonStyle(
  BuildContext context, {
  required Color cardBg,
  required bool isLoading,
  bool compact = false,
}) {
  final base = appSecondaryFilledButtonStyle(context);
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  final disabledBg =
      Color.lerp(
        cs.surfaceContainerHighest,
        cs.primary,
        isDark ? 0.22 : 0.16,
      ) ??
      cs.surfaceContainerHighest;
  final effectiveDisabledBg = Color.alphaBlend(disabledBg, cardBg);
  final disabledFg = _ensureAiScheduleContrast(
    isLoading ? cs.primary : cs.onSurfaceVariant,
    effectiveDisabledBg,
  );
  return base.copyWith(
    minimumSize: WidgetStatePropertyAll(Size.fromHeight(compact ? 40 : 46)),
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 14, vertical: compact ? 8 : 10),
    ),
    backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
      if (states.contains(WidgetState.disabled)) {
        return effectiveDisabledBg;
      }
      return base.backgroundColor?.resolve(states);
    }),
    foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
      if (states.contains(WidgetState.disabled)) {
        return disabledFg;
      }
      return base.foregroundColor?.resolve(states);
    }),
  );
}

Widget _buildHairlineChoicePill(
  BuildContext context, {
  required Color cardBg,
  required String label,
  required bool selected,
  bool compact = false,
  IconData? icon,
  VoidCallback? onTap,
}) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final isDark = theme.brightness == Brightness.dark;
  final fillBg = selected
      ? Color.alphaBlend(
          cs.primary.withValues(alpha: isDark ? 0.24 : 0.13),
          cardBg,
        )
      : cardBg;
  final fgColor = _ensureAiScheduleContrast(
    selected ? cs.primary : cs.onSurfaceVariant,
    fillBg,
  );
  final borderColor = selected
      ? cs.primary.withValues(alpha: isDark ? 0.44 : 0.34)
      : cs.outlineVariant.withValues(alpha: isDark ? 0.26 : 0.36);

  return ChoiceChip(
    selected: selected,
    showCheckmark: false,
    elevation: 0,
    pressElevation: 0,
    surfaceTintColor: Colors.transparent,
    onSelected: onTap == null ? null : (_) => onTap(),
    backgroundColor: fillBg,
    selectedColor: fillBg,
    disabledColor: fillBg,
    side: BorderSide(color: borderColor, width: 0.5),
    shape: const StadiumBorder(),
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 9 : 10,
      vertical: compact ? 3.5 : 5,
    ),
    labelPadding: EdgeInsets.zero,
    visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    label: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: fgColor),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: fgColor,
              fontWeight: FontWeight.normal,
              height: 1.2,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    ),
  );
}

class _AiScheduleLoadingCard extends StatelessWidget {
  final Color cardBg;
  final bool hasCardSkin;

  const _AiScheduleLoadingCard({
    required this.cardBg,
    required this.hasCardSkin,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accentFg = _ensureAiScheduleContrast(cs.primary, cardBg);
    final mutedFg = _ensureAiScheduleContrast(
      appSecondaryDescriptionColor(context),
      cardBg,
    );
    final squircleBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.18 : 0.10),
      cardBg,
    );
    final squircleFg = _ensureAiScheduleContrast(cs.primary, squircleBg);

    return AppSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      elevation: 0,
      boxShadow: const [],
      border: hasCardSkin ? null : _aiScheduleCardBorder(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: squircleBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: cs.primary.withValues(alpha: isDark ? 0.28 : 0.18),
                    width: 0.5,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.auto_awesome_outlined,
                  size: 15,
                  color: squircleFg,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  AiScheduleUiCopy.inputHint,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: mutedFg,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 3,
              color: accentFg,
              backgroundColor: cs.primary.withValues(
                alpha: isDark ? 0.20 : 0.12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AiScheduleErrorCard extends StatelessWidget {
  final String error;
  final Color cardBg;
  final bool canRetry;
  final VoidCallback onRetry;

  const _AiScheduleErrorCard({
    required this.error,
    required this.cardBg,
    required this.canRetry,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final tint = cs.error.withValues(alpha: isDark ? 0.16 : 0.08);
    final effectiveBg = Color.alphaBlend(tint, cardBg);
    final iconBg = Color.alphaBlend(
      cs.error.withValues(alpha: isDark ? 0.22 : 0.14),
      effectiveBg,
    );
    final iconFg = _ensureAiScheduleContrast(cs.error, iconBg);
    final titleFg = _ensureAiScheduleContrast(cs.error, effectiveBg);
    final bodyFg = _ensureAiScheduleContrast(cs.onSurface, effectiveBg);
    final iconRadius =
        appSurfaceStyleOf(context)?.smallTileRadius ??
        DesignTokens.radiusControl;

    return AppSurfaceCard(
      padding: const EdgeInsets.all(14),
      elevation: 0,
      boxShadow: const [],
      color: tint,
      border: Border.all(
        color: cs.error.withValues(alpha: isDark ? 0.34 : 0.22),
        width: 0.5,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: cs.error.withValues(alpha: isDark ? 0.22 : 0.14),
              borderRadius: BorderRadius.circular(iconRadius),
              border: Border.all(
                color: cs.error.withValues(alpha: isDark ? 0.32 : 0.20),
                width: 0.5,
              ),
            ),
            child: Icon(Icons.error_outline, size: 18, color: iconFg),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AiScheduleUiCopy.errorTitle,
                  style: TextStyle(
                    fontSize: 14.5,
                    color: titleFg,
                    fontWeight: FontWeight.normal,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  error,
                  style: TextStyle(
                    fontSize: 13,
                    color: bodyFg,
                    fontWeight: FontWeight.normal,
                    height: 1.45,
                  ),
                ),
                if (canRetry) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: onRetry,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: titleFg,
                      side: BorderSide(
                        color: cs.error.withValues(alpha: isDark ? 0.36 : 0.28),
                        width: 0.5,
                      ),
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 15),
                    label: Text(
                      I18n.tr('action.retry'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AiScheduleDraftCard extends StatelessWidget {
  final AiScheduleDraft draft;
  final AiScheduleDraft rawDraft;
  final bool readOnly;
  final bool includeMain;
  final Set<int> excludedSubtasks;
  final VoidCallback? onToggleIncludeMain;
  final VoidCallback? onToggleType;
  final VoidCallback? onToggleReminder;
  final VoidCallback? onEditDate;
  final VoidCallback? onEditTime;
  final VoidCallback? onCycleDuration;
  final ValueChanged<int>? onToggleSubtask;

  const _AiScheduleDraftCard({
    required this.draft,
    required this.rawDraft,
    required this.readOnly,
    required this.includeMain,
    required this.excludedSubtasks,
    this.onToggleIncludeMain,
    this.onToggleType,
    this.onToggleReminder,
    this.onEditDate,
    this.onEditTime,
    this.onCycleDuration,
    this.onToggleSubtask,
  });

  String _formatTimeRange(BuildContext context, AiScheduleDraft item) {
    if (item.allDay) {
      return '${AppDateFormat.date(context, item.startAt)} · ${CalendarEventSheetUiCopy.allDay}';
    }
    final datePart = AppDateFormat.date(context, item.startAt);
    final startPart = I18nDateFormat.time(item.startAt);
    final endAt = item.endAt;
    if (item.isCalendar && endAt != null) {
      final sameDay =
          endAt.year == item.startAt.year &&
          endAt.month == item.startAt.month &&
          endAt.day == item.startAt.day;
      final endPart = sameDay
          ? I18nDateFormat.time(endAt)
          : AppDateFormat.fullDateTime(context, endAt);
      return '$datePart · $startPart – $endPart';
    }
    return AppDateFormat.fullDateTime(context, item.startAt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final hasCardSkin = _hasCustomCardSkin(context);
    final cardBg = _aiScheduleCardBackground(context);
    final semanticAccent = draft.isCalendar
        ? cs.primary
        : (isDark
              ? DesignTokens.todoCompletedDark
              : DesignTokens.defaultSuccess);
    final titleColor = _ensureAiScheduleContrast(cs.onSurface, cardBg);
    final mutedColor = _ensureAiScheduleContrast(
      appSecondaryDescriptionColor(context),
      cardBg,
    );
    final accentTextColor = _ensureAiScheduleContrast(semanticAccent, cardBg);
    final accentPillBg = Color.alphaBlend(
      semanticAccent.withValues(alpha: isDark ? 0.20 : 0.11),
      cardBg,
    );
    final accentPillFg = _ensureAiScheduleContrast(
      semanticAccent,
      accentPillBg,
    );
    final reminderBg = Color.alphaBlend(
      (draft.reminderEnabled ? cs.primary : cs.surfaceContainerHighest)
          .withValues(alpha: isDark ? 0.20 : 0.12),
      cardBg,
    );
    final reminderFg = _ensureAiScheduleContrast(
      draft.reminderEnabled ? cs.primary : cs.onSurfaceVariant,
      reminderBg,
    );
    final durationMinutes =
        draft.isCalendar && !draft.allDay && draft.endAt != null
        ? draft.endAt!.difference(draft.startAt).inMinutes
        : 0;
    final durationLabel = durationMinutes > 0
        ? RecommendedGoalsUiCopy.duration(durationMinutes * 60)
        : null;
    final durationBg = Color.alphaBlend(
      cs.primary.withValues(alpha: isDark ? 0.16 : 0.08),
      cardBg,
    );
    final durationFg = _ensureAiScheduleContrast(cs.primary, durationBg);

    final textScaler = MediaQuery.textScalerOf(context);
    final scaleRatio = textScaler.scale(14.0) / 14.0;
    final dividerColor = cs.outlineVariant.withValues(
      alpha: isDark ? 0.24 : 0.34,
    );

    return AppSurfaceCard(
      padding: EdgeInsets.zero,
      elevation: 0,
      boxShadow: const [],
      border: hasCardSkin ? null : _aiScheduleCardBorder(context),
      child: Stack(
        children: [
          Positioned(
            left: 6,
            top: 14,
            bottom: 14,
            width: 3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: includeMain
                    ? semanticAccent
                    : cs.outlineVariant.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stackHeader =
                    scaleRatio >= 1.45 || constraints.maxWidth < 250;

                final squircle = Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: accentPillBg,
                    borderRadius: BorderRadius.circular(
                      surfaceStyle?.smallTileRadius ?? 9,
                    ),
                    border: Border.all(
                      color: semanticAccent.withValues(
                        alpha: isDark ? 0.30 : 0.20,
                      ),
                      width: 0.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    draft.isCalendar
                        ? Icons.event_available_outlined
                        : Icons.check_circle_outline,
                    size: 16,
                    color: accentPillFg,
                  ),
                );

                final confirmTitle = Text(
                  AiScheduleUiCopy.confirmCardTitle,
                  style: TextStyle(
                    fontSize: 15.5,
                    color: titleColor,
                    fontWeight: FontWeight.normal,
                    height: 1.28,
                  ),
                );

                final includeToggle = readOnly
                    ? null
                    : _DraftCheckToggle(
                        checked: includeMain,
                        accent: semanticAccent,
                        cardBg: cardBg,
                        onTap: onToggleIncludeMain,
                      );

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (stackHeader) ...[
                      Row(children: [squircle, const Spacer(), ?includeToggle]),
                      const SizedBox(height: 8),
                      confirmTitle,
                    ] else ...[
                      Row(
                        children: [
                          squircle,
                          const SizedBox(width: 10),
                          Expanded(child: confirmTitle),
                          if (includeToggle != null) ...[
                            const SizedBox(width: 8),
                            includeToggle,
                          ],
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _TimelineBadge(
                          bg: accentPillBg,
                          fg: accentPillFg,
                          borderColor: semanticAccent.withValues(
                            alpha: isDark ? 0.32 : 0.22,
                          ),
                          icon: draft.isCalendar
                              ? Icons.event_available_outlined
                              : Icons.check_circle_outline,
                          label: draft.isCalendar
                              ? AiScheduleUiCopy.calendarType
                              : AiScheduleUiCopy.todoType,
                          onTap: readOnly ? null : onToggleType,
                        ),
                        if (durationLabel != null)
                          _TimelineBadge(
                            bg: durationBg,
                            fg: durationFg,
                            borderColor: cs.primary.withValues(
                              alpha: isDark ? 0.28 : 0.18,
                            ),
                            icon: Icons.timelapse_outlined,
                            label: durationLabel,
                            onTap: readOnly ? null : onCycleDuration,
                          ),
                        _TimelineBadge(
                          bg: reminderBg,
                          fg: reminderFg,
                          borderColor:
                              (draft.reminderEnabled
                                      ? cs.primary
                                      : cs.outlineVariant)
                                  .withValues(alpha: isDark ? 0.30 : 0.22),
                          icon: draft.reminderEnabled
                              ? Icons.notifications_active_outlined
                              : Icons.notifications_off_outlined,
                          label: draft.reminderEnabled
                              ? AiScheduleUiCopy.reminderEnabled
                              : AiScheduleUiCopy.reminderDisabled,
                          onTap: readOnly ? null : onToggleReminder,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      draft.title,
                      style: TextStyle(
                        fontSize: 15.5,
                        color: includeMain ? titleColor : mutedColor,
                        decoration: includeMain
                            ? null
                            : TextDecoration.lineThrough,
                        fontWeight: FontWeight.normal,
                        height: 1.38,
                      ),
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: readOnly ? null : onEditTime,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                Icons.schedule,
                                size: 15,
                                color: accentTextColor,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _formatTimeRange(context, draft),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: mutedColor,
                                  fontWeight: FontWeight.normal,
                                  height: 1.4,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!readOnly) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _TimelineBadge(
                            bg: cardBg,
                            fg: mutedColor,
                            borderColor: dividerColor,
                            icon: Icons.calendar_today_outlined,
                            label: I18n.tr('calendar.picker.start_date'),
                            onTap: onEditDate,
                          ),
                          _TimelineBadge(
                            bg: cardBg,
                            fg: mutedColor,
                            borderColor: dividerColor,
                            icon: Icons.access_time_outlined,
                            label: I18n.tr('calendar.picker.start_time'),
                            onTap: onEditTime,
                          ),
                        ],
                      ),
                    ],
                    if (draft.notes.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Divider(height: 0.5, thickness: 0.5, color: dividerColor),
                      const SizedBox(height: 10),
                      Text(
                        draft.notes,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: mutedColor,
                          fontWeight: FontWeight.normal,
                          height: 1.45,
                        ),
                      ),
                    ],
                    if (rawDraft.subtasks.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Divider(height: 0.5, thickness: 0.5, color: dividerColor),
                      const SizedBox(height: 10),
                      Text(
                        AiScheduleUiCopy.subtasksLabel,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: mutedColor,
                          fontWeight: FontWeight.normal,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (var i = 0; i < rawDraft.subtasks.length; i++)
                        _SubtaskToggleRow(
                          title: rawDraft.subtasks[i],
                          included: !excludedSubtasks.contains(i),
                          readOnly: readOnly,
                          accent: semanticAccent,
                          cardBg: cardBg,
                          titleColor: titleColor,
                          mutedColor: mutedColor,
                          onToggle: readOnly
                              ? null
                              : () => onToggleSubtask?.call(i),
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineBadge extends StatelessWidget {
  final Color bg;
  final Color fg;
  final Color borderColor;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _TimelineBadge({
    required this.bg,
    required this.fg,
    required this.borderColor,
    required this.icon,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final decoration = BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: borderColor, width: 0.5),
    );
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: fg,
                fontWeight: FontWeight.normal,
                height: 1.2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) {
      return DecoratedBox(decoration: decoration, child: content);
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Ink(decoration: decoration, child: content),
      ),
    );
  }
}

class _DraftCheckToggle extends StatelessWidget {
  final bool checked;
  final Color accent;
  final Color cardBg;
  final VoidCallback? onTap;

  const _DraftCheckToggle({
    required this.checked,
    required this.accent,
    required this.cardBg,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final checkFg = appReadableForeground(accent, Colors.white);
    final borderColor = checked
        ? accent
        : cs.outlineVariant.withValues(alpha: 0.72);
    return Semantics(
      button: true,
      toggled: checked,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: checked ? accent : cardBg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: borderColor, width: 0.55),
            ),
            alignment: Alignment.center,
            child: checked
                ? Icon(Icons.check_rounded, size: 14, color: checkFg)
                : null,
          ),
        ),
      ),
    );
  }
}

class _SubtaskToggleRow extends StatelessWidget {
  final String title;
  final bool included;
  final bool readOnly;
  final Color accent;
  final Color cardBg;
  final Color titleColor;
  final Color mutedColor;
  final VoidCallback? onToggle;

  const _SubtaskToggleRow({
    required this.title,
    required this.included,
    required this.readOnly,
    required this.accent,
    required this.cardBg,
    required this.titleColor,
    required this.mutedColor,
    this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final checkFg = appReadableForeground(accent, Colors.white);
    final borderColor = included
        ? accent
        : cs.outlineVariant.withValues(alpha: 0.72);

    return InkWell(
      onTap: readOnly ? null : onToggle,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 18,
              height: 18,
              margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(
                color: included ? accent : cardBg,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: borderColor, width: 0.55),
              ),
              alignment: Alignment.center,
              child: included
                  ? Icon(Icons.check_rounded, size: 13, color: checkFg)
                  : null,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  color: included ? titleColor : mutedColor,
                  decoration: included ? null : TextDecoration.lineThrough,
                  fontWeight: FontWeight.normal,
                  height: 1.38,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiScheduleCompletionDialog extends StatefulWidget {
  final bool isCalendar;
  final String title;
  final DateTime startAt;
  final bool reminderFailed;
  final String Function([AppLocale? locale])? reminderStatusBuilder;
  final VoidCallback onDone;

  const _AiScheduleCompletionDialog({
    required this.isCalendar,
    required this.title,
    required this.startAt,
    required this.reminderFailed,
    this.reminderStatusBuilder,
    required this.onDone,
  });

  @override
  State<_AiScheduleCompletionDialog> createState() =>
      _AiScheduleCompletionDialogState();
}

class _AiScheduleCompletionDialogState
    extends State<_AiScheduleCompletionDialog> {
  @override
  void initState() {
    super.initState();
    I18n.localeListenable.addListener(_onLocaleChanged);
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_onLocaleChanged);
    super.dispose();
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  String? _syncStatus() {
    try {
      return context.read<CloudSyncProvider>().localSaveSyncMessage(
        localSavedText: AiScheduleUiCopy.localSavedItem(widget.isCalendar),
      );
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reminderStatus = widget.reminderStatusBuilder?.call(I18n.current);
    final syncStatus = _syncStatus();
    return AppDialog(
      icon: Icon(
        widget.reminderFailed
            ? Icons.notification_important_outlined
            : widget.isCalendar
            ? Icons.event_available_outlined
            : Icons.check_circle_outline,
      ),
      title: Text(
        AiScheduleUiCopy.dialogTitle(
          isCalendar: widget.isCalendar,
          reminderFailed: widget.reminderFailed,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AiScheduleUiCopy.createdItemSummary(
              widget.isCalendar,
              widget.title,
            ),
            style: const TextStyle(height: 1.45),
          ),
          const SizedBox(height: 6),
          Text(
            AiScheduleUiCopy.startSummary(
              widget.isCalendar,
              AppDateFormat.fullDateTime(context, widget.startAt),
            ),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          if (reminderStatus != null) ...[
            const SizedBox(height: 8),
            Text(
              reminderStatus,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: widget.reminderFailed ? cs.error : cs.onSurfaceVariant,
              ),
            ),
          ],
          if (syncStatus != null) ...[
            const SizedBox(height: 8),
            Text(
              syncStatus,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ],
      ),
      actions: [
        FilledButton(
          onPressed: widget.onDone,
          child: Text(AiScheduleUiCopy.done),
        ),
      ],
    );
  }
}
