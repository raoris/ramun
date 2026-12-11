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
}

String formatStarkDateTime(DateTime dt) {
  const months = ['JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'];
  final dd = dt.day.toString().padLeft(2, '0');
  final mon = months[dt.month - 1];
  final yyyy = dt.year.toString();
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final mm = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '$dd $mon $yyyy • ${h.toString().padLeft(2, '0')}:$mm $ampm';
}

String formatStarkDate(DateTime dt) {
  const months = ['JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'];
  final dd = dt.day.toString().padLeft(2, '0');
  return '$dd ${months[dt.month - 1]} ${dt.year}';
}

class StarkHudShell extends StatelessWidget {
  const StarkHudShell({
    super.key,
    required this.screenName,
    required this.roleLabel,
    required this.body,
    required this.onHome,
    required this.onBack,
    required this.onMenu,
    this.telemetry = TelemetryState.idle,
    this.syncLabel = '☁️ SYNCED',
  });

  final String screenName;
  final String roleLabel;
  final Widget body;
  final VoidCallback onHome;
  final VoidCallback onBack;
  final VoidCallback onMenu;
  final TelemetryState telemetry;
  final String syncLabel;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      backgroundColor: StarkColors.bgTop,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [StarkColors.bgTop, StarkColors.bgBottom],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _TopHeader(screenName: screenName, roleLabel: roleLabel, now: now, syncLabel: syncLabel),
              Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(10, 6, 10, 0), child: body)),
              SafeArea(top: false, child: _BottomDock(onMenu: onMenu, onHome: onHome, onBack: onBack, telemetry: telemetry)),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopHeader extends StatelessWidget {
  const _TopHeader({required this.screenName, required this.roleLabel, required this.now, required this.syncLabel});
  final String screenName;
  final String roleLabel;
  final DateTime now;
  final String syncLabel;

  @override
  Widget build(BuildContext context) {
    final nowStr = formatStarkDateTime(now);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Column(
        children: [
          SizedBox(
            height: 24,
            child: Row(
              children: [
                Text('${now.hour.toString().padLeft(2,'0')}:${now.minute.toString().padLeft(2,'0')}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                const SizedBox(width: 6),
                Icon(Icons.chat_bubble_outline, color: Colors.white.withOpacity(0.9), size: 12),
                const SizedBox(width: 4),
                Icon(Icons.notifications_none, color: Colors.white.withOpacity(0.9), size: 12),
                const Spacer(),
                Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black, border: Border.all(color: Colors.white24))),
                const Spacer(),
                Icon(Icons.signal_cellular_alt, color: Colors.white.withOpacity(0.9), size: 12),
                const SizedBox(width: 4),
                Icon(Icons.wifi, color: Colors.white.withOpacity(0.9), size: 12),
                const SizedBox(width: 4),
                const Text('100%', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                const SizedBox(width: 2),
                Icon(Icons.battery_full, color: Colors.white.withOpacity(0.9), size: 14),
              ],
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 48,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('AL-SHEFA', style: TextStyle(color: StarkColors.cyan, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 1.5))),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      Container(width: 20, height: 20, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: StarkColors.cyan, width: 1.5), boxShadow: [BoxShadow(color: StarkColors.cyan.withOpacity(0.4), blurRadius: 8)]), child: Center(child: Container(width: 6, height: 6, decoration: const BoxDecoration(shape: BoxShape.circle, color: StarkColors.cyan)))),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(border: Border.all(color: StarkColors.cyan.withOpacity(0.8)), borderRadius: BorderRadius.circular(4), color: const Color(0xFF08131D)),
                        child: const FittedBox(fit: BoxFit.scaleDown, child: Text('PHYSIOTHERAPY', style: TextStyle(color: StarkColors.gold, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.2))),
                      ),
                    ],
                  ),
                ),
                const Expanded(
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text('CENTER', style: TextStyle(color: StarkColors.cyan, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 1.5))),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Container(height: 1, color: StarkColors.cyan.withOpacity(0.20)),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('${screenName.toUpperCase()} // $nowStr • $syncLabel • ', style: const TextStyle(color: Color(0xFFB0BEC5), fontSize: 10, letterSpacing: 0.6, fontWeight: FontWeight.w500)),
              Icon(Icons.person, size: 11, color: const Color(0xFFB0BEC5)),
              Text(' $roleLabel ▾', style: const TextStyle(color: Color(0xFFB0BEC5), fontSize: 10, letterSpacing: 0.6, fontWeight: FontWeight.w500)),
            ]),
          ),
        ],
      ),
    );
  }
}

enum TelemetryState { idle, active, waiting, danger }

class _BottomDock extends StatelessWidget {
  const _BottomDock({required this.onMenu, required this.onHome, required this.onBack, required this.telemetry});
  final VoidCallback onMenu;
  final VoidCallback onHome;
  final VoidCallback onBack;
  final TelemetryState telemetry;

  Color get lineColor {
    switch (telemetry) {
      case TelemetryState.danger: return StarkColors.danger;
      case TelemetryState.waiting: return StarkColors.gold;
      case TelemetryState.active: return StarkColors.cyan;
      case TelemetryState.idle: return StarkColors.cyan.withOpacity(0.35);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Positioned(left: 0, right: 0, bottom: 0, child: Container(height: 48, color: StarkColors.bgTop, child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(onPressed: onBack, icon: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20), tooltip: 'Back'),
              IconButton(onPressed: onHome, icon: Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.8))), tooltip: 'Home'),
              IconButton(onPressed: onMenu, icon: Container(width: 15, height: 15, decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), border: Border.all(color: Colors.white, width: 1.8))), tooltip: 'Menu'),
            ],
          ))),
        ],
      ),
    );
  }
}

class HudCard extends StatelessWidget {
  const HudCard({super.key, required this.child, this.padding = const EdgeInsets.all(12), this.color = const Color(0xCC0E1D22), this.borderColor = StarkColors.cyan, this.glow = false});
  final Widget child; final EdgeInsets padding; final Color color; final Color borderColor; final bool glow;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor.withOpacity(0.55)),
        boxShadow: [if (glow) BoxShadow(color: borderColor.withOpacity(0.25), blurRadius: 14, spreadRadius: 1)],
      ),
      child: child,
    );
  }
}

class HudSectionTitle extends StatelessWidget {
  const HudSectionTitle(this.text, {super.key, this.color = StarkColors.cyan});
  final String text; final Color color;
  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(width: 3, height: 14, color: color),
      const SizedBox(width: 8),
      Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.1))),
      Container(width: 24, height: 1, color: color.withOpacity(0.5)),
    ]);
  }
}

class HudMetricCard extends StatelessWidget {
  const HudMetricCard({super.key, required this.label, required this.value, required this.color, required this.icon, this.onTap});
  final String label; final String value; final Color color; final IconData icon; final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final card = HudCard(
      borderColor: color,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Icon(icon, color: color, size: 16), const Spacer(), Icon(Icons.north_east, color: color.withOpacity(0.6), size: 12)]),
        const SizedBox(height: 10),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, maxLines: 1, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w900))),
        const SizedBox(height: 4),
        Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: StarkColors.muted, fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
      ]),
    );
    if (onTap == null) return card;
    return InkWell(onTap: onTap, borderRadius: BorderRadius.circular(10), child: card);
  }
}
