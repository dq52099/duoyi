import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

typedef AppUpdateProgress = void Function(int receivedBytes, int? totalBytes);

class AppUpdateDownloadCancelledException implements Exception {
  const AppUpdateDownloadCancelledException();

  @override
  String toString() => 'AppUpdateDownloadCancelledException';
}

class AppUpdateInstaller {
  static const _channel = MethodChannel('duoyi/update');
  static http.Client? _activeClient;
  static int _downloadToken = 0;

  static bool get supportsInstall {
    try {
      return Platform.isAndroid;
    } catch (_) {
      return false;
    }
  }

  static void cancelActiveDownload() {
    _downloadToken++;
    _activeClient?.close();
  }

  static Future<String> downloadApk({
    required String url,
    required String fileName,
    required AppUpdateProgress onProgress,
  }) async {
    final dir = Directory('${Directory.systemTemp.path}/duoyi_updates');
    final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final file = File('${dir.path}/$safeName');
    final token = ++_downloadToken;
    // A retry can begin while the cancelled download is still closing its sink.
    final partial = File('${file.path}.$token.part');
    _activeClient?.close();
    final client = http.Client();
    _activeClient = client;

    void checkCancellation() {
      if (token != _downloadToken) {
        throw const AppUpdateDownloadCancelledException();
      }
    }

    try {
      await dir.create(recursive: true);
      checkCancellation();
      final request = http.Request('GET', Uri.parse(url))
        ..headers['User-Agent'] = 'duoyi/update'
        ..headers['Accept'] = 'application/vnd.android.package-archive,*/*';
      final response = await client.send(request);
      checkCancellation();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          '下载失败: HTTP ${response.statusCode}',
          uri: Uri.parse(url),
        );
      }
      final total = response.contentLength;
      var received = 0;
      final sink = partial.openWrite();
      try {
        await for (final chunk in response.stream) {
          checkCancellation();
          received += chunk.length;
          sink.add(chunk);
          onProgress(received, total);
          checkCancellation();
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      checkCancellation();
      if (total != null && received < total) {
        throw const HttpException('Incomplete APK download');
      }
      await partial.rename(file.path);
      checkCancellation();
      return file.path;
    } catch (_) {
      try {
        if (await partial.exists()) await partial.delete();
      } on FileSystemException {
        // Preserve the download failure even if temporary file cleanup fails.
      }
      checkCancellation();
      rethrow;
    } finally {
      if (identical(_activeClient, client)) _activeClient = null;
      client.close();
    }
  }

  static Future<bool> canInstallPackages() async {
    if (!supportsInstall) return false;
    return await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
  }

  static Future<void> openInstallPermissionSettings() async {
    if (!supportsInstall) return;
    await _channel.invokeMethod<void>('openInstallPermissionSettings');
  }

  static Future<bool> downloadedFileExists(String path) async {
    if (path.trim().isEmpty) return false;
    return File(path).exists();
  }

  static Future<void> installApk(String path) async {
    if (!supportsInstall) {
      throw UnsupportedError('当前平台不支持应用内安装 APK');
    }
    await _channel.invokeMethod<void>('installApk', {'path': path});
  }
}
