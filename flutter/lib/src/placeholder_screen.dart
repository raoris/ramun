import 'package:flutter/material.dart';

import 'config.dart';
import 'shell.dart';

class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({
    super.key,
    required this.config,
    required this.screen,
    required this.onAction,
  });

  final RemoteConfig config;
  final ScreenConfig screen;
  final void Function(String) onAction;

  @override
  Widget build(BuildContext context) {
    final palette = config.palette;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 24),
          Icon(iconFor(screen.icon), size: 56, color: palette.primary),
          const SizedBox(height: 16),
          Text(
            screen.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.onSurface,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            screen.message,
            textAlign: TextAlign.center,
            style: TextStyle(color: palette.muted, fontSize: 14),
          ),
          const SizedBox(height: 20),
          for (final action in screen.actions)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SizedBox(
                width: double.infinity,
                child: action.style == 'secondary'
                    ? OutlinedButton(
                        onPressed: () => onAction(action.action),
                        child: Text(action.label),
                      )
                    : FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.primary,
                          foregroundColor: palette.onPrimary,
                        ),
                        onPressed: () => onAction(action.action),
                        child: Text(action.label),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}
