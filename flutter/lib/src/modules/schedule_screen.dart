import 'package:flutter/material.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../ui_kit.dart';
import 'patient_source.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({
    super.key,
    required this.config,
    required this.repository,
  });

  final RemoteConfig config;
  final AlsefaRepository repository;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen>
    with PatientSource<ScheduleScreen> {
  AlsefaRepository get repository => widget.repository;
  RemoteConfig get config => widget.config;

  List<Visit> _visits = <Visit>[];
  List<Visit> _allVisits = <Visit>[];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    await loadPatients();
    await _loadVisits();
  }

  Future<void> _loadVisits({bool notify = false}) async {
    try {
      final visits = await repository.visits();
      if (!mounted) return;
      final filtered = selectedPatientId == null
          ? visits
          : visits
              .where((visit) => visit.patientId == selectedPatientId)
              .toList();
      setState(() {
        _allVisits = visits;
        _visits = filtered;
      });
      if (notify) showMessage(context, 'Schedule refreshed');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _markArrival() async {
    final patientId = selectedPatientId;
    if (patientId == null) {
      showMessage(context, 'Select a patient first');
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final now = DateTime.now();
      final visit = Visit(
        patientId: patientId,
        arrivedAt: nowIso(),
        status: 'arrived',
        isRushHour: now.hour >= 16 && now.hour < 20,
      );
      await repository.saveVisit(visit);
      await _loadVisits();
      if (!mounted) return;
      showMessage(context, 'Arrival recorded');
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startSession() async {
    final patientId = selectedPatientId;
    if (patientId == null) {
      showMessage(context, 'Select a patient first');
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final now = DateTime.now();
      final rushHour = now.hour >= 16 && now.hour < 20;
      final openVisits = _visits
          .where(
            (visit) =>
                visit.patientId == patientId && visit.sessionAt.trim().isEmpty,
          )
          .toList();
      final visit = openVisits.isEmpty
          ? Visit(
              patientId: patientId,
              arrivedAt: nowIso(),
              sessionAt: nowIso(),
              status: 'in_session',
              isRushHour: rushHour,
            )
          : openVisits.first.copyWith(
              sessionAt: nowIso(),
              status: 'in_session',
            );
      await repository.saveVisit(visit);
      await _loadVisits();
      if (!mounted) return;
      showMessage(context, 'Session started');
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _visitCard(Palette palette, Visit visit) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: uiCard(
        palette,
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              patientName(visit.patientId),
              style: TextStyle(
                color: palette.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Arrival: ${visit.arrivedAt.isEmpty ? 'not recorded' : visit.arrivedAt}',
              style: TextStyle(color: palette.muted, fontSize: 11),
            ),
            Text(
              'Session: ${visit.sessionAt.isEmpty ? 'not started' : visit.sessionAt}',
              style: TextStyle(color: palette.muted, fontSize: 11),
            ),
            Text(
              'Status: ${visit.status}${visit.isRushHour ? ' (rush hour)' : ''}',
              style: TextStyle(
                color: visit.isRushHour ? palette.secondary : palette.muted,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
