// ignore_for_file: deprecated_member_use, use_build_context_synchronously
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';


import 'core_db.dart';
import 'protocol_and_research.dart';
import 'theme_hud_papyrus.dart';

class AppEngine extends StatefulWidget {
  const AppEngine({super.key});

  @override
  State<AppEngine> createState() => _AppEngineState();
}

class _AppEngineState extends State<AppEngine> {
  Map<String, dynamic> config = {};
  List<Map<String, dynamic>> protocols = [];
  String role = 'admin';
  int page = 0;
  final PageController _pager = PageController();
  bool loading = true;
  String query = '';
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pager.dispose();
    _search.dispose();
    _name.dispose(); _age.dispose(); _phone.dispose(); _address.dispose(); _diagnosis.dispose(); _referred.dispose(); _notes.dispose(); _regFee.dispose(); _regularFee.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final cfgRaw = await rootBundle.loadString('assets/app_config.json');
    final protoRaw = await rootBundle.loadString('assets/protocols.json');
    final cfg = jsonDecode(cfgRaw) as Map<String, dynamic>;
    final proto = (jsonDecode(protoRaw) as List).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    setState(() {
      config = cfg;
      protocols = proto;
      loading = false;
      _regFee.text = '${(config['fees']?['registrationFee'] ?? 300)}';
      _regularFee.text = '${(config['fees']?['regularSessionFee'] ?? 250)}';
    });
  }

  List<String> get _moduleIds {
    if (role == 'therapist') {
      return const ['dashboard', 'queue', 'patients', 'protocols', 'profile'];
    }
    if (role == 'receptionist') {
      return const ['dashboard', 'registration', 'queue', 'patients', 'accounts', 'backup', 'profile'];
    }
    return const ['dashboard', 'registration', 'queue', 'patients', 'accounts', 'protocols', 'research', 'backup', 'profile'];
  }

  String _labelFor(String id) {
    switch (id) {
      case 'dashboard': return 'Dashboard';
      case 'registration': return 'Registration';
      case 'queue': return 'Queue';
      case 'patients': return 'Patients';
      case 'accounts': return 'Accounts';
      case 'protocols': return 'Protocols';
      case 'research': return 'Research Lab';
      case 'backup': return 'Backup & Sync';
      case 'profile': return 'Selected Patient';
      default: return id;
    }
  }


  bool get _canSeeMoney => role == 'admin' || role == 'receptionist';
  bool get _isTherapist => role == 'therapist';
  bool get _isAdmin => role == 'admin';

  Future<void> _switchRole() async {
    final roles = (config['roles'] as List? ?? []).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) {
        String picked = role;
        final pin = TextEditingController();
        String? err;
        return StatefulBuilder(builder: (ctx, setS) {
          return AlertDialog(
            backgroundColor: HudPalette.canvasAlt,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: HudPalette.gold)),
            title: const Text('Switch Role / PIN Login', style: TextStyle(color: HudPalette.gold, fontWeight: FontWeight.w800)),
            content: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...roles.map((r) {
                    final id = r['id'].toString();
                    final selected = picked == id;
                    return InkWell(
                      onTap: () => setS(() { picked = id; err = null; }),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: HudPalette.cyan),
                          const SizedBox(width: 8),
                          Text('ROLE: ${r['label']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  TextField(
                    controller: pin,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: HudPalette.ink),
                    decoration: InputDecoration(labelText: 'PIN for ${picked.toUpperCase()}', errorText: err),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
              GoldButton(label: 'Unlock', icon: Icons.lock_open_rounded, onPressed: () {
                final match = roles.firstWhere((r) => r['id'] == picked, orElse: () => {});
                if ((match['pin'] ?? '').toString() == pin.text.trim()) {
                  Navigator.pop(ctx, picked);
                } else {
                  setS(() => err = 'Incorrect PIN');
                }
              }),
            ],
          );
        });
      },
    );
    if (selected != null && mounted) {
      setState(() {
        role = selected;
        page = 0;
      });
      if (_pager.hasClients) _pager.jumpToPage(0);
    }
  }

  Map<String, dynamic>? selectedPatient;
  int profileTab = 0;

  void _openPatient(Map<String, Object?> p) {
    setState(() {
      selectedPatient = Map<String, dynamic>.from(p);
      profileTab = 0;
      final idx = _moduleIds.indexOf('profile');
      page = idx >= 0 ? idx : 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pager.hasClients && page < _moduleIds.length) {
        _pager.animateToPage(page, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _refresh() async => setState(() {});

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: HudPalette.cyan)));
    }
    final modules = _moduleIds;
    final title = _labelFor(modules[page.clamp(0, modules.length - 1)]);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(title),
            Expanded(
              child: PageView.builder(
                controller: _pager,
                itemCount: modules.length,
                onPageChanged: (i) => setState(() => page = i),
                itemBuilder: (context, i) => _buildModule(modules[i]),
              ),
            ),
            const SizedBox(height: 6),
            PillPagerIndicator(count: modules.length, index: page.clamp(0, modules.length - 1)),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: HudFrame(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        borderColor: HudPalette.cyan,
        child: LayoutBuilder(builder: (context, c) {
          final compact = c.maxWidth < 700;
          final roleChip = InkWell(
            onTap: _switchRole,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                border: Border.all(color: HudPalette.gold),
                borderRadius: BorderRadius.circular(8),
                color: HudPalette.gold.withValues(alpha: 0.08),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.shield_rounded, color: HudPalette.gold, size: 16),
                const SizedBox(width: 6),
                Text('ROLE: ${role.toUpperCase()}', style: const TextStyle(color: HudPalette.gold, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: 0.8)),
              ]),
            ),
          );
          final left = Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 36, height: 36,
              decoration: BoxDecoration(border: Border.all(color: HudPalette.gold), borderRadius: BorderRadius.circular(6)),
              child: const Icon(Icons.health_and_safety_rounded, color: HudPalette.cyan, size: 20),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                const Text('AL-SHEFA PHYSIOTHERAPY CENTER', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: HudPalette.gold, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
                Text('$title  •  ${formatDate(DateTime.now())}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: HudPalette.teal, fontSize: 10, letterSpacing: 0.5)),
              ]),
            ),
          ]);
          final alerts = FutureBuilder<List<Map<String, Object?>>>(
            future: CoreDb.instance.unsettledCharges(),
            builder: (context, snap) {
              final n = snap.data?.length ?? 0;
              if (n == 0 || _isTherapist) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: DangerBadge('UNPAID: $n'),
              );
            },
          );
          if (compact) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              left,
              const SizedBox(height: 8),
              Row(children: [alerts, const Spacer(), roleChip]),
            ]);
          }
          return Row(children: [Expanded(child: left), alerts, roleChip]);
        }),
      ),
    );
  }

  Widget _buildModule(String id) {
    switch (id) {
      case 'dashboard': return _dashboard();
      case 'registration': return _registration();
      case 'queue': return _queueModule();
      case 'patients': return _patientsModule();
      case 'accounts': return _accountsModule();
      case 'protocols': return ProtocolLibrary(protocols: protocols, onChanged: _refresh);
      case 'research': return ResearchLab(protocols: protocols);
      case 'backup': return _backupModule();
      case 'profile': return _profileModule();
      default: return const SizedBox.shrink();
    }
  }

  Widget _moduleShell({required String title, required String subtitle, required Widget child, List<Widget> actions = const []}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: HudFrame(
        padding: const EdgeInsets.all(14),
        borderColor: HudPalette.cyan,
        backgroundColor: HudPalette.canvasAlt.withValues(alpha: 0.75),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LayoutBuilder(builder: (context, c) {
            final compact = c.maxWidth < 700;
            final head = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title.toUpperCase(), style: const TextStyle(color: HudPalette.gold, fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(color: Color(0xFF9BCFCC), fontSize: 11)),
            ]);
            if (compact || actions.isEmpty) {
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [head, if (actions.isNotEmpty) ...[const SizedBox(height: 10), Wrap(spacing: 8, runSpacing: 8, children: actions)]]);
            }
            return Row(children: [Expanded(child: head), ...actions.map((a) => Padding(padding: const EdgeInsets.only(left: 8), child: a))]);
          }),
          const SizedBox(height: 12),
          Expanded(child: child),
        ]),
      ),
    );
  }

  // ---------- Dashboard ----------
  Widget _dashboard() {
    final grid = (config['dashboardGrid'] as List? ?? []).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    return _moduleShell(
      title: 'Clinical Command Dashboard',
      subtitle: 'Live offline metrics • ${formatDateTime(DateTime.now())}',
      actions: [HudButton(label: 'Refresh', icon: Icons.refresh, primary: false, onPressed: _refresh)],
      child: FutureBuilder<Map<String, Object?>>(
        future: CoreDb.instance.dashboardMetrics(),
        builder: (context, snap) {
          final m = snap.data ?? {};
          final visible = grid.where((g) {
            if (_isTherapist) {
              return const ['today_queue','sessions_today','completed_today','recovery_avg','top_protocol','patients_total'].contains(g['id']);
            }
            return true;
          }).toList();
          return LayoutBuilder(builder: (context, c) {
            final cross = c.maxWidth >= 1000 ? 3 : c.maxWidth >= 620 ? 2 : 1;
            return GridView.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cross, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: cross == 1 ? 2.4 : 1.8),
              itemCount: visible.length,
              itemBuilder: (context, i) {
                final item = visible[i];
                final id = item['id'].toString();
                final value = _metricDisplay(id, m);
                final color = _toneColor(item['tone']?.toString());
                return PapyrusCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(width: 34, height: 34, decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8), border: Border.all(color: color.withValues(alpha: 0.5))), child: Icon(_metricIcon(item['icon']?.toString()), color: color, size: 18)),
                      const Spacer(),
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                    ]),
                    const Spacer(),
                    Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color == HudPalette.danger ? HudPalette.danger : HudPalette.ink, fontSize: 26, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text(item['label']?.toString() ?? id, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: HudPalette.inkMuted, fontSize: 12, fontWeight: FontWeight.w700)),
                  ]),
                );
              },
            );
          });
        },
      ),
    );
  }

  String _metricDisplay(String id, Map<String, Object?> m) {
    final currency = (config['fees']?['currency'] ?? '৳').toString();
    switch (id) {
      case 'income_today': return '$currency${_num(m['income_today']).toStringAsFixed(0)}';
      case 'due_total': return '$currency${_num(m['due_total']).toStringAsFixed(0)}';
      case 'recovery_avg': return (m['recovery_avg'] ?? '-').toString();
      case 'top_protocol': return (m['top_protocol'] ?? '-').toString();
      default: return '${m[id] ?? 0}';
    }
  }

  double _num(Object? v) => (v as num?)?.toDouble() ?? 0;

  Color _toneColor(String? tone) {
    switch (tone) {
      case 'gold': return const Color(0xFF9A7720);
      case 'danger': return HudPalette.danger;
      default: return HudPalette.cyan;
    }
  }

  IconData _metricIcon(String? icon) {
    switch (icon) {
      case 'patients': return Icons.groups_rounded;
      case 'queue': return Icons.schedule_rounded;
      case 'session': return Icons.event_available_rounded;
      case 'alert': return Icons.warning_amber_rounded;
      case 'money': return Icons.payments_rounded;
      case 'due': return Icons.receipt_long_rounded;
      case 'done': return Icons.check_circle_rounded;
      case 'recovery': return Icons.trending_up_rounded;
      case 'protocol': return Icons.menu_book_rounded;
      default: return Icons.insights_rounded;
    }
  }

  // ---------- Registration ----------
  final _regForm = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _age = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _diagnosis = TextEditingController();
  final _referred = TextEditingController();
  final _notes = TextEditingController();
  String _gender = 'Male';
  late final TextEditingController _regFee = TextEditingController(text: '300');
  late final TextEditingController _regularFee = TextEditingController(text: '250');

  Widget _registration() {
    if (_isTherapist) {
      return _moduleShell(title: 'Registration', subtitle: 'Therapist role cannot register patients', child: const Center(child: Text('Access limited for Therapist role.', style: TextStyle(color: Colors.white70))));
    }
    return _moduleShell(
      title: 'Patient Registration',
      subtitle: 'Create patient account • instant confirmation • offline SQLite',
      child: SingleChildScrollView(
        child: PapyrusCard(
          child: Form(
            key: _regForm,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SectionTitle('Patient Information'),
              const SizedBox(height: 12),
              Wrap(spacing: 12, runSpacing: 12, children: [
                _field(_name, 'Full Name *', width: 320, validator: _req),
                _field(_age, 'Age *', width: 120, keyboard: TextInputType.number, validator: _req),
                _dropdownGender(width: 180),
                _field(_phone, 'Phone', width: 220, keyboard: TextInputType.phone),
                _field(_address, 'Address', width: 320),
                _field(_diagnosis, 'Diagnosis / Condition *', width: 320, validator: _req),
                _field(_referred, 'Referred By', width: 220),
                _field(_regFee, 'Registration Fee (৳)', width: 180, keyboard: TextInputType.number),
                _field(_regularFee, 'Regular Session Fee (৳)', width: 200, keyboard: TextInputType.number),
              ]),
              const SizedBox(height: 12),
              TextFormField(controller: _notes, maxLines: 3, style: const TextStyle(color: HudPalette.ink), decoration: const InputDecoration(labelText: 'Notes / Clinical Context')),
              const SizedBox(height: 16),
              Row(children: [
                GoldButton(label: 'Create Patient Account', icon: Icons.person_add_alt_1_rounded, onPressed: _submitRegistration),
                const SizedBox(width: 12),
                HudButton(label: 'Clear', primary: false, icon: Icons.clear, onPressed: _clearReg),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {double width = 260, TextInputType? keyboard, String? Function(String?)? validator}) {
    return SizedBox(
      width: width,
      child: TextFormField(
        controller: c,
        keyboardType: keyboard,
        validator: validator,
        style: const TextStyle(color: HudPalette.ink),
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  Widget _dropdownGender({double width = 180}) {
    return SizedBox(
      width: width,
      child: DropdownButtonFormField<String>(
        initialValue: _gender,
        dropdownColor: HudPalette.parchment,
        style: const TextStyle(color: HudPalette.ink),
        decoration: const InputDecoration(labelText: 'Gender'),
        items: const ['Male', 'Female', 'Other'].map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
        onChanged: (v) => setState(() => _gender = v ?? 'Male'),
      ),
    );
  }

  String? _req(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  void _clearReg() {
    _name.clear(); _age.clear(); _phone.clear(); _address.clear(); _diagnosis.clear(); _referred.clear(); _notes.clear();
    _regFee.text = '${(config['fees']?['registrationFee'] ?? 300)}';
    _regularFee.text = '${(config['fees']?['regularSessionFee'] ?? 250)}';
    setState(() => _gender = 'Male');
  }

  Future<void> _submitRegistration() async {
    if (!_regForm.currentState!.validate()) return;
    final age = int.tryParse(_age.text.trim()) ?? 0;
    final regFee = double.tryParse(_regFee.text.trim()) ?? 300;
    final regularFee = double.tryParse(_regularFee.text.trim()) ?? 250;
    final row = await CoreDb.instance.createPatient(
      name: _name.text,
      age: age,
      gender: _gender,
      phone: _phone.text,
      address: _address.text,
      diagnosis: _diagnosis.text,
      referredBy: _referred.text,
      registrationFee: regFee,
      regularFee: regularFee,
      notes: _notes.text,
    );
    if (!mounted) return;
    _clearReg();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: HudPalette.canvasAlt,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: HudPalette.gold, width: 1.2)),
        title: const Text('Patient Account Created Successfully!', style: TextStyle(color: HudPalette.gold, fontWeight: FontWeight.w900)),
        content: PapyrusCard(
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${row['patient_code']}', style: const TextStyle(color: HudPalette.cyan, fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text('${row['name']}', style: const TextStyle(color: HudPalette.ink, fontSize: 15, fontWeight: FontWeight.w700)),
            Text('${row['diagnosis']}', style: const TextStyle(color: HudPalette.inkMuted)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close', style: TextStyle(color: Colors.white70))),
          GoldButton(label: 'Open Patient Account ->', icon: Icons.open_in_new_rounded, onPressed: () { Navigator.pop(ctx); _openPatient(row); }),
        ],
      ),
    );
    setState(() {});
  }

  // ---------- Queue ----------
  Widget _queueModule() {
    return _moduleShell(
      title: "Today's Queue & Schedule",
      subtitle: 'Rush-hour aware queue • ${formatDate(DateTime.now())}',
      actions: [
        if (!_isTherapist) HudButton(label: 'Add Walk-in', icon: Icons.add, primary: false, onPressed: _addQueueDialog),
        HudButton(label: 'Refresh', icon: Icons.refresh, primary: false, onPressed: _refresh),
      ],
      child: FutureBuilder<List<Map<String, Object?>>>(
        future: CoreDb.instance.todayQueue(),
        builder: (context, snap) {
          final rows = snap.data ?? [];
          if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: HudPalette.cyan));
          if (rows.isEmpty) return _emptyPapyrus('No patients in today\'s queue.');
          return ListView.separated(
            itemCount: rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final r = rows[i];
              final isRush = (r['is_rush'] as int? ?? 0) == 1;
              final status = (r['status'] ?? '').toString();
              return PapyrusCard(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Container(width: 42, height: 42, decoration: BoxDecoration(color: HudPalette.cyan.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8), border: Border.all(color: HudPalette.cyan)), alignment: Alignment.center, child: Text('${i + 1}', style: const TextStyle(color: HudPalette.cyan, fontWeight: FontWeight.w900))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(child: Text('${r['patient_name']}', style: const TextStyle(color: HudPalette.ink, fontWeight: FontWeight.w800, fontSize: 14), overflow: TextOverflow.ellipsis)),
                      const SizedBox(width: 8),
                      Text('${r['patient_code']}', style: const TextStyle(color: HudPalette.inkMuted, fontSize: 11, fontWeight: FontWeight.w700)),
                      if (isRush) ...[const SizedBox(width: 8), const DangerBadge('RUSH HOUR')],
                    ]),
                    const SizedBox(height: 4),
                    Text('Status: ${status.toUpperCase()} • ${formatIsoDate((r['created_at'] ?? '').toString())}', style: const TextStyle(color: HudPalette.inkMuted, fontSize: 11)),
                  ])),
                  const SizedBox(width: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    if (status != 'in_treatment') _miniAction('Start', () async { await CoreDb.instance.updateQueueStatus(r['id'].toString(), 'in_treatment'); _refresh(); }),
                    if (status != 'done') _miniAction('Done', () async { await CoreDb.instance.updateQueueStatus(r['id'].toString(), 'done'); _refresh(); }),
                    _miniAction('Open', () async {
                      final p = await CoreDb.instance.getPatient(r['patient_id'].toString());
                      if (p != null) _openPatient(p);
                    }),
                  ]),
                ]),
              );
            },
          );
        },
      ),
    );
  }

  Widget _miniAction(String label, VoidCallback onTap) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(foregroundColor: HudPalette.cyan, side: const BorderSide(color: HudPalette.cyan), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), minimumSize: const Size(0, 34)),
      child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }

  Future<void> _addQueueDialog() async {
    final patients = await CoreDb.instance.listPatients();
    if (!mounted) return;
    if (patients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Register a patient first.')));
      return;
    }
    String? selectedId = patients.first['id']?.toString();
    bool rush = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        return AlertDialog(
          backgroundColor: HudPalette.canvasAlt,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: HudPalette.gold)),
          title: const Text('Add to Today\'s Queue', style: TextStyle(color: HudPalette.gold, fontWeight: FontWeight.w800)),
          content: SizedBox(width: 380, child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: selectedId,
              dropdownColor: HudPalette.parchment,
              style: const TextStyle(color: HudPalette.ink),
              decoration: const InputDecoration(labelText: 'Patient'),
              initialValue: selectedId,
              items: patients.map((p) => DropdownMenuItem(value: p['id']?.toString(), child: Text('${p['patient_code']} — ${p['name']}', overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (v) => setS(() => selectedId = v),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              value: rush,
              activeThumbColor: HudPalette.danger,
              title: const Text('Rush hour / Priority', style: TextStyle(color: Colors.white)),
              onChanged: (v) => setS(() => rush = v),
            ),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
            GoldButton(label: 'Add to Queue', onPressed: () async {
              final p = patients.firstWhere((e) => e['id'].toString() == selectedId);
              await CoreDb.instance.addToQueue(patient: p, isRush: rush);
              if (ctx.mounted) Navigator.pop(ctx);
              _refresh();
            }),
          ],
        );
      }),
    );
  }

  Widget _emptyPapyrus(String text) {
    return Center(child: PapyrusCard(padding: const EdgeInsets.all(20), child: Text(text, style: const TextStyle(color: HudPalette.inkMuted, fontWeight: FontWeight.w600))));
  }

  // ---------- Patients List / Unified Profile Entry ----------
  Widget _patientsModule() {
    return _moduleShell(
      title: 'Patient List & Accounts',
      subtitle: 'Select a patient to open Unified All-in-One Patient Profile',
      actions: [HudButton(label: 'Refresh', icon: Icons.refresh, primary: false, onPressed: _refresh)],
      child: Column(children: [
        TextField(
          controller: _search,
          style: const TextStyle(color: HudPalette.ink),
          decoration: InputDecoration(
            labelText: 'Search name / code / phone / diagnosis',
            prefixIcon: const Icon(Icons.search, color: HudPalette.inkMuted),
            suffixIcon: IconButton(icon: const Icon(Icons.clear, color: HudPalette.inkMuted), onPressed: () { _search.clear(); setState(() => query = ''); }),
          ),
          onChanged: (v) => setState(() => query = v),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: FutureBuilder<List<Map<String, Object?>>>(
            future: CoreDb.instance.listPatients(query: query),
            builder: (context, snap) {
              final rows = snap.data ?? [];
              if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: HudPalette.cyan));
              if (rows.isEmpty) return _emptyPapyrus('No patients found.');
              return ListView.separated(
                itemCount: rows.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final p = rows[i];
                  return InkWell(
                    onTap: () => _openPatient(p),
                    child: PapyrusCard(
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        Container(width: 44, height: 44, decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: HudPalette.gold), color: HudPalette.gold.withValues(alpha: 0.12)), alignment: Alignment.center, child: Text(_initials((p['name'] ?? '').toString()), style: const TextStyle(color: HudPalette.gold, fontWeight: FontWeight.w900))),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Flexible(child: Text('${p['name']}', style: const TextStyle(color: HudPalette.ink, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis)),
                            const SizedBox(width: 8),
                            Text('${p['patient_code']}', style: const TextStyle(color: HudPalette.cyan, fontSize: 11, fontWeight: FontWeight.w800)),
                          ]),
                          const SizedBox(height: 2),
                          Text('${p['diagnosis']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: HudPalette.inkMuted, fontSize: 11)),
                          Text('${p['phone']}  •  ${formatIsoDate((p['created_at'] ?? '').toString())}', style: const TextStyle(color: HudPalette.inkMuted, fontSize: 10)),
                        ])),
                        const Icon(Icons.chevron_right_rounded, color: HudPalette.inkMuted),
                      ]),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  // ---------- Unified Patient Profile ----------
  Widget _profileModule() {
    final p = selectedPatient;
    if (p == null) {
      return _moduleShell(title: 'Patient Profile', subtitle: 'Select a patient from list', child: _emptyPapyrus('No patient selected. Open Patient List and choose a patient.'));
    }
    final patientId = p['id'].toString();
    final currency = (config['fees']?['currency'] ?? '৳').toString();
    final tabs = <String>['Info', 'Queue', 'Treatment & Outcome', 'Billing & Session Log'];
    return _moduleShell(
      title: 'Unified Patient Profile',
      subtitle: '${p['patient_code']} • ${p['name']} • all records in one place',
      actions: [HudButton(label: 'Refresh', icon: Icons.refresh, primary: false, onPressed: _refresh)],
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PapyrusCard(
          padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 14, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _kv('Code', '${p['patient_code']}', bold: true, color: HudPalette.cyan),
            _kv('Name', '${p['name']}', bold: true),
            _kv('Diagnosis', '${p['diagnosis']}'),
            _kv('Phone', '${p['phone']}'),
            if (_canSeeMoney) _kv('Regular Fee', '$currency${_num(p['regular_fee']).toStringAsFixed(0)}'),
          ]),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: List.generate(tabs.length, (i) {
            // Hide billing tab for therapist
            if (_isTherapist && tabs[i].startsWith('Billing')) return const SizedBox.shrink();
            final active = profileTab == i;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(tabs[i]),
                selected: active,
                onSelected: (_) => setState(() => profileTab = i),
                selectedColor: HudPalette.gold,
                backgroundColor: HudPalette.canvas,
                labelStyle: TextStyle(color: active ? Colors.black : Colors.white, fontWeight: FontWeight.w700),
                side: BorderSide(color: active ? HudPalette.gold : HudPalette.cyan.withValues(alpha: 0.5)),
              ),
            );
          })),
        ),
        const SizedBox(height: 10),
        Expanded(child: _profileTabBody(patientId, p, currency)),
      ]),
    );
  }

  Widget _kv(String k, String v, {bool bold = false, Color? color}) {
    return SizedBox(
      width: 180,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(k.toUpperCase(), style: const TextStyle(color: HudPalette.inkMuted, fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
        const SizedBox(height: 2),
        Text(v, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: color ?? HudPalette.ink, fontWeight: bold ? FontWeight.w800 : FontWeight.w600, fontSize: 13)),
      ]),
    );
  }

  Widget _profileTabBody(String patientId, Map<String, dynamic> p, String currency) {
    switch (profileTab) {
      case 0:
        return SingleChildScrollView(child: PapyrusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionTitle('Patient Information'),
          const SizedBox(height: 10),
          _infoRow('Patient Code', '${p['patient_code']}'),
          _infoRow('Name', '${p['name']}'),
          _infoRow('Age / Gender', '${p['age']} / ${p['gender']}'),
          _infoRow('Phone', '${p['phone']}'),
          _infoRow('Address', '${p['address']}'),
          _infoRow('Diagnosis', '${p['diagnosis']}'),
          _infoRow('Referred By', (p['referred_by'] ?? '-').toString().isEmpty ? '-' : '${p['referred_by']}'),
          _infoRow('Registered', formatIsoDate((p['created_at'] ?? '').toString())),
          if (_canSeeMoney) _infoRow('Registration Fee', '$currency${_num(p['registration_fee']).toStringAsFixed(0)}'),
          if (_canSeeMoney) _infoRow('Regular Session Fee', '$currency${_num(p['regular_fee']).toStringAsFixed(0)}'),
          _infoRow('Notes', (p['notes'] ?? '-').toString().isEmpty ? '-' : '${p['notes']}'),
        ])));
      case 1:
        return FutureBuilder<List<Map<String, Object?>>>(
          future: CoreDb.instance.queueForPatient(patientId),
          builder: (context, snap) {
            final rows = snap.data ?? [];
            if (rows.isEmpty) return _emptyPapyrus('No queue/visit records for this patient.');
            return ListView.separated(
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final r = rows[i];
                return PapyrusCard(padding: const EdgeInsets.all(10), child: Row(children: [
                  Expanded(child: Text('${formatIsoDay((r['visit_date'] ?? '').toString())} • ${r['status']}'.toUpperCase(), style: const TextStyle(color: HudPalette.ink, fontWeight: FontWeight.w700, fontSize: 12))),
                  if ((r['is_rush'] as int? ?? 0) == 1) const DangerBadge('RUSH'),
                ]));
              },
            );
          },
        );
      case 2:
        return _treatmentTab(patientId, p);
      case 3:
        return _billingTab(patientId, currency);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _infoRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 150, child: Text(k, style: const TextStyle(color: HudPalette.inkMuted, fontWeight: FontWeight.w700, fontSize: 12))),
        Expanded(child: Text(v, style: const TextStyle(color: HudPalette.ink, fontWeight: FontWeight.w600, fontSize: 12))),
      ]),
    );
  }

  Widget _treatmentTab(String patientId, Map<String, dynamic> p) {
    return Column(children: [
      if (_isTherapist || _isAdmin)
        PapyrusCard(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 10),
          child: _TreatmentForm(
            patient: p,
            protocols: protocols,
            onSaved: _refresh,
          ),
        ),
      Expanded(
        child: FutureBuilder<List<Map<String, Object?>>>(
          future: CoreDb.instance.sessionsForPatient(patientId),
          builder: (context, snap) {
            final rows = snap.data ?? [];
            if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: HudPalette.cyan));
            if (rows.isEmpty) return _emptyPapyrus('No treatment sessions recorded yet.');
            return ListView.separated(
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final s = rows[i];
                final completed = (s['completed'] as int? ?? 0) == 1;
                final pay = (s['payment_status'] ?? '').toString();
                return PapyrusCard(
                  padding: const EdgeInsets.all(10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(formatIsoDay((s['session_date'] ?? '').toString()), style: const TextStyle(color: HudPalette.ink, fontWeight: FontWeight.w800))),
                      StatusChip(completed ? 'COMPLETED' : 'PLANNED', color: completed ? HudPalette.success : HudPalette.gold),
                      if (_canSeeMoney) ...[const SizedBox(width: 6), StatusChip(pay.toUpperCase(), color: pay == 'paid' ? HudPalette.success : (pay == 'due' ? HudPalette.gold : HudPalette.danger))],
                    ]),
                    const SizedBox(height: 6),
                    Text('Protocol: ${(s['protocol_id'] ?? '-')}  •  Modality: ${(s['modality'] ?? '-')}  •  Therapist: ${(s['therapist'] ?? '-')}', style: const TextStyle(color: HudPalette.inkMuted, fontSize: 11)),
                    const SizedBox(height: 4),
                    Text('VAS Pain: ${s['vas_pain']}/10   •   Recovery: ${s['recovery_percent']}%   •   ROM: ${(s['rom_notes'] ?? '-').toString().isEmpty ? '-' : s['rom_notes']}', style: const TextStyle(color: HudPalette.ink, fontSize: 12, fontWeight: FontWeight.w600)),
                    if ((s['notes'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Notes: ${s['notes']}', style: const TextStyle(color: HudPalette.inkMuted, fontSize: 11))),
                    if (!completed && (_isTherapist || _isAdmin)) Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: GoldButton(label: 'Mark Session Complete', icon: Icons.check_circle, onPressed: () async {
                        await CoreDb.instance.markSessionComplete(s['id'].toString());
                        _refresh();
                      }),
                    ),
                    if (completed && _canSeeMoney && pay == 'unpaid') Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: const DangerBadge('Session Done • বিল বাকি: session fee pending'),
                    ),
                  ]),
                );
              },
            );
          },
        ),
      ),
    ]);
  }

  Widget _billingTab(String patientId, String currency) {
    return Column(children: [
      Expanded(
        child: FutureBuilder<List<Map<String, Object?>>>(
          future: CoreDb.instance.ledgerForPatient(patientId),
          builder: (context, snap) {
            final rows = snap.data ?? [];
            if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: HudPalette.cyan));
            if (rows.isEmpty) return _emptyPapyrus('No billing records for this patient.');
            return ListView.separated(
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final r = rows[i];
                final type = (r['type'] ?? '').toString();
                final status = (r['status'] ?? '').toString();
                final isCharge = type == 'charge';
                return PapyrusCard(
                  padding: const EdgeInsets.all(10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text('${r['description']}', style: const TextStyle(color: HudPalette.ink, fontWeight: FontWeight.w800))),
                      Text('$currency${_num(r['amount']).toStringAsFixed(0)}', style: TextStyle(color: isCharge ? HudPalette.danger : HudPalette.success, fontWeight: FontWeight.w900, fontSize: 14)),
                    ]),
                    const SizedBox(height: 4),
                    Text('${type.toUpperCase()} • ${formatIsoDate((r['created_at'] ?? '').toString())}', style: const TextStyle(color: HudPalette.inkMuted, fontSize: 10)),
                    const SizedBox(height: 6),
                    Row(children: [
                      StatusChip(status.toUpperCase(), color: status == 'paid' ? HudPalette.success : (status == 'due' ? HudPalette.gold : HudPalette.danger)),
                      const Spacer(),
                      if (isCharge && status != 'paid') ...[
                        _miniAction('Collect', () async { await CoreDb.instance.collectPayment(ledgerId: r['id'].toString(), method: 'Cash'); _refresh(); }),
                        const SizedBox(width: 6),
                        _miniAction('Mark Due', () async { await CoreDb.instance.markDue(r['id'].toString()); _refresh(); }),
                      ],
                    ]),
                    if (isCharge && status == 'unpaid' && (r['session_id'] ?? '').toString().isNotEmpty)
                      const Padding(padding: EdgeInsets.only(top: 6), child: DangerBadge('Session Done • বিল বাকি: pending collection')),
                  ]),
                );
              },
            );
          },
        ),
      ),
      if (_canSeeMoney) Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Align(alignment: Alignment.centerLeft, child: HudButton(label: 'Add Manual Charge', primary: false, icon: Icons.add, onPressed: () => _manualChargeDialog(patientId, pContext: null))),
      ),
    ]);
  }

  Future<void> _manualChargeDialog(String patientId, {Map<String, dynamic>? pContext}) async {
    final p = pContext ?? selectedPatient ?? await CoreDb.instance.getPatient(patientId);
    if (p == null || !mounted) return;
    final desc = TextEditingController(text: 'Session Fee');
    final amount = TextEditingController(text: '${(p['regular_fee'] ?? 250)}');
    await showDialog<void>(context: context, builder: (ctx) {
      return AlertDialog(
        backgroundColor: HudPalette.canvasAlt,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: HudPalette.gold)),
        title: const Text('Add Charge', style: TextStyle(color: HudPalette.gold, fontWeight: FontWeight.w800)),
        content: SizedBox(width: 340, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: desc, style: const TextStyle(color: HudPalette.ink), decoration: const InputDecoration(labelText: 'Description')),
          const SizedBox(height: 8),
          TextField(controller: amount, keyboardType: TextInputType.number, style: const TextStyle(color: HudPalette.ink), decoration: const InputDecoration(labelText: 'Amount (৳)')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
          GoldButton(label: 'Add', onPressed: () async {
            await CoreDb.instance.db.insert('financial_ledger', {
              'id': CoreDb.instance.newId(),
              'patient_id': p['id'],
              'patient_code': p['patient_code'],
              'patient_name': p['name'],
              'type': 'charge',
              'description': desc.text.trim().isEmpty ? 'Charge' : desc.text.trim(),
              'amount': double.tryParse(amount.text.trim()) ?? 0,
              'method': '',
              'status': 'unpaid',
              'session_id': '',
              'created_at': CoreDb.instance.nowIso(),
              'settled_at': '',
            });
            if (ctx.mounted) Navigator.pop(ctx);
            _refresh();
          }),
        ],
      );
    });
  }

  // ---------- Accounts Summary & Daily Cash Lock ----------
  Widget _accountsModule() {
    final currency = (config['fees']?['currency'] ?? '৳').toString();
    return _moduleShell(
      title: 'Accounts Summary',
      subtitle: 'Income / Due / Unpaid alerts • Daily Cash Lock',
      actions: [
        HudButton(label: 'Refresh', icon: Icons.refresh, primary: false, onPressed: _refresh),
        if (_canSeeMoney) GoldButton(label: 'Lock Daily Cash', icon: Icons.lock_outline, onPressed: _lockDailyCash),
      ],
      child: FutureBuilder<Map<String, double>>(
        future: CoreDb.instance.accountsSummary(),
        builder: (context, snap) {
          final s = snap.data ?? {'income': 0, 'due': 0, 'unpaid': 0};
          return ListView(children: [
            Wrap(spacing: 10, runSpacing: 10, children: [
              _moneyCard('Income Today', '$currency${s['income']!.toStringAsFixed(0)}', HudPalette.success),
              _moneyCard('Marked Due', '$currency${s['due']!.toStringAsFixed(0)}', const Color(0xFFB8871B)),
              _moneyCard('Unpaid (Alerts)', '$currency${s['unpaid']!.toStringAsFixed(0)}', HudPalette.danger),
            ]),
            const SizedBox(height: 14),
            const SectionTitle('Unsettled Completed Sessions (Must Settle Before Lock)', color: HudPalette.gold),
            const SizedBox(height: 8),
            FutureBuilder<List<Map<String, Object?>>>(
              future: CoreDb.instance.unsettledTodayCompletedSessions(),
              builder: (context, us) {
                final rows = us.data ?? [];
                if (rows.isEmpty) return PapyrusCard(padding: const EdgeInsets.all(12), child: const Text('No unsettled completed sessions today.', style: TextStyle(color: HudPalette.success, fontWeight: FontWeight.w700)));
                return Column(children: rows.map((r) => PapyrusCard(
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Expanded(child: Text('${r['patient_code']} • ${r['patient_name']}\nSession ${formatIsoDay((r['session_date'] ?? '').toString())}', style: const TextStyle(color: HudPalette.ink, fontWeight: FontWeight.w700, fontSize: 12))),
                    const SizedBox(width: 8),
                    DangerBadge('বিল বাকি: $currency${_num(r['fee_amount']).toStringAsFixed(0)}'),
                  ]),
                )).toList());
              },
            ),
            const SizedBox(height: 14),
            const SectionTitle('Recent Ledger', color: HudPalette.cyan),
            const SizedBox(height: 8),
            FutureBuilder<List<Map<String, Object?>>>(
              future: CoreDb.instance.db.query('financial_ledger', orderBy: 'created_at DESC', limit: 50),
              builder: (context, ls) {
                final rows = ls.data ?? [];
                if (rows.isEmpty) return _emptyPapyrus('No ledger records yet.');
                return Column(children: rows.map((r) {
                  final type = (r['type'] ?? '').toString();
                  final status = (r['status'] ?? '').toString();
                  return PapyrusCard(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['patient_code']} • ${r['patient_name']}', style: const TextStyle(color: HudPalette.ink, fontWeight: FontWeight.w800, fontSize: 12)),
                        Text('${r['description']} • ${formatIsoDate((r['created_at'] ?? '').toString())}', style: const TextStyle(color: HudPalette.inkMuted, fontSize: 10)),
                      ])),
                      const SizedBox(width: 8),
                      Text('$currency${_num(r['amount']).toStringAsFixed(0)}', style: TextStyle(color: type == 'income' ? HudPalette.success : HudPalette.danger, fontWeight: FontWeight.w900)),
                      const SizedBox(width: 8),
                      StatusChip(status.toUpperCase(), color: status == 'paid' ? HudPalette.success : (status == 'due' ? HudPalette.gold : HudPalette.danger)),
                    ]),
                  );
                }).toList());
              },
            ),
          ]);
        },
      ),
    );
  }

  Widget _moneyCard(String label, String value, Color color) {
    return SizedBox(
      width: 220,
      child: PapyrusCard(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(), style: const TextStyle(color: HudPalette.inkMuted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
          const SizedBox(height: 8),
          Text(value, style: TextStyle(color: color, fontSize: 26, fontWeight: FontWeight.w900)),
        ]),
      ),
    );
  }

  Future<void> _lockDailyCash() async {
    final unsettled = await CoreDb.instance.unsettledTodayCompletedSessions();
    if (!mounted) return;
    if (unsettled.isNotEmpty && !_isAdmin) {
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        backgroundColor: HudPalette.canvasAlt,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: HudPalette.danger)),
        title: const Text('Cannot Lock Daily Cash', style: TextStyle(color: HudPalette.danger, fontWeight: FontWeight.w900)),
        content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Settle (collect or mark due) these completed sessions first:', style: TextStyle(color: Colors.white)),
          const SizedBox(height: 10),
          ...unsettled.map((r) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('• ${r['patient_code']} ${r['patient_name']} — ৳${_num(r['fee_amount']).toStringAsFixed(0)}', style: const TextStyle(color: Colors.white70)))),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ));
      return;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: HudPalette.canvasAlt,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: HudPalette.gold)),
      title: const Text('Lock Daily Cash', style: TextStyle(color: HudPalette.gold, fontWeight: FontWeight.w800)),
      content: Text(unsettled.isEmpty ? 'All completed sessions are settled. Lock today\'s cash?' : 'Admin override: ${unsettled.length} unsettled session(s) exist. Lock anyway?', style: const TextStyle(color: Colors.white)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
        GoldButton(label: 'Lock', icon: Icons.lock, onPressed: () => Navigator.pop(ctx, true)),
      ],
    ));
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Daily cash locked for ${formatDate(DateTime.now())}.')));
    }
  }

  // ---------- Backup & Sync ----------
  Widget _backupModule() {
    final sync = (config['sync'] as Map?) ?? {};
    final endpoint = (sync['aspcenterEndpoint'] ?? '').toString();
    final enabled = sync['enabled'] == true;
    return _moduleShell(
      title: 'Backup & Sync',
      subtitle: 'Offline JSON backup/restore • aspcenter-ready encrypted envelope',
      child: ListView(children: [
        PapyrusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionTitle('Local Backup / Restore'),
          const SizedBox(height: 10),
          const Text('Export all local SQLite data (patients, queue, sessions, ledger, protocols, analytics) as JSON, or restore from a JSON backup file.', style: TextStyle(color: HudPalette.inkMuted, fontSize: 12)),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, children: [
            GoldButton(label: 'Export Backup JSON', icon: Icons.download_rounded, onPressed: _exportBackup),
            HudButton(label: 'Restore From JSON', icon: Icons.upload_rounded, primary: false, onPressed: _restoreBackup),
          ]),
        ])),
        const SizedBox(height: 12),
        PapyrusCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionTitle('aspcenter Cloud Sync (Compatible)', color: HudPalette.cyan),
          const SizedBox(height: 10),
          Text('Status: ${enabled ? "Configured" : "Offline / Not configured"}', style: const TextStyle(color: HudPalette.ink, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Endpoint: ${endpoint.isEmpty ? "(not set in app_config.json)" : endpoint}', style: const TextStyle(color: HudPalette.inkMuted, fontSize: 12)),
          const SizedBox(height: 8),
          const Text('When an aspcenter endpoint/key is configured, the app can push/pull an encrypted JSON envelope. This build keeps local-first operation and safe export/import fully working offline.', style: TextStyle(color: HudPalette.inkMuted, fontSize: 12)),
          const SizedBox(height: 12),
          HudButton(label: 'Generate Encrypted Sync Envelope', icon: Icons.lock_outline, primary: false, onPressed: _showSyncEnvelope),
        ])),
      ]),
    );
  }

  Future<void> _exportBackup() async {
    try {
      final jsonStr = await CoreDb.instance.exportJsonString();
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));
      final name = 'alshefa_backup_${CoreDb.instance.todayKey()}.json';
      await FilePicker.platform.saveFile(
        dialogTitle: 'Save Al-Shefa Backup',
        fileName: name,
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: bytes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Backup export ready (saved/downloaded).')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Backup failed: $e')));
    }
  }

  Future<void> _restoreBackup() async {
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true);
      if (res == null || res.files.isEmpty) return;
      final bytes = res.files.single.bytes;
      if (bytes == null) throw Exception('Could not read backup file bytes');
      final raw = utf8.decode(bytes);
      if (!mounted) return;
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        backgroundColor: HudPalette.canvasAlt,
        title: const Text('Restore Backup?', style: TextStyle(color: HudPalette.danger, fontWeight: FontWeight.w800)),
        content: const Text('This will replace current local data with the backup contents. Continue?', style: TextStyle(color: Colors.white)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
          GoldButton(label: 'Restore', icon: Icons.restore, onPressed: () => Navigator.pop(ctx, true)),
        ],
      ));
      if (confirm != true) return;
      final count = await CoreDb.instance.restoreFromJsonString(raw);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Restore complete. Records loaded: $count')));
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Restore failed: $e')));
    }
  }

  Future<void> _showSyncEnvelope() async {
    final data = await CoreDb.instance.exportAll();
    final envelope = CoreDb.instance.buildSyncEnvelope(data, 'alshefa-local-key');
    if (!mounted) return;
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: HudPalette.canvasAlt,
      title: const Text('Encrypted Sync Envelope', style: TextStyle(color: HudPalette.gold)),
      content: SizedBox(width: 560, height: 260, child: SingleChildScrollView(child: SelectableText(envelope, style: const TextStyle(color: Colors.white70, fontSize: 11)))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }
}


class _TreatmentForm extends StatefulWidget {
  const _TreatmentForm({required this.patient, required this.protocols, required this.onSaved});
  final Map<String, dynamic> patient;
  final List<Map<String, dynamic>> protocols;
  final Future<void> Function() onSaved;
  @override
  State<_TreatmentForm> createState() => _TreatmentFormState();
}

class _TreatmentFormState extends State<_TreatmentForm> {
  String protocolId = '';
  final modality = TextEditingController();
  final therapist = TextEditingController();
  final rom = TextEditingController();
  final notes = TextEditingController();
  double vas = 5;
  double recovery = 50;

  @override
  void dispose() {
    modality.dispose(); therapist.dispose(); rom.dispose(); notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final protocolItems = widget.protocols.map((p) => DropdownMenuItem<String>(value: p['id'].toString(), child: Text('${p['name_en']}', overflow: TextOverflow.ellipsis))).toList();
    if (protocolId.isEmpty && protocolItems.isNotEmpty) protocolId = protocolItems.first.value!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('New Treatment Session (Therapist)'),
      const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 10, children: [
        SizedBox(width: 320, child: DropdownButtonFormField<String>(initialValue: protocolId.isEmpty ? null : protocolId, dropdownColor: HudPalette.parchment, style: const TextStyle(color: HudPalette.ink), decoration: const InputDecoration(labelText: 'Protocol'), items: protocolItems, onChanged: (v) => setState(() => protocolId = v ?? ''))),
        SizedBox(width: 220, child: TextField(controller: modality, style: const TextStyle(color: HudPalette.ink), decoration: const InputDecoration(labelText: 'Modality (EMS/IFT/UST/Manual)'))),
        SizedBox(width: 200, child: TextField(controller: therapist, style: const TextStyle(color: HudPalette.ink), decoration: const InputDecoration(labelText: 'Therapist Name'))),
        SizedBox(width: 260, child: TextField(controller: rom, style: const TextStyle(color: HudPalette.ink), decoration: const InputDecoration(labelText: 'ROM / Functional Notes'))),
      ]),
      const SizedBox(height: 10),
      Text('VAS Pain Score: ${vas.toStringAsFixed(0)} / 10', style: const TextStyle(color: HudPalette.ink, fontWeight: FontWeight.w700)),
      Slider(value: vas, min: 0, max: 10, divisions: 10, activeColor: HudPalette.danger, label: vas.toStringAsFixed(0), onChanged: (v) => setState(() => vas = v)),
      Text('Recovery: ${recovery.toStringAsFixed(0)} %', style: const TextStyle(color: HudPalette.ink, fontWeight: FontWeight.w700)),
      Slider(value: recovery, min: 0, max: 100, divisions: 20, activeColor: HudPalette.success, label: '${recovery.toStringAsFixed(0)}%', onChanged: (v) => setState(() => recovery = v)),
      TextField(controller: notes, maxLines: 2, style: const TextStyle(color: HudPalette.ink), decoration: const InputDecoration(labelText: 'Session Notes')),
      const SizedBox(height: 10),
      Row(children: [
        GoldButton(label: 'Save & Complete Session', icon: Icons.check_circle, onPressed: () async {
          await CoreDb.instance.createSession(
            patient: widget.patient,
            protocolId: protocolId,
            modality: modality.text.trim(),
            therapist: therapist.text.trim(),
            vasPain: vas.round(),
            recoveryPercent: recovery.round(),
            romNotes: rom.text.trim(),
            notes: notes.text.trim(),
            completed: true,
          );
          modality.clear(); therapist.clear(); rom.clear(); notes.clear();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Session completed. Billing alert queued (unpaid).')));
          }
          await widget.onSaved();
        }),
        const SizedBox(width: 10),
        HudButton(label: 'Save as Planned', primary: false, icon: Icons.save_outlined, onPressed: () async {
          await CoreDb.instance.createSession(
            patient: widget.patient,
            protocolId: protocolId,
            modality: modality.text.trim(),
            therapist: therapist.text.trim(),
            vasPain: vas.round(),
            recoveryPercent: recovery.round(),
            romNotes: rom.text.trim(),
            notes: notes.text.trim(),
            completed: false,
          );
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Session saved as planned.')));
          await widget.onSaved();
        }),
      ]),
    ]);
  }
}
