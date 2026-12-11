// ignore_for_file: deprecated_member_use
import 'dart:math';

import 'package:flutter/material.dart';

class StarkColors {
  static const bgTop = Color(0xFF061014);
  static const bgBottom = Color(0xFF0B1E22);
  static const panel = Color(0xFF0D1D22);
  static const cyan = Color(0xFF00E5FF);
  static const gold = Color(0xFFD4AF37);
  static const amber = Color(0xFFFFB300);
  static const danger = Color(0xFFFF3B30);
  static const success = Color(0xFF00E676);
  static const text = Color(0xFFD7F7FA);
  static const muted = Color(0xFF7FA6AA);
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        children: [
          SizedBox(
            height: 46,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('AL-SHEFA', style: TextStyle(color: StarkColors.cyan, fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 2.0))),
                  ),
                ),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: StarkColors.cyan.withOpacity(0.6)), color: Colors.black)),
                      const SizedBox(height: 2),
                      const FittedBox(fit: BoxFit.scaleDown, child: Text('PHYSIOTHERAPY', textAlign: TextAlign.center, style: TextStyle(color: StarkColors.gold, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 2.2))),
                    ],
                  ),
                ),
                const Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text('CENTER', style: TextStyle(color: StarkColors.cyan, fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 2.0))),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Container(height: 1, color: StarkColors.cyan.withOpacity(0.25)),
          const SizedBox(height: 6),
          Text(
            '${screenName.toUpperCase()} // ${formatStarkDateTime(now)} • $syncLabel • 👤 $roleLabel ▾',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(color: StarkColors.muted, fontSize: 9.5, letterSpacing: 0.8, fontWeight: FontWeight.w600),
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
      height: 92,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Positioned(left: 0, right: 0, bottom: 0, child: CustomPaint(size: const Size(double.infinity, 72), painter: _DockPainter(color: lineColor))),
          Positioned(left: 18, right: 18, bottom: 10, child: Row(
            children: [
              _DockSideButton(icon: Icons.menu_rounded, color: StarkColors.cyan, onTap: onMenu),
              Expanded(child: _TelemetryLines(color: lineColor, pulse: telemetry == TelemetryState.danger)),
              _ArcReactorButton(onTap: onHome),
              Expanded(child: _TelemetryLines(color: lineColor, pulse: telemetry == TelemetryState.danger, reverse: true)),
              _DockSideButton(icon: Icons.arrow_left_rounded, color: StarkColors.cyan, onTap: onBack),
            ],
          )),
        ],
      ),
    );
  }
}

class _DockPainter extends CustomPainter {
  _DockPainter({required this.color});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill..color = const Color(0xCC08181C);
    final border = Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = StarkColors.cyan.withOpacity(0.45);
    final glow = Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = color.withOpacity(0.18)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final path = Path();
    final mid = size.width / 2;
    path.moveTo(0, size.height);
    path.lineTo(0, 26);
    path.quadraticBezierTo(18, 18, 40, 18);
    path.lineTo(mid - 70, 18);
    path.quadraticBezierTo(mid - 48, 18, mid - 38, 0);
    path.lineTo(mid + 38, 0);
    path.quadraticBezierTo(mid + 48, 18, mid + 70, 18);
    path.lineTo(size.width - 40, 18);
    path.quadraticBezierTo(size.width - 18, 18, size.width, 26);
    path.lineTo(size.width, size.height);
    path.close();
    canvas.drawPath(path, paint);
    canvas.drawPath(path, glow);
    canvas.drawPath(path, border);
    // gold accent line
    final gold = Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = StarkColors.gold.withOpacity(0.35);
    canvas.drawLine(Offset(mid - 34, 2), Offset(mid + 34, 2), gold);
  }
  @override
  bool shouldRepaint(covariant _DockPainter oldDelegate) => oldDelegate.color != color;
}

class _TelemetryLines extends StatefulWidget {
  const _TelemetryLines({required this.color, required this.pulse, this.reverse = false});
  final Color color;
  final bool pulse;
  final bool reverse;
  @override
  State<_TelemetryLines> createState() => _TelemetryLinesState();
}

class _TelemetryLinesState extends State<_TelemetryLines> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          return CustomPaint(painter: _TelemetryPainter(color: widget.color, t: widget.pulse ? _c.value : 0.6, reverse: widget.reverse));
        },
      ),
    );
  }
}

class _TelemetryPainter extends CustomPainter {
  _TelemetryPainter({required this.color, required this.t, required this.reverse});
  final Color color; final double t; final bool reverse;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color.withOpacity(0.25 + 0.55 * t)..strokeWidth = 1.2..style = PaintingStyle.stroke;
    final y = size.height / 2;
    for (var i = 0; i < 3; i++) {
      final yy = y - 6 + i * 6;
      final path = Path()..moveTo(0, yy);
      for (double x = 0; x < size.width; x += 10) {
        final bump = (sin((x / size.width * 4 * pi) + (reverse ? -t * 2 * pi : t * 2 * pi)) * 3);
        path.lineTo(x, yy + bump);
      }
      canvas.drawPath(path, p);
    }
  }
  @override
  bool shouldRepaint(covariant _TelemetryPainter oldDelegate) => oldDelegate.t != t || oldDelegate.color != color;
}

class _DockSideButton extends StatelessWidget {
  const _DockSideButton({required this.icon, required this.color, required this.onTap});
  final IconData icon; final Color color; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        width: 44, height: 44,
        decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xAA0A1A1E), border: Border.all(color: color.withOpacity(0.6)), boxShadow: [BoxShadow(color: color.withOpacity(0.2), blurRadius: 10)]),
        child: Icon(icon, color: color, size: 22),
      ),
    );
  }
}

class _ArcReactorButton extends StatelessWidget {
  const _ArcReactorButton({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 68, height: 68,
        margin: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(colors: [Color(0xFFFFE8A0), StarkColors.gold, Color(0xFF6A5210)]),
          boxShadow: [BoxShadow(color: StarkColors.gold.withOpacity(0.6), blurRadius: 18, spreadRadius: 1), BoxShadow(color: StarkColors.cyan.withOpacity(0.2), blurRadius: 24, spreadRadius: 4)],
          border: Border.all(color: const Color(0xFFFFF0B8), width: 2),
        ),
        child: Container(
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withOpacity(0.7), width: 1.2), color: const Color(0xAA4A3A10)),
          child: const Icon(Icons.home_rounded, color: Colors.white, size: 26),
        ),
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
