import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

const MethodChannel _updaterChannel =
    MethodChannel('com.example.helloworld/updater');
const String _releaseUrl = 'https://github.com/raoris/ramun/releases/latest';

Uri updateUri() => Uri.parse(_releaseUrl);

Future<void> requestAppUpdate() async {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      await _updaterChannel.invokeMethod<void>('checkAndInstall');
      return;
    } on MissingPluginException {
      final uri = updateUri();
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return;
    }
  }
  final uri = updateUri();
  if (await canLaunchUrl(uri)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
