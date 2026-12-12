import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_config.dart';
import '../core/app_update_policy.dart';
import '../core/app_update_ui_copy.dart';
import '../core/i18n.dart';
import 'api_client.dart';
import 'app_update_installer.dart';

/// Polls a GitHub repo's latest release and exposes update info.
class AppUpdateService extends ChangeNotifier {
  static const _downloadedPathKey = 'duoyi_update_downloaded_apk_path';
  static const _downloadedVersionKey = 'duoyi_update_downloaded_apk_version';
  static const _downloadedVersionCodeKey =
      'duoyi_update_downloaded_apk_version_code';
  static const _downloadedUrlKey = 'duoyi_update_downloaded_apk_url';
  static const _downloadedAssetNameKey =
      'duoyi_update_downloaded_apk_asset_name';

  final String repo; // e.g. "dq52099/duoyi"
  final String currentVersion; // e.g. "1.0.0"
  final int? currentVersionCode;
  final String? backendBaseUrl;
  final http.Client _httpClient;

  AppUpdateService({
    required this.repo,
    required this.currentVersion,
    this.currentVersionCode,
    this.backendBaseUrl,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client() {
    I18n.localeListenable.addListener(_notifyLocaleChanged);
  }

  void _notifyLocaleChanged() => notifyListeners();

  @override
  void dispose() {
    I18n.localeListenable.removeListener(_notifyLocaleChanged);
    super.dispose();
  }

  String? _latestVersion;
  int? _latestVersionCode;
  String? _latestUrl;
  String? _latestAssetName;
  int? _latestFileSizeBytes;
  String? _latestNotes;
  String? _minimumSupportedVersion;
  int? _minimumSupportedVersionCode;
  String? _forceUpdateBlockedReason;
  bool _forceUpdateRequired = false;
  bool _serverPolicyLoaded = false;
  bool _checking = false;
  bool _downloading = false;
  bool _installing = false;
  bool _downloadCancelRequested = false;
  int _downloadAttempt = 0;
  double? _downloadProgress;
  int _downloadedBytes = 0;
  int? _downloadTotalBytes;
  double? _downloadSpeedBytesPerSecond;
  DateTime? _speedSampleAt;
  int _speedSampleBytes = 0;
  String? _downloadedFilePath;
  AppUpdateNotice? _error;
  DateTime? _lastDownloadProgressNotifyAt;
  double? _lastNotifiedDownloadProgress;

  String? get latestVersion => _latestVersion;
  int? get latestVersionCode => _latestVersionCode;
  String? get latestUrl => _latestUrl;
  String? get latestAssetName => _latestAssetName;
  int? get latestFileSizeBytes => _latestFileSizeBytes;
  String? get latestNotes => _latestNotes;
  String? get minimumSupportedVersion => _minimumSupportedVersion;
  int? get minimumSupportedVersionCode => _minimumSupportedVersionCode;
  String? get forceUpdateBlockedReason => _forceUpdateBlockedReason;
  bool get forceUpdateRequired => _forceUpdateRequired;
  String get latestNotesForDisplay {
    final notes = _latestNotes;
    if (notes != null && notes.trim().isNotEmpty) return notes;
    final target = _latestVersion ?? _minimumSupportedVersion;
    if (target == null) return '';
    return AppUpdateNotice(
      AppUpdateNoticeKind.generatedReleaseNotes,
      version: target,
    ).render();
  }

  bool get checking => _checking;
  bool get downloading => _downloading;
  bool get installing => _installing;
  bool get busy => _checking || _downloading || _installing;
  double? get downloadProgress => _downloadProgress;
  int get downloadedBytes => _downloadedBytes;
  int? get downloadTotalBytes => _downloadTotalBytes;
  double? get downloadSpeedBytesPerSecond => _downloadSpeedBytesPerSecond;
  String? get downloadedFilePath => _downloadedFilePath;
  String? get error => _error?.render();
  AppUpdateNotice? get errorNotice => _error;
  bool get hasDownloadedInstaller =>
      _downloadedFilePath != null && _downloadedFilePath!.trim().isNotEmpty;

  bool get hasUpdate {
    if (_hasNewerVersionCode(_latestVersionCode)) return true;
    if (_latestVersion == null) return false;
    return compareAppVersions(_latestVersion!, currentVersion) > 0;
  }

  bool get mustUpdate {
    if (kIsWeb) return false;
    return shouldForceAppUpdate(
      currentVersion: currentVersion,
      latestVersion: _latestVersion,
      minimumSupportedVersion: _minimumSupportedVersion,
      forceUpdateRequired: _forceUpdateRequired,
      currentVersionCode: currentVersionCode,
      latestVersionCode: _latestVersionCode,
      minimumSupportedVersionCode: _minimumSupportedVersionCode,
    );
  }

  Future<void> checkNow() async {
    if (_checking) return;
    _checking = true;
    _error = null;
    notifyListeners();
    try {
      if (kIsWeb) {
        await _checkWebManifest();
        return;
      }
      await _restoreDownloadedInstaller(allowPopulateUpdateInfo: true);
      bool? mobileUpdateLoaded;
      try {
        mobileUpdateLoaded = await _checkBackendMobileUpdate();
      } on _BackendUpdateCheckException catch (e) {
        if (!e.allowGitHubFallback) rethrow;
        debugPrint('[AppUpdate] backend compatibility fallback: ${e.message}');
        mobileUpdateLoaded = null;
      }
      bool? configLoaded;
      if (mobileUpdateLoaded == true) {
        configLoaded = true;
      } else {
        try {
          configLoaded = await _checkServerConfig();
        } on _BackendUpdateCheckException catch (e) {
          if (!e.allowGitHubFallback) rethrow;
          debugPrint(
            '[AppUpdate] backend compatibility fallback: ${e.message}',
          );
          configLoaded = null;
        }
      }
      if (configLoaded == false) {
        _latestVersion = null;
        _latestVersionCode = null;
        _latestUrl = null;
        _latestAssetName = null;
        _latestFileSizeBytes = null;
        _latestNotes = null;
        _minimumSupportedVersion = null;
        _minimumSupportedVersionCode = null;
        _forceUpdateBlockedReason = null;
        _forceUpdateRequired = false;
        _serverPolicyLoaded = false;
      }
      if (configLoaded != true) {
        await _mergeGitHubLatestRelease(
          keepServerPolicy: false,
          fillMissingOnly: false,
        );
      } else {
        await _fillMissingDisplayDataFromGitHub();
      }
      await _restoreDownloadedInstaller(allowPopulateUpdateInfo: false);
    } catch (e) {
      _error = AppUpdateNotice(AppUpdateNoticeKind.checkFailed, error: e);
      await _restoreDownloadedInstaller(allowPopulateUpdateInfo: true);
      if (hasDownloadedInstaller) _error = null;
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<void> checkServerPolicyNow() async {
    if (_checking) return;
    _checking = true;
    _error = null;
    notifyListeners();
    try {
      if (kIsWeb) {
        await _checkWebManifest();
        return;
      }
      await _restoreDownloadedInstaller(allowPopulateUpdateInfo: true);
      bool? mobileUpdateLoaded;
      try {
        mobileUpdateLoaded = await _checkBackendMobileUpdate();
      } on _BackendUpdateCheckException catch (e) {
        if (!e.allowGitHubFallback) rethrow;
        debugPrint('[AppUpdate] backend compatibility fallback: ${e.message}');
        mobileUpdateLoaded = null;
      }
      final configLoaded = mobileUpdateLoaded == true
          ? true
          : await _checkServerConfigForStartup();
      if (configLoaded == false) {
        _latestVersion = null;
        _latestVersionCode = null;
        _latestUrl = null;
        _latestAssetName = null;
        _latestFileSizeBytes = null;
        _latestNotes = null;
        _minimumSupportedVersion = null;
        _minimumSupportedVersionCode = null;
        _forceUpdateBlockedReason = null;
        _forceUpdateRequired = false;
        _serverPolicyLoaded = false;
      }
      if (configLoaded == true) {
        if ((_latestUrl == null || _latestUrl!.trim().isEmpty) &&
            (mustUpdate || hasUpdate)) {
          await _fillMissingDisplayDataFromGitHub();
        }
      }
      await _restoreDownloadedInstaller(allowPopulateUpdateInfo: false);
    } catch (e) {
      _error = AppUpdateNotice(AppUpdateNoticeKind.checkFailed, error: e);
      await _restoreDownloadedInstaller(allowPopulateUpdateInfo: true);
      if (hasDownloadedInstaller) _error = null;
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<bool?> _checkServerConfigForStartup() async {
    try {
      return await _checkServerConfig();
    } on _BackendUpdateCheckException catch (e) {
      if (!e.allowGitHubFallback) rethrow;
      debugPrint(
        '[AppUpdate] startup backend compatibility fallback: ${e.message}',
      );
      return null;
    }
  }

  Future<bool?> _checkServerConfig() async {
    try {
      final base = _serverBaseUrl;
      if (base.isEmpty && !kIsWeb) return null;
      final uri = _backendUri(base, '/api/config');
      final resp = await _httpClient
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 404) return null;
      if (resp.statusCode != 200) {
        throw _BackendUpdateCheckException(
          '检查更新失败：/api/config 返回 ${resp.statusCode}',
        );
      }
      final decoded = json.decode(utf8.decode(resp.bodyBytes));
      if (decoded is! Map) {
        throw const _BackendUpdateCheckException('检查更新失败：/api/config 返回结构错误');
      }
      final rawConfig = Map<String, dynamic>.from(decoded);
      final contractDiagnosis = _backendContractDiagnosisText(rawConfig);
      if (contractDiagnosis != null) {
        throw _BackendUpdateCheckException(
          '检查更新失败：当前后端未部署本版本更新接口：/api/mobile/apps/duoyi/update。$contractDiagnosis',
          allowGitHubFallback: true,
        );
      }
      final data = decoded['app_update'] is Map
          ? Map<String, dynamic>.from(decoded['app_update'] as Map)
          : rawConfig;
      final rawLatest = _stringValue(data['latest_version']);
      final latest = _versionAtLeastCurrent(rawLatest);
      final latestCode = _versionCodeAtLeastCurrent(
        rawLatest,
        _intValue(data['latest_version_code']),
      );
      final rawDownloadUrl = _resolveBackendUrl(
        base,
        _stringValue(data['update_download_url']),
      );
      final notes = _authoredText(data['update_notes']);
      final rawMinimum = _stringValue(data['minimum_supported_version']);
      final minimum = _versionAtLeastCurrent(rawMinimum);
      final minimumCode = _versionCodeAtLeastCurrent(
        rawMinimum,
        _intValue(data['minimum_supported_version_code']),
      );
      final downloadUrl = _sanitizeDownloadUrlForVersion(
        rawDownloadUrl,
        latest.isEmpty ? minimum : latest,
      );
      final hasNewerLatest =
          _hasNewerVersionCode(latestCode) ||
          (latest.isNotEmpty && compareAppVersions(latest, currentVersion) > 0);
      final hasRaisedMinimum =
          _hasNewerVersionCode(minimumCode) ||
          (minimum.isNotEmpty &&
              compareAppVersions(minimum, currentVersion) > 0);
      final policyEnabled =
          data['force_update_required'] == true ||
          data['force_app_update_enabled'] == true;
      final hasPolicy =
          downloadUrl.isNotEmpty ||
          notes.isNotEmpty ||
          hasNewerLatest ||
          hasRaisedMinimum ||
          policyEnabled;
      if (!hasPolicy) return false;
      _latestVersion = latest.isEmpty ? null : latest;
      _latestVersionCode = latestCode;
      _latestUrl = downloadUrl.isEmpty ? null : downloadUrl;
      _latestAssetName = _assetNameFromUrl(downloadUrl);
      _latestFileSizeBytes = null;
      _latestNotes = notes.isEmpty ? null : notes;
      _minimumSupportedVersion = minimum.isEmpty ? null : minimum;
      _minimumSupportedVersionCode = minimumCode;
      _forceUpdateBlockedReason = null;
      _forceUpdateRequired = policyEnabled;
      _serverPolicyLoaded = true;
      return true;
    } on _BackendUpdateCheckException {
      rethrow;
    } catch (e) {
      throw _BackendUpdateCheckException('检查更新失败：读取 /api/config 失败：$e');
    }
  }

  Future<bool?> _checkBackendMobileUpdate() async {
    try {
      final base = _serverBaseUrl;
      if (base.isEmpty && !kIsWeb) return null;
      final effectiveCurrentVersionCode =
          currentVersionCode ?? _versionToCode(currentVersion);
      final uri = _backendUri(
        base,
        '/api/mobile/apps/duoyi/update',
        queryParameters: {
          'current_version': currentVersion,
          'current_version_code': effectiveCurrentVersionCode.toString(),
        },
      );
      final resp = await _httpClient
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 404) return null;
      if (resp.statusCode != 200) {
        throw _BackendUpdateCheckException(
          '检查更新失败：移动端更新接口返回 ${resp.statusCode}',
        );
      }
      final decoded = json.decode(utf8.decode(resp.bodyBytes));
      if (decoded is! Map) {
        throw const _BackendUpdateCheckException('检查更新失败：移动端更新接口返回结构错误');
      }
      final data = Map<String, dynamic>.from(decoded);
      final contractDiagnosis = _backendContractDiagnosisText(data);
      if (contractDiagnosis != null) {
        throw _BackendUpdateCheckException(
          '检查更新失败：当前后端未部署本版本更新接口：/api/mobile/apps/duoyi/update。$contractDiagnosis',
          allowGitHubFallback: true,
        );
      }
      final rawLatest = _stringValue(data['latest_version_name']);
      final latest = _versionAtLeastCurrent(rawLatest);
      final latestCode = _versionCodeAtLeastCurrent(
        rawLatest,
        _intValue(data['latest_version_code']),
      );
      final rawDownloadUrl = _resolveBackendUrl(
        base,
        _stringValue(data['download_url']),
      );
      final notes = _authoredText(data['release_notes']);
      final rawMinimum = _stringValue(data['minimum_supported_version']);
      final minimum = _versionAtLeastCurrent(rawMinimum);
      final minimumCode = _versionCodeAtLeastCurrent(
        rawMinimum,
        _intValue(data['minimum_supported_version_code']),
      );
      final downloadUrl = _sanitizeDownloadUrlForVersion(
        rawDownloadUrl,
        latest.isEmpty ? minimum : latest,
      );
      final blockedReason = _authoredText(data['force_update_blocked_reason']);
      final available =
          data['available'] == true ||
          _hasNewerVersionCode(latestCode) ||
          (latest.isNotEmpty && compareAppVersions(latest, currentVersion) > 0);
      final belowMinimum =
          _hasNewerVersionCode(minimumCode) ||
          (minimum.isNotEmpty &&
              compareAppVersions(currentVersion, minimum) < 0);
      final policyEnabled =
          data['force_update_required'] == true ||
          data['force_app_update_enabled'] == true;
      final forceUpdate =
          data['force_update'] == true ||
          (policyEnabled && (available || belowMinimum));
      if (!available && !forceUpdate && notes.isEmpty && downloadUrl.isEmpty) {
        return false;
      }
      final rawFileSize = _intValue(data['file_size']);
      _latestVersion = latest.isEmpty ? null : latest;
      _latestVersionCode = latestCode;
      _latestUrl = downloadUrl.isEmpty ? null : downloadUrl;
      _latestAssetName = _assetNameFromUrl(downloadUrl);
      _latestFileSizeBytes = (rawFileSize != null && rawFileSize > 0)
          ? rawFileSize
          : null;
      _latestNotes = notes.isEmpty ? null : notes;
      _minimumSupportedVersion = minimum.isEmpty ? null : minimum;
      _minimumSupportedVersionCode = minimumCode;
      _forceUpdateBlockedReason = blockedReason.isEmpty ? null : blockedReason;
      _forceUpdateRequired = forceUpdate;
      _serverPolicyLoaded = true;
      return true;
    } on _BackendUpdateCheckException {
      rethrow;
    } catch (e) {
      throw _BackendUpdateCheckException('检查更新失败：读取移动端更新接口失败：$e');
    }
  }

  String get _serverBaseUrl => backendBaseUrl ?? AppConfig.bakedServerUrl;

  String _stringValue(dynamic value) => (value ?? '').toString().trim();

  // Only externally authored strings belong in notes and policy-reason fields.
  // Whitespace detects absence; supplied text is retained exactly for display.
  String _authoredText(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : '';

  String _versionAtLeastCurrent(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) return '';
    return compareAppVersions(currentVersion, normalized) > 0
        ? currentVersion
        : normalized;
  }

  int? _versionCodeAtLeastCurrent(String version, int? code) {
    if (code == null) return null;
    final normalized = version.trim();
    if (normalized.isEmpty) return code;
    if (compareAppVersions(currentVersion, normalized) <= 0) return code;
    final currentCode = currentVersionCode ?? _versionToCode(currentVersion);
    return code < currentCode ? currentCode : code;
  }

  Future<void> _checkWebManifest() async {
    _latestUrl = null;
    _latestAssetName = null;
    _latestFileSizeBytes = null;
    _latestNotes = null;
    _minimumSupportedVersion = null;
    _minimumSupportedVersionCode = null;
    _forceUpdateBlockedReason = null;
    _forceUpdateRequired = false;
    _serverPolicyLoaded = false;
    _downloadedFilePath = null;
    try {
      final manifestUri = Uri.base
          .resolve('version.json')
          .replace(
            queryParameters: {
              't': DateTime.now().millisecondsSinceEpoch.toString(),
            },
          );
      final resp = await _httpClient
          .get(manifestUri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) {
        throw _BackendUpdateCheckException(
          '检查更新失败：version.json 返回 ${resp.statusCode}',
        );
      }
      final decoded = json.decode(utf8.decode(resp.bodyBytes));
      if (decoded is! Map) {
        throw const _BackendUpdateCheckException('检查更新失败：version.json 返回结构错误');
      }
      final version = _stringValue(decoded['version']);
      final buildNumber = _intValue(decoded['build_number']);
      _latestVersion = version.isEmpty ? null : version;
      _latestVersionCode = buildNumber;
      _error = null;
    } catch (e) {
      _latestVersion = null;
      _latestVersionCode = null;
      _error = AppUpdateNotice(AppUpdateNoticeKind.checkFailed, error: e);
    }
  }

  int? _intValue(dynamic value) {
    if (value is int) return value;
    return int.tryParse(_stringValue(value));
  }

  bool _hasNewerVersionCode(int? code) {
    final current = currentVersionCode;
    return current != null && current > 0 && code != null && code > current;
  }

  String _resolveBackendUrl(String base, String value) {
    final raw = value.trim();
    if (raw.isEmpty) return '';
    final parsed = Uri.tryParse(raw);
    if (parsed != null && parsed.hasScheme) return raw;
    if (raw.startsWith('//')) return 'https:$raw';
    final baseUri = _backendUri(base, '/');
    return baseUri.resolve(raw).toString();
  }

  String _sanitizeDownloadUrlForVersion(String url, String targetVersion) {
    if (_downloadUrlLooksStaleForVersion(url, targetVersion)) return '';
    return url;
  }

  bool _downloadUrlLooksStaleForVersion(String url, String targetVersion) {
    final clean = Uri.decodeFull(url.trim()).toLowerCase();
    final target = _normalizeVersionToken(targetVersion);
    if (clean.isEmpty || target.isEmpty) return false;
    if (clean.contains(target)) return false;

    final matches = RegExp(
      r'(?:^|[^0-9])v?([0-9]+\.[0-9]+\.[0-9]+)(?=[^0-9]|$)',
    ).allMatches(clean);
    for (final match in matches) {
      final found = _normalizeVersionToken(match.group(1) ?? '');
      if (found.isEmpty) continue;
      if (compareAppVersions(found, target) < 0) return true;
    }
    return false;
  }

  String _normalizeVersionToken(String value) => value
      .trim()
      .toLowerCase()
      .replaceFirst(RegExp(r'^v'), '')
      .split('-')
      .first
      .split('+')
      .first;

  Uri _backendUri(
    String base,
    String path, {
    Map<String, String>? queryParameters,
  }) {
    final cleanPath = path.startsWith('/') ? path : '/$path';
    if (base.trim().isEmpty) {
      return Uri.parse(cleanPath).replace(queryParameters: queryParameters);
    }
    var cleanBase = base.trim().replaceFirst(RegExp(r'/+$'), '');
    if (_hasBackendApiPrefix(cleanPath) &&
        cleanBase.endsWith(String.fromCharCodes(const [47, 97, 112, 105]))) {
      cleanBase = cleanBase.substring(0, cleanBase.length - 4);
    }
    return Uri.parse(
      '$cleanBase$cleanPath',
    ).replace(queryParameters: queryParameters);
  }

  bool _hasBackendApiPrefix(String value) {
    if (value.length < 4) return false;
    return value.codeUnitAt(0) == 47 &&
        value.codeUnitAt(1) == 97 &&
        value.codeUnitAt(2) == 112 &&
        value.codeUnitAt(3) == 105 &&
        (value.length == 4 || value.codeUnitAt(4) == 47);
  }

  String? _backendContractDiagnosisText(Map<String, dynamic> decoded) {
    final contractVersion = _stringValue(decoded['api_contract_version']);
    final routesHash = _stringValue(decoded['required_routes_hash']);
    final missingContract = contractVersion.isEmpty;
    final outdatedContract =
        contractVersion.isNotEmpty &&
        _compareApiContractVersions(
              contractVersion,
              ApiClient.requiredApiContractVersion,
            ) <
            0;
    final missingRoutesHash = routesHash.isEmpty;
    final mismatchedRoutesHash =
        routesHash.isNotEmpty &&
        routesHash != ApiClient.requiredApiContractRoutesHash;
    if (!missingContract &&
        !outdatedContract &&
        !missingRoutesHash &&
        !mismatchedRoutesHash) {
      return null;
    }

    final serverVersion = _stringValue(decoded['version']);
    final features = decoded['features'];
    final featureSummary = features is Map
        ? features.entries
              .where((entry) => entry.value == true)
              .map((entry) => entry.key.toString())
              .join(', ')
        : '';
    final parts = <String>[
      if (serverVersion.isNotEmpty) '后端版本 $serverVersion。',
      if (missingContract)
        '缺少接口契约 api_contract_version。'
      else if (outdatedContract)
        '接口契约 $contractVersion 低于客户端要求 ${ApiClient.requiredApiContractVersion}。',
      if (missingRoutesHash)
        '缺少必备路由摘要 required_routes_hash。'
      else if (mismatchedRoutesHash)
        '必备路由摘要 $routesHash 与客户端要求 ${ApiClient.requiredApiContractRoutesHash} 不一致。',
      '请部署当前 backend/main.py 后再重试。',
      if (featureSummary.isNotEmpty) '已声明能力：$featureSummary。',
    ];
    return parts.join('');
  }

  int _compareApiContractVersions(String left, String right) {
    final a = _apiContractVersionParts(left);
    final b = _apiContractVersionParts(right);
    for (var i = 0; i < a.length; i++) {
      final diff = a[i].compareTo(b[i]);
      if (diff != 0) return diff;
    }
    return 0;
  }

  List<int> _apiContractVersionParts(String value) {
    final match = RegExp(
      r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:\.(\d+))?$',
    ).firstMatch(value.trim());
    if (match != null) {
      return [
        int.tryParse(match.group(1) ?? '') ?? 0,
        int.tryParse(match.group(2) ?? '') ?? 0,
        int.tryParse(match.group(3) ?? '') ?? 0,
        int.tryParse(match.group(4) ?? '') ?? 0,
      ];
    }
    final parts = value
        .trim()
        .split(RegExp(r'[^0-9]+'))
        .where((part) => part.isNotEmpty)
        .map((part) => int.tryParse(part) ?? 0)
        .toList();
    return [for (var i = 0; i < 4; i++) i < parts.length ? parts[i] : 0];
  }

  int _versionToCode(String value) {
    final parts = value
        .trim()
        .replaceFirst(RegExp(r'^v'), '')
        .split('-')
        .first
        .split('+')
        .first
        .split('.')
        .map((part) => int.tryParse(part) ?? 0)
        .toList(growable: false);
    final major = parts.isNotEmpty ? parts[0] : 0;
    final minor = parts.length > 1 ? parts[1] : 0;
    final patch = parts.length > 2 ? parts[2] : 0;
    return major * 100000 + minor * 10000 + patch;
  }

  String? _assetNameFromUrl(String url) {
    if (url.trim().isEmpty) return null;
    final parsed = Uri.tryParse(url);
    final segment = parsed == null || parsed.pathSegments.isEmpty
        ? ''
        : parsed.pathSegments.last.trim();
    return segment.isEmpty ? null : Uri.decodeComponent(segment);
  }

  Future<void> _mergeGitHubLatestRelease({
    required bool keepServerPolicy,
    required bool fillMissingOnly,
  }) async {
    final uri = Uri.parse('https://api.github.com/repos/$repo/releases/latest');
    final resp = await _httpClient
        .get(
          uri,
          headers: {
            'User-Agent': 'duoyi/1.0',
            'Accept': 'application/vnd.github+json',
          },
        )
        .timeout(const Duration(seconds: 8));
    if (resp.statusCode == 404) {
      if (!keepServerPolicy) {
        _latestVersion = null;
        _latestFileSizeBytes = null;
        _error = const AppUpdateNotice(AppUpdateNoticeKind.releaseNotPublished);
      }
      return;
    }
    if (resp.statusCode != 200) {
      if (!keepServerPolicy) {
        _error = const AppUpdateNotice(AppUpdateNoticeKind.checkFailed);
      }
      return;
    }
    final data = json.decode(utf8.decode(resp.bodyBytes));
    final releaseVersion = (data['tag_name'] as String?)?.trim();
    final releaseNotes = _authoredText(data['body']);
    final assets = data['assets'];
    Map? asset;
    if (assets is List) {
      asset = _selectBestApkAsset(assets, targetVersion: releaseVersion);
    }
    int? fileSize;
    if (asset != null) {
      final rawSize = _intValue(asset['size']);
      if (rawSize != null && rawSize > 0) fileSize = rawSize;
    }
    if (!fillMissingOnly) {
      _latestVersion = releaseVersion;
      _latestVersionCode = releaseVersion == null
          ? null
          : _versionToCode(releaseVersion);
      _latestNotes = releaseNotes.isEmpty ? null : releaseNotes;
      _latestUrl = asset?['browser_download_url'] as String?;
      _latestAssetName = asset?['name'] as String?;
      _latestFileSizeBytes = fileSize;
      return;
    }
    // Backend policy owns the target. A different release must never provide
    // its notes or APK while retaining the backend's minimum/build/force facts.
    final targetVersion = _latestVersion ?? _minimumSupportedVersion;
    if (releaseVersion == null ||
        targetVersion == null ||
        releaseVersion.replaceFirst(RegExp(r'^v'), '') !=
            targetVersion.trim().replaceFirst(RegExp(r'^v'), '')) {
      return;
    }
    _latestFileSizeBytes ??= fileSize;
    if ((_latestNotes == null || _latestNotes!.trim().isEmpty) &&
        releaseNotes.isNotEmpty) {
      _latestNotes = releaseNotes;
    }
    if ((_latestUrl == null || _latestUrl!.trim().isEmpty) && asset != null) {
      _latestUrl = asset['browser_download_url'] as String?;
      _latestAssetName = asset['name'] as String?;
    }
  }

  Future<void> _fillMissingDisplayDataFromGitHub() async {
    if (!_serverPolicyLoaded) return;
    final versionMissing =
        _latestVersion == null || _latestVersion!.trim().isEmpty;
    final notesMissing = _latestNotes == null || _latestNotes!.trim().isEmpty;
    final urlMissing = _latestUrl == null || _latestUrl!.trim().isEmpty;
    if (!versionMissing && !notesMissing && !urlMissing) {
      return;
    }
    await _mergeGitHubLatestRelease(
      keepServerPolicy: true,
      fillMissingOnly: true,
    );
  }

  @visibleForTesting
  String debugFormatReleaseNotesForTest(String? notes) =>
      _formatReleaseNotes(notes);

  @visibleForTesting
  void debugSetUpdatePolicyForTest({
    String? latestVersion,
    int? latestVersionCode,
    String? minimumSupportedVersion,
    int? minimumSupportedVersionCode,
    bool forceUpdateRequired = false,
    String? latestUrl,
  }) {
    _latestVersion = latestVersion;
    _latestVersionCode = latestVersionCode;
    _minimumSupportedVersion = minimumSupportedVersion;
    _minimumSupportedVersionCode = minimumSupportedVersionCode;
    _forceUpdateRequired = forceUpdateRequired;
    _latestUrl = latestUrl;
    _latestAssetName = _assetNameFromUrl(latestUrl ?? '');
  }

  @visibleForTesting
  void debugSetDownloadStateForTest({
    bool? checking,
    bool? downloading,
    bool? installing,
    double? progress,
    int? downloadedBytes,
    int? totalBytes,
    double? speedBytesPerSecond,
    int? latestFileSizeBytes,
    AppUpdateNotice? errorNotice,
    bool clearError = false,
  }) {
    if (checking != null) _checking = checking;
    if (downloading != null) _downloading = downloading;
    if (installing != null) _installing = installing;
    if (progress != null) _downloadProgress = progress;
    if (downloadedBytes != null) _downloadedBytes = downloadedBytes;
    if (totalBytes != null) _downloadTotalBytes = totalBytes;
    if (speedBytesPerSecond != null) {
      _downloadSpeedBytesPerSecond = speedBytesPerSecond;
    }
    if (latestFileSizeBytes != null) _latestFileSizeBytes = latestFileSizeBytes;
    _error = clearError ? null : errorNotice ?? _error;
    notifyListeners();
  }

  @visibleForTesting
  bool debugWouldServerPolicyForceForTest({
    required Map<String, dynamic> data,
  }) {
    final latest = _stringValue(data['latest_version']);
    final minimum = _stringValue(data['minimum_supported_version']);
    final force = data['force_update_required'] == true;
    return shouldForceAppUpdate(
      currentVersion: currentVersion,
      latestVersion: latest.isEmpty ? null : latest,
      minimumSupportedVersion: minimum.isEmpty ? null : minimum,
      forceUpdateRequired: force,
    );
  }

  Future<void> _restoreDownloadedInstaller({
    required bool allowPopulateUpdateInfo,
  }) async {
    final prefs = await _downloadedInstallerPrefs();
    if (prefs == null) {
      _downloadedFilePath = null;
      return;
    }
    final path = (prefs.getString(_downloadedPathKey) ?? '').trim();
    if (path.isEmpty) {
      _downloadedFilePath = null;
      return;
    }
    final exists = await AppUpdateInstaller.downloadedFileExists(path);
    if (!exists) {
      await _clearDownloadedInstaller(prefs);
      return;
    }

    final cachedVersion = (prefs.getString(_downloadedVersionKey) ?? '').trim();
    final cachedVersionCode = prefs.getInt(_downloadedVersionCodeKey);
    final cachedUrl = (prefs.getString(_downloadedUrlKey) ?? '').trim();
    if (_downloadUrlLooksStaleForVersion(cachedUrl, cachedVersion)) {
      await _clearDownloadedInstaller(prefs);
      return;
    }
    if (!_isNewerThanCurrent(cachedVersion, cachedVersionCode)) {
      await _clearDownloadedInstaller(prefs);
      return;
    }
    if (!_cachedInstallerMatchesLoadedUpdate(
      version: cachedVersion,
      versionCode: cachedVersionCode,
      url: cachedUrl,
      allowPopulateUpdateInfo: allowPopulateUpdateInfo,
    )) {
      _downloadedFilePath = null;
      return;
    }

    _downloadedFilePath = path;
    if (allowPopulateUpdateInfo) {
      _latestVersion ??= cachedVersion.isEmpty ? null : cachedVersion;
      _latestVersionCode ??= cachedVersionCode;
      if ((_latestUrl == null || _latestUrl!.trim().isEmpty) &&
          cachedUrl.isNotEmpty) {
        _latestUrl = cachedUrl;
      }
      final cachedAssetName = (prefs.getString(_downloadedAssetNameKey) ?? '')
          .trim();
      if ((_latestAssetName == null || _latestAssetName!.trim().isEmpty) &&
          cachedAssetName.isNotEmpty) {
        _latestAssetName = cachedAssetName;
      }
    }
  }

  bool _cachedInstallerMatchesLoadedUpdate({
    required String version,
    required int? versionCode,
    required String url,
    required bool allowPopulateUpdateInfo,
  }) {
    final loadedHasUpdate = _isNewerThanCurrent(
      _latestVersion,
      _latestVersionCode,
    );
    if (!loadedHasUpdate) return allowPopulateUpdateInfo;

    final loadedVersion = _latestVersion?.trim();
    if (loadedVersion != null &&
        loadedVersion.isNotEmpty &&
        version.isNotEmpty &&
        compareAppVersions(loadedVersion, version) != 0) {
      return false;
    }
    if (_latestVersionCode != null &&
        versionCode != null &&
        _latestVersionCode != versionCode) {
      return false;
    }
    final loadedUrl = _latestUrl?.trim();
    if (loadedUrl != null &&
        loadedUrl.isNotEmpty &&
        url.isNotEmpty &&
        loadedUrl != url) {
      return false;
    }
    return true;
  }

  bool _isNewerThanCurrent(String? version, int? versionCode) {
    if (_hasNewerVersionCode(versionCode)) return true;
    final normalized = version?.trim();
    return normalized != null &&
        normalized.isNotEmpty &&
        compareAppVersions(normalized, currentVersion) > 0;
  }

  Future<void> _rememberDownloadedInstaller(String path) async {
    final prefs = await _downloadedInstallerPrefs();
    if (prefs == null) return;
    await prefs.setString(_downloadedPathKey, path);
    final version = _latestVersion?.trim();
    if (version != null && version.isNotEmpty) {
      await prefs.setString(_downloadedVersionKey, version);
    }
    final versionCode = _latestVersionCode;
    if (versionCode != null) {
      await prefs.setInt(_downloadedVersionCodeKey, versionCode);
    }
    final url = _latestUrl?.trim();
    if (url != null && url.isNotEmpty) {
      await prefs.setString(_downloadedUrlKey, url);
    }
    final assetName = _latestAssetName?.trim();
    if (assetName != null && assetName.isNotEmpty) {
      await prefs.setString(_downloadedAssetNameKey, assetName);
    }
  }

  Future<void> _clearDownloadedInstaller([SharedPreferences? prefs]) async {
    _downloadedFilePath = null;
    final storage = prefs ?? await _downloadedInstallerPrefs();
    if (storage == null) return;
    await storage.remove(_downloadedPathKey);
    await storage.remove(_downloadedVersionKey);
    await storage.remove(_downloadedVersionCodeKey);
    await storage.remove(_downloadedUrlKey);
    await storage.remove(_downloadedAssetNameKey);
  }

  Future<SharedPreferences?> _downloadedInstallerPrefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<bool> _tryInstallDownloadedInstaller() async {
    await _restoreDownloadedInstaller(allowPopulateUpdateInfo: true);
    final path = _downloadedFilePath;
    if (path == null || path.trim().isEmpty) return false;
    final canInstall = await AppUpdateInstaller.canInstallPackages();
    if (!canInstall) {
      _error = const AppUpdateNotice(
        AppUpdateNoticeKind.installPermissionRequired,
      );
      notifyListeners();
      await AppUpdateInstaller.openInstallPermissionSettings();
      return true;
    }
    _error = null;
    _installing = true;
    notifyListeners();
    try {
      await AppUpdateInstaller.installApk(path);
    } finally {
      _installing = false;
      notifyListeners();
    }
    return true;
  }

  void cancelDownload() {
    if (!_downloading) return;
    _downloadCancelRequested = true;
    AppUpdateInstaller.cancelActiveDownload();
    _resetCancelledDownload();
    notifyListeners();
  }

  void _resetCancelledDownload() {
    _downloading = false;
    _installing = false;
    _downloadProgress = null;
    _downloadedBytes = 0;
    _downloadTotalBytes = null;
    _downloadSpeedBytesPerSecond = null;
    _error = null;
  }

  Future<void> downloadAndInstallLatest() async {
    if (_downloading || _installing) return;
    if (!AppUpdateInstaller.supportsInstall) {
      _error = const AppUpdateNotice(
        AppUpdateNoticeKind.unsupportedInstallPlatform,
      );
      notifyListeners();
      return;
    }
    try {
      if (await _tryInstallDownloadedInstaller()) return;
    } catch (e) {
      _error = AppUpdateNotice(AppUpdateNoticeKind.downloadFailed, error: e);
      notifyListeners();
      return;
    }
    if (_latestUrl == null) {
      _error = const AppUpdateNotice(AppUpdateNoticeKind.noDownloadableApk);
      notifyListeners();
      return;
    }

    // A cancelled request can finish unwinding after a retry has started.
    final attempt = ++_downloadAttempt;
    bool cancelled() => _downloadCancelRequested || attempt != _downloadAttempt;

    _error = null;
    _downloadCancelRequested = false;
    _downloading = true;
    _installing = false;
    _downloadProgress = _latestFileSizeBytes == null ? null : 0;
    _downloadedBytes = 0;
    _downloadTotalBytes = _latestFileSizeBytes;
    _downloadSpeedBytesPerSecond = null;
    _speedSampleAt = DateTime.now();
    _speedSampleBytes = 0;
    _lastDownloadProgressNotifyAt = null;
    _lastNotifiedDownloadProgress = null;
    notifyListeners();
    if (cancelled()) return;

    try {
      final path = await AppUpdateInstaller.downloadApk(
        url: _latestUrl!,
        fileName: _latestAssetName ?? 'duoyi-${latestVersion ?? 'latest'}.apk',
        onProgress: (received, total) {
          if (cancelled()) return;
          _downloadedBytes = received;
          if (total != null && total > 0) {
            _downloadTotalBytes = total;
            _downloadProgress = (received / total).clamp(0, 1).toDouble();
          } else {
            _downloadProgress = null;
          }
          _sampleDownloadSpeed(received);
          if (_shouldNotifyDownloadProgress(_downloadProgress ?? 0)) {
            notifyListeners();
          }
        },
      );
      if (cancelled()) return;
      _downloadedFilePath = path;
      _downloading = false;
      _installing = true;
      _downloadProgress = 1;
      notifyListeners();

      await _rememberDownloadedInstaller(path);
      final canInstall = await AppUpdateInstaller.canInstallPackages();
      if (!canInstall) {
        _installing = false;
        _error = const AppUpdateNotice(
          AppUpdateNoticeKind.installPermissionRequired,
        );
        notifyListeners();
        await AppUpdateInstaller.openInstallPermissionSettings();
        return;
      }

      await AppUpdateInstaller.installApk(path);
    } on AppUpdateDownloadCancelledException {
      if (!cancelled()) _resetCancelledDownload();
    } catch (e) {
      if (!cancelled()) {
        _error = AppUpdateNotice(AppUpdateNoticeKind.downloadFailed, error: e);
      }
    } finally {
      if (!cancelled()) {
        _downloading = false;
        _installing = false;
        notifyListeners();
      }
    }
  }

  void _sampleDownloadSpeed(int received) {
    final now = DateTime.now();
    final sampleAt = _speedSampleAt;
    if (sampleAt != null && received >= _speedSampleBytes) {
      final elapsedMs = now.difference(sampleAt).inMilliseconds;
      if (elapsedMs < 250) return;
      final instant = (received - _speedSampleBytes) / (elapsedMs / 1000.0);
      final previous = _downloadSpeedBytesPerSecond;
      _downloadSpeedBytesPerSecond = previous == null
          ? instant
          : previous * 0.65 + instant * 0.35;
    }
    _speedSampleAt = now;
    _speedSampleBytes = received;
  }

  bool _shouldNotifyDownloadProgress(double progress) {
    final now = DateTime.now();
    final lastProgress = _lastNotifiedDownloadProgress;
    final lastAt = _lastDownloadProgressNotifyAt;
    final interval = _downloadProgress == null
        ? const Duration(milliseconds: 200)
        : const Duration(milliseconds: 160);
    if (lastProgress == null ||
        progress >= 1 ||
        progress - lastProgress >= 0.01 ||
        lastAt == null ||
        now.difference(lastAt) >= interval) {
      _lastNotifiedDownloadProgress = progress;
      _lastDownloadProgressNotifyAt = now;
      return true;
    }
    return false;
  }

  Map? _selectBestApkAsset(List assets, {String? targetVersion}) {
    final apkAssets =
        assets.whereType<Map>().where((a) {
          final name = ((a['name'] as String?) ?? '').toLowerCase();
          return name.endsWith('.apk') &&
              _releaseApkMatchesTarget(a, targetVersion);
        }).toList()..sort(
          (a, b) => _apkScore(
            b,
            targetVersion: targetVersion,
          ).compareTo(_apkScore(a, targetVersion: targetVersion)),
        );

    if (apkAssets.isEmpty) return null;
    return apkAssets.first;
  }

  bool _releaseApkMatchesTarget(Map asset, String? targetVersion) {
    final target = _normalizeVersionToken(targetVersion ?? '');
    final url = _stringValue(asset['browser_download_url']);
    if (target.isEmpty || url.isEmpty) return false;
    final parsed = Uri.tryParse(url);
    if (parsed == null ||
        !const ['https', 'http'].contains(parsed.scheme) ||
        parsed.host.isEmpty) {
      return false;
    }
    final name = _stringValue(asset['name']);
    final versionPattern = RegExp(
      r'(?:^|[^0-9])v?([0-9]+\.[0-9]+\.[0-9]+)(?=[^0-9]|$)',
    );
    // Unversioned assets remain eligible. Every explicit version in the name
    // or URL path must agree with the release; a matching tag alone is not
    // evidence that a stale universal APK belongs to the selected target.
    for (final text in [name, Uri.decodeComponent(parsed.path)]) {
      for (final match in versionPattern.allMatches(text)) {
        if (compareAppVersions(match.group(1)!, target) != 0) return false;
      }
    }
    return true;
  }

  int _apkScore(Map asset, {String? targetVersion}) {
    final name = ((asset['name'] as String?) ?? '').toLowerCase();
    final version = (targetVersion ?? _latestVersion)?.toLowerCase();
    if (version != null && name == 'duoyi-$version.apk') {
      return 100;
    }
    if (name.contains('universal')) return 90;
    if (!RegExp(r'-(armeabi-v7a|arm64-v8a|x86_64)\.apk$').hasMatch(name)) {
      return 80;
    }
    if (name.contains('arm64-v8a')) return 70;
    if (name.contains('armeabi-v7a')) return 60;
    if (name.contains('x86_64')) return 50;
    return 10;
  }

  String _formatReleaseNotes(String? notes) =>
      formatUpdateNotesForDisplay(notes);
}

class _BackendUpdateCheckException implements Exception {
  final String message;
  final bool allowGitHubFallback;

  const _BackendUpdateCheckException(
    this.message, {
    this.allowGitHubFallback = false,
  });

  @override
  String toString() => message;
}

// ignore: unused_element
void _appUpdateRouteContract(ApiClient client) {
  client.get('/api/mobile/apps/duoyi/update');
}
