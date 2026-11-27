// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Duoyi';

  @override
  String get navToday => 'Today';

  @override
  String get navTodo => 'Tasks';

  @override
  String get navHabit => 'Habits';

  @override
  String get navCalendar => 'Calendar';

  @override
  String get navFocus => 'Focus';

  @override
  String get navWidget => 'Widgets';

  @override
  String get navMine => 'Me';

  @override
  String get actionConfirm => 'OK';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionSave => 'Save';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionEdit => 'Edit';

  @override
  String get actionAdd => 'Add';

  @override
  String get actionCreate => 'Create';

  @override
  String get actionGenerate => 'Generate';

  @override
  String get actionComplete => 'Done';

  @override
  String get actionOff => 'Off';

  @override
  String get actionMoveUp => 'Move up';

  @override
  String get actionMoveDown => 'Move down';

  @override
  String get actionSnooze => 'Snooze';

  @override
  String get actionRetry => 'Retry';

  @override
  String get actionBack => 'Back';

  @override
  String get actionClear => 'Clear';

  @override
  String get actionClose => 'Close';

  @override
  String get settingsLanguage => 'Display language';

  @override
  String get weekdayMon => 'Mon';

  @override
  String get weekdayTue => 'Tue';

  @override
  String get weekdayWed => 'Wed';

  @override
  String get weekdayThu => 'Thu';

  @override
  String get weekdayFri => 'Fri';

  @override
  String get weekdaySat => 'Sat';

  @override
  String get weekdaySun => 'Sun';

  @override
  String get weekdayUnknown => '?';

  @override
  String get calendarSolar => 'Gregorian';

  @override
  String get calendarLunar => 'Lunar';

  @override
  String get calendarChineseLunar => 'Chinese lunar';

  @override
  String get calendarChineseLunarCalendar => 'Chinese Lunar Calendar';

  @override
  String get calendarCorrespondingLunar => 'Corresponding Chinese lunar date';

  @override
  String get calendarCorrespondingSolar => 'Corresponding Gregorian date';

  @override
  String get calendarEventEvent => 'Event';

  @override
  String get calendarEventTodo => 'Task';

  @override
  String get calendarEventHabit => 'Habit';

  @override
  String get calendarEventPomodoro => 'Pomodoro';

  @override
  String get calendarEventAnniversary => 'Anniversary';

  @override
  String get calendarEventCourse => 'Course';

  @override
  String get calendarEventDiary => 'Diary';

  @override
  String get calendarEventCountdown => 'Countdown';

  @override
  String get calendarEventGoal => 'Goal';

  @override
  String get calendarEventTimeEntry => 'Time log';

  @override
  String get timeEntrySourceManual => 'Manual';

  @override
  String get timeEntrySourcePomodoro => 'Pomodoro';

  @override
  String get timeEntrySourceTodo => 'Task';

  @override
  String get timeEntrySourceHabit => 'Habit';

  @override
  String get timeEntrySourceGoal => 'Goal';

  @override
  String get timeEntryCategoryFocus => 'Focus';

  @override
  String get timeEntryCategoryTodo => 'Task';

  @override
  String get timeEntryCategoryHabit => 'Habit';

  @override
  String get timeEntryCategoryGoal => 'Goal';

  @override
  String get timeEntryCategoryStudy => 'Study';

  @override
  String get timeEntryCategoryWork => 'Work';

  @override
  String get timeEntryCategoryLife => 'Life';

  @override
  String get timeEntryCategoryOther => 'Other';

  @override
  String get settingsLanguageZh => 'Simplified Chinese';

  @override
  String get settingsLanguageEn => 'English';

  @override
  String get settingsLanguageDescription =>
      'Choose the interface language. Your tasks, notes, and other records keep their original text.';

  @override
  String get preferencesTitle => 'Personal settings';

  @override
  String get preferencesLocalTitle => 'Local personal settings';

  @override
  String get preferencesLocalSubtitle =>
      'Manage notifications, navigation, dates, interactions, and local behavior by feature';

  @override
  String get preferencesSectionDate => 'Date and calendar';

  @override
  String get preferencesSectionDateSubtitle =>
      'Affects Today cards, calendar, and date display';

  @override
  String get preferencesFirstDayTitle => 'First day of week';

  @override
  String get preferencesFirstDayCurrentMonday => 'Currently Monday';

  @override
  String get preferencesFirstDayCurrentSunday => 'Currently Sunday';

  @override
  String get preferencesDateFormatTitle => 'Date format';

  @override
  String get preferencesTimezoneTitle => 'App time zone';

  @override
  String get preferencesTimezoneFollowSystem => 'Follow phone';

  @override
  String get preferencesLunarTitle => 'Show lunar calendar';

  @override
  String get preferencesLunarSubtitle => 'Affects month view and Today cards';

  @override
  String get preferencesSectionDefaults => 'Default behavior';

  @override
  String get preferencesSectionDefaultsSubtitle =>
      'Startup tab, quick capture, and focus length';

  @override
  String get preferencesDefaultTabTitle => 'Default startup tab';

  @override
  String get preferencesQuickCaptureTitle => 'Show quick capture button';

  @override
  String get preferencesQuickCaptureSubtitle =>
      'Shortcut button on the Today page';

  @override
  String get preferencesNotificationQuickAddTitle => 'Notification quick add';

  @override
  String get preferencesNotificationQuickAddSubtitle =>
      'Android ongoing shortcut for tasks and focus';

  @override
  String get preferencesNotificationTodayProgressTitle =>
      'Today progress in notification bar';

  @override
  String get preferencesNotificationTodayProgressSubtitle =>
      'Keep today task progress in the notification bar and refresh it as tasks change';

  @override
  String get preferencesNotificationStatusBarTitle =>
      'Notification bar shortcuts';

  @override
  String get preferencesNotificationStatusBarUnsupported =>
      'Ongoing notification shortcuts and today progress are Android-only. This platform keeps regular reminders.';

  @override
  String get preferencesNotificationStatusBarEnabled =>
      'Notification bar entry enabled';

  @override
  String get preferencesNotificationStatusBarDisabled =>
      'Notification bar entry disabled';

  @override
  String get preferencesNotificationStatusBarSyncFailed =>
      'Notification bar sync failed, so the previous setting was restored. Check notification permission and channels.';

  @override
  String get preferencesShowCompletedTitle => 'Show completed tasks';

  @override
  String get preferencesShowCompletedSubtitle =>
      'Show completed tasks in default views; Completed and Include archived remain available when off';

  @override
  String get preferencesPomodoroLengthTitle => 'Default Pomodoro length';

  @override
  String get preferencesPomodoroLengthSubtitle =>
      'Used with “Default”; your current timer is preserved';

  @override
  String get preferencesSectionBottomNav => 'Bottom navigation';

  @override
  String get preferencesSectionBottomNavSubtitle =>
      'Show up to five bottom tabs; Me stays fixed, Widgets can be hidden';

  @override
  String get preferencesSectionInteraction => 'Interaction';

  @override
  String get preferencesSectionInteractionSubtitle =>
      'Haptics and completion behavior';

  @override
  String get preferencesHapticTitle => 'Haptic feedback';

  @override
  String get preferencesHapticSubtitle =>
      'Completion, switching, unlocking, and more';

  @override
  String get preferencesSectionAutoArchive => 'Task auto archive';

  @override
  String get preferencesSectionAutoArchiveSubtitle =>
      'Reduce clutter from completed tasks';

  @override
  String get preferencesAutoArchiveTitle => 'Hide after N completed days';

  @override
  String get preferencesAutoArchiveNever => 'Never archive';

  @override
  String get preferencesAutoArchiveAfterDays => 'days before auto hide';

  @override
  String get preferencesSectionDailyReminder => 'Daily reminders';

  @override
  String get preferencesSectionDailyReminderSubtitle =>
      'Up to three reminders with time, scope, repeat days, and holiday pause';

  @override
  String get preferencesNavFixed => 'Always visible';

  @override
  String get preferencesNavVisible => 'Visible';

  @override
  String get preferencesNavHidden => 'Hidden';

  @override
  String get preferencesNotifyPermissionDenied =>
      'System notification permission was not granted';

  @override
  String get preferencesNotifyExactAlarmGranted =>
      'Exact alarm permission is enabled';

  @override
  String get preferencesNotifyExactAlarmDenied =>
      'Exact alarm permission was not granted';

  @override
  String get preferencesNotifyFullScreenGranted =>
      'Full-screen alert permission is enabled';

  @override
  String get preferencesNotifyFullScreenDenied =>
      'Full-screen alert permission was not granted';

  @override
  String get preferencesNotifyTestPermissionDenied =>
      'Notification permission is disabled, so the test notification cannot be sent';

  @override
  String get preferencesNotifyTestFailed => 'Test notification failed: ';

  @override
  String get preferencesNotifyTestSent => 'Test notification sent';

  @override
  String get preferencesNotifyPendingCleared =>
      'All scheduled reminders were canceled';

  @override
  String get preferencesNotifyOpenSettingsFailed =>
      'Unable to open system settings';

  @override
  String get preferencesRingtoneSection => 'Built-in reminder sounds';

  @override
  String get preferencesReportReminderDailyTime =>
      'Daily review notification time';

  @override
  String get preferencesReportReminderWeeklyTime =>
      'Weekly report notification time';

  @override
  String get preferencesReportReminderMonthlyTime =>
      'Monthly report notification time';

  @override
  String get preferencesReportReminderYearlyTime =>
      'Annual report notification time';

  @override
  String get preferencesReportReminderTimeSubtitle =>
      'Updating will reschedule the next report notification';

  @override
  String get preferencesRingtoneSectionSubtitle =>
      'For HyperOS and other devices where default notifications are muted';

  @override
  String get preferencesRingtoneSectionSubtitleAndroid =>
      'Android uses the in-app ringtone service for devices where default notifications may be muted';

  @override
  String get preferencesRingtoneSectionSubtitleApple =>
      'iOS and macOS use system notification sounds and time-sensitive alerts, so Android-only ringtone choices are hidden';

  @override
  String get preferencesRingtoneSectionSubtitleDesktop =>
      'Desktop reminders use the system notification sound; volume is controlled by the OS';

  @override
  String get preferencesRingtoneSectionSubtitleUnsupported =>
      'Local ringing reminders are not supported on this platform';

  @override
  String get preferencesRingtoneSound => 'Reminder sound';

  @override
  String get preferencesRingtoneVolume => 'Ring volume';

  @override
  String get preferencesRingtoneCurrent => 'Current';

  @override
  String get preferencesRingtoneSystemSound => 'System notification sound';

  @override
  String get preferencesRingtoneSystemSoundSubtitleApple =>
      'Reminders request sound, banners, and time-sensitive priority; ringtone and volume are managed in system settings';

  @override
  String get preferencesRingtoneSystemSoundSubtitleDesktop =>
      'Reminders are delivered through the desktop notification system; ringtone and volume are managed in system settings';

  @override
  String get preferencesRingtoneUnsupported => 'Local ringing unavailable';

  @override
  String get preferencesRingtoneUnsupportedSubtitle =>
      'This platform does not provide local ringing reminders yet; use system or email reminders as a fallback';

  @override
  String get preferencesDailyReminderOne => 'Reminder 1';

  @override
  String get preferencesDailyReminderTwo => 'Reminder 2';

  @override
  String get preferencesDailyReminderThree => 'Reminder 3';

  @override
  String get preferencesDailyReminderDisabled => 'Off';

  @override
  String get preferencesDailyReminderTime => 'Reminder time';

  @override
  String get preferencesDailyReminderTimeSubtitle =>
      'Send a reminder with sound and vibration at the selected time';

  @override
  String get preferencesDailyReminderTimeSuffix => ' time';

  @override
  String get preferencesDailyReminder1Time => 'Reminder 1 time';

  @override
  String get preferencesDailyReminder2Time => 'Reminder 2 time';

  @override
  String get preferencesDailyReminder3Time => 'Reminder 3 time';

  @override
  String get preferencesDailyReminderTimePickerSubtitle =>
      'Set when this reminder fires';

  @override
  String get preferencesDailyReminderKindTitle => 'Reminder method';

  @override
  String get preferencesDailyReminderKindPushDescription =>
      'System notification reminder';

  @override
  String get preferencesDailyReminderKindPopupDescription =>
      'Show a pop-up while the app is foregrounded, with notification fallback in background';

  @override
  String get preferencesDailyReminderKindAlarmDescription =>
      'Use alarm-style reminder for important items';

  @override
  String get preferencesDailyReminderKindOffDescription =>
      'Do not register a system notification, pop-up, or alarm';

  @override
  String get preferencesDailyReminderRegisterFailed =>
      'Daily reminder registration failed';

  @override
  String get preferencesDailyReminderNotReady =>
      'System notifications are not ready, so the daily reminder was not enabled.';

  @override
  String get preferencesDailyReminderTodayTasks => 'Tasks: today';

  @override
  String get preferencesDailyReminderTodayTasksSubtitle =>
      'Include the number of unfinished tasks due today';

  @override
  String get preferencesDailyReminderTomorrowPlan => 'Tasks: tomorrow plan';

  @override
  String get preferencesDailyReminderTomorrowPlanSubtitle =>
      'Include the number of scheduled tasks for tomorrow';

  @override
  String get preferencesDailyReminderOverdueTasks => 'Tasks: overdue';

  @override
  String get preferencesDailyReminderOverdueTasksSubtitle =>
      'Include unfinished overdue tasks';

  @override
  String get preferencesDailyReminderPauseHolidays =>
      'Pause on public holidays';

  @override
  String get preferencesDailyReminderPauseHolidaysSubtitle =>
      'Skip built-in holidays and resume on the next reminder day';

  @override
  String get preferencesDailyReminderChipTodayTasks => 'Today tasks';

  @override
  String get preferencesDailyReminderChipTomorrowPlan => 'Tomorrow plan';

  @override
  String get preferencesDailyReminderChipOverdueTasks => 'Overdue';

  @override
  String get preferencesDailyReminderChipPauseHolidays => 'Holiday pause';

  @override
  String get preferencesDailyReminderScopeToday => 'Today';

  @override
  String get preferencesDailyReminderScopeOverdue => 'Overdue';

  @override
  String get preferencesDailyReminderScopeTomorrow => 'Tomorrow';

  @override
  String get preferencesDailyReminderScopeNone => 'No task scope';

  @override
  String get notificationChannelGeneralName => 'Duoyi reminders';

  @override
  String get notificationChannelGeneralDescription =>
      'Daily reminders use a gentle sound, vibration, and banners when available';

  @override
  String get notificationChannelAlarmName => 'Duoyi strong reminders';

  @override
  String get notificationChannelAlarmDescription =>
      'Important reminders use the built-in gentle ringtone and can be stopped from the notification';

  @override
  String get notificationChannelQuickAddName => 'Duoyi quick shortcuts';

  @override
  String get notificationChannelQuickAddDescription =>
      'Ongoing notification for quick task capture and focus start';

  @override
  String get notificationTickerReminder => 'Duoyi reminder';

  @override
  String get notificationTickerQuickAdd => 'Duoyi quick shortcut';

  @override
  String get notificationQuickAddTitle => 'Duoyi quick capture';

  @override
  String get notificationQuickAddBody =>
      'Pull down the notification shade to add a task or start focus';

  @override
  String get notificationQuickAddActionAddTodo => 'Add task';

  @override
  String get notificationQuickAddActionOpenInput => 'Open input';

  @override
  String get notificationQuickAddActionStartFocus => 'Start focus';

  @override
  String get notificationQuickAddInputLabel =>
      'Example: meeting tomorrow at 3 PM';

  @override
  String get notificationStatusBarTodayProgressTitle => 'Today progress';

  @override
  String get notificationStatusBarQuickHint =>
      'Pull down to quickly add a task';

  @override
  String get notificationStatusBarTodayRemainingPrefix => '';

  @override
  String get notificationStatusBarTodayRemainingSuffix => ' tasks left today';

  @override
  String get notificationStatusBarDailyCount => 'Daily ';

  @override
  String get notificationStatusBarTodoCount => 'Tasks ';

  @override
  String get notificationStatusBarGoalCount => 'Goals ';

  @override
  String get quickTodoTitle => 'Quick task';

  @override
  String get quickTodoHint =>
      'Describe it in one line, e.g. meeting tomorrow at 3 PM';

  @override
  String get quickTodoParsedPrefix => 'Detected: ';

  @override
  String get quickAiTitle => 'AI schedule capture';

  @override
  String get quickAiHint => 'Example: prepare Friday report';

  @override
  String get quickAiError => 'AI creation failed. Check AI settings.';

  @override
  String get quickNoteTitle => 'Quick note';

  @override
  String get quickNoteHint => 'Write something...';

  @override
  String get quickMenuAiSchedule => 'AI schedule';

  @override
  String get quickMenuSearch => 'Search';

  @override
  String get quickMenuDiary => 'Diary';

  @override
  String get quickMenuNote => 'Note';

  @override
  String get quickMenuTodo => 'Quick task';

  @override
  String get quickMenuTemplate => 'Templates';

  @override
  String get quickTemplateTitle => 'Quick templates';

  @override
  String get quickTemplateSubtitle =>
      'Apply saved defaults for common tasks or habits';

  @override
  String get quickTemplateSave => 'Save template';

  @override
  String get quickTemplateEmpty => 'No templates yet';

  @override
  String get quickTemplateKindTodo => 'Task';

  @override
  String get quickTemplateKindHabit => 'Habit';

  @override
  String get quickTemplateName => 'Template name';

  @override
  String get quickTemplatePrefix => 'Title prefix';

  @override
  String get quickTemplateTags => 'Tags, separated by commas or spaces';

  @override
  String get quickTemplateList => 'Default list';

  @override
  String get quickTemplatePriority => 'Default priority';

  @override
  String get quickTemplateReminder15 => 'Remind 15 minutes before due time';

  @override
  String get quickTemplateHabitCategory => 'Habit category';

  @override
  String get quickTemplateHabitTarget => 'Daily target';

  @override
  String get quickTemplateHabitUnit => 'Unit';

  @override
  String get quickTemplateHabitReminder => 'Default 21:00 reminder';

  @override
  String get quickTemplateSaved => 'Template saved';

  @override
  String get quickTemplateApplyHint => 'Enter this item';

  @override
  String get quickTemplateTodoDone => 'Task created from template';

  @override
  String get quickTemplateHabitDone => 'Habit created from template';

  @override
  String get searchHint => 'Search tasks, events, habits, notes, diaries...';

  @override
  String get searchEmpty => 'Enter keywords to search everything';

  @override
  String get searchNoResultsPrefix => 'No results for ';

  @override
  String get searchNoResultsSuffix => '';

  @override
  String get searchResultsTitle => 'Search results';

  @override
  String get searchResultsSummaryPrefix => '\"';

  @override
  String get searchResultsSummaryMiddle => '\" found ';

  @override
  String get searchResultsSummarySuffix => ' matches';

  @override
  String get searchClear => 'Clear search';

  @override
  String get searchKindTodo => 'Task';

  @override
  String get searchKindHabit => 'Habit';

  @override
  String get searchKindNote => 'Note';

  @override
  String get searchKindDiary => 'Diary';

  @override
  String get searchKindAnniversary => 'Anniversary';

  @override
  String get searchKindCountdown => 'Countdown';

  @override
  String get searchKindGoal => 'Goal';

  @override
  String get searchKindCourse => 'Course';

  @override
  String get searchKindEvent => 'Event';

  @override
  String get searchKindTimeEntry => 'Time log';

  @override
  String get authLoginTitle => 'Sign in';

  @override
  String get authRegisterTitle => 'Create account';

  @override
  String get authLogin => 'Sign in';

  @override
  String get authRegister => 'Register';

  @override
  String get authLoginSubtitlePassword =>
      'Sign in with username or email for cloud sync and announcements';

  @override
  String get authLoginSubtitleEmailCode => 'Sign in with a verified email code';

  @override
  String get authRegisterSubtitle =>
      'Create an account to enable sync across devices';

  @override
  String get authMaintenance => 'Service is under maintenance';

  @override
  String get authPasswordLogin => 'Password';

  @override
  String get authEmailCodeLogin => 'Email code';

  @override
  String get authUsername => 'Username';

  @override
  String get authAccount => 'Username or email';

  @override
  String get authVerifiedEmail => 'Verified email';

  @override
  String get authEmail => 'Email';

  @override
  String get authEmailOptional => 'Email (optional)';

  @override
  String get authEmailRequiredHelper =>
      'This site requires email verification to register';

  @override
  String get authEmailCode => 'Email code';

  @override
  String get authEmailCodeOptional => 'Email code (optional)';

  @override
  String get authEmailCodeSent => 'Verification code sent. Check your email.';

  @override
  String get authEmailCodeSentCheckEmail =>
      'Verification code sent. Check your email.';

  @override
  String get authEmailCodeCodePrefix => 'Code: ';

  @override
  String get authDisplayNameOptional => 'Nickname (optional)';

  @override
  String get authForgotPassword => 'Forgot password?';

  @override
  String get authPassword => 'Password';

  @override
  String get authConfirmPassword => 'Confirm password';

  @override
  String get authNewPassword => 'New password';

  @override
  String get authInviteCode => 'Invite code';

  @override
  String get authSend => 'Send';

  @override
  String get authRegistrationClosed => 'Registration is currently closed';

  @override
  String get authSwitchToLogin => 'Already have an account? Sign in';

  @override
  String get authSwitchToRegister => 'No account? Register';

  @override
  String get authPasswordResetTitle => 'Reset password';

  @override
  String get authPasswordResetEmailSent =>
      'Password reset email sent. Check your mailbox.';

  @override
  String get authPasswordResetDone =>
      'Password reset. Sign in with your new password.';

  @override
  String get authPasswordResetConfirm => 'Reset password';

  @override
  String get authPasswordResetSendEmail => 'Send email';

  @override
  String get authResetAccount => 'Username or bound email';

  @override
  String get authResetAccountHelper =>
      'The code will be sent to the email bound to this account';

  @override
  String get authErrorEmailRequired => 'Enter your email first';

  @override
  String get authErrorEmailInvalid => 'Email format is invalid';

  @override
  String get authErrorUsernameRequired => 'Enter a username';

  @override
  String get authErrorAccountRequired => 'Enter username or email';

  @override
  String get authErrorUsernameLength => 'Username must be 3-64 characters';

  @override
  String get authErrorUsernameNoSpace => 'Username cannot contain whitespace';

  @override
  String get authErrorEmailCodeRequired =>
      'Request and enter the email code first';

  @override
  String get authErrorPasswordShort => 'Password must be at least 6 characters';

  @override
  String get authErrorPasswordMismatch => 'The two passwords do not match';

  @override
  String get authErrorInviteRequired => 'Enter an invite code';

  @override
  String get authErrorVerifiedEmailRequired => 'Enter a verified email';

  @override
  String get authErrorEmailCodeInputRequired => 'Enter the email code';

  @override
  String get authErrorPasswordRequired => 'Enter your password';

  @override
  String get authErrorInvalidCredentials =>
      'Incorrect account or password. Please try again.';

  @override
  String get authErrorResetAccountRequired => 'Enter username or bound email';

  @override
  String get authErrorMailCodeRequired => 'Enter the email code';

  @override
  String get authErrorNewPasswordShort =>
      'New password must be at least 6 characters';

  @override
  String get authErrorNewPasswordMismatch =>
      'The two new passwords do not match';

  @override
  String get profileTitle => 'Profile';

  @override
  String get profileNickname => 'Nickname';

  @override
  String get profileDisplayName => 'Display name';

  @override
  String get profileDisplayNameEmpty => 'No nickname set';

  @override
  String get profileLocalNickname => 'Local nickname';

  @override
  String get profileDefaultUser => 'User';

  @override
  String get profileLocal => 'Local profile';

  @override
  String get profileLocalUpdated => 'Local profile updated';

  @override
  String get profileLoginAccount => 'Sign in';

  @override
  String get profileEmailVerified => 'Verified';

  @override
  String get profileEmailUnverified => 'Unverified';

  @override
  String get profileEmailUnverifiedOrPending => 'Unverified or pending';

  @override
  String get profileEmailUnbound => 'No email bound';

  @override
  String get profileEmailBinding => 'Email binding';

  @override
  String get profileEmailLocalDisplay =>
      'Email (local display only, not for sign-in or recovery)';

  @override
  String get profileEmailCodeHelper =>
      'Required when changing or verifying email';

  @override
  String get profileAvatarUrlOrText => 'Avatar URL or text';

  @override
  String get profileAvatarUrlFileOrText => 'Avatar URL, local file, or text';

  @override
  String get profileAvatarHelper =>
      'Choose an image or use text as avatar initials';

  @override
  String get profileAvatarUpload => 'Upload';

  @override
  String get profileAvatarChoose => 'Choose';

  @override
  String get profileAvatarEmpty => 'Avatar file cannot be empty';

  @override
  String get profileAvatarTooLarge => 'Avatar must be no larger than 3 MB';

  @override
  String get profileAvatarUploaded => 'Avatar uploaded';

  @override
  String get profileAvatarSaved => 'Avatar saved';

  @override
  String get profileAvatarSelected => 'Avatar selected. Save to apply it.';

  @override
  String get profileCoins => 'Coins';

  @override
  String get profileAccountId => 'Account';

  @override
  String get profileUsernameLocked =>
      'Username is the account identifier and cannot be changed here';

  @override
  String get profileAccountSecurity => 'Account security';

  @override
  String get profileAccountSecuritySubtitle =>
      'Password and sensitive account actions live here';

  @override
  String get profileBio => 'Bio';

  @override
  String get profileUpdated => 'Profile updated';

  @override
  String get profileSaved => 'Saved';

  @override
  String get profileSaveFailed => 'Unable to save';

  @override
  String get profileChangePassword => 'Change login password';

  @override
  String get profileChangePasswordSubtitle => 'Current password is required';

  @override
  String get profileCurrentPassword => 'Current password';

  @override
  String get profileConfirmNewPassword => 'Confirm new password';

  @override
  String get profilePasswordUpdated => 'Login password updated';

  @override
  String get profileErrorNicknameRequired => 'Enter a nickname';

  @override
  String get habitDetailTitle => 'Habit details';

  @override
  String get habitDetailNotFound => 'This habit no longer exists';

  @override
  String get habitEditTitle => 'Edit habit';

  @override
  String get habitSaved => 'Saved';

  @override
  String get habitFieldName => 'Habit name';

  @override
  String get habitFieldGroup => 'Group';

  @override
  String get habitFieldGroupEmptyHint => 'Leave empty to keep it ungrouped';

  @override
  String get habitFieldDailyTargetCount => 'Daily target';

  @override
  String get habitFieldUnit => 'Unit';

  @override
  String get habitUnitTimes => 'times';

  @override
  String get habitUnitWeek => 'weeks';

  @override
  String get habitUnitMonth => 'months';

  @override
  String get habitKind => 'Habit type';

  @override
  String get habitKindPositive => '✅ Build habit';

  @override
  String get habitKindNegative => '🚫 Avoid habit';

  @override
  String get habitColor => 'Color';

  @override
  String get habitReminder => 'Reminder';

  @override
  String get habitErrorNameRequired => 'Enter a habit name';

  @override
  String get habitErrorDailyTarget => 'Daily target must be at least 1';

  @override
  String get habitErrorFlexTarget => 'Period target must be at least 1';

  @override
  String get habitErrorDateRange => 'End date cannot be before start date';

  @override
  String get habitErrorNotificationPermission =>
      'Notification permission is not granted, so habit reminders will not ring or pop up';

  @override
  String get habitErrorReminderRegisterFailed =>
      'Habit reminder registration failed';

  @override
  String get habitFlexRule => 'Flexible check-in rule';

  @override
  String get habitFlexWeekly => 'Weekly target';

  @override
  String get habitFlexMonthly => 'Monthly target';

  @override
  String get habitFlexPeriodTarget => 'Target count';

  @override
  String get habitFlexPeriodTargetHint => 'For example, weekly target 5';

  @override
  String get habitFlexDailyNote => 'Off uses the daily target for streaks';

  @override
  String get habitFlexNegativeNote =>
      'Avoid habits are counted by days without records';

  @override
  String get habitFlexWeeklyGoalPrefix => 'Weekly target: ';

  @override
  String get habitFlexMonthlyGoalPrefix => 'Monthly target: ';

  @override
  String get habitFlexThisWeek => 'This week';

  @override
  String get habitFlexThisMonth => 'This month';

  @override
  String get habitDailyPrefix => 'Daily';

  @override
  String get habitRecordedPrefix => 'Recorded ';

  @override
  String get habitStatCurrentStreak => 'Current streak';

  @override
  String get habitStatBestStreak => 'Best streak';

  @override
  String get habitStatToday => 'Today';

  @override
  String get habitHeatmapTitle => 'Check-in heatmap';

  @override
  String get habitRecordsTitle => 'Recent records / make-up';

  @override
  String get habitRecordsInactive => 'Outside active period';

  @override
  String get habitRecordsUndoOnce => 'Undo one';

  @override
  String get habitRecordsRecordOnce => 'Record once';

  @override
  String get habitRecordsMakeUpOnce => 'Make up once';

  @override
  String get habitTrendTitle => 'Habit trend';

  @override
  String get habitTrendCompleted => 'Completed';

  @override
  String get habitTrendDailyAverage => 'Daily avg';

  @override
  String get habitTrendLongestStreak => 'Longest streak';

  @override
  String get habitTrendVsPrevious => 'Vs previous';

  @override
  String get habitTrendBucketDetails => 'Period details';

  @override
  String get habitTrendOneYear => '1 year';

  @override
  String get habitDateRangeTitle => 'Habit period';

  @override
  String get habitDateRangeStart => 'Start date';

  @override
  String get habitDateRangeEnd => 'End date';

  @override
  String get habitDateRangeStartEmpty => 'Start now';

  @override
  String get habitDateRangeEndEmpty => 'No end date';

  @override
  String get habitDateRangePickStart => 'Select start date';

  @override
  String get habitDateRangePickEnd => 'Select end date';

  @override
  String get habitDateRangeLongTerm => 'Long-term';

  @override
  String get habitDateRangeFromSuffix => 'from';

  @override
  String get habitDateRangeUntilSuffix => 'until';

  @override
  String get noteTitle => 'Notes';

  @override
  String get noteEmptyMessage => 'Capture thoughts and ideas anytime';

  @override
  String get noteEmptyAction => 'Write note';

  @override
  String get noteEditTitle => 'Edit note';

  @override
  String get notePreview => 'Preview';

  @override
  String get noteEdit => 'Edit';

  @override
  String get noteSearchHint => 'Search title, body, or attachments';

  @override
  String get noteSearchClear => 'Clear search';

  @override
  String get noteSearchEmpty => 'No matching notes';

  @override
  String get noteActive => 'All';

  @override
  String get noteArchived => 'Archived';

  @override
  String get noteArchivedEmpty => 'No archived notes';

  @override
  String get noteMore => 'More actions';

  @override
  String get notePin => 'Pin';

  @override
  String get noteUnpin => 'Unpin';

  @override
  String get noteArchive => 'Archive';

  @override
  String get noteRestore => 'Restore';

  @override
  String get noteActionFailed => 'Action failed. Nothing changed. Try again.';

  @override
  String get noteLinkPlaceholder => 'Link text';

  @override
  String get noteAttachmentPickFile => 'Choose from system files';

  @override
  String get noteAttachmentPickFileSubtitle =>
      'Images, PDFs, and documents are saved as attachments';

  @override
  String get noteAttachmentAddLink => 'Add link or local path';

  @override
  String get noteAttachmentAddLinkSubtitle =>
      'For web images, references, and known file paths';

  @override
  String get noteAttachmentFileNotSelected =>
      'No file selected. Switched to manual entry.';

  @override
  String get noteAttachmentDialogTitle => 'Add attachment';

  @override
  String get noteAttachmentName => 'Name';

  @override
  String get noteAttachmentUri => 'Link or local path';

  @override
  String get noteAttachmentUriHint => 'https://... or /storage/...';

  @override
  String get noteAttachmentType => 'Type (optional)';

  @override
  String get noteAttachmentTypeHint => 'Example: image/png, application/pdf';

  @override
  String get noteAttachmentDefaultName => 'Attachment';

  @override
  String get noteEditorHint =>
      'Write something. Markdown, checklists, and attachments are supported...';

  @override
  String get noteToolbarHeading => 'Heading';

  @override
  String get noteToolbarBold => 'Bold';

  @override
  String get noteToolbarItalic => 'Italic';

  @override
  String get noteToolbarQuote => 'Quote';

  @override
  String get noteToolbarBullet => 'Bulleted list';

  @override
  String get noteToolbarChecklist => 'Checklist';

  @override
  String get noteToolbarCode => 'Inline code';

  @override
  String get noteToolbarLink => 'Link';

  @override
  String get noteToolbarAttachment => 'Attachment';

  @override
  String get notePreviewEmpty => 'Blank note';

  @override
  String get feedbackCategoryFeature => 'Feature request';

  @override
  String get feedbackCategoryBug => 'Bug report';

  @override
  String get feedbackCategoryWish => 'Wish list';

  @override
  String get feedbackCategoryOther => 'Other';

  @override
  String get feedbackHelpFeature =>
      'Describe the feature you want to add or improve';

  @override
  String get feedbackHelpBug =>
      'Describe reproduction steps, current behavior, and expected behavior';

  @override
  String get feedbackHelpWish =>
      'Describe the scenario or capability you want added';

  @override
  String get feedbackHelpOther => 'Add anything else you want the team to know';

  @override
  String get feedbackStatusResolved => 'Resolved';

  @override
  String get feedbackStatusClosed => 'Closed';

  @override
  String get feedbackStatusInProgress => 'In progress';

  @override
  String get feedbackStatusOpen => 'Open';

  @override
  String get feedbackLoginRecordsRequired => 'Sign in to view feedback history';

  @override
  String get feedbackLoginSubmitRequired =>
      'Sign in before submitting feedback';

  @override
  String get feedbackLoginSubtitle =>
      'Sign in to submit feedback and view handling history';

  @override
  String get feedbackLoginSectionSubtitle =>
      'You are not signed in, so feedback cannot be submitted or reviewed';

  @override
  String get feedbackContentEmpty => 'Feedback content cannot be empty';

  @override
  String get feedbackSubmitted => 'Feedback submitted. Thank you!';

  @override
  String get feedbackSubmitPrefix => 'Submit ';

  @override
  String get feedbackSubmitLoginPrefix => 'Sign in to submit ';

  @override
  String get feedbackCategoryLabel => 'Category';

  @override
  String get feedbackContentLabelPrefix => 'Describe your ';

  @override
  String get feedbackSubmitButton => 'Submit feedback';

  @override
  String get feedbackSubmitting => 'Submitting';

  @override
  String get feedbackMineTitle => 'My feedback';

  @override
  String get feedbackLoading => 'Loading';

  @override
  String get feedbackRecent => 'Recent submissions';

  @override
  String get feedbackEmpty => 'No feedback yet';

  @override
  String get feedbackRefresh => 'Refresh';

  @override
  String get feedbackAdminReply => 'Admin reply';

  @override
  String get announcementTitle => 'Announcements';

  @override
  String get announcementCenter => 'Announcement Center';

  @override
  String get announcementSubtitle =>
      'System notices, maintenance updates, and release notes appear here first';

  @override
  String get announcementLatest => 'Latest announcements';

  @override
  String get announcementPullToRefresh => 'Pull down to refresh';

  @override
  String get announcementEmpty => 'No announcements';

  @override
  String get announcementRefresh => 'Refresh';

  @override
  String get announcementLoadFailedPrefix => 'Announcements failed to load: ';

  @override
  String get announcementLevelInfo => 'Announcement';

  @override
  String get announcementLevelWarning => 'Notice';

  @override
  String get announcementLevelCritical => 'Important';

  @override
  String get themeTitle => 'Theme style';

  @override
  String get themeSectionStyles => 'Available styles';

  @override
  String get themeSectionStylesSubtitle => 'Changes apply to the whole app';

  @override
  String get themeStyleDefaultName => 'Duoyi';

  @override
  String get themeStyleDefaultDescription => 'Clean original · crisp blue base';

  @override
  String get themeStyleRe0Name => 'Re:Zero';

  @override
  String get themeStyleRe0Description =>
      'Silver-haired witch · Lugunica sanctuary';

  @override
  String get themeStyleGenshinName => 'Genshin Impact';

  @override
  String get themeStyleGenshinDescription => 'Elemental scroll · Teyvat easel';

  @override
  String get themeStyleStarRailName => 'Honkai: Star Rail';

  @override
  String get themeStyleStarRailDescription =>
      'Astral Express · trailblazing journey';

  @override
  String get themeStyleWutheringName => 'Wuthering Waves';

  @override
  String get themeStyleWutheringDescription =>
      'Resonance terminal · tidal spectrum';

  @override
  String get themeStyleZzzName => 'Zenless Zone Zero';

  @override
  String get themeStyleZzzDescription => 'Commission footage · New Eridu';

  @override
  String get themeStyleYanyunName => 'Where Winds Meet';

  @override
  String get themeStyleYanyunDescription => 'Jianghu sketchbook · ink trails';

  @override
  String get themeStyleBotwName => 'Sheikah Slate';

  @override
  String get themeStyleBotwDescription => 'Sheikah Slate · materialized';

  @override
  String get themeStyleLiquidGlassName => 'Liquid Glass';

  @override
  String get themeStyleLiquidGlassDescription =>
      'iOS glassmorphism · translucent white and highlights';

  @override
  String get goalTitle => 'Goals';

  @override
  String get goalRecommendedTemplates => 'Recommended templates';

  @override
  String get goalEmpty => 'Set a goal and let time compound for you';

  @override
  String get goalCreate => 'Create goal';

  @override
  String get goalNew => 'New goal';

  @override
  String get goalStatusActive => 'Active';

  @override
  String get goalStatusPaused => 'Paused';

  @override
  String get goalStatusAchieved => 'Achieved';

  @override
  String get goalStatusAbandoned => 'Abandoned';

  @override
  String get goalMilestonePrefix => 'Milestones ';

  @override
  String get goalDaysRemainingPrefix => '';

  @override
  String get goalDaysRemainingSuffix => ' days left';

  @override
  String get goalOverduePrefix => '';

  @override
  String get goalOverdueSuffix => ' days overdue';

  @override
  String get exportTitle => 'Export as calendar (.ics)';

  @override
  String get exportHeroTitle => 'Calendar export';

  @override
  String get exportHeroSubtitle =>
      'Generate an iCalendar file for system calendars, Google Calendar, or Outlook.';

  @override
  String get exportRangeTitle => 'Export range';

  @override
  String get exportRangeSubtitle => 'Choose what to include';

  @override
  String get exportIncludeAnniversaries =>
      'Include anniversaries and birthdays';

  @override
  String get exportIncludeAnniversariesSubtitle => 'YEARLY recurring events';

  @override
  String get exportIncludeCalendar => 'Include full schedule';

  @override
  String get exportIncludeCalendarSubtitle =>
      'Tasks, habits, courses, diary, and goals';

  @override
  String get exportPushCaldav => 'Push to CalDAV';

  @override
  String get exportGenerateIcs => 'Generate .ics';

  @override
  String get exportContentTitle => 'Export content';

  @override
  String get exportCopy => 'Copy';

  @override
  String get exportCopyDone => '.ics content copied';

  @override
  String get exportCaldavSuccessPrefix => 'Pushed ';

  @override
  String get exportCaldavSuccessSuffix => ' calendar events to CalDAV';

  @override
  String get exportCaldavConflictPrefix => 'Pushed ';

  @override
  String get exportCaldavConflictMiddle => ', skipped ';

  @override
  String get exportCaldavConflictSuffix => ' remote modified events';

  @override
  String get exportCaldavFailedPrefix => 'CalDAV push failed: ';

  @override
  String get appLockTitle => 'App lock';

  @override
  String get appLockHeroTitle => 'Local PIN lock';

  @override
  String get appLockHeroSubtitle =>
      'Protect local data and require verification when returning or restarting';

  @override
  String get appLockSectionStatus => 'Lock status';

  @override
  String get appLockSectionStatusSubtitle =>
      'Require a PIN at startup or when returning to the foreground';

  @override
  String get appLockEnable => 'Enable app lock';

  @override
  String get appLockEnabled => 'Enabled';

  @override
  String get appLockDisabledSubtitle =>
      'No PIN will be required while disabled';

  @override
  String get appLockChangePin => 'Change PIN';

  @override
  String get appLockChangePinSubtitle => 'Set a new 4-8 digit PIN';

  @override
  String get appLockAutoLock => 'Auto lock';

  @override
  String get appLockAutoLockImmediate => 'Immediately';

  @override
  String get appLockAutoLockEveryForeground => 'Lock whenever the app returns';

  @override
  String get appLockAutoLockAfterPrefix => 'Lock after ';

  @override
  String get appLockAutoLockAfterSuffix => ' min in background';

  @override
  String get appLockAutoLockMinuteLabel => ' min';

  @override
  String get appLockAutoLockOneHour => '1 hour';

  @override
  String get appLockAutoLockFourHours => '4 hours';

  @override
  String get appLockLockNow => 'Lock now';

  @override
  String get appLockLockNowSubtitle => 'Return to PIN entry immediately';

  @override
  String get appLockTip =>
      'Tip: App lock only protects this device. Cloud data is not affected. If you forget the PIN, clearing app data is the only recovery path.';

  @override
  String get appLockDialogSetPin => 'Set PIN (4-8 digits)';

  @override
  String get appLockDialogConfirmPin => 'Enter it again to confirm';

  @override
  String get appLockDialogDisablePin => 'Enter current PIN to disable';

  @override
  String get appLockPinHint => '4-8 digits';

  @override
  String get appLockPinMismatch => 'The two PIN entries do not match';

  @override
  String get appLockPinInvalid => 'A 4-8 digit PIN is required';

  @override
  String get appLockPinWrong => 'Incorrect PIN';

  @override
  String get appLockEnabledMessage => 'App lock enabled';

  @override
  String get appLockDisabledMessage => 'App lock disabled';

  @override
  String get aiHistoryTitle => 'AI weekly review history';

  @override
  String get aiHistoryClearTooltip => 'Clear history';

  @override
  String get aiHistoryClearTitle => 'Clear all reviews?';

  @override
  String get aiHistoryClearContent =>
      'Locally saved AI reviews will be deleted and cannot be recovered';

  @override
  String get aiHistoryClearAction => 'Clear';

  @override
  String get aiHistoryEmpty =>
      'No AI reviews yet\nGenerate one from the Me page';

  @override
  String get aiHistoryCopy => 'Copy';

  @override
  String get aiHistoryCopyDone => 'Copied';

  @override
  String get aiHistoryDelete => 'Delete';

  @override
  String get syncConflictTitle => 'Sync conflict log';

  @override
  String get syncConflictEmpty => 'No sync conflicts yet';

  @override
  String get syncConflictKeepRemote => 'Kept cloud version';

  @override
  String get syncConflictKeepLocal => 'Kept local version';

  @override
  String get syncConflictType => 'Type';

  @override
  String get syncConflictItem => 'Item';

  @override
  String get syncConflictWorkspace => 'Space';

  @override
  String get syncConflictLocal => 'Local';

  @override
  String get syncConflictRemote => 'Cloud';

  @override
  String get todayAlmanacTitle => 'Almanac';

  @override
  String get todayUnitItem => 'items';

  @override
  String get todayUnitTimes => 'times';

  @override
  String get todayUnitCourseSection => 'classes';

  @override
  String get todayUnitPoint => 'pts';

  @override
  String get todayDiary => 'Diary';

  @override
  String get todayDiaryWritten => 'Done';

  @override
  String get todayDiaryUnwritten => 'Not yet';

  @override
  String get todaySuggestions => 'Today suggestions';

  @override
  String get todaySuggestionsSubtitle =>
      'Recommended by due time, priority, and Eisenhower quadrant';

  @override
  String get todayAddedPrefix => 'Added to today: ';

  @override
  String get todayAddToToday => 'Add to today';

  @override
  String get todayTodos => 'Today tasks';

  @override
  String get todayCompleted => 'Completed';

  @override
  String get todayCourses => 'Today classes';

  @override
  String get todayCoursePeriodPrefix => 'Periods ';

  @override
  String get todayCoursePeriodSuffix => '';

  @override
  String get todayUpcomingAnniversaries => 'Upcoming anniversaries';

  @override
  String get todayAnniversaryToday => 'Today';

  @override
  String get todayAnniversaryDaysPrefix => 'In ';

  @override
  String get todayActiveGoals => 'Active goals';

  @override
  String get todayGoalCreateSubtitle =>
      'Create directly from Today without opening goal management';

  @override
  String get todayView => 'View';

  @override
  String get todayProductivityScore => 'Score';

  @override
  String get todayProductivityWeekly => 'This week';

  @override
  String get todayProductivityFlat => 'Flat';

  @override
  String get todayProductivitySubtitle =>
      'Compared with the same days last week · open statistics';

  @override
  String get todayProductivityCompletionRate => 'Completion';

  @override
  String get diaryTitle => 'Diary';

  @override
  String get diaryWrite => 'Write diary';

  @override
  String get diaryEmptyMessage => 'Start recording your mood each day';

  @override
  String get diaryStatsTooltip => 'Mood stats';

  @override
  String get diarySummaryTitle => 'Writing overview';

  @override
  String get diarySummarySubtitle => 'Total, this month, and current streak';

  @override
  String get diarySummaryTotal => 'Total';

  @override
  String get diarySummaryThisMonth => 'This month';

  @override
  String get diarySummaryStreak => 'Streak';

  @override
  String get diaryRecentTitle => 'Recent diary';

  @override
  String get diaryRecentRecordsSuffix => ' entries';

  @override
  String get diaryRecentRecordsSuffixSingular => ' entry';

  @override
  String get diaryEntryCountSuffix => ' entries';

  @override
  String get diaryEntryCountSuffixSingular => ' entry';

  @override
  String get diaryStreakDaySingular => 'day';

  @override
  String get diaryMoodStatsTitle => 'Mood distribution, last 30 days';

  @override
  String get diaryNoData => 'No data yet';

  @override
  String get diaryAiInsights => 'AI diary insights';

  @override
  String get diaryAiDeepReviewTooltip => 'AI deep review';

  @override
  String get diaryAiDeepReviewTitle => 'AI diary deep review';

  @override
  String get diaryAiDisabled => 'AI is not enabled. Contact the administrator.';

  @override
  String get diaryAiReviewFailedPrefix => 'AI diary review failed: ';

  @override
  String get diaryEditorDateTitle => 'Diary date';

  @override
  String get diaryEditorMoodPrompt => 'How do you feel today?';

  @override
  String get diaryEditorWeather => 'Weather';

  @override
  String get diaryEditorTagHint => 'Add tag (e.g. study, travel)';

  @override
  String get diaryEditorContentHint => 'Write today\'s story...';

  @override
  String get diaryMoodAwesome => 'Great';

  @override
  String get diaryMoodGood => 'Good';

  @override
  String get diaryMoodOkay => 'Calm';

  @override
  String get diaryMoodBad => 'Low';

  @override
  String get diaryMoodTerrible => 'Terrible';

  @override
  String get diaryWeatherSunny => 'Sunny';

  @override
  String get diaryWeatherCloudy => 'Cloudy';

  @override
  String get diaryWeatherOvercast => 'Overcast';

  @override
  String get diaryWeatherRain => 'Rain';

  @override
  String get diaryWeatherSnow => 'Snow';

  @override
  String get diaryWeatherWind => 'Wind';

  @override
  String get diaryWeatherFog => 'Fog';

  @override
  String get diaryWeatherThunder => 'Thunder';

  @override
  String get countdownTitle => 'Countdown';

  @override
  String get countdownEmpty => 'No countdowns yet';

  @override
  String get countdownNearestEmpty => 'No upcoming events';

  @override
  String get countdownNearestPrefix => 'Next: ';

  @override
  String get countdownNearestDaysPrefix => 'in ';

  @override
  String get countdownSummaryTotal => 'Total';

  @override
  String get countdownSummaryWithin7Days => 'Within 7 days';

  @override
  String get countdownListTitle => 'All countdowns';

  @override
  String get countdownListSubtitle => 'Sorted by priority and remaining days';

  @override
  String get countdownCategoryDefault => 'Default';

  @override
  String get countdownEditorEditTitle => 'Edit countdown';

  @override
  String get countdownEditorSubtitle =>
      'Category, target date, and reminders sync to calendar';

  @override
  String get countdownFieldTitle => 'Event name';

  @override
  String get countdownFieldCategory => 'Category';

  @override
  String get countdownFieldTargetDate => 'Target date';

  @override
  String get countdownFieldDueReminder => 'Due reminder';

  @override
  String get countdownFieldRemindDays => 'Days before';

  @override
  String get countdownFieldRemindTime => 'Reminder time';

  @override
  String get countdownReminderClosed => 'Off';

  @override
  String get countdownReminderBeforePrefix => '';

  @override
  String get countdownReminderBeforeSuffix => ' days before';

  @override
  String get countdownValidationTitleRequired => 'Enter a countdown name first';

  @override
  String get countdownSaved => 'Countdown saved';

  @override
  String get countdownSaveFailedPrefix => 'Failed to save countdown: ';

  @override
  String get countdownReminderRegisterFailed =>
      'Countdown reminder registration failed';

  @override
  String get countdownReminderNotRegistered =>
      'Countdown saved, but the reminder was not registered. Check notification permission and reminder time.';

  @override
  String get countdownReminderNotRegisteredPrefix =>
      'Countdown saved, but the reminder was not registered: ';

  @override
  String get countdownReminderPopupFallbackFailed =>
      'Countdown reminder registration failed: pop-up notification fallback unavailable';

  @override
  String get countdownReminderPopupPermissionDenied =>
      'Countdown saved, but the pop-up reminder was not registered: notification permission is off.';

  @override
  String get countdownReminderPopupNotRegisteredPrefix =>
      'Countdown saved, but the pop-up reminder was not registered: ';

  @override
  String get countdownReminderPopupWarning =>
      'Countdown saved. Pop-ups show only while the app is running; system notification is used as background or lock-screen fallback.';

  @override
  String get countdownReminderAlarmPermissionDenied =>
      'Countdown saved, but the alarm reminder was not registered: enable notification permission and save again.';

  @override
  String get countdownReminderAlarmChannelMissing =>
      'Alarm channel is not ready';

  @override
  String get countdownReminderExactAlarmMissing =>
      'Exact alarm permission is off, so the reminder may be delayed';

  @override
  String get countdownReminderFullscreenMissing =>
      'Full-screen reminder permission is off, so lock-screen pop-up may not work';

  @override
  String get countdownReminderSavedWithWarningsPrefix => 'Countdown saved, ';

  @override
  String get countdownReminderEmailWarning =>
      'Countdown saved. Email reminder will be sent by the server when online.';

  @override
  String get countdownReminderExceptionPrefix =>
      'Countdown saved, but the reminder was not registered: ';

  @override
  String get countdownReminderTimePast =>
      'Countdown saved, but the reminder time has passed. Choose another reminder time.';

  @override
  String get countdownStatusPinned => 'Pinned';

  @override
  String get countdownStatusExpired => 'Expired';

  @override
  String get countdownStatusSoon => 'Soon';

  @override
  String get countdownStatusRunning => 'Counting down';

  @override
  String get countdownTargetPrefix => 'Target: ';

  @override
  String get countdownDaysElapsed => 'Elapsed';

  @override
  String get countdownDaysRemaining => 'Left';

  @override
  String get anniversaryTitle => 'Anniversary';

  @override
  String get anniversaryBirthday => 'Birthday';

  @override
  String get anniversaryCountdownShort => 'Countdown';

  @override
  String get anniversaryCustom => 'Custom';

  @override
  String get anniversaryTabAll => 'All';

  @override
  String get anniversaryUpcoming30Days => 'Next 30 days';

  @override
  String get anniversaryEmpty => 'No anniversaries yet';

  @override
  String get anniversaryBirthdayEmpty => 'No birthdays yet';

  @override
  String get anniversaryUpcomingEmpty => 'No events in the next 30 days';

  @override
  String get anniversarySummaryWithin30Days => 'Within 30 days';

  @override
  String get anniversaryListSuffix => 'list';

  @override
  String get anniversaryListSubtitle =>
      'Long press to pin, swipe left to delete, tap to edit';

  @override
  String get anniversaryDeleteTitle => 'Delete?';

  @override
  String get anniversaryDeleteContentSuffix => 'will be removed';

  @override
  String get anniversaryOccurrencePrefix => '#';

  @override
  String get anniversaryOccurrenceSuffix => '';

  @override
  String get anniversaryYearsElapsedPrefix => '';

  @override
  String get anniversaryYearsElapsedSuffix => ' years';

  @override
  String get anniversaryNextPrefix => 'Next: ';

  @override
  String get anniversaryTodayShort => 'Today';

  @override
  String get anniversaryEditorAddTitle => 'Add anniversary';

  @override
  String get anniversaryEditorEditTitle => 'Edit anniversary';

  @override
  String get anniversaryFieldTitle => 'Title';

  @override
  String get anniversaryFieldTitleHint =>
      'e.g. Mom birthday / wedding anniversary';

  @override
  String get anniversaryFieldDescription => 'Note (optional)';

  @override
  String get anniversaryFieldType => 'Type';

  @override
  String get anniversaryFieldDateType => 'Date type';

  @override
  String get anniversaryFieldDatePickerTitle => 'Select date';

  @override
  String get anniversaryFieldDatePickerSubtitle =>
      'Solar and lunar dates use separate pickers';

  @override
  String get anniversaryFieldColor => 'Color marker';

  @override
  String get anniversaryValidationTitleRequired => 'Enter a title first';

  @override
  String get anniversarySaved => 'Saved';

  @override
  String get anniversarySaveFailedPrefix => 'Failed to save anniversary: ';

  @override
  String get anniversaryReminderRegisterFailed =>
      'Anniversary reminder registration failed';

  @override
  String get anniversaryReminderNotRegistered =>
      'Anniversary reminder was not registered. Check notification permission and reminder time.';

  @override
  String get anniversaryReminderPopupFallbackFailed =>
      'Anniversary reminder registration failed: pop-up notification fallback unavailable';

  @override
  String get anniversaryReminderPopupPermissionDenied =>
      'Pop-up reminder was not registered: notification permission is off.';

  @override
  String get anniversaryReminderPopupNotRegisteredPrefix =>
      'Pop-up reminder was not registered: ';

  @override
  String get anniversaryReminderPopupWarning =>
      'Pop-ups show only while the app is running; system notification is used as background or lock-screen fallback.';

  @override
  String get anniversaryReminderAlarmPermissionDenied =>
      'Alarm reminder was not registered: enable notification permission and save again.';

  @override
  String get anniversaryReminderAlarmChannelMissing =>
      'Alarm channel is not ready';

  @override
  String get anniversaryReminderExactAlarmMissing =>
      'Exact alarm permission is off, so the reminder may be delayed';

  @override
  String get anniversaryReminderFullscreenMissing =>
      'Full-screen reminder permission is off, so lock-screen pop-up may not work';

  @override
  String get anniversaryReminderEmailWarning =>
      'Email reminder will be sent by the server when online.';

  @override
  String get anniversaryReminderExceptionPrefix =>
      'Reminder was not registered: ';

  @override
  String get anniversaryReminderSavedPrefix => 'Saved, ';

  @override
  String get anniversaryReminderTimePast =>
      'Saved, but the reminder time has passed. Choose another reminder time.';

  @override
  String get anniversaryLunarYearSuffix => '';

  @override
  String get courseWeekPrefix => 'Week ';

  @override
  String get courseWeekSuffix => '';

  @override
  String get courseWeekCountSuffix => ' weeks';

  @override
  String get courseWeekCurrentTooltip => 'Back to current week';

  @override
  String get courseEmptyMessage => 'Add courses to see your weekly schedule';

  @override
  String get courseAdd => 'Add course';

  @override
  String get courseWeekPickerTitle => 'Select week';

  @override
  String get courseWeekPickerSubtitle => 'Switch the timetable week';

  @override
  String get courseWeeksAll => 'All weeks';

  @override
  String get courseWeeksOdd => 'Odd weeks';

  @override
  String get courseWeeksEven => 'Even weeks';

  @override
  String get courseWeeksSelectAll => 'Select all';

  @override
  String get courseSettingsTitle => 'Timetable settings';

  @override
  String get courseSettingsSubtitle => 'Adjust term start and display density';

  @override
  String get courseSettingsPreviewPrefix => 'Session preview: ';

  @override
  String get courseEditorAddTitle => 'Add course';

  @override
  String get courseEditorEditTitle => 'Edit course';

  @override
  String get courseEditorSubtitle => 'Organize by week, session, and color';

  @override
  String get courseFieldTermStart => 'Term start date (Monday of week 1)';

  @override
  String get courseFieldTermStartPicker => 'Term start date';

  @override
  String get courseFieldTotalWeeks => 'Total weeks';

  @override
  String get courseFieldSessionsPerDay => 'Sessions per day';

  @override
  String get courseFieldSessionMinutes => 'Minutes per session';

  @override
  String get courseFieldFirstSessionTime => 'First session start';

  @override
  String get courseFieldFirstSessionTimeSubtitle =>
      'Later sessions are calculated from this time';

  @override
  String get courseFieldBreakMinutes => 'Break minutes';

  @override
  String get courseFieldName => 'Course name';

  @override
  String get courseFieldTeacher => 'Teacher';

  @override
  String get courseFieldLocation => 'Classroom';

  @override
  String get courseFieldWeekday => 'Weekday';

  @override
  String get courseFieldStartSection => 'Start session';

  @override
  String get courseFieldSectionCount => 'Session count';

  @override
  String get courseFieldClassWeeks => 'Class weeks';

  @override
  String get courseFieldColor => 'Color';

  @override
  String get todoEmpty => 'Nothing scheduled today. Add one?';

  @override
  String get todoAdd => 'Add task';

  @override
  String get todoMatrix => 'Matrix';

  @override
  String get todoList => 'List';

  @override
  String get todoPostpone => 'Postpone';

  @override
  String get todoPriorityNone => 'None';

  @override
  String get todoPriorityLow => 'Low';

  @override
  String get todoPriorityMedium => 'Medium';

  @override
  String get todoPriorityHigh => 'High';

  @override
  String get todoPriorityUrgent => 'Urgent';

  @override
  String get todoQuickAddReminderPreflightFailedPrefix =>
      'Reminder permission check failed; task was not created: ';

  @override
  String get todoQuickAddReminderSyncFailedPrefix =>
      'Task was created, but reminder registration could not be confirmed: ';

  @override
  String get calendarMonth => 'Month';

  @override
  String get calendarWeek => 'Week';

  @override
  String get calendarDay => 'Day';

  @override
  String get calendarEmpty => 'No events on this day';

  @override
  String get focusStart => 'Start focus';

  @override
  String get focusPause => 'Pause';

  @override
  String get focusResume => 'Resume';

  @override
  String get focusReset => 'Reset';

  @override
  String get reminderHealth => 'Notifications';

  @override
  String get reminderTestNotification => 'Send test notification';

  @override
  String get reminderSnooze5min => 'In 5 min';

  @override
  String get reminderSnooze10min => 'In 10 min';

  @override
  String get reminderSnooze30min => 'In 30 min';

  @override
  String get reminderKindPush => 'Notification';

  @override
  String get reminderKindPopup => 'Pop-up';

  @override
  String get reminderKindAlarm => 'Alarm';

  @override
  String get reminderKindOff => 'Off';

  @override
  String get reminderTodoTitlePrefix => 'Reminder: ';

  @override
  String get widgetNoScheduleToday => 'No events today';

  @override
  String get widgetTodayPrefix => 'Today: ';

  @override
  String get widgetFocusCountingUp => 'Focus counting up';

  @override
  String get widgetFocusCountdown => 'Focus countdown';

  @override
  String get widgetShortBreakCountdown => 'Short break countdown';

  @override
  String get widgetLongBreakCountdown => 'Long break countdown';

  @override
  String get widgetFocusNotStarted => 'No focus today yet';

  @override
  String get widgetFocusTodayPrefix => '';

  @override
  String get widgetFocusTodaySuffix => ' focus sessions today';

  @override
  String get widgetHabitAllDone => 'All habits done';

  @override
  String get widgetHabitProgressPrefix => 'Habits ';

  @override
  String get widgetHabitProgressSuffix => '% done';

  @override
  String get widgetStreakPrefix => 'Current streak: ';

  @override
  String get widgetStreakSuffix => ' days';

  @override
  String get widgetNextFocusSuffix => '-min focus';

  @override
  String get widgetHabitQuickCheckHint => 'Tap to check in';

  @override
  String get widgetHabitCheckinPrefix => 'Check in: ';

  @override
  String get widgetDaysRemainingPrefix => 'in ';

  @override
  String get widgetDaysRemainingSuffix => ' days';

  @override
  String get widgetCourseSectionPrefix => 'Period ';

  @override
  String get widgetCourseSectionSuffix => ' ';

  @override
  String get widgetTodoTop3Empty => 'No open tasks today';

  @override
  String get widgetGoalEmpty => 'No active goals';

  @override
  String get widgetGoalHint => 'Keep this week\'s goals moving';

  @override
  String get widgetAnniversaryEmpty => 'No upcoming anniversaries';

  @override
  String get widgetCourseEmpty => 'No courses today';

  @override
  String get widgetNoteEmpty => 'No notes yet';

  @override
  String get widgetDiaryEmpty => 'No diary entries yet';

  @override
  String get widgetScheduleOpenCalendar =>
      'Open the calendar for the full schedule';

  @override
  String get widgetScheduleTimezoneHint =>
      'Reminders follow the system time zone';

  @override
  String get widgetCalendarMonthSummary => 'Month view · today is marked';

  @override
  String get widgetHabitPending => 'Habits to check in today';

  @override
  String get widgetStreakRecordPrefix => 'Streak: ';

  @override
  String get timeAuditTitle => 'Time Tracking';

  @override
  String get timeAuditAddManual => 'Add entry';

  @override
  String get timeAuditWeeklyOverview => 'This week';

  @override
  String get timeAuditCopyReport => 'Copy report';

  @override
  String get timeAuditReportCopied => 'Time tracking report copied';

  @override
  String get timeAuditRangeToday => 'Today';

  @override
  String get timeAuditRangeWeek => 'This week';

  @override
  String get timeAuditRangeMonth => 'This month';

  @override
  String get timeAuditRangeAll => 'All';

  @override
  String get timeAuditSegmentToday => 'Today';

  @override
  String get timeAuditViewTimeline => 'Timeline';

  @override
  String get timeAuditViewCategory => 'Category';

  @override
  String get timeAuditViewCalendar => 'Calendar';

  @override
  String get timeAuditViewTrend => 'Trend';

  @override
  String get timeAuditEmptySuffix => ' has no time entries';

  @override
  String get timeAuditCategoryView => 'Category view';

  @override
  String get timeAuditSourceBreakdown => 'Source breakdown';

  @override
  String get timeAuditCalendarView => 'Calendar view';

  @override
  String get timeAuditTrendView => 'Trend view';

  @override
  String get timeAuditInvestmentSuffix => ' investment';

  @override
  String get timeAuditEntryCount => 'Entries';

  @override
  String get timeAuditEntryCountSuffix => ' entries';

  @override
  String get timeAuditDefaultTitle => 'Time entry';

  @override
  String get timeAuditSheetAddTitle => 'Add time entry';

  @override
  String get timeAuditSheetEditTitle => 'Edit time entry';

  @override
  String get timeAuditFieldTitle => 'Title';

  @override
  String get timeAuditFieldCategory => 'Category';

  @override
  String get timeAuditFieldStart => 'Start';

  @override
  String get timeAuditFieldEnd => 'End';

  @override
  String get timeAuditFieldMinutes => 'Minutes';

  @override
  String get timeAuditFieldNote => 'Note';

  @override
  String get timeAuditPickerStartDate => 'Start date';

  @override
  String get timeAuditPickerStartTime => 'Start time';

  @override
  String get timeAuditPickerEndDate => 'End date';

  @override
  String get timeAuditPickerEndTime => 'End time';

  @override
  String get timeAuditReportTitle => 'Time tracking report';

  @override
  String get timeAuditReportRange => 'Range';

  @override
  String get timeAuditReportTotal => 'Total investment';

  @override
  String get timeAuditReportCategory => 'Category breakdown';

  @override
  String get timeAuditReportDetails => 'Details';

  @override
  String get shareTitle => 'Shared Spaces';

  @override
  String get shareCreateInvite => 'Create invite code';

  @override
  String get shareAcceptInvite => 'Join space';

  @override
  String get shareRoleOwner => 'Owner';

  @override
  String get shareRoleEditor => 'Editor';

  @override
  String get shareRoleViewer => 'Viewer';

  @override
  String get unitMinute => 'minutes';

  @override
  String get unitMin => 'min';

  @override
  String get unitHour => 'hours';

  @override
  String get unitDay => 'days';

  @override
  String get repeatEveryDay => 'Every day';

  @override
  String get repeatWeekdays => 'Weekdays';

  @override
  String get habitActiveWeekdays => 'Active weekdays';

  @override
  String get habitActiveWeekdaysHint =>
      'Pick the days this habit is active; unchecked days are excluded from stats';

  @override
  String get habitActiveWeekdaysReminderHint =>
      'Weekly reminder days are independent of active weekdays; neither changes the other';

  @override
  String get syncStatusTitle => 'Cloud sync';

  @override
  String get syncStateNever => 'Not synced yet';

  @override
  String get syncStateNeverHint =>
      'Sign in and enable cloud sync to back up your data automatically';

  @override
  String get syncStateSyncing => 'Syncing…';

  @override
  String get syncStateSynced => 'Synced';

  @override
  String get syncStateFailed => 'Sync failed';

  @override
  String get syncLastSyncPrefix => 'Last synced ';

  @override
  String get syncPendingBadge => 'Pending';

  @override
  String get syncStateAutoRetryHint =>
      'Will retry automatically in the background';

  @override
  String get greetingSeparator => ', ';

  @override
  String get todayNoDue => 'No due';

  @override
  String get todayNoDueDate => 'No due date';

  @override
  String get todayTodosEmpty => 'No tasks today. Tap to view or add one';

  @override
  String get todoStatusOverdue => 'Overdue';

  @override
  String get todoStatusDueSoon => 'Due soon';

  @override
  String get todoStatusNormal => 'Normal';

  @override
  String get habitWeeklyTodayPrefix => '';

  @override
  String get habitWeeklyTodaySuffix => ' done today';

  @override
  String get habitWeeklyProgress => 'Progress';

  @override
  String get habitWeekday1 => 'M';

  @override
  String get habitWeekday2 => 'T';

  @override
  String get habitWeekday3 => 'W';

  @override
  String get habitWeekday4 => 'T';

  @override
  String get habitWeekday5 => 'F';

  @override
  String get habitWeekday6 => 'S';

  @override
  String get habitWeekday7 => 'S';

  @override
  String get habitGroupUngrouped => 'Ungrouped';

  @override
  String get habitGroupTodaySuffix => ' done today';

  @override
  String get habitGroupMoreHabitsPrefix => '';

  @override
  String get habitGroupMoreHabitsSuffix =>
      ' more habits. Use the Today tab or habit details to view them.';

  @override
  String get habitBestShort => 'Best';

  @override
  String get todoKanbanNoPriority => 'No priority';

  @override
  String get todoKanbanNoDue => 'No due date';

  @override
  String get todoKanbanOverdue => 'Overdue';

  @override
  String get todoKanbanToday => 'Today';

  @override
  String get todoKanbanWithin7Days => 'Within 7 days';

  @override
  String get todoKanbanLater => 'Later';

  @override
  String get todoKanbanNoTag => 'No tags';

  @override
  String get todoKanbanDefaultList => 'Default list';

  @override
  String get authLogout => 'Sign out';

  @override
  String get mineBadgeAdmin => 'Admin';

  @override
  String get mineViewProfileSemantics => 'View profile';

  @override
  String get mineAvatarView => 'View avatar';

  @override
  String get mineAvatarEdit => 'Edit avatar';

  @override
  String get mineAvatarTitle => 'Avatar';

  @override
  String get mineMeFallback => 'Me';

  @override
  String get mineStatsTodos => 'Tasks done';

  @override
  String get mineStatsStreak => 'Check-in streak';

  @override
  String get mineStatsFocus => 'Focus this week';

  @override
  String get mineStatsProductivity => 'Productivity';

  @override
  String get mineGroupActionPlan => 'Plan';

  @override
  String get mineGroupReview => 'Records';

  @override
  String get mineGroupSchedule => 'Dates';

  @override
  String get mineGroupPersonal => 'Personal & security';

  @override
  String get mineGroupData => 'Data';

  @override
  String get mineGroupNotifications => 'Notifications';

  @override
  String get mineTilePomodoro => 'Focus timer';

  @override
  String get mineTileMoreApps => 'More apps';

  @override
  String get mineTileMoreAppsSubtitle => 'See hidden features';

  @override
  String get mineTileStatistics => 'Statistics';

  @override
  String get mineTileAchievements => 'Achievements';

  @override
  String get mineTileCourses => 'Timetable';

  @override
  String get mineTileIntegrations => 'Extensions';

  @override
  String get mineTileBackup => 'Backup';

  @override
  String get mineTileRestore => 'Restore data';

  @override
  String get mineTileNotificationHistory => 'Notification log';

  @override
  String get mineTileNotificationHistoryEmpty => 'No notifications yet';

  @override
  String get mineTileNotificationHistoryCountSuffix => ' received';

  @override
  String get mineTileNotificationSettings => 'Notification settings';

  @override
  String get mineTileNotificationSettingsSubtitle =>
      'Reminder times, permissions, sounds, registered reminders, and log retention';

  @override
  String get mineTileAdmin => 'Admin console';

  @override
  String get mineTileFeedback => 'Wishes & feedback';

  @override
  String get mineTileFeedbackSubtitle =>
      'Submit suggestions and track responses';

  @override
  String get mineTileCheckUpdates => 'Check updates';

  @override
  String get mineLogoutConfirmTitle => 'Sign out?';

  @override
  String get mineLogoutConfirmContent =>
      'Signing out clears local account data (coins, theme, habits, tasks, and other caches). Data re-syncs from the current account after you sign in again.';

  @override
  String get mineLogoutDone => 'Signed out. Local account data was cleared.';

  @override
  String get mineLogoutCleanupFailed =>
      'Signed out, but local cleanup failed. It will retry before the next sign-in.';

  @override
  String get profileAvatarFileEmpty => 'Avatar file is empty';

  @override
  String get profileAvatarSaveFailedPrefix => 'Failed to save avatar: ';

  @override
  String get profileAvatarPreview => 'View avatar';

  @override
  String get profileAvatarEdit => 'Edit avatar';

  @override
  String get profileAvatarTitle => 'Avatar';

  @override
  String get mineUpdateBadge => 'Update';

  @override
  String get mineUpdateBadgeVersionPrefix => 'New ';

  @override
  String get mineUpdateRequiredTitle => 'Update required';

  @override
  String get mineUpdateCheckTitle => 'Check for updates';

  @override
  String get mineUpdateCurrentVersionPrefix => 'Current version: ';

  @override
  String get mineUpdateRemoteVersionPrefix => 'Latest version: ';

  @override
  String get mineUpdateMinSupportedPrefix => 'Minimum supported: ';

  @override
  String get mineUpdateForceBannerTitle => 'This version must be updated';

  @override
  String get mineUpdateForceBannerMessage =>
      'Your version is below the minimum supported version, or the admin requires all users to update before continuing.';

  @override
  String get mineUpdateAvailable => 'New version available';

  @override
  String get mineUpdateUpToDate => 'You are up to date';

  @override
  String get mineUpdateNotes => 'What\'s new';

  @override
  String get mineUpdatePackageMissingTitle => 'Installer URL not configured';

  @override
  String get mineUpdatePackageMissingMessage =>
      'The update policy is active, but no downloadable installer is configured. Ask the admin to publish an installer.';

  @override
  String get mineUpdatePackageBrokenPrefix =>
      'The update policy is active, but the installer is unavailable: ';

  @override
  String get mineUpdatePackageBrokenSuffix =>
      '. Ask the admin to publish an installer.';

  @override
  String get mineUpdateDownloading => 'Downloading update';

  @override
  String get mineUpdateDownloadingProgressPrefix => 'Downloading ';

  @override
  String get mineUpdateInstalling => 'Opening installer';

  @override
  String get mineUpdateInstallDownloaded => 'Install downloaded package';

  @override
  String get mineUpdateDownloadAndInstall => 'Download and install';

  @override
  String get mineUpdatePackageLabel => 'Package';

  @override
  String get mineUpdateChecking => 'Checking for updates...';

  @override
  String get mineUpdateWebAvailable =>
      'A new web version is available. Refresh to load the latest version.';

  @override
  String get mineUpdateWebRefresh => 'Refresh page';

  @override
  String get mineAboutTitle => 'Duoyi';

  @override
  String get mineAboutVersionPrefix => 'Version: ';

  @override
  String get mineAboutTagline =>
      'Cross-platform productivity app built with Flutter';

  @override
  String get mineAboutOk => 'OK';

  @override
  String get mineAiAssistant => 'AI assistant';

  @override
  String get mineAiAssistantDisabledMessage =>
      'Once AI is configured in the admin console, weekly reviews, task breakdowns, and suggestion tools appear here.';

  @override
  String get mineAiReviewTitle => 'AI weekly review';

  @override
  String get mineAiCollapse => 'Collapse review';

  @override
  String get mineAiExpand => 'Expand review';

  @override
  String get mineAiGenerate => 'Generate';

  @override
  String get mineAiGeneratedToday => 'Generated today';

  @override
  String get mineAiExpandFull => 'Show full review';

  @override
  String get mineAiRangeThisWeek => 'this week';

  @override
  String get mineAiRangeLastWeek => 'last week';

  @override
  String get mineAiHintPrefix =>
      'Tap \"Generate\" and AI will write a summary and suggestions for ';

  @override
  String get mineAiHintSuffix => '. Results are kept for the day.';

  @override
  String get mineAiSummaryHeaderSuffix => ' summary: tasks done ';

  @override
  String get mineAiSummaryTodosSuffix => ', focus ';

  @override
  String get mineAiSummaryFocusSuffix => ' min, longest habit streak ';

  @override
  String get mineAiSummaryStreakSuffix => ' days.';

  @override
  String get appLockPinHintEnter => 'Enter PIN to unlock';

  @override
  String get backupOverwriteWillDeleteMissing =>
      'Local data that is missing from the backup will be deleted.';

  @override
  String get calendarContentDatePickerSubtitle => 'Jump to specified date';

  @override
  String get calendarContentDatePickerTitle => 'Select date';

  @override
  String get calendarContentTimePickerStartTime => 'Start time';

  @override
  String get calendarPickerStartDate => 'Start date';

  @override
  String get calendarPickerEndDate => 'End date';

  @override
  String get calendarPickerStartTime => 'Start time';

  @override
  String get calendarPickerEndTime => 'End time';

  @override
  String get calendarPickerRescheduleDate => 'Reschedule';

  @override
  String get calendarPickerAdjustStartTime => 'Adjust start time';

  @override
  String get calendarPickerAdjustStartTimeSubtitle =>
      'Keep current date and duration, update end time';

  @override
  String get calendarPickerAdjustDueTime => 'Adjust time';

  @override
  String get calendarPickerAdjustDueTimeSubtitle =>
      'Keep current date, only adjust due time';

  @override
  String get pickerActionToday => 'Today';

  @override
  String get pickerEmpty => 'No options available';

  @override
  String get pickerNotSet => 'Not set';

  @override
  String get pickerDateIgnoreYear => 'Ignore year';

  @override
  String get pickerDateIgnoreYearDesc =>
      'Ideal for birthdays and recurring annual dates';

  @override
  String get pickerDateNextMonth => 'Next month';

  @override
  String get pickerDatePrevMonth => 'Previous month';

  @override
  String get pickerDateTitle => 'Select date';

  @override
  String get pickerLunarDay => 'Day';

  @override
  String get pickerLunarLeapMonth => 'Leap Month';

  @override
  String get pickerLunarMonth => 'Month';

  @override
  String get pickerTimeEarlier30m => '-30 min';

  @override
  String get pickerTimeLater30m => '+30 min';

  @override
  String get pickerTimePresetEvening => '8:00 PM';

  @override
  String get pickerTimePresetMorning => '9:00 AM';

  @override
  String get pickerTimePresetNextSlot => 'Next reminder';

  @override
  String get pickerTimePresetNoon => '12:00 PM';

  @override
  String get pickerTimePresetNow => 'Now';

  @override
  String get pickerTimeTitle => 'Select time';

  @override
  String get pickerWeekdayFri => 'Fri';

  @override
  String get pickerWeekdayMon => 'Mon';

  @override
  String get pickerWeekdaySat => 'Sat';

  @override
  String get pickerWeekdaySun => 'Sun';

  @override
  String get pickerWeekdayThu => 'Thu';

  @override
  String get pickerWeekdayTue => 'Tue';

  @override
  String get pickerWeekdayWed => 'Wed';

  @override
  String get widgetHabitNoneToday => 'No habits scheduled today';

  @override
  String get widgetHabitView => 'View habits';

  @override
  String get aiScheduleScreenTitle => 'Create with AI';

  @override
  String get aiScheduleAiDisabledTitle => 'AI is off';

  @override
  String get aiScheduleAiDisabledMessage =>
      'Local time parsing will create a draft you can review before saving.';

  @override
  String get aiScheduleInputTitle => 'Describe your plan';

  @override
  String get aiScheduleInputSubtitle =>
      'For example: Meet the product team tomorrow at 3 pm and remind me beforehand';

  @override
  String get aiScheduleInputHint =>
      'Describe an event, task or reminder in natural language';

  @override
  String get aiScheduleEmptyInput =>
      'Please describe what you want to schedule or accomplish.';

  @override
  String get aiScheduleRecognize => 'Recognize and review';

  @override
  String get aiScheduleRecognizing => 'Recognizing';

  @override
  String get aiScheduleErrorTitle => 'Could not create draft';

  @override
  String get aiScheduleDraftTitle => 'Review draft';

  @override
  String get aiScheduleDraftAiMessage =>
      'Review the type, title, time and reminder before creating it.';

  @override
  String get aiScheduleDraftFallbackMessage =>
      'This is a local fallback draft. Confirm it before saving.';

  @override
  String get aiScheduleWarningAiIncomplete => 'The AI result is incomplete.';

  @override
  String get aiScheduleWarningLocalFallback =>
      'AI recognition was unavailable.';

  @override
  String get aiScheduleWarningAppendix =>
      'Review the local draft below before creating it.';

  @override
  String get aiScheduleConfirmCardTitle => 'What will be created';

  @override
  String get aiScheduleTypeLabel => 'Type';

  @override
  String get aiScheduleTitleLabel => 'Title';

  @override
  String get aiScheduleStartLabel => 'Starts';

  @override
  String get aiScheduleEndLabel => 'Ends';

  @override
  String get aiScheduleReminderLabel => 'Reminder';

  @override
  String get aiScheduleNotesLabel => 'Notes';

  @override
  String get aiScheduleSubtasksLabel => 'Subtasks';

  @override
  String get aiScheduleCalendarType => 'Event';

  @override
  String get aiScheduleTodoType => 'Task';

  @override
  String get aiScheduleReminderEnabled => 'System reminder enabled';

  @override
  String get aiScheduleReminderDisabled => 'No reminder';

  @override
  String get aiScheduleSaving => 'Saving';

  @override
  String get aiScheduleCreate => 'Create';

  @override
  String get aiScheduleDone => 'Done';

  @override
  String get aiScheduleViewDetails => 'View details';

  @override
  String get aiScheduleCreatedEvent => 'Event created';

  @override
  String get aiScheduleCreatedTask => 'Task created';

  @override
  String get aiScheduleCreatedEventWithReminderIssue =>
      'Event created, but reminder was not registered';

  @override
  String get aiScheduleCreatedTaskWithReminderIssue =>
      'Task created, but reminder was not registered';

  @override
  String aiScheduleCreatedItemSummary(String typeLabel, String title) {
    return '$typeLabel: $title';
  }

  @override
  String aiScheduleStartSummaryCalendar(String value) {
    return 'Starts: $value';
  }

  @override
  String aiScheduleStartSummaryTodo(String value) {
    return 'Planned time: $value';
  }

  @override
  String get aiScheduleLocalSaved => 'Saved on this device';

  @override
  String get aiScheduleLocalSavedCalendar => 'Event saved on this device';

  @override
  String get aiScheduleLocalSavedTodo => 'Task saved on this device';

  @override
  String get aiScheduleReminderRegistered =>
      'Reminder registered with system notifications';

  @override
  String get aiScheduleTaskReminderSubmitted =>
      'Task reminder submitted for system registration';

  @override
  String get aiScheduleGenericReminderIssue => 'Reminder was not registered';

  @override
  String get aiScheduleAccountChanged =>
      'Account changed. Reopen this page before trying again.';

  @override
  String get aiScheduleInputChanged =>
      'The input changed. Recognize it again before creating.';

  @override
  String get aiScheduleGenericSaveFailed => 'Could not save. Please try again.';

  @override
  String get aiScheduleAlarmPermissionRequired =>
      'System notification permission is required to register alarm reminders. Please enable notification permission and save again.';

  @override
  String get aiScheduleEventReminderIssueTitle =>
      'Event reminder registration failed';

  @override
  String get aiScheduleTaskReminderIssueTitle =>
      'Task reminder registration failed';

  @override
  String get aiScheduleCalendarSubtitle => 'Created with AI';

  @override
  String get aiScheduleCalendarSubtitleAllDay => 'Created with AI · All day';

  @override
  String get aiScheduleCalendarReminderTitle => 'Event reminder';

  @override
  String get aiScheduleSourceAi =>
      'AI recognized the input. Confirm it before creating.';

  @override
  String get aiScheduleSourceAiWithLocalFallback =>
      'The AI response was incomplete; local parsing filled the draft.';

  @override
  String get aiScheduleSourceLocalParser =>
      'This uses local parsing. Confirm the time and type.';

  @override
  String get aiScheduleWarningReminderNotice => 'Reminder notice';

  @override
  String get aiScheduleWarningNotice => 'Notice';

  @override
  String get aiScheduleWarningUnavailable =>
      'The AI service was unavailable, so a local draft was prepared.';

  @override
  String get aiScheduleWarningNoUsableDraft =>
      'The AI did not return a usable draft, so a local draft was prepared.';

  @override
  String get aiScheduleWarningInvalidResponse =>
      'The AI response could not be read, so a local draft was prepared.';

  @override
  String get aiScheduleWarningMissingReminderTime =>
      'Specific reminder time was not recognized. Reminder is turned off.';

  @override
  String get aiScheduleWarningReviewDraft =>
      'Please review the draft details before creating.';

  @override
  String get aiScheduleWarningGenericFallback =>
      'A local draft was prepared for review.';

  @override
  String get aiScheduleErrorNotEnabled =>
      'AI feature is not enabled. Please contact your administrator.';

  @override
  String get aiScheduleErrorQuotaExceeded =>
      'Daily AI quota exceeded. Please try again tomorrow.';

  @override
  String get aiScheduleErrorRateLimit =>
      'Too many requests. Please wait a moment and try again.';

  @override
  String get aiScheduleErrorTimeout =>
      'AI service timed out. Please try again.';

  @override
  String get aiScheduleErrorGeneric =>
      'Could not create draft. Please try again.';

  @override
  String get widgetHostSupportIosTitle => 'Add from your Home Screen';

  @override
  String get widgetHostSupportWebTitle => 'Widget previews for the web';

  @override
  String get widgetHostSupportMobileTitle => 'Mobile widget previews';

  @override
  String get widgetHostSupportIosMessage =>
      'Touch and hold an empty area on your Home Screen, open the widget gallery, then choose Duoyi.';

  @override
  String get widgetHostSupportMobileMessage =>
      'Preview widget styles here. To add home screen widgets, use Duoyi on Android or iOS.';

  @override
  String get widgetHostAddIosAction => 'How to add';

  @override
  String get widgetHostAddMobileAction => 'Use on mobile';

  @override
  String get widgetHostHelpMobileTitle => 'Use widgets on your phone';

  @override
  String get widgetAddDialogTitle => 'Add to Home Screen';

  @override
  String get widgetHostHelpIosMessage =>
      'Touch and hold an empty area on your Home Screen. Tap Edit or + to open the widget gallery. Search for Duoyi, choose a size, then tap Add Widget. Small, medium and large sizes are available; supported iPads also offer extra large. Choose the size in the system gallery.\n\nOn iPhone (iOS 16+) or iPad (iPadOS 17+), touch and hold the Lock Screen, tap Customize, tap a widget area, then choose Duoyi.';

  @override
  String get widgetHostHelpMobileMessage =>
      'This page previews widget styles. Install and open Duoyi on Android or iOS to use home screen widgets. On Android, add from the app or your home screen widget picker. On iOS, find Duoyi in the Home Screen widget gallery.';

  @override
  String get widgetHostTipsIosMessage =>
      'Choose the actual size in the system widget gallery. Widgets show the latest synced content; open Duoyi and refresh if it looks out of date.';

  @override
  String get widgetHostTipsPreviewMessage =>
      'A preview here does not add a home screen widget. Add and use widgets in Duoyi on Android or iOS.';

  @override
  String get widgetTipsBannerMessage =>
      'Compact and Detailed have fixed sizes. Touch and hold Standard to resize if your launcher supports it. To change size presets, remove the widget and add it again. Confirm additions in the system dialog; if it does not appear, check Duoyi permissions.';

  @override
  String get widgetHostStyleCompactDescription =>
      'Compact highlights key information.';

  @override
  String get widgetHostStyleDetailedDescription =>
      'Detailed shows more context.';

  @override
  String get widgetHostStyleStandardDescription =>
      'Standard balances information and space.';

  @override
  String widgetHostStyleDescriptionIos(String description) {
    return '$description Choose the actual size in the system gallery.';
  }

  @override
  String widgetStyleSyncSuccess(String modeLabel) {
    return 'Widget style set to $modeLabel.';
  }

  @override
  String widgetPreviewStyleSyncSuccess(String modeLabel) {
    return 'Preview style set to $modeLabel.';
  }

  @override
  String get widgetRefreshTooltip => 'Refresh widgets';

  @override
  String get widgetPreviewHeaderTitle => 'Home Screen Widget Preview';

  @override
  String get widgetStylePanelTitle => 'Widget Style';

  @override
  String get widgetCategoryAll => 'All';

  @override
  String get widgetCategoryProductivity => 'Productivity';

  @override
  String get widgetCategoryLife => 'Lifestyle';

  @override
  String get widgetCatalogTodoTitle => 'Today’s tasks';

  @override
  String get widgetCatalogCalendarTitle => 'Calendar';

  @override
  String get widgetCatalogScheduleTitle => 'Today’s schedule';

  @override
  String get widgetCatalogGoalTitle => 'Goals';

  @override
  String get widgetCatalogNoteTitle => 'Quick Notes';

  @override
  String get widgetCatalogAnniversaryTitle => 'Anniversaries';

  @override
  String get widgetCatalogTodoSubtitle =>
      'View and complete todos on home screen with quick capture';

  @override
  String get widgetCatalogFocusSubtitle =>
      'Show today focus sessions, duration, and next plan';

  @override
  String get widgetCatalogHabitSubtitle =>
      'Track today completion rate, streaks, and quick check-in';

  @override
  String get widgetCatalogCalendarSubtitle =>
      'Monthly overview with today indicator';

  @override
  String get widgetCatalogScheduleSubtitle =>
      'View today schedule items ordered chronologically';

  @override
  String get widgetCatalogGoalSubtitle =>
      'Show active goals and progress status';

  @override
  String get widgetCatalogCourseSubtitle =>
      'Show today class periods, classrooms, and times';

  @override
  String get widgetCatalogNoteSubtitle =>
      'View recently updated memos and quick notes';

  @override
  String get widgetCatalogAnniversarySubtitle =>
      'Count down important days and track total days';

  @override
  String get widgetCatalogDiarySubtitle =>
      'Review recent mood entries and diary snippets';

  @override
  String get widgetDisplayModeCompactLabel => 'Compact';

  @override
  String get widgetDisplayModeDetailedLabel => 'Detailed';

  @override
  String get widgetDisplayModeStandardLabel => 'Standard';

  @override
  String get widgetDisplayModeCompactDescription =>
      'Compact highlights key information at a fixed size.';

  @override
  String get widgetDisplayModeDetailedDescription =>
      'Detailed uses a fixed size; content adapts to available space.';

  @override
  String get widgetDisplayModeStandardDescription =>
      'Standard adapts content to available space. Touch and hold to resize if your launcher supports it.';

  @override
  String get widgetStyleSyncFailed =>
      'Failed to sync widget style to home screen. Please retry.';

  @override
  String get widgetCannotOpenSettings =>
      'Unable to open app settings. Please check Duoyi permissions in system settings.';

  @override
  String get widgetRefreshSuccess => 'Widgets refreshed';

  @override
  String get widgetRefreshFailed =>
      'Failed to refresh. Please try again later.';

  @override
  String get widgetPinSupportCheckingTitle =>
      'Checking home screen widget support';

  @override
  String get widgetPinSupportCheckingMessage =>
      'Checking whether current launcher supports adding widgets directly.';

  @override
  String get widgetPinSupportSupportedTitle =>
      'Current launcher supports adding from app';

  @override
  String get widgetPinSupportSupportedMessage =>
      'Add from the app, then confirm in the system dialog.';

  @override
  String get widgetPinSupportUnsupportedPlatformTitle =>
      'Platform does not support in-app pinning';

  @override
  String get widgetPinSupportUnsupportedLauncherTitle =>
      'Current launcher does not support in-app pinning';

  @override
  String get widgetPinSupportPermissionDeniedTitle =>
      'Home screen permission denied';

  @override
  String get widgetPinSupportConfirmationBlockedTitle =>
      'Confirmation dialog may be blocked';

  @override
  String get widgetPinSupportInvalidKindTitle => 'Widget kind cannot be pinned';

  @override
  String get widgetPinSupportFallbackTitle =>
      'Current launcher may not support in-app pinning';

  @override
  String get widgetPinSupportUnsupportedPlatformMessage =>
      'Please add Duoyi via the system widget picker on Android.';

  @override
  String get widgetPinSupportUnsupportedLauncherMessage =>
      'Current launcher has not enabled in-app pinning. Please add from system widget picker.';

  @override
  String get widgetPinSupportPermissionDeniedMessage =>
      'System did not allow Duoyi to add widgets. Enable permission in settings and retry.';

  @override
  String get widgetPinSupportConfirmationBlockedMessage =>
      'Confirmation dialog may be blocked. Please check background pop-up permissions.';

  @override
  String get widgetPinSupportInvalidKindMessage =>
      'Please update the app and retry.';

  @override
  String get widgetPinSupportFallbackMessage =>
      'If no dialog appears, check widget and pop-up permissions in system settings, or add via system widget picker.';

  @override
  String get widgetActionAppSettings => 'App Settings';

  @override
  String get widgetActionRecheck => 'Recheck';

  @override
  String get widgetActionOpenPermissions => 'Open Permissions';

  @override
  String get widgetActionGotIt => 'Got It';

  @override
  String get widgetPinHelpUnsupportedMessage =>
      'Current launcher does not support direct pinning. Long press an empty area on your home screen to add from the widget picker.';

  @override
  String get widgetPinHelpUnsupportedPlatformMessage =>
      'Current platform does not support adding Android widgets. Please add Duoyi from the system widget picker on Android.';

  @override
  String get widgetPinHelpUnsupportedLauncherMessage =>
      'Current launcher has not enabled in-app pinning. Long press an empty area on home screen to add from widget picker.';

  @override
  String get widgetPinHelpPermissionDeniedMessage =>
      'System did not allow Duoyi to add widgets. Enable permission in system settings and retry, or add from widget picker.';

  @override
  String get widgetPinHelpConfirmationBlockedMessage =>
      'System confirmation dialog may be blocked. Please check background pop-up permissions.';

  @override
  String get widgetPinHelpInvalidKindMessage =>
      'This widget type is not supported yet. Update the app and try again.';

  @override
  String get widgetPinHelpUnavailableMessage =>
      'Failed to send request. Check home screen permissions and retry, or add from widget picker.';

  @override
  String get widgetPinHelpRequestedMessage =>
      'Pin request initiated. Please confirm in the system dialog.';

  @override
  String get widgetPinConfirmationInvalidWidgetIdTitle => 'Addition Incomplete';

  @override
  String get widgetPinConfirmationInvalidWidgetIdMessage =>
      'Widget was not created on home screen. Retry or add from system widget picker.';

  @override
  String get widgetPinConfirmationTimeoutTitle => 'Awaiting Confirmation';

  @override
  String get widgetPinConfirmationTimeoutMessage =>
      'Request sent, but system confirmation not received. Check home screen for dialog or verify permissions.';

  @override
  String get widgetPinConfirmationUnavailableTitle => 'Addition Error';

  @override
  String get widgetPinConfirmationUnavailableMessage =>
      'No result returned by launcher. Retry or add from system widget picker.';

  @override
  String get widgetPinConfirmationSuccessTitle => 'Added';

  @override
  String get widgetPinConfirmationSuccessMessage => 'Home screen widget added.';

  @override
  String get widgetCheckingDesktopSupport => 'Checking support';

  @override
  String get widgetPinDisabledAndroidOnly => 'In-app pin is Android only';

  @override
  String get widgetPinDisabledPicker => 'Add via system widget picker';

  @override
  String get widgetPinDisabledHelp => 'View Pin Help';

  @override
  String get widgetLoadingStyle => 'Loading style';

  @override
  String get widgetStyleLoadFailed =>
      'Could not load style. Retry or choose a style.';

  @override
  String get widgetStyleSyncPending =>
      'Style saved. Home screen sync is unconfirmed. Retry or refresh.';

  @override
  String get widgetUpdatingStyle => 'Updating style';

  @override
  String get widgetRequestingAdd => 'Requesting...';

  @override
  String widgetAddWidgetButtonLabel(
    String modeLabel,
    String launcherRequestLabel,
  ) {
    return 'Add $modeLabel $launcherRequestLabel';
  }

  @override
  String widgetPinInitiatedSnackBar(String modeLabel) {
    return 'Request sent. Confirm the $modeLabel widget in the system dialog.';
  }

  @override
  String widgetPinSuccessSnackBar(String modeLabel) {
    return 'Added $modeLabel widget to home screen.';
  }

  @override
  String get widgetTipsBannerTitle => 'Home Screen Widget Tips';

  @override
  String get widgetDesktopWebTitle => 'Web Calendar View';

  @override
  String get widgetDesktopWebMessage =>
      'Home screen widgets require Android or iOS. Web desktop hides widget pinning and preserves monthly calendar preview and entry.';

  @override
  String get widgetDesktopWebTileSubtitle =>
      'Web desktop displays calendar by default without widget pin controls';

  @override
  String get widgetDesktopWebOpenCalendar => 'Open Calendar';

  @override
  String get widgetPreviewTodoTitle => 'Tasks';

  @override
  String get widgetPreviewScheduleTitle => 'Schedule';

  @override
  String widgetPreviewSampleBadge(String title) {
    return 'Sample · $title';
  }

  @override
  String widgetSampleHeaderDate(
    String cellLabel,
    String monthLabel,
    String day,
  ) {
    return '$cellLabel · $monthLabel $day';
  }

  @override
  String get widgetRefreshPreviewTooltip => 'Refresh preview';

  @override
  String widgetCalendarMonthHeader(String yearText, String monthLabel) {
    return '$monthLabel $yearText';
  }

  @override
  String get widgetTodoItem1 => 'Organize daily plan';

  @override
  String get widgetTodoItem2 => 'Review project proposal';

  @override
  String get widgetTodoItem3 => '30-min evening workout';

  @override
  String get widgetTodoSummaryCount => 'Today’s tasks · 3 items';

  @override
  String get widgetTodoQuickAdd => '+ Quick Add';

  @override
  String get widgetFocusMetricSessions => 'Sessions';

  @override
  String get widgetFocusMetricDuration => 'Minutes';

  @override
  String get widgetFocusMetricNext => 'Next (min)';

  @override
  String get widgetFocusTimerUnit => 'min';

  @override
  String get widgetFocusStartButton => 'Start 25-min focus';

  @override
  String get widgetFocusLine1 => 'Today: 2 sessions · 50 min deep work';

  @override
  String get widgetFocusLine2 => 'Next: 25-min focus';

  @override
  String get widgetFocusLine3 => 'Tap to start focus';

  @override
  String get widgetHabitTitle => 'Today’s habits';

  @override
  String get widgetCalendarCurrentDate => 'May 17 · Sunday';

  @override
  String get widgetCalendarCurrentDay => 'May 17';

  @override
  String get widgetHabitLine1 => '· Evening Stretch · Pending';

  @override
  String get widgetHabitLine2 => '· 5-day streak';

  @override
  String get widgetHabitCheckInButton => 'Check-in: Stretch';

  @override
  String get widgetScheduleItem1 => '09:00 Daily planning · Reminder';

  @override
  String get widgetScheduleItem2 => '14:30 Team sync';

  @override
  String get widgetScheduleItem3 => '19:00 Evening review';

  @override
  String get widgetGoalItem1 => 'Release prep · 68%';

  @override
  String get widgetGoalItem2 => 'Workouts 3/5 this week';

  @override
  String get widgetGoalItem3 => 'Evening review · Pending';

  @override
  String get widgetCourseItem1 => 'Period 1-2 Advanced Math · Rm 203';

  @override
  String get widgetCourseItem2 => 'Period 3-4 Product Design · Online';

  @override
  String get widgetCourseItem3 => 'Period 5-6 English · Rm 305';

  @override
  String get widgetNoteItem1 => 'Meeting notes';

  @override
  String get widgetNoteItem2 => 'Idea checklist';

  @override
  String get widgetNoteItem3 => 'Book highlights';

  @override
  String get widgetAnniversaryItem1 => 'Anniversary · 6 days left';

  @override
  String get widgetAnniversaryItem2 => 'Work Anniversary · 18 days left';

  @override
  String get widgetAnniversaryItem3 => 'Trip Anniversary · 32 days left';

  @override
  String get widgetDiaryItem1 => 'May 17 Completed focus review today';

  @override
  String get widgetDiaryItem2 => 'May 16 Logged an evening walk';

  @override
  String get widgetDiaryItem3 => 'May 15 Bedtime reflection';

  @override
  String get widgetCalendarMonthJan => 'Jan';

  @override
  String get widgetCalendarMonthFeb => 'Feb';

  @override
  String get widgetCalendarMonthMar => 'Mar';

  @override
  String get widgetCalendarMonthApr => 'Apr';

  @override
  String get widgetCalendarMonthMay => 'May';

  @override
  String get widgetCalendarMonthJun => 'Jun';

  @override
  String get widgetCalendarMonthJul => 'Jul';

  @override
  String get widgetCalendarMonthAug => 'Aug';

  @override
  String get widgetCalendarMonthSep => 'Sep';

  @override
  String get widgetCalendarMonthOct => 'Oct';

  @override
  String get widgetCalendarMonthNov => 'Nov';

  @override
  String get widgetCalendarMonthDec => 'Dec';

  @override
  String get dataSettingsThemeSaveFailed => 'Failed to save theme settings';

  @override
  String get dataSettingsRewardShopReason => 'Reward shop theme decoration';

  @override
  String dataSettingsRedeemThemeTitle(String name) {
    return 'Redeem theme: $name';
  }

  @override
  String dataSettingsRedeemFocusBackdropTitle(String name) {
    return 'Redeem focus backdrop: $name';
  }

  @override
  String dataSettingsRedeemAvatarFrameTitle(String name) {
    return 'Redeem avatar frame: $name';
  }

  @override
  String dataSettingsRedeemCardSkinTitle(String name) {
    return 'Redeem card skin: $name';
  }

  @override
  String dataSettingsInsufficientCoins(int diff) {
    return 'Not enough Time Coins, need $diff more';
  }

  @override
  String dataSettingsThemeApplied(String name) {
    return 'Applied $name';
  }

  @override
  String dataSettingsThemeRedeemedAndApplied(String name) {
    return 'Redeemed and applied $name';
  }

  @override
  String dataSettingsWidgetBackgroundSwitched(String label) {
    return 'Widget background switched to $label';
  }

  @override
  String get dataSettingsUnlockThemeFirst => 'Please unlock this theme first';

  @override
  String dataSettingsWidgetCardSkinSwitched(String label) {
    return 'Widget card skin switched to $label';
  }

  @override
  String get dataSettingsUnlockCardSkinFirst =>
      'Please unlock this card skin first';

  @override
  String get dataSettingsWidgetFollowCurrentTheme => 'Follow Current Theme';

  @override
  String get dataSettingsWidgetFollowCardSkin => 'Follow Card Skin';

  @override
  String get dataSettingsWidgetThemeTitle => 'Desktop Widget Theme';

  @override
  String get dataSettingsWidgetThemeSubtitle =>
      'Adjust desktop widget background and card skin individually';

  @override
  String get dataSettingsWidgetBackgroundLabel => 'Background';

  @override
  String get dataSettingsWidgetCardSkinLabel => 'Card Skin';

  @override
  String dataSettingsCoinCount(int count) {
    return 'Time Coins $count';
  }

  @override
  String dataSettingsCoinCost(int cost) {
    return '$cost Coins';
  }

  @override
  String get dataSettingsFocusBackdropSectionTitle => 'Focus Backdrops';

  @override
  String get dataSettingsFocusBackdropSectionSubtitle =>
      'Redeem Pomodoro card decorations with Time Coins';

  @override
  String get dataSettingsAvatarFrameSectionTitle => 'Avatar Frames';

  @override
  String get dataSettingsAvatarFrameSectionSubtitle =>
      'Redeem Profile avatar decorations with Time Coins';

  @override
  String get dataSettingsCardSkinSectionTitle => 'Card Skins';

  @override
  String get dataSettingsCardSkinSectionSubtitle =>
      'Redeem information card styles with Time Coins';

  @override
  String get dataSettingsWidgetSyncNoticeTitle => 'Widget Theme';

  @override
  String get dataSettingsWidgetSyncNoticeSubtitle =>
      'Background and card skin sync to device home widgets';

  @override
  String get dataSettingsFocusBackdropClassicName => 'Classic Focus';

  @override
  String get dataSettingsFocusBackdropMorningName => 'Morning Desk';

  @override
  String get dataSettingsFocusBackdropForestName => 'Forest Breeze';

  @override
  String get dataSettingsFocusBackdropOceanName => 'Ocean Flow';

  @override
  String get dataSettingsFocusBackdropNightName => 'Night Flight';

  @override
  String get dataSettingsFocusBackdropClassicDescription =>
      'Clean gradient Pomodoro background';

  @override
  String get dataSettingsFocusBackdropMorningDescription =>
      'Warm background ideal for morning study and reading';

  @override
  String get dataSettingsFocusBackdropForestDescription =>
      'Natural green background for deep, sustained focus';

  @override
  String get dataSettingsFocusBackdropOceanDescription =>
      'Calm cyan background for review and low-pressure focus';

  @override
  String get dataSettingsFocusBackdropNightDescription =>
      'Low-brightness dark background for night study';

  @override
  String get dataSettingsAvatarFrameSimpleName => 'Simple Frame';

  @override
  String get dataSettingsAvatarFrameGoldenName => 'Golden Medal Frame';

  @override
  String get dataSettingsAvatarFrameForestName => 'Green Leaf Frame';

  @override
  String get dataSettingsAvatarFrameAuroraName => 'Aurora Energy Frame';

  @override
  String get dataSettingsAvatarFrameSimpleDescription =>
      'Default avatar frame style';

  @override
  String get dataSettingsAvatarFrameGoldenDescription =>
      'Golden frame for achievement masters';

  @override
  String get dataSettingsAvatarFrameForestDescription =>
      'Natural leafy frame for consistent habit streaks';

  @override
  String get dataSettingsAvatarFrameAuroraDescription =>
      'Glowing aurora frame for productive weeks';

  @override
  String get dataSettingsCardSkinPlainName => 'Plain Card';

  @override
  String get dataSettingsCardSkinPaperName => 'Paper Planner Card';

  @override
  String get dataSettingsCardSkinMintName => 'Mint Checklist Card';

  @override
  String get dataSettingsCardSkinStarlightName => 'Starlight Glass Card';

  @override
  String get dataSettingsCardSkinPlainDescription =>
      'Default card surface style';

  @override
  String get dataSettingsCardSkinPaperDescription =>
      'Gentle paper texture for schedules and todos';

  @override
  String get dataSettingsCardSkinMintDescription =>
      'Refreshing card style for habits and focus logs';

  @override
  String get dataSettingsCardSkinStarlightDescription =>
      'Low-light glass texture for evening reviews';

  @override
  String get settingsUiSaveFailed =>
      'Could not save this setting. Please try again.';

  @override
  String get settingsUiDecreaseValue => 'Decrease';

  @override
  String get settingsUiIncreaseValue => 'Increase';

  @override
  String settingsUiDecreaseSetting(String title) {
    return 'Decrease $title';
  }

  @override
  String settingsUiIncreaseSetting(String title) {
    return 'Increase $title';
  }

  @override
  String settingsUiCurrentFirstWeekday(String weekday) {
    return 'Currently $weekday';
  }

  @override
  String get settingsUiPreferencesHeroExplanation =>
      'Customize display and behavior preferences, and manage bottom navigation layout and widgets.';

  @override
  String get settingsUiPreferencesCategoriesSectionTitle => 'Personalization';

  @override
  String get settingsUiPreferencesCategoriesSectionSubtitle =>
      'Choose a category to customize';

  @override
  String get settingsUiDisplayAndBehaviorTitle => 'Display & Behavior';

  @override
  String get settingsUiDisplayAndBehaviorSubtitle =>
      'Date formats, time zone, startup tab, haptics, and auto-archive';

  @override
  String get settingsUiDisplayAndBehaviorHeroSubtitle =>
      'Manage date format, app time zone, startup defaults, haptic feedback, and auto-archive.';

  @override
  String get settingsUiNavigationSectionTitle => 'Navigation';

  @override
  String get settingsUiNavigationSectionSubtitle =>
      'Up to 5 bottom tabs; \"Me\" is pinned, Widgets can be hidden';

  @override
  String get settingsUiJumpToMenuTitle => 'Jump To';

  @override
  String get settingsUiJumpToDate => 'Date & Calendar';

  @override
  String get settingsUiJumpToDefaults => 'Defaults';

  @override
  String get settingsUiJumpToInteraction => 'Interaction';

  @override
  String settingsUiDateFormatIso(String pattern) {
    return 'ISO ($pattern)';
  }

  @override
  String settingsUiDateFormatUs(String pattern) {
    return 'US ($pattern)';
  }

  @override
  String settingsUiDateFormatEurope(String pattern) {
    return 'UK/EU ($pattern)';
  }

  @override
  String settingsUiDateFormatEastAsian(String pattern) {
    return 'East Asian ($pattern)';
  }

  @override
  String get settingsUiTimeZoneShanghai => 'China Standard Time (Shanghai)';

  @override
  String get settingsUiTimeZoneMexicoCity => 'Mexico City Time';

  @override
  String get settingsUiTimeZoneTijuana => 'Tijuana Time';

  @override
  String get settingsUiTimeZoneTokyo => 'Tokyo Time (Japan)';

  @override
  String get settingsUiTimeZoneHongKong => 'Hong Kong Time';

  @override
  String get settingsUiTimeZoneSingapore => 'Singapore Time';

  @override
  String get settingsUiTimeZoneNewYork => 'New York Time (Eastern)';

  @override
  String get settingsUiTimeZoneLosAngeles => 'Los Angeles Time (Pacific)';

  @override
  String get settingsUiTimeZoneLondon => 'London Time';

  @override
  String get settingsUiTimeZoneParis => 'Paris Time (Central Europe)';

  @override
  String get settingsUiTimeZoneSydney => 'Sydney Time (Eastern Australia)';

  @override
  String get settingsUiNavigationBannerMessage =>
      'The bottom navigation bar displays up to 5 tabs. \"Me\" is pinned. Widgets can be hidden and accessed from the \"Me\" tab.';

  @override
  String settingsUiMaxTabsConstraint(int max) {
    return 'Max $max tabs allowed';
  }

  @override
  String get settingsUiNavigationHiddenAtLimit =>
      'Limit reached, hide another tab first';

  @override
  String settingsUiNavigationMoveUp(String label) {
    return 'Move $label up';
  }

  @override
  String settingsUiNavigationMoveDown(String label) {
    return 'Move $label down';
  }

  @override
  String get settingsUiSelectOption => 'Select Option';

  @override
  String get settingsUiSelectFirstDay => 'First Day of Week';

  @override
  String get settingsUiSelectDateFormat => 'Date Format';

  @override
  String get settingsUiSelectTimeZone => 'App Time Zone';

  @override
  String get settingsUiSelectDefaultTab => 'Default Startup Tab';

  @override
  String get settingsUiSelectAutoLock => 'Auto-Lock Timeout';

  @override
  String settingsUiAutoLockMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String settingsUiAutoLockAfter(int minutes) {
    return 'Lock after $minutes min in background';
  }

  @override
  String habitCopyWeekGoal(int target, String unit) {
    return 'Weekly goal: $target $unit/week';
  }

  @override
  String habitCopyMonthGoal(int target, String unit) {
    return 'Monthly goal: $target $unit/month';
  }

  @override
  String get habitCopyActionEnd => 'End';

  @override
  String get habitCopyDeleteConfirmTitle => 'Delete habit?';

  @override
  String habitCopyDeleteConfirmContent(String habitName) {
    return 'This habit and its records will be permanently deleted.';
  }

  @override
  String get habitCopyEndConfirmTitle => 'End habit?';

  @override
  String habitCopyEndConfirmContent(String habitName) {
    return 'End \"$habitName\"? Past history will be preserved.';
  }

  @override
  String get habitCopyEndHabitAction => 'End';

  @override
  String get habitCopyDeleteHabitAction => 'Delete';

  @override
  String get habitCopyMoreActions => 'More';

  @override
  String get habitCopyEndedFeedback => 'Habit ended, history preserved';

  @override
  String get habitCopyDeletedFeedback => 'Habit deleted';

  @override
  String get habitCopySaveSuccess => 'Habit saved';

  @override
  String get habitCopyCheckInFailedWithRetry =>
      'Failed to record check-in. Please try again.';

  @override
  String get habitCopyUndoFailedWithRetry =>
      'Failed to undo check-in. Please try again.';

  @override
  String get habitCopySaveFailedWithRetry =>
      'Failed to save habit. Please try again.';

  @override
  String get habitCopyActionFailedWithRetry =>
      'Action failed. Please try again.';

  @override
  String get habitCopyNameRequired => 'Please enter a habit name';

  @override
  String get habitCopyDailyTargetInvalid => 'Daily target must be at least 1';

  @override
  String get habitCopyReminderSchedulerMissing =>
      'Reminder scheduler is not initialized. Please reopen the app before saving reminders.';

  @override
  String get habitCopyNotificationsNotGranted =>
      'Notifications not granted. Habit reminders will not sound or pop up';

  @override
  String get habitCopyReminderPermissionError =>
      'Notification permission is required to set reminders.';

  @override
  String get habitCopyReminderRegisterFailed => 'Failed to schedule reminder';

  @override
  String habitCopyReminderSyncWarning(String issueText) {
    return 'Habit saved, but reminders not synced: $issueText';
  }

  @override
  String habitCopyPeriodGoalReached(String habitName, String periodLabel) {
    return '\"$habitName\" $periodLabel goal reached';
  }

  @override
  String habitCopySingleSessionGoalReached(String habitName) {
    return '\"$habitName\" single session goal reached today';
  }

  @override
  String habitCopyCheckInSuccessNegative(String habitName) {
    return 'Recorded once for \"$habitName\"';
  }

  @override
  String habitCopyDateRecordFeedback(String habitName) {
    return 'Recorded for \"$habitName\"';
  }

  @override
  String habitCopyDateUndoFeedback(String habitName) {
    return 'Check-in undone for \"$habitName\"';
  }

  @override
  String get habitCopyUnitCup => 'cup';

  @override
  String get habitCopyUnitCups => 'cups';

  @override
  String get habitCopyUnitTime => 'time';

  @override
  String habitCopyMeasuredCount(int count, String unit) {
    return '$count $unit';
  }

  @override
  String habitCopyCountWithFlexProgress(
    String measuredCount,
    String flexProgressLabel,
  ) {
    return '$measuredCount · $flexProgressLabel';
  }

  @override
  String habitCopyCountRecorded(String measuredCount) {
    return 'Recorded $measuredCount';
  }

  @override
  String habitCopyCountRatio(
    String measuredCount,
    int target,
    String targetUnit,
  ) {
    return '$measuredCount / $target $targetUnit';
  }

  @override
  String habitCopyCheckInSuccessStandardReached(String habitName) {
    return '\"$habitName\" goal reached today';
  }

  @override
  String habitCopyCheckInSuccessStandardProgress(
    String habitName,
    int count,
    int target,
  ) {
    return 'Checked in \"$habitName\" $count/$target';
  }

  @override
  String get habitCopyPeriodFallback => 'Period';

  @override
  String habitCopyCheckInSuccessFlexProgress(
    String habitName,
    String flexLabel,
  ) {
    return 'Checked in \"$habitName\" $flexLabel';
  }

  @override
  String get settingsUiAutoArchiveDayOne => '1 day';

  @override
  String settingsUiAutoArchiveDayMany(int days) {
    return '$days days';
  }

  @override
  String get settingsUiAutoArchiveAfterOneDay => 'Auto-hide after 1 day';

  @override
  String settingsUiAutoArchiveAfterDays(int days) {
    return 'Auto-hide after $days days';
  }

  @override
  String settingsUiFollowingSystemTimeZone(String timeZoneName) {
    return 'Follow phone: $timeZoneName';
  }
}
