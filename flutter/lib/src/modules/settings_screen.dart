import 'package:flutter/material.dart';

import '../config.dart';
import '../data/repository.dart';
import '../ui_kit.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.config,
    required this.repository,
  });

  final RemoteConfig config;
  final AlsefaRepository repository;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _pending = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool notify = false}) async {
    try {
      final pending = await widget.repository.pendingSyncCount();
      if (!mounted) return;
      setState(() => _pending = pending);
      if (notify) showMessage(context, 'Settings refreshed');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _clearData() async {
    final palette = widget.config.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
        ),
        title: Text(
          'Clear local data?',
          style: TextStyle(color: palette.onSurface, fontSize: 16),
        ),
        content: Text(
          'This removes all locally stored patients, documents, visits, '
          'treatments, sessions, payments and sync records.',
          style: TextStyle(color: palette.muted, fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: primaryButtonStyle(palette),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear data'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.clearAll();
      await _load();
      if (!mounted) return;
      showMessage(context, 'Local data cleared');
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.config.palette;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionTitle('Settings', palette),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 700 ? 2 : 1;
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 2.2,
                children: <Widget>[
                  statCard(palette, 'Offline mode', 'Active'),
                  statCard(
                      palette, 'Pending sync', '${asNumber(_pending)}'),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          sectionTitle('Readiness', palette),
          uiCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cloud sync: ${widget.config.featureEnabled('cloud_sync') ? 'configured' : 'ready for integration'}',
                  style: TextStyle(color: palette.onSurface, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Text(
                  'Authentication: ${widget.config.featureEnabled('authentication') ? 'configured' : 'ready for integration'}',
                  style: TextStyle(color: palette.onSurface, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Text(
                  'Roles & permissions: ${widget.config.featureEnabled('roles') ? 'configured' : 'ready for integration'}',
                  style: TextStyle(color: palette.onSurface, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          uiCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Clear all locally stored data from this device.',
                  style: TextStyle(color: palette.muted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.secondary,
                      foregroundColor: palette.onPrimary,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(cardRadius),
                      ),
                    ),
                    onPressed: _busy ? null : _clearData,
                    child: const Text('Clear local data'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: secondaryButtonStyle(palette),
            onPressed: () => _load(notify: true),
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Refresh status'),
          ),
        ],
      ),
    );
  }
}
