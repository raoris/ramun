import 'dart:async';

import 'package:flutter/material.dart';

import 'config.dart';
import 'data/document_service.dart';
import 'data/models.dart';
import 'data/repository.dart';

class PatientRegistrationScreen extends StatefulWidget {
  const PatientRegistrationScreen({
    super.key,
    required this.config,
    required this.repository,
    this.patient,
    required this.onSaved,
  });

  final RemoteConfig config;
  final AlsefaRepository repository;
  final Patient? patient;
  final VoidCallback onSaved;

  @override
  State<PatientRegistrationScreen> createState() =>
      _PatientRegistrationScreenState();
}

class _PatientRegistrationScreenState extends State<PatientRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _age = TextEditingController();
  final _bloodPressure = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _weight = TextEditingController();
  final _gender = TextEditingController();
  final _diagnosis = TextEditingController();
  final _regularFee = TextEditingController(text: '0');
  final _firstFee = TextEditingController(text: '300');
  final _initialPayment = TextEditingController(text: '0');
  final _preferredTime = TextEditingController();
  final _recordedAtController = TextEditingController();
  final _patientId = newId();
  late String _recordedAt;
  Timer? _timestampTimer;

  @override
  void initState() {
    super.initState();
    _recordedAt = _localTimestamp();
    _recordedAtController.text = _recordedAt;
    final patient = widget.patient;
    if (patient != null) {
      _name.text = patient.name;
      _age.text = patient.age.toString();
      _bloodPressure.text = patient.bp;
      _address.text = patient.address;
      _phone.text = patient.phone;
      _weight.text = patient.weightKg.toString();
      _gender.text = patient.gender;
      _diagnosis.text = patient.diagnosis;
      _regularFee.text = patient.regularFee.toString();
      _firstFee.text = patient.firstFee.toString();
      _initialPayment.text = patient.initialPayment.toString();
      _preferredTime.text = patient.preferredTime;
      _recordedAt = patient.createdAt;
      _recordedAtController.text = patient.createdAt;
    }
    _timestampTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() {
        _recordedAt = _localTimestamp();
        _recordedAtController.text = _recordedAt;
      });
    });
  }

  String get _patientIdentity => widget.patient?.id ?? _patientId;

  String get existingLabel =>
      widget.patient == null ? 'Save patient' : 'Update patient';

  String _localTimestamp([DateTime? value]) {
    final now = value ?? DateTime.now();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${now.year.toString().padLeft(4, '0')}-${two(now.month)}-${two(now.day)} '
        '${two(now.hour)}:${two(now.minute)}';
  }

  @override
  void dispose() {
    _timestampTimer?.cancel();
    _recordedAtController.dispose();
    _name.dispose();
    _age.dispose();
    _bloodPressure.dispose();
    _address.dispose();
    _phone.dispose();
    _weight.dispose();
    _gender.dispose();
    _diagnosis.dispose();
    _regularFee.dispose();
    _firstFee.dispose();
    _initialPayment.dispose();
    _preferredTime.dispose();
    super.dispose();
  }

  InputDecoration _decoration(String label, {String? hint}) {
    final palette = widget.config.palette;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: palette.border),
    );
    final placeholder = hint != null && hint.startsWith('e.g.')
        ? '$label ($hint)'
        : hint ?? label;
    return InputDecoration(
      hintText: placeholder,
      hintStyle: TextStyle(color: palette.muted, fontSize: 13),
      filled: true,
      fillColor: palette.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: border,
      enabledBorder: border,
      focusedBorder: border,
      disabledBorder: border,
    );
  }

  Future<void> _uploadDocument(BuildContext context) async {
    try {
      final document = await DocumentService.pickForPatient(
        _patientIdentity,
        widget.repository,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            document == null ? 'No file selected' : 'Document saved: ${document.name}',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Upload failed: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.config.palette;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.patient == null
                  ? 'New Patient Registration'
                  : 'Edit Patient',
              style: TextStyle(
                color: palette.primary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Please enter the patient details below.',
              style: TextStyle(color: palette.muted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              decoration: _decoration('Full name', hint: 'e.g. Ahmed Khan'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Name is required'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _age,
              keyboardType: TextInputType.number,
              decoration: _decoration('Age', hint: 'e.g. 32'),
              validator: (value) {
                final age = int.tryParse(value?.trim() ?? '');
                if (age == null || age < 1 || age > 120) return 'Enter a valid age';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _bloodPressure,
              decoration: _decoration('Blood pressure', hint: 'e.g. 120/80 mmHg'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Blood pressure is required'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _address,
              decoration: _decoration('Address', hint: 'e.g. House 12, Main Street'),
              maxLines: 2,
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Address is required'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: _decoration('Phone number', hint: 'e.g. 0300 1234567'),
              validator: (value) => value == null || value.trim().length < 7
                  ? 'Enter a valid phone number'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _weight,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: _decoration('Weight in kg', hint: 'e.g. 68.5'),
              validator: (value) {
                final weight = double.tryParse(value?.trim() ?? '');
                if (weight == null || weight <= 0) return 'Enter a valid weight';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _gender,
              decoration: _decoration('Gender', hint: 'e.g. Female'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Gender is required'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _diagnosis,
              decoration: _decoration('Diagnosis / condition', hint: 'e.g. Frozen shoulder'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Diagnosis is required'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _regularFee,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: _decoration('Regular session fee', hint: 'e.g. 500'),
              validator: (value) {
                final amount = double.tryParse(value?.trim() ?? '');
                if (amount == null || amount <= 0) return 'Enter a valid fee';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _firstFee,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: _decoration('First day fee', hint: 'Default 300'),
              validator: (value) {
                final amount = double.tryParse(value?.trim() ?? '');
                if (amount == null || amount <= 0) return 'Enter a valid fee';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _initialPayment,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: _decoration('Initial payment', hint: 'e.g. 300'),
              validator: (value) {
                final amount = double.tryParse(value?.trim() ?? '');
                if (amount == null || amount < 0) return 'Enter a valid amount';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _preferredTime,
              decoration: _decoration('Preferred time', hint: 'e.g. 10:30 AM'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Preferred time is required'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _recordedAtController,
              enabled: false,
              decoration: _decoration('Date & time (automatic)', hint: 'Auto-generated'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _uploadDocument(context),
              icon: Icon(Icons.upload_file, color: palette.primary),
              label: Text(
                'Upload prescription / report',
                style: TextStyle(color: palette.primary),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: palette.border),
                minimumSize: const Size.fromHeight(44),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: palette.primary,
                foregroundColor: palette.onPrimary,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () async {
                if (!_formKey.currentState!.validate()) return;
                final existing = widget.patient;
                final timestamp = nowIso();
                final patient = Patient(
                  id: _patientIdentity,
                  name: _name.text.trim(),
                  age: int.parse(_age.text.trim()),
                  gender: _gender.text.trim(),
                  bp: _bloodPressure.text.trim(),
                  address: _address.text.trim(),
                  phone: _phone.text.trim(),
                  weightKg: double.parse(_weight.text.trim()),
                  diagnosis: _diagnosis.text.trim(),
                  regularFee: double.parse(_regularFee.text.trim()),
                  firstFee: double.parse(_firstFee.text.trim()),
                  initialPayment: double.parse(_initialPayment.text.trim()),
                  preferredTime: _preferredTime.text.trim(),
                  createdAt: existing?.createdAt ?? timestamp,
                  updatedAt: timestamp,
                  syncStatus: 'pending',
                );
                try {
                  await widget.repository.savePatient(patient);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        existing == null
                            ? 'Patient registered'
                            : 'Patient updated',
                      ),
                    ),
                  );
                  widget.onSaved();
                } catch (error) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Save failed: $error')),
                  );
                }
              },
              child: Text(existingLabel),
            ),
          ],
        ),
      ),
    );
  }
}
