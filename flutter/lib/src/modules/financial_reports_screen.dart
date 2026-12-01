import 'package:flutter/material.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../ui_kit.dart';

class FinancialReportsScreen extends StatefulWidget {
  const FinancialReportsScreen({
    super.key,
    required this.config,
    required this.repository,
  });

  final RemoteConfig config;
  final AlsefaRepository repository;

  @override
  State<FinancialReportsScreen> createState() =>
      _FinancialReportsScreenState();
}

class _FinancialReportsScreenState extends State<FinancialReportsScreen> {
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _category = TextEditingController();
  final TextEditingController _description = TextEditingController();

  String _type = 'income';
  List<LedgerEntry> _entries = <LedgerEntry>[];
  Map<String, dynamic> _summary = <String, dynamic>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    _category.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load({bool notify = false}) async {
    try {
      final entries = await widget.repository.ledger();
      final summary = await widget.repository.dashboardSummary();
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _summary = summary;
      });
      if (notify) showMessage(context, 'Financial report refreshed');
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _addEntry() async {
    final value = double.tryParse(_amount.text.trim());
    if (value == null || value <= 0) {
      showMessage(context, 'Enter a valid amount');
      return;
    }
    if (_category.text.trim().isEmpty || _description.text.trim().isEmpty) {
      showMessage(context, 'Add category and description');
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final entry = LedgerEntry(
        type: _type,
        category: _category.text.trim(),
        description: _description.text.trim(),
        amount: value,
        occurredAt: nowIso(),
      );
      await widget.repository.saveLedger(entry);
      _amount.clear();
      _category.clear();
      _description.clear();
      await _load();
      if (!mounted) return;
      showMessage(context, '${_type} entry added');
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteEntry(LedgerEntry entry) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.deleteLedger(entry.id);
      await _load();
      if (!mounted) return;
      showMessage(context, 'Transaction deleted');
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
