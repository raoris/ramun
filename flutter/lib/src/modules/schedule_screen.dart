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
    final palette = config.palette;
    final today = dateKey();
    final rushTotal = _allVisits.where((visit) => visit.isRushHour).length;
    final rushToday = _allVisits
        .where(
          (visit) =>
              visit.isRushHour && datePart(visit.arrivedAt) == today,
        )
        .length;
    final arrivalsToday = _allVisits
        .where((visit) => datePart(visit.arrivedAt) == today)
        .length;
    final sessionsToday = _allVisits
        .where((visit) => datePart(visit.sessionAt) == today)
        .length;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionTitle('Schedule', palette),
          uiCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                patientDropdown(
                  palette,
                  onChanged: (value) {
                    setState(() => selectedPatientId = value);
                    _loadVisits();
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: primaryButtonStyle(palette),
                        onPressed: _busy ? null : _markArrival,
                        child: const Text('Mark arrival'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: secondaryButtonStyle(palette),
                        onPressed: _busy ? null : _startSession,
                        child: const Text('Start session'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          sectionTitle('Rush hour analytics', palette),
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
                  statCard(palette, 'Rush visits (all)',
                      '${asNumber(rushTotal)}'),
                  statCard(
                      palette, 'Rush visits today', '${asNumber(rushToday)}'),
                  statCard(palette, 'Arrivals today',
                      '${asNumber(arrivalsToday)}'),
                  statCard(palette, 'Sessions today',
                      '${asNumber(sessionsToday)}'),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: sectionTitle('Visits', palette)),
              OutlinedButton.icon(
                style: secondaryButtonStyle(palette),
                onPressed: () => _loadVisits(notify: true),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Refresh'),
              ),
            ],
          ),
          uiCard(
            palette,
            child: _visits.isEmpty
                ? emptyText(palette, 'No visits recorded for this patient.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final visit in _visits) _visitCard(palette, visit),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
