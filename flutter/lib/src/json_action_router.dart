import 'package:flutter/material.dart';

import 'phone_service.dart';

/// Routes server-driven JSON actions to native app behaviors.
///
/// Expected action shape:
/// {
///   "type": "TAP_TO_CALL",
///   "params": { "phone_number": "+8801712345678" }
/// }
class JsonActionRouter {
  const JsonActionRouter._();

  static const String tapToCall = 'TAP_TO_CALL';

  /// Dispatches a JSON action. Unknown/null actions are ignored safely.
  static Future<void> dispatch(
    BuildContext context,
    Map<String, dynamic>? actionJson,
  ) async {
    if (actionJson == null) return;
    final type = (actionJson['type'] ?? '').toString().trim().toUpperCase();

    switch (type) {
      case tapToCall:
        final params = _asMap(actionJson['params']);
        final phone = (params['phone_number'] ?? params['phone'] ?? '').toString();
        await PhoneService.launchDialer(context, phone);
        return;
      default:
        return;
    }
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, dynamic v) => MapEntry(key.toString(), v));
    }
    return const <String, dynamic>{};
  }
}
