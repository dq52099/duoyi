import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_haptics.dart';
import 'package:provider/provider.dart';
import '../core/account_preference_writes.dart';
import '../core/brand_strings.dart';
import '../core/desktop_tokens.dart';
import '../core/design_tokens.dart';
import '../core/habit_ui_copy.dart';
import '../core/habit_unit_draft.dart';
import '../core/i18n.dart';
import '../core/heatmap_calendar.dart';
import '../core/heatmap_ui_copy.dart';
import '../core/main_ui_copy.dart';
import '../core/habit_grouping.dart';
import '../core/habit_icons.dart';
import '../core/habit_insights.dart';
import '../core/habit_templates.dart';
import '../models/habit.dart';
import '../models/goal.dart'
    show ReminderKind, ReminderPlan, ReminderRule, ReminderRuleType;
import '../providers/habit_provider.dart';
import '../providers/notification_service.dart';
import '../providers/theme_provider.dart';
import '../providers/time_audit_provider.dart';
import '../widgets/app_time_picker.dart';
import '../widgets/habit_active_weekday_picker.dart';
import '../widgets/habit_date_range_fields.dart';
import '../widgets/calendar_heatmap.dart';
import '../widgets/habit_unit_field.dart';
import '../widgets/habit_weekly_card.dart';
import '../widgets/reminder_plan_editor.dart';
import '../widgets/brand_background.dart';
import '../widgets/surface_components.dart';
import 'habit_detail_screen.dart';
import 'todo_screen.dart' show TaskEmptyCard;

const int _habitHeatmapGroupPreviewLimit = 8;

enum _HabitArchiveFilter { all, active, archived }

// A replacement provider can have the same revision as the previous account.
typedef _HabitDayKey = ({HabitProvider provider, int revision, DateTime today});

_HabitDayKey _habitDayKey(HabitProvider provider) {
  final now = DateTime.now();
  return (
    provider: provider,
    revision: provider.revision,
    today: DateTime(now.year, now.month, now.day),
  );
}

List<String> _parseHabitScreenTags(String raw) {
  final seen = <String>{};
  for (final part in raw.split(RegExp(r'[,，\s]+'))) {
    final trimmed = part.trim();
    if (trimmed.isNotEmpty) seen.add(trimmed);
  }
  return seen.toList();
}

class HabitScreen extends StatefulWidget implements LocaleStatePreservingRoute {
  const HabitScreen({super.key});

  @override
  State<HabitScreen> createState() => _HabitScreenState();
}

class _HabitScreenState extends State<HabitScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  bool _heatmapTabBuilt = false;
  String? _selectedTag;
  _HabitArchiveFilter _archiveFilter = _HabitArchiveFilter.all;
  (_HabitDayKey, String?)? _todayHabitsKey;
  List<Habit> _cachedActiveHabits = const [];
  int _cachedCompletedTodayCount = 0;
  double _cachedTodayProgress = 0;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _tabCtrl.addListener(_markHeatmapTabBuilt);
    I18n.localeListenable.addListener(_onLocaleChanged);
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_onLocaleChanged);
    _tabCtrl.removeListener(_markHeatmapTabBuilt);
    _tabCtrl.dispose();
    super.dispose();
  }

  void _markHeatmapTabBuilt() {
    if (_heatmapTabBuilt || _tabCtrl.index != 1) return;
    setState(() => _heatmapTabBuilt = true);
  }

  Future<bool> _ensureHabitReminderReady({
    DateTime? scheduledTime,
    String? relatedId,
  }) async {
    final notificationService = context.read<NotificationService?>();
    final granted =
        notificationService == null ||
        (scheduledTime == null
            ? await notificationService.requestPermission()
            : await notificationService.ensureReadyForReminder(
                scheduledTime: scheduledTime,
                issueTitle: I18n.tr('habit.error.reminder_register_failed'),
                relatedId: relatedId,
              ));
    if (!granted && mounted) {
      final issue = notificationService.lastScheduleIssue;
      showHabitSafeFeedback(
        context,
        (locale) =>
            issue?.message ?? HabitUiCopy.notificationsNotGranted(locale),
      );
    }
    return granted;
  }

  Future<void> _showAddDialog() async {
    final rootRoute = ModalRoute.of(context);
    if (rootRoute == null || !rootRoute.isCurrent) return;
    final origin = HabitActionOrigin.capture(context);
    if (origin == null || !origin.isValid(context, checkCurrentRoute: true)) {
      return;
    }
    final nameCtrl = TextEditingController();
    final targetCtrl = TextEditingController(text: '1');
    final flexTargetCtrl = TextEditingController(text: '5');
    final unitDraft = HabitUnitDraft();
    final categoryCtrl = TextEditingController();
    final tagsCtrl = TextEditingController();
    var selectedColor = 0xFF4CAF50;
    var selectedIcon = defaultHabitIconToken;
    var selectedKind = HabitKind.positive;
    var flexRuleEnabled = false;
    var selectedFlexPeriod = HabitFlexPeriod.week;
    // 生效星期：0=周一 … 6=周日，默认全 7 天（保持历史行为）。
    var selectedActiveWeekdays = [0, 1, 2, 3, 4, 5, 6];
    DateTime? startDate;
    DateTime? endDate;
    // 习惯打卡默认应用内弹出提醒，支持多个时间（例如每天 8 杯水）。
    final remindTimes = <TimeOfDay>[nextHalfHourTimeOfDay()];

    final colors = [
      0xFF4CAF50,
      0xFF2196F3,
      0xFFFF9800,
      0xFFE91E63,
      0xFF9C27B0,
      0xFF00BCD4,
      0xFFFF5722,
      0xFF607D8B,
    ];
    var saving = false;
    Habit? completedResult;
    ModalRoute<dynamic>? ownedSheet;

    await showAppModalSheet(
      context: context,
      builder: (ctx) => ValueListenableBuilder<AppLocale>(
        valueListenable: I18n.localeListenable,
        builder: (ctx, locale, _) => StatefulBuilder(
          builder: (ctx, setSt) {
            ownedSheet ??= ModalRoute.of(ctx);
            void changeDraft(VoidCallback change) {
              final route = ModalRoute.of(ctx);
              if (saving ||
                  !ctx.mounted ||
                  route == null ||
                  !origin.isValid(ctx, specificRoute: route)) {
                return;
              }
              setSt(change);
            }

            final s = context.read<ThemeProvider>().brand.strings;
            final isEn = locale == AppLocale.en;
            final templatesByCategory = HabitTemplates.byCategory;
            final theme = Theme.of(ctx);
            final cs = theme.colorScheme;
            final isDark = theme.brightness == Brightness.dark;
            final surfaceStyle = appSurfaceStyleOf(ctx);
            final isLiquidGlass = surfaceStyle == AppSurfaceStyle.liquidGlass;
            final isDefaultIos = surfaceStyle == AppSurfaceStyle.ios;
            final isPriorityTheme = !isDark && (isDefaultIos || isLiquidGlass);

            final compositedSheetBg = cs.surface;
            final cardSurface =
                isLiquidGlass && surfaceStyle?.cardFillColor != null
                    ? Color.alphaBlend(
                        surfaceStyle!.cardFillColor!,
                        compositedSheetBg,
                      )
                    : cs.surface;

            final headingColor = isPriorityTheme
                ? appReadableForeground(compositedSheetBg, cs.onSurface)
                : cs.onSurface;
            final categoryColor = isPriorityTheme
                ? appReadableForeground(compositedSheetBg, cs.onSurfaceVariant)
                : cs.onSurfaceVariant;
            final reminderGuidanceColor = isPriorityTheme
                ? appReadableForeground(compositedSheetBg, cs.onSurfaceVariant)
                : cs.onSurfaceVariant;
            final ruleGuidanceColor = isPriorityTheme
                ? appReadableForeground(cardSurface, cs.onSurfaceVariant)
                : cs.onSurfaceVariant;

            final scaledRecommendationHeight =
                MediaQuery.textScalerOf(ctx).scale(14.0) + 24.0;
            final recommendationRowHeight = scaledRecommendationHeight < 44.0
                ? 44.0
                : scaledRecommendationHeight;
            Widget buildRecommendationChip(HabitTemplate t) {
              final frequencyLabel = t.hasFlexRule
                  ? _habitTemplateFrequencyLabel(t)
                  : t.localizedFrequencyLabel;
              return ActionChip(
                avatar: Icon(t.icon, size: 15, color: Color(t.colorValue)),
                label: Text(
                  '${t.localizedName} · $frequencyLabel',
                  style: const TextStyle(fontSize: 13.5),
                ),
                backgroundColor: Color(
                  t.colorValue,
                ).withValues(alpha: isDark ? 0.12 : 0.05),
                side: appControlBorderSide(
                  ctx,
                  color: Color(
                    t.colorValue,
                  ).withValues(alpha: isDark ? 0.24 : 0.16),
                ),
                shape: const StadiumBorder(),
                onPressed: () => changeDraft(() {
                  selectedKind = HabitKind.positive;
                  selectedIcon = habitIconTokenForIcon(t.icon);
                  nameCtrl.text = t.localizedName;
                  targetCtrl.text = t.targetCount.toString();
                  unitDraft.selectGenerated(t.generatedUnitKey);
                  categoryCtrl.text = t.localizedCategory;
                  selectedColor = t.colorValue;
                  flexRuleEnabled = t.hasFlexRule;
                  if (t.hasFlexRule) {
                    selectedFlexPeriod = t.flexPeriod!;
                    flexTargetCtrl.text = t.flexTarget!.toString();
                  }
                }),
              );
            }

            return AppModalSheet(
              title: s.habitCreateTitle,
              child: AbsorbPointer(
                absorbing: saving,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // --- Manual Entry (core fields above templates) ---
                    TextField(
                      enabled: !saving,
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: isEn ? 'Habit name' : '习惯名称',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        prefixIcon: Icon(
                          Icons.edit,
                          size: 18,
                          color: Color(selectedColor),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      enabled: !saving,
                      controller: categoryCtrl,
                      decoration: isEn
                          ? const InputDecoration(
                              labelText: 'Group',
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              prefixIcon: Icon(
                                Icons.folder_outlined,
                                size: 18,
                              ),
                            )
                          : const InputDecoration(
                              labelText: '分组',
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              prefixIcon: Icon(
                                Icons.folder_outlined,
                                size: 18,
                              ),
                            ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      enabled: !saving,
                      controller: tagsCtrl,
                      decoration: InputDecoration(
                        labelText: isEn ? 'Tags' : '标签',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        prefixIcon: const Icon(
                          Icons.sell_outlined,
                          size: 18,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: LayoutBuilder(
                        builder: (ctx, constraints) {
                          final textScaler = MediaQuery.textScalerOf(ctx);
                          final direction = Directionality.of(ctx);
                          final maybeLocale =
                              Localizations.maybeLocaleOf(ctx);
                          final inputTheme = theme.inputDecorationTheme;
                          final defaultTextStyle =
                              DefaultTextStyle.of(ctx).style;
                          final targetLabelStyle = inputTheme.labelStyle ??
                              theme.textTheme.bodyLarge ??
                              defaultTextStyle;
                          final unitHintStyle = inputTheme.hintStyle ??
                              theme.textTheme.bodyMedium ??
                              defaultTextStyle;

                          double measureTextWidth(
                            String text,
                            TextStyle style,
                          ) {
                            final painter = TextPainter(
                              text: TextSpan(text: text, style: style),
                              textDirection: direction,
                              textScaler: textScaler,
                              locale: maybeLocale,
                            )..layout();
                            final w = painter.width;
                            painter.dispose();
                            return w;
                          }

                          final targetLabel = isEn ? 'Daily target' : '每日目标';
                          final naturalTargetLabelWidth = measureTextWidth(
                            targetLabel,
                            targetLabelStyle,
                          );
                          final targetPrefixWidth =
                              inputTheme.prefixIconConstraints?.minWidth ??
                                  48.0;
                          final targetPadding = inputTheme.contentPadding
                                  ?.resolve(direction)
                                  .horizontal ??
                              24.0;
                          final naturalTargetFieldWidth = targetPrefixWidth +
                              naturalTargetLabelWidth +
                              (targetPadding / 2) +
                              8.0;

                          final unitLabel = isEn ? 'Unit' : '单位';
                          var maxUnitContentWidth = measureTextWidth(
                            unitLabel,
                            targetLabelStyle,
                          );
                          for (final hint in const [
                            'times',
                            'cups',
                            'time',
                            'cup',
                            '次',
                            '杯',
                          ]) {
                            final w = measureTextWidth(hint, unitHintStyle);
                            if (w > maxUnitContentWidth) {
                              maxUnitContentWidth = w;
                            }
                          }
                          final unitPadding = inputTheme.contentPadding
                                  ?.resolve(direction)
                                  .horizontal ??
                              24.0;
                          final measuredUnitWidth =
                              maxUnitContentWidth + unitPadding + 12.0;
                          final formulaUnitWidth =
                              textScaler.scale(DesignTokens.fontSizeSm) *
                                      4.2 +
                                  32.0;
                          final candidateUnitWidth =
                              measuredUnitWidth > formulaUnitWidth
                                  ? measuredUnitWidth
                                  : formulaUnitWidth;
                          final naturalUnitFieldWidth =
                              candidateUnitWidth < 104.0
                                  ? 104.0
                                  : candidateUnitWidth;

                          const colorPickerWidth = 128.0;

                          final colorPicker = Row(
                            mainAxisSize: MainAxisSize.min,
                            children: colors
                                .take(4)
                                .map(
                                  (c) => GestureDetector(
                                    onTap: () =>
                                        setSt(() => selectedColor = c),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 4,
                                      ),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        width: 24,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          color: Color(c),
                                          shape: BoxShape.circle,
                                          border: selectedColor == c
                                              ? appControlBorder(
                                                  ctx,
                                                  color: cs.onSurface
                                                      .withValues(alpha: 0.32),
                                                )
                                              : null,
                                        ),
                                        child: selectedColor == c
                                            ? const Icon(
                                                Icons.check_rounded,
                                                size: 14,
                                                color: Colors.white,
                                              )
                                            : null,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          );

                          final unitFieldWidget = SizedBox(
                            width: naturalUnitFieldWidth,
                            child: HabitUnitField(
                              draft: unitDraft,
                              targetController: targetCtrl,
                              locale: locale,
                              enabled: !saving,
                              maximumTarget: 9999,
                              onChanged: (value) => changeDraft(
                                () => unitDraft.recordEdit(value),
                              ),
                            ),
                          );

                          Widget buildTargetField({
                            required bool expanded,
                            int flex = 1,
                          }) {
                            final field = TextField(
                              enabled: !saving,
                              controller: targetCtrl,
                              decoration: InputDecoration(
                                labelText: isEn ? 'Daily target' : '每日目标',
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                prefixIcon: const Icon(
                                  Icons.track_changes,
                                  size: 20,
                                ),
                              ),
                              keyboardType: TextInputType.number,
                            );
                            return expanded
                                ? Expanded(flex: flex, child: field)
                                : field;
                          }

                          final fitsAllThree = constraints.maxWidth >=
                              (naturalTargetFieldWidth +
                                  10.0 +
                                  naturalUnitFieldWidth +
                                  12.0 +
                                  colorPickerWidth);
                          final fitsTargetAndUnit = constraints.maxWidth >=
                              (naturalTargetFieldWidth +
                                  10.0 +
                                  naturalUnitFieldWidth);

                          if (fitsAllThree) {
                            return Row(
                              children: [
                                buildTargetField(expanded: true, flex: 2),
                                const SizedBox(width: 10),
                                unitFieldWidget,
                                const SizedBox(width: 12),
                                colorPicker,
                              ],
                            );
                          }

                          if (fitsTargetAndUnit) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    buildTargetField(expanded: true),
                                    const SizedBox(width: 10),
                                    unitFieldWidget,
                                  ],
                                ),
                                const SizedBox(height: 10),
                                colorPicker,
                              ],
                            );
                          }

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              buildTargetField(expanded: false),
                              const SizedBox(height: 10),
                              unitFieldWidget,
                              const SizedBox(height: 10),
                              colorPicker,
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),

                    // --- Kind Selector ---
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(isEn ? 'Build habit' : '正向养成'),
                          selected: selectedKind == HabitKind.positive,
                          onSelected: (_) => setSt(() {
                            selectedKind = HabitKind.positive;
                          }),
                        ),
                        ChoiceChip(
                          label: Text(isEn ? 'Avoid habit' : '反向戒除'),
                          selected: selectedKind == HabitKind.negative,
                          onSelected: (_) => setSt(() {
                            selectedKind = HabitKind.negative;
                            flexRuleEnabled = false;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // --- Remind ---
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.alarm,
                                size: 18,
                                color: cs.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  isEn ? 'Check-in reminder' : '打卡提醒',
                                ),
                              ),
                            ],
                          ),
                          AppStatusBadge(
                            label: isEn ? 'In-app popup' : '默认弹出',
                            color: cs.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(
                        left: 26,
                        top: 2,
                        bottom: 6,
                      ),
                      child: Text(
                        isEn ? 'Add reminder times' : '添加提醒时间',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: reminderGuidanceColor,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 20),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (var i = 0; i < remindTimes.length; i++)
                            InputChip(
                              avatar: const Icon(Icons.schedule, size: 16),
                              label: Text(
                                AppTimePicker.format(remindTimes[i]),
                              ),
                              onPressed: () async {
                                final t = await AppTimePicker.show(
                                  ctx,
                                  initialTime: remindTimes[i],
                                  title: isEn ? 'Reminder time' : '提醒时间',
                                  minuteStep: 5,
                                );
                                if (t == null || !mounted || !ctx.mounted) {
                                  return;
                                }
                                setSt(() => remindTimes[i] = t);
                              },
                              onDeleted: remindTimes.length <= 1
                                  ? null
                                  : () => setSt(
                                      () => remindTimes.removeAt(i),
                                    ),
                            ),
                          ActionChip(
                            avatar: const Icon(Icons.add, size: 16),
                            label: Text(isEn ? 'Add time' : '添加时间'),
                            onPressed: () async {
                              final t = await AppTimePicker.show(
                                ctx,
                                initialTime: nextHalfHourTimeOfDay(),
                                title: isEn ? 'Reminder time' : '提醒时间',
                                minuteStep: 5,
                              );
                              if (t == null || !mounted || !ctx.mounted) {
                                return;
                              }
                              setSt(() {
                                if (!remindTimes.any(
                                  (e) =>
                                      e.hour == t.hour &&
                                      e.minute == t.minute,
                                )) {
                                  remindTimes.add(t);
                                }
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withValues(
                          alpha: isDark ? 0.20 : 0.28,
                        ),
                        borderRadius: BorderRadius.circular(
                          DesignTokens.radiusCard,
                        ),
                        border: appControlBorder(ctx),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.tune, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(isEn ? 'Goal rules' : '目标规则'),
                              ),
                              Switch(
                                value:
                                    flexRuleEnabled &&
                                    selectedKind == HabitKind.positive,
                                onChanged:
                                    selectedKind == HabitKind.positive
                                    ? (v) =>
                                          setSt(() => flexRuleEnabled = v)
                                    : null,
                              ),
                            ],
                          ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            child:
                                flexRuleEnabled &&
                                    selectedKind == HabitKind.positive
                                ? Padding(
                                    key: const ValueKey(
                                      'habit-flex-rule-fields',
                                    ),
                                    padding: const EdgeInsets.only(top: 10),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child:
                                              SegmentedButton<
                                                HabitFlexPeriod
                                              >(
                                                showSelectedIcon: false,
                                                segments: [
                                                  ButtonSegment(
                                                    value: HabitFlexPeriod
                                                        .week,
                                                    label: Text(
                                                      I18n.tr(
                                                        'habit.flex.weekly',
                                                      ),
                                                    ),
                                                  ),
                                                  ButtonSegment(
                                                    value: HabitFlexPeriod
                                                        .month,
                                                    label: Text(
                                                      I18n.tr(
                                                        'habit.flex.monthly',
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                                selected: {
                                                  selectedFlexPeriod,
                                                },
                                                onSelectionChanged:
                                                    (value) => setSt(
                                                      () =>
                                                          selectedFlexPeriod =
                                                              value.first,
                                                    ),
                                              ),
                                        ),
                                        const SizedBox(height: 10),
                                        TextField(
                                          enabled: !saving,
                                          controller: flexTargetCtrl,
                                          decoration: InputDecoration(
                                            labelText: I18n.tr(
                                              'habit.flex.period_target',
                                            ),
                                            prefixIcon: const Icon(
                                              Icons.event_repeat,
                                              size: 20,
                                            ),
                                          ),
                                          keyboardType:
                                              TextInputType.number,
                                          inputFormatters: [
                                            FilteringTextInputFormatter
                                                .digitsOnly,
                                          ],
                                        ),
                                      ],
                                    ),
                                  )
                                : Padding(
                                    key: const ValueKey(
                                      'habit-daily-rule-note',
                                    ),
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      selectedKind == HabitKind.positive
                                          ? (isEn
                                                ? 'Daily streaks'
                                                : '每日连续打卡')
                                          : (isEn
                                                ? 'Tracks zero-occurrence days'
                                                : '每日未发生即达标'),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: ruleGuidanceColor,
                                      ),
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),
                    HabitDateRangeFields(
                      startDate: startDate,
                      endDate: endDate,
                      onStartChanged: (value) =>
                          setSt(() => startDate = value),
                      onEndChanged: (value) => setSt(() => endDate = value),
                    ),

                    const SizedBox(height: 16),
                    HabitActiveWeekdayPicker(
                      weekdays: selectedActiveWeekdays,
                      onChanged: (value) =>
                          setSt(() => selectedActiveWeekdays = value),
                    ),

                    const Divider(height: 24, thickness: 0.55),

                    // --- Recommended Section ---
                    Text(
                      isEn ? 'Recommended Goals' : '推荐目标',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: theme.textTheme.titleMedium?.fontWeight,
                        color: headingColor,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final entry in templatesByCategory.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8.0, top: 4.0),
                        child: Text(
                          entry.key,
                          style: TextStyle(fontSize: 13, color: categoryColor),
                        ),
                      ),
                      SizedBox(
                        height: recommendationRowHeight,
                        child: entry.key == templatesByCategory.keys.first
                            ? SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (
                                      var i = 0;
                                      i < entry.value.length;
                                      i++
                                    ) ...[
                                      if (i > 0) const SizedBox(width: 8),
                                      buildRecommendationChip(entry.value[i]),
                                    ],
                                  ],
                                ),
                              )
                            : ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: entry.value.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (_, i) =>
                                    buildRecommendationChip(entry.value[i]),
                              ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton(
                            onPressed: saving
                                ? null
                                : () async {
                                    final sheetRoute = ModalRoute.of(ctx);
                                    if (!ctx.mounted ||
                                        sheetRoute == null ||
                                        !sheetRoute.isCurrent) {
                                      return;
                                    }
                                    if (completedResult != null) {
                                      if (origin.isValid(
                                        ctx,
                                        checkCurrentRoute: false,
                                      )) {
                                        Navigator.of(ctx).pop();
                                      }
                                      return;
                                    }
                                    if (saving) return;
                                    if (!origin.isValid(
                                      ctx,
                                      specificRoute: sheetRoute,
                                    )) {
                                      return;
                                    }
                                    final name = nameCtrl.text.trim();
                                    if (name.isEmpty) {
                                      showHabitSafeFeedback(
                                        ctx,
                                        (loc) => HabitUiCopy.nameRequired(loc),
                                        origin: origin,
                                        route: sheetRoute,
                                      );
                                      return;
                                    }
                                    final shouldUseFlex =
                                        flexRuleEnabled &&
                                        selectedKind == HabitKind.positive;
                                    final flexTarget =
                                        int.tryParse(
                                          flexTargetCtrl.text.trim(),
                                        ) ??
                                        0;
                                    if (shouldUseFlex && flexTarget < 1) {
                                      showHabitSafeFeedback(
                                        ctx,
                                        (loc) =>
                                            HabitUiCopy.flexTargetInvalid(loc),
                                        origin: origin,
                                        route: sheetRoute,
                                      );
                                      return;
                                    }
                                    if (!habitDateRangeIsValid(
                                      startDate,
                                      endDate,
                                    )) {
                                      showHabitSafeFeedback(
                                        ctx,
                                        (loc) =>
                                            HabitUiCopy.dateRangeInvalid(loc),
                                        origin: origin,
                                        route: sheetRoute,
                                      );
                                      return;
                                    }
                                    FocusScope.of(ctx).unfocus();
                                    setSt(() => saving = true);
                                    try {
                                      final sortedRemindTimes =
                                          remindTimes.toList()..sort(
                                            (a, b) => a.hour != b.hour
                                                ? a.hour - b.hour
                                                : a.minute - b.minute,
                                          );
                                      final shouldRemind =
                                          sortedRemindTimes.isNotEmpty;
                                      final reminderPlan = shouldRemind
                                          ? _habitPopupDailyReminderPlan(
                                              sortedRemindTimes,
                                            )
                                          : const ReminderPlan.disabled();
                                      final habitId = DateTime.now()
                                          .millisecondsSinceEpoch
                                          .toString();
                                      final newHabit = Habit(
                                        id: habitId,
                                        name: name,
                                        icon: selectedIcon,
                                        colorValue: selectedColor,
                                        kind: selectedKind,
                                        targetCount:
                                            (int.tryParse(targetCtrl.text) ?? 1)
                                                .clamp(1, 9999)
                                                .toInt(),
                                        unit: unitDraft.authoredUnit,
                                        generatedUnitKey:
                                            unitDraft.generatedUnitKey,
                                        category: habitCategoryOrNull(
                                          categoryCtrl.text,
                                        ),
                                        tags: _parseHabitScreenTags(
                                          tagsCtrl.text,
                                        ),
                                        flexTarget: shouldUseFlex
                                            ? flexTarget
                                            : null,
                                        flexPeriod: shouldUseFlex
                                            ? selectedFlexPeriod
                                            : null,
                                        startDate: startDate,
                                        endDate: endDate,
                                        activeWeekdays: List<int>.from(
                                          selectedActiveWeekdays,
                                        ),
                                        remind: shouldRemind,
                                        remindHour: sortedRemindTimes.isNotEmpty
                                            ? sortedRemindTimes.first.hour
                                            : null,
                                        remindMinute:
                                            sortedRemindTimes.isNotEmpty
                                            ? sortedRemindTimes.first.minute
                                            : null,
                                        reminderPlan: reminderPlan,
                                      );
                                      if (shouldRemind) {
                                        final reminderReady =
                                            await _ensureHabitReminderReady(
                                              scheduledTime:
                                                  _nextHabitReminderTriggerForTimes(
                                                    sortedRemindTimes,
                                                  ),
                                              relatedId: habitId,
                                            );
                                        if (!ctx.mounted ||
                                            !sheetRoute.isCurrent ||
                                            !origin.isValid(
                                              ctx,
                                              specificRoute: sheetRoute,
                                            )) {
                                          return;
                                        }
                                        if (!reminderReady) {
                                          return;
                                        }
                                      }
                                      if (!ctx.mounted ||
                                          !origin.isValid(
                                            ctx,
                                            checkCurrentRoute: false,
                                          )) {
                                        return;
                                      }
                                      await origin.habitProvider.addHabit(
                                        newHabit,
                                      );
                                      final reminderSyncIssue = shouldRemind
                                          ? origin
                                                .habitProvider
                                                .lastReminderSyncIssue
                                          : null;

                                      if (!ctx.mounted ||
                                          !origin.isValid(
                                            ctx,
                                            checkCurrentRoute: false,
                                            checkAccess: false,
                                          )) {
                                        return;
                                      }
                                      completedResult = newHabit;
                                      setSt(() => saving = false);
                                      if (origin.isValid(
                                        ctx,
                                        specificRoute: sheetRoute,
                                      )) {
                                        Navigator.of(ctx).pop();
                                        if (!mounted) return;
                                        showHabitSafeFeedback(
                                          context,
                                          (loc) => reminderSyncIssue == null
                                              ? HabitUiCopy.saveSuccess(loc)
                                              : HabitUiCopy.reminderSyncWarning(
                                                  _habitReminderSyncIssueText(
                                                    reminderSyncIssue,
                                                    loc,
                                                  ),
                                                  loc,
                                                ),
                                          backgroundColor:
                                              reminderSyncIssue == null
                                              ? null
                                              : Theme.of(
                                                  context,
                                                ).colorScheme.error,
                                        );
                                      }
                                    } on AccountPreferenceWriteCanceled {
                                      return;
                                    } catch (_) {
                                      if (!ctx.mounted ||
                                          !origin.isValid(
                                            ctx,
                                            specificRoute: sheetRoute,
                                          )) {
                                        return;
                                      }
                                      showHabitSafeFeedback(
                                        ctx,
                                        (loc) =>
                                            HabitUiCopy.saveFailedWithRetry(
                                              loc,
                                            ),
                                        origin: origin,
                                        route: sheetRoute,
                                      );
                                    } finally {
                                      if (ctx.mounted &&
                                          completedResult == null) {
                                        setSt(() => saving = false);
                                      }
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: cs.primary,
                              foregroundColor: cs.onPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 0,
                            ),
                            child: saving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    isEn ? 'Start new habit' : '开启新习惯',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: theme.textTheme.labelLarge?.fontWeight,
                                    ),
                                  ),
                          ),
                        ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ).whenComplete(() async {
      await ownedSheet?.completed;
      nameCtrl.dispose();
      targetCtrl.dispose();
      flexTargetCtrl.dispose();
      unitDraft.dispose();
      categoryCtrl.dispose();
      tagsCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<HabitProvider>();
    final s = context.select<ThemeProvider, BrandStrings>(
      (t) => t.brand.strings,
    );
    final allTags = provider.allTags;
    final selectedTag =
        (_selectedTag != null && allTags.contains(_selectedTag))
        ? _selectedTag
        : null;
    final dayKey = _habitDayKey(provider);
    final todayHabitsKey = (dayKey, selectedTag);
    if (_todayHabitsKey != todayHabitsKey) {
      final filtered = <Habit>[];
      var completed = 0;
      var progress = 0.0;
      for (final habit in provider.habits) {
        if (!habit.activeForDate(dayKey.today) ||
            (selectedTag != null && !habit.tags.contains(selectedTag))) {
          continue;
        }
        filtered.add(habit);
        if (habit.isCompletedForDate(dayKey.today)) completed++;
        progress += habit.progressForDate(dayKey.today);
      }
      _cachedActiveHabits = List<Habit>.unmodifiable(filtered);
      _cachedCompletedTodayCount = completed;
      _cachedTodayProgress = filtered.isEmpty ? 0 : progress / filtered.length;
      _todayHabitsKey = todayHabitsKey;
    }
    final activeHabits = _cachedActiveHabits;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final routeBackground = theme.brightness == Brightness.dark
        ? cs.surface
        : cs.surfaceContainerLowest;
    // 宽屏桌面档（与 today 桌面仪表盘同款纯宽度判定）：打卡列与热力图
    // 双栏并置，替代窄屏的分段切换；标记已构建，缩回窄屏时热力图
    // 不再退回占位。
    final width = MediaQuery.widthOf(context);
    final isNarrow = width < 350;
    final hInset = isNarrow ? 10.0 : 16.0;
    final isWidescreen = width >= DesktopTokens.breakpointTwoColumn;
    if (isWidescreen) {
      _heatmapTabBuilt = true;
    }
    final isDark = theme.brightness == Brightness.dark;
    final todayScrollView = CustomScrollView(
      key: const ValueKey('habit_today_scroll_view'),
      slivers: [
        SliverToBoxAdapter(
          child: RepaintBoundary(
            child: HabitWeeklyCard(
              todayProgressFooter: activeHabits.isEmpty
                  ? null
                  : _HabitTodaySummaryCard(
                      embedded: true,
                      completedCount: _cachedCompletedTodayCount,
                      totalCount: activeHabits.length,
                      progress: _cachedTodayProgress,
                      longestStreak: provider.longestCurrentStreak,
                      doneLabel: s.habitTodayDone,
                      streakLabel: s.habitStreakLabel,
                    ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          key: const ValueKey('habit_insight_before_today_list'),
          child: RepaintBoundary(
            child: _HabitInsightSection(dayKey: dayKey),
          ),
        ),
        if (allTags.isNotEmpty || selectedTag != null)
          SliverToBoxAdapter(
            key: const ValueKey('habit_today_tag_filter_sliver'),
            child: Padding(
              padding: EdgeInsets.fromLTRB(hInset, 4, hInset, 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _HabitTagFilterChip(
                      label: I18n.current == AppLocale.en ? 'All tags' : '全部标签',
                      selected: selectedTag == null,
                      cs: cs,
                      isDark: isDark,
                      onSelected: (_) => setState(() => _selectedTag = null),
                    ),
                    for (final tag in allTags) ...[
                      const SizedBox(width: 8),
                      _HabitTagFilterChip(
                        label: '#$tag',
                        selected: selectedTag == tag,
                        cs: cs,
                        isDark: isDark,
                        onSelected: (_) => setState(
                          () => _selectedTag = _selectedTag == tag ? null : tag,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        if (activeHabits.isEmpty)
          SliverToBoxAdapter(
            key: const ValueKey('habit_today_empty_state_sliver'),
            child: TaskEmptyCard(
              icon: Icons.repeat,
              message: provider.habits.isEmpty
                  ? s.habitEmpty
                  : MainUiCopy.habitNoScheduleToday,
              actionLabel: s.habitAddAction,
              onAction: _showAddDialog,
            ),
          )
        else
          _buildTodayCheckinSliver(
            context,
            activeHabits: activeHabits,
            isWidescreen: isWidescreen,
          ),
        SliverToBoxAdapter(
          child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 108),
        ),
      ],
    );
    final heatmapTab = _HabitHeatmapTab(
      provider: provider,
      heading: s.habitHeatmapHeading,
      streakLabel: s.habitStreakLabel,
      emptyMessage: s.habitEmpty,
      actionLabel: s.habitAddAction,
      selectedTag: selectedTag,
      archiveFilter: _archiveFilter,
      onSelectTag: (tag) => setState(() => _selectedTag = tag),
      onSelectArchiveFilter: (f) => setState(() => _archiveFilter = f),
      onAdd: _showAddDialog,
    );

    return BrandScaffold(
      paintBackground: false,
      appBar: AppBar(
        title: Text(s.habitTitle),
        backgroundColor: routeBackground.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
        bottom: isWidescreen
            ? null
            : PreferredSize(
                preferredSize: Size.fromHeight(
                  math.max(
                    54.0,
                    MediaQuery.textScalerOf(context).scale(13) * 1.5 + 30,
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(hInset, 4, hInset, 8),
                  child: ListenableBuilder(
                    listenable: _tabCtrl,
                    builder: (context, _) => AppSegmentedControl<int>(
                      items: [
                        AppSegmentItem(value: 0, label: s.habitTabToday),
                        AppSegmentItem(value: 1, label: s.habitTabHeatmap),
                      ],
                      selected: _tabCtrl.index,
                      onSelected: _tabCtrl.animateTo,
                    ),
                  ),
                ),
              ),
      ),
      body: isWidescreen
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: todayScrollView),
                const VerticalDivider(
                  width: 1,
                  thickness: 0.55,
                  // 不传 color：走主题 dividerTheme 档位（outlineVariant@feel alpha）。
                ),
                Expanded(child: heatmapTab),
              ],
            )
          : TabBarView(
              controller: _tabCtrl,
              children: [
                // Today check-in
                todayScrollView,
                // Heatmap
                _heatmapTabBuilt ? heatmapTab : const SizedBox.shrink(),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'habit_add_fab',
        onPressed: _showAddDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _HabitArchiveFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final ColorScheme cs;
  final bool isDark;
  final ValueChanged<bool> onSelected;

  const _HabitArchiveFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.cs,
    required this.isDark,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: DesignTokens.fontWeightRegular,
          color: selected ? cs.primary : cs.onSurfaceVariant,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      visualDensity: const VisualDensity(horizontal: -2, vertical: -3),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      backgroundColor: cs.surface.withValues(alpha: isDark ? 0.45 : 0.88),
      selectedColor: cs.primary.withValues(alpha: isDark ? 0.20 : 0.10),
      side: appControlBorderSide(context, selected: selected),
      shape: const StadiumBorder(),
      onSelected: onSelected,
    );
  }
}

class _HabitTagFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final ColorScheme cs;
  final bool isDark;
  final ValueChanged<bool> onSelected;

  const _HabitTagFilterChip({
    required this.label,
    required this.selected,
    required this.cs,
    required this.isDark,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: DesignTokens.fontWeightRegular,
          color: selected ? cs.primary : cs.onSurfaceVariant,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      visualDensity: const VisualDensity(horizontal: -2, vertical: -3),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      backgroundColor: cs.surface.withValues(alpha: isDark ? 0.45 : 0.88),
      selectedColor: cs.primary.withValues(alpha: isDark ? 0.20 : 0.10),
      side: appControlBorderSide(context, selected: selected),
      shape: const StadiumBorder(),
      onSelected: onSelected,
    );
  }
}

Border _habitConsistentCardBorder(BuildContext context) =>
    appCardBorder(context);

class _HabitHeatmapTab extends StatefulWidget {
  final HabitProvider provider;
  final String heading;
  final String streakLabel;
  final String emptyMessage;
  final String actionLabel;
  final String? selectedTag;
  final _HabitArchiveFilter archiveFilter;
  final ValueChanged<String?> onSelectTag;
  final ValueChanged<_HabitArchiveFilter> onSelectArchiveFilter;
  final VoidCallback onAdd;

  const _HabitHeatmapTab({
    required this.provider,
    required this.heading,
    required this.streakLabel,
    required this.emptyMessage,
    required this.actionLabel,
    required this.selectedTag,
    required this.archiveFilter,
    required this.onSelectTag,
    required this.onSelectArchiveFilter,
    required this.onAdd,
  });

  @override
  State<_HabitHeatmapTab> createState() => _HabitHeatmapTabState();
}

class _HabitHeatmapTabState extends State<_HabitHeatmapTab> {
  static const _weeks = 12;
  // Progress has six levels including zero. Keep level 3 between 2 and 4.
  static const _lightLevels = [
    Color(0xFFEEF1F6),
    Color(0xFFDBEAFE),
    Color(0xFF93C5FD),
    Color(0xFF60A5FA),
    Color(0xFF3B82F6),
    Color(0xFF2563EB),
  ];
  static const _darkLevels = [
    Color(0x1460A5FA),
    Color(0x3860A5FA),
    Color(0x6060A5FA),
    Color(0x9060A5FA),
    Color(0xBE60A5FA),
    Color(0xF060A5FA),
  ];

  _HabitDayKey? _heatmapKey;
  late Map<String, int> _cachedHeatmapData;

  (_HabitDayKey, _HabitArchiveFilter, String?)? _groupsKey;
  late List<HabitGroup> _cachedGroups;

  @override
  Widget build(BuildContext context) {
    final provider = widget.provider;
    final cs = Theme.of(context).colorScheme;
    final isEn = I18n.current == AppLocale.en;
    final dayKey = _habitDayKey(provider);
    final heatmapToday = dayKey.today;
    if (_heatmapKey != dayKey) {
      _cachedHeatmapData = provider.combinedHeatmap(_weeks, today: heatmapToday);
      _heatmapKey = dayKey;
    }

    final endedCount = provider.endedHabits.length;
    final allTags = provider.allTags;
    final groupsKey = (dayKey, widget.archiveFilter, widget.selectedTag);
    if (_groupsKey != groupsKey) {
      _cachedGroups = groupHabitsByCategory(provider.habits)
          .map((group) {
            final filtered = group.habits
                .where((h) {
                  if (widget.archiveFilter == _HabitArchiveFilter.active &&
                      h.isEnded) {
                    return false;
                  }
                  if (widget.archiveFilter == _HabitArchiveFilter.archived &&
                      !h.isEnded) {
                    return false;
                  }
                  if (widget.selectedTag != null &&
                      !h.tags.contains(widget.selectedTag)) {
                    return false;
                  }
                  return true;
                })
                .toList(growable: false);
            return HabitGroup(
              category: group.category,
              habits: List<Habit>.unmodifiable(filtered),
            );
          })
          .where((group) => group.habits.isNotEmpty)
          .toList(growable: false);
      _groupsKey = groupsKey;
    }
    final habitGroups = _cachedGroups;

    final showHeatmapSummary = MediaQuery.sizeOf(context).height >= 720;
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardBorder = _habitConsistentCardBorder(context);
    final cardRadius = BorderRadius.circular(
      surfaceStyle?.cardRadius ?? DesignTokens.radiusCard,
    );
    final hasActiveFilter =
        widget.archiveFilter != _HabitArchiveFilter.all ||
        widget.selectedTag != null;

    return CustomScrollView(
      // ignore: deprecated_member_use
      cacheExtent: 600,
      slivers: [
        SliverToBoxAdapter(
          child: AppSurfaceCard(
            key: const ValueKey('habit_heatmap_skin_card'),
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            borderRadius: cardRadius,
            border: cardBorder,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.heading,
                  style: appSecondaryRouteTitleTextStyle(context).copyWith(
                    fontSize: 14.5,
                    fontWeight: Theme.of(context).textTheme.titleMedium?.fontWeight,
                    height: 1.12,
                  ),
                ),
                const SizedBox(height: 2),
                _buildCalendar(cs, heatmapToday, showHeatmapSummary),
              ],
            ),
          ),
        ),
        if (provider.habits.isEmpty)
          SliverToBoxAdapter(
            child: TaskEmptyCard(
              icon: Icons.folder_open,
              message: widget.emptyMessage,
              actionLabel: widget.actionLabel,
              onAction: widget.onAdd,
            ),
          )
        else ...[
          SliverLayoutBuilder(
            builder: (context, constraints) {
              final inlineGroupHeader = constraints.crossAxisExtent >= 480;
              final groupHeaderText = Text(
                HeatmapUiCopy(I18n.current).habitGroups,
                style: appSecondaryControlTextStyle(context).copyWith(
                  color: cs.onSurface.withValues(alpha: 0.68),
                  fontSize: 13.5,
                ),
              );
              const archivedKey = ValueKey('habit_mobile_filter_archived');
              return SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            if (inlineGroupHeader)
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 6,
                                  right: 10,
                                ),
                                child: groupHeaderText,
                              ),
                            _HabitArchiveFilterChip(
                              key: const ValueKey('habit_mobile_filter_all'),
                              label: isEn ? 'All' : '全部',
                              selected:
                                  widget.archiveFilter ==
                                  _HabitArchiveFilter.all,
                              cs: cs,
                              isDark:
                                  Theme.of(context).brightness ==
                                  Brightness.dark,
                              onSelected: (_) => widget.onSelectArchiveFilter(
                                _HabitArchiveFilter.all,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _HabitArchiveFilterChip(
                              key: const ValueKey('habit_mobile_filter_active'),
                              label: isEn ? 'Active' : '进行中',
                              selected:
                                  widget.archiveFilter ==
                                  _HabitArchiveFilter.active,
                              cs: cs,
                              isDark:
                                  Theme.of(context).brightness ==
                                  Brightness.dark,
                              onSelected: (_) => widget.onSelectArchiveFilter(
                                _HabitArchiveFilter.active,
                              ),
                            ),
                            const SizedBox(width: 6),
                            _HabitArchiveFilterChip(
                              key: archivedKey,
                              label: isEn
                                  ? 'Archived ($endedCount)'
                                  : '已结束 ($endedCount)',
                              selected:
                                  widget.archiveFilter ==
                                  _HabitArchiveFilter.archived,
                              cs: cs,
                              isDark:
                                  Theme.of(context).brightness ==
                                  Brightness.dark,
                              onSelected: (_) => widget.onSelectArchiveFilter(
                                _HabitArchiveFilter.archived,
                              ),
                            ),
                            for (final tag in allTags) ...[
                              const SizedBox(width: 6),
                              _HabitTagFilterChip(
                                label: '#$tag',
                                selected: widget.selectedTag == tag,
                                cs: cs,
                                isDark:
                                    Theme.of(context).brightness ==
                                    Brightness.dark,
                                onSelected: (_) => widget.onSelectTag(
                                  widget.selectedTag == tag ? null : tag,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (!inlineGroupHeader)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                        child: groupHeaderText,
                      ),
                  ],
                ),
              );
            },
          ),
          if (habitGroups.isEmpty)
            SliverToBoxAdapter(
              child: AppSurfaceCard(
                key: const ValueKey('habit_heatmap_filtered_empty_card'),
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                borderRadius: cardRadius,
                border: cardBorder,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(
                          surfaceStyle?.smallTileRadius ?? 14,
                        ),
                        border: appControlBorder(
                          context,
                          color: cs.primary.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Icon(
                        Icons.filter_alt_off_outlined,
                        size: 24,
                        color: cs.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isEn ? 'No habits in this filter' : '当前筛选下暂无习惯',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: cs.onSurface.withValues(alpha: 0.78),
                        fontWeight: Theme.of(context).textTheme.titleMedium?.fontWeight,
                      ),
                    ),
                    if (hasActiveFilter) ...[
                      const SizedBox(height: 14),
                      OutlinedButton.icon(
                        onPressed: () {
                          widget.onSelectArchiveFilter(_HabitArchiveFilter.all);
                          widget.onSelectTag(null);
                        },
                        style: OutlinedButton.styleFrom(
                          side: appControlBorderSide(context),
                        ),
                        icon: const Icon(Icons.close, size: 16),
                        label: Text(isEn ? 'Clear filters' : '清空筛选'),
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: habitGroups.length,
              itemBuilder: (context, index) => _HabitGroupSection(
                key: ValueKey(
                  'habit_heatmap_group_${habitGroups[index].category}',
                ),
                group: habitGroups[index],
                streakLabel: widget.streakLabel,
              ),
            ),
        ],
        SliverToBoxAdapter(
          child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 116),
        ),
      ],
    );
  }

  Widget _buildCalendar(ColorScheme cs, DateTime today, bool showSummary) {
    const metric = HeatmapMetric.progress;
    final copy = HeatmapUiCopy(I18n.current);
    final colors = cs.brightness == Brightness.dark ? _darkLevels : _lightLevels;
    final window = HeatmapCalendarWindow(weeks: _weeks, today: today);
    final data = _cachedHeatmapData;
    final summary = window.summarize(data);
    int level(DateTime day) => HeatmapCalendarWindow.level(
      data[HeatmapCalendarWindow.dateKey(day)],
    );
    final caption = TextStyle(
      fontSize: DesignTokens.fontSizeCaption,
      color: cs.onSurfaceVariant,
    );
    return CalendarHeatmap(
      window: window,
      title: copy.metricTitle(metric),
      showTitle: false,
      describeDay: (day) => copy.levelLabel(metric, level(day)),
      colorForDay: (day) => colors[level(day)],
      emptyLabel: summary.activeDays == 0 ? copy.emptyProgress : null,
      summary: showSummary
          ? Wrap(
              spacing: DesignTokens.spaceMd,
              runSpacing: DesignTokens.spaceXs,
              children: [
                Text(
                  copy.activeDays(summary.activeDays),
                  style: caption.copyWith(
                    fontSize: DesignTokens.fontSizeSecondary,
                    color: cs.primary,
                  ),
                ),
                Text(
                  copy.maximum(summary.maximumLevel),
                  style: caption.copyWith(
                    fontSize: DesignTokens.fontSizeSecondary,
                  ),
                ),
              ],
            )
          : null,
      legend: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(copy.low, style: caption),
              for (var i = 0; i < colors.length; i++)
                Tooltip(
                  message: copy.levelLabel(metric, i),
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: colors[i],
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              Text(copy.high, style: caption),
            ],
          ),
          const SizedBox(height: 6),
          Text(copy.progressHint, style: caption),
        ],
      ),
    );
  }
}

class _HabitInsightSection extends StatefulWidget {
  final _HabitDayKey dayKey;

  const _HabitInsightSection({required this.dayKey});

  @override
  State<_HabitInsightSection> createState() => _HabitInsightSectionState();
}

class _HabitInsightSectionState extends State<_HabitInsightSection> {
  _HabitDayKey? _cachedKey;
  late List<HabitInsight> _insights;

  @override
  Widget build(BuildContext context) {
    final key = widget.dayKey;
    if (_cachedKey != key) {
      _insights = HabitInsightEngine.buildInsights(
        key.provider.habits,
        today: key.today,
        limit: 3,
      );
      _cachedKey = key;
    }
    if (_insights.isEmpty) return const SizedBox.shrink();
    return _HabitInsightCard(insights: _insights);
  }
}

class _HabitTodaySummaryCard extends StatelessWidget {
  final bool embedded;
  final int completedCount;
  final int totalCount;
  final double progress;
  final int longestStreak;
  final String doneLabel;
  final String streakLabel;

  const _HabitTodaySummaryCard({
    required this.embedded,
    required this.completedCount,
    required this.totalCount,
    required this.progress,
    required this.longestStreak,
    required this.doneLabel,
    required this.streakLabel,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.widthOf(context);
    final isNarrow = width < 350;
    final hInset = width < 350 ? 10.0 : 16.0;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceStyle = appSurfaceStyleOf(context);
    final cardFill = embedded ? null : surfaceStyle?.cardFillColor;
    final summaryBg = cardFill != null
        ? Color.alphaBlend(cardFill, theme.scaffoldBackgroundColor)
        : cs.surface;
    final preferredPercentColor = progress >= 1
        ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B5E20))
        : cs.primary;
    final percentColor = appReadableForeground(summaryBg, preferredPercentColor);
    final baseStyle =
        theme.textTheme.bodyMedium ?? DefaultTextStyle.of(context).style;
    final percentStyle = baseStyle.copyWith(
      fontSize: 10,
      height: 1.0,
      fontWeight: DesignTokens.fontWeightRegular,
      color: percentColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Padding(
      padding: embedded
          ? EdgeInsets.zero
          : EdgeInsets.fromLTRB(hInset, 4, hInset, 8),
      child: AppSurfaceCard(
        margin: EdgeInsets.zero,
        padding: embedded
            ? EdgeInsets.zero
            : EdgeInsets.symmetric(
                horizontal: isNarrow ? 12 : 14,
                vertical: isNarrow ? 8 : 10,
              ),
        color: embedded ? Colors.transparent : null,
        border: embedded
            ? const Border.fromBorderSide(BorderSide.none)
            : _habitConsistentCardBorder(context),
        elevation: 0,
        boxShadow: embedded ? const [] : null,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textDirection =
                Directionality.maybeOf(context) ?? TextDirection.ltr;
            final textScaler = MediaQuery.textScalerOf(context);
            final percentLabel = '${(progress * 100).round()}%';
            // Size from at least 3 digits ('100%') so ring geometry remains
            // stable from 0% to 100% and accounts for stroke + AA clearance.
            final sizingSample =
                percentLabel.length >= 4 ? percentLabel : '100%';
            final sampleSize = _measureHabitText(
              sizingSample,
              percentStyle,
              textScaler: textScaler,
              textDirection: textDirection,
            );
            final actualSize = percentLabel == sizingSample
                ? sampleSize
                : _measureHabitText(
                    percentLabel,
                    percentStyle,
                    textScaler: textScaler,
                    textDirection: textDirection,
                  );
            final measuredW = math.max(sampleSize.width, actualSize.width);
            final measuredH = math.max(sampleSize.height, actualSize.height);
            final halfDiag = math.sqrt(
              (measuredW / 2) * (measuredW / 2) +
                  (measuredH / 2) * (measuredH / 2),
            );
            const ringStrokeWidth = 4.0;
            const ringAaMargin = 2.0;
            const innerClearancePadding = 4.0;
            const minRingSize = 40.0;
            final requiredInsideRingSize =
                (2.0 *
                        (halfDiag +
                            innerClearancePadding +
                            ringStrokeWidth +
                            ringAaMargin))
                    .ceilToDouble();
            final availableCardW = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : 274.8;
            final maxInlineRingSize = math.min(
              112.0,
              math.max(minRingSize, availableCardW * 0.42),
            );
            final placePercentInside =
                requiredInsideRingSize <= maxInlineRingSize;
            final ringSize = placePercentInside
                ? math.max(minRingSize, requiredInsideRingSize)
                : minRingSize;

            final ringIndicator = SizedBox(
              width: ringSize,
              height: ringSize,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: ringStrokeWidth,
                      strokeCap: StrokeCap.round,
                      backgroundColor: cs.primary.withValues(alpha: 0.12),
                      color: progress >= 1
                          ? DesignTokens.defaultSuccess
                          : cs.primary,
                    ),
                  ),
                  if (placePercentInside)
                    Text(percentLabel, style: percentStyle),
                ],
              ),
            );

            final leadingRing = placePercentInside
                ? ringIndicator
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ringIndicator,
                      const SizedBox(
                        height: ringStrokeWidth + ringAaMargin + 2.0,
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: maxInlineRingSize,
                        ),
                        child: Text(
                          percentLabel,
                          textAlign: TextAlign.center,
                          style: percentStyle,
                        ),
                      ),
                    ],
                  );

            return Row(
              children: [
                leadingRing,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$completedCount / $totalCount $doneLabel',
                        style: TextStyle(
                          color: cs.onSurface,
                          fontSize: 13,
                          fontWeight: DesignTokens.fontWeightRegular,
                          height: 1.1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '$streakLabel $longestStreak ${I18n.tr('unit.day')}',
                        style: TextStyle(
                          color: cs.onSurface.withValues(alpha: 0.58),
                          fontSize: 11,
                          height: 1.15,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HabitGroupSection extends StatelessWidget {
  final HabitGroup group;
  final String streakLabel;

  const _HabitGroupSection({
    super.key,
    required this.group,
    required this.streakLabel,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final previewHabits = group.habits.length > _habitHeatmapGroupPreviewLimit
        ? group.habits.take(_habitHeatmapGroupPreviewLimit).toList()
        : group.habits;
    final hiddenCount = group.habits.length - previewHabits.length;
    final surfaceStyle = appSurfaceStyleOf(context);
    return AppSurfaceCard(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: EdgeInsets.zero,
      borderRadius: BorderRadius.circular(
        surfaceStyle?.cardRadius ?? DesignTokens.radiusCard,
      ),
      border: _habitConsistentCardBorder(context),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded:
              group.habits.length <= _habitHeatmapGroupPreviewLimit,
          tilePadding: const EdgeInsets.fromLTRB(9, 0, 8, 0),
          childrenPadding: const EdgeInsets.only(bottom: 2),
          leading: Icon(Icons.folder_outlined, color: cs.primary, size: 15),
          minTileHeight: 34,
          dense: true,
          title: Text(
            group.category == defaultHabitCategoryName
                ? I18n.tr('habit.group.ungrouped')
                : group.category,
            style: appSecondaryMenuItemTextStyle(context).copyWith(
              fontSize: 14,
              fontWeight: Theme.of(context).textTheme.titleMedium?.fontWeight,
              color: cs.onSurface,
              height: 1.12,
            ),
          ),
          subtitle: Text(
            '${group.completedTodayCount}/${group.habits.length}${I18n.tr('habit.group.today_suffix')}',
            style: appSecondaryControlLabelStyle(
              context,
            ).copyWith(color: cs.onSurfaceVariant, fontSize: 12, height: 1.08),
          ),
          children: [
            for (final habit in previewHabits)
              _HabitSummaryTile(habit: habit, streakLabel: streakLabel),
            if (hiddenCount > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                child: Text(
                  '+$hiddenCount',
                  style: appSecondaryControlLabelStyle(context).copyWith(
                    color: cs.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HabitInsightCard extends StatefulWidget {
  final List<HabitInsight> insights;

  const _HabitInsightCard({required this.insights});

  @override
  State<_HabitInsightCard> createState() => _HabitInsightCardState();
}

class _HabitInsightCardState extends State<_HabitInsightCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final insights = widget.insights;
    final isDark = cs.brightness == Brightness.dark;
    final isEn = I18n.current == AppLocale.en;
    final hInset = MediaQuery.widthOf(context) < 350 ? 10.0 : 16.0;
    final overview = insights.first.generatedText;
    final tip = overview is HabitOverviewInsightText
        ? (isEn
              ? '${overview.window.days}-day avg ${overview.percent}%'
              : '${overview.window.label}达标率 ${overview.percent}%')
        : insights.first.message;
    return AppSurfaceCard(
      key: const ValueKey('habit_insight_card'),
      margin: EdgeInsets.fromLTRB(hInset, 2, hInset, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      color: isDark ? cs.primary.withValues(alpha: 0.12) : null,
      gradient: isDark
          ? null
          : const LinearGradient(
              colors: [Color(0xFFEEF4FF), Color(0xFFF5F3FF)],
            ),
      border: Border.all(color: cs.primary.withValues(alpha: 0.16), width: 0.5),
      borderRadius: BorderRadius.circular(12),
      boxShadow: const [],
      onTap: () => setState(() => _expanded = !_expanded),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: cs.primary, size: 16),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  isEn ? 'Smart Habit Insights' : '智能习惯洞察',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appSecondaryControlLabelStyle(context).copyWith(
                    fontSize: 12.5,
                    color: cs.onSurface,
                    fontWeight: DesignTokens.fontWeightRegular,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.insights_outlined, size: 14, color: cs.primary),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  tip,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                _expanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
            ],
          ),
          if (_expanded) ...[
            const Divider(height: 12, thickness: 0.55),
            for (final insight in insights)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _insightIcon(insight.kind),
                      size: 14,
                      color: _insightColor(cs, insight.kind),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            insight.title,
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurface,
                              fontWeight: Theme.of(context).textTheme.titleMedium?.fontWeight,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            insight.message,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  IconData _insightIcon(HabitInsightKind kind) => switch (kind) {
    HabitInsightKind.overview => Icons.auto_graph_outlined,
    HabitInsightKind.rising => Icons.trending_up,
    HabitInsightKind.slipping => Icons.trending_down,
    HabitInsightKind.streak => Icons.local_fire_department_outlined,
    HabitInsightKind.attention => Icons.tips_and_updates_outlined,
  };

  Color _insightColor(ColorScheme cs, HabitInsightKind kind) => switch (kind) {
    HabitInsightKind.overview => cs.primary,
    HabitInsightKind.rising => DesignTokens.defaultSuccess,
    HabitInsightKind.slipping => cs.error,
    HabitInsightKind.streak => cs.onSurfaceVariant,
    HabitInsightKind.attention => cs.onSurfaceVariant,
  };
}

class _HabitSummaryTile extends StatelessWidget {
  final Habit habit;
  final String streakLabel;

  const _HabitSummaryTile({required this.habit, required this.streakLabel});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final habitColor = Color(habit.colorValue);
    final tileRadius = BorderRadius.circular(
      appSurfaceStyleOf(context)?.smallTileRadius ?? DesignTokens.radiusControl,
    );
    final streakUnit = habit.streakUnitLabel;
    final textScale = (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(
      1.0,
      double.infinity,
    );
    return _HabitSwipeActionWrapper(
      habit: habit,
      showEndAction: _habitCanEnd(habit),
      actionMargin: const EdgeInsets.symmetric(horizontal: 8),
      borderRadius: tileRadius,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: tileRadius,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => HabitDetailScreen(habitId: habit.id),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(9, 2, 9, 3),
            child: SizedBox(
              // Swipe strip sits in Positioned.fill; reserve >= 44px total host
              // height (39 + 5 vertical padding) so 44x44 swipe buttons fit.
              height: math.max(_habitSwipeButtonSize - 5, 34 * textScale),
              child: Row(
                children: [
                  Container(
                    width: 25,
                    height: 25,
                    decoration: BoxDecoration(
                      color: habitColor.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      _habitDisplayIcon(habit),
                      color: habitColor,
                      size: 14,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          habit.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.08,
                            fontWeight: Theme.of(context).textTheme.titleMedium?.fontWeight,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            '$streakLabel ${habit.currentStreak} $streakUnit · ${I18n.tr('habit.best_short')} ${habit.bestStreak} $streakUnit',
                            if (habit.tags.isNotEmpty)
                              habit.tags.take(3).map((t) => '#$t').join(' '),
                            if (habit.isEnded)
                              (I18n.current == AppLocale.en
                                  ? 'Archived'
                                  : '已结束'),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.05,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (habit.isEnded)
                    Tooltip(
                      message: I18n.current == AppLocale.en
                          ? 'Reactivate'
                          : '重新启用',
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        iconSize: 16,
                        onPressed: () =>
                            context.read<HabitProvider>().reopenHabit(habit.id),
                        icon: const Icon(Icons.replay_outlined),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const double _habitMinTouchTarget = 44;
const double _habitActionButtonGap = 4;
const double _habitSwipeButtonSize = 44;
const double _habitSwipeButtonGap = 4;
const double _habitSwipeHorizontalPadding = 6;
const double _habitSwipeActionWidth =
    _habitSwipeHorizontalPadding * 2 +
    _habitSwipeButtonSize * 3 +
    _habitSwipeButtonGap * 2;
const double _habitSwipeOpenThreshold = 36;
const double _habitCardIconAndGap = 24.0 + 9.0;
const double _habitCardActionGap = 6.0;
const double _habitPaddedTargetDim = 48.0;
const double _habitFeedbackBadgeChromeW = 12.0 + 2 * 0.5 + 10.0 + 3.0;
const double _habitStreakBadgeChromeW = 12.0 + 2 * 0.5 + 11.0 + 3.0;

EdgeInsets _habitCardPadding(bool compact) => compact
    ? const EdgeInsets.fromLTRB(10, 8, 10, 8)
    : const EdgeInsets.fromLTRB(16, 12, 14, 12);

// Only subtract this when estimating from the outside of the card. Ink and
// Padding already account for both edges before the inner LayoutBuilder runs.
double _habitCardHorizontalChrome(EdgeInsets padding, Border border) =>
    padding.horizontal + border.dimensions.horizontal;

const _habitTextCacheLimit = 192;
final _habitTextSizes =
    <(String, TextStyle, double, double, TextDirection, double), Size>{};

Size _measureHabitText(
  String text,
  TextStyle style, {
  required TextScaler textScaler,
  required TextDirection textDirection,
  double maxWidth = double.infinity,
}) {
  // TextStyle includes size, height, weight and font features. Wrapping and
  // nonlinear scaling can both change the result for the same text and style.
  final key = (
    text,
    style,
    textScaler.scale(14),
    textScaler.scale(style.fontSize ?? 14),
    textDirection,
    maxWidth,
  );
  final cached = _habitTextSizes.remove(key);
  if (cached != null) {
    _habitTextSizes[key] = cached;
    return cached;
  }
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: textDirection,
    textScaler: textScaler,
  )..layout(maxWidth: maxWidth);
  final size = painter.size;
  painter.dispose();
  if (_habitTextSizes.length >= _habitTextCacheLimit) {
    _habitTextSizes.remove(_habitTextSizes.keys.first);
  }
  _habitTextSizes[key] = size;
  return size;
}

class _HabitCheckinPresentation {
  final bool isNegative;
  final int todayCount;
  final HabitFlexProgress? flexProgress;
  final double progress;
  final bool isDone;
  final bool canCheckIn;
  final bool hasNegativeOccurrence;
  final String metaText;
  final String checkInLabel;
  final ValueKey<String>? feedbackKey;
  final IconData? feedbackIcon;
  final String? feedbackLabel;
  final Color? feedbackColor;
  final String? streakText;

  const _HabitCheckinPresentation({
    required this.isNegative,
    required this.todayCount,
    required this.flexProgress,
    required this.progress,
    required this.isDone,
    required this.canCheckIn,
    required this.hasNegativeOccurrence,
    required this.metaText,
    required this.checkInLabel,
    required this.feedbackKey,
    required this.feedbackIcon,
    required this.feedbackLabel,
    required this.feedbackColor,
    required this.streakText,
  });

  factory _HabitCheckinPresentation.fromHabit(
    Habit habit,
    ColorScheme cs,
  ) {
    final isNegative = habit.kind == HabitKind.negative;
    final todayCount = habit.todayCount();
    final flexProgress = habit.flexProgressForDate(DateTime.now());
    final progress = habit.todayProgress();
    final isDone = habit.isCompletedToday();
    final isFlexDone = flexProgress?.isCompleted ?? false;
    final isDailyDone = todayCount >= habit.targetCount;
    final canCheckIn =
        isNegative ||
        (habit.hasFlexRule ? !isFlexDone && !isDailyDone : !isDone);
    final hasNegativeOccurrence = isNegative && todayCount > 0;
    final isEn = I18n.current == AppLocale.en;
    final targetUnit = habitUnit(habit, I18n.current, habit.targetCount);
    final countUnit = habitUnit(habit, I18n.current, todayCount);
    final targetText = isNegative
        ? (isEn ? 'Goal: None' : '目标: 不发生')
        : habit.hasFlexRule
        ? (isEn
              ? '${_habitFlexGoalText(habit)} · Target per session: ${habit.targetCount} $targetUnit'
              : '${_habitFlexGoalText(habit)} · 单次目标: ${habit.targetCount} $targetUnit')
        : (isEn
              ? 'Goal: ${habit.targetCount} $targetUnit/day'
              : '目标: ${habit.targetCount} $targetUnit/天');
    final countText = isNegative
        ? '$todayCount $countUnit'
        : habit.hasFlexRule
        ? (flexProgress?.label ?? '$todayCount/${habit.targetCount}')
        : '$todayCount/${habit.targetCount}';
    final checkInLabel = _habitCheckInButtonLabel(
      habit: habit,
      canCheckIn: canCheckIn,
      flexProgress: flexProgress,
    );

    ValueKey<String>? feedbackKey;
    IconData? feedbackIcon;
    String? feedbackLabel;
    Color? feedbackColor;
    if (isDone && !isNegative) {
      feedbackKey = const ValueKey('habit-completed-feedback');
      feedbackIcon = Icons.check_circle_outline_rounded;
      feedbackLabel = habit.hasFlexRule
          ? (isEn
                ? '${flexProgress?.labelPrefix ?? 'Period'} reached'
                : '${flexProgress?.labelPrefix ?? '周期'}达标')
          : (isEn ? 'Completed' : '已达标');
      feedbackColor = DesignTokens.defaultSuccess;
    } else if (hasNegativeOccurrence) {
      feedbackKey = const ValueKey('habit-warning-feedback');
      feedbackIcon = Icons.info_outline;
      feedbackLabel = isEn ? 'Recorded' : '已记录';
      feedbackColor = cs.error;
    }

    final streakText = habit.currentStreak > 0
        ? '${habit.currentStreak} ${habit.streakUnitLabel}'
        : null;

    return _HabitCheckinPresentation(
      isNegative: isNegative,
      todayCount: todayCount,
      flexProgress: flexProgress,
      progress: progress,
      isDone: isDone,
      canCheckIn: canCheckIn,
      hasNegativeOccurrence: hasNegativeOccurrence,
      metaText: '$targetText · $countText',
      checkInLabel: checkInLabel,
      feedbackKey: feedbackKey,
      feedbackIcon: feedbackIcon,
      feedbackLabel: feedbackLabel,
      feedbackColor: feedbackColor,
      streakText: streakText,
    );
  }
}

class _HabitCheckinCardLayout {
  final bool stackActions;
  final bool inlineTitleAndBadge;
  final bool inlineMetaAndStreak;

  const _HabitCheckinCardLayout({
    required this.stackActions,
    required this.inlineTitleAndBadge,
    required this.inlineMetaAndStreak,
  });
}

_HabitCheckinCardLayout _resolveHabitCheckinCardLayout({
  required Habit habit,
  required _HabitCheckinPresentation presentation,
  required double cardInnerWidth,
  required TextDirection textDirection,
  required TextScaler textScaler,
  required TextStyle titleStyle,
  required TextStyle metaStyle,
  required TextStyle badgeTextStyle,
  required TextStyle buttonTextStyle,
}) {
  final remainingInlineWidth = math.max(
    0.0,
    cardInnerWidth - _habitCardIconAndGap,
  );
  final singleLabelSize = _measureHabitText(
    presentation.checkInLabel,
    buttonTextStyle,
    textScaler: textScaler,
    textDirection: textDirection,
  );
  final checkInSingleVisualW = math.max(
    _habitMinTouchTarget,
    singleLabelSize.width + 24.0,
  );
  final checkInSingleOuterW = math.max(
    _habitPaddedTargetDim,
    checkInSingleVisualW,
  );
  final hasUndo = presentation.todayCount > 0;
  final inlineActionW = hasUndo
      ? _habitPaddedTargetDim + _habitActionButtonGap + checkInSingleOuterW
      : checkInSingleOuterW;
  final minInlineInfoW = math.max(90.0, textScaler.scale(15.5) * 6.9);
  final inlineInfoWidth =
      remainingInlineWidth - _habitCardActionGap - inlineActionW;
  var stackActions = inlineInfoWidth < minInlineInfoW;
  if (!stackActions && inlineInfoWidth < 180.0) {
    final inlineTitleSize = _measureHabitText(
      habit.name,
      titleStyle,
      textScaler: textScaler,
      textDirection: textDirection,
      maxWidth: inlineInfoWidth,
    );
    final inlineMetaSize = _measureHabitText(
      presentation.metaText,
      metaStyle,
      textScaler: textScaler,
      textDirection: textDirection,
      maxWidth: inlineInfoWidth,
    );
    // Reflow actions below narrow tall cards so text gets the full row width
    // and actions sit under the card body instead of floating mid-column.
    if (inlineTitleSize.height + inlineMetaSize.height >
        _habitPaddedTargetDim * 2.5) {
      stackActions = true;
    }
  }

  final infoWidth = stackActions
      ? remainingInlineWidth
      : math.max(0.0, inlineInfoWidth);

  // Inline title/meta rows place the badge as a non-flex child, so measure its
  // natural unwrapped width to match actual Row layout constraints.
  var inlineTitleAndBadge = true;
  if (presentation.feedbackLabel != null) {
    final badgeNaturalText = _measureHabitText(
      presentation.feedbackLabel!,
      badgeTextStyle,
      textScaler: textScaler,
      textDirection: textDirection,
    );
    final badgeNaturalW =
        badgeNaturalText.width + _habitFeedbackBadgeChromeW + 0.5;
    final titleSingle = _measureHabitText(
      habit.name,
      titleStyle,
      textScaler: textScaler,
      textDirection: textDirection,
    );
    inlineTitleAndBadge =
        (titleSingle.width + 0.5 + 6.0 + badgeNaturalW) <= infoWidth;
  }

  var inlineMetaAndStreak = true;
  if (presentation.streakText != null) {
    final streakNaturalText = _measureHabitText(
      presentation.streakText!,
      badgeTextStyle,
      textScaler: textScaler,
      textDirection: textDirection,
    );
    final streakNaturalW =
        streakNaturalText.width + _habitStreakBadgeChromeW + 0.5;
    final metaSingle = _measureHabitText(
      presentation.metaText,
      metaStyle,
      textScaler: textScaler,
      textDirection: textDirection,
    );
    inlineMetaAndStreak =
        (metaSingle.width + 0.5 + 8.0 + streakNaturalW) <= infoWidth;
  }

  return _HabitCheckinCardLayout(
    stackActions: stackActions,
    inlineTitleAndBadge: inlineTitleAndBadge,
    inlineMetaAndStreak: inlineMetaAndStreak,
  );
}

Widget _buildTodayCheckinSliver(
  BuildContext context, {
  required List<Habit> activeHabits,
  required bool isWidescreen,
}) {
  final width = MediaQuery.widthOf(context);
  final isNarrow = width < 350;
  final hInset = width < 350 ? 10.0 : 16.0;
  final spacing = isNarrow ? 6.0 : 10.0;
  final margin = EdgeInsets.fromLTRB(hInset, 0, hInset, spacing);

  Widget buildSingleColumnSliver() => SliverList.builder(
    key: const ValueKey('habit_today_checkin_sliver'),
    itemCount: activeHabits.length,
    itemBuilder: (context, index) => _HabitCheckinCard(
      habit: activeHabits[index],
      margin: margin,
    ),
  );

  if (!isWidescreen) {
    return buildSingleColumnSliver();
  }

  return SliverLayoutBuilder(
    builder: (context, constraints) {
      final paneWidth = constraints.crossAxisExtent;
      final textScaler = MediaQuery.textScalerOf(context);
      final compactScale = isNarrow || textScaler.scale(14) >= 24.0;
      final paneInset = compactScale ? 10.0 : hInset;
      final paneSpacing = compactScale ? 8.0 : spacing;
      final twoColTileWidth = (paneWidth - paneInset * 2 - paneSpacing) / 2.0;
      final cardPadding = _habitCardPadding(compactScale);
      final cardBorder = _habitConsistentCardBorder(context);
      final twoColCardInnerWidth =
          twoColTileWidth - _habitCardHorizontalChrome(cardPadding, cardBorder);
      final twoColStackedInfoWidth =
          twoColCardInnerWidth - _habitCardIconAndGap;

      final theme = Theme.of(context);
      final textDirection = Directionality.maybeOf(context) ?? TextDirection.ltr;
      final baseBodyStyle =
          theme.textTheme.bodyMedium ?? DefaultTextStyle.of(context).style;
      final buttonTextStyle = (theme.textTheme.labelLarge ?? baseBodyStyle)
          .copyWith(
            fontSize: 12,
            height: 1.15,
          );

      final typicalCheckInLabel = I18n.current == AppLocale.en
          ? 'Check in'
          : '打卡';
      final typicalLabelSize = _measureHabitText(
        typicalCheckInLabel,
        buttonTextStyle,
        textScaler: textScaler,
        textDirection: textDirection,
      );
      final typicalCheckInWidth = math.max(
        _habitPaddedTargetDim,
        math.max(_habitMinTouchTarget, typicalLabelSize.width + 24.0),
      );
      final minStackedInfoWidth = math.max(90.0, textScaler.scale(15.5) * 5.0);
      final canUseTwoColumns =
          twoColTileWidth > 0 &&
          twoColCardInnerWidth >=
              math.max(_habitPaddedTargetDim, typicalCheckInWidth) &&
          twoColStackedInfoWidth >= minStackedInfoWidth;

      if (!canUseTwoColumns) {
        return buildSingleColumnSliver();
      }

      // Lazy variable-height paired rows avoid O(N) upfront habit scanning and
      // uniform-grid slack while preserving two-column layout where tiles fit.
      final rowCount = (activeHabits.length + 1) ~/ 2;
      return SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: paneInset),
        sliver: SliverList.builder(
          key: const ValueKey('habit_today_checkin_sliver'),
          itemCount: rowCount,
          itemBuilder: (context, rowIndex) {
            final leftIndex = rowIndex * 2;
            final rightIndex = leftIndex + 1;
            return Padding(
              padding: EdgeInsets.only(bottom: paneSpacing),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _HabitCheckinCard(
                      habit: activeHabits[leftIndex],
                      margin: EdgeInsets.zero,
                    ),
                  ),
                  SizedBox(width: paneSpacing),
                  Expanded(
                    child: rightIndex < activeHabits.length
                        ? _HabitCheckinCard(
                            habit: activeHabits[rightIndex],
                            margin: EdgeInsets.zero,
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
  );
}

bool _habitCanEnd(Habit habit) {
  final endDate = habit.endDate;
  if (endDate == null) return true;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final endDay = DateTime(endDate.year, endDate.month, endDate.day);
  return !endDay.isBefore(today);
}

String _habitFlexGoalText(Habit habit) {
  if (!habit.hasFlexRule) return '';
  final copy = HabitUiCopy(I18n.current);
  return switch (habit.flexPeriod!) {
    HabitFlexPeriod.week => copy.weekGoal(habit.effectiveFlexTarget),
    HabitFlexPeriod.month => copy.monthGoal(habit.effectiveFlexTarget),
  };
}

class _HabitCheckinCard extends StatelessWidget {
  final Habit habit;
  final EdgeInsetsGeometry margin;

  const _HabitCheckinCard({
    required this.habit,
    required this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final origin = HabitActionOrigin.capture(context);
    final isNarrow = MediaQuery.widthOf(context) < 350;
    final compactScale =
        isNarrow || MediaQuery.textScalerOf(context).scale(14) >= 24.0;
    final padding = _habitCardPadding(compactScale);
    final cardBorder = _habitConsistentCardBorder(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final presentation = _HabitCheckinPresentation.fromHabit(habit, cs);
    final isNegative = presentation.isNegative;
    final todayCount = presentation.todayCount;
    final progress = presentation.progress;
    final isDone = presentation.isDone;
    final canCheckIn = presentation.canCheckIn;
    final hasNegativeOccurrence = presentation.hasNegativeOccurrence;
    final accentColor = hasNegativeOccurrence
        ? cs.error
        : Color(habit.colorValue);
    final actionColor = hasNegativeOccurrence ? cs.error : cs.primary;
    final completedFill = isDark ? cs.primary : const Color(0xFF16A34A);
    final showProgressBar =
        !isNegative &&
        (habit.targetCount > 1 ||
            (habit.hasFlexRule && habit.effectiveFlexTarget > 1));
    final displayProgress =
        habit.hasFlexRule && habit.targetCount <= 1
            ? (presentation.flexProgress?.ratio ?? progress)
            : progress;

    final surfaceStyle = appSurfaceStyleOf(context);
    final cardBaseBg = surfaceStyle?.cardFillColor != null
        ? Color.alphaBlend(
            surfaceStyle!.cardFillColor!,
            theme.scaffoldBackgroundColor,
          )
        : cs.surface;
    final cardEffectiveBg = cardBaseBg;

    final baseBodyStyle =
        theme.textTheme.bodyMedium ?? DefaultTextStyle.of(context).style;
    final doneTitleColor = _habitReadableTintForeground(
      cardEffectiveBg,
      cs.onSurface.withValues(alpha: isDark ? 0.62 : 0.56),
      isDark: isDark,
    );
    final titleColor = hasNegativeOccurrence
        ? _habitReadableTintForeground(cardEffectiveBg, cs.error, isDark: isDark)
        : (isDone && !isNegative ? doneTitleColor : cs.onSurface);
    final titleStyle = baseBodyStyle.copyWith(
      fontWeight: Theme.of(context).textTheme.titleMedium?.fontWeight,
      fontSize: 15.5,
      height: 1.20,
      color: titleColor,
    );
    final metaColor = _habitReadableTintForeground(
      cardEffectiveBg,
      appSecondaryDescriptionColor(context),
      isDark: isDark,
    );
    final metaStyle = baseBodyStyle.copyWith(
      color: metaColor,
      fontWeight: DesignTokens.fontWeightRegular,
      fontSize: 12.5,
      height: 1.20,
    );
    final badgeTextStyle = baseBodyStyle.copyWith(
      fontWeight: DesignTokens.fontWeightRegular,
      fontSize: 12,
      height: 1.15,
    );
    final buttonTextStyle = (theme.textTheme.labelLarge ?? baseBodyStyle)
        .copyWith(
          fontSize: 12,
          height: 1.15,
        );
    final actionForeground = _habitReadableTintForeground(
      cardEffectiveBg,
      actionColor,
      isDark: isDark,
    );

    return _HabitSwipeActionWrapper(
      habit: habit,
      actionMargin: margin,
      borderRadius: BorderRadius.circular(
        surfaceStyle?.cardRadius ?? DesignTokens.radiusCard,
      ),
      child: AppSurfaceCard(
        key: ValueKey('habit_checkin_card_${habit.id}'),
        margin: margin,
        padding: padding,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => HabitDetailScreen(habitId: habit.id),
          ),
        ),
        border: cardBorder,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textDirection =
                Directionality.maybeOf(context) ?? TextDirection.ltr;
            final textScaler = MediaQuery.textScalerOf(context);
            final cardInnerWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : 360.0 - _habitCardHorizontalChrome(padding, cardBorder);
            final layout = _resolveHabitCheckinCardLayout(
              habit: habit,
              presentation: presentation,
              cardInnerWidth: cardInnerWidth,
              textDirection: textDirection,
              textScaler: textScaler,
              titleStyle: titleStyle,
              metaStyle: metaStyle,
              badgeTextStyle: badgeTextStyle,
              buttonTextStyle: buttonTextStyle,
            );

            final leadingIcon = Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: accentColor.withValues(
                  alpha: isDark ? 0.18 : 0.09,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                _habitDisplayIcon(habit),
                color: accentColor,
                size: 14,
              ),
            );

            final titleWidget = Text(
              habit.name,
              softWrap: true,
              style: titleStyle,
            );
            final feedbackBadge = presentation.feedbackLabel != null
                ? AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: _HabitFeedbackBadge(
                      key: presentation.feedbackKey,
                      icon: presentation.feedbackIcon!,
                      label: presentation.feedbackLabel!,
                      color: presentation.feedbackColor!,
                      surfaceBase: cardEffectiveBg,
                      textStyle: badgeTextStyle,
                    ),
                  )
                : null;
            final titleBlock = feedbackBadge == null
                ? titleWidget
                : (layout.inlineTitleAndBadge
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: titleWidget),
                            const SizedBox(width: 6),
                            feedbackBadge,
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            titleWidget,
                            const SizedBox(height: 3),
                            feedbackBadge,
                          ],
                        ));

            final metaWidget = Text(
              presentation.metaText,
              softWrap: true,
              style: metaStyle,
            );
            final streakBadge = presentation.streakText != null
                ? _HabitStreakBadge(
                    habit: habit,
                    surfaceBase: cardEffectiveBg,
                    textStyle: badgeTextStyle,
                  )
                : null;
            final metaBlock = streakBadge == null
                ? metaWidget
                : (layout.inlineMetaAndStreak
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: metaWidget),
                            const SizedBox(width: 8),
                            streakBadge,
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            metaWidget,
                            const SizedBox(height: 3),
                            streakBadge,
                          ],
                        ));

            final infoColumn = Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titleBlock,
                SizedBox(height: isNarrow ? 2 : 4),
                metaBlock,
                if (showProgressBar) ...[
                  const SizedBox(height: 5),
                  LayoutBuilder(
                    builder: (context, barConstraints) {
                      return Stack(
                        children: [
                          Container(
                            height: 2.5,
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest.withValues(
                                alpha: isDark ? 0.24 : 0.50,
                              ),
                              borderRadius: BorderRadius.circular(
                                DesignTokens.radiusPill,
                              ),
                            ),
                          ),
                          Container(
                            height: 2.5,
                            width: barConstraints.maxWidth * displayProgress,
                            decoration: BoxDecoration(
                              color: isDone && !hasNegativeOccurrence
                                  ? DesignTokens.defaultSuccess
                                  : cs.primary,
                              borderRadius: BorderRadius.circular(
                                DesignTokens.radiusPill,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
                if (habit.tags.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    habit.tags.take(3).map((tag) => '#$tag').join(' · '),
                    softWrap: true,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: _habitReadableTintForeground(
                        cardEffectiveBg,
                        accentColor,
                        isDark: isDark,
                      ).withValues(alpha: 0.82),
                      fontWeight: DesignTokens.fontWeightRegular,
                    ),
                  ),
                ],
              ],
            );

            final undoControl = Visibility(
              visible: todayCount > 0,
              child: todayCount > 0
                  ? _HabitUndoButton(
                      key: const ValueKey('habit-undo-visible'),
                      color: hasNegativeOccurrence
                          ? cs.error
                          : cs.onSurfaceVariant,
                      surfaceBase: cardEffectiveBg,
                      onPressed: origin != null
                          ? () => _handleUndo(context, origin)
                          : null,
                    )
                  : _HabitUndoButton(
                      key: const ValueKey('habit-undo-hidden'),
                      color: cs.onSurfaceVariant,
                      surfaceBase: cardEffectiveBg,
                      onPressed: null,
                    ),
            );

            final checkInOnPressed = canCheckIn && origin != null
                ? () => _handleCheckIn(context, origin)
                : null;
            final checkInButton = FilledButton(
              onPressed: checkInOnPressed,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: actionForeground,
                disabledBackgroundColor: canCheckIn
                    ? Colors.transparent
                    : completedFill,
                disabledForegroundColor: canCheckIn
                    ? actionForeground
                    : _habitButtonForeground(completedFill),
                side: canCheckIn
                    ? BorderSide(color: actionColor)
                    : BorderSide.none,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                minimumSize: const Size(_habitMinTouchTarget, 34),
                tapTargetSize: MaterialTapTargetSize.padded,
                visualDensity: VisualDensity.standard,
                shape: const StadiumBorder(),
                textStyle: buttonTextStyle,
              ),
              child: Text(
                presentation.checkInLabel,
                textAlign: TextAlign.center,
                softWrap: true,
              ),
            );
            final checkInControl = checkInOnPressed == null
                ? GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () {},
                    child: checkInButton,
                  )
                : checkInButton;

            if (!layout.stackActions) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  leadingIcon,
                  const SizedBox(width: 9),
                  Expanded(child: infoColumn),
                  const SizedBox(width: _habitCardActionGap),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      undoControl,
                      if (todayCount > 0)
                        const SizedBox(width: _habitActionButtonGap),
                      checkInControl,
                    ],
                  ),
                ],
              );
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    leadingIcon,
                    const SizedBox(width: 9),
                    Expanded(child: infoColumn),
                  ],
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: _habitActionButtonGap,
                    runSpacing: _habitActionButtonGap,
                    children: [
                      if (todayCount > 0) undoControl,
                      checkInControl,
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _handleCheckIn(
    BuildContext context,
    HabitActionOrigin origin,
  ) async {
    if (!context.mounted || !origin.isValid(context, checkCurrentRoute: true)) {
      return;
    }
    final isNegative = habit.kind == HabitKind.negative;
    final currentCount = habit.todayCount();
    final currentFlexProgress = habit.flexProgressForDate(DateTime.now());
    if (!isNegative &&
        habit.hasFlexRule &&
        (currentFlexProgress?.isCompleted ?? false)) {
      showHabitSafeFeedback(
        context,
        (locale) => HabitUiCopy.periodGoalReached(
          habit.name,
          currentFlexProgress?.labelPrefix ??
              (locale == AppLocale.en ? 'period' : '本周期'),
          locale,
        ),
        origin: origin,
      );
      return;
    }
    if (!isNegative && habit.hasFlexRule && currentCount >= habit.targetCount) {
      showHabitSafeFeedback(
        context,
        (locale) => HabitUiCopy.singleSessionGoalReached(habit.name, locale),
        origin: origin,
      );
      return;
    }
    final increment = _defaultDisplayCheckInAmount(habit, currentCount);
    final nextCount = currentCount + increment;
    final willReachTarget =
        !isNegative &&
        !habit.hasFlexRule &&
        !habit.isCompletedToday() &&
        nextCount >= habit.targetCount;

    try {
      await origin.habitProvider.incrementHabit(habit.id);
    } on AccountPreferenceWriteCanceled {
      return;
    } catch (_) {
      if (!context.mounted ||
          !origin.isValid(context, checkCurrentRoute: true)) {
        return;
      }
      showHabitSafeFeedback(
        context,
        (locale) => HabitUiCopy.checkInFailedWithRetry(locale),
        origin: origin,
      );
      return;
    }

    if (!context.mounted || !origin.isValid(context, checkCurrentRoute: true)) {
      return;
    }
    await performAppHaptic(
      context,
      AppHaptic.mediumImpact,
      isCurrent: () => origin.isValid(context, checkCurrentRoute: true),
    );
    if (!context.mounted || !origin.isValid(context, checkCurrentRoute: true)) {
      return;
    }
    await SystemSound.play(SystemSoundType.click);

    if (!context.mounted || !origin.isValid(context, checkCurrentRoute: true)) {
      return;
    }
    final updatedMatches = origin.habitProvider.habits.where(
      (item) => item.id == habit.id,
    );
    final displayHabit = updatedMatches.isEmpty ? habit : updatedMatches.first;
    final updatedCount = displayHabit.todayCount();
    final flexProgress = displayHabit.flexProgressForDate(DateTime.now());

    showHabitSafeFeedback(context, (locale) {
      if (isNegative) {
        return HabitUiCopy.checkInSuccessNegative(displayHabit.name, locale);
      }
      if (displayHabit.hasFlexRule) {
        return HabitUiCopy.checkInSuccessFlex(
          displayHabit.name,
          updatedCount,
          displayHabit.targetCount,
          flexProgress?.label,
          flexProgress?.isCompleted ?? false,
          flexProgress?.labelPrefix,
          locale,
        );
      }
      return HabitUiCopy.checkInSuccessStandard(
        displayHabit.name,
        updatedCount,
        displayHabit.targetCount,
        willReachTarget,
        locale,
      );
    }, origin: origin);
  }

  Future<void> _handleUndo(
    BuildContext context,
    HabitActionOrigin origin,
  ) async {
    if (!context.mounted || !origin.isValid(context, checkCurrentRoute: true)) {
      return;
    }
    try {
      await origin.habitProvider.decrementHabit(habit.id);
    } on AccountPreferenceWriteCanceled {
      return;
    } catch (_) {
      if (!context.mounted ||
          !origin.isValid(context, checkCurrentRoute: true)) {
        return;
      }
      showHabitSafeFeedback(
        context,
        (locale) => HabitUiCopy.undoFailedWithRetry(locale),
        origin: origin,
      );
      return;
    }
    if (!context.mounted || !origin.isValid(context, checkCurrentRoute: true)) {
      return;
    }
    await performAppHaptic(
      context,
      AppHaptic.selectionClick,
      isCurrent: () => origin.isValid(context, checkCurrentRoute: true),
    );
  }

  int _defaultDisplayCheckInAmount(Habit habit, int currentCount) {
    if (habit.kind != HabitKind.positive) return 1;
    if (TimeAuditProvider.habitUnitSeconds(habit) == null) return 1;
    final remaining = habit.targetCount - currentCount;
    return remaining > 0 ? remaining : 1;
  }
}

String _habitCheckInButtonLabel({
  required Habit habit,
  required bool canCheckIn,
  required HabitFlexProgress? flexProgress,
}) {
  final isEn = I18n.current == AppLocale.en;
  if (habit.kind == HabitKind.negative) return isEn ? 'Record' : '记录';
  if (canCheckIn) return isEn ? 'Check in' : '打卡';
  if (!habit.hasFlexRule) return isEn ? 'Done' : '完成';
  if (flexProgress?.isCompleted ?? false) {
    return isEn
        ? '${flexProgress?.labelPrefix ?? 'Period'} done'
        : '${flexProgress?.labelPrefix ?? '周期'}完成';
  }
  return isEn ? 'Done today' : '今日完成';
}

class _HabitSwipeActionWrapper extends StatefulWidget {
  final Habit habit;
  final Widget child;
  final EdgeInsetsGeometry actionMargin;
  final BorderRadiusGeometry borderRadius;
  final bool showEndAction;

  const _HabitSwipeActionWrapper({
    required this.habit,
    required this.child,
    required this.actionMargin,
    required this.borderRadius,
    this.showEndAction = true,
  });

  @override
  State<_HabitSwipeActionWrapper> createState() =>
      _HabitSwipeActionWrapperState();
}

class _HabitSwipeActionWrapperState extends State<_HabitSwipeActionWrapper> {
  var _swipeOffset = 0.0;
  var _dragging = false;

  void _closeSwipe() {
    if (!mounted || _swipeOffset == 0) return;
    setState(() => _swipeOffset = 0);
  }

  void _runAction(VoidCallback action) {
    _closeSwipe();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final origin = HabitActionOrigin.capture(context);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => setState(() => _dragging = true),
      onHorizontalDragUpdate: (details) {
        final next = (_swipeOffset - details.delta.dx).clamp(
          0.0,
          _habitSwipeActionWidth,
        );
        if (next == _swipeOffset) return;
        setState(() => _swipeOffset = next);
      },
      onHorizontalDragEnd: (_) => _settleSwipe(),
      onHorizontalDragCancel: _settleSwipe,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          if (_swipeOffset > 0)
            Positioned.fill(
              child: RepaintBoundary(
                child: _HabitInlineSwipeActions(
                  margin: widget.actionMargin,
                  borderRadius: widget.borderRadius,
                  onEdit: () => _runAction(
                    () => _handleHabitMenuAction(
                      context,
                      widget.habit,
                      'edit',
                      origin,
                    ),
                  ),
                  onEnd: () => _runAction(
                    () => _handleHabitMenuAction(
                      context,
                      widget.habit,
                      'end',
                      origin,
                    ),
                  ),
                  onDelete: () => _runAction(
                    () => _handleHabitMenuAction(
                      context,
                      widget.habit,
                      'delete',
                      origin,
                    ),
                  ),
                  showEndAction: widget.showEndAction,
                ),
              ),
            ),
          AnimatedContainer(
            duration: _dragging
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(-_swipeOffset, 0, 0),
            child: RepaintBoundary(child: widget.child),
          ),
        ],
      ),
    );
  }

  void _settleSwipe() {
    final shouldOpen = _swipeOffset >= _habitSwipeOpenThreshold;
    setState(() {
      _dragging = false;
      _swipeOffset = shouldOpen ? _habitSwipeActionWidth : 0;
    });
  }
}

class _HabitInlineSwipeActions extends StatelessWidget {
  final EdgeInsetsGeometry margin;
  final BorderRadiusGeometry borderRadius;
  final VoidCallback onEdit;
  final VoidCallback onEnd;
  final VoidCallback onDelete;
  final bool showEndAction;

  const _HabitInlineSwipeActions({
    required this.margin,
    required this.borderRadius,
    required this.onEdit,
    required this.onEnd,
    required this.onDelete,
    this.showEndAction = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final stripBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: 0.88),
      cs.surface,
    );
    final editBg = Color.alphaBlend(
      cs.primaryContainer.withValues(alpha: 0.72),
      stripBg,
    );
    final editFg = _habitReadableTintForeground(
      editBg,
      cs.primary,
      isDark: isDark,
    );
    final endBg = Color.alphaBlend(
      cs.tertiaryContainer.withValues(alpha: 0.72),
      stripBg,
    );
    final endFg = _habitReadableTintForeground(
      endBg,
      cs.tertiary,
      isDark: isDark,
    );
    final deleteBg = Color.alphaBlend(
      cs.errorContainer.withValues(alpha: 0.74),
      stripBg,
    );
    final deleteFg = _habitReadableTintForeground(
      deleteBg,
      cs.error,
      isDark: isDark,
    );

    return ValueListenableBuilder<AppLocale>(
      valueListenable: I18n.localeListenable,
      builder: (context, locale, _) {
        return Container(
          margin: margin,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: stripBg,
            borderRadius: borderRadius,
          ),
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: _habitSwipeActionWidth,
            height: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: _habitSwipeHorizontalPadding,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _HabitSwipeButton(
                    key: const ValueKey('habit_swipe_edit_button'),
                    icon: Icons.edit_outlined,
                    label: HabitUiCopy.actionEdit(locale),
                    background: editBg,
                    foreground: editFg,
                    onTap: onEdit,
                  ),
                  if (showEndAction) ...[
                    const SizedBox(width: _habitSwipeButtonGap),
                    _HabitSwipeButton(
                      key: const ValueKey('habit_swipe_end_button'),
                      icon: Icons.event_busy_outlined,
                      label: HabitUiCopy.actionEnd(locale),
                      background: endBg,
                      foreground: endFg,
                      onTap: onEnd,
                    ),
                  ],
                  const SizedBox(width: _habitSwipeButtonGap),
                  _HabitSwipeButton(
                    key: const ValueKey('habit_swipe_delete_button'),
                    icon: Icons.delete_outline,
                    label: HabitUiCopy.actionDelete(locale),
                    background: deleteBg,
                    foreground: deleteFg,
                    onTap: onDelete,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HabitSwipeButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  const _HabitSwipeButton({
    super.key,
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final child = Semantics(
      button: true,
      label: label,
      child: Material(
        color: background,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: _habitSwipeButtonSize,
            child: Icon(icon, size: 18, color: foreground),
          ),
        ),
      ),
    );
    return Tooltip(message: label, child: child);
  }
}

class _HabitStreakBadge extends StatelessWidget {
  final Habit habit;
  final Color? surfaceBase;
  final TextStyle? textStyle;

  const _HabitStreakBadge({
    required this.habit,
    this.surfaceBase,
    this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const warmAmber = Color(0xFFD97706);
    final badgeBg = Color.alphaBlend(
      warmAmber.withValues(alpha: isDark ? 0.16 : 0.09),
      surfaceBase ?? cs.surface,
    );
    final readableFg = _habitReadableTintForeground(
      badgeBg,
      warmAmber,
      isDark: isDark,
    );
    final resolvedStyle =
        (textStyle ??
                (theme.textTheme.bodyMedium ??
                    DefaultTextStyle.of(context).style))
            .copyWith(
              color: readableFg,
              fontWeight: DesignTokens.fontWeightRegular,
              fontSize: textStyle?.fontSize ?? 12,
              height: 1.15,
            );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: badgeBg,
        borderRadius: BorderRadius.circular(999),
        border: appControlBorder(
          context,
          color: warmAmber.withValues(alpha: isDark ? 0.26 : 0.18),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.local_fire_department_rounded,
            size: 11,
            color: readableFg,
          ),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              '${habit.currentStreak} ${habit.streakUnitLabel}',
              softWrap: true,
              style: resolvedStyle,
            ),
          ),
        ],
      ),
    );
  }
}

class _HabitUndoButton extends StatelessWidget {
  final Color color;
  final Color? surfaceBase;
  final VoidCallback? onPressed;

  const _HabitUndoButton({
    super.key,
    required this.color,
    this.surfaceBase,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isEn = I18n.current == AppLocale.en;
    final undoBg = Color.alphaBlend(
      cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.20 : 0.30),
      surfaceBase ?? cs.surface,
    );
    final undoFg = _habitReadableTintForeground(undoBg, color, isDark: isDark);
    return IconButton(
      key: const ValueKey('habit-undo-inline-button'),
      onPressed: onPressed,
      tooltip: isEn ? 'Undo once' : '撤回一次',
      icon: const Icon(Icons.undo_rounded, size: 15),
      style: IconButton.styleFrom(
        backgroundColor: undoBg,
        foregroundColor: undoFg,
        minimumSize: const Size(34, 34),
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
        padding: EdgeInsets.zero,
        shape: const CircleBorder(),
      ),
    );
  }
}

class _HabitFeedbackBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color? surfaceBase;
  final TextStyle? textStyle;

  const _HabitFeedbackBadge({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    this.surfaceBase,
    this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final badgeBg = Color.alphaBlend(
      color.withValues(alpha: isDark ? 0.14 : 0.08),
      surfaceBase ?? cs.surface,
    );
    final readableFg = _habitReadableTintForeground(
      badgeBg,
      color,
      isDark: isDark,
    );
    final resolvedStyle =
        (textStyle ??
                (theme.textTheme.bodyMedium ??
                    DefaultTextStyle.of(context).style))
            .copyWith(
              color: readableFg,
              fontSize: textStyle?.fontSize ?? 12,
              fontWeight: DesignTokens.fontWeightRegular,
              height: 1.15,
            );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: badgeBg,
        borderRadius: BorderRadius.circular(999),
        border: appControlBorder(
          context,
          color: color.withValues(alpha: isDark ? 0.22 : 0.16),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 10, color: readableFg),
            const SizedBox(width: 3),
            Flexible(
              child: Text(label, softWrap: true, style: resolvedStyle),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _handleHabitMenuAction(
  BuildContext context,
  Habit habit,
  String value, [
  HabitActionOrigin? actionOrigin,
]) async {
  final origin = actionOrigin ?? HabitActionOrigin.capture(context);
  if (origin == null || !origin.isValid(context, checkCurrentRoute: true)) {
    return;
  }
  if (value == 'edit') {
    await showHabitEditor(context, habit, actionOrigin: origin);
    return;
  }
  if (value == 'end') {
    final confirmed = await confirmHabitEnd(context, habit, origin: origin);
    if (!confirmed ||
        !context.mounted ||
        !origin.isValid(context, checkCurrentRoute: true)) {
      return;
    }
    try {
      await origin.habitProvider.endHabit(habit.id);
      if (!context.mounted ||
          !origin.isValid(context, checkCurrentRoute: true)) {
        return;
      }
      showHabitSafeFeedback(
        context,
        (locale) => HabitUiCopy.endedFeedback(locale),
        origin: origin,
      );
    } on AccountPreferenceWriteCanceled {
      return;
    } catch (_) {
      if (!context.mounted ||
          !origin.isValid(context, checkCurrentRoute: true)) {
        return;
      }
      showHabitSafeFeedback(
        context,
        (locale) => HabitUiCopy.actionFailedWithRetry(locale),
        origin: origin,
      );
    }
    return;
  }
  if (value == 'delete') {
    final confirmed = await confirmHabitDelete(context, habit, origin: origin);
    if (!confirmed ||
        !context.mounted ||
        !origin.isValid(context, checkCurrentRoute: true)) {
      return;
    }
    try {
      await origin.habitProvider.deleteHabit(habit.id);
      if (!context.mounted ||
          !origin.isValid(context, checkCurrentRoute: true)) {
        return;
      }
      showHabitSafeFeedback(
        context,
        (locale) => HabitUiCopy.deletedFeedback(locale),
        origin: origin,
      );
    } on AccountPreferenceWriteCanceled {
      return;
    } catch (_) {
      if (!context.mounted ||
          !origin.isValid(context, checkCurrentRoute: true)) {
        return;
      }
      showHabitSafeFeedback(
        context,
        (locale) => HabitUiCopy.actionFailedWithRetry(locale),
        origin: origin,
      );
    }
  }
}

ReminderPlan _habitPopupDailyReminderPlan(List<TimeOfDay> times) {
  if (times.isEmpty) return const ReminderPlan.disabled();
  return ReminderPlan(
    enabled: true,
    rules: [
      for (final time in times)
        ReminderRule(
          type: ReminderRuleType.dailyTime,
          kind: ReminderKind.popup,
          hour: time.hour,
          minute: time.minute,
        ),
    ],
  );
}

DateTime? _nextHabitReminderTriggerForTimes(List<TimeOfDay> times) {
  DateTime? next;
  final now = DateTime.now();
  for (final time in times) {
    var target = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    if (!target.isAfter(now)) {
      final tomorrow = now.add(const Duration(days: 1));
      target = DateTime(
        tomorrow.year,
        tomorrow.month,
        tomorrow.day,
        time.hour,
        time.minute,
      );
    }
    if (next == null || target.isBefore(next)) next = target;
  }
  return next;
}

Color _habitButtonForeground(Color background) {
  final whiteContrast = _habitContrastRatio(background, Colors.white);
  if (whiteContrast >= 4.5) return Colors.white;
  return appReadableForeground(background, Colors.white);
}

Color _habitReadableTintForeground(
  Color background,
  Color accent, {
  required bool isDark,
}) {
  final effective = Color.alphaBlend(accent, background);
  if (_habitContrastRatio(background, effective) >= 4.8) return effective;
  final target = isDark ? Colors.white : const Color(0xFF111827);
  for (final t in const [0.15, 0.30, 0.45, 0.60, 0.75, 0.90]) {
    final candidate = Color.lerp(effective, target, t)!;
    if (_habitContrastRatio(background, candidate) >= 4.8) {
      return candidate;
    }
  }
  return appReadableForeground(background, target);
}

double _habitContrastRatio(Color a, Color b) {
  final aLum = a.computeLuminance();
  final bLum = b.computeLuminance();
  final lighter = aLum > bLum ? aLum : bLum;
  final darker = aLum > bLum ? bLum : aLum;
  return (lighter + 0.05) / (darker + 0.05);
}

IconData _habitDisplayIcon(Habit habit) {
  return habitDisplayIconFor(habit);
}

String _habitTemplateFrequencyLabel(HabitTemplate template) {
  if (!template.hasFlexRule) return template.localizedFrequencyLabel;
  final copy = HabitUiCopy(I18n.current);
  return switch (template.flexPeriod!) {
    HabitFlexPeriod.week => copy.weekGoal(template.flexTarget!),
    HabitFlexPeriod.month => copy.monthGoal(template.flexTarget!),
  };
}

String _habitReminderSyncIssueText(String issue, [AppLocale? locale]) {
  if (issue == 'reminder_scheduler_missing') {
    return HabitUiCopy.reminderSchedulerMissing(locale);
  }
  return issue;
}
