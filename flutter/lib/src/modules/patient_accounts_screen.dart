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
    final palette = config.palette;
    final sessionCount = _sessions.length;
    final expected = (_patient?.firstFee ?? 0) +
        (sessionCount > 1
            ? (sessionCount - 1) * (_patient?.regularFee ?? 0)
            : 0);
    final paid = (_patient?.initialPayment ?? 0) +
        _payments.fold<double>(0, (sum, entry) => sum + entry.amount);
    final due = expected - paid;
    final advance = paid - expected;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionTitle('Patient accounts', palette),
          uiCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                patientDropdown(
                  palette,
                  onChanged: (value) {
                    setState(() => selectedPatientId = value);
                    _load();
                  },
                ),
                const SizedBox(height: 12),
                textField(
                  palette,
                  _amount,
                  'Amount in ৳',
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: 10),
                textField(palette, _note, 'Payment note'),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: primaryButtonStyle(palette),
                    onPressed: _busy ? null : _savePayment,
                    child: const Text('Record payment'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: sectionTitle('Balance', palette)),
              OutlinedButton.icon(
                style: secondaryButtonStyle(palette),
                onPressed: () => _load(notify: true),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Refresh'),
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 700 ? 4 : 2;
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1.8,
                children: <Widget>[
                  statCard(palette, 'Expected', formatMoney(expected)),
                  statCard(palette, 'Paid', formatMoney(paid)),
                  statCard(
                      palette, 'Due', formatMoney(due > 0 ? due : 0)),
                  statCard(palette, 'Advance',
                      formatMoney(advance > 0 ? advance : 0)),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          sectionTitle('Sessions', palette),
          uiCard(
            palette,
            child: _sessions.isEmpty
                ? emptyText(palette, 'No sessions recorded yet.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final session in _sessions)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            '${session.dateKey} - ${session.completed ? 'completed' : 'pending'}',
                            style: TextStyle(
                              color: palette.onSurface,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          sectionTitle('Payment history', palette),
          uiCard(
            palette,
            child: _payments.isEmpty
                ? emptyText(palette, 'No payments recorded yet.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final entry in _payments)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            '${entry.description} - ${formatMoney(entry.amount)} - ${datePart(entry.occurredAt)}',
                            style: TextStyle(
                              color: palette.onSurface,
                              fontSize: 12,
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
