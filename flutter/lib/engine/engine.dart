import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../src/ui_ota_service.dart';

class EngineTheme {
  const EngineTheme(this._colors);
  final Map<String, Color> _colors;

  static const EngineTheme fallback = EngineTheme({
    'bgTop': Color(0xFF060B14),
    'bgBottom': Color(0xFF060B14),
    'panel': Color(0xFF0B1424),
    'cyan': Color(0xFF00F0FF),
    'gold': Color(0xFFE5B84B),
    'amber': Color(0xFFFFB300),
    'danger': Color(0xFFFF3B30),
    'success': Color(0xFF00E676),
    'text': Color(0xFFFFFFFF),
    'muted': Color(0xFF8FA9B8),
  });

  factory EngineTheme.fromJson(Map<String, dynamic> json) {
    final raw = json['colors'];
    if (raw is! Map) return fallback;
    final colors = <String, Color>{...fallback._colors};
    raw.forEach((key, value) {
      final parsed = parseColor(value);
      if (parsed != null) colors[key.toString()] = parsed;
    });
    return EngineTheme(colors);
  }

  Color color(String? name) => _colors[name] ?? _colors['text']!;
  Color get bgTop => color('bgTop');
  Color get bgBottom => color('bgBottom');
  Color get panel => color('panel');
  Color get cyan => color('cyan');
  Color get gold => color('gold');
  Color get amber => color('amber');
  Color get danger => color('danger');
  Color get success => color('success');
  Color get text => color('text');
  Color get muted => color('muted');

  static Color? parseColor(Object? value) {
    if (value is! String) return null;
    final raw = value.trim().replaceFirst('#', '');
    if (raw.length == 6) {
      final rgb = int.tryParse(raw, radix: 16);
      return rgb == null ? null : Color(0xFF000000 | rgb);
    }
    if (raw.length == 8) {
      final argb = int.tryParse(raw, radix: 16);
      return argb == null ? null : Color(argb);
    }
    return null;
  }
}

class EngineRole {
  const EngineRole({
    required this.id,
    required this.label,
    required this.pin,
    this.allow = const {},
    this.hide = const {},
  });

  final String id;
  final String label;
  final String pin;
  final Set<String> allow;
  final Set<String> hide;

  factory EngineRole.fromJson(Map<String, dynamic> json) => EngineRole(
        id: (json['id'] ?? '').toString(),
        label: (json['label'] ?? '').toString(),
        pin: (json['pin'] ?? '').toString(),
        allow: _stringSet(json['allow']),
        hide: _stringSet(json['hide']),
      );

  bool can(String route) => allow.contains('*') || allow.contains(route);
  bool hides(String field) => hide.contains('*') || hide.contains(field);
}

class NavItem {
  const NavItem({
    required this.id,
    required this.label,
    required this.route,
    required this.icon,
    required this.order,
    this.roles = const [],
  });

  final String id;
  final String label;
  final String route;
  final String icon;
  final int order;
  final List<String> roles;

  factory NavItem.fromJson(Map<String, dynamic> json) => NavItem(
        id: (json['id'] ?? '').toString(),
        label: (json['label'] ?? '').toString(),
        route: (json['route'] ?? json['id'] ?? '').toString(),
        icon: (json['icon'] ?? 'circle').toString(),
        order: (json['order'] as num?)?.toInt() ?? 0,
        roles: _stringList(json['roles']),
      );

  bool visibleFor(String role) => roles.isEmpty || roles.contains(role);
}

class NavigationRegistry {
  const NavigationRegistry(this.items);
  final List<NavItem> items;

  factory NavigationRegistry.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    if (raw is! List) return const NavigationRegistry([]);
    final items = raw.whereType<Map>().map((e) => NavItem.fromJson(Map<String, dynamic>.from(e))).where((e) => e.id.isNotEmpty).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    return NavigationRegistry(items);
  }

  List<NavItem> visibleFor(String role) => items.where((e) => e.visibleFor(role)).toList();
}

class ActionSpec {
  const ActionSpec({required this.type, this.params = const {}});

  final String type;
  final Map<String, dynamic> params;

  factory ActionSpec.fromJson(Map<String, dynamic> json) => ActionSpec(
        type: (json['type'] ?? '').toString(),
        params: Map<String, dynamic>.from(json),
      );

  static ActionSpec? tryParse(Object? raw) {
    if (raw is Map) return ActionSpec.fromJson(Map<String, dynamic>.from(raw));
    return null;
  }
}

class NodeSpec {
  const NodeSpec({required this.type, this.props = const {}, this.children = const []});

  final String type;
  final Map<String, dynamic> props;
  final List<NodeSpec> children;

  factory NodeSpec.fromJson(Map<String, dynamic> json) {
    final children = <NodeSpec>[];
    final raw = json['children'];
    if (raw is List) {
      for (final child in raw) {
        if (child is Map) children.add(NodeSpec.fromJson(Map<String, dynamic>.from(child)));
      }
    }
    return NodeSpec(type: (json['type'] ?? 'spacer').toString(), props: Map<String, dynamic>.from(json), children: children);
  }

  Object? operator [](String key) => props[key];
  bool get expand => props['expand'] == true;
}

class ScreenSpec {
  const ScreenSpec({
    required this.id,
    this.title = '',
    this.telemetry = '',
    this.body = const [],
    this.bottomActions = const [],
    this.components = const {},
    this.fill = false,
  });

  final String id;
  final String title;
  final String telemetry;
  final List<NodeSpec> body;
  final List<ActionSpec> bottomActions;
  final Map<String, List<NodeSpec>> components;
  final bool fill;

  factory ScreenSpec.fromJson(Map<String, dynamic> json) {
    final body = <NodeSpec>[];
    final rawBody = json['body'];
    if (rawBody is List) {
      for (final node in rawBody) {
        if (node is Map) body.add(NodeSpec.fromJson(Map<String, dynamic>.from(node)));
      }
    }
    final actions = <ActionSpec>[];
    final rawActions = json['bottomActions'];
    if (rawActions is List) {
      for (final action in rawActions) {
        final parsed = ActionSpec.tryParse(action);
        if (parsed != null) actions.add(parsed);
      }
    }
    final components = <String, List<NodeSpec>>{};
    final rawComponents = json['components'];
    if (rawComponents is Map) {
      rawComponents.forEach((key, value) {
        final rawNodes = value is Map ? value['body'] : value;
        if (rawNodes is! List) return;
        final nodes = <NodeSpec>[];
        for (final node in rawNodes) {
          if (node is Map) nodes.add(NodeSpec.fromJson(Map<String, dynamic>.from(node)));
        }
        components[key.toString()] = nodes;
      });
    }
    return ScreenSpec(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      telemetry: (json['telemetry'] ?? '').toString(),
      body: body,
      bottomActions: actions,
      components: components,
      fill: json['fill'] == true,
    );
  }
}

/// JSON-driven application shell (header/dock) so shell UI is OTA-editable.
class ShellSpec {
    const ShellSpec({this.header = const [], this.showDock = false});
  final List<NodeSpec> header;
  final bool showDock;

  static const ShellSpec fallback = ShellSpec(
    header: [
      NodeSpec(type: 'brandLockup'),
      NodeSpec(type: 'contextLine'),
    ],
    showDock: false,
  );

  factory ShellSpec.fromJson(Map<String, dynamic>? json) {
    if (json == null) return fallback;
    final header = <NodeSpec>[];
    final raw = json['header'];
    if (raw is List) {
      for (final n in raw) {
        if (n is Map) header.add(NodeSpec.fromJson(Map<String, dynamic>.from(n)));
      }
    }
    return ShellSpec(
      header: header.isEmpty ? fallback.header : header,
      showDock: json['showDock'] != false,
    );
  }
}

class EngineConfig {
  const EngineConfig({
    required this.theme,
    required this.roles,
    required this.navigation,
    required this.screens,
    this.shell = ShellSpec.fallback,
    this.schemaVersion = 1,
  });

  final EngineTheme theme;
  final List<EngineRole> roles;
  final List<NavItem> navigation;
  final Map<String, ScreenSpec> screens;
  final ShellSpec shell;
  final int schemaVersion;

  static const EngineConfig empty = EngineConfig(
    theme: EngineTheme.fallback,
    roles: [],
    navigation: [],
    screens: {},
    shell: ShellSpec.fallback,
  );

  factory EngineConfig.fromBundle(Map<String, dynamic> json) {
    final themeRaw = json['theme'];
    final rolesRaw = json['roles'];
    final navigationRaw = json['navigation'];
    final screensRaw = json['screens'];
    final shellRaw = json['shell'];

    final roles = rolesRaw is List
        ? rolesRaw
            .whereType<Map>()
            .map((e) => EngineRole.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.id.isNotEmpty)
            .toList()
        : <EngineRole>[];
    final navigation = navigationRaw is Map
        ? NavigationRegistry.fromJson(Map<String, dynamic>.from(navigationRaw)).items
        : <NavItem>[];
    final screens = <String, ScreenSpec>{};
    if (screensRaw is Map) {
      screensRaw.forEach((key, value) {
        if (value is! Map) return;
        final spec = ScreenSpec.fromJson(Map<String, dynamic>.from(value));
        final id = spec.id.isEmpty ? key.toString() : spec.id;
        screens[id] = ScreenSpec(
          id: id,
          title: spec.title,
          telemetry: spec.telemetry,
          body: spec.body,
          bottomActions: spec.bottomActions,
          components: spec.components,
          fill: spec.fill,
        );
      });
    }
    final schema = json['schemaVersion'] ?? json['version'] ?? 1;
    return EngineConfig(
      schemaVersion: schema is num ? schema.toInt() : int.tryParse(schema.toString()) ?? 1,
      theme: themeRaw is Map ? EngineTheme.fromJson(Map<String, dynamic>.from(themeRaw)) : EngineTheme.fallback,
      roles: roles,
      navigation: navigation,
      screens: screens,
      shell: shellRaw is Map ? ShellSpec.fromJson(Map<String, dynamic>.from(shellRaw)) : ShellSpec.fallback,
    );
  }

  EngineConfig mergedOver(EngineConfig fallback) => EngineConfig(
        schemaVersion: schemaVersion,
        theme: theme == EngineTheme.fallback ? fallback.theme : theme,
        roles: roles.isEmpty ? fallback.roles : roles,
        navigation: navigation.isEmpty ? fallback.navigation : navigation,
        screens: {...fallback.screens, ...screens},
        shell: shell.header.isEmpty ? fallback.shell : shell,
      );

  static Future<EngineConfig> load({AssetBundle? bundle, bool remote = true}) async {
    final bundled = await _loadBundled(bundle ?? rootBundle);
    if (!remote) return bundled;
    final remoteBundle = await UiOtaService().load();
    if (remoteBundle == null) return bundled;
    final schema = remoteBundle['schemaVersion'] ?? remoteBundle['version'] ?? 1;
    final schemaN = schema is num ? schema.toInt() : int.tryParse(schema.toString()) ?? 1;
    if (schemaN > 1) return bundled; // incompatible future schema -> keep last-known-good/bundled
    return EngineConfig.fromBundle(remoteBundle).mergedOver(bundled);
  }

  static Future<EngineConfig> _loadBundled(AssetBundle assets) async {
    Future<Map<String, dynamic>> read(String path) async {
      try {
        final raw = await assets.loadString(path);
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
      return const {};
    }

    final themeJson = await read('assets/json/theme.json');
    final rolesJson = await read('assets/json/roles.json');
    final navigationJson = await read('assets/json/navigation.json');
    final screensIndex = await read('assets/json/screens.json');
    final shellJson = await read('assets/json/shell.json');

    final rolesRaw = rolesJson['roles'];
    final roles = rolesRaw is List
        ? rolesRaw.whereType<Map>().map((e) => EngineRole.fromJson(Map<String, dynamic>.from(e))).where((e) => e.id.isNotEmpty).toList()
        : <EngineRole>[];
    final navigation = NavigationRegistry.fromJson(navigationJson).items;

    final screens = <String, ScreenSpec>{};
    final ids = screensIndex['screens'];
    if (ids is List) {
      for (final id in ids) {
        final name = id.toString();
        if (name.isEmpty) continue;
        final spec = ScreenSpec.fromJson(await read('assets/json/screens/$name.json'));
        if (spec.id.isNotEmpty) screens[spec.id] = spec;
      }
    }

    final schema = screensIndex['schemaVersion'] ?? screensIndex['version'] ?? 1;
    return EngineConfig(
      schemaVersion: schema is num ? schema.toInt() : int.tryParse(schema.toString()) ?? 1,
      theme: EngineTheme.fromJson(themeJson),
      roles: roles,
      navigation: navigation,
      screens: screens,
      shell: shellJson.isEmpty ? ShellSpec.fallback : ShellSpec.fromJson(shellJson),
    );
  }
}

class EngineExpression {
  static dynamic evaluate(String source, Map<String, dynamic> context) {
    try {
      return _Parser(_lex(source), context).parse();
    } catch (_) {
      return null;
    }
  }

  static dynamic resolve(Object? raw, Map<String, dynamic> context) {
    if (raw is! String) return raw;
    final exact = RegExp(r'^\$\{([^}]+)\}$').firstMatch(raw.trim());
    if (exact != null) return evaluate(exact.group(1)!, context);
    return raw.replaceAllMapped(RegExp(r'\$\{([^}]+)\}'), (match) => stringify(evaluate(match.group(1)!, context)));
  }

  static String stringify(Object? value) {
    if (value == null) return '';
    if (value is double && value == value.roundToDouble()) return value.toInt().toString();
    if (value is num) return value.toString();
    return value.toString();
  }

  static bool isTruthy(Object? value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) return value.isNotEmpty;
    return true;
  }
}

IconData engineIcon(String? name) {
  switch (name) {
    case 'dashboard':
      return Icons.dashboard_rounded;
    case 'queue':
      return Icons.queue_rounded;
    case 'book':
      return Icons.menu_book_rounded;
    case 'science':
      return Icons.science_rounded;
    case 'wallet':
      return Icons.account_balance_wallet_rounded;
    case 'lockClock':
      return Icons.lock_clock_rounded;
    case 'backup':
      return Icons.backup_rounded;
    case 'restore':
      return Icons.restore_rounded;
    case 'systemUpdateAlt':
      return Icons.system_update_alt_rounded;
    case 'systemUpdate':
      return Icons.system_update_rounded;
    case 'switchAccount':
      return Icons.switch_account_rounded;
    case 'payments':
      return Icons.payments_outlined;
    case 'warning':
      return Icons.warning_amber_rounded;
    case 'people':
      return Icons.people_outline;
    case 'heart':
      return Icons.monitor_heart_outlined;
    default:
      return Icons.circle_outlined;
  }
}

Set<String> _stringSet(Object? raw) {
  if (raw is List) return raw.map((e) => e.toString()).toSet();
  return const {};
}

List<String> _stringList(Object? raw) {
  if (raw is List) return raw.map((e) => e.toString()).toList();
  return const [];
}

class _Token {
  const _Token(this.kind, this.text);
  final String kind;
  final String text;
}

List<_Token> _lex(String source) {
  final tokens = <_Token>[];
  var i = 0;
  while (i < source.length) {
    final c = source[i];
    if (c.trim().isEmpty) {
      i++;
      continue;
    }
    if (c == '"' || c == "'") {
      final quote = c;
      final buffer = StringBuffer();
      i++;
      while (i < source.length && source[i] != quote) {
        if (source[i] == r'\' && i + 1 < source.length) {
          i++;
        }
        buffer.write(source[i]);
        i++;
      }
      i++;
      tokens.add(_Token('str', buffer.toString()));
      continue;
    }
    if (_isDigit(c) || (c == '.' && i + 1 < source.length && _isDigit(source[i + 1]))) {
      final start = i;
      i++;
      while (i < source.length && (_isDigit(source[i]) || source[i] == '.')) {
        i++;
      }
      tokens.add(_Token('num', source.substring(start, i)));
      continue;
    }
    if (_isIdentStart(c)) {
      final start = i;
      i++;
      while (i < source.length && _isIdentPart(source[i])) {
        i++;
      }
      tokens.add(_Token('ident', source.substring(start, i)));
      continue;
    }
    final two = i + 1 < source.length ? source.substring(i, i + 2) : '';
    if (const ['==', '!=', '>=', '<=', '&&', '||', '??'].contains(two)) {
      tokens.add(_Token('op', two));
      i += 2;
      continue;
    }
    if ('+-*/%><!()'.contains(c)) {
      tokens.add(_Token('op', c));
      i++;
      continue;
    }
    i++;
  }
  tokens.add(const _Token('eof', ''));
  return tokens;
}

bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;
bool _isIdentStart(String c) {
  final code = c.codeUnitAt(0);
  return (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || c == '_';
}

bool _isIdentPart(String c) => _isIdentStart(c) || _isDigit(c) || c == '.';

class _Parser {
  _Parser(this.tokens, this.context);
  final List<_Token> tokens;
  final Map<String, dynamic> context;
  int index = 0;

  _Token get current => tokens[index];

  dynamic parse() => _coalesce();

  dynamic _coalesce() {
    var value = _or();
    while (current.kind == 'op' && current.text == '??') {
      index++;
      final right = _or();
      value ??= right;
    }
    return value;
  }

  dynamic _or() {
    var value = _and();
    while (current.kind == 'op' && current.text == '||') {
      index++;
      final right = _and();
      value = EngineExpression.isTruthy(value) || EngineExpression.isTruthy(right);
    }
    return value;
  }

  dynamic _and() {
    var value = _equality();
    while (current.kind == 'op' && current.text == '&&') {
      index++;
      final right = _equality();
      value = EngineExpression.isTruthy(value) && EngineExpression.isTruthy(right);
    }
    return value;
  }

  dynamic _equality() {
    var value = _comparison();
    while (current.kind == 'op' && (current.text == '==' || current.text == '!=')) {
      final op = current.text;
      index++;
      final right = _comparison();
      final equal = _equal(value, right);
      value = op == '==' ? equal : !equal;
    }
    return value;
  }

  dynamic _comparison() {
    var value = _additive();
    while (current.kind == 'op' && const ['>', '>=', '<', '<='].contains(current.text)) {
      final op = current.text;
      index++;
      final right = _additive();
      final a = _num(value);
      final b = _num(right);
      value = switch (op) {
        '>' => a > b,
        '>=' => a >= b,
        '<' => a < b,
        _ => a <= b,
      };
    }
    return value;
  }

  dynamic _additive() {
    var value = _multiplicative();
    while (current.kind == 'op' && (current.text == '+' || current.text == '-')) {
      final op = current.text;
      index++;
      final right = _multiplicative();
      if (op == '+' && (value is String || right is String)) {
        value = '${EngineExpression.stringify(value)}${EngineExpression.stringify(right)}';
      } else {
        value = op == '+' ? _num(value) + _num(right) : _num(value) - _num(right);
      }
    }
    return value;
  }

  dynamic _multiplicative() {
    var value = _unary();
    while (current.kind == 'op' && const ['*', '/', '%'].contains(current.text)) {
      final op = current.text;
      index++;
      final right = _unary();
      final a = _num(value);
      final b = _num(right);
      value = switch (op) {
        '*' => a * b,
        '/' => b == 0 ? 0.0 : a / b,
        _ => b == 0 ? 0.0 : a % b,
      };
    }
    return value;
  }

  dynamic _unary() {
    if (current.kind == 'op' && current.text == '!') {
      index++;
      return !EngineExpression.isTruthy(_unary());
    }
    if (current.kind == 'op' && current.text == '-') {
      index++;
      return -_num(_unary());
    }
    return _primary();
  }

  dynamic _primary() {
    if (current.kind == 'num') {
      final value = double.parse(current.text);
      index++;
      return value;
    }
    if (current.kind == 'str') {
      final value = current.text;
      index++;
      return value;
    }
    if (current.kind == 'op' && current.text == '(') {
      index++;
      final value = _coalesce();
      if (current.kind == 'op' && current.text == ')') index++;
      return value;
    }
    if (current.kind == 'ident') {
      final name = current.text;
      index++;
      if (name == 'true') return true;
      if (name == 'false') return false;
      if (name == 'null') return null;
      dynamic value = context;
      for (final part in name.split('.')) {
        if (value is Map) {
          value = value[part];
        } else if (value is List) {
          final position = int.tryParse(part);
          value = position != null && position >= 0 && position < value.length ? value[position] : null;
        } else {
          value = null;
          break;
        }
      }
      return value;
    }
    index++;
    return null;
  }

  double _num(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    if (value is bool) return value ? 1 : 0;
    return 0;
  }

  bool _equal(Object? a, Object? b) {
    if (a is num && b is num) return a == b;
    return a == b;
  }
}
