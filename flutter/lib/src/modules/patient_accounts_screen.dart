import 'package:flutter/material.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../ui_kit.dart';
import 'patient_source.dart';

class PatientAccountsScreen extends StatefulWidget {
  const PatientAccountsScreen({
    super.key,
    required this.config,
    required this.repository,
  });

  final RemoteConfig config;
  final AlsefaRepository repository;

  @override
  State<PatientAccountsScreen> createState() => _PatientAccountsScreenState();
}

class _PatientAccountsScreenState extends State<PatientAccountsScreen>
    with PatientSource<PatientAccountsScreen> {
  AlsefaRepository get repository => widget.repository;
  RemoteConfig get config => widget.config;

  final TextEditingController _amount = TextEditingController();
  final TextEditingController _note = TextEditingController();

  Patient? _patient;
  List<LedgerEntry> _payments = <LedgerEntry>[];
  List<SessionRecord> _sessions = <SessionRecord>[];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    await loadPatients();
    await _load();
  }

  Future<void> _load({bool notify = false}) async {
    final patientId = selectedPatientId;
    try {
      final patient =
          patientId == null ? null : await repository.patient(patientId);
      final payments = patientId == null
          ? <LedgerEntry>[]
          : await repository.ledger(patientId: patientId, type: 'payment');
      final sessions = patientId == null
          ? <SessionRecord>[]
          : await repository.sessions(patientId);
      if (!mounted) return;
      setState(() {
        _patient = patient;
        _payments = payments;
        _sessions = sessions;
      });
      if (notify) showMessage(context, 'Account refreshed');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _savePayment() async {
    final patientId = selectedPatientId;
    if (patientId == null) {
      showMessage(context, 'Select a patient first');
      return;
    }
    final value = double.tryParse(_amount.text.trim());
    if (value == null || value <= 0) {
      showMessage(context, 'Enter a valid amount');
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final entry = LedgerEntry(
        patientId: patientId,
        type: 'payment',
        category: 'payment',
        description: _note.text.trim().isEmpty
            ? 'Payment received'
            : _note.text.trim(),
        amount: value,
        occurredAt: nowIso(),
      );
      await repository.saveLedger(entry);
      _amount.clear();
      _note.clear();
      await _load();
      if (!mounted) return;
      showMessage(context, 'Payment recorded');
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
