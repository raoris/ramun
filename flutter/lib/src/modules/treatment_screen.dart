import 'package:flutter/material.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../ui_kit.dart';
import 'patient_source.dart';

class TreatmentScreen extends StatefulWidget {
  const TreatmentScreen({
    super.key,
    required this.config,
    required this.repository,
  });

  final RemoteConfig config;
  final AlsefaRepository repository;

  @override
  State<TreatmentScreen> createState() => _TreatmentScreenState();
}

class _TreatmentScreenState extends State<TreatmentScreen>
    with PatientSource<TreatmentScreen> {
  AlsefaRepository get repository => widget.repository;
  RemoteConfig get config => widget.config;

  final TextEditingController _assessment = TextEditingController();
  final TextEditingController _plan = TextEditingController();
  final TextEditingController _checklist = TextEditingController();

  List<Treatment> _treatments = <Treatment>[];
  List<SessionRecord> _sessions = <SessionRecord>[];
  String? _treatmentId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _assessment.dispose();
    _plan.dispose();
    _checklist.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    await loadPatients();
    await _load(hydrate: true);
  }

  Future<void> _load({bool hydrate = false, bool notify = false}) async {
    final patientId = selectedPatientId;
    try {
      final treatments = patientId == null
          ? <Treatment>[]
          : await repository.treatments(patientId);
      final sessions = patientId == null
          ? <SessionRecord>[]
          : await repository.sessions(patientId);
      if (!mounted) return;
      setState(() {
        _treatments = treatments;
        _sessions = sessions;
        if (hydrate) {
          if (treatments.isEmpty) {
            _treatmentId = null;
            _assessment.clear();
            _plan.clear();
            _checklist.clear();
          } else {
            final latest = treatments.first;
            _treatmentId = latest.id;
            _assessment.text = latest.assessment;
            _plan.text = latest.plan;
            _checklist.text = latest.checklist.join('\n');
          }
        }
      });
      if (notify) showMessage(context, 'Treatment record refreshed');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  void _selectPatient(String? value) {
    setState(() {
      selectedPatientId = value;
      _treatmentId = null;
      _assessment.clear();
      _plan.clear();
      _checklist.clear();
    });
    _load(hydrate: true);
  }

  Future<void> _saveTreatment() async {
    final patientId = selectedPatientId;
    if (patientId == null) {
      showMessage(context, 'Select a patient first');
      return;
    }
    if (_assessment.text.trim().isEmpty || _plan.text.trim().isEmpty) {
      showMessage(context, 'Add assessment and plan before saving');
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final items = _checklist.text
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList();
      final treatment = Treatment(
        id: _treatmentId,
        patientId: patientId,
        assessment: _assessment.text.trim(),
        plan: _plan.text.trim(),
        checklist: items,
      );
      await repository.saveTreatment(treatment);
      await _load(hydrate: true);
      if (!mounted) return;
      showMessage(context, 'Treatment saved');
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _completeSession() async {
    final patientId = selectedPatientId;
    if (patientId == null) {
      showMessage(context, 'Select a patient first');
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final key = dateKey();
      final exists = await repository.hasSession(patientId, key);
      if (exists) {
        if (mounted) {
          showMessage(context, 'Today session is already completed');
        }
        return;
      }
      await repository.saveSession(
        SessionRecord(
          patientId: patientId,
          treatmentId: _treatmentId ?? '',
          dateKey: key,
          completed: true,
          notes: 'Therapy session completed',
        ),
      );
      await _load();
      if (!mounted) return;
      showMessage(context, 'Session completed for today');
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = config.palette;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionTitle('Treatment', palette),
          uiCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                patientDropdown(palette, onChanged: _selectPatient),
                const SizedBox(height: 12),
                textField(palette, _assessment, 'Assessment findings', maxLines: 3),
                const SizedBox(height: 10),
                textField(palette, _plan, 'Treatment plan', maxLines: 3),
                const SizedBox(height: 10),
                textField(palette, _checklist,
                    'Therapy checklist, one item per line',
                    maxLines: 4),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: primaryButtonStyle(palette),
                        onPressed: _busy ? null : _saveTreatment,
                        child: const Text('Save treatment'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: secondaryButtonStyle(palette),
                        onPressed: _busy ? null : _completeSession,
                        child: const Text('Complete today'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: sectionTitle('Session history', palette)),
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
            child: _sessions.isEmpty
                ? emptyText(palette, 'No sessions recorded yet.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final session in _sessions)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${session.dateKey} - ${session.completed ? 'completed' : 'pending'}',
                                style: TextStyle(
                                  color: palette.onSurface,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                session.notes.isEmpty
                                    ? 'No session notes'
                                    : session.notes,
                                style: TextStyle(
                                  color: palette.muted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          sectionTitle('Saved treatment plans', palette),
          uiCard(
            palette,
            child: _treatments.isEmpty
                ? emptyText(palette, 'No treatment plan saved for this patient.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final treatment in _treatments)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                treatment.assessment,
                                style: TextStyle(
                                  color: palette.onSurface,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                treatment.plan,
                                style: TextStyle(
                                  color: palette.muted,
                                  fontSize: 12,
                                ),
                              ),
                              if (treatment.checklist.isNotEmpty)
                                Text(
                                  treatment.checklist.join(' | '),
                                  style: TextStyle(
                                    color: palette.secondary,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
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
