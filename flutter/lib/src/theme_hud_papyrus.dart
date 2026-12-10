// ignore_for_file: deprecated_member_use, use_build_context_synchronously
import 'dart:math';

import 'package:flutter/material.dart';

class HudPalette {
  static const canvas = Color(0xFF0B1E22);
  static const canvasAlt = Color(0xFF102A2E);
  static const panel = Color(0xFF142F33);
  static const cyan = Color(0xFF18A999);
  static const teal = Color(0xFF26A6A8);
  static const gold = Color(0xFFD4AF37);
  static const parchment = Color(0xFFF3EAD8);
  static const parchmentAlt = Color(0xFFEFE5CE);
  static const ink = Color(0xFF1F2421);
  static const inkMuted = Color(0xFF5A5A52);
  static const danger = Color(0xFFD9534F);
  static const success = Color(0xFF2E8B6E);
}

ThemeData buildHudPapyrusTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: HudPalette.canvas,
    colorScheme: const ColorScheme.dark(
      primary: HudPalette.cyan,
      secondary: HudPalette.gold,
      surface: HudPalette.canvasAlt,
      error: HudPalette.danger,
      onPrimary: Colors.black,
      onSecondary: Colors.black,
      onSurface: Colors.white,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: const Color(0xFFEAF6F4),
      displayColor: const Color(0xFFEAF6F4),
      fontFamily: 'Roboto',
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: HudPalette.parchment,
      labelStyle: const TextStyle(color: HudPalette.inkMuted),
      hintStyle: const TextStyle(color: HudPalette.inkMuted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: HudPalette.gold, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: HudPalette.cyan, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: HudPalette.danger, width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: HudPalette.danger, width: 1.4),
      ),
    ),
  );
}

String formatDate(DateTime d) {
  const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  final dd = d.day.toString().padLeft(2, '0');
  final mon = months[d.month - 1];
  return '$dd $mon ${d.year}';
}

String formatDateTime(DateTime d) {
  final date = formatDate(d);
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final mm = d.minute.toString().padLeft(2, '0');
  final ampm = d.hour >= 12 ? 'PM' : 'AM';
  final hh = h.toString().padLeft(2, '0');
  return '$date, $hh:$mm $ampm';
}

String formatIsoDate(String iso) {
  if (iso.isEmpty) return '-';
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  // if it has time component meaningful
  if (iso.contains('T') && (d.hour != 0 || d.minute != 0)) return formatDateTime(d.toLocal());
  return formatDate(d.toLocal());
}

String formatIsoDay(String isoOrDay) {
  if (isoOrDay.isEmpty) return '-';
  // handle YYYY-MM-DD
  final parts = isoOrDay.split('-');
  if (parts.length == 3 && parts[0].length == 4) {
    final d = DateTime.tryParse('${parts[0]}-${parts[1]}-${parts[2]}T00:00:00');
    if (d != null) return formatDate(d);
  }
  return formatIsoDate(isoOrDay);
}

class HudFrame extends StatelessWidget {
  const HudFrame({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.borderColor = HudPalette.cyan,
    this.glow = true,
    this.backgroundColor = const Color(0xCC102A2E),
    this.corner = 18,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color borderColor;
  final bool glow;
  final Color backgroundColor;
  final double corner;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _HudCornerPainter(color: borderColor, glow: glow, corner: corner),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: backgroundColor,
          border: Border.all(color: borderColor.withValues(alpha: 0.45), width: 1),
          borderRadius: BorderRadius.circular(6),
          boxShadow: glow
              ? [BoxShadow(color: borderColor.withValues(alpha: 0.18), blurRadius: 12, spreadRadius: 0.5)]
              : null,
        ),
        child: child,
      ),
    );
  }
}

class _HudCornerPainter extends CustomPainter {
  _HudCornerPainter({required this.color, required this.glow, required this.corner});
  final Color color;
  final bool glow;
  final double corner;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final g = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);

    void corners(Offset a, Offset b, Offset c) {
      final path = Path()..moveTo(a.dx, a.dy)..lineTo(b.dx, b.dy)..lineTo(c.dx, c.dy);
      if (glow) canvas.drawPath(path, g);
      canvas.drawPath(path, p);
    }

    final maxC = min(size.width / 4, size.height / 4);
    final double c = corner < 10.0 ? 10.0 : (corner > maxC ? maxC.toDouble() : corner.toDouble());
    // top-left
    corners(Offset(0, c), const Offset(0, 0), Offset(c, 0));
    // top-right
    corners(Offset(size.width - c, 0), Offset(size.width, 0), Offset(size.width, c));
    // bottom-left
    corners(Offset(0, size.height - c), Offset(0, size.height), Offset(c, size.height));
    // bottom-right
    corners(Offset(size.width - c, size.height), Offset(size.width, size.height), Offset(size.width, size.height - c));

    // inner ticks
    final tick = Paint()..color = color.withValues(alpha: 0.6)..strokeWidth = 1;
    canvas.drawLine(Offset(size.width / 2 - 10, 0), Offset(size.width / 2 + 10, 0), tick);
    canvas.drawLine(Offset(size.width / 2 - 10, size.height), Offset(size.width / 2 + 10, size.height), tick);
  }

  @override
  bool shouldRepaint(covariant _HudCornerPainter old) => old.color != color || old.glow != glow || old.corner != corner;
}

class PapyrusCard extends StatelessWidget {
  const PapyrusCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin,
  });
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets? margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      child: CustomPaint(
        painter: _PapyrusPainter(),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: HudPalette.gold.withValues(alpha: 0.7), width: 1),
            gradient: const LinearGradient(
              colors: [HudPalette.parchment, HudPalette.parchmentAlt, HudPalette.parchment],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 8, offset: const Offset(0, 3))],
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: HudPalette.ink),
            child: IconTheme.merge(
              data: const IconThemeData(color: HudPalette.ink),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _PapyrusPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rand = Random(42);
    final fiber = Paint()..color = const Color(0xFF8B7A55).withValues(alpha: 0.07)..strokeWidth = 0.8;
    for (var i = 0; i < 120; i++) {
      final y = rand.nextDouble() * size.height;
      final x = rand.nextDouble() * size.width;
      final len = 10 + rand.nextDouble() * 40;
      final dy = (rand.nextDouble() - 0.5) * 6;
      canvas.drawLine(Offset(x, y), Offset(min(size.width, x + len), y + dy), fiber);
    }
    final speck = Paint()..color = const Color(0xFF7A6A45).withValues(alpha: 0.05);
    for (var i = 0; i < 80; i++) {
      canvas.drawCircle(Offset(rand.nextDouble() * size.width, rand.nextDouble() * size.height), 0.8 + rand.nextDouble() * 1.5, speck);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class PillPagerIndicator extends StatelessWidget {
  const PillPagerIndicator({super.key, required this.count, required this.index, this.activeColor = HudPalette.gold, this.inactiveColor = HudPalette.teal});
  final int count;
  final int index;
  final Color activeColor;
  final Color inactiveColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        final active = i == index;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          height: 8,
          width: active ? 26 : 8,
          decoration: BoxDecoration(
            color: active ? activeColor : inactiveColor.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(8),
            boxShadow: active ? [BoxShadow(color: activeColor.withValues(alpha: 0.6), blurRadius: 8)] : null,
          ),
        );
      }),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.color = HudPalette.gold});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 6, height: 18, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 1.1))),
        Container(height: 1, width: 40, color: color.withValues(alpha: 0.5)),
      ],
    );
  }
}

class HudButton extends StatelessWidget {
  const HudButton({super.key, required this.label, required this.onPressed, this.primary = true, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final bg = primary ? HudPalette.cyan : Colors.transparent;
    final fg = primary ? Colors.black : HudPalette.cyan;
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon ?? (primary ? Icons.arrow_forward_rounded : Icons.circle_outlined), size: 16),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.4)),
      style: ElevatedButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        side: BorderSide(color: HudPalette.cyan.withValues(alpha: 0.9)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        elevation: primary ? 2 : 0,
      ),
    );
  }
}

class GoldButton extends StatelessWidget {
  const GoldButton({super.key, required this.label, required this.onPressed, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon ?? Icons.check_circle_outline, size: 16),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      style: ElevatedButton.styleFrom(
        backgroundColor: HudPalette.gold,
        foregroundColor: Colors.black,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}

class DangerBadge extends StatelessWidget {
  const DangerBadge(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: HudPalette.danger.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: HudPalette.danger),
        boxShadow: [BoxShadow(color: HudPalette.danger.withValues(alpha: 0.45), blurRadius: 10)],
      ),
      child: Text(text, style: const TextStyle(color: Color(0xFFFF8A85), fontSize: 11, fontWeight: FontWeight.w800)),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.text, {super.key, this.color = HudPalette.cyan});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w700)),
    );
  }
}
