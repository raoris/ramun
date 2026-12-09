import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'config.dart';
import 'phone_service.dart';
import 'json_action_router.dart';
import 'configservice.dart';
import 'data/record_store.dart';
import 'data/backup_service.dart';
import 'data/document_service.dart';
import 'data/repository.dart';
import 'home_view.dart';
import 'paper_background.dart';
import 'patient.dart';
import 'placeholder_screen.dart';
import 'profile.dart';
import 'server_ui.dart';
import 'shell.dart';
import 'swipe_pager.dart';
import 'update.dart';

class AlsefaApp extends StatefulWidget {
  const AlsefaApp({super.key});

  @override
  State<AlsefaApp> createState() => _AlsefaAppState();
}

class _NavEntry {
  const _NavEntry(this.screen, {this.pageIndex});
  final String screen;
  final int? pageIndex;
}

class _AlsefaAppState extends State<AlsefaApp> {
  ConfigService? _service;
  AlsefaRepository? _repository;
  RecordStore? _recordStore;
  RemoteConfig? _config;
  String _screen = '';
  Patient? _editingPatient;
  bool _loading = true;
  int _dataVersion = 0;
  final Map<String, String> _formData = <String, String>{};
  final Map<String, int> _pageIndexes = <String, int>{};
  final List<_NavEntry> _navStack = <_NavEntry>[];
  DateTime? _lastBackPress;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _service?.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      _service = ConfigService(preferences);
      final repository = await SqliteRepository.create();
      _repository = repository;
      _recordStore = RecordStore(repository);
      final legacy = LegacyPatientStore(preferences);
      final legacyRecords = legacy.records();
      if (legacyRecords.isNotEmpty) {
        await repository.migrateLegacyPatients(legacyRecords);
        await legacy.clear();
      }
      await _load(forceRefresh: false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_load(forceRefresh: true));
        unawaited(_autoUpdate());
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Local storage unavailable: $error')),
      );
    }
  }

  Future<void> _autoUpdate() async {
    if (!supportsAppUpdateCheck) return;
    final status = await requestAppUpdate();
    if (!mounted) return;
    if (status == 'up_to_date' ||
        status == 'install_prompted' ||
        status == 'opened_release_page') {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_updateMessage(status))),
    );
  }

  Future<void> _load({bool forceRefresh = false}) async {
    final service = _service;
    if (service == null) return;
    final config = await service.load(forceRefresh: forceRefresh);
    if (!mounted) return;
    if (_screen.isEmpty) _screen = config.navigation.startScreen;
    setState(() {
      _config = config;
      _loading = false;
    });
    _checkMinimumVersion(config);
  }

  Future<void> _checkMinimumVersion(RemoteConfig config) async {
    int build;
    try {
      final info = await PackageInfo.fromPlatform();
      build = int.tryParse(info.buildNumber) ?? 0;
    } catch (_) {
      return;
    }
    if (config.minimumAppVersion <= build || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('A newer app version is available.')),
      );
    });
  }

  Future<void> _handleSystemBack() async {
    final start = _config?.navigation.startScreen ?? 'home';
    // 1) Close keyboard first.
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null && focus.hasPrimaryFocus == false) {
      focus.unfocus();
      return;
    }
    // 2) Close modal route/dialog if any.
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return;
    }
    // 3) Real previous screen history.
    if (_navStack.isNotEmpty) {
      final prev = _navStack.removeLast();
      setState(() {
        _screen = prev.screen;
        if (prev.pageIndex != null) _pageIndexes[prev.screen] = prev.pageIndex!;
      });
      return;
    }
    // 4) Inside swipe module: go to module start page before exit prompt.
    final currentPage = _currentPageScreen(_screen);
    if (currentPage != null && currentPage != start) {
      setState(() => _pageIndexes[_screen] = _pageIndexFor(_screen, start));
      return;
    }
    // 5) At root: double-back to exit.
    final now = DateTime.now();
    if (_lastBackPress == null ||
        now.difference(_lastBackPress!) > const Duration(seconds: 2)) {
      _lastBackPress = now;
      _showSnack('Press back again to exit');
      return;
    }
    await SystemNavigator.pop();
  }

  String? _currentPageScreen(String screenId) {
    final screen = _config?.screenById(screenId);
    if (screen == null || !screen.swipe.hasPages) return null;
    final pages = screen.swipe.pages
        .where((p) => p.visible && p.screen.isNotEmpty)
        .toList();
    if (pages.isEmpty) return null;
    final index = (_pageIndexes[screenId] ?? 0)
        .clamp(0, pages.length - 1)
        .toInt();
    return pages[index].screen;
  }

  int _pageIndexFor(String screenId, String pageScreen) {
    final screen = _config?.screenById(screenId);
    final pages = screen?.swipe.pages
            .where((p) => p.visible && p.screen.isNotEmpty)
            .toList() ??
        const <SwipePage>[];
    for (var i = 0; i < pages.length; i++) {
      if (pages[i].screen == pageScreen) return i;
    }
    return 0;
  }

  Future<void> _handleAction(String action) async {
    if (action.startsWith('__json__:')) {
      final raw = action.substring('__json__:'.length);
      try {
        final decoded = jsonDecode(Uri.decodeComponent(raw));
        if (decoded is Map) {
          await JsonActionRouter.dispatch(context, Map<String, dynamic>.from(decoded));
        }
      } catch (_) {}
      return;
    }
    final config = _config;
    final resolved = config == null ? action : _resolveAlias(config, action);
    final configured = config?.navigation.actions[resolved];
    if (configured != null) {
      switch (configured.type) {
        case 'go':
          _goTo(configured.target,
              pageScreen: configured.pageScreen, page: configured.page);
          return;
        case 'message':
          _showSnack(configured.value.isEmpty ? resolved : configured.value);
          return;
        case 'url':
          await _openUrl(configured.value);
          return;
      case 'call_phone':
          await _callPhoneAction(configured);
          return;
      case 'whatsapp':
          await _whatsappAction(configured);
          return;
        case 'refresh':
        case 'update_app':
        case 'logout':
          return _handleBuiltin(configured.type);
        case 'refresh_data':
          _pageIndexes.remove('home');
          _pageIndexes.remove('home_modules');
          setState(() => _dataVersion++);
          _showSnack(configured.value.isEmpty ? 'Refreshed' : configured.value);
          return;
        case 'submit_form':
          _submitForm(configured.value);
          return;
        case 'save_record':
          await _saveRecord(configured);
          return;
        case 'delete_record':
          await _deleteRecord(configured);
          return;
        case 'clear_form':
          _clearForm(configured.value);
          return;
        case 'pick_document':
          await _pickDocumentAction(configured);
          return;
        case 'export_backup':
          await _exportBackupAction(configured);
          return;
        case 'import_backup':
          await _importBackupAction(configured);
          return;
        default:
          return _handleBuiltin(configured.target.isEmpty
              ? resolved
              : configured.target);
      }
    }
    await _handleBuiltin(resolved);
  }

  /// Navigate to [target] screen. If [pageScreen]/[page] is provided and
  /// the target is a swipe module, jump to that page.
  void _goTo(String target, {String pageScreen = '', int page = -1, bool pushHistory = true}) {
    final config = _config;
    var pageIndex = page;
    final resolvedPageScreen = pageScreen;
    if (pageIndex < 0 && pageScreen.isNotEmpty && config != null) {
      final screen = config.screenById(target);
      final pages = screen?.swipe.pages
              .where((p) => p.visible && p.screen.isNotEmpty)
              .toList() ??
          const <SwipePage>[];
      for (var i = 0; i < pages.length; i++) {
        if (pages[i].screen == pageScreen) {
          pageIndex = i;
          break;
        }
      }
    }
    final landing = (resolvedPageScreen.isNotEmpty ? resolvedPageScreen : target);
    final shouldClear = landing == 'patient_registration';
    final nextIndex = pageIndex >= 0 ? pageIndex : _pageIndexes[target];
    final isSame = _screen == target && (_pageIndexes[target] ?? -1) == (nextIndex ?? -1);
    if (isSame) return;
    final start = config?.navigation.startScreen ?? 'home';
    setState(() {
      if (pushHistory && _screen.isNotEmpty) {
        _navStack.add(_NavEntry(_screen, pageIndex: _pageIndexes[_screen]));
        if (_navStack.length > 40) _navStack.removeAt(0);
      }
      if (target == start) {
        _navStack.clear();
      }
      if (shouldClear) {
        _formData.clear();
        _dataVersion++; // force ServerDrivenScreen form fields to rebuild/reset
      }
      _screen = target;
      if (pageIndex >= 0) _pageIndexes[target] = pageIndex;
    });
  }

  /// Resolve the bottom-nav/rail selection id for the current screen.
  /// When inside a swipe module, highlight the item whose nav action
  /// targets the active page.
  String _effectiveNavCurrent(RemoteConfig config) {
    final screen = config.screenById(_screen);
    if (screen == null || !screen.swipe.hasPages) return _screen;
    final pages = screen.swipe.pages
        .where((p) => p.visible && p.screen.isNotEmpty)
        .toList();
    final index = (_pageIndexes[_screen] ?? 0)
        .clamp(0, pages.isEmpty ? 0 : pages.length - 1)
        .toInt();
    final currentPageScreen = pages.isEmpty ? '' : pages[index].screen;
    for (final item in config.bottomNavigation.items) {
      final navAction = config.navigation.actions[item.action];
      if (navAction != null &&
          navAction.type == 'go' &&
          navAction.target == _screen &&
          navAction.pageScreen == currentPageScreen) {
        return item.id;
      }
      if (item.action == currentPageScreen || item.id == currentPageScreen) {
        return item.id;
      }
    }
    // Fallback: if current page screen itself is a nav item id
    for (final item in config.bottomNavigation.items) {
      if (item.id == currentPageScreen) return item.id;
    }
    return _screen;
  }

  String _resolveAlias(RemoteConfig config, String action) {
    var current = action;
    final seen = <String>{};
    while (config.navigation.aliases.containsKey(current) &&
        seen.add(current)) {
      current = config.navigation.aliases[current]!;
    }
    return current;
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Validates required `field` components of the current screen, then
  /// reports success with the action's `value` message. Form values stay
  /// in `_formData` for later `{{form:key}}` rendering.
  void _submitForm(String message) {
    final missing = _missingRequiredFields();
    if (missing.isNotEmpty) {
      _showSnack('Please fill: ${missing.join(', ')}');
      return;
    }
    _showSnack(message.isEmpty ? 'Submitted' : message);
  }

  List<String> _missingRequiredFields() {
    final config = _config;
    final screen = config?.screenById(_screen);
    final missing = <String>[];
    if (screen == null) return missing;
    void check(Map<String, dynamic> map) {
      if (asString(map['type']) == 'field' && asBool(map['required'])) {
        final bind = asString(map['bind']);
        final value =
            bind.isEmpty ? '' : (_formData[bind] ?? asString(map['initial']));
        if (value.trim().isEmpty) {
          missing.add(asString(map['label'], bind.isEmpty ? 'field' : bind));
        }
      }
    }

    void walk(List<dynamic>? components) {
      for (final component in components ?? const <dynamic>[]) {
        if (component is! Map) continue;
        final map = Map<String, dynamic>.from(component);
        check(map);
        if (map['children'] is List) walk(map['children'] as List);
      }
    }

    walk(<dynamic>[for (final component in screen.components) component.json]);
    walk(<dynamic>[for (final component in screen.footer) component.json]);
    return missing;
  }

  void _clearForm(String value) {
    final keys = value
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    setState(() {
      if (keys.isEmpty) {
        _formData.clear();
      } else {
        for (final key in keys) {
          _formData.remove(key);
        }
      }
    });
  }

  Future<void> _saveRecord(NavAction action) async {
    final store = _recordStore;
    final entity = action.target.trim();
    if (store == null || entity.isEmpty) {
      _showSnack('Save is not configured');
      return;
    }
    final missing = _missingRequiredFields();
    if (missing.isNotEmpty) {
      _showSnack('Please fill: ${missing.join(', ')}');
      return;
    }
    try {
      final formPayload = Map<String, dynamic>.from(_formData);
      // ensure bound values are present as strings
      formPayload.updateAll((k, v) => v?.toString() ?? '');
      final saved = await store.save(entity, formPayload);
      try { await _repository?.addAudit('save', entity, (saved['id'] ?? '').toString(), 'Saved $entity'); } catch (_) {}
      final nextScreen = action.pageScreen;
      if (nextScreen.isNotEmpty) {
        _formData
          ..clear()
          ..addAll(saved.map((key, value) => MapEntry(key, value?.toString() ?? '')));
        if ((_formData['patientId'] ?? '').toString().trim().isEmpty &&
            (_formData['id'] ?? '').toString().trim().isNotEmpty) {
          _formData['patientId'] = _formData['id'].toString();
        }
      } else {
        _formData.clear();
      }
      // reset cached module page indexes so registration reopens clean
      _pageIndexes.remove('home');
      _pageIndexes.remove('home_modules');
      if (mounted) setState(() => _dataVersion++);
      if (mounted && entity == 'patients') {
        final name = (saved['name'] ?? '').toString().trim();
        final id = (saved['id'] ?? '').toString().trim();
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Registration Successful'),
            content: Text('Patient saved successfully.\n\nName: ${name.isEmpty ? '-' : name}\nPatient ID: ${id.isEmpty ? '-' : id}'),
            actions: [
              TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('OK')),
            ],
          ),
        );
      } else {
        _showSnack(action.value.isEmpty ? 'Saved' : action.value);
      }
      if (nextScreen.isNotEmpty && mounted) {
        _goTo(nextScreen);
      }
    } catch (error) {
      _showSnack('Save failed: $error');
    }
  }

  Future<void> _deleteRecord(NavAction action) async {
    final store = _recordStore;
    final entity = action.target.trim();
    final id = (_formData['id'] ?? '').trim();
    if (store == null || entity.isEmpty || id.isEmpty) {
      _showSnack('Delete is not configured');
      return;
    }
    try {
      await store.delete(entity, id);
      try { await _repository?.addAudit('delete', entity, id, 'Deleted $entity'); } catch (_) {}
      setState(() => _dataVersion++);
      _showSnack(action.value.isEmpty ? 'Deleted' : action.value);
    } catch (error) {
      _showSnack('Delete failed: $error');
    }
  }

  Future<void> _exportBackupAction(NavAction action) async {
    final repository = _repository;
    if (repository == null) { _showSnack('Local storage unavailable'); return; }
    try {
      final path = await BackupService.exportToDocuments(repository);
      _showSnack(action.value.isEmpty ? 'Backup exported to $path' : action.value);
    } catch (error) {
      _showSnack('Export failed: $error');
    }
  }

  Future<void> _importBackupAction(NavAction action) async {
    final repository = _repository;
    if (repository == null) { _showSnack('Local storage unavailable'); return; }
    try {
      final count = await BackupService.restoreFromPicker(repository);
      if (mounted) setState(() => _dataVersion++);
      _showSnack(count == 0 ? 'No backup selected' : (action.value.isEmpty ? 'Restored $count records' : action.value));
    } catch (error) {
      _showSnack('Restore failed: $error');
    }
  }

  Future<void> _pickDocumentAction(NavAction action) async {
    final repository = _repository;
    final patientId = (_formData['patientId'] ?? _formData['id'] ?? '').trim();
    if (repository == null || patientId.isEmpty) {
      _showSnack('Select a patient first');
      return;
    }
    try {
      final document = await DocumentService.pickForPatient(patientId, repository);
      setState(() => _dataVersion++);
      _showSnack(document == null
          ? 'No file selected'
          : (action.value.isEmpty ? 'Document saved: ${document.name}' : action.value));
    } catch (error) {
      _showSnack('Upload failed: $error');
    }
  }

  Future<void> _openUrl(String url) async {
    if (url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      _showSnack('Could not open $url');
    }
  }

  String _resolvePhone() {
    final phone = (_formData['phone'] ?? '').trim();
    if (phone.isNotEmpty) return phone;
    // fallback: try common alternates
    for (final key in const ['mobile', 'phoneNumber', 'patientPhone']) {
      final v = (_formData[key] ?? '').trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  Future<void> _callPhoneAction(NavAction action) async {
    final phone = action.value.trim().isNotEmpty ? action.value.trim() : _resolvePhone();
    await JsonActionRouter.dispatch(context, <String, dynamic>{
      'type': JsonActionRouter.tapToCall,
      'params': <String, dynamic>{'phone_number': phone},
    });
  }

  Future<void> _whatsappAction(NavAction action) async {
    final phone = _resolvePhone();
    if (phone.isEmpty) { _showSnack('No phone number'); return; }
    var digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) { _showSnack('Invalid phone number'); return; }
    if (digits.startsWith('0')) digits = '880${digits.substring(1)}';
    final appUri = Uri.parse('whatsapp://send?phone=$digits');
    final webUri = Uri.parse('https://wa.me/$digits');
    try {
      final ok = await launchUrl(appUri, mode: LaunchMode.externalApplication);
      if (!ok) {
        final okWeb = await launchUrl(webUri, mode: LaunchMode.externalApplication);
        if (!okWeb && mounted) _showSnack('Cannot open WhatsApp');
      }
    } catch (_) {
      try {
        final okWeb = await launchUrl(webUri, mode: LaunchMode.externalApplication);
        if (!okWeb && mounted) _showSnack('Cannot open WhatsApp');
      } catch (e) {
        _showSnack('Cannot open WhatsApp: $e');
      }
    }
  }

  Future<void> _handleBuiltin(String action) async {
    if (action == 'refresh') {
      setState(() => _loading = true);
      await _load(forceRefresh: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Configuration refreshed')),
        );
      }
      return;
    }
    if (action == 'update_app') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Checking for updates...')),
      );
      final status = await requestAppUpdate();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(_updateMessage(status))),
        );
      return;
    }
    if (action == 'refresh_data') {
      setState(() => _dataVersion++);
      _showSnack('Refreshed');
      return;
    }
    if (action == 'submit_form') {
      _submitForm('');
      return;
    }
    if (action == 'clear_form') {
      _clearForm('');
      return;
    }
    if (action == 'clear_data') {
      final config = _config;
      final palette = config?.palette;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: palette?.surface,
          title: const Text('Clear local data?'),
          content: const Text(
            'This removes all locally stored patients, documents, visits, '
            'treatments, sessions, payments and sync records.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Clear data'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      try {
        await _repository?.clearAll();
        if (!mounted) return;
        setState(() => _dataVersion++);
        _showSnack('Local data cleared');
      } catch (error) {
        _showSnack('Error: $error');
      }
      return;
    }
    if (action == 'logout') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Logout?'),
          content: const Text('You will return to the home screen.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Logout'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      setState(
        () => _screen = _config?.navigation.startScreen ?? 'home',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Logged out')),
      );
      return;
    }
    setState(() => _screen = action);
  }

  String _updateMessage(String status) {
    switch (status) {
      case 'up_to_date':
        return 'You are on the latest version';
      case 'install_prompted':
        return 'Update downloaded. Confirm installation.';
      case 'opened_release_page':
        return 'Opened the release page';
    }
    if (status.startsWith('error:')) {
      return status.substring('error:'.length).trim();
    }
    return status;
  }

  @override
  Widget build(BuildContext context) {
    final config = _config;
    if (_loading) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFF078F91),
          body: const Center(
            child: CircularProgressIndicator(color: Colors.white),
          ),
        ),
      );
    }
    if (config == null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFFE8F3F2),
          body: const Center(
            child: Text('Unable to start ALSEFA. Please restart the app.'),
          ),
        ),
      );
    }

    final palette = config.palette;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: config.appName,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: palette.primary,
          surface: palette.surface,
          onSurface: palette.onSurface,
        ),
        scaffoldBackgroundColor: palette.background,
      ),
      home: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          unawaited(_handleSystemBack());
        },
        child: Scaffold(
          backgroundColor: palette.background,
          body: SafeArea(
            child: PaperBackground(
              child: _buildBody(config),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(RemoteConfig config) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        final extendedRail = constraints.maxWidth >= 1400;
        final navCurrent = _effectiveNavCurrent(config);
        final startScreen = config.navigation.startScreen;
        final showNav = _screen == startScreen;
        final showBack = _screen != startScreen;
        final screen = Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1440),
              child: _buildScreen(config),
            ),
          ),
        );
        if (!wide) {
          return Column(
            children: [
                  AlsefaHeader(
                    config: config,
                    onAction: _handleAction,
                    showBack: showBack,
                    onBack: () => _handleSystemBack(),
                  ),
              screen,
              if (showNav)
                AlsefaBottomNav(
                  config: config,
                  current: navCurrent,
                  onNavigate: _handleAction,
                ),
            ],
          );
        }
        return Row(
          children: [
            if (showNav) ...[
              AlsefaRail(
                config: config,
                current: navCurrent,
                extended: extendedRail,
                onNavigate: _handleAction,
              ),
              const VerticalDivider(width: 1),
            ],
            Expanded(
              child: Column(
                children: [
              AlsefaHeader(
                config: config,
                onAction: _handleAction,
                showBack: showBack,
                onBack: () => _handleSystemBack(),
              ),
                  screen,
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<Map<String, dynamic>> _resolveData(String source, String query) async {
    final repository = _repository;
    if (repository == null) return <String, dynamic>{};
    switch (source) {
      case 'backup_status':
        return <String, dynamic>{
          'offline_mode': 'Active',
          'pending_sync': await repository.pendingSyncCount(),
        };
      case 'dashboard_summary':
      case 'dashboard_stats':
        return Map<String, dynamic>.from(await repository.dashboardSummary());
      case 'patient_account':
        final pid = (_formData['patientId'] ?? _formData['id'] ?? '').toString().trim();
        if (pid.isEmpty) return <String, dynamic>{};
        final p = await repository.patient(pid);
        if (p == null) return <String, dynamic>{};
        final money = await repository.patientMoney(pid);
        return <String, dynamic>{
          ...p.toJson(),
          'totalCharges': money['charges'] ?? 0,
          'totalPaid': money['income'] ?? 0,
          'outstandingDue': money['due'] ?? 0,
        };
      default:
        final store = _recordStore;
        if (store != null && RecordStore.entities.contains(source)) {
          final isPatientAccountScreen = _screen == 'patient_account_overview' || _screen == 'patient_account_detail';
          final patientScopedSources = <String>{'documents', 'sessions', 'treatments', 'visits', 'ledger', 'payments', 'appointments'};
          final shouldScope = isPatientAccountScreen && patientScopedSources.contains(source);
          final pid = shouldScope ? (_formData['patientId'] ?? _formData['id'] ?? '').toString().trim() : '';
          final items = await store.list(
            source,
            query: query,
            patientId: pid.isEmpty ? null : pid,
          );
          return <String, dynamic>{'items': items};
        }
        return <String, dynamic>{};
    }
  }

  Widget _buildScreen(RemoteConfig config) {
    final repository = _repository;
    if (repository == null) {
      return Center(
        child: Text(
          'Local storage is not available.',
          style: TextStyle(color: config.palette.muted),
        ),
      );
    }
    final configured = config.screenById(_screen);
    final swipe = configured?.swipe;
    if (swipe != null && swipe.hasPages) {
      if (!swipe.enabled) {
        // Swipe disabled → render the first visible page statically.
        for (final page in swipe.pages) {
          if (page.visible && page.screen.isNotEmpty) {
            return _buildScreenFor(config, page.screen);
          }
        }
      } else {
        // Module pager: one reusable PageView per module; page index is
        // kept in the shell so it survives navigating away and back.
        return ModulePager(
          config: config,
          swipe: swipe,
          moduleId: _screen,
          initialPage: _pageIndexes[_screen] ?? 0,
          onPageChanged: (index) {
            final pages = swipe.pages.where((p) => p.visible && p.screen.isNotEmpty).toList();
            final pageId = (index >= 0 && index < pages.length) ? pages[index].screen : '';
            setState(() {
              _pageIndexes[_screen] = index;
              // Clear stale saved-record data when returning to registration.
              if (pageId == 'patient_registration' && (_formData['id'] ?? '').trim().isNotEmpty) {
                _formData.clear();
                _dataVersion++;
              }
            });
          },
          pageBuilder: (screenId) => _buildScreenFor(config, screenId),
        );
      }
    }
    return _buildScreenFor(config, _screen);
  }

  /// Renders one screen id (used both for the current screen and for
  /// module-pager pages). Pages skip their own swipe config so pagers
  /// never nest.
  Widget _buildScreenFor(RemoteConfig config, String screenId) {
    final repository = _repository;
    if (repository == null) {
      return Center(
        child: Text(
          'Local storage is not available.',
          style: TextStyle(color: config.palette.muted),
        ),
      );
    }
    final configured = config.screenById(screenId);
    if (configured != null &&
        (configured.components.isNotEmpty || configured.silent)) {
      return ServerDrivenScreen(
        config: config,
        screen: configured,
        onAction: _handleAction,
        dataProvider: _resolveData,
        dataVersion: _dataVersion,
        formData: _formData,
        onFormChange: (key, value) => setState(() => _formData[key] = value),
      );
    }
    if (screenId == 'home') {
      return HomeView(config: config, onAction: _handleAction);
    }
    if (screenId == 'profile') {
      return ProfileScreen(
        config: config,
        onAction: _handleAction,
      );
    }
    final screen = config.screenById(screenId) ??
        ScreenConfig(
          id: screenId,
          title: screenId.replaceAll('_', ' '),
          message: 'This feature will be available soon.',
          icon: 'ic_placeholder',
          actions: const <ActionConfig>[],
          components: const <UiComponent>[],
        );
    return PlaceholderScreen(
      config: config,
      screen: screen,
      onAction: _handleAction,
    );
  }
}
