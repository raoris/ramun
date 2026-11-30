import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'config.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.config,
    required this.onAction,
    required this.onBack,
  });

  final RemoteConfig config;
  final void Function(String) onAction;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 410),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: const Color(0xFF00796B),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    onPressed: onBack,
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Profile',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  const Positioned.fill(
                    child: CustomPaint(painter: _PaperTexturePainter()),
                  ),
                  SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 25, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _BrandSection(brand: config.branding.brand),
                        const SizedBox(height: 25),
                        _ActionButton(
                          label: 'Update App',
                          color: const Color(0xFF00796B),
                          onPressed: () => onAction('update_app'),
                        ),
                        const SizedBox(height: 12),
                        _ActionButton(
                          label: 'Refresh Config',
                          color: const Color(0xFF2563EB),
                          onPressed: () => onAction('refresh'),
                        ),
                        const SizedBox(height: 25),
                        _MenuList(onAction: onAction),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandSection extends StatelessWidget {
  const _BrandSection({required this.brand});

  final String brand;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 90,
          height: 90,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFF00796B), width: 2),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D000000),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(
            Icons.accessibility_new_rounded,
            size: 46,
            color: Color(0xFF00796B),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          brand,
          style: const TextStyle(
            color: Color(0xFF005B52),
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
        const Text(
          'Physiotherapy Center',
          style: TextStyle(
            color: Color(0xFF00796B),
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        const _VersionText(),
      ],
    );
  }
}

class _VersionText extends StatelessWidget {
  const _VersionText();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) {
        final version = snapshot.data?.version ?? '';
        return Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            version.isEmpty ? 'Version' : 'Version $version',
            style: const TextStyle(
              color: Color(0xFF64748B),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        );
      },
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}

class _MenuList extends StatelessWidget {
  const _MenuList({required this.onAction});

  final void Function(String) onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _MenuRow(
            icon: Icons.person_rounded,
            color: const Color(0xFF2563EB),
            label: 'Account Information',
            onTap: () => onAction('settings'),
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          _MenuRow(
            icon: Icons.logout_rounded,
            color: const Color(0xFFDC2626),
            label: 'Logout',
            textColor: const Color(0xFFDC2626),
            onTap: () => onAction('logout'),
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
    this.textColor = const Color(0xFF1E293B),
    this.showArrow = true,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  final Color textColor;
  final bool showArrow;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      minLeadingWidth: 28,
      leading: Icon(icon, color: color, size: 21),
      title: Text(
        label,
        style: TextStyle(color: textColor, fontSize: 15, fontWeight: FontWeight.w600),
      ),
      trailing: showArrow
          ? const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF94A3B8),
              size: 18,
            )
          : null,
      onTap: onTap,
    );
  }
}

class _PaperTexturePainter extends CustomPainter {
  const _PaperTexturePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFFAF6EE),
    );

    final line = Paint()
      ..color = Colors.black.withOpacity(0.01)
      ..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += 8) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    for (double y = 0; y <= size.height; y += 8) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }

    final dot = Paint()..color = Colors.black.withOpacity(0.03);
    for (double x = 0; x < size.width; x += 16) {
      for (double y = 0; y < size.height; y += 16) {
        canvas.drawCircle(Offset(x, y), 2.4, dot);
        canvas.drawCircle(Offset(x + 8, y + 8), 2.4, dot);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
