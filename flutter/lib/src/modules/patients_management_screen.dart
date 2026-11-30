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
    final palette = widget.config.palette;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: sectionTitle('Patients', palette)),
              FilledButton.icon(
                style: primaryButtonStyle(palette),
                onPressed: widget.onRegister,
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: const Text('Register'),
              ),
            ],
          ),
          uiCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _search,
                  onChanged: (_) => _load(),
                  decoration: fieldDecoration(
                      palette, 'Search patient name or phone'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _gender,
                        isExpanded: true,
                        items: const <DropdownMenuItem<String>>[
                          DropdownMenuItem<String>(
                              value: 'Male', child: Text('Male')),
                          DropdownMenuItem<String>(
                              value: 'Female', child: Text('Female')),
                          DropdownMenuItem<String>(
                              value: 'Other', child: Text('Other')),
                        ],
                        hint: Text('Gender'),
                        decoration: fieldDecoration(palette, 'Gender'),
                        onChanged: (value) {
                          setState(() => _gender = value);
                          _load();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _diagnosis,
                        isExpanded: true,
                        items: <DropdownMenuItem<String>>[
                          for (final diagnosis in _diagnoses)
                            DropdownMenuItem<String>(
                              value: diagnosis,
                              child: Text(
                                diagnosis,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        hint: Text('Diagnosis'),
                        decoration: fieldDecoration(palette, 'Diagnosis'),
                        onChanged: (value) {
                          setState(() => _diagnosis = value);
                          _load();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: secondaryButtonStyle(palette),
                  onPressed: _clearFilters,
                  icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
                  label: const Text('Clear filters'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: sectionTitle(
                  'Results (${_patients.length})',
                  palette,
                ),
              ),
              OutlinedButton.icon(
                style: secondaryButtonStyle(palette),
                onPressed: () => _load(notify: true),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Refresh'),
              ),
            ],
          ),
          uiCard(
            palette,
            child: _patients.isEmpty
                ? emptyText(palette, 'No patients match the current filters.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final patient in _patients)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: uiCard(
                            palette,
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  patient.name,
                                  style: TextStyle(
                                    color: palette.onSurface,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${patient.age} yrs | ${patient.gender} | ${patient.phone}',
                                  style: TextStyle(
                                    color: palette.muted,
                                    fontSize: 11,
                                  ),
                                ),
                                Text(
                                  'Diagnosis: ${patient.diagnosis.isEmpty ? 'not recorded' : patient.diagnosis}',
                                  style: TextStyle(
                                    color: palette.muted,
                                    fontSize: 11,
                                  ),
                                ),
                                Text(
                                  'BP: ${patient.bp.isEmpty ? 'not recorded' : patient.bp} | Weight: ${patient.weightKg} kg',
                                  style: TextStyle(
                                    color: palette.muted,
                                    fontSize: 11,
                                  ),
                                ),
                                Text(
                                  'Fees: ${formatMoney(patient.firstFee)} first, '
                                  '${formatMoney(patient.regularFee)} regular',
                                  style: TextStyle(
                                    color: palette.secondary,
                                    fontSize: 11,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        style: secondaryButtonStyle(palette),
                                        onPressed: () =>
                                            widget.onEdit(patient),
                                        icon: const Icon(Icons.edit_outlined,
                                            size: 16),
                                        label: const Text('Edit'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        style: secondaryButtonStyle(palette),
                                        onPressed: _busy
                                            ? null
                                            : () => _delete(patient),
                                        icon: Icon(
                                          Icons.delete_outline_rounded,
                                          color: palette.secondary,
                                          size: 16,
                                        ),
                                        label: const Text('Delete'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
