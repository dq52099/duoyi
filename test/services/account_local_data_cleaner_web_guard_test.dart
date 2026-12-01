// ignore_for_file: depend_on_referenced_packages

import 'package:duoyi/services/account_local_data_cleaner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ThrowingWebPathProvider extends PathProviderPlatform {
  int documentsRequests = 0;
  int temporaryRequests = 0;

  @override
  Future<String?> getApplicationDocumentsPath() async {
    documentsRequests++;
    throw MissingPluginException(
      'No implementation found for method getApplicationDocumentsDirectory '
      'on channel plugins.flutter.io/path_provider',
    );
  }

  @override
  Future<String?> getTemporaryPath() async {
    temporaryRequests++;
    throw MissingPluginException(
      'No implementation found for method getTemporaryDirectory '
      'on channel plugins.flutter.io/path_provider',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late bool? originalWebOverride;
  late PathProviderPlatform originalPathProvider;
  late _ThrowingWebPathProvider throwingPathProvider;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    originalWebOverride = AccountLocalDataCleaner.debugIsWebOverride;
    originalPathProvider = PathProviderPlatform.instance;
    throwingPathProvider = _ThrowingWebPathProvider();
    PathProviderPlatform.instance = throwingPathProvider;
    AccountLocalDataCleaner.debugIsWebOverride = true;
  });

  tearDown(() {
    AccountLocalDataCleaner.debugIsWebOverride = originalWebOverride;
    PathProviderPlatform.instance = originalPathProvider;
  });

  test('quarantineLocalFiles cleanly no-ops on web without path_provider', () async {
    final cleanup = await AccountLocalDataCleaner.quarantineLocalFiles();
    expect(throwingPathProvider.documentsRequests, 0);
    expect(throwingPathProvider.temporaryRequests, 0);

    await cleanup.delete();
    await cleanup.delete();
    expect(throwingPathProvider.documentsRequests, 0);
    expect(throwingPathProvider.temporaryRequests, 0);
  });

  test('clearLocalFiles cleanly no-ops on web without path_provider', () async {
    await AccountLocalDataCleaner.clearLocalFiles();
    expect(throwingPathProvider.documentsRequests, 0);
    expect(throwingPathProvider.temporaryRequests, 0);
  });

  test('clearSharedPreferences still clears account keys on web without path_provider', () async {
    SharedPreferences.setMockInitialValues({
      'todos': '[{"title":"web task"}]',
      'ai_review_history': '[{"summary":"web review"}]',
      'duoyi_locale_v1': 'zh_CN',
      'auth_state': '{"user_id":"qa","token":"tok"}',
    });

    await AccountLocalDataCleaner.clearSharedPreferences();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('todos'), isNull);
    expect(prefs.getString('ai_review_history'), isNull);
    expect(prefs.getString('duoyi_locale_v1'), 'zh_CN');
    expect(prefs.getString('auth_state'), '{"user_id":"qa","token":"tok"}');
    expect(throwingPathProvider.documentsRequests, 0);
    expect(throwingPathProvider.temporaryRequests, 0);
  });

  test('non-web path still queries path_provider when documentsDirectory is omitted', () async {
    AccountLocalDataCleaner.debugIsWebOverride = false;

    await expectLater(
      AccountLocalDataCleaner.quarantineLocalFiles(),
      throwsA(isA<MissingPluginException>()),
    );
    expect(throwingPathProvider.documentsRequests, 1);
  });
}
