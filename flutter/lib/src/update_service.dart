import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class UpdateInfo {
  const UpdateInfo({
    required this.available,
    required this.latestTag,
    required this.latestCode,
    required this.currentCode,
    this.releaseUrl = UpdateService.releasesPage,
    this.error,
  });

  final bool available;
  final String latestTag;
  final int latestCode;
  final int currentCode;
  final String releaseUrl;
  final String? error;
}

class UpdateService {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

  static const releasesPage = 'https://github.com/raoris/ramun/releases/latest';
  static const _channel = MethodChannel('com.example.helloworld/updater');

  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<UpdateInfo?> checkForUpdate() async {
    if (!isAndroid) return null;
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('checkForUpdate');
      if (raw == null) return null;
      return UpdateInfo(
        available: raw['available'] == true,
        latestTag: (raw['latestTag'] ?? '').toString(),
        latestCode: (raw['latestCode'] as num?)?.toInt() ?? 0,
        currentCode: (raw['currentCode'] as num?)?.toInt() ?? 0,
        releaseUrl: (raw['releaseUrl'] ?? releasesPage).toString(),
        error: raw['error']?.toString(),
      );
    } catch (error) {
      return UpdateInfo(
        available: false,
        latestTag: '',
        latestCode: 0,
        currentCode: 0,
        error: error.toString(),
      );
    }
  }

  Future<String> downloadAndInstall() async {
    if (!isAndroid) return 'unsupported';
    try {
      final status = await _channel.invokeMethod<String>('downloadAndInstall');
      return status ?? 'unknown';
    } catch (error) {
      return 'error: $error';
    }
  }
}
