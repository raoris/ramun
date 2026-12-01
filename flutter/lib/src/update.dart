import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

const MethodChannel _updaterChannel =
    MethodChannel('com.example.helloworld/updater');
const String _releaseUrl = 'https://github.com/raoris/ramun/releases/latest';

Uri updateUri() => Uri.parse(_releaseUrl);

bool get supportsAppUpdateCheck =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Future<String> requestAppUpdate() async {
  if (supportsAppUpdateCheck) {
    try {
      return await _updaterChannel.invokeMethod<String>('checkAndInstall') ??
          'unknown';
    } on MissingPluginException {
      return _openReleasePage();
    } on PlatformException catch (error) {
      return 'error: ${error.message ?? error.code}';
    }
  }
  return _openReleasePage();
}

Future<String> _openReleasePage() async {
  final uri = updateUri();
  if (await canLaunchUrl(uri)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
    return 'opened_release_page';
  }
  return 'error: Could not open the release page';
}
