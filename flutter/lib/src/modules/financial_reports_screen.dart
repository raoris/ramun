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
    final palette = widget.config.palette;
    final income = toAmount(_summary['income']);
    final expense = toAmount(_summary['expenses']);
    final net = toAmount(_summary['balance']);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          sectionTitle('Financial reports', palette),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 700 ? 3 : 1;
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 2.2,
                children: <Widget>[
                  statCard(palette, 'Income', formatMoney(income)),
                  statCard(palette, 'Expense', formatMoney(expense)),
                  statCard(palette, 'Net', formatMoney(net)),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          uiCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  value: _type,
                  isExpanded: true,
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                        value: 'income', child: Text('Income')),
                    DropdownMenuItem<String>(
                        value: 'expense', child: Text('Expense')),
                  ],
                  decoration: fieldDecoration(palette, 'Entry type'),
                  onChanged: _busy
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() => _type = value);
                          }
                        },
                ),
                const SizedBox(height: 10),
                textField(
                  palette,
                  _amount,
                  'Amount in ৳',
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: 10),
                textField(palette, _category, 'Category'),
                const SizedBox(height: 10),
                textField(palette, _description, 'Description'),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: primaryButtonStyle(palette),
                    onPressed: _busy ? null : _addEntry,
                    child: Text('Add ${_type} entry'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: sectionTitle('Transactions', palette)),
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
            child: _entries.isEmpty
                ? emptyText(palette, 'No transactions recorded yet.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final entry in _entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${entry.type} - ${formatMoney(entry.amount)}',
                                      style: TextStyle(
                                        color: palette.onSurface,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      '${entry.category} - ${entry.description} - ${datePart(entry.occurredAt)}',
                                      style: TextStyle(
                                        color: palette.muted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Delete transaction',
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: palette.secondary,
                                ),
                                onPressed: _busy
                                    ? null
                                    : () => _deleteEntry(entry),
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
