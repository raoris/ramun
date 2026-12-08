import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Centralized phone-dialer utility for ALSEFA.
///
/// Keeps sanitization, launch, and user-facing error handling in one place so
/// every screen/component invokes the same tested behavior.
class PhoneService {
  const PhoneService._();

  /// Opens the native Android dialer with [phoneNumber] pre-filled.
  ///
  /// This uses a `tel:` URI and only opens the dialer; it never places a call.
  /// Invalid/missing numbers are handled gracefully with a red SnackBar.
  static Future<void> launchDialer(
    BuildContext context,
    String? phoneNumber,
  ) async {
    final sanitized = sanitize(phoneNumber);
    if (sanitized == null) {
      _showError(context, 'Phone number unavailable / ফোন নম্বর নেই');
      return;
    }

    final uri = Uri(scheme: 'tel', path: sanitized);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        // Fallback for devices that reject external-application mode.
        final fallbackLaunched = await launchUrl(
          uri,
          mode: LaunchMode.platformDefault,
        );
        if (!fallbackLaunched && context.mounted) {
          _showError(context, 'Could not open dialer / ডায়ালার খোলা যায়নি');
        }
      }
    } catch (_) {
      if (context.mounted) {
        _showError(context, 'Could not open dialer / ডায়ালার খোলা যায়নি');
      }
    }
  }

  /// Returns a dialer-safe number or null when unusable.
  ///
  /// Rules:
  /// - trims whitespace
  /// - removes spaces, hyphens, parentheses, dots
  /// - preserves a single leading '+' country prefix
  /// - keeps digits only after normalization
  static String? sanitize(String? raw) {
    if (raw == null) return null;
    var value = raw.trim();
    if (value.isEmpty) return null;

    final hasPlus = value.startsWith('+');
    // Remove common formatting chars; keep digits and '+' for now.
    value = value.replaceAll(RegExp(r'[\s\-\(\)\.]'), '');
    value = value.replaceAll(RegExp(r'(?!^\+)[^\d]'), '');
    if (hasPlus && !value.startsWith('+')) value = '+$value';
    value = value.startsWith('+')
        ? '+${value.substring(1).replaceAll(RegExp(r'\D'), '')}'
        : value.replaceAll(RegExp(r'\D'), '');

    if (value.isEmpty || value == '+') return null;

    // BD local numbers (01XXXXXXXXX) -> +8801XXXXXXXXX for reliable dialing.
    if (value.startsWith('01') && value.length == 11) {
      value = '+880${value.substring(1)}';
    } else if (value.startsWith('8801') && value.length == 13) {
      value = '+$value';
    }

    final digits = value.startsWith('+') ? value.substring(1) : value;
    if (digits.length < 6 || digits.length > 15) return null;
    return value;
  }

  static void _showError(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
