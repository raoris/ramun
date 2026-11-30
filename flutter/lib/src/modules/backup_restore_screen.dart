import 'package:flutter/material.dart';

import '../config.dart';
import '../data/backup_service.dart';
import '../data/repository.dart';
import '../ui_kit.dart';

class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({
    super.key,
    required this.config,
    required this.repository,
  });

  final RemoteConfig config;
  final AlsefaRepository repository;

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  String _result = '';
  bool _busy = false;

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final path = await BackupService.exportToDocuments(widget.repository);
      if (!mounted) return;
      setState(() => _result = 'Backup exported to $path');
      showMessage(context, 'Backup exported');
    } catch (error) {
      if (!mounted) return;
      setState(() => _result = 'Export failed');
      showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final count = await BackupService.restoreFromPicker(widget.repository);
      if (!mounted) return;
      setState(() => _result = count == 0
          ? 'No backup selected'
          : 'Restored $count records');
      showMessage(
        context,
        count == 0 ? 'Restore cancelled' : 'Backup restored',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _result = 'Restore failed');
      showError(context, error);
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
          sectionTitle('Backup & restore', palette),
          uiCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Backups include patients, documents, visits, treatments, '
                  'sessions, ledger entries and sync records.',
                  style: TextStyle(color: palette.muted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: primaryButtonStyle(palette),
                    onPressed: _busy ? null : _export,
                    icon: const Icon(Icons.backup_rounded, size: 18),
                    label: const Text('Export backup'),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: secondaryButtonStyle(palette),
                    onPressed: _busy ? null : _restore,
                    icon: const Icon(Icons.restore_rounded, size: 18),
                    label: const Text('Restore backup'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          uiCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Last result',
                  style: TextStyle(color: palette.muted, fontSize: 11),
                ),
                const SizedBox(height: 6),
                Text(
                  _result.isEmpty ? 'No backup action yet.' : _result,
                  style: TextStyle(color: palette.onSurface, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
