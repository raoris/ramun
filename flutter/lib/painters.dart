// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'hud_components.dart';

/// Generic, reusable painters referenced from JSON by name (`bodyScan`, `rush`).
class BodyScanPainter extends CustomPainter {
  BodyScanPainter({this.activeArea = ''});
  final String activeArea;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = StarkColors.cyan.withOpacity(0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final glow = Paint()
      ..color = StarkColors.cyan.withOpacity(0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    final head = Rect.fromCircle(center: Offset(c.dx, 28), radius: 16);
    canvas.drawOval(head, glow);
    canvas.drawOval(head, paint);
    final torso = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(c.dx, 78), width: 54, height: 60),
      const Radius.circular(12),
    );
    canvas.drawRRect(torso, glow);
    canvas.drawRRect(torso, paint);
    canvas.drawLine(Offset(c.dx - 27, 55), Offset(c.dx - 55, 105), paint);
    canvas.drawLine(Offset(c.dx + 27, 55), Offset(c.dx + 55, 105), paint);
    canvas.drawLine(Offset(c.dx - 12, 108), Offset(c.dx - 20, 170), paint);
    canvas.drawLine(Offset(c.dx + 12, 108), Offset(c.dx + 20, 170), paint);
    for (final p in [
      Offset(c.dx, 78),
      Offset(c.dx - 55, 105),
      Offset(c.dx + 55, 105),
      Offset(c.dx - 16, 140),
      Offset(c.dx + 16, 140),
    ]) {
      canvas.drawCircle(p, 3, Paint()..color = StarkColors.cyan.withOpacity(0.6));
    }
    Offset hot = Offset(c.dx, 86);
    final a = activeArea.toLowerCase();
    if (a.contains('cervical')) {
      hot = Offset(c.dx, 48);
    } else if (a.contains('shoulder right')) {
      hot = Offset(c.dx - 30, 58);
    } else if (a.contains('shoulder left')) {
      hot = Offset(c.dx + 30, 58);
    } else if (a.contains('knee right')) {
      hot = Offset(c.dx - 18, 145);
    } else if (a.contains('knee left')) {
      hot = Offset(c.dx + 18, 145);
    } else if (a.contains('ankle')) {
      hot = Offset(c.dx + (a.contains('left') ? 18 : -18), 168);
    } else if (a.contains('elbow')) {
      hot = Offset(c.dx + (a.contains('left') ? 45 : -45), 85);
    } else if (a.contains('wrist')) {
      hot = Offset(c.dx + (a.contains('left') ? 55 : -55), 108);
    } else if (a.contains('hip')) {
      hot = Offset(c.dx, 108);
    } else if (a.contains('lumbar')) {
      hot = Offset(c.dx, 92);
    }
    canvas.drawCircle(hot, 10, Paint()..color = StarkColors.danger.withOpacity(0.18));
    canvas.drawCircle(hot, 6, Paint()..color = StarkColors.danger.withOpacity(0.35));
    canvas.drawCircle(hot, 3, Paint()..color = StarkColors.danger);
  }

  @override
  bool shouldRepaint(covariant BodyScanPainter oldDelegate) => oldDelegate.activeArea != activeArea;
}

class RushPainter extends CustomPainter {
  RushPainter(this.buckets);
  final Map<int, int> buckets;

  @override
  void paint(Canvas canvas, Size size) {
    final keys = buckets.keys.toList()..sort();
    if (keys.isEmpty) return;
    final maxV = buckets.values.fold<int>(1, (a, b) => b > a ? b : a).clamp(1, 9999);
    final padL = 20.0, padB = 18.0, padT = 8.0, padR = 8.0;
    final w = size.width - padL - padR;
    final h = size.height - padT - padB;
    final axis = Paint()
      ..color = StarkColors.muted.withOpacity(0.3)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(padL, padT), Offset(padL, padT + h), axis);
    canvas.drawLine(Offset(padL, padT + h), Offset(padL + w, padT + h), axis);
    final path = Path();
    for (var i = 0; i < keys.length; i++) {
      final x = padL + (i / (keys.length - 1).clamp(1, 999)) * w;
      final v = (buckets[keys[i]] ?? 0).toDouble();
      final y = padT + h - (v / maxV) * h;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      final tp = TextPainter(
        text: TextSpan(
          text: '${keys[i] > 12 ? keys[i] - 12 : keys[i]}${keys[i] >= 12 ? "P" : "A"}',
          style: TextStyle(color: StarkColors.muted.withOpacity(0.7), fontSize: 7),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - 8, padT + h + 3));
      canvas.drawCircle(Offset(x, y), 2.5, Paint()..color = StarkColors.cyan);
    }
    final line = Paint()
      ..color = StarkColors.cyan
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    final glow = Paint()
      ..color = StarkColors.cyan.withOpacity(0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawPath(path, glow);
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant RushPainter oldDelegate) => oldDelegate.buckets != buckets;
}
