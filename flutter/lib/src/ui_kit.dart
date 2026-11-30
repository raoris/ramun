import 'package:flutter/material.dart';

import 'config.dart';

const double cardRadius = 8;

void showMessage(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger != null) {
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}

void showError(BuildContext context, Object error) =>
    showMessage(context, 'Error: $error');

double toAmount(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString().trim() ?? '') ?? 0;
}

int asNumber(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString().trim() ?? '') ?? 0;
}

String formatMoney(double amount) => '৳${amount.toStringAsFixed(2)}';

String datePart(String value) =>
    value.length >= 10 ? value.substring(0, 10) : value;

Widget uiCard(
  Palette palette, {
  required Widget child,
  EdgeInsetsGeometry padding = const EdgeInsets.all(14),
}) =>
    Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(cardRadius),
        border: Border.all(color: palette.border),
      ),
      child: child,
    );

Widget sectionTitle(String text, Palette palette) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          color: palette.primary,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

Widget statCard(Palette palette, String label, String value) => uiCard(
      palette,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: palette.muted, fontSize: 11)),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: palette.primary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );

Widget emptyText(Palette palette, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        text,
        style: TextStyle(color: palette.muted, fontSize: 12),
      ),
    );

InputDecoration fieldDecoration(Palette palette, String hint) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(cardRadius),
    borderSide: BorderSide(color: palette.border),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: palette.muted, fontSize: 13),
    filled: true,
    fillColor: palette.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: border,
    enabledBorder: border,
    focusedBorder: border,
  );
}

TextField textField(
  Palette palette,
  TextEditingController controller,
  String hint, {
  TextInputType? keyboardType,
  int maxLines = 1,
}) =>
    TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      decoration: fieldDecoration(palette, hint),
    );

ButtonStyle primaryButtonStyle(Palette palette) => FilledButton.styleFrom(
      backgroundColor: palette.primary,
      foregroundColor: palette.onPrimary,
      minimumSize: const Size.fromHeight(44),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(cardRadius),
      ),
    );

ButtonStyle secondaryButtonStyle(Palette palette) => OutlinedButton.styleFrom(
      foregroundColor: palette.secondary,
      side: BorderSide(color: palette.border),
      minimumSize: const Size.fromHeight(44),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(cardRadius),
      ),
    );

IconData iconForAction(String action) {
  final value = action.toLowerCase();
  if (value.contains('patient') || value.contains('registration')) {
    return Icons.people_alt_rounded;
  }
  if (value.contains('schedule') ||
      value.contains('appointment') ||
      value.contains('calendar')) {
    return Icons.calendar_month_rounded;
  }
  if (value.contains('treatment') || value.contains('therapy')) {
    return Icons.healing_rounded;
  }
  if (value.contains('account') || value.contains('payment')) {
    return Icons.account_balance_wallet_rounded;
  }
  if (value.contains('finance') || value.contains('report')) {
    return Icons.show_chart_rounded;
  }
  if (value.contains('file') || value.contains('media') || value.contains('document')) {
    return Icons.folder_open_rounded;
  }
  if (value.contains('backup') || value.contains('restore')) {
    return Icons.backup_rounded;
  }
  if (value.contains('setting') || value.contains('profile')) {
    return Icons.settings_outlined;
  }
  return Icons.medical_services_rounded;
}
