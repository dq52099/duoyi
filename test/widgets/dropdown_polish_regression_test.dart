import 'dart:convert';

import 'package:duoyi/core/account_ui_copy.dart';
import 'package:duoyi/core/app_brand.dart';
import 'package:duoyi/core/design_tokens.dart';
import 'package:duoyi/core/i18n.dart';
import 'package:duoyi/models/pomodoro.dart';
import 'package:duoyi/services/ai_service.dart';
import 'package:duoyi/services/api_client.dart';
import 'package:duoyi/services/permission_health_service.dart';
import 'package:duoyi/widgets/empty_state.dart';
import 'package:duoyi/widgets/notification_health_card.dart';
import 'package:duoyi/widgets/pomodoro_session_card.dart';
import 'package:duoyi/widgets/pomodoro_timer_ring.dart';
import 'package:duoyi/widgets/surface_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  tearDown(() {
    I18n.setLocale(AppLocale.zh);
    PomodoroTimerRing.clearCachesForTest();
  });

  testWidgets(
    'AppCompactDropdown caps long menu height <= 340 and auto-scrolls to selected item',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      int selected = 150;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppBrands.defaultBrand.theme,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: AppCompactDropdown<int>(
                  value: selected,
                  width: 96,
                  items: [
                    for (var i = 1; i <= 200; i++)
                      DropdownMenuItem<int>(value: i, child: Text('$i')),
                  ],
                  onChanged: (value) {
                    if (value != null) selected = value;
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(AppCompactDropdown<int>));
      await tester.pumpAndSettle();

      final menuItem = find.byWidgetPredicate(
        (widget) => widget is PopupMenuItem<int>,
      );
      expect(menuItem, findsWidgets);

      final menuMaterial = find
          .ancestor(of: menuItem.first, matching: find.byType(Material))
          .first;
      final menuRect = tester.getRect(menuMaterial);
      expect(menuRect.height, lessThanOrEqualTo(340.0));

      final selectedFinder = find.descendant(
        of: menuItem,
        matching: find.text('150'),
      );
      expect(selectedFinder, findsOneWidget);
      final selectedRect = tester.getRect(selectedFinder);
      expect(selectedRect.top, greaterThanOrEqualTo(menuRect.top - 1));
      expect(selectedRect.bottom, lessThanOrEqualTo(menuRect.bottom + 1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AppCompactDropdown expands menu width for non-numeric choices without wrapping at 84px',
    (tester) async {
      tester.view.physicalSize = const Size(420, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const longChoice = '系统通知与提醒渠道设置';
      var selected = 'short';

      await tester.pumpWidget(
        MaterialApp(
          theme: AppBrands.defaultBrand.theme,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: AppCompactDropdown<String>(
                  value: selected,
                  width: 96,
                  items: const [
                    DropdownMenuItem(value: 'short', child: Text('短项')),
                    DropdownMenuItem(value: 'long', child: Text(longChoice)),
                  ],
                  onChanged: (value) {
                    if (value != null) selected = value;
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(AppCompactDropdown<String>));
      await tester.pumpAndSettle();

      final menuItem = find.byWidgetPredicate(
        (w) => w is PopupMenuItem<String>,
      );
      final optionFinder = find.descendant(
        of: menuItem,
        matching: find.text(longChoice),
      );
      expect(optionFinder, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: optionFinder, matching: find.byType(RichText)),
      );
      final painter = TextPainter(
        text: paragraph.text,
        textDirection: paragraph.textDirection,
        textScaler: paragraph.textScaler,
      )..layout();
      expect(paragraph.size.width, greaterThanOrEqualTo(painter.width - 0.5));
      expect(
        paragraph.size.height,
        lessThanOrEqualTo(painter.height * 1.25),
        reason: 'Non-numeric option must stay single-line instead of wrapping at 84px',
      );
      painter.dispose();

      final menuMaterial = find
          .ancestor(of: menuItem.first, matching: find.byType(Material))
          .first;
      expect(tester.getSize(menuMaterial).width, greaterThan(140));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AppDropdownField caps menu width <= 420 in wide desktop forms, uses 18px icon, and wires borderRadius/dropdownColor/initialValue',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var value = 'a';
      const customBg = Color(0xFFF3F6FA);
      final customRadius = BorderRadius.circular(14);
      late StateSetter outerSetState;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppBrands.defaultBrand.theme,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                outerSetState = setState;
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: SizedBox(
                    width: 900,
                    child: AppDropdownField<String>(
                      initialValue: value,
                      borderRadius: customRadius,
                      dropdownColor: customBg,
                      labelText: '优先级',
                      items: const [
                        DropdownMenuItem(value: 'a', child: Text('高优先级')),
                        DropdownMenuItem(value: 'b', child: Text('中优先级')),
                        DropdownMenuItem(value: 'c', child: Text('低优先级')),
                      ],
                      onChanged: (next) {
                        if (next != null) value = next;
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final chevron = tester.widget<Icon>(
        find.descendant(
          of: find.byType(AppDropdownField<String>),
          matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
        ),
      );
      expect(chevron.size, 18.0);

      final decorator = tester.widget<InputDecorator>(
        find.byType(InputDecorator),
      );
      expect(
        (decorator.decoration.enabledBorder! as OutlineInputBorder).borderRadius,
        customRadius,
      );

      outerSetState(() => value = 'c');
      await tester.pumpAndSettle();
      expect(find.text('低优先级'), findsOneWidget);

      await tester.tap(find.byType(AppDropdownField<String>));
      await tester.pumpAndSettle();

      final menuItem = find.byWidgetPredicate(
        (widget) => widget is PopupMenuItem<String>,
      );
      final menuMaterial = tester.widget<Material>(
        find.ancestor(of: menuItem.first, matching: find.byType(Material)).first,
      );
      expect(menuMaterial.color, customBg);

      final menuRect = tester.getRect(
        find.ancestor(of: menuItem.first, matching: find.byType(Material)).first,
      );
      expect(menuRect.width, lessThanOrEqualTo(420.0));
      expect(menuRect.height, lessThanOrEqualTo(340.0));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Right-aligned AppCompactDropdown stays within viewport bounds',
    (tester) async {
      tester.view.physicalSize = const Size(390, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppBrands.defaultBrand.theme,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: AppCompactDropdown<String>(
                  value: 'one',
                  width: 80,
                  items: const [
                    DropdownMenuItem(value: 'one', child: Text('500 条')),
                    DropdownMenuItem(
                      value: 'two',
                      child: Text('保留最近 1000 条系统通知'),
                    ),
                  ],
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(AppCompactDropdown<String>));
      await tester.pumpAndSettle();

      final menuMaterial = find
          .ancestor(
            of: find.byWidgetPredicate((w) => w is PopupMenuItem<String>).first,
            matching: find.byType(Material),
          )
          .first;
      final menuRect = tester.getRect(menuMaterial);
      expect(menuRect.left, greaterThanOrEqualTo(0));
      expect(menuRect.right, lessThanOrEqualTo(390));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AppSurfaceStyle.ios cards stay borderless while EmptyState uses 0.5px hairline borders',
    (tester) async {
      final iosBorder = AppSurfaceStyle.ios.cardBorder!;
      expect(iosBorder, const Border());
      expect(iosBorder.top.width, 0.0);

      final glassBorder = AppSurfaceStyle.liquidGlass.cardBorder!;
      expect(glassBorder.top.width, 0.55);

      final defaultTheme = AppBrands.defaultBrand.theme;
      final cardShape =
          defaultTheme.cardTheme.shape! as RoundedRectangleBorder;
      expect(cardShape.side, iosBorder.top);
      expect(cardShape.side.width, 0.0);

      final expectedEmptyBorder = Border.all(
        color: defaultTheme.colorScheme.outlineVariant.withValues(alpha: 0.24),
        width: 0.5,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: defaultTheme,
          home: const Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: EmptyState(
                    icon: Icons.inbox_outlined,
                    message: 'Standalone empty',
                  ),
                ),
                Expanded(
                  child: EmptyState(
                    icon: Icons.inbox_outlined,
                    message: 'Embedded empty',
                    embedded: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cardInk = tester.widget<Ink>(
        find
            .descendant(
              of: find.byType(AppSurfaceCard),
              matching: find.byType(Ink),
            )
            .first,
      );
      final standaloneDecoration = cardInk.decoration! as BoxDecoration;
      expect(standaloneDecoration.border, expectedEmptyBorder);
      expect(
        standaloneDecoration.borderRadius,
        BorderRadius.circular(DesignTokens.radiusCardIos),
      );

      final embeddedContainer = tester.widget<Container>(
        find.descendant(
          of: find.byWidgetPredicate((w) => w is EmptyState && w.embedded),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration! as BoxDecoration).color ==
                    defaultTheme.colorScheme.surfaceContainerLow,
          ),
        ),
      );
      final embeddedDecoration = embeddedContainer.decoration! as BoxDecoration;
      expect(embeddedDecoration.border, expectedEmptyBorder);
      expect(
        embeddedDecoration.borderRadius,
        BorderRadius.circular(DesignTokens.radiusCardIos),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PomodoroTimerRingBackdrop tames shadows and PomodoroSessionCard uses blue focus badge',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppBrands.defaultBrand.theme,
          home: Scaffold(
            body: Column(
              children: [
                const PomodoroTimerRingBackdrop(
                  size: 172,
                  color: DesignTokens.defaultPrimary,
                ),
                PomodoroSessionCard(
                  session: PomodoroSession(
                    id: 'focus-1',
                    startTime: DateTime(2026, 10, 23, 10, 30),
                    endTime: DateTime(2026, 10, 23, 10, 55),
                    durationSeconds: 1500,
                    type: PomodoroType.focus,
                    taskName: 'Focus block',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final decoratedBox = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(PomodoroTimerRingBackdrop),
          matching: find.byType(DecoratedBox),
        ),
      );
      final decoration = decoratedBox.decoration as BoxDecoration;
      final shadows = decoration.boxShadow!;
      expect(shadows, isNotEmpty);
      for (final shadow in shadows) {
        expect(shadow.spreadRadius, 0);
        expect(shadow.blurRadius, lessThanOrEqualTo(14));
        expect(shadow.color.a, lessThanOrEqualTo(0.11));
      }

      final focusIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byType(PomodoroSessionCard),
          matching: find.byIcon(Icons.timer),
        ),
      );
      expect(focusIcon.color, DesignTokens.defaultPrimary);
      expect(tester.takeException(), isNull);
    },
  );

  test('AiService and AccountUiCopy unwrap AI auth and upstream errors cleanly', () async {
    final unauthService = AiService();
    addTearDown(unauthService.dispose);
    unauthService.attachClient(
      ApiClient(
        baseUrl: 'https://duoyi.test',
        httpClient: MockClient((_) async => fail('Should fail before HTTP without token')),
      ),
    );
    unauthService.updateFromServerConfig({'ai_enabled': true});

    Object? missingTokenError;
    try {
      await unauthService.testConnection();
    } catch (e) {
      missingTokenError = e;
    }
    expect(missingTokenError, isA<AiException>());
    I18n.setLocale(AppLocale.zh);
    expect(
      AccountUiCopy.formatError(missingTokenError),
      '请先登录账号后再使用 AI 功能',
    );
    I18n.setLocale(AppLocale.en);
    expect(
      AccountUiCopy.formatError(missingTokenError),
      'Please log in before using AI features.',
    );

    final expiredAuthService = AiService();
    addTearDown(expiredAuthService.dispose);
    expiredAuthService.attachClient(
      ApiClient(
        baseUrl: 'https://duoyi.test',
        token: 'expired-token',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({'detail': 'Invalid or expired token'}),
            401,
            headers: const {'content-type': 'application/json'},
          ),
        ),
      ),
    );
    expiredAuthService.updateFromServerConfig({'ai_enabled': true});

    Object? expiredTokenError;
    try {
      await expiredAuthService.testConnection();
    } catch (e) {
      expiredTokenError = e;
    }
    expect(expiredTokenError, isA<AiException>());
    I18n.setLocale(AppLocale.zh);
    expect(AccountUiCopy.formatError(expiredTokenError), '登录状态已失效，请重新登录');
    I18n.setLocale(AppLocale.en);
    expect(
      AccountUiCopy.formatError(expiredTokenError),
      'Session expired. Please log in again.',
    );

    final upstreamAuthService = AiService();
    addTearDown(upstreamAuthService.dispose);
    upstreamAuthService.attachClient(
      ApiClient(
        baseUrl: 'https://duoyi.test',
        token: 'user-token',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({'detail': '上游错误: invalid api key'}),
            401,
            headers: const {'content-type': 'application/json'},
          ),
        ),
      ),
    );
    upstreamAuthService.updateFromServerConfig({'ai_enabled': true});

    Object? apiKeyError;
    try {
      await upstreamAuthService.testConnection();
    } catch (e) {
      apiKeyError = e;
    }
    expect(apiKeyError, isA<AiException>());
    I18n.setLocale(AppLocale.zh);
    expect(AccountUiCopy.formatError(apiKeyError), 'AI 密钥无效或没有模型权限');
    I18n.setLocale(AppLocale.en);
    expect(
      AccountUiCopy.formatError(apiKeyError),
      'AI API key is invalid or lacks model access.',
    );
  });

  testWidgets('NotificationHealthCard channel popup menu opens cleanly', (tester) async {
    final opened = <String>[];
    final report = NotificationHealthReport(
      notificationGranted: true,
      exactAlarmGranted: true,
      fullScreenIntentGranted: true,
      channelIds: const <String>{},
      androidDevice: null,
      isAndroid: true,
      isIOS: false,
      checkedAt: DateTime(2026, 5, 10, 10, 20),
      checks: const [
        PermissionHealthCheck(
          id: 'notification_channel_sound',
          title: '渠道声音',
          subtitle: '已静音',
          status: PermissionHealthStatus.warning,
          action: PermissionHealthAction.openAppSettings,
          actionLabel: '渠道设置',
          actionChannelIds: [
            'duoyi_general_alerts_v18',
            'duoyi_alarm_fullscreen_v18',
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppBrands.defaultBrand.theme,
        home: Scaffold(
          body: NotificationHealthCard(
            report: report,
            pendingCount: 0,
            onRefresh: () {},
            onOpenSystemSettings: () {},
            onOpenNotificationChannelSettings: opened.add,
            onSendTest: () {},
            onSendStrongTest: () {},
            onClearPending: () {},
            onRequestNotificationPermission: () {},
            onRequestExactAlarmPermission: () {},
            onRequestFullScreenIntentPermission: () {},
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pumpAndSettle();
    expect(find.text('通知提醒渠道'), findsOneWidget);
    expect(find.text('强提醒渠道'), findsOneWidget);
    await tester.tap(find.text('通知提醒渠道'));
    await tester.pumpAndSettle();
    expect(opened, ['duoyi_general_alerts_v18']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'AppDropdownField inside showAppModalSheet opens via pointer and SemanticsAction.tap and updates selection cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final semantics = tester.ensureSemantics();
      try {
        var selected = 'focus';
        await tester.pumpWidget(
          MaterialApp(
            theme: AppBrands.defaultBrand.theme,
            home: Scaffold(
              body: Row(
                children: [
                  const SizedBox(width: 240),
                  Expanded(
                    child: Navigator(
                      onGenerateRoute: (_) => MaterialPageRoute<void>(
                        builder: (routeContext) => Scaffold(
                          body: Center(
                            child: FilledButton(
                              onPressed: () {
                                showAppModalSheet<void>(
                                  context: routeContext,
                                  builder: (_) => StatefulBuilder(
                                    builder: (sheetCtx, setSheetState) {
                                      return AppModalSheet(
                                        title: 'Add time entry',
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            TextField(
                                              autofocus: true,
                                              decoration: const InputDecoration(
                                                labelText: 'Title',
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            Row(
                                              children: [
                                                const Spacer(),
                                                SizedBox(
                                                  width: 420,
                                                  child: AppDropdownField<String>(
                                                    initialValue: selected,
                                                    labelText: 'Category',
                                                    prefixIcon: const Icon(
                                                      Icons.label_outline,
                                                      size: 20,
                                                    ),
                                                    items: const [
                                                      DropdownMenuItem(
                                                        value: 'focus',
                                                        child: Text('Focus'),
                                                      ),
                                                      DropdownMenuItem(
                                                        value: 'task',
                                                        child: Text('Task'),
                                                      ),
                                                      DropdownMenuItem(
                                                        value: 'study',
                                                        child: Text('Study'),
                                                      ),
                                                    ],
                                                    onChanged: (next) {
                                                      if (next != null) {
                                                        setSheetState(
                                                          () => selected = next,
                                                        );
                                                      }
                                                    },
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                );
                              },
                              child: const Text('Open nested modal'),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open nested modal'));
        await tester.pumpAndSettle();

        final dropdownFinder = find.byType(AppDropdownField<String>);
        expect(dropdownFinder, findsOneWidget);

        final semanticsNodeBefore = tester.getSemantics(dropdownFinder);
        expect(
          semanticsNodeBefore,
          isSemantics(
            isButton: true,
            hasTapAction: true,
            hasEnabledState: true,
            isEnabled: true,
            hasExpandedState: true,
            isExpanded: false,
          ),
        );

        // 1. Open via pointer tap (mouse / touch path).
        await tester.tap(dropdownFinder);
        for (
          var i = 0;
          i < 40 &&
              find
                  .byWidgetPredicate((w) => w is PopupMenuItem<String>)
                  .evaluate()
                  .isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 32));
        }
        await tester.pumpAndSettle();

        final menuItem = find.byWidgetPredicate(
          (widget) => widget is PopupMenuItem<String>,
        );
        expect(menuItem, findsNWidgets(3));
        final menuRect = tester.getRect(
          find
              .ancestor(of: menuItem.first, matching: find.byType(Material))
              .first,
        );
        expect(menuRect.width, greaterThanOrEqualTo(360.0));
        expect(menuRect.width, lessThanOrEqualTo(420.0));

        await tester.tap(find.text('Task'));
        await tester.pumpAndSettle();
        expect(selected, 'task');
        expect(find.text('Task'), findsOneWidget);

        // 2. Open via SemanticsAction.tap (Flutter Web semantics / assistive click path).
        final semanticsNodeAfter = tester.getSemantics(dropdownFinder);
        semanticsNodeAfter.owner!.performAction(
          semanticsNodeAfter.id,
          SemanticsAction.tap,
        );
        for (
          var i = 0;
          i < 40 &&
              find
                  .byWidgetPredicate((w) => w is PopupMenuItem<String>)
                  .evaluate()
                  .isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 32));
        }
        await tester.pumpAndSettle();

        expect(menuItem, findsNWidgets(3));
        await tester.tap(find.text('Study'));
        await tester.pumpAndSettle();
        expect(selected, 'study');
        expect(
          tester.getSemantics(dropdownFinder),
          isSemantics(
            isButton: true,
            hasTapAction: true,
            hasExpandedState: true,
            isExpanded: false,
          ),
        );
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );
}
