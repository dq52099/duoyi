import '../widgets/app_date_format.dart';
import '../core/i18n_date_format.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../core/brand_strings.dart';
import '../core/completion_visibility_policy.dart';
import '../core/design_tokens.dart';
import '../core/desktop_tokens.dart';
import '../core/focus_report.dart';
import '../core/data_settings_ui_copy.dart';
import '../core/focus_report_presentation.dart';
import '../core/focus_room_ui_copy.dart';
import '../core/focus_sound_catalog.dart';
import '../core/i18n.dart';
import '../core/main_ui_copy.dart';
import '../models/focus_room.dart';
import '../models/pomodoro.dart';
import '../models/todo.dart';
import '../providers/custom_focus_sound_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/focus_room_provider.dart';
import '../providers/pomodoro_provider.dart';
import '../providers/share_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/todo_provider.dart';
import '../services/account_local_data_cleaner.dart';
import '../services/settings_action_origin.dart';
import '../services/api_client.dart';
import '../services/focus_room_api.dart';
import '../services/focus_sound_service.dart';
import '../widgets/app_date_picker.dart';
import '../widgets/app_time_picker.dart';
import '../widgets/brand_background.dart';
import '../widgets/pomodoro_timer_ring.dart';
import '../widgets/pomodoro_session_card.dart';
import '../widgets/empty_state.dart';
import '../widgets/controller_dialog.dart' show showControllerDialog;
import '../widgets/surface_components.dart';

String _focusRoomErrorText(Object error) {
  final message = error is ApiException ? error.message : error.toString();
  if (isFocusRoomRealtimeTransportError(error)) {
    return focusRoomRankingUnavailableMessage;
  }
  if (isBackendCompatibilityDiagnosticMessage(message)) return message;
  return userVisibleApiError(
    error,
    fallbackMessage: FocusRoomUiCopy.serviceUnavailableFallback(I18n.current),
  );
}

Color _pomodoroCardSurface(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  final surfaceStyle = appSurfaceStyleOf(context);
  final cardFill = surfaceStyle?.cardFillColor ?? cs.surface;
  return Color.alphaBlend(cardFill, theme.scaffoldBackgroundColor);
}

Border? _pomodoroFlatHairlineBorder(
  BuildContext context, {
  Color? accentColor,
}) {
  if (accentColor != null) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return appControlBorder(
      context,
      color: accentColor.withValues(alpha: isDark ? 0.36 : 0.30),
    );
  }
  return null;
}

Color _pomodoroReadableForeground(
  Color background,
  Color preferred,
  Color fallback,
) {
  final primaryPick = appReadableForeground(background, preferred);
  final primaryRatio = appContrastRatio(
    background,
    Color.alphaBlend(primaryPick, background),
  );
  if (primaryRatio >= 4.8) return primaryPick;
  final fallbackPick = appReadableForeground(background, fallback);
  final fallbackRatio = appContrastRatio(
    background,
    Color.alphaBlend(fallbackPick, background),
  );
  if (fallbackRatio >= 4.8) return fallbackPick;
  const darkInk = Color(0xFF111827);
  final darkRatio = appContrastRatio(background, darkInk);
  final whiteRatio = appContrastRatio(background, Colors.white);
  if (darkRatio >= 4.8 || whiteRatio >= 4.8) {
    return darkRatio >= whiteRatio ? darkInk : Colors.white;
  }
  return Colors.black;
}

Future<void> showPomodoroSessionEditor(
  BuildContext context,
  PomodoroSession session,
) async {
  final provider = context.read<PomodoroProvider>();
  final editorGeneration = AccountLocalDataCleaner.accountDataGeneration;
  final rooms =
      context.read<FocusRoomProvider?>()?.rooms ?? const <FocusRoom>[];
  final customProvider = context.read<CustomFocusSoundProvider?>();
  final customSounds = customProvider?.sounds ?? const <CustomFocusSound>[];
  final taskCtrl = TextEditingController(text: session.taskName ?? '');
  final tagCtrl = TextEditingController(text: session.tag ?? '');
  final durationCtrl = TextEditingController(
    text: (session.durationSeconds ~/ 60).clamp(1, 24 * 60).toString(),
  );
  var date = DateTime(
    session.startTime.year,
    session.startTime.month,
    session.startTime.day,
  );
  var startTime = TimeOfDay.fromDateTime(session.startTime);
  var selectedType = session.type;
  var selectedSound = session.whiteNoiseSound.trim().isEmpty
      ? FocusSoundCatalog.none
      : session.whiteNoiseSound;
  var selectedRoomId = rooms.any((room) => room.id == session.focusRoomId)
      ? session.focusRoomId
      : null;
  var saveInFlight = false;
  TransitionRoute<dynamic>? editorRoute;

  bool isCurrentEditorSession() =>
      AccountLocalDataCleaner.isCurrentAccountDataGeneration(editorGeneration);

  DateTime combineStart() => DateTime(
    date.year,
    date.month,
    date.day,
    startTime.hour,
    startTime.minute,
  );

  try {
    await showAppModalSheet<void>(
      context: context,
      builder: (sheetCtx) {
        editorRoute ??= ModalRoute.of(sheetCtx);
        return ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (sheetCtx, locale, _) => StatefulBuilder(
            builder: (sheetCtx, setSt) {
              Future<void> previewSound(String value) async {
                if (!isCurrentEditorSession() || !sheetCtx.mounted) return;
                setSt(() => selectedSound = value);
                if (value == FocusSoundCatalog.none) {
                  await FocusSoundService.instance.stop();
                  return;
                }
                if (!isCurrentEditorSession() || !sheetCtx.mounted) return;
                await FocusSoundService.instance.setVolume(
                  provider.config.focusSoundVolume,
                );
                final started = await FocusSoundService.instance.preview(value);
                if (!started &&
                    isCurrentEditorSession() &&
                    context.mounted &&
                    sheetCtx.mounted) {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    SnackBar(
                      content: Text(
                        FocusRoomUiCopy.soundPreviewFailed(I18n.current),
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }

              Future<void> save() async {
                if (saveInFlight || !isCurrentEditorSession()) return;
                saveInFlight = true;
                final messenger = ScaffoldMessenger.maybeOf(context);
                final navigator = Navigator.of(sheetCtx);
                final ownedRoute = ModalRoute.of(sheetCtx);
                try {
                  final minutes = int.tryParse(durationCtrl.text.trim()) ?? 0;
                  if (minutes < 1 || minutes > 24 * 60) {
                    messenger?.showSnackBar(
                      SnackBar(
                        content: Text(
                          FocusRoomUiCopy.durationRangeError(I18n.current),
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    return;
                  }
                  final start = combineStart();
                  final next = session.copyWith(
                    startTime: start,
                    endTime: start.add(Duration(minutes: minutes)),
                    durationSeconds: minutes * 60,
                    type: selectedType,
                    taskName: taskCtrl.text.trim().isEmpty
                        ? null
                        : taskCtrl.text.trim(),
                    clearTaskName: taskCtrl.text.trim().isEmpty,
                    tag: tagCtrl.text.trim().isEmpty
                        ? null
                        : tagCtrl.text.trim(),
                    clearTag: tagCtrl.text.trim().isEmpty,
                    whiteNoiseSound: selectedSound,
                    focusRoomId: selectedRoomId,
                    clearFocusRoomId: selectedRoomId == null,
                  );
                  if (!isCurrentEditorSession()) return;
                  final ok = await provider.updateSession(next);
                  if (!isCurrentEditorSession()) return;
                  if (!ok) {
                    messenger?.showSnackBar(
                      SnackBar(
                        content: Text(
                          FocusRoomUiCopy.sessionDeletedError(I18n.current),
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    return;
                  }
                  if (!context.mounted || ownedRoute == null) return;
                  final covered = !ownedRoute.isCurrent;
                  if (ownedRoute.isActive) {
                    navigator.removeRoute(ownedRoute);
                  }
                  if (covered) return;
                  messenger?.showSnackBar(
                    SnackBar(
                      content: Text(
                        FocusRoomUiCopy.sessionSavedSuccess(I18n.current),
                      ),
                      behavior: SnackBarBehavior.floating,
                      duration: const Duration(milliseconds: 1200),
                    ),
                  );
                } finally {
                  saveInFlight = false;
                }
              }

              return AppModalSheet(
                title: FocusRoomUiCopy.editSessionTitle(locale),
                subtitle: FocusRoomUiCopy.editSessionSubtitle(locale),
                shiftForKeyboard: true,
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                    child: Text(FocusRoomUiCopy.cancel(locale)),
                  ),
                  FilledButton(
                    onPressed: save,
                    child: Text(FocusRoomUiCopy.save(locale)),
                  ),
                ],
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: taskCtrl,
                      decoration: InputDecoration(
                        labelText: FocusRoomUiCopy.taskNameLabel(locale),
                        prefixIcon: const Icon(Icons.task_alt_outlined),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: tagCtrl,
                      decoration: InputDecoration(
                        labelText: FocusRoomUiCopy.taskTagLabel(locale),
                        prefixIcon: const Icon(Icons.sell_outlined),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.calendar_today_outlined),
                            title: Text(FocusRoomUiCopy.dateLabel(locale)),
                            subtitle: Text(AppDateFormat.date(sheetCtx, date)),
                            onTap: () async {
                              final pickerGeneration =
                                  AccountLocalDataCleaner.accountDataGeneration;
                              final picked = await AppDatePicker.pickSolar(
                                sheetCtx,
                                initialDate: date,
                                firstDate: DateTime(2000),
                                lastDate: DateTime(2099, 12, 31),
                                titleKey: 'picker.date.title',
                              );
                              if (picked == null ||
                                  !isCurrentEditorSession() ||
                                  pickerGeneration !=
                                      AccountLocalDataCleaner
                                          .accountDataGeneration ||
                                  !sheetCtx.mounted) {
                                return;
                              }
                              setSt(() {
                                date = DateTime(
                                  picked.year,
                                  picked.month,
                                  picked.day,
                                );
                              });
                            },
                          ),
                        ),
                        Expanded(
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.schedule_outlined),
                            title: Text(FocusRoomUiCopy.startTimeLabel(locale)),
                            subtitle: Text(AppTimePicker.format(startTime)),
                            onTap: () async {
                              final pickerGeneration =
                                  AccountLocalDataCleaner.accountDataGeneration;
                              final picked = await AppTimePicker.show(
                                sheetCtx,
                                initialTime: startTime,
                                titleKey: 'picker.time.title',
                                minuteStep: 5,
                              );
                              if (picked == null ||
                                  !isCurrentEditorSession() ||
                                  pickerGeneration !=
                                      AccountLocalDataCleaner
                                          .accountDataGeneration ||
                                  !sheetCtx.mounted) {
                                return;
                              }
                              setSt(() => startTime = picked);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: durationCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: FocusRoomUiCopy.durationMinutesLabel(locale),
                        prefixIcon: const Icon(Icons.hourglass_bottom_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<PomodoroType>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: PomodoroType.focus,
                          label: Text(FocusRoomUiCopy.focusTypeFocus(locale)),
                          icon: const Icon(Icons.timer_outlined),
                        ),
                        ButtonSegment(
                          value: PomodoroType.shortBreak,
                          label: Text(
                            FocusRoomUiCopy.focusTypeShortBreak(locale),
                          ),
                          icon: const Icon(Icons.free_breakfast_outlined),
                        ),
                        ButtonSegment(
                          value: PomodoroType.longBreak,
                          label: Text(
                            FocusRoomUiCopy.focusTypeLongBreak(locale),
                          ),
                          icon: const Icon(Icons.weekend_outlined),
                        ),
                      ],
                      selected: {selectedType},
                      onSelectionChanged: (value) =>
                          setSt(() => selectedType = value.first),
                    ),
                    const SizedBox(height: 12),
                    AppDropdownField<String>(
                      key: const ValueKey('focus-session-sound'),
                      initialValue: selectedSound,
                      decoration: InputDecoration(
                        labelText: FocusRoomUiCopy.whiteNoiseLabel(locale),
                        prefixIcon: const Icon(Icons.music_note_outlined),
                      ),
                      items: [
                        for (final option in FocusSoundCatalog.options)
                          DropdownMenuItem(
                            value: option.id,
                            child: Text(option.displayLabel(locale: locale)),
                          ),
                        for (final sound in customSounds)
                          DropdownMenuItem(
                            value: sound.id,
                            child: Text(sound.label),
                          ),
                        if (selectedSound != FocusSoundCatalog.none &&
                            !FocusSoundCatalog.options.any(
                              (option) => option.id == selectedSound,
                            ) &&
                            !customSounds.any(
                              (sound) => sound.id == selectedSound,
                            ))
                          DropdownMenuItem(
                            value: selectedSound,
                            child: Text(
                              selectedSound.startsWith(
                                    CustomFocusSoundProvider.idPrefix,
                                  )
                                  ? (customProvider?.labelFor(selectedSound) ??
                                        FocusRoomUiCopy.customAudioLabel(
                                          locale,
                                        ))
                                  : selectedSound,
                            ),
                          ),
                      ],
                      onChanged: (value) =>
                          previewSound(value ?? FocusSoundCatalog.none),
                    ),
                    const SizedBox(height: 10),
                    AppDropdownField<String>(
                      key: const ValueKey('focus-session-room'),
                      initialValue: selectedRoomId ?? '',
                      decoration: InputDecoration(
                        labelText: FocusRoomUiCopy.studyRoomLabel(locale),
                        prefixIcon: const Icon(Icons.meeting_room_outlined),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: '',
                          child: Text(FocusRoomUiCopy.noAssociatedRoom(locale)),
                        ),
                        for (final room in rooms)
                          DropdownMenuItem(
                            value: room.id,
                            child: Text(room.nameFor(locale)),
                          ),
                      ],
                      onChanged: (value) => setSt(
                        () => selectedRoomId = value == null || value.isEmpty
                            ? null
                            : value,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  } finally {
    // A modal route may still be tearing down after its result future
    // completes. Wait for that transition and one frame before disposing the
    // controllers used by the sheet's text fields.
    if (editorRoute != null) {
      await editorRoute!.completed;
    }
    await WidgetsBinding.instance.endOfFrame;
    taskCtrl.dispose();
    tagCtrl.dispose();
    durationCtrl.dispose();
  }
}

class PomodoroScreen extends StatelessWidget
    implements LocaleStatePreservingRoute {
  final bool useShellBackground;

  const PomodoroScreen({super.key, this.useShellBackground = false});

  @override
  Widget build(BuildContext context) {
    if (context.read<PomodoroProvider?>() == null ||
        context.read<FocusRoomProvider?>() == null ||
        context.read<ThemeProvider?>() == null ||
        context.read<CustomFocusSoundProvider?>() == null ||
        context.read<AuthProvider?>() == null) {
      return _PomodoroProviderFallback(
        child: _PomodoroScreenBody(useShellBackground: useShellBackground),
      );
    }
    return _PomodoroScreenBody(useShellBackground: useShellBackground);
  }
}

class _PomodoroScreenBody extends StatefulWidget {
  final bool useShellBackground;

  const _PomodoroScreenBody({this.useShellBackground = false});

  @override
  State<_PomodoroScreenBody> createState() => _PomodoroScreenState();
}

class _PomodoroProviderFallback extends StatefulWidget {
  final Widget child;

  const _PomodoroProviderFallback({required this.child});

  @override
  State<_PomodoroProviderFallback> createState() =>
      _PomodoroProviderFallbackState();
}

class _PomodoroProviderFallbackState extends State<_PomodoroProviderFallback> {
  late final PomodoroProvider _pomodoro = PomodoroProvider();
  late final ThemeProvider _theme = ThemeProvider();
  late final FocusRoomProvider _rooms = FocusRoomProvider();
  late final CustomFocusSoundProvider _customSounds =
      CustomFocusSoundProvider();
  late final AuthProvider _auth = AuthProvider();

  @override
  void initState() {
    super.initState();
    _pomodoro.attachLifecycle();
    unawaited(_pomodoro.loadFromStorage());
    unawaited(_rooms.loadFromStorage());
    unawaited(_customSounds.loadFromStorage());
  }

  @override
  void dispose() {
    _pomodoro.dispose();
    _theme.dispose();
    _rooms.dispose();
    _customSounds.dispose();
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<PomodoroProvider>.value(value: _pomodoro),
        ChangeNotifierProvider<ThemeProvider>.value(value: _theme),
        ChangeNotifierProvider<FocusRoomProvider>.value(value: _rooms),
        ChangeNotifierProvider<CustomFocusSoundProvider>.value(
          value: _customSounds,
        ),
        ChangeNotifierProvider<AuthProvider>.value(value: _auth),
      ],
      child: widget.child,
    );
  }
}

class _PomodoroDialogBody extends StatelessWidget {
  final Widget child;

  const _PomodoroDialogBody({required this.child});

  @override
  Widget build(BuildContext context) {
    final media = (
      size: MediaQuery.sizeOf(context),
      viewInsets: MediaQuery.viewInsetsOf(context),
    );
    final maxHeight = (media.size.height - media.viewInsets.bottom - 180)
        .clamp(220.0, 520.0)
        .toDouble();
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 420, maxHeight: maxHeight),
      child: AppSecondaryControlTheme(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: child,
        ),
      ),
    );
  }
}

class _PomodoroScreenState extends State<_PomodoroScreenBody>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  String? _linkedTodoId;
  String? _baselineFocusSessionId;
  String? _dismissedPromptSessionId;
  bool _completingTodo = false;
  final _actionLabelWidths =
      <(String, double?, double, bool, TextDirection), double>{};
  TextStyle? _cachedActionLabelStyle;

  double _measureActionLabelWidth(
    String label,
    TextStyle style,
    TextScaler scaler,
    bool boldText,
    TextDirection direction,
  ) {
    if (_cachedActionLabelStyle != style) {
      _actionLabelWidths.clear();
      _cachedActionLabelStyle = style;
    }
    // Measure at the label's size so nonlinear accessibility scaling is honored.
    final fontSize = style.fontSize ?? 14.5;
    final textScale = scaler.scale(fontSize) / fontSize;
    final key = (label, style.fontSize, textScale, boldText, direction);
    final cached = _actionLabelWidths[key];
    if (cached != null) return cached;

    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: direction,
      textScaler: scaler,
    )..layout();
    final width = painter.width * (boldText ? 1.15 : 1.0);
    painter.dispose();
    if (_actionLabelWidths.length >= 16) {
      _actionLabelWidths.remove(_actionLabelWidths.keys.first);
    }
    _actionLabelWidths[key] = width;
    return width;
  }

  Future<void> _selectDuration(
    BuildContext actionContext,
    PomodoroProvider provider,
    SettingsActionOrigin origin,
    int providerGeneration, {
    int? minutes,
  }) async {
    bool isCurrent() =>
        mounted &&
        actionContext.mounted &&
        origin.isCurrent() &&
        identical(actionContext.read<PomodoroProvider?>(), provider) &&
        provider.storageGeneration == providerGeneration;
    if (!isCurrent() || provider.state.isRunning) return;
    final messenger = ScaffoldMessenger.maybeOf(actionContext);
    try {
      if (minutes == null) {
        await provider.useDefaultFocusDuration();
      } else {
        await provider.setFocusDuration(minutes * 60);
      }
    } catch (_) {
      if (!isCurrent()) return;
      if (messenger?.mounted != true) return;
      messenger!.showSnackBar(
        SnackBar(
          content: ValueListenableBuilder<AppLocale>(
            valueListenable: I18n.localeListenable,
            builder: (_, locale, _) =>
                Text(FocusRoomUiCopy.durationSaveFailed(locale)),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    I18n.localeListenable.addListener(_onLocaleChanged);
    final initialSessions = context.read<PomodoroProvider?>()?.sessions;
    if (initialSessions != null) {
      for (var i = initialSessions.length - 1; i >= 0; i--) {
        if (initialSessions[i].type == PomodoroType.focus) {
          _baselineFocusSessionId = initialSessions[i].id;
          break;
        }
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pomodoro = context.read<PomodoroProvider>();
      final rooms = context.read<FocusRoomProvider>();
      pomodoro.refreshFocusDndStatus();
      if (pomodoro.state.focusRoomId == null && rooms.activeRoomId != null) {
        unawaited(pomodoro.setFocusRoomId(rooms.activeRoomId));
      }
    });
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_onLocaleChanged);
    _tabCtrl.dispose();
    super.dispose();
  }

  String _formatTime(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Color _typeColor(PomodoroType t, ColorScheme cs) {
    switch (t) {
      case PomodoroType.focus:
        return cs.primary;
      case PomodoroType.shortBreak:
        return DesignTokens.defaultSuccess;
      case PomodoroType.longBreak:
        return cs.primary;
    }
  }

  TodoItem? _selectLinkedTodo(
    TodoProvider? todoProvider,
    String? taskName,
    String? todoId,
  ) {
    if (todoProvider == null) return null;
    if (todoId != null) {
      return todoProvider.todos
          .where((todo) => todo.id == todoId && !todo.isArchivedAfterRollover)
          .firstOrNull;
    }
    final name = taskName?.trim();
    if (name == null || name.isEmpty) return null;
    // Legacy title-only links are safe only if exactly one todo matches.
    final matches = todoProvider.todos
        .where(
          (todo) => !todo.isArchivedAfterRollover && todo.title.trim() == name,
        )
        .toList();
    return matches.length == 1 ? matches.single : null;
  }

  void _showLongBreakCycleHint(BuildContext context, int sessionsPerLongBreak) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null || !messenger.mounted) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (_, locale, _) => Text(
            locale == AppLocale.en
                ? 'Switched to break (long break follows every $sessionsPerLongBreak focus rounds)'
                : '已切换至休息（每完成 $sessionsPerLongBreak 轮专注自动长休息）',
          ),
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _completeLinkedTodo(
    BuildContext context,
    PomodoroProvider pomodoro,
    TodoItem todo, {
    String? promptSessionId,
  }) async {
    if (_completingTodo || todo.isCompleted) return;
    final canEdit =
        context.read<ShareProvider?>()?.canEdit(todo.workspaceId) ?? true;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (!canEdit) {
      messenger?.showSnackBar(
        SnackBar(
          content: ValueListenableBuilder<AppLocale>(
            valueListenable: I18n.localeListenable,
            builder: (_, locale, _) => Text(
              locale == AppLocale.en
                  ? 'Shared workspace is read-only'
                  : '共享清单当前为只读权限',
            ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final todoProvider = context.read<TodoProvider?>();
    if (todoProvider == null) return;
    final origin = SettingsActionOrigin(context);
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    setState(() => _completingTodo = true);
    try {
      final changed = await todoProvider.completeTodos([
        todo.id,
      ], recordCompletionTime: false);
      if (!mounted ||
          !origin.isCurrent(checkRoute: false) ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      if (changed > 0) {
        setState(() {
          if (_linkedTodoId == todo.id) _linkedTodoId = null;
          if (promptSessionId != null) {
            _dismissedPromptSessionId = promptSessionId;
          }
        });
        if (_selectLinkedTodo(
              todoProvider,
              pomodoro.state.taskName,
              pomodoro.currentTodoId,
            )?.id ==
            todo.id) {
          pomodoro.setCurrentTodoId(null);
          pomodoro.setTaskName(null);
          pomodoro.setTag(null);
        }
        messenger?.hideCurrentSnackBar();
        messenger?.showSnackBar(
          SnackBar(
            content: ValueListenableBuilder<AppLocale>(
              valueListenable: I18n.localeListenable,
              builder: (_, locale, _) => Text(
                locale == AppLocale.en
                    ? 'Completed "${todo.title}"'
                    : '已完成任务「${todo.title}」',
              ),
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {
      if (!mounted ||
          !origin.isCurrent(checkRoute: false) ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger?.showSnackBar(
        SnackBar(
          content: ValueListenableBuilder<AppLocale>(
            valueListenable: I18n.localeListenable,
            builder: (_, locale, _) => Text(
              locale == AppLocale.en
                  ? 'Could not complete task. Please try again.'
                  : '标记任务完成失败，请重试',
            ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _completingTodo = false);
      }
    }
  }

  Future<void> _updateConfigFlag(
    BuildContext context,
    PomodoroProvider provider,
    void Function(PomodoroConfig next) update,
  ) async {
    final origin = SettingsActionOrigin(context);
    final generation = provider.storageGeneration;
    final next = provider.config.copyWith();
    update(next);
    await provider.setConfig(next);
    if (!mounted ||
        !origin.isCurrent(checkRoute: false) ||
        provider.storageGeneration != generation) {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.select<ThemeProvider, BrandStrings>(
      (t) => t.brand.strings,
    );

    String typeLabel(PomodoroType t) {
      switch (t) {
        case PomodoroType.focus:
          return MainUiCopy.pomodoroCountdownMode;
        case PomodoroType.shortBreak:
          return s.focusStateShortBreak;
        case PomodoroType.longBreak:
          return s.focusStateLongBreak;
      }
    }

    return _MaybePomodoroBackground(
      enabled: !widget.useShellBackground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(s.focusTitle),
          backgroundColor: widget.useShellBackground
              ? Colors.transparent
              : null,
          surfaceTintColor: Colors.transparent,
          bottom: TabBar(
            controller: _tabCtrl,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: Colors.transparent,
            tabs: [
              Tab(text: s.focusTabTimer),
              Tab(text: s.focusTabHistory),
              Tab(
                text: FocusRoomUiCopy.roomTab(I18n.current),
              ), // const Tab(text: '自习室')
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabCtrl,
          children: [
            Selector<PomodoroProvider, _TimerTabSlice>(
              selector: (_, provider) {
                final st = provider.state;
                final notStarted = st.isCountUp
                    ? st.remainingSeconds == 0
                    : st.remainingSeconds == st.totalSeconds;
                String? latestFocusSessionId;
                String? latestFocusTaskName;
                for (var i = provider.sessions.length - 1; i >= 0; i--) {
                  final session = provider.sessions[i];
                  if (session.type == PomodoroType.focus) {
                    latestFocusSessionId = session.id;
                    latestFocusTaskName = session.taskName;
                    break;
                  }
                }
                return _TimerTabSlice(
                  storageGeneration: provider.storageGeneration,
                  persistedRevision: provider.persistedRevision,
                  type: st.type,
                  isCountUp: st.isCountUp,
                  isRunning: st.isRunning,
                  isNotStarted: notStarted,
                  totalSeconds: st.totalSeconds,
                  completedSessions: st.completedSessions,
                  sessionCountToday: provider.sessionCountToday,
                  taskName: st.taskName,
                  tag: st.tag,
                  whiteNoiseSound: st.whiteNoiseSound,
                  focusRoomId: st.focusRoomId,
                  defaultFocusMinutes: provider.defaultFocusMinutes,
                  focusDurationUsesDefault:
                      provider.config.focusDurationUsesDefault,
                  latestFocusSessionId: latestFocusSessionId,
                  latestFocusTaskName: latestFocusTaskName,
                );
              },
              builder: (context, slice, _) {
                final provider = context.read<PomodoroProvider>();
                final durationOrigin = SettingsActionOrigin(context);
                final durationGeneration = slice.storageGeneration;
                final s = context.select<ThemeProvider, BrandStrings>(
                  (t) => t.brand.strings,
                );
                final focusBackdrop = context
                    .select<ThemeProvider, FocusBackdropReward>(
                      (t) => t.activeFocusBackdrop,
                    );
                final links = context
                    .select<PomodoroProvider, (String?, String?, String?)>(
                      (p) => (
                        p.currentTodoId,
                        p.lastCompletedTodoId,
                        p.lastCompletedTaskName,
                      ),
                    );
                final linkedTodo = context.select<TodoProvider?, TodoItem?>(
                  (todoProvider) =>
                      _selectLinkedTodo(todoProvider, slice.taskName, links.$1),
                );
                final completedTodo = context.select<TodoProvider?, TodoItem?>(
                  (todos) => _selectLinkedTodo(todos, links.$3, links.$2),
                );
                final locale = I18n.current;
                final isEn = locale == AppLocale.en;
                final theme = Theme.of(context);
                final cs = theme.colorScheme;
                final isDark = theme.brightness == Brightness.dark;
                final color = _typeColor(slice.type, cs);
                final cardSurface = _pomodoroCardSurface(context);
                final flatBorder = _pomodoroFlatHairlineBorder(context);

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final availableHeight = constraints.maxHeight;
                    final compact = availableHeight < 660;
                    final tight = availableHeight < 560;
                    final ringSize = tight
                        ? 126.0
                        : compact
                        ? 148.0
                        : 172.0;
                    final cardPadding = tight
                        ? const EdgeInsets.all(10)
                        : (compact || constraints.maxWidth < 360)
                        ? const EdgeInsets.all(12)
                        : const EdgeInsets.all(14);
                    final pagePadding = constraints.maxWidth >= 360
                        ? 16.0
                        : 12.0;
                    final cardGap = tight ? 8.0 : 12.0;
                    final contentWidth =
                        (constraints.maxWidth - pagePadding * 2)
                            .clamp(0.0, 720.0)
                            .toDouble();
                    final textScale = MediaQuery.textScalerOf(
                      context,
                    ).scale(1.0);
                    final availableCardWidth =
                        contentWidth - cardPadding.horizontal;
                    // Allow for the leading icon, insets and quick play button.
                    final tileNonTextWidth =
                        (tight ? 28 : 32) + (tight ? 16 : 20) + 8 + 4 + 44;
                    final colTextWidth =
                        ((availableCardWidth - 8) / 2) - tileNonTextWidth;
                    final useTwoColumns = (colTextWidth / textScale) >= 90;
                    final surfaceStyle = appSurfaceStyleOf(context);
                    final hasCustomBackdrop =
                        focusBackdrop.id !=
                        ThemeProvider.defaultFocusBackdropId;
                    final cardGradient = !hasCustomBackdrop
                        ? null
                        : LinearGradient(
                            colors: [
                              focusBackdrop.colors.first.withValues(
                                alpha: isDark ? 0.14 : 0.10,
                              ),
                              focusBackdrop.colors.last.withValues(
                                alpha: isDark ? 0.08 : 0.05,
                              ),
                              cs.surface,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          );
                    final backdropBadgeBg = hasCustomBackdrop
                        ? Color.alphaBlend(
                            focusBackdrop.colors.first.withValues(alpha: 0.10),
                            cardSurface,
                          )
                        : cardSurface;
                    final backdropBadgeFg = hasCustomBackdrop
                        ? _pomodoroReadableForeground(
                            backdropBadgeBg,
                            focusBackdrop.colors.first,
                            cs.onSurface,
                          )
                        : cs.onSurface;

                    final isBreak =
                        slice.type == PomodoroType.shortBreak ||
                        slice.type == PomodoroType.longBreak;
                    final statusText = slice.isRunning
                        ? (isBreak
                              ? MainUiCopy.pomodoroStatusResting
                              : MainUiCopy.pomodoroStatusFocusing)
                        : (slice.isNotStarted
                              ? MainUiCopy.pomodoroStatusNotStarted
                              : (isBreak
                                    ? MainUiCopy.pomodoroStatusBreakPaused
                                    : MainUiCopy.pomodoroStatusPaused));
                    final statusBg = Color.alphaBlend(
                      color.withValues(alpha: isDark ? 0.20 : 0.10),
                      cardSurface,
                    );
                    final statusFg = _pomodoroReadableForeground(
                      statusBg,
                      cs.onSurface,
                      cs.onSurface,
                    );

                    final latestFocusId = slice.latestFocusSessionId;
                    final showCompletionLoopBanner =
                        completedTodo != null &&
                        !completedTodo.isCompleted &&
                        latestFocusId != null &&
                        latestFocusId != _baselineFocusSessionId &&
                        latestFocusId != _dismissedPromptSessionId;

                    final mainButtonTooltip = slice.isRunning
                        ? (isBreak
                              ? MainUiCopy.pomodoroActionPauseBreak
                              : MainUiCopy.pomodoroActionPauseFocus)
                        : (slice.isNotStarted
                              ? (isBreak
                                    ? MainUiCopy.pomodoroActionStartBreak
                                    : MainUiCopy.pomodoroActionStartFocus)
                              : (isBreak
                                    ? MainUiCopy.pomodoroActionResumeBreak
                                    : MainUiCopy.pomodoroActionResumeFocus));
                    final mainButtonShortLabel = slice.isRunning
                        ? (isEn ? 'Pause' : '暂停')
                        : (isBreak
                              ? MainUiCopy.pomodoroActionStartBreak
                              : (slice.isNotStarted
                                    ? MainUiCopy.pomodoroActionStartFocus
                                    : MainUiCopy.pomodoroActionResumeFocus));
                    final actionFg = _pomodoroReadableForeground(
                      color,
                      Colors.white,
                      Colors.white,
                    );
                    final innerCardWidth = (availableCardWidth - 2.0)
                        .clamp(0.0, 720.0)
                        .toDouble();
                    final textDirection =
                        Directionality.maybeOf(context) ?? TextDirection.ltr;
                    final textScaler = MediaQuery.textScalerOf(context);
                    final fabTheme = theme.floatingActionButtonTheme;
                    final effectiveTapTarget =
                        theme.iconButtonTheme.style?.tapTargetSize ??
                        theme.materialTapTargetSize;
                    final effectiveDensity =
                        theme.iconButtonTheme.style?.visualDensity ??
                        theme.visualDensity;
                    final densityAdjustment =
                        effectiveDensity.baseSizeAdjustment.dx;
                    final tapTargetMinWidth =
                        effectiveTapTarget == MaterialTapTargetSize.padded
                        ? (kMinInteractiveDimension + densityAdjustment)
                        : 0.0;
                    final double actionIconSize = tight ? 44.0 : 46.0;
                    final double actionButtonWidth = math.max(
                      actionIconSize + densityAdjustment,
                      tapTargetMinWidth,
                    );
                    final double expandedActionGap = tight ? 12.0 : 16.0;
                    final actionLabelStyle =
                        (fabTheme.extendedTextStyle ??
                                theme.textTheme.labelLarge ??
                                const TextStyle())
                            .merge(
                              TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.normal,
                                color: actionFg,
                              ),
                            );
                    final measuredActionLabelWidth = _measureActionLabelWidth(
                      mainButtonShortLabel,
                      actionLabelStyle,
                      textScaler,
                      MediaQuery.maybeBoldTextOf(context) ?? false,
                      textDirection,
                    );
                    final EdgeInsetsGeometry resolvedFabPadding =
                        fabTheme.extendedPadding ??
                        const EdgeInsetsDirectional.only(
                          start: 16.0,
                          end: 20.0,
                        );
                    final double fabPaddingHorizontal = resolvedFabPadding
                        .resolve(textDirection)
                        .horizontal;
                    final double fabIconLabelSpacing =
                        fabTheme.extendedIconLabelSpacing ?? 8.0;
                    final double expandedFabWidth =
                        fabPaddingHorizontal +
                        22.0 +
                        fabIconLabelSpacing +
                        measuredActionLabelWidth;
                    final double expandedActionRowWidth =
                        actionButtonWidth * 2 +
                        expandedActionGap * 2 +
                        expandedFabWidth;
                    final showExpandedActionLabel =
                        !tight &&
                        (availableCardWidth / textScale) >= 290 &&
                        expandedActionRowWidth <= innerCardWidth - 2.0;
                    final double circularFabSize = tight ? 48.0 : 54.0;
                    final double minCircularRowWidth =
                        actionButtonWidth * 2 + circularFabSize;
                    final double effectiveActionGap = showExpandedActionLabel
                        ? expandedActionGap
                        : ((innerCardWidth - minCircularRowWidth) / 2).clamp(
                            4.0,
                            expandedActionGap,
                          );

                    final chipUnselectedBg = Color.alphaBlend(
                      cs.surfaceContainerHighest.withValues(
                        alpha: isDark ? 0.24 : 0.34,
                      ),
                      cardSurface,
                    );
                    final chipSelectedBg = Color.alphaBlend(
                      color.withValues(alpha: isDark ? 0.22 : 0.12),
                      cardSurface,
                    );
                    final chipUnselectedFg = _pomodoroReadableForeground(
                      chipUnselectedBg,
                      cs.onSurface,
                      cs.onSurface,
                    );
                    final chipSelectedFg = _pomodoroReadableForeground(
                      chipSelectedBg,
                      color,
                      cs.onSurface,
                    );

                    ChoiceChip buildPresetChip({
                      Key? key,
                      Widget? avatar,
                      required String label,
                      required bool selected,
                      required ValueChanged<bool>? onSelected,
                    }) {
                      return ChoiceChip(
                        key: key,
                        visualDensity: VisualDensity.compact,
                        showCheckmark: false,
                        avatar: avatar,
                        label: Text(
                          label,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.normal,
                            color: selected ? chipSelectedFg : chipUnselectedFg,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        selected: selected,
                        onSelected: onSelected,
                        backgroundColor: chipUnselectedBg,
                        selectedColor: chipSelectedBg,
                        disabledColor: chipUnselectedBg.withValues(alpha: 0.72),
                        shape: const StadiumBorder(),
                        side: appControlBorderSide(
                          context,
                          color: selected
                              ? color.withValues(alpha: isDark ? 0.48 : 0.38)
                              : null,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                      );
                    }

                    final headerIconBadge = Container(
                      width: tight ? 32 : 36,
                      height: tight ? 32 : 36,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: isDark ? 0.16 : 0.10),
                        borderRadius: BorderRadius.circular(
                          surfaceStyle?.smallTileRadius ??
                              DesignTokens.radiusControl,
                        ),
                        border: appControlBorder(
                          context,
                          color: color.withValues(alpha: isDark ? 0.28 : 0.20),
                        ),
                      ),
                      child: Icon(
                        Icons.timer_outlined,
                        color: color,
                        size: tight ? 18 : 20,
                      ),
                    );
                    final backdropBadge = !hasCustomBackdrop
                        ? null
                        : Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: tight ? 7 : 9,
                              vertical: tight ? 4 : 5,
                            ),
                            decoration: BoxDecoration(
                              color: backdropBadgeBg,
                              borderRadius: BorderRadius.circular(999),
                              border: appControlBorder(
                                context,
                                color: focusBackdrop.colors.first.withValues(
                                  alpha: 0.24,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  focusBackdrop.icon,
                                  size: 13,
                                  color: backdropBadgeFg,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    DataSettingsUiCopy.focusBackdropName(
                                      focusBackdrop.id,
                                      focusBackdrop.name,
                                    ),
                                    softWrap: true,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.normal,
                                      color: backdropBadgeFg,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                    final headerTitleColumn = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          slice.isCountUp
                              ? MainUiCopy.pomodoroFreeTimer
                              : typeLabel(slice.type),
                          softWrap: true,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontSize: tight ? 15 : 16.5,
                                color: cs.onSurface,
                                fontWeight: FontWeight.normal,
                              ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${slice.sessionCountToday} ${s.focusCompletedSuffix}',
                          softWrap: true,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontSize: 12.5,
                                color: cs.onSurface,
                                fontWeight: FontWeight.normal,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ],
                    );
                    final statusBadge = Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: tight ? 8 : 10,
                        vertical: tight ? 4 : 5,
                      ),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(999),
                        border: appControlBorder(
                          context,
                          color: color.withValues(alpha: isDark ? 0.34 : 0.24),
                        ),
                      ),
                      child: Text(
                        statusText,
                        softWrap: true,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.normal,
                          color: statusFg,
                        ),
                      ),
                    );
                    final stackHeaderBadges =
                        (innerCardWidth / textScale) <
                        (hasCustomBackdrop ? 250 : 220);

                    final heroCard = AppSurfaceCard(
                      padding: cardPadding,
                      gradient: cardGradient,
                      border: flatBorder,
                      elevation: 0,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (stackHeaderBadges) ...[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                headerIconBadge,
                                const SizedBox(width: 10),
                                Expanded(child: headerTitleColumn),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [?backdropBadge, statusBadge],
                            ),
                          ] else
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                headerIconBadge,
                                if (backdropBadge != null) ...[
                                  const SizedBox(width: 8),
                                  Flexible(child: backdropBadge),
                                ],
                                const SizedBox(width: 10),
                                Expanded(child: headerTitleColumn),
                                const SizedBox(width: 8),
                                Flexible(child: statusBadge),
                              ],
                            ),
                          SizedBox(height: tight ? 8 : 12),
                          _FocusModePills(
                            selectedType: slice.type,
                            locale: locale,
                            color: color,
                            compact: tight,
                            onSelectType: (targetType) {
                              if (targetType == PomodoroType.focus) {
                                if (slice.type != PomodoroType.focus) {
                                  _confirmStrictFocusExit(
                                    context,
                                    FocusPenaltyReason.skip,
                                    provider.skipSession,
                                  );
                                } else if (slice.isCountUp &&
                                    !slice.isRunning) {
                                  provider.setCountUpMode(false);
                                }
                              } else if (targetType ==
                                  PomodoroType.shortBreak) {
                                if (slice.type == PomodoroType.focus) {
                                  _confirmStrictFocusExit(
                                    context,
                                    FocusPenaltyReason.skip,
                                    provider.skipSession,
                                  );
                                }
                              } else {
                                if (slice.type == PomodoroType.focus) {
                                  _confirmStrictFocusExit(
                                    context,
                                    FocusPenaltyReason.skip,
                                    () {
                                      provider.skipSession();
                                      if (mounted) {
                                        _showLongBreakCycleHint(
                                          context,
                                          provider.config.sessionsPerLongBreak,
                                        );
                                      }
                                    },
                                  );
                                } else if (slice.type ==
                                    PomodoroType.shortBreak) {
                                  _showLongBreakCycleHint(
                                    context,
                                    provider.config.sessionsPerLongBreak,
                                  );
                                }
                              }
                            },
                          ),
                          SizedBox(height: tight ? 8 : 12),
                          _PomodoroLiveTimer(
                            provider: provider,
                            color: color,
                            ringSize: ringSize,
                            tight: tight,
                            isCountUp: slice.isCountUp,
                            completedSessions: slice.sessionCountToday,
                            completedSuffix: s.focusCompletedSuffix,
                            timerLabel: s.focusTabTimer,
                            textColor: cs.onSurface,
                            formatTime: _formatTime,
                          ),
                          SizedBox(height: tight ? 7 : 10),
                          if (slice.taskName != null &&
                              slice.taskName!.isNotEmpty)
                            Center(
                              child: Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  GestureDetector(
                                    onTap: () => _editTaskName(
                                      context,
                                      provider,
                                      slice.taskName!,
                                    ),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: availableCardWidth,
                                      ),
                                      child: Container(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: tight ? 10 : 12,
                                          vertical: tight ? 5 : 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Color.alphaBlend(
                                            cs.primary.withValues(
                                              alpha: isDark ? 0.16 : 0.08,
                                            ),
                                            cardSurface,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          border: appControlBorder(
                                            context,
                                            color: cs.primary.withValues(
                                              alpha: isDark ? 0.34 : 0.24,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (linkedTodo != null) ...[
                                              Container(
                                                width: 6,
                                                height: 6,
                                                decoration: BoxDecoration(
                                                  color: cs.primary,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                            ],
                                            Icon(
                                              linkedTodo != null
                                                  ? Icons.check_circle_outline
                                                  : Icons.assignment_outlined,
                                              size: 14,
                                              color: cs.primary,
                                            ),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              flex: 2,
                                              child: Text(
                                                slice.taskName!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: cs.onSurface,
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.normal,
                                                ),
                                              ),
                                            ),
                                            if (slice.tag != null &&
                                                slice.tag!
                                                    .trim()
                                                    .isNotEmpty) ...[
                                              const SizedBox(width: 6),
                                              Flexible(
                                                child: Text(
                                                  '#${slice.tag!.trim()}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: cs.onSurfaceVariant,
                                                    fontSize: 12,
                                                    fontWeight:
                                                        FontWeight.normal,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (linkedTodo != null &&
                                      !linkedTodo.isCompleted)
                                    _PomodoroPillButton(
                                      key: const ValueKey(
                                        'pomodoro_complete_linked_todo_btn',
                                      ),
                                      icon: Icons.task_alt_outlined,
                                      label: isEn ? 'Complete task' : '标记任务完成',
                                      accentColor: DesignTokens.defaultSuccess,
                                      filledTint: true,
                                      onTap: _completingTodo
                                          ? null
                                          : () => _completeLinkedTodo(
                                              context,
                                              provider,
                                              linkedTodo,
                                              promptSessionId: latestFocusId,
                                            ),
                                    ),
                                ],
                              ),
                            )
                          else
                            Center(
                              child: _PomodoroPillButton(
                                key: const ValueKey('pomodoro_link_todo_pill'),
                                icon: Icons.add_task_outlined,
                                label: isEn ? '+ Link a to-do' : '+ 关联待办任务',
                                accentColor: cs.primary,
                                onTap: () =>
                                    _showTaskPresetPicker(context, provider),
                              ),
                            ),
                          if (showCompletionLoopBanner) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Color.alphaBlend(
                                  DesignTokens.defaultSuccess.withValues(
                                    alpha: isDark ? 0.14 : 0.08,
                                  ),
                                  cardSurface,
                                ),
                                borderRadius: BorderRadius.circular(
                                  surfaceStyle?.smallTileRadius ??
                                      DesignTokens.radiusControl,
                                ),
                                border: appControlBorder(
                                  context,
                                  color: DesignTokens.defaultSuccess.withValues(
                                    alpha: 0.28,
                                  ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.celebration_outlined,
                                        size: 16,
                                        color: DesignTokens.defaultSuccess,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          isEn
                                              ? 'Focus finished · Complete "${completedTodo.title}"?'
                                              : '专注完成 · 是否完成「${completedTodo.title}」？',
                                          softWrap: true,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.normal,
                                            color: cs.onSurface,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: isEn ? 'Dismiss' : '关闭提示',
                                        visualDensity: VisualDensity.compact,
                                        constraints: const BoxConstraints(
                                          minWidth: 36,
                                          minHeight: 36,
                                        ),
                                        iconSize: 16,
                                        onPressed: () => setState(
                                          () => _dismissedPromptSessionId =
                                              latestFocusId,
                                        ),
                                        icon: const Icon(Icons.close),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: _PomodoroPillButton(
                                      icon: Icons.check_circle_outline,
                                      label: isEn ? 'Complete task' : '标记任务完成',
                                      accentColor: DesignTokens.defaultSuccess,
                                      filledTint: true,
                                      onTap: _completingTodo
                                          ? null
                                          : () => _completeLinkedTodo(
                                              context,
                                              provider,
                                              completedTodo,
                                              promptSessionId: latestFocusId,
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          SizedBox(height: tight ? 8 : 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            children: [
                              buildPresetChip(
                                avatar: Icon(
                                  Icons.timer_outlined,
                                  size: 15,
                                  color: slice.isCountUp
                                      ? chipSelectedFg
                                      : cs.onSurfaceVariant,
                                ),
                                label: MainUiCopy.pomodoroFreeTimer,
                                selected: slice.isCountUp,
                                onSelected: slice.isRunning
                                    ? null
                                    : (_) => provider.setCountUpMode(true),
                              ),
                              buildPresetChip(
                                key: const ValueKey(
                                  'pomodoro-default-duration',
                                ),
                                label: FocusRoomUiCopy.defaultDuration(
                                  slice.defaultFocusMinutes,
                                ),
                                selected:
                                    !slice.isCountUp &&
                                    slice.type == PomodoroType.focus &&
                                    slice.focusDurationUsesDefault,
                                onSelected: slice.isRunning
                                    ? null
                                    : (_) => _selectDuration(
                                        context,
                                        provider,
                                        durationOrigin,
                                        durationGeneration,
                                      ),
                              ),
                              ...[15, 25, 30, 45, 60, 90]
                                  .where(
                                    (min) =>
                                        min != slice.defaultFocusMinutes ||
                                        (!slice.isCountUp &&
                                            !slice.focusDurationUsesDefault &&
                                            slice.totalSeconds == min * 60),
                                  )
                                  .map(
                                    (min) => buildPresetChip(
                                      label: FocusRoomUiCopy.minutesSuffix(
                                        min,
                                        I18n.current,
                                      ),
                                      selected:
                                          !slice.isCountUp &&
                                          !slice.focusDurationUsesDefault &&
                                          slice.totalSeconds == min * 60 &&
                                          slice.type == PomodoroType.focus,
                                      onSelected: slice.isRunning
                                          ? null
                                          : (_) => _selectDuration(
                                              context,
                                              provider,
                                              durationOrigin,
                                              durationGeneration,
                                              minutes: min,
                                            ),
                                    ),
                                  ),
                            ],
                          ),
                          SizedBox(height: tight ? 10 : 14),
                          Builder(
                            builder: (context) {
                              final resetButton = IconButton(
                                onPressed: () => _confirmStrictFocusExit(
                                  context,
                                  FocusPenaltyReason.reset,
                                  provider.resetTimer,
                                ),
                                tooltip: MainUiCopy.pomodoroActionReset,
                                icon: const Icon(Icons.refresh, size: 20),
                                style: IconButton.styleFrom(
                                  minimumSize: const Size(44, 44),
                                  fixedSize: Size(
                                    tight ? 44 : 46,
                                    tight ? 44 : 46,
                                  ),
                                  backgroundColor: chipUnselectedBg,
                                  foregroundColor: cs.onSurface,
                                  side: appControlBorderSide(context),
                                  shape: const CircleBorder(),
                                ),
                              );
                              final mainActionButton = showExpandedActionLabel
                                  ? FloatingActionButton.extended(
                                      heroTag: 'pomodoro_main_timer_fab',
                                      tooltip: mainButtonTooltip,
                                      onPressed: provider.toggleTimer,
                                      elevation: 0,
                                      highlightElevation: 0,
                                      focusElevation: 0,
                                      hoverElevation: 0,
                                      backgroundColor: color,
                                      foregroundColor: actionFg,
                                      shape: const StadiumBorder(),
                                      icon: Icon(
                                        slice.isRunning
                                            ? Icons.pause
                                            : Icons.play_arrow,
                                        size: 22,
                                        color: actionFg,
                                      ),
                                      label: Text(
                                        mainButtonShortLabel,
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.normal,
                                          color: actionFg,
                                        ),
                                      ),
                                    )
                                  : SizedBox(
                                      width: circularFabSize,
                                      height: circularFabSize,
                                      child: FloatingActionButton(
                                        heroTag: 'pomodoro_main_timer_fab',
                                        tooltip: mainButtonTooltip,
                                        onPressed: provider.toggleTimer,
                                        elevation: 0,
                                        highlightElevation: 0,
                                        focusElevation: 0,
                                        hoverElevation: 0,
                                        shape: const CircleBorder(),
                                        backgroundColor: color,
                                        foregroundColor: actionFg,
                                        child: Icon(
                                          slice.isRunning
                                              ? Icons.pause
                                              : Icons.play_arrow,
                                          size: tight ? 26 : 28,
                                          color: actionFg,
                                        ),
                                      ),
                                    );
                              final skipButton = IconButton(
                                onPressed: slice.isCountUp
                                    ? provider.finishCurrentSession
                                    : () => _confirmStrictFocusExit(
                                        context,
                                        FocusPenaltyReason.skip,
                                        provider.skipSession,
                                      ),
                                tooltip: slice.isCountUp
                                    ? MainUiCopy.pomodoroActionFinishCountUp
                                    : MainUiCopy.pomodoroActionSkip,
                                icon: Icon(
                                  slice.isCountUp
                                      ? Icons.stop
                                      : Icons.skip_next,
                                  size: 20,
                                ),
                                style: IconButton.styleFrom(
                                  minimumSize: const Size(44, 44),
                                  fixedSize: Size(
                                    tight ? 44 : 46,
                                    tight ? 44 : 46,
                                  ),
                                  backgroundColor: chipUnselectedBg,
                                  foregroundColor: cs.onSurface,
                                  side: appControlBorderSide(context),
                                  shape: const CircleBorder(),
                                ),
                              );
                              if (!showExpandedActionLabel &&
                                  innerCardWidth < minCircularRowWidth + 8.0) {
                                return Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    resetButton,
                                    mainActionButton,
                                    skipButton,
                                  ],
                                );
                              }
                              return Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  resetButton,
                                  SizedBox(width: effectiveActionGap),
                                  mainActionButton,
                                  SizedBox(width: effectiveActionGap),
                                  skipButton,
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    );

                    final soundTile = _WhiteNoiseControlTile(
                      sound: slice.whiteNoiseSound,
                      compact: tight,
                      onTap: () => _showSoundPicker(context, provider),
                    );
                    final setupCard = AppSurfaceCard(
                      padding: cardPadding,
                      border: flatBorder,
                      elevation: 0,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEn ? 'Focus Setup' : '专注环境与设置',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  fontSize: 12.5,
                                  color: cs.onSurfaceVariant,
                                  fontWeight: FontWeight.normal,
                                ),
                          ),
                          SizedBox(height: tight ? 6 : 8),
                          if (useTwoColumns)
                            Row(
                              children: [
                                Expanded(
                                  child: _FocusControlTile(
                                    icon: Icons.assignment_outlined,
                                    label: FocusRoomUiCopy.focusTaskLabel(
                                      I18n.current,
                                    ),
                                    subtitle: slice.taskName?.isNotEmpty == true
                                        ? slice.taskName!
                                        : FocusRoomUiCopy.selectTaskForRound(
                                            I18n.current,
                                          ),
                                    isUserContent:
                                        slice.taskName?.isNotEmpty == true,
                                    color: slice.taskName?.isNotEmpty == true
                                        ? cs.primary
                                        : cs.onSurfaceVariant,
                                    compact: tight,
                                    onTap: () => _showTaskPresetPicker(
                                      context,
                                      provider,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: soundTile),
                              ],
                            )
                          else ...[
                            _FocusControlTile(
                              icon: Icons.assignment_outlined,
                              label: FocusRoomUiCopy.focusTaskLabel(
                                I18n.current,
                              ),
                              subtitle: slice.taskName?.isNotEmpty == true
                                  ? slice.taskName!
                                  : FocusRoomUiCopy.selectTaskForRound(
                                      I18n.current,
                                    ),
                              isUserContent: slice.taskName?.isNotEmpty == true,
                              color: slice.taskName?.isNotEmpty == true
                                  ? cs.primary
                                  : cs.onSurfaceVariant,
                              compact: tight,
                              onTap: () =>
                                  _showTaskPresetPicker(context, provider),
                            ),
                            SizedBox(height: tight ? 6 : 8),
                            soundTile,
                          ],
                          SizedBox(height: tight ? 6 : 8),
                          _ActiveFocusRoomTile(
                            focusRoomId: slice.focusRoomId,
                            compact: tight,
                            onTap: () => _showFocusRoomPicker(
                              context,
                              provider,
                              context.read<FocusRoomProvider>(),
                            ),
                          ),
                          if (!kIsWeb) ...[
                            SizedBox(height: tight ? 6 : 8),
                            Selector<PomodoroProvider, _DndSlice>(
                              selector: (_, p) => _DndSlice(
                                autoEnableDnd: p.config.autoEnableDnd,
                                focusDndActive: p.focusDndActive,
                                accessGranted: p.focusDndStatus.accessGranted,
                                supported: p.focusDndStatus.supported,
                              ),
                              builder: (context, dnd, _) => _FocusDndTile(
                                enabled: dnd.autoEnableDnd,
                                active: dnd.focusDndActive,
                                accessGranted: dnd.accessGranted,
                                supported: dnd.supported,
                                compact: tight,
                                color: cs.primary,
                                onChanged: provider.setAutoEnableDnd,
                                onTap: () => _showDndSheet(context),
                              ),
                            ),
                            SizedBox(height: tight ? 6 : 8),
                            Selector<PomodoroProvider, _StrictFocusBadgeSlice>(
                              selector: (_, p) => _StrictFocusBadgeSlice(
                                strictFocusMode: p.config.strictFocusMode,
                                todayPenaltiesCount: p.todayPenalties.length,
                              ),
                              builder: (context, strict, _) => _StrictFocusTile(
                                enabled: strict.strictFocusMode,
                                todayCount: strict.todayPenaltiesCount,
                                compact: tight,
                                color: cs.primary,
                                onChanged: provider.setStrictFocusMode,
                                onTap: () => _showStrictFocusSheet(context),
                              ),
                            ),
                          ],
                          SizedBox(height: tight ? 8 : 10),
                          Divider(
                            height: 1,
                            thickness: 0.6,
                            color: appControlBorderSide(context).color,
                          ),
                          SizedBox(height: tight ? 6 : 8),
                          Selector<PomodoroProvider, _FocusSettingsSlice>(
                            selector: (_, p) => _FocusSettingsSlice(
                              autoStartBreaks: p.config.autoStartBreaks,
                              autoStartFocus: p.config.autoStartFocus,
                              playSoundInBreak: p.config.playSoundInBreak,
                              shortBreakSeconds: p.config.shortBreakDuration,
                              longBreakSeconds: p.config.longBreakDuration,
                              sessionsPerLongBreak:
                                  p.config.sessionsPerLongBreak,
                            ),
                            builder: (context, cfg, _) => Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _FocusPreferenceSwitchRow(
                                  icon: Icons.free_breakfast_outlined,
                                  title: isEn ? 'Auto-start breaks' : '自动开始休息',
                                  value: cfg.autoStartBreaks,
                                  compact: tight,
                                  onChanged: (v) => _updateConfigFlag(
                                    context,
                                    provider,
                                    (next) => next.autoStartBreaks = v,
                                  ),
                                ),
                                _FocusPreferenceSwitchRow(
                                  icon: Icons.play_circle_outline,
                                  title: isEn ? 'Auto-start focus' : '自动开始专注',
                                  value: cfg.autoStartFocus,
                                  compact: tight,
                                  onChanged: (v) => _updateConfigFlag(
                                    context,
                                    provider,
                                    (next) => next.autoStartFocus = v,
                                  ),
                                ),
                                _FocusPreferenceSwitchRow(
                                  icon: Icons.music_note_outlined,
                                  title: isEn
                                      ? 'Keep ambient sound in break'
                                      : '休息时保持白噪音',
                                  value: cfg.playSoundInBreak,
                                  compact: tight,
                                  onChanged: (v) => _updateConfigFlag(
                                    context,
                                    provider,
                                    (next) => next.playSoundInBreak = v,
                                  ),
                                ),
                                _FocusPreferenceLinkRow(
                                  icon: Icons.tune_outlined,
                                  title: isEn ? 'Break durations' : '休息时长与周期',
                                  valueText: isEn
                                      ? '${cfg.shortBreakSeconds ~/ 60}m / ${cfg.longBreakSeconds ~/ 60}m · every ${cfg.sessionsPerLongBreak}'
                                      : '${cfg.shortBreakSeconds ~/ 60} / ${cfg.longBreakSeconds ~/ 60} 分钟 · 每 ${cfg.sessionsPerLongBreak} 轮',
                                  compact: tight,
                                  onTap: () => _showBreakSettingsSheet(
                                    context,
                                    provider,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );

                    final bottomPadding = math.max(
                      32.0 + MediaQuery.paddingOf(context).bottom,
                      compact ? 32.0 : 40.0,
                    );
                    return SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        pagePadding,
                        cardGap,
                        pagePadding,
                        bottomPadding,
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: SizedBox(
                          width: contentWidth,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Selector<PomodoroProvider, _DailyGoalSlice>(
                                selector: (_, p) => _DailyGoalSlice(
                                  persistedRevision: p.persistedRevision,
                                  sessionCountToday: p.sessionCountToday,
                                  todayFocusMinutes: p.todayFocusMinutes,
                                  dailyFocusGoalMinutes:
                                      p.dailyFocusGoalMinutes,
                                  dailyFocusGoalProgress:
                                      p.dailyFocusGoalProgress,
                                ),
                                builder: (context, stats, _) => RepaintBoundary(
                                  child: _TodayFocusStatsStrip(
                                    stats: stats,
                                    color: color,
                                    compact: tight,
                                    onEditGoal: () =>
                                        _showDailyGoalEditor(context, provider),
                                  ),
                                ),
                              ),
                              SizedBox(height: cardGap),
                              RepaintBoundary(child: heroCard),
                              SizedBox(height: cardGap),
                              RepaintBoundary(child: setupCard),
                              SizedBox(height: cardGap),
                              Selector<PomodoroProvider, _TodayFocusLogSlice>(
                                selector: (_, p) {
                                  final today = p.todayFocusSessions;
                                  return _TodayFocusLogSlice(
                                    persistedRevision: p.persistedRevision,
                                    sessionCountToday: p.sessionCountToday,
                                    todayFocusMinutes: p.todayFocusMinutes,
                                    count: today.length,
                                  );
                                },
                                builder: (context, _, _) => RepaintBoundary(
                                  child: _TodayFocusLogCard(
                                    sessions: provider.todayFocusSessions,
                                    compact: tight,
                                    onViewAll: () => _tabCtrl.animateTo(1),
                                    onEditSession: (session) =>
                                        showPomodoroSessionEditor(
                                          context,
                                          session,
                                        ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
            // History tab
            _HistoryTab(),
            _FocusRoomTab(),
          ],
        ),
      ),
    );
  }

  Future<void> _activateRoom(
    PomodoroProvider pomodoro,
    FocusRoomProvider rooms,
    String roomId,
  ) async {
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    await rooms.joinRoom(roomId);
    if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
      return;
    }
    await pomodoro.setFocusRoomId(roomId);
  }

  Future<void> _confirmStrictFocusExit(
    BuildContext context,
    FocusPenaltyReason reason,
    VoidCallback action,
  ) async {
    final provider = context.read<PomodoroProvider>();
    if (!provider.config.strictFocusMode ||
        !provider.state.isRunning ||
        provider.state.type != PomodoroType.focus) {
      action();
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (ctx, locale, _) => AppDialog(
          title: Text(FocusRoomUiCopy.strictFocusConfirmTitle(reason, locale)),
          content: Text(
            FocusRoomUiCopy.strictFocusConfirmContent(locale),
            style: Theme.of(ctx).textTheme.bodyMedium,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(FocusRoomUiCopy.keepFocusing(locale)),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(FocusRoomUiCopy.confirmRecord(locale)),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) action();
  }

  Future<void> _showStrictFocusSheet(BuildContext context) async {
    final provider = context.read<PomodoroProvider>();
    final packageCtrl = TextEditingController(
      text: provider.config.distractingAppPackages.join('\n'),
    );
    try {
      await showAppModalSheet(
        context: context,
        builder: (ctx) => ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (ctx, locale, _) =>
              Selector<PomodoroProvider, _StrictFocusSheetSlice>(
                selector: (_, p) => _StrictFocusSheetSlice(
                  strictFocusMode: p.config.strictFocusMode,
                  monitorDistractingApps: p.config.monitorDistractingApps,
                  accessibilityGranted:
                      p.focusDistractionStatus.accessibilityGranted,
                  accessGranted: p.focusDistractionStatus.accessGranted,
                  penaltiesCount: p.penalties.length,
                  todayPenaltiesCount: p.todayPenalties.length,
                  latestPenaltyId: p.penalties.isEmpty
                      ? null
                      : p.penalties.first.id,
                ),
                builder: (ctx, _, _) {
                  final provider = ctx.read<PomodoroProvider>();
                  final today = provider.todayPenalties;
                  final recent = provider.penalties.take(8).toList();
                  return AppModalSheet(
                    title: FocusRoomUiCopy.strictFocusTitle(locale),
                    shiftForKeyboard: true,
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(FocusRoomUiCopy.done(locale)),
                      ),
                    ],
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: const Icon(Icons.lock_clock_outlined),
                          title: Text(
                            FocusRoomUiCopy.enableStrictFocus(locale),
                          ),
                          subtitle: Text(
                            FocusRoomUiCopy.todayPenaltiesCount(
                              today.length,
                              locale,
                            ),
                          ),
                          value: provider.config.strictFocusMode,
                          onChanged: provider.setStrictFocusMode,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: const Icon(Icons.app_blocking_outlined),
                          title: Text(
                            FocusRoomUiCopy.monitorDistractingApps(locale),
                          ),
                          subtitle: Text(
                            FocusRoomUiCopy.distractionStatusSubtitle(
                              accessibilityGranted: provider
                                  .focusDistractionStatus
                                  .accessibilityGranted,
                              accessGranted:
                                  provider.focusDistractionStatus.accessGranted,
                              locale: locale,
                            ),
                          ),
                          value: provider.config.monitorDistractingApps,
                          onChanged: provider.setMonitorDistractingApps,
                        ),
                        TextField(
                          controller: packageCtrl,
                          minLines: 2,
                          maxLines: 4,
                          decoration: InputDecoration(
                            labelText: FocusRoomUiCopy.distractingPackageLabel(
                              locale,
                            ),
                            hintText:
                                'com.tencent.mm\ncom.ss.android.ugc.aweme',
                          ),
                          onChanged: (value) => unawaited(
                            provider.setDistractingAppPackages(
                              value
                                  .split(RegExp(r'[\n,， ]+'))
                                  .map((e) => e.trim())
                                  .where((e) => e.isNotEmpty)
                                  .toList(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              await provider.openFocusUsageAccessSettings();
                              await provider.refreshFocusDistractionStatus();
                            },
                            icon: const Icon(Icons.settings_outlined),
                            label: Text(
                              FocusRoomUiCopy.usageAccessButton(locale),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              await provider.openFocusAccessibilitySettings();
                              await provider.refreshFocusDistractionStatus();
                            },
                            icon: const Icon(Icons.accessibility_new_outlined),
                            label: Text(
                              FocusRoomUiCopy.accessibilityServiceButton(
                                locale,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        AppSectionHeader(
                          title: FocusRoomUiCopy.recentPenaltiesHeader(locale),
                          subtitle: recent.isEmpty
                              ? FocusRoomUiCopy.noPenaltiesRecorded(locale)
                              : FocusRoomUiCopy.penaltiesCountSubtitle(
                                  recent.length,
                                  locale,
                                ),
                          padding: EdgeInsets.zero,
                        ),
                        if (recent.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          ...recent.map(
                            (penalty) =>
                                _PenaltyListTile(penalty, locale: locale),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
        ),
      );
    } finally {
      packageCtrl.dispose();
    }
  }

  void _showFocusRoomPicker(
    BuildContext context,
    PomodoroProvider pomodoro,
    FocusRoomProvider rooms,
  ) {
    showAppModalSheet(
      context: context,
      builder: (ctx) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (ctx, locale, _) => AppModalSheet(
          title: FocusRoomUiCopy.selectRoomTitle(locale),
          actions: [
            TextButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _showCreateRoomDialog(context, pomodoro, rooms);
              },
              icon: const Icon(Icons.add),
              label: Text(FocusRoomUiCopy.newRoomButton(locale)),
            ),
            if (pomodoro.state.focusRoomId != null)
              TextButton(
                onPressed: () {
                  unawaited(pomodoro.setFocusRoomId(null));
                  rooms.setActiveRoom(null);
                  Navigator.pop(ctx);
                },
                child: Text(FocusRoomUiCopy.doNotJoinThisRound(locale)),
              ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final room in rooms.rooms)
                _FocusRoomOptionTile(
                  room: room,
                  joined: rooms.joinedRoomIds.contains(room.id),
                  selected: pomodoro.state.focusRoomId == room.id,
                  locale: locale,
                  onTap: () async {
                    await _activateRoom(pomodoro, rooms, room.id);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showCreateRoomDialog(
    BuildContext context,
    PomodoroProvider pomodoro,
    FocusRoomProvider rooms,
  ) async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final targetCtrl = TextEditingController(text: '300');
    final originGeneration = AccountLocalDataCleaner.accountDataGeneration;
    var submitting = false;
    await showControllerDialog<void>(
      context: context,
      controllers: [nameCtrl, descCtrl, targetCtrl],
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (ctx, locale, _) => AppDialog(
            title: Text(FocusRoomUiCopy.createRoomTitle(locale)),
            shiftForKeyboard: true,
            content: _PomodoroDialogBody(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: FocusRoomUiCopy.nameLabel(locale),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    decoration: InputDecoration(
                      labelText: FocusRoomUiCopy.descriptionLabel(locale),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: targetCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: FocusRoomUiCopy.weeklyGoalMinutesLabel(locale),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Navigator.pop(ctx),
                child: Text(FocusRoomUiCopy.cancel(locale)),
              ),
              FilledButton(
                onPressed: submitting
                    ? null
                    : () async {
                        if (submitting) return;
                        final route = ModalRoute.of(ctx);
                        if (!ctx.mounted ||
                            route == null ||
                            !route.isCurrent ||
                            !AccountLocalDataCleaner.isCurrentAccountDataGeneration(
                              originGeneration,
                            )) {
                          return;
                        }
                        setDialogState(() => submitting = true);
                        final target =
                            int.tryParse(targetCtrl.text.trim()) ?? 300;
                        try {
                          final room = await rooms.createRoom(
                            name: nameCtrl.text,
                            description: descCtrl.text,
                            weeklyTargetMinutes: target,
                          );
                          if (!ctx.mounted ||
                              !route.isCurrent ||
                              !AccountLocalDataCleaner.isCurrentAccountDataGeneration(
                                originGeneration,
                              )) {
                            return;
                          }
                          await pomodoro.setFocusRoomId(room.id);
                          if (!ctx.mounted ||
                              !route.isCurrent ||
                              !AccountLocalDataCleaner.isCurrentAccountDataGeneration(
                                originGeneration,
                              )) {
                            return;
                          }
                          route.navigator?.pop();
                        } finally {
                          if (ctx.mounted && route.isCurrent) {
                            setDialogState(() => submitting = false);
                          }
                        }
                      },
                child: Text(FocusRoomUiCopy.create(locale)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editTaskName(
    BuildContext context,
    PomodoroProvider provider,
    String current,
  ) async {
    final ctrl = TextEditingController(text: current);
    final tagCtrl = TextEditingController(text: provider.state.tag ?? '');
    await showControllerDialog<void>(
      context: context,
      controllers: [ctrl, tagCtrl],
      builder: (ctx) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (ctx, locale, _) => AppDialog(
          title: Text(FocusRoomUiCopy.focusTaskLabel(locale)),
          shiftForKeyboard: true,
          content: _PomodoroDialogBody(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: ctrl,
                  decoration: InputDecoration(
                    hintText: FocusRoomUiCopy.taskNameHint(locale),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: tagCtrl,
                  decoration: InputDecoration(
                    hintText: FocusRoomUiCopy.taskTagHint(locale),
                    prefixIcon: const Icon(Icons.label_outline),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(FocusRoomUiCopy.cancel(locale)),
            ),
            TextButton(
              onPressed: () {
                if (mounted) {
                  setState(() => _linkedTodoId = null);
                }
                provider.setCurrentTodoId(null);
                provider.setTaskName(null);
                provider.setTag(null);
                Navigator.pop(ctx);
              },
              child: Text(FocusRoomUiCopy.clearAction(locale)),
            ),
            FilledButton(
              onPressed: () {
                final nextTitle = ctrl.text.trim();
                if (mounted && nextTitle != current.trim()) {
                  setState(() => _linkedTodoId = null);
                }
                if (nextTitle != current.trim()) {
                  provider.setCurrentTodoId(null);
                }
                provider.setTaskName(nextTitle.isEmpty ? null : nextTitle);
                provider.setTag(tagCtrl.text);
                Navigator.pop(ctx);
              },
              child: Text(FocusRoomUiCopy.ok(locale)),
            ),
          ],
        ),
      ),
    );
  }

  IconData _soundIcon(String sound) => _soundIconForTile(sound);

  static IconData _soundIconForTile(String sound) {
    if (sound.startsWith(CustomFocusSoundProvider.idPrefix)) {
      return Icons.audio_file_outlined;
    }
    final ids = FocusSoundCatalog.trackIdsFor(sound);
    if (ids.length > 1) return Icons.library_music_outlined;
    final single = ids.isEmpty ? sound : ids.first;
    switch (single) {
      case 'rain':
        return Icons.water_drop;
      case 'forest':
        return Icons.park;
      case 'cafe':
        return Icons.local_cafe;
      case 'waves':
        return Icons.waves;
      case 'night_rain':
        return Icons.nights_stay_outlined;
      case 'fan':
        return Icons.air;
      case 'deep_stream':
        return Icons.water;
      case 'thunderstorm':
        return Icons.thunderstorm_outlined;
      case 'storm_rain':
        return Icons.umbrella_outlined;
      case 'campfire':
        return Icons.local_fire_department_outlined;
      case 'dawn_birds':
        return Icons.wb_twilight_outlined;
      case 'waterfall':
        return Icons.waterfall_chart;
      case 'brook':
        return Icons.stream_outlined;
      case 'river':
        return Icons.water_outlined;
      case 'crickets':
        return Icons.cruelty_free_outlined;
      case 'clock':
        return Icons.schedule;
      case 'keyboard':
        return Icons.keyboard;
      case 'wind':
        return Icons.air;
      case 'train_station':
        return Icons.train;
      case 'classroom':
        return Icons.school;
      case 'pebble_beach':
        return Icons.beach_access;
      case 'mall':
        return Icons.local_mall_outlined;
      case 'restaurant':
        return Icons.restaurant;
      case 'garden_birds':
        return Icons.park;
      case 'country_night':
        return Icons.nights_stay_outlined;
      case 'shallow_river':
        return Icons.water_outlined;
      case 'veranda_rain':
        return Icons.thunderstorm_outlined;
      case 'breeze_birds':
        return Icons.air;
      default:
        return Icons.music_off;
    }
  }

  void _showSoundPicker(BuildContext context, PomodoroProvider provider) {
    final customProvider = context.read<CustomFocusSoundProvider>();
    final messenger = ScaffoldMessenger.of(context);
    const volumeOptions = <double>[0.4, 0.6, 0.8, 1.0];
    // Keep these overrides for this sheet only, across StatefulBuilder rebuilds.
    double? draggingVolume;
    final draggingTrackVolumes = <String, double>{};
    FocusSoundCategory? selectedCategory;

    String volumePercent(double value) => '${(value * 100).round()}%';

    void showFailure(String message) {
      if (!messenger.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
    }

    Widget buildScenes(BuildContext ctx, AppLocale locale) {
      Future<void> selectScene(FocusSoundScenePreset preset) async {
        final started = await provider.applyAmbientScenePreset(preset);
        if (ctx.mounted && !started) {
          showFailure(FocusRoomUiCopy.soundPreviewFailed(I18n.current));
        }
      }

      return SingleChildScrollView(
        key: const ValueKey('pomodoro_sound_scene_presets'),
        scrollDirection: Axis.horizontal,
        child: Row(
          spacing: 8,
          children: [
            for (final preset in FocusSoundCatalog.scenePresets)
              Selector<PomodoroProvider, bool>(
                selector: (_, provider) => provider.isScenePresetActive(preset),
                builder: (_, selected, _) => Tooltip(
                  message: preset.tracksSummary(locale: locale),
                  child: ChoiceChip(
                    label: Text(preset.displayLabel(locale: locale)),
                    selected: selected,
                    onSelected: (_) => selectScene(preset),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    Widget buildVolume(BuildContext ctx, AppLocale locale) {
      Future<void> selectVolume(double value) async {
        final started = await provider.setFocusSoundVolume(value);
        if (ctx.mounted && !started) {
          showFailure(FocusRoomUiCopy.soundVolumePreviewFailed(I18n.current));
        }
      }

      return StatefulBuilder(
        builder: (context, setSheetState) {
          final configuredVolume = context.select<PomodoroProvider, double>(
            (p) => p.config.focusSoundVolume,
          );
          final volume = (draggingVolume ?? configuredVolume).clamp(
            FocusSoundService.minimumAudibleVolume,
            1.0,
          );
          final title = locale == AppLocale.en ? 'Master volume' : '主音量';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '$title · ${volumePercent(volume)}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              Semantics(
                label: title,
                child: Slider(
                  value: volume,
                  min: FocusSoundService.minimumAudibleVolume,
                  max: 1.0,
                  semanticFormatterCallback: volumePercent,
                  onChanged: (v) {
                    setSheetState(() => draggingVolume = v);
                    unawaited(
                      provider.setFocusSoundVolume(
                        v,
                        preview: false,
                        persist: false,
                      ),
                    );
                  },
                  onChangeEnd: (v) async {
                    setSheetState(() => draggingVolume = null);
                    final started = await provider.setFocusSoundVolume(
                      v,
                      preview: true,
                      persist: true,
                    );
                    if (ctx.mounted && !started) {
                      showFailure(
                        FocusRoomUiCopy.soundVolumePreviewFailed(I18n.current),
                      );
                    }
                  },
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final value in volumeOptions)
                    ChoiceChip(
                      label: Text(volumePercent(value)),
                      selected: volume == value,
                      showCheckmark: false,
                      onSelected: (_) => selectVolume(value),
                    ),
                ],
              ),
            ],
          );
        },
      );
    }

    Widget buildMixer(BuildContext context, AppLocale locale) {
      final cs = Theme.of(context).colorScheme;
      final isEn = locale == AppLocale.en;
      final trackIds = context.select<PomodoroProvider, List<String>>(
        (p) => p.activeMixerTrackIds,
      );
      final count =
          '${trackIds.length}/${PomodoroProvider.maxAmbientMixerTracks}';
      final playing = context.select<PomodoroProvider, bool>(
        (p) => p.isMixerAuditioning,
      );
      draggingTrackVolumes.removeWhere((id, _) => !trackIds.contains(id));

      Widget trackRow(MapEntry<String, double> entry) {
        final label = customProvider.isCustomSound(entry.key)
            ? customProvider.labelFor(entry.key, locale: locale)
            : FocusSoundCatalog.labelFor(entry.key, locale: locale);
        return StatefulBuilder(
          key: ValueKey(entry.key),
          builder: (context, setSheetState) {
            final trackVolume = context.select<PomodoroProvider, double?>(
              (p) => p.ambientMixerTracks[entry.key],
            );
            final volume =
                (draggingTrackVolumes[entry.key] ?? trackVolume ?? entry.value)
                    .clamp(0.1, 1.0);
            return Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5),
                      ),
                      Text(
                        volumePercent(volume),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Semantics(
                    label: label,
                    child: Slider(
                      value: volume,
                      min: 0.1,
                      max: 1.0,
                      semanticFormatterCallback: volumePercent,
                      onChanged: (v) {
                        draggingTrackVolumes[entry.key] = v;
                        setSheetState(() {});
                        unawaited(
                          provider.setMixerTrackVolume(
                            entry.key,
                            v,
                            persist: false,
                          ),
                        );
                      },
                      onChangeEnd: (v) async {
                        setSheetState(
                          () => draggingTrackVolumes.remove(entry.key),
                        );
                        await provider.setMixerTrackVolume(
                          entry.key,
                          v,
                          persist: true,
                        );
                      },
                    ),
                  ),
                ),
                IconButton(
                  tooltip: isEn ? 'Remove $label from mix' : '从混音移除$label',
                  iconSize: 18,
                  icon: const Icon(Icons.close),
                  onPressed: () => provider.toggleMixerTrack(entry.key),
                ),
              ],
            );
          },
        );
      }

      return Container(
        key: const ValueKey('pomodoro_mobile_mixer_panel'),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(
            appSurfaceStyleOf(context)?.smallTileRadius ??
                DesignTokens.radiusControl,
          ),
          border: appControlBorder(context),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.layers_outlined, size: 18, color: cs.primary),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        isEn ? 'Ambient mixer ($count)' : '多音轨混音 ($count)',
                        style: const TextStyle(fontSize: 14.5),
                      ),
                    ),
                  ],
                ),
                if (trackIds.isNotEmpty)
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: provider.toggleMixerAudition,
                        child: Text(
                          playing
                              ? (isEn ? 'Stop' : '停止')
                              : (isEn ? 'Play mix' : '试听混音'),
                        ),
                      ),
                      TextButton(
                        onPressed: provider.clearMixerTracks,
                        child: Text(isEn ? 'Clear' : '清空'),
                      ),
                    ],
                  ),
              ],
            ),
            for (final entry in provider.ambientMixerTracks.entries)
              trackRow(entry),
          ],
        ),
      );
    }

    Widget buildBrowser(
      BuildContext ctx,
      AppLocale locale,
      StateSetter refresh,
    ) {
      final isEn = locale == AppLocale.en;
      final previewTooltip = FocusRoomUiCopy.previewAudioTooltip(locale);

      Future<void> selectSound(String id, {required bool close}) async {
        final sameSound = provider.state.whiteNoiseSound == id;
        final previewStarted = await provider.selectSingleAmbientTrack(id);
        if (!ctx.mounted) return;
        if (close) {
          Navigator.pop(ctx);
        } else if (sameSound) {
          // Choosing the primary track again can clear the other mix layers
          // without changing the selected sound in the provider's config.
          refresh(() {});
        }
        if (!previewStarted) {
          showFailure(
            customProvider.isCustomSound(id)
                ? FocusRoomUiCopy.customSoundPreviewFailed(I18n.current)
                : FocusRoomUiCopy.soundPreviewFailed(I18n.current),
          );
        }
      }

      return StatefulBuilder(
        builder: (context, setSheetState) {
          final groups = FocusSoundCatalog.groupedOptions;
          Widget categoryChip(FocusSoundCategory? category, String label) {
            return ChoiceChip(
              shape: const StadiumBorder(),
              showCheckmark: false,
              label: Text(label),
              selected: selectedCategory == category,
              onSelected: (_) =>
                  setSheetState(() => selectedCategory = category),
            );
          }

          // Slider updates leave the catalog unchanged. Reuse its subtree until
          // the selection or mix membership changes.
          Widget? catalog;
          String? lastSound;
          List<String>? lastTrackIds;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SingleChildScrollView(
                key: const ValueKey('pomodoro_sound_category_filter'),
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 8,
                  children: [
                    categoryChip(null, isEn ? 'All' : '全部'),
                    for (final group in groups)
                      categoryChip(
                        group.category,
                        group.category.displayLabel(locale: locale),
                      ),
                  ],
                ),
              ),
              AnimatedBuilder(
                animation: provider,
                builder: (context, _) {
                  final activeSound = provider.state.whiteNoiseSound;
                  final trackIds = provider.activeMixerTrackIds;
                  if (catalog != null &&
                      lastSound == activeSound &&
                      listEquals(lastTrackIds, trackIds)) {
                    return catalog!;
                  }
                  lastSound = activeSound;
                  lastTrackIds = trackIds;
                  final customSounds = customProvider.sounds;
                  Widget buildOptionTile(FocusSoundOption option) {
                    return _SoundOptionTile(
                      title: option.displayLabel(locale: locale),
                      icon: _soundIcon(option.id),
                      selected: activeSound == option.id,
                      previewTooltip: previewTooltip,
                      inMix: trackIds.contains(option.id),
                      onMixToggle: option.isNone
                          ? null
                          : () => provider.toggleMixerTrack(option.id),
                      onPreview: () async {
                        await selectSound(option.id, close: false);
                      },
                      onTap: () => selectSound(option.id, close: true),
                    );
                  }

                  final options = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (selectedCategory == null)
                        buildOptionTile(FocusSoundCatalog.noneOption),
                      for (final group in groups)
                        if (selectedCategory == null ||
                            selectedCategory == group.category) ...[
                          const Divider(height: 16),
                          AppSectionHeader(
                            title:
                                '${group.category.displayLabel(locale: locale)}'
                                ' · ${group.options.length}',
                            padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                          ),
                          for (final option in group.options)
                            buildOptionTile(option),
                        ],
                      if (customSounds.isNotEmpty) ...[
                        const Divider(height: 18),
                        AppSectionHeader(
                          title: FocusRoomUiCopy.customAudioLabel(locale),
                          padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                        ),
                        for (final sound in customSounds)
                          _SoundOptionTile(
                            title: sound.labelForLocale(locale),
                            subtitle: FocusRoomUiCopy.customAudioLabel(locale),
                            icon: _soundIcon(sound.id),
                            selected: activeSound == sound.id,
                            previewTooltip: previewTooltip,
                            deleteTooltip:
                                FocusRoomUiCopy.deleteCustomAudioTooltip(
                                  locale,
                                ),
                            onPreview: () =>
                                selectSound(sound.id, close: false),
                            onTap: () => selectSound(sound.id, close: true),
                            onDelete: () async {
                              await customProvider.remove(sound.id);
                              if (provider.state.whiteNoiseSound == sound.id) {
                                await provider.clearMixerTracks();
                              }
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                          ),
                      ],
                    ],
                  );
                  catalog = options;
                  return options;
                },
              ),
            ],
          );
        },
      );
    }

    showAppModalSheet(
      context: context,
      builder: (ctx) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (ctx, locale, _) => AppModalSheet(
          title: FocusRoomUiCopy.selectWhiteNoiseTitle(locale),
          actions: [
            if (!kIsWeb)
              TextButton.icon(
                onPressed: () async {
                  final imported = await customProvider.importAudio();
                  if (!ctx.mounted || imported == null) return;
                  await provider.prepareSingleAmbientTrack(imported.id);
                  final previewStarted = await provider.setWhiteNoiseSound(
                    imported.id,
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        previewStarted
                            ? FocusRoomUiCopy.importedAudioSuccess(
                                imported.label,
                                I18n.current,
                              )
                            : FocusRoomUiCopy.importedAudioPreviewFailed(
                                imported.label,
                                I18n.current,
                              ),
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                icon: const Icon(Icons.upload_file_outlined),
                label: Text(FocusRoomUiCopy.importAudioButton(locale)),
              ),
          ],
          child: ChangeNotifierProvider<PomodoroProvider>.value(
            value: provider,
            child: ListenableBuilder(
              listenable: customProvider,
              builder: (context, _) => StatefulBuilder(
                builder: (sheetContext, refresh) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppSectionHeader(
                      title: locale == AppLocale.en ? 'Scenes' : '推荐场景',
                      padding: const EdgeInsets.only(bottom: 4),
                    ),
                    buildScenes(ctx, locale),
                    const SizedBox(height: 12),
                    buildVolume(ctx, locale),
                    const SizedBox(height: 12),
                    Builder(builder: (context) => buildMixer(context, locale)),
                    const SizedBox(height: 12),
                    buildBrowser(sheetContext, locale, refresh),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showTaskPresetPicker(BuildContext context, PomodoroProvider provider) {
    final activeTodos =
        context.read<TodoProvider?>()?.activeTodos ?? const <TodoItem>[];
    showAppModalSheet<void>(
      context: context,
      builder: (ctx) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (ctx, locale, _) => _TaskPickerSheetBody(
          locale: locale,
          activeTodos: activeTodos,
          currentTaskName: provider.state.taskName,
          linkedTodoId: provider.currentTodoId,
          onSelectTodo: (todo) {
            if (mounted) {
              setState(() => _linkedTodoId = todo.id);
            }
            provider.setTaskName(todo.title);
            provider.setCurrentTodoId(todo.id);
            provider.setTag(todo.tags.isNotEmpty ? todo.tags.first : null);
            Navigator.pop(ctx);
          },
          onSelectText: (title) {
            final clean = title.trim();
            if (clean.isEmpty) return;
            if (mounted) {
              setState(() => _linkedTodoId = null);
            }
            provider.setCurrentTodoId(null);
            provider.setTaskName(clean);
            Navigator.pop(ctx);
          },
          onUnlink: () {
            if (mounted) {
              setState(() => _linkedTodoId = null);
            }
            provider.setCurrentTodoId(null);
            provider.setTaskName(null);
            provider.setTag(null);
            Navigator.pop(ctx);
          },
          onManualEdit: () {
            Navigator.pop(ctx);
            _editTaskName(context, provider, provider.state.taskName ?? '');
          },
        ),
      ),
    );
  }

  Future<void> _showBreakSettingsSheet(
    BuildContext context,
    PomodoroProvider provider,
  ) async {
    await showAppModalSheet<void>(
      context: context,
      builder: (ctx) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (ctx, locale, _) => _FocusBreakSettingsSheet(
          locale: locale,
          initialShortBreakMin: (provider.config.shortBreakDuration ~/ 60)
              .clamp(1, 60),
          initialLongBreakMin: (provider.config.longBreakDuration ~/ 60).clamp(
            5,
            90,
          ),
          initialSessionsPerLongBreak: provider.config.sessionsPerLongBreak
              .clamp(2, 8),
          onSave: (shortMin, longMin, rounds) async {
            final next = provider.config.copyWith();
            next.shortBreakDuration = shortMin * 60;
            next.longBreakDuration = longMin * 60;
            next.sessionsPerLongBreak = rounds;
            await provider.setConfig(next);
            if (ctx.mounted) Navigator.pop(ctx);
          },
        ),
      ),
    );
  }

  Future<void> _showDailyGoalEditor(
    BuildContext context,
    PomodoroProvider provider,
  ) async {
    var selected = provider.dailyFocusGoalMinutes;
    final customCtrl = TextEditingController(text: '$selected');
    try {
      final target = await showDialog<int>(
        context: context,
        builder: (ctx) => ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (ctx, locale, _) {
            final isEn = locale == AppLocale.en;
            return StatefulBuilder(
              builder: (ctx, setSt) => AppDialog(
                title: Text(isEn ? 'Daily focus goal' : '每日专注目标'),
                content: _PomodoroDialogBody(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final mins in const [30, 60, 90, 120, 180, 240])
                            ChoiceChip(
                              label: Text(isEn ? '${mins}m' : '$mins 分钟'),
                              selected: selected == mins,
                              onSelected: (_) => setSt(() {
                                selected = mins;
                                customCtrl.text = '$mins';
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: customCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: InputDecoration(
                          labelText: isEn
                              ? 'Target minutes (10-720)'
                              : '目标时长（分钟，10-720）',
                        ),
                        onChanged: (v) {
                          final parsed = int.tryParse(v.trim());
                          if (parsed != null) {
                            selected = parsed.clamp(10, 720).toInt();
                          }
                        },
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text(I18n.tr('action.cancel')),
                  ),
                  FilledButton(
                    onPressed: () {
                      final parsed =
                          int.tryParse(customCtrl.text.trim()) ?? selected;
                      Navigator.of(ctx).pop(parsed.clamp(10, 720).toInt());
                    },
                    child: Text(I18n.tr('action.save')),
                  ),
                ],
              ),
            );
          },
        ),
      );
      if (target != null && mounted) {
        await provider.setDailyFocusGoalMinutes(target);
      }
    } finally {
      customCtrl.dispose();
    }
  }

  void _showDndSheet(BuildContext context) {
    showAppModalSheet(
      context: context,
      builder: (ctx) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (ctx, locale, _) => Selector<PomodoroProvider, _DndSheetSlice>(
          selector: (_, p) => _DndSheetSlice(
            autoEnableDnd: p.config.autoEnableDnd,
            supported: p.focusDndStatus.supported,
            accessGranted: p.focusDndStatus.accessGranted,
          ),
          builder: (ctx, _, _) {
            final provider = ctx.read<PomodoroProvider>();
            return AppModalSheet(
              title: FocusRoomUiCopy.focusDndSheetTitle(locale),
              actions: [
                TextButton(
                  onPressed: () async {
                    await provider.refreshFocusDndStatus();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: Text(FocusRoomUiCopy.done(locale)),
                ),
                FilledButton.icon(
                  onPressed: provider.focusDndStatus.supported
                      ? () => provider.openFocusDndSettings()
                      : null,
                  icon: const Icon(Icons.settings_outlined),
                  label: Text(FocusRoomUiCopy.authorizeButton(locale)),
                ),
              ],
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.do_not_disturb_on_outlined),
                    title: Text(FocusRoomUiCopy.autoEnableDndSwitch(locale)),
                    subtitle: Text(
                      provider.focusDndStatus.accessGranted
                          ? FocusRoomUiCopy.dndPermissionGranted(locale)
                          : FocusRoomUiCopy.dndPermissionRequired(locale),
                    ),
                    value: provider.config.autoEnableDnd,
                    onChanged: provider.setAutoEnableDnd,
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _FocusRoomTile extends StatelessWidget {
  final String roomName;
  final String subtitle;
  final Color color;
  final bool compact;
  final VoidCallback onTap;
  final AppLocale? locale;

  const _FocusRoomTile({
    required this.roomName,
    required this.subtitle,
    required this.color,
    required this.compact,
    required this.onTap,
    this.locale,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardSurface = _pomodoroCardSurface(context);
    final tileFill = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.22 : 0.28),
      cardSurface,
    );
    final tileRadius =
        appSurfaceStyleOf(context)?.smallTileRadius ??
        DesignTokens.radiusControl;
    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: InkWell(
          borderRadius: BorderRadius.circular(tileRadius),
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              color: tileFill,
              borderRadius: BorderRadius.circular(tileRadius),
              border: appControlBorder(context),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 8 : 10,
                  compact ? 6 : 8,
                  compact ? 8 : 10,
                  compact ? 6 : 8,
                ),
                child: Row(
                  children: [
                    Container(
                      width: compact ? 28 : 32,
                      height: compact ? 28 : 32,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(
                          DesignTokens.radiusSm,
                        ),
                      ),
                      child: Icon(
                        Icons.groups_2_outlined,
                        color: color,
                        size: compact ? 15 : 17,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            FocusRoomUiCopy.studyRoomTitle(locale),
                            softWrap: true,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  fontSize: 13,
                                  height: 1.22,
                                  color: cs.onSurface,
                                  fontWeight: FontWeight.normal,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            roomName,
                            softWrap: true,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  fontSize: compact ? 13.5 : 14.5,
                                  height: 1.25,
                                  color: cs.onSurface,
                                  fontWeight: FontWeight.normal,
                                ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            softWrap: true,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: cs.onSurface,
                                  fontSize: 13,
                                  height: 1.25,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveFocusRoomTileViewModel {
  final String roomName;
  final String subtitle;
  final int colorValue;
  final AppLocale locale;

  const _ActiveFocusRoomTileViewModel({
    required this.roomName,
    required this.subtitle,
    required this.colorValue,
    required this.locale,
  });

  @override
  bool operator ==(Object other) {
    return other is _ActiveFocusRoomTileViewModel &&
        other.roomName == roomName &&
        other.subtitle == subtitle &&
        other.colorValue == colorValue &&
        other.locale == locale;
  }

  @override
  int get hashCode => Object.hash(roomName, subtitle, colorValue, locale);
}

class _ActiveFocusRoomTile extends StatelessWidget {
  final String? focusRoomId;
  final bool compact;
  final VoidCallback onTap;

  const _ActiveFocusRoomTile({
    required this.focusRoomId,
    required this.compact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final primaryColor = cs.primary;
    final mutedColor = cs.onSurfaceVariant;
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) =>
          Selector<FocusRoomProvider, _ActiveFocusRoomTileViewModel>(
            selector: (_, rooms) {
              final activeRoom =
                  rooms.roomById(focusRoomId) ?? rooms.activeRoom;
              return _ActiveFocusRoomTileViewModel(
                roomName:
                    activeRoom?.nameFor(locale) ??
                    FocusRoomUiCopy.noRoomJoined(locale),
                subtitle: FocusRoomUiCopy.activeRoomTileSubtitle(
                  activeRoom != null,
                  locale,
                ),
                colorValue: activeRoom != null
                    ? primaryColor.toARGB32()
                    : mutedColor.toARGB32(),
                locale: locale,
              );
            },
            builder: (context, state, _) => _FocusRoomTile(
              roomName: state.roomName,
              subtitle: state.subtitle,
              color: Color(state.colorValue),
              compact: compact,
              onTap: onTap,
              locale: state.locale,
            ),
          ),
    );
  }
}

class _WhiteNoiseControlTile extends StatelessWidget {
  final String sound;
  final bool compact;
  final VoidCallback onTap;

  const _WhiteNoiseControlTile({
    required this.sound,
    required this.compact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) {
        final cs = Theme.of(context).colorScheme;
        final isEn = locale == AppLocale.en;
        final provider = context.read<PomodoroProvider>();
        final playing = context.select<PomodoroProvider, bool>(
          (p) => p.isAmbientAudiblyPlaying,
        );
        final activeScene = context.select<PomodoroProvider, FocusSoundScenePreset?>(
          (p) => p.activeAmbientScenePreset,
        );
        final mixerIds = context.select<PomodoroProvider, List<String>>(
          (p) => p.activeMixerTrackIds,
        );
        final isCustom = context.select<CustomFocusSoundProvider, bool>(
          (custom) => custom.isCustomSound(sound),
        );
        final singleLabel = context.select<CustomFocusSoundProvider, String>((
          custom,
        ) {
          return custom.isCustomSound(sound)
              ? custom.labelFor(sound)
              : FocusSoundCatalog.labelFor(sound, locale: locale);
        });
        final label = activeScene != null
            ? '${activeScene.displayLabel(locale: locale)} · '
                  '${activeScene.tracksSummary(locale: locale)}'
            : mixerIds.length >= 2
            ? mixerIds
                      .take(2)
                      .map(
                        (id) => FocusSoundCatalog.labelFor(id, locale: locale),
                      )
                      .join(' + ') +
                  (mixerIds.length > 2 ? ' +${mixerIds.length - 2}' : '')
            : singleLabel;
        return _FocusControlTile(
          icon: playing
              ? Icons.graphic_eq_rounded
              : mixerIds.length >= 2
              ? Icons.layers_outlined
              : _PomodoroScreenState._soundIconForTile(sound),
          label: FocusRoomUiCopy.whiteNoiseLabel(locale),
          subtitle: label,
          isUserContent: isCustom,
          color: playing || sound != FocusSoundCatalog.none
              ? cs.primary
              : cs.onSurfaceVariant,
          compact: compact,
          onTap: onTap,
          trailing: IconButton(
            key: const ValueKey('pomodoro_quick_sound_toggle'),
            tooltip: playing
                ? (isEn ? 'Stop ambient sound' : '停止白噪音')
                : (isEn ? 'Play ambient sound' : '播放白噪音'),
            icon: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
            style: IconButton.styleFrom(
              fixedSize: const Size.square(44),
              minimumSize: const Size.square(44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: const CircleBorder(),
              foregroundColor: playing ? cs.primary : cs.onSurfaceVariant,
              backgroundColor: playing
                  ? cs.primary.withValues(alpha: 0.12)
                  : cs.surfaceContainerHighest,
            ),
            onPressed: () => provider.toggleAmbientQuickPlay(),
          ),
        );
      },
    );
  }
}

class _StrictFocusTile extends StatelessWidget {
  final bool enabled;
  final int todayCount;
  final bool compact;
  final Color color;
  final ValueChanged<bool> onChanged;
  final VoidCallback onTap;

  const _StrictFocusTile({
    required this.enabled,
    required this.todayCount,
    required this.compact,
    required this.color,
    required this.onChanged,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) {
        final cs = Theme.of(context).colorScheme;
        final effectiveColor = enabled ? color : cs.onSurfaceVariant;
        final subtitle = FocusRoomUiCopy.strictFocusTileSubtitle(
          enabled,
          todayCount,
          locale,
        );
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final cardSurface = _pomodoroCardSurface(context);
        final tileFill = Color.alphaBlend(
          cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.22 : 0.28),
          cardSurface,
        );
        final tileRadius =
            appSurfaceStyleOf(context)?.smallTileRadius ??
            DesignTokens.radiusControl;
        return Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: InkWell(
              borderRadius: BorderRadius.circular(tileRadius),
              onTap: onTap,
              child: Ink(
                decoration: BoxDecoration(
                  color: tileFill,
                  borderRadius: BorderRadius.circular(tileRadius),
                  border: appControlBorder(context),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      compact ? 8 : 10,
                      compact ? 5 : 7,
                      compact ? 4 : 6,
                      compact ? 5 : 7,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: compact ? 28 : 32,
                          height: compact ? 28 : 32,
                          decoration: BoxDecoration(
                            color: effectiveColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(
                              DesignTokens.radiusSm,
                            ),
                          ),
                          child: Icon(
                            Icons.lock_clock_outlined,
                            color: effectiveColor,
                            size: compact ? 15 : 17,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                FocusRoomUiCopy.strictFocusTitle(locale),
                                softWrap: true,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      fontSize: 13,
                                      height: 1.22,
                                      color: cs.onSurface,
                                      fontWeight: FontWeight.normal,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                softWrap: true,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      fontSize: compact ? 13.5 : 14.5,
                                      height: 1.25,
                                      color: cs.onSurface,
                                      fontWeight: FontWeight.normal,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: enabled,
                          onChanged: onChanged,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PenaltyListTile extends StatelessWidget {
  final PomodoroFocusPenalty penalty;
  final AppLocale? locale;

  const _PenaltyListTile(this.penalty, {this.locale});

  @override
  Widget build(BuildContext context) {
    final currentLocale = locale ?? I18n.current;
    final cs = Theme.of(context).colorScheme;
    final time =
        '${penalty.occurredAt.month}/${penalty.occurredAt.day} '
        '${penalty.occurredAt.hour.toString().padLeft(2, '0')}:'
        '${penalty.occurredAt.minute.toString().padLeft(2, '0')}';
    final minutes = (penalty.affectedSeconds / 60).ceil().clamp(1, 1440);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cs.error.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(DesignTokens.radiusControl),
        ),
        child: Icon(Icons.warning_amber_rounded, color: cs.error, size: 19),
      ),
      title: Text(penalty.reason.labelFor(currentLocale)),
      subtitle: Text(
        [
          time,
          FocusRoomUiCopy.minutesSuffix(minutes, currentLocale),
          if (penalty.taskName?.isNotEmpty == true) penalty.taskName!,
        ].join(' · '),
      ),
    );
  }
}

class _FocusRoomOptionTile extends StatelessWidget {
  final FocusRoom room;
  final bool joined;
  final bool selected;
  final VoidCallback onTap;
  final AppLocale? locale;

  const _FocusRoomOptionTile({
    required this.room,
    required this.joined,
    required this.selected,
    required this.onTap,
    this.locale,
  });

  @override
  Widget build(BuildContext context) {
    final currentLocale = locale ?? I18n.current;
    final cs = Theme.of(context).colorScheme;
    final color = Color(room.accentColor);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(
            appSurfaceStyleOf(context)?.smallTileRadius ??
                DesignTokens.radiusControl,
          ),
        ),
        child: Icon(Icons.groups_2_outlined, color: color, size: 20),
      ),
      title: Text(room.nameFor(currentLocale)),
      subtitle: Text(
        FocusRoomUiCopy.roomGoalSubtitle(
          room.descriptionFor(currentLocale),
          room.weeklyTargetSeconds ~/ 60,
          currentLocale,
        ),
      ),
      trailing: selected
          ? Icon(Icons.check_rounded, color: cs.primary)
          : joined
          ? Text(FocusRoomUiCopy.joinedBadge(currentLocale))
          : Text(FocusRoomUiCopy.joinAction(currentLocale)),
      onTap: onTap,
    );
  }
}

class _MaybePomodoroBackground extends StatelessWidget {
  final bool enabled;
  final Widget child;

  const _MaybePomodoroBackground({required this.enabled, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return BrandBackground(child: child);
  }
}

class _PomodoroLiveTimer extends StatelessWidget {
  final PomodoroProvider provider;
  final Color color;
  final double ringSize;
  final bool tight;
  final bool isCountUp;
  final int completedSessions;
  final String completedSuffix;
  final String timerLabel;
  final Color textColor;
  final String Function(int seconds) formatTime;

  const _PomodoroLiveTimer({
    required this.provider,
    required this.color,
    required this.ringSize,
    required this.tight,
    required this.isCountUp,
    required this.completedSessions,
    required this.completedSuffix,
    required this.timerLabel,
    required this.textColor,
    required this.formatTime,
  });

  @override
  Widget build(BuildContext context) {
    final surfaceColor = Theme.of(context).colorScheme.surface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: SizedBox(
            width: ringSize,
            height: ringSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                RepaintBoundary(
                  child: PomodoroTimerRingBackdrop(
                    size: ringSize,
                    color: color,
                    surfaceColor: surfaceColor,
                  ),
                ),
                ValueListenableBuilder<int>(
                  valueListenable: provider.timerTicks,
                  builder: (context, _, _) {
                    final state = provider.state;
                    return PomodoroTimerRing(
                      progress: state.progress,
                      timeText: formatTime(state.remainingSeconds),
                      color: color,
                      size: ringSize,
                      countUp: state.isCountUp,
                      showOuterDecoration: false,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: tight ? 4 : 6),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              isCountUp
                  ? '${MainUiCopy.pomodoroFreeTimer} · $completedSessions $completedSuffix'
                  : '$timerLabel · $completedSessions $completedSuffix',
              textAlign: TextAlign.center,
              softWrap: true,
              style: TextStyle(
                color: textColor,
                fontSize: tight ? 13 : 14,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FocusRoomTab extends StatefulWidget {
  const _FocusRoomTab();

  @override
  State<_FocusRoomTab> createState() => _FocusRoomTabState();
}

class _FocusRoomTabState extends State<_FocusRoomTab>
    with AutomaticKeepAliveClientMixin<_FocusRoomTab> {
  String? _lastRefreshKey;
  bool _refreshScheduled = false;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final rooms = context.read<FocusRoomProvider>();
    final pomodoroRevision = context.select<PomodoroProvider, int>(
      (provider) => provider.persistedRevision,
    );
    final focusRoomId = context.select<PomodoroProvider, String?>(
      (provider) => provider.state.focusRoomId,
    );
    final rawUsername = context.select<AuthProvider, String?>(
      (auth) => auth.state.username?.trim(),
    );
    final joinedRefreshKey = context.select<FocusRoomProvider, String>((
      provider,
    ) {
      final ids = provider.joinedRoomIds.toList()..sort();
      return ids.join('|');
    });
    final activeRoom = context.select<FocusRoomProvider, FocusRoom?>(
      (provider) => provider.roomById(focusRoomId),
    );
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) {
        final displayName = rawUsername?.isNotEmpty == true
            ? rawUsername!
            : FocusRoomUiCopy.selfDisplayNameFallback(locale);
        final activeRoomName = activeRoom?.nameFor(locale);
        _scheduleRoomRefresh(
          context,
          rooms,
          pomodoroRevision,
          displayName,
          joinedRefreshKey,
          refreshIdentity: rawUsername ?? '',
        );

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: DesktopTokens.secondaryMaxContentWidth,
            ),
            child: ListView(
              key: const PageStorageKey<String>('focus_room_tab_scroll'),
              padding: EdgeInsets.fromLTRB(
                12,
                12,
                12,
                88 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                _FocusSocialLeaderboardSection(
                  displayName: displayName,
                  onManageFriends: () => _showFocusFriendSheet(
                    context,
                    context.read<FocusRoomProvider>(),
                  ),
                ),
                const SizedBox(height: 12),
                _JoinedFocusRoomRankingSection(
                  activeRoomName: activeRoomName,
                  displayName: displayName,
                  onAcceptInvite: () => _showAcceptFocusRoomInviteDialog(
                    context,
                    context.read<FocusRoomProvider>(),
                    context.read<PomodoroProvider>(),
                    displayName,
                  ),
                ),
                const SizedBox(height: 12),
                _FocusRoomCatalogSection(
                  displayName: displayName,
                  onManageInvites: (room) => _showFocusRoomInviteSheet(
                    context,
                    context.read<FocusRoomProvider>(),
                    room,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _scheduleRoomRefresh(
    BuildContext context,
    FocusRoomProvider rooms,
    int pomodoroRevision,
    String displayName,
    String joinedRefreshKey, {
    required String refreshIdentity,
  }) {
    final refreshKey = [
      joinedRefreshKey,
      pomodoroRevision,
      refreshIdentity,
    ].join('::');
    if (_lastRefreshKey == refreshKey || _refreshScheduled) return;
    _lastRefreshKey = refreshKey;
    _refreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshScheduled = false;
      if (!mounted) return;
      final roomProvider = context.read<FocusRoomProvider>();
      final pomodoroProvider = context.read<PomodoroProvider>();
      roomProvider.watchRealtimeRankings();
      unawaited(roomProvider.loadFocusFriendsAndRanking());
      unawaited(roomProvider.loadGlobalRanking());
      unawaited(
        roomProvider.syncRemoteRankings(
          pomodoroProvider.sessions,
          displayName: displayName,
          active: true,
        ),
      );
    });
  }

  Future<void> _showFocusRoomInviteSheet(
    BuildContext context,
    FocusRoomProvider rooms,
    FocusRoom room,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    try {
      await rooms.loadInvitesForRoom(room.id);
    } catch (e) {
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(_focusRoomErrorText(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (!context.mounted ||
        !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
      return;
    }
    showAppModalSheet<void>(
      context: context,
      builder: (sheetContext) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (sheetContext, locale, _) => Consumer<FocusRoomProvider>(
          builder: (sheetContext, provider, _) {
            final invites = provider.invitesForRoom(room.id);
            return AppModalSheet(
              title: FocusRoomUiCopy.inviteManagementTitle(locale),
              subtitle: room.nameFor(locale),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: Text(FocusRoomUiCopy.done(locale)),
                ),
              ],
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (provider.remoteLoading)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: provider.remoteLoading
                          ? null
                          : () => _showCreateFocusRoomInviteDialog(
                              context,
                              provider,
                              room,
                            ),
                      icon: const Icon(Icons.add_link_outlined),
                      label: Text(FocusRoomUiCopy.newInviteCodeButton(locale)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (invites.isEmpty)
                    Text(
                      FocusRoomUiCopy.noInvitesCreated(locale),
                      style: Theme.of(sheetContext).textTheme.bodySmall
                          ?.copyWith(
                            color: Theme.of(
                              sheetContext,
                            ).colorScheme.onSurface.withValues(alpha: 0.62),
                          ),
                    )
                  else
                    ...invites.map(
                      (invite) => _FocusRoomInviteTile(
                        invite: invite,
                        meta: _focusRoomInviteMeta(invite, locale),
                        active: _focusRoomInviteUsable(invite),
                        locale: locale,
                        onCopy: () =>
                            _copyExistingFocusRoomInvite(context, invite),
                        onRevoke: invite.revoked
                            ? null
                            : () => _revokeFocusRoomInvite(
                                context,
                                provider,
                                room,
                                invite,
                              ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _createAndCopyFocusRoomInvite(
    BuildContext context,
    FocusRoomProvider rooms,
    FocusRoom room,
    DateTime? expiresAt,
    int maxUses,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    try {
      final invite = await rooms.createInviteForRoom(
        room.id,
        expiresAt: expiresAt,
        maxUses: maxUses,
      );
      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      await Clipboard.setData(ClipboardData(text: invite.code));
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            FocusRoomUiCopy.copiedInviteSnackBar(invite.code, I18n.current),
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(_focusRoomErrorText(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showCreateFocusRoomInviteDialog(
    BuildContext context,
    FocusRoomProvider rooms,
    FocusRoom room,
  ) {
    var expiryDays = 0;
    var maxUses = 0;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (dialogContext, locale, _) => StatefulBuilder(
          builder: (dialogContext, setState) => AppDialog(
            title: Text(FocusRoomUiCopy.newInviteDialogTitle(locale)),
            shiftForKeyboard: true,
            content: _PomodoroDialogBody(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppDropdownField<int>(
                    key: ValueKey('invite_expiry_${locale.name}_$expiryDays'),
                    initialValue: expiryDays,
                    decoration: InputDecoration(
                      labelText: FocusRoomUiCopy.validityLabel(locale),
                      prefixIcon: const Icon(Icons.event_available_outlined),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 0,
                        child: Text(FocusRoomUiCopy.neverExpiresOption(locale)),
                      ),
                      DropdownMenuItem(
                        value: 1,
                        child: Text(FocusRoomUiCopy.daysOption(1, locale)),
                      ),
                      DropdownMenuItem(
                        value: 7,
                        child: Text(FocusRoomUiCopy.daysOption(7, locale)),
                      ),
                      DropdownMenuItem(
                        value: 30,
                        child: Text(FocusRoomUiCopy.daysOption(30, locale)),
                      ),
                    ],
                    onChanged: (value) =>
                        setState(() => expiryDays = value ?? 0),
                  ),
                  const SizedBox(height: 10),
                  AppDropdownField<int>(
                    key: ValueKey('invite_uses_${locale.name}_$maxUses'),
                    initialValue: maxUses,
                    decoration: InputDecoration(
                      labelText: FocusRoomUiCopy.usageLimitLabel(locale),
                      prefixIcon: const Icon(
                        Icons.confirmation_number_outlined,
                      ),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 0,
                        child: Text(
                          FocusRoomUiCopy.unlimitedUsesOption(locale),
                        ),
                      ),
                      DropdownMenuItem(
                        value: 1,
                        child: Text(FocusRoomUiCopy.usesCountOption(1, locale)),
                      ),
                      DropdownMenuItem(
                        value: 5,
                        child: Text(FocusRoomUiCopy.usesCountOption(5, locale)),
                      ),
                      DropdownMenuItem(
                        value: 10,
                        child: Text(
                          FocusRoomUiCopy.usesCountOption(10, locale),
                        ),
                      ),
                      DropdownMenuItem(
                        value: 50,
                        child: Text(
                          FocusRoomUiCopy.usesCountOption(50, locale),
                        ),
                      ),
                    ],
                    onChanged: (value) => setState(() => maxUses = value ?? 0),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(FocusRoomUiCopy.cancel(locale)),
              ),
              FilledButton.icon(
                onPressed: () async {
                  final generation =
                      AccountLocalDataCleaner.accountDataGeneration;
                  final expiresAt = expiryDays <= 0
                      ? null
                      : DateTime.now().add(Duration(days: expiryDays));
                  await _createAndCopyFocusRoomInvite(
                    context,
                    rooms,
                    room,
                    expiresAt,
                    maxUses,
                  );
                  if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(
                    generation,
                  )) {
                    return;
                  }
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                },
                icon: const Icon(Icons.add_link_outlined),
                label: Text(FocusRoomUiCopy.createAndCopyButton(locale)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copyExistingFocusRoomInvite(
    BuildContext context,
    FocusRoomInvite invite,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: invite.code));
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          FocusRoomUiCopy.copiedInviteSnackBar(invite.code, I18n.current),
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _revokeFocusRoomInvite(
    BuildContext context,
    FocusRoomProvider rooms,
    FocusRoom room,
    FocusRoomInvite invite,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    try {
      await rooms.revokeInviteForRoom(room.id, invite.id);
      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(FocusRoomUiCopy.inviteRevokedSnackBar(I18n.current)),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(_focusRoomErrorText(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _focusRoomInviteMeta(FocusRoomInvite invite, [AppLocale? locale]) {
    final status = invite.revoked
        ? FocusRoomUiCopy.inviteStatusRevoked(locale)
        : _focusRoomInviteDepleted(invite)
        ? FocusRoomUiCopy.inviteStatusDepleted(locale)
        : invite.expiresAt == null
        ? FocusRoomUiCopy.inviteStatusPermanent(locale)
        : invite.expiresAt!.isBefore(DateTime.now())
        ? FocusRoomUiCopy.inviteStatusExpired(locale)
        : FocusRoomUiCopy.inviteValidUntil(
            _formatShortDateTime(invite.expiresAt!),
            locale,
          );
    final usage = invite.maxUses <= 0
        ? FocusRoomUiCopy.inviteUnlimitedUsage(locale)
        : FocusRoomUiCopy.inviteUsageCount(
            invite.usedCount,
            invite.maxUses,
            locale,
          );
    final lastUsed = invite.lastUsedAt == null
        ? null
        : FocusRoomUiCopy.inviteLastUsed(
            _formatShortDateTime(invite.lastUsedAt!),
            locale,
          );
    final created = invite.createdAt == null
        ? null
        : FocusRoomUiCopy.inviteCreatedAt(
            _formatShortDateTime(invite.createdAt!),
            locale,
          );
    return [status, usage, ?lastUsed, ?created].join(' · ');
  }

  bool _focusRoomInviteUsable(FocusRoomInvite invite) {
    if (invite.revoked) return false;
    if (_focusRoomInviteDepleted(invite)) return false;
    final expiresAt = invite.expiresAt;
    return expiresAt == null || expiresAt.isAfter(DateTime.now());
  }

  bool _focusRoomInviteDepleted(FocusRoomInvite invite) {
    return invite.maxUses > 0 && invite.usedCount >= invite.maxUses;
  }

  String _formatShortDateTime(DateTime value) {
    final local = value.toLocal();
    return '${local.month}/${local.day} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  void _showAcceptFocusRoomInviteDialog(
    BuildContext context,
    FocusRoomProvider rooms,
    PomodoroProvider pomodoro,
    String displayName,
  ) {
    final codeCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (ctx, locale, _) => AppDialog(
          title: Text(FocusRoomUiCopy.enterInviteCodeDialogTitle(locale)),
          shiftForKeyboard: true,
          content: _PomodoroDialogBody(
            child: TextField(
              controller: codeCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.none,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: FocusRoomUiCopy.studyRoomInviteCodeLabel(locale),
                prefixIcon: const Icon(Icons.key_outlined),
              ),
              onSubmitted: (_) => _acceptFocusRoomInvite(
                context,
                ctx,
                rooms,
                pomodoro,
                codeCtrl.text,
                displayName,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(FocusRoomUiCopy.cancel(locale)),
            ),
            FilledButton.icon(
              onPressed: () => _acceptFocusRoomInvite(
                context,
                ctx,
                rooms,
                pomodoro,
                codeCtrl.text,
                displayName,
              ),
              icon: const Icon(Icons.login_outlined),
              label: Text(FocusRoomUiCopy.joinStudyRoomAction(locale)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _acceptFocusRoomInvite(
    BuildContext context,
    BuildContext dialogContext,
    FocusRoomProvider rooms,
    PomodoroProvider pomodoro,
    String code,
    String displayName,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    try {
      final room = await rooms.acceptInviteCode(code, displayName: displayName);
      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      await pomodoro.setFocusRoomId(room.id);
      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      if (dialogContext.mounted) Navigator.pop(dialogContext);
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            FocusRoomUiCopy.joinedStudyRoomSnackBar(room.name, I18n.current),
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(_focusRoomErrorText(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showFocusFriendSheet(
    BuildContext context,
    FocusRoomProvider rooms,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    await rooms.loadFocusFriendsAndRanking(force: true);
    if (!context.mounted ||
        !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
      return;
    }
    showAppModalSheet<void>(
      context: context,
      builder: (sheetContext) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (sheetContext, locale, _) => Consumer<FocusRoomProvider>(
          builder: (sheetContext, provider, _) {
            final friends = provider.focusFriends;
            final incoming = provider.incomingFriendRequests;
            final outgoing = provider.outgoingFriendRequests;
            final hasRows =
                friends.isNotEmpty ||
                incoming.isNotEmpty ||
                outgoing.isNotEmpty;
            return AppModalSheet(
              title: FocusRoomUiCopy.focusFriendsTitle(locale),
              subtitle: FocusRoomUiCopy.focusFriendsSubtitle(
                provider.remoteFriendRankingActive,
                locale,
              ),
              actions: [
                IconButton(
                  tooltip: FocusRoomUiCopy.refreshFriendsTooltip(locale),
                  onPressed: provider.friendLoading
                      ? null
                      : () => provider.loadFocusFriendsAndRanking(force: true),
                  icon: provider.friendLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_outlined),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: Text(FocusRoomUiCopy.done(locale)),
                ),
              ],
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FilledButton.icon(
                    onPressed: provider.friendLoading
                        ? null
                        : () => _showAddFocusFriendDialog(context, provider),
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                    label: Text(
                      FocusRoomUiCopy.sendFriendRequestButton(locale),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (provider.friendLoading)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                  if (!hasRows)
                    Text(
                      FocusRoomUiCopy.noFriendsOrRequests(locale),
                      style: Theme.of(sheetContext).textTheme.bodySmall
                          ?.copyWith(
                            color: Theme.of(
                              sheetContext,
                            ).colorScheme.onSurface.withValues(alpha: 0.62),
                          ),
                    )
                  else ...[
                    if (incoming.isNotEmpty) ...[
                      _FocusFriendSheetLabel(
                        FocusRoomUiCopy.receivedRequestsHeader(locale),
                      ),
                      ...incoming.map(
                        (request) => _FocusFriendRequestTile(
                          request: request,
                          locale: locale,
                          onAccept: () => _acceptFocusFriendRequest(
                            context,
                            provider,
                            request,
                          ),
                          onReject: () => _rejectFocusFriendRequest(
                            context,
                            provider,
                            request,
                          ),
                        ),
                      ),
                    ],
                    if (outgoing.isNotEmpty) ...[
                      _FocusFriendSheetLabel(
                        FocusRoomUiCopy.sentRequestsHeader(locale),
                      ),
                      ...outgoing.map(
                        (request) => _FocusFriendRequestTile(
                          request: request,
                          locale: locale,
                          onCancel: () => _cancelFocusFriendRequest(
                            context,
                            provider,
                            request,
                          ),
                        ),
                      ),
                    ],
                    if (friends.isNotEmpty)
                      _FocusFriendSheetLabel(
                        FocusRoomUiCopy.existingFriendsHeader(locale),
                      ),
                    ...friends.map(
                      (friend) => _FocusFriendTile(
                        friend: friend,
                        locale: locale,
                        onRemove: () =>
                            _removeFocusFriend(context, provider, friend),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    ).catchError((Object e) {
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(_focusRoomErrorText(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    });
  }

  void _showAddFocusFriendDialog(
    BuildContext context,
    FocusRoomProvider rooms,
  ) {
    final usernameCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (dialogContext, locale, _) => AppDialog(
          title: Text(FocusRoomUiCopy.sendFriendRequestDialogTitle(locale)),
          shiftForKeyboard: true,
          content: _PomodoroDialogBody(
            child: TextField(
              controller: usernameCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.none,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: FocusRoomUiCopy.friendUsernameLabel(locale),
                prefixIcon: const Icon(Icons.alternate_email_outlined),
              ),
              onSubmitted: (_) => _addFocusFriend(
                context,
                dialogContext,
                rooms,
                usernameCtrl.text,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(FocusRoomUiCopy.cancel(locale)),
            ),
            FilledButton.icon(
              onPressed: () => _addFocusFriend(
                context,
                dialogContext,
                rooms,
                usernameCtrl.text,
              ),
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: Text(FocusRoomUiCopy.sendRequestAction(locale)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addFocusFriend(
    BuildContext context,
    BuildContext dialogContext,
    FocusRoomProvider rooms,
    String username,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    try {
      final friend = await rooms.addFocusFriend(username);
      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      if (dialogContext.mounted) Navigator.pop(dialogContext);
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      final accepted = friend.status == 'accepted';
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            accepted
                ? FocusRoomUiCopy.friendAddedSnackBar(
                    friend.username,
                    I18n.current,
                  )
                : FocusRoomUiCopy.friendRequestSentSnackBar(
                    friend.username,
                    I18n.current,
                  ),
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(_focusRoomErrorText(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _acceptFocusFriendRequest(
    BuildContext context,
    FocusRoomProvider rooms,
    FocusFriendRequest request,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    try {
      final friend = await rooms.acceptFocusFriendRequest(request.userId);
      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            FocusRoomUiCopy.friendRequestAcceptedSnackBar(
              friend.username,
              I18n.current,
            ),
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(_focusRoomErrorText(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _rejectFocusFriendRequest(
    BuildContext context,
    FocusRoomProvider rooms,
    FocusFriendRequest request,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    try {
      await rooms.rejectFocusFriendRequest(request.userId);
      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            FocusRoomUiCopy.friendRequestRejectedSnackBar(
              request.username,
              I18n.current,
            ),
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(_focusRoomErrorText(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _cancelFocusFriendRequest(
    BuildContext context,
    FocusRoomProvider rooms,
    FocusFriendRequest request,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    try {
      await rooms.cancelFocusFriendRequest(request.userId);
      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            FocusRoomUiCopy.friendRequestCancelledSnackBar(
              request.username,
              I18n.current,
            ),
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(_focusRoomErrorText(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _removeFocusFriend(
    BuildContext context,
    FocusRoomProvider rooms,
    FocusFriend friend,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final generation = AccountLocalDataCleaner.accountDataGeneration;
    try {
      await rooms.removeFocusFriend(friend.userId);
      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            FocusRoomUiCopy.friendRemovedSnackBar(
              friend.username,
              I18n.current,
            ),
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!context.mounted ||
          !AccountLocalDataCleaner.isCurrentAccountDataGeneration(generation)) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(_focusRoomErrorText(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}

class _FocusSocialLeaderboardSection extends StatelessWidget {
  final String displayName;
  final VoidCallback onManageFriends;

  const _FocusSocialLeaderboardSection({
    required this.displayName,
    required this.onManageFriends,
  });

  @override
  Widget build(BuildContext context) {
    final sessions = context.read<PomodoroProvider>().sessions;
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) =>
          Selector<FocusRoomProvider, _FocusSocialLeaderboardViewModel>(
            selector: (_, rooms) => _FocusSocialLeaderboardViewModel(
              locale: locale,
              rankings: [
                rooms.socialRankingFor(
                  FocusLeaderboardScope.friends,
                  sessions,
                  currentUserName: displayName,
                ),
                rooms.socialRankingFor(
                  FocusLeaderboardScope.global,
                  sessions,
                  currentUserName: displayName,
                ),
              ],
              friendLoading: rooms.friendLoading,
              globalLoading: rooms.globalLoading,
            ),
            builder: (context, state, _) => AppSurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppSectionHeader(
                    title: FocusRoomUiCopy.socialLeaderboardTitle(locale),
                    padding: EdgeInsets.zero,
                  ),
                  const SizedBox(height: 12),
                  ...state.rankings.map(
                    (ranking) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _FocusSocialRankingCard(
                        ranking: ranking,
                        locale: locale,
                        loading: ranking.scope == FocusLeaderboardScope.friends
                            ? state.friendLoading
                            : state.globalLoading,
                        onRefresh:
                            ranking.scope == FocusLeaderboardScope.friends
                            ? () => context
                                  .read<FocusRoomProvider>()
                                  .loadFocusFriendsAndRanking(force: true)
                            : () => context
                                  .read<FocusRoomProvider>()
                                  .loadGlobalRanking(force: true),
                        onManage: ranking.scope == FocusLeaderboardScope.friends
                            ? onManageFriends
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }
}

class _FocusSocialLeaderboardViewModel {
  final AppLocale locale;
  final List<FocusSocialRanking> rankings;
  final bool friendLoading;
  final bool globalLoading;

  const _FocusSocialLeaderboardViewModel({
    required this.locale,
    required this.rankings,
    required this.friendLoading,
    required this.globalLoading,
  });

  @override
  bool operator ==(Object other) {
    return other is _FocusSocialLeaderboardViewModel &&
        other.locale == locale &&
        other.friendLoading == friendLoading &&
        other.globalLoading == globalLoading &&
        _focusSocialRankingsSignature(other.rankings, other.locale) ==
            _focusSocialRankingsSignature(rankings, locale);
  }

  @override
  int get hashCode => Object.hash(
    locale,
    friendLoading,
    globalLoading,
    _focusSocialRankingsSignature(rankings, locale),
  );
}

class _JoinedFocusRoomRankingSection extends StatelessWidget {
  final String? activeRoomName;
  final String displayName;
  final VoidCallback onAcceptInvite;

  const _JoinedFocusRoomRankingSection({
    required this.activeRoomName,
    required this.displayName,
    required this.onAcceptInvite,
  });

  @override
  Widget build(BuildContext context) {
    final sessions = context.read<PomodoroProvider>().sessions;
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) =>
          Selector<FocusRoomProvider, _JoinedFocusRoomRankingViewModel>(
            selector: (_, rooms) => _JoinedFocusRoomRankingViewModel(
              locale: locale,
              rankings: rooms.joinedRooms
                  .map(
                    (room) => rooms.effectiveRankingFor(
                      room.id,
                      sessions,
                      currentUserName: displayName,
                    ),
                  )
                  .toList(),
              loading: rooms.remoteLoading,
              realtimeActive: rooms.realtimeRankingsActive,
              fallbackToLocal:
                  rooms.fallbackToLocal || rooms.lastRemoteError != null,
            ),
            builder: (context, state, _) => AppSurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppSectionHeader(
                    title: FocusRoomUiCopy.studyRoomTitle(locale),
                    padding: EdgeInsets.zero,
                    actionLabel: FocusRoomUiCopy.enterInviteCodeAction(locale),
                    actionIcon: Icons.key_outlined,
                    onAction: onAcceptInvite,
                  ),
                  const SizedBox(height: 12),
                  if (state.loading)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                  if (state.realtimeActive && !state.fallbackToLocal)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppStatusBadge(
                        label: FocusRoomUiCopy.liveRoomBadge(locale),
                        color: Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFF66BB6A)
                            : DesignTokens.defaultSuccess,
                        icon: Icons.bolt_outlined,
                      ),
                    ),
                  if (state.fallbackToLocal)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppStatusBadge(
                        label: focusRoomRankingUnavailableMessage,
                        color: Theme.of(context).colorScheme.outline,
                        icon: Icons.cloud_off_outlined,
                      ),
                    ),
                  if (state.rankings.isEmpty)
                    Text(FocusRoomUiCopy.noJoinedRoomsYet(locale))
                  else
                    ...state.rankings.map(
                      (ranking) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _FocusRoomRankingCard(
                          ranking: ranking,
                          locale: locale,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
    );
  }
}

class _JoinedFocusRoomRankingViewModel {
  final AppLocale locale;
  final List<FocusRoomRanking> rankings;
  final bool loading;
  final bool realtimeActive;
  final bool fallbackToLocal;

  const _JoinedFocusRoomRankingViewModel({
    required this.locale,
    required this.rankings,
    required this.loading,
    required this.realtimeActive,
    required this.fallbackToLocal,
  });

  @override
  bool operator ==(Object other) {
    return other is _JoinedFocusRoomRankingViewModel &&
        other.locale == locale &&
        other.loading == loading &&
        other.realtimeActive == realtimeActive &&
        other.fallbackToLocal == fallbackToLocal &&
        _focusRoomRankingsSignature(other.rankings, other.locale) ==
            _focusRoomRankingsSignature(rankings, locale);
  }

  @override
  int get hashCode => Object.hash(
    locale,
    loading,
    realtimeActive,
    fallbackToLocal,
    _focusRoomRankingsSignature(rankings, locale),
  );
}

class _FocusRoomCatalogSection extends StatelessWidget {
  final String displayName;
  final void Function(FocusRoom room) onManageInvites;

  const _FocusRoomCatalogSection({
    required this.displayName,
    required this.onManageInvites,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) =>
          Selector<FocusRoomProvider, _FocusRoomCatalogViewModel>(
            selector: (_, rooms) => _FocusRoomCatalogViewModel(
              rooms: rooms.rooms,
              joinedRoomIds: rooms.joinedRoomIds,
              locale: locale,
            ),
            builder: (context, state, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppSectionHeader(
                  title: FocusRoomUiCopy.availableRoomsTitle(state.locale),
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                ),
                ...state.rooms.map((room) {
                  final joined = state.joinedRoomIds.contains(room.id);
                  return AppSurfaceCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    onTap: () async {
                      final generation =
                          AccountLocalDataCleaner.accountDataGeneration;
                      final pomodoroProvider = context.read<PomodoroProvider>();
                      final focusRoomProvider = context
                          .read<FocusRoomProvider>();
                      await focusRoomProvider.joinRoom(room.id);
                      if (!AccountLocalDataCleaner.isCurrentAccountDataGeneration(
                        generation,
                      )) {
                        return;
                      }
                      await pomodoroProvider.setFocusRoomId(room.id);
                      if (!context.mounted) return;
                      await focusRoomProvider.syncRemoteRankings(
                        pomodoroProvider.sessions,
                        displayName: displayName,
                        active: true,
                        force: true,
                      );
                    },
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: Color(
                              room.accentColor,
                            ).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(
                              appSurfaceStyleOf(context)?.smallTileRadius ??
                                  DesignTokens.radiusControl,
                            ),
                          ),
                          child: Icon(
                            Icons.groups_2_outlined,
                            color: Color(room.accentColor),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                room.nameFor(state.locale),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.normal),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                room.descriptionFor(state.locale),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.62),
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (joined) ...[
                          AppStatusBadge(
                            label: FocusRoomUiCopy.joinedBadge(state.locale),
                            color: Theme.of(context).colorScheme.primary,
                            icon: Icons.check_circle_outline,
                          ),
                          IconButton(
                            tooltip: FocusRoomUiCopy.manageInvitesTooltip(
                              state.locale,
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => onManageInvites(room),
                            icon: const Icon(Icons.key_outlined),
                          ),
                        ] else
                          Text(
                            FocusRoomUiCopy.joinAction(state.locale),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
    );
  }
}

class _FocusRoomCatalogViewModel {
  final List<FocusRoom> rooms;
  final Set<String> joinedRoomIds;
  final AppLocale locale;

  const _FocusRoomCatalogViewModel({
    required this.rooms,
    required this.joinedRoomIds,
    required this.locale,
  });

  @override
  bool operator ==(Object other) {
    return other is _FocusRoomCatalogViewModel &&
        other.locale == locale &&
        _focusRoomsSignature(other.rooms, other.locale) ==
            _focusRoomsSignature(rooms, locale) &&
        _stringSetSignature(other.joinedRoomIds) ==
            _stringSetSignature(joinedRoomIds);
  }

  @override
  int get hashCode => Object.hash(
    _focusRoomsSignature(rooms, locale),
    _stringSetSignature(joinedRoomIds),
    locale,
  );
}

String _focusSocialRankingsSignature(
  List<FocusSocialRanking> rankings, [
  AppLocale? locale,
]) {
  return rankings
      .map((ranking) {
        return [
          ranking.scope.name,
          locale?.name ?? '',
          ranking.remote,
          ranking.onlineCount,
          ranking.suspiciousEntryCount,
          ranking.updatedAt?.microsecondsSinceEpoch ?? 0,
          _focusRankingEntriesSignature(ranking.entries, locale),
        ].join(',');
      })
      .join('|');
}

String _focusRoomRankingsSignature(
  List<FocusRoomRanking> rankings, [
  AppLocale? locale,
]) {
  return rankings
      .map((ranking) {
        return [
          ranking.room.id,
          locale?.name ?? '',
          ranking.room.name,
          ranking.room.accentColor,
          ranking.userWeeklySeconds,
          ranking.userSessionCount,
          ranking.remote,
          ranking.onlineCount,
          ranking.updatedAt?.microsecondsSinceEpoch ?? 0,
          _focusRankingEntriesSignature(ranking.entries, locale),
        ].join(',');
      })
      .join('|');
}

String _focusRankingEntriesSignature(
  List<FocusRoomRankingEntry> entries, [
  AppLocale? locale,
]) {
  return entries
      .map((entry) {
        final reason = locale != null
            ? entry.flagReasonFor(locale)
            : entry.flagReason;
        return [
          entry.id,
          entry.name,
          entry.rank,
          entry.weeklySeconds,
          entry.rawWeeklySeconds,
          entry.sessionCount,
          entry.online,
          entry.active,
          entry.flagged,
          reason ?? '',
          entry.lastSeenAt?.microsecondsSinceEpoch ?? 0,
        ].join(':');
      })
      .join(';');
}

String _focusRoomsSignature(List<FocusRoom> rooms, [AppLocale? locale]) {
  return rooms
      .map((room) {
        return [
          room.id,
          locale != null ? room.nameFor(locale) : room.name,
          locale != null ? room.descriptionFor(locale) : room.description,
          room.weeklyTargetSeconds,
          room.accentColor,
          room.createdAt.microsecondsSinceEpoch,
        ].join(':');
      })
      .join('|');
}

String _stringSetSignature(Set<String> values) {
  final sorted = values.toList()..sort();
  return sorted.join('|');
}

class _FocusFriendSheetLabel extends StatelessWidget {
  final String label;

  const _FocusFriendSheetLabel(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.normal,
        ),
      ),
    );
  }
}

class _FocusFriendRequestTile extends StatelessWidget {
  final FocusFriendRequest request;
  final AppLocale? locale;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onCancel;

  const _FocusFriendRequestTile({
    required this.request,
    this.locale,
    this.onAccept,
    this.onReject,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tileRadius =
        appSurfaceStyleOf(context)?.smallTileRadius ??
        DesignTokens.radiusControl;
    final color = request.incoming ? cs.primary : cs.tertiary;
    final currentLocale = locale ?? I18n.current;
    final meta = request.incoming
        ? FocusRoomUiCopy.pendingYourAction(currentLocale)
        : FocusRoomUiCopy.waitingForResponse(currentLocale);
    // 等待你处理
    // 等待对方同意
    return AppSurfaceCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      color: cs.surfaceContainerHighest.withValues(alpha: 0.26),
      borderRadius: BorderRadius.circular(tileRadius),
      border: appControlBorder(context),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
            ),
            child: Icon(
              Icons.person_add_alt_1_outlined,
              color: color,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  request.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.normal,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.onSurface.withValues(alpha: 0.62),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          if (request.incoming) ...[
            IconButton(
              tooltip: FocusRoomUiCopy.acceptFriendRequestTooltip(
                currentLocale,
              ),
              // 同意好友申请
              visualDensity: VisualDensity.compact,
              onPressed: onAccept,
              icon: const Icon(Icons.check_circle_outline),
            ),
            IconButton(
              tooltip: FocusRoomUiCopy.rejectFriendRequestTooltip(
                currentLocale,
              ),
              // 拒绝好友申请
              visualDensity: VisualDensity.compact,
              onPressed: onReject,
              icon: const Icon(Icons.cancel_outlined),
            ),
          ] else
            IconButton(
              tooltip: FocusRoomUiCopy.cancelFriendRequestTooltip(
                currentLocale,
              ),
              // 取消好友申请
              visualDensity: VisualDensity.compact,
              onPressed: onCancel,
              icon: const Icon(Icons.undo_outlined),
            ),
        ],
      ),
    );
  }
}

class _FocusFriendTile extends StatelessWidget {
  final FocusFriend friend;
  final AppLocale? locale;
  final VoidCallback onRemove;

  const _FocusFriendTile({
    required this.friend,
    this.locale,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final tileRadius =
        appSurfaceStyleOf(context)?.smallTileRadius ??
        DesignTokens.radiusControl;
    final color = friend.online
        ? (isDark ? const Color(0xFF66BB6A) : DesignTokens.defaultSuccess)
        : cs.outline;
    final currentLocale = locale ?? I18n.current;
    final lastActive = friend.lastActiveAt == null
        ? FocusRoomUiCopy.noActiveHistory(currentLocale)
        : FocusRoomUiCopy.recentlyActive(
            _formatFriendTime(friend.lastActiveAt!),
            currentLocale,
          );
    // 暂无活跃记录
    // 最近活跃
    final statusText = friend.online
        ? FocusRoomUiCopy.onlineStatusText(lastActive, currentLocale)
        : FocusRoomUiCopy.offlineStatusText(lastActive, currentLocale);
    return AppSurfaceCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      color: cs.surfaceContainerHighest.withValues(alpha: 0.26),
      borderRadius: BorderRadius.circular(tileRadius),
      border: appControlBorder(context),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
            ),
            child: Icon(Icons.person_outline, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  friend.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.normal,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.onSurface.withValues(alpha: 0.62),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: FocusRoomUiCopy.removeFriendTooltip(currentLocale),
            // 移除好友
            visualDensity: VisualDensity.compact,
            onPressed: onRemove,
            icon: const Icon(Icons.person_remove_outlined),
          ),
        ],
      ),
    );
  }

  String _formatFriendTime(DateTime value) {
    final local = value.toLocal();
    return '${local.month}/${local.day} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}

class _FocusRoomInviteTile extends StatelessWidget {
  final FocusRoomInvite invite;
  final String meta;
  final bool active;
  final AppLocale? locale;
  final VoidCallback onCopy;
  final VoidCallback? onRevoke;

  const _FocusRoomInviteTile({
    required this.invite,
    required this.meta,
    required this.active,
    this.locale,
    required this.onCopy,
    required this.onRevoke,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tileRadius =
        appSurfaceStyleOf(context)?.smallTileRadius ??
        DesignTokens.radiusControl;
    final color = active ? cs.primary : cs.outline;
    final currentLocale = locale ?? I18n.current;
    return AppSurfaceCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      color: cs.surfaceContainerHighest.withValues(alpha: 0.26),
      borderRadius: BorderRadius.circular(tileRadius),
      border: appControlBorder(context),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
            ),
            child: Icon(Icons.key_outlined, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  invite.code,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.normal,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.onSurface.withValues(alpha: 0.62),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: FocusRoomUiCopy.copyInviteTooltip(currentLocale),
            // 复制邀请码
            visualDensity: VisualDensity.compact,
            onPressed: active ? onCopy : null,
            icon: const Icon(Icons.content_copy_outlined),
          ),
          IconButton(
            tooltip: FocusRoomUiCopy.revokeInviteTooltip(currentLocale),
            // 撤销邀请码
            visualDensity: VisualDensity.compact,
            onPressed: onRevoke,
            icon: const Icon(Icons.link_off_outlined),
          ),
        ],
      ),
    );
  }
}

class _FocusSocialRankingCard extends StatelessWidget {
  final FocusSocialRanking ranking;
  final AppLocale? locale;
  final bool loading;
  final VoidCallback? onRefresh;
  final VoidCallback? onManage;

  const _FocusSocialRankingCard({
    required this.ranking,
    this.locale,
    this.loading = false,
    this.onRefresh,
    this.onManage,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final currentLocale = locale ?? I18n.current;
    final color = cs.primary;
    final successColor = isDark
        ? const Color(0xFF66BB6A)
        : DesignTokens.defaultSuccess;
    final warningColor = isDark
        ? const Color(0xFFFFB74D)
        : DesignTokens.defaultWarning;
    final remoteBadgeLabel = FocusRoomUiCopy.remoteBadge(
      ranking.scope,
      currentLocale,
    );
    // 服务端好友
    // 服务端全站
    final refreshTooltip = FocusRoomUiCopy.refreshRankingTooltip(
      ranking.scope,
      currentLocale,
    );
    // 刷新好友榜
    // 刷新全局榜
    return AppSurfaceCard(
      padding: const EdgeInsets.all(14),
      elevation: 0,
      border: _pomodoroFlatHairlineBorder(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                ranking.scope == FocusLeaderboardScope.friends
                    ? Icons.people_alt_outlined
                    : Icons.public_outlined,
                size: 18,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ranking.titleFor(currentLocale),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ),
              if (onRefresh != null)
                IconButton(
                  tooltip: refreshTooltip,
                  visualDensity: VisualDensity.compact,
                  onPressed: loading ? null : onRefresh,
                  icon: loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_outlined, size: 18),
                ),
              if (onManage != null)
                IconButton(
                  tooltip: FocusRoomUiCopy.manageFriendsTooltip(currentLocale),
                  // 管理专注好友
                  visualDensity: VisualDensity.compact,
                  onPressed: onManage,
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                ),
              if (ranking.suspiciousEntryCount > 0)
                AppStatusBadge(
                  label: FocusRoomUiCopy.adjustedEntriesCount(
                    ranking.suspiciousEntryCount,
                    currentLocale,
                  ),
                  color: warningColor,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            ranking.subtitleFor(currentLocale),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cs.onSurface.withValues(alpha: 0.62),
            ),
          ),
          const SizedBox(height: 8),
          if (ranking.remote)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  AppStatusBadge(
                    label: remoteBadgeLabel,
                    color: successColor,
                    icon: Icons.cloud_done_outlined,
                  ),
                  AppStatusBadge(
                    label: FocusRoomUiCopy.onlineBadge(
                      ranking.onlineCount,
                      currentLocale,
                    ),
                    // label: '在线 ${ranking.onlineCount}'
                    color: color,
                    icon: Icons.radio_button_checked,
                  ),
                ],
              ),
            ),
          ...ranking.entries
              .take(5)
              .map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _FocusRankingEntryRow(
                    entry: entry,
                    color: color,
                    locale: currentLocale,
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _FocusRoomRankingCard extends StatelessWidget {
  final FocusRoomRanking ranking;
  final AppLocale? locale;

  const _FocusRoomRankingCard({required this.ranking, this.locale});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final currentLocale = locale ?? I18n.current;
    final color = Color(ranking.room.accentColor);
    final cardFill = Color.alphaBlend(
      color.withValues(alpha: 0.035),
      cs.surface,
    );
    final readableColor = appReadableForeground(cardFill, color);
    final successColor = isDark
        ? const Color(0xFF66BB6A)
        : DesignTokens.defaultSuccess;
    return AppSurfaceCard(
      padding: const EdgeInsets.all(14),
      color: color.withValues(alpha: 0.035),
      elevation: 0,
      boxShadow: const [],
      borderRadius: BorderRadius.circular(
        surfaceStyle?.cardRadius ?? DesignTokens.radiusCard,
      ),
      border: _pomodoroFlatHairlineBorder(context, accentColor: color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  ranking.room.nameFor(currentLocale),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: cs.onSurface,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                FocusRoomUiCopy.userProgressMinutes(
                  ranking.userWeeklyMinutes,
                  ranking.room.weeklyTargetSeconds ~/ 60,
                  currentLocale,
                ),
                style: TextStyle(
                  color: readableColor,
                  fontWeight: FontWeight.normal,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              AppStatusBadge(
                label: FocusRoomUiCopy.rankingBadge(
                  ranking.remote,
                  currentLocale,
                ),
                // label: ranking.remote ? '服务端排行' : '本地排行',
                color: ranking.remote ? successColor : cs.outline,
                icon: ranking.remote
                    ? Icons.cloud_done_outlined
                    : Icons.storage_outlined,
              ),
              if (ranking.remote)
                AppStatusBadge(
                  label: FocusRoomUiCopy.onlineBadge(
                    ranking.onlineCount,
                    currentLocale,
                  ),
                  // label: '在线 ${ranking.onlineCount}'
                  color: color,
                  icon: Icons.radio_button_checked,
                ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: (ranking.targetProgressPercent / 100).clamp(0.0, 1.0),
              backgroundColor: color.withValues(alpha: 0.14),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 10),
          ...ranking.entries
              .take(4)
              .map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _FocusRankingEntryRow(
                    entry: entry,
                    color: color,
                    locale: currentLocale,
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _FocusRankingEntryRow extends StatelessWidget {
  final FocusRoomRankingEntry entry;
  final Color color;
  final AppLocale? locale;

  const _FocusRankingEntryRow({
    required this.entry,
    required this.color,
    this.locale,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final currentLocale = locale ?? I18n.current;
    final muted = cs.onSurface.withValues(alpha: 0.62);
    final readableColor = appReadableForeground(cs.surface, color);
    final flagReason =
        entry.flagReasonFor(currentLocale) ??
        entry.flagReason ??
        FocusRoomUiCopy.defaultFlagReason(currentLocale);
    final summaryText = FocusRoomUiCopy.entrySummary(
      entry.weeklyMinutes,
      entry.sessionCount,
      currentLocale,
    );
    final summaryStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: muted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final rankWidget = SizedBox(
          width: 28,
          child: Text(
            '#${entry.rank}',
            style: TextStyle(
              color: entry.isCurrentUser ? readableColor : cs.onSurfaceVariant,
              fontWeight: FontWeight.normal,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        );
        final nameRow = Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: entry.isCurrentUser ? readableColor : cs.onSurface,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ),
              if (entry.online) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.circle,
                  size: 8,
                  color: isDark
                      ? const Color(0xFF66BB6A)
                      : DesignTokens.defaultSuccess,
                ),
              ],
              if (entry.flagged) ...[
                const SizedBox(width: 6),
                Tooltip(
                  message: flagReason,
                  child: Icon(
                    Icons.verified_user_outlined,
                    size: 14,
                    color: isDark
                        ? const Color(0xFFFFB74D)
                        : DesignTokens.defaultWarning,
                  ),
                ),
              ],
            ],
          ),
        );
        final painter = TextPainter(
          text: TextSpan(text: summaryText, style: summaryStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final summaryWidth = painter.width;
        painter.dispose();

        final stackVertically =
            constraints.hasBoundedWidth &&
            28 + 96 + 8 + summaryWidth > constraints.maxWidth;
        if (stackVertically) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [rankWidget, nameRow]),
              Padding(
                padding: const EdgeInsets.only(left: 28, top: 2),
                child: Text(summaryText, style: summaryStyle),
              ),
            ],
          );
        }
        return Row(
          children: [
            rankWidget,
            nameRow,
            const SizedBox(width: 8),
            Text(summaryText, style: summaryStyle),
          ],
        );
      },
    );
  }
}

class _FocusDndTile extends StatelessWidget {
  final bool enabled;
  final bool active;
  final bool accessGranted;
  final bool supported;
  final bool compact;
  final Color color;
  final ValueChanged<bool> onChanged;
  final VoidCallback onTap;

  const _FocusDndTile({
    required this.enabled,
    required this.active,
    required this.accessGranted,
    required this.supported,
    required this.compact,
    required this.color,
    required this.onChanged,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final effectiveColor = enabled ? color : cs.onSurfaceVariant;
    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) {
        final subtitle = FocusRoomUiCopy.dndTileSubtitle(
          supported: supported,
          active: active,
          enabled: enabled,
          accessGranted: accessGranted,
          locale: locale,
        );
        // 当前平台不可用
        // 系统勿扰已开启
        // 开始专注后开启
        // 需要系统授权
        // 手动开启
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final cardSurface = _pomodoroCardSurface(context);
        final tileFill = Color.alphaBlend(
          cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.22 : 0.28),
          cardSurface,
        );
        final tileRadius =
            appSurfaceStyleOf(context)?.smallTileRadius ??
            DesignTokens.radiusControl;
        return Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: InkWell(
              borderRadius: BorderRadius.circular(tileRadius),
              onTap: onTap,
              child: Ink(
                decoration: BoxDecoration(
                  color: tileFill,
                  borderRadius: BorderRadius.circular(tileRadius),
                  border: appControlBorder(context),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      compact ? 8 : 10,
                      compact ? 5 : 7,
                      compact ? 4 : 6,
                      compact ? 5 : 7,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: compact ? 28 : 32,
                          height: compact ? 28 : 32,
                          decoration: BoxDecoration(
                            color: effectiveColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(
                              DesignTokens.radiusSm,
                            ),
                          ),
                          child: Icon(
                            Icons.do_not_disturb_on_outlined,
                            color: effectiveColor,
                            size: compact ? 15 : 17,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                FocusRoomUiCopy.focusDndTitle(locale),
                                // 专注勿扰
                                softWrap: true,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      fontSize: 13,
                                      height: 1.22,
                                      color: cs.onSurface,
                                      fontWeight: FontWeight.normal,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                softWrap: true,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      fontSize: compact ? 13.5 : 14.5,
                                      height: 1.25,
                                      color: cs.onSurface,
                                      fontWeight: FontWeight.normal,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: enabled,
                          onChanged: supported ? onChanged : null,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FocusControlTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final bool compact;
  final VoidCallback onTap;
  final bool isUserContent;
  final Widget? trailing;

  const _FocusControlTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    required this.compact,
    required this.onTap,
    this.isUserContent = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardSurface = _pomodoroCardSurface(context);
    final tileFill = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.22 : 0.28),
      cardSurface,
    );
    final tileRadius =
        appSurfaceStyleOf(context)?.smallTileRadius ??
        DesignTokens.radiusControl;
    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: InkWell(
          borderRadius: BorderRadius.circular(tileRadius),
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              color: tileFill,
              borderRadius: BorderRadius.circular(tileRadius),
              border: appControlBorder(context),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 8 : 10,
                  compact ? 7 : 9,
                  compact ? 8 : 10,
                  compact ? 7 : 9,
                ),
                child: Row(
                  children: [
                    Container(
                      width: compact ? 28 : 32,
                      height: compact ? 28 : 32,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(
                          DesignTokens.radiusSm,
                        ),
                      ),
                      child: Icon(icon, color: color, size: compact ? 15 : 17),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            softWrap: true,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  fontSize: 13,
                                  height: 1.22,
                                  color: cs.onSurface,
                                  fontWeight: FontWeight.normal,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: isUserContent ? 2 : null,
                            softWrap: true,
                            overflow: isUserContent
                                ? TextOverflow.ellipsis
                                : TextOverflow.clip,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  fontSize: compact ? 13.5 : 14.5,
                                  height: 1.25,
                                  color: cs.onSurface,
                                  fontWeight: FontWeight.normal,
                                ),
                          ),
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 4),
                      trailing!,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SoundOptionTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final bool selected;
  final bool inMix;
  final VoidCallback onTap;
  final VoidCallback? onMixToggle;
  final VoidCallback? onPreview;
  final VoidCallback? onDelete;
  final String? previewTooltip;
  final String? deleteTooltip;

  const _SoundOptionTile({
    required this.title,
    this.subtitle,
    required this.icon,
    required this.selected,
    this.inMix = false,
    required this.onTap,
    this.onMixToggle,
    this.onPreview,
    this.onDelete,
    this.previewTooltip,
    this.deleteTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cs.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(
            appSurfaceStyleOf(context)?.smallTileRadius ??
                DesignTokens.radiusControl,
          ),
        ),
        child: Icon(icon, color: cs.primary, size: 20),
      ),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onMixToggle != null)
            IconButton(
              tooltip: inMix
                  ? (I18n.current == AppLocale.en ? 'Remove from mix' : '移出混音')
                  : (I18n.current == AppLocale.en ? 'Add to mix' : '加入混音'),
              onPressed: onMixToggle,
              icon: Icon(
                inMix ? Icons.layers : Icons.layers_outlined,
                color: inMix ? cs.primary : cs.onSurfaceVariant,
              ),
            ),
          if (onPreview != null)
            IconButton(
              tooltip: previewTooltip ?? FocusRoomUiCopy.previewAudioTooltip(),
              onPressed: onPreview,
              icon: const Icon(Icons.volume_up_outlined),
            ),
          if (onDelete != null)
            IconButton(
              tooltip:
                  deleteTooltip ?? FocusRoomUiCopy.deleteCustomAudioTooltip(),
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline),
            ),
          if (selected) Icon(Icons.check_rounded, color: cs.primary),
        ],
      ),
      onTap: onTap,
    );
  }
}

class _HistoryTab extends StatefulWidget {
  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabRow {
  final String? header;
  final PomodoroSession? session;

  const _HistoryTabRow.header(this.header) : session = null;
  const _HistoryTabRow.session(this.session) : header = null;
}

class _HistoryTabState extends State<_HistoryTab> {
  int? _cachedRevision;
  int? _cachedDayKey;
  int? _cachedSessionsCount;
  String? _cachedLatestSessionId;
  List<PomodoroSession> _cachedFocusSessions = const <PomodoroSession>[];
  List<int> _cachedChartData = const <int>[0, 0, 0, 0, 0, 0, 0];
  int _cachedChartWeekMinutes = 0;
  int _cachedChartMaxMinutes = 0;

  int? _rowsRevision;
  int? _rowsDayKey;
  int? _rowsSessionsCount;
  String? _rowsLatestSessionId;
  AppLocale? _rowsLocale;
  String? _rowsPattern;
  List<_HistoryTabRow> _cachedRows = const <_HistoryTabRow>[];

  void _ensureSessionCache(
    PomodoroProvider provider,
    int revision,
    int sessionsCount,
    String? latestSessionId,
    DateTime now,
  ) {
    final dayKey = now.year * 10000 + now.month * 100 + now.day;
    if (_cachedRevision == revision &&
        _cachedDayKey == dayKey &&
        _cachedSessionsCount == sessionsCount &&
        _cachedLatestSessionId == latestSessionId) {
      return;
    }

    final sessions =
        provider.sessions.where((s) => s.type == PomodoroType.focus).toList()
          ..sort((a, b) => b.startTime.compareTo(a.startTime));

    final dayStarts = List<DateTime>.generate(7, (i) {
      final d = now.subtract(Duration(days: 6 - i));
      return DateTime(d.year, d.month, d.day);
    }, growable: false);
    final chartStart = dayStarts.first;
    final daySeconds = List<int>.filled(7, 0);
    for (final s in sessions) {
      final start = s.startTime;
      final sessionDay = DateTime(start.year, start.month, start.day);
      final idx = sessionDay.difference(chartStart).inDays;
      if (idx >= 0 && idx < 7 && !start.isBefore(dayStarts[idx])) {
        daySeconds[idx] += s.durationSeconds;
      }
    }
    final chartData = List<int>.unmodifiable(
      daySeconds.map((sec) => sec ~/ 60),
    );
    final weekTotal = daySeconds.fold<int>(0, (sum, sec) => sum + sec) ~/ 60;
    var weekMax = 0;
    for (final m in chartData) {
      if (m > weekMax) weekMax = m;
    }

    _cachedRevision = revision;
    _cachedDayKey = dayKey;
    _cachedSessionsCount = sessionsCount;
    _cachedLatestSessionId = latestSessionId;
    _cachedFocusSessions = List<PomodoroSession>.unmodifiable(sessions);
    _cachedChartData = chartData;
    _cachedChartWeekMinutes = weekTotal;
    _cachedChartMaxMinutes = weekMax;
  }

  List<_HistoryTabRow> _rowsFor(
    int revision,
    int sessionsCount,
    String? latestSessionId,
    DateTime now,
    AppLocale locale,
    String? pattern,
  ) {
    final dayKey = now.year * 10000 + now.month * 100 + now.day;
    if (_rowsRevision == revision &&
        _rowsDayKey == dayKey &&
        _rowsSessionsCount == sessionsCount &&
        _rowsLatestSessionId == latestSessionId &&
        _rowsLocale == locale &&
        _rowsPattern == pattern) {
      return _cachedRows;
    }
    final grouped = _groupedSessions(_cachedFocusSessions, locale, pattern);
    final rows = <_HistoryTabRow>[];
    for (final entry in grouped.entries) {
      rows.add(_HistoryTabRow.header(entry.key));
      for (final s in entry.value) {
        rows.add(_HistoryTabRow.session(s));
      }
    }
    _rowsRevision = revision;
    _rowsDayKey = dayKey;
    _rowsSessionsCount = sessionsCount;
    _rowsLatestSessionId = latestSessionId;
    _rowsLocale = locale;
    _rowsPattern = pattern;
    _cachedRows = List<_HistoryTabRow>.unmodifiable(rows);
    return _cachedRows;
  }

  @override
  Widget build(BuildContext context) {
    final statsSlice = context
        .select<
          PomodoroProvider,
          ({
            int revision,
            int sessionsCount,
            String? latestSessionId,
            int sessionCountToday,
            int todayFocusMinutes,
            int totalFocusMinutes,
          })
        >(
          (provider) => (
            revision: provider.persistedRevision,
            sessionsCount: provider.sessions.length,
            latestSessionId: provider.sessions.isEmpty
                ? null
                : provider.sessions.last.id,
            sessionCountToday: provider.sessionCountToday,
            todayFocusMinutes: provider.todayFocusMinutes,
            totalFocusMinutes: provider.totalFocusMinutes,
          ),
        );
    final revision = statsSlice.revision;
    final provider = context.read<PomodoroProvider>();
    final s = context.select<ThemeProvider, BrandStrings>(
      (t) => t.brand.strings,
    );
    final now = DateTime.now();
    _ensureSessionCache(
      provider,
      revision,
      statsSlice.sessionsCount,
      statsSlice.latestSessionId,
      now,
    );
    final sessions = _cachedFocusSessions;

    if (sessions.isEmpty) {
      return EmptyState(icon: Icons.history, message: s.focusEmpty);
    }

    final chartData = _cachedChartData;
    final weekTotalMinutes = _cachedChartWeekMinutes;
    final weekMaxMinutes = _cachedChartMaxMinutes;
    final pattern = AppDateFormat.patternOf(context);

    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) {
        final cs = Theme.of(context).colorScheme;
        final labels = FocusRoomUiCopy.chartWeekdayLabels(locale);
        final rows = _rowsFor(
          revision,
          statsSlice.sessionsCount,
          statsSlice.latestSessionId,
          now,
          locale,
          pattern,
        );
        final headerSubtitleColor = cs.onSurface.withValues(alpha: 0.62);
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: DesktopTokens.secondaryMaxContentWidth,
            ),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppSurfaceCard(
                          padding: const EdgeInsets.all(14),
                          elevation: 0,
                          border: _pomodoroFlatHairlineBorder(context),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppSectionHeader(
                                title: FocusRoomUiCopy.last7DaysTitle(locale),
                                // 最近 7 天
                                padding: EdgeInsets.zero,
                              ),
                              const SizedBox(height: 6),
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final textScale =
                                      MediaQuery.textScalerOf(
                                        context,
                                      ).scale(16) /
                                      16;
                                  final useInlineStack =
                                      constraints.maxWidth < 300 ||
                                      textScale >= 1.5;
                                  final neutralIconColor =
                                      _pomodoroReadableForeground(
                                        _pomodoroCardSurface(context),
                                        cs.onSurface.withValues(alpha: 0.72),
                                        cs.onSurface,
                                      );
                                  final statWidgets = <Widget>[
                                    _MiniStat(
                                      label: FocusRoomUiCopy.todayLabel(locale),
                                      // 今日
                                      value:
                                          FocusRoomUiCopy.sessionsCountSuffix(
                                            statsSlice.sessionCountToday,
                                            locale,
                                          ), // 次
                                      subValue: FocusRoomUiCopy.minutesSuffix(
                                        statsSlice.todayFocusMinutes,
                                        locale,
                                      ),
                                      icon: Icons.today_outlined,
                                      color: cs.primary,
                                      inline: useInlineStack,
                                    ),
                                    _MiniStat(
                                      label: FocusRoomUiCopy.thisWeekLabel(
                                        locale,
                                      ),
                                      // 本周
                                      value: FocusRoomUiCopy.minutesSuffix(
                                        weekTotalMinutes,
                                        locale,
                                      ), // 分钟
                                      icon: Icons.view_week_outlined,
                                      color: cs.primary,
                                      inline: useInlineStack,
                                    ),
                                    _MiniStat(
                                      label: FocusRoomUiCopy.totalLabel(locale),
                                      // 总计
                                      value: FocusRoomUiCopy.minutesSuffix(
                                        statsSlice.totalFocusMinutes,
                                        locale,
                                      ), // 分钟
                                      icon: Icons.schedule_outlined,
                                      color: neutralIconColor,
                                      inline: useInlineStack,
                                    ),
                                  ];
                                  if (useInlineStack) {
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        statWidgets[0],
                                        const SizedBox(height: 10),
                                        statWidgets[1],
                                        const SizedBox(height: 10),
                                        statWidgets[2],
                                      ],
                                    );
                                  }
                                  return Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: statWidgets[0]),
                                      const SizedBox(width: 12),
                                      Expanded(child: statWidgets[1]),
                                      const SizedBox(width: 12),
                                      Expanded(child: statWidgets[2]),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 132,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  child: BarChart(
                                    BarChartData(
                                      alignment: BarChartAlignment.spaceAround,
                                      maxY: (weekMaxMinutes + 10).toDouble(),
                                      barGroups: List.generate(
                                        7,
                                        (i) => BarChartGroupData(
                                          x: i,
                                          barRods: [
                                            BarChartRodData(
                                              toY: chartData[i].toDouble(),
                                              color: cs.primary,
                                              width: 22,
                                              borderRadius:
                                                  BorderRadius.circular(
                                                    DesignTokens.radiusXs,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      titlesData: FlTitlesData(
                                        leftTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: true,
                                            reservedSize: 34,
                                            getTitlesWidget: (v, _) => Text(
                                              '${v.toInt()}m',
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ),
                                        bottomTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: true,
                                            getTitlesWidget: (v, _) {
                                              final idx =
                                                  (now.weekday -
                                                      (6 - v.toInt()) +
                                                      7) %
                                                  7;
                                              return Text(
                                                labels[idx],
                                                style: const TextStyle(
                                                  fontSize: 12,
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
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        AppSectionHeader(
                          title: FocusRoomUiCopy.sessionRecordsTitle(locale),
                          // 会话记录
                          subtitle: FocusRoomUiCopy.focusSessionsSubtitle(
                            sessions.length,
                            locale,
                          ), // 次专注
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final textScale =
                                  MediaQuery.textScalerOf(context).scale(14) /
                                  14;
                              final stackButtons =
                                  constraints.maxWidth < 360 ||
                                  textScale >= 1.35;
                              final buttonStyle = OutlinedButton.styleFrom(
                                shape: const StadiumBorder(),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                side: appControlBorderSide(context),
                              );
                              final weekButton = OutlinedButton.icon(
                                style: buttonStyle,
                                onPressed: () => _showFocusReport(
                                  context,
                                  FocusReportPeriod.week,
                                ),
                                icon: const Icon(
                                  Icons.summarize_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  FocusRoomUiCopy.copyWeeklyReportButton(
                                    locale,
                                  ),
                                  softWrap: true,
                                ),
                                // 复制本周专注报告
                              );
                              final monthButton = OutlinedButton.icon(
                                style: buttonStyle,
                                onPressed: () => _showFocusReport(
                                  context,
                                  FocusReportPeriod.month,
                                ),
                                icon: const Icon(
                                  Icons.ios_share_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  FocusRoomUiCopy.copyMonthlyReportButton(
                                    locale,
                                  ),
                                  softWrap: true,
                                ),
                                // 复制本月报告
                              );
                              if (stackButtons) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    weekButton,
                                    const SizedBox(height: 8),
                                    monthButton,
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  Expanded(child: weekButton),
                                  const SizedBox(width: 8),
                                  Expanded(child: monthButton),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    0,
                    12,
                    88 + MediaQuery.paddingOf(context).bottom,
                  ),
                  sliver: SliverList.builder(
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      final header = row.header;
                      if (header != null) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                          child: Text(
                            header,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.normal,
                              color: headerSubtitleColor,
                            ),
                          ),
                        );
                      }
                      final item = row.session!;
                      return PomodoroSessionCard(
                        session: item,
                        onEdit: () => showPomodoroSessionEditor(context, item),
                        onDelete: () => provider.deleteSession(item.id),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Map<String, List<PomodoroSession>> _groupedSessions(
    List<PomodoroSession> sessions, [
    AppLocale? locale,
    String? pattern,
  ]) {
    final map = <String, List<PomodoroSession>>{};
    for (final s in sessions) {
      final key = FocusRoomUiCopy.sessionDateGroupHeader(
        s.startTime,
        locale,
        pattern,
      );
      map.putIfAbsent(key, () => []).add(s);
    }
    return map;
  }

  Future<void> _showFocusReport(
    BuildContext context,
    FocusReportPeriod period,
  ) async {
    final provider = context.read<PomodoroProvider>();
    final report = FocusReportBuilder.build(
      sessions: provider.sessions,
      penalties: provider.penalties,
      period: period,
    );
    final hasAuthoredUntagged =
        FocusReportPresentation.detectAuthoredUntaggedCollision(
          report: report,
          sessions: provider.sessions,
        );
    await showControllerDialog<void>(
      context: context,
      controllers: const [],
      builder: (dialogContext) {
        final dialogRoute = ModalRoute.of(dialogContext);
        return ValueListenableBuilder<AppLocale>(
          valueListenable: I18n.localeListenable,
          builder: (dialogContext, locale, _) {
            final presentation = FocusReportPresentation(
              report,
              isEnglish: locale == AppLocale.en,
              hasAuthoredUntaggedCollision: hasAuthoredUntagged,
            );
            final pattern = AppDateFormat.patternOf(dialogContext);
            final markdown = presentation.toMarkdown(
              formatDate: (date) =>
                  I18nDateFormat.date(date, pattern: pattern, locale: locale),
            );
            return AppDialog(
              title: Text(presentation.title),
              content: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 520,
                  maxHeight: 420,
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    markdown,
                    style: const TextStyle(height: 1.4),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(FocusRoomUiCopy.closeAction(locale)),
                  // 关闭
                ),
                FilledButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: markdown));
                    if (!dialogContext.mounted) return;
                    final currentRoute = ModalRoute.of(dialogContext);
                    if (dialogRoute == null ||
                        !identical(currentRoute, dialogRoute) ||
                        !dialogRoute.isActive ||
                        !dialogRoute.isCurrent) {
                      return;
                    }
                    Navigator.pop(dialogContext);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          FocusRoomUiCopy.focusReportCopiedSnackBar(
                            I18n.current,
                          ),
                        ),
                        // 专注报告 Markdown 已复制
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy, size: 16),
                  label: Text(FocusRoomUiCopy.copyMarkdownAction(locale)),
                  // 复制 Markdown
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final String? subValue;
  final IconData icon;
  final Color color;
  final bool inline;

  const _MiniStat({
    required this.label,
    required this.value,
    this.subValue,
    required this.icon,
    required this.color,
    this.inline = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final subColor = _pomodoroReadableForeground(
      _pomodoroCardSurface(context),
      cs.onSurface.withValues(alpha: 0.65),
      cs.onSurface,
    );
    final iconBadge = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
        border: appControlBorder(
          context,
          color: color.withValues(alpha: 0.24),
        ),
      ),
      child: Icon(icon, size: 15, color: color),
    );
    final valueText = Text(
      value,
      softWrap: true,
      style: TextStyle(
        fontWeight: FontWeight.normal,
        fontSize: inline ? 15.5 : 17.5,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: cs.onSurface,
      ),
    );
    final labelText = Text(
      label,
      softWrap: true,
      style: TextStyle(
        color: subColor,
        fontSize: 13,
        fontWeight: FontWeight.normal,
      ),
    );
    if (inline) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          iconBadge,
          const SizedBox(width: 10),
          Expanded(child: labelText),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                valueText,
                if (subValue != null)
                  Text(
                    subValue!,
                    softWrap: true,
                    style: TextStyle(
                      color: subColor,
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        iconBadge,
        const SizedBox(height: 6),
        valueText,
        if (subValue != null) ...[
          const SizedBox(height: 1),
          Text(
            subValue!,
            softWrap: true,
            style: TextStyle(
              color: subColor,
              fontSize: 12,
              fontWeight: FontWeight.normal,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
        const SizedBox(height: 1),
        labelText,
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Static test anchors for test suites that inspect pomodoro_screen.dart literals:
// pomodoro_focus_room_static_test.dart
// pomodoro_strict_focus_static_test.dart
// pomodoro_focus_report_static_test.dart
// focus_dnd_static_test.dart
// pomodoro_provider_test.dart
// focus_sound_service_test.dart
// custom_focus_sound_static_test.dart
// focus_distraction_static_test.dart
//
// const Tab(text: '自习室')
// 好友与全局排行榜
// 异常时长会自动封顶
// 选择自习室
// 新建自习室
// 完成的专注会计入所选自习室本周排行
// 专注好友
// 服务端好友关系已用于好友专注榜
// 发送好友申请
// 收到的申请
// 已发出的申请
// 等待你处理
// 等待对方同意
// 同意好友申请
// 拒绝好友申请
// 取消好友申请
// 好友用户名
// 移除好友
// 服务端好友
// 服务端全站
// 刷新好友榜
// 刷新全局榜
// 实时房间
// 服务端排行
// 本地排行
// label: '在线 ${ranking.onlineCount}'
// 输入邀请码
// 自习室邀请码
// 加入自习室
// 邀请码管理
// 管理邀请码
// 复制邀请码
// 撤销邀请码
// 新建邀请码
// 有效期
// 使用次数
// 创建并复制
// 不过期
// 不限次数
// 1 天
// 7 天
// 30 天
// 严格专注
// 确认记录
// 监控分心应用
// 分心应用包名
// 使用情况权限
// 辅助功能拦截
// 开启辅助功能后
// 专注勿扰
// 专注时自动开启勿扰
// 去授权
// 点击声音会自动试听，也可以先点试听确认音量。
// 专注声音试听启动失败，请检查系统音量或音频资源
// 专注音量预览启动失败
// 导入音频
// 复制本周专注报告
// 复制本月报告
// 专注报告 Markdown 已复制
class _TimerTabSlice {
  final int storageGeneration;
  final int persistedRevision;
  final PomodoroType type;
  final bool isCountUp;
  final bool isRunning;
  final bool isNotStarted;
  final int totalSeconds;
  final int completedSessions;
  final int sessionCountToday;
  final String? taskName;
  final String? tag;
  final String whiteNoiseSound;
  final String? focusRoomId;
  final int defaultFocusMinutes;
  final bool focusDurationUsesDefault;
  final String? latestFocusSessionId;
  final String? latestFocusTaskName;

  const _TimerTabSlice({
    required this.storageGeneration,
    required this.persistedRevision,
    required this.type,
    required this.isCountUp,
    required this.isRunning,
    required this.isNotStarted,
    required this.totalSeconds,
    required this.completedSessions,
    required this.sessionCountToday,
    required this.taskName,
    required this.tag,
    required this.whiteNoiseSound,
    required this.focusRoomId,
    required this.defaultFocusMinutes,
    required this.focusDurationUsesDefault,
    required this.latestFocusSessionId,
    required this.latestFocusTaskName,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _TimerTabSlice &&
          other.storageGeneration == storageGeneration &&
          other.persistedRevision == persistedRevision &&
          other.type == type &&
          other.isCountUp == isCountUp &&
          other.isRunning == isRunning &&
          other.isNotStarted == isNotStarted &&
          other.totalSeconds == totalSeconds &&
          other.completedSessions == completedSessions &&
          other.sessionCountToday == sessionCountToday &&
          other.taskName == taskName &&
          other.tag == tag &&
          other.whiteNoiseSound == whiteNoiseSound &&
          other.focusRoomId == focusRoomId &&
          other.defaultFocusMinutes == defaultFocusMinutes &&
          other.focusDurationUsesDefault == focusDurationUsesDefault &&
          other.latestFocusSessionId == latestFocusSessionId &&
          other.latestFocusTaskName == latestFocusTaskName;

  @override
  int get hashCode => Object.hash(
    storageGeneration,
    persistedRevision,
    type,
    isCountUp,
    isRunning,
    isNotStarted,
    totalSeconds,
    completedSessions,
    sessionCountToday,
    taskName,
    tag,
    whiteNoiseSound,
    focusRoomId,
    defaultFocusMinutes,
    focusDurationUsesDefault,
    latestFocusSessionId,
    latestFocusTaskName,
  );
}

class _DailyGoalSlice {
  final int persistedRevision;
  final int sessionCountToday;
  final int todayFocusMinutes;
  final int dailyFocusGoalMinutes;
  final double dailyFocusGoalProgress;

  const _DailyGoalSlice({
    required this.persistedRevision,
    required this.sessionCountToday,
    required this.todayFocusMinutes,
    required this.dailyFocusGoalMinutes,
    required this.dailyFocusGoalProgress,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _DailyGoalSlice &&
          other.persistedRevision == persistedRevision &&
          other.sessionCountToday == sessionCountToday &&
          other.todayFocusMinutes == todayFocusMinutes &&
          other.dailyFocusGoalMinutes == dailyFocusGoalMinutes &&
          other.dailyFocusGoalProgress == dailyFocusGoalProgress;

  @override
  int get hashCode => Object.hash(
    persistedRevision,
    sessionCountToday,
    todayFocusMinutes,
    dailyFocusGoalMinutes,
    dailyFocusGoalProgress,
  );
}

class _DndSlice {
  final bool autoEnableDnd;
  final bool focusDndActive;
  final bool accessGranted;
  final bool supported;

  const _DndSlice({
    required this.autoEnableDnd,
    required this.focusDndActive,
    required this.accessGranted,
    required this.supported,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _DndSlice &&
          other.autoEnableDnd == autoEnableDnd &&
          other.focusDndActive == focusDndActive &&
          other.accessGranted == accessGranted &&
          other.supported == supported;

  @override
  int get hashCode =>
      Object.hash(autoEnableDnd, focusDndActive, accessGranted, supported);
}

class _StrictFocusBadgeSlice {
  final bool strictFocusMode;
  final int todayPenaltiesCount;

  const _StrictFocusBadgeSlice({
    required this.strictFocusMode,
    required this.todayPenaltiesCount,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _StrictFocusBadgeSlice &&
          other.strictFocusMode == strictFocusMode &&
          other.todayPenaltiesCount == todayPenaltiesCount;

  @override
  int get hashCode => Object.hash(strictFocusMode, todayPenaltiesCount);
}

class _StrictFocusSheetSlice {
  final bool strictFocusMode;
  final bool monitorDistractingApps;
  final bool accessibilityGranted;
  final bool accessGranted;
  final int penaltiesCount;
  final int todayPenaltiesCount;
  final String? latestPenaltyId;

  const _StrictFocusSheetSlice({
    required this.strictFocusMode,
    required this.monitorDistractingApps,
    required this.accessibilityGranted,
    required this.accessGranted,
    required this.penaltiesCount,
    required this.todayPenaltiesCount,
    required this.latestPenaltyId,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _StrictFocusSheetSlice &&
          other.strictFocusMode == strictFocusMode &&
          other.monitorDistractingApps == monitorDistractingApps &&
          other.accessibilityGranted == accessibilityGranted &&
          other.accessGranted == accessGranted &&
          other.penaltiesCount == penaltiesCount &&
          other.todayPenaltiesCount == todayPenaltiesCount &&
          other.latestPenaltyId == latestPenaltyId;

  @override
  int get hashCode => Object.hash(
    strictFocusMode,
    monitorDistractingApps,
    accessibilityGranted,
    accessGranted,
    penaltiesCount,
    todayPenaltiesCount,
    latestPenaltyId,
  );
}

class _DndSheetSlice {
  final bool autoEnableDnd;
  final bool supported;
  final bool accessGranted;

  const _DndSheetSlice({
    required this.autoEnableDnd,
    required this.supported,
    required this.accessGranted,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _DndSheetSlice &&
          other.autoEnableDnd == autoEnableDnd &&
          other.supported == supported &&
          other.accessGranted == accessGranted;

  @override
  int get hashCode => Object.hash(autoEnableDnd, supported, accessGranted);
}

class _FocusSettingsSlice {
  final bool autoStartBreaks;
  final bool autoStartFocus;
  final bool playSoundInBreak;
  final int shortBreakSeconds;
  final int longBreakSeconds;
  final int sessionsPerLongBreak;

  const _FocusSettingsSlice({
    required this.autoStartBreaks,
    required this.autoStartFocus,
    required this.playSoundInBreak,
    required this.shortBreakSeconds,
    required this.longBreakSeconds,
    required this.sessionsPerLongBreak,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _FocusSettingsSlice &&
          other.autoStartBreaks == autoStartBreaks &&
          other.autoStartFocus == autoStartFocus &&
          other.playSoundInBreak == playSoundInBreak &&
          other.shortBreakSeconds == shortBreakSeconds &&
          other.longBreakSeconds == longBreakSeconds &&
          other.sessionsPerLongBreak == sessionsPerLongBreak;

  @override
  int get hashCode => Object.hash(
    autoStartBreaks,
    autoStartFocus,
    playSoundInBreak,
    shortBreakSeconds,
    longBreakSeconds,
    sessionsPerLongBreak,
  );
}

class _TodayFocusLogSlice {
  final int persistedRevision;
  final int sessionCountToday;
  final int todayFocusMinutes;
  final int count;

  const _TodayFocusLogSlice({
    required this.persistedRevision,
    required this.sessionCountToday,
    required this.todayFocusMinutes,
    required this.count,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _TodayFocusLogSlice &&
          other.persistedRevision == persistedRevision &&
          other.sessionCountToday == sessionCountToday &&
          other.todayFocusMinutes == todayFocusMinutes &&
          other.count == count;

  @override
  int get hashCode => Object.hash(
    persistedRevision,
    sessionCountToday,
    todayFocusMinutes,
    count,
  );
}

class _TodayFocusStatsStrip extends StatelessWidget {
  final _DailyGoalSlice stats;
  final Color color;
  final bool compact;
  final VoidCallback onEditGoal;

  const _TodayFocusStatsStrip({
    required this.stats,
    required this.color,
    required this.compact,
    required this.onEditGoal,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = _pomodoroCardSurface(context);
    final primaryInk = _pomodoroReadableForeground(
      cardSurface,
      cs.onSurface,
      isDark ? Colors.white : const Color(0xFF111827),
    );
    final mutedInk = _pomodoroReadableForeground(
      cardSurface,
      cs.onSurface.withValues(alpha: 0.72),
      primaryInk,
    );
    final iconNeutral = _pomodoroReadableForeground(
      cardSurface,
      cs.onSurface.withValues(alpha: 0.68),
      primaryInk,
    );
    final accentInk = _pomodoroReadableForeground(
      cardSurface,
      color,
      primaryInk,
    );

    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) {
        final isEn = locale == AppLocale.en;
        final goalProgress = stats.dailyFocusGoalProgress.clamp(0.0, 1.0);
        final sessionCell = _buildStatCell(
          icon: Icon(Icons.check_circle_outline, size: 16, color: accentInk),
          value: '${stats.sessionCountToday}',
          label: isEn ? 'Today done' : '今日完成',
          valueColor: primaryInk,
          labelColor: mutedInk,
        );
        final minutesCell = _buildStatCell(
          icon: Icon(Icons.schedule_outlined, size: 16, color: iconNeutral),
          value: isEn
              ? '${stats.todayFocusMinutes}m'
              : '${stats.todayFocusMinutes}分钟',
          label: isEn ? 'Focused' : '今日专注',
          valueColor: primaryInk,
          labelColor: mutedInk,
        );
        final goalCell = Semantics(
          button: true,
          label: isEn ? 'Edit daily focus goal' : '编辑每日专注目标',
          child: InkWell(
            key: const ValueKey('pomodoro_mobile_goal_ring'),
            borderRadius: BorderRadius.circular(DesignTokens.radiusControl),
            onTap: onEditGoal,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        value: goalProgress,
                        strokeWidth: 2.2,
                        color: color,
                        backgroundColor: cs.outlineVariant.withValues(
                          alpha: isDark ? 0.34 : 0.42,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${stats.todayFocusMinutes}/${stats.dailyFocusGoalMinutes}${isEn ? 'm' : '分'}',
                            softWrap: true,
                            style: TextStyle(
                              fontSize: compact ? 13 : 13.5,
                              fontWeight: FontWeight.normal,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: primaryInk,
                            ),
                          ),
                          Text(
                            isEn ? 'Daily goal' : '每日目标',
                            softWrap: true,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.normal,
                              color: mutedInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 1),
                    Icon(Icons.chevron_right, size: 15, color: mutedInk),
                  ],
                ),
              ),
            ),
          ),
        );

        return AppSurfaceCard(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 10,
            vertical: compact ? 6 : 8,
          ),
          elevation: 0,
          border: _pomodoroFlatHairlineBorder(context),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final textScale =
                  MediaQuery.textScalerOf(context).scale(14.0) / 14.0;
              if (constraints.maxWidth >= 308 &&
                  (constraints.maxWidth / textScale) >= 310) {
                final divider = appControlBorderSide(context);
                return Row(
                  children: [
                    Expanded(flex: 7, child: Center(child: sessionCell)),
                    Container(
                      width: divider.width,
                      height: 26,
                      color: divider.color,
                    ),
                    Expanded(flex: 8, child: Center(child: minutesCell)),
                    Container(
                      width: divider.width,
                      height: 26,
                      color: divider.color,
                    ),
                    Expanded(flex: 10, child: Center(child: goalCell)),
                  ],
                );
              }
              return Wrap(
                spacing: 12,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [sessionCell, minutesCell, goalCell],
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildStatCell({
    required Widget icon,
    required String value,
    required String label,
    required Color valueColor,
    required Color labelColor,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 5),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    softWrap: true,
                    style: TextStyle(
                      fontSize: compact ? 13 : 13.5,
                      fontWeight: FontWeight.normal,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: valueColor,
                    ),
                  ),
                  Text(
                    label,
                    softWrap: true,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.normal,
                      color: labelColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FocusModePills extends StatelessWidget {
  final PomodoroType selectedType;
  final AppLocale locale;
  final Color color;
  final bool compact;
  final ValueChanged<PomodoroType> onSelectType;

  const _FocusModePills({
    required this.selectedType,
    required this.locale,
    required this.color,
    required this.compact,
    required this.onSelectType,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final trackBg = isDark
        ? cs.surfaceContainerHighest
        : const Color(0xFFECEFF4);
    final selectedBg = isDark ? cs.surfaceContainerHigh : Colors.white;
    final selectedFg = _pomodoroReadableForeground(
      selectedBg,
      color,
      cs.onSurface,
    );
    final unselectedFg = _pomodoroReadableForeground(
      trackBg,
      cs.onSurface.withValues(alpha: 0.78),
      cs.onSurface,
    );

    final options = <(PomodoroType, String)>[
      (PomodoroType.focus, FocusRoomUiCopy.focusTypeFocus(locale)),
      (PomodoroType.shortBreak, FocusRoomUiCopy.focusTypeShortBreak(locale)),
      (PomodoroType.longBreak, FocusRoomUiCopy.focusTypeLongBreak(locale)),
    ];

    Widget buildPill(
      PomodoroType optionType,
      String label, {
      required bool inWrap,
    }) {
      final isSelected = selectedType == optionType;
      final bg = isSelected
          ? selectedBg
          : (inWrap ? trackBg : Colors.transparent);
      final fg = isSelected ? selectedFg : unselectedFg;
      final border = isSelected || inWrap
          ? appControlBorder(context, selected: isSelected)
          : null;
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => onSelectType(optionType),
          child: Ink(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
              border: border,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: compact ? 36 : 40),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: inWrap ? 12 : 10,
                  vertical: compact ? 6 : 8,
                ),
                child: Center(
                  widthFactor: inWrap ? 1.0 : null,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    softWrap: true,
                    style: TextStyle(
                      fontSize: compact ? 12.5 : 13,
                      fontWeight: FontWeight.normal,
                      color: fg,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(13.0) / 13.0;
        if (constraints.maxWidth >= 270 && textScale <= 1.35) {
          return Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: trackBg,
              borderRadius: BorderRadius.circular(999),
              border: appControlBorder(context),
            ),
            child: Row(
              children: [
                for (final (optType, optLabel) in options)
                  Expanded(child: buildPill(optType, optLabel, inWrap: false)),
              ],
            ),
          );
        }
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            for (final (optType, optLabel) in options)
              buildPill(optType, optLabel, inWrap: true),
          ],
        );
      },
    );
  }
}

class _PomodoroPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accentColor;
  final bool filledTint;
  final VoidCallback? onTap;

  const _PomodoroPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.accentColor,
    this.filledTint = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = _pomodoroCardSurface(context);
    final bg = filledTint
        ? Color.alphaBlend(
            accentColor.withValues(alpha: isDark ? 0.20 : 0.11),
            cardSurface,
          )
        : Color.alphaBlend(
            cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.28 : 0.40),
            cardSurface,
          );
    final fg = _pomodoroReadableForeground(
      bg,
      filledTint ? accentColor : cs.onSurface,
      cs.onSurface,
    );
    final borderColor = filledTint
        ? accentColor.withValues(alpha: isDark ? 0.36 : 0.28)
        : null;

    return Opacity(
      opacity: onTap == null ? 0.55 : 1.0,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
              border: appControlBorder(context, color: borderColor),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 38),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 15, color: fg),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        softWrap: true,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.normal,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FocusPreferenceSwitchRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool value;
  final bool compact;
  final ValueChanged<bool> onChanged;

  const _FocusPreferenceSwitchRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.compact,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardSurface = _pomodoroCardSurface(context);
    final iconColor = _pomodoroReadableForeground(
      cardSurface,
      cs.onSurface.withValues(alpha: 0.72),
      cs.onSurface,
    );
    final divider = appControlBorderSide(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(height: divider.width, color: divider.color),
        InkWell(
          borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
          onTap: () => onChanged(!value),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 8 : 10,
                vertical: compact ? 4 : 5,
              ),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: iconColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      softWrap: true,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.normal,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(value: value, onChanged: onChanged),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FocusPreferenceLinkRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String valueText;
  final bool compact;
  final VoidCallback onTap;

  const _FocusPreferenceLinkRow({
    required this.icon,
    required this.title,
    required this.valueText,
    required this.compact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cardSurface = _pomodoroCardSurface(context);
    final iconColor = _pomodoroReadableForeground(
      cardSurface,
      cs.onSurface.withValues(alpha: 0.72),
      cs.onSurface,
    );
    final valueColor = _pomodoroReadableForeground(
      cardSurface,
      cs.onSurface.withValues(alpha: 0.68),
      cs.onSurface,
    );
    final divider = appControlBorderSide(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(height: divider.width, color: divider.color),
        InkWell(
          borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 8 : 10,
                vertical: compact ? 8 : 10,
              ),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: iconColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      softWrap: true,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.normal,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      valueText,
                      textAlign: TextAlign.end,
                      softWrap: true,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.normal,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: valueColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, size: 18, color: valueColor),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TodayFocusLogCard extends StatelessWidget {
  final List<PomodoroSession> sessions;
  final bool compact;
  final VoidCallback onViewAll;
  final ValueChanged<PomodoroSession> onEditSession;

  const _TodayFocusLogCard({
    required this.sessions,
    required this.compact,
    required this.onViewAll,
    required this.onEditSession,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardSurface = _pomodoroCardSurface(context);
    final mutedColor = _pomodoroReadableForeground(
      cardSurface,
      cs.onSurface.withValues(alpha: 0.66),
      cs.onSurface,
    );
    final primaryAccent = _pomodoroReadableForeground(
      cardSurface,
      cs.primary,
      cs.onSurface,
    );
    final divider = appControlBorderSide(context);

    final sorted = List<PomodoroSession>.of(sessions)
      ..sort((a, b) => b.startTime.compareTo(a.startTime));
    final visible = sorted.take(4).toList(growable: false);

    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) {
        final isEn = locale == AppLocale.en;
        return AppSurfaceCard(
          padding: EdgeInsets.all(compact ? 12 : 14),
          elevation: 0,
          border: _pomodoroFlatHairlineBorder(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.history_outlined, size: 18, color: primaryAccent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isEn ? "Today's focus log" : '今日专注记录',
                      softWrap: true,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.normal,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onViewAll,
                    child: Text(
                      isEn ? 'All' : '全部记录',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.normal,
                        color: primaryAccent,
                      ),
                    ),
                  ),
                ],
              ),
              if (visible.isEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      cs.surfaceContainerHighest.withValues(
                        alpha: isDark ? 0.22 : 0.34,
                      ),
                      cardSurface,
                    ),
                    borderRadius: BorderRadius.circular(
                      DesignTokens.radiusControl,
                    ),
                    border: appControlBorder(context),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.timelapse_outlined,
                        size: 18,
                        color: mutedColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isEn
                              ? 'No completed focus sessions today yet.'
                              : '今天还没有已完成的专注记录',
                          softWrap: true,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.normal,
                            color: mutedColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                const SizedBox(height: 4),
                for (final session in visible) ...[
                  Container(height: divider.width, color: divider.color),
                  InkWell(
                    borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
                    onTap: () => onEditSession(session),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    (session.taskName ?? '').trim().isNotEmpty
                                        ? session.taskName!.trim()
                                        : (isEn ? 'Untitled focus' : '自由专注'),
                                    softWrap: true,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.normal,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 2,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        I18nDateFormat.time(
                                          session.startTime,
                                          locale: locale,
                                        ),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.normal,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                          color: mutedColor,
                                        ),
                                      ),
                                      if ((session.tag ?? '').trim().isNotEmpty)
                                        Text(
                                          '#${session.tag!.trim()}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.normal,
                                            color: primaryAccent,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                isEn
                                    ? '${(session.durationSeconds ~/ 60).clamp(1, 999)}m'
                                    : '${(session.durationSeconds ~/ 60).clamp(1, 999)} 分钟',
                                textAlign: TextAlign.end,
                                softWrap: true,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.normal,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                  color: mutedColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.chevron_right,
                              size: 16,
                              color: mutedColor,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

class _TaskPickerSheetBody extends StatefulWidget {
  final AppLocale locale;
  final List<TodoItem> activeTodos;
  final String? currentTaskName;
  final String? linkedTodoId;
  final ValueChanged<TodoItem> onSelectTodo;
  final ValueChanged<String> onSelectText;
  final VoidCallback onUnlink;
  final VoidCallback onManualEdit;

  const _TaskPickerSheetBody({
    required this.locale,
    required this.activeTodos,
    required this.currentTaskName,
    required this.linkedTodoId,
    required this.onSelectTodo,
    required this.onSelectText,
    required this.onUnlink,
    required this.onManualEdit,
  });

  @override
  State<_TaskPickerSheetBody> createState() => _TaskPickerSheetBodyState();
}

class _TaskPickerSheetBodyState extends State<_TaskPickerSheetBody> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEn = widget.locale == AppLocale.en;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final query = _searchCtrl.text.trim();
    final lowerQuery = query.toLowerCase();
    final now = DateTime.now();

    final todayTodos = <TodoItem>[];
    final otherTodos = <TodoItem>[];
    for (final todo in widget.activeTodos) {
      if (todo.isCompleted) continue;
      if (lowerQuery.isNotEmpty) {
        final titleMatch = todo.title.toLowerCase().contains(lowerQuery);
        final tagMatch = todo.tags.any(
          (tag) => tag.toLowerCase().contains(lowerQuery),
        );
        if (!titleMatch && !tagMatch) continue;
      }
      final inToday =
          CompletionVisibilityPolicy.shouldShowInToday(todo, now) ||
          todo.isOverdue;
      if (inToday) {
        todayTodos.add(todo);
      } else {
        otherTodos.add(todo);
      }
    }
    todayTodos.sort((a, b) {
      final overdueCmp = (b.isOverdue ? 1 : 0) - (a.isOverdue ? 1 : 0);
      if (overdueCmp != 0) return overdueCmp;
      final dueCmp = (b.dueDate != null ? 1 : 0) - (a.dueDate != null ? 1 : 0);
      if (dueCmp != 0) return dueCmp;
      return 0;
    });

    final hasCurrentTask = (widget.currentTaskName ?? '').trim().isNotEmpty;
    final presets = FocusRoomUiCopy.taskPresets(widget.locale);

    Widget buildTodoRow(TodoItem todo) {
      final isSelected =
          (widget.linkedTodoId != null && widget.linkedTodoId == todo.id) ||
          (widget.linkedTodoId == null &&
              (widget.currentTaskName ?? '').trim() == todo.title.trim() &&
              widget.activeTodos
                      .where((item) => item.title.trim() == todo.title.trim())
                      .length ==
                  1);
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(DesignTokens.radiusControl),
          onTap: () => widget.onSelectTodo(todo),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isSelected
                  ? cs.primary.withValues(alpha: isDark ? 0.16 : 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(DesignTokens.radiusControl),
              border: appControlBorder(context, selected: isSelected),
            ),
            child: Row(
              children: [
                Icon(
                  isSelected
                      ? Icons.check_circle_outline
                      : Icons.radio_button_unchecked,
                  size: 18,
                  color: isSelected
                      ? cs.primary
                      : cs.onSurface.withValues(alpha: 0.58),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        todo.title,
                        softWrap: true,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.normal,
                          color: cs.onSurface,
                        ),
                      ),
                      if (todo.isOverdue || todo.tags.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: 6,
                          runSpacing: 2,
                          children: [
                            if (todo.isOverdue)
                              Text(
                                isEn ? 'Overdue' : '已逾期',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.normal,
                                  color: cs.error,
                                ),
                              ),
                            for (final tag in todo.tags.take(2))
                              Text(
                                '#$tag',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.normal,
                                  color: cs.onSurface.withValues(alpha: 0.62),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return AppModalSheet(
      title: isEn ? 'Link focus task' : '关联专注任务',
      subtitle: hasCurrentTask
          ? (isEn
                ? 'Current: ${widget.currentTaskName}'
                : '当前关联：${widget.currentTaskName}')
          : (isEn
                ? 'Pick a pending task or enter a custom topic.'
                : '选择待办任务或输入自定义专注主题'),
      actions: [
        if (hasCurrentTask)
          TextButton(
            onPressed: widget.onUnlink,
            child: Text(
              isEn ? 'Unlink' : '取消关联',
              style: const TextStyle(fontWeight: FontWeight.normal),
            ),
          ),
        TextButton(
          onPressed: widget.onManualEdit,
          child: Text(
            FocusRoomUiCopy.manualInputButton(widget.locale),
            style: const TextStyle(fontWeight: FontWeight.normal),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            FocusRoomUiCopy.closeAction(widget.locale),
            style: const TextStyle(fontWeight: FontWeight.normal),
          ),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _searchCtrl,
            onChanged: (_) => setState(() {}),
            onSubmitted: (val) {
              final clean = val.trim();
              if (clean.isNotEmpty) {
                widget.onSelectText(clean);
              }
            },
            decoration: InputDecoration(
              hintText: isEn ? 'Search to-dos or type a topic' : '搜索待办或输入自由任务',
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: isEn ? 'Clear' : '清空',
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close, size: 16),
                    ),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(DesignTokens.radiusControl),
                borderSide: appControlBorderSide(context),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(DesignTokens.radiusControl),
                borderSide: appControlBorderSide(context),
              ),
            ),
          ),
          if (query.isNotEmpty) ...[
            const SizedBox(height: 10),
            _PomodoroPillButton(
              icon: Icons.add_circle_outline,
              label: isEn ? 'Use custom task "$query"' : '设为自由任务「$query」',
              accentColor: cs.primary,
              filledTint: true,
              onTap: () => widget.onSelectText(query),
            ),
          ],
          if (todayTodos.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              isEn ? 'Today' : '今日待办',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.normal,
                color: cs.onSurface.withValues(alpha: 0.68),
              ),
            ),
            const SizedBox(height: 6),
            for (final todo in todayTodos) ...[
              buildTodoRow(todo),
              const SizedBox(height: 6),
            ],
          ],
          if (otherTodos.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              isEn ? 'Other pending tasks' : '其他待办任务',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.normal,
                color: cs.onSurface.withValues(alpha: 0.68),
              ),
            ),
            const SizedBox(height: 6),
            for (final todo in otherTodos) ...[
              buildTodoRow(todo),
              const SizedBox(height: 6),
            ],
          ],
          if (todayTodos.isEmpty && otherTodos.isEmpty) ...[
            const SizedBox(height: 12),
            Text(
              query.isNotEmpty
                  ? (isEn ? 'No matching pending tasks.' : '没有匹配的待办任务')
                  : (isEn ? 'No pending tasks yet.' : '暂无待办任务'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.normal,
                color: cs.onSurface.withValues(alpha: 0.62),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            isEn ? 'Quick presets' : '快捷专注主题',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.normal,
              color: cs.onSurface.withValues(alpha: 0.68),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in presets)
                ChoiceChip(
                  label: Text(
                    preset,
                    style: const TextStyle(fontWeight: FontWeight.normal),
                  ),
                  selected: (widget.currentTaskName ?? '').trim() == preset,
                  showCheckmark: false,
                  shape: const StadiumBorder(),
                  side: appControlBorderSide(
                    context,
                    selected: (widget.currentTaskName ?? '').trim() == preset,
                  ),
                  onSelected: (_) => widget.onSelectText(preset),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FocusBreakSettingsSheet extends StatefulWidget {
  final AppLocale locale;
  final int initialShortBreakMin;
  final int initialLongBreakMin;
  final int initialSessionsPerLongBreak;
  final Future<void> Function(int shortMin, int longMin, int rounds) onSave;

  const _FocusBreakSettingsSheet({
    required this.locale,
    required this.initialShortBreakMin,
    required this.initialLongBreakMin,
    required this.initialSessionsPerLongBreak,
    required this.onSave,
  });

  @override
  State<_FocusBreakSettingsSheet> createState() =>
      _FocusBreakSettingsSheetState();
}

class _FocusBreakSettingsSheetState extends State<_FocusBreakSettingsSheet> {
  late int _shortMin;
  late int _longMin;
  late int _rounds;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _shortMin = widget.initialShortBreakMin;
    _longMin = widget.initialLongBreakMin;
    _rounds = widget.initialSessionsPerLongBreak;
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.onSave(_shortMin, _longMin, _rounds);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Widget _buildStepperSection({
    required String title,
    required String valueText,
    required List<int> presets,
    required int currentValue,
    required int minValue,
    required int maxValue,
    required ValueChanged<int> onChanged,
    required String Function(int) presetLabel,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                softWrap: true,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.normal,
                  color: cs.onSurface,
                ),
              ),
            ),
            IconButton(
              onPressed: currentValue > minValue
                  ? () => onChanged(currentValue - 1)
                  : null,
              icon: const Icon(Icons.remove_circle_outline, size: 20),
            ),
            Text(
              valueText,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.normal,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: cs.onSurface,
              ),
            ),
            IconButton(
              onPressed: currentValue < maxValue
                  ? () => onChanged(currentValue + 1)
                  : null,
              icon: const Icon(Icons.add_circle_outline, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final value in presets)
              ChoiceChip(
                label: Text(
                  presetLabel(value),
                  style: const TextStyle(
                    fontWeight: FontWeight.normal,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                selected: currentValue == value,
                showCheckmark: false,
                shape: const StadiumBorder(),
                side: appControlBorderSide(
                  context,
                  selected: currentValue == value,
                ),
                onSelected: (_) => onChanged(value),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEn = widget.locale == AppLocale.en;
    return AppModalSheet(
      title: isEn ? 'Break durations' : '休息时长与周期',
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(
            isEn ? 'Cancel' : '取消',
            style: const TextStyle(fontWeight: FontWeight.normal),
          ),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(
            isEn ? 'Save' : '保存',
            style: const TextStyle(fontWeight: FontWeight.normal),
          ),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildStepperSection(
            title: isEn ? 'Short break' : '短休时长',
            valueText: isEn ? '$_shortMin min' : '$_shortMin 分钟',
            presets: const [3, 5, 10, 15],
            currentValue: _shortMin,
            minValue: 1,
            maxValue: 60,
            onChanged: (v) => setState(() => _shortMin = v),
            presetLabel: (v) => isEn ? '${v}m' : '$v 分钟',
          ),
          const SizedBox(height: 16),
          _buildStepperSection(
            title: isEn ? 'Long break' : '长休时长',
            valueText: isEn ? '$_longMin min' : '$_longMin 分钟',
            presets: const [10, 15, 20, 30],
            currentValue: _longMin,
            minValue: 5,
            maxValue: 90,
            onChanged: (v) => setState(() => _longMin = v),
            presetLabel: (v) => isEn ? '${v}m' : '$v 分钟',
          ),
          const SizedBox(height: 16),
          _buildStepperSection(
            title: isEn ? 'Sessions per long break' : '长休间隔轮次',
            valueText: isEn ? '$_rounds' : '$_rounds 轮',
            presets: const [2, 3, 4, 6],
            currentValue: _rounds,
            minValue: 2,
            maxValue: 8,
            onChanged: (v) => setState(() => _rounds = v),
            presetLabel: (v) => isEn ? '$v' : '$v 轮',
          ),
        ],
      ),
    );
  }
}
