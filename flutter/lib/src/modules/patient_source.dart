import 'package:flutter/material.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../ui_kit.dart';

mixin PatientSource<T extends StatefulWidget> on State<T> {
  AlsefaRepository get repository;
  RemoteConfig get config;

  List<Patient> patients = <Patient>[];
  String? selectedPatientId;

  Future<void> loadPatients({String? preferredId}) async {
    try {
      final items = await repository.patients();
      if (!mounted) return;
      setState(() {
        patients = items;
        final wanted = preferredId ?? selectedPatientId;
        final hasWanted =
            wanted != null && items.any((item) => item.id == wanted);
        selectedPatientId = hasWanted
            ? wanted
            : (items.isEmpty ? null : items.first.id);
      });
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  String patientName(String id) {
    for (final patient in patients) {
      if (patient.id == id) {
        return patient.name.trim().isEmpty ? 'Unnamed patient' : patient.name;
      }
    }
    return 'Unknown patient';
  }

  Widget patientDropdown(Palette palette, {ValueChanged<String?>? onChanged}) {
    return DropdownButtonFormField<String>(
      value: selectedPatientId,
      isExpanded: true,
      items: <DropdownMenuItem<String>>[
        for (final patient in patients)
          DropdownMenuItem<String>(
            value: patient.id,
            child: Text(
              patient.name.trim().isEmpty ? 'Unnamed patient' : patient.name,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      hint: Text('Select patient'),
      decoration: fieldDecoration(palette, 'Select patient'),
      onChanged: onChanged ??
          (value) {
            if (mounted) setState(() => selectedPatientId = value);
          },
    );
  }
}
