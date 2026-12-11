// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../src/stark_hud_shell.dart';
import 'engine.dart';

typedef JsonDataSource = Future<List<Map<String, Object?>>> Function(String source);
typedef JsonMethodHandler = Future<void> Function(String name, Map<String, dynamic> args);
typedef JsonNavigator = void Function(String route, Map<String, dynamic> params);
typedef JsonCustomBuilder = Widget Function(BuildContext context, NodeSpec node, Map<String, dynamic> ctx, JsonActions actions);

class JsonActions {
  const JsonActions(this.run);
  final Future<void> Function(ActionSpec action, Map<String, dynamic> context) run;
}

class JsonScreen extends StatelessWidget {
  const JsonScreen({
    super.key,
    required this.spec,
    required this.theme,
    this.data = const {},
    this.dataSource,
    this.onMethod,
    this.onNavigate,
    this.customBuilders = const {},
  });

  final ScreenSpec spec;
  final EngineTheme theme;
  final Map<String, dynamic> data;
  final JsonDataSource? dataSource;
  final JsonMethodHandler? onMethod;
  final JsonNavigator? onNavigate;
  final Map<String, JsonCustomBuilder> customBuilders;

  @override
  Widget build(BuildContext context) {
    final actions = JsonActions((action, ctx) => _runAction(action, ctx));
    if (spec.body.isEmpty) {
      return const Center(child: Text('No JSON screen body defined.', style: TextStyle(color: StarkColors.muted)));
    }
    if (spec.fill) {
      return _render(context, spec.body.first, data, actions);
    }
    return ListView(padding: EdgeInsets.zero, children: [for (final node in spec.body) _render(context, node, data, actions)]);
  }

  Future<void> _runAction(ActionSpec action, Map<String, dynamic> ctx) async {
    final args = <String, dynamic>{};
    final rawArgs = action.params['args'];
    if (rawArgs is Map) {
      rawArgs.forEach((key, value) => args[key.toString()] = EngineExpression.resolve(value, ctx));
    }
    if (action.params['row'] == true && ctx['row'] is Map) {
      args['row'] = Map<String, dynamic>.from(ctx['row'] as Map);
    }
    switch (action.type) {
      case 'nav':
        onNavigate?.call((action.params['route'] ?? '').toString(), args);
        break;
      case 'method':
        await onMethod?.call((action.params['name'] ?? '').toString(), args);
        break;
      default:
        break;
    }
  }

  Widget _render(BuildContext context, NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    switch (node.type) {
      case 'spacer':
        return SizedBox(width: _num(node['width']) ?? 0, height: _num(node['height']) ?? 0);
      case 'divider':
        return Container(height: 1, color: _color(node['color'], theme.cyan).withOpacity(0.2));
      case 'title':
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: HudSectionTitle(_string(node['text'], ctx), color: _color(node['color'], theme.cyan)),
        );
      case 'text':
        return _text(node, ctx);
      case 'card':
        return HudCard(
          borderColor: _color(node['border'], theme.cyan),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final child in node.children) _render(context, child, ctx, actions),
          ]),
        );
      case 'column':
        return Column(
          crossAxisAlignment: node['center'] == true ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: [for (final child in node.children) _render(context, child, ctx, actions)],
        );
      case 'row':
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final child in node.children) _rowChild(context, child, ctx, actions),
        ]);
      case 'metric':
        return _metric(node, ctx, actions);
      case 'alert':
        return _alert(node, ctx);
      case 'button':
        return _button(node, ctx, actions);
      case 'list':
        return _list(context, node, ctx, actions);
      case 'custom':
        final builder = customBuilders[(node['name'] ?? '').toString()];
        return builder?.call(context, node, ctx, actions) ?? const SizedBox.shrink();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _rowChild(BuildContext context, NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    final widget = _render(context, node, ctx, actions);
    return node.expand ? Expanded(child: widget) : widget;
  }

  Widget _text(NodeSpec node, Map<String, dynamic> ctx) {
    final raw = node.props.containsKey('value') ? node['value'] : node['text'];
    final value = EngineExpression.resolve(raw, ctx);
    final style = TextStyle(
      color: _color(node['color'], theme.text),
      fontSize: _num(node['size']) ?? 12,
      fontWeight: _weight(node['weight']),
      height: 1.4,
    );
    final maxLines = _num(node['maxLines'])?.toInt();
    return Padding(
      padding: EdgeInsets.only(bottom: _num(node['gap']) ?? 0),
      child: Text(
        EngineExpression.stringify(value),
        style: style,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
      ),
    );
  }

  Widget _metric(NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    final action = ActionSpec.tryParse(node['action']);
    return HudMetricCard(
      label: _string(node['label'], ctx),
      value: EngineExpression.stringify(EngineExpression.resolve(node['value'], ctx)),
      color: _color(node['color'], theme.cyan),
      icon: engineIcon(node['icon']?.toString()),
      onTap: action == null ? null : () => actions.run(action, ctx),
    );
  }

  Widget _alert(NodeSpec node, Map<String, dynamic> ctx) {
    final visible = node.props.containsKey('visible') ? EngineExpression.isTruthy(EngineExpression.resolve(node['visible'], ctx)) : true;
    if (!visible) return const SizedBox.shrink();
    final color = _color(node['color'], theme.danger);
    return HudCard(
      borderColor: color,
      glow: true,
      color: color.withOpacity(0.12),
      child: Row(children: [
        Icon(Icons.warning_amber_rounded, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            _string(node['text'], ctx),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
          ),
        ),
      ]),
    );
  }

  Widget _button(NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    final action = ActionSpec.tryParse(node['action']);
    final color = _color(node['color'], theme.gold);
    return OutlinedButton(
      onPressed: action == null ? null : () => actions.run(action, ctx),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withOpacity(0.8)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        minimumSize: const Size(0, 32),
      ),
      child: Text(_string(node['label'], ctx), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
    );
  }

  Widget _list(BuildContext context, NodeSpec node, Map<String, dynamic> ctx, JsonActions actions) {
    final rawItem = node['item'];
    if (rawItem is! Map) return const SizedBox.shrink();
    final item = NodeSpec.fromJson(Map<String, dynamic>.from(rawItem));
    return _JsonList(
      source: (node['source'] ?? '').toString(),
      dataSource: dataSource,
      context: ctx,
      item: item,
      theme: theme,
      actions: actions,
      empty: (node['empty'] ?? 'No records.').toString(),
      emptyColor: _color(node['emptyColor'], theme.muted),
      render: (item, rowCtx, acts) => _render(context, item, rowCtx, acts),
    );
  }

  Color _color(Object? name, Color fallback) => name == null ? fallback : theme.color(name.toString());

  String _string(Object? raw, Map<String, dynamic> ctx) => EngineExpression.stringify(EngineExpression.resolve(raw, ctx));

  double? _num(Object? raw) {
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw);
    return null;
  }

  FontWeight _weight(Object? raw) {
    switch (raw?.toString()) {
      case 'black':
        return FontWeight.w900;
      case 'bold':
        return FontWeight.w800;
      case 'medium':
        return FontWeight.w600;
      case 'normal':
        return FontWeight.w400;
      default:
        return FontWeight.w500;
    }
  }
}

class _JsonList extends StatefulWidget {
  const _JsonList({
    required this.source,
    required this.dataSource,
    required this.context,
    required this.item,
    required this.theme,
    required this.actions,
    required this.empty,
    required this.emptyColor,
    required this.render,
  });

  final String source;
  final JsonDataSource? dataSource;
  final Map<String, dynamic> context;
  final NodeSpec item;
  final EngineTheme theme;
  final JsonActions actions;
  final String empty;
  final Color emptyColor;
  final Widget Function(NodeSpec, Map<String, dynamic>, JsonActions) render;

  @override
  State<_JsonList> createState() => _JsonListState();
}

class _JsonListState extends State<_JsonList> {
  late Future<List<Map<String, Object?>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant _JsonList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _future = _load();
  }

  Future<List<Map<String, Object?>>> _load() async {
    final source = widget.source;
    if (source.isEmpty || widget.dataSource == null) return const [];
    try {
      return await widget.dataSource!(source);
    } catch (_) {
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, Object?>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: StarkColors.cyan)));
        }
        final rows = snapshot.data ?? const <Map<String, Object?>>[];
        if (rows.isEmpty) {
          return Padding(padding: const EdgeInsets.all(16), child: Text(widget.empty, style: TextStyle(color: widget.emptyColor)));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: widget.render(widget.item, {...widget.context, 'row': row, 'item': row}, widget.actions),
              ),
          ],
        );
      },
    );
  }
}
