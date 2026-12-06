import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:duoyi/core/i18n.dart';
import 'package:duoyi/core/i18n_date_format.dart';
import 'package:duoyi/providers/auth_provider.dart';
import 'package:duoyi/providers/cloud_sync_provider.dart';
import 'package:duoyi/providers/sync_status_presenter.dart';
import 'package:duoyi/services/api_client.dart';
import 'package:duoyi/widgets/sync_status_card.dart';

Widget _wrap(
  SyncStatusController? controller, {
  CloudSyncProvider? cloud,
  AuthProvider? auth,
  Future<void> Function()? onManualSync,
  bool? isLoggedInOverride,
}) {
  final child = MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: SyncStatusCard(
          onManualSync: onManualSync,
          isLoggedInOverride: isLoggedInOverride,
        ),
      ),
    ),
  );
  final providers = [
    if (controller != null)
      ChangeNotifierProvider<SyncStatusController>.value(value: controller),
    if (cloud != null)
      ChangeNotifierProvider<CloudSyncProvider>.value(value: cloud),
    if (auth != null) ChangeNotifierProvider<AuthProvider>.value(value: auth),
  ];
  if (providers.isEmpty) return child;
  return MultiProvider(providers: providers, child: child);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    I18n.setLocale(AppLocale.zh);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() => I18n.setLocale(AppLocale.zh));

  test('SyncStatusController 转发底层 provider 的状态通知', () async {
    final cloud = CloudSyncProvider();
    var notifications = 0;
    final controller = SyncStatusController(source: cloud)
      ..addListener(() => notifications++);

    expect(controller.lastError, isNull);
    expect(controller.hasEverSynced, isFalse);

    // 未登录只更新可用性状态，不伪装成同步失败；通知仍应转发。
    await cloud.syncNow();
    await Future<void>.delayed(Duration.zero);
    expect(notifications, greaterThan(0));
    expect(controller.lastError, isNull);
    expect(cloud.syncUnavailableStatus, contains('未登录'));

    controller.dispose();
    cloud.dispose();
  });

  testWidgets('controller 未注入时整卡兜底为空', (tester) async {
    await tester.pumpWidget(_wrap(null));
    await tester.pump();
    expect(find.byKey(const ValueKey('sync_status_card')), findsNothing);
  });

  testWidgets('从未同步：未登录时显示精简状态且不展示手动同步按钮', (tester) async {
    final cloud = CloudSyncProvider();
    final controller = SyncStatusController(source: cloud);
    final auth = AuthProvider(initialState: const AuthState());
    try {
      await tester.pumpWidget(_wrap(controller, cloud: cloud, auth: auth));
      await tester.pump();

      expect(controller.hasEverSynced, isFalse);
      expect(
        find.text(
          '${I18n.tr('sync.status.title')} · ${I18n.tr('sync.state.never')}',
        ),
        findsOneWidget,
      );
      expect(find.text(I18n.tr('sync.state.never_hint')), findsNothing);
      expect(
        find.byKey(const ValueKey('sync_status_card_sync_button')),
        findsNothing,
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      auth.dispose();
      controller.dispose();
      cloud.dispose();
    }
  });

  testWidgets('已同步：展示精简同步时间与“刚刚”，登录后提供 >=44x44 立即同步按钮', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'sync_last_time': '2026-06-07T12:00:00.000Z',
    });
    var syncHit = false;
    final release = Completer<http.Response>();
    final mockClient = MockClient((request) async {
      if (request.url.path == '/api/sync') {
        syncHit = true;
      }
      return release.future;
    });
    final apiClient = ApiClient(
      baseUrl: 'https://duoyi.test',
      token: 'test-token',
      httpClient: mockClient,
    );
    final cloud = CloudSyncProvider();
    cloud.apiClientGetter = () => apiClient;
    cloud.serverConfigGetter = () => <String, dynamic>{'backup_enabled': true};
    await cloud.loadFromStorage();
    final controller = SyncStatusController(source: cloud);
    final auth = AuthProvider(
      initialState: const AuthState(token: 'test-token', username: 'tester'),
      client: apiClient,
    );
    try {
      final justNowClock = Clock.fixed(
        DateTime.parse('2026-06-07T12:00:25.000Z'),
      );
      await withClock(justNowClock, () async {
        await tester.pumpWidget(_wrap(controller, cloud: cloud, auth: auth));
        await tester.pump();
        expect(
          find.text(
            '${I18n.tr('sync.status.title')} · ${I18n.tr('sync.state.synced')} · 刚刚',
          ),
          findsOneWidget,
        );
      });

      await tester.pumpWidget(_wrap(controller, cloud: cloud, auth: auth));
      await tester.pump();

      expect(controller.hasEverSynced, isTrue);
      expect(
        find.text(
          '${I18n.tr('sync.status.title')} · ${I18n.tr('sync.state.synced')} · '
          '${I18nDateFormat.shortDateTime(controller.lastSync.toLocal())}',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('sync_status_card_pending_badge')),
        findsNothing,
      );

      final buttonFinder = find.byKey(
        const ValueKey('sync_status_card_sync_button'),
      );
      expect(buttonFinder, findsOneWidget);
      expect(find.text('立即同步'), findsOneWidget);
      final buttonSize = tester.getSize(buttonFinder);
      expect(buttonSize.width, greaterThanOrEqualTo(44));
      expect(buttonSize.height, greaterThanOrEqualTo(44));

      await tester.tap(buttonFinder);
      for (var i = 0; i < 50 && !syncHit; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pump();
      expect(syncHit, isTrue);
      expect(controller.isSyncing, isTrue);
      expect(
        find.byKey(const ValueKey('sync_status_card_sync_button')),
        findsNothing,
      );
    } finally {
      if (!release.isCompleted) {
        release.complete(http.Response('{"detail":"fixture released"}', 500));
      }
      for (var i = 0; i < 50 && controller.isSyncing; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      auth.dispose();
      controller.dispose();
      cloud.dispose();
      mockClient.close();
    }
  });

  testWidgets('有本地改动未同步：显示待同步角标', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'sync_last_time': '2026-06-07T12:00:00.000Z',
      'sync_pending_local_changes': true,
    });
    final cloud = CloudSyncProvider();
    await cloud.loadFromStorage();
    final controller = SyncStatusController(source: cloud);
    try {
      await tester.pumpWidget(_wrap(controller, cloud: cloud));
      await tester.pump();

      expect(controller.hasPendingChanges, isTrue);
      expect(find.text(I18n.tr('sync.pending_badge')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('sync_status_card_pending_badge')),
        findsOneWidget,
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      cloud.dispose();
    }
  });

  testWidgets('同步中：渲染旋转图标与正在同步文案，且隐藏手动同步按钮', (tester) async {
    final cloud = CloudSyncProvider();
    // 保持请求、状态持久化与收尾都在同一个 fake-async zone。
    var mockHit = false;
    final release = Completer<http.Response>();
    final mockClient = MockClient((request) async {
      if (request.url.path == '/api/sync') mockHit = true;
      return release.future;
    });
    final client = ApiClient(
      baseUrl: 'https://duoyi.test',
      token: 'test-token',
      httpClient: mockClient,
    );
    cloud.apiClientGetter = () => client;
    cloud.serverConfigGetter = () => <String, dynamic>{'backup_enabled': true};
    final controller = SyncStatusController(source: cloud);
    final auth = AuthProvider(
      initialState: const AuthState(token: 'test-token', username: 'tester'),
      client: client,
    );

    Future<void>? sync;
    try {
      await tester.pumpWidget(_wrap(controller, cloud: cloud, auth: auth));
      await tester.pump();
      // 卡片初始为"尚未同步"态，登录后展示立即同步按钮。
      expect(
        find.text(
          '${I18n.tr('sync.status.title')} · ${I18n.tr('sync.state.never')}',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('sync_status_card_sync_button')),
        findsOneWidget,
      );

      sync = cloud.syncNow();
      for (var i = 0; i < 50 && !mockHit; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pump();

      expect(mockHit, isTrue, reason: '同步请求应已到达 mock 客户端并保持阻塞');
      expect(controller.isSyncing, isTrue);
      expect(
        find.text(
          '${I18n.tr('sync.status.title')} · ${I18n.tr('sync.state.syncing')}',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('sync_status_card_spinner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('sync_status_card_sync_button')),
        findsNothing,
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      release.complete(http.Response('{"detail":"fixture released"}', 500));
      if (sync != null) await sync;
      auth.dispose();
      controller.dispose();
      cloud.dispose();
      mockClient.close();
    }
  });

  testWidgets('失败：显示同步异常与失败原因，登录后可点击立即同步重试', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'sync_pending_local_changes': true,
    });
    final cloud = CloudSyncProvider();
    // 有真实待上传改动时的请求失败才进入失败态；关闭备份属于不可用状态。
    final mockClient = MockClient(
      (request) async => http.Response(
        '{"detail":"local upload failed"}',
        500,
        headers: <String, String>{'content-type': 'application/json'},
      ),
    );
    final client = ApiClient(
      baseUrl: 'https://duoyi.test',
      token: 'test-token',
      httpClient: mockClient,
    );
    cloud.apiClientGetter = () => client;
    cloud.serverConfigGetter = () => <String, dynamic>{'backup_enabled': true};
    final controller = SyncStatusController(source: cloud);
    final auth = AuthProvider(
      initialState: const AuthState(token: 'test-token', username: 'tester'),
      client: client,
    );
    try {
      await cloud.loadFromStorage();
      await cloud.syncNow();
      expect(cloud.lastError, '云同步暂不可用，请稍后重试或联系管理员');
      expect(cloud.lastError, isNot(contains('local upload failed')));
      expect(cloud.hasPendingChanges, isTrue);

      await tester.pumpWidget(_wrap(controller, cloud: cloud, auth: auth));
      await tester.pump();

      expect(
        find.text('${I18n.tr('sync.status.title')} · 同步异常'),
        findsOneWidget,
      );
      expect(find.text(cloud.lastError!), findsOneWidget);
      expect(find.text(I18n.tr('sync.state.auto_retry_hint')), findsNothing);
      expect(
        find.byKey(const ValueKey('sync_status_card_sync_button')),
        findsOneWidget,
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      auth.dispose();
      controller.dispose();
      cloud.dispose();
      mockClient.close();
    }
  });

  test('sync.* 词条 zh/en 双语存在且不回退', () {
    addTearDown(() => I18n.setLocale(AppLocale.zh));
    const keys = <String>[
      'sync.status.title',
      'sync.state.never',
      'sync.state.never_hint',
      'sync.state.syncing',
      'sync.state.synced',
      'sync.state.failed',
      'sync.state.auto_retry_hint',
      'sync.last_sync_prefix',
      'sync.pending_badge',
    ];
    I18n.setLocale(AppLocale.zh);
    for (final key in keys) {
      expect(I18n.tr(key), isNot(key), reason: '$key 缺少 zh 词条');
    }
    // en 缺失时 tr 会静默回退 zh，因此对 en 断言具体英文值。
    I18n.setLocale(AppLocale.en);
    const expectedEn = <String, String>{
      'sync.status.title': 'Cloud sync',
      'sync.state.never': 'Not synced yet',
      'sync.state.never_hint':
          'Sign in and enable cloud sync to back up your data automatically',
      'sync.state.syncing': 'Syncing…',
      'sync.state.synced': 'Synced',
      'sync.state.failed': 'Sync failed',
      'sync.state.auto_retry_hint':
          'Will retry automatically in the background',
      'sync.last_sync_prefix': 'Last synced ',
      'sync.pending_badge': 'Pending',
    };
    for (final key in keys) {
      expect(I18n.tr(key), expectedEn[key], reason: '$key 的 en 词条不符');
    }
  });
}
