import 'package:flutter/material.dart';

class ModuleItem {
  const ModuleItem(this.label, this.action, this.icon);

  final String label;
  final String action;
  final IconData icon;

  static const List<ModuleItem> fallback = <ModuleItem>[
    ModuleItem('Schedule', 'schedule', Icons.calendar_month_rounded),
    ModuleItem('Treatment', 'treatment', Icons.healing_rounded),
    ModuleItem('Accounts', 'patient_accounts', Icons.account_balance_wallet_rounded),
    ModuleItem('Finance', 'financial_reports', Icons.show_chart_rounded),
    ModuleItem('Files & media', 'files_media', Icons.folder_open_rounded),
    ModuleItem('Backup', 'backup_restore', Icons.backup_rounded),
    ModuleItem('Settings', 'settings', Icons.settings_outlined),
    ModuleItem('Patients', 'patients', Icons.people_alt_rounded),
  ];
}
