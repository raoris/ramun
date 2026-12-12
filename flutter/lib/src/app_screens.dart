// ignore_for_file: deprecated_member_use, use_build_context_synchronously
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config_service.dart';
import 'core_db.dart';
import 'protocol_research.dart';
import 'stark_hud_shell.dart';
import 'update_service.dart';
import '../engine/engine.dart';
import '../engine/json_screen.dart';
import '../stark_shell.dart' show UiShellSpec, ShellNodeSpec;
import '../data_engine.dart';
import '../action_engine.dart';

String _fmtNum(Object? v) {
  final d = (v as num?)?.toDouble() ?? 0;
  return d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(2);
}

class AppScreens extends StatefulWidget {
  const AppScreens({super.key});
  @override
  State<AppScreens> createState() => _AppScreensState();
}

enum ScreenId { dashboard, queue, profile, newPatient, guide, research, ledgers, dues, cashLock }

class _AppScreensState extends State<AppScreens> {
  Map<String, dynamic> config = {};
  List<Map<String, dynamic>> protocols = [];
  EngineConfig _engine = EngineConfig.empty;
  String role = 'admin';
  ScreenId screen = ScreenId.dashboard;
  Map<String, Object?>? selectedPatient;
  String search = '';
  final _searchCtl = TextEditingController();
  bool loaded = false;
  int _tick = 0;
  final _updates = UpdateService.instance;
  bool _autoUpdateStarted = false;
  late final DataEngine _data = DataEngine();
  late final ActionEngine _actions;

  @override
  void initState() {
    super.initState();
    _initEngines();
    _load();
    _autoCheckForUpdate();
  }

  void _initEngines() {
    _data.registerSource('db:dueSessions', (_) => CoreDb.instance.dueSessions());
    _data.registerSource('db:unpaidCompletedSessions', (_) => CoreDb.instance.unpaidCompletedSessions());
    _data.registerSource('db:todayQueue', (_) => CoreDb.instance.todayQueue());
    _data.registerSource('db:allSessions', (_) => CoreDb.instance.allSessions());
    _data.registerMethod('quickPay', (args) async { final row = args['row']; if (row is Map) await _quickPay(Map<String, Object?>.from(row)); return null; });
    _data.registerMethod('collectDue', (args) async { await CoreDb.instance.collectDue(sessionId: (args['id'] ?? '').toString(), amount: (args['amount'] as num?)?.toDouble() ?? 0, discount: (args['discount'] as num?)?.toDouble() ?? 0); _refresh(); return null; });
    _actions = ActionEngine(
      onNavigate: (route, args) => _handleNavRoute(route),
      onToast: (m) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m))); },
      onRefresh: _refresh,
      can: (perm) { if (perm == 'admin') return isAdmin; if (perm == 'money') return canSeeMoney; if (perm == 'clinical') return true; return true; },
      invoke: (name, args) => _data.call(name, args),
    );
  }

  @override
  void dispose() { _searchCtl.dispose(); super.dispose(); }

  Future<void> _load({bool forceRefresh = false}) async {
    final cfg = await StarkConfigService().load(forceRefresh: forceRefresh);
    final engine = await EngineConfig.load();
    final protoRaw = jsonDecode(await rootBundle.loadString('assets/protocols.json')) as List;
    if (!mounted) return;
    setState(() {
      config = cfg;
      _engine = engine;
      protocols = protoRaw.cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      loaded = true;
    });
  }

  void _refresh() => setState(() => _tick++);

  String get roleLabel => role.toUpperCase();
  bool get isAdmin => role == 'admin';
  bool get isReceptionist => role == 'receptionist';
  bool get isTherapist => role == 'therapist';
  bool get canSeeMoney => isAdmin || isReceptionist;
  bool get canSeeProfit => isAdmin;
  String get currency => (config['clinic']?['currency'] ?? '৳').toString();
  double get monthlyTarget => ((config['targets']?['monthlyIncomeTarget'] ?? 150000) as num).toDouble();

  String get screenName {
    switch (screen) {
      case ScreenId.dashboard: return isTherapist ? 'THERAPIST CONSOLE' : (isReceptionist ? 'RECEPTIONIST DASHBOARD' : 'STARK ADMIN CORE');
      case ScreenId.queue: return 'LIVE QUEUE';
      case ScreenId.profile: return 'PATIENT PROFILE & CASE HUB';
      case ScreenId.newPatient: return 'NEW PATIENT';
      case ScreenId.guide: return '125 GUIDE';
      case ScreenId.research: return 'RESEARCH & ANALYTICS';
      case ScreenId.ledgers: return 'FINANCIAL LEDGERS';
      case ScreenId.dues: return 'OUTSTANDING DUES';
      case ScreenId.cashLock: return 'CASH LOCK ARCHIVE';
    }
  }

  UiShellSpec get _shellSpec {
    final header = _engine.shell.header;
    if (header.isEmpty) return UiShellSpec.fallback;
    return UiShellSpec(
      header: header.map((n) => ShellNodeSpec(n.type, Map<String, dynamic>.from(n.props))).toList(),
      showDock: _engine.shell.showDock,
    );
  }

  void _go(ScreenId s, {Map<String, Object?>? patient}) {
    setState(() { screen = s; 
        if (patient != null) {
          selectedPatient = patient;
        } });
  }

  void _back() {
    setState(() {
      if (screen == ScreenId.dashboard) return;
      if (screen == ScreenId.profile || screen == ScreenId.newPatient || screen == ScreenId.guide || screen == ScreenId.research || screen == ScreenId.ledgers || screen == ScreenId.dues || screen == ScreenId.cashLock || screen == ScreenId.queue) {
        screen = ScreenId.dashboard;
      } else {
        screen = ScreenId.dashboard;
      }
    });
  }

  Future<void> _switchRole() async {
    final roles = _engine.roles.isNotEmpty
        ? _engine.roles.map((r) => <String, dynamic>{'id': r.id, 'label': r.label, 'pin': r.pin}).toList()
        : (config['roles'] as List? ?? []).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final picked = await showDialog<String>(context: context, builder: (ctx) {
      String sel = role; final pin = TextEditingController(); String? err;
      return StatefulBuilder(builder: (ctx, setS) => AlertDialog(
        backgroundColor: const Color(0xFF0D1D22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: StarkColors.gold)),
        title: const Text('ROLE ACCESS', style: TextStyle(color: StarkColors.gold, fontWeight: FontWeight.w800)),
        content: SizedBox(width: 320, child: Column(mainAxisSize: MainAxisSize.min, children: [
          ...roles.map((r){ final id=r['id'].toString(); final active=id==sel; return InkWell(onTap: ()=>setS(()=>sel=id), child: Padding(padding: const EdgeInsets.symmetric(vertical:8), child: Row(children:[Icon(active?Icons.radio_button_checked:Icons.radio_button_unchecked,color:StarkColors.cyan), const SizedBox(width:8), Text('ROLE: ${r['label']}', style: const TextStyle(color: StarkColors.text,fontWeight: FontWeight.w700))]))); }),
          const SizedBox(height: 10),
          TextField(controller: pin, obscureText: true, keyboardType: TextInputType.number, style: const TextStyle(color: StarkColors.text), decoration: InputDecoration(labelText: 'PIN for ${sel.toUpperCase()}', labelStyle: const TextStyle(color: StarkColors.muted), errorText: err, filled:true, fillColor: const Color(0xFF08161A), enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF1E4A52))))),
        ])),
        actions: [
          TextButton(onPressed: ()=>Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: StarkColors.muted))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.gold, foregroundColor: Colors.black), onPressed: (){
            final match = roles.firstWhere((r)=>r['id']==sel, orElse: ()=>{});
            if ((match['pin']??'').toString() == pin.text.trim()) {
              Navigator.pop(ctx, sel);
            } else {
              setS(()=>err='Incorrect PIN');
            }
          }, child: const Text('UNLOCK')),
        ],
      ));
    });
    if (picked != null) setState(() { role = picked; screen = ScreenId.dashboard; });
  }

  Future<void> _openMenu() async {
    await showModalBottomSheet<void>(context: context, backgroundColor: const Color(0xFF0D1D22), shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16)), side: BorderSide(color: StarkColors.cyan)), builder: (ctx){
      Widget item(IconData icon, String label, VoidCallback onTap, {Color color = StarkColors.cyan}) => ListTile(leading: Icon(icon, color: color), title: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13)), onTap: (){ Navigator.pop(ctx); onTap(); });
      final nav = _effectiveNav();
      return SafeArea(child: Padding(padding: const EdgeInsets.all(8), child: Column(mainAxisSize: MainAxisSize.min, children: [
        const ListTile(title: Text('QUICK MENU // NAVIGATION', style: TextStyle(color: StarkColors.gold, fontWeight: FontWeight.w900, letterSpacing: 1.2))),
        ...nav.map((n) => item(engineIcon(n.icon), n.label, () => _handleNavRoute(n.route), color: _navColor(n.id))),
      ])));
    });
  }

  List<NavItem> _effectiveNav() {
    final visible = _engine.navigation.where((n) => n.visibleFor(role)).toList();
    if (visible.isNotEmpty) return visible;
    final fallback = <NavItem>[
      const NavItem(id: 'dashboard', label: 'Dashboard / Home', route: 'dashboard', icon: 'dashboard', order: 10),
      const NavItem(id: 'queue', label: "Today's Live Queue", route: 'queue', icon: 'queue', order: 20),
      const NavItem(id: 'guide', label: '125 Guide', route: 'guide', icon: 'book', order: 30),
      if (isAdmin) const NavItem(id: 'research', label: 'Research & Analytics Lab', route: 'research', icon: 'science', order: 40),
      if (canSeeProfit) const NavItem(id: 'ledgers', label: 'Financial Ledgers', route: 'ledgers', icon: 'wallet', order: 50),
      const NavItem(id: 'backup', label: 'Backup (AES-256 / aspcenter)', route: 'action:backup', icon: 'backup', order: 70),
      const NavItem(id: 'restore', label: 'Restore Backup', route: 'action:restore', icon: 'restore', order: 80),
      const NavItem(id: 'otaApp', label: 'Check App Update (Android OTA)', route: 'action:otaApp', icon: 'systemUpdate', order: 100),
      const NavItem(id: 'otaConfig', label: 'Update OTA Config', route: 'action:otaConfig', icon: 'systemUpdateAlt', order: 90),
      const NavItem(id: 'role', label: 'Switch Role / PIN', route: 'action:switchRole', icon: 'switchAccount', order: 110),
    ];
    fallback.sort((a, b) => a.order.compareTo(b.order));
    return fallback;
  }

  Color _navColor(String id) {
    switch (id) {
      case 'research':
      case 'ledgers':
      case 'cashLock':
        return StarkColors.gold;
      case 'otaApp':
      case 'otaConfig':
        return StarkColors.success;
      case 'role':
        return StarkColors.amber;
      default:
        return StarkColors.cyan;
    }
  }

  void _handleNavRoute(String route) {
    if (route.startsWith('action:')) {
      switch (route.substring(7)) {
        case 'backup':
          _backup();
          return;
        case 'restore':
          _restore();
          return;
        case 'otaConfig':
          _refreshOtaConfig();
          return;
        case 'otaApp':
          _checkForUpdate();
          return;
        case 'switchRole':
          _switchRole();
          return;
      }
      return;
    }
    final id = route.startsWith('screen:') ? route.substring(7) : route;
    for (final value in ScreenId.values) {
      if (value.name == id) {
        _go(value);
        return;
      }
    }
  }

  Future<void> _refreshOtaConfig() async {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Checking remote OTA config...')));
    await _load(forceRefresh: true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('OTA config refreshed (signed remote if available).')));
  }

  Future<void> _autoCheckForUpdate() async {
    if (_autoUpdateStarted) return;
    _autoUpdateStarted = true;
    if (!_updates.isAndroid) return;
    await Future<void>.delayed(const Duration(seconds: 3));
    if (!mounted) return;
    final info = await _updates.checkForUpdate();
    if (!mounted || info == null || !info.available) return;
    await _promptUpdate(info);
  }

  Future<void> _checkForUpdate() async {
    if (!_updates.isAndroid) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('App OTA update is available on Android only.')));
      return;
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Checking for app update...')));
    final info = await _updates.checkForUpdate();
    if (!mounted) return;
    if (info == null || info.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Update check failed${info?.error != null ? ': ${info!.error}' : '.'}')));
      return;
    }
    if (!info.available) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Already up to date (build ${info.currentCode}).')));
      return;
    }
    await _promptUpdate(info);
  }

  Future<void> _promptUpdate(UpdateInfo info) async {
    final tag = info.latestTag.isEmpty ? 'v1.0.${info.latestCode}' : info.latestTag;
    final install = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF0D1D22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: StarkColors.success, width: 1.5)),
      title: const Text('OTA UPDATE AVAILABLE', style: TextStyle(color: StarkColors.success, fontWeight: FontWeight.w900, fontSize: 16)),
      content: Text('A new Al-Shefa build $tag is available.\nCurrent build: ${info.currentCode}  →  Latest: ${info.latestCode}\n\nDownload and install now?', style: const TextStyle(color: StarkColors.text, height: 1.4)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('LATER', style: TextStyle(color: StarkColors.muted))),
        ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.success, foregroundColor: Colors.black), onPressed: () => Navigator.pop(ctx, true), child: const Text('UPDATE NOW')),
      ],
    ));
    if (install != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Downloading update...')));
    final status = await _updates.downloadAndInstall();
    if (!mounted) return;
    final message = switch (status) {
      'install_prompted' => 'Update downloaded. Follow the system prompt to install.',
      'up_to_date' => 'Already up to date.',
      _ => 'Update failed: $status',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _backup() async {
    try {
      final enc = await CoreDb.instance.exportEncryptedBackup(password: 'aspcenter');
      final bytes = Uint8List.fromList(utf8.encode(enc));
      final name = 'alshefa_backup_${CoreDb.instance.todayKey()}.alsefa.json';
      await FilePicker.platform.saveFile(dialogTitle: 'Save Encrypted Backup', fileName: name, type: FileType.custom, allowedExtensions: ['json'], bytes: bytes);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Encrypted backup ready (AES-256, key: aspcenter).')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Backup failed: $e'))); }
  }

  Future<void> _restore() async {
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true);
      if (res == null || res.files.single.bytes == null) return;
      final raw = utf8.decode(res.files.single.bytes!);
      final ok = await showDialog<bool>(context: context, builder: (ctx)=>AlertDialog(backgroundColor: const Color(0xFF0D1D22), title: const Text('Restore Backup?', style: TextStyle(color: StarkColors.danger, fontWeight: FontWeight.w800)), content: const Text('This will replace local clinic data with backup data. Continue?', style: TextStyle(color: StarkColors.text)), actions:[TextButton(onPressed: ()=>Navigator.pop(ctx,false), child: const Text('Cancel', style: TextStyle(color: StarkColors.muted))), ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.danger, foregroundColor: Colors.white), onPressed: ()=>Navigator.pop(ctx,true), child: const Text('RESTORE'))]));
      if (ok != true) return;
      final count = await CoreDb.instance.restoreEncryptedBackup(raw, password: 'aspcenter');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Restore complete. Records: $count')));
      _refresh();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Restore failed: $e'))); }
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) return const Scaffold(backgroundColor: StarkColors.bgTop, body: Center(child: CircularProgressIndicator(color: StarkColors.cyan)));
    return FutureBuilder<Map<String,dynamic>>(
      future: CoreDb.instance.dashboardSummary(),
      builder: (context, snap) {
        final summary = snap.data ?? {'cash':0.0,'expense':0.0,'net':0.0,'due':0.0,'todayCount':0,'queueCount':0,'waiting':0,'unpaid':0};
        final telemetry = (summary['unpaid'] ?? 0) > 0 ? TelemetryState.danger : ((summary['waiting'] ?? 0) > 0 ? TelemetryState.waiting : ((summary['todayCount'] ?? 0) > 0 ? TelemetryState.active : TelemetryState.idle));
        return StarkHudShell(
          screenName: screenName,
          roleLabel: roleLabel,
          telemetry: telemetry,
          onHome: () => _go(ScreenId.dashboard),
          onBack: _back,
          onMenu: _openMenu,
          shellSpec: _shellSpec,
          themeColor: (name, fb) => _engine.theme.color(name),
          body: _body(summary),
        );
      },
    );
  }

  Widget _body(Map<String,dynamic> summary) {
    switch (screen) {
      case ScreenId.dashboard: return _dashboardRoute(summary);
      case ScreenId.queue: return _jsonPage('queue', _queueScreen, summary);
      case ScreenId.profile: return _jsonPage('profile', _profileScreen, summary);
      case ScreenId.newPatient: return _jsonPage('newPatient', _newPatientScreen, summary);
      case ScreenId.guide: return _jsonPage('guide', _guideScreen, summary);
      case ScreenId.research: return canSeeProfit ? _jsonPage('research', _researchScreen, summary) : _blocked();
      case ScreenId.ledgers: return canSeeProfit ? _jsonPage('ledgers', _ledgersScreen, summary) : _blocked();
      case ScreenId.dues: return canSeeMoney ? _duesRoute() : _blocked();
      case ScreenId.cashLock: return canSeeProfit ? _jsonPage('cashLock', () => _cashLockScreen(summary), summary) : _blocked();
    }
  }

  Widget _jsonPage(String id, Widget Function() fallback, Map<String,dynamic> summary) {
    final spec = _engine.screens[id];
    if (spec == null) return fallback();
    return JsonScreen(
      key: ValueKey('json_${id}_$_tick'),
      spec: spec,
      theme: _engine.theme,
      data: {'currency': currency, 'role': role},
      dataSource: _jsonDataSource,
      onMethod: _jsonMethod,
      onNavigate: (route, _) => _handleNavRoute(route),
      customBuilders: _pageBuilders(summary),
    );
  }

  Map<String, JsonCustomBuilder> _pageBuilders(Map<String,dynamic> summary) => {
    'queueScreen': (_, __, ___, ____) => _queueScreen(),
    'profileView': (_, __, ___, ____) => _profileScreen(),
    'newPatientForm': (_, __, ___, ____) => _newPatientScreen(),
    'guideScreen': (_, __, ___, ____) => _guideScreen(),
    'researchScreen': (_, __, ___, ____) => _researchScreen(),
    'ledgersIncome': (_, __, ___, ____) => _ledgersIncome(),
    'ledgersExpense': (_, __, ___, ____) => _ledgersExpense(),
    'ledgersActions': (_, __, ___, ____) => _ledgersActions(),
    'cashLockCard': (_, __, ___, ____) => _cashLockCard(summary),
    'cashLockArchive': (_, __, ___, ____) => _cashLockArchive(),
  };

  Widget _guideScreen() => ProtocolGuideScreen(protocols: protocols, onChanged: () async { _refresh(); });
  Widget _researchScreen() => const ResearchExportScreen();

  Widget _blocked() => const Center(child: Text('Access restricted for this role.', style: TextStyle(color: StarkColors.danger, fontWeight: FontWeight.w700)));

  Widget _roleSwitchBar() {
    return InkWell(onTap: _switchRole, child: HudCard(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), borderColor: StarkColors.gold, child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.badge_outlined, color: StarkColors.gold, size: 16), const SizedBox(width: 8), Text('ROLE: $roleLabel ▾', style: const TextStyle(color: StarkColors.gold, fontSize: 11, fontWeight: FontWeight.w800))])));
  }

  // ---------------- DASHBOARD (JSON-driven) ----------------
  Widget _dashboardRoute(Map<String,dynamic> summary) {
    final id = isTherapist ? 'dashboard.therapist' : (isReceptionist ? 'dashboard.receptionist' : 'dashboard.admin');
    final spec = _engine.screens[id];
    if (spec == null) {
      return isTherapist ? _therapistDashboard(summary) : (isReceptionist ? _receptionistDashboard(summary) : _adminDashboard(summary));
    }
    return JsonScreen(
      key: ValueKey('json_${id}_$_tick'),
      spec: spec,
      theme: _engine.theme,
      data: {'currency': currency, 'role': role},
      dataSource: _jsonDataSource,
      onMethod: _jsonMethod,
      onNavigate: (route, _) => _handleNavRoute(route),
      customBuilders: _dashboardBuilders(summary),
    );
  }

  Map<String, JsonCustomBuilder> _dashboardBuilders(Map<String,dynamic> summary) => {
    'roleSwitch': (_, __, ___, ____) => Row(children: [const Expanded(child: SizedBox()), _roleSwitchBar()]),
    'unsettledAlert': (_, __, ___, ____) => _unsettledAlert(),
    'financeCards': (_, __, ___, ____) => _financeCards(summary),
    'coreRow': (_, __, ___, ____) => _coreRow(summary),
    'rushExpense': (_, __, ___, ____) => _rushHourAndExpense(),
    'receptionistMetrics': (_, __, ___, ____) => _receptionistMetrics(summary),
    'therapistMetrics': (_, __, ___, ____) => _therapistMetrics(summary),
    'treatedList': (_, __, ___, ____) => _todayTreatedList(showPay: !isTherapist, therapistMode: isTherapist),
    'bottomActions': (_, __, ___, ____) => _bottomActions(showExpense: !isReceptionist),
    'therapistNote': (_, __, ___, ____) => _therapistNote(),
  };

  // ---------------- ADMIN DASHBOARD ----------------
  Widget _adminDashboard(Map<String,dynamic> summary) {
    return ListView(children: [
      Row(children: [Expanded(child: const SizedBox()), _roleSwitchBar()]),
      const SizedBox(height: 8),
      _unsettledAlert(),
      const SizedBox(height: 8),
      _financeCards(summary),
      const SizedBox(height: 10),
      _coreRow(summary),
      const SizedBox(height: 10),
      _rushHourAndExpense(),
      const SizedBox(height: 10),
      _todayTreatedList(showPay: true),
      const SizedBox(height: 10),
      _bottomActions(),
      const SizedBox(height: 14),
    ]);
  }

  Widget _receptionistDashboard(Map<String,dynamic> summary) {
    return ListView(children: [
      Row(children: [Expanded(child: const SizedBox()), _roleSwitchBar()]),
      const SizedBox(height: 8),
      _unsettledAlert(),
      const SizedBox(height: 8),
      _receptionistMetrics(summary),
      const SizedBox(height: 10),
      _todayTreatedList(showPay: true),
      const SizedBox(height: 10),
      _bottomActions(showExpense: false),
      const SizedBox(height: 14),
    ]);
  }

  Widget _receptionistMetrics(Map<String,dynamic> summary) {
    return Wrap(spacing: 10, runSpacing: 10, children: [
      SizedBox(width: 180, child: HudMetricCard(label: "TODAY'S CASH", value: '$currency${_fmtNum(summary['cash'])}', color: StarkColors.success, icon: Icons.payments_outlined, onTap: ()=>_go(ScreenId.ledgers))),
      SizedBox(width: 180, child: HudMetricCard(label: 'TOTAL DUE', value: '$currency${_fmtNum(summary['due'])}', color: StarkColors.danger, icon: Icons.warning_amber_rounded, onTap: ()=>_go(ScreenId.dues))),
      SizedBox(width: 180, child: HudMetricCard(label: "TODAY'S QUEUE", value: '${summary['queueCount'] ?? 0}', color: StarkColors.gold, icon: Icons.queue_rounded, onTap: ()=>_go(ScreenId.queue))),
    ]);
  }

  Widget _therapistDashboard(Map<String,dynamic> summary) {
    return ListView(children: [
      Row(children: [Expanded(child: const SizedBox()), _roleSwitchBar()]),
      const SizedBox(height: 8),
      _therapistMetrics(summary),
      const SizedBox(height: 10),
      _todayTreatedList(showPay: false, therapistMode: true),
      const SizedBox(height: 10),
      _therapistNote(),
      const SizedBox(height: 14),
    ]);
  }

  Widget _therapistMetrics(Map<String,dynamic> summary) {
    return Wrap(spacing: 10, runSpacing: 10, children: [
      SizedBox(width: 200, child: HudMetricCard(label: "TODAY'S PATIENTS", value: '${summary['todayCount'] ?? 0}', color: StarkColors.gold, icon: Icons.monitor_heart_outlined, onTap: ()=>_go(ScreenId.queue))),
      SizedBox(width: 200, child: HudMetricCard(label: "QUEUE WAITING", value: '${summary['waiting'] ?? 0}', color: StarkColors.cyan, icon: Icons.people_outline, onTap: ()=>_go(ScreenId.queue))),
    ]);
  }

  Widget _therapistNote() {
    return HudCard(borderColor: StarkColors.cyan, child: Row(children: [
      const Icon(Icons.info_outline, color: StarkColors.cyan),
      const SizedBox(width: 8),
      const Expanded(child: Text('Therapist mode: billing/money hidden. Complete sessions from patient profile.', style: TextStyle(color: StarkColors.text, fontSize: 12))),
      OutlinedButton(onPressed: ()=>_go(ScreenId.guide), style: OutlinedButton.styleFrom(foregroundColor: StarkColors.gold, side: const BorderSide(color: StarkColors.gold)), child: const Text('⚡ 125 GUIDE'))
    ]));
  }

  Widget _unsettledAlert() {
    return FutureBuilder<List<Map<String,Object?>>>(
      future: CoreDb.instance.unpaidCompletedSessions(),
      builder: (context, snap) {
        final rows = snap.data ?? [];
        if (rows.isEmpty) return const SizedBox.shrink();
        final first = rows.first;
        return TweenAnimationBuilder<double>(tween: Tween(begin: 0.3, end: 1), duration: const Duration(milliseconds: 700), curve: Curves.easeInOut, builder: (context, v, _) {
          return Opacity(opacity: 0.55 + 0.45*v, child: HudCard(borderColor: StarkColors.danger, glow: true, color: const Color(0x33FF3B30), child: Row(children: [
            const Icon(Icons.warning_amber_rounded, color: StarkColors.danger),
            const SizedBox(width: 10),
            Expanded(child: Text('⚠ UNSETTLED BILL ALERT • DUE: $currency${_fmtNum(first['due_amount'])} (${first['patient_code']} ${first['patient_name']}) | COLLECT PAYMENT →', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700))),
          ])));
        });
      },
    );
  }

  Widget _financeCards(Map<String,dynamic> summary) {
    final monthCash = (summary['monthCash'] as num?)?.toDouble() ?? (summary['cash'] as num?)?.toDouble() ?? 0;
    final target = monthlyTarget <= 0 ? 1 : monthlyTarget;
    final progress = (monthCash / target).clamp(0.0, 1.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      LayoutBuilder(builder: (context, c) {
        final gap = 6.0;
        final cardW = ((c.maxWidth - (gap * 3)) / 4).clamp(72.0, 220.0);
        return Row(children: [
          SizedBox(width: cardW, child: HudMetricCard(label: "TODAY'S CASH", value: '$currency${_fmtNum(summary['cash'])}', color: StarkColors.cyan, icon: Icons.payments_outlined, onTap: ()=>_go(ScreenId.ledgers))),
          SizedBox(width: gap),
          SizedBox(width: cardW, child: HudMetricCard(label: "TODAY'S EXPENSE", value: '$currency${_fmtNum(summary['expense'])}', color: StarkColors.gold, icon: Icons.money_off_csred_outlined, onTap: ()=>_go(ScreenId.ledgers))),
          SizedBox(width: gap),
          SizedBox(width: cardW, child: HudMetricCard(label: 'NET PROFIT', value: '$currency${_fmtNum(summary['net'])}', color: StarkColors.success, icon: Icons.show_chart_rounded, onTap: ()=>_go(ScreenId.ledgers))),
          SizedBox(width: gap),
          SizedBox(width: cardW, child: HudMetricCard(label: 'TOTAL DUE', value: '$currency${_fmtNum(summary['due'])}', color: const Color(0xFFFF5252), icon: Icons.warning_amber_rounded, onTap: ()=>_go(ScreenId.dues))),
        ]);
      }),
      const SizedBox(height: 10),
      HudCard(padding: const EdgeInsets.all(10), borderColor: StarkColors.gold.withOpacity(0.5), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('DECEMBER TARGET: $currency${_fmtNum(monthlyTarget)} | COLLECTED: $currency${_fmtNum(monthCash)} (${(progress*100).toStringAsFixed(0)}%) | REMAINING DUE: $currency${_fmtNum((monthlyTarget-monthCash).clamp(0, monthlyTarget))}', style: const TextStyle(color: Color(0xFFCFD8DC), fontSize: 9, fontWeight: FontWeight.w500))),
        const SizedBox(height: 8),
        ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: progress, minHeight: 10, backgroundColor: const Color(0xFF183238), valueColor: const AlwaysStoppedAnimation<Color>(StarkColors.gold))),
      ])),
    ]);
  }

  Widget _coreRow(Map<String,dynamic> summary) {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth > 760;
      final left = HudCard(borderColor: StarkColors.cyan, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const HudSectionTitle('HOLOGRAPHIC BIOMETRIC SCANNER'),
        const SizedBox(height: 8),
        SizedBox(height: 180, child: CustomPaint(painter: _BodyScanPainter(), child: const SizedBox.expand())),
        const SizedBox(height: 6),
        const Text('Pain map: lumbar/shoulder/knee hotspots (live from sessions).', style: TextStyle(color: StarkColors.muted, fontSize: 10)),
      ]));
      final right = HudCard(borderColor: StarkColors.gold, child: Column(children: [
        const HudSectionTitle('ARC REACTOR // CAPACITY', color: StarkColors.gold),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: ()=>_go(ScreenId.queue),
          child: Container(width: 150, height: 150, decoration: BoxDecoration(shape: BoxShape.circle, gradient: const RadialGradient(colors:[Color(0x5533F6FF), Color(0x1100E5FF), Color(0x00000000)]), border: Border.all(color: StarkColors.cyan.withOpacity(0.5), width:2), boxShadow:[BoxShadow(color: StarkColors.cyan.withOpacity(0.25), blurRadius: 20)]), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${summary['todayCount'] ?? 0}', style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text("TODAY'S\nPATIENTS", textAlign: TextAlign.center, style: TextStyle(color: StarkColors.gold, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
          ])),
        ),
        const SizedBox(height: 10),
        Text('QUEUE: ${summary['queueCount'] ?? 0}  •  WAITING: ${summary['waiting'] ?? 0}', style: const TextStyle(color: StarkColors.muted, fontSize: 10, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        const Text('Tap reactor to open Today\'s Live Queue', style: TextStyle(color: StarkColors.muted, fontSize: 9)),
      ]));
      if (wide) return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: left), const SizedBox(width: 10), Expanded(child: right)]);
      return Column(children: [left, const SizedBox(height: 10), right]);
    });
  }

  Widget _rushHourAndExpense() {
    return LayoutBuilder(builder: (context,c){
      final wide = c.maxWidth > 760;
      final rush = HudCard(borderColor: StarkColors.cyan, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const HudSectionTitle('RUSH-HOUR RADAR (10:00 AM - 8:00 PM)'),
        const SizedBox(height: 8),
        SizedBox(height: 120, child: FutureBuilder<Map<int,int>>(future: CoreDb.instance.rushHourBuckets(), builder: (context, snap){
          final m = snap.data ?? {for (var h=10; h<=20; h++) h:0};
          return CustomPaint(painter: _RushPainter(m), child: const SizedBox.expand());
        })),
      ]));
      final exp = HudCard(borderColor: StarkColors.amber, child: FutureBuilder<List<Map<String,Object?>>>(
        future: CoreDb.instance.todayExpenses(),
        builder: (context, snap){
          final rows = snap.data ?? [];
          final total = rows.fold<double>(0, (a,r)=>a+((r['amount'] as num?)?.toDouble() ?? 0));
          final text = rows.isEmpty ? 'No expenses today.' : rows.take(2).map((r)=>'${r['title']} $currency${_fmtNum(r['amount'])}').join(' • ');
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const HudSectionTitle('TODAY\'S EXPENSE SUMMARY', color: StarkColors.amber),
            const SizedBox(height: 10),
            Text('$currency${_fmtNum(total)}', style: const TextStyle(color: StarkColors.amber, fontSize: 24, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: StarkColors.muted, fontSize: 11)),
          ]);
        },
      ));
      if (wide) return Row(children: [Expanded(flex: 3, child: rush), const SizedBox(width: 10), Expanded(flex: 2, child: exp)]);
      return Column(children:[rush, const SizedBox(height:10), exp]);
    });
  }

  Widget _todayTreatedList({required bool showPay, bool therapistMode = false}) {
    return HudCard(borderColor: StarkColors.cyan, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > 520;
        final searchField = TextField(controller: _searchCtl, onChanged: (v)=>setState(()=>search=v), style: const TextStyle(color: StarkColors.text, fontSize: 12), decoration: InputDecoration(hintText: '🔍 Search ID / Name / Phone...', hintStyle: const TextStyle(color: StarkColors.muted, fontSize: 11), isDense: true, filled: true, fillColor: const Color(0xFF08161A), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF1E4A52))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: StarkColors.cyan))));
        if (wide) {
          return Row(children: [const Expanded(child: HudSectionTitle("TODAY'S TREATED PATIENTS")), SizedBox(width: 280, child: searchField)]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const HudSectionTitle("TODAY'S TREATED PATIENTS"), const SizedBox(height: 8), searchField]);
      }),
      const SizedBox(height: 10),
      FutureBuilder<List<Map<String,Object?>>>(future: CoreDb.instance.allSessions(), builder: (context, snap){
        final rows = (snap.data ?? []).where((r)=>(r['completed'] as int? ?? 0)==1).toList();
        return FutureBuilder<List<Map<String,Object?>>>(future: CoreDb.instance.followUpCandidates(), builder: (context, fSnap){
          final followIds = (fSnap.data ?? []).map((e)=>e['id'].toString()).toSet();
          final q = search.trim().toLowerCase();
          final filtered = rows.where((r){
            if (q.isEmpty) return true;
            final hay = '${r['patient_code']} ${r['patient_name']} ${r['phone']} ${r['diagnosis']}'.toLowerCase();
            return hay.contains(q);
          }).take(50).toList();
          if (filtered.isEmpty) return const Padding(padding: EdgeInsets.all(16), child: Text('No treated patients found.', style: TextStyle(color: StarkColors.muted)));
          return SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(
            headingRowHeight: 34, dataRowMinHeight: 40, dataRowMaxHeight: 56,
            headingTextStyle: const TextStyle(color: StarkColors.cyan, fontSize: 10, fontWeight: FontWeight.w800),
            dataTextStyle: const TextStyle(color: StarkColors.text, fontSize: 11),
            columns: [
              const DataColumn(label: Text('ID')),
              const DataColumn(label: Text('PATIENT & PHONE')),
              const DataColumn(label: Text('THERAPY & SESS')),
              const DataColumn(label: Text('TIME AM/PM')),
              if (!therapistMode) const DataColumn(label: Text('BILL')),
              if (!therapistMode) const DataColumn(label: Text('PAID')),
              if (!therapistMode) const DataColumn(label: Text('DUE')),
              const DataColumn(label: Text('STATUS')),
              if (showPay && !therapistMode) const DataColumn(label: Text('ACTION')),
            ],
            rows: filtered.map((r){
              final due = (r['due_amount'] as num).toDouble();
              final paid = (r['paid_amount'] as num).toDouble();
              final bill = (r['bill_amount'] as num).toDouble();
              final follow = followIds.contains(r['patient_id'].toString());
              return DataRow(onSelectChanged: (_) async { final p = await CoreDb.instance.getPatient(r['patient_id'].toString()); if (p!=null) _go(ScreenId.profile, patient:p); }, cells: [
                DataCell(Text((r['patient_code']??'').toString(), style: const TextStyle(color: StarkColors.gold, fontWeight: FontWeight.w700))),
                DataCell(Text('${r['patient_name']}\n${r['phone']}', style: const TextStyle(fontSize: 10))),
                DataCell(Text('${r['diagnosis']}\nSess #${r['session_no']}', style: const TextStyle(fontSize: 10))),
                DataCell(Text('${r['session_date']}\n${r['session_time']}', style: const TextStyle(fontSize: 10))),
                if (!therapistMode) DataCell(Text('$currency${_fmtNum(bill)}')),
                if (!therapistMode) DataCell(Text('$currency${_fmtNum(paid)}', style: const TextStyle(color: StarkColors.success))),
                if (!therapistMode) DataCell(Text('$currency${_fmtNum(due)}', style: TextStyle(color: due>0 ? StarkColors.danger : StarkColors.success, fontWeight: FontWeight.w700))),
                DataCell(Row(children:[if(follow) _badge('FOLLOW-UP', StarkColors.amber), if(due>0) Padding(padding: const EdgeInsets.only(left:4), child:_badge('DUE', StarkColors.danger)), if(due<=0) _badge('PAID', StarkColors.success)])),
                if (showPay && !therapistMode) DataCell(due>0 ? OutlinedButton(onPressed: ()=>_quickPay(r), style: OutlinedButton.styleFrom(foregroundColor: StarkColors.gold, side: const BorderSide(color: StarkColors.gold), padding: const EdgeInsets.symmetric(horizontal:10, vertical:6)), child: const Text('৳ Pay', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))) : const Text('-', style: TextStyle(color: StarkColors.muted))),
              ]);
            }).toList(),
          ));
        });
      }),
    ]));
  }

  Widget _badge(String text, Color c) => Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3), decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: c.withOpacity(0.7)), color: c.withOpacity(0.12)), child: Text(text, style: TextStyle(color: c, fontSize: 8, fontWeight: FontWeight.w800)));

  Future<void> _quickPay(Map<String,Object?> row) async {
    final due = (row['due_amount'] as num).toDouble();
    final amount = TextEditingController(text: due.toStringAsFixed(0));
    final discount = TextEditingController(text: '0');
    await showDialog<void>(context: context, builder: (ctx)=>AlertDialog(
      backgroundColor: const Color(0xFF0D1D22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: StarkColors.gold)),
      title: Text('COLLECT PAYMENT • ${row['patient_code']}', style: const TextStyle(color: StarkColors.gold, fontWeight: FontWeight.w800, fontSize: 14)),
      content: SizedBox(width: 320, child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('${row['patient_name']} • Due $currency${_fmtNum(due)}', style: const TextStyle(color: StarkColors.text)),
        const SizedBox(height: 10),
        _numField(amount, 'Amount ($currency)'),
        const SizedBox(height: 8),
        _numField(discount, 'Discount ($currency)'),
      ])),
      actions: [
        TextButton(onPressed: ()=>Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: StarkColors.muted))),
        ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.success, foregroundColor: Colors.black), onPressed: () async {
          await CoreDb.instance.collectDue(sessionId: row['id'].toString(), amount: double.tryParse(amount.text.trim()) ?? 0, discount: double.tryParse(discount.text.trim()) ?? 0);
          if (ctx.mounted) Navigator.pop(ctx);
          _refresh();
        }, child: const Text('COLLECT')),
      ],
    ));
  }

  Widget _numField(TextEditingController c, String label) => TextField(controller: c, keyboardType: TextInputType.number, style: const TextStyle(color: StarkColors.text), decoration: InputDecoration(labelText: label, labelStyle: const TextStyle(color: StarkColors.muted), filled: true, fillColor: const Color(0xFF08161A), enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF1E4A52))), focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: StarkColors.cyan))));

  Widget _bottomActions({bool showExpense = true}) {
    return Row(children: [
      Expanded(child: _actionBtn('+ NEW PATIENT', StarkColors.cyan, () => _go(ScreenId.newPatient))),
      const SizedBox(width: 8),
      Expanded(child: _actionBtn('⚡ 125 GUIDE', StarkColors.gold, () => _go(ScreenId.guide))),
      const SizedBox(width: 8),
      Expanded(child: (showExpense && isAdmin) ? _actionBtn('+ ADD EXPENSE', StarkColors.gold, _addExpenseDialog) : _actionBtn('+ ADD EXPENSE', StarkColors.gold.withOpacity(0.35), () {})),
    ]);
  }

  Widget _actionBtn(String label, Color color, VoidCallback onTap) {
    return InkWell(onTap: onTap, borderRadius: BorderRadius.circular(6), child: Container(height: 36, alignment: Alignment.center, decoration: BoxDecoration(color: StarkColors.panel, borderRadius: BorderRadius.circular(6), border: Border.all(color: color, width: 1.5)), child: Text(label, textAlign: TextAlign.center, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.4))));
  }



  Future<void> _addExpenseDialog() async {
    final title = TextEditingController();
    final category = TextEditingController(text: 'General');
    final amount = TextEditingController();
    final notes = TextEditingController();
    await showDialog<void>(context: context, builder: (ctx)=>AlertDialog(
      backgroundColor: const Color(0xFF0D1D22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: StarkColors.amber)),
      title: const Text('+ ADD EXPENSE', style: TextStyle(color: StarkColors.amber, fontWeight: FontWeight.w900)),
      content: SizedBox(width: 340, child: Column(mainAxisSize: MainAxisSize.min, children: [
        _field(title,'Title'), const SizedBox(height:8), _field(category,'Category'), const SizedBox(height:8), _numField(amount,'Amount ($currency)'), const SizedBox(height:8), _field(notes,'Notes', maxLines:2),
      ])),
      actions: [
        TextButton(onPressed: ()=>Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: StarkColors.muted))),
        ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.amber, foregroundColor: Colors.black), onPressed: () async {
          final a = double.tryParse(amount.text.trim()) ?? 0;
          if (title.text.trim().isEmpty || a <= 0) return;
          await CoreDb.instance.addExpense(title: title.text, category: category.text, amount: a, notes: notes.text);
          if (ctx.mounted) Navigator.pop(ctx);
          _refresh();
        }, child: const Text('SAVE')),
      ],
    ));
  }

  Widget _field(TextEditingController c, String label, {int maxLines=1}) => TextField(controller:c, maxLines:maxLines, style: const TextStyle(color:StarkColors.text), decoration: InputDecoration(labelText: label, labelStyle: const TextStyle(color: StarkColors.muted), filled:true, fillColor: const Color(0xFF08161A), enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF1E4A52))), focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: StarkColors.cyan))));

  // ---------------- NEW PATIENT ----------------
  Widget _newPatientScreen() {
    return _NewPatientForm(currency: currency, protocols: protocols, onSaved: (p) async {
      if (!mounted) return;
      await showDialog<void>(context: context, barrierDismissible: false, builder: (ctx)=>AlertDialog(
        backgroundColor: const Color(0xFF0D1D22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: StarkColors.success, width: 1.5)),
        title: const Text('PATIENT SAVED SUCCESSFULLY', style: TextStyle(color: StarkColors.success, fontWeight: FontWeight.w900, fontSize: 16)),
        content: Text('${p['patient_code']} • ${p['name']}\nProfile is ready.', style: const TextStyle(color: StarkColors.text)),
        actions: [
          TextButton(onPressed: (){ Navigator.pop(ctx); _go(ScreenId.dashboard); }, child: const Text('Close', style: TextStyle(color: StarkColors.muted))),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.gold, foregroundColor: Colors.black), onPressed: (){ Navigator.pop(ctx); _go(ScreenId.profile, patient: p); }, child: const Text('OPEN PATIENT PROFILE')),
        ],
      ));
      _refresh();
    });
  }

  // ---------------- QUEUE ----------------
  Widget _queueScreen() {
    return Column(children: [
      Row(children: [
        const Expanded(child: HudSectionTitle("TODAY'S LIVE SERIAL / QUEUE", color: StarkColors.gold)),
        if (!isTherapist) OutlinedButton.icon(onPressed: _addToQueueDialog, icon: const Icon(Icons.add, size:16), label: const Text('ADD EXISTING PATIENT'), style: OutlinedButton.styleFrom(foregroundColor: StarkColors.cyan, side: const BorderSide(color: StarkColors.cyan))),
      ]),
      const SizedBox(height: 10),
      Expanded(child: FutureBuilder<List<Map<String,Object?>>>(future: CoreDb.instance.todayQueue(), builder: (context, snap){
        final rows = snap.data ?? [];
        if (rows.isEmpty) return const Center(child: Text('No patients in queue today.', style: TextStyle(color: StarkColors.muted)));
        return ListView.separated(itemCount: rows.length, separatorBuilder: (_,__)=>const SizedBox(height:8), itemBuilder: (context,i){
          final r = rows[i];
          final status = (r['status']??'waiting').toString();
          final color = status=='done' ? StarkColors.success : (status=='in_treatment' ? StarkColors.cyan : StarkColors.gold);
          return HudCard(borderColor: color.withOpacity(0.6), child: Row(children:[
            CircleAvatar(backgroundColor: color.withOpacity(0.15), child: Text('${i+1}', style: TextStyle(color: color, fontWeight: FontWeight.w900))),
            const SizedBox(width: 10),
            Expanded(child: InkWell(onTap: () async { final p = await CoreDb.instance.getPatient(r['patient_id'].toString()); if (p!=null) _go(ScreenId.profile, patient:p); }, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children:[
              Text('${r['patient_name']}  •  ${r['patient_code']}', style: const TextStyle(color: StarkColors.text, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('${r['visit_time']}  •  ${status.toUpperCase()}', style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
            ]))),
            if (!isTherapist) Wrap(spacing: 6, children: [
              _smallBtn('START', StarkColors.cyan, () async { await CoreDb.instance.updateQueueStatus(r['id'].toString(),'in_treatment'); _refresh(); }),
              _smallBtn('DONE', StarkColors.success, () async { await CoreDb.instance.updateQueueStatus(r['id'].toString(),'done'); _refresh(); }),
            ]),
          ]));
        });
      })),
    ]);
  }

  Widget _smallBtn(String label, Color c, VoidCallback onTap) => OutlinedButton(onPressed: onTap, style: OutlinedButton.styleFrom(foregroundColor: c, side: BorderSide(color:c.withOpacity(0.8)), padding: const EdgeInsets.symmetric(horizontal:10, vertical: 8), minimumSize: const Size(0,32)), child: Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)));

  Future<void> _addToQueueDialog() async {
    final patients = await CoreDb.instance.listPatients();
    if (patients.isEmpty) return;
    String? selected = patients.first['id']?.toString();
    await showDialog<void>(context: context, builder: (ctx)=>StatefulBuilder(builder: (ctx,setS)=>AlertDialog(
      backgroundColor: const Color(0xFF0D1D22),
      title: const Text('ADD TO TODAY\'S QUEUE', style: TextStyle(color: StarkColors.gold, fontWeight: FontWeight.w800)),
      content: DropdownButtonFormField<String>(value: selected, dropdownColor: const Color(0xFF0D1D22), style: const TextStyle(color: StarkColors.text), items: patients.map((p)=>DropdownMenuItem(value:p['id'].toString(), child: Text('${p['patient_code']} • ${p['name']}', overflow: TextOverflow.ellipsis))).toList(), onChanged:(v)=>setS(()=>selected=v), decoration: const InputDecoration(labelText:'Patient', labelStyle: TextStyle(color: StarkColors.muted))),
      actions: [TextButton(onPressed: ()=>Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: StarkColors.muted))), ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.gold, foregroundColor: Colors.black), onPressed: () async { final p=patients.firstWhere((e)=>e['id'].toString()==selected); await CoreDb.instance.addToQueue(p); if(ctx.mounted) Navigator.pop(ctx); _refresh(); }, child: const Text('ADD'))],
    )));
  }

  // ---------------- PROFILE ----------------
  Widget _profileScreen() {
    final p = selectedPatient;
    if (p == null) return const Center(child: Text('No patient selected.', style: TextStyle(color: StarkColors.muted)));
    return _ProfileView(
      key: ValueKey('${p['id']}_$_tick'),
      patient: p,
      isTherapist: isTherapist,
      canSeeMoney: canSeeMoney,
      currency: currency,
      protocols: protocols,
      onChanged: () async { _refresh(); },
      onBackToDashboard: () => _go(ScreenId.dashboard),
    );
  }

  // ---------------- LEDGERS ----------------
  Widget _ledgersScreen() {
    return ListView(children: [
      const HudSectionTitle('INCOME / EXPENSE LEDGERS', color: StarkColors.gold),
      const SizedBox(height: 10),
      _ledgersIncome(),
      const SizedBox(height: 10),
      _ledgersExpense(),
      const SizedBox(height: 10),
      _ledgersActions(),
    ]);
  }

  Widget _ledgersIncome() {
    return FutureBuilder<List<Map<String,Object?>>>(future: CoreDb.instance.allSessions(), builder: (context, snap){
      final rows = snap.data ?? [];
      final income = rows.where((r)=> ((r['paid_amount'] as num?)?.toDouble() ?? 0) > 0).toList();
      return HudCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('INCOME (SESSION PAYMENTS)', style: TextStyle(color: StarkColors.success, fontWeight: FontWeight.w800, fontSize: 12)),
        const SizedBox(height: 8),
        ...income.take(100).map((r)=>_ledgerRow('${r['session_date']}  ${r['patient_code']} ${r['patient_name']}', '+$currency${_fmtNum(r['paid_amount'])}', StarkColors.success)),
        if (income.isEmpty) const Text('No income records.', style: TextStyle(color: StarkColors.muted)),
      ]));
    });
  }

  Widget _ledgersExpense() {
    return FutureBuilder<List<Map<String,Object?>>>(future: CoreDb.instance.allExpenses(), builder: (context, snap){
      final rows = snap.data ?? [];
      return HudCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('EXPENSES', style: TextStyle(color: StarkColors.danger, fontWeight: FontWeight.w800, fontSize: 12)),
        const SizedBox(height: 8),
        ...rows.take(100).map((r)=>_ledgerRow('${r['expense_date']}  ${r['title']} (${r['category']})', '-$currency${_fmtNum(r['amount'])}', StarkColors.danger)),
        if (rows.isEmpty) const Text('No expense records.', style: TextStyle(color: StarkColors.muted)),
      ]));
    });
  }

  Widget _ledgersActions() {
    return Wrap(spacing: 10, children: [
      _actionBtn('RESEARCH EXPORT', StarkColors.gold, ()=>_go(ScreenId.research)),
      _actionBtn('CASH LOCK ARCHIVE', StarkColors.cyan, ()=>_go(ScreenId.cashLock)),
    ]);
  }

  Widget _ledgerRow(String left, String right, Color c) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children:[Expanded(child: Text(left, style: const TextStyle(color: StarkColors.text, fontSize: 11))), Text(right, style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 11))]));

  // ---------------- DUES ----------------
  Widget _duesRoute() {
    final spec = _engine.screens['dues'];
    if (spec == null) return _duesScreen();
    return JsonScreen(
      key: ValueKey('json_dues_$_tick'),
      spec: spec,
      theme: _engine.theme,
      data: {'currency': currency, 'role': role},
      dataSource: _jsonDataSource,
      onMethod: _jsonMethod,
      onNavigate: (route, _) => _handleNavRoute(route),
    );
  }

  Future<List<Map<String, Object?>>> _jsonDataSource(String source) async {
    return _data.read(source);
  }

  Future<void> _jsonMethod(String name, Map<String, dynamic> args) async {
    await _actions.run(ActionSpec(type: 'method', params: {'name': name, 'args': args}), {
      'state': {'role': role, 'screen': screen.name},
    });
  }

  Widget _duesScreen() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const HudSectionTitle('OUTSTANDING DUES LIST', color: StarkColors.danger),
      const SizedBox(height: 10),
      Expanded(child: FutureBuilder<List<Map<String,Object?>>>(future: CoreDb.instance.dueSessions(), builder: (context, snap){
        final rows = snap.data ?? [];
        if (rows.isEmpty) return const Center(child: Text('No outstanding dues.', style: TextStyle(color: StarkColors.success)));
        return ListView.separated(itemCount: rows.length, separatorBuilder: (_,__)=>const SizedBox(height:8), itemBuilder: (context,i){
          final r = rows[i];
          return HudCard(borderColor: StarkColors.danger.withOpacity(0.6), child: Row(children:[
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children:[
              Text('${r['patient_code']} • ${r['patient_name']}', style: const TextStyle(color: StarkColors.text, fontWeight: FontWeight.w800)),
              Text('${r['diagnosis']} • Sess #${r['session_no']} • ${r['session_date']} ${r['session_time']}', style: const TextStyle(color: StarkColors.muted, fontSize: 10)),
            ])),
            Text('$currency${_fmtNum(r['due_amount'])}', style: const TextStyle(color: StarkColors.danger, fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(width: 10),
            OutlinedButton(onPressed: ()=>_quickPay(r), style: OutlinedButton.styleFrom(foregroundColor: StarkColors.gold, side: const BorderSide(color: StarkColors.gold)), child: const Text('৳ COLLECT')),
          ]));
        });
      })),
    ]);
  }

  // ---------------- CASH LOCK ----------------
  Widget _cashLockScreen(Map<String,dynamic> summary) {
    return ListView(children: [
      _cashLockCard(summary),
      const SizedBox(height: 10),
      const HudSectionTitle('ARCHIVED CASH LOCKS'),
      const SizedBox(height: 8),
      _cashLockArchive(),
    ]);
  }

  Widget _cashLockCard(Map<String,dynamic> summary) {
    return HudCard(borderColor: StarkColors.gold, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const HudSectionTitle('MIDNIGHT CASH LOCK (12:00 AM AUTO-STYLE MANUAL CLOSE)', color: StarkColors.gold),
      const SizedBox(height: 8),
      Text("Today's Cash: $currency${_fmtNum(summary['cash'])}   •   Expense: $currency${_fmtNum(summary['expense'])}   •   Net: $currency${_fmtNum(summary['net'])}", style: const TextStyle(color: StarkColors.text)),
      const SizedBox(height: 10),
      ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.gold, foregroundColor: Colors.black), onPressed: () async {
        await CoreDb.instance.lockCash(cash: (summary['cash'] as num).toDouble(), expense: (summary['expense'] as num).toDouble(), net: (summary['net'] as num).toDouble(), note: 'Manual lock at ${formatStarkDateTime(DateTime.now())}');
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cash lock archived for today.')));
        _refresh();
      }, icon: const Icon(Icons.lock), label: const Text('LOCK TODAY\'S CASH')),
    ]));
  }

  Widget _cashLockArchive() {
    return FutureBuilder<List<Map<String,Object?>>>(future: CoreDb.instance.cashLocks(), builder: (context, snap){
      final rows = snap.data ?? [];
      if (rows.isEmpty) return const HudCard(child: Text('No cash lock archives yet.', style: TextStyle(color: StarkColors.muted)));
      return Column(children: rows.map((r)=>Padding(padding: const EdgeInsets.only(bottom:8), child: HudCard(child: Row(children:[
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children:[Text('${r['lock_date']}', style: const TextStyle(color: StarkColors.gold, fontWeight: FontWeight.w800)), Text('${r['note']}', style: const TextStyle(color: StarkColors.muted, fontSize: 10))])),
        Text('Net $currency${_fmtNum(r['net_profit'])}', style: const TextStyle(color: StarkColors.success, fontWeight: FontWeight.w900)),
      ])))).toList());
    });
  }
}

class _NewPatientForm extends StatefulWidget {
  const _NewPatientForm({required this.currency, required this.protocols, required this.onSaved});
  final String currency;
  final List<Map<String, dynamic>> protocols;
  final Future<void> Function(Map<String, Object?>) onSaved;
  @override
  State<_NewPatientForm> createState() => _NewPatientFormState();
}
class _NewPatientFormState extends State<_NewPatientForm> {
  final name = TextEditingController();
  final age = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final diagnosis = TextEditingController();
  final notes = TextEditingController();
  String gender = 'Male';
  String protocol = 'P-01';
  @override
  void dispose() { name.dispose(); age.dispose(); phone.dispose(); address.dispose(); diagnosis.dispose(); notes.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final protoItems = widget.protocols.take(125).map((p)=>DropdownMenuItem<String>(value: (p['code']??p['id']).toString(), child: Text('${p['code']} ${(p['name_en']??'').toString()}', overflow: TextOverflow.ellipsis))).toList();
    return ListView(children: [
      HudCard(borderColor: StarkColors.cyan, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const HudSectionTitle('NEW PATIENT REGISTRATION', color: StarkColors.gold),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, children: [
          _w(320, _tf(name,'Full Name')), _w(120, _tf(age,'Age', number:true)), _w(180, _gender()), _w(220, _tf(phone,'Phone (01XXX-XXXXXX)')),
          _w(320, _tf(address,'Address')), _w(320, _tf(diagnosis,'Diagnosis / Problem')),
          _w(420, DropdownButtonFormField<String>(value: protocol, dropdownColor: const Color(0xFF0D1D22), style: const TextStyle(color: StarkColors.text), decoration: _dec('Assigned Protocol'), items: protoItems, onChanged: (v)=>setState(()=>protocol=v??'P-01'))),
          _w(520, _tf(notes,'Notes', maxLines: 2)),
        ]),
        const SizedBox(height: 14),
        ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.gold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14)), onPressed: _save, icon: const Icon(Icons.save), label: const Text('SAVE PATIENT')),
      ])),
    ]);
  }
  Widget _w(double w, Widget c) => SizedBox(width: w, child: c);
  InputDecoration _dec(String l) => InputDecoration(labelText:l, labelStyle: const TextStyle(color: StarkColors.muted), filled:true, fillColor: const Color(0xFF08161A), enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF1E4A52))), focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: StarkColors.cyan)));
  Widget _tf(TextEditingController c, String l, {bool number=false, int maxLines=1}) => TextField(controller:c, keyboardType: number?TextInputType.number:TextInputType.text, maxLines:maxLines, style: const TextStyle(color: StarkColors.text), decoration: _dec(l));
  Widget _gender() => DropdownButtonFormField<String>(value: gender, dropdownColor: const Color(0xFF0D1D22), style: const TextStyle(color: StarkColors.text), decoration: _dec('Gender'), items: const ['Male','Female','Other'].map((e)=>DropdownMenuItem(value:e, child: Text(e))).toList(), onChanged: (v)=>setState(()=>gender=v??'Male'));
  Future<void> _save() async {
    if (name.text.trim().isEmpty || diagnosis.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Name and Diagnosis are required.')));
      return;
    }
    final p = await CoreDb.instance.createPatient(name: name.text, age: int.tryParse(age.text.trim()) ?? 0, gender: gender, phone: phone.text, address: address.text, diagnosis: diagnosis.text, protocolCode: protocol, notes: notes.text);
    await widget.onSaved(p);
  }
}

class _ProfileView extends StatefulWidget {
  const _ProfileView({super.key, required this.patient, required this.isTherapist, required this.canSeeMoney, required this.currency, required this.protocols, required this.onChanged, required this.onBackToDashboard});
  final Map<String,Object?> patient; final bool isTherapist; final bool canSeeMoney; final String currency; final List<Map<String,dynamic>> protocols; final Future<void> Function() onChanged; final VoidCallback onBackToDashboard;
  @override
  State<_ProfileView> createState() => _ProfileViewState();
}
class _ProfileViewState extends State<_ProfileView> {
  int tab = 0;
  double vas = 5;
  double recovery = 40;
  String painArea = 'Lumbar';
  String protocol = 'P-01';
  final notes = TextEditingController();
  final bill = TextEditingController(text: '300');
  final paid = TextEditingController(text: '0');
  final discount = TextEditingController(text: '0');
  @override
  void initState() { super.initState(); protocol = (widget.patient['protocol_code'] ?? 'P-01').toString(); }
  @override
  void dispose() { notes.dispose(); bill.dispose(); paid.dispose(); discount.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final p = widget.patient;
    final tabs = ['TREATMENT PLAN', 'BILLING & LOGS', 'INFO & SLIP'];
    final visibleTabs = widget.isTherapist ? ['TREATMENT PLAN'] : tabs;
    return ListView(children: [
      HudCard(borderColor: StarkColors.cyan, child: Row(children: [
        Container(width: 52, height: 52, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: StarkColors.cyan), color: StarkColors.cyan.withOpacity(0.08)), child: const Icon(Icons.person, color: StarkColors.cyan)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${p['name']}  •  ${p['patient_code']}', style: const TextStyle(color: StarkColors.text, fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 2),
          Text('${p['diagnosis']}  •  ${p['phone']}', style: const TextStyle(color: StarkColors.muted, fontSize: 11)),
        ])),
        if (!widget.isTherapist) ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.gold, foregroundColor: Colors.black), onPressed: () async { await CoreDb.instance.addToQueue(p); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Added to today\'s queue.'))); widget.onChanged(); }, icon: const Icon(Icons.add), label: const Text('+ ADD TO QUEUE')),
      ])),
      const SizedBox(height: 10),
      FutureBuilder<List<Map<String,Object?>>>(future: CoreDb.instance.sessionsForPatient(p['id'].toString()), builder: (context, snap){
        final rows = snap.data ?? []; final completed = rows.where((r)=>(r['completed'] as int? ?? 0)==1).length;
        return HudCard(borderColor: StarkColors.gold.withOpacity(0.5), child: Row(children:[const Text('SESSION PROGRESS', style: TextStyle(color: StarkColors.gold, fontSize: 10, fontWeight: FontWeight.w800)), const SizedBox(width: 10), Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: (completed/12).clamp(0,1).toDouble(), minHeight: 8, backgroundColor: const Color(0xFF183238), valueColor: const AlwaysStoppedAnimation<Color>(StarkColors.cyan)))), const SizedBox(width: 10), Text('$completed sessions', style: const TextStyle(color: StarkColors.text, fontSize: 11))]));
      }),
      const SizedBox(height: 10),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: List.generate(visibleTabs.length, (i){
        final active = i==tab; return Padding(padding: const EdgeInsets.only(right:8), child: InkWell(onTap: ()=>setState(()=>tab=i), child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(color: active? StarkColors.cyan.withOpacity(0.15):Colors.transparent, border: Border.all(color: active?StarkColors.cyan:StarkColors.muted.withOpacity(0.4)), borderRadius: BorderRadius.circular(8)), child: Text(visibleTabs[i], style: TextStyle(color: active?StarkColors.cyan:StarkColors.muted, fontWeight: FontWeight.w800, fontSize: 11)))));
      }))),
      const SizedBox(height: 10),
      if (tab == 0) _treatmentTab(p),
      if (tab == 1 && !widget.isTherapist) _billingTab(p),
      if (tab == 2 && !widget.isTherapist) _infoTab(p),
      const SizedBox(height: 20),
    ]);
  }

  Widget _treatmentTab(Map<String,Object?> p) {
    final protoItems = widget.protocols.take(125).map((pr)=>DropdownMenuItem<String>(value: (pr['code']??pr['id']).toString(), child: Text('${pr['code']} ${(pr['name_en']??'').toString()}', overflow: TextOverflow.ellipsis))).toList();
    return Column(children: [
      HudCard(borderColor: StarkColors.cyan, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const HudSectionTitle('BIOMETRIC PAIN MAP / TREATMENT'),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context,c){
          final wide = c.maxWidth > 700;
          final map = SizedBox(height: 200, child: CustomPaint(painter: _BodyScanPainter(activeArea: painArea), child: const SizedBox.expand()));
          final controls = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonFormField<String>(value: painArea, dropdownColor: const Color(0xFF0D1D22), style: const TextStyle(color: StarkColors.text), decoration: _dec('Pain Area'), items: const ['Lumbar','Cervical','Shoulder Right','Shoulder Left','Knee Right','Knee Left','Ankle Right','Ankle Left','Elbow','Wrist','Hip','Full Body'].map((e)=>DropdownMenuItem(value:e, child: Text(e))).toList(), onChanged: (v)=>setState(()=>painArea=v??'Lumbar')),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(value: protocol, dropdownColor: const Color(0xFF0D1D22), style: const TextStyle(color: StarkColors.text), decoration: _dec('Assigned Therapy Protocol'), items: protoItems, onChanged: (v)=>setState(()=>protocol=v??protocol)),
            const SizedBox(height: 10),
            Text('VAS PAIN SCORE: ${vas.toStringAsFixed(0)} / 10', style: const TextStyle(color: StarkColors.amber, fontWeight: FontWeight.w800, fontSize: 12)),
            Slider(value: vas, min: 0, max: 10, divisions: 10, activeColor: StarkColors.danger, inactiveColor: StarkColors.muted.withOpacity(0.3), label: vas.toStringAsFixed(0), onChanged: (v)=>setState(()=>vas=v)),
            Text('RECOVERY: ${recovery.toStringAsFixed(0)}%', style: const TextStyle(color: StarkColors.success, fontWeight: FontWeight.w800, fontSize: 12)),
            Slider(value: recovery, min: 0, max: 100, divisions: 20, activeColor: StarkColors.success, inactiveColor: StarkColors.muted.withOpacity(0.3), label: '${recovery.toStringAsFixed(0)}%', onChanged: (v)=>setState(()=>recovery=v)),
          ]);
          if (wide) return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: map), const SizedBox(width: 12), Expanded(child: controls)]);
          return Column(children:[map, const SizedBox(height:10), controls]);
        }),
        const SizedBox(height: 8),
        TextField(controller: notes, maxLines: 3, style: const TextStyle(color: StarkColors.text), decoration: _dec('Clinical Notes')),
        if (!widget.isTherapist) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 10, children: [
            SizedBox(width: 160, child: TextField(controller: bill, keyboardType: TextInputType.number, style: const TextStyle(color: StarkColors.text), decoration: _dec('Bill Amount (${widget.currency})'))),
            SizedBox(width: 160, child: TextField(controller: paid, keyboardType: TextInputType.number, style: const TextStyle(color: StarkColors.text), decoration: _dec('Paid Now (${widget.currency})'))),
            SizedBox(width: 160, child: TextField(controller: discount, keyboardType: TextInputType.number, style: const TextStyle(color: StarkColors.text), decoration: _dec('Discount (${widget.currency})'))),
          ]),
        ],
        const SizedBox(height: 14),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: StarkColors.success, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
          onPressed: () async {
            final b = widget.isTherapist ? 300.0 : (double.tryParse(bill.text.trim()) ?? 300);
            final pd = widget.isTherapist ? 0.0 : (double.tryParse(paid.text.trim()) ?? 0);
            final disc = widget.isTherapist ? 0.0 : (double.tryParse(discount.text.trim()) ?? 0);
            final row = await CoreDb.instance.completeSession(patient: p, protocolCode: protocol, vas: vas.round(), recovery: recovery.round(), painArea: painArea, notes: notes.text, bill: b, paid: pd, discount: disc, therapist: widget.isTherapist ? 'THERAPIST' : 'ADMIN/RECEPTION');
            notes.clear();
            if (widget.isTherapist) { paid.text='0'; discount.text='0'; }
            await widget.onChanged();
            if (!mounted) return;
            _showSessionCompleteDialog(row, p);
          },
          icon: const Icon(Icons.check_circle),
          label: const Text('✓ SESSION COMPLETE'),
        ),
      ])),
      const SizedBox(height: 10),
      FutureBuilder<List<Map<String,Object?>>>(future: CoreDb.instance.sessionsForPatient(p['id'].toString()), builder: (context, snap){
        final rows = (snap.data ?? []).take(3).toList();
        if (rows.isEmpty) return const SizedBox.shrink();
        return HudCard(borderColor: StarkColors.cyan.withOpacity(0.4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const HudSectionTitle('RECENT SESSION SUMMARY'),
          const SizedBox(height: 8),
          ...rows.map((r)=>Padding(padding: const EdgeInsets.only(bottom:6), child: Text('Sess #${r['session_no']} • ${r['session_date']} ${r['session_time']} • VAS ${r['vas_pain']}/10 • Recovery ${r['recovery_percent']}% • ${r['payment_status'].toString().toUpperCase()}', style: const TextStyle(color: StarkColors.text, fontSize: 11)))),
        ]));
      }),
    ]);
  }


  Future<void> _showSessionCompleteDialog(Map<String,Object?> row, Map<String,Object?> p) async {
    final due = (row['due_amount'] as num).toDouble();
    final billAmt = (row['bill_amount'] as num).toDouble();
    final paidAmt = (row['paid_amount'] as num).toDouble();
    final msg = 'AL-SHEFA PHYSIOTHERAPY\n${p['name']} (${p['patient_code']})\nSession #${row['session_no']} Completed\nBill: ${widget.currency}${billAmt.toStringAsFixed(0)} Paid: ${widget.currency}${paidAmt.toStringAsFixed(0)} Due: ${widget.currency}${due.toStringAsFixed(0)}\n${formatStarkDateTime(DateTime.now())}';
    await showDialog<void>(context: context, builder: (ctx)=>AlertDialog(
      backgroundColor: const Color(0xFF0D1D22),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: due>0 ? StarkColors.danger : StarkColors.success, width: 1.5)),
      title: Text(due>0 ? 'SESSION COMPLETE • BILL DUE' : 'SESSION COMPLETE • PAID', style: TextStyle(color: due>0 ? StarkColors.danger : StarkColors.success, fontWeight: FontWeight.w900)),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Patient: ${p['name']} (${p['patient_code']})', style: const TextStyle(color: StarkColors.text)),
        Text('Session #${row['session_no']} • VAS ${row['vas_pain']}/10 • Recovery ${row['recovery_percent']}%', style: const TextStyle(color: StarkColors.muted)),
        const SizedBox(height: 8),
        Text('Bill: ${widget.currency}${billAmt.toStringAsFixed(0)}   Paid: ${widget.currency}${paidAmt.toStringAsFixed(0)}   Due: ${widget.currency}${due.toStringAsFixed(0)}', style: TextStyle(color: due>0 ? StarkColors.danger : StarkColors.success, fontWeight: FontWeight.w800)),
        if (due>0) const Padding(padding: EdgeInsets.only(top:8), child: Text('Red alert sent to Admin/Receptionist dashboard.', style: TextStyle(color: StarkColors.danger, fontSize: 11))),
      ]),
      actions: [
        TextButton(onPressed: ()=>Navigator.pop(ctx), child: const Text('Close', style: TextStyle(color: StarkColors.muted))),
        OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: StarkColors.success, side: const BorderSide(color: StarkColors.success)), onPressed: () async {
          final phone = (p['phone'] ?? '').toString().replaceAll(RegExp(r'[^0-9+]'), '');
          final uri = Uri.parse('https://wa.me/${phone.replaceFirst(RegExp(r'^0'), '880')}?text=${Uri.encodeComponent(msg)}');
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }, icon: const Icon(Icons.share), label: const Text('WhatsApp Slip')),
      ],
    ));
  }

  Widget _billingTab(Map<String,Object?> p) {
    return FutureBuilder<List<Map<String,Object?>>>(future: CoreDb.instance.sessionsForPatient(p['id'].toString()), builder: (context, snap){
      final rows = snap.data ?? [];
      if (rows.isEmpty) return const HudCard(child: Text('No billing/session records yet.', style: TextStyle(color: StarkColors.muted)));
      final totalBill = rows.fold<double>(0,(a,r)=>a+((r['bill_amount'] as num).toDouble()));
      final totalPaid = rows.fold<double>(0,(a,r)=>a+((r['paid_amount'] as num).toDouble()));
      final totalDue = rows.fold<double>(0,(a,r)=>a+((r['due_amount'] as num).toDouble()));
      return Column(children: [
        HudCard(borderColor: StarkColors.gold, child: Wrap(spacing: 16, runSpacing: 8, children: [
          _miniStat('TOTAL BILL', '${widget.currency}${_fmtNum(totalBill)}', StarkColors.text),
          _miniStat('PAID', '${widget.currency}${_fmtNum(totalPaid)}', StarkColors.success),
          _miniStat('DUE', '${widget.currency}${_fmtNum(totalDue)}', totalDue>0?StarkColors.danger:StarkColors.success),
        ])),
        const SizedBox(height: 10),
        ...rows.map((r){
          final due = (r['due_amount'] as num).toDouble();
          return Padding(padding: const EdgeInsets.only(bottom:8), child: HudCard(borderColor: due>0 ? StarkColors.danger.withOpacity(0.6) : StarkColors.success.withOpacity(0.4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children:[
            Row(children:[Expanded(child: Text('Session #${r['session_no']} • ${r['session_date']} ${r['session_time']}', style: const TextStyle(color: StarkColors.text, fontWeight: FontWeight.w800, fontSize: 12))), _statusPill((r['payment_status']??'').toString())]),
            const SizedBox(height: 6),
            Text('Bill ${widget.currency}${_fmtNum(r['bill_amount'])}   Paid ${widget.currency}${_fmtNum(r['paid_amount'])}   Discount ${widget.currency}${_fmtNum(r['discount_amount'])}   Due ${widget.currency}${_fmtNum(r['due_amount'])}', style: const TextStyle(color: StarkColors.muted, fontSize: 11)),
            const SizedBox(height: 8),
            Row(children:[
              if (due>0) OutlinedButton(onPressed: ()=>_collectDueDialog(r), style: OutlinedButton.styleFrom(foregroundColor: StarkColors.gold, side: const BorderSide(color: StarkColors.gold)), child: const Text('৳ COLLECT DUE')),
              const SizedBox(width: 8),
              if (due>0) OutlinedButton(onPressed: ()=>_discountDialog(r), style: OutlinedButton.styleFrom(foregroundColor: StarkColors.amber, side: const BorderSide(color: StarkColors.amber)), child: const Text('DISCOUNT')),
              const Spacer(),
              IconButton(onPressed: ()=>_shareSlip(r,p), icon: const Icon(Icons.share, color: StarkColors.cyan, size: 18), tooltip: 'WhatsApp Slip'),
            ]),
          ])));
        }),
      ]);
    });
  }

  Widget _miniStat(String label, String value, Color color) => Column(crossAxisAlignment: CrossAxisAlignment.start, children:[Text(label, style: const TextStyle(color: StarkColors.muted, fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 1)), const SizedBox(height: 2), Text(value, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w900))]);
  Widget _statusPill(String s) { final up=s.toUpperCase(); final c = up=='PAID'?StarkColors.success:(up=='PARTIAL'?StarkColors.amber:StarkColors.danger); return Container(padding: const EdgeInsets.symmetric(horizontal:8,vertical:4), decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color:c.withOpacity(0.7)), color: c.withOpacity(0.12)), child: Text(up, style: TextStyle(color:c, fontSize:9, fontWeight: FontWeight.w800))); }


  Future<void> _collectDueDialog(Map<String,Object?> r) async {
    final due = (r['due_amount'] as num).toDouble();
    final amount = TextEditingController(text: due.toStringAsFixed(0));
    final discount = TextEditingController(text: '0');
    await showDialog<void>(context: context, builder: (ctx)=>AlertDialog(backgroundColor: const Color(0xFF0D1D22), title: const Text('COLLECT DUE', style: TextStyle(color: StarkColors.gold, fontWeight: FontWeight.w800)), content: SizedBox(width: 300, child: Column(mainAxisSize: MainAxisSize.min, children:[
      Text('Due: ${widget.currency}${due.toStringAsFixed(0)}', style: const TextStyle(color: StarkColors.text)),
      const SizedBox(height: 8),
      TextField(controller: amount, keyboardType: TextInputType.number, style: const TextStyle(color: StarkColors.text), decoration: _dec('Collect Amount')),
      const SizedBox(height: 8),
      TextField(controller: discount, keyboardType: TextInputType.number, style: const TextStyle(color: StarkColors.text), decoration: _dec('Discount')),
    ])), actions:[
      TextButton(onPressed: ()=>Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: StarkColors.muted))),
      ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.success, foregroundColor: Colors.black), onPressed: () async { await CoreDb.instance.collectDue(sessionId: r['id'].toString(), amount: double.tryParse(amount.text.trim())??0, discount: double.tryParse(discount.text.trim())??0); if (ctx.mounted) Navigator.pop(ctx); widget.onChanged(); }, child: const Text('COLLECT')),
    ]));
  }
  Future<void> _discountDialog(Map<String,Object?> r) async {
    final discount = TextEditingController(text: '0');
    await showDialog<void>(context: context, builder: (ctx)=>AlertDialog(backgroundColor: const Color(0xFF0D1D22), title: const Text('APPLY DISCOUNT', style: TextStyle(color: StarkColors.amber, fontWeight: FontWeight.w800)), content: TextField(controller: discount, keyboardType: TextInputType.number, style: const TextStyle(color: StarkColors.text), decoration: _dec('Discount Amount (${widget.currency})')), actions:[
      TextButton(onPressed: ()=>Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: StarkColors.muted))),
      ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.amber, foregroundColor: Colors.black), onPressed: () async { await CoreDb.instance.collectDue(sessionId: r['id'].toString(), amount: 0, discount: double.tryParse(discount.text.trim())??0); if (ctx.mounted) Navigator.pop(ctx); widget.onChanged(); }, child: const Text('APPLY')),
    ]));
  }

  Future<void> _shareSlip(Map<String,Object?> r, Map<String,Object?> p) async {
    final msg = _slipText(r,p);
    final phone = (p['phone'] ?? '').toString().replaceAll(RegExp(r'[^0-9+]'), '');
    final wa = phone.startsWith('01') ? '880${phone.substring(1)}' : phone.replaceAll('+','');
    final uri = Uri.parse('https://wa.me/$wa?text=${Uri.encodeComponent(msg)}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  String _slipText(Map<String,Object?> r, Map<String,Object?> p) {
    final due = (r['due_amount'] as num).toDouble();
    final billAmt = (r['bill_amount'] as num).toDouble();
    final paidAmt = (r['paid_amount'] as num).toDouble();
    final disc = (r['discount_amount'] as num).toDouble();
    return 'AL-SHEFA PHYSIOTHERAPY CENTER\n-----------------------------\nPatient: ${p['name']} (${p['patient_code']})\nPhone: ${p['phone']}\nDiagnosis: ${p['diagnosis']}\nSession: #${r['session_no']}  ${r['session_date']} ${r['session_time']}\nVAS: ${r['vas_pain']}/10  Recovery: ${r['recovery_percent']}%\nBill: ${widget.currency}${billAmt.toStringAsFixed(0)}\nDiscount: ${widget.currency}${disc.toStringAsFixed(0)}\nPaid: ${widget.currency}${paidAmt.toStringAsFixed(0)}\nDue: ${widget.currency}${due.toStringAsFixed(0)}\nStatus: ${(r['payment_status']??'').toString().toUpperCase()}\n-----------------------------\n${formatStarkDateTime(DateTime.now())}';
  }

  InputDecoration _dec(String l) => InputDecoration(labelText:l, labelStyle: const TextStyle(color: StarkColors.muted, fontSize: 11), filled:true, fillColor: const Color(0xFF08161A), enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF1E4A52))), focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: StarkColors.cyan)), isDense: true);



  Widget _infoTab(Map<String,Object?> p) {
    return Column(children: [
      HudCard(borderColor: StarkColors.cyan, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const HudSectionTitle('PATIENT INFO'),
        const SizedBox(height: 10),
        _infoRow('Patient ID', '${p['patient_code']}'),
        _infoRow('Name', '${p['name']}'),
        _infoRow('Age / Gender', '${p['age']} / ${p['gender']}'),
        _infoRow('Phone', '${p['phone']}'),
        _infoRow('Address', '${p['address']}'),
        _infoRow('Diagnosis', '${p['diagnosis']}'),
        _infoRow('Protocol', '${p['protocol_code']}'),
        _infoRow('Registered', '${p['created_at']}'.split('T').first),
        _infoRow('Notes', (p['notes'] ?? '').toString().isEmpty ? '-' : '${p['notes']}'),
      ])),
      const SizedBox(height: 10),
      FutureBuilder<List<Map<String,Object?>>>(future: CoreDb.instance.sessionsForPatient(p['id'].toString()), builder: (context, snap){
        final rows = snap.data ?? [];
        final latest = rows.isNotEmpty ? rows.first : null;
        return HudCard(borderColor: StarkColors.gold, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const HudSectionTitle('SLIP / SHARE', color: StarkColors.gold),
          const SizedBox(height: 10),
          if (latest == null) const Text('No session slip yet. Complete a session first.', style: TextStyle(color: StarkColors.muted))
          else ...[
            Text(_slipText(latest, p), style: const TextStyle(color: StarkColors.text, fontSize: 11, height: 1.5)),
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 10, children: [
              ElevatedButton.icon(style: ElevatedButton.styleFrom(backgroundColor: StarkColors.success, foregroundColor: Colors.black), onPressed: ()=>_shareSlip(latest, p), icon: const Icon(Icons.share), label: const Text('WhatsApp Share')),
              OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: StarkColors.cyan, side: const BorderSide(color: StarkColors.cyan)), onPressed: () async { await Clipboard.setData(ClipboardData(text: _slipText(latest, p))); if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Slip copied (PDF/image share via WhatsApp/copy).'))); }, icon: const Icon(Icons.copy), label: const Text('Copy Slip')),
            ]),
          ]
        ]));
      }),
    ]);
  }

  Widget _infoRow(String k, String v) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children:[SizedBox(width: 130, child: Text(k, style: const TextStyle(color: StarkColors.muted, fontSize: 11, fontWeight: FontWeight.w700))), Expanded(child: Text(v, style: const TextStyle(color: StarkColors.text, fontSize: 12))) ]));
}


class _BodyScanPainter extends CustomPainter {
  _BodyScanPainter({this.activeArea = ''});
  final String activeArea;
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width/2, size.height/2);
    final paint = Paint()..color = StarkColors.cyan.withOpacity(0.35)..style = PaintingStyle.stroke..strokeWidth = 1.2;
    final glow = Paint()..color = StarkColors.cyan.withOpacity(0.12)..style = PaintingStyle.stroke..strokeWidth = 4;
    // simple stylized human silhouette
    final head = Rect.fromCircle(center: Offset(c.dx, 28), radius: 16);
    canvas.drawOval(head, glow); canvas.drawOval(head, paint);
    // torso
    final torso = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(c.dx, 78), width: 54, height: 60), const Radius.circular(12));
    canvas.drawRRect(torso, glow); canvas.drawRRect(torso, paint);
    // arms
    canvas.drawLine(Offset(c.dx-27,55), Offset(c.dx-55,105), paint);
    canvas.drawLine(Offset(c.dx+27,55), Offset(c.dx+55,105), paint);
    // legs
    canvas.drawLine(Offset(c.dx-12,108), Offset(c.dx-20,170), paint);
    canvas.drawLine(Offset(c.dx+12,108), Offset(c.dx+20,170), paint);
    // joints
    for (final p in [Offset(c.dx,78), Offset(c.dx-55,105), Offset(c.dx+55,105), Offset(c.dx-16,140), Offset(c.dx+16,140)]) {
      canvas.drawCircle(p, 3, Paint()..color = StarkColors.cyan.withOpacity(0.6));
    }
    // active pain hotspot
    Offset hot = Offset(c.dx, 86);
    final a = activeArea.toLowerCase();
    if (a.contains('cervical')) {
      hot = Offset(c.dx, 48);
    } else if (a.contains('shoulder right')) {
      hot = Offset(c.dx-30, 58);
    } else if (a.contains('shoulder left')) {
      hot = Offset(c.dx+30, 58);
    } else if (a.contains('knee right')) {
      hot = Offset(c.dx-18, 145);
    } else if (a.contains('knee left')) {
      hot = Offset(c.dx+18, 145);
    } else if (a.contains('ankle')) {
      hot = Offset(c.dx + (a.contains('left')?18:-18), 168);
    } else if (a.contains('elbow')) {
      hot = Offset(c.dx + (a.contains('left')?45:-45), 85);
    } else if (a.contains('wrist')) {
      hot = Offset(c.dx + (a.contains('left')?55:-55), 108);
    } else if (a.contains('hip')) {
      hot = Offset(c.dx, 108);
    } else if (a.contains('lumbar')) {
      hot = Offset(c.dx, 92);
    }
    canvas.drawCircle(hot, 10, Paint()..color = StarkColors.danger.withOpacity(0.18));
    canvas.drawCircle(hot, 6, Paint()..color = StarkColors.danger.withOpacity(0.35));
    canvas.drawCircle(hot, 3, Paint()..color = StarkColors.danger);
  }
  @override
  bool shouldRepaint(covariant _BodyScanPainter oldDelegate) => oldDelegate.activeArea != activeArea;
}

class _RushPainter extends CustomPainter {
  _RushPainter(this.buckets);
  final Map<int,int> buckets;
  @override
  void paint(Canvas canvas, Size size) {
    final keys = buckets.keys.toList()..sort();
    if (keys.isEmpty) return;
    final maxV = buckets.values.fold<int>(1, (a,b)=> b>a?b:a).clamp(1, 9999);
    final padL = 20.0, padB = 18.0, padT = 8.0, padR = 8.0;
    final w = size.width - padL - padR;
    final h = size.height - padT - padB;
    final axis = Paint()..color = StarkColors.muted.withOpacity(0.3)..strokeWidth = 1;
    canvas.drawLine(Offset(padL, padT), Offset(padL, padT+h), axis);
    canvas.drawLine(Offset(padL, padT+h), Offset(padL+w, padT+h), axis);
    final path = Path();
    for (var i=0;i<keys.length;i++){
      final x = padL + (i/(keys.length-1).clamp(1,999)) * w;
      final v = (buckets[keys[i]] ?? 0).toDouble();
      final y = padT + h - (v/maxV)*h;
      if (i==0) {
        path.moveTo(x,y);
      } else {
        path.lineTo(x,y);
      }
      // label
      final tp = TextPainter(text: TextSpan(text: '${keys[i]>12?keys[i]-12:keys[i]}${keys[i]>=12?"P":"A"}', style: TextStyle(color: StarkColors.muted.withOpacity(0.7), fontSize: 7)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(x-8, padT+h+3));
      canvas.drawCircle(Offset(x,y), 2.5, Paint()..color = StarkColors.cyan);
    }
    final line = Paint()..color = StarkColors.cyan..style=PaintingStyle.stroke..strokeWidth=1.8;
    final glow = Paint()..color = StarkColors.cyan.withOpacity(0.25)..style=PaintingStyle.stroke..strokeWidth=5..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawPath(path, glow);
    canvas.drawPath(path, line);
  }
  @override
  bool shouldRepaint(covariant _RushPainter oldDelegate) => oldDelegate.buckets != buckets;
}
