import 'package:flutter/material.dart';

import '../config.dart';
import '../data/repository.dart';
import '../ui_kit.dart';
import 'module_item.dart';

class DashboardOverviewScreen extends StatefulWidget {
  const DashboardOverviewScreen({
    super.key,
    required this.config,
    required this.repository,
    required this.onAction,
  });

  final RemoteConfig config;
  final AlsefaRepository repository;
  final void Function(String) onAction;

  @override
  State<DashboardOverviewScreen> createState() =>
      _DashboardOverviewScreenState();
}

class _DashboardOverviewScreenState extends State<DashboardOverviewScreen> {
  Map<String, dynamic> _summary = <String, dynamic>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool notify = false}) async {
    try {
      final summary = await widget.repository.dashboardSummary();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _loading = false;
      });
      if (notify) showMessage(context, 'Overview refreshed');
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showError(context, error);
    }
  }

  List<Widget> _summaryTiles(Palette palette) => <Widget>[
        statCard(
            palette, 'Patients', '${asNumber(_summary['patients'])}'),
        statCard(
            palette, 'Today visits', '${asNumber(_summary['todayVisits'])}'),
        statCard(palette, 'Today sessions',
            '${asNumber(_summary['todaySessions'])}'),
        statCard(palette, 'Completed sessions',
            '${asNumber(_summary['completedSessions'])}'),
        statCard(
            palette, 'Documents', '${asNumber(_summary['documents'])}'),
        statCard(
            palette, 'Treatments', '${asNumber(_summary['treatments'])}'),
        statCard(
            palette, 'Income', formatMoney(toAmount(_summary['income']))),
        statCard(
            palette, 'Expenses', formatMoney(toAmount(_summary['expenses']))),
        statCard(
            palette, 'Net balance', formatMoney(toAmount(_summary['balance']))),
        statCard(
            palette, 'Pending sync', '${asNumber(_summary['pendingSync'])}'),
      ];

  @override
  Widget build(BuildContext context) {
    final palette = widget.config.palette;
    final configured = widget.config.grid.items
        .where((item) => item.visible)
        .map(
          (item) => ModuleItem(
            item.label,
            item.action,
            iconForAction(item.action),
          ),
        )
        .toList();
    final modules = configured.isEmpty ? ModuleItem.fallback : configured;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: sectionTitle('Overview', palette)),
              OutlinedButton.icon(
                style: secondaryButtonStyle(palette),
                onPressed: () => _load(notify: true),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Refresh'),
              ),
            ],
          ),
          if (_loading)
            uiCard(
              palette,
              padding: const EdgeInsets.all(10),
              child: LinearProgressIndicator(
                minHeight: 3,
                color: palette.primary,
                backgroundColor: palette.border,
              ),
            ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900
                  ? 4
                  : constraints.maxWidth >= 560
                      ? 3
                      : 2;
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1.8,
                children: _summaryTiles(palette),
              );
            },
          ),
          const SizedBox(height: 16),
          sectionTitle('Quick modules', palette),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900
                  ? 4
                  : constraints.maxWidth >= 560
                      ? 3
                      : 2;
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1.9,
                children: <Widget>[
                  for (final module in modules)
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.primary.withOpacity(0.12),
                        foregroundColor: palette.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(cardRadius),
                        ),
                      ),
                      onPressed: () => widget.onAction(module.action),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(module.icon, size: 22),
                          const SizedBox(height: 4),
                          Text(
                            module.label,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
