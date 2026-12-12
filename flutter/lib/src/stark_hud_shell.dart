// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import '../hud_components.dart' show StarkColors, TelemetryState, formatStarkDateTime, formatStarkDate;
import '../stark_shell.dart' show UiShellSpec, ShellNodeSpec;
export '../hud_components.dart' show StarkColors, TelemetryState, formatStarkDateTime, formatStarkDate, HudCard, HudSectionTitle, HudMetricCard, HudBadge, hudIcon;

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
    this.shellSpec = UiShellSpec.fallback,
    this.themeColor,
  });

  final String screenName;
  final String roleLabel;
  final Widget body;
  final VoidCallback onHome;
  final VoidCallback onBack;
  final VoidCallback onMenu;
  final TelemetryState telemetry;
  final String syncLabel;
  final UiShellSpec shellSpec;
  final Color Function(String name, Color fallback)? themeColor;

  Color _c(String name, Color fb) => themeColor?.call(name, fb) ?? fb;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final bgTop = _c('bgTop', StarkColors.bgTop);
    final bgBottom = _c('bgBottom', StarkColors.bgBottom);
    return Scaffold(
      backgroundColor: bgTop,
      body: Container(
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [bgTop, bgBottom])),
        child: SafeArea(bottom: false, child: Column(children: [
          _TopHeader(screenName: screenName, roleLabel: roleLabel, now: now, syncLabel: syncLabel, shellSpec: shellSpec, c: _c),
          Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(10, 6, 10, 0), child: body)),
          if (shellSpec.showDock) SafeArea(top: false, child: _BottomDock(onMenu: onMenu, onHome: onHome, onBack: onBack, telemetry: telemetry, c: _c)),
        ])),
      ),
    );
  }
}

class _TopHeader extends StatelessWidget {
  const _TopHeader({required this.screenName, required this.roleLabel, required this.now, required this.syncLabel, required this.shellSpec, required this.c});
  final String screenName; final String roleLabel; final DateTime now; final String syncLabel; final UiShellSpec shellSpec; final Color Function(String, Color) c;
  @override
  Widget build(BuildContext context) {
    return Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 4), child: Column(children: [for (final n in shellSpec.header) _node(n)]));
  }

  Widget _node(ShellNodeSpec n) {
    switch (n.type) {
      case 'statusStrip':
        if (n.props['visible'] == false) return const SizedBox.shrink();
        final showClock = n.props['showClock'] != false;
        final showIcons = n.props['showIcons'] != false;
        return SizedBox(height: 24, child: Row(children: [
          if (showClock) Text('${now.hour.toString().padLeft(2,'0')}:${now.minute.toString().padLeft(2,'0')}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
          if (showClock) const SizedBox(width: 6),
          if (showIcons) Icon(Icons.chat_bubble_outline, color: Colors.white.withOpacity(0.9), size: 12),
          if (showIcons) const SizedBox(width: 4),
          if (showIcons) Icon(Icons.notifications_none, color: Colors.white.withOpacity(0.9), size: 12),
          const Spacer(),
          Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black, border: Border.all(color: Colors.white24))),
          const Spacer(),
          if (showIcons) ...[Icon(Icons.signal_cellular_alt, color: Colors.white.withOpacity(0.9), size: 12), const SizedBox(width: 4), Icon(Icons.wifi, color: Colors.white.withOpacity(0.9), size: 12), const SizedBox(width: 4), const Text('100%', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)), const SizedBox(width: 2), Icon(Icons.battery_full, color: Colors.white.withOpacity(0.9), size: 14)],
        ]));
      case 'brandLockup':
        final left = (n.props['left'] ?? 'AL-SHEFA').toString();
        final center = (n.props['center'] ?? 'PHYSIOTHERAPY').toString();
        final right = (n.props['right'] ?? 'CENTER').toString();
        final cyan = c('cyan', StarkColors.cyan); final gold = c('gold', StarkColors.gold);
        return SizedBox(height: 48, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Align(alignment: Alignment.topLeft, child: Padding(padding: const EdgeInsets.only(top: 6), child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(left, style: TextStyle(color: cyan, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 1.5)))))),
          Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.start, children: [
            Container(width: 20, height: 20, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: cyan, width: 1.5), boxShadow: [BoxShadow(color: cyan.withOpacity(0.4), blurRadius: 8)]), child: Center(child: Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: cyan)))),
            const SizedBox(height: 3),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(border: Border.all(color: cyan.withOpacity(0.8)), borderRadius: BorderRadius.circular(4), color: const Color(0xFF08131D)), child: FittedBox(fit: BoxFit.scaleDown, child: Text(center, style: TextStyle(color: gold, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.2)))),
          ])),
          Expanded(child: Align(alignment: Alignment.topRight, child: Padding(padding: const EdgeInsets.only(top: 6), child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(right, style: TextStyle(color: cyan, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 1.5)))))),
        ]));
      case 'contextLine':
        if (n.props['visible'] == false) return const SizedBox.shrink();
        final cyan = c('cyan', StarkColors.cyan);
        final nowStr = formatStarkDateTime(now);
        return Column(children: [
          const SizedBox(height: 4),
          Container(height: 1, color: cyan.withOpacity(0.20)),
          const SizedBox(height: 5),
          FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${screenName.toUpperCase()} // $nowStr • $syncLabel • ', style: const TextStyle(color: Color(0xFFB0BEC5), fontSize: 10, letterSpacing: 0.6, fontWeight: FontWeight.w500)),
            const Icon(Icons.person, size: 11, color: Color(0xFFB0BEC5)),
            Text(' $roleLabel ▾', style: const TextStyle(color: Color(0xFFB0BEC5), fontSize: 10, letterSpacing: 0.6, fontWeight: FontWeight.w500)),
          ])),
        ]);
      case 'spacer':
        return SizedBox(height: (n.props['height'] as num?)?.toDouble() ?? 4);
      default:
        return const SizedBox.shrink();
    }
  }
}

class _BottomDock extends StatelessWidget {
  const _BottomDock({required this.onMenu, required this.onHome, required this.onBack, required this.telemetry, required this.c});
  final VoidCallback onMenu; final VoidCallback onHome; final VoidCallback onBack; final TelemetryState telemetry; final Color Function(String, Color) c;
  @override
  Widget build(BuildContext context) {
    final bg = c('bgTop', StarkColors.bgTop);
    return SizedBox(height: 52, child: Stack(alignment: Alignment.bottomCenter, children: [
      Positioned(left: 0, right: 0, bottom: 0, child: Container(height: 48, color: bg, child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        IconButton(onPressed: onBack, icon: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20), tooltip: 'Back'),
        IconButton(onPressed: onHome, icon: Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.8))), tooltip: 'Home'),
        IconButton(onPressed: onMenu, icon: Container(width: 15, height: 15, decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), border: Border.all(color: Colors.white, width: 1.8))), tooltip: 'Menu'),
      ]))),
    ]));
  }
}
