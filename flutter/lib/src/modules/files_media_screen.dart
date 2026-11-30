import 'package:flutter/material.dart';

import '../config.dart';
import '../data/document_service.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../ui_kit.dart';
import 'patient_source.dart';

class FilesMediaScreen extends StatefulWidget {
  const FilesMediaScreen({
    super.key,
    required this.config,
    required this.repository,
  });

  final RemoteConfig config;
  final AlsefaRepository repository;

  @override
  State<FilesMediaScreen> createState() => _FilesMediaScreenState();
}

class _FilesMediaScreenState extends State<FilesMediaScreen>
    with PatientSource<FilesMediaScreen> {
  AlsefaRepository get repository => widget.repository;
  RemoteConfig get config => widget.config;

  List<DocumentRecord> _documents = <DocumentRecord>[];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    await loadPatients();
    await _loadDocuments();
  }

  Future<void> _loadDocuments({bool notify = false}) async {
    final patientId = selectedPatientId;
    try {
      final documents = patientId == null
          ? <DocumentRecord>[]
          : await repository.documents(patientId);
      if (!mounted) return;
      setState(() => _documents = documents);
      if (notify) showMessage(context, 'Documents refreshed');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _upload() async {
    final patientId = selectedPatientId;
    if (patientId == null) {
      showMessage(context, 'Select a patient first');
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final document = await DocumentService.pickForPatient(
        patientId,
        repository,
      );
      await _loadDocuments();
      if (!mounted) return;
      showMessage(
        context,
        document == null ? 'No file selected' : 'Document uploaded',
      );
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(DocumentRecord document) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await DocumentService.open(document);
      if (!mounted) return;
      showMessage(context, 'Document opened');
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(DocumentRecord document) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await repository.deleteDocument(document.id);
      await _loadDocuments();
      if (!mounted) return;
      showMessage(context, 'Document deleted');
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
          sectionTitle('Files & media', palette),
          uiCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                patientDropdown(
                  palette,
                  onChanged: (value) {
                    setState(() => selectedPatientId = value);
                    _loadDocuments();
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: primaryButtonStyle(palette),
                    onPressed: _busy ? null : _upload,
                    icon: const Icon(Icons.upload_file_rounded, size: 18),
                    label: const Text('Upload document'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: sectionTitle('Documents', palette)),
              OutlinedButton.icon(
                style: secondaryButtonStyle(palette),
                onPressed: () => _loadDocuments(notify: true),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Refresh'),
              ),
            ],
          ),
          uiCard(
            palette,
            child: _documents.isEmpty
                ? emptyText(palette, 'No documents uploaded for this patient.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final document in _documents)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      document.name,
                                      style: TextStyle(
                                        color: palette.onSurface,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      '${document.mimeType.isEmpty ? 'file' : document.mimeType} - ${datePart(document.createdAt)}',
                                      style: TextStyle(
                                        color: palette.muted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Open document',
                                icon: Icon(
                                  Icons.open_in_new_rounded,
                                  color: palette.primary,
                                ),
                                onPressed: _busy
                                    ? null
                                    : () => _open(document),
                              ),
                              IconButton(
                                tooltip: 'Delete document',
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: palette.secondary,
                                ),
                                onPressed: _busy
                                    ? null
                                    : () => _delete(document),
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
