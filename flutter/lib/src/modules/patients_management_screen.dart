import 'package:flutter/material.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../ui_kit.dart';

class PatientsManagementScreen extends StatefulWidget {
  const PatientsManagementScreen({
    super.key,
    required this.config,
    required this.repository,
    required this.onRegister,
    required this.onEdit,
  });

  final RemoteConfig config;
  final AlsefaRepository repository;
  final VoidCallback onRegister;
  final void Function(Patient) onEdit;

  @override
  State<PatientsManagementScreen> createState() =>
      _PatientsManagementScreenState();
}

class _PatientsManagementScreenState extends State<PatientsManagementScreen> {
  final TextEditingController _search = TextEditingController();

  String? _gender;
  String? _diagnosis;
  List<Patient> _patients = <Patient>[];
  List<String> _diagnoses = <String>[];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool notify = false}) async {
    try {
      final filtered = await widget.repository.patients(
        query: _search.text,
        gender: _gender,
        diagnosis: _diagnosis,
      );
      final all = await widget.repository.patients();
      final options = <String>{};
      for (final patient in all) {
        final value = patient.diagnosis.trim();
        if (value.isNotEmpty) options.add(value);
      }
      if (!mounted) return;
      setState(() {
        _patients = filtered;
        _diagnoses = options.toList()..sort();
        if (_diagnosis != null && !options.contains(_diagnosis)) {
          _diagnosis = null;
        }
      });
      if (notify) showMessage(context, 'Patient list refreshed');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _delete(Patient patient) async {
    final palette = widget.config.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
        ),
        title: Text(
          'Delete patient?',
          style: TextStyle(color: palette.onSurface, fontSize: 16),
        ),
        content: Text(
          'This also removes documents, visits, treatments and sessions '
          'linked to ${patient.name}.',
          style: TextStyle(color: palette.muted, fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: palette.secondary,
              foregroundColor: palette.onPrimary,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.deletePatient(patient.id);
      await _load();
      if (!mounted) return;
      showMessage(context, 'Patient deleted');
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _clearFilters() {
    _search.clear();
    setState(() {
      _gender = null;
      _diagnosis = null;
    });
    _load(notify: true);
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
