import 'package:duoyi/services/alarm_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

class _UninitializedWebPlugin extends Fake
    implements FlutterLocalNotificationsPlugin {
  late final String _uninitializedField;

  Never _failUninitialized() {
    throw _uninitializedField;
  }

  @override
  Future<bool?> initialize(
    InitializationSettings initializationSettings, {
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async => _failUninitialized();

  @override
  Future<NotificationAppLaunchDetails?>
  getNotificationAppLaunchDetails() async => _failUninitialized();

  @override
  Future<void> cancel(int id, {String? tag}) async => _failUninitialized();

  @override
  Future<void> cancelAll() async => _failUninitialized();

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async =>
      _failUninitialized();

  @override
  Future<void> show(
    int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails, {
    String? payload,
  }) async => _failUninitialized();

  @override
  Future<void> zonedSchedule(
    int id,
    String? title,
    String? body,
    tz.TZDateTime scheduledDate,
    NotificationDetails notificationDetails, {
    required AndroidScheduleMode androidScheduleMode,
    required UILocalNotificationDateInterpretation
    uiLocalNotificationDateInterpretation,
    DateTimeComponents? matchDateTimeComponents,
    String? payload,
  }) async => _failUninitialized();
}

void main() {
  late bool? originalWebOverride;

  setUp(() {
    originalWebOverride = AlarmService.debugIsWebOverride;
    AlarmService.debugIsWebOverride = true;
  });

  tearDown(() {
    AlarmService.debugIsWebOverride = originalWebOverride;
  });

  test('AlarmService skips uninitialized plugin on web', () async {
    final alarm = AlarmService.forTesting(
      plugin: _UninitializedWebPlugin(),
      initialized: false,
    );

    await alarm.init();
    await alarm.initForLaunchPayload();
    await alarm.cancel(42);
    await alarm.cancelAll();
    expect(await alarm.pendingIds(), isEmpty);
    await alarm.scheduleFullScreen(
      id: 42,
      title: 'Title',
      body: 'Body',
      when: DateTime.now().add(const Duration(minutes: 5)),
    );
    await alarm.scheduleDailyFullScreen(
      id: 43,
      title: 'Title',
      body: 'Body',
      hour: 9,
      minute: 0,
    );
    await alarm.showFullScreenTest();
    expect(await alarm.notificationChannelIds(), isEmpty);
    expect(await alarm.hasExactAlarmPermission(), isTrue);
    expect(await alarm.requestExactAlarmPermission(), isTrue);
    expect(await alarm.hasFullScreenIntentPermission(), isTrue);
    expect(await alarm.requestFullScreenIntentPermission(), isTrue);
    expect(alarm.lastScheduleIssue, isNull);
  });
}
