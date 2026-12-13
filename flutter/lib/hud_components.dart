// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

class StarkColors {
  static const bgTop = Color(0xFF060B14);
  static const bgBottom = Color(0xFF060B14);
  static const panel = Color(0xFF0B1424);
  static const cyan = Color(0xFF00F0FF);
  static const gold = Color(0xFFE5B84B);
  static const amber = Color(0xFFFFB300);
  static const danger = Color(0xFFFF3B30);
  static const success = Color(0xFF00E676);
  static const text = Color(0xFFE8F7FF);
  static const muted = Color(0xFF8FA9B8);

  static Color named(String? name, {Color fallback = cyan}) {
    switch (name) {
      case 'bgTop': return bgTop; case 'bgBottom': return bgBottom; case 'panel': return panel;
      case 'cyan': return cyan; case 'gold': return gold; case 'amber': return amber;
      case 'danger': return danger; case 'success': return success; case 'text': return text; case 'muted': return muted;
      case 'white': return Colors.white;
    }
    if (name == null) return fallback;
    final raw = name.trim().replaceFirst('#', '');
    if (raw.length == 6) { final v = int.tryParse(raw, radix: 16); if (v != null) return Color(0xFF000000 | v); }
    if (raw.length == 8) { final v = int.tryParse(raw, radix: 16); if (v != null) return Color(v); }
    return fallback;
  }
}

String formatStarkDateTime(DateTime dt) {
  const months = ['JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'];
  final dd = dt.day.toString().padLeft(2, '0');
  final mon = months[dt.month - 1];
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final mm = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '$dd $mon ${dt.year} • ${h.toString().padLeft(2, '0')}:$mm $ampm';
}

String formatStarkDate(DateTime dt) {
  const months = ['JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'];
  return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
}

enum TelemetryState { idle, active, waiting, danger }

class HudCard extends StatelessWidget {
  const HudCard({super.key, required this.child, this.padding = const EdgeInsets.all(12), this.color = const Color(0xCC0E1D22), this.borderColor = StarkColors.cyan, this.glow = false, this.radius = 10});
  final Widget child; final EdgeInsets padding; final Color color; final Color borderColor; final bool glow; final double radius;
  @override
  Widget build(BuildContext context) => Container(padding: padding, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius), border: Border.all(color: borderColor.withOpacity(0.55)), boxShadow: [if (glow) BoxShadow(color: borderColor.withOpacity(0.25), blurRadius: 14, spreadRadius: 1)]), child: child);
}

class HudSectionTitle extends StatelessWidget {
  const HudSectionTitle(this.text, {super.key, this.color = StarkColors.cyan});
  final String text; final Color color;
  @override
  Widget build(BuildContext context) => Row(children: [Container(width: 3, height: 14, color: color), const SizedBox(width: 8), Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1))), Container(width: 24, height: 1, color: color.withOpacity(0.5))]);
}

class HudMetricCard extends StatelessWidget {
  const HudMetricCard({super.key, required this.label, required this.value, required this.color, required this.icon, this.onTap});
  final String label; final String value; final Color color; final IconData icon; final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final card = HudCard(borderColor: color, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [Icon(icon, color: color, size: 16), const Spacer(), Icon(Icons.north_east, color: color.withOpacity(0.6), size: 12)]), const SizedBox(height: 10), FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, maxLines: 1, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w900))), const SizedBox(height: 4), Text(label, style: const TextStyle(color: StarkColors.muted, fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 0.8))]));
    return onTap == null ? card : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(10), child: card);
  }
}

class HudBadge extends StatelessWidget {
  const HudBadge(this.label, {super.key, this.color = StarkColors.cyan});
  final String label; final Color color;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: color.withOpacity(0.7)), color: color.withOpacity(0.12)), child: Text(label, style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.6)));
}

IconData hudIcon(String? name) {
  switch (name) {
    case 'dashboard': return Icons.dashboard_rounded;
    case 'queue': return Icons.queue_rounded;
    case 'book': return Icons.menu_book_rounded;
    case 'science': return Icons.science_rounded;
    case 'wallet': return Icons.account_balance_wallet_rounded;
    case 'dues': return Icons.request_quote_rounded;
    case 'lockClock': return Icons.lock_clock_rounded;
    case 'backup': return Icons.backup_rounded;
    case 'restore': return Icons.restore_rounded;
    case 'systemUpdateAlt': return Icons.system_update_alt_rounded;
    case 'systemUpdate': return Icons.system_update_rounded;
    case 'switchAccount': return Icons.switch_account_rounded;
    case 'payments': return Icons.payments_outlined;
    case 'moneyOff': return Icons.money_off_csred_outlined;
    case 'chart': return Icons.show_chart_rounded;
    case 'warning': return Icons.warning_amber_rounded;
    case 'people': return Icons.people_outline;
    case 'heart': return Icons.monitor_heart_outlined;
    case 'person': return Icons.person;
    case 'add': return Icons.add;
    case 'check': return Icons.check_circle;
    case 'info': return Icons.info_outline;
    case 'lock': return Icons.lock;
    default: return Icons.circle_outlined;
  }
}
