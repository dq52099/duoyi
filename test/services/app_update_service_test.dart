import 'dart:convert';
import 'dart:io';

import 'package:duoyi/core/app_update_policy.dart';
import 'package:duoyi/core/app_update_ui_copy.dart';
import 'package:duoyi/core/i18n.dart';
import 'package:duoyi/services/api_client.dart';
import 'package:duoyi/services/app_update_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:test/test.dart';

void main() {
  setUp(() {
    I18n.setLocale(AppLocale.zh);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  tearDown(() => I18n.setLocale(AppLocale.zh));

  test('generated updater notices render both locales and sanitize errors', () {
    for (final kind in AppUpdateNoticeKind.values) {
      if (kind == AppUpdateNoticeKind.literal) continue;
      final notice = AppUpdateNotice(
        kind,
        version: '2.0.0',
        progress: 45,
        error: StateError('private URL token diagnostic'),
      );
      final zh = notice.render(locale: AppLocale.zh);
      final en = notice.render(locale: AppLocale.en);
      expect(zh, isNotEmpty, reason: kind.name);
      expect(en, isNotEmpty, reason: kind.name);
      expect(zh, isNot(en), reason: kind.name);
      expect(en, isNot(matches(RegExp(r'[\u3400-\u9fff]'))), reason: kind.name);
      expect(en, isNot(contains('private URL token diagnostic')));
      expect(zh, isNot(contains('private URL token diagnostic')));
      expect(I18n.current, AppLocale.zh);
    }
    const authored = '  项目 Aurora [说明](https://example.test/notes)\r\n  ';
    for (final locale in AppLocale.values) {
      expect(
        const AppUpdateNotice.literal(authored).render(locale: locale),
        authored,
      );
      expect(
        const AppUpdateNotice(
          AppUpdateNoticeKind.downloadFailed,
          error: ApiException('409: 用户提供的原因'),
        ).render(locale: locale),
        contains('用户提供的原因'),
      );
    }
  });

  for (final source in ['mobile', 'config', 'github']) {
    test(
      'authored $source release notes remain literal through locale changes',
      () async {
        const authored =
            '  ## 用户 release notes\r\n- [Link](https://example.test/notes)\r\n<!-- keep -->\n  ';
        const blockedReason = '  管理员：等待安装包\r\n保持原样  ';
        var requests = 0;
        final client = MockClient((request) async {
          requests++;
          Object? body;
          if (request.url.path == '/api/mobile/apps/duoyi/update' &&
              source == 'mobile') {
            body = {
              ..._mobileUpdatePayload(releaseNotes: authored),
              'force_update_blocked_reason': blockedReason,
            };
          } else if (request.url.path == '/api/config' && source == 'config') {
            body = {
              'api_contract_version': ApiClient.requiredApiContractVersion,
              'required_routes_hash': ApiClient.requiredApiContractRoutesHash,
              'latest_version': '2.0.0',
              'update_download_url': 'https://cdn.duoyi.test/duoyi-2.0.0.apk',
              'update_notes': authored,
              'force_update_required': true,
            };
          } else if (request.url.path.contains('/releases/latest') &&
              source == 'github') {
            body = {'tag_name': 'v2.0.0', 'body': authored, 'assets': []};
          }
          return body == null
              ? http.Response('{}', 404)
              : http.Response.bytes(utf8.encode(json.encode(body)), 200);
        });
        addTearDown(client.close);
        final service = AppUpdateService(
          repo: 'dq52099/duoyi',
          currentVersion: '1.1.9',
          backendBaseUrl: 'https://duoyi.test',
          httpClient: client,
        );
        addTearDown(service.dispose);
        await service.checkNow();
        final requestsAtCheck = requests;
        final facts = (
          service.latestVersion,
          service.latestVersionCode,
          service.latestUrl,
          service.latestAssetName,
          service.minimumSupportedVersion,
          service.minimumSupportedVersionCode,
          service.forceUpdateRequired,
          service.mustUpdate,
          service.hasUpdate,
        );
        for (final locale in [AppLocale.en, AppLocale.zh]) {
          I18n.setLocale(locale);
          expect(service.latestNotes, authored);
          expect(service.latestNotesForDisplay, authored);
          if (source == 'mobile') {
            expect(service.forceUpdateBlockedReason, blockedReason);
          }
          expect((
            service.latestVersion,
            service.latestVersionCode,
            service.latestUrl,
            service.latestAssetName,
            service.minimumSupportedVersion,
            service.minimumSupportedVersionCode,
            service.forceUpdateRequired,
            service.mustUpdate,
            service.hasUpdate,
          ), facts);
        }
        expect(requests, requestsAtCheck);
      },
    );
  }

  test(
    'missing notes localize lazily and never imply unsupplied changes',
    () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        return http.Response.bytes(
          utf8.encode(
            json.encode({
              ..._mobileUpdatePayload(),
              'release_notes': 42,
              'force_update_blocked_reason': {'diagnostic': true},
            }),
          ),
          200,
        );
      });
      addTearDown(client.close);
      final service = AppUpdateService(
        repo: 'dq52099/duoyi',
        currentVersion: '1.1.9',
        backendBaseUrl: 'https://duoyi.test',
        httpClient: client,
      );
      await service.checkServerPolicyNow();
      expect(service.latestNotes, isNull);
      expect(service.forceUpdateBlockedReason, isNull);
      final zh = service.latestNotesForDisplay;
      expect(zh, contains('2.0.0'));
      expect(zh, isNot(contains('修复')));
      var notifications = 0;
      service.addListener(() => notifications++);
      I18n.setLocale(AppLocale.en);
      expect(service.latestNotesForDisplay, contains('No release notes'));
      expect(
        service.latestNotesForDisplay,
        isNot(matches(RegExp(r'[\u3400-\u9fff]'))),
      );
      expect(service.latestNotes, isNull);
      expect(service.mustUpdate, isTrue);
      expect(service.forceUpdateRequired, isTrue);
      expect(service.latestVersion, '2.0.0');
      I18n.setLocale(AppLocale.zh);
      expect(service.latestNotesForDisplay, zh);
      expect(notifications, 2);
      expect(requests, 1);
      service.dispose();
      I18n.setLocale(AppLocale.en);
      expect(notifications, 2);
    },
  );

  for (final githubStatus in [404, 503]) {
    test(
      'cached GitHub failure re-renders without another check ($githubStatus)',
      () async {
        var requests = 0;
        final client = MockClient((request) async {
          requests++;
          return http.Response(
            '{}',
            request.url.path.contains('/releases/latest') ? githubStatus : 404,
          );
        });
        addTearDown(client.close);
        final service = AppUpdateService(
          repo: 'dq52099/duoyi',
          currentVersion: '1.1.9',
          backendBaseUrl: 'https://duoyi.test',
          httpClient: client,
        );
        addTearDown(service.dispose);
        await service.checkNow();
        final count = requests;
        final zh = service.error;
        final notice = service.errorNotice;
        expect(notice, isNotNull);
        I18n.setLocale(AppLocale.en);
        expect(service.error, isNot(zh));
        expect(service.error, isNot(matches(RegExp(r'[\u3400-\u9fff]'))));
        expect(service.errorNotice, same(notice));
        expect(service.error, notice!.render(locale: AppLocale.en));
        I18n.setLocale(AppLocale.zh);
        expect(service.error, zh);
        expect(requests, count);
        expect(service.mustUpdate, isFalse);
      },
    );
  }

  test(
    'cached backend exceptions sanitize diagnostics in both locales',
    () async {
      final client = MockClient(
        (request) async => http.Response('private URL token diagnostic', 503),
      );
      addTearDown(client.close);
      final service = AppUpdateService(
        repo: 'dq52099/duoyi',
        currentVersion: '1.1.9',
        backendBaseUrl: 'https://duoyi.test',
        httpClient: client,
      );
      addTearDown(service.dispose);
      await service.checkNow();
      final zh = service.error;
      for (final locale in AppLocale.values) {
        I18n.setLocale(locale);
        expect(service.error, isNot(contains('private URL token diagnostic')));
        expect(service.error, isNot(contains('/api/')));
      }
      expect(service.error, isNot(zh));
      expect(service.errorNotice?.kind, AppUpdateNoticeKind.checkFailed);
    },
  );

  for (final releaseTag in ['v1.9.0', 'v2.1.0', 'v2.0.0-rc.1', 'v2.0.0']) {
    test('GitHub $releaseTag fills only the backend target 2.0.0', () async {
      const rawNotes = '  Release-supplied notes\r\n  ';
      final matchesTarget = releaseTag == 'v2.0.0';
      final client = MockClient((request) async {
        final body = request.url.path == '/api/mobile/apps/duoyi/update'
            ? _mobileUpdatePayload(
                latestVersionCode: 200001,
                minimumSupportedVersion: '1.5.0',
                minimumSupportedVersionCode: 150000,
                downloadUrl: '',
              )
            : {
                'tag_name': releaseTag,
                'body': rawNotes,
                'assets': [
                  {
                    'name': 'duoyi-$releaseTag.apk',
                    'browser_download_url':
                        'https://cdn.duoyi.test/duoyi-$releaseTag.apk',
                  },
                ],
              };
        return http.Response.bytes(utf8.encode(json.encode(body)), 200);
      });
      addTearDown(client.close);
      final service = AppUpdateService(
        repo: 'dq52099/duoyi',
        currentVersion: '1.1.9',
        backendBaseUrl: 'https://duoyi.test',
        httpClient: client,
      );
      addTearDown(service.dispose);
      await service.checkNow();
      expect(service.latestVersion, '2.0.0');
      expect(service.latestVersionCode, 200001);
      expect(service.minimumSupportedVersion, '1.5.0');
      expect(service.minimumSupportedVersionCode, 150000);
      expect(service.forceUpdateRequired, isTrue);
      expect(service.mustUpdate, isTrue);
      expect(service.latestNotes, matchesTarget ? rawNotes : null);
      expect(
        service.latestUrl,
        matchesTarget ? 'https://cdn.duoyi.test/duoyi-$releaseTag.apk' : null,
      );
      if (!matchesTarget) {
        expect(service.latestNotesForDisplay, contains('未提供更新说明'));
      }
    });
  }

  test('release notes display hides GitHub generated full changelog link', () {
    final display = formatUpdateNotesForDisplay('''
## 更新内容
- 修复 AI 配置测试误报
- 更新弹框显示具体摘要

**Full Changelog**: https://github.com/dq52099/duoyi/compare/v1.0.0...v1.0.1
''');

    expect(display, startsWith('本次更新摘要：'));
    expect(display, contains('- 修复 AI 配置测试误报'));
    expect(display, contains('- 更新弹框显示具体摘要'));
    expect(display, isNot(contains('Full Changelog')));
    expect(display, isNot(contains('compare/v1.0.0')));
  });

  test(
    'minimum supported version only locks app when force update is enabled',
    () {
      expect(compareAppVersions('1.2.0', '1.1.9'), greaterThan(0));
      expect(
        shouldForceAppUpdate(
          currentVersion: '1.1.9',
          latestVersion: '1.2.0',
          minimumSupportedVersion: '1.2.0',
          forceUpdateRequired: false,
        ),
        isFalse,
      );
      expect(
        shouldForceAppUpdate(
          currentVersion: '1.1.9',
          latestVersion: '1.2.0',
          minimumSupportedVersion: '1.2.0',
          forceUpdateRequired: true,
        ),
        isTrue,
      );
    },
  );

  test(
    'server force update policy blocks current app when version is raised',
    () {
      expect(
        shouldForceAppUpdate(
          currentVersion: '1.1.9',
          latestVersion: '1.2.0',
          minimumSupportedVersion: '1.1.9',
          forceUpdateRequired: true,
        ),
        isTrue,
      );
      expect(
        shouldForceAppUpdate(
          currentVersion: '1.1.9',
          latestVersion: '1.1.9',
          minimumSupportedVersion: '1.1.9',
          forceUpdateRequired: true,
        ),
        isFalse,
      );
      expect(
        shouldForceAppUpdate(
          currentVersion: '1.1.13',
          latestVersion: '1.1.13',
          minimumSupportedVersion: '1.1.13',
          forceUpdateRequired: true,
          currentVersionCode: 110012,
          latestVersionCode: 120013,
        ),
        isTrue,
      );
    },
  );

  test('client uses backend mobile update before GitHub fallback', () {
    final source = File(
      'lib/services/app_update_service.dart',
    ).readAsStringSync();
    final checkStart = source.indexOf('Future<void> checkNow()');
    final checkEnd = source.indexOf(
      'Future<void> checkServerPolicyNow()',
      checkStart,
    );
    expect(checkStart, greaterThanOrEqualTo(0));
    expect(checkEnd, greaterThan(checkStart));
    final checkNow = source.substring(checkStart, checkEnd);

    expect(source, contains('_checkBackendMobileUpdate'));
    expect(source, contains("_backendUri("));
    expect(source, contains("'/api/mobile/apps/duoyi/update'"));
    expect(source, contains('current_version_code'));
    expect(source, contains('final int? currentVersionCode;'));
    expect(source, contains('this.currentVersionCode,'));
    expect(
      source,
      contains('currentVersionCode ?? _versionToCode(currentVersion)'),
    );
    expect(source, contains('major * 100000 + minor * 10000 + patch'));
    expect(checkNow, contains('bool? mobileUpdateLoaded;'));
    expect(
      checkNow,
      contains('mobileUpdateLoaded = await _checkBackendMobileUpdate()'),
    );
    expect(checkNow, contains('if (!e.allowGitHubFallback) rethrow;'));
    expect(checkNow, contains('if (configLoaded != true)'));
    expect(checkNow, contains('_mergeGitHubLatestRelease('));
  });

  test('backend update errors do not silently fall back to GitHub', () {
    final source = File(
      'lib/services/app_update_service.dart',
    ).readAsStringSync();

    expect(source, contains('class _BackendUpdateCheckException'));
    expect(source, contains('ApiClient.requiredApiContractVersion'));
    expect(source, contains('ApiClient.requiredApiContractRoutesHash'));
    expect(source, contains('移动端更新接口返回'));
    expect(source, contains('/api/config 返回'));
    expect(
      source,
      isNot(contains('if (resp.statusCode != 200) return null;')),
      reason:
          'Only 404 should use compatibility fallback; 5xx/invalid JSON must surface instead of losing force-update policy.',
    );
  });

  test(
    'mobile update 404 with stale backend contract still falls back to GitHub',
    () async {
      final seen = <String>[];
      final service = AppUpdateService(
        repo: 'dq52099/duoyi',
        currentVersion: '1.1.9',
        backendBaseUrl: 'https://duoyi.test',
        httpClient: MockClient((request) async {
          seen.add(request.url.path);
          if (request.url.path == '/api/mobile/apps/duoyi/update') {
            return http.Response('{"detail":"Not Found"}', 404);
          }
          if (request.url.path == '/api/config') {
            return http.Response(
              '{"version":"3.1.0","registration_enabled":true}',
              200,
            );
          }
          return http.Response('{"tag_name":"v9.9.9","assets":[]}', 200);
        }),
      );
      addTearDown(service.dispose);

      await service.checkNow();

      expect(seen, [
        '/api/mobile/apps/duoyi/update',
        '/api/config',
        '/repos/dq52099/duoyi/releases/latest',
      ]);
      expect(service.error, isNull);
      expect(service.latestVersion, 'v9.9.9');
      expect(service.hasUpdate, isTrue);
    },
  );

  test(
    'server config with outdated contract still falls back to GitHub',
    () async {
      final service = AppUpdateService(
        repo: 'dq52099/duoyi',
        currentVersion: '1.1.9',
        backendBaseUrl: 'https://duoyi.test',
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/mobile/apps/duoyi/update') {
            return http.Response('{"detail":"Not Found"}', 404);
          }
          if (request.url.path == '/api/config') {
            return http.Response(
              '{"api_contract_version":"2024-01-01.1","version":"3.1.0"}',
              200,
            );
          }
          return http.Response('{"tag_name":"v9.9.9","assets":[]}', 200);
        }),
      );
      addTearDown(service.dispose);

      await service.checkNow();

      expect(service.error, isNull);
      expect(service.latestVersion, 'v9.9.9');
      expect(service.hasUpdate, isTrue);
    },
  );

  test(
    'server config with route hash mismatch still falls back to GitHub',
    () async {
      final service = AppUpdateService(
        repo: 'dq52099/duoyi',
        currentVersion: '1.1.9',
        backendBaseUrl: 'https://duoyi.test',
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/mobile/apps/duoyi/update') {
            return http.Response('{"detail":"Not Found"}', 404);
          }
          if (request.url.path == '/api/config') {
            return http.Response(
              json.encode({
                'api_contract_version': ApiClient.requiredApiContractVersion,
                'required_routes_hash': 'stale-routes',
                'version': '3.1.0',
              }),
              200,
            );
          }
          return http.Response('{"tag_name":"v9.9.9","assets":[]}', 200);
        }),
      );
      addTearDown(service.dispose);

      await service.checkNow();

      expect(service.error, isNull);
      expect(service.latestVersion, 'v9.9.9');
      expect(service.hasUpdate, isTrue);
    },
  );

  test('backend mobile update fills missing release notes from GitHub', () async {
    final seen = <String>[];
    final service = AppUpdateService(
      repo: 'dq52099/duoyi',
      currentVersion: '1.1.9',
      backendBaseUrl: 'https://duoyi.test',
      httpClient: MockClient((request) async {
        seen.add(request.url.path);
        if (request.url.path == '/api/mobile/apps/duoyi/update') {
          return http.Response(json.encode(_mobileUpdatePayload()), 200);
        }
        if (request.url.path == '/repos/dq52099/duoyi/releases/latest') {
          return http.Response.bytes(
            utf8.encode(
              '{"tag_name":"v2.0.0","body":"## 更新内容\\n- 修复通知红点状态\\n- 更新弹框显示具体说明","assets":[]}',
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{"detail":"Not Found"}', 404);
      }),
    );
    addTearDown(service.dispose);

    await service.checkNow();

    expect(seen, [
      '/api/mobile/apps/duoyi/update',
      '/repos/dq52099/duoyi/releases/latest',
    ]);
    expect(service.error, isNull);
    expect(service.latestVersion, '2.0.0');
    expect(service.latestUrl, 'https://cdn.duoyi.test/duoyi-2.0.0.apk');
    expect(service.latestNotesForDisplay, contains('- 修复通知红点状态'));
    expect(service.latestNotesForDisplay, contains('- 更新弹框显示具体说明'));
  });

  test('backend update request sends real build code when provided', () async {
    Uri? mobileUri;
    final service = AppUpdateService(
      repo: 'dq52099/duoyi',
      currentVersion: '1.1.13',
      currentVersionCode: 120013,
      backendBaseUrl: 'https://duoyi.test',
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/mobile/apps/duoyi/update') {
          mobileUri = request.url;
          return http.Response(
            json.encode({
              'api_contract_version': ApiClient.requiredApiContractVersion,
              'required_routes_hash': ApiClient.requiredApiContractRoutesHash,
              'available': false,
              'latest_version_name': '1.1.13',
              'latest_version_code': 120013,
              'minimum_supported_version': '1.1.13',
              'minimum_supported_version_code': 120013,
              'download_url': '',
              'release_notes': '',
              'force_update': false,
              'force_update_required': false,
              'force_app_update_enabled': false,
            }),
            200,
          );
        }
        return http.Response('{"detail":"Not Found"}', 404);
      }),
    );
    addTearDown(service.dispose);

    await service.checkNow();

    expect(mobileUri, isNotNull);
    expect(mobileUri!.queryParameters['current_version'], '1.1.13');
    expect(mobileUri!.queryParameters['current_version_code'], '120013');
  });

  test('same version with newer build code still surfaces update', () async {
    final service = AppUpdateService(
      repo: 'dq52099/duoyi',
      currentVersion: '1.1.13',
      currentVersionCode: 110012,
      backendBaseUrl: 'https://duoyi.test',
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/mobile/apps/duoyi/update') {
          return http.Response(
            json.encode(
              _mobileUpdatePayload(
                latestVersion: '1.1.13',
                latestVersionCode: 120013,
                minimumSupportedVersion: '1.1.13',
                minimumSupportedVersionCode: 120013,
                available: true,
                forceUpdate: true,
                forceUpdateRequired: true,
              ),
            ),
            200,
          );
        }
        return http.Response('{"detail":"Not Found"}', 404);
      }),
    );
    addTearDown(service.dispose);

    await service.checkNow();

    expect(service.error, isNull);
    expect(service.latestVersion, '1.1.13');
    expect(service.latestVersionCode, 120013);
    expect(service.hasUpdate, isTrue);
    expect(service.mustUpdate, isTrue);
  });

  test(
    'server policy startup check avoids GitHub and uses fallback notes',
    () async {
      final seen = <String>[];
      final service = AppUpdateService(
        repo: 'dq52099/duoyi',
        currentVersion: '1.1.9',
        backendBaseUrl: 'https://duoyi.test',
        httpClient: MockClient((request) async {
          seen.add(request.url.path);
          if (request.url.path == '/api/mobile/apps/duoyi/update') {
            return http.Response(json.encode(_mobileUpdatePayload()), 200);
          }
          if (request.url.path == '/repos/dq52099/duoyi/releases/latest') {
            return http.Response.bytes(
              utf8.encode(
                '{"tag_name":"v2.0.0","body":"## 更新内容\\n- 强制更新页展示发布说明","assets":[]}',
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response('{"detail":"Not Found"}', 404);
        }),
      );
      addTearDown(service.dispose);

      await service.checkServerPolicyNow();

      expect(seen, ['/api/mobile/apps/duoyi/update']);
      expect(service.error, isNull);
      expect(service.mustUpdate, isTrue);
      expect(service.latestNotesForDisplay, contains('版本 2.0.0'));
    },
  );

  test(
    'startup policy check hides stale backend compatibility prompt',
    () async {
      final seen = <String>[];
      final service = AppUpdateService(
        repo: 'dq52099/duoyi',
        currentVersion: '1.1.10',
        backendBaseUrl: 'https://duoyi.test',
        httpClient: MockClient((request) async {
          seen.add(request.url.path);
          if (request.url.path == '/api/mobile/apps/duoyi/update') {
            return http.Response('{"detail":"Not Found"}', 404);
          }
          if (request.url.path == '/api/config') {
            return http.Response(
              '{"version":"3.1.0","registration_enabled":true}',
              200,
            );
          }
          return http.Response('{"tag_name":"v9.9.9","assets":[]}', 200);
        }),
      );
      addTearDown(service.dispose);

      await service.checkServerPolicyNow();

      expect(seen, ['/api/mobile/apps/duoyi/update', '/api/config']);
      expect(service.error, isNull);
      expect(service.mustUpdate, isFalse);
      expect(service.latestVersion, isNull);
    },
  );

  test('backend mobile minimum supported version can force update', () async {
    final service = AppUpdateService(
      repo: 'dq52099/duoyi',
      currentVersion: '1.1.9',
      backendBaseUrl: 'https://duoyi.test',
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/mobile/apps/duoyi/update') {
          return http.Response(
            json.encode(
              _mobileUpdatePayload(
                available: false,
                latestVersion: '1.1.9',
                forceUpdate: false,
                forceUpdateRequired: true,
                minimumSupportedVersion: '2.1.0',
              ),
            ),
            200,
          );
        }
        return http.Response('{"tag_name":"v1.1.9","assets":[]}', 200);
      }),
    );
    addTearDown(service.dispose);

    await service.checkNow();

    expect(service.error, isNull);
    expect(service.minimumSupportedVersion, '2.1.0');
    expect(service.forceUpdateRequired, isTrue);
    expect(service.mustUpdate, isTrue);
  });

  test(
    'stale backend update versions are displayed as current version',
    () async {
      final service = AppUpdateService(
        repo: 'dq52099/duoyi',
        currentVersion: '1.1.34',
        currentVersionCode: 140000,
        backendBaseUrl: 'https://duoyi.test',
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/mobile/apps/duoyi/update') {
            return http.Response.bytes(
              utf8.encode(
                json.encode(
                  _mobileUpdatePayload(
                    available: false,
                    latestVersion: '1.1.20',
                    latestVersionCode: 110020,
                    forceUpdate: false,
                    forceUpdateRequired: true,
                    minimumSupportedVersion: '1.1.20',
                    minimumSupportedVersionCode: 110020,
                    releaseNotes: '旧强更配置应按当前版本展示',
                    downloadUrl: 'https://cdn.duoyi.test/duoyi-1.1.20.apk',
                  ),
                ),
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response('{"detail":"Not Found"}', 404);
        }),
      );
      addTearDown(service.dispose);

      await service.checkNow();

      expect(service.error, isNull);
      expect(service.latestVersion, '1.1.34');
      expect(service.latestVersionCode, 140000);
      expect(service.minimumSupportedVersion, '1.1.34');
      expect(service.minimumSupportedVersionCode, 140000);
      expect(service.hasUpdate, isFalse);
      expect(service.mustUpdate, isFalse);
      expect(service.forceUpdateRequired, isFalse);
      expect(service.latestNotesForDisplay, contains('旧强更配置应按当前版本展示'));
    },
  );

  test('backend stale apk url is replaced by release channel apk', () async {
    final seen = <String>[];
    final service = AppUpdateService(
      repo: 'dq52099/duoyi',
      currentVersion: '1.1.34',
      currentVersionCode: 140000,
      backendBaseUrl: 'https://duoyi.test',
      httpClient: MockClient((request) async {
        seen.add(request.url.path);
        if (request.url.path == '/api/mobile/apps/duoyi/update') {
          return http.Response.bytes(
            utf8.encode(
              json.encode(
                _mobileUpdatePayload(
                  latestVersion: '1.1.36',
                  latestVersionCode: 140002,
                  minimumSupportedVersion: '1.1.34',
                  minimumSupportedVersionCode: 140000,
                  downloadUrl: 'https://cdn.duoyi.test/duoyi-v1.1.20.apk',
                ),
              ),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.url.path == '/repos/dq52099/duoyi/releases/latest') {
          return http.Response.bytes(
            utf8.encode(
              json.encode({
                'tag_name': 'v1.1.36',
                'body': '## 更新内容\n- 修复强制更新安装包地址',
                'assets': [
                  {
                    'name': 'duoyi-v1.1.36.apk',
                    'browser_download_url':
                        'https://github.com/dq52099/duoyi/releases/download/v1.1.36/duoyi-v1.1.36.apk',
                  },
                ],
              }),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{"detail":"Not Found"}', 404);
      }),
    );
    addTearDown(service.dispose);

    await service.checkNow();

    expect(seen, [
      '/api/mobile/apps/duoyi/update',
      '/repos/dq52099/duoyi/releases/latest',
    ]);
    expect(service.latestVersion, '1.1.36');
    expect(service.latestUrl, contains('duoyi-v1.1.36.apk'));
    expect(service.latestUrl, isNot(contains('1.1.20')));
    expect(service.mustUpdate, isTrue);
  });

  test('mobile force_update response is honored directly', () async {
    final service = AppUpdateService(
      repo: 'dq52099/duoyi',
      currentVersion: '1.1.34',
      currentVersionCode: 140000,
      backendBaseUrl: 'https://duoyi.test',
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/mobile/apps/duoyi/update') {
          return http.Response.bytes(
            utf8.encode(
              json.encode(
                _mobileUpdatePayload(
                  available: true,
                  latestVersion: '1.1.34',
                  latestVersionCode: 140002,
                  forceUpdate: true,
                  forceUpdateRequired: true,
                  minimumSupportedVersion: '1.1.34',
                  minimumSupportedVersionCode: 140000,
                ),
              ),
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{"detail":"Not Found"}', 404);
      }),
    );
    addTearDown(service.dispose);

    await service.checkNow();

    expect(service.forceUpdateRequired, isTrue);
    expect(service.hasUpdate, isTrue);
    expect(service.mustUpdate, isTrue);
  });

  test('check update restores downloaded installer without network', () async {
    final tmp = await Directory.systemTemp.createTemp('duoyi_update_test_');
    addTearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });
    final apk = File('${tmp.path}/duoyi-v1.1.34.apk');
    await apk.writeAsBytes(const [1, 2, 3]);
    SharedPreferences.setMockInitialValues({
      'duoyi_update_downloaded_apk_path': apk.path,
      'duoyi_update_downloaded_apk_version': '1.1.34',
      'duoyi_update_downloaded_apk_version_code': 140002,
      'duoyi_update_downloaded_apk_url':
          'https://cdn.duoyi.test/duoyi-v1.1.34.apk',
      'duoyi_update_downloaded_apk_asset_name': 'duoyi-v1.1.34.apk',
    });
    final service = AppUpdateService(
      repo: 'dq52099/duoyi',
      currentVersion: '1.1.34',
      currentVersionCode: 140000,
      backendBaseUrl: 'https://duoyi.test',
      httpClient: MockClient((request) async {
        throw const SocketException('offline');
      }),
    );
    addTearDown(service.dispose);

    await service.checkNow();

    expect(service.hasDownloadedInstaller, isTrue);
    expect(service.downloadedFilePath, apk.path);
    expect(service.latestVersion, '1.1.34');
    expect(service.latestVersionCode, 140002);
    expect(service.latestUrl, 'https://cdn.duoyi.test/duoyi-v1.1.34.apk');
    expect(service.hasUpdate, isTrue);
  });

  test('stale downloaded installer url is not reused offline', () async {
    final tmp = await Directory.systemTemp.createTemp('duoyi_update_test_');
    addTearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });
    final apk = File('${tmp.path}/duoyi-v1.1.20.apk');
    await apk.writeAsBytes(const [1, 2, 3]);
    SharedPreferences.setMockInitialValues({
      'duoyi_update_downloaded_apk_path': apk.path,
      'duoyi_update_downloaded_apk_version': '1.1.36',
      'duoyi_update_downloaded_apk_version_code': 140002,
      'duoyi_update_downloaded_apk_url':
          'https://cdn.duoyi.test/duoyi-v1.1.20.apk',
      'duoyi_update_downloaded_apk_asset_name': 'duoyi-v1.1.20.apk',
    });
    final service = AppUpdateService(
      repo: 'dq52099/duoyi',
      currentVersion: '1.1.34',
      currentVersionCode: 140000,
      backendBaseUrl: 'https://duoyi.test',
      httpClient: MockClient((request) async {
        throw const SocketException('offline');
      }),
    );
    addTearDown(service.dispose);

    await service.checkNow();

    expect(service.hasDownloadedInstaller, isFalse);
    expect(service.downloadedFilePath, isNull);
    expect(service.latestUrl, isNull);
  });

  test(
    'mobile update 200 with route hash mismatch still falls back to GitHub',
    () async {
      final seen = <String>[];
      final service = AppUpdateService(
        repo: 'dq52099/duoyi',
        currentVersion: '1.1.9',
        backendBaseUrl: 'https://duoyi.test',
        httpClient: MockClient((request) async {
          seen.add(request.url.path);
          if (request.url.path == '/api/mobile/apps/duoyi/update') {
            return http.Response(
              json.encode(
                _mobileUpdatePayload(requiredRoutesHash: 'stale-routes'),
              ),
              200,
            );
          }
          if (request.url.path == '/api/config') {
            return http.Response('{"detail":"Not Found"}', 404);
          }
          return http.Response('{"tag_name":"v9.9.9","assets":[]}', 200);
        }),
      );
      addTearDown(service.dispose);

      await service.checkNow();

      expect(seen, [
        '/api/mobile/apps/duoyi/update',
        '/api/config',
        '/repos/dq52099/duoyi/releases/latest',
      ]);
      expect(service.error, isNull);
      expect(service.latestVersion, 'v9.9.9');
      expect(service.hasUpdate, isTrue);
    },
  );

  test(
    'backend force update switch also locks when backend reports blocked url',
    () {
      final source = File(
        'lib/services/app_update_service.dart',
      ).readAsStringSync();
      final mobileStart = source.indexOf(
        'Future<bool?> _checkBackendMobileUpdate',
      );
      final mobileEnd = source.indexOf('String _stringValue', mobileStart);
      expect(mobileStart, greaterThanOrEqualTo(0));
      expect(mobileEnd, greaterThan(mobileStart));
      final mobileUpdate = source.substring(mobileStart, mobileEnd);

      expect(mobileUpdate, contains("data['force_update'] == true ||"));
      expect(mobileUpdate, contains('final forceUpdate ='));
      expect(
        mobileUpdate,
        contains('policyEnabled && (available || belowMinimum)'),
      );
      expect(mobileUpdate, contains('_forceUpdateRequired = forceUpdate;'));
    },
  );

  test('server config force update fallback blocks even without manual url', () {
    final source = File(
      'lib/services/app_update_service.dart',
    ).readAsStringSync();
    final configStart = source.indexOf('Future<bool?> _checkServerConfig');
    final configEnd = source.indexOf(
      'Future<bool?> _checkBackendMobileUpdate',
      configStart,
    );
    expect(configStart, greaterThanOrEqualTo(0));
    expect(configEnd, greaterThan(configStart));
    final config = source.substring(configStart, configEnd);

    expect(
      config,
      contains('final policyEnabled ='),
      reason:
          '/api/config fallback must honor the admin force-update switch; the gate itself explains when no install URL is configured.',
    );
    expect(config, contains('_forceUpdateRequired = policyEnabled;'));
  });

  test('backend update checks normalize trailing slash base urls', () {
    final source = File(
      'lib/services/app_update_service.dart',
    ).readAsStringSync();
    final helperStart = source.indexOf('Uri _backendUri(');
    final helperEnd = source.indexOf('int _versionToCode', helperStart);
    expect(helperStart, greaterThanOrEqualTo(0));
    expect(helperEnd, greaterThan(helperStart));
    final helper = source.substring(helperStart, helperEnd);

    expect(helper, contains("replaceFirst(RegExp(r'/+\$'), '')"));
    expect(helper, contains("\$cleanPath"));
    expect(helper, contains('queryParameters: queryParameters'));
    expect(source, isNot(contains("Uri.parse('\$base/api/config')")));
    expect(
      source,
      isNot(contains("Uri.parse('\$base/api/mobile/apps/duoyi/update')")),
    );
  });

  test('backend update download urls are resolved and blocked reasons surface', () {
    final source = File(
      'lib/services/app_update_service.dart',
    ).readAsStringSync();
    final mineScreen = File('lib/screens/mine_screen.dart').readAsStringSync();

    expect(source, contains('String? _forceUpdateBlockedReason;'));
    expect(source, contains('String? get forceUpdateBlockedReason'));
    expect(
      source,
      contains('String _resolveBackendUrl(String base, String value)'),
    );
    expect(source, contains('baseUri.resolve(raw).toString()'));
    expect(source, contains("if (raw.startsWith('//')) return 'https:\$raw';"));
    expect(
      source,
      contains(
        "final blockedReason = _authoredText(data['force_update_blocked_reason'])",
      ),
    );
    expect(
      source,
      contains(
        '_forceUpdateBlockedReason = blockedReason.isEmpty ? null : blockedReason',
      ),
    );
    expect(
      source,
      contains('final rawDownloadUrl = _resolveBackendUrl('),
      reason:
          'Both backend update endpoints should normalize relative APK URLs.',
    );
    expect(source, contains('_sanitizeDownloadUrlForVersion('));
    expect(source, contains('_downloadUrlLooksStaleForVersion'));
    expect(mineScreen, contains('updater.forceUpdateBlockedReason'));
    // 安装包不可用文案迁移 I18n：源码走 key，zh 词条语义保持不变。
    expect(
      mineScreen,
      contains("I18n.tr('mine.update.package_broken_prefix')"),
    );
    expect(I18n.tr('mine.update.package_broken_prefix'), contains('安装包不可用'));
    expect(source, contains('hasDownloadedInstaller'));
    expect(source, contains('_restoreDownloadedInstaller'));
    expect(source, contains('_rememberDownloadedInstaller'));
    expect(source, contains('downloadedFileExists'));
  });
  for (final fallback in [false, true]) {
    for (final assetVersion in [
      '1.9.0',
      '2.1.0',
      'path-mismatch',
      'adjacent-path-mismatch',
      'matching',
    ]) {
      test(
        'GitHub assets match target before ranking (fallback=$fallback, asset=$assetVersion)',
        () async {
          final valid = assetVersion == 'matching';
          final selectedUrl = assetVersion == 'adjacent-path-mismatch'
              ? 'https://cdn.duoyi.test/v2.0.0/1.9.0.apk'
              : assetVersion == 'path-mismatch'
              ? 'https://github.com/dq52099/duoyi/releases/download/v2.0.0/duoyi-v1.9.0.apk'
              : 'https://cdn.duoyi.test/duoyi-v$assetVersion-universal.apk';
          final assets = [
            {
              'name': assetVersion == 'path-mismatch'
                  ? 'duoyi-universal.apk'
                  : 'duoyi-v$assetVersion-universal.apk',
              'browser_download_url': selectedUrl,
            },
            if (valid)
              {
                'name': 'duoyi-v2.0.0-arm64-v8a.apk',
                'browser_download_url':
                    'https://cdn.duoyi.test/duoyi-v2.0.0-arm64-v8a.apk',
              },
          ];
          final client = MockClient((request) async {
            if (request.url.path == '/api/mobile/apps/duoyi/update' &&
                !fallback) {
              return http.Response(
                json.encode(_mobileUpdatePayload(downloadUrl: '')),
                200,
              );
            }
            if (request.url.path.contains('/releases/latest')) {
              return http.Response(
                json.encode({
                  'tag_name': 'v2.0.0',
                  'body': '',
                  'assets': assets,
                }),
                200,
              );
            }
            return http.Response('{}', 404);
          });
          addTearDown(client.close);
          final service = AppUpdateService(
            repo: 'dq52099/duoyi',
            currentVersion: '1.1.9',
            backendBaseUrl: 'https://duoyi.test',
            httpClient: client,
          );
          addTearDown(service.dispose);
          await service.checkNow();
          expect(service.latestVersion, fallback ? 'v2.0.0' : '2.0.0');
          expect(service.latestUrl, valid ? selectedUrl : null);
          expect(service.forceUpdateRequired, !fallback);
        },
      );
    }
    test(
      'valid APK outranks mismatched universal APK (fallback=$fallback)',
      () async {
        final client = MockClient((request) async {
          if (request.url.path == '/api/mobile/apps/duoyi/update' &&
              !fallback) {
            return http.Response(
              json.encode(_mobileUpdatePayload(downloadUrl: '')),
              200,
            );
          }
          if (request.url.path.contains('/releases/latest')) {
            return http.Response(
              json.encode({
                'tag_name': 'v2.0.0',
                'body': '',
                'assets': [
                  {
                    'name': 'duoyi-v1.9.0-universal.apk',
                    'browser_download_url':
                        'https://cdn.duoyi.test/duoyi-v1.9.0-universal.apk',
                  },
                  {
                    'name': 'duoyi-v2.0.0-arm64-v8a.apk',
                    'browser_download_url':
                        'https://cdn.duoyi.test/duoyi-v2.0.0-arm64-v8a.apk',
                  },
                ],
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });
        addTearDown(client.close);
        final service = AppUpdateService(
          repo: 'dq52099/duoyi',
          currentVersion: '1.1.9',
          backendBaseUrl: 'https://duoyi.test',
          httpClient: client,
        );
        addTearDown(service.dispose);
        await service.checkNow();
        expect(
          service.latestUrl,
          'https://cdn.duoyi.test/duoyi-v2.0.0-arm64-v8a.apk',
        );
      },
    );
  }

  test('download actions and readiness hints render in both locales', () {
    const zh = AppLocale.zh;
    const en = AppLocale.en;
    expect(AppUpdateUiCopy.cancelDownload(locale: zh), '取消下载');
    expect(AppUpdateUiCopy.cancelDownload(locale: en), 'Cancel download');
    expect(AppUpdateUiCopy.recheckUpdate(locale: zh), '重新检查');
    expect(AppUpdateUiCopy.recheckUpdate(locale: en), 'Check again');
    expect(AppUpdateUiCopy.checkingUpdate(locale: zh), '正在检查更新…');
    expect(AppUpdateUiCopy.checkingUpdate(locale: en), 'Checking for updates…');
    expect(AppUpdateUiCopy.downloadedReadyHint(locale: zh), '安装包已下载就绪，点击即可安装');
    expect(
      AppUpdateUiCopy.downloadedReadyHint(locale: en),
      'Package downloaded and ready to install',
    );
  });

  test('download sizes and speeds use binary units and fixed precision', () {
    expect(AppUpdateUiCopy.formatByteSize(1023), '1023 B');
    expect(AppUpdateUiCopy.formatByteSize(1024), '1 KB');
    expect(AppUpdateUiCopy.formatByteSize(1536), '2 KB');
    expect(AppUpdateUiCopy.formatByteSize(1024 * 1024), '1.0 MB');
    expect(AppUpdateUiCopy.formatByteSize(1024 * 1024 * 1024), '1.00 GB');
    expect(AppUpdateUiCopy.formatTransferSpeed(-1), '0 B/s');
    expect(AppUpdateUiCopy.formatTransferSpeed(380.0 * 1024), '380 KB/s');
    expect(AppUpdateUiCopy.formatTransferSpeed(4.2 * 1024 * 1024), '4.2 MB/s');
  });

  test('ETA rounds up remaining time and skips unreliable estimates', () {
    String? eta(int? total, double? speed, [AppLocale? locale]) =>
        AppUpdateUiCopy.formatEta(
          receivedBytes: 1025,
          totalBytes: total,
          speedBytesPerSecond: speed,
          locale: locale,
        );

    expect(eta(null, 1024), isNull);
    expect(eta(1025, 1024), isNull);
    expect(eta(1024, 1024), isNull);
    expect(eta(2048, null), isNull);
    expect(eta(2048, 1023), isNull);
    for (final (seconds, zh, en) in [
      (5, '剩余约 5 秒', '~5s left'),
      (60, '剩余约 1 分钟', '~1m left'),
      (125, '剩余约 2 分 5 秒', '~2m 5s left'),
      (3600, '剩余约 1 小时 0 分钟', '~1h 0m left'),
      (7265, '剩余约 2 小时 1 分钟', '~2h 1m left'),
    ]) {
      final total = 1024 + seconds * 1024;
      expect(eta(total, 1024, AppLocale.zh), zh);
      expect(eta(total, 1024, AppLocale.en), en);
    }
  });

  test('mobile update checks retain only positive package sizes', () async {
    final payload = _mobileUpdatePayload(releaseNotes: 'Update notes');
    final client = MockClient((request) async {
      expect(request.url.path, '/api/mobile/apps/duoyi/update');
      return http.Response(json.encode(payload), 200);
    });
    addTearDown(client.close);
    final service = AppUpdateService(
      repo: 'dq52099/duoyi',
      currentVersion: '1.1.9',
      backendBaseUrl: 'https://duoyi.test',
      httpClient: client,
    );
    addTearDown(service.dispose);

    payload['file_size'] = 4194304;
    await service.checkNow();
    expect(service.error, isNull);
    expect(service.latestFileSizeBytes, 4194304);

    payload['file_size'] = 0;
    await service.checkNow();
    expect(service.error, isNull);
    expect(service.latestFileSizeBytes, isNull);
  });

  test('only the matching GitHub release can fill a missing size', () async {
    final payload = _mobileUpdatePayload();
    var version = '2.0.0';
    final client = MockClient((request) async {
      if (request.url.path == '/api/mobile/apps/duoyi/update') {
        return http.Response(json.encode(payload), 200);
      }
      return http.Response(
        json.encode({
          'tag_name': 'v$version',
          'assets': [
            {
              'name': 'duoyi-$version.apk',
              'browser_download_url':
                  'https://cdn.duoyi.test/duoyi-$version.apk',
              'size': 8192,
            },
          ],
        }),
        200,
      );
    });
    addTearDown(client.close);
    final service = AppUpdateService(
      repo: 'dq52099/duoyi',
      currentVersion: '1.1.9',
      backendBaseUrl: 'https://duoyi.test',
      httpClient: client,
    );
    addTearDown(service.dispose);

    await service.checkNow();
    expect(service.latestFileSizeBytes, 8192);
    payload['file_size'] = '4096';
    await service.checkNow();
    expect(service.latestFileSizeBytes, 4096);
    payload.remove('file_size');
    version = '2.1.0';
    await service.checkNow();
    expect(service.error, isNull);
    expect(service.latestFileSizeBytes, isNull);
  });

  test('cancelling clears transfer state once and keeps package size', () {
    final service = AppUpdateService(
      repo: 'dq52099/duoyi',
      currentVersion: '1.1.9',
    );
    addTearDown(service.dispose);
    var notifications = 0;
    service.addListener(() => notifications++);
    service.debugSetDownloadStateForTest(
      downloading: true,
      progress: 0.25,
      downloadedBytes: 1024,
      totalBytes: 4096,
      speedBytesPerSecond: 2048,
      latestFileSizeBytes: 4096,
      errorNotice: const AppUpdateNotice(AppUpdateNoticeKind.downloadFailed),
    );
    expect(notifications, 1);
    expect(service.downloading, isTrue);
    expect(service.downloadProgress, 0.25);
    expect(service.downloadedBytes, 1024);
    expect(service.downloadTotalBytes, 4096);
    expect(service.downloadSpeedBytesPerSecond, 2048);
    expect(service.error, isNotNull);

    service.cancelDownload();
    expect(notifications, 2);
    expect(service.busy, isFalse);
    expect(service.downloadProgress, isNull);
    expect(service.downloadedBytes, 0);
    expect(service.downloadTotalBytes, isNull);
    expect(service.downloadSpeedBytesPerSecond, isNull);
    expect(service.latestFileSizeBytes, 4096);
    expect(service.error, isNull);
    expect(service.errorNotice, isNull);
    service.cancelDownload();
    expect(notifications, 2);
  });
}

Map<String, Object?> _mobileUpdatePayload({
  String requiredRoutesHash = ApiClient.requiredApiContractRoutesHash,
  bool available = true,
  String latestVersion = '2.0.0',
  int? latestVersionCode,
  bool forceUpdate = true,
  bool forceUpdateRequired = true,
  String minimumSupportedVersion = '1.1.9',
  int? minimumSupportedVersionCode,
  String releaseNotes = '',
  String downloadUrl = 'https://cdn.duoyi.test/duoyi-2.0.0.apk',
}) {
  final payload = <String, Object?>{
    'api_contract_version': ApiClient.requiredApiContractVersion,
    'required_routes_hash': requiredRoutesHash,
    'available': available,
    'latest_version_name': latestVersion,
    'minimum_supported_version': minimumSupportedVersion,
    'download_url': downloadUrl,
    'release_notes': releaseNotes,
    'force_update': forceUpdate,
    'force_update_required': forceUpdateRequired,
    'force_app_update_enabled': forceUpdateRequired,
  };
  if (latestVersionCode != null) {
    payload['latest_version_code'] = latestVersionCode;
  }
  if (minimumSupportedVersionCode != null) {
    payload['minimum_supported_version_code'] = minimumSupportedVersionCode;
  }
  return payload;
}
